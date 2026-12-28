class_name LegacyMapConverter
extends RefCounted

## Compiles legacy v1 (two-lane) and v2 (node/edge graph) map dictionaries
## into a v3 grid-terrain map dictionary so MapData stays focused on v3/v4.

const MIN_ROAD_WIDTH := 24.0
const MAX_ROAD_WIDTH := 200.0
const MIN_NODE_GAP := 20.0
const LEGACY_BASE_RADIUS := 30.0
const DEFAULT_CELL_SIZE := 20.0


static func compile_to_v3(source: Dictionary, world_width: float, world_height: float, cell_size: float) -> Dictionary:
	var ctx := {
		"world_width": world_width,
		"world_height": world_height,
		"cell_size": maxf(10.0, cell_size),
		"nodes": [],
		"edges": [],
		"spawns": [],
		"node_by_id": {},
		"edge_by_id": {},
		"spawn_by_id": {},
		"base_node_by_team": {},
		"bases": [],
		"terrain_rows": [],
		"errors": [],
	}
	if source.has("nodes") or source.has("edges"):
		_parse_graph(ctx, source)
	else:
		_compile_v1(ctx, source)
	_validate_graph(ctx)
	_refresh_bases_from_nodes(ctx)
	_compile_graph_to_grid(ctx)
	var bases_out: Array = []
	for base_data in ctx["bases"]:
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
	for spawn_data in ctx["spawns"]:
		var pos: Vector2 = spawn_data.get("pos", Vector2.ZERO)
		var rally: Vector2 = spawn_data.get("rally", pos)
		spawns_out.append({
			"id": String(spawn_data.get("id", "")),
			"team": int(spawn_data.get("team", 0)),
			"base": String(spawn_data.get("base", "")),
			"pos": [pos.x, pos.y],
			"rally": [rally.x, rally.y],
			"name": String(spawn_data.get("name", "")),
			"name_cn": String(spawn_data.get("name_cn", "")),
		})
	return {
		"dict": {
			"version": 3,
			"id": String(source.get("id", "untitled")),
			"name": String(source.get("name", source.get("id", "untitled"))),
			"name_cn": String(source.get("name_cn", source.get("name", source.get("id", "untitled")))),
			"world": {"width": world_width, "height": world_height, "cell": cell_size},
			"terrain": {"rows": ctx["terrain_rows"]},
			"bases": bases_out,
			"spawns": spawns_out,
			"props": [],
		},
		"errors": ctx["errors"],
	}


static func _cols(ctx: Dictionary) -> int:
	return maxi(1, int(round(float(ctx["world_width"]) / maxf(1.0, float(ctx["cell_size"])))))


static func _rows(ctx: Dictionary) -> int:
	return maxi(1, int(round(float(ctx["world_height"]) / maxf(1.0, float(ctx["cell_size"])))))


static func _read_pos(d: Dictionary) -> Vector2:
	if d.has("pos"):
		return _read_pos_value(d["pos"])
	return Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))


static func _read_pos_value(value: Variant) -> Vector2:
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	if value is Vector2:
		return value
	return Vector2.ZERO


static func _parse_graph(ctx: Dictionary, source: Dictionary) -> void:
	var errors: Array = ctx["errors"]
	var nodes: Array = ctx["nodes"]
	var edges: Array = ctx["edges"]
	var spawns: Array = ctx["spawns"]
	var node_by_id: Dictionary = ctx["node_by_id"]
	var edge_by_id: Dictionary = ctx["edge_by_id"]
	var spawn_by_id: Dictionary = ctx["spawn_by_id"]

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
			var edge := {
				"id": edge_id,
				"from": from_node,
				"to": to_node,
				"width": clampf(float(d.get("width", 80.0)), MIN_ROAD_WIDTH, MAX_ROAD_WIDTH),
				"capacity_override": int(d.get("capacity", 0)),
				"name": String(d.get("name", edge_id)),
				"name_cn": String(d.get("name_cn", d.get("name", edge_id))),
				"points": points,
				"length": _polyline_length(points),
			}
			edges.append(edge)
			edge_by_id[edge_id] = edge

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

	_rebuild_graph_indexes(ctx)
	_auto_spawn_if_needed(ctx)
	_rebuild_graph_indexes(ctx)


