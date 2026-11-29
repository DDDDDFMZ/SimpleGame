class_name MapNav
extends RefCounted

## Pure grid navigation. The sim owns one MapNav per battle. It provides
## clearance-aware A*, walkability queries, and cached spawn routes. No
## SceneTree/NavigationServer dependency.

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
var path_call_count: int = 0
var last_path_cells: int = 0


func _init(p_map: MapData, p_defs: RefCounted = null) -> void:
	map = p_map
	defs = p_defs if p_defs != null else map.terrain_defs
	cols = map._cols()
	rows = map._rows()
	cell_size = map.cell_size
	_build()


func _build() -> void:
	var total := cols * rows
	walkable.resize(total)
	cost.resize(total)
	clearance.resize(total)
	for y in range(rows):
		for x in range(cols):
			var idx := y * cols + x
			var ch := map.cell_char(Vector2i(x, y))
			var is_walkable: bool = defs.is_walkable_char(ch)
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
		# A blocked-cell center is one half cell from the actual edge; the
		# subtraction keeps a one-cell bridge at roughly its real half width.
		clearance[i] = maxf(0.0, (dist[i] - 0.5) * cell_size)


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


func terrain_char_at(pos: Vector2) -> String:
	return map.terrain_char_at_world(pos)


func speed_mult_at(pos: Vector2) -> float:
	return float(defs.speed_mult(terrain_char_at(pos)))


func damage_mult_at(pos: Vector2) -> float:
	return float(defs.damage_mult(terrain_char_at(pos)))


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
	var total := cols * rows
	var g := PackedFloat32Array()
	g.resize(total)
	for i in range(total):
		g[i] = INF
	var came := PackedInt32Array()
	came.resize(total)
	for i in range(total):
		came[i] = -1
	var closed := PackedByteArray()
	closed.resize(total)
	var heap_cells: Array = []
	var heap_prio: Array = []
	var start_idx := start.y * cols + start.x
	var goal_idx := goal.y * cols + goal.x
	g[start_idx] = 0.0
	_heap_push(heap_cells, heap_prio, start_idx, _heuristic(start, goal))
	var found := false
	while not heap_cells.is_empty():
		var current := _heap_pop(heap_cells, heap_prio)
		if closed[current] != 0:
			continue
		closed[current] = 1
		if current == goal_idx:
			found = true
			break
		var cx := current % cols
		var cy := int(current / cols)
		for offset_value in CARDINALS + DIAGONALS:
			var offset: Vector2i = offset_value
			var nx := cx + offset.x
			var ny := cy + offset.y
			if nx < 0 or ny < 0 or nx >= cols or ny >= rows:
				continue
			var nidx := ny * cols + nx
			if walkable[nidx] == 0:
				continue
			var diagonal := offset.x != 0 and offset.y != 0
			if diagonal and (not is_walkable_cell(Vector2i(cx + offset.x, cy)) or not is_walkable_cell(Vector2i(cx, cy + offset.y))):
				continue
			var cell_clearance := clearance[nidx]
			if cell_clearance + 0.01 < radius * 0.6:
				continue
			var step_cost := cost[nidx] * (SQRT2 if diagonal else 1.0)
			# Penalize low-clearance cells so the group prefers open ground,
			# while still allowing a bridge when it is the only connection.
			var penalty := maxf(0.0, 24.0 - cell_clearance) * clearance_weight
			var ng := g[current] + step_cost + penalty
			if ng + 0.0001 < g[nidx]:
				g[nidx] = ng
				came[nidx] = current
				var h := _heuristic(Vector2i(nx, ny), goal)
				_heap_push(heap_cells, heap_prio, nidx, ng + h)
	if not found:
		last_path_cells = 0
		return PackedVector2Array()
	var cells: Array[Vector2i] = []
	var cur := goal_idx
	while cur != -1:
		cells.append(Vector2i(cur % cols, int(cur / cols)))
		if cur == start_idx:
			break
		cur = came[cur]
	cells.reverse()
	last_path_cells = cells.size()
	var points := PackedVector2Array()
	for cell in cells:
		points.append(cell_center(cell))
	points[0] = start_pos
	points[points.size() - 1] = goal_pos
	return _smooth(points, radius)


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


func _heuristic(a: Vector2i, b: Vector2i) -> float:
	var dx := absi(a.x - b.x)
	var dy := absi(a.y - b.y)
	return float(maxi(dx, dy)) + (SQRT2 - 1.0) * float(mini(dx, dy))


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
