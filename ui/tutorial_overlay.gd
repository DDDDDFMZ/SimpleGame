class_name TutorialOverlay
extends Control

## Non-blocking operational tutorial card.
## Lifecycle: POPUP -> SHRINKING -> DOCKED (persists until player performs action) -> COMPLETED -> next step / IDLE.
## Root keeps MOUSE_FILTER_IGNORE so the battlefield behind and around the card stays 100% interactive.

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const AppThemeScript := preload("res://ui/theme/app_theme.gd")

signal step_started(step_id: String, step: Dictionary)
signal step_completed(step_id: String)
signal sequence_finished(skipped: bool)

enum StepState { IDLE, POPUP, SHRINKING, DOCKED, COMPLETED }

const POPUP_HOLD_S := 2.4
const SHRINK_DURATION_S := 0.35
const COMPLETE_HOLD_S := 1.05
const COMPLETE_FADE_S := 0.35
const POPUP_SIZE := Vector2(304.0, 86.0)
const DOCKED_SIZE := Vector2(236.0, 42.0)

var state: int = StepState.IDLE
var contract_id: int = 0
var steps: Array = []
var step_index: int = -1
var _state_elapsed: float = 0.0
var _pulse_time: float = 0.0
var _paused: bool = false
var _suppressed: bool = false
var _bg_opacity: float = 0.82
var _popup_rect: Rect2 = Rect2(168.0, 86.0, POPUP_SIZE.x, POPUP_SIZE.y)
var _docked_rect: Rect2 = Rect2(202.0, 66.0, DOCKED_SIZE.x, DOCKED_SIZE.y)

var _card: Control
var _bg: ColorRect
var _frame: Panel
var _frame_style: StyleBoxFlat
var _badge_lbl: Label
var _title_lbl: Label
var _shrink_btn: Button
var _skip_btn: Button
var _desc_lbl: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = AppThemeScript.get_theme()
	_build_ui()
	relayout(PlatformUIScript.viewport_size(self), PlatformUIScript.safe_margins(self))
	visible = false


func _build_ui() -> void:
	if _card != null:
		return
	_card = Control.new()
	_card.name = "TutorialCard"
	_card.mouse_filter = Control.MOUSE_FILTER_STOP
	_card.position = _popup_rect.position
	_card.size = _popup_rect.size
	add_child(_card)

	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.color = Color(0.082, 0.071, 0.118, minf(0.95, _bg_opacity + 0.08))
	_card.add_child(_bg)

	_frame = Panel.new()
	_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame_style = StyleBoxFlat.new()
	_frame_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	_frame_style.border_color = AppThemeScript.BORDER_GOLD
	_frame_style.set_border_width_all(2)
	_frame_style.set_corner_radius_all(3)
	_frame.add_theme_stylebox_override("panel", _frame_style)
	_card.add_child(_frame)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 7)
	margin.add_theme_constant_override("margin_right", 6)
	margin.add_theme_constant_override("margin_top", 4)
	margin.add_theme_constant_override("margin_bottom", 4)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	_card.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 4)
	hdr.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(hdr)

	_badge_lbl = Label.new()
	_badge_lbl.add_theme_font_size_override("font_size", 8)
	_badge_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BLUE)
	_badge_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(_badge_lbl)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 9)
	_title_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title_lbl.clip_text = true
	_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(_title_lbl)

	_shrink_btn = Button.new()
	_shrink_btn.name = "TutorialShrinkButton"
	_shrink_btn.text = "收起"
	_shrink_btn.focus_mode = Control.FOCUS_NONE
	_shrink_btn.custom_minimum_size = Vector2(30.0, 15.0)
	_shrink_btn.add_theme_font_size_override("font_size", 8)
	_shrink_btn.pressed.connect(shrink_now)
	hdr.add_child(_shrink_btn)

	_skip_btn = Button.new()
	_skip_btn.name = "TutorialSkipButton"
	_skip_btn.text = "跳过"
	_skip_btn.focus_mode = Control.FOCUS_NONE
	_skip_btn.custom_minimum_size = Vector2(30.0, 15.0)
	_skip_btn.add_theme_font_size_override("font_size", 8)
	_skip_btn.pressed.connect(skip_all)
	hdr.add_child(_skip_btn)

	_desc_lbl = Label.new()
	_desc_lbl.add_theme_font_size_override("font_size", 8)
	_desc_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BODY)
	_desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(_desc_lbl)


