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
const LegacyMapConverterScript := preload("res://sim/legacy_map_converter.gd")

var version: int = 3
var source_version: int = 3
var id: String = "default_crossroads"
var name: String = "Crossroads"
var name_cn: String = "双路十字口"
var atmosphere: String = ""
var world_width: float = DEFAULT_WORLD_WIDTH
var world_height: float = DEFAULT_WORLD_HEIGHT
var cell_size: float = DEFAULT_CELL_SIZE

const GROUND_OPEN := 0
const GROUND_ROAD := 1
const GROUND_SWAMP := 2
const GROUND_WATER := 3
const GROUND_BRIDGE := 4
const GROUND_TIDAL_SHOAL := 5

const VALID_ECON_KINDS := ["star_lighthouse", "salt_warehouse", "tide_caravan", "soul_furnace"]

const COVER_NONE := 0
const COVER_GRASS := 1
const COVER_FOREST := 2
const COVER_DENSE_FOREST := 3
const COVER_ROCK := 4

var terrain_rows: Array = []
var terrain_defs: RefCounted
var ground_cells: PackedByteArray = PackedByteArray()
var elevation_cells: PackedByteArray = PackedByteArray()
var ramp_cells: PackedByteArray = PackedByteArray()
var cover_cells: PackedByteArray = PackedByteArray()
var dynamic_blocked: PackedByteArray = PackedByteArray()
var splines: Array = []
var regions: Array = []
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
	atmosphere = ""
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
	_compile_layers_from_terrain_rows()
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
	atmosphere = String(source.get("atmosphere", ""))
	var world: Dictionary = source.get("world", {})
	world_width = clampf(float(world.get("width", DEFAULT_WORLD_WIDTH)), 480.0, 12000.0)
	world_height = clampf(float(world.get("height", DEFAULT_WORLD_HEIGHT)), 360.0, 12000.0)
	cell_size = clampf(float(world.get("cell", world.get("cell_size", DEFAULT_CELL_SIZE))), MIN_CELL_SIZE, MAX_CELL_SIZE)
	_clear_all()
	if terrain_defs == null:
		terrain_defs = TerrainDefsScript.new()
	for terrain_error in terrain_defs.errors:
		errors.append(String(terrain_error))
	if source_version >= 4 or source.has("grid"):
		_parse_v4(source)
	elif source_version >= 3 or source.has("terrain"):
		_parse_v3(source)
		_compile_layers_from_terrain_rows()
	else:
		var converted: Dictionary = LegacyMapConverterScript.compile_to_v3(source, world_width, world_height, cell_size)
		for err in converted.get("errors", []):
			errors.append(String(err))
		_parse_v3(converted.get("dict", {}))
		version = 3
		_compile_layers_from_terrain_rows()
	_rasterize_splines()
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
	splines.clear()
	regions.clear()
	terrain_rows.clear()
	ground_cells = PackedByteArray()
	elevation_cells = PackedByteArray()
	ramp_cells = PackedByteArray()
	cover_cells = PackedByteArray()
	dynamic_blocked = PackedByteArray()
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
				"checkpoints": _parse_checkpoints(d.get("checkpoints", [])),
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
	_parse_regions(source.get("regions", []))
	_rebuild_indexes()
	_ensure_spawn_rallies()


