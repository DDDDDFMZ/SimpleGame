extends Node2D

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const PlaytestLogScript := preload("res://ui/playtest_log.gd")

enum PauseMode { NONE, MENU, GUIDE, RESULT }

var battle_seed_override: int = -1
var _rng := RandomNumberGenerator.new()
var playtest_log: PlaytestLogScript = PlaytestLogScript.new()
var _battle_real_elapsed: float = 0.0
var _playtest_logged: bool = false
var _last_sim_error_seen: String = ""
var _last_summary_text: String = ""

@onready var runner: SimRunner = $SimRunner
@onready var view: BattleView = $BattleView
@onready var camera: CameraRig = $CameraRig
@onready var hud: BattleHUD = $HUD/Root
@onready var settings_panel: SettingsPanel = $HUD/SettingsPanel

var sim: BattleSim
var level_data: Dictionary = {}
var active_route: int = 0
var follow_camera: bool = true
var selected_ids: Array = []
var drag_world_start := Vector2.ZERO
var result_recorded := false
var pause_mode: int = PauseMode.NONE
var guide_return_mode: int = PauseMode.NONE
var last_pointer_world := Vector2.ZERO
var _last_player_base_hp: int = -1
var _last_rep_rank: int = -1
var _tutorial_contract: int = 0
var _last_wave_index_seen: int = 0
var _fired_story_cues: Dictionary = {}


func _ready() -> void:
	runner.ticked.connect(_on_ticked)
	view.setup(runner)
	view.camera_shake_requested.connect(_on_camera_shake_requested)
	hud.spawn_requested.connect(_on_hud_spawn)
	hud.spawn_batch_requested.connect(_on_hud_spawn_batch)
	hud.recruit_queue_cancel_requested.connect(_on_recruit_queue_cancel)
	hud.recruit_queue_clear_requested.connect(_on_recruit_queue_clear)
	hud.charter_requested.connect(_on_charter_spawn)
	hud.guild_action_requested.connect(_on_guild_action)
	hud.guild_panel_opened.connect(_on_guild_panel_opened)
	hud.forge_requested.connect(_on_forge_requested)
	hud.forge_branch_requested.connect(_on_forge_branch_requested)
	hud.call_wave_early_requested.connect(_on_call_wave_early_requested)
	hud.endless_pact_chosen.connect(_on_endless_pact_chosen)
	hud.order_requested.connect(_on_order_requested)
	hud.order_mode_changed.connect(_on_order_mode_changed)
	hud.dismiss_requested.connect(_on_dismiss_requested)
	hud.promote_requested.connect(_on_promote)
	hud.minimap_clicked.connect(_on_minimap_clicked)
	hud.minimap_select.connect(_on_minimap_select)
	hud.minimap_order.connect(_on_minimap_order)
	hud.drag_started.connect(_on_drag_started)
	hud.drag_updated.connect(_on_drag_updated)
	hud.drag_finished.connect(_on_drag_finished)
	hud.world_right_click.connect(_on_world_right_click)
	hud.world_pan_dragged.connect(_on_world_pan_dragged)
	hud.result_action.connect(_on_result_action)
	hud.selection_changed.connect(_on_hud_selection_changed)
	hud.zoom_requested.connect(_on_zoom_requested)
	hud.pinch_zoom_requested.connect(_on_pinch_zoom_requested)
	hud.pause_action.connect(_on_pause_action)
	hud.pause_requested.connect(_on_pause_requested)
	hud.route_cycle_requested.connect(func(d: int) -> void: _set_route(active_route + d))
	hud.order_hold_requested.connect(_on_order_hold_requested)
	hud.order_return_requested.connect(_on_order_return_requested)
	hud.follow_toggle_requested.connect(_on_follow_toggle_requested)
	hud.home_requested.connect(_on_home_requested)
	hud.world_touch_tap.connect(_on_world_touch_tap)
	hud.guide_close_requested.connect(_on_guide_close_requested)
	hud.copy_summary_requested.connect(_on_copy_summary_requested)
	hud.station_order_changed.connect(_on_station_order_changed)
	settings_panel.station_order_changed.connect(_on_station_order_changed)
	settings_panel.formation_mode_changed.connect(_on_formation_mode_changed)
	settings_panel.closed.connect(_on_settings_closed)
	if hud.tutorial_overlay != null:
		hud.tutorial_overlay.step_started.connect(_on_tutorial_step_started)
		hud.tutorial_overlay.step_completed.connect(_on_tutorial_step_completed)
		hud.tutorial_overlay.sequence_finished.connect(_on_tutorial_sequence_finished)
	_reset_and_start()


