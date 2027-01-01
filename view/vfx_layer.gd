class_name VfxLayer
extends Node2D

## Fixed-size pooled VFX overlay consuming BattleSnapshot events and rendering
## directional typed projectiles, slashes, sparks, dust puffs, heal crosses,
## ambush leaf bursts, arcane splash ripples, base hit flares, and promotion pulses.

const UnitViewScript := preload("res://view/unit_view.gd")
const AppThemeScript := preload("res://ui/theme/app_theme.gd")
const PROJECTILES_PATH := "res://assets/art/vfx/projectiles.png"

const POOL_PROJ := 64
const POOL_FX := 96
const POOL_TEXT := 48

const PROJ_RECTS := {
	"arrow": Rect2(0, 0, 16, 16),
	"heavy_bolt": Rect2(16, 0, 16, 16),
	"arcane_orb": Rect2(32, 0, 16, 16),
	"lead_shot": Rect2(48, 0, 16, 16),
}

static var _proj_tex: Texture2D = null
static var _tex_loaded: bool = false

var _proj_pool: Array[Sprite2D] = []
var _proj_prev: Dictionary = {}
var _proj_curr: Dictionary = {}
var _proj_dir: Dictionary = {}
var _proj_meta: Dictionary = {}
var _proj_trail: Dictionary = {}
var _proj_active_list: Array = []

var _fx_pool: Array[Dictionary] = []
var _float_texts: Array[Dictionary] = []
var _last_event_tick: int = -1
var _wave_banner_timer: float = 0.0
var _wave_banner_num: int = 0
var _world_size: Vector2 = Vector2(1600.0, 900.0)
var _source_def_cache: Dictionary = {}
var _font: Font = null
var visual_paused: bool = false


static func clear_cache() -> void:
	_proj_tex = null
	_tex_loaded = false


static func _get_proj_tex() -> Texture2D:
	if not _tex_loaded:
		_tex_loaded = true
		_proj_tex = UnitViewScript.load_pixel_texture(PROJECTILES_PATH)
	return _proj_tex


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for i in range(POOL_PROJ):
		var sp := Sprite2D.new()
		sp.name = "Proj_%d" % i
		sp.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sp.region_enabled = true
		sp.visible = false
		add_child(sp)
		_proj_pool.append(sp)
	for i in range(POOL_FX):
		_fx_pool.append({"active": false})
	for i in range(POOL_TEXT):
		_float_texts.append({"active": false})
	_font = AppThemeScript.get_font()


func _exit_tree() -> void:
	reset()
	for sp in _proj_pool:
		sp.texture = null


func reset() -> void:
	_proj_prev.clear()
	_proj_curr.clear()
	_proj_dir.clear()
	_proj_meta.clear()
	_proj_trail.clear()
	_proj_active_list.clear()
	_source_def_cache.clear()
	_last_event_tick = -1
	_wave_banner_timer = 0.0
	for sp in _proj_pool:
		sp.visible = false
	for fx in _fx_pool:
		fx["active"] = false
	for ft in _float_texts:
		ft["active"] = false
	queue_redraw()


func set_world_size(size: Vector2) -> void:
	if size.x > 0.0 and size.y > 0.0:
		_world_size = size


func sync_projectiles(proj_list: Array, battle_view: Node = null) -> void:
	var seen := {}
	_proj_active_list = proj_list
	for p in proj_list:
		var id := int(p.get("id", -1))
		if id < 0:
			continue
		seen[id] = true
		var pt := _pt(p.get("pos", []))
		if _proj_curr.has(id):
			var prev_pt: Vector2 = _proj_curr[id]
			var d := pt - prev_pt
			if d.length_squared() > 0.04:
				_proj_dir[id] = d.normalized()
			_proj_prev[id] = prev_pt
		else:
			_proj_prev[id] = pt
			_proj_dir[id] = Vector2.RIGHT if int(p.get("team", 0)) == 0 else Vector2.LEFT
		_proj_curr[id] = pt
		_proj_meta[id] = p
		var trail: Array = _proj_trail.get(id, [])
		if trail.is_empty() or (trail[trail.size() - 1] as Vector2).distance_squared_to(pt) > 1.0:
			trail.append(pt)
			while trail.size() > 3:
				trail.remove_at(0)
		_proj_trail[id] = trail
		if not _source_def_cache.has(id) and battle_view != null:
			var src_id := int(p.get("source_id", -1))
			var uv: Variant = battle_view.unit_views.get(src_id) if "unit_views" in battle_view else null
			if uv != null:
				_source_def_cache[id] = String(uv.data.get("def_id", ""))

	for id in _proj_curr.keys():
		if not seen.has(id):
			# Spawn crisp arcane impact pop if arcane orb disappears
			var meta: Dictionary = _proj_meta.get(id, {})
			if String(meta.get("source_passive", "")) == "splash":
				_spawn_ring(_proj_curr[id], 50.0, 0.28, Color("#9CE3D4", 0.85), 2.0)
				_spawn_burst(_proj_curr[id], 6, Color("#7FD6C8"), 38.0, 0.25, 2.5)
			_proj_curr.erase(id)
			_proj_prev.erase(id)
			_proj_dir.erase(id)
			_proj_meta.erase(id)
			_proj_trail.erase(id)
			_source_def_cache.erase(id)