static func _auto_spawn_if_needed(ctx: Dictionary) -> void:
	var spawns: Array = ctx["spawns"]
	if not spawns.is_empty():
		return
	var base_node_by_team: Dictionary = ctx["base_node_by_team"]
	var edges: Array = ctx["edges"]
	var spawn_by_id: Dictionary = ctx["spawn_by_id"]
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


static func _compile_v1(ctx: Dictionary, source: Dictionary) -> void:
	var world_height := float(ctx["world_height"])
	var base0 := Vector2(80.0, world_height * 0.5)
	var base1 := Vector2(1520.0, world_height * 0.5)
	var raw_bases: Variant = source.get("bases", [])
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
	_add_node(ctx, "p_base", "base", 0, base0, "冒险者营地")
	_add_node(ctx, "e_base", "base", 1, base1, "敌方营地")
	var raw_routes: Variant = source.get("routes", [])
	if not (raw_routes is Array) or raw_routes.is_empty():
		_parse_v1_route(ctx, 0, 110.0, 80.0)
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
			_parse_v1_route(ctx, i, y, width)
	_rebuild_graph_indexes(ctx)


static func _parse_v1_route(ctx: Dictionary, index: int, lane_y: float, width: float) -> void:
	var node_by_id: Dictionary = ctx["node_by_id"]
	var base0: Vector2 = node_by_id["p_base"]["pos"]
	var base1: Vector2 = node_by_id["e_base"]["pos"]
	var p_lane := "p_lane%d" % index
	var e_lane := "e_lane%d" % index
	var lane_name := "第%d路" % (index + 1)
	_add_node(ctx, p_lane, "waypoint", -1, Vector2(base0.x + 12.0, lane_y), "我方%d路" % (index + 1))
	_add_node(ctx, e_lane, "waypoint", -1, Vector2(base1.x - 12.0, lane_y), "敌方%d路" % (index + 1))
	_add_edge(ctx, "lane_in_%d" % index, "p_base", p_lane, width, lane_name)
	_add_edge(ctx, "lane_%d" % index, p_lane, e_lane, width, lane_name)
	_add_edge(ctx, "lane_out_%d" % index, e_lane, "e_base", width, lane_name)
	_add_spawn(ctx, "north" if index == 0 else "lane_%d" % index, 0, "p_base", "lane_in_%d" % index, lane_name)
	_add_spawn(ctx, "enemy_north" if index == 0 else "enemy_lane_%d" % index, 1, "e_base", "lane_out_%d" % index, "敌方" + lane_name)


static func _add_node(ctx: Dictionary, node_id: String, node_type: String, team: int, pos: Vector2, display_name: String) -> void:
	var node := {"id": node_id, "type": node_type, "team": team, "pos": pos, "name": display_name, "name_cn": display_name}
	(ctx["nodes"] as Array).append(node)
	(ctx["node_by_id"] as Dictionary)[node_id] = node


static func _add_edge(ctx: Dictionary, edge_id: String, from_node: String, to_node: String, width: float, display_name: String) -> void:
	var node_by_id: Dictionary = ctx["node_by_id"]
	var points_out: Array = [node_by_id[from_node].get("pos", Vector2.ZERO), node_by_id[to_node].get("pos", Vector2.ZERO)]
	var edge := {"id": edge_id, "from": from_node, "to": to_node, "width": width, "name": display_name, "name_cn": display_name, "points": points_out, "length": _polyline_length(points_out)}
	(ctx["edges"] as Array).append(edge)
	(ctx["edge_by_id"] as Dictionary)[edge_id] = edge


static func _add_spawn(ctx: Dictionary, spawn_id: String, team: int, base_id: String, entry: String, display_name: String) -> void:
	var spawn := {"id": spawn_id, "team": team, "base": base_id, "entry": entry, "name": display_name, "name_cn": display_name}
	(ctx["spawns"] as Array).append(spawn)
	(ctx["spawn_by_id"] as Dictionary)[spawn_id] = spawn