func _load_level() -> Dictionary:
	var path := GameState.get_endless_path() if GameState.endless_mode else GameState.get_level_path(GameState.selected_contract)
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		push_error("Cannot read level: " + path)
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _reset_and_start() -> void:
	level_data = _load_level()
	active_route = 0
	follow_camera = true
	selected_ids.clear()
	result_recorded = false
	pause_mode = PauseMode.NONE
	var run_seed := battle_seed_override
	if run_seed < 0:
		_rng.randomize()
		run_seed = int(_rng.randi())
	sim = BattleSim.new(run_seed, 20, 1, level_data, true, GameState.profile(), GameState.game_data)
	runner.setup(sim)
	runner.paused = false
	view.reset_view()
	view.set_visual_paused(false)
	view.set_active_route(active_route)
	view.set_selected(selected_ids)
	camera.set_world_size(Vector2(sim.world_width, sim.world_height))
	camera.set_zoom_level(SettingsService.get_default_zoom())
	camera.focus_base(BattleSim.PLAYER, sim.get_snapshot())
	hud.close_panel()
	hud.set_guide(false)
	hud.set_paused(false)
	hud.set_pause_menu(false)
	hud.set_faction_text("")
	hud.set_selection(selected_ids)
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)
	hud.update_snapshot(sim.get_snapshot(), active_route)
	var init_snap := sim.get_snapshot()
	var init_hp: Array = init_snap.get("base_hp", [20, 20])
	_last_player_base_hp = int(init_hp[0]) if not init_hp.is_empty() else 20
	_last_rep_rank = int(init_snap.get("rep_rank", 0))
	_tutorial_contract = 0
	_last_wave_index_seen = 0
	_fired_story_cues.clear()
	_battle_real_elapsed = 0.0
	_playtest_logged = false
	_last_sim_error_seen = ""
	_last_summary_text = ""
	playtest_log.reset({
		"platform": "android" if PlatformUIScript.is_android() else "desktop",
		"touch_ui": PlatformUIScript.is_touch_ui(),
		"contract": 0 if GameState.endless_mode else int(GameState.selected_contract),
		"endless": GameState.endless_mode,
		"level_id": String(level_data.get("id", "endless" if GameState.endless_mode else ("level_%02d" % int(GameState.selected_contract)))),
		"origin": String(GameState.origin_id),
		"patron": String(GameState.selected_patron),
		"contract_term": String(GameState.selected_contract_term),
		"hero_level": int(GameState.hero_level),
	})
	camera.cancel_focus()
	camera.reset_shake()
	camera.director_paused = false
	hud.clear_story_cue()
	hud.set_result_story("")
	hud.set_result_summary_available(false)
	if hud.tutorial_overlay != null:
		hud.tutorial_overlay.clear_sequence()
		hud.tutorial_overlay.set_paused_state(false)
	_setup_level_tutorial_and_cues(init_snap)
	playtest_log.tutorial_contract = _tutorial_contract
	var audio := _audio()
	if audio != null:
		audio.reset_battle_state()
		audio.play_ambience_for_atmosphere(String(level_data.get("atmosphere", init_snap.get("map", {}).get("atmosphere", ""))))


func _process(delta: float) -> void:
	if pause_mode != PauseMode.NONE or sim == null or sim.is_finished():
		return
	_battle_real_elapsed += delta
	var pan := Vector2.ZERO
	if Input.is_action_pressed("cam_left"):
		pan.x -= 1.0
	if Input.is_action_pressed("cam_right"):
		pan.x += 1.0
	if Input.is_action_pressed("cam_up"):
		pan.y -= 1.0
	if Input.is_action_pressed("cam_down"):
		pan.y += 1.0
	if pan != Vector2.ZERO:
		follow_camera = false
		camera.pan(pan.normalized() * 600.0 * delta)
		hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)
	if hud.active_order_id != "":
		var wp := _screen_to_world(get_viewport().get_mouse_position())
		var info := _order_preview_style(hud.active_order_id)
		view.set_order_preview(true, wp, float(info["radius"]), info["color"])


func _on_ticked(snapshot: Dictionary) -> void:
	_clean_selection(snapshot)
	if follow_camera and pause_mode == PauseMode.NONE and not camera.is_director_active():
		camera.focus_route(snapshot, active_route)
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)
	hud.set_selection(selected_ids)
	hud.update_snapshot(snapshot, active_route)
	var audio := _audio()
	if audio != null:
		audio.consume_battle_snapshot(snapshot, camera.camera_rect())
	for ev in snapshot.get("events", []):
		if not (ev is Dictionary):
			continue
		var etype := String(ev.get("type", ""))
		if etype in ["econ_node_captured", "econ_node_lost", "caravan_arrived", "caravan_raided", "econ_node_destroyed", "tide_warning"]:
			var pl: Dictionary = ev.get("payload", {})
			var cue_txt := String(pl.get("story_cue", ""))
			if cue_txt != "":
				var speaker := "暗潮观测" if etype == "tide_warning" else String(pl.get("name_cn", "据点战报"))
				hud.show_story_cue(speaker, cue_txt, 3.6)
	var hp_arr: Array = snapshot.get("base_hp", [])
	if not hp_arr.is_empty():
		var cur_hp := int(hp_arr[0])
		if _last_player_base_hp >= 0 and cur_hp < _last_player_base_hp:
			PlatformUIScript.haptic(35)
		_last_player_base_hp = cur_hp
	var cur_rank := int(snapshot.get("rep_rank", 0))
	if _last_rep_rank >= 0 and cur_rank > _last_rep_rank:
		PlatformUIScript.haptic(25)
		_notify_tutorial("promote_rank")
	_last_rep_rank = cur_rank
	var wave_idx := int(snapshot.get("wave_index", 0))
	if wave_idx > _last_wave_index_seen:
		_last_wave_index_seen = wave_idx
		_trigger_story_cues("wave", wave_idx, snapshot)
	var pact_choices: Array = snapshot.get("pending_endless_choices", [])
	if not pact_choices.is_empty() and pause_mode == PauseMode.NONE and not bool(snapshot.get("finished", false)):
		runner.paused = true
	var err_key := String(snapshot.get("error_code", "")) + "|" + String(snapshot.get("error", ""))
	if err_key != "|" and err_key != _last_sim_error_seen:
		var ec := String(snapshot.get("error_code", ""))
		var et := String(snapshot.get("error", ""))
		if ec in ["not_enough_gold", "pop_full", "unit_locked", "cooldown", "guild_locked", "need_contact", "queue_full"] or et.find("金币") >= 0 or et.find("人口") >= 0 or et.find("冷却") >= 0 or et.find("未解锁") >= 0 or et.find("建交") >= 0 or et.find("队列") >= 0:
			playtest_log.record_failed_recruit()
	_last_sim_error_seen = err_key

	if bool(snapshot.get("finished", false)) and not result_recorded:
		result_recorded = true
		pause_mode = PauseMode.RESULT
		runner.paused = true
		camera.reset_shake()
		if GameState.endless_mode:
			GameState.record_endless(int(snapshot.get("score", 0)), int(snapshot.get("wave_index", 0)))
			hud.set_result_story("")
		else:
			var issuer: Dictionary = GameState.current_issuer()
			GameState.record_result(int(snapshot.get("contract", 0)), int(snapshot.get("stars", 0)), snapshot.get("guild_usage", {}), String(snapshot.get("patron_id", "")), snapshot, String(issuer.get("type", "")), String(issuer.get("id", "")))
			hud.set_result_story(String(level_data.get("story_full_cn", "")))
		var outcome := "victory" if int(snapshot.get("winner", -1)) == BattleSim.PLAYER else "defeat"
		var loss_reason := "" if outcome == "victory" else "base_breached"
		_flush_playtest_log(snapshot, outcome, loss_reason)
		var result_note := GameState.last_faction_text
		if GameState.last_favor_text != "":
			result_note = (result_note + " · " if result_note != "" else "") + GameState.last_favor_text
		hud.set_faction_text(result_note)
		hud.update_snapshot(snapshot, active_route)


