extends SceneTree

const PlaytestLogScript := preload("res://ui/playtest_log.gd")
const PlatformUIScript := preload("res://ui/platform_ui.gd")

const TMP_LOG_DIR := "user://test_v13c_playtest_logs"
const TMP_SAVE := "user://test_v13c_save.json"
const TMP_BKP := "user://test_v13c_backups"
const TMP_CORRUPT := "user://test_v13c_corrupt"
const TMP_SETTINGS := "user://test_v13c_settings.json"
const TMP_SETTINGS_CORRUPT := "user://test_v13c_settings_corrupt"

var failures := 0


func _initialize() -> void:
	var save_svc: Node = root.get_node_or_null("SaveService")
	var set_svc: Node = root.get_node_or_null("SettingsService")
	var gs: Node = root.get_node_or_null("GameState")
	var old_save_path: String = String(save_svc.save_path) if save_svc != null else ""
	var old_bkp_dir: String = String(save_svc.backup_dir) if save_svc != null else ""
	var old_corrupt_dir: String = String(save_svc.corrupt_dir) if save_svc != null else ""
	var old_set_path: String = String(set_svc.settings_path) if set_svc != null else ""
	var old_set_corrupt: String = String(set_svc.corrupt_dir) if set_svc != null else ""
	var old_tutorial_seen: bool = bool(gs.tutorial_seen) if gs != null else false
	var old_contract: int = int(gs.selected_contract) if gs != null else 1
	var old_endless: bool = bool(gs.endless_mode) if gs != null else false

	_clean_dir(TMP_LOG_DIR)
	PlaytestLogScript.log_dir_override = TMP_LOG_DIR
	if save_svc != null:
		save_svc.configure_paths(TMP_SAVE, TMP_BKP, TMP_CORRUPT)
	if set_svc != null:
		set_svc.configure_paths(TMP_SETTINGS, TMP_SETTINGS_CORRUPT)

	await _test_logger_privacy_and_rotation()
	await _test_battle_telemetry_and_flush()
	await _test_safe_area_touch_hitboxes_and_guide()
	await _test_settings_log_section()

	# Restore global overrides and clean temporary files
	PlatformUIScript.android_override = -1
	PlatformUIScript.touch_ui_override = -1
	PlatformUIScript.safe_margins_override = {}
	PlaytestLogScript.log_dir_override = ""
	if gs != null:
		gs.tutorial_seen = old_tutorial_seen
		gs.selected_contract = old_contract
		gs.endless_mode = old_endless
	if save_svc != null:
		save_svc.configure_paths(old_save_path, old_bkp_dir, old_corrupt_dir)
	if set_svc != null:
		set_svc.configure_paths(old_set_path, old_set_corrupt)
	_clean_dir(TMP_LOG_DIR)
	_clean_dir(TMP_BKP)
	_clean_dir(TMP_CORRUPT)
	_clean_dir(TMP_SETTINGS_CORRUPT)
	for p in [TMP_SAVE, TMP_SETTINGS]:
		var abs_p := ProjectSettings.globalize_path(p)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(abs_p)

	if failures == 0:
		print("V1.3-C PLAYTEST TESTS PASS")
		quit(0)
	else:
		printerr("V1.3-C PLAYTEST TESTS FAIL: %d" % failures)
		quit(1)


