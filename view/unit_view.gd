class_name UnitView
extends Node2D

const REGISTRY_PATH := "res://assets/art/visual_registry.json"
const DEFAULT_SHADER_PATH := "res://assets/art/shaders/unit_sprite.gdshader"
const OUTLINE_DEFAULT := Color("#14101C")
const OUTLINE_GOLD := Color("#F5D46B")
const OUTLINE_ELITE := Color("#D9A441")

static var _registry_loaded: bool = false
static var _unit_meta: Dictionary = {}
static var _textures: Dictionary = {}
static var _unit_icon_cache: Dictionary = {}
static var _shader: Shader = null

const DEATH_ANIM_S := 0.42
const CORPSE_HOLD_S := 5.0
const CORPSE_FADE_S := 1.0

var data: Dictionary = {}
var selected: bool = false
var visual_paused: bool = false
var is_dying: bool = false
var prev_pos: Vector2 = Vector2.ZERO
var curr_pos: Vector2 = Vector2.ZERO
var _has_pos: bool = false

var _sprite: Sprite2D
var _material: ShaderMaterial
var _loaded_def_id: String = ""
var _meta: Dictionary = {}
var _has_sprite: bool = false
var _facing_left: bool = false
var _move_speed: float = 0.0
var _anim_time: float = 0.0
var _attack_timer: float = 0.0
var _hit_flash_timer: float = 0.0
var _knock_timer: float = 0.0
var _knock_offset: Vector2 = Vector2.ZERO
var _death_elapsed: float = 0.0
var _concealed_curr: float = 0.0
var _shadow_rx: float = 6.0
var _shadow_ry: float = 2.4
var _frame_h: int = 24
var _anchor_y: int = 22


static func clear_cache() -> void:
	_textures.clear()
	_unit_icon_cache.clear()
	_unit_meta.clear()
	_shader = null
	_registry_loaded = false


static func _ensure_registry() -> void:
	if _registry_loaded:
		return
	_registry_loaded = true
	var text := FileAccess.get_file_as_string(REGISTRY_PATH)
	if not text.is_empty():
		var parsed: Variant = JSON.parse_string(text)
		if typeof(parsed) == TYPE_DICTIONARY:
			_unit_meta = parsed.get("units", {})
	var sh_path := DEFAULT_SHADER_PATH
	if ResourceLoader.exists(sh_path):
		_shader = load(sh_path) as Shader
	if _shader == null:
		var code := FileAccess.get_file_as_string(sh_path)
		if not code.is_empty():
			var s := Shader.new()
			s.code = code
			_shader = s


static func load_pixel_texture(res_path: String) -> Texture2D:
	if res_path == "":
		return null
	if _textures.has(res_path):
		return _textures[res_path]
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		tex = load(res_path) as Texture2D
	if tex == null:
		var abs_path := ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.load_from_file(abs_path)
			if img != null and not img.is_empty():
				tex = ImageTexture.create_from_image(img)
	_textures[res_path] = tex
	return tex


static func get_unit_meta(def_id: String) -> Dictionary:
	_ensure_registry()
	return _unit_meta.get(def_id, {})


static func make_unit_icon(def_id: String) -> AtlasTexture:
	if def_id == "":
		return null
	if _unit_icon_cache.has(def_id):
		return _unit_icon_cache[def_id]
	_ensure_registry()
	var meta: Dictionary = _unit_meta.get(def_id, {})
	if meta.is_empty():
		return null
	var tex := load_pixel_texture(String(meta.get("texture", "")))
	if tex == null:
		return null
	var fsz: Array = meta.get("frame_size", [24, 24])
	var fw := float(fsz[0]) if fsz.size() >= 1 else 24.0
	var fh := float(fsz[1]) if fsz.size() >= 2 else 24.0
	var at := AtlasTexture.new()
	at.atlas = tex
	at.region = Rect2(0.0, 0.0, fw, fh)
	_unit_icon_cache[def_id] = at
	return at


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite = Sprite2D.new()
	_sprite.name = "Sprite"
	_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite.centered = false
	_sprite.hframes = 4
	_sprite.vframes = 4
	_sprite.visible = false
	add_child(_sprite)


func _ready() -> void:
	_anim_time = fmod(float(get_instance_id()) * 0.37, 1.0)
	if not data.is_empty():
		_apply_visual_state()