static func _rebuild_graph_indexes(ctx: Dictionary) -> void:
	var node_by_id: Dictionary = ctx["node_by_id"]
	var edge_by_id: Dictionary = ctx["edge_by_id"]
	var spawn_by_id: Dictionary = ctx["spawn_by_id"]
	var base_node_by_team: Dictionary = ctx["base_node_by_team"]
	node_by_id.clear()
	edge_by_id.clear()
	spawn_by_id.clear()
	base_node_by_team.clear()
	for node in ctx["nodes"]:
		node_by_id[String(node.get("id", ""))] = node
		if String(node.get("type", "")) == "base":
			base_node_by_team[int(node.get("team", -1))] = node
	for edge in ctx["edges"]:
		edge_by_id[String(edge.get("id", ""))] = edge
		edge["length"] = _polyline_length(edge.get("points", []))
	for spawn in ctx["spawns"]:
		spawn_by_id[String(spawn.get("id", ""))] = spawn


static func _validate_graph(ctx: Dictionary) -> void:
	var errors: Array = ctx["errors"]
	var node_by_id: Dictionary = ctx["node_by_id"]
	var edge_by_id: Dictionary = ctx["edge_by_id"]
	var base_node_by_team: Dictionary = ctx["base_node_by_team"]
	var world_width := float(ctx["world_width"])
	var world_height := float(ctx["world_height"])
	if node_by_id.size() < 2:
		errors.append("地图至少需要两个基地节点")
	for team in [0, 1]:
		if not base_node_by_team.has(team):
			errors.append("缺少 team=%d 的基地节点" % team)
	for node in ctx["nodes"]:
		var pos: Vector2 = node.get("pos", Vector2.ZERO)
		if pos.x < 0.0 or pos.y < 0.0 or pos.x > world_width or pos.y > world_height:
			errors.append("节点 %s 超出世界边界" % String(node.get("id", "")))
	for edge in ctx["edges"]:
		if not node_by_id.has(String(edge.get("from", ""))) or not node_by_id.has(String(edge.get("to", ""))):
			errors.append("边 %s 端点不存在" % String(edge.get("id", "")))
		if float(edge.get("length", 0.0)) < MIN_NODE_GAP:
			errors.append("边 %s 太短" % String(edge.get("id", "")))
	for spawn in ctx["spawns"]:
		var entry := String(spawn.get("entry", ""))
		var base_id := String(spawn.get("base", ""))
		if not edge_by_id.has(entry):
			errors.append("出生口 %s 的 entry 边不存在" % String(spawn.get("id", "")))
		elif String(edge_by_id[entry].get("from", "")) != base_id and String(edge_by_id[entry].get("to", "")) != base_id:
			errors.append("出生口 %s 的 entry 不连接基地" % String(spawn.get("id", "")))


static func _refresh_bases_from_nodes(ctx: Dictionary) -> void:
	var bases: Array = ctx["bases"]
	var base_node_by_team: Dictionary = ctx["base_node_by_team"]
	bases.clear()
	for team in [0, 1]:
		var node: Dictionary = base_node_by_team.get(team, {})
		if node.is_empty():
			continue
		bases.append({
			"id": String(node.get("id", "")),
			"team": team,
			"pos": node.get("pos", Vector2.ZERO),
			"radius": LEGACY_BASE_RADIUS,
			"name": String(node.get("name", "")),
			"name_cn": String(node.get("name_cn", "")),
		})


