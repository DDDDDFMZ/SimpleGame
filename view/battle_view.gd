class_name BattleView
extends Node2D

signal camera_shake_requested(intensity: float, duration: float)

const AppThemeScript := preload("res://ui/theme/app_theme.gd")
const MapRendererScript := preload("res://view/map_renderer.gd")
const TerrainTilesetFactoryScript := preload("res://view/terrain_tileset_factory.gd")
const MapPaletteScript := preload("res://view/map_palette.gd")
const UnitViewScript := preload("res://view/unit_view.gd")
const VfxLayerScript := preload("res://view/vfx_layer.gd")

const PROPS_PATH := "res://assets/art/tiles/props_buildings.png"
const REGION_P_OK := Rect2(0, 0, 64, 64)
const REGION_P_DMG := Rect2(64, 0, 64, 64)
const REGION_E_OK := Rect2(0, 64, 64, 64)
const REGION_E_DMG := Rect2(64, 64, 64, 64)
const REGION_SIGNPOST := Rect2(128, 0, 20, 24)
const REGION_RALLY_FLAG := Rect2(148, 0, 16, 20)

const VIEW_W := 640.0
const VIEW_H := 360.0

static var _props_tex: Texture2D = null
static var _props_loaded: bool = false

var runner: SimRunner
var map_renderer: Node2D
var units_layer: Node2D
var vfx_layer: VfxLayerScript
var unit_views: Dictionary = {}
var projectile_prev: Dictionary = {}
var projectile_curr: Dictionary = {}
var last_snapshot: Dictionary = {}
var active_route: int = 0
var selected_ids: Array = []
var drag_world_rect: Rect2 = Rect2()
var drag_active: bool = false
var order_preview_active: bool = false
var order_preview_pos: Vector2 = Vector2.ZERO
var order_preview_radius: float = 0.0
var order_preview_color: Color = Color("#F5D46B")
var font: Font

var _camp_sprites: Dictionary = {}
var _camp_flash: Dictionary = {}
var _shake_timer: float = 0.0
var _shake_intensity: float = 0.0
var _sway_time: float = 0.0
var visual_paused: bool = false


static func clear_cache() -> void:
	_props_tex = null
	_props_loaded = false


static func _get_props_tex() -> Texture2D:
	if not _props_loaded:
		_props_loaded = true
		_props_tex = UnitViewScript.load_pixel_texture(PROPS_PATH)
	return _props_tex


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	font = AppThemeScript.get_font()
	map_renderer = MapRendererScript.new()
	map_renderer.name = "MapRenderer"
	map_renderer.z_index = -10
	add_child(map_renderer)

	units_layer = Node2D.new()
	units_layer.name = "UnitsLayer"
	units_layer.y_sort_enabled = true
	units_layer.z_index = 5
	add_child(units_layer)

	vfx_layer = VfxLayerScript.new()
	vfx_layer.name = "VfxLayer"
	vfx_layer.z_index = 12
	add_child(vfx_layer)


func _exit_tree() -> void:
	reset_view()
	clear_cache()
	UnitViewScript.clear_cache()
	VfxLayerScript.clear_cache()
	MapPaletteScript.clear_cache()
	TerrainTilesetFactoryScript.clear_cache()


func set_visual_paused(value: bool) -> void:
	visual_paused = value
	if vfx_layer != null:
		vfx_layer.visual_paused = value
	for uv in unit_views.values():
		uv.visual_paused = value


func _process(delta: float) -> void:
	if visual_paused or (runner != null and runner.paused):
		return
	_sway_time += delta
	if _shake_timer > 0.0:
		_shake_timer = maxf(0.0, _shake_timer - delta)
		if _shake_timer <= 0.0:
			position = Vector2.ZERO
		else:
			var amp := _shake_intensity * (_shake_timer / 0.16)
			position = Vector2(sin(_sway_time * 95.0) * amp, cos(_sway_time * 117.0) * amp * 0.7)

	# Decay camp hit flash
	var flash_dirty := false
	for bid in _camp_flash.keys():
		var t: float = maxf(0.0, float(_camp_flash[bid]) - delta)
		if t <= 0.0:
			_camp_flash.erase(bid)
		else:
			_camp_flash[bid] = t
		var sp: Sprite2D = _camp_sprites.get(bid)
		if sp != null:
			sp.modulate = Color(1.0, 1.0 - t * 3.0, 1.0 - t * 3.0) if t > 0.0 else Color.WHITE
		flash_dirty = true

	if runner == null or runner.paused:
		if flash_dirty:
			queue_redraw()
		return
	var alpha: float = runner.interpolation_alpha()
	for id in unit_views:
		unit_views[id].apply_interpolation(alpha)
	if vfx_layer != null:
		vfx_layer.update_projectiles_visual(alpha)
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