func _route_count() -> int:
	if sim == null:
		return 0
	return sim.player_spawns.size()


func _route_id(index: int) -> String:
	if sim == null:
		return ""
	var list: Array = sim.player_spawns
	if index < 0 or index >= list.size():
		return ""
	return String(list[index].get("id", ""))


func _on_hud_spawn(def_id: String) -> void:
	if sim == null or pause_mode != PauseMode.NONE or sim.is_finished():
		return
	if def_id == "":
		return
	var should_queue := not sim.recruit_queue.is_empty()
	if not should_queue and sim.economy.unit_unlocked(def_id):
		var route_id := _route_id(active_route)
		var eff: Dictionary = sim.economy.effective_def(def_id)
		var cd := float(sim.spawn_cd.get(route_id, {}).get(def_id, 0.0))
		if cd > 0.0 or (sim.economy_enabled and sim.gold < int(eff.get("cost", 0))) or (sim.get_pop_used() + int(eff.get("pop", 1)) > sim.pop_max):
			should_queue = true
	if should_queue:
		sim.queue_recruit_batch(active_route, def_id, 1)
	else:
		sim.queue_spawn(BattleSim.PLAYER, active_route, def_id)
	playtest_log.record_action("recruit_clicks")
	_notify_tutorial("recruit_unit")


func _on_hud_spawn_batch(def_id: String, count: int) -> void:
	if sim != null and pause_mode == PauseMode.NONE and not sim.is_finished() and def_id != "":
		sim.queue_recruit_batch(active_route, def_id, count)
		playtest_log.record_action("recruit_batches")
		_notify_tutorial("recruit_unit")


func _on_recruit_queue_cancel(index: int) -> void:
	if sim != null and pause_mode == PauseMode.NONE and not sim.is_finished():
		sim.queue_cancel_recruit(index)
		playtest_log.record_action("queue_cancels")


func _on_recruit_queue_clear() -> void:
	if sim != null and pause_mode == PauseMode.NONE and not sim.is_finished():
		sim.queue_clear_recruit()
		playtest_log.record_action("queue_cancels")


func _on_charter_spawn(def_id: String) -> void:
	if sim != null and pause_mode == PauseMode.NONE and not sim.is_finished():
		sim.queue_charter_spawn(def_id, active_route)


func _on_guild_panel_opened() -> void:
	playtest_log.record_action("guild_panel_opens")
	_notify_tutorial("open_guild")


func _on_guild_action(guild_id: String) -> void:
	if sim != null and pause_mode == PauseMode.NONE:
		sim.queue_guild_action(guild_id)


func _on_promote() -> void:
	if sim != null and pause_mode == PauseMode.NONE:
		sim.queue_promote()
		playtest_log.record_action("promotions")
		_notify_tutorial("promote_rank")


func _on_forge_requested(guild_id: String) -> void:
	if sim != null and pause_mode == PauseMode.NONE:
		sim.queue_forge(guild_id)
		playtest_log.record_forge("")
		_play_ui("ui_click")


func _on_forge_branch_requested(guild_id: String, branch_id: String) -> void:
	if sim != null and pause_mode == PauseMode.NONE:
		sim.queue_forge(guild_id, branch_id)
		playtest_log.record_forge(branch_id)
		_play_ui("ui_click")


func _on_call_wave_early_requested() -> void:
	if sim != null and pause_mode == PauseMode.NONE and not sim.is_finished():
		sim.queue_call_wave_early()
		playtest_log.record_action("early_calls")
		_play_ui("ui_click")


func _on_endless_pact_chosen(pact_id: String) -> void:
	if sim != null and not sim.is_finished():
		sim.queue_choose_endless_pact(pact_id)
		playtest_log.record_endless_pact(pact_id)
		runner.paused = false
		_play_ui("ui_click")


func _on_order_requested(order_id: String, world_pos: Vector2) -> void:
	if sim != null and pause_mode == PauseMode.NONE and not sim.is_finished():
		sim.queue_order(order_id, world_pos, active_route)
		playtest_log.record_order_cast(order_id)
		_play_ui("order_move")
		_notify_tutorial("tactical_order")


func _on_order_mode_changed(order_id: String, radius: float) -> void:
	if order_id == "":
		view.set_order_preview(false)
	else:
		var info := _order_preview_style(order_id)
		var wp := _screen_to_world(get_viewport().get_mouse_position())
		view.set_order_preview(true, wp, radius if radius > 0.0 else float(info["radius"]), info["color"])


func _order_preview_style(order_id: String) -> Dictionary:
	var od: Dictionary = sim.economy.order_def(order_id) if sim != null else {}
	var r := float(od.get("radius", 140.0))
	var col := Color("#F5D46B")
	if order_id == "field_heal":
		col = Color("#82DC96")
	elif order_id == "signal_flare":
		col = Color("#9CE3D4")
	return {"radius": r, "color": col}


func _on_dismiss_requested(unit_ids: Array) -> void:
	if sim != null and pause_mode == PauseMode.NONE and not unit_ids.is_empty():
		sim.queue_dismiss(unit_ids)
		playtest_log.record_action("dismissals")
		_play_ui("ui_click")
		_notify_tutorial("dismiss_rotate")