func _parse_v4(source: Dictionary) -> void:
	version = 4
	var grid: Dictionary = source.get("grid", {})
	var cols := _cols()
	var rows_count := _rows()
	var total := cols * rows_count
	ground_cells.resize(total)
	elevation_cells.resize(total)
	ramp_cells.resize(total)
	cover_cells.resize(total)
	dynamic_blocked.resize(total)
	ground_cells.fill(GROUND_OPEN)
	elevation_cells.fill(0)
	ramp_cells.fill(0)
	cover_cells.fill(COVER_NONE)
	dynamic_blocked.fill(0)

	var ground_rows: Array = grid.get("ground", [])
	var elev_rows: Array = grid.get("elevation", [])
	var cover_rows: Array = grid.get("cover", [])
	terrain_rows.clear()
	for y in range(rows_count):
		var g_row := String(ground_rows[y]) if y < ground_rows.size() else ",".repeat(cols)
		var e_row := String(elev_rows[y]) if y < elev_rows.size() else "0".repeat(cols)
		var c_row := String(cover_rows[y]) if y < cover_rows.size() else ".".repeat(cols)
		var combined := ""
		for x in range(cols):
			var idx := y * cols + x
			var g_ch := g_row.substr(x, 1) if x < g_row.length() else ","
			var e_ch := e_row.substr(x, 1) if x < e_row.length() else "0"
			var c_ch := c_row.substr(x, 1) if x < c_row.length() else "."
			match g_ch:
				".": ground_cells[idx] = GROUND_ROAD
				"s": ground_cells[idx] = GROUND_SWAMP
				"~": ground_cells[idx] = GROUND_WATER
				"b": ground_cells[idx] = GROUND_BRIDGE
				"t": ground_cells[idx] = GROUND_TIDAL_SHOAL
				_: ground_cells[idx] = GROUND_OPEN
			if e_ch == "r" or e_ch == "R":
				ramp_cells[idx] = 1
				elevation_cells[idx] = 0
			else:
				elevation_cells[idx] = clampi(int(e_ch), 0, 2) if e_ch.is_valid_int() else 0
			match c_ch:
				"g": cover_cells[idx] = COVER_GRASS
				"f": cover_cells[idx] = COVER_FOREST
				"#": cover_cells[idx] = COVER_DENSE_FOREST
				"r": cover_cells[idx] = COVER_ROCK
				_: cover_cells[idx] = COVER_NONE
			combined += _composite_char(idx)
		terrain_rows.append(combined)

	var raw_splines: Variant = source.get("splines", [])
	if raw_splines is Array:
		for raw in raw_splines:
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var pts: Array = []
			for pt in raw.get("points", []):
				pts.append(_read_pos_value(pt))
			splines.append({
				"id": String(raw.get("id", "spline_%d" % splines.size())),
				"type": String(raw.get("type", "road")),
				"width": maxf(8.0, float(raw.get("width", 40.0))),
				"points": pts,
			})
	_parse_regions(source.get("regions", []))
	var entity_source := source.duplicate(false)
	entity_source["terrain"] = {"rows": terrain_rows}
	_parse_entities(entity_source)


func _parse_regions(raw_regions: Variant) -> void:
	if not (raw_regions is Array):
		return
	for raw in raw_regions:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = raw
		var rtype := String(d.get("type", ""))
		if rtype == "econ_node":
			var kind := String(d.get("kind", "star_lighthouse"))
			var default_owner := "enemy" if kind == "soul_furnace" else "neutral"
			var default_payout := 45.0
			var default_interval := 25.0
			var default_fame := 0
			if kind == "tide_caravan":
				default_payout = 80.0
				default_interval = 42.0
				default_fame = 1
			elif kind == "soul_furnace":
				default_payout = 90.0
				default_interval = 0.0
				default_fame = 1
			elif kind == "star_lighthouse":
				default_payout = 0.0
				default_interval = 0.0
			var wps_out: Array = []
			var raw_wps: Variant = d.get("waypoints", [])
			if raw_wps is Array:
				for wp in raw_wps:
					wps_out.append(_read_pos_value(wp))
			regions.append({
				"id": String(d.get("id", "econ_%d" % regions.size())),
				"type": "econ_node",
				"kind": kind,
				"name_cn": String(d.get("name_cn", kind)),
				"x": float(d.get("x", 0.0)),
				"y": float(d.get("y", 0.0)),
				"radius": clampf(float(d.get("radius", 64.0)), 16.0, 220.0),
				"owner": String(d.get("owner", default_owner)),
				"capture_time": maxf(0.5, float(d.get("capture_time", 4.0))),
				"income_per_sec": maxf(0.0, float(d.get("income_per_sec", 1.2 if kind == "star_lighthouse" else 0.0))),
				"reveal_radius": maxf(0.0, float(d.get("reveal_radius", 180.0 if kind == "star_lighthouse" else 0.0))),
				"payout_gold": maxf(0.0, float(d.get("payout_gold", default_payout))),
				"payout_interval": maxf(0.0, float(d.get("payout_interval", default_interval))),
				"cost_discount": clampf(float(d.get("cost_discount", 0.05 if kind == "salt_warehouse" else 0.0)), 0.0, 0.30),
				"reward_fame": maxi(0, int(d.get("reward_fame", default_fame))),
				"waypoints": wps_out,
				"story_cue_capture": String(d.get("story_cue_capture", "")),
				"story_cue_lost": String(d.get("story_cue_lost", "")),
			})
		else:
			var rect_arr: Array = d.get("rect", [0, 0, 1, 1])
			var rect := Rect2i(
				int(rect_arr[0]) if rect_arr.size() > 0 else 0,
				int(rect_arr[1]) if rect_arr.size() > 1 else 0,
				int(rect_arr[2]) if rect_arr.size() > 2 else 1,
				int(rect_arr[3]) if rect_arr.size() > 3 else 1
			)
			var tags: Array = []
			for t in d.get("tags", []):
				tags.append(String(t))
			regions.append({
				"id": String(d.get("id", "region_%d" % regions.size())),
				"rect": rect,
				"tags": tags,
			})


