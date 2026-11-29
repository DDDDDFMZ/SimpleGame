extends SceneTree

var failures := 0
var had_save := false
var original_save := ""


func _initialize() -> void:
	var save_path := "user://save.json"
	had_save = FileAccess.file_exists(save_path)
	if had_save:
		original_save = FileAccess.get_file_as_string(save_path)
	var gs := root.get_node_or_null("GameState")
	if gs == null:
		printerr("GameState missing")
		_finish(save_path)
		return
	await process_frame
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
	select_scene._start_contract(1)
	var panel = select_scene.expedition_panel
	_check(panel.visible, "node 1 opens the expedition panel")
	_check(not panel.is_choice, "node 1 has no patron choice")
	_check(panel.faction_ids.is_empty(), "node 1 does not list factions")
	_check(panel.selected_patron == "", "node 1 starts with no patron")
	panel.close()
	select_scene._start_contract(4)
	_check(panel.visible, "noble node opens the expedition panel")
	_check(panel.is_choice, "noble node is a patron-choice node")
	_check(panel.faction_ids.size() == 2, "noble node lists crown and free ports")
	panel.close()
	select_scene._start_endless()
	_check(panel.visible and panel.is_endless, "endless opens the expedition panel")
	_check(panel.info.get("title", "") == "无尽悬赏", "endless panel uses endless info")
	panel.close()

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

	_finish(save_path)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _finish(save_path: String) -> void:
	if had_save:
		var file := FileAccess.open(save_path, FileAccess.WRITE)
		file.store_string(original_save)
		file.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(save_path))
	if failures == 0:
		print("M8 PREP TESTS PASS")
		quit(0)
	else:
		printerr("M8 PREP TESTS FAIL: %d" % failures)
		quit(1)