func update_projectiles_visual(alpha: float) -> void:
	var tex := _get_proj_tex()
	var used := 0
	for p in _proj_active_list:
		if used >= POOL_PROJ:
			break
		var id := int(p.get("id", -1))
		if not _proj_curr.has(id):
			continue
		var sp: Sprite2D = _proj_pool[used]
		used += 1
		var curr_p: Vector2 = _proj_curr[id]
		var prev_p: Vector2 = _proj_prev.get(id, curr_p)
		var pos := prev_p.lerp(curr_p, clampf(alpha, 0.0, 1.0))
		var style := _projectile_style_for(p)
		if tex != null:
			sp.texture = tex
			sp.region_rect = PROJ_RECTS.get(style, PROJ_RECTS["arrow"])
			sp.position = pos
			sp.rotation = (_proj_dir.get(id, Vector2.RIGHT) as Vector2).angle()
			if int(p.get("team", 0)) != 0 and style == "arcane_orb":
				sp.modulate = Color("#FF9A92")
			else:
				sp.modulate = Color.WHITE
			sp.visible = true
		else:
			sp.visible = false
	for i in range(used, POOL_PROJ):
		_proj_pool[i].visible = false


func consume_events(events: Array, battle_view: Node) -> void:
	var max_tick := _last_event_tick
	for ev in events:
		if not (ev is Dictionary):
			continue
		var ev_tick := int(ev.get("tick", -1))
		if ev_tick >= 0 and ev_tick <= _last_event_tick:
			continue
		if ev_tick > max_tick:
			max_tick = ev_tick
		var etype := String(ev.get("type", ""))
		var pos := _pt(ev.get("pos", []))
		var payload: Dictionary = ev.get("payload", {})
		match etype:
			"unit_attacked":
				var src_id := int(payload.get("source_id", -1))
				if battle_view != null and battle_view.has_method("notify_unit_attack"):
					battle_view.notify_unit_attack(src_id)
				if bool(payload.get("is_charge", false)):
					_spawn_ring(pos, 18.0, 0.25, Color("#F5D46B", 0.85), 1.8)
			"unit_damaged":
				var tgt_id := int(payload.get("target_id", -1))
				var src_id := int(payload.get("source_id", -1))
				var from_left := false
				if battle_view != null and "unit_views" in battle_view:
					var sv: Variant = battle_view.unit_views.get(src_id)
					var tv: Variant = battle_view.unit_views.get(tgt_id)
					if sv != null and tv != null:
						from_left = sv.position.x <= tv.position.x
				if battle_view != null and battle_view.has_method("notify_unit_hit"):
					battle_view.notify_unit_hit(tgt_id, from_left)
				var atk_type := String(payload.get("attack_type", "melee"))
				var is_charge := bool(payload.get("is_charge", false))
				var is_splash := bool(payload.get("is_splash", false))
				var amt := int(round(float(payload.get("amount", 0.0))))
				if amt > 0:
					var tgt_team := int(payload.get("team", 1))
					var fcol := Color("#F4EFE6")
					var ftxt := str(amt)
					if is_charge:
						fcol = Color("#F5D46B")
						ftxt = "%d!" % amt
					elif is_splash:
						fcol = Color("#9CE3D4")
					elif tgt_team == 0:
						fcol = Color("#F28B82")
					_spawn_float_text(pos + Vector2(0.0, -14.0), ftxt, fcol, 0.65)
				if is_splash:
					_spawn_ring(pos, 26.0, 0.22, Color("#9CE3D4", 0.72), 1.4)
				elif is_charge:
					_spawn_ring(pos, 20.0, 0.22, Color("#F5D46B", 0.90), 2.0)
					_spawn_burst(pos, 6, Color("#F5D46B"), 46.0, 0.22, 2.0)
					if battle_view != null and battle_view.has_method("request_camera_shake"):
						battle_view.request_camera_shake(1.1, 0.09)
				elif atk_type == "melee":
					_spawn_slash(pos, int(payload.get("team", 0)))
				else:
					_spawn_burst(pos, 4, Color("#FFF0A6"), 36.0, 0.16, 1.8)
				if not is_charge and bool(payload.get("is_elite", false)) and battle_view != null and battle_view.has_method("request_camera_shake"):
					battle_view.request_camera_shake(0.9, 0.08)
			"unit_killed":
				_spawn_burst(pos, 8, Color("#8A8498"), 28.0, 0.42, 3.0)
				_spawn_ring(pos, 14.0, 0.30, Color("#14101C", 0.65), 1.6)
				if (bool(payload.get("is_elite", false)) or bool(payload.get("is_target", false))) and battle_view != null and battle_view.has_method("request_camera_shake"):
					battle_view.request_camera_shake(1.8, 0.14)
			"unit_healed":
				_spawn_heal_crosses(pos)
				var hamt := int(round(float(payload.get("amount", 0.0))))
				if hamt > 0:
					_spawn_float_text(pos + Vector2(0.0, -15.0), "+%d" % hamt, Color("#82DC96"), 0.72)
			"ambush_triggered":
				_spawn_ring(pos, 32.0, 0.36, Color("#F5D46B", 0.90), 2.0)
				_spawn_burst(pos, 10, Color("#468462"), 48.0, 0.45, 2.5)
				_spawn_burst(pos, 5, Color("#2F5E48"), 32.0, 0.38, 2.2)
				_spawn_float_text(pos + Vector2(0.0, -20.0), "伏击!", Color("#9CE3D4"), 0.85)
			"base_hit":
				var bteam := int(payload.get("team", 0))
				var bid := String(payload.get("base_id", ""))
				if battle_view != null and battle_view.has_method("notify_base_hit"):
					battle_view.notify_base_hit(bteam, bid)
				_spawn_ring(pos, 44.0, 0.35, Color("#E86F64", 0.92), 2.5)
				_spawn_burst(pos, 10, Color("#E08A3C"), 55.0, 0.36, 2.6)
			"promoted":
				_spawn_ring(pos, 52.0, 0.55, Color("#F5D46B", 0.95), 2.4)
				_spawn_burst(pos, 12, Color("#F5D46B"), 40.0, 0.55, 2.4)
			"forge_upgraded":
				_spawn_ring(pos, 38.0, 0.45, Color("#F5D46B", 0.90), 2.0)
				_spawn_burst(pos, 10, Color("#D9A441"), 44.0, 0.42, 2.2)
			"blight_burst":
				var br := maxf(24.0, float(payload.get("radius", 56.0)))
				_spawn_ring(pos, br, 0.40, Color("#4AC4C8", 0.85), 2.4)
				_spawn_burst(pos, 12, Color("#304044"), 52.0, 0.48, 3.0)
				if battle_view != null and battle_view.has_method("request_camera_shake"):
					battle_view.request_camera_shake(1.8, 0.14)
			"altar_pulse":
				_spawn_ring(pos, 86.0, 0.70, Color("#56DCE0", 0.65), 2.0)
			"altar_shattered":
				_spawn_ring(pos, 96.0, 0.75, Color("#F5D46B", 0.95), 3.2)
				_spawn_burst(pos, 18, Color("#78F0F2"), 75.0, 0.65, 3.2)
				_spawn_float_text(pos + Vector2(0.0, -24.0), "+%d金!" % int(payload.get("gold", 90)), Color("#F5D46B"), 1.0)
				if battle_view != null and battle_view.has_method("request_camera_shake"):
					battle_view.request_camera_shake(4.5, 0.35)
			"boss_phase_changed":
				_spawn_ring(pos, 130.0, 0.75, Color("#98F4F6", 0.95), 3.4)
				_spawn_burst(pos, 18, Color("#D6D2C4"), 82.0, 0.60, 3.0)
				_spawn_float_text(pos + Vector2(0.0, -28.0), "破盾狂暴!", Color("#E86F64"), 1.05)
				if battle_view != null and battle_view.has_method("request_camera_shake"):
					battle_view.request_camera_shake(4.0, 0.30)
			"drowned_burst":
				var dr := maxf(24.0, float(payload.get("radius", 64.0)))
				_spawn_ring(pos, dr, 0.45, Color("#6CE6DC", 0.85), 2.2)
				_spawn_burst(pos, 12, Color("#88F4F0"), 56.0, 0.46, 2.6)
				_spawn_float_text(pos + Vector2(0.0, -18.0), "冻潮", Color("#88F4F0"), 0.85)
			"econ_node_captured":
				_spawn_ring(pos, 68.0, 0.65, Color("#6CE6DC", 0.95), 2.8)
				_spawn_burst(pos, 14, Color("#8AF5EC"), 54.0, 0.55, 2.6)
				_spawn_float_text(pos + Vector2(0.0, -26.0), "已控制", Color("#6CE6DC"), 1.0)
			"econ_node_lost":
				_spawn_ring(pos, 64.0, 0.55, Color("#E86F64", 0.90), 2.4)
				_spawn_float_text(pos + Vector2(0.0, -26.0), "失守!", Color("#E86F64"), 1.0)
			"econ_node_payout":
				_spawn_ring(pos, 42.0, 0.45, Color("#F5D46B", 0.90), 2.0)
				_spawn_float_text(pos + Vector2(0.0, -22.0), "+%d金" % int(payload.get("gold", 45)), Color("#F5D46B"), 0.95)
			"caravan_arrived":
				_spawn_ring(pos, 58.0, 0.60, Color("#F5D46B", 0.95), 2.6)
				_spawn_float_text(pos + Vector2(0.0, -24.0), "+%d金!" % int(payload.get("gold", 80)), Color("#F5D46B"), 1.05)
			"caravan_raided":
				_spawn_ring(pos, 64.0, 0.55, Color("#E86F64", 0.92), 2.6)
				_spawn_burst(pos, 12, Color("#E08A3C"), 50.0, 0.48, 2.6)
				_spawn_float_text(pos + Vector2(0.0, -24.0), "商队遭劫!", Color("#E86F64"), 1.0)
				if battle_view != null and battle_view.has_method("request_camera_shake"):
					battle_view.request_camera_shake(2.6, 0.20)
			"econ_node_destroyed":
				_spawn_ring(pos, 96.0, 0.75, Color("#F5D46B", 0.95), 3.2)
				_spawn_burst(pos, 18, Color("#78F0F2"), 75.0, 0.65, 3.2)
				_spawn_float_text(pos + Vector2(0.0, -26.0), "+%d金!" % int(payload.get("gold", 90)), Color("#F5D46B"), 1.05)
				if battle_view != null and battle_view.has_method("request_camera_shake"):
					battle_view.request_camera_shake(4.2, 0.32)
			"tide_warning":
				if battle_view != null and battle_view.has_method("request_camera_shake"):
					battle_view.request_camera_shake(1.6, 0.25)
			"tactical_order_used":
				var oid := String(payload.get("order_id", ""))
				var orad := maxf(24.0, float(payload.get("radius", 60.0)))
				if oid == "field_heal":
					_spawn_ring(pos, orad, 0.60, Color("#82DC96", 0.85), 2.2)
					_spawn_heal_crosses(pos)
				elif oid == "march_drum":
					_spawn_ring(pos, orad, 0.55, Color("#F5D46B", 0.88), 2.4)
					_spawn_burst(pos, 12, Color("#E08A3C"), 60.0, 0.40, 2.4)
				elif oid == "signal_flare":
					_spawn_ring(pos, orad, 0.65, Color("#9CE3D4", 0.90), 2.2)
					_spawn_burst(pos, 14, Color("#D9FFF6"), 68.0, 0.45, 2.2)
				else:
					_spawn_ring(pos, 36.0, 0.45, Color("#F5D46B", 0.92), 2.2)
					_spawn_burst(pos, 10, Color("#F5D46B"), 42.0, 0.40, 2.4)
			"unit_dismissed":
				_spawn_burst(pos, 6, Color("#C9B790"), 22.0, 0.32, 2.0)
			"wave_started":
				_wave_banner_timer = 0.85
				_wave_banner_num = int(payload.get("wave", 0))
	_last_event_tick = max_tick