func _parse_entities(source: Dictionary) -> void:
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
				"hp": int(d.get("hp", 0)),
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
				"checkpoints": _parse_checkpoints(d.get("checkpoints", [])),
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
	_parse_regions(source.get("regions", []))
	_rebuild_indexes()
	_ensure_spawn_rallies()


func _parse_checkpoints(raw_value: Variant) -> Array:
	var result: Array = []
	if not (raw_value is Array):
		return result
	for raw in raw_value:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = raw
		result.append({
			"pos": _read_pos(d),
			"radius": clampf(float(d.get("radius", 85.0)), 24.0, 260.0),
		})
	return result


func _compile_layers_from_terrain_rows() -> void:
	var cols := _cols()
	var rows_count := _rows()
	var total := cols * rows_count
	ground_cells.resize(total)
	elevation_cells.resize(total)
	ramp_cells.resize(total)
	cover_cells.resize(total)
	dynamic_blocked.resize(total)
	ground_cells.fill(GROUND_OPEN)
	elevation_cells.fill(0)
	ramp_cells.fill(0)
	cover_cells.fill(COVER_NONE)
	dynamic_blocked.fill(0)
	for y in range(mini(rows_count, terrain_rows.size())):
		var row := String(terrain_rows[y])
		for x in range(mini(cols, row.length())):
			var idx := y * cols + x
			var ch := row.substr(x, 1)
			match ch:
				".": ground_cells[idx] = GROUND_ROAD
				"s": ground_cells[idx] = GROUND_SWAMP
				"~": ground_cells[idx] = GROUND_WATER
				"b": ground_cells[idx] = GROUND_BRIDGE
				"t": ground_cells[idx] = GROUND_TIDAL_SHOAL
				"h": elevation_cells[idx] = 1
				"g": cover_cells[idx] = COVER_GRASS
				"f": cover_cells[idx] = COVER_FOREST
				"#": cover_cells[idx] = COVER_DENSE_FOREST
				"r": cover_cells[idx] = COVER_ROCK
				_: ground_cells[idx] = GROUND_OPEN


func _composite_char(idx: int) -> String:
	var c := cover_cells[idx]
	if c == COVER_DENSE_FOREST:
		return "#"
	if c == COVER_ROCK:
		return "r"
	var g := ground_cells[idx]
	if g == GROUND_BRIDGE:
		return "b"
	if g == GROUND_WATER:
		return "~"
	if g == GROUND_ROAD:
		return "."
	if g == GROUND_SWAMP:
		return "s"
	if g == GROUND_TIDAL_SHOAL:
		return "t"
	if c == COVER_FOREST:
		return "f"
	if c == COVER_GRASS:
		return "g"
	if elevation_cells[idx] > 0:
		return "h"
	return ","


