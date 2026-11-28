class_name OriginPanel
extends Control

signal origin_selected(origin_id: String)
signal closed

const PANEL_RECT := Rect2(64.0, 28.0, 512.0, 304.0)
const ROW_X := 80.0
const ROW_Y := 78.0
const ROW_W := 480.0
const ROW_H := 50.0
const ROW_GAP := 8.0
const CONFIRM_RECT := Rect2(286.0, 296.0, 120.0, 22.0)
const CANCEL_RECT := Rect2(416.0, 296.0, 120.0, 22.0)

var font: Font
var origin_ids: Array = []
var selected_index: int = 0
var allow_cancel: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	font = system_font
	queue_redraw()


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
	if current_id == "" and GameState.game_data != null:
		for i in range(origin_ids.size()):
			var def: Dictionary = GameState.game_data.origin_defs.get(String(origin_ids[i]), {})
			if bool(def.get("recommended", false)):
				selected_index = i
				break
	allow_cancel = p_allow_cancel
	visible = true
	queue_redraw()


func close() -> void:
	if not allow_cancel or not visible:
		return
	visible = false
	closed.emit()
	queue_redraw()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_UP:
			selected_index = posmod(selected_index - 1, maxi(1, origin_ids.size()))
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_DOWN:
			selected_index = posmod(selected_index + 1, maxi(1, origin_ids.size()))
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			_confirm()
			get_viewport().set_input_as_handled()


func _gui_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	var pos: Vector2 = event.position
	for i in range(origin_ids.size()):
		if _row_rect(i).has_point(pos):
			selected_index = i
			queue_redraw()
			accept_event()
			return
	if CONFIRM_RECT.has_point(pos):
		_confirm()
		accept_event()
		return
	if allow_cancel and CANCEL_RECT.has_point(pos):
		close()
		accept_event()


func _confirm() -> void:
	if selected_index < 0 or selected_index >= origin_ids.size():
		return
	var origin_id := String(origin_ids[selected_index])
	visible = false
	origin_selected.emit(origin_id)
	queue_redraw()


func _row_rect(index: int) -> Rect2:
	return Rect2(ROW_X, ROW_Y + index * (ROW_H + ROW_GAP), ROW_W, ROW_H)


func _draw() -> void:
	if not visible:
		return
	draw_rect(Rect2(0.0, 0.0, 640.0, 360.0), Color(0.02, 0.02, 0.04, 0.78))
	draw_rect(PANEL_RECT, Color("#15121E"))
	draw_rect(PANEL_RECT, Color("#4A4658"), false, 1.0)
	draw_string(font, Vector2(PANEL_RECT.position.x + 16.0, PANEL_RECT.position.y + 24.0), "选择你的旧职", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color("#E8D5A9"))
	draw_string(font, Vector2(PANEL_RECT.position.x + 16.0, PANEL_RECT.position.y + 40.0), "旧职决定开局协会与第一笔人脉；其他协会仍可在局内建交。", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#B8B0C8"))

	var data := GameState.game_data
	for i in range(origin_ids.size()):
		var origin_id := String(origin_ids[i])
		var def: Dictionary = data.origin_defs.get(origin_id, {}) if data != null else {}
		var guild_id := String(def.get("starting_guild", ""))
		var guild_name := String(data.guild_defs.get(guild_id, {}).get("name_cn", guild_id)) if data != null else guild_id
		var rect := _row_rect(i)
		var selected := i == selected_index
		draw_rect(rect, Color("#252232") if not selected else Color("#2E2A3D"))
		draw_rect(rect, Color("#E8D5A9") if selected else Color("#4A4658"), false, 1.0 if not selected else 2.0)
		draw_string(font, Vector2(rect.position.x + 10.0, rect.position.y + 18.0), String(def.get("name_cn", origin_id)), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color("#E8D5A9"))
		draw_string(font, Vector2(rect.position.x + 10.0, rect.position.y + 35.0), "开局协会：%s" % guild_name, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#8FD3C7"))
		draw_string(font, Vector2(rect.position.x + 150.0, rect.position.y + 18.0), String(def.get("description_cn", "")), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#B8B0C8"))
		if bool(def.get("recommended", false)):
			draw_string(font, Vector2(rect.position.x + ROW_W - 40.0, rect.position.y + 18.0), "推荐", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#E8D5A9"))

	draw_rect(CONFIRM_RECT, Color("#3A3150"))
	draw_rect(CONFIRM_RECT, Color("#E8D5A9"), false, 1.0)
	_center_text_in("确认", CONFIRM_RECT, 9, Color("#E8D5A9"))
	if allow_cancel:
		draw_rect(CANCEL_RECT, Color("#252232"))
		draw_rect(CANCEL_RECT, Color("#4A4658"), false, 1.0)
		_center_text_in("取消", CANCEL_RECT, 9, Color("#B8B0C8"))


func _center_text_in(text: String, rect: Rect2, size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	draw_string(font, Vector2(rect.position.x + (rect.size.x - width) * 0.5, rect.position.y + rect.size.y * 0.5 + 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)
