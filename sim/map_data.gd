class_name MapData
extends RefCounted

## M8.6 canvas/grid map. Terrain is authoritative for runtime navigation;
## v1/v2 node/edge JSON is compiled into a grid for compatibility with old
## custom maps and fixtures. Exactly one player and one enemy base remain.

const DEFAULT_WORLD_WIDTH := 1600.0
const DEFAULT_WORLD_HEIGHT := 900.0
const DEFAULT_CELL_SIZE := 20.0
const DEFAULT_PLAYER_BASE := Vector2(140.0, 450.0)
const DEFAULT_ENEMY_BASE := Vector2(1460.0, 450.0)
const MIN_BASE_RADIUS := 8.0
const MAX_BASE_RADIUS := 120.0
const MIN_CELL_SIZE := 10.0
const MAX_CELL_SIZE := 40.0
const MIN_ROAD_WIDTH := 24.0
const MAX_ROAD_WIDTH := 200.0
const MIN_NODE_GAP := 20.0
const LEGACY_BASE_RADIUS := 30.0
const TerrainDefsScript := preload("res://sim/terrain_defs.gd")

var version: int = 3
var source_version: int = 3
var id: String = "default_crossroads"
var name: String = "Crossroads"
var name_cn: String = "双路十字口"
var world_width: float = DEFAULT_WORLD_WIDTH
var world_height: float = DEFAULT_WORLD_HEIGHT
var cell_size: float = DEFAULT_CELL_SIZE

var terrain_rows: Array = []
var terrain_defs: RefCounted
var bases: Array = []
var spawns: Array = []
var props: Array = []
var errors: Array = []
var source_path: String = ""

# Legacy graph fields are retained only for v1/v2 compilation, editor
# diagnostics, and migration tests. Runtime movement must use the grid.
var nodes: Array = []
var edges: Array = []
var node_by_id: Dictionary = {}
var edge_by_id: Dictionary = {}
var spawn_by_id: Dictionary = {}
var base_by_team: Dictionary = {}
var base_node_by_team: Dictionary = {}


func _init() -> void:
	if terrain_defs == null:
		terrain_defs = TerrainDefsScript.new()
	reset_defaults()


func _cols() -> int:
	return maxi(1, int(round(world_width / maxf(1.0, cell_size))))


func _rows() -> int:
	return maxi(1, int(round(world_height / maxf(1.0, cell_size))))


func reset_defaults() -> void:
	version = 3
	source_version = 3
	id = "default_crossroads"
	name = "Crossroads"
	name_cn = "双路十字口"
	world_width = DEFAULT_WORLD_WIDTH
	world_height = DEFAULT_WORLD_HEIGHT
	cell_size = DEFAULT_CELL_SIZE
	errors.clear()
	nodes.clear()
	edges.clear()
	node_by_id.clear()
	edge_by_id.clear()
	spawn_by_id.clear()
	base_by_team.clear()
	base_node_by_team.clear()
	props.clear()
	terrain_rows.clear()
	var cols := _cols()
	var rows_count := _rows()
	for y in range(rows_count):
		terrain_rows.append(",".repeat(cols))
	# A broad road through the middle keeps the fallback map readable.
	var road_char := "."
	var mid := int(rows_count * 0.5)
	for y in range(maxi(0, mid - 2), mini(rows_count, mid + 2)):
		terrain_rows[y] = road_char.repeat(cols)
	bases = [
		{"id": "p_base", "team": 0, "pos": DEFAULT_PLAYER_BASE, "radius": LEGACY_BASE_RADIUS, "name": "Player Camp", "name_cn": "冒险者营地"},
		{"id": "e_base", "team": 1, "pos": DEFAULT_ENEMY_BASE, "radius": LEGACY_BASE_RADIUS, "name": "Enemy Camp", "name_cn": "敌方营地"},
	]
	spawns = [
		{"id": "north", "team": 0, "base": "p_base", "pos": Vector2(220, 340), "rally": Vector2(360, 340), "has_rally": true, "name": "North", "name_cn": "北线"},
		{"id": "south", "team": 0, "base": "p_base", "pos": Vector2(220, 560), "rally": Vector2(360, 560), "has_rally": true, "name": "South", "name_cn": "南线"},
		{"id": "enemy_north", "team": 1, "base": "e_base", "pos": Vector2(1380, 340), "rally": Vector2(1240, 340), "has_rally": true, "name": "Enemy North", "name_cn": "敌方北线"},
		{"id": "enemy_south", "team": 1, "base": "e_base", "pos": Vector2(1380, 560), "rally": Vector2(1240, 560), "has_rally": true, "name": "Enemy South", "name_cn": "敌方南线"},
	]
	_rebuild_indexes()
	_validate_v3()


static func load_file(path: String, p_terrain_defs: RefCounted = null) -> MapData:
	var map := MapData.new()
	if p_terrain_defs != null:
		map.terrain_defs = p_terrain_defs
	map.source_path = path
	if path.is_empty():
		map.errors.append("地图路径为空")
		return map
	if not FileAccess.file_exists(path):
		map.errors.append("地图文件不存在：%s" % path)
		return map
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		map.errors.append("地图文件为空：%s" % path)
		return map
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		map.errors.append("地图 JSON 格式错误：%s" % path)
		return map
	map.apply_dict(parsed)
	return map