func _rasterize_splines() -> void:
	if splines.is_empty():
		return
	var cols := _cols()
	var rows_count := _rows()
	for spline in splines:
		var kind := String(spline.get("type", "road"))
		var half_w := float(spline.get("width", 40.0)) * 0.5
		var pts: Array = spline.get("points", [])
		for i in range(1, pts.size()):
			var a: Vector2 = pts[i - 1]
			var b: Vector2 = pts[i]
			var min_x := maxi(0, int(floor((minf(a.x, b.x) - half_w) / cell_size)))
			var max_x := mini(cols - 1, int(ceil((maxf(a.x, b.x) + half_w) / cell_size)))
			var min_y := maxi(0, int(floor((minf(a.y, b.y) - half_w) / cell_size)))
			var max_y := mini(rows_count - 1, int(ceil((maxf(a.y, b.y) + half_w) / cell_size)))
			for y in range(min_y, max_y + 1):
				for x in range(min_x, max_x + 1):
					var p := cell_center(Vector2i(x, y))
					var ab := b - a
					var denom := ab.length_squared()
					var t := 0.0 if denom <= 0.0001 else clampf((p - a).dot(ab) / denom, 0.0, 1.0)
					if p.distance_to(a + ab * t) > half_w:
						continue
					var idx := y * cols + x
					if kind == "road":
						ground_cells[idx] = GROUND_ROAD
						if cover_cells[idx] == COVER_DENSE_FOREST or cover_cells[idx] == COVER_ROCK:
							cover_cells[idx] = COVER_NONE
					elif kind == "river" and ground_cells[idx] != GROUND_BRIDGE:
						ground_cells[idx] = GROUND_WATER
					if y < terrain_rows.size():
						var row := String(terrain_rows[y])
						if x < row.length():
							terrain_rows[y] = row.substr(0, x) + _composite_char(idx) + row.substr(x + 1)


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


# --- indexing ----------------------------------------------------------------

func _rebuild_indexes() -> void:
	base_by_team.clear()
	base_node_by_team.clear()
	spawn_by_id.clear()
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
		if seen_teams.has(team) and version < 4:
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
		var base_match := false
		for candidate in bases:
			if String(candidate.get("id", "")) == base_id and int(candidate.get("team", -1)) == team:
				base_match = true
				break
		if not base_match:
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
	var seen_econ_ids := {}
	for region in regions:
		if String(region.get("type", "")) != "econ_node":
			continue
		var eid := String(region.get("id", ""))
		if eid == "" or seen_econ_ids.has(eid):
			errors.append("经济据点 id 为空或重复：%s" % eid)
		seen_econ_ids[eid] = true
		var kind := String(region.get("kind", ""))
		if not VALID_ECON_KINDS.has(kind):
			errors.append("经济据点 %s 类型无效：%s" % [eid, kind])
		var ex := float(region.get("x", -1.0))
		var ey := float(region.get("y", -1.0))
		if ex < 0.0 or ey < 0.0 or ex >= world_width or ey >= world_height:
			errors.append("经济据点 %s 超出世界边界" % eid)
		if float(region.get("radius", 0.0)) < 16.0:
			errors.append("经济据点 %s 半径无效（需 >=16）" % eid)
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
		for cp in spawn.get("checkpoints", []):
			var cp_pos: Vector2 = cp.get("pos", Vector2.ZERO)
			var cp_radius := float(cp.get("radius", 85.0))
			var center_cell := world_to_cell(cp_pos)
			var r_cells := maxi(1, int(ceil(cp_radius / maxf(1.0, cell_size))))
			var found_reachable := false
			for cy in range(maxi(0, center_cell.y - r_cells), mini(_rows(), center_cell.y + r_cells + 1)):
				for cx in range(maxi(0, center_cell.x - r_cells), mini(_cols(), center_cell.x + r_cells + 1)):
					if cell_center(Vector2i(cx, cy)).distance_to(cp_pos) <= cp_radius and reachable.has(cy * _cols() + cx):
						found_reachable = true
						break
				if found_reachable:
					break
			if not found_reachable:
				errors.append("出生口 %s 的检查点不可达" % String(spawn.get("id", "")))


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


func ground_at_cell(cell: Vector2i) -> int:
	if not _cell_in_bounds(cell) or ground_cells.is_empty():
		return GROUND_OPEN
	return int(ground_cells[cell.y * _cols() + cell.x])


func elevation_at_cell(cell: Vector2i) -> int:
	if not _cell_in_bounds(cell) or elevation_cells.is_empty():
		return 0
	return int(elevation_cells[cell.y * _cols() + cell.x])


func elevation_at_world(pos: Vector2) -> int:
	return elevation_at_cell(world_to_cell(pos))


func is_ramp_cell(cell: Vector2i) -> bool:
	if not _cell_in_bounds(cell) or ramp_cells.is_empty():
		return false
	return ramp_cells[cell.y * _cols() + cell.x] != 0


func cover_at_cell(cell: Vector2i) -> int:
	if not _cell_in_bounds(cell) or cover_cells.is_empty():
		return COVER_NONE
	return int(cover_cells[cell.y * _cols() + cell.x])


