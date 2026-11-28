class_name PatronPanel
extends Control

signal patron_selected(patron_id: String)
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
var faction_ids: Array = []
var selected_index: int = 0
var contract_id: int = 0
var allow_neutral: bool = true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	font = system_font
	queue_redraw()


func open(p_contract_id: int = 0, current_id: String = "", allowed_ids: Array = []) -> void:
	contract_id = p_contract_id
	faction_ids = []
	var data := GameState.game_data
	if data != null:
		for faction_id in data.faction_order:
			if allowed_ids.is_empty() or allowed_ids.has(faction_id):
				faction_ids.append(String(faction_id))
	allow_neutral = allowed_ids.is_empty()
	selected_index = faction_ids.size() if allow_neutral else 0
	if current_id != "":
		for i in range(faction_ids.size()):
			if String(faction_ids[i]) == current_id:
				selected_index = i
				break
	visible = true
	queue_redraw()


func close() -> void:
	if not visible:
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
			selected_index = posmod(selected_index - 1, maxi(1, _option_count()))
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_DOWN:
			selected_index = posmod(selected_index + 1, maxi(1, _option_count()))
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
	for i in range(_option_count()):
		if _row_rect(i).has_point(pos):
			selected_index = i
			queue_redraw()
			accept_event()
			return
	if CONFIRM_RECT.has_point(pos):
		_confirm()
		accept_event()
		return
	if CANCEL_RECT.has_point(pos):
		close()
		accept_event()


func _confirm() -> void:
	var patron_id := ""
	if selected_index >= 0 and selected_index < faction_ids.size():
		patron_id = String(faction_ids[selected_index])
	visible = false
	patron_selected.emit(patron_id)
	queue_redraw()


func _option_count() -> int:
	return faction_ids.size() + (1 if allow_neutral else 0)


func _row_rect(index: int) -> Rect2:
	return Rect2(ROW_X, ROW_Y + index * (ROW_H + ROW_GAP), ROW_W, ROW_H)


func _draw() -> void:
	if not visible:
		return
	draw_rect(Rect2(0.0, 0.0, 640.0, 360.0), Color(0.02, 0.02, 0.04, 0.78))
	draw_rect(PANEL_RECT, Color("#15121E"))
	draw_rect(PANEL_RECT, Color("#4A4658"), false, 1.0)
	draw_string(font, Vector2(PANEL_RECT.position.x + 16.0, PANEL_RECT.position.y + 24.0), "选择本次委托方", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color("#E8D5A9"))
	draw_string(font, Vector2(PANEL_RECT.position.x + 16.0, PANEL_RECT.position.y + 40.0), "每张委托可重新站队；信任在结算时累积，无派系不改变信任。", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#B8B0C8"))

	var data := GameState.game_data
	for i in range(faction_ids.size()):
		var faction_id := String(faction_ids[i])
		var def: Dictionary = data.faction_defs.get(faction_id, {}) if data != null else {}
		var rect := _row_rect(i)
		var selected := i == selected_index
		draw_rect(rect, Color("#252232") if not selected else Color("#2E2A3D"))
		draw_rect(rect, Color("#E8D5A9") if selected else Color("#4A4658"), false, 1.0 if not selected else 2.0)
		draw_string(font, Vector2(rect.position.x + 10.0, rect.position.y + 18.0), String(def.get("name_cn", faction_id)), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color("#E8D5A9"))
		draw_string(font, Vector2(rect.position.x + 10.0, rect.position.y + 35.0), "信任 %d · R%d · %s" % [GameState.faction_trust_points(faction_id), GameState.faction_rank(faction_id), String(def.get("identity_cn", ""))], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#8FD3C7"))
		draw_string(font, Vector2(rect.position.x + 180.0, rect.position.y + 18.0), String(def.get("description_cn", "")), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#B8B0C8"))
		draw_string(font, Vector2(rect.position.x + 180.0, rect.position.y + 35.0), GameState.faction_next_text(faction_id), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, Color("#D9A441"))

	if allow_neutral:
		var neutral_index := faction_ids.size()
		var neutral_rect := _row_rect(neutral_index)
		var neutral_selected := neutral_index == selected_index
		draw_rect(neutral_rect, Color("#252232") if not neutral_selected else Color("#2E2A3D"))
		draw_rect(neutral_rect, Color("#E8D5A9") if neutral_selected else Color("#4A4658"), false, 1.0 if not neutral_selected else 2.0)
		draw_string(font, Vector2(neutral_rect.position.x + 10.0, neutral_rect.position.y + 18.0), "无派系", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 13, Color("#E8D5A9"))
		draw_string(font, Vector2(neutral_rect.position.x + 10.0, neutral_rect.position.y + 35.0), "不改变信任，无额外加成", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#B8B0C8"))

	draw_rect(CONFIRM_RECT, Color("#3A3150"))
	draw_rect(CONFIRM_RECT, Color("#E8D5A9"), false, 1.0)
	_center_text_in("确认", CONFIRM_RECT, 9, Color("#E8D5A9"))
	draw_rect(CANCEL_RECT, Color("#252232"))
	draw_rect(CANCEL_RECT, Color("#4A4658"), false, 1.0)
	_center_text_in("取消", CANCEL_RECT, 9, Color("#B8B0C8"))


func _center_text_in(text: String, rect: Rect2, size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	draw_string(font, Vector2(rect.position.x + (rect.size.x - width) * 0.5, rect.position.y + rect.size.y * 0.5 + 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)
