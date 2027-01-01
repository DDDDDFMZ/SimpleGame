class_name MinimapWidget
extends Control

## Dedicated custom-_draw minimap widget supporting terrain thumbnails, unit dots
## (respecting enemy concealment), camera frame, zoom buttons, click-jump,
## drag-box selection, and right-click move/rally orders.

const MapPaletteScript := preload("res://view/map_palette.gd")
const AppThemeScript := preload("res://ui/theme/app_theme.gd")

signal clicked(world_pos: Vector2)
signal select_rect(world_rect: Rect2, additive: bool)
signal order_issued(world_pos: Vector2, shift: bool)
signal zoom_requested(delta: float)

const LOCAL_INNER := Rect2(5.0, 5.0, 160.0, 82.0)
const ZOOM_MINUS_RECT := Rect2(124.0, 78.0, 16.0, 13.0)
const ZOOM_PLUS_RECT := Rect2(144.0, 78.0, 20.0, 13.0)

var snapshot: Dictionary = {}
var active_route: int = 0
var camera_pos: Vector2 = Vector2(800.0, 450.0)
var zoom_level: float = 0.75
var viewport_size: Vector2 = Vector2(640.0, 360.0)
var bg_opacity: float = 0.85
var _drag_active: bool = false
var _drag_start: Vector2 = Vector2.ZERO
var _drag_curr: Vector2 = Vector2.ZERO
var _drag_moved: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(170.0, 96.0)
	size = Vector2(170.0, 96.0)


func update_state(p_snapshot: Dictionary, p_active_route: int, p_cam_pos: Vector2, p_zoom: float, p_viewport_size: Vector2 = Vector2(640.0, 360.0)) -> void:
	snapshot = p_snapshot
	active_route = p_active_route
	camera_pos = p_cam_pos
	zoom_level = maxf(0.1, p_zoom)
	if p_viewport_size.x > 0.0 and p_viewport_size.y > 0.0:
		viewport_size = p_viewport_size
	queue_redraw()


func _map_scale(world_w: float, world_h: float) -> float:
	return minf(LOCAL_INNER.size.x / maxf(1.0, world_w), LOCAL_INNER.size.y / maxf(1.0, world_h))


func _map_origin(world_w: float, world_h: float) -> Vector2:
	var scale := _map_scale(world_w, world_h)
	var used := Vector2(world_w, world_h) * scale
	return LOCAL_INNER.position + (LOCAL_INNER.size - used) * 0.5


func world_to_local(pos_value: Variant, world_w: float, world_h: float) -> Vector2:
	var wp := Vector2.ZERO
	if pos_value is Vector2:
		wp = pos_value
	elif pos_value is Array and pos_value.size() >= 2:
		wp = Vector2(float(pos_value[0]), float(pos_value[1]))
	var scale := _map_scale(world_w, world_h)
	return _map_origin(world_w, world_h) + wp * scale


func local_to_world(local_pos: Vector2, world_w: float, world_h: float) -> Vector2:
	var scale := maxf(0.0001, _map_scale(world_w, world_h))
	var origin := _map_origin(world_w, world_h)
	return Vector2(
		clampf((local_pos.x - origin.x) / scale, 0.0, world_w),
		clampf((local_pos.y - origin.y) / scale, 0.0, world_h)
	)


func set_bg_opacity(alpha: float) -> void:
	bg_opacity = clampf(alpha, 0.45, 1.0)
	queue_redraw()