func can_step_elevation(from_cell: Vector2i, to_cell: Vector2i) -> bool:
	if version < 4:
		return true
	var ea := elevation_at_cell(from_cell)
	var eb := elevation_at_cell(to_cell)
	if ea == eb:
		return true
	return is_ramp_cell(from_cell) or is_ramp_cell(to_cell)


func set_dynamic_blocked(cell: Vector2i, blocked: bool) -> void:
	if not _cell_in_bounds(cell) or dynamic_blocked.is_empty():
		return
	dynamic_blocked[cell.y * _cols() + cell.x] = 1 if blocked else 0


func is_dynamic_blocked(cell: Vector2i) -> bool:
	if not _cell_in_bounds(cell) or dynamic_blocked.is_empty():
		return false
	return dynamic_blocked[cell.y * _cols() + cell.x] != 0


func region_tags_at_world(pos: Vector2) -> Array:
	var cell := world_to_cell(pos)
	var out: Array = []
	for region in regions:
		if String(region.get("type", "")) == "econ_node":
			continue
		var rect: Rect2i = region.get("rect", Rect2i())
		if rect.has_point(cell):
			for tag in region.get("tags", []):
				if not out.has(String(tag)):
					out.append(String(tag))
	return out


func econ_nodes() -> Array:
	var out: Array = []
	for region in regions:
		if String(region.get("type", "")) == "econ_node":
			out.append(region)
	return out


func tidal_shoal_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var rows_count := _rows()
	var cols := _cols()
	for y in range(mini(rows_count, terrain_rows.size())):
		var row := String(terrain_rows[y])
		for x in range(mini(cols, row.length())):
			if row.substr(x, 1) == "t":
				out.append(Vector2i(x, y))
	return out


func _serialize_regions() -> Array:
	var regions_out: Array = []
	for region in regions:
		if String(region.get("type", "")) == "econ_node":
			var wps_out: Array = []
			for wp in region.get("waypoints", []):
				var wpv: Vector2 = wp if wp is Vector2 else _read_pos_value(wp)
				wps_out.append([wpv.x, wpv.y])
			var item := {
				"id": String(region.get("id", "")),
				"type": "econ_node",
				"kind": String(region.get("kind", "star_lighthouse")),
				"name_cn": String(region.get("name_cn", "")),
				"x": float(region.get("x", 0.0)),
				"y": float(region.get("y", 0.0)),
				"radius": float(region.get("radius", 64.0)),
				"owner": String(region.get("owner", "neutral")),
				"capture_time": float(region.get("capture_time", 4.0)),
				"income_per_sec": float(region.get("income_per_sec", 0.0)),
				"reveal_radius": float(region.get("reveal_radius", 0.0)),
				"payout_gold": float(region.get("payout_gold", 0.0)),
				"payout_interval": float(region.get("payout_interval", 0.0)),
				"cost_discount": float(region.get("cost_discount", 0.0)),
				"reward_fame": int(region.get("reward_fame", 0)),
				"story_cue_capture": String(region.get("story_cue_capture", "")),
				"story_cue_lost": String(region.get("story_cue_lost", "")),
			}
			if not wps_out.is_empty():
				item["waypoints"] = wps_out
			regions_out.append(item)
		else:
			var rect: Rect2i = region.get("rect", Rect2i())
			regions_out.append({
				"id": String(region.get("id", "")),
				"rect": [rect.position.x, rect.position.y, rect.size.x, rect.size.y],
				"tags": (region.get("tags", []) as Array).duplicate(),
			})
	return regions_out


func bases_for_team(team: int) -> Array:
	var result: Array = []
	for b in bases:
		if int(b.get("team", -1)) == team:
			result.append(b)
	return result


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


