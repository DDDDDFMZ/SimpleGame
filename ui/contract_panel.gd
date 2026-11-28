class_name ContractPanel
extends Control

signal contract_selected(term_id: String)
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
var contracts: Array = []
var selected_index: int = 0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	font = system_font
	queue_redraw()


func open(current_id: String = "") -> void:
	contracts = GameState.faction_contracts("freeports")
	selected_index = 0
	for i in range(contracts.size()):
		if String((contracts[i] as Dictionary).get("id", "")) == current_id:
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
			selected_index = posmod(selected_index - 1, maxi(1, contracts.size()))
			queue_redraw()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_DOWN:
			selected_index = posmod(selected_index + 1, maxi(1, contracts.size()))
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
	for i in range(contracts.size()):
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
	if contracts.is_empty():
		return
	var term_id := String((contracts[selected_index] as Dictionary).get("id", ""))
	visible = false
	contract_selected.emit(term_id)
	queue_redraw()


func _row_rect(index: int) -> Rect2:
	return Rect2(ROW_X, ROW_Y + index * (ROW_H + ROW_GAP), ROW_W, ROW_H)


func _draw() -> void:
	if not visible:
		return
	draw_rect(Rect2(0.0, 0.0, 640.0, 360.0), Color(0.02, 0.02, 0.04, 0.78))
	draw_rect(PANEL_RECT, Color("#15121E"))
	draw_rect(PANEL_RECT, Color("#4A4658"), false, 1.0)
	draw_string(font, Vector2(PANEL_RECT.position.x + 16.0, PANEL_RECT.position.y + 24.0), "自由港商约", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color("#E8D5A9"))
	draw_string(font, Vector2(PANEL_RECT.position.x + 16.0, PANEL_RECT.position.y + 40.0), "码头给的三种做法；选一项，本张委托生效。", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#B8B0C8"))

	for i in range(contracts.size()):
		var contract: Dictionary = contracts[i]
		var rect := _row_rect(i)
		var selected := i == selected_index
		draw_rect(rect, Color("#252232") if not selected else Color("#2E2A3D"))
		draw_rect(rect, Color("#E8D5A9") if selected else Color("#4A4658"), false, 1.0 if not selected else 2.0)
		draw_string(font, Vector2(rect.position.x + 10.0, rect.position.y + 20.0), String(contract.get("text", contract.get("id", ""))), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color("#E8D5A9"))

	draw_rect(CONFIRM_RECT, Color("#3A3150"))
	draw_rect(CONFIRM_RECT, Color("#E8D5A9"), false, 1.0)
	_center_text_in("确认", CONFIRM_RECT, 9, Color("#E8D5A9"))
	draw_rect(CANCEL_RECT, Color("#252232"))
	draw_rect(CANCEL_RECT, Color("#4A4658"), false, 1.0)
	_center_text_in("取消", CANCEL_RECT, 9, Color("#B8B0C8"))


func _center_text_in(text: String, rect: Rect2, size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	draw_string(font, Vector2(rect.position.x + (rect.size.x - width) * 0.5, rect.position.y + rect.size.y * 0.5 + 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)
