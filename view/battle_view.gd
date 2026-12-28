class_name BattleView
extends Node2D

const AppThemeScript := preload("res://ui/theme/app_theme.gd")
const MapRendererScript := preload("res://view/map_renderer.gd")

const VIEW_W := 640.0
const VIEW_H := 360.0

var runner: SimRunner
var map_renderer: Node2D
var unit_views: Dictionary = {}
var projectile_prev: Dictionary = {}
var projectile_curr: Dictionary = {}
var last_snapshot: Dictionary = {}
var active_route: int = 0
var selected_ids: Array = []
var drag_world_rect: Rect2 = Rect2()
var drag_active: bool = false
var font: Font


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	font = AppThemeScript.get_font()
	map_renderer = MapRendererScript.new()
	map_renderer.name = "MapRenderer"
	map_renderer.z_index = -10
	add_child(map_renderer)


func _process(_delta: float) -> void:
	if runner == null or runner.paused:
		return
	var alpha: float = runner.interpolation_alpha()
	for id in unit_views:
		unit_views[id].apply_interpolation(alpha)
	if not projectile_curr.is_empty():
		queue_redraw()


func setup(p_runner: SimRunner) -> void:
	runner = p_runner
	if not runner.ticked.is_connected(_on_ticked):
		runner.ticked.connect(_on_ticked)


func set_active_route(index: int) -> void:
	active_route = maxi(0, index)
	queue_redraw()


func set_drag_rect(rect: Rect2, active: bool) -> void:
	drag_world_rect = rect
	drag_active = active
	queue_redraw()


func set_selected(ids: Array) -> void:
	selected_ids = ids.duplicate()
	for id in unit_views.keys():
		unit_views[id].set_selected(selected_ids.has(id))
	queue_redraw()


func reset_view() -> void:
	for view in unit_views.values():
		view.queue_free()
	unit_views.clear()
	projectile_prev.clear()
	projectile_curr.clear()
	if map_renderer != null:
		map_renderer.clear_map()
	last_snapshot = {}
	drag_active = false
	drag_world_rect = Rect2()
	queue_redraw()


func _on_ticked(snapshot: Dictionary) -> void:
	last_snapshot = snapshot
	if map_renderer != null:
		map_renderer.load_map(snapshot.get("map", {}))
	_sync_units(snapshot.get("units", []))
	_sync_projectiles(snapshot.get("projectiles", []))
	queue_redraw()


func _sync_projectiles(proj_list: Array) -> void:
	var seen := {}
	for p in proj_list:
		var id := int(p.get("id", -1))
		if id < 0:
			continue
		seen[id] = true
		var pt := _point(p.get("pos", []))
		if projectile_curr.has(id):
			projectile_prev[id] = projectile_curr[id]
		else:
			projectile_prev[id] = pt
		projectile_curr[id] = pt
	for id in projectile_curr.keys():
		if not seen.has(id):
			projectile_curr.erase(id)
			projectile_prev.erase(id)


func _sync_units(units_data: Array) -> void:
	var seen := {}
	for data in units_data:
		var id := int(data.get("id", -1))
		if id < 0:
			continue
		seen[id] = true
		var view: UnitView = unit_views.get(id)
		if view == null:
			view = UnitView.new()
			add_child(view)
			unit_views[id] = view
		view.update_data(data)
		view.set_selected(selected_ids.has(id))

	for id in unit_views.keys():
		if not seen.has(id):
			unit_views[id].queue_free()
			unit_views.erase(id)


func _draw() -> void:
	var map: Dictionary = last_snapshot.get("map", {})
	var world_w := float(last_snapshot.get("world_width", map.get("world_width", 1600.0)))
	var world_h := float(last_snapshot.get("world_height", map.get("world_height", 900.0)))
	draw_rect(Rect2(0.0, 0.0, world_w, world_h), Color("#3E4A4E"), false, 2.0)

	for prop in map.get("props", []):
		var p := _point(prop.get("pos", []))
		var radius := float(prop.get("radius", 10.0))
		draw_circle(p, radius, Color("#4B4640"))
		draw_circle(p, radius, Color("#777064"), false, 1.0)

	for base in map.get("bases", []):
		var pos := _point(base.get("pos", []))
		var team := int(base.get("team", -1))
		var radius := float(base.get("radius", 30.0))
		var color := Color("#3B6EA5") if team == 0 else Color("#A53B3B")
		draw_circle(pos, radius, Color(color, 0.55))
		draw_circle(pos, radius, Color("#D9A441") if team == 0 else Color("#E06666"), false, 2.0)
		draw_string(font, pos + Vector2(-30.0, -radius - 8.0), String(base.get("name_cn", "营地")), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, color)

	var routes: Array = last_snapshot.get("routes", [])
	for spawn in map.get("spawns", []):
		var pos := _point(spawn.get("pos", []))
		var team := int(spawn.get("team", 0))
		var color := Color("#6FA8DC") if team == 0 else Color("#E06666")
		draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -7), pos + Vector2(6, 5), pos + Vector2(-6, 5)]), color)
		if team == 0 and active_route >= 0 and active_route < routes.size() and String(routes[active_route].get("id", "")) == String(spawn.get("id", "")):
			draw_arc(pos, 14.0, 0.0, TAU, 22, Color("#D9A441"), 2.0)
	for route in routes:
		var rally: Dictionary = route.get("rally", {})
		var rally_pos := _point(rally.get("pos", []))
		if rally_pos != Vector2.ZERO:
			var is_active := active_route < routes.size() and String(route.get("id", "")) == String(routes[active_route].get("id", ""))
			var color := Color("#D9A441") if is_active else Color("#8A8498")
			draw_circle(rally_pos, 7.0, color, false, 2.0)
			draw_line(rally_pos + Vector2(0, -6), rally_pos + Vector2(0, 6), color, 1.0)
			draw_line(rally_pos + Vector2(-6, 0), rally_pos + Vector2(6, 0), color, 1.0)
	for squad in last_snapshot.get("squads", []):
		var target := _point(squad.get("target_pos", []))
		if target != Vector2.ZERO:
			draw_arc(target, 8.0, 0.0, TAU, 18, Color("#8FD3C7"), 1.0)
			draw_line(target + Vector2(-4, 0), target + Vector2(4, 0), Color("#8FD3C7"), 1.0)

	var alpha := runner.interpolation_alpha() if runner != null else 1.0
	for p in last_snapshot.get("projectiles", []):
		var id := int(p.get("id", -1))
		var curr_p: Vector2 = projectile_curr.get(id, _point(p.get("pos", [])))
		var prev_p: Vector2 = projectile_prev.get(id, curr_p)
		var pos := prev_p.lerp(curr_p, alpha)
		var color := Color("#D9A441") if int(p.get("team", 0)) == 0 else Color("#E06666")
		draw_circle(pos, 3.0, color)

	if drag_active:
		draw_rect(drag_world_rect, Color(0.42, 0.66, 0.89, 0.14))
		draw_rect(drag_world_rect, Color("#6FA8DC"), false, 1.0)


func _point(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO
