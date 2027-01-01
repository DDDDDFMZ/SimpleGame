class_name BattleView
extends Node2D

signal camera_shake_requested(intensity: float, duration: float)

const AppThemeScript := preload("res://ui/theme/app_theme.gd")
const MapRendererScript := preload("res://view/map_renderer.gd")
const TerrainTilesetFactoryScript := preload("res://view/terrain_tileset_factory.gd")
const MapPaletteScript := preload("res://view/map_palette.gd")
const UnitViewScript := preload("res://view/unit_view.gd")
const VfxLayerScript := preload("res://view/vfx_layer.gd")
const FOG_SHADER_PATH := "res://assets/art/shaders/fog_tide.gdshader"
const MAX_CORPSES := 48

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
var _corpses: Array = []
var _fog_rect: ColorRect
var _fog_mat: ShaderMaterial
var _glow_layer: Node2D
var _sway_time: float = 0.0
var _last_atmo: String = ""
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

	_glow_layer = _GlowOverlay.new()
	_glow_layer.name = "GlowLayer"
	_glow_layer.z_index = 14
	(_glow_layer as _GlowOverlay).owner_view = self
	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow_layer.material = add_mat
	add_child(_glow_layer)

	_fog_rect = ColorRect.new()
	_fog_rect.name = "FogTideOverlay"
	_fog_rect.z_index = 18
	_fog_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fog_rect.color = Color.WHITE
	_fog_rect.position = Vector2.ZERO
	_fog_rect.size = Vector2(1600.0, 900.0)
	var fog_shader: Shader = null
	if ResourceLoader.exists(FOG_SHADER_PATH):
		fog_shader = load(FOG_SHADER_PATH) as Shader
	if fog_shader == null:
		var code := FileAccess.get_file_as_string(FOG_SHADER_PATH)
		if not code.is_empty():
			var s := Shader.new()
			s.code = code
			fog_shader = s
	if fog_shader != null:
		_fog_mat = ShaderMaterial.new()
		_fog_mat.shader = fog_shader
		_fog_rect.material = _fog_mat
		_apply_atmosphere_params("ash_afternoon")
	add_child(_fog_rect)


func _exit_tree() -> void:
	reset_view()
	if _fog_rect != null:
		_fog_rect.material = null
	if _glow_layer != null:
		_glow_layer.material = null
		(_glow_layer as _GlowOverlay).owner_view = null
	_fog_mat = null
	clear_cache()
	UnitViewScript.clear_cache()
	VfxLayerScript.clear_cache()
	MapPaletteScript.clear_cache()
	TerrainTilesetFactoryScript.clear_cache()
	MapRendererScript.clear_cache()


func set_visual_paused(value: bool) -> void:
	visual_paused = value
	if map_renderer != null:
		map_renderer.visual_paused = value
	if vfx_layer != null:
		vfx_layer.visual_paused = value
	for uv in unit_views.values():
		uv.visual_paused = value
	for cv in _corpses:
		if is_instance_valid(cv):
			cv.visual_paused = value


func _process(delta: float) -> void:
	if visual_paused or (runner != null and runner.paused):
		return
	_sway_time += delta
	if _fog_mat != null:
		_fog_mat.set_shader_parameter("u_time", _sway_time)
	if _glow_layer != null:
		_glow_layer.queue_redraw()

	# Clean up expired corpses
	if not _corpses.is_empty():
		var alive_corpses: Array = []
		for cv in _corpses:
			if not is_instance_valid(cv):
				continue
			if cv.is_corpse_expired():
				if cv.get_parent() != null:
					cv.get_parent().remove_child(cv)
				cv.queue_free()
			else:
				alive_corpses.append(cv)
		_corpses = alive_corpses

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


func notify_unit_hit(unit_id: int, from_left: bool = false) -> void:
	var view: UnitView = unit_views.get(unit_id)
	if view != null:
		view.trigger_hit(from_left)


func request_camera_shake(intensity: float, duration: float) -> void:
	camera_shake_requested.emit(intensity, duration)


func notify_base_hit(team: int, base_id: String) -> void:
	var key := base_id if base_id != "" else ("p_base" if team == 0 else "e_base")
	_camp_flash[key] = 0.22
	request_camera_shake(3.0, 0.22)