func set_terrain_defs(p_defs: RefCounted) -> void:
	if p_defs != null:
		terrain_defs = p_defs


func apply_dict(source: Dictionary) -> void:
	errors.clear()
	source_version = int(source.get("version", 1))
	version = source_version
	id = String(source.get("id", "untitled"))
	name = String(source.get("name", id))
	name_cn = String(source.get("name_cn", name))
	var world: Dictionary = source.get("world", {})
	world_width = clampf(float(world.get("width", DEFAULT_WORLD_WIDTH)), 480.0, 12000.0)
	world_height = clampf(float(world.get("height", DEFAULT_WORLD_HEIGHT)), 360.0, 12000.0)
	cell_size = clampf(float(world.get("cell", world.get("cell_size", DEFAULT_CELL_SIZE))), MIN_CELL_SIZE, MAX_CELL_SIZE)
	_clear_all()
	if terrain_defs == null:
		terrain_defs = TerrainDefsScript.new()
	for terrain_error in terrain_defs.errors:
		errors.append(String(terrain_error))
	if source_version >= 3 or source.has("terrain"):
		_parse_v3(source)
	else:
		if source.has("nodes") or source.has("edges"):
			_parse_graph(source)
			_validate_graph()
		else:
			_compile_legacy(source)
			_validate_graph()
		_refresh_bases_from_nodes()
		_compile_graph_to_grid()
		version = 3
		_rebuild_indexes()
	_validate_v3()


func _clear_all() -> void:
	nodes.clear()
	edges.clear()
	node_by_id.clear()
	edge_by_id.clear()
	spawn_by_id.clear()
	base_by_team.clear()
	base_node_by_team.clear()
	bases.clear()
	spawns.clear()
	props.clear()
	terrain_rows.clear()
	errors.clear()


func _parse_v3(source: Dictionary) -> void:
	version = 3
	var raw_terrain: Variant = source.get("terrain", {})
	if raw_terrain is Dictionary:
		raw_terrain = (raw_terrain as Dictionary).get("rows", [])
	if not (raw_terrain is Array):
		errors.append("terrain.rows 必须是数组")
		return
	for row_value in raw_terrain:
		terrain_rows.append(String(row_value))
	var raw_bases: Variant = source.get("bases", [])
	if raw_bases is Array:
		for raw in raw_bases:
			if typeof(raw) != TYPE_DICTIONARY:
				errors.append("基地不是对象")
				continue
			var d: Dictionary = raw
			var base_id := String(d.get("id", "")).strip_edges()
			if base_id == "":
				errors.append("基地缺少 id")
				continue
			var team := int(d.get("team", -1))
			bases.append({
				"id": base_id,
				"team": team,
				"pos": _read_pos(d),
				"radius": clampf(float(d.get("radius", LEGACY_BASE_RADIUS)), MIN_BASE_RADIUS, MAX_BASE_RADIUS),
				"name": String(d.get("name", base_id)),
				"name_cn": String(d.get("name_cn", d.get("name", base_id))),
			})
	var raw_spawns: Variant = source.get("spawns", [])
	if raw_spawns is Array:
		for raw in raw_spawns:
			if typeof(raw) != TYPE_DICTIONARY:
				errors.append("出生口不是对象")
				continue
			var d: Dictionary = raw
			var spawn_id := String(d.get("id", "")).strip_edges()
			if spawn_id == "":
				errors.append("出生口缺少 id")
				continue
			if spawn_by_id.has(spawn_id):
				errors.append("重复出生口 id：%s" % spawn_id)
				continue
			var team := int(d.get("team", -1))
			var base_id := String(d.get("base", ""))
			if base_id == "":
				base_id = _default_base_id(team)
			var spawn := {
				"id": spawn_id,
				"team": team,
				"base": base_id,
				"pos": _read_pos(d),
				"has_rally": d.has("rally"),
				"rally": _read_pos_value(d.get("rally", Vector2.ZERO)),
				"name": String(d.get("name", spawn_id)),
				"name_cn": String(d.get("name_cn", d.get("name", spawn_id))),
			}
			spawns.append(spawn)
			spawn_by_id[spawn_id] = spawn
	var raw_props: Variant = source.get("props", [])
	if raw_props is Array:
		for raw in raw_props:
			if typeof(raw) != TYPE_DICTIONARY:
				errors.append("props 不是对象")
				continue
			var d: Dictionary = raw
			props.append({
				"id": String(d.get("id", "prop_%d" % props.size())),
				"type": String(d.get("type", d.get("kind", "rock"))),
				"pos": _read_pos(d),
				"radius": maxf(1.0, float(d.get("radius", 10.0))),
				"blocking": bool(d.get("blocking", false)),
			})
	_rebuild_indexes()
	_ensure_spawn_rallies()


func _read_pos(d: Dictionary) -> Vector2:
	if d.has("pos"):
		return _read_pos_value(d["pos"])
	return Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))


func _read_pos_value(value: Variant) -> Vector2:
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	if value is Vector2:
		return value
	return Vector2.ZERO


func _default_base_id(team: int) -> String:
	return "p_base" if team == 0 else ("e_base" if team == 1 else "")


