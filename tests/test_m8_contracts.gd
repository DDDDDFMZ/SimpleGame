extends SceneTree

var failures := 0


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed to load")
		quit(1)
		return
	_check(data.faction_defs["freeports"].get("contracts", []).size() == 3, "free ports has three contracts")
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	level["starting_gold"] = 200
	_test_gold_contract(data, level)
	_test_supply_contract(data, level)
	_test_dock_contract(data, level)
	await _test_contract_panel(data)
	await _test_level_select_flow()

	if failures == 0:
		print("M8 CONTRACT TESTS PASS")
		quit(0)
	else:
		printerr("M8 CONTRACT TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _profile(term: String, bonus: Dictionary) -> Dictionary:
	return {
		"origin_id": "iron_veteran",
		"unlocked_guilds": ["iron"],
		"patron_id": "freeports",
		"patron_name": "自由港同盟",
		"patron_rank": 1,
		"patron_bonus": {},
		"contract_term": term,
		"contract_text": String(bonus.get("text", "")),
		"contract_bonus": bonus,
	}


func _test_gold_contract(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(21, 20, 1, level, true, _profile("gold", {"gold": 20, "pop": 0, "cost_mult": 1.0}), data)
	_check(int(sim.gold) == 220, "free ports gold contract adds starting gold")


func _test_supply_contract(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(22, 20, 1, level, true, _profile("supply", {"gold": 0, "pop": 0, "cost_mult": 0.92}), data)
	var base: Dictionary = sim.unit_defs["swordsman"]
	var effective := sim._effective_def("swordsman")
	_check(int(effective["cost"]) < int(base["cost"]), "free ports supply contract discounts recruits")


func _test_dock_contract(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(23, 20, 1, level, true, _profile("dock", {"gold": 0, "pop": 1, "cost_mult": 1.0}), data)
	_check(sim.pop_max == 10, "free ports dock contract adds one pop cap")


func _test_contract_panel(data: GameData) -> void:
	var panel = load("res://ui/contract_panel.tscn").instantiate()
	root.add_child(panel)
	await process_frame
	panel.open("")
	_check(panel.visible, "contract panel opens")
	_check(panel.contracts.size() == 3, "contract panel lists three terms")
	panel.close()
	panel.queue_free()


func _test_level_select_flow() -> void:
	var gs := root.get_node_or_null("GameState")
	if gs == null:
		_check(false, "GameState autoload present")
		return
	gs.origin_chosen = true
	gs.factions_unlocked = true
	gs.stars = {"1": 3, "2": 3}
	gs.faction_trust["freeports"] = 3
	gs.set_patron("freeports")
	_check(gs.set_contract_term("supply"), "free ports contract term is accepted")
	_check(is_equal_approx(float(gs.profile().get("contract_bonus", {}).get("cost_mult", 0.0)), 0.92), "profile carries contract bonus")
	gs.set_support_selection(["free_captain"])
	gs.set_patron("crown")
	_check(gs.selected_contract_term == "", "changing patron clears contract term")
	_check(gs.selected_support_units.is_empty(), "changing patron clears support selection")
	gs.set_patron("freeports")
	var select_scene: Node = load("res://main/level_select.tscn").instantiate()
	root.add_child(select_scene)
	await process_frame
	select_scene._start_contract(4)
	_check(select_scene.expedition_panel.visible, "noble node opens the expedition panel")
	select_scene.expedition_panel.selected_patron = "freeports"
	select_scene.expedition_panel._refresh_options()
	_check(select_scene.expedition_panel.contracts.size() == 3, "expedition panel lists three free ports terms")
	_check(select_scene.expedition_panel.support_units.size() == 2, "expedition panel lists free ports support")
	select_scene.expedition_panel.close()
	_check(select_scene.pending_contract_id == 0, "canceling expedition clears pending contract")
	select_scene.queue_free()
