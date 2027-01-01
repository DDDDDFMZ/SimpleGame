extends SceneTree

var failures := 0
const TEST_SAVE_PATH := "user://test_m8_prep_save.json"
const TEST_BACKUP_DIR := "user://test_m8_prep_backups"
const TEST_CORRUPT_DIR := "user://test_m8_prep_corrupt"
var _prev_save_service: Node = null


func _initialize() -> void:
	_cleanup_temp()
	var gs := root.get_node_or_null("GameState")
	if gs == null:
		printerr("GameState missing")
		_finish()
		return
	await process_frame
	var save_script: Script = load("res://autoload/save_service.gd")
	var isolated_save: Node = save_script.new()
	isolated_save.name = "IsolatedSaveService"
	isolated_save.configure_paths(TEST_SAVE_PATH, TEST_BACKUP_DIR, TEST_CORRUPT_DIR)
	root.add_child(isolated_save)
	_prev_save_service = gs.save_service_override
	gs.save_service_override = isolated_save
	gs.origin_chosen = true
	gs.origin_id = "iron_veteran"
	gs.factions_unlocked = true
	gs.endless_unlocked = true
	gs.stars = {"1": 3, "2": 3, "3": 2, "4": 2, "5": 1}
	gs.faction_trust["crown"] = 3
	gs.faction_trust["freeports"] = 3
	var info: Dictionary = gs.expedition_info(1)
	_check(not info.is_empty(), "expedition info resolves node 1")
	_check(String(info.get("map_name", "")) != "", "expedition info exposes map name")
	_check(String(info.get("brief", "")) != "", "expedition info exposes brief")
	_check(not bool(info.get("choice", true)), "guild node is fixed-issuer")

	var select_scene: Node = load("res://main/level_select.tscn").instantiate()
	root.add_child(select_scene)
	await process_frame
	var audio := root.get_node_or_null("AudioService")
	select_scene._start_contract(1)
	var panel = select_scene.expedition_panel
	_check(panel.visible, "node 1 opens the expedition panel")
	_check(not panel.is_choice, "node 1 has no patron choice")
	_check(panel.faction_ids.is_empty(), "node 1 does not list factions")
	_check(panel.selected_patron == "", "node 1 starts with no patron")
	if audio != null:
		_check(audio.get_current_bgm() == "bgm_title_hub", "node 1 expedition keeps hub BGM")
	panel.close()
	if audio != null:
		_check(audio.get_current_bgm() == "bgm_title_hub", "closing node 1 keeps hub BGM")
	select_scene._start_contract(4)
	_check(panel.visible, "noble node opens the expedition panel")
	_check(panel.is_choice, "noble node is a patron-choice node")
	_check(panel.faction_ids.size() == 2, "noble node lists crown and free ports")
	if audio != null:
		_check(audio.get_current_bgm() == "bgm_title_hub", "noble node expedition keeps hub BGM")
	panel.close()
	select_scene._start_endless()
	_check(panel.visible and panel.is_endless, "endless opens the expedition panel")
	_check(panel.info.get("title", "") == "无尽悬赏", "endless panel uses endless info")
	if audio != null:
		_check(audio.get_current_bgm() == "bgm_title_hub", "endless expedition keeps hub BGM")
	panel.close()
	if audio != null:
		_check(audio.get_current_bgm() == "bgm_title_hub", "closing endless keeps hub BGM")

	select_scene.queue_free()
	await process_frame
	gs.request_expedition(2)
	var next_scene: Node = load("res://main/level_select.tscn").instantiate()
	root.add_child(next_scene)
	await process_frame
	await process_frame
	_check(next_scene.expedition_panel.visible, "result-next hint auto-opens preparation")
	_check(next_scene.expedition_panel.contract_id == 2, "result-next hint opens the requested node")
	next_scene.expedition_panel.close()
	next_scene.queue_free()

	_finish()


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _finish() -> void:
	var gs := root.get_node_or_null("GameState")
	if gs != null:
		gs.save_service_override = _prev_save_service
	_cleanup_temp()
	if failures == 0:
		print("M8 PREP TESTS PASS")
		quit(0)
	else:
		printerr("M8 PREP TESTS FAIL: %d" % failures)
		quit(1)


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