func _test_logger_privacy_and_rotation() -> void:
	_clean_dir(TMP_LOG_DIR)
	var logger: PlaytestLogScript = PlaytestLogScript.new()
	logger.reset({
		"platform": "desktop",
		"touch_ui": false,
		"contract": 1,
		"endless": false,
		"level_id": "level_01",
		"origin": "iron_veteran",
		"patron": "",
		"hero_level": 2,
		"tutorial_contract": 1,
	})
	logger.record_action("recruit_clicks", 3)
	logger.record_action("recruit_batches", 1)
	logger.record_action("queue_cancels", 1)
	logger.record_action("early_calls", 2)
	logger.record_forge("iron_thorns")
	logger.record_order_cast("field_heal")
	logger.record_tutorial_start("open_guild")
	logger.record_tutorial_complete("open_guild")
	logger.record_tutorial_start("recruit_unit")
	logger.record_empty_ground_tap(Vector2(100.0, 100.0), 1.0)
	logger.record_empty_ground_tap(Vector2(104.0, 102.0), 1.2)
	logger.record_order_cancel()
	logger.record_failed_recruit()
	logger.record_pause()

	var fake_snap := {
		"contract": 1,
		"elapsed": 62.4,
		"stars": 3,
		"wave_index": 4,
		"base_hp": [18, 20],
		"gold": 45,
		"kills": 19,
		"rep_rank": 1,
		"result_stats": {"units_lost": 2},
	}
	var payload: Dictionary = logger.build_payload(fake_snap, "victory", "", 65.2)
	var text := JSON.stringify(payload)
	_check(not text.contains("username") and not text.contains("hostname") and not text.contains("C:\\") and not text.contains("d:\\"), "payload excludes personal/path fields")
	_check(absf(float(payload.get("sim_time_s", 0.0)) - 62.4) < 0.05, "sim_time_s reads snapshot.elapsed (got %s)" % str(payload.get("sim_time_s", 0.0)))
	_check(String((payload.get("tutorial", {}) as Dictionary).get("stuck_step", "")) == "recruit_unit", "stuck_step detects unfinished tutorial step")
	_check(int((payload.get("ux_friction", {}) as Dictionary).get("rapid_double_taps", 0)) == 1, "rapid double empty taps counted")
	var summary: String = PlaytestLogScript.format_summary_text(payload)
	_check(summary.contains("灰港盲测") and summary.contains("提前波:2") and summary.contains("iron_thorns") and summary.contains("教学卡点:recruit_unit"), "format_summary_text produces concise Chinese summary")

	var first_path: String = logger.write_summary(fake_snap, "victory", "", 65.2)
	_check(first_path != "" and FileAccess.file_exists(first_path), "write_summary persists json to override dir")
	var readback: Variant = JSON.parse_string(FileAccess.get_file_as_string(first_path))
	_check(typeof(readback) == TYPE_DICTIONARY and int((readback as Dictionary).get("kills", 0)) == 19, "persisted json round-trips cleanly")

	for _i in range(34):
		logger.write_summary(fake_snap, "victory", "", 65.2)
	var files: Array = PlaytestLogScript.list_logs(TMP_LOG_DIR)
	_check(files.size() == PlaytestLogScript.MAX_LOGS, "rotation enforces MAX_LOGS=%d (got %d)" % [PlaytestLogScript.MAX_LOGS, files.size()])
	await process_frame


func _test_battle_telemetry_and_flush() -> void:
	_clean_dir(TMP_LOG_DIR)
	var gs: Node = root.get_node_or_null("GameState")
	if gs != null:
		gs.endless_mode = false
		gs.selected_contract = 1
		gs.tutorial_seen = false
	PlatformUIScript.android_override = 0
	PlatformUIScript.touch_ui_override = 0

	var battle: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(battle)
	await process_frame
	await process_frame

	battle._on_hud_spawn("swordsman")
	battle._on_hud_spawn_batch("swordsman", 2)
	battle._on_recruit_queue_cancel(0)
	battle._on_call_wave_early_requested()
	battle._on_forge_branch_requested("iron", "iron_thorns")
	battle._on_order_requested("field_heal", Vector2(300.0, 300.0))
	battle._on_guild_panel_opened()
	battle._on_promote()
	battle._on_dismiss_requested([99999])
	battle._on_world_touch_tap(Vector2(10.0, 10.0))
	battle.hud.active_order_id = "signal_flare"
	battle._on_world_right_click(Vector2(50.0, 50.0), false)
	battle._set_pause_mode(battle.PauseMode.MENU)
	battle._set_pause_mode(battle.PauseMode.NONE)

	var p: Dictionary = battle.playtest_log.build_payload(battle.sim.get_snapshot(), "victory", "", 12.0)
	var act: Dictionary = p.get("actions", {})
	var ux: Dictionary = p.get("ux_friction", {})
	_check(int(act.get("recruit_clicks", 0)) >= 1, "battle records recruit click")
	_check(int(act.get("recruit_batches", 0)) >= 1, "battle records recruit batch")
	_check(int(act.get("queue_cancels", 0)) >= 1, "battle records queue cancel")
	_check(int(act.get("early_calls", 0)) >= 1, "battle records early call")
	_check((act.get("forge_branches_chosen", []) as Array).has("iron_thorns"), "battle records forge branch")
	_check(int(act.get("orders_total", 0)) >= 1, "battle records order cast")
	_check(int(act.get("guild_panel_opens", 0)) >= 1, "battle records guild panel open")
	_check(int(act.get("promotions", 0)) >= 1, "battle records promotion")
	_check(int(act.get("dismissals", 0)) >= 1, "battle records dismissal")
	_check(int(ux.get("order_cancels", 0)) >= 1, "battle records order cancel")
	_check(int(ux.get("pause_opens", 0)) >= 1, "battle records pause open")
	_check(int(ux.get("empty_ground_taps", 0)) >= 1, "battle records empty ground tap")

	# Test victory flush + copy summary feedback
	battle.sim.finished = true
	battle.sim.winner = BattleSim.PLAYER
	battle._on_ticked(battle.sim.get_snapshot())
	_check(PlaytestLogScript.list_logs(TMP_LOG_DIR).size() == 1, "victory writes exactly 1 summary log")
	_check(battle.hud._result_copy_btn != null and battle.hud._result_copy_btn.visible, "result modal exposes copy summary button")
	battle._on_copy_summary_requested()
	_check(battle.hud.last_copied_feedback.contains("已复制"), "copy summary callback updates feedback text")

	# Test abandoned flush
	battle._reset_and_start()
	battle.sim.elapsed = 12.0
	battle._on_pause_action("restart")
	var logs_after_abandon: Array = PlaytestLogScript.list_logs(TMP_LOG_DIR)
	_check(logs_after_abandon.size() == 2, "mid-battle restart writes abandoned log")
	var ab_data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(String(logs_after_abandon[0])))
	_check(String(ab_data.get("outcome", "")) == "abandoned" and String(ab_data.get("loss_reason", "")) == "abandoned_early", "abandoned early reason recorded accurately")

	battle.queue_free()
	await process_frame


