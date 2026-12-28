extends Control

const AppThemeScript := preload("res://ui/theme/app_theme.gd")
const TerrainDefsScript := preload("res://sim/terrain_defs.gd")
const MapRendererScript := preload("res://view/map_renderer.gd")

const VIEW_W := 640.0
const VIEW_H := 360.0
const TOP_H := 32.0
const WORLD_RECT := Rect2(0.0, TOP_H, 446.0, VIEW_H - TOP_H)
const PANEL_RECT := Rect2(448.0, TOP_H, 192.0, VIEW_H - TOP_H)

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

var _canvas_host: Control
var _map_renderer: Node2D
var _overlay: _MarkerOverlay
var _map_title_lbl: Label
var _status_lbl: Label
var _errors_box: VBoxContainer
var _levels_lbl: Label
var _brush_lbl: Label
var _palette_buttons: Dictionary = {}


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = AppThemeScript.get_theme()
	terrain_defs = TerrainDefsScript.new()
	palette = terrain_defs.as_array()
	_build_ui()
	_scan_maps()
	if not map_paths.is_empty():
		_load_map(String(map_paths[0]))


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = AppThemeScript.BG_DARK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	# World viewport clipping container hosting MapRenderer (TileMapLayer) + marker overlay
	_canvas_host = Control.new()
	_canvas_host.position = WORLD_RECT.position
	_canvas_host.size = WORLD_RECT.size
	_canvas_host.clip_contents = true
	_canvas_host.mouse_filter = Control.MOUSE_FILTER_STOP
	_canvas_host.gui_input.connect(_on_canvas_gui_input)
	add_child(_canvas_host)

	_map_renderer = MapRendererScript.new()
	_map_renderer.name = "EditorMapRenderer"
	_canvas_host.add_child(_map_renderer)

	_overlay = _MarkerOverlay.new()
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.editor = self
	_canvas_host.add_child(_overlay)

	# Top bar
	var header := PanelContainer.new()
	header.position = Vector2(0.0, 0.0)
	header.size = Vector2(VIEW_W, TOP_H)
	header.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(AppThemeScript.BG_HEADER, AppThemeScript.BORDER_MUTED, 1, 0))
	add_child(header)
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	header.add_child(hrow)
	var title := Label.new()
	title.text = "地图编辑器（调试）"
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	hrow.add_child(title)
	var hint := Label.new()
	hint.text = "左画 · 右擦 · 中拖平移 · 滚轮缩放 · 拖动基地/出生口"
	hint.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hrow.add_child(hint)
	_map_title_lbl = Label.new()
	_map_title_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BLUE)
	hrow.add_child(_map_title_lbl)

	# Right tool panel
	var panel := PanelContainer.new()
	panel.position = PANEL_RECT.position
	panel.size = PANEL_RECT.size
	panel.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(AppThemeScript.BG_PANEL, AppThemeScript.BORDER_MUTED, 1, 0))
	add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	panel.add_child(vbox)

	var pal_lbl := Label.new()
	pal_lbl.text = "地形调色板"
	pal_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	vbox.add_child(pal_lbl)

	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 3)
	grid.add_theme_constant_override("v_separation", 3)
	vbox.add_child(grid)
	for entry in palette:
		var ch := String(entry.get("char", "."))
		var btn := Button.new()
		btn.text = "%s [%s]" % [String(entry.get("name_cn", ch)), ch]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 18.0)
		btn.pressed.connect(func() -> void:
			selected_terrain = ch
			_refresh_palette()
		)
		grid.add_child(btn)
		_palette_buttons[ch] = btn

	var brow := HBoxContainer.new()
	brow.add_theme_constant_override("separation", 4)
	vbox.add_child(brow)
	_brush_lbl = Label.new()
	_brush_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	brow.add_child(_brush_lbl)
	var b_dec := Button.new()
	b_dec.text = "-"
	b_dec.custom_minimum_size = Vector2(22.0, 18.0)
	b_dec.pressed.connect(func() -> void:
		brush_size = maxi(1, brush_size - 1)
		_refresh_status()
	)
	brow.add_child(b_dec)
	var b_inc := Button.new()
	b_inc.text = "+"
	b_inc.custom_minimum_size = Vector2(22.0, 18.0)
	b_inc.pressed.connect(func() -> void:
		brush_size = mini(5, brush_size + 1)
		_refresh_status()
	)
	brow.add_child(b_inc)

	var actions := GridContainer.new()
	actions.columns = 2
	actions.add_theme_constant_override("h_separation", 4)
	actions.add_theme_constant_override("v_separation", 3)
	vbox.add_child(actions)
	for pair in [
		["保存 [F5]", _save_map],
		["校验 [F8]", _validate_map],
		["重载 [F9]", func() -> void: _load_map(map.source_path) if map != null else null],
		["切图 [Tab]", _next_map],
	]:
		var btn := Button.new()
		btn.text = pair[0]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 20.0)
		btn.pressed.connect(pair[1])
		actions.add_child(btn)

	_status_lbl = Label.new()
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	vbox.add_child(_status_lbl)

	var err_lbl := Label.new()
	err_lbl.text = "校验结果"
	err_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	vbox.add_child(err_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)
	_errors_box = VBoxContainer.new()
	_errors_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_errors_box)

	_levels_lbl = Label.new()
	_levels_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_levels_lbl.add_theme_font_size_override("font_size", 7)
	_levels_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	vbox.add_child(_levels_lbl)

	var back_btn := Button.new()
	back_btn.text = "返回委托 [Esc]"
	back_btn.custom_minimum_size = Vector2(0.0, 20.0)
	back_btn.pressed.connect(func() -> void: get_tree().change_scene_to_file("res://main/level_select.tscn"))
	vbox.add_child(back_btn)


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
	_map_renderer.load_map(map.to_snapshot())
	_sync_camera_transform()
	_validate_map()
	message = ""
	_refresh_palette()
	_refresh_status()


