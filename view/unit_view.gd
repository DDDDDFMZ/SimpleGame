class_name UnitView
extends Node2D

var data: Dictionary = {}
var selected: bool = false
var prev_pos: Vector2 = Vector2.ZERO
var curr_pos: Vector2 = Vector2.ZERO
var _has_pos: bool = false


func update_data(p_data: Dictionary) -> void:
	data = p_data
	var new_pos := Vector2.ZERO
	var pos_value: Variant = data.get("pos", [0.0, 0.0])
	if pos_value is Array and pos_value.size() >= 2:
		new_pos = Vector2(float(pos_value[0]), float(pos_value[1]))
	else:
		new_pos = Vector2(float(data.get("x", 0.0)), float(data.get("y", 0.0)))
	if not _has_pos:
		prev_pos = new_pos
		curr_pos = new_pos
		_has_pos = true
	else:
		prev_pos = curr_pos
		curr_pos = new_pos
	position = curr_pos
	queue_redraw()


func apply_interpolation(alpha: float) -> void:
	if not _has_pos:
		return
	position = prev_pos.lerp(curr_pos, clampf(alpha, 0.0, 1.0))


func set_selected(value: bool) -> void:
	if selected == value:
		return
	selected = value
	queue_redraw()


func _draw() -> void:
	if data.is_empty():
		return
	var team := int(data.get("team", 0))
	var color := Color("#3B6EA5") if team == 0 else Color("#A53B3B")
	var bar_color := Color("#6FA8DC") if team == 0 else Color("#E06666")
	var body_w := maxf(6.0, float(data.get("body_width", 14.0)))
	var body_h := maxf(6.0, float(data.get("body_height", 20.0)))
	var concealed := bool(data.get("concealed", false))
	if concealed:
		color.a = 0.38 if team != 0 else 0.72
		bar_color.a = 0.55

	draw_rect(Rect2(-body_w * 0.5, -body_h * 0.5, body_w, body_h), color)
	draw_rect(Rect2(-body_w * 0.5, -body_h * 0.5, body_w, body_h), Color(0.0, 0.0, 0.0, 0.45), false, 1.0)
	if bool(data.get("is_elite", false)):
		draw_rect(Rect2(-body_w * 0.5 - 1.0, -body_h * 0.5 - 1.0, body_w + 2.0, body_h + 2.0), Color("#D9A441"), false, 1.5)
	if bool(data.get("is_target", false)):
		draw_rect(Rect2(-body_w * 0.5 - 2.0, -body_h * 0.5 - 2.0, body_w + 4.0, body_h + 4.0), Color("#F0C75E"), false, 2.0)
		draw_colored_polygon(PackedVector2Array([
			Vector2(0.0, -body_h * 0.5 - 9.0), Vector2(4.0, -body_h * 0.5 - 5.0), Vector2(0.0, -body_h * 0.5 - 1.0), Vector2(-4.0, -body_h * 0.5 - 5.0),
		]), Color("#F0C75E"))
	if selected:
		draw_arc(Vector2(0.0, 0.0), maxf(body_w, body_h) * 0.5 + 3.0, 0.0, TAU, 16, Color("#D9A441"), 1.5)
	if concealed:
		draw_colored_polygon(PackedVector2Array([
			Vector2(0.0, -body_h * 0.5 - 10.0), Vector2(5.0, -body_h * 0.5 - 5.0),
			Vector2(0.0, -body_h * 0.5 - 1.0), Vector2(-5.0, -body_h * 0.5 - 5.0),
		]), Color("#7BC47F"))

	var attack_type := String(data.get("attack_type", "melee"))
	var glyph_color := Color(1.0, 1.0, 1.0, 0.8)
	match attack_type:
		"melee":
			draw_line(Vector2(-5.0, 0.0), Vector2(5.0, 0.0), glyph_color, 1.5)
		"ranged":
			draw_circle(Vector2(0.0, 0.0), 2.5, glyph_color)
		"siege":
			draw_rect(Rect2(-3.0, -3.0, 6.0, 6.0), glyph_color)

	var max_hp := maxf(1.0, float(data.get("max_hp", 1.0)))
	var ratio := clampf(float(data.get("hp", 0.0)) / max_hp, 0.0, 1.0)
	draw_rect(Rect2(-body_w * 0.5, -body_h * 0.5 - 4.0, body_w, 3.0), Color(0.0, 0.0, 0.0, 0.7))
	if ratio > 0.0:
		draw_rect(Rect2(-body_w * 0.5, -body_h * 0.5 - 4.0, body_w * ratio, 3.0), bar_color)
