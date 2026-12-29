extends Node2D

const PlatformUIScript := preload("res://ui/platform_ui.gd")

enum PauseMode { NONE, MENU, GUIDE, RESULT }

var battle_seed_override: int = -1
var _rng := RandomNumberGenerator.new()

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


func _ready() -> void:
	runner.ticked.connect(_on_ticked)
	view.setup(runner)
	hud.spawn_requested.connect(_on_hud_spawn)
	hud.charter_requested.connect(_on_charter_spawn)
	hud.guild_action_requested.connect(_on_guild_action)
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
	hud.station_order_changed.connect(_on_station_order_changed)
	settings_panel.station_order_changed.connect(_on_station_order_changed)
	settings_panel.formation_mode_changed.connect(_on_formation_mode_changed)
	settings_panel.closed.connect(_on_settings_closed)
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
	var audio := _audio()
	if audio != null:
		audio.reset_battle_state()


func _process(delta: float) -> void:
	if pause_mode != PauseMode.NONE or sim == null or sim.is_finished():
		return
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


func _on_ticked(snapshot: Dictionary) -> void:
	_clean_selection(snapshot)
	if follow_camera and pause_mode == PauseMode.NONE:
		camera.focus_route(snapshot, active_route)
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)
	hud.set_selection(selected_ids)
	hud.update_snapshot(snapshot, active_route)
	var audio := _audio()
	if audio != null:
		audio.consume_battle_snapshot(snapshot, camera.camera_rect())
	var hp_arr: Array = snapshot.get("base_hp", [])
	if not hp_arr.is_empty():
		var cur_hp := int(hp_arr[0])
		if _last_player_base_hp >= 0 and cur_hp < _last_player_base_hp:
			PlatformUIScript.haptic(35)
		_last_player_base_hp = cur_hp
	var cur_rank := int(snapshot.get("rep_rank", 0))
	if _last_rep_rank >= 0 and cur_rank > _last_rep_rank:
		PlatformUIScript.haptic(25)
	_last_rep_rank = cur_rank

	if bool(snapshot.get("finished", false)) and not result_recorded:
		result_recorded = true
		pause_mode = PauseMode.RESULT
		runner.paused = true
		if GameState.endless_mode:
			GameState.record_endless(int(snapshot.get("score", 0)), int(snapshot.get("wave_index", 0)))
		else:
			var issuer: Dictionary = GameState.current_issuer()
			GameState.record_result(int(snapshot.get("contract", 0)), int(snapshot.get("stars", 0)), snapshot.get("guild_usage", {}), String(snapshot.get("patron_id", "")), snapshot, String(issuer.get("type", "")), String(issuer.get("id", "")))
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
	if sim != null and pause_mode == PauseMode.NONE and not sim.is_finished():
		sim.queue_spawn(BattleSim.PLAYER, active_route, def_id)


func _on_charter_spawn(def_id: String) -> void:
	if sim != null and pause_mode == PauseMode.NONE and not sim.is_finished():
		sim.queue_charter_spawn(def_id, active_route)


func _on_guild_action(guild_id: String) -> void:
	if sim != null and pause_mode == PauseMode.NONE:
		sim.queue_guild_action(guild_id)


func _on_promote() -> void:
	if sim != null and pause_mode == PauseMode.NONE:
		sim.queue_promote()


func _on_minimap_clicked(world_pos: Vector2) -> void:
	if pause_mode != PauseMode.NONE:
		return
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
	elif not selected_ids.is_empty():
		sim.queue_move_squad(selected_ids, world_pos)
		_play_ui("order_move")


func _on_drag_started(screen_pos: Vector2) -> void:
	if pause_mode != PauseMode.NONE:
		return
	drag_world_start = _screen_to_world(screen_pos)
	last_pointer_world = drag_world_start
	view.set_drag_rect(Rect2(drag_world_start, Vector2.ZERO), true)


func _on_drag_updated(screen_pos: Vector2) -> void:
	last_pointer_world = _screen_to_world(screen_pos)
	view.set_drag_rect(Rect2(drag_world_start, last_pointer_world - drag_world_start).abs(), true)


