extends SceneTree

var failures := 0


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed to load")
		quit(1)
		return
	_check(data.faction_defs.size() == 2, "two factions loaded")
	_check(data.faction_order.has("crown") and data.faction_order.has("freeports"), "faction order loaded")
	await _test_patron_panel()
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


func _test_patron_panel() -> void:
	var panel = load("res://ui/patron_panel.tscn").instantiate()
	root.add_child(panel)
	await process_frame
	panel.open(1, "")
	_check(panel.visible, "patron panel opens")
	_check(panel.faction_ids.size() == 2, "patron panel lists two factions")
	panel.close()
	_check(not panel.visible, "patron panel cancels")
	panel.queue_free()


func _test_level_select_gate() -> void:
	var gs := root.get_node_or_null("GameState")
	if gs == null:
		_check(false, "GameState autoload present")
		return
	gs.origin_chosen = true
	gs.factions_unlocked = true
	gs.faction_trust["crown"] = 3
	gs.stars = {"1": 3, "2": 3}
	var select_scene: Node = load("res://main/level_select.tscn").instantiate()
	root.add_child(select_scene)
	await process_frame
	select_scene._start_contract(4)
	_check(select_scene.patron_panel.visible, "noble node prompts for a patron")
	_check(select_scene.patron_panel.faction_ids.size() == 2, "noble node lists only crown and free ports")
	_check(not select_scene.patron_panel.allow_neutral, "noble node does not allow neutral")
	select_scene.patron_panel.close()
	_check(select_scene.pending_contract_id == 0, "canceling patron clears pending contract")
	select_scene._start_contract(4)
	select_scene._on_patron_selected("crown")
	await process_frame
	await process_frame
	_check(gs.selected_patron == "crown", "patron selection is stored before battle")
	_check(int(gs.profile().get("patron_bonus", {}).get("support_slots", 0)) == 1, "profile carries rank-1 support slots")
	_check(current_scene != null and current_scene.name == "Battle", "patron selection starts the battle")
	if current_scene != null and current_scene.get("sim") != null:
		_check(current_scene.sim.patron_id == "crown", "battle receives the selected patron")
		_check(current_scene.sim.patron_gold_bonus == 10, "battle receives rank-1 crown gold bonus")
		var hud = current_scene.get("hud")
		if hud != null:
			hud.toggle_charter()
			_check(hud.charter_open, "T panel opens in battle")
			hud.close_charter()
	select_scene.queue_free()