func _ensure_spawn_rallies() -> void:
	var enemy_pos := Vector2(world_width * 0.85, world_height * 0.5)
	var player_pos := Vector2(world_width * 0.15, world_height * 0.5)
	for spawn in spawns:
		if bool(spawn.get("has_rally", false)):
			continue
		var pos: Vector2 = spawn.get("pos", Vector2.ZERO)
		var target := enemy_pos if int(spawn.get("team", 0)) == 0 else player_pos
		var direction := pos.direction_to(target)
		if direction == Vector2.ZERO:
			direction = Vector2.RIGHT if int(spawn.get("team", 0)) == 0 else Vector2.LEFT
		spawn["rally"] = pos + direction * 90.0
		spawn["has_rally"] = true


# --- legacy v2 graph parsing and compilation --------------------------------

func _parse_graph(source: Dictionary) -> void:
	var raw_nodes: Variant = source.get("nodes", [])
	if raw_nodes is Array:
		for raw in raw_nodes:
			if typeof(raw) != TYPE_DICTIONARY:
				errors.append("节点不是对象")
				continue
			var d: Dictionary = raw
			var node_id := String(d.get("id", "")).strip_edges()
			if node_id == "":
				errors.append("节点缺少 id")
				continue
			if node_by_id.has(node_id):
				errors.append("重复节点 id：%s" % node_id)
				continue
			var node_type := String(d.get("type", "waypoint"))
			if node_type != "base" and node_type != "junction" and node_type != "waypoint":
				errors.append("节点 %s 类型无效：%s" % [node_id, node_type])
				node_type = "waypoint"
			var node := {
				"id": node_id,
				"type": node_type,
				"team": int(d.get("team", -1)) if node_type == "base" else -1,
				"pos": _read_pos(d),
				"name": String(d.get("name", node_id)),
				"name_cn": String(d.get("name_cn", d.get("name", node_id))),
			}
			nodes.append(node)
			node_by_id[node_id] = node
	var raw_edges: Variant = source.get("edges", [])
	if raw_edges is Array:
		for raw in raw_edges:
			if typeof(raw) != TYPE_DICTIONARY:
				errors.append("边不是对象")
				continue
			var d: Dictionary = raw
			var edge_id := String(d.get("id", "")).strip_edges()
			if edge_id == "":
				errors.append("边缺少 id")
				continue
			if edge_by_id.has(edge_id):
				errors.append("重复边 id：%s" % edge_id)
				continue
			var from_node := String(d.get("from", ""))
			var to_node := String(d.get("to", ""))
			if not node_by_id.has(from_node) or not node_by_id.has(to_node):
				errors.append("边 %s 端点不存在" % edge_id)
				continue
			var points: Array = []
			var raw_points: Variant = d.get("polyline", [])
			if raw_points is Array and raw_points.size() >= 2:
				for point_value in raw_points:
					points.append(_read_pos_value(point_value))
			else:
				points = [
					node_by_id[from_node].get("pos", Vector2.ZERO),
					node_by_id[to_node].get("pos", Vector2.ZERO),
				]
			if points.size() < 2:
				errors.append("边 %s 缺少路径点" % edge_id)
				continue
			edges.append({
				"id": edge_id,
				"from": from_node,
				"to": to_node,
				"width": clampf(float(d.get("width", 80.0)), MIN_ROAD_WIDTH, MAX_ROAD_WIDTH),
				"capacity_override": int(d.get("capacity", 0)),
				"name": String(d.get("name", edge_id)),
				"name_cn": String(d.get("name_cn", d.get("name", edge_id))),
				"points": points,
				"length": _polyline_length(points),
			})
			edge_by_id[edge_id] = edges[edges.size() - 1]
	var raw_spawns: Variant = source.get("spawns", [])
	if raw_spawns is Array:
		for raw in raw_spawns:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = raw
			var spawn_id := String(d.get("id", "")).strip_edges()
			if spawn_id == "" or spawn_by_id.has(spawn_id):
				errors.append("出生口 id 无效或重复：%s" % spawn_id)
				continue
			var spawn := {
				"id": spawn_id,
				"team": int(d.get("team", 0)),
				"base": String(d.get("base", "")),
				"entry": String(d.get("entry", d.get("lane", ""))),
				"name": String(d.get("name", spawn_id)),
				"name_cn": String(d.get("name_cn", d.get("name", spawn_id))),
			}
			spawns.append(spawn)
			spawn_by_id[spawn_id] = spawn
	_auto_spawn_if_needed()
	_rebuild_indexes()


func _auto_spawn_if_needed() -> void:
	if not spawns.is_empty():
		return
	_rebuild_indexes()
	for team in [0, 1]:
		var base_node: Dictionary = base_node_by_team.get(team, {})
		if base_node.is_empty():
			continue
		var base_id := String(base_node.get("id", ""))
		for edge in edges:
			if String(edge.get("from", "")) != base_id and String(edge.get("to", "")) != base_id:
				continue
			var spawn_id := "%s_%s" % ["player" if team == 0 else "enemy", String(edge.get("id", ""))]
			if spawn_by_id.has(spawn_id):
				continue
			var spawn := {
				"id": spawn_id,
				"team": team,
				"base": base_id,
				"entry": String(edge.get("id", "")),
				"name": String(edge.get("name", spawn_id)),
				"name_cn": String(edge.get("name_cn", edge.get("name", spawn_id))),
			}
			spawns.append(spawn)
			spawn_by_id[spawn_id] = spawn