func _test_safe_area_touch_hitboxes_and_guide() -> void:
	PlatformUIScript.android_override = 1
	PlatformUIScript.touch_ui_override = 1
	PlatformUIScript.safe_margins_override = {"left": 28.0, "top": 8.0, "right": 28.0, "bottom": 12.0}

	var battle: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(battle)
	await process_frame
	await process_frame
	var hud: Control = battle.hud
	hud.relayout()
	var vp: Vector2 = PlatformUIScript.viewport_size(hud)
	var safe_left := 28.0
	var safe_top := 8.0
	var safe_right := vp.x - 28.0
	var safe_bottom := vp.y - 12.0

	_check(hud._top_bar.position.x >= safe_left and hud._top_bar.position.y >= safe_top, "top_bar stays inside safe area")
	_check(hud.minimap_widget.position.x + hud.minimap_widget.size.x <= safe_right + 0.5, "minimap stays inside right safe inset")
	_check(hud._bottom_bar.position.x + hud._bottom_bar.size.x <= safe_right + 0.5 and hud._bottom_bar.position.y + hud._bottom_bar.size.y <= safe_bottom + 0.5, "recruit matrix stays inside bottom-right safe area")
	_check(hud._order_bar.position.x >= safe_left and hud._order_bar.position.y + hud._order_bar.size.y <= safe_bottom + 0.5, "order bar stays inside bottom-left safe area")
	_check(hud._btn_early_call.custom_minimum_size.y >= 22.0, "touch early-call button enlarges hitbox")
	_check(hud._btn_minimap_toggle.size.x >= 24.0 and hud._btn_minimap_toggle.size.y >= 22.0, "touch minimap toggle enlarges hitbox")
	_check(hud._btn_recruit_sort.custom_minimum_size.y >= 20.0, "touch recruit sort button enlarges hitbox")

	hud.guide_page = 0
	hud._refresh_guide()
	_check(hud._guide_lbl.text.contains("上拉") and hud._guide_lbl.text.contains("提前召波"), "guide page 1 mentions pull-up queue and early call")
	hud.guide_page = 1
	hud._refresh_guide()
	_check(hud._guide_lbl.text.contains("×1.20") and hud._guide_lbl.text.contains("射程 +10%"), "guide page 2 reflects updated high-ground bonus")

	battle.queue_free()
	await process_frame


func _test_settings_log_section() -> void:
	PlatformUIScript.android_override = 0
	PlatformUIScript.touch_ui_override = 0
	PlatformUIScript.safe_margins_override = {}
	var panel: Control = load("res://ui/settings_panel.tscn").instantiate()
	root.add_child(panel)
	await process_frame
	panel.open(2)
	_check(panel._log_count_lbl != null and panel._log_count_lbl.text.contains("已记录"), "settings panel displays local playtest log count")
	_check(panel._log_copy_btn != null and not panel._log_copy_btn.disabled, "settings copy latest log button enabled when logs exist")
	panel._log_copy_btn.pressed.emit()
	_check(panel._log_count_lbl.text.contains("已复制"), "settings copy latest log button updates status cleanly")
	panel.close()
	panel.queue_free()
	await process_frame


func _clean_dir(dir_path: String) -> void:
	var abs_dir := ProjectSettings.globalize_path(dir_path)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return
	var dir := DirAccess.open(dir_path)
	if dir != null:
		for f in dir.get_files():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(dir_path + "/" + String(f)))
	DirAccess.remove_absolute(abs_dir)


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: " + msg)
	else:
		failures += 1
		printerr("FAIL: " + msg)