func set_order_preview(active: bool, world_pos: Vector2 = Vector2.ZERO, radius: float = 0.0, color: Color = Color("#F5D46B")) -> void:
	order_preview_active = active
	order_preview_pos = world_pos
	order_preview_radius = maxf(0.0, radius)
	order_preview_color = color
	queue_redraw()


func set_selected(ids: Array) -> void:
	selected_ids = ids.duplicate()
	for id in unit_views.keys():
		unit_views[id].set_selected(selected_ids.has(id))
	queue_redraw()


func notify_unit_attack(unit_id: int) -> void:
	var view: UnitView = unit_views.get(unit_id)
	if view != null:
		view.trigger_attack()


func notify_unit_hit(unit_id: int) -> void:
	var view: UnitView = unit_views.get(unit_id)
	if view != null:
		view.trigger_hit()


func notify_base_hit(team: int, base_id: String) -> void:
	var key := base_id if base_id != "" else ("p_base" if team == 0 else "e_base")
	_camp_flash[key] = 0.22
	_shake_intensity = 2.0
	_shake_timer = 0.16
	camera_shake_requested.emit(2.0, 0.16)


func reset_view() -> void:
	for view in unit_views.values():
		if view.get_parent() != null:
			view.get_parent().remove_child(view)
		view.queue_free()
	unit_views.clear()
	for sp in _camp_sprites.values():
		if sp.get_parent() != null:
			sp.get_parent().remove_child(sp)
		sp.queue_free()
	_camp_sprites.clear()
	_camp_flash.clear()
	projectile_prev.clear()
	projectile_curr.clear()
	if vfx_layer != null:
		vfx_layer.reset()
	if map_renderer != null:
		map_renderer.clear_map()
	last_snapshot = {}
	drag_active = false
	drag_world_rect = Rect2()
	order_preview_active = false
	_shake_timer = 0.0
	position = Vector2.ZERO
	queue_redraw()


func _on_ticked(snapshot: Dictionary) -> void:
	last_snapshot = snapshot
	if map_renderer != null:
		map_renderer.load_map(snapshot.get("map", {}))
	_sync_camps(snapshot)
	_sync_units(snapshot.get("units", []))
	_sync_projectiles(snapshot.get("projectiles", []))
	if vfx_layer != null:
		var map: Dictionary = snapshot.get("map", {})
		vfx_layer.set_world_size(Vector2(
			float(snapshot.get("world_width", map.get("world_width", 1600.0))),
			float(snapshot.get("world_height", map.get("world_height", 900.0)))
		))
		vfx_layer.sync_projectiles(snapshot.get("projectiles", []), self)
		vfx_layer.consume_events(snapshot.get("events", []), self)
		vfx_layer.update_projectiles_visual(runner.interpolation_alpha() if runner != null else 1.0)
	queue_redraw()


func _sync_camps(snapshot: Dictionary) -> void:
	var tex := _get_props_tex()
	var bases: Array = snapshot.get("bases", [])
	if bases.is_empty():
		bases = snapshot.get("map", {}).get("bases", [])
	var seen := {}
	for base in bases:
		var bid := String(base.get("id", "base_%d" % int(base.get("team", 0))))
		seen[bid] = true
		var team := int(base.get("team", 0))
		var pos := _point(base.get("pos", []))
		var hp := float(base.get("hp", 1.0))
		var max_hp := maxf(1.0, float(base.get("max_hp", maxf(1.0, hp))))
		var damaged := (hp / max_hp) < 0.5
		if tex == null:
			continue
		var sp: Sprite2D = _camp_sprites.get(bid)
		if sp == null:
			sp = Sprite2D.new()
			sp.name = "Camp_" + bid
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			sp.region_enabled = true
			sp.centered = false
			sp.offset = Vector2(-32.0, -54.0)
			if units_layer != null:
				units_layer.add_child(sp)
			else:
				add_child(sp)
			_camp_sprites[bid] = sp
		sp.texture = tex
		if team == 0:
			sp.region_rect = REGION_P_DMG if damaged else REGION_P_OK
		else:
			sp.region_rect = REGION_E_DMG if damaged else REGION_E_OK
		sp.position = pos

	for bid in _camp_sprites.keys():
		if not seen.has(bid):
			var sp: Sprite2D = _camp_sprites[bid]
			if sp.get_parent() != null:
				sp.get_parent().remove_child(sp)
			sp.queue_free()
			_camp_sprites.erase(bid)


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
			view.visual_paused = visual_paused
			if units_layer != null:
				units_layer.add_child(view)
			else:
				add_child(view)
			unit_views[id] = view
		view.update_data(data)
		view.set_selected(selected_ids.has(id))

	for id in unit_views.keys():
		if not seen.has(id):
			var old_v: UnitView = unit_views[id]
			if old_v.get_parent() != null:
				old_v.get_parent().remove_child(old_v)
			old_v.queue_free()
			unit_views.erase(id)


