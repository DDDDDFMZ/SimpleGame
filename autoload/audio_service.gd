extends Node

## Centralized GameAudio service with 3-mode safety (headless / silent / active),
## Deck A/B BGM crossfader, pause low-pass ducking, fixed SFX/UI pools with
## priority preemption, cooldown throttling, per-tick budget, variant anti-repeat,
## and tension state machine with hysteresis.

const MANIFEST_PATH := "res://data/audio.json"

const MODE_HEADLESS := 0
const MODE_SILENT_FALLBACK := 1
const MODE_ACTIVE := 2

const PRIO_LOW := 0
const PRIO_NORMAL := 1
const PRIO_HIGH := 2
const PRIO_CRITICAL := 3

const SFX_POOL_SIZE := 16
const UI_POOL_SIZE := 4
const MAX_NORMAL_SFX_PER_TICK := 3
const TENSION_MIN_HOLD_S := 10.0
const PAUSE_DUCK_DB := -6.0
const VIEWPORT_MARGIN_PX := 64.0
const VIEWPORT_CULL_PX := 420.0

var mode: int = MODE_HEADLESS
var manifest: Dictionary = {"version": 1, "bgm": {}, "ambience": {}, "sfx": {}}
var _stream_cache: Dictionary = {}

# BGM Deck A / B crossfader
var _bgm_decks: Array = []
var _active_deck: int = 0
var _bgm_tweens: Array = []
var _current_bgm: String = ""
var _resume_bgm_after_stinger: String = ""
var _paused: bool = false
var _bus_duck_db: float = 0.0
var _bgm_lowpass_enabled_virtual: bool = false

# Ambience Deck A / B crossfader
var _ambience_decks: Array = []
var _active_amb_deck: int = 0
var _ambience_tweens: Array = []
var _current_ambience: String = ""
var _amb_lowpass_enabled_virtual: bool = false

# Tension state machine
var _tension: String = "calm"
var _tension_last_change_s: float = -100.0
var _last_battle_elapsed_s: float = 0.0
var _last_combat_event_s: float = -100.0

# SFX & UI fixed pools
var _sfx_players: Array = []
var _sfx_priorities: Array = []
var _sfx_started_ms: Array = []
var _ui_players: Array = []
var _ui_priorities: Array = []
var _ui_started_ms: Array = []

# Throttling / anti-repeat / battle state
var _cooldowns_ms: Dictionary = {}
var _last_variant_idx: Dictionary = {}
var _rng := RandomNumberGenerator.new()
var _test_time_ms: int = -1

var _last_consumed_tick: int = -1
var _base_critical_played: bool = false
var _battle_finished_stinger_played: bool = false
var _last_charge_tick: int = -1
var _last_tick_sfx_count: int = 0
var _played_sfx_counts: Dictionary = {}
var _played_bgm_history: Array = []
var _settings_connected: bool = false
var _app_backgrounded: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	mode = _detect_mode()
	_load_manifest()
	if mode == MODE_ACTIVE:
		_init_players()
	_connect_settings()
	apply_settings()


func _exit_tree() -> void:
	_kill_all_tweens()
	_kill_amb_tweens()
	for p in _bgm_decks:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	for p in _ambience_decks:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	for p in _sfx_players:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	for p in _ui_players:
		if p != null and is_instance_valid(p):
			p.stop()
			p.stream = null
	_bgm_decks.clear()
	_ambience_decks.clear()
	_sfx_players.clear()
	_sfx_priorities.clear()
	_sfx_started_ms.clear()
	_ui_players.clear()
	_ui_priorities.clear()
	_ui_started_ms.clear()
	_stream_cache.clear()
	if _settings_connected:
		var settings := get_node_or_null("/root/SettingsService")
		if settings != null and settings.has_signal("audio_settings_changed") and settings.audio_settings_changed.is_connected(apply_settings):
			settings.audio_settings_changed.disconnect(apply_settings)
		_settings_connected = false