func _on_minimap_clicked(world_pos: Vector2) -> void:
	if pause_mode != PauseMode.NONE:
		return
	camera.cancel_focus()
	follow_camera = false
	camera.jump_to(world_pos)
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)
	if sim != null:
		hud.update_snapshot(sim.get_snapshot(), active_route)


func _on_minimap_select(world_rect: Rect2, additive: bool) -> void:
	if sim == null or pause_mode != PauseMode.NONE:
		return
	var snapshot := sim.get_snapshot()
	if not additive:
		selected_ids.clear()
	for u in snapshot.get("units", []):
		if int(u.get("team", 1)) != BattleSim.PLAYER:
			continue
		var pos := _unit_pos(u)
		if world_rect.grow(10.0).has_point(pos):
			var id := int(u.get("id", -1))
			if id >= 0 and not selected_ids.has(id):
				selected_ids.append(id)
	_update_selection_view()
	hud.update_snapshot(snapshot, active_route)


func _on_minimap_order(world_pos: Vector2, shift: bool) -> void:
	if sim == null or pause_mode != PauseMode.NONE:
		return
	if shift:
		sim.queue_set_rally(active_route, world_pos)
		_play_ui("order_rally")
		_notify_tutorial("command_squad")
	elif not selected_ids.is_empty():
		sim.queue_move_squad(selected_ids, world_pos)
		_play_ui("order_move")
		_notify_tutorial("command_squad")


func _on_drag_started(screen_pos: Vector2) -> void:
	if pause_mode != PauseMode.NONE:
		return
	if hud.active_order_id != "":
		return
	drag_world_start = _screen_to_world(screen_pos)
	last_pointer_world = drag_world_start
	view.set_drag_rect(Rect2(drag_world_start, Vector2.ZERO), true)


func _on_drag_updated(screen_pos: Vector2) -> void:
	if hud.active_order_id != "":
		return
	last_pointer_world = _screen_to_world(screen_pos)
	view.set_drag_rect(Rect2(drag_world_start, last_pointer_world - drag_world_start).abs(), true)


func _on_drag_finished(screen_pos: Vector2, additive: bool) -> void:
	if pause_mode != PauseMode.NONE:
		view.set_drag_rect(Rect2(), false)
		return
	var end := _screen_to_world(screen_pos)
	if hud.active_order_id != "":
		var oid := hud.active_order_id
		hud.clear_active_order()
		view.set_order_preview(false)
		view.set_drag_rect(Rect2(), false)
		if sim != null and not sim.is_finished():
			sim.queue_order(oid, end, active_route)
			playtest_log.record_order_cast(oid)
			_play_ui("order_move")
			_notify_tutorial("tactical_order")
		return
	var rect := Rect2(drag_world_start, end - drag_world_start).abs()
	view.set_drag_rect(Rect2(), false)
	if sim == null:
		return
	var snapshot := sim.get_snapshot()
	var threshold := 6.0 / maxf(0.1, camera.zoom_level)
	if rect.size.length() < threshold:
		_select_at(end, additive, snapshot)
	else:
		if not additive:
			selected_ids.clear()
		for u in snapshot.get("units", []):
			if int(u.get("team", 1)) != BattleSim.PLAYER:
				continue
			var half := Vector2(float(u.get("body_width", 14.0)), float(u.get("body_height", 20.0))) * 0.5
			var body_rect := Rect2(_unit_pos(u) - half, half * 2.0)
			if rect.intersects(body_rect):
				var id := int(u.get("id", -1))
				if id >= 0 and not selected_ids.has(id):
					selected_ids.append(id)
		_update_selection_view()
		if not selected_ids.is_empty():
			_play_ui("select_unit")


func _select_at(world_pos: Vector2, additive: bool, snapshot: Dictionary) -> void:
	var best_id := -1
	var best_dist := INF
	for u in snapshot.get("units", []):
		if int(u.get("team", 1)) != BattleSim.PLAYER:
			continue
		var half := Vector2(float(u.get("body_width", 14.0)), float(u.get("body_height", 20.0))) * 0.5
		var padding := Vector2(3.0, 3.0) / maxf(0.1, camera.zoom_level)
		var hit_rect := Rect2(_unit_pos(u) - half - padding, (half + padding) * 2.0)
		var dist := _unit_pos(u).distance_to(world_pos)
		if hit_rect.has_point(world_pos) and dist < best_dist:
			best_dist = dist
			best_id = int(u.get("id", -1))
	if not additive:
		selected_ids.clear()
	if best_id >= 0 and not selected_ids.has(best_id):
		selected_ids.append(best_id)
	_update_selection_view()
	if best_id >= 0:
		_play_ui("select_unit")


func _on_world_right_click(screen_pos: Vector2, shift: bool) -> void:
	if sim == null or pause_mode != PauseMode.NONE:
		return
	if hud.active_order_id != "":
		hud.clear_active_order()
		view.set_order_preview(false)
		playtest_log.record_order_cancel()
		return
	var world_pos := _screen_to_world(screen_pos)
	if shift:
		sim.queue_set_rally(active_route, world_pos)
		_play_ui("order_rally")
		_notify_tutorial("command_squad")
	elif not selected_ids.is_empty():
		sim.queue_move_squad(selected_ids, world_pos)
		_play_ui("order_move")
		_notify_tutorial("command_squad")


func _on_world_pan_dragged(screen_delta: Vector2) -> void:
	if pause_mode != PauseMode.NONE or sim == null or sim.is_finished():
		return
	camera.cancel_focus()
	follow_camera = false
	var world_delta := -screen_delta / maxf(0.1, camera.zoom_level)
	camera.pan_immediate(world_delta)
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)


func _clean_selection(snapshot: Dictionary) -> void:
	var alive := {}
	for u in snapshot.get("units", []):
		if int(u.get("team", 1)) == BattleSim.PLAYER:
			alive[int(u.get("id", -1))] = true
	var filtered: Array = []
	for id in selected_ids:
		if alive.has(id):
			filtered.append(id)
	if filtered.size() != selected_ids.size():
		selected_ids = filtered
		_update_selection_view()