func _exit_tree() -> void:
	if _sprite != null:
		_sprite.material = null
		_sprite.texture = null
	_material = null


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
		_facing_left = bool(data.get("facing_left", int(data.get("team", 0)) != 0))
		_move_speed = 0.0
	else:
		var delta_pos := new_pos - curr_pos
		_move_speed = delta_pos.length()
		if data.has("facing_left"):
			_facing_left = bool(data["facing_left"])
		elif absf(delta_pos.x) > 0.8:
			_facing_left = delta_pos.x < 0.0
		prev_pos = curr_pos
		curr_pos = new_pos
	position = curr_pos
	_sync_sprite_asset()
	_apply_visual_state()
	queue_redraw()


func apply_interpolation(alpha: float) -> void:
	if not _has_pos:
		return
	position = prev_pos.lerp(curr_pos, clampf(alpha, 0.0, 1.0))


func set_selected(value: bool) -> void:
	if selected == value:
		return
	selected = value
	_apply_visual_state()
	queue_redraw()


func trigger_attack() -> void:
	if is_dying:
		return
	_attack_timer = 0.36
	_anim_time = 0.0


func trigger_hit(from_left: bool = false) -> void:
	if is_dying:
		return
	_hit_flash_timer = 0.14
	_knock_timer = 0.10
	_knock_offset = Vector2(2.2 if from_left else -2.2, -0.8)


func start_death() -> void:
	if is_dying:
		return
	is_dying = true
	selected = false
	_death_elapsed = 0.0
	_attack_timer = 0.0
	_hit_flash_timer = 0.0
	_knock_timer = 0.0
	_concealed_curr = 0.0
	z_index = -1
	if _sprite != null:
		_sprite.position = Vector2.ZERO
		_sprite.frame_coords = Vector2i(0, 3)
	if _material != null:
		_material.set_shader_parameter("hit_flash", 0.35)
		_material.set_shader_parameter("concealed_amount", 0.0)
		_material.set_shader_parameter("outline_tint", OUTLINE_DEFAULT)
	queue_redraw()


func is_corpse_expired() -> bool:
	return is_dying and _death_elapsed >= (DEATH_ANIM_S + CORPSE_HOLD_S + CORPSE_FADE_S)


func _process(delta: float) -> void:
	if visual_paused:
		return
	if is_dying:
		_death_elapsed += delta
		if _has_sprite and _sprite != null:
			var col := 3
			if _death_elapsed < DEATH_ANIM_S:
				col = clampi(int(floor((_death_elapsed / DEATH_ANIM_S) * 4.0)), 0, 3)
			_sprite.frame_coords = Vector2i(col, 3)
			_sprite.flip_h = _facing_left
			_sprite.position = Vector2.ZERO
			if _material != null:
				var flash := clampf(1.0 - _death_elapsed / 0.16, 0.0, 1.0) * 0.45
				_material.set_shader_parameter("hit_flash", flash)
				_material.set_shader_parameter("concealed_amount", 0.0)
		var fade_start := DEATH_ANIM_S + CORPSE_HOLD_S
		if _death_elapsed > fade_start:
			var t := clampf((_death_elapsed - fade_start) / CORPSE_FADE_S, 0.0, 1.0)
			modulate.a = 1.0 - t
		else:
			modulate.a = 1.0
		return
	_anim_time += delta
	if _attack_timer > 0.0:
		_attack_timer = maxf(0.0, _attack_timer - delta)
	if _hit_flash_timer > 0.0:
		_hit_flash_timer = maxf(0.0, _hit_flash_timer - delta)
	if _knock_timer > 0.0:
		_knock_timer = maxf(0.0, _knock_timer - delta)
		if _sprite != null:
			var kt := _knock_timer / 0.10
			_sprite.position = _knock_offset * kt
	elif _sprite != null and _sprite.position != Vector2.ZERO:
		_sprite.position = Vector2.ZERO
	var concealed := bool(data.get("concealed", false))
	var team := int(data.get("team", 0))
	var target_conceal := (0.52 if team == 0 else 0.86) if concealed else 0.0
	if absf(_concealed_curr - target_conceal) > 0.005:
		_concealed_curr = lerpf(_concealed_curr, target_conceal, clampf(delta * 10.0, 0.0, 1.0))
	else:
		_concealed_curr = target_conceal

	if _has_sprite and _sprite != null:
		var state := String(data.get("state", "idle"))
		var row := 0
		var col := 0
		if _attack_timer > 0.0:
			row = 2
			var prog := 1.0 - (_attack_timer / 0.36)
			col = clampi(int(floor(prog * 4.0)), 0, 3)
		elif _hit_flash_timer > 0.08:
			row = 3
			col = 0
		elif _move_speed > 0.35 or state == "advance" or state == "move" or state == "seek":
			row = 1
			col = int(floor(_anim_time * 7.5)) % 4
		else:
			row = 0
			col = int(floor(_anim_time * 2.8)) % 4
		_sprite.frame_coords = Vector2i(col, row)
		_sprite.flip_h = _facing_left
		if _material != null:
			_material.set_shader_parameter("hit_flash", clampf(_hit_flash_timer / 0.14, 0.0, 1.0))
			_material.set_shader_parameter("concealed_amount", _concealed_curr)
			if bool(data.get("is_target", false)):
				var pulse := 0.5 + 0.5 * sin(_anim_time * 6.0)
				_material.set_shader_parameter("outline_tint", OUTLINE_ELITE.lerp(OUTLINE_GOLD, pulse))
	if bool(data.get("is_target", false)) or concealed:
		queue_redraw()