func _draw() -> void:
	var map: Dictionary = last_snapshot.get("map", {})
	var world_w := float(last_snapshot.get("world_width", map.get("world_width", 1600.0)))
	var world_h := float(last_snapshot.get("world_height", map.get("world_height", 900.0)))
	# Atmospheric dark-mist perimeter framing
	draw_rect(Rect2(0.0, 0.0, world_w, world_h), Color("#14101C", 0.65), false, 4.0)
	draw_rect(Rect2(0.0, 0.0, world_w, world_h), Color("#4A4658", 0.8), false, 1.5)

	# Level/map atmosphere tint overlay (kept subtle so terrain & units remain crisp)
	var atmo := String(map.get("atmosphere", ""))
	if atmo != "":
		var tint := Color(0.0, 0.0, 0.0, 0.0)
		match atmo:
			"ash_afternoon":
				tint = Color(0.55, 0.36, 0.22, 0.06)
			"harbor_dusk":
				tint = Color(0.62, 0.44, 0.20, 0.07)
			"mist_dusk":
				tint = Color(0.24, 0.34, 0.46, 0.09)
			"night_raid":
				tint = Color(0.10, 0.16, 0.30, 0.14)
			"storm_gorge":
				tint = Color(0.14, 0.22, 0.30, 0.10)
			"altar_storm":
				tint = Color(0.12, 0.22, 0.28, 0.13)
			"night_mist":
				tint = Color(0.10, 0.20, 0.32, 0.15)
		if tint.a > 0.0:
			draw_rect(Rect2(0.0, 0.0, world_w, world_h), tint, true)

	# Terrain & narrative props
	for prop in map.get("props", []):
		var p := _point(prop.get("pos", []))
		var radius := float(prop.get("radius", 10.0))
		var ptype := String(prop.get("type", "rock"))
		if ptype == "altar":
			var pulse := 0.22 + 0.08 * sin(_sway_time * 3.2 + p.x * 0.01)
			draw_circle(p + Vector2(2.0, 3.0), radius + 4.0, Color(0.04, 0.03, 0.08, 0.48))
			draw_circle(p, radius + 7.0, Color("#4AC4C8", pulse * 0.45))
			draw_circle(p, radius, Color("#D6D2C4"))
			draw_circle(p, radius * 0.72, Color("#243038"))
			draw_arc(p, radius * 0.86, 0.0, TAU, 24, Color("#7D8382"), 1.6)
			draw_circle(p, radius * 0.34, Color("#56DCE0", pulse + 0.18))
			draw_line(p + Vector2(-radius * 0.85, -3.0), p + Vector2(radius * 0.75, 4.0), Color("#182026"), 1.3)
			draw_line(p + Vector2(-2.0, -radius * 0.85), p + Vector2(3.0, radius * 0.80), Color("#182026"), 1.1)
			draw_circle(p, radius, Color("#14101C"), false, 1.4)
		elif ptype == "crate":
			var s := maxf(8.0, radius)
			draw_rect(Rect2(p.x - s * 0.9, p.y - s * 0.55 + 2.0, s * 1.8, s * 1.15), Color(0.05, 0.04, 0.08, 0.40))
			draw_rect(Rect2(p.x - s * 0.9, p.y - s * 0.55, s * 0.95, s * 0.95), Color("#6E4E32"))
			draw_rect(Rect2(p.x - s * 0.9, p.y - s * 0.55, s * 0.95, s * 0.95), Color("#2A1D12"), false, 1.1)
			draw_line(p + Vector2(-s * 0.9, -s * 0.1), p + Vector2(s * 0.05, -s * 0.1), Color("#4A3420"), 1.0)
			draw_circle(p + Vector2(s * 0.48, s * 0.08), s * 0.42, Color("#7A5A3A"))
			draw_circle(p + Vector2(s * 0.48, s * 0.08), s * 0.42, Color("#2A1D12"), false, 1.1)
			draw_arc(p + Vector2(s * 0.48, s * 0.08), s * 0.25, 0.0, TAU, 12, Color("#A48A62"), 1.0)
		elif ptype == "wagon":
			draw_rect(Rect2(p.x - 16.0, p.y - 7.0 + 2.5, 32.0, 14.0), Color(0.05, 0.04, 0.08, 0.42))
			draw_rect(Rect2(p.x - 15.0, p.y - 7.0, 30.0, 13.0), Color("#6A4B31"))
			draw_rect(Rect2(p.x - 12.0, p.y - 6.0, 24.0, 10.0), Color("#A49A84"))
			draw_rect(Rect2(p.x - 15.0, p.y - 7.0, 30.0, 13.0), Color("#241911"), false, 1.2)
			draw_circle(p + Vector2(-10.0, 7.0), 3.6, Color("#3A2A1D"))
			draw_circle(p + Vector2(10.0, 7.0), 3.6, Color("#3A2A1D"))
		elif ptype == "stake":
			draw_line(p + Vector2(0.0, 2.0), p + Vector2(0.0, -13.0), Color("#2A221C"), 2.4)
			var flutter := sin(_sway_time * 4.4 + p.x * 0.1) * 2.2
			draw_line(p + Vector2(0.0, -10.0), p + Vector2(6.5, -8.5 + flutter), Color("#A63834"), 2.0)
		else:
			draw_circle(p + Vector2(1.5, 2.5), radius, Color(0.06, 0.04, 0.09, 0.42))
			draw_circle(p, radius, Color("#4E4842"))
			draw_circle(p + Vector2(-radius * 0.22, -radius * 0.22), radius * 0.62, Color("#6E675E"))
			draw_circle(p, radius, Color("#14101C"), false, 1.2)

	# Base labels, HP pips, and fallback circles (if props texture unavailable)
	var props_tex := _get_props_tex()
	var bases: Array = last_snapshot.get("bases", [])
	if bases.is_empty():
		bases = map.get("bases", [])
	for base in bases:
		var pos := _point(base.get("pos", []))
		var team := int(base.get("team", -1))
		var radius := float(base.get("radius", 30.0))
		var color := Color("#7AB6EB") if team == 0 else Color("#E86F64")
		var hp := float(base.get("hp", 0.0))
		var max_hp := maxf(1.0, float(base.get("max_hp", maxf(1.0, hp))))
		if props_tex == null:
			draw_circle(pos, radius, Color(color, 0.45))
			draw_circle(pos, radius, Color("#D9A441") if team == 0 else Color("#E06666"), false, 2.0)
		else:
			# Subtle banner sway & warm brazier flicker glow
			var flicker := 0.14 + 0.06 * sin(_sway_time * 9.0 + float(team) * 2.1)
			draw_circle(pos + Vector2(-10.0 if team == 0 else 14.0, -14.0), 10.0, Color("#F2A03D", flicker))
			var sway := sin(_sway_time * 3.8 + float(team)) * 1.6
			var flag_origin := pos + (Vector2(18.0, -45.0) if team == 0 else Vector2(-19.0, -45.0))
			draw_line(flag_origin, flag_origin + Vector2(6.0 if team == 0 else -6.0, sway), color, 2.0)
		# Label & clean base HP bar
		var lbl := String(base.get("name_cn", "营地"))
		draw_string(font, pos + Vector2(-24.0, -56.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color("#14101C"))
		draw_string(font, pos + Vector2(-25.0, -57.0), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, color)
		if max_hp > 0.0:
			var bw := 38.0
			var bx := pos.x - bw * 0.5
			var by := pos.y + 8.0
			draw_rect(Rect2(bx - 1.0, by - 1.0, bw + 2.0, 5.0), Color("#14101C", 0.90))
			draw_rect(Rect2(bx, by, bw * clampf(hp / max_hp, 0.0, 1.0), 3.0), color)

	# Spawns with signpost sprite & active route gold pulse ring
	var routes: Array = last_snapshot.get("routes", [])
	for spawn in map.get("spawns", []):
		var pos := _point(spawn.get("pos", []))
		var team := int(spawn.get("team", 0))
		var is_active := team == 0 and active_route >= 0 and active_route < routes.size() and String(routes[active_route].get("id", "")) == String(spawn.get("id", ""))
		if props_tex != null:
			var tint := Color("#F5D46B") if is_active else (Color("#A8C8EA") if team == 0 else Color("#E8928C"))
			draw_texture_rect_region(props_tex, Rect2(pos.x - 10.0, pos.y - 22.0, 20.0, 24.0), REGION_SIGNPOST, tint)
		else:
			var color := Color("#6FA8DC") if team == 0 else Color("#E06666")
			draw_colored_polygon(PackedVector2Array([pos + Vector2(0, -7), pos + Vector2(6, 5), pos + Vector2(-6, 5)]), color)
		if is_active:
			var pulse := 13.0 + sin(_sway_time * 4.5) * 2.0
			draw_arc(pos, pulse, 0.0, TAU, 24, Color("#F5D46B", 0.85), 1.6)

	# Rally flags with active ground ripple
	for route in routes:
		var rally: Dictionary = route.get("rally", {})
		var rally_pos := _point(rally.get("pos", []))
		if rally_pos != Vector2.ZERO:
			var is_active := active_route < routes.size() and String(route.get("id", "")) == String(routes[active_route].get("id", ""))
			var col := Color("#F5D46B") if is_active else Color("#8A8498")
			var ripple_r := 5.0 + fmod(_sway_time * 10.0, 8.0)
			if is_active:
				draw_arc(rally_pos, ripple_r, 0.0, TAU, 20, Color("#F5D46B", 0.55 * (1.0 - (ripple_r - 5.0) / 8.0)), 1.2)
			draw_arc(rally_pos, 6.0, 0.0, TAU, 18, Color(col.r, col.g, col.b, 0.55), 1.0)
			if props_tex != null:
				draw_texture_rect_region(props_tex, Rect2(rally_pos.x - 6.0, rally_pos.y - 18.0, 16.0, 20.0), REGION_RALLY_FLAG, col)
			else:
				draw_line(rally_pos + Vector2(0, -6), rally_pos + Vector2(0, 6), col, 1.0)
				draw_line(rally_pos + Vector2(-6, 0), rally_pos + Vector2(6, 0), col, 1.0)

	# Squad move-order pulsing ripple markers
	for squad in last_snapshot.get("squads", []):
		var target := _point(squad.get("target_pos", []))
		if target != Vector2.ZERO:
			var r_anim := 4.0 + fmod(_sway_time * 14.0, 10.0)
			var r_alpha := clampf(1.0 - (r_anim - 4.0) / 10.0, 0.0, 1.0)
			draw_arc(target, r_anim, 0.0, TAU, 20, Color("#9CE3D4", r_alpha * 0.8), 1.3)
			draw_arc(target, 6.0, 0.0, TAU, 18, Color("#9CE3D4", 0.55), 1.0)
			draw_line(target + Vector2(-3.0, 0.0), target + Vector2(3.0, 0.0), Color("#D9FFF6"), 1.0)
			draw_line(target + Vector2(0.0, -3.0), target + Vector2(0.0, 3.0), Color("#D9FFF6"), 1.0)

	# Selection box drag rect
	if drag_active:
		draw_rect(drag_world_rect, Color(0.48, 0.71, 0.92, 0.16))
		draw_rect(drag_world_rect, Color("#7AB6EB"), false, 1.0)

	# Tactical order AoE preview ring
	if order_preview_active and order_preview_radius > 0.0:
		var pc := order_preview_color
		draw_circle(order_preview_pos, order_preview_radius, Color(pc.r, pc.g, pc.b, 0.12))
		draw_arc(order_preview_pos, order_preview_radius, 0.0, TAU, 48, Color(pc.r, pc.g, pc.b, 0.85), 1.8)
		draw_line(order_preview_pos + Vector2(-6.0, 0.0), order_preview_pos + Vector2(6.0, 0.0), pc, 1.2)
		draw_line(order_preview_pos + Vector2(0.0, -6.0), order_preview_pos + Vector2(0.0, 6.0), pc, 1.2)


func _point(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO
