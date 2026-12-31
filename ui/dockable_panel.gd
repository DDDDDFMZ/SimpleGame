class_name DockablePanel
extends Control

## Movable, dockable, collapsible HUD panel with independent interior opacity.
## Visual stack keeps forged-iron 9-slice rims & gold rivets strictly opaque (alpha 1.0)
## while the backing ColorRect scales smoothly with the user's HUD opacity slider.

const AppThemeScript := preload("res://ui/theme/app_theme.gd")

signal layout_changed(panel_id: String, layout: Dictionary)

const DOCK_CYCLE := ["NE", "NW", "SW", "SE"]
const HEADER_H := 18.0
const COLLAPSED_H := 20.0
const DOCK_PAD := 6.0

var panel_id: String = ""
var dock_preset: String = "NE"
var collapsed: bool = false
var bg_opacity: float = 0.82
var expanded_size: Vector2 = Vector2(180.0, 120.0)
var clamp_bounds: Rect2 = Rect2(0.0, 0.0, 640.0, 360.0)

var body: VBoxContainer
var _bg: ColorRect
var _frame: Panel
var _title_bar: Control
var _icon_rect: TextureRect
var _title_lbl: Label
var _dock_btn: Button
var _collapse_btn: Button
var _use_capsule: bool = false

var _dragging: bool = false
var _drag_offset: Vector2 = Vector2.ZERO
var _drag_touch_id: int = -1


func _init(p_id: String = "", p_title: String = "", p_expanded_size: Vector2 = Vector2(180.0, 120.0), p_icon_index: int = -1, p_use_capsule: bool = false) -> void:
	panel_id = p_id
	expanded_size = p_expanded_size
	_use_capsule = p_use_capsule
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_STOP
	size = expanded_size

	_bg = ColorRect.new()
	_bg.color = Color(0.082, 0.071, 0.118, bg_opacity)
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)

	_frame = Panel.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.modulate = Color.WHITE
	var tex_path := AppThemeScript.HUD_CAPSULE_TEX if _use_capsule else AppThemeScript.HUD_PANEL_TEX
	var frame_sb := AppThemeScript.make_tex_style(tex_path, 6, 0.0, 0.0, 0.0, 0.0, false)
	if frame_sb != null:
		_frame.add_theme_stylebox_override("panel", frame_sb)
	else:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color(0, 0, 0, 0)
		flat.border_color = AppThemeScript.BORDER_MUTED
		flat.set_border_width_all(1)
		_frame.add_theme_stylebox_override("panel", flat)
	add_child(_frame)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 5)
	margin.add_theme_constant_override("margin_right", 5)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 3)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 2)
	root_box.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(root_box)

	_title_bar = HBoxContainer.new()
	_title_bar.custom_minimum_size = Vector2(0.0, HEADER_H - 2.0)
	_title_bar.mouse_filter = Control.MOUSE_FILTER_STOP
	(_title_bar as HBoxContainer).add_theme_constant_override("separation", 2)
	_title_bar.gui_input.connect(_on_title_gui_input)
	root_box.add_child(_title_bar)

	if p_icon_index >= 0:
		var icon_tex := AppThemeScript.make_hud_icon(p_icon_index)
		if icon_tex != null:
			_icon_rect = TextureRect.new()
			_icon_rect.texture = icon_tex
			_icon_rect.custom_minimum_size = Vector2(12.0, 12.0)
			_icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			_icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			_icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			_icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
			_title_bar.add_child(_icon_rect)

	_title_lbl = Label.new()
	_title_lbl.text = p_title
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.add_theme_font_size_override("font_size", 8)
	_title_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title_bar.add_child(_title_lbl)

	_dock_btn = _make_header_icon_btn(AppThemeScript.ICON_DOCK_PIN, "切换停靠角")
	_dock_btn.pressed.connect(func() -> void: cycle_dock(clamp_bounds))
	_title_bar.add_child(_dock_btn)

	_collapse_btn = _make_header_icon_btn(AppThemeScript.ICON_COLLAPSE, "折叠/展开")
	_collapse_btn.pressed.connect(func() -> void: set_collapsed(not collapsed, true))
	_title_bar.add_child(_collapse_btn)

	body = VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 2)
	body.mouse_filter = Control.MOUSE_FILTER_PASS
	root_box.add_child(body)


func _make_header_icon_btn(icon_idx: int, tip: String) -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(14.0, 14.0)
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = tip
	var empty := StyleBoxEmpty.new()
	var hover := StyleBoxFlat.new()
	hover.bg_color = Color(0.85, 0.64, 0.25, 0.25)
	hover.set_corner_radius_all(2)
	btn.add_theme_stylebox_override("normal", empty)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	btn.add_theme_stylebox_override("focus", empty)
	var icon_tex := AppThemeScript.make_hud_icon(icon_idx)
	if icon_tex != null:
		btn.icon = icon_tex
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = true
	else:
		btn.text = "o" if icon_idx == AppThemeScript.ICON_DOCK_PIN else "_"
	return btn