func relayout(vp: Vector2, safe: Dictionary = {}, docked_slot: Rect2 = Rect2()) -> void:
	var sl := float(safe.get("left", 0.0))
	var st := float(safe.get("top", 0.0))
	var sr := float(safe.get("right", 0.0))
	var usable_w := maxf(280.0, vp.x - sl - sr)
	var pw := minf(POPUP_SIZE.x, usable_w - 16.0)
	_popup_rect = Rect2(sl + (usable_w - pw) * 0.5, st + 86.0, pw, POPUP_SIZE.y)
	if docked_slot.size.x > 40.0 and docked_slot.size.y >= 34.0:
		_docked_rect = docked_slot
	else:
		var dw := minf(DOCKED_SIZE.x, usable_w - 16.0)
		_docked_rect = Rect2(sl + (usable_w - dw) * 0.5, st + 74.0, dw, DOCKED_SIZE.y)
	_apply_geometry_for_state()


func set_bg_opacity(alpha: float) -> void:
	_bg_opacity = clampf(alpha, 0.45, 1.0)
	_apply_style()


func set_paused_state(p_paused: bool) -> void:
	_paused = p_paused


func set_suppressed(suppressed: bool) -> void:
	_suppressed = suppressed
	_sync_visibility()


func start_sequence(p_steps: Array, p_contract_id: int = 0) -> void:
	_build_ui()
	steps = p_steps.duplicate(true)
	contract_id = p_contract_id
	step_index = -1
	if steps.is_empty():
		clear_sequence()
		return
	_advance_step()


func clear_sequence() -> void:
	state = StepState.IDLE
	steps.clear()
	step_index = -1
	_state_elapsed = 0.0
	_pulse_time = 0.0
	if _card != null:
		_card.modulate = Color.WHITE
	_sync_visibility()


func is_active() -> bool:
	return state != StepState.IDLE


func current_step_id() -> String:
	if step_index < 0 or step_index >= steps.size():
		return ""
	return String(steps[step_index].get("id", ""))


func current_step() -> Dictionary:
	if step_index < 0 or step_index >= steps.size():
		return {}
	return (steps[step_index] as Dictionary).duplicate(true)


func notify_action(action_name: String) -> bool:
	if not (state in [StepState.POPUP, StepState.SHRINKING, StepState.DOCKED]):
		return false
	if step_index < 0 or step_index >= steps.size():
		return false
	var step: Dictionary = steps[step_index]
	if String(step.get("action", "")) != action_name:
		return false
	state = StepState.COMPLETED
	_state_elapsed = 0.0
	_apply_geometry_for_state()
	_apply_copy()
	_apply_style()
	step_completed.emit(String(step.get("id", "")))
	return true


func shrink_now() -> void:
	if state != StepState.POPUP:
		return
	state = StepState.SHRINKING
	_state_elapsed = 0.0
	_apply_copy()
	_apply_style()


func skip_all() -> void:
	if state == StepState.IDLE:
		return
	clear_sequence()
	sequence_finished.emit(true)


func refresh_copy() -> void:
	if state != StepState.IDLE:
		_apply_copy()


func _process(delta: float) -> void:
	if _paused or _suppressed:
		return
	step_animation(delta)


func step_animation(delta: float) -> void:
	if state == StepState.IDLE or delta <= 0.0:
		return
	_pulse_time += delta
	match state:
		StepState.POPUP:
			_state_elapsed += delta
			_apply_style()
			if _state_elapsed >= POPUP_HOLD_S:
				state = StepState.SHRINKING
				_state_elapsed = 0.0
				_apply_copy()
		StepState.SHRINKING:
			_state_elapsed += delta
			var t := clampf(_state_elapsed / SHRINK_DURATION_S, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - t, 3.0)
			if _card != null:
				_card.position = _popup_rect.position.lerp(_docked_rect.position, e)
				_card.size = _popup_rect.size.lerp(_docked_rect.size, e)
			if t >= 1.0:
				state = StepState.DOCKED
				_state_elapsed = 0.0
				_apply_geometry_for_state()
				_apply_copy()
				_apply_style()
		StepState.DOCKED:
			# Persists indefinitely until the player performs the required action or skips.
			_apply_style()
		StepState.COMPLETED:
			_state_elapsed += delta
			if _card != null:
				var fade_start := maxf(0.0, COMPLETE_HOLD_S - COMPLETE_FADE_S)
				if _state_elapsed >= fade_start:
					var ft := clampf((_state_elapsed - fade_start) / COMPLETE_FADE_S, 0.0, 1.0)
					_card.modulate = Color(1.0, 1.0, 1.0, 1.0 - ft)
				else:
					_card.modulate = Color.WHITE
			if _state_elapsed >= COMPLETE_HOLD_S:
				_advance_step()


