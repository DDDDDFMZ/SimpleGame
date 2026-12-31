extends SceneTree

var failures := 0
const TEST_SAVE_PATH := "user://test_m8_campaign_save.json"
const TEST_BACKUP_DIR := "user://test_m8_campaign_backups"
const TEST_CORRUPT_DIR := "user://test_m8_campaign_corrupt"
var _prev_save_service: Node = null


func _initialize() -> void:
	_cleanup_temp()
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed to load")
		quit(1)
		return
	_check(data.campaign_nodes.size() == 7, "seven campaign nodes")
	_check(data.campaign_nodes[1]["requires"].is_empty(), "node 1 is a root")
	_check(data.campaign_nodes[6]["requires"] == [1] and bool(data.campaign_nodes[6]["optional"]), "node 6 is optional branch off node 1")
	_check(data.campaign_nodes[2]["requires"] == [1], "node 2 requires node 1")
	_check(data.campaign_nodes[7]["requires"] == [2] and bool(data.campaign_nodes[7]["optional"]), "node 7 is optional branch off node 2")
	_check(data.campaign_nodes[3]["requires"] == [2], "guild branch requires node 2")
	_check(data.campaign_nodes[4]["requires"] == [2], "noble branch requires node 2")
	_check(data.campaign_nodes[5]["requires"] == [3, 4], "final node requires both main branches only")
	_check(data.campaign_edges.size() == 8, "eight tree edges")
	_check((data.campaign_nodes[4]["allowed_patrons"] as Array).has("freeports"), "noble node allows free ports")

	var gs := root.get_node_or_null("GameState")
	if gs == null:
		_check(false, "GameState autoload present")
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
	gs.factions_unlocked = false
	gs.selected_patron = ""
	gs.set_origin("verdant_ranger")
	_check(gs.origin_guild_id() == "verdant", "origin guild resolves from origin")
	_check(gs.other_guild_id() == "iron", "other guild is the first non-origin guild")
	_check(String(gs.campaign_issuer(1)["type"]) == "origin_guild", "node 1 issuer is the origin guild")
	_check(String(gs.campaign_issuer(1)["id"]) == "verdant", "node 1 issuer resolves to verdant")
	_check(String(gs.campaign_issuer(3)["type"]) == "other_guild", "node 3 issuer is another guild")
	_check(String(gs.campaign_issuer(3)["id"]) == "iron", "node 3 resolves to iron for a verdant origin")
	gs.set_patron("crown")
	_check(String(gs.campaign_issuer(4)["id"]) == "crown", "faction node resolves the selected patron")

	gs.stars = {}
	_check(gs.is_contract_unlocked(1), "root node is open")
	_check(not gs.is_contract_unlocked(2), "node 2 is locked without node 1")
	gs.stars = {"1": 3}
	_check(gs.is_contract_unlocked(2), "node 2 opens after node 1")
	_check(not gs.is_contract_unlocked(3), "guild branch waits for node 2")
	gs.stars = {"1": 3, "2": 3}
	_check(gs.is_contract_unlocked(3) and gs.is_contract_unlocked(4), "both branches open after node 2")
	_check(not gs.is_contract_unlocked(5), "final node waits for both branches")
	gs.stars = {"1": 3, "2": 3, "3": 2, "4": 2}
	_check(gs.is_contract_unlocked(5), "final node opens when both main branches are cleared without optional nodes")

	gs.origin_chosen = true
	gs.factions_unlocked = true
	var select_scene: Node = load("res://main/level_select.tscn").instantiate()
	root.add_child(select_scene)
	await process_frame
	_check(select_scene.contract_ids == [1, 6, 2, 7, 3, 4, 5], "level select uses campaign order")
	_check(select_scene._node_rect(1).size == Vector2(138.0, 56.0), "tree node rect is drawn")
	select_scene._open_world_map()
	_check(select_scene.world_map_open and select_scene._world_overlay.visible, "world map modal opens")
	select_scene._close_world_map()
	_check(not select_scene.world_map_open and not select_scene._world_overlay.visible, "world map modal closes")
	select_scene._start_contract(4)
	_check(select_scene.expedition_panel.visible, "noble node opens the expedition panel")
	_check(select_scene.expedition_panel.faction_ids.size() == 2, "noble node filters patrons")
	select_scene.expedition_panel.close()
	_check(select_scene.pending_contract_id == 0, "closing the expedition panel cancels")
	select_scene.queue_free()

	_finish()


func _finish() -> void:
	var gs := root.get_node_or_null("GameState")
	if gs != null:
		gs.save_service_override = _prev_save_service
	_cleanup_temp()
	if failures == 0:
		print("M8 CAMPAIGN TESTS PASS")
		quit(0)
	else:
		printerr("M8 CAMPAIGN TESTS FAIL: %d" % failures)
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


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)
