extends Control

const VIEW_W := 640.0
const VIEW_H := 360.0
const TOP_H := 32.0
const WORLD_RECT := Rect2(0.0, TOP_H, 446.0, VIEW_H - TOP_H)
const PANEL_RECT := Rect2(448.0, TOP_H, 192.0, VIEW_H - TOP_H)
const TerrainDefsScript := preload("res://sim/terrain_defs.gd")
const PALETTE_COLS := 2
const PALETTE_ROW_H := 18.0

var font: Font
var map: MapData
var terrain_defs: RefCounted
var map_paths: Array = []
var map_index: int = 0
var levels: Array = []
var validation_errors: Array = []
var palette: Array = []
var selected_terrain: String = "."
var brush_size: int = 1
var view_zoom: float = 1.0
var view_center: Vector2 = Vector2(800, 450)
var painting: bool = false
var erasing: bool = false
var panning: bool = false
var drag_marker: Dictionary = {}
var last_paint_cell: Vector2i = Vector2i(-999, -999)
var message: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	font = system_font
	terrain_defs = TerrainDefsScript.new()
	palette = terrain_defs.as_array()
	_scan_maps()
	if not map_paths.is_empty():
		_load_map(String(map_paths[0]))
	queue_redraw()


func _scan_maps() -> void:
	map_paths.clear()
	var dir := DirAccess.open("res://data/maps")
	if dir != null:
		dir.list_dir_begin()
		var file := dir.get_next()
		while file != "":
			if not dir.current_is_dir() and file.ends_with(".json"):
				map_paths.append("res://data/maps/" + file)
			file = dir.get_next()
		dir.list_dir_end()
	map_paths.sort()
	if map_paths.is_empty():
		map_paths = ["res://data/maps/greyhaven_road.json", "res://data/maps/mistmarsh_road.json"]


func _load_map(path: String) -> void:
	map = MapData.load_file(path, terrain_defs)
	map_index = maxi(0, map_paths.find(path))
	view_zoom = 1.0
	view_center = Vector2(map.world_width, map.world_height) * 0.5
	validation_errors.clear()
	_find_levels()
	_validate_map()
	message = ""
	queue_redraw()


func _find_levels() -> void:
	levels.clear()
	if map == null or GameState.game_data == null:
		return
	var data := GameState.game_data
	for contract_id in data.campaign_order:
		var path := data.get_level_path(int(contract_id))
		var level: Dictionary = data.level_defs.get(path, {})
		if String(level.get("map", "")) == map.source_path:
			levels.append({"contract": int(contract_id), "endless": false, "name": String(level.get("name_cn", ""))})
	var endless: Dictionary = data.level_defs.get(data.endless_path, {})
	if String(endless.get("map", "")) == map.source_path:
		levels.append({"contract": 0, "endless": true, "name": "无尽悬赏"})


func _world_to_screen(world: Vector2) -> Vector2:
	var center := WORLD_RECT.position + WORLD_RECT.size * 0.5
	return center + (world - view_center) * _view_scale()


func _screen_to_world(screen: Vector2) -> Vector2:
	var center := WORLD_RECT.position + WORLD_RECT.size * 0.5
	return view_center + (screen - center) / _view_scale()


func _view_scale() -> float:
	var fit := minf(WORLD_RECT.size.x / maxf(1.0, map.world_width), WORLD_RECT.size.y / maxf(1.0, map.world_height))
	return fit * view_zoom


func _cell_rect(cell: Vector2i) -> Rect2:
	var top_left := _world_to_screen(Vector2(cell.x * map.cell_size, cell.y * map.cell_size))
	var size := map.cell_size * _view_scale()
	return Rect2(top_left, Vector2(size, size))


func _draw() -> void:
	if font == null:
		return
	draw_rect(Rect2(0, 0, VIEW_W, VIEW_H), Color("#15121E"))
	draw_rect(Rect2(0, 0, VIEW_W, TOP_H), Color("#0C0A12"))
	draw_string(font, Vector2(8, 20), "地图编辑器（调试）", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color("#E8D5A9"))
	draw_string(font, Vector2(172, 20), "地形画布 · 基地/出生口拖动 · 右键擦除 · 中键平移 · 滚轮缩放", HORIZONTAL_ALIGNMENT_LEFT, 450.0, 8, Color("#8A8498"))
	if map != null:
		draw_string(font, Vector2(454, 20), "%s [Tab]" % map.name_cn, HORIZONTAL_ALIGNMENT_LEFT, 178.0, 8, Color("#6FA8DC"))
	_draw_world()
	_draw_panel()