func corpse_count() -> int:
	return _corpses.size()


func reset_view() -> void:
	for view in unit_views.values():
		if view.get_parent() != null:
			view.get_parent().remove_child(view)
		view.queue_free()
	unit_views.clear()
	for cv in _corpses:
		if is_instance_valid(cv):
			if cv.get_parent() != null:
				cv.get_parent().remove_child(cv)
			cv.queue_free()
	_corpses.clear()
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
	_last_atmo = ""
	drag_active = false
	drag_world_rect = Rect2()
	order_preview_active = false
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
		var ww := float(snapshot.get("world_width", map.get("world_width", 1600.0)))
		var wh := float(snapshot.get("world_height", map.get("world_height", 900.0)))
		if _fog_rect != null:
			_fog_rect.size = Vector2(ww, wh)
		var atmo := String(map.get("atmosphere", ""))
		if atmo != _last_atmo:
			_last_atmo = atmo
			_apply_atmosphere_params(atmo)
		vfx_layer.set_world_size(Vector2(ww, wh))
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
			unit_views.erase(id)
			old_v.start_death()
			_corpses.append(old_v)
			while _corpses.size() > MAX_CORPSES:
				var oldest: UnitView = _corpses.pop_front()
				if is_instance_valid(oldest):
					if oldest.get_parent() != null:
						oldest.get_parent().remove_child(oldest)
					oldest.queue_free()