func _update_selection_view() -> void:
	view.set_selected(selected_ids)
	hud.set_selection(selected_ids)


func _on_hud_selection_changed(ids: Array) -> void:
	if sim == null:
		return
	var valid := {}
	for u in sim.get_snapshot().get("units", []):
		if int(u.get("team", 1)) == BattleSim.PLAYER:
			valid[int(u.get("id", -1))] = true
	var filtered: Array = []
	for id in ids:
		if valid.has(int(id)) and not filtered.has(int(id)):
			filtered.append(int(id))
	selected_ids = filtered
	_update_selection_view()


func _on_station_order_changed(order: Array) -> void:
	if sim != null:
		sim.set_station_order(order)
		GameState.set_station_order(order)
		hud.update_snapshot(sim.get_snapshot(), active_route)


func _on_formation_mode_changed(mode: String) -> void:
	GameState.set_formation_mode(mode)
	if sim != null:
		sim.set_formation_mode(mode)
		hud.update_snapshot(sim.get_snapshot(), active_route)


func _on_settings_closed() -> void:
	if pause_mode == PauseMode.MENU:
		hud.set_paused(true)
		hud.set_pause_menu(true)


func _unit_pos(unit: Dictionary) -> Vector2:
	var value: Variant = unit.get("pos", [])
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2(float(unit.get("x", 0.0)), float(unit.get("y", 0.0)))


func _screen_to_world(screen_pos: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * screen_pos


func _on_zoom_requested(delta: float) -> void:
	if pause_mode == PauseMode.RESULT:
		return
	camera.cancel_focus()
	camera.zoom_by(delta)
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)


func _on_pinch_zoom_requested(new_zoom: float) -> void:
	if pause_mode == PauseMode.RESULT:
		return
	camera.cancel_focus()
	camera.set_zoom_continuous(new_zoom)
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)


func _on_pause_requested() -> void:
	if sim == null or sim.is_finished():
		return
	if pause_mode == PauseMode.MENU:
		_set_pause_mode(PauseMode.NONE)
	elif pause_mode == PauseMode.NONE:
		_set_pause_mode(PauseMode.MENU)


func _on_order_hold_requested() -> void:
	if sim == null or pause_mode != PauseMode.NONE or selected_ids.is_empty():
		return
	sim.queue_hold_squad(selected_ids)
	_play_ui("order_hold")
	_notify_tutorial("command_squad")


func _on_order_return_requested() -> void:
	if sim == null or pause_mode != PauseMode.NONE or selected_ids.is_empty():
		return
	sim.queue_return_squad(selected_ids)
	_play_ui("order_return")
	_notify_tutorial("command_squad")


func _on_follow_toggle_requested() -> void:
	camera.cancel_focus()
	follow_camera = not follow_camera
	if follow_camera and sim != null:
		camera.focus_route(sim.get_snapshot(), active_route)
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)


func _on_home_requested() -> void:
	if sim == null:
		return
	camera.cancel_focus()
	follow_camera = false
	camera.focus_base(BattleSim.PLAYER, sim.get_snapshot())
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)


func _on_world_touch_tap(screen_pos: Vector2) -> void:
	if sim == null or pause_mode != PauseMode.NONE:
		return
	var world_pos := _screen_to_world(screen_pos)
	if hud.active_order_id != "":
		var oid := hud.active_order_id
		hud.clear_active_order()
		view.set_order_preview(false)
		sim.queue_order(oid, world_pos, active_route)
		playtest_log.record_order_cast(oid)
		_play_ui("order_move")
		_notify_tutorial("tactical_order")
		return
	var snapshot := sim.get_snapshot()
	var best_id := -1
	var best_route := ""
	var best_pos := Vector2.ZERO
	var best_dist := INF
	var pad := 10.0 / maxf(0.1, camera.zoom_level)
	for u in snapshot.get("units", []):
		if int(u.get("team", 1)) != BattleSim.PLAYER:
			continue
		var upos := _unit_pos(u)
		var half := Vector2(float(u.get("body_width", 14.0)), float(u.get("body_height", 20.0))) * 0.5 + Vector2(pad, pad)
		if Rect2(upos - half, half * 2.0).has_point(world_pos):
			var d := upos.distance_to(world_pos)
			if d < best_dist:
				best_dist = d
				best_id = int(u.get("id", -1))
				best_route = String(u.get("route_id", ""))
				best_pos = upos
	if best_id >= 0:
		if selected_ids.has(best_id):
			# Second tap on an already selected unit selects nearby squadmates on the same route
			var group: Array = []
			for u in snapshot.get("units", []):
				if int(u.get("team", 1)) != BattleSim.PLAYER:
					continue
				if String(u.get("route_id", "")) == best_route and _unit_pos(u).distance_to(best_pos) <= 70.0:
					group.append(int(u.get("id", -1)))
			selected_ids = group if not group.is_empty() else [best_id]
		else:
			selected_ids = [best_id]
		_update_selection_view()
		_play_ui("select_unit")
		return
	if not selected_ids.is_empty():
		sim.queue_move_squad(selected_ids, world_pos)
		_play_ui("order_move")
		_notify_tutorial("command_squad")
		return
	selected_ids.clear()
	_update_selection_view()
	playtest_log.record_empty_ground_tap(screen_pos, _battle_real_elapsed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_request()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		if PlatformUIScript.is_android() and sim != null and not sim.is_finished() and pause_mode == PauseMode.NONE:
			_set_pause_mode(PauseMode.MENU)


func _handle_back_request() -> void:
	if settings_panel != null and settings_panel.visible:
		settings_panel.close()
		return
	if hud != null and hud.charter_open:
		hud.close_charter()
		_play_ui("ui_panel_close")
		return
	if hud != null and hud.panel_open:
		hud.close_panel()
		_play_ui("ui_panel_close")
		return
	if pause_mode == PauseMode.GUIDE:
		_set_pause_mode(guide_return_mode)
		return
	if pause_mode == PauseMode.MENU:
		_set_pause_mode(PauseMode.NONE)
		return
	if sim != null and not sim.is_finished():
		_set_pause_mode(PauseMode.MENU)


func _set_route(index: int) -> void:
	var count := _route_count()
	if count <= 0:
		return
	camera.cancel_focus()
	active_route = posmod(index, count)
	view.set_active_route(active_route)
	follow_camera = true
	if sim != null:
		var snapshot := sim.get_snapshot()
		camera.focus_route(snapshot, active_route)
		hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)
		hud.update_snapshot(snapshot, active_route)
	_play_ui("route_switch")