func _detect_mode() -> int:
	if DisplayServer.get_name() == "headless":
		return MODE_HEADLESS
	if "--no-audio" in OS.get_cmdline_args() or "--no-audio" in OS.get_cmdline_user_args():
		return MODE_SILENT_FALLBACK
	if AudioServer.get_driver_name() == "Dummy":
		return MODE_SILENT_FALLBACK
	if AudioServer.get_mix_rate() <= 0.0:
		return MODE_SILENT_FALLBACK
	return MODE_ACTIVE


func _load_manifest() -> void:
	if not FileAccess.file_exists(MANIFEST_PATH):
		return
	var text := FileAccess.get_file_as_string(MANIFEST_PATH)
	if text.is_empty():
		return
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) == TYPE_DICTIONARY:
		manifest = parsed


func _init_players() -> void:
	_bgm_decks.clear()
	for i in range(2):
		var deck := AudioStreamPlayer.new()
		deck.name = "BGMDeck%d" % i
		deck.bus = _safe_bus_name(&"BGM")
		deck.process_mode = Node.PROCESS_MODE_ALWAYS
		deck.volume_db = -80.0
		add_child(deck)
		_bgm_decks.append(deck)

	_ambience_decks.clear()
	for i in range(2):
		var adeck := AudioStreamPlayer.new()
		adeck.name = "AmbDeck%d" % i
		adeck.bus = _safe_bus_name(&"Ambience")
		adeck.process_mode = Node.PROCESS_MODE_ALWAYS
		adeck.volume_db = -80.0
		add_child(adeck)
		_ambience_decks.append(adeck)

	_sfx_players.clear()
	_sfx_priorities.clear()
	_sfx_started_ms.clear()
	for i in range(SFX_POOL_SIZE):
		var p := AudioStreamPlayer.new()
		p.name = "SFXPool%02d" % i
		p.bus = _safe_bus_name(&"SFX")
		p.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(p)
		_sfx_players.append(p)
		_sfx_priorities.append(PRIO_LOW)
		_sfx_started_ms.append(0)

	_ui_players.clear()
	_ui_priorities.clear()
	_ui_started_ms.clear()
	for i in range(UI_POOL_SIZE):
		var u := AudioStreamPlayer.new()
		u.name = "UIPool%02d" % i
		u.bus = _safe_bus_name(&"UI")
		u.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(u)
		_ui_players.append(u)
		_ui_priorities.append(PRIO_LOW)
		_ui_started_ms.append(0)


func _safe_bus_name(target: StringName) -> StringName:
	return target if AudioServer.get_bus_index(target) >= 0 else &"Master"


func _connect_settings() -> void:
	var settings := get_node_or_null("/root/SettingsService")
	if settings != null and settings.has_signal("audio_settings_changed"):
		if not settings.audio_settings_changed.is_connected(apply_settings):
			settings.audio_settings_changed.connect(apply_settings)
			_settings_connected = true


func _notification(what: int) -> void:
	var platform_ui: Variant = load("res://ui/platform_ui.gd")
	if platform_ui == null or not platform_ui.is_android():
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_app_backgrounded = true
		apply_settings()
	elif what == NOTIFICATION_APPLICATION_RESUMED or what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_app_backgrounded = false
		apply_settings()


func apply_settings() -> void:
	if mode != MODE_ACTIVE:
		return
	var settings := get_node_or_null("/root/SettingsService")
	var master_lin := 0.85
	var bgm_lin := 0.70
	var sfx_lin := 0.85
	var muted := false
	if settings != null:
		master_lin = float(settings.get_master_volume())
		bgm_lin = float(settings.get_bgm_volume())
		sfx_lin = float(settings.get_sfx_volume())
		muted = bool(settings.is_muted())
	var effective_mute := muted or _app_backgrounded
	_apply_bus_volume(&"Master", master_lin, effective_mute, 0.0)
	_apply_bus_volume(&"BGM", bgm_lin, effective_mute, _bus_duck_db)
	_apply_bus_volume(&"Ambience", bgm_lin, effective_mute, _bus_duck_db)
	_apply_bus_volume(&"SFX", sfx_lin, effective_mute, 0.0)
	_apply_bus_volume(&"UI", sfx_lin, effective_mute, 0.0)