func set_title(text: String) -> void:
	if _title_lbl != null:
		_title_lbl.text = text


func set_expanded_size(sz: Vector2) -> void:
	expanded_size = Vector2(maxf(80.0, sz.x), maxf(COLLAPSED_H, sz.y))
	_apply_size()
	clamp_to_bounds(clamp_bounds)


func set_bg_opacity(alpha: float) -> void:
	bg_opacity = clampf(alpha, 0.45, 1.0)
	if _bg != null:
		_bg.color = Color(0.082, 0.071, 0.118, bg_opacity)
	if _frame != null:
		_frame.modulate = Color.WHITE


func set_collapsed(value: bool, emit_change: bool = true) -> void:
	collapsed = value
	if body != null:
		body.visible = not collapsed
	_apply_size()
	clamp_to_bounds(clamp_bounds)
	if emit_change:
		layout_changed.emit(panel_id, get_layout_dict())


func _apply_size() -> void:
	if collapsed:
		size = Vector2(expanded_size.x, COLLAPSED_H)
	else:
		size = expanded_size


func clamp_to_bounds(bounds: Rect2) -> void:
	clamp_bounds = bounds
	if bounds.size.x <= 0.0 or bounds.size.y <= 0.0:
		return
	var max_x := maxf(bounds.position.x, bounds.end.x - size.x)
	var max_y := maxf(bounds.position.y, bounds.end.y - size.y)
	position = Vector2(
		clampf(position.x, bounds.position.x, max_x),
		clampf(position.y, bounds.position.y, max_y)
	)


func apply_dock(preset: String, bounds: Rect2, emit_change: bool = true) -> void:
	clamp_bounds = bounds
	dock_preset = preset if preset in DOCK_CYCLE else "NE"
	var target := Vector2.ZERO
	match dock_preset:
		"NW":
			target = Vector2(bounds.position.x + DOCK_PAD, bounds.position.y + DOCK_PAD)
		"SW":
			target = Vector2(bounds.position.x + DOCK_PAD, bounds.end.y - size.y - DOCK_PAD)
		"SE":
			target = Vector2(bounds.end.x - size.x - DOCK_PAD, bounds.end.y - size.y - DOCK_PAD)
		_:
			target = Vector2(bounds.end.x - size.x - DOCK_PAD, bounds.position.y + DOCK_PAD)
	position = target
	clamp_to_bounds(bounds)
	if emit_change:
		layout_changed.emit(panel_id, get_layout_dict())


func cycle_dock(bounds: Rect2) -> void:
	var idx := DOCK_CYCLE.find(dock_preset)
	var next_preset: String = DOCK_CYCLE[0] if idx < 0 else DOCK_CYCLE[(idx + 1) % DOCK_CYCLE.size()]
	apply_dock(next_preset, bounds, true)


func apply_saved_layout(layout: Dictionary, default_pos: Vector2, bounds: Rect2) -> void:
	clamp_bounds = bounds
	if layout.is_empty():
		dock_preset = "custom"
		set_collapsed(false, false)
		position = default_pos
		clamp_to_bounds(bounds)
		return
	var want_collapsed := bool(layout.get("collapsed", false))
	set_collapsed(want_collapsed, false)
	var dock := String(layout.get("dock", "custom"))
	if dock in DOCK_CYCLE:
		apply_dock(dock, bounds, false)
	else:
		dock_preset = "custom"
		var pos_arr: Variant = layout.get("pos", [])
		if pos_arr is Array and (pos_arr as Array).size() >= 2:
			position = Vector2(float(pos_arr[0]), float(pos_arr[1]))
		else:
			position = default_pos
		clamp_to_bounds(bounds)


func get_layout_dict() -> Dictionary:
	return {
		"dock": dock_preset,
		"pos": [roundf(position.x), roundf(position.y)],
		"collapsed": collapsed,
	}


func _on_title_gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			_drag_offset = event.position
			_title_bar.accept_event()
		elif _dragging:
			_dragging = false
			dock_preset = "custom"
			clamp_to_bounds(clamp_bounds)
			layout_changed.emit(panel_id, get_layout_dict())
			_title_bar.accept_event()
	elif event is InputEventMouseMotion and _dragging:
		position += event.relative
		dock_preset = "custom"
		clamp_to_bounds(clamp_bounds)
		_title_bar.accept_event()
	elif event is InputEventScreenTouch:
		if event.pressed and _drag_touch_id < 0:
			_drag_touch_id = event.index
			_dragging = true
			_drag_offset = event.position
			_title_bar.accept_event()
		elif not event.pressed and event.index == _drag_touch_id:
			_drag_touch_id = -1
			_dragging = false
			dock_preset = "custom"
			clamp_to_bounds(clamp_bounds)
			layout_changed.emit(panel_id, get_layout_dict())
			_title_bar.accept_event()
	elif event is InputEventScreenDrag and event.index == _drag_touch_id and _dragging:
		position += event.relative
		dock_preset = "custom"
		clamp_to_bounds(clamp_bounds)
		_title_bar.accept_event()