func _compile_legacy(source: Dictionary) -> void:
	var raw_bases: Variant = source.get("bases", [])
	var base0 := Vector2(80.0, world_height * 0.5)
	var base1 := Vector2(1520.0, world_height * 0.5)
	if raw_bases is Array:
		for raw in raw_bases:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var d: Dictionary = raw
			var team := int(d.get("team", -1))
			if team == 0:
				base0 = Vector2(float(d.get("x", base0.x)), world_height * 0.5)
			elif team == 1:
				base1 = Vector2(float(d.get("x", base1.x)), world_height * 0.5)
	_add_node("p_base", "base", 0, base0, "冒险者营地")
	_add_node("e_base", "base", 1, base1, "敌方营地")
	var raw_routes: Variant = source.get("routes", [])
	if not (raw_routes is Array) or raw_routes.is_empty():
		_parse_legacy_route(0, 110.0, 80.0)
	else:
		for i in range(mini(4, raw_routes.size())):
			var route: Dictionary = raw_routes[i]
			var y := float(route.get("y", 110.0 + i * 100.0))
			var width := 80.0
			var segments: Array = route.get("segments", [])
			if not segments.is_empty():
				width = float(segments[0].get("width", 80.0))
				for segment in segments:
					width = minf(width, float(segment.get("width", width)))
			_parse_legacy_route(i, y, width)


func _parse_legacy_route(index: int, lane_y: float, width: float) -> void:
	var base0: Vector2 = node_by_id["p_base"]["pos"]
	var base1: Vector2 = node_by_id["e_base"]["pos"]
	var p_lane := "p_lane%d" % index
	var e_lane := "e_lane%d" % index
	var lane_name := "第%d路" % (index + 1)
	_add_node(p_lane, "waypoint", -1, Vector2(base0.x + 12.0, lane_y), "我方%d路" % (index + 1))
	_add_node(e_lane, "waypoint", -1, Vector2(base1.x - 12.0, lane_y), "敌方%d路" % (index + 1))
	_add_edge("lane_in_%d" % index, "p_base", p_lane, width, lane_name)
	_add_edge("lane_%d" % index, p_lane, e_lane, width, lane_name)
	_add_edge("lane_out_%d" % index, e_lane, "e_base", width, lane_name)
	_add_spawn("north" if index == 0 else "lane_%d" % index, 0, "p_base", "lane_in_%d" % index, lane_name)
	_add_spawn("enemy_north" if index == 0 else "enemy_lane_%d" % index, 1, "e_base", "lane_out_%d" % index, "敌方" + lane_name)
	_rebuild_indexes()


func _add_node(node_id: String, node_type: String, team: int, pos: Vector2, display_name: String) -> void:
	var node := {
		"id": node_id,
		"type": node_type,
		"team": team,
		"pos": pos,
		"name": display_name,
		"name_cn": display_name,
	}
	nodes.append(node)
	node_by_id[node_id] = node


func _add_edge(edge_id: String, from_node: String, to_node: String, width: float, display_name: String, points: Array = []) -> void:
	var points_out: Array = []
	if points.is_empty():
		points_out = [
			node_by_id[from_node].get("pos", Vector2.ZERO),
			node_by_id[to_node].get("pos", Vector2.ZERO),
		]
	else:
		points_out = points.duplicate()
	edges.append({
		"id": edge_id,
		"from": from_node,
		"to": to_node,
		"width": width,
		"name": display_name,
		"name_cn": display_name,
		"points": points_out,
		"length": _polyline_length(points_out),
	})
	edge_by_id[edge_id] = edges[edges.size() - 1]


func _add_spawn(spawn_id: String, team: int, base_id: String, entry: String, display_name: String) -> void:
	var spawn := {
		"id": spawn_id,
		"team": team,
		"base": base_id,
		"entry": entry,
		"name": display_name,
		"name_cn": display_name,
	}
	spawns.append(spawn)
	spawn_by_id[spawn_id] = spawn


func _rebuild_indexes() -> void:
	base_by_team.clear()
	base_node_by_team.clear()
	node_by_id.clear()
	edge_by_id.clear()
	spawn_by_id.clear()
	for node in nodes:
		node_by_id[String(node.get("id", ""))] = node
		if String(node.get("type", "")) == "base":
			base_node_by_team[int(node.get("team", -1))] = node
	for edge in edges:
		edge_by_id[String(edge.get("id", ""))] = edge
		edge["length"] = _polyline_length(edge.get("points", []))
	for base in bases:
		var team := int(base.get("team", -1))
		base_by_team[team] = base
		base_node_by_team[team] = {
			"id": String(base.get("id", "")),
			"type": "base",
			"team": team,
			"pos": base.get("pos", Vector2.ZERO),
			"name": base.get("name", ""),
			"name_cn": base.get("name_cn", ""),
		}
	for spawn in spawns:
		spawn_by_id[String(spawn.get("id", ""))] = spawn


func _refresh_bases_from_nodes() -> void:
	bases.clear()
	for team in [0, 1]:
		var node: Dictionary = base_node_by_team.get(team, {})
		if node.is_empty():
			continue
		var pos: Vector2 = node.get("pos", Vector2.ZERO)
		bases.append({
			"id": String(node.get("id", "")),
			"team": team,
			"pos": pos,
			"radius": LEGACY_BASE_RADIUS,
			"name": String(node.get("name", "")),
			"name_cn": String(node.get("name_cn", "")),
		})
	_rebuild_indexes()