func _spawn_by_index(index: int, other_route: bool) -> void:
	if index < 0 or index >= 8 or sim == null:
		return
	var route := (active_route + 1) % maxi(1, _route_count()) if other_route else active_route
	var def_id := _catalog_id(index)
	if def_id == "":
		return
	if other_route:
		sim.queue_spawn(BattleSim.PLAYER, route, def_id)
		_notify_tutorial("recruit_unit")
	else:
		_on_hud_spawn(def_id)


func _catalog_id(index: int) -> String:
	if sim == null:
		return ""
	var catalog: Array = hud.displayed_catalog() if hud != null else sim.get_snapshot().get("catalog", [])
	if catalog.is_empty():
		catalog = sim.get_snapshot().get("catalog", [])
	if index < 0 or index >= catalog.size():
		return ""
	return String(catalog[index].get("id", ""))


func _on_camera_shake_requested(intensity: float, duration: float) -> void:
	if camera != null and pause_mode == PauseMode.NONE:
		camera.add_shake(intensity, duration)


func _set_pause_mode(mode: int) -> void:
	var prev_mode := pause_mode
	pause_mode = mode
	runner.paused = mode != PauseMode.NONE or (sim != null and sim.is_finished())
	camera.director_paused = mode != PauseMode.NONE
	if mode != PauseMode.NONE:
		camera.reset_shake()
	view.set_visual_paused(mode != PauseMode.NONE)
	hud.set_paused(mode == PauseMode.MENU)
	hud.set_pause_menu(mode == PauseMode.MENU)
	hud.set_guide(mode == PauseMode.GUIDE)
	if hud.tutorial_overlay != null:
		hud.tutorial_overlay.set_paused_state(mode != PauseMode.NONE)
	if mode != PauseMode.NONE:
		view.set_drag_rect(Rect2(), false)
	var audio := _audio()
	if audio != null:
		audio.set_paused(mode == PauseMode.MENU or mode == PauseMode.GUIDE)
	if prev_mode != mode:
		if mode == PauseMode.MENU:
			playtest_log.record_pause()
		if mode == PauseMode.MENU or mode == PauseMode.GUIDE:
			_play_ui("ui_panel_open")
		elif mode == PauseMode.NONE and (prev_mode == PauseMode.MENU or prev_mode == PauseMode.GUIDE):
			_play_ui("ui_panel_close")


func _on_guide_close_requested() -> void:
	if pause_mode == PauseMode.GUIDE:
		_set_pause_mode(guide_return_mode)
	else:
		hud.set_guide(false)


func _on_pause_action(action: String) -> void:
	_play_ui("ui_click")
	match action:
		"resume":
			_set_pause_mode(PauseMode.NONE)
		"guide":
			guide_return_mode = PauseMode.MENU
			_set_pause_mode(PauseMode.GUIDE)
		"backup":
			var backup_path := GameState.backup_progress("pause")
			hud.set_pause_status("已备份当前进度" if backup_path != "" else "暂无存档可备份")
		"settings":
			hud.set_paused(false)
			hud.set_pause_menu(false)
			settings_panel.open(0)
		"restart":
			if not result_recorded and sim != null and sim.elapsed >= 5.0:
				_flush_playtest_log(sim.get_snapshot(), "abandoned", "abandoned_early" if sim.elapsed < 45.0 else "abandoned_mid")
			_set_pause_mode(PauseMode.NONE)
			_reset_and_start()
		"levels":
			if not result_recorded and sim != null and sim.elapsed >= 5.0:
				_flush_playtest_log(sim.get_snapshot(), "abandoned", "abandoned_early" if sim.elapsed < 45.0 else "abandoned_mid")
			get_tree().change_scene_to_file("res://main/level_select.tscn")