func _sync_sprite_asset() -> void:
	var def_id := String(data.get("def_id", ""))
	if def_id == _loaded_def_id:
		return
	_loaded_def_id = def_id
	_ensure_registry()
	_meta = _unit_meta.get(def_id, {})
	if _meta.is_empty():
		_has_sprite = false
		_sprite.visible = false
		return
	var tex := load_pixel_texture(String(_meta.get("texture", "")))
	if tex == null:
		_has_sprite = false
		_sprite.visible = false
		return
	var fsz: Array = _meta.get("frame_size", [24, 24])
	var fw := int(fsz[0]) if fsz.size() >= 1 else 24
	var fh := int(fsz[1]) if fsz.size() >= 2 else 24
	var anc: Array = _meta.get("anchor", [fw / 2, fh - 2])
	var ax := float(anc[0]) if anc.size() >= 1 else float(fw) * 0.5
	var ay := float(anc[1]) if anc.size() >= 2 else float(fh - 2)
	_frame_h = fh
	_anchor_y = int(ay)
	_shadow_rx = float(_meta.get("shadow_rx", 6.0))
	_shadow_ry = float(_meta.get("shadow_ry", 2.4))

	_sprite.texture = tex
	_sprite.hframes = int(_meta.get("cols", 4))
	_sprite.vframes = int(_meta.get("rows", 4))
	# Anchor feet near unit body_height * 0.35 so hitbox center remains balanced around unit torso
	var foot_offset_y := float(data.get("body_height", 18.0)) * 0.35
	_sprite.offset = Vector2(-ax, -ay + foot_offset_y)
	if _material == null and _shader != null:
		_material = ShaderMaterial.new()
		_material.shader = _shader
		_sprite.material = _material
	_has_sprite = true
	_sprite.visible = true


func _apply_visual_state() -> void:
	if _material == null:
		return
	var team := int(data.get("team", 0))
	var fmode_str := String(_meta.get("faction_mode", "auto"))
	var fmode := -1 if fmode_str == "native" else (0 if team == 0 else 1)
	_material.set_shader_parameter("faction_mode", fmode)
	var is_elite := bool(data.get("is_elite", false))
	var is_target := bool(data.get("is_target", false))
	var outline := OUTLINE_DEFAULT
	if selected or is_target:
		outline = OUTLINE_GOLD
	elif is_elite:
		outline = OUTLINE_ELITE
	_material.set_shader_parameter("outline_tint", outline)