func _compile_graph_to_grid() -> void:
	terrain_rows.clear()
	var cols := _cols()
	var rows_count := _rows()
	var blocked := "#"
	var road := "."
	for y in range(rows_count):
		terrain_rows.append(blocked.repeat(cols))
	for base in bases:
		var pos: Vector2 = base.get("pos", Vector2.ZERO)
		var radius := float(base.get("radius", LEGACY_BASE_RADIUS))
		_rasterize_disk(pos, radius + cell_size * 0.35, road)
	for edge in edges:
		var points: Array = edge.get("points", [])
		var width := float(edge.get("width", 80.0))
		for i in range(1, points.size()):
			_rasterize_segment(Vector2(points[i - 1]), Vector2(points[i]), width * 0.5 + cell_size * 0.35, road)
	for spawn in spawns:
		var base_id := String(spawn.get("base", ""))
		var entry := String(spawn.get("entry", ""))
		var base_pos: Vector2 = base_by_team.get(int(spawn.get("team", 0)), {}).get("pos", Vector2.ZERO)
		var pos := base_pos
		var rally := base_pos
		var edge: Dictionary = edge_by_id.get(entry, {})
		if not edge.is_empty():
			var entry_len := float(edge.get("length", 0.0))
			var spawn_dist := minf(entry_len * 0.5, LEGACY_BASE_RADIUS + 18.0)
			var rally_dist := minf(entry_len, LEGACY_BASE_RADIUS + 82.0)
			pos = _point_on_edge_from(edge, base_id, spawn_dist)
			rally = _point_on_edge_from(edge, base_id, rally_dist)
		spawn["pos"] = pos
		spawn["rally"] = rally
		spawn["has_rally"] = true
	# Rebuild v3 indexes after legacy compilation.
	for base in bases:
		base["pos"] = _read_pos_value(base.get("pos", Vector2.ZERO))
	_rebuild_indexes()


func _point_on_edge_from(edge: Dictionary, from_node: String, distance: float) -> Vector2:
	var points: Array = edge.get("points", [])
	if points.size() < 2:
		return Vector2.ZERO
	var reverse := String(edge.get("to", "")) == from_node
	var remaining := maxf(0.0, distance)
	var count := points.size()
	for step in range(count - 1):
		var i := (count - 1 - step) if reverse else step
		var j := i - 1 if reverse else i + 1
		var a: Vector2 = points[i]
		var b: Vector2 = points[j]
		var seg := a.distance_to(b)
		if seg >= remaining and seg > 0.001:
			return a.lerp(b, remaining / seg)
		remaining -= seg
	return Vector2(points[0] if reverse else points[count - 1])


func _rasterize_disk(center: Vector2, radius: float, ch: String) -> void:
	var min_x := maxi(0, int(floor((center.x - radius) / cell_size)))
	var max_x := mini(_cols() - 1, int(ceil((center.x + radius) / cell_size)))
	var min_y := maxi(0, int(floor((center.y - radius) / cell_size)))
	var max_y := mini(_rows() - 1, int(ceil((center.y + radius) / cell_size)))
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			if cell_center(Vector2i(x, y)).distance_to(center) <= radius:
				_set_cell(x, y, ch)


func _rasterize_segment(a: Vector2, b: Vector2, radius: float, ch: String) -> void:
	var min_x := maxi(0, int(floor((minf(a.x, b.x) - radius) / cell_size)))
	var max_x := mini(_cols() - 1, int(ceil((maxf(a.x, b.x) + radius) / cell_size)))
	var min_y := maxi(0, int(floor((minf(a.y, b.y) - radius) / cell_size)))
	var max_y := mini(_rows() - 1, int(ceil((maxf(a.y, b.y) + radius) / cell_size)))
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var p := cell_center(Vector2i(x, y))
			if _point_segment_distance(p, a, b) <= radius:
				_set_cell(x, y, ch)


func _point_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var denom := ab.length_squared()
	if denom <= 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / denom, 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _set_cell(x: int, y: int, ch: String) -> void:
	if x < 0 or y < 0 or y >= terrain_rows.size():
		return
	var row := String(terrain_rows[y])
	if x < 0 or x >= row.length():
		return
	terrain_rows[y] = row.substr(0, x) + ch + row.substr(x + 1)


func _polyline_length(points: Array) -> float:
	var length := 0.0
	for i in range(1, points.size()):
		length += Vector2(points[i - 1]).distance_to(Vector2(points[i]))
	return maxf(0.001, length)