func spawn_checkpoints(spawn_id: String) -> Array:
	return spawn(spawn_id).get("checkpoints", [])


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
		var cps: Array = spawn_data.get("checkpoints", [])
		if not cps.is_empty():
			var cps_out: Array = []
			for cp in cps:
				var cp_pos: Vector2 = cp.get("pos", Vector2.ZERO)
				cps_out.append({"pos": [cp_pos.x, cp_pos.y], "radius": float(cp.get("radius", 85.0))})
			entry["checkpoints"] = cps_out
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
	if version >= 4:
		var g_out: Array = []
		var e_out: Array = []
		var c_out: Array = []
		var cols := _cols()
		var rows_count := _rows()
		for y in range(rows_count):
			var gs := ""
			var es := ""
			var cs := ""
			for x in range(cols):
				var idx := y * cols + x
				match ground_cells[idx]:
					GROUND_ROAD: gs += "."
					GROUND_SWAMP: gs += "s"
					GROUND_WATER: gs += "~"
					GROUND_BRIDGE: gs += "b"
					GROUND_TIDAL_SHOAL: gs += "t"
					_: gs += ","
				es += "r" if ramp_cells[idx] != 0 else str(elevation_cells[idx])
				match cover_cells[idx]:
					COVER_GRASS: cs += "g"
					COVER_FOREST: cs += "f"
					COVER_DENSE_FOREST: cs += "#"
					COVER_ROCK: cs += "r"
					_: cs += "."
			g_out.append(gs)
			e_out.append(es)
			c_out.append(cs)
		var splines_out: Array = []
		for spline in splines:
			var pts_out: Array = []
			for pt in spline.get("points", []):
				pts_out.append([pt.x, pt.y])
			splines_out.append({
				"id": String(spline.get("id", "")),
				"type": String(spline.get("type", "road")),
				"width": float(spline.get("width", 40.0)),
				"points": pts_out,
			})
		var regions_out := _serialize_regions()
		var out_v4 := {
			"version": 4,
			"id": id,
			"name": name,
			"name_cn": name_cn,
			"world": {"width": world_width, "height": world_height, "cell": cell_size},
			"grid": {"ground": g_out, "elevation": e_out, "cover": c_out},
			"splines": splines_out,
			"regions": regions_out,
			"bases": bases_out,
			"spawns": spawns_out,
			"props": props_out,
		}
		if atmosphere != "":
			out_v4["atmosphere"] = atmosphere
		return out_v4
	var out_v3 := {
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
	if not regions.is_empty():
		out_v3["regions"] = _serialize_regions()
	if atmosphere != "":
		out_v3["atmosphere"] = atmosphere
	return out_v3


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
		var snap_spawn := {
			"id": String(spawn_data.get("id", "")),
			"team": int(spawn_data.get("team", 0)),
			"base": String(spawn_data.get("base", "")),
			"pos": [pos.x, pos.y],
			"rally": [rally.x, rally.y],
			"name_cn": String(spawn_data.get("name_cn", spawn_data.get("name", ""))),
		}
		var cps_raw: Array = spawn_data.get("checkpoints", [])
		if not cps_raw.is_empty():
			var cps_snap: Array = []
			for cp in cps_raw:
				var cp_pos: Vector2 = cp.get("pos", Vector2.ZERO)
				cps_snap.append({"pos": [cp_pos.x, cp_pos.y], "radius": float(cp.get("radius", 85.0))})
			snap_spawn["checkpoints"] = cps_snap
		spawns_out.append(snap_spawn)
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
	var splines_snap: Array = []
	for spline in splines:
		var pts_snap: Array = []
		for pt in spline.get("points", []):
			pts_snap.append([pt.x, pt.y])
		splines_snap.append({
			"id": String(spline.get("id", "")),
			"type": String(spline.get("type", "road")),
			"width": float(spline.get("width", 40.0)),
			"points": pts_snap,
		})
	return {
		"id": id,
		"version": version,
		"name": name,
		"name_cn": name_cn,
		"atmosphere": atmosphere,
		"world_width": world_width,
		"world_height": world_height,
		"cell_size": cell_size,
		"grid_cols": _cols(),
		"grid_rows": _rows(),
		"terrain_rows": terrain_rows.duplicate(),
		"terrain_defs": terrain_defs.as_array(),
		"elevation_cells": elevation_cells.duplicate(),
		"ramp_cells": ramp_cells.duplicate(),
		"splines": splines_snap,
		"bases": bases_out,
		"spawns": spawns_out,
		"props": props_out,
		"regions": _serialize_regions(),
		"econ_nodes": _serialize_regions().filter(func(r: Dictionary) -> bool: return String(r.get("type", "")) == "econ_node"),
		"has_tidal_shoal": not tidal_shoal_cells().is_empty(),
		"nodes": [],
		"edges": [],
	}