func _draw() -> void:
	if data.is_empty():
		return
	var team := int(data.get("team", 0))
	var body_w := maxf(6.0, float(data.get("body_width", 12.0)))
	var body_h := maxf(6.0, float(data.get("body_height", 18.0)))
	var foot_y := body_h * 0.35
	var concealed := bool(data.get("concealed", false))
	var is_elite := bool(data.get("is_elite", false))
	var is_target := bool(data.get("is_target", false))
	var hp := float(data.get("hp", 0.0))
	var max_hp := maxf(1.0, float(data.get("max_hp", 1.0)))
	var ratio := clampf(hp / max_hp, 0.0, 1.0)

	# Grounded selection ring ellipse beneath feet
	if selected:
		var sel_pts := PackedVector2Array()
		for i in range(16):
			var ang := float(i) / 16.0 * TAU
			sel_pts.append(Vector2(cos(ang) * (_shadow_rx + 3.0), foot_y + sin(ang) * (_shadow_ry + 1.8)))
		sel_pts.append(sel_pts[0])
		draw_polyline(sel_pts, Color("#F5D46B", 0.92), 1.4)

	# Soft grounded oval contact shadow
	var shadow_alpha := 0.28 if is_dying else (0.22 if concealed else 0.44)
	var shadow_pts := PackedVector2Array()
	for i in range(12):
		var ang := float(i) / 12.0 * TAU
		shadow_pts.append(Vector2(cos(ang) * _shadow_rx, foot_y + sin(ang) * _shadow_ry))
	draw_colored_polygon(shadow_pts, Color(0.06, 0.04, 0.09, shadow_alpha))

	if is_dying:
		if not _has_sprite:
			draw_rect(Rect2(-body_h * 0.45, foot_y - 4.0, body_h * 0.9, 6.0), Color("#6E6875"))
		return

	var head_y := -float(_anchor_y) + foot_y + 2.0 if _has_sprite else (-body_h * 0.5)

	# Safe fallback if sprite texture missing
	if not _has_sprite:
		var color := Color("#3B75B8") if team == 0 else Color("#B83B3B")
		if concealed:
			color.a = 0.38 if team != 0 else 0.72
		draw_rect(Rect2(-body_w * 0.5, -body_h * 0.5, body_w, body_h), color)
		draw_rect(Rect2(-body_w * 0.5, -body_h * 0.5, body_w, body_h), OUTLINE_DEFAULT, false, 1.0)
		if is_elite:
			draw_rect(Rect2(-body_w * 0.5 - 1.0, -body_h * 0.5 - 1.0, body_w + 2.0, body_h + 2.0), OUTLINE_ELITE, false, 1.2)

	# Concealed subtle misty leaf cue
	if concealed:
		var bob := sin(_anim_time * 3.0) * 1.2
		var ly := head_y - 6.0 + bob
		draw_colored_polygon(PackedVector2Array([
			Vector2(0.0, ly - 3.0), Vector2(2.5, ly), Vector2(0.0, ly + 3.0), Vector2(-2.5, ly),
		]), Color("#9CE3D4", 0.78))
		draw_line(Vector2(0.0, ly - 2.0), Vector2(0.0, ly + 2.0), Color("#2F5E48"), 1.0)

	# Target gold diamond floating above head
	if is_target:
		var tb := sin(_anim_time * 5.0) * 1.5
		var ty := head_y - 7.0 + tb
		draw_colored_polygon(PackedVector2Array([
			Vector2(0.0, ty - 4.0), Vector2(3.5, ty), Vector2(0.0, ty + 4.0), Vector2(-3.5, ty),
		]), Color("#F5D46B"))
		draw_polyline(PackedVector2Array([
			Vector2(0.0, ty - 4.0), Vector2(3.5, ty), Vector2(0.0, ty + 4.0), Vector2(-3.5, ty), Vector2(0.0, ty - 4.0),
		]), OUTLINE_DEFAULT, 1.0)

	# Minimal crisp HP bar (12x2 + 1px dark frame), always visible when damaged/selected/elite/target
	if ratio < 0.999 or selected or is_elite or is_target:
		var bar_w := 14.0 if _frame_h >= 30 else 12.0
		var bar_h := 2.0
		var bx := -bar_w * 0.5
		var by := head_y - 2.0
		var bar_col := Color("#7AB6EB") if team == 0 else Color("#E86F64")
		if is_elite:
			bar_col = Color("#F5D46B") if team == 0 else Color("#E86F64")
		draw_rect(Rect2(bx - 1.0, by - 1.0, bar_w + 2.0, bar_h + 2.0), Color("#14101C", 0.92))
		if ratio > 0.0:
			draw_rect(Rect2(bx, by, roundf(bar_w * ratio), bar_h), bar_col)