func _validate_graph() -> void:
	if node_by_id.size() < 2:
		errors.append("地图至少需要两个基地节点")
	for team in [0, 1]:
		if not base_node_by_team.has(team):
			errors.append("缺少 team=%d 的基地节点" % team)
	for node in nodes:
		var pos: Vector2 = node.get("pos", Vector2.ZERO)
		if pos.x < 0.0 or pos.y < 0.0 or pos.x > world_width or pos.y > world_height:
			errors.append("节点 %s 超出世界边界" % String(node.get("id", "")))
	for edge in edges:
		if String(edge.get("from", "")) not in node_by_id or String(edge.get("to", "")) not in node_by_id:
			errors.append("边 %s 端点不存在" % String(edge.get("id", "")))
		if float(edge.get("length", 0.0)) < MIN_NODE_GAP:
			errors.append("边 %s 太短" % String(edge.get("id", "")))
	for spawn in spawns:
		var entry := String(spawn.get("entry", ""))
		var base_id := String(spawn.get("base", ""))
		if not edge_by_id.has(entry):
			errors.append("出生口 %s 的 entry 边不存在" % String(spawn.get("id", "")))
		elif String(edge_by_id[entry].get("from", "")) != base_id and String(edge_by_id[entry].get("to", "")) != base_id:
			errors.append("出生口 %s 的 entry 不连接基地" % String(spawn.get("id", "")))


# --- v3 validation -----------------------------------------------------------

func _validate_v3() -> void:
	if terrain_rows.is_empty():
		errors.append("地形为空")
		return
	var cols := _cols()
	var rows_count := _rows()
	if terrain_rows.size() != rows_count:
		errors.append("地形行数 %d 与网格 %d 不一致" % [terrain_rows.size(), rows_count])
	for y in range(terrain_rows.size()):
		var row := String(terrain_rows[y])
		if row.length() != cols:
			errors.append("地形第 %d 行列数 %d 与网格 %d 不一致" % [y, row.length(), cols])
			continue
		for x in range(row.length()):
			var ch := row.substr(x, 1)
			if not terrain_defs.has_char(ch):
				errors.append("地形第 %d 行第 %d 列字符无效：%s" % [y, x, ch])
	var seen_base_ids := {}
	var seen_teams := {}
	for base in bases:
		var base_id := String(base.get("id", ""))
		var team := int(base.get("team", -1))
		if base_id == "" or seen_base_ids.has(base_id):
			errors.append("基地 id 为空或重复：%s" % base_id)
		seen_base_ids[base_id] = true
		if team != 0 and team != 1:
			errors.append("基地 %s team 无效" % base_id)
			continue
		if seen_teams.has(team):
			errors.append("同一阵营只能有一个基地")
		seen_teams[team] = true
		var pos: Vector2 = base.get("pos", Vector2.ZERO)
		if pos.x < 0.0 or pos.y < 0.0 or pos.x >= world_width or pos.y >= world_height:
			errors.append("基地 %s 超出世界边界" % base_id)
		elif not is_walkable_world(pos):
			errors.append("基地 %s 不在可走地形上" % base_id)
		var radius := float(base.get("radius", LEGACY_BASE_RADIUS))
		if radius < MIN_BASE_RADIUS or radius > MAX_BASE_RADIUS:
			errors.append("基地 %s 半径无效" % base_id)
	for team in [0, 1]:
		if not seen_teams.has(team):
			errors.append("缺少 team=%d 的基地" % team)
	var seen_spawn_ids := {}
	var counts := {0: 0, 1: 0}
	for spawn in spawns:
		var spawn_id := String(spawn.get("id", ""))
		var team := int(spawn.get("team", -1))
		if spawn_id == "" or seen_spawn_ids.has(spawn_id):
			errors.append("出生口 id 为空或重复：%s" % spawn_id)
		seen_spawn_ids[spawn_id] = true
		if team != 0 and team != 1:
			errors.append("出生口 %s team 无效" % spawn_id)
			continue
		counts[team] = int(counts.get(team, 0)) + 1
		var base_id := String(spawn.get("base", ""))
		var base: Dictionary = base_by_team.get(team, {})
		if base.is_empty() or base_id != String(base.get("id", "")):
			errors.append("出生口 %s 的 base 与基地不匹配" % spawn_id)
		var pos: Vector2 = spawn.get("pos", Vector2.ZERO)
		if pos.x < 0.0 or pos.y < 0.0 or pos.x >= world_width or pos.y >= world_height:
			errors.append("出生口 %s 超出世界边界" % spawn_id)
		elif not is_walkable_world(pos):
			errors.append("出生口 %s 不在可走地形上" % spawn_id)
		var rally: Vector2 = spawn.get("rally", pos)
		if bool(spawn.get("has_rally", false)) and not is_walkable_world(rally):
			errors.append("出生口 %s 的集结点不在可走地形上" % spawn_id)
	if int(counts.get(0, 0)) == 0:
		errors.append("至少需要一个玩家出生口")
	if int(counts.get(1, 0)) == 0:
		errors.append("至少需要一个敌方出生口")
	var seen_prop_ids := {}
	for prop in props:
		var prop_id := String(prop.get("id", ""))
		if prop_id == "" or seen_prop_ids.has(prop_id):
			errors.append("道具 id 为空或重复：%s" % prop_id)
		seen_prop_ids[prop_id] = true
		var pos: Vector2 = prop.get("pos", Vector2.ZERO)
		if pos.x < 0.0 or pos.y < 0.0 or pos.x >= world_width or pos.y >= world_height:
			errors.append("道具 %s 超出世界边界" % prop_id)
		if float(prop.get("radius", 0.0)) <= 0.0:
			errors.append("道具 %s 半径无效" % prop_id)
	_validate_grid_connectivity()