func _on_result_action(action: String) -> void:
	_play_ui("ui_click")
	match action:
		"retry":
			_reset_and_start()
		"next":
			if GameState.endless_mode:
				get_tree().change_scene_to_file("res://main/level_select.tscn")
				return
			var next_contract := -1
			for contract_id in GameState.get_contracts():
				if int(contract_id) <= GameState.selected_contract:
					continue
				if GameState.is_contract_unlocked(int(contract_id)) and GameState.star_for(int(contract_id)) <= 0:
					next_contract = int(contract_id)
					break
			if next_contract < 0:
				for contract_id in GameState.get_contracts():
					if GameState.is_contract_unlocked(int(contract_id)) and GameState.star_for(int(contract_id)) <= 0:
						next_contract = int(contract_id)
						break
			if next_contract >= 0:
				GameState.request_expedition(next_contract)
			get_tree().change_scene_to_file("res://main/level_select.tscn")
		"levels":
			get_tree().change_scene_to_file("res://main/level_select.tscn")


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if settings_panel.visible:
		return
	if sim != null and sim.is_finished():
		return
	if pause_mode == PauseMode.GUIDE:
		if event.keycode == KEY_LEFT or event.keycode == KEY_RIGHT:
			hud.change_guide_page(-1 if event.keycode == KEY_LEFT else 1)
			return
		if event.is_action_pressed("toggle_guide") or event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_menu"):
			_set_pause_mode(guide_return_mode)
			return
		return
	if pause_mode == PauseMode.MENU:
		if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause_menu"):
			_set_pause_mode(PauseMode.NONE)
		elif event.is_action_pressed("toggle_guide"):
			guide_return_mode = PauseMode.MENU
			_set_pause_mode(PauseMode.GUIDE)
		return
	if pause_mode == PauseMode.RESULT:
		return

	for i in range(8):
		if event.is_action_pressed("recruit_%d" % (i + 1)):
			_spawn_by_index(i, event.alt_pressed)
			return
	if event.is_action_pressed("route_prev"):
		_set_route(active_route - 1)
	elif event.is_action_pressed("route_next"):
		_set_route(active_route + 1)
	elif event.is_action_pressed("panel_guild"):
		hud.toggle_panel()
		_play_ui("ui_panel_open" if hud.panel_open else "ui_panel_close")
	elif event.is_action_pressed("panel_support"):
		hud.toggle_charter()
		_play_ui("ui_panel_open" if hud.charter_open else "ui_panel_close")
	elif event.is_action_pressed("order_hold"):
		if not selected_ids.is_empty():
			sim.queue_hold_squad(selected_ids)
			_play_ui("order_hold")
			_notify_tutorial("command_squad")
	elif event.is_action_pressed("order_return"):
		if event.ctrl_pressed:
			_set_pause_mode(PauseMode.MENU)
		elif not selected_ids.is_empty():
			sim.queue_return_squad(selected_ids)
			_play_ui("order_return")
			_notify_tutorial("command_squad")
	elif event.is_action_pressed("cam_follow"):
		follow_camera = not follow_camera
		if follow_camera and sim != null:
			camera.focus_route(sim.get_snapshot(), active_route)
		hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)
	elif event.is_action_pressed("toggle_guide"):
		guide_return_mode = PauseMode.NONE
		_set_pause_mode(PauseMode.GUIDE)
	elif event.is_action_pressed("toggle_checklist"):
		hud.toggle_checklist()
	elif event.is_action_pressed("cam_home"):
		follow_camera = false
		camera.focus_base(BattleSim.PLAYER, sim.get_snapshot())
		hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)
	elif event.is_action_pressed("cam_zoom_out"):
		camera.zoom_by(-CameraRig.ZOOM_STEP)
		hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)
	elif event.is_action_pressed("cam_zoom_in"):
		camera.zoom_by(CameraRig.ZOOM_STEP)
		hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)
	elif event.is_action_pressed("pause_menu"):
		if sim != null and not sim.is_finished():
			_set_pause_mode(PauseMode.MENU)
	elif event.keycode == KEY_P:
		_on_promote()
	elif event.keycode == KEY_Z:
		hud.trigger_order_by_id("field_heal")
	elif event.keycode == KEY_X:
		hud.trigger_order_by_id("march_drum")
	elif event.keycode == KEY_C:
		hud.trigger_order_by_id("signal_flare")
	elif event.keycode == KEY_V:
		hud.trigger_order_by_id("emergency_veteran")
	elif event.keycode == KEY_DELETE:
		if not selected_ids.is_empty():
			hud.request_dismiss_selected()
	elif event.is_action_pressed("ui_cancel"):
		if hud.active_order_id != "":
			hud.clear_active_order()
			view.set_order_preview(false)
			playtest_log.record_order_cancel()
		elif hud.charter_open:
			hud.close_charter()
			_play_ui("ui_panel_close")
		elif not hud.panel_open:
			_set_pause_mode(PauseMode.MENU)
		else:
			hud.close_panel()
			_play_ui("ui_panel_close")


func _audio() -> Node:
	return get_node_or_null("/root/AudioService")


func _notify_tutorial(action_name: String) -> void:
	if hud != null and hud.tutorial_overlay != null:
		hud.tutorial_overlay.notify_action(action_name)


func _trigger_story_cues(trigger_type: String, wave_num: int, snap: Dictionary) -> void:
	if GameState.endless_mode or level_data.is_empty():
		return
	var cues: Variant = level_data.get("story_cues", [])
	if not (cues is Array):
		return
	var cur_origin := String(GameState.origin_id)
	var cur_patron := String(snap.get("patron_id", GameState.selected_patron))
	for i in range((cues as Array).size()):
		var raw: Variant = (cues as Array)[i]
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var cue: Dictionary = raw
		var cue_id := String(cue.get("id", "%s_%d" % [trigger_type, i]))
		if _fired_story_cues.has(cue_id):
			continue
		if String(cue.get("trigger", "start")) != trigger_type:
			continue
		if trigger_type == "wave" and int(cue.get("wave", 0)) != wave_num:
			continue
		var only_origin := String(cue.get("only_origin", ""))
		if only_origin != "" and only_origin != cur_origin:
			continue
		var only_patron := String(cue.get("only_patron", ""))
		if only_patron != "" and only_patron != cur_patron:
			continue
		var req_cleared := int(cue.get("require_cleared", 0))
		if req_cleared > 0 and GameState.star_for(req_cleared) <= 0:
			continue
		_fired_story_cues[cue_id] = true
		var focus_prop := String(cue.get("focus_prop", ""))
		if focus_prop != "":
			var prop_pos := _find_prop_pos(snap, focus_prop)
			if prop_pos != Vector2.ZERO:
				camera.focus_world_point(prop_pos, -1.0, float(cue.get("focus_hold", 1.1)), 0.5, true)
		elif cue.has("focus_frac") and cue["focus_frac"] is Array and (cue["focus_frac"] as Array).size() >= 2 and sim != null:
			var ff: Array = cue["focus_frac"]
			camera.focus_world_point(Vector2(sim.world_width * float(ff[0]), sim.world_height * float(ff[1])), -1.0, float(cue.get("focus_hold", 0.9)), 0.5, true)
		hud.show_story_cue(
			String(cue.get("speaker", "")),
			String(cue.get("text", "")),
			float(cue.get("duration", 4.8)),
			String(cue.get("portrait", ""))
		)
		return


