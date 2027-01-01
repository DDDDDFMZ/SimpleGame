class_name PlatformUI
extends RefCounted

## Platform detection, logical viewport helpers, safe-area inset mapping,
## and gated Android haptic feedback. Override fields default to -1 (auto)
## and exist solely for deterministic headless tests.

static var touch_ui_override: int = -1
static var android_override: int = -1
static var safe_margins_override: Dictionary = {}


static func is_android() -> bool:
	if android_override >= 0:
		return android_override == 1
	return OS.has_feature("android") or OS.get_name() == "Android"


static func is_touch_ui() -> bool:
	if touch_ui_override >= 0:
		return touch_ui_override == 1
	if is_android():
		return true
	if "--touch-ui" in OS.get_cmdline_args() or "--touch-ui" in OS.get_cmdline_user_args():
		return true
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var settings := tree.root.get_node_or_null("SettingsService")
		if settings != null and settings.has_method("is_touch_ui_enabled"):
			return bool(settings.is_touch_ui_enabled())
	return false


static func viewport_size(node: Node = null) -> Vector2:
	if node != null and node.is_inside_tree():
		var vp := node.get_viewport()
		if vp != null:
			var r := vp.get_visible_rect().size
			if r.x > 0.0 and r.y > 0.0:
				return Vector2(maxf(640.0, r.x), maxf(360.0, r.y))
	return Vector2(640.0, 360.0)


static func safe_margins(node: Node = null) -> Dictionary:
	if not safe_margins_override.is_empty():
		return {
			"left": float(safe_margins_override.get("left", 0.0)),
			"top": float(safe_margins_override.get("top", 0.0)),
			"right": float(safe_margins_override.get("right", 0.0)),
			"bottom": float(safe_margins_override.get("bottom", 0.0)),
		}
	var zero := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
	if DisplayServer.get_name() == "headless":
		return zero
	var win_size := DisplayServer.window_get_size()
	if win_size.x <= 0 or win_size.y <= 0:
		return zero
	var safe := DisplayServer.get_display_safe_area()
	if safe.size.x <= 0 or safe.size.y <= 0:
		return zero
	var win_pos := DisplayServer.window_get_position()
	var win_rect := Rect2i(win_pos, win_size)
	var clipped := win_rect.intersection(safe)
	if clipped.size.x <= 0 or clipped.size.y <= 0:
		return zero
	var left_px := maxi(0, clipped.position.x - win_rect.position.x)
	var top_px := maxi(0, clipped.position.y - win_rect.position.y)
	var right_px := maxi(0, win_rect.end.x - clipped.end.x)
	var bottom_px := maxi(0, win_rect.end.y - clipped.end.y)
	if left_px == 0 and top_px == 0 and right_px == 0 and bottom_px == 0:
		return zero
	var vp := viewport_size(node)
	var sx := vp.x / float(win_size.x)
	var sy := vp.y / float(win_size.y)
	return {
		"left": float(left_px) * sx,
		"top": float(top_px) * sy,
		"right": float(right_px) * sx,
		"bottom": float(bottom_px) * sy,
	}


static func haptic(duration_ms: int = 25) -> void:
	if not is_android():
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null:
		var settings := tree.root.get_node_or_null("SettingsService")
		if settings != null and settings.has_method("is_haptics_enabled") and not bool(settings.is_haptics_enabled()):
			return
	Input.vibrate_handheld(maxi(1, duration_ms))
