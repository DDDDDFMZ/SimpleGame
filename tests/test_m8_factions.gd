extends SceneTree

var failures := 0
const TEST_SAVE_PATH := "user://test_m8_factions_save.json"
const TEST_BACKUP_DIR := "user://test_m8_factions_backups"
const TEST_CORRUPT_DIR := "user://test_m8_factions_corrupt"
var _prev_save_service: Node = null


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed to load")
		quit(1)
		return
	_check(data.faction_defs.size() == 2, "two factions loaded")
	_check(data.faction_order.has("crown") and data.faction_order.has("freeports"), "faction order loaded")
	await _test_level_select_gate()

	if failures == 0:
		print("M8 FACTION TESTS PASS")
		quit(0)
	else:
		printerr("M8 FACTION TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _test_level_select_gate() -> void:
	await process_frame
	var gs := root.get_node_or_null("GameState")
	if gs == null:
		_check(false, "GameState autoload present")
		return
	var save_script: Script = load("res://autoload/save_service.gd")
	var isolated_save: Node = save_script.new()
	isolated_save.name = "IsolatedSaveService"
	isolated_save.configure_paths(TEST_SAVE_PATH, TEST_BACKUP_DIR, TEST_CORRUPT_DIR)
	root.add_child(isolated_save)
	_prev_save_service = gs.save_service_override
	gs.save_service_override = isolated_save
	gs.origin_chosen = true
	gs.factions_unlocked = true
	gs.selected_patron = "crown"
	gs.faction_trust["crown"] = 3
	gs.stars = {"1": 3, "2": 3}
	var select_scene: Node = load("res://main/level_select.tscn").instantiate()
	root.add_child(select_scene)
	await process_frame
	select_scene._start_contract(4)
	_check(select_scene.expedition_panel.visible, "noble node opens the expedition panel")
	_check(select_scene.expedition_panel.faction_ids.size() == 2, "expedition panel lists only crown and free ports")
	_check(select_scene.expedition_panel.support_units.size() == 2, "crown expedition lists two support units")
	select_scene.expedition_panel.close()
	_check(select_scene.pending_contract_id == 0, "canceling expedition clears pending contract")
	select_scene._start_contract(4)
	select_scene.expedition_panel.selected_patron = "crown"
	select_scene.expedition_panel._refresh_options()
	select_scene.expedition_panel.selected_support = ["royal_knight"]
	select_scene.expedition_panel._confirm()
	await process_frame
	await process_frame
	_check(gs.selected_patron == "crown", "patron selection is stored before battle")
	_check(int(gs.profile().get("patron_bonus", {}).get("support_slots", 0)) == 1, "profile carries rank-1 support slots")
	_check(gs.selected_support_units == ["royal_knight"], "support selection reaches the battle profile")
	_check(current_scene != null and current_scene.name == "Battle", "expedition confirm starts the battle")
	if current_scene != null and current_scene.get("sim") != null:
		_check(current_scene.sim.patron_id == "crown", "battle receives the selected patron")
		_check(current_scene.sim.patron_gold_bonus == 10, "battle receives rank-1 crown gold bonus")
		_check(current_scene.sim.charter_used == 1, "preselected support consumes a support slot")
		var hud = current_scene.get("hud")
		if hud != null:
			hud.toggle_charter()
			_check(hud.charter_open, "T panel opens in battle")
			hud.close_charter()
	select_scene.queue_free()
	gs.save_service_override = _prev_save_service
	_cleanup_temp()


func _cleanup_temp() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
	for dir_path in [TEST_BACKUP_DIR, TEST_CORRUPT_DIR]:
		var abs_dir := ProjectSettings.globalize_path(dir_path)
		if DirAccess.dir_exists_absolute(abs_dir):
			var d := DirAccess.open(dir_path)
			if d != null:
				for f in d.get_files():
					DirAccess.remove_absolute(ProjectSettings.globalize_path(dir_path + "/" + f))
			DirAccess.remove_absolute(abs_dir)
