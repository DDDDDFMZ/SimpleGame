class_name CameraRig
extends Camera2D

signal director_finished(interrupted: bool)

enum DirectorState { IDLE, MOVING, HOLDING, RETURNING }

const VIEW_W := 640.0
const VIEW_H := 360.0
const MIN_ZOOM := 0.5
const MAX_ZOOM := 1.5
const ZOOM_STEP := 0.1
const DEFAULT_ZOOM := 0.75

var world_size: Vector2 = Vector2(1600.0, 900.0)
var zoom_level: float = DEFAULT_ZOOM
var shake_enabled: bool = true
var director_state: int = DirectorState.IDLE
var director_paused: bool = false
var _shake_timer: float = 0.0
var _shake_duration: float = 0.0
var _shake_intensity: float = 0.0
var _shake_phase: float = 0.0
var _dir_start_pos: Vector2 = Vector2.ZERO
var _dir_target_pos: Vector2 = Vector2.ZERO
var _dir_saved_pos: Vector2 = Vector2.ZERO
var _dir_start_zoom: float = DEFAULT_ZOOM
var _dir_target_zoom: float = DEFAULT_ZOOM
var _dir_saved_zoom: float = DEFAULT_ZOOM
var _dir_transition_s: float = 0.55
var _dir_hold_s: float = 1.4
var _dir_elapsed: float = 0.0
var _dir_return_after: bool = true


func _ready() -> void:
	position = world_size * 0.5
	position_smoothing_enabled = true
	position_smoothing_speed = 8.0
	limit_left = 0
	limit_top = 0
	_apply_limits()
	_apply_zoom()


func _process(delta: float) -> void:
	step_director(delta)
	_step_shake(delta)


func add_shake(intensity: float, duration: float) -> void:
	if not shake_enabled or intensity <= 0.0 or duration <= 0.0:
		return
	var clamped_i := minf(intensity, 5.0)
	if clamped_i >= _shake_intensity or _shake_timer <= 0.0:
		_shake_intensity = clamped_i
		_shake_duration = maxf(0.05, duration)
		_shake_timer = _shake_duration
	else:
		_shake_timer = maxf(_shake_timer, duration * 0.5)


func reset_shake() -> void:
	_shake_timer = 0.0
	_shake_duration = 0.0
	_shake_intensity = 0.0
	offset = Vector2.ZERO


func _step_shake(delta: float) -> void:
	if director_paused or _shake_timer <= 0.0 or delta <= 0.0:
		return
	_shake_timer = maxf(0.0, _shake_timer - delta)
	if _shake_timer <= 0.0:
		_shake_intensity = 0.0
		offset = Vector2.ZERO
		return
	_shake_phase += delta * 68.0
	var decay := _shake_timer / maxf(0.01, _shake_duration)
	var amp := _shake_intensity * decay
	offset = Vector2(sin(_shake_phase * 1.13) * amp, cos(_shake_phase * 1.47) * amp * 0.78)


func set_world_size(size: Vector2) -> void:
	world_size = Vector2(maxf(VIEW_W, size.x), maxf(VIEW_H, size.y))
	_apply_limits()
	position = _clamp_position(position)


func set_zoom_level(value: float) -> void:
	cancel_focus()
	zoom_level = clampf(snappedf(value, ZOOM_STEP), MIN_ZOOM, MAX_ZOOM)
	_apply_zoom()
	position = _clamp_position(position)


func set_zoom_continuous(value: float) -> void:
	cancel_focus()
	zoom_level = clampf(value, MIN_ZOOM, MAX_ZOOM)
	_apply_zoom()
	position = _clamp_position(position)


func zoom_by(delta: float) -> void:
	cancel_focus()
	set_zoom_level(zoom_level + delta)


func focus_world_point(world_pos: Vector2, target_zoom: float = -1.0, hold_sec: float = 1.4, transition_sec: float = 0.55, return_after: bool = true) -> void:
	if director_state == DirectorState.IDLE:
		_dir_saved_pos = position
		_dir_saved_zoom = zoom_level
	_dir_start_pos = position
	_dir_start_zoom = zoom_level
	_dir_target_zoom = clampf(target_zoom, MIN_ZOOM, MAX_ZOOM) if target_zoom > 0.0 else zoom_level
	# Clamp target position using target zoom so arrival does not snap
	var prev_zoom := zoom_level
	zoom_level = _dir_target_zoom
	_dir_target_pos = _clamp_position(world_pos)
	zoom_level = prev_zoom
	_dir_transition_s = maxf(0.05, transition_sec)
	_dir_hold_s = maxf(0.0, hold_sec)
	_dir_return_after = return_after
	_dir_elapsed = 0.0
	director_state = DirectorState.MOVING


func cancel_focus() -> void:
	if director_state == DirectorState.IDLE:
		return
	director_state = DirectorState.IDLE
	_dir_elapsed = 0.0
	director_finished.emit(true)


func is_director_active() -> bool:
	return director_state != DirectorState.IDLE


