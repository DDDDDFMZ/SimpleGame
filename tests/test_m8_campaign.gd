extends SceneTree

var failures := 0
var had_save := false
var original_save := ""


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed to load")
		quit(1)
		return
	_check(data.campaign_nodes.size() == 5, "five campaign nodes")
	_check(data.campaign_nodes[1]["requires"].is_empty(), "node 1 is a root")
	_check(data.campaign_nodes[2]["requires"] == [1], "node 2 requires node 1")
	_check(data.campaign_nodes[3]["requires"] == [2], "guild branch requires node 2")
	_check(data.campaign_nodes[4]["requires"] == [2], "noble branch requires node 2")
	_check(data.campaign_nodes[5]["requires"] == [3, 4], "final node requires both branches")
	_check(data.campaign_edges.size() == 5, "five tree edges")
	_check((data.campaign_nodes[4]["allowed_patrons"] as Array).has("freeports"), "noble node allows free ports")

	var save_path := "user://save.json"
	had_save = FileAccess.file_exists(save_path)
	if had_save:
		original_save = FileAccess.get_file_as_string(save_path)

	var gs := root.get_node_or_null("GameState")
	if gs == null:
		_check(false, "GameState autoload present")
		_finish(save_path)
		return
	await process_frame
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
	_check(gs.is_contract_unlocked(5), "final node opens when both branches are cleared")

	gs.origin_chosen = true
	gs.factions_unlocked = true
	var select_scene: Node = load("res://main/level_select.tscn").instantiate()
	root.add_child(select_scene)
	await process_frame
	_check(select_scene.contract_ids == [1, 2, 3, 4, 5], "level select uses campaign order")
	_check(select_scene._node_rect(1).size == Vector2(150.0, 68.0), "tree node rect is drawn")
	select_scene._start_contract(4)
	_check(select_scene.expedition_panel.visible, "noble node opens the expedition panel")
	_check(select_scene.expedition_panel.faction_ids.size() == 2, "noble node filters patrons")
	select_scene.expedition_panel.close()
	_check(select_scene.pending_contract_id == 0, "closing the expedition panel cancels")
	select_scene.queue_free()

	_finish(save_path)


func _finish(save_path: String) -> void:
	if had_save:
		var file := FileAccess.open(save_path, FileAccess.WRITE)
		file.store_string(original_save)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	if failures == 0:
		print("M8 CAMPAIGN TESTS PASS")
		quit(0)
	else:
		printerr("M8 CAMPAIGN TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)
