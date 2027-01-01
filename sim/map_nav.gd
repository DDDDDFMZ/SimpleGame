class_name MapNav
extends RefCounted

## Dual-track pure grid navigation (no SceneTree/NavigationServer dependency):
## 1. Player squads: Godot C++ AStarGrid2D with clearance-aware weights + smoothing.
## 2. Enemies/base push: cached Dijkstra FlowField per target base set for O(1) steering.

const CARDINALS := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
const DIAGONALS := [Vector2i(1, 1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(-1, -1)]
const SQRT2 := 1.41421356

var map: MapData
var defs: RefCounted
var cols: int = 1
var rows: int = 1
var cell_size: float = 20.0
var walkable: PackedByteArray = PackedByteArray()
var cost: PackedFloat32Array = PackedFloat32Array()
var clearance: PackedFloat32Array = PackedFloat32Array()
var route_cache: Dictionary = {}
var flow_cache: Dictionary = {}
var _astar_cache: Dictionary = {}
var path_call_count: int = 0
var last_path_cells: int = 0


func _init(p_map: MapData, p_defs: RefCounted = null) -> void:
	map = p_map
	defs = p_defs if p_defs != null else map.terrain_defs
	cols = map._cols()
	rows = map._rows()
	cell_size = map.cell_size
	_build()


func rebuild_dynamic() -> void:
	route_cache.clear()
	flow_cache.clear()
	_astar_cache.clear()
	_build()


func _build() -> void:
	var total := cols * rows
	walkable.resize(total)
	cost.resize(total)
	clearance.resize(total)
	for y in range(rows):
		for x in range(cols):
			var idx := y * cols + x
			var cell := Vector2i(x, y)
			var ch := map.cell_char(cell)
			var is_walkable: bool = defs.is_walkable_char(ch) and not map.is_dynamic_blocked(cell)
			walkable[idx] = 1 if is_walkable else 0
			cost[idx] = defs.nav_cost(ch) if is_walkable else 999.0
			clearance[idx] = 0.0
	for prop in map.props:
		if not bool(prop.get("blocking", false)):
			continue
		var center: Vector2 = prop.get("pos", Vector2.ZERO)
		var radius := float(prop.get("radius", 10.0))
		var half := int(ceil((radius + cell_size * 0.5) / cell_size)) + 1
		var cell := map.world_to_cell(center)
		for yy in range(maxi(0, cell.y - half), mini(rows, cell.y + half + 1)):
			for xx in range(maxi(0, cell.x - half), mini(cols, cell.x + half + 1)):
				if map.cell_center(Vector2i(xx, yy)).distance_to(center) <= radius + cell_size * 0.35:
					var idx := yy * cols + xx
					walkable[idx] = 0
					cost[idx] = 999.0
	_build_clearance()


func _build_clearance() -> void:
	var total := cols * rows
	var dist := PackedFloat32Array()
	dist.resize(total)
	for i in range(total):
		dist[i] = 99999.0
	var queue: Array = []
	for y in range(rows):
		for x in range(cols):
			var idx := y * cols + x
			var blocked := walkable[idx] == 0
			if not blocked and (x == 0 or y == 0 or x == cols - 1 or y == rows - 1):
				blocked = true
			if blocked:
				dist[idx] = 0.0
				queue.append(idx)
	var head := 0
	while head < queue.size():
		var current: int = queue[head]
		head += 1
		var cx := current % cols
		var cy := int(current / cols)
		for offset_value in CARDINALS + DIAGONALS:
			var offset: Vector2i = offset_value
			var nx := cx + offset.x
			var ny := cy + offset.y
			if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
				continue
			var nidx := ny * cols + nx
			var step := SQRT2 if offset.x != 0 and offset.y != 0 else 1.0
			var nd := dist[current] + step
			if nd + 0.0001 < dist[nidx]:
				dist[nidx] = nd
				queue.append(nidx)
	for i in range(total):
		# Keeps a one-cell bridge at roughly its real half width.
		clearance[i] = maxf(0.0, (dist[i] - 0.5) * cell_size)


func _get_astar_grid(radius: float, clearance_weight: float) -> AStarGrid2D:
	var key := "%.1f:%.2f" % [radius, clearance_weight]
	if _astar_cache.has(key):
		return _astar_cache[key]
	var grid := AStarGrid2D.new()
	grid.region = Rect2i(0, 0, cols, rows)
	grid.cell_size = Vector2(cell_size, cell_size)
	grid.offset = Vector2(cell_size * 0.5, cell_size * 0.5)
	grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	grid.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	grid.update()
	for y in range(rows):
		for x in range(cols):
			var idx := y * cols + x
			var cell := Vector2i(x, y)
			if walkable[idx] == 0 or clearance[idx] + 0.01 < radius * 0.6:
				grid.set_point_solid(cell, true)
			else:
				var penalty := maxf(0.0, 24.0 - clearance[idx]) * clearance_weight
				grid.set_point_weight_scale(cell, maxf(0.1, cost[idx] + penalty))
	_astar_cache[key] = grid
	return grid


func is_walkable_cell(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 0 or cell.x >= cols or cell.y >= rows:
		return false
	return walkable[cell.y * cols + cell.x] != 0


func is_walkable_world(pos: Vector2) -> bool:
	return is_walkable_cell(map.world_to_cell(pos))


func cell_center(cell: Vector2i) -> Vector2:
	return map.cell_center(cell)


func clearance_at(pos: Vector2) -> float:
	var cell := map.world_to_cell(pos)
	if cell.x < 0 or cell.y < 0 or cell.x >= cols or cell.y >= rows:
		return 0.0
	return clearance[cell.y * cols + cell.x]


func corridor_width_at(pos: Vector2) -> float:
	return clearance_at(pos) * 2.0


func corridor_span_at(pos: Vector2, heading: Vector2, max_probe: float = 120.0) -> Dictionary:
	if not is_walkable_world(pos):
		return {"left": 0.0, "right": 0.0, "total": 0.0, "center_offset": 0.0}
	var dir := heading.normalized() if heading.length() > 0.001 else Vector2.RIGHT
	var normal := Vector2(-dir.y, dir.x)
	var step := maxf(2.0, cell_size * 0.25)
	var probe_limit := maxf(step, max_probe)
	var neg_dist := _probe_side_clearance(pos, -normal, step, probe_limit)
	var pos_dist := _probe_side_clearance(pos, normal, step, probe_limit)
	return {
		"left": neg_dist,
		"right": pos_dist,
		"total": neg_dist + pos_dist,
		"center_offset": (pos_dist - neg_dist) * 0.5,
	}


func _probe_side_clearance(pos: Vector2, side_dir: Vector2, step: float, max_probe: float) -> float:
	var last_safe := 0.0
	var d := step
	var first_step := true
	while d <= max_probe + 0.001:
		if not is_circle_walkable(pos + side_dir * d, 4.0):
			if first_step:
				return minf(maxf(0.0, clearance_at(pos)), step * 0.5)
			return last_safe
		last_safe = d
		first_step = false
		d += step
	return max_probe


func terrain_char_at(pos: Vector2) -> String:
	return map.terrain_char_at_world(pos)


func speed_mult_at(pos: Vector2) -> float:
	return float(defs.speed_mult(terrain_char_at(pos)))


func damage_mult_at(pos: Vector2) -> float:
	return float(defs.damage_mult(terrain_char_at(pos)))


func elevation_advantage(attacker_pos: Vector2, target_pos: Vector2) -> float:
	if map.elevation_at_world(attacker_pos) > map.elevation_at_world(target_pos):
		return maxf(1.0, damage_mult_at(attacker_pos))
	return 1.0


func concealment_at(pos: Vector2) -> bool:
	return bool(defs.has_concealment(terrain_char_at(pos)))


func is_circle_walkable(pos: Vector2, radius: float) -> bool:
	if not is_walkable_world(pos):
		return false
	if radius <= 0.0:
		return true
	for i in range(8):
		var angle := TAU * float(i) / 8.0
		if not is_walkable_world(pos + Vector2(cos(angle), sin(angle)) * radius):
			return false
	return true


func snap_to_walkable(pos: Vector2, radius: float = 6.0, max_cells: int = 20) -> Vector2:
	if is_circle_walkable(pos, radius):
		return pos
	var start := map.world_to_cell(pos)
	for ring in range(1, max_cells + 1):
		var best := Vector2.ZERO
		var best_dist := INF
		for y in range(start.y - ring, start.y + ring + 1):
			for x in range(start.x - ring, start.x + ring + 1):
				if x != start.x - ring and x != start.x + ring and y != start.y - ring and y != start.y + ring:
					continue
				var cell := Vector2i(x, y)
				if not is_walkable_cell(cell):
					continue
				var p := cell_center(cell)
				var d := p.distance_to(pos)
				if d < best_dist:
					best_dist = d
					best = p
		if best != Vector2.ZERO:
			return best
	return pos


func find_path(from_world: Vector2, to_world: Vector2, radius: float = 6.0, clearance_weight: float = 0.25) -> PackedVector2Array:
	path_call_count += 1
	var start_pos := snap_to_walkable(from_world, radius)
	var goal_pos := snap_to_walkable(to_world, radius)
	var start := map.world_to_cell(start_pos)
	var goal := map.world_to_cell(goal_pos)
	if start == goal:
		last_path_cells = 1
		return PackedVector2Array([start_pos, goal_pos])
	start.x = clampi(start.x, 0, cols - 1)
	start.y = clampi(start.y, 0, rows - 1)
	goal.x = clampi(goal.x, 0, cols - 1)
	goal.y = clampi(goal.y, 0, rows - 1)

	var grid := _get_astar_grid(radius, clearance_weight)
	var id_path: Array[Vector2i] = grid.get_id_path(start, goal)
	if id_path.is_empty():
		last_path_cells = 0
		return PackedVector2Array()
	last_path_cells = id_path.size()
	var points := PackedVector2Array()
	for cell in id_path:
		points.append(cell_center(cell))
	points[0] = start_pos
	points[points.size() - 1] = goal_pos
	return _smooth(points, radius)


func get_flow_field(target_key: String, goal_positions: Array) -> Dictionary:
	if flow_cache.has(target_key):
		return flow_cache[target_key]
	var seed_indices: Array = []
	for raw_pos in goal_positions:
		var pos: Vector2 = snap_to_walkable(Vector2(raw_pos), 6.0)
		var cell := map.world_to_cell(pos)
		if cell.x < 0 or cell.y < 0 or cell.x >= cols or cell.y >= rows:
			continue
		seed_indices.append(cell.y * cols + cell.x)
	var field := _build_flow_field_from_seeds(seed_indices)
	flow_cache[target_key] = field
	return field


func get_zone_flow_field(target_key: String, center: Vector2, trigger_radius: float) -> Dictionary:
	if flow_cache.has(target_key):
		return flow_cache[target_key]
	# Seed radius stays strictly inside trigger_radius minus cell half-diagonal (0.707 * cell)
	# so every point in any zero-integration cell already satisfies dist <= trigger_radius.
	var seed_radius := maxf(cell_size * 0.5, trigger_radius - cell_size * 1.1)
	var center_cell := map.world_to_cell(center)
	var r_cells := maxi(1, int(ceil(seed_radius / maxf(1.0, cell_size))))
	var seed_indices: Array = []
	for y in range(maxi(0, center_cell.y - r_cells), mini(rows, center_cell.y + r_cells + 1)):
		for x in range(maxi(0, center_cell.x - r_cells), mini(cols, center_cell.x + r_cells + 1)):
			var idx := y * cols + x
			if walkable[idx] == 0:
				continue
			if cell_center(Vector2i(x, y)).distance_to(center) <= seed_radius:
				seed_indices.append(idx)
	if seed_indices.is_empty():
		var fallback_pos: Vector2 = snap_to_walkable(center, 6.0)
		var fallback_cell := map.world_to_cell(fallback_pos)
		if fallback_cell.x >= 0 and fallback_cell.y >= 0 and fallback_cell.x < cols and fallback_cell.y < rows:
			seed_indices.append(fallback_cell.y * cols + fallback_cell.x)
	var field := _build_flow_field_from_seeds(seed_indices)
	flow_cache[target_key] = field
	return field


func _build_flow_field_from_seeds(seed_indices: Array) -> Dictionary:
	var total := cols * rows
	var integration := PackedFloat32Array()
	integration.resize(total)
	integration.fill(INF)
	var vectors := PackedVector2Array()
	vectors.resize(total)
	vectors.fill(Vector2.ZERO)

	var heap_cells: Array = []
	var heap_prios: Array = []
	for raw_idx in seed_indices:
		var idx := int(raw_idx)
		if idx < 0 or idx >= total:
			continue
		if integration[idx] > 0.0:
			integration[idx] = 0.0
			_heap_push(heap_cells, heap_prios, idx, 0.0)

	while not heap_cells.is_empty():
		var current := _heap_pop(heap_cells, heap_prios)
		var cur_cost := integration[current]
		var cx := current % cols
		var cy := int(current / cols)
		var cur_cell := Vector2i(cx, cy)
		for offset_value in CARDINALS:
			var offset: Vector2i = offset_value
			var nx := cx + offset.x
			var ny := cy + offset.y
			if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
				continue
			var nidx := ny * cols + nx
			if walkable[nidx] == 0:
				continue
			if not map.can_step_elevation(cur_cell, Vector2i(nx, ny)):
				continue
			var penalty := maxf(0.0, 20.0 - clearance[nidx]) * 0.08
			var nc := cur_cost + cost[nidx] + penalty
			if nc + 0.001 < integration[nidx]:
				integration[nidx] = nc
				_heap_push(heap_cells, heap_prios, nidx, nc)

	for y in range(rows):
		for x in range(cols):
			var idx := y * cols + x
			if walkable[idx] == 0 or integration[idx] == INF or integration[idx] <= 0.0:
				continue
			var best_val := integration[idx]
			var best_dir := Vector2.ZERO
			for offset_value in CARDINALS + DIAGONALS:
				var offset: Vector2i = offset_value
				var nx := x + offset.x
				var ny := y + offset.y
				if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
					continue
				var diagonal := offset.x != 0 and offset.y != 0
				if diagonal and (not is_walkable_cell(Vector2i(x + offset.x, y)) or not is_walkable_cell(Vector2i(x, y + offset.y))):
					continue
				var nidx := ny * cols + nx
				if integration[nidx] < best_val:
					best_val = integration[nidx]
					best_dir = Vector2(float(offset.x), float(offset.y)).normalized()
			vectors[idx] = best_dir

	return {"integration": integration, "vectors": vectors}


func sample_flow_direction(field: Dictionary, world_pos: Vector2) -> Vector2:
	var vectors: PackedVector2Array = field.get("vectors", PackedVector2Array())
	if vectors.is_empty():
		return Vector2.ZERO
	var cell := map.world_to_cell(world_pos)
	if cell.x < 0 or cell.y < 0 or cell.x >= cols or cell.y >= rows:
		return Vector2.ZERO
	return vectors[cell.y * cols + cell.x]


func sample_flow_target(field: Dictionary, world_pos: Vector2, lookahead: float = 40.0) -> Vector2:
	var dir := sample_flow_direction(field, world_pos)
	if dir == Vector2.ZERO:
		return Vector2.ZERO
	var cur_cell := map.world_to_cell(world_pos)
	var step := Vector2i(int(round(dir.x)), int(round(dir.y)))
	var next_cell := cur_cell + step
	var raw_target := world_pos + dir * lookahead
	var next_center := cell_center(next_cell) if is_walkable_cell(next_cell) else raw_target
	var min_clear := minf(clearance_at(world_pos), clearance_at(next_center))
	var tight := cell_size * 1.15
	var wide := cell_size * 1.6
	if min_clear <= tight:
		return next_center
	if min_clear < wide:
		var t := (min_clear - tight) / maxf(0.001, wide - tight)
		return next_center.lerp(raw_target, t)
	return raw_target


func _smooth(points: PackedVector2Array, radius: float) -> PackedVector2Array:
	if points.size() <= 2:
		return points
	var result := PackedVector2Array()
	result.append(points[0])
	var anchor := 0
	for i in range(1, points.size()):
		if i == points.size() - 1 or not _line_clear(points[anchor], points[i + 1], radius) or not _line_has_clearance(points[anchor], points[i + 1]):
			result.append(points[i])
			anchor = i
	if result[result.size() - 1].distance_to(points[points.size() - 1]) > 0.1:
		result.append(points[points.size() - 1])
	return result


func _line_has_clearance(a: Vector2, b: Vector2) -> bool:
	var distance := a.distance_to(b)
	var steps := maxi(1, int(ceil(distance / maxf(2.0, cell_size * 0.35))))
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		if clearance_at(a.lerp(b, t)) < cell_size * 0.7:
			return false
	return true


func _line_clear(a: Vector2, b: Vector2, radius: float) -> bool:
	var distance := a.distance_to(b)
	var steps := maxi(1, int(ceil(distance / maxf(2.0, cell_size * 0.35))))
	for i in range(steps + 1):
		var t := float(i) / float(steps)
		if not is_circle_walkable(a.lerp(b, t), radius):
			return false
	return true


func _heap_push(cells: Array, prios: Array, idx: int, prio: float) -> void:
	cells.append(idx)
	prios.append(prio)
	var i := cells.size() - 1
	while i > 0:
		var parent := int((i - 1) / 2)
		if prios[parent] <= prios[i]:
			break
		var tmp_cell: int = cells[parent]
		cells[parent] = cells[i]
		cells[i] = tmp_cell
		var tmp_prio: float = prios[parent]
		prios[parent] = prios[i]
		prios[i] = tmp_prio
		i = parent


func _heap_pop(cells: Array, prios: Array) -> int:
	var result := int(cells[0])
	var last_cell: int = cells[cells.size() - 1]
	var last_prio: float = prios[prios.size() - 1]
	cells.remove_at(cells.size() - 1)
	prios.remove_at(prios.size() - 1)
	if cells.is_empty():
		return result
	cells[0] = last_cell
	prios[0] = last_prio
	var i := 0
	while true:
		var left := i * 2 + 1
		var right := i * 2 + 2
		var smallest := i
		if left < cells.size() and prios[left] < prios[smallest]:
			smallest = left
		if right < cells.size() and prios[right] < prios[smallest]:
			smallest = right
		if smallest == i:
			break
		var tmp_cell: int = cells[smallest]
		cells[smallest] = cells[i]
		cells[i] = tmp_cell
		var tmp_prio: float = prios[smallest]
		prios[smallest] = prios[i]
		prios[i] = tmp_prio
		i = smallest
	return result


func route_path(spawn_id: String, target_team: int, radius: float = 6.0) -> PackedVector2Array:
	var key := "%s>%d" % [spawn_id, target_team]
	if route_cache.has(key):
		return route_cache[key]
	var spawn_data := map.spawn(spawn_id)
	if spawn_data.is_empty():
		return PackedVector2Array()
	var target_pos := map.base_pos(target_team)
	var path := find_path(spawn_data.get("pos", Vector2.ZERO), target_pos, radius, 0.15)
	route_cache[key] = path
	return path


func path_length(points: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, points.size()):
		total += points[i - 1].distance_to(points[i])
	return total


func sample_path(points: PackedVector2Array, distance: float) -> Vector2:
	if points.is_empty():
		return Vector2.ZERO
	if points.size() == 1 or distance <= 0.0:
		return points[0]
	var remaining := distance
	for i in range(1, points.size()):
		var seg := points[i - 1].distance_to(points[i])
		if seg >= remaining and seg > 0.001:
			return points[i - 1].lerp(points[i], remaining / seg)
		remaining -= seg
	return points[points.size() - 1]


func heading_at(points: PackedVector2Array, distance: float) -> Vector2:
	if points.size() < 2:
		return Vector2.RIGHT
	var remaining := maxf(0.0, distance)
	for i in range(1, points.size()):
		var seg := points[i - 1].distance_to(points[i])
		if seg >= remaining and seg > 0.001:
			return points[i - 1].direction_to(points[i])
		remaining -= seg
	return points[points.size() - 2].direction_to(points[points.size() - 1])