func _draw_world() -> void:
	draw_rect(WORLD_RECT, Color("#1E1A2B"))
	draw_rect(WORLD_RECT, Color("#3E3A4A"), false, 1.0)
	if map == null:
		return
	var scale_value := _view_scale()
	var cols: int = String(map.terrain_rows[0]).length() if not map.terrain_rows.is_empty() else 0
	var rows := map.terrain_rows.size()
	for y in range(rows):
		for x in range(cols):
			var rect := _cell_rect(Vector2i(x, y))
			if not WORLD_RECT.intersects(rect):
				continue
			var ch := String(map.terrain_rows[y]).substr(x, 1)
			var entry: Dictionary = terrain_defs.def_for_char(ch)
			draw_rect(rect, Color(String(entry.get("color", "#333333"))))
			if view_zoom >= 1.6 and scale_value >= 7.0:
				draw_rect(rect, Color(0, 0, 0, 0.18), false, 1.0)
	for prop in map.props:
		var pos := _world_to_screen(prop.get("pos", Vector2.ZERO))
		if WORLD_RECT.has_point(pos):
			draw_circle(pos, maxf(2.0, float(prop.get("radius", 8.0)) * scale_value), Color("#777064"))
	for base in map.bases:
		var pos := _world_to_screen(base.get("pos", Vector2.ZERO))
		var team := int(base.get("team", -1))
		var color := Color("#6FA8DC") if team == 0 else Color("#E06666")
		draw_circle(pos, maxf(4.0, float(base.get("radius", 30.0)) * scale_value), Color(color, 0.35))
		draw_circle(pos, maxf(4.0, float(base.get("radius", 30.0)) * scale_value), color, false, 2.0)
		draw_string(font, pos + Vector2(-24, -8), String(base.get("name_cn", "")), HORIZONTAL_ALIGNMENT_LEFT, 80.0, 7, color)
	for spawn in map.spawns:
		var pos := _world_to_screen(spawn.get("pos", Vector2.ZERO))
		var color := Color("#6FA8DC") if int(spawn.get("team", 0)) == 0 else Color("#E06666")
		draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -6), pos + Vector2(5, 4), pos + Vector2(-5, 4)]), color)
		var rally := _world_to_screen(spawn.get("rally", spawn.get("pos", Vector2.ZERO)))
		draw_line(pos, rally, Color(color, 0.5), 1.0)
		draw_circle(rally, 3.0, color, false, 1.0)
	draw_rect(WORLD_RECT, Color("#3E3A4A"), false, 1.0)


func _draw_panel() -> void:
	draw_rect(PANEL_RECT, Color("#0C0A12"))
	draw_line(Vector2(PANEL_RECT.position.x, PANEL_RECT.position.y), Vector2(PANEL_RECT.position.x, PANEL_RECT.end.y), Color("#3E3A4A"), 1.0)
	if map == null:
		return
	var x := PANEL_RECT.position.x + 8.0
	draw_string(font, Vector2(x, 48), "地形调色板", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color("#D9A441"))
	for i in range(palette.size()):
		var entry: Dictionary = palette[i]
		var col := i % PALETTE_COLS
		var row := int(i / PALETTE_COLS)
		var rect := Rect2(x + col * 90.0, 56.0 + row * PALETTE_ROW_H, 86.0, 16.0)
		var selected := String(entry.get("char", "")) == selected_terrain
		draw_rect(rect, Color("#2E2A3D") if selected else Color("#1A1724"))
		draw_rect(rect, Color("#E8D5A9") if selected else Color("#4A4658"), false, 1.0 if not selected else 2.0)
		draw_rect(Rect2(rect.position + Vector2(4, 4), Vector2(8, 8)), Color(String(entry.get("color", "#333333"))))
		draw_string(font, rect.position + Vector2(16, 12), "%s %s" % [String(entry.get("char", "")), String(entry.get("name_cn", ""))], HORIZONTAL_ALIGNMENT_LEFT, 68.0, 7, Color("#E8D5A9"))
	draw_string(font, Vector2(x, 172), "笔刷 [ ]：%d   地形：%s" % [brush_size, String(terrain_defs.name_for_char(selected_terrain))], HORIZONTAL_ALIGNMENT_LEFT, 178.0, 7, Color("#B8B0C8"))
	draw_string(font, Vector2(x, 188), "F5 保存  F8 校验  F9 重载  Tab 切图  Esc 返回", HORIZONTAL_ALIGNMENT_LEFT, 178.0, 7, Color("#8A8498"))
	draw_string(font, Vector2(x, 204), "左键画 / 拖基地或出生口；右键擦除；中键平移", HORIZONTAL_ALIGNMENT_LEFT, 178.0, 7, Color("#8A8498"))
	draw_string(font, Vector2(x, 218), "选中：%s" % _selection_text(), HORIZONTAL_ALIGNMENT_LEFT, 178.0, 7, Color("#D9A441"))
	draw_string(font, Vector2(x, 236), "基地：%d  出生口：%d  道具：%d" % [map.bases.size(), map.spawns.size(), map.props.size()], HORIZONTAL_ALIGNMENT_LEFT, 178.0, 7, Color("#B8B0C8"))
	if levels.is_empty():
		draw_string(font, Vector2(x, 252), "引用：无", HORIZONTAL_ALIGNMENT_LEFT, 178.0, 7, Color("#8A8498"))
	else:
		var names: Array = []
		for level in levels:
			names.append("无尽" if bool(level.get("endless", false)) else "节点%d" % int(level.get("contract", 0)))
		draw_string(font, Vector2(x, 252), "引用：%s" % "、".join(PackedStringArray(names)), HORIZONTAL_ALIGNMENT_LEFT, 178.0, 7, Color("#8A8498"))
	var error_count := validation_errors.size()
	draw_string(font, Vector2(x, 272), "校验：%s" % ("通过" if error_count == 0 else "%d 个错误" % error_count), HORIZONTAL_ALIGNMENT_LEFT, 178.0, 8, Color("#8FD3C7") if error_count == 0 else Color("#E06666"))
	for i in range(mini(error_count, 3)):
		draw_string(font, Vector2(x, 286 + i * 11), String(validation_errors[i]), HORIZONTAL_ALIGNMENT_LEFT, 178.0, 6, Color("#E06666"))
	if message != "":
		draw_string(font, Vector2(x, 326), message, HORIZONTAL_ALIGNMENT_LEFT, 178.0, 7, Color("#D9A441"))