func _apply_bus_volume(bus_name: StringName, linear: float, force_mute: bool, extra_db: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx < 0:
		return
	var should_mute := force_mute or linear <= 0.001
	AudioServer.set_bus_mute(idx, should_mute)
	if not should_mute:
		AudioServer.set_bus_volume_db(idx, linear_to_db(clampf(linear, 0.001, 1.0)) + extra_db)


func _load_stream(path: String, loop: bool = false) -> AudioStream:
	if mode != MODE_ACTIVE or path == "":
		return null
	if _stream_cache.has(path):
		return _stream_cache[path] as AudioStream
	if not ResourceLoader.exists(path):
		return null
	var res := load(path)
	if res is AudioStream:
		if res is AudioStreamOggVorbis:
			(res as AudioStreamOggVorbis).loop = loop
		_stream_cache[path] = res
		return res
	return null


func _kill_all_tweens() -> void:
	for tw in _bgm_tweens:
		if tw != null and is_instance_valid(tw):
			tw.kill()
	_bgm_tweens.clear()


func _kill_amb_tweens() -> void:
	for tw in _ambience_tweens:
		if tw != null and is_instance_valid(tw):
			tw.kill()
	_ambience_tweens.clear()


func _track_amb_tween(tw: Tween) -> void:
	if tw == null:
		return
	_ambience_tweens.append(tw)
	tw.finished.connect(func() -> void:
		_ambience_tweens.erase(tw)
	)


func _track_tween(tw: Tween) -> void:
	if tw == null:
		return
	_bgm_tweens.append(tw)
	tw.finished.connect(func() -> void:
		_bgm_tweens.erase(tw)
	)


func _now_ms() -> int:
	return _test_time_ms if _test_time_ms >= 0 else Time.get_ticks_msec()


# --- public BGM / pause API --------------------------------------------------

func play_bgm(id: String, fade_s: float = 1.2) -> bool:
	var bgm_map: Dictionary = manifest.get("bgm", {})
	if not bgm_map.has(id):
		return false
	if _current_bgm == id:
		return true
	var entry: Dictionary = bgm_map[id]
	var target_db := float(entry.get("volume_db", 0.0))
	var loop := bool(entry.get("loop", true))
	var path := String(entry.get("path", ""))

	_current_bgm = id
	_played_bgm_history.append(id)

	if mode != MODE_ACTIVE or _bgm_decks.size() < 2:
		return true

	var stream := _load_stream(path, loop)
	if stream == null:
		return false

	_kill_all_tweens()
	var old_deck: AudioStreamPlayer = _bgm_decks[_active_deck]
	_active_deck = 1 - _active_deck
	var new_deck: AudioStreamPlayer = _bgm_decks[_active_deck]

	new_deck.stop()
	new_deck.stream = stream
	new_deck.bus = _safe_bus_name(StringName(entry.get("bus", "BGM")))
	if fade_s <= 0.01:
		new_deck.volume_db = target_db
		new_deck.play()
		old_deck.stop()
		old_deck.stream = null
		return true

	new_deck.volume_db = -40.0
	new_deck.play()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(new_deck, "volume_db", target_db, fade_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if old_deck.playing:
		tw.tween_property(old_deck, "volume_db", -40.0, fade_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(func() -> void:
			if is_instance_valid(old_deck):
				old_deck.stop()
				old_deck.stream = null
		)
	_track_tween(tw)
	return true


func play_stinger(id: String, fade_out_s: float = 0.4) -> bool:
	var bgm_map: Dictionary = manifest.get("bgm", {})
	if not bgm_map.has(id):
		return false
	_resume_bgm_after_stinger = _current_bgm
	return play_bgm(id, maxf(0.05, fade_out_s))


func stop_bgm(fade_s: float = 0.5) -> void:
	_current_bgm = ""
	if mode != MODE_ACTIVE:
		return
	_kill_all_tweens()
	for deck in _bgm_decks:
		if deck == null or not is_instance_valid(deck) or not deck.playing:
			continue
		if fade_s <= 0.01:
			deck.stop()
			deck.stream = null
		else:
			var tw := create_tween()
			tw.tween_property(deck, "volume_db", -40.0, fade_s)
			tw.tween_callback(func() -> void:
				if is_instance_valid(deck):
					deck.stop()
					deck.stream = null
			)
			_track_tween(tw)


func play_ambience(id: String, fade_s: float = 1.5) -> bool:
	var amb_map: Dictionary = manifest.get("ambience", {})
	if not amb_map.has(id):
		return false
	if _current_ambience == id:
		return true
	var entry: Dictionary = amb_map[id]
	var target_db := float(entry.get("volume_db", -6.0))
	var loop := bool(entry.get("loop", true))
	var path := String(entry.get("path", ""))
	_current_ambience = id

	if mode != MODE_ACTIVE or _ambience_decks.size() < 2:
		return true
	var stream := _load_stream(path, loop)
	if stream == null:
		return false
	_kill_amb_tweens()
	var old_deck: AudioStreamPlayer = _ambience_decks[_active_amb_deck]
	_active_amb_deck = 1 - _active_amb_deck
	var new_deck: AudioStreamPlayer = _ambience_decks[_active_amb_deck]
	new_deck.stop()
	new_deck.stream = stream
	new_deck.bus = _safe_bus_name(StringName(entry.get("bus", "Ambience")))
	if fade_s <= 0.01:
		new_deck.volume_db = target_db
		new_deck.play()
		old_deck.stop()
		old_deck.stream = null
		return true
	new_deck.volume_db = -42.0
	new_deck.play()
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(new_deck, "volume_db", target_db, fade_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	if old_deck.playing:
		tw.tween_property(old_deck, "volume_db", -42.0, fade_s).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		tw.chain().tween_callback(func() -> void:
			if is_instance_valid(old_deck):
				old_deck.stop()
				old_deck.stream = null
		)
	_track_amb_tween(tw)
	return true


func play_ambience_for_atmosphere(atmo: String, fade_s: float = 1.5) -> bool:
	match atmo:
		"harbor_dusk":
			return play_ambience("amb_tavern_hearth", fade_s)
		"mist_dusk", "ash_afternoon", "storm_gorge":
			return play_ambience("amb_mist_rain", fade_s)
		"night_raid", "altar_storm", "night_mist":
			return play_ambience("amb_marsh_tide", fade_s)
		"sunken_tide":
			if (manifest.get("ambience", {}) as Dictionary).has("amb_sunken_tide"):
				return play_ambience("amb_sunken_tide", fade_s)
			return play_ambience("amb_marsh_tide", fade_s)
		_:
			return play_ambience("amb_mist_rain", fade_s)


func stop_ambience(fade_s: float = 0.8) -> void:
	_current_ambience = ""
	if mode != MODE_ACTIVE:
		return
	_kill_amb_tweens()
	for deck in _ambience_decks:
		if deck == null or not is_instance_valid(deck) or not deck.playing:
			continue
		if fade_s <= 0.01:
			deck.stop()
			deck.stream = null
		else:
			var tw := create_tween()
			tw.tween_property(deck, "volume_db", -42.0, fade_s)
			tw.tween_callback(func() -> void:
				if is_instance_valid(deck):
					deck.stop()
					deck.stream = null
			)
			_track_amb_tween(tw)


func set_paused(paused: bool) -> void:
	_paused = paused
	_bus_duck_db = PAUSE_DUCK_DB if paused else 0.0
	_bgm_lowpass_enabled_virtual = paused
	_amb_lowpass_enabled_virtual = paused
	if mode != MODE_ACTIVE:
		return
	var idx := AudioServer.get_bus_index(&"BGM")
	if idx >= 0 and AudioServer.get_bus_effect_count(idx) > 0:
		AudioServer.set_bus_effect_enabled(idx, 0, paused)
	var aidx := AudioServer.get_bus_index(&"Ambience")
	if aidx >= 0 and AudioServer.get_bus_effect_count(aidx) > 0:
		AudioServer.set_bus_effect_enabled(aidx, 0, paused)
	apply_settings()


func is_paused() -> bool:
	return _paused


# --- public SFX / UI API -----------------------------------------------------

func play_ui(id: String) -> bool:
	return _play_sfx_internal(id, Vector2.ZERO, Rect2(), -1, true, true)


func play_sfx(id: String, world_pos: Vector2 = Vector2.ZERO, viewport_rect: Rect2 = Rect2(), priority_override: int = -1, bypass_budget: bool = false) -> bool:
	var sfx_map: Dictionary = manifest.get("sfx", {})
	var is_ui := false
	if sfx_map.has(id):
		is_ui = String(sfx_map[id].get("bus", "SFX")) == "UI"
	return _play_sfx_internal(id, world_pos, viewport_rect, priority_override, bypass_budget, is_ui)


func _play_sfx_internal(id: String, world_pos: Vector2, viewport_rect: Rect2, priority_override: int, bypass_budget: bool, use_ui_pool: bool) -> bool:
	var sfx_map: Dictionary = manifest.get("sfx", {})
	if not sfx_map.has(id):
		return false
	var entry: Dictionary = sfx_map[id]
	var prio := priority_override if priority_override >= 0 else int(entry.get("priority", PRIO_NORMAL))
	var now := _now_ms()

	# Cooldown throttle
	var cd_ms := int(entry.get("cooldown_ms", 0))
	if cd_ms > 0 and _cooldowns_ms.has(id):
		if now - int(_cooldowns_ms[id]) < cd_ms:
			return false

	# Per-tick NORMAL/LOW budget
	var is_low_or_normal := prio <= PRIO_NORMAL
	if is_low_or_normal and not bypass_budget and _last_tick_sfx_count >= MAX_NORMAL_SFX_PER_TICK:
		return false

	# Viewport attenuation for positional non-critical SFX
	var atten_db := 0.0
	if prio <= PRIO_NORMAL and viewport_rect.size != Vector2.ZERO and world_pos != Vector2.ZERO:
		var grown := viewport_rect.grow(VIEWPORT_MARGIN_PX)
		if not grown.has_point(world_pos):
			var clamped_pt := Vector2(
				clampf(world_pos.x, grown.position.x, grown.end.x),
				clampf(world_pos.y, grown.position.y, grown.end.y)
			)
			var dist := world_pos.distance_to(clamped_pt)
			if dist > VIEWPORT_CULL_PX:
				return false
			atten_db = -clampf((dist / VIEWPORT_CULL_PX) * 14.0, 0.0, 14.0)

	# Variant anti-repeat selection
	var paths: Array = _entry_paths(entry)
	if paths.is_empty():
		return false
	var pick_idx := _pick_variant_index(id, paths.size())
	var chosen_path := String(paths[pick_idx])

	_cooldowns_ms[id] = now
	if is_low_or_normal and not bypass_budget:
		_last_tick_sfx_count += 1
	_played_sfx_counts[id] = int(_played_sfx_counts.get(id, 0)) + 1

	if mode != MODE_ACTIVE:
		return true

	var stream := _load_stream(chosen_path, false)
	if stream == null:
		return false

	var players := _ui_players if use_ui_pool else _sfx_players
	var prios := _ui_priorities if use_ui_pool else _sfx_priorities
	var starts := _ui_started_ms if use_ui_pool else _sfx_started_ms
	var slot := _acquire_slot(players, prios, starts, prio)
	if slot < 0:
		return false

	var p: AudioStreamPlayer = players[slot]
	var base_db := float(entry.get("volume_db", 0.0))
	var jitter_db := _rng.randf_range(-0.6, 0.6) if is_low_or_normal else 0.0
	var pmin := float(entry.get("pitch_min", 1.0))
	var pmax := float(entry.get("pitch_max", 1.0))
	p.stream = stream
	p.bus = _safe_bus_name(StringName(entry.get("bus", "UI" if use_ui_pool else "SFX")))
	p.volume_db = base_db + atten_db + jitter_db
	p.pitch_scale = _rng.randf_range(pmin, maxf(pmin, pmax))
	p.play()
	prios[slot] = prio
	starts[slot] = now
	return true


func _entry_paths(entry: Dictionary) -> Array:
	var raw_paths: Variant = entry.get("paths", null)
	if raw_paths is Array and not (raw_paths as Array).is_empty():
		return raw_paths
	var single := String(entry.get("path", ""))
	return [single] if single != "" else []


func _pick_variant_index(id: String, count: int) -> int:
	if count <= 1:
		_last_variant_idx[id] = 0
		return 0
	var prev := int(_last_variant_idx.get(id, -1))
	var idx := _rng.randi_range(0, count - 1)
	if idx == prev:
		idx = (idx + 1) % count
	_last_variant_idx[id] = idx
	return idx


func _acquire_slot(players: Array, prios: Array, starts: Array, incoming_prio: int) -> int:
	for i in range(players.size()):
		var p: AudioStreamPlayer = players[i]
		if not p.playing:
			return i
	# Pool full: preempt lowest-priority (tie-break oldest) if incoming >= victim
	var best_idx := -1
	var best_prio := 999
	var best_start := 9223372036854775807
	for i in range(players.size()):
		var vp := int(prios[i])
		var vs := int(starts[i])
		if vp < best_prio or (vp == best_prio and vs < best_start):
			best_prio = vp
			best_start = vs
			best_idx = i
	if best_idx >= 0 and incoming_prio >= best_prio:
		(players[best_idx] as AudioStreamPlayer).stop()
		return best_idx
	return -1


# --- battle snapshot & tension driver ----------------------------------------

func reset_battle_state() -> void:
	_last_consumed_tick = -1
	_base_critical_played = false
	_battle_finished_stinger_played = false
	_last_charge_tick = -1
	_last_tick_sfx_count = 0
	_tension = "calm"
	_tension_last_change_s = -100.0
	_last_battle_elapsed_s = 0.0
	_last_combat_event_s = -100.0
	_cooldowns_ms.clear()
	set_paused(false)
	play_bgm("bgm_battle_calm", 0.8)


func set_tension(new_tension: String, force: bool = false, elapsed_s: float = -1.0) -> bool:
	if not (new_tension in ["calm", "battle", "climax"]):
		return false
	var now_s := elapsed_s if elapsed_s >= 0.0 else _last_battle_elapsed_s
	if new_tension == _tension:
		return false
	if not force and (now_s - _tension_last_change_s) < TENSION_MIN_HOLD_S:
		return false
	_tension = new_tension
	_tension_last_change_s = now_s
	match _tension:
		"calm":
			play_bgm("bgm_battle_calm", 1.5)
		"battle":
			play_bgm("bgm_battle_standard", 1.2)
		"climax":
			play_bgm("bgm_battle_intense", 1.0)
	return true


func consume_battle_snapshot(snapshot: Dictionary, viewport_rect: Rect2 = Rect2()) -> void:
	if snapshot.is_empty():
		return
	var tick := int(snapshot.get("tick", -1))
	var elapsed_s := float(snapshot.get("elapsed", _last_battle_elapsed_s))
	_last_battle_elapsed_s = elapsed_s

	if tick != _last_consumed_tick:
		_last_consumed_tick = tick
		_last_tick_sfx_count = 0
		var events: Array = snapshot.get("events", [])
		for raw_ev in events:
			if typeof(raw_ev) != TYPE_DICTIONARY:
				continue
			_route_battle_event(raw_ev as Dictionary, snapshot, viewport_rect, tick, elapsed_s)

	if bool(snapshot.get("finished", false)):
		if not _battle_finished_stinger_played:
			_battle_finished_stinger_played = true
			var winner := int(snapshot.get("winner", -1))
			play_stinger("stinger_victory" if winner == 0 else "stinger_defeat", 0.4)
		return

	_update_battle_tension(snapshot, elapsed_s)


func _route_battle_event(ev: Dictionary, snapshot: Dictionary, viewport_rect: Rect2, tick: int, elapsed_s: float) -> void:
	var ev_type := String(ev.get("type", ""))
	var payload: Dictionary = ev.get("payload", {})
	var raw_pos: Variant = ev.get("pos", [])
	var pos := Vector2.ZERO
	if raw_pos is Array and (raw_pos as Array).size() >= 2:
		pos = Vector2(float(raw_pos[0]), float(raw_pos[1]))
	elif raw_pos is Vector2:
		pos = raw_pos

	match ev_type:
		"unit_attacked":
			_last_combat_event_s = elapsed_s
			if bool(payload.get("is_charge", false)):
				_last_charge_tick = tick
				play_sfx("skill_charge", pos, viewport_rect)
			else:
				var def_id := String(payload.get("source_def_id", ""))
				var attack_type := String(payload.get("attack_type", "melee"))
				play_sfx(_attack_sfx_for_unit(def_id, attack_type), pos, viewport_rect)
		"unit_damaged":
			_last_combat_event_s = elapsed_s
			if bool(payload.get("is_charge", false)) and _last_charge_tick != tick:
				play_sfx("skill_charge", pos, viewport_rect)
			elif String(payload.get("attack_type", "")) == "ranged":
				var target_def := String(payload.get("target_def_id", ""))
				if target_def in ["swordsman", "royal_knight", "knight"]:
					play_sfx("hit_shield_block", pos, viewport_rect)
		"unit_killed":
			_last_combat_event_s = elapsed_s
			var victim_team := int(payload.get("team", 1))
			if victim_team == 0:
				play_sfx("unit_die_ally", pos, viewport_rect)
			else:
				play_sfx("unit_die_enemy", pos, viewport_rect)
				if bool(payload.get("is_target", false)):
					play_sfx("bounty_kill", pos, viewport_rect)
				elif bool(payload.get("is_elite", false)):
					play_sfx("elite_kill", pos, viewport_rect)
		"unit_healed":
			play_sfx("skill_heal", pos, viewport_rect)
		"ambush_triggered":
			_last_combat_event_s = elapsed_s
			play_sfx("ambush_trigger", pos, viewport_rect)
		"base_hit":
			_last_combat_event_s = elapsed_s
			play_sfx("base_hit", pos, viewport_rect)
			if int(payload.get("team", 1)) == 0 and not _base_critical_played:
				var hp_now := float(payload.get("hp", 20.0))
				var hp_max := maxf(1.0, float(snapshot.get("base_hp_max", 20.0)))
				if (hp_now / hp_max) < 0.35:
					_base_critical_played = true
					play_sfx("base_critical", pos, viewport_rect)
		"wave_started":
			_last_combat_event_s = elapsed_s
			play_sfx("wave_horn", pos, viewport_rect)
		"promoted":
			play_sfx("rank_promote", Vector2.ZERO, Rect2(), PRIO_CRITICAL, true)
		"guild_upgraded":
			var tier := int(payload.get("tier", 0))
			if tier >= 3:
				play_sfx("guild_t3_max", Vector2.ZERO, Rect2(), PRIO_CRITICAL, true)
			elif bool(payload.get("is_contact", false)) or tier == 0:
				play_sfx("guild_contact", Vector2.ZERO, Rect2(), PRIO_HIGH, true)
			else:
				play_sfx("guild_upgrade", Vector2.ZERO, Rect2(), PRIO_HIGH, true)
		"charter_spawned":
			play_sfx("charter_summon", pos, viewport_rect, PRIO_HIGH, true)
		"unit_spawned":
			if int(payload.get("team", 1)) == 0:
				play_sfx("recruit_unit", pos, viewport_rect)
		"error":
			play_ui("ui_error")


func _attack_sfx_for_unit(def_id: String, attack_type: String) -> String:
	match def_id:
		"spearman":
			return "atk_spear"
		"rogue", "dock_bravo":
			return "atk_dagger"
		"archer", "free_captain":
			return "atk_bow"
		"catapult":
			return "atk_ballista"
		"mage", "court_mage", "cleric":
			return "atk_arcane"
		"swordsman", "knight", "royal_knight", "company_veteran":
			return "atk_sword"
	if attack_type == "siege":
		return "atk_ballista"
	if attack_type == "ranged":
		return "atk_bow"
	return "atk_sword"


func _update_battle_tension(snapshot: Dictionary, elapsed_s: float) -> void:
	var base_hp_arr: Variant = snapshot.get("base_hp", [20, 20])
	var player_hp := float((base_hp_arr as Array)[0]) if base_hp_arr is Array and (base_hp_arr as Array).size() > 0 else 20.0
	var max_hp := maxf(1.0, float(snapshot.get("base_hp_max", 20.0)))
	var wave_idx := int(snapshot.get("wave_index", 0))
	var wave_cnt := int(snapshot.get("wave_count", 0))
	var is_endless := String(snapshot.get("mode", "")) == "endless"

	var units: Array = snapshot.get("units", [])
	var enemy_count := 0
	for u in units:
		if int(u.get("team", 1)) == 1:
			enemy_count += 1

	var desired := "calm"
	if (player_hp / max_hp) < 0.45 or (wave_cnt > 0 and wave_idx >= wave_cnt) or (is_endless and wave_idx >= 5) or units.size() >= 24:
		desired = "climax"
	elif enemy_count > 0 or (elapsed_s - _last_combat_event_s) < 6.0:
		desired = "battle"
	set_tension(desired, false, elapsed_s)


# --- lightweight telemetry getters for tests ---------------------------------

func get_mode() -> int:
	return mode


func get_mode_name() -> String:
	match mode:
		MODE_HEADLESS:
			return "headless"
		MODE_SILENT_FALLBACK:
			return "silent_fallback"
		MODE_ACTIVE:
			return "active"
	return "unknown"


func get_current_bgm() -> String:
	return _current_bgm


func get_current_tension() -> String:
	return _tension


func get_played_sfx_counts() -> Dictionary:
	return _played_sfx_counts.duplicate()


func get_played_bgm_history() -> Array:
	return _played_bgm_history.duplicate()


func get_last_tick_sfx_count() -> int:
	return _last_tick_sfx_count


func get_active_bgm_bus_lowpass_enabled() -> bool:
	return _bgm_lowpass_enabled_virtual


func get_active_ambience_bus_lowpass_enabled() -> bool:
	return _amb_lowpass_enabled_virtual


func get_current_ambience() -> String:
	return _current_ambience


func get_ambience_ids() -> Array:
	var amb_map: Dictionary = manifest.get("ambience", {})
	return amb_map.keys()


func get_bgm_ids() -> Array:
	var bgm_map: Dictionary = manifest.get("bgm", {})
	return bgm_map.keys()


func get_sfx_ids() -> Array:
	var sfx_map: Dictionary = manifest.get("sfx", {})
	return sfx_map.keys()


func get_audio_manifest() -> Dictionary:
	return manifest


func reset_telemetry() -> void:
	_played_sfx_counts.clear()
	_played_bgm_history.clear()
	_last_tick_sfx_count = 0
	_cooldowns_ms.clear()


func set_test_time_ms(now_ms: int) -> void:
	_test_time_ms = now_ms
