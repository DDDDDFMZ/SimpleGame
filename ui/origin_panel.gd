class_name OriginPanel
extends Control

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const AppThemeScript := preload("res://ui/theme/app_theme.gd")

signal origin_selected(origin_id: String)
signal closed

var origin_ids: Array = []
var selected_index: int = 0
var allow_cancel: bool = false

var _panel: PanelContainer
var _rows_box: VBoxContainer
var _cancel_btn: Button
var _row_buttons: Array = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = AppThemeScript.get_theme()
	_build_ui()
	_relayout()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_relayout):
		get_viewport().size_changed.connect(_relayout)


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.02, 0.04, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.position = Vector2(64.0, 28.0)
	_panel.size = Vector2(512.0, 304.0)
	AppThemeScript.apply_panel_frame(_panel, AppThemeScript.BORDER_GOLD)
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_panel.add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 6)
	margin.add_child(root_box)

	var title := Label.new()
	title.text = "选择你的旧职"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	root_box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "旧职决定开局协会与第一笔人脉；其他协会仍可在局内建交。"
	subtitle.add_theme_font_size_override("font_size", 8)
	subtitle.add_theme_color_override("font_color", AppThemeScript.TEXT_BODY)
	root_box.add_child(subtitle)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_box.add_child(scroll)
	_rows_box = VBoxContainer.new()
	_rows_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rows_box.add_theme_constant_override("separation", 6)
	scroll.add_child(_rows_box)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	root_box.add_child(actions)

	var confirm_btn := Button.new()
	confirm_btn.text = "确认"
	confirm_btn.custom_minimum_size = Vector2(110.0, 24.0)
	confirm_btn.pressed.connect(_confirm)
	actions.add_child(confirm_btn)

	_cancel_btn = Button.new()
	_cancel_btn.text = "取消"
	_cancel_btn.custom_minimum_size = Vector2(110.0, 24.0)
	_cancel_btn.pressed.connect(close)
	actions.add_child(_cancel_btn)


func open(current_id: String = "", p_allow_cancel: bool = false) -> void:
	origin_ids = []
	var data := GameState.game_data
	if data != null:
		origin_ids = data.origin_order.duplicate()
	selected_index = 0
	for i in range(origin_ids.size()):
		if String(origin_ids[i]) == current_id:
			selected_index = i
			break
	if current_id == "" and data != null:
		for i in range(origin_ids.size()):
			var def: Dictionary = data.origin_defs.get(String(origin_ids[i]), {})
			if bool(def.get("recommended", false)):
				selected_index = i
				break
	allow_cancel = p_allow_cancel
	_cancel_btn.visible = allow_cancel
	_relayout()
	_rebuild_rows()
	visible = true


func _relayout() -> void:
	if _panel == null:
		return
	var vp := PlatformUIScript.viewport_size(self)
	var safe := PlatformUIScript.safe_margins(self)
	var avail_w := maxf(380.0, vp.x - float(safe["left"]) - float(safe["right"]) - 24.0)
	var avail_h := maxf(240.0, vp.y - float(safe["top"]) - float(safe["bottom"]) - 20.0)
	var w := minf(512.0, avail_w)
	var h := minf(304.0, avail_h)
	_panel.size = Vector2(w, h)
	_panel.position = Vector2(
		float(safe["left"]) + (vp.x - float(safe["left"]) - float(safe["right"]) - w) * 0.5,
		float(safe["top"]) + (vp.y - float(safe["top"]) - float(safe["bottom"]) - h) * 0.5
	)


func _rebuild_rows() -> void:
	for child in _rows_box.get_children():
		child.queue_free()
	_row_buttons.clear()
	var data := GameState.game_data
	for i in range(origin_ids.size()):
		var oid := String(origin_ids[i])
		var def: Dictionary = data.origin_defs.get(oid, {}) if data != null else {}
		var guild_id := String(def.get("starting_guild", ""))
		var guild_name := String(data.guild_defs.get(guild_id, {}).get("name_cn", guild_id)) if data != null else guild_id
		var rec := " [推荐]" if bool(def.get("recommended", false)) else ""
		var btn := Button.new()
		btn.custom_minimum_size = Vector2(0.0, 50.0)
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		btn.text = "%s%s  —  开局协会：%s\n%s" % [
			String(def.get("name_cn", oid)), rec, guild_name, String(def.get("description_cn", ""))
		]
		var idx := i
		btn.pressed.connect(func() -> void:
			selected_index = idx
			_play_ui("ui_click")
			_refresh_highlight()
		)
		_rows_box.add_child(btn)
		_row_buttons.append(btn)
	_refresh_highlight()


func _refresh_highlight() -> void:
	for i in range(_row_buttons.size()):
		var btn: Button = _row_buttons[i]
		var selected := i == selected_index
		var style := AppThemeScript.make_button_style(
			Color("#2E2A3D") if selected else AppThemeScript.BG_BUTTON,
			AppThemeScript.TEXT_GOLD if selected else AppThemeScript.BORDER_MUTED,
			2 if selected else 1
		)
		btn.add_theme_stylebox_override("normal", style)


func close() -> void:
	if not allow_cancel or not visible:
		return
	visible = false
	_play_ui("ui_panel_close")
	closed.emit()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_UP:
			selected_index = posmod(selected_index - 1, maxi(1, origin_ids.size()))
			_play_ui("ui_click")
			_refresh_highlight()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_DOWN:
			selected_index = posmod(selected_index + 1, maxi(1, origin_ids.size()))
			_play_ui("ui_click")
			_refresh_highlight()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			_confirm()
			get_viewport().set_input_as_handled()


func _confirm() -> void:
	if selected_index < 0 or selected_index >= origin_ids.size():
		return
	var origin_id := String(origin_ids[selected_index])
	visible = false
	_play_ui("contract_sign")
	origin_selected.emit(origin_id)


func _play_ui(sfx_id: String) -> void:
	var audio := get_node_or_null("/root/AudioService")
	if audio != null:
		audio.play_ui(sfx_id)