func _advance_step() -> void:
	step_index += 1
	if step_index >= steps.size():
		state = StepState.IDLE
		_state_elapsed = 0.0
		if _card != null:
			_card.modulate = Color.WHITE
		_sync_visibility()
		sequence_finished.emit(false)
		return
	state = StepState.POPUP
	_state_elapsed = 0.0
	if _card != null:
		_card.modulate = Color.WHITE
	_apply_geometry_for_state()
	_apply_copy()
	_apply_style()
	_sync_visibility()
	var step: Dictionary = steps[step_index]
	step_started.emit(String(step.get("id", "")), step.duplicate(true))


func _sync_visibility() -> void:
	visible = state != StepState.IDLE and not _suppressed


func _apply_geometry_for_state() -> void:
	if _card == null:
		return
	if state == StepState.POPUP:
		_card.position = _popup_rect.position
		_card.size = _popup_rect.size
	elif state == StepState.DOCKED or state == StepState.COMPLETED:
		_card.position = _docked_rect.position
		_card.size = _docked_rect.size


func _apply_copy() -> void:
	if _card == null or step_index < 0 or step_index >= steps.size():
		return
	var step: Dictionary = steps[step_index]
	var is_touch := PlatformUIScript.is_touch_ui()
	_badge_lbl.text = "教学 %d/%d" % [step_index + 1, steps.size()]
	var title_txt := String(step.get("title", "操作指引"))
	if state == StepState.COMPLETED:
		_title_lbl.text = "✓ " + title_txt
		_title_lbl.add_theme_color_override("font_color", Color("#6EE28B"))
		_desc_lbl.text = "已完成！"
		_shrink_btn.visible = false
		_skip_btn.visible = false
	elif state == StepState.POPUP:
		_title_lbl.text = title_txt
		_title_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
		var popup_key := "touch_popup" if is_touch else "pc_popup"
		_desc_lbl.text = String(step.get(popup_key, step.get("pc_popup", "")))
		_shrink_btn.visible = true
		_skip_btn.visible = true
		_skip_btn.text = "跳过"
	else:
		_title_lbl.text = title_txt
		_title_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
		var dock_key := "touch_docked" if is_touch else "pc_docked"
		_desc_lbl.text = String(step.get(dock_key, step.get("pc_docked", "")))
		_shrink_btn.visible = false
		_skip_btn.visible = true
		_skip_btn.text = "×"


func _apply_style() -> void:
	if _bg == null or _frame_style == null:
		return
	match state:
		StepState.POPUP:
			_bg.color = Color(0.082, 0.071, 0.118, minf(0.95, _bg_opacity + 0.10))
			var pulse := 0.5 + 0.5 * sin(_pulse_time * 5.0)
			_frame_style.border_color = AppThemeScript.BORDER_GOLD.lerp(Color("#FFF0B8"), pulse)
			_frame_style.set_border_width_all(2)
		StepState.SHRINKING, StepState.DOCKED:
			_bg.color = Color(0.082, 0.071, 0.118, _bg_opacity)
			var glow := 0.25 + 0.25 * sin(_pulse_time * 3.0)
			_frame_style.border_color = AppThemeScript.BORDER_GOLD.lerp(Color("#FFE49E"), glow)
			_frame_style.set_border_width_all(1)
		StepState.COMPLETED:
			_bg.color = Color(0.06, 0.17, 0.10, minf(0.94, _bg_opacity + 0.08))
			_frame_style.border_color = Color("#6EE28B")
			_frame_style.set_border_width_all(2)