func step_director(delta: float) -> void:
	if director_state == DirectorState.IDLE or director_paused or delta <= 0.0:
		return
	match director_state:
		DirectorState.MOVING:
			_dir_elapsed += delta
			var t := clampf(_dir_elapsed / _dir_transition_s, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - t, 3.0)
			zoom_level = lerpf(_dir_start_zoom, _dir_target_zoom, e)
			_apply_zoom()
			position = _clamp_position(_dir_start_pos.lerp(_dir_target_pos, e))
			if t >= 1.0:
				_dir_elapsed = 0.0
				if _dir_hold_s > 0.0:
					director_state = DirectorState.HOLDING
				elif _dir_return_after:
					_dir_start_pos = position
					_dir_start_zoom = zoom_level
					director_state = DirectorState.RETURNING
				else:
					director_state = DirectorState.IDLE
					director_finished.emit(false)
		DirectorState.HOLDING:
			_dir_elapsed += delta
			position = _clamp_position(_dir_target_pos)
			if _dir_elapsed >= _dir_hold_s:
				_dir_elapsed = 0.0
				if _dir_return_after:
					_dir_start_pos = position
					_dir_start_zoom = zoom_level
					director_state = DirectorState.RETURNING
				else:
					director_state = DirectorState.IDLE
					director_finished.emit(false)
		DirectorState.RETURNING:
			_dir_elapsed += delta
			var t := clampf(_dir_elapsed / _dir_transition_s, 0.0, 1.0)
			var e := 1.0 - pow(1.0 - t, 3.0)
			zoom_level = lerpf(_dir_start_zoom, _dir_saved_zoom, e)
			_apply_zoom()
			position = _clamp_position(_dir_start_pos.lerp(_clamp_position(_dir_saved_pos), e))
			if t >= 1.0:
				director_state = DirectorState.IDLE
				_dir_elapsed = 0.0
				director_finished.emit(false)


func _apply_zoom() -> void:
	zoom = Vector2(zoom_level, zoom_level)


func _apply_limits() -> void:
	limit_left = 0
	limit_top = 0
	limit_right = int(world_size.x)
	limit_bottom = int(world_size.y)


func _viewport_size() -> Vector2:
	if is_inside_tree():
		var vp := get_viewport()
		if vp != null:
			var r := vp.get_visible_rect().size
			if r.x > 0.0 and r.y > 0.0:
				return Vector2(maxf(VIEW_W, r.x), maxf(VIEW_H, r.y))
	return Vector2(VIEW_W, VIEW_H)


func _half_view() -> Vector2:
	return _viewport_size() / (2.0 * zoom_level)


func _clamp_position(value: Vector2) -> Vector2:
	var half := _half_view()
	var min_x := minf(half.x, maxf(0.0, world_size.x - half.x))
	var max_x := maxf(min_x, world_size.x - half.x)
	var min_y := minf(half.y, maxf(0.0, world_size.y - half.y))
	var max_y := maxf(min_y, world_size.y - half.y)
	return Vector2(clampf(value.x, min_x, max_x), clampf(value.y, min_y, max_y))


func focus_route(snapshot: Dictionary, route_index: int) -> void:
	var focus := position
	var routes: Array = snapshot.get("routes", [])
	if route_index >= 0 and route_index < routes.size():
		var rally: Dictionary = routes[route_index].get("rally", {})
		var rally_pos: Variant = rally.get("pos", [])
		if rally_pos is Array and rally_pos.size() >= 2:
			focus = Vector2(float(rally_pos[0]), float(rally_pos[1]))
		var route_id := String(routes[route_index].get("id", ""))
		var sum := Vector2.ZERO
		var count := 0
		for u in snapshot.get("units", []):
			if int(u.get("team", 1)) == 0 and String(u.get("route_id", "")) == route_id:
				var unit_pos: Variant = u.get("pos", [])
				if unit_pos is Array and unit_pos.size() >= 2:
					sum += Vector2(float(unit_pos[0]), float(unit_pos[1]))
					count += 1
		if count > 0:
			focus = sum / float(count)
	position = _clamp_position(focus)


func focus_base(team: int, snapshot: Dictionary = {}) -> void:
	cancel_focus()
	if not snapshot.is_empty():
		var key := "player_base_x" if team == 0 else "enemy_base_x"
		var key_y := "player_base_y" if team == 0 else "enemy_base_y"
		position = _clamp_position(Vector2(float(snapshot.get(key, world_size.x * 0.5)), float(snapshot.get(key_y, world_size.y * 0.5))))
	else:
		position = _clamp_position(world_size * 0.5)


func jump_to(value: Variant) -> void:
	cancel_focus()
	var target := world_size * 0.5
	if value is Vector2:
		target = value
	elif value is Array and value.size() >= 2:
		target = Vector2(float(value[0]), float(value[1]))
	else:
		target = Vector2(float(value), position.y)
	position = _clamp_position(target)
	if has_method("reset_smoothing"):
		reset_smoothing()


func pan(delta: Vector2) -> void:
	cancel_focus()
	position = _clamp_position(position + delta)


func pan_immediate(delta: Vector2) -> void:
	cancel_focus()
	position = _clamp_position(position + delta)
	if has_method("reset_smoothing"):
		reset_smoothing()


func camera_pos() -> Vector2:
	return position


func camera_x() -> float:
	return position.x


func camera_rect() -> Rect2:
	var half := _half_view()
	return Rect2(position - half, half * 2.0)