static func _compile_graph_to_grid(ctx: Dictionary) -> void:
	var terrain_rows: Array = ctx["terrain_rows"]
	var cols := _cols(ctx)
	var rows_count := _rows(ctx)
	var cell_size := float(ctx["cell_size"])
	terrain_rows.clear()
	for _y in range(rows_count):
		terrain_rows.append("#".repeat(cols))
	var base_by_team := {}
	for base in ctx["bases"]:
		base_by_team[int(base.get("team", -1))] = base
		var pos: Vector2 = base.get("pos", Vector2.ZERO)
		var radius := float(base.get("radius", LEGACY_BASE_RADIUS))
		_rasterize_disk(ctx, pos, radius + cell_size * 0.35, ".")
	for edge in ctx["edges"]:
		var points: Array = edge.get("points", [])
		var width := float(edge.get("width", 80.0))
		for i in range(1, points.size()):
			_rasterize_segment(ctx, Vector2(points[i - 1]), Vector2(points[i]), width * 0.5 + cell_size * 0.35, ".")
	var edge_by_id: Dictionary = ctx["edge_by_id"]
	for spawn in ctx["spawns"]:
		var base_id := String(spawn.get("base", ""))
		var entry := String(spawn.get("entry", ""))
		var base_pos: Vector2 = base_by_team.get(int(spawn.get("team", 0)), {}).get("pos", Vector2.ZERO)
		var pos := base_pos
		var rally := base_pos
		var edge: Dictionary = edge_by_id.get(entry, {})
		if not edge.is_empty():
			var entry_len := float(edge.get("length", 0.0))
			pos = _point_on_edge_from(edge, base_id, minf(entry_len * 0.5, LEGACY_BASE_RADIUS + 18.0))
			rally = _point_on_edge_from(edge, base_id, minf(entry_len, LEGACY_BASE_RADIUS + 82.0))
		spawn["pos"] = pos
		spawn["rally"] = rally


static func _point_on_edge_from(edge: Dictionary, from_node: String, distance: float) -> Vector2:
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


static func _rasterize_disk(ctx: Dictionary, center: Vector2, radius: float, ch: String) -> void:
	var cell_size := float(ctx["cell_size"])
	var cols := _cols(ctx)
	var rows_count := _rows(ctx)
	var min_x := maxi(0, int(floor((center.x - radius) / cell_size)))
	var max_x := mini(cols - 1, int(ceil((center.x + radius) / cell_size)))
	var min_y := maxi(0, int(floor((center.y - radius) / cell_size)))
	var max_y := mini(rows_count - 1, int(ceil((center.y + radius) / cell_size)))
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var p := Vector2((float(x) + 0.5) * cell_size, (float(y) + 0.5) * cell_size)
			if p.distance_to(center) <= radius:
				_set_cell(ctx["terrain_rows"], x, y, ch)


static func _rasterize_segment(ctx: Dictionary, a: Vector2, b: Vector2, radius: float, ch: String) -> void:
	var cell_size := float(ctx["cell_size"])
	var cols := _cols(ctx)
	var rows_count := _rows(ctx)
	var min_x := maxi(0, int(floor((minf(a.x, b.x) - radius) / cell_size)))
	var max_x := mini(cols - 1, int(ceil((maxf(a.x, b.x) + radius) / cell_size)))
	var min_y := maxi(0, int(floor((minf(a.y, b.y) - radius) / cell_size)))
	var max_y := mini(rows_count - 1, int(ceil((maxf(a.y, b.y) + radius) / cell_size)))
	for y in range(min_y, max_y + 1):
		for x in range(min_x, max_x + 1):
			var p := Vector2((float(x) + 0.5) * cell_size, (float(y) + 0.5) * cell_size)
			if _point_segment_distance(p, a, b) <= radius:
				_set_cell(ctx["terrain_rows"], x, y, ch)


static func _point_segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var denom := ab.length_squared()
	if denom <= 0.0001:
		return p.distance_to(a)
	var t := clampf((p - a).dot(ab) / denom, 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _set_cell(terrain_rows: Array, x: int, y: int, ch: String) -> void:
	if x < 0 or y < 0 or y >= terrain_rows.size():
		return
	var row := String(terrain_rows[y])
	if x >= row.length():
		return
	terrain_rows[y] = row.substr(0, x) + ch + row.substr(x + 1)


static func _polyline_length(points: Array) -> float:
	var length := 0.0
	for i in range(1, points.size()):
		length += Vector2(points[i - 1]).distance_to(Vector2(points[i]))
	return maxf(0.001, length)