func _process(delta: float) -> void:
	if visual_paused:
		return
	var dirty := false
	if _wave_banner_timer > 0.0:
		_wave_banner_timer = maxf(0.0, _wave_banner_timer - delta)
		dirty = true
	for fx in _fx_pool:
		if not bool(fx.get("active", false)):
			continue
		dirty = true
		fx["t"] = float(fx["t"]) + delta
		if float(fx["t"]) >= float(fx["dur"]):
			fx["active"] = false
			continue
		fx["pos"] = (fx["pos"] as Vector2) + (fx["vel"] as Vector2) * delta
	for ft in _float_texts:
		if not bool(ft.get("active", false)):
			continue
		dirty = true
		ft["t"] = float(ft["t"]) + delta
		if float(ft["t"]) >= float(ft["dur"]):
			ft["active"] = false
			continue
		ft["pos"] = (ft["pos"] as Vector2) + (ft["vel"] as Vector2) * delta
		ft["vel"] = (ft["vel"] as Vector2) * maxf(0.0, 1.0 - delta * 2.2)
	if not _proj_trail.is_empty():
		dirty = true
	if dirty:
		queue_redraw()


func _draw() -> void:
	# Lightweight projectile trails
	for id in _proj_trail.keys():
		var trail: Array = _proj_trail[id]
		if trail.size() < 2:
			continue
		var meta: Dictionary = _proj_meta.get(id, {})
		var style := _projectile_style_for(meta)
		var tcol := Color("#E9DFC0", 0.36)
		if style == "arcane_orb":
			tcol = Color("#FF9A92", 0.48) if int(meta.get("team", 0)) != 0 else Color("#8AE8DE", 0.48)
		elif style == "heavy_bolt":
			tcol = Color("#F5D46B", 0.42)
		for i in range(trail.size() - 1):
			var seg_a := float(i + 1) / float(trail.size())
			draw_line(trail[i], trail[i + 1], Color(tcol.r, tcol.g, tcol.b, tcol.a * seg_a), 1.4 if style == "arcane_orb" else 1.0)

	for fx in _fx_pool:
		if not bool(fx.get("active", false)):
			continue
		var prog := clampf(float(fx["t"]) / maxf(0.01, float(fx["dur"])), 0.0, 1.0)
		var inv := 1.0 - prog
		var col: Color = fx["color"]
		var kind := String(fx["kind"])
		var p: Vector2 = fx["pos"]
		if kind == "ring":
			var r := lerpf(3.0, float(fx["radius"]), 1.0 - inv * inv)
			draw_arc(p, r, 0.0, TAU, 24, Color(col.r, col.g, col.b, col.a * inv), maxf(1.0, float(fx["size"]) * inv))
		elif kind == "slash":
			var ang: float = float(fx["angle"])
			var sweep := lerpf(-0.9, 0.9, prog)
			draw_arc(p, 10.0, ang + sweep - 0.55, ang + sweep + 0.55, 8, Color(col.r, col.g, col.b, inv), 2.2)
			draw_arc(p, 8.0, ang + sweep - 0.35, ang + sweep + 0.35, 6, Color(1.0, 0.96, 0.85, inv * 0.85), 1.0)
		elif kind == "cross":
			var sz := float(fx["size"])
			var c := Color(col.r, col.g, col.b, col.a * inv)
			draw_rect(Rect2(p.x - 1.0, p.y - sz, 2.0, sz * 2.0), c)
			draw_rect(Rect2(p.x - sz, p.y - 1.0, sz * 2.0, 2.0), c)
		else: # square pixel particle / leaf / dust
			var sz := maxf(1.0, roundf(float(fx["size"]) * (0.55 + 0.45 * inv)))
			draw_rect(Rect2(p.x - sz * 0.5, p.y - sz * 0.5, sz, sz), Color(col.r, col.g, col.b, col.a * inv))

	if _wave_banner_timer > 0.0:
		var wp := clampf(_wave_banner_timer / 0.85, 0.0, 1.0)
		var ring_col := Color(0.91, 0.43, 0.39, wp * 0.45)
		draw_rect(Rect2(2.0, 2.0, maxf(16.0, _world_size.x - 4.0), maxf(16.0, _world_size.y - 4.0)), ring_col, false, 4.0)

	if _font == null:
		_font = AppThemeScript.get_font()
	if _font != null:
		for ft in _float_texts:
			if not bool(ft.get("active", false)):
				continue
			var prog := clampf(float(ft["t"]) / maxf(0.01, float(ft["dur"])), 0.0, 1.0)
			var alpha := 1.0 if prog < 0.55 else clampf((1.0 - prog) / 0.45, 0.0, 1.0)
			var p: Vector2 = ft["pos"]
			var col: Color = ft["color"]
			var txt := String(ft["text"])
			draw_string(_font, p + Vector2(-7.0, 1.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color(0.05, 0.04, 0.08, alpha * 0.92))
			draw_string(_font, p + Vector2(-8.0, 0.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color(col.r, col.g, col.b, alpha))


func active_float_text_count() -> int:
	var n := 0
	for ft in _float_texts:
		if bool(ft.get("active", false)):
			n += 1
	return n


func _alloc_float_text() -> Dictionary:
	for ft in _float_texts:
		if not bool(ft.get("active", false)):
			return ft
	return _float_texts[0]


func _spawn_float_text(pos: Vector2, text: String, color: Color, dur: float = 0.65) -> void:
	var ft := _alloc_float_text()
	var jitter_x := float(((int(pos.x) + _last_event_tick * 7) % 11) - 5)
	ft["active"] = true
	ft["pos"] = pos + Vector2(jitter_x, 0.0)
	ft["vel"] = Vector2(jitter_x * 1.2, -26.0)
	ft["t"] = 0.0
	ft["dur"] = maxf(0.2, dur)
	ft["text"] = text
	ft["color"] = color


func _alloc_fx() -> Dictionary:
	for fx in _fx_pool:
		if not bool(fx.get("active", false)):
			return fx
	return _fx_pool[0]


func _spawn_ring(pos: Vector2, radius: float, dur: float, color: Color, width: float) -> void:
	var fx := _alloc_fx()
	fx["active"] = true
	fx["kind"] = "ring"
	fx["pos"] = pos
	fx["vel"] = Vector2.ZERO
	fx["t"] = 0.0
	fx["dur"] = dur
	fx["radius"] = radius
	fx["size"] = width
	fx["color"] = color


func _spawn_slash(pos: Vector2, hit_team: int) -> void:
	var fx := _alloc_fx()
	fx["active"] = true
	fx["kind"] = "slash"
	fx["pos"] = pos
	fx["vel"] = Vector2.ZERO
	fx["t"] = 0.0
	fx["dur"] = 0.16
	fx["angle"] = PI if hit_team == 0 else 0.0
	fx["color"] = Color("#FFE7A8")
	fx["size"] = 2.0


func _spawn_heal_crosses(pos: Vector2) -> void:
	for i in range(3):
		var fx := _alloc_fx()
		fx["active"] = true
		fx["kind"] = "cross"
		fx["pos"] = pos + Vector2(float((i - 1) * 5), -2.0 - float(i) * 3.0)
		fx["vel"] = Vector2(float(i - 1) * 3.0, -18.0 - float(i) * 4.0)
		fx["t"] = 0.0
		fx["dur"] = 0.55
		fx["size"] = 2.5
		fx["color"] = Color("#82DC96", 0.95)


func _spawn_burst(pos: Vector2, count: int, color: Color, speed: float, dur: float, size_px: float) -> void:
	for i in range(count):
		var ang := float(i) / maxf(1.0, float(count)) * TAU + float(_last_event_tick % 5) * 0.25
		var fx := _alloc_fx()
		fx["active"] = true
		fx["kind"] = "px"
		fx["pos"] = pos
		fx["vel"] = Vector2(cos(ang), sin(ang)) * speed * (0.55 + 0.45 * float((i * 7) % 5) / 4.0)
		fx["t"] = 0.0
		fx["dur"] = dur
		fx["size"] = size_px
		fx["color"] = color


func _projectile_style_for(p: Dictionary) -> String:
	var passive := String(p.get("source_passive", ""))
	if passive == "splash":
		return "arcane_orb"
	if String(p.get("attack_type", "")) == "siege":
		return "heavy_bolt"
	var def_id := String(p.get("source_def_id", _source_def_cache.get(int(p.get("id", -1)), "")))
	if def_id != "":
		var meta := UnitViewScript.get_unit_meta(def_id)
		var st := String(meta.get("projectile_style", ""))
		if PROJ_RECTS.has(st):
			return st
	return "arrow"


func _pt(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2.ZERO