func _setup_level_tutorial_and_cues(init_snap: Dictionary) -> void:
	if GameState.endless_mode:
		return
	var cid := int(GameState.selected_contract)
	_trigger_story_cues("start", 0, init_snap)
	if cid == 1:
		if not GameState.tutorial_seen and hud.tutorial_overlay != null:
			_tutorial_contract = 1
			hud.tutorial_overlay.start_sequence([
				{
					"id": "open_guild",
					"title": "联络协会分会",
					"pc_popup": "按 [B] 或点击左上「协会」按钮，查看并升级可用分会、锻造军械。",
					"touch_popup": "点击左上「协会」按钮，查看并升级可用分会、锻造军械。",
					"pc_docked": "按 [B] 或点「协会」打开分会面板",
					"touch_docked": "点击左上「协会」打开分会面板",
					"action": "open_guild",
				},
				{
					"id": "recruit_unit",
					"title": "招募防线士兵",
					"pc_popup": "按 [1-8] 或点击底部兵种卡，在当前路线征募士兵迎敌。",
					"touch_popup": "点击底部兵种卡，在当前路线征募士兵迎敌。",
					"pc_docked": "按 [1-8] 或点兵种卡招募 1 名士兵",
					"touch_docked": "点击底部任意兵种卡招募士兵",
					"action": "recruit_unit",
				},
				{
					"id": "command_squad",
					"title": "调度小队与集结点",
					"pc_popup": "左键/拖框选兵，右键短按移动；或 [Shift+右键] 设置集结点，[H] 驻守。",
					"touch_popup": "点己方士兵选中后再点地面移动；或长按地面设置集结点。",
					"pc_docked": "下达一次移动/驻守/集结指令",
					"touch_docked": "点地面移动或长按设置集结点",
					"action": "command_squad",
				},
				{
					"id": "promote_rank",
					"title": "晋级声望",
					"pc_popup": "击杀金色悬赏目标获取功勋，金币足够后按 [P] 或点顶部晋级按钮。",
					"touch_popup": "击杀金色悬赏目标获取功勋，金币足够后点顶部晋级按钮。",
					"pc_docked": "按 [P] 或点顶部「晋级」提升声望",
					"touch_docked": "点击顶部「晋级」按钮提升声望",
					"action": "promote_rank",
				},
			], cid)
	elif cid == 6:
		if not GameState.tutorial_seen and hud.tutorial_overlay != null:
			_tutorial_contract = 6
			hud.tutorial_overlay.start_sequence([
				{
					"id": "tactical_order",
					"title": "使用战术令",
					"pc_popup": "晋级 R1 后可按 [Z/X/C/V] 释放包扎/战鼓/照明/老兵等战术令。",
					"touch_popup": "晋级 R1 后点击左下战术令按钮（包扎/战鼓/照明/老兵）。",
					"pc_docked": "按 [Z/X/C/V] 或点击释放 1 次战术令",
					"touch_docked": "点击左下任意战术令并释放",
					"action": "tactical_order",
				},
				{
					"id": "dismiss_rotate",
					"title": "裁撤轮换兵力",
					"pc_popup": "选中多余士兵后按 [Del] 或点「遣散」退还金币并腾出人口上限。",
					"touch_popup": "选中多余士兵后点击面板「遣散」退还金币并腾出人口。",
					"pc_docked": "选中士兵后按 [Del] 或点「遣散」",
					"touch_docked": "选中士兵后点击「遣散」轮换",
					"action": "dismiss_rotate",
				},
			], cid)


func _on_tutorial_step_started(step_id: String, _step: Dictionary) -> void:
	playtest_log.record_tutorial_start(step_id)
	if _tutorial_contract == 1 and step_id == "command_squad" and sim != null:
		var focus_pos := _find_enemy_spawn_pos("enemy_north")
		camera.focus_world_point(focus_pos, -1.0, 1.0, 0.5, true)


func _on_tutorial_step_completed(step_id: String) -> void:
	playtest_log.record_tutorial_complete(step_id)


func _on_tutorial_sequence_finished(skipped: bool) -> void:
	playtest_log.record_tutorial_finish(skipped)
	if _tutorial_contract == 1:
		GameState.mark_tutorial_seen()


func _flush_playtest_log(snapshot: Dictionary, outcome: String, loss_reason: String) -> void:
	if _playtest_logged:
		return
	_playtest_logged = true
	var payload: Dictionary = playtest_log.build_payload(snapshot, outcome, loss_reason, _battle_real_elapsed)
	_last_summary_text = PlaytestLogScript.format_summary_text(payload)
	playtest_log.write_summary(snapshot, outcome, loss_reason, _battle_real_elapsed)
	if hud != null:
		hud.set_result_summary_available(_last_summary_text != "")


func _on_copy_summary_requested() -> void:
	if _last_summary_text == "":
		return
	if DisplayServer.get_name() != "headless":
		DisplayServer.clipboard_set(_last_summary_text)
	if hud != null:
		hud.set_copy_summary_feedback("已复制摘要 ✓")


func _find_enemy_spawn_pos(route_id: String) -> Vector2:
	if sim != null:
		var snap := sim.get_snapshot()
		for r in snap.get("enemy_spawns", []):
			if String(r.get("id", "")) == route_id:
				var p: Variant = r.get("pos", [])
				if p is Array and (p as Array).size() >= 2:
					return Vector2(float(p[0]), float(p[1]))
	return Vector2(sim.world_width * 0.72, sim.world_height * 0.34) if sim != null else Vector2(1152.0, 306.0)


func _find_prop_pos(snap: Dictionary, prop_type: String) -> Vector2:
	for prop in snap.get("map", {}).get("props", []):
		if String(prop.get("type", "")) == prop_type:
			var p: Variant = prop.get("pos", [])
			if p is Array and (p as Array).size() >= 2:
				return Vector2(float(p[0]), float(p[1]))
	return Vector2.ZERO


func _play_ui(sfx_id: String) -> void:
	var audio := _audio()
	if audio != null:
		audio.play_ui(sfx_id)