func _validate_grid_connectivity() -> void:
	if base_by_team.size() < 2:
		return
	var player_base: Dictionary = base_by_team[0]
	var enemy_base: Dictionary = base_by_team[1]
	var start := world_to_cell(player_base.get("pos", Vector2.ZERO))
	if not _cell_in_bounds(start) or not is_walkable_cell(start):
		return
	var reachable := _reachable_cells(start)
	for team in [0, 1]:
		var base: Dictionary = base_by_team.get(team, {})
		if base.is_empty():
			continue
		var cell := world_to_cell(base.get("pos", Vector2.ZERO))
		if not reachable.has(cell.y * _cols() + cell.x):
			errors.append("基地 %s 不可达" % String(base.get("id", "")))
	for spawn in spawns:
		var cell := world_to_cell(spawn.get("pos", Vector2.ZERO))
		if not reachable.has(cell.y * _cols() + cell.x):
			errors.append("出生口 %s 与玩家基地不连通" % String(spawn.get("id", "")))
		var rally := world_to_cell(spawn.get("rally", spawn.get("pos", Vector2.ZERO)))
		if _cell_in_bounds(rally) and not reachable.has(rally.y * _cols() + rally.x):
			errors.append("出生口 %s 的集结点不可达" % String(spawn.get("id", "")))


func _reachable_cells(start: Vector2i) -> Dictionary:
	var reachable := {}
	var queue: Array = [start]
	reachable[start.y * _cols() + start.x] = true
	var offsets: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	while not queue.is_empty():
		var current: Vector2i = queue.pop_front()
		for offset_value in offsets:
			var offset: Vector2i = offset_value
			var next: Vector2i = current + offset
			if not _cell_in_bounds(next) or not is_walkable_cell(next):
				continue
			var key: int = next.y * _cols() + next.x
			if reachable.has(key):
				continue
			reachable[key] = true
			queue.append(next)
	return reachable


func _cell_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < _cols() and cell.y < _rows()


func world_to_cell(pos: Vector2) -> Vector2i:
	return Vector2i(int(floor(pos.x / cell_size)), int(floor(pos.y / cell_size)))


func cell_center(cell: Vector2i) -> Vector2:
	return Vector2((float(cell.x) + 0.5) * cell_size, (float(cell.y) + 0.5) * cell_size)


func cell_char(cell: Vector2i) -> String:
	if not _cell_in_bounds(cell) or cell.y >= terrain_rows.size():
		return "#"
	var row := String(terrain_rows[cell.y])
	if cell.x >= row.length():
		return "#"
	return row.substr(cell.x, 1)


func is_walkable_cell(cell: Vector2i) -> bool:
	return terrain_defs.is_walkable_char(cell_char(cell))


func is_walkable_world(pos: Vector2) -> bool:
	if pos.x < 0.0 or pos.y < 0.0 or pos.x >= world_width or pos.y >= world_height:
		return false
	return is_walkable_cell(world_to_cell(pos))


func terrain_char_at_world(pos: Vector2) -> String:
	return cell_char(world_to_cell(pos))


func terrain_def_at_world(pos: Vector2) -> Dictionary:
	return terrain_defs.def_for_char(terrain_char_at_world(pos))


# --- runtime accessors -------------------------------------------------------

func node(node_id: String) -> Dictionary:
	return node_by_id.get(node_id, {})


func edge(edge_id: String) -> Dictionary:
	return edge_by_id.get(edge_id, {})


func spawn(spawn_id: String) -> Dictionary:
	return spawn_by_id.get(spawn_id, {})


func node_pos(node_id: String) -> Vector2:
	var base: Dictionary = base_by_id(node_id)
	if not base.is_empty():
		return base.get("pos", Vector2.ZERO)
	var n := node(node_id)
	return n.get("pos", Vector2.ZERO)


func base_by_id(base_id: String) -> Dictionary:
	for base in bases:
		if String(base.get("id", "")) == base_id:
			return base
	return {}


func base(team: int) -> Dictionary:
	return base_by_team.get(team, {})


func base_node_id(team: int) -> String:
	return String(base(team).get("id", ""))


func base_pos(team: int) -> Vector2:
	return base(team).get("pos", Vector2.ZERO)


func base_x(team: int) -> float:
	return base_pos(team).x


func base_y(team: int) -> float:
	return base_pos(team).y


func base_name(team: int) -> String:
	var b := base(team)
	return String(b.get("name_cn", b.get("name", "营地")))


func spawn_pos(spawn_id: String) -> Vector2:
	return spawn(spawn_id).get("pos", Vector2.ZERO)


func spawn_rally(spawn_id: String) -> Vector2:
	var s := spawn(spawn_id)
	return s.get("rally", s.get("pos", Vector2.ZERO))


func spawns_for_team(team: int) -> Array:
	var result: Array = []
	for spawn_data in spawns:
		if int(spawn_data.get("team", -1)) == team:
			result.append(spawn_data)
	return result


func route_count(team: int = 0) -> int:
	return spawns_for_team(team).size()


func route(index: int, team: int = 0) -> Dictionary:
	var list := spawns_for_team(team)
	if index < 0 or index >= list.size():
		return {}
	return list[index]


func route_name(index: int, team: int = 0) -> String:
	var spawn_data := route(index, team)
	if spawn_data.is_empty():
		return "路线 %d" % (index + 1)
	return String(spawn_data.get("name_cn", spawn_data.get("name", "路线 %d" % (index + 1))))