func _selection_text() -> String:
	if drag_marker.is_empty():
		return "无"
	return "%s: %s" % [String(drag_marker.get("kind", "")), String(drag_marker.get("id", ""))]


func _gui_input(event: InputEvent) -> void:
	if map == null:
		return
	if event is InputEventMouseButton:
		var pos: Vector2 = event.position
		if event.button_index == MOUSE_BUTTON_WHEEL_UP or event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if WORLD_RECT.has_point(pos):
				var before := _screen_to_world(pos)
				view_zoom = clampf(view_zoom * (1.15 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 0.87), 0.5, 4.0)
				var after := _screen_to_world(pos)
				view_center += before - after
				queue_redraw()
			accept_event()
			return
		if event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = event.pressed
			accept_event()
			return
		if not WORLD_RECT.has_point(pos):
			if event.pressed and _palette_click(pos):
				accept_event()
			return
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var marker := _marker_at(pos)
				if not marker.is_empty():
					drag_marker = marker
					painting = false
				else:
					drag_marker = {}
					painting = true
					erasing = false
					_paint_at(pos, selected_terrain)
			else:
				painting = false
				last_paint_cell = Vector2i(-999, -999)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				painting = true
				erasing = true
				_paint_at(pos, ",")
			else:
				painting = false
			accept_event()
	elif event is InputEventMouseMotion:
		var pos: Vector2 = event.position
		if panning:
			view_center -= event.relative / _view_scale()
			queue_redraw()
		elif not drag_marker.is_empty() and (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_drag_marker_to(pos)
		elif painting and WORLD_RECT.has_point(pos):
			_paint_at(pos, "," if erasing else selected_terrain)
		accept_event()


func _palette_click(pos: Vector2) -> bool:
	for i in range(palette.size()):
		var col := i % PALETTE_COLS
		var row := int(i / PALETTE_COLS)
		var rect := Rect2(PANEL_RECT.position.x + 8.0 + col * 90.0, 56.0 + row * PALETTE_ROW_H, 86.0, 16.0)
		if rect.has_point(pos):
			selected_terrain = String((palette[i] as Dictionary).get("char", "."))
			queue_redraw()
			return true
	return false


func _paint_at(screen: Vector2, ch: String) -> void:
	var cell := _screen_to_cell(screen)
	if not _cell_in_bounds(cell):
		return
	if cell == last_paint_cell:
		return
	last_paint_cell = cell
	for yy in range(cell.y - brush_size + 1, cell.y + 1):
		for xx in range(cell.x - brush_size + 1, cell.x + 1):
			_set_cell(Vector2i(xx, yy), ch)
	validation_errors.clear()
	queue_redraw()


func _drag_marker_to(screen: Vector2) -> void:
	var world := _screen_to_world(screen)
	world.x = clampf(world.x, 0.0, map.world_width)
	world.y = clampf(world.y, 0.0, map.world_height)
	var kind := String(drag_marker.get("kind", ""))
	var id := String(drag_marker.get("id", ""))
	if kind == "base":
		var base := map.base_by_id(id)
		if not base.is_empty():
			base["pos"] = world
	elif kind == "spawn":
		var spawn: Dictionary = map.spawn_by_id.get(id, {})
		if not spawn.is_empty():
			var delta: Vector2 = world - spawn.get("pos", Vector2.ZERO)
			spawn["pos"] = world
			spawn["rally"] = spawn.get("rally", world) + delta
	queue_redraw()


func _marker_at(screen: Vector2) -> Dictionary:
	for base in map.bases:
		if _world_to_screen(base.get("pos", Vector2.ZERO)).distance_to(screen) <= 10.0:
			return {"kind": "base", "id": String(base.get("id", ""))}
	for spawn in map.spawns:
		if _world_to_screen(spawn.get("pos", Vector2.ZERO)).distance_to(screen) <= 9.0:
			return {"kind": "spawn", "id": String(spawn.get("id", ""))}
	return {}


func _screen_to_cell(screen: Vector2) -> Vector2i:
	var world := _screen_to_world(screen)
	return Vector2i(int(floor(world.x / map.cell_size)), int(floor(world.y / map.cell_size)))


func _cell_in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.y < map.terrain_rows.size() and cell.x < String(map.terrain_rows[cell.y]).length()


func _set_cell(cell: Vector2i, ch: String) -> void:
	if not _cell_in_bounds(cell):
		return
	var row := String(map.terrain_rows[cell.y])
	map.terrain_rows[cell.y] = row.substr(0, cell.x) + ch + row.substr(cell.x + 1)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9, KEY_0:
			var index := 9 if event.keycode == KEY_0 else int(event.keycode - KEY_1)
			if index < palette.size():
				selected_terrain = String((palette[index] as Dictionary).get("char", "."))
				queue_redraw()
			get_viewport().set_input_as_handled()
		KEY_BRACKETLEFT:
			brush_size = maxi(1, brush_size - 1)
			queue_redraw()
		KEY_BRACKETRIGHT:
			brush_size = mini(8, brush_size + 1)
			queue_redraw()
		KEY_F5:
			_save_map()
		KEY_F8:
			_validate_map()
			message = "校验通过" if validation_errors.is_empty() else "校验失败"
			queue_redraw()
		KEY_F9:
			_load_map(map.source_path)
		KEY_TAB:
			if not map_paths.is_empty():
				map_index = posmod(map_index + 1, map_paths.size())
				_load_map(String(map_paths[map_index]))
		KEY_ESCAPE:
			get_tree().change_scene_to_file("res://main/level_select.tscn")
		KEY_P:
			_toggle_prop_at_mouse()
	if get_viewport().is_input_handled():
		return


func _toggle_prop_at_mouse() -> void:
	var screen := get_viewport().get_mouse_position()
	var cell := _screen_to_cell(screen)
	if not _cell_in_bounds(cell):
		return
	var center := Vector2((cell.x + 0.5) * map.cell_size, (cell.y + 0.5) * map.cell_size)
	for i in range(map.props.size()):
		if (map.props[i] as Dictionary).get("pos", Vector2.ZERO).distance_to(center) < map.cell_size:
			map.props.remove_at(i)
			queue_redraw()
			return
	map.props.append({"id": "prop_%d" % map.props.size(), "type": "rock", "pos": center, "radius": 8.0, "blocking": false})
	queue_redraw()


func _validate_map() -> bool:
	validation_errors.clear()
	if map == null:
		validation_errors.append("没有地图")
		return false
	var copy := MapData.new()
	copy.set_terrain_defs(terrain_defs)
	copy.apply_dict(map.to_dict())
	for e in copy.errors:
		validation_errors.append(String(e))
	return validation_errors.is_empty()


func _save_map() -> void:
	if not _validate_map():
		message = "校验失败，未保存"
		queue_redraw()
		return
	var text := JSON.stringify(map.to_dict(), "\t") + "\n"
	var target := map.source_path
	var file := FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		var dir := DirAccess.open("user://")
		if dir != null and not dir.dir_exists("maps"):
			dir.make_dir("maps")
		target = "user://maps/%s" % map.source_path.get_file()
		file = FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		message = "无法写入"
		queue_redraw()
		return
	file.store_string(text)
	file.close()
	message = "已保存：%s" % target
	queue_redraw()