func _on_drag_finished(screen_pos: Vector2, additive: bool) -> void:
	if pause_mode != PauseMode.NONE:
		view.set_drag_rect(Rect2(), false)
		return
	var end := _screen_to_world(screen_pos)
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
	var world_pos := _screen_to_world(screen_pos)
	if shift:
		sim.queue_set_rally(active_route, world_pos)
		_play_ui("order_rally")
	elif not selected_ids.is_empty():
		sim.queue_move_squad(selected_ids, world_pos)
		_play_ui("order_move")


func _on_world_pan_dragged(screen_delta: Vector2) -> void:
	if pause_mode != PauseMode.NONE or sim == null or sim.is_finished():
		return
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
	camera.zoom_by(delta)
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)


func _on_pinch_zoom_requested(new_zoom: float) -> void:
	if pause_mode == PauseMode.RESULT:
		return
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


func _on_order_return_requested() -> void:
	if sim == null or pause_mode != PauseMode.NONE or selected_ids.is_empty():
		return
	sim.queue_return_squad(selected_ids)
	_play_ui("order_return")


func _on_follow_toggle_requested() -> void:
	follow_camera = not follow_camera
	if follow_camera and sim != null:
		camera.focus_route(sim.get_snapshot(), active_route)
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)


func _on_home_requested() -> void:
	if sim == null:
		return
	follow_camera = false
	camera.focus_base(BattleSim.PLAYER, sim.get_snapshot())
	hud.set_camera(camera.camera_pos(), camera.zoom_level, follow_camera)


func _on_world_touch_tap(screen_pos: Vector2) -> void:
	if sim == null or pause_mode != PauseMode.NONE:
		return
	var world_pos := _screen_to_world(screen_pos)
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
		return
	selected_ids.clear()
	_update_selection_view()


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
	sim.queue_spawn(BattleSim.PLAYER, route, _catalog_id(index))


func _catalog_id(index: int) -> String:
	if sim == null:
		return ""
	var catalog: Array = sim.get_snapshot().get("catalog", [])
	if index < 0 or index >= catalog.size():
		return ""
	return String(catalog[index].get("id", ""))


func _set_pause_mode(mode: int) -> void:
	var prev_mode := pause_mode
	pause_mode = mode
	runner.paused = mode != PauseMode.NONE or (sim != null and sim.is_finished())
	hud.set_paused(mode == PauseMode.MENU)
	hud.set_pause_menu(mode == PauseMode.MENU)
	hud.set_guide(mode == PauseMode.GUIDE)
	if mode != PauseMode.NONE:
		view.set_drag_rect(Rect2(), false)
	var audio := _audio()
	if audio != null:
		audio.set_paused(mode == PauseMode.MENU or mode == PauseMode.GUIDE)
	if prev_mode != mode:
		if mode == PauseMode.MENU or mode == PauseMode.GUIDE:
			_play_ui("ui_panel_open")
		elif mode == PauseMode.NONE and (prev_mode == PauseMode.MENU or prev_mode == PauseMode.GUIDE):
			_play_ui("ui_panel_close")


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
			_set_pause_mode(PauseMode.NONE)
			_reset_and_start()
		"levels":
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
	elif event.is_action_pressed("order_return"):
		if event.ctrl_pressed:
			_set_pause_mode(PauseMode.MENU)
		elif not selected_ids.is_empty():
			sim.queue_return_squad(selected_ids)
			_play_ui("order_return")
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
	elif event.is_action_pressed("ui_cancel"):
		if hud.charter_open:
			hud.close_charter()
			_play_ui("ui_panel_close")
		elif not hud.panel_open:
			_set_pause_mode(PauseMode.MENU)
		else:
			hud.close_panel()
			_play_ui("ui_panel_close")


func _audio() -> Node:
	return get_node_or_null("/root/AudioService")


func _play_ui(sfx_id: String) -> void:
	var audio := _audio()
	if audio != null:
		audio.play_ui(sfx_id)