func _draw() -> void:
	var map: Dictionary = last_snapshot.get("map", {})
	var world_w := float(last_snapshot.get("world_width", map.get("world_width", 1600.0)))
	var world_h := float(last_snapshot.get("world_height", map.get("world_height", 900.0)))
	# Atmospheric dark-mist perimeter framing
	draw_rect(Rect2(0.0, 0.0, world_w, world_h), Color("#14101C", 0.65), false, 4.0)
	draw_rect(Rect2(0.0, 0.0, world_w, world_h), Color("#4A4658", 0.8), false, 1.5)

	# Dynamic tidal shoal overlay
	var tide_state: Dictionary = last_snapshot.get("tide_state", {})
	if bool(tide_state.get("enabled", false)):
		var tphase := String(tide_state.get("phase", "low"))
		var rows: Array = map.get("terrain_rows", [])
		var cs := float(map.get("cell_size", 20.0))
		if tphase == "rising" or tphase == "high":
			var pulse := 0.5 + 0.5 * sin(_sway_time * (8.0 if tphase == "rising" else 3.0))
			var fill_col := Color(0.18, 0.42, 0.52, 0.22 + 0.16 * pulse) if tphase == "rising" else Color(0.09, 0.26, 0.36, 0.62 + 0.08 * pulse)
			for ry in range(rows.size()):
				var row_s := String(rows[ry])
				for rx in range(row_s.length()):
					if row_s.substr(rx, 1) == "t":
						draw_rect(Rect2(rx * cs, ry * cs, cs, cs), fill_col)
						if tphase == "high" and (rx + ry) % 2 == 0:
							draw_line(Vector2(rx * cs + 3.0, ry * cs + cs * 0.5), Vector2(rx * cs + cs - 4.0, ry * cs + cs * 0.5), Color(0.72, 0.90, 0.95, 0.34), 1.0)

	# Chapter 2+ story-driven economic strongpoints
	for en in last_snapshot.get("econ_nodes", []):
		if not (en is Dictionary):
			continue
		var ep := _point(en.get("pos", []))
		var er := float(en.get("radius", 64.0))
		var ekind := String(en.get("kind", "star_lighthouse"))
		var eowner := String(en.get("owner", "neutral"))
		var prog := clampf(float(en.get("capture_progress", 0.0)), 0.0, 1.0)
		var ring_col := Color("#9E9CA8")
		if eowner == "player":
			ring_col = Color("#6CE6DC")
		elif eowner == "enemy":
			ring_col = Color("#E86F64")
		elif eowner == "destroyed":
			ring_col = Color("#5A5660")
		draw_circle(ep, er, Color(ring_col.r, ring_col.g, ring_col.b, 0.07))
		draw_arc(ep, er, 0.0, TAU, 36, Color(ring_col.r, ring_col.g, ring_col.b, 0.48), 1.3)
		if prog > 0.01 and eowner != "destroyed":
			draw_arc(ep, 20.0, -PI * 0.5, -PI * 0.5 + TAU * prog, 24, Color("#F5D46B") if eowner != "player" else Color("#6CE6DC"), 2.4)
		if ekind == "star_lighthouse":
			var rev_r := float(en.get("reveal_radius", 180.0))
			if eowner == "player" and rev_r > 0.0:
				draw_arc(ep, rev_r, 0.0, TAU, 48, Color("#7CF0EA", 0.25), 1.2)
			draw_rect(Rect2(ep.x - 7.0, ep.y - 18.0, 14.0, 20.0), Color("#343A4A"))
			draw_circle(ep + Vector2(0.0, -18.0), 6.0, Color("#7CF0EA") if eowner == "player" else Color("#8A8E96"))
		elif ekind == "salt_warehouse":
			draw_rect(Rect2(ep.x - 13.0, ep.y - 9.0, 26.0, 18.0), Color("#7A5A3A"))
			draw_rect(Rect2(ep.x - 11.0, ep.y - 7.0, 22.0, 10.0), Color("#D6CFB8"))
			draw_rect(Rect2(ep.x - 13.0, ep.y - 9.0, 26.0, 18.0), Color("#241911"), false, 1.3)
			var p_int := float(en.get("payout_interval", 25.0))
			if eowner == "player" and p_int > 0.0:
				var p_left := clampf(float(en.get("payout_timer", 0.0)) / p_int, 0.0, 1.0)
				draw_arc(ep, 17.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - p_left), 20, Color("#F5D46B"), 2.0)
		elif ekind == "tide_caravan":
			draw_rect(Rect2(ep.x - 11.0, ep.y - 5.0, 22.0, 10.0), Color("#6A4B31"))
			draw_circle(ep, 4.0, Color("#F5D46B"))
			if en.has("caravan") and en["caravan"] is Dictionary:
				var cv: Dictionary = en["caravan"]
				var cp := _point(cv.get("pos", []))
				var chp := float(cv.get("hp", 0.0))
				var cmax := maxf(1.0, float(cv.get("max_hp", 220.0)))
				draw_arc(cp, 95.0, 0.0, TAU, 36, Color("#F5D46B", 0.35 if bool(cv.get("escorted", false)) else 0.16), 1.0)
				draw_rect(Rect2(cp.x - 11.0, cp.y - 6.0, 22.0, 12.0), Color("#8A6840"))
				draw_rect(Rect2(cp.x - 8.0, cp.y - 5.0, 16.0, 8.0), Color("#E6DEC8"))
				draw_rect(Rect2(cp.x - 11.0, cp.y - 6.0, 22.0, 12.0), Color("#14101C"), false, 1.2)
				draw_rect(Rect2(cp.x - 12.0, cp.y - 12.0, 24.0, 3.0), Color("#14101C", 0.85))
				draw_rect(Rect2(cp.x - 11.0, cp.y - 11.0, 22.0 * clampf(chp / cmax, 0.0, 1.0), 1.5), Color("#82DC96"))
		elif ekind == "soul_furnace":
			var fc := Color("#E86F64") if eowner != "destroyed" else Color("#525056")
			draw_arc(ep, 18.0, 0.0, TAU, 24, fc, 2.0)
		var elbl := String(en.get("name_cn", ""))
		if elbl != "":
			draw_string(font, ep + Vector2(-24.0, -24.0), elbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#14101C"))
			draw_string(font, ep + Vector2(-25.0, -25.0), elbl, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, ring_col)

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


func _apply_atmosphere_params(atmo: String) -> void:
	if _fog_mat == null:
		return
	var fog_col := Color(0.56, 0.66, 0.74, 1.0)
	var tint_col := Color(0.18, 0.22, 0.30, 0.04)
	var density := 0.11
	var vig := 0.24
	var wind := Vector2(0.022, 0.006)
	match atmo:
		"ash_afternoon":
			fog_col = Color(0.76, 0.64, 0.50, 1.0)
			tint_col = Color(0.52, 0.34, 0.18, 0.04)
			density = 0.09
			vig = 0.20
			wind = Vector2(0.018, 0.004)
		"harbor_dusk":
			fog_col = Color(0.74, 0.58, 0.42, 1.0)
			tint_col = Color(0.56, 0.36, 0.16, 0.05)
			density = 0.10
			vig = 0.24
			wind = Vector2(0.020, 0.005)
		"mist_dusk":
			fog_col = Color(0.52, 0.66, 0.78, 1.0)
			tint_col = Color(0.20, 0.30, 0.44, 0.07)
			density = 0.15
			vig = 0.30
			wind = Vector2(0.028, 0.008)
		"night_raid":
			fog_col = Color(0.32, 0.46, 0.66, 1.0)
			tint_col = Color(0.08, 0.14, 0.28, 0.11)
			density = 0.17
			vig = 0.38
			wind = Vector2(0.032, 0.012)
		"storm_gorge":
			fog_col = Color(0.42, 0.56, 0.68, 1.0)
			tint_col = Color(0.12, 0.20, 0.28, 0.08)
			density = 0.16
			vig = 0.32
			wind = Vector2(0.045, 0.016)
		"altar_storm":
			fog_col = Color(0.30, 0.62, 0.70, 1.0)
			tint_col = Color(0.10, 0.20, 0.28, 0.10)
			density = 0.19
			vig = 0.36
			wind = Vector2(0.048, 0.018)
		"night_mist":
			fog_col = Color(0.36, 0.56, 0.72, 1.0)
			tint_col = Color(0.08, 0.18, 0.30, 0.12)
			density = 0.20
			vig = 0.40
			wind = Vector2(0.026, 0.010)
		"sunken_tide":
			fog_col = Color(0.28, 0.56, 0.64, 1.0)
			tint_col = Color(0.08, 0.20, 0.26, 0.11)
			density = 0.17
			vig = 0.34
			wind = Vector2(0.030, 0.012)
	_fog_mat.set_shader_parameter("u_fog_color", fog_col)
	_fog_mat.set_shader_parameter("u_tint_color", tint_col)
	_fog_mat.set_shader_parameter("u_fog_density", density)
	_fog_mat.set_shader_parameter("u_vignette_strength", vig)
	_fog_mat.set_shader_parameter("u_wind_dir", wind)


func _point(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO


class _GlowOverlay extends Node2D:
	var owner_view: BattleView

	func _draw() -> void:
		if owner_view == null:
			return
		var t := owner_view._sway_time
		var snap: Dictionary = owner_view.last_snapshot
		var map: Dictionary = snap.get("map", {})
		var bases: Array = snap.get("bases", [])
		if bases.is_empty():
			bases = map.get("bases", [])
		for base in bases:
			var pos := owner_view._point(base.get("pos", []))
			var team := int(base.get("team", -1))
			var flicker := 0.10 + 0.05 * sin(t * 7.5 + float(team) * 2.1)
			var brazier := pos + Vector2(-10.0 if team == 0 else 14.0, -14.0)
			draw_circle(brazier, 34.0, Color("#F2A03D", flicker * 0.42))
			draw_circle(brazier, 18.0, Color("#FFBE5C", flicker))
		for prop in map.get("props", []):
			if String(prop.get("type", "")) == "altar":
				var p := owner_view._point(prop.get("pos", []))
				var radius := float(prop.get("radius", 12.0))
				var pulse := 0.14 + 0.07 * sin(t * 2.8 + p.x * 0.01)
				draw_circle(p, radius + 34.0, Color("#3EC8D4", pulse * 0.35))
				draw_circle(p, radius + 16.0, Color("#78F0F2", pulse * 0.72))
		for en in snap.get("econ_nodes", []):
			if en is Dictionary and String(en.get("kind", "")) == "star_lighthouse" and String(en.get("owner", "")) == "player":
				var ep := owner_view._point(en.get("pos", []))
				var lpulse := 0.16 + 0.07 * sin(t * 2.6 + ep.x * 0.02)
				draw_circle(ep + Vector2(0.0, -18.0), 46.0, Color("#4AC4C8", lpulse * 0.38))
				draw_circle(ep + Vector2(0.0, -18.0), 22.0, Color("#9CF4F2", lpulse * 0.75))