func _next_map() -> void:
	if map_paths.is_empty():
		return
	map_index = (map_index + 1) % map_paths.size()
	_load_map(String(map_paths[map_index]))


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


func _view_scale() -> float:
	if map == null:
		return 1.0
	return minf(WORLD_RECT.size.x / maxf(1.0, map.world_width), WORLD_RECT.size.y / maxf(1.0, map.world_height)) * view_zoom


func _sync_camera_transform() -> void:
	if _map_renderer == null or map == null:
		return
	var sc := _view_scale()
	var center := WORLD_RECT.size * 0.5
	_map_renderer.scale = Vector2(sc, sc)
	_map_renderer.position = center - view_center * sc
	_overlay.queue_redraw()


func _world_to_local(world: Vector2) -> Vector2:
	return WORLD_RECT.size * 0.5 + (world - view_center) * _view_scale()


func _local_to_world(local: Vector2) -> Vector2:
	return view_center + (local - WORLD_RECT.size * 0.5) / maxf(0.01, _view_scale())


func _set_cell(cell: Vector2i, ch: String) -> void:
	if map == null or cell.y < 0 or cell.y >= map.terrain_rows.size():
		return
	var row := String(map.terrain_rows[cell.y])
	if cell.x < 0 or cell.x >= row.length():
		return
	map.terrain_rows[cell.y] = row.substr(0, cell.x) + ch + row.substr(cell.x + 1)
	if _map_renderer != null:
		_map_renderer.set_cell_char(cell, ch)


func _paint_at(world: Vector2, ch: String) -> void:
	if map == null:
		return
	var center := map.world_to_cell(world)
	if center == last_paint_cell:
		return
	last_paint_cell = center
	var r := brush_size - 1
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			_set_cell(Vector2i(center.x + dx, center.y + dy), ch)


func _validate_map() -> void:
	validation_errors.clear()
	if map == null:
		return
	var copy := MapData.new()
	copy.set_terrain_defs(terrain_defs)
	copy.apply_dict(map.to_dict())
	validation_errors = copy.errors.duplicate()
	_refresh_errors()


func _save_map() -> void:
	if map == null or map.source_path == "":
		message = "无保存路径"
		_refresh_status()
		return
	_validate_map()
	if not validation_errors.is_empty():
		message = "校验未通过，未保存"
		_refresh_status()
		return
	var file := FileAccess.open(map.source_path, FileAccess.WRITE)
	if file == null:
		message = "无法写入文件"
		_refresh_status()
		return
	file.store_string(JSON.stringify(map.to_dict(), "\t"))
	file.close()
	message = "已保存：" + map.source_path.get_file()
	_refresh_status()


func _refresh_palette() -> void:
	for ch in _palette_buttons:
		var btn: Button = _palette_buttons[ch]
		btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(
			AppThemeScript.BG_BUTTON_ACTIVE if ch == selected_terrain else AppThemeScript.BG_BUTTON,
			AppThemeScript.BORDER_GOLD if ch == selected_terrain else AppThemeScript.BORDER_MUTED,
			2 if ch == selected_terrain else 1
		))


func _refresh_status() -> void:
	if _map_title_lbl != null and map != null:
		_map_title_lbl.text = "%s [Tab]" % map.name_cn
	if _brush_lbl != null:
		_brush_lbl.text = "画笔：%d 格" % brush_size
	if _status_lbl != null:
		_status_lbl.text = message
	if _levels_lbl != null:
		var names: Array = []
		for entry in levels:
			names.append(String(entry.get("name", "")))
		_levels_lbl.text = "关联关卡：" + ("、".join(PackedStringArray(names)) if not names.is_empty() else "无")


func _refresh_errors() -> void:
	if _errors_box == null:
		return
	for c in _errors_box.get_children():
		c.queue_free()
	if validation_errors.is_empty():
		var ok := Label.new()
		ok.text = "✓ 地图校验通过"
		ok.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
		_errors_box.add_child(ok)
	else:
		for err in validation_errors:
			var l := Label.new()
			l.text = "• " + String(err)
			l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			l.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
			_errors_box.add_child(l)


func _on_canvas_gui_input(event: InputEvent) -> void:
	if map == null:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			view_zoom = clampf(view_zoom + 0.15, 0.5, 4.0)
			_sync_camera_transform()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			view_zoom = clampf(view_zoom - 0.15, 0.5, 4.0)
			_sync_camera_transform()
		elif event.button_index == MOUSE_BUTTON_MIDDLE:
			panning = event.pressed
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				var world := _local_to_world(event.position)
				var marker := _hit_marker(world)
				if not marker.is_empty():
					drag_marker = marker
				else:
					painting = true
					last_paint_cell = Vector2i(-999, -999)
					_paint_at(world, selected_terrain)
			else:
				painting = false
				drag_marker = {}
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			erasing = event.pressed
			if erasing:
				last_paint_cell = Vector2i(-999, -999)
				_paint_at(_local_to_world(event.position), ",")
	elif event is InputEventMouseMotion:
		if panning:
			view_center -= event.relative / maxf(0.01, _view_scale())
			_sync_camera_transform()
		elif not drag_marker.is_empty():
			var wp := _local_to_world(event.position)
			wp.x = clampf(wp.x, 10.0, map.world_width - 10.0)
			wp.y = clampf(wp.y, 10.0, map.world_height - 10.0)
			var obj: Dictionary = drag_marker["ref"]
			obj[String(drag_marker["field"])] = wp
			_overlay.queue_redraw()
		elif painting:
			_paint_at(_local_to_world(event.position), selected_terrain)
		elif erasing:
			_paint_at(_local_to_world(event.position), ",")


func _hit_marker(world: Vector2) -> Dictionary:
	for b in map.bases:
		if world.distance_to(b.get("pos", Vector2.ZERO)) <= maxf(18.0, float(b.get("radius", 24.0))):
			return {"ref": b, "field": "pos"}
	for s in map.spawns:
		if world.distance_to(s.get("pos", Vector2.ZERO)) <= 16.0:
			return {"ref": s, "field": "pos"}
		if world.distance_to(s.get("rally", Vector2.ZERO)) <= 14.0:
			return {"ref": s, "field": "rally"}
	return {}


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_F5: _save_map()
		KEY_F8: _validate_map()
		KEY_F9:
			if map != null:
				_load_map(map.source_path)
		KEY_TAB: _next_map()
		KEY_ESCAPE:
			get_tree().change_scene_to_file("res://main/level_select.tscn")


class _MarkerOverlay extends Control:
	var editor: Control
	func _draw() -> void:
		if editor == null or editor.map == null:
			return
		var sc: float = editor._view_scale()
		for base in editor.map.bases:
			var p: Vector2 = editor._world_to_local(base.get("pos", Vector2.ZERO))
			var col := Color("#6FA8DC") if int(base.get("team", 0)) == 0 else Color("#E06666")
			draw_circle(p, float(base.get("radius", 24.0)) * sc, Color(col, 0.35))
			draw_circle(p, float(base.get("radius", 24.0)) * sc, col, false, 1.5)
		for spawn in editor.map.spawns:
			var p: Vector2 = editor._world_to_local(spawn.get("pos", Vector2.ZERO))
			var r: Vector2 = editor._world_to_local(spawn.get("rally", Vector2.ZERO))
			var col := Color("#6FA8DC") if int(spawn.get("team", 0)) == 0 else Color("#E06666")
			var prev_p := p
			var cps: Array = spawn.get("checkpoints", [])
			for cp in cps:
				var cp_pos: Vector2 = editor._world_to_local(cp.get("pos", Vector2.ZERO))
				var cp_rad := float(cp.get("radius", 85.0)) * sc
				draw_line(prev_p, cp_pos, Color("#E06666", 0.45), 1.0)
				draw_circle(cp_pos, cp_rad, Color("#E06666", 0.14))
				draw_circle(cp_pos, cp_rad, Color("#E06666", 0.55), false, 1.0)
				prev_p = cp_pos
			draw_line(p, r, Color(col, 0.5), 1.0)
			draw_circle(p, 4.0, col)
			draw_circle(r, 3.0, Color("#D9A441"), false, 1.0)