func spawn_entry(spawn_id: String) -> String:
	return String(spawn(spawn_id).get("entry", ""))


func spawn_base(spawn_id: String) -> String:
	return String(spawn(spawn_id).get("base", ""))


func edge_points(edge_id: String) -> Array:
	return edge(edge_id).get("points", [])


func edge_length(edge_id: String) -> float:
	return float(edge(edge_id).get("length", 0.0))


func edge_width(edge_id: String) -> float:
	return float(edge(edge_id).get("width", 80.0))


func edge_slot_count(edge_id: String, slot_width: float = 14.0, padding: float = 1.0, maximum: int = 24) -> int:
	var e := edge(edge_id)
	var override := int(e.get("capacity_override", 0))
	if override > 0:
		return mini(override, maximum)
	var usable := float(e.get("width", 80.0)) - padding * 2.0
	return clampi(int(floor(usable / maxf(1.0, slot_width))), 1, maximum)


func edge_capacity(edge_id: String, slot_width: float = 14.0, padding: float = 1.0) -> int:
	return edge_slot_count(edge_id, slot_width, padding)


func edge_other(edge_id: String, node_id: String) -> String:
	var e := edge(edge_id)
	if String(e.get("from", "")) == node_id:
		return String(e.get("to", ""))
	if String(e.get("to", "")) == node_id:
		return String(e.get("from", ""))
	return ""


func to_dict() -> Dictionary:
	var bases_out: Array = []
	for base_data in bases:
		var pos: Vector2 = base_data.get("pos", Vector2.ZERO)
		bases_out.append({
			"id": String(base_data.get("id", "")),
			"team": int(base_data.get("team", -1)),
			"pos": [pos.x, pos.y],
			"radius": float(base_data.get("radius", LEGACY_BASE_RADIUS)),
			"name": String(base_data.get("name", "")),
			"name_cn": String(base_data.get("name_cn", "")),
		})
	var spawns_out: Array = []
	for spawn_data in spawns:
		var pos: Vector2 = spawn_data.get("pos", Vector2.ZERO)
		var rally: Vector2 = spawn_data.get("rally", pos)
		var entry := {
			"id": String(spawn_data.get("id", "")),
			"team": int(spawn_data.get("team", 0)),
			"base": String(spawn_data.get("base", "")),
			"pos": [pos.x, pos.y],
			"rally": [rally.x, rally.y],
			"name": String(spawn_data.get("name", "")),
			"name_cn": String(spawn_data.get("name_cn", "")),
		}
		spawns_out.append(entry)
	var props_out: Array = []
	for prop in props:
		var pos: Vector2 = prop.get("pos", Vector2.ZERO)
		props_out.append({
			"id": String(prop.get("id", "")),
			"type": String(prop.get("type", "rock")),
			"pos": [pos.x, pos.y],
			"radius": float(prop.get("radius", 10.0)),
			"blocking": bool(prop.get("blocking", false)),
		})
	return {
		"version": 3,
		"id": id,
		"name": name,
		"name_cn": name_cn,
		"world": {"width": world_width, "height": world_height, "cell": cell_size},
		"terrain": {"rows": terrain_rows.duplicate()},
		"bases": bases_out,
		"spawns": spawns_out,
		"props": props_out,
	}


func to_snapshot() -> Dictionary:
	var bases_out: Array = []
	for base_data in bases:
		var pos: Vector2 = base_data.get("pos", Vector2.ZERO)
		bases_out.append({
			"id": String(base_data.get("id", "")),
			"team": int(base_data.get("team", -1)),
			"pos": [pos.x, pos.y],
			"radius": float(base_data.get("radius", LEGACY_BASE_RADIUS)),
			"name_cn": String(base_data.get("name_cn", "")),
		})
	var spawns_out: Array = []
	for spawn_data in spawns:
		var pos: Vector2 = spawn_data.get("pos", Vector2.ZERO)
		var rally: Vector2 = spawn_data.get("rally", pos)
		spawns_out.append({
			"id": String(spawn_data.get("id", "")),
			"team": int(spawn_data.get("team", 0)),
			"base": String(spawn_data.get("base", "")),
			"pos": [pos.x, pos.y],
			"rally": [rally.x, rally.y],
			"name_cn": String(spawn_data.get("name_cn", spawn_data.get("name", ""))),
		})
	var props_out: Array = []
	for prop in props:
		var pos: Vector2 = prop.get("pos", Vector2.ZERO)
		props_out.append({
			"id": String(prop.get("id", "")),
			"type": String(prop.get("type", "rock")),
			"pos": [pos.x, pos.y],
			"radius": float(prop.get("radius", 10.0)),
			"blocking": bool(prop.get("blocking", false)),
		})
	return {
		"id": id,
		"name": name,
		"name_cn": name_cn,
		"world_width": world_width,
		"world_height": world_height,
		"cell_size": cell_size,
		"grid_cols": _cols(),
		"grid_rows": _rows(),
		"terrain_rows": terrain_rows.duplicate(),
		"terrain_defs": terrain_defs.as_array(),
		"bases": bases_out,
		"spawns": spawns_out,
		"props": props_out,
		"nodes": [],
		"edges": [],
	}