func _draw() -> void:
	var font := AppThemeScript.get_font()
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.082, 0.071, 0.118, bg_opacity))
	draw_rect(Rect2(Vector2.ZERO, size), Color("#14101C"), false, 2.0)
	draw_rect(Rect2(Vector2.ONE, size - Vector2(2.0, 2.0)), Color("#544E63"), false, 1.0)
	draw_rect(Rect2(Vector2.ZERO, Vector2(4.0, 4.0)), AppThemeScript.BORDER_GOLD)
	draw_rect(Rect2(Vector2(size.x - 4.0, 0.0), Vector2(4.0, 4.0)), AppThemeScript.BORDER_GOLD)
	draw_rect(Rect2(Vector2(0.0, size.y - 4.0), Vector2(4.0, 4.0)), AppThemeScript.BORDER_GOLD)
	draw_rect(Rect2(size - Vector2(4.0, 4.0), Vector2(4.0, 4.0)), AppThemeScript.BORDER_GOLD)
	var world_w := maxf(1.0, float(snapshot.get("world_width", 1600.0)))
	var world_h := maxf(1.0, float(snapshot.get("world_height", 900.0)))
	var map: Dictionary = snapshot.get("map", {})
	var tex: Texture2D = MapPaletteScript.texture(map)
	if tex != null:
		draw_texture_rect(tex, LOCAL_INNER, false)
	for base in map.get("bases", []):
		var p := world_to_local(base.get("pos", []), world_w, world_h)
		var team := int(base.get("team", -1))
		draw_circle(p, 4.0, Color("#6FA8DC") if team == 0 else Color("#E06666"))
	var route_list: Array = snapshot.get("routes", [])
	var active_route_id := ""
	if active_route >= 0 and active_route < route_list.size():
		active_route_id = String(route_list[active_route].get("id", ""))
	for route in route_list:
		var rally: Dictionary = route.get("rally", {})
		var rp := world_to_local(rally.get("pos", []), world_w, world_h)
		draw_circle(rp, 2.2, Color("#D9A441") if String(route.get("id", "")) == active_route_id else Color("#8A8498"))
	for en in snapshot.get("econ_nodes", []):
		if not (en is Dictionary):
			continue
		var ep := world_to_local(en.get("pos", []), world_w, world_h)
		var owner := String(en.get("owner", "neutral"))
		var ecol := Color("#9E9CA8")
		if owner == "player":
			ecol = Color("#6CE6DC")
		elif owner == "enemy":
			ecol = Color("#E86F64")
		elif owner == "destroyed":
			ecol = Color("#5A5660")
		var dpts := PackedVector2Array([ep + Vector2(0, -3.5), ep + Vector2(3.5, 0), ep + Vector2(0, 3.5), ep + Vector2(-3.5, 0)])
		draw_colored_polygon(dpts, ecol)
		if en.has("caravan") and en["caravan"] is Dictionary:
			var cp := world_to_local((en["caravan"] as Dictionary).get("pos", []), world_w, world_h)
			draw_circle(cp, 2.4, Color("#F5D46B"))
	for u in snapshot.get("units", []):
		if int(u.get("team", 0)) != 0 and bool(u.get("concealed", false)):
			continue
		var p := world_to_local(u.get("pos", []), world_w, world_h)
		draw_circle(p, 1.8, Color("#6FA8DC") if int(u.get("team", 0)) == 0 else Color("#E06666"))

	var half_view := viewport_size / (2.0 * maxf(0.1, zoom_level))
	var tl := world_to_local(camera_pos - half_view, world_w, world_h)
	var br := world_to_local(camera_pos + half_view, world_w, world_h)
	draw_rect(Rect2(tl, br - tl).abs(), Color("#E8D5A9"), false, 1.0)

	if _drag_active and _drag_moved:
		draw_rect(Rect2(_drag_start, _drag_curr - _drag_start).abs(), Color(0.42, 0.66, 0.89, 0.25))
		draw_rect(Rect2(_drag_start, _drag_curr - _drag_start).abs(), Color("#6FA8DC"), false, 1.0)

	draw_rect(ZOOM_MINUS_RECT, Color("#252232"))
	draw_rect(ZOOM_PLUS_RECT, Color("#252232"))
	draw_rect(ZOOM_MINUS_RECT, AppThemeScript.BORDER_MUTED, false, 1.0)
	draw_rect(ZOOM_PLUS_RECT, AppThemeScript.BORDER_MUTED, false, 1.0)
	draw_string(font, ZOOM_MINUS_RECT.position + Vector2(5.0, 10.0), "-", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, AppThemeScript.TEXT_GOLD)
	draw_string(font, ZOOM_PLUS_RECT.position + Vector2(6.0, 10.0), "+", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, AppThemeScript.TEXT_GOLD)


func _gui_input(event: InputEvent) -> void:
	var world_w := maxf(1.0, float(snapshot.get("world_width", 1600.0)))
	var world_h := maxf(1.0, float(snapshot.get("world_height", 900.0)))
	if event is InputEventMouseButton:
		var pos: Vector2 = event.position
		if event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			if ZOOM_MINUS_RECT.grow(4.0).has_point(pos):
				zoom_requested.emit(-0.1)
				accept_event()
				return
			if ZOOM_PLUS_RECT.grow(4.0).has_point(pos):
				zoom_requested.emit(0.1)
				accept_event()
				return
			_drag_active = true
			_drag_moved = false
			_drag_start = pos
			_drag_curr = pos
			accept_event()
			return
		if not event.pressed and event.button_index == MOUSE_BUTTON_LEFT and _drag_active:
			_drag_active = false
			if _drag_moved:
				var a := local_to_world(_drag_start, world_w, world_h)
				var b := local_to_world(pos, world_w, world_h)
				select_rect.emit(Rect2(a, b - a).abs(), event.shift_pressed)
			else:
				clicked.emit(local_to_world(pos, world_w, world_h))
			queue_redraw()
			accept_event()
			return
		if event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			order_issued.emit(local_to_world(pos, world_w, world_h), event.shift_pressed)
			accept_event()
			return
	elif event is InputEventMouseMotion and _drag_active:
		_drag_curr = event.position
		if _drag_curr.distance_to(_drag_start) > 4.0:
			_drag_moved = true
		queue_redraw()
		accept_event()
