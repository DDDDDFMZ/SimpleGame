extends SceneTree

var failures := 0


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed to load")
		quit(1)
		return
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {})
	if level.is_empty():
		printerr("level_01 missing")
		quit(1)
		return

	_test_verdant_origin(data, level)
	_test_iron_origin(data, level)
	_test_patron_bonus(data, level)
	_test_legacy_profile(data, level)
	await _test_origin_panel(data)

	if failures == 0:
		print("M8 ORIGIN TESTS PASS")
		quit(0)
	else:
		printerr("M8 ORIGIN TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _test_verdant_origin(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(1, 20, 1, level, true, {"origin_id": "verdant_ranger", "unlocked_guilds": ["iron"]}, data)
	_check(sim.origin_id == "verdant_ranger", "verdant origin id")
	_check(sim.origin_guild == "verdant", "verdant origin guild")
	_check(int(sim.guild_tier["verdant"]) == 0, "origin guild starts at tier 0")
	_check(int(sim.guild_tier["iron"]) == -1, "non-origin guild still locked")
	_check(sim.level_available_guilds.has("verdant"), "C1 level allows origin guild")
	_check(sim._guild_is_unlocked("verdant"), "origin guild is available")
	_check(sim._unit_unlocked("archer"), "origin T0 unit is unlocked")
	_check(not sim._unit_unlocked("swordsman"), "other guild T0 is not free")
	var veteran_count := 0
	for u in sim.units:
		if u.def_id == "company_veteran":
			veteran_count += 1
	_check(veteran_count == 1, "one company veteran spawned")
	_check(sim.get_pop_used() == 1, "company veteran takes one pop")
	var catalog: Array = sim._catalog()
	_check(catalog.size() == 8, "catalog still has eight recruit cards")
	var has_veteran_card := false
	for card in catalog:
		if String(card.get("id", "")) == "company_veteran":
			has_veteran_card = true
	_check(not has_veteran_card, "company veteran is not a recruit card")


func _test_iron_origin(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(2, 20, 1, level, true, {"origin_id": "iron_veteran", "unlocked_guilds": ["iron"]}, data)
	_check(sim.origin_guild == "iron", "iron origin guild")
	_check(int(sim.guild_tier["iron"]) == 0, "iron origin starts at tier 0")
	_check(sim._unit_unlocked("swordsman"), "iron origin unlocks swordsman")
	var veteran_count := 0
	for u in sim.units:
		if u.def_id == "company_veteran":
			veteran_count += 1
	_check(veteran_count == 1, "iron origin also gets one veteran")


func _test_patron_bonus(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(4, 20, 1, level, true, {
		"origin_id": "iron_veteran",
		"unlocked_guilds": ["iron"],
		"patron_id": "crown",
		"patron_name": "王冠派",
		"patron_bonus": {"gold": 10, "pop": 1},
	}, data)
	_check(sim.patron_id == "crown", "patron id reaches simulation")
	_check(int(sim.gold) == int(level.get("starting_gold", 200)) + 10, "patron gold bonus applies")
	_check(sim.pop_max == 10, "patron pop bonus applies (base 8 + origin T0 1 + patron 1)")
	sim.queue_guild_action("iron")
	sim.tick()
	_check(sim.pop_max == 13, "patron pop bonus survives guild upgrade recompute")
	sim.fame = 5
	sim.gold = 200.0
	sim.queue_promote()
	sim.tick()
	_check(sim.pop_max == 15, "patron pop bonus survives promotion recompute")


func _test_legacy_profile(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(3, 20, 1, level, true, {"unlocked_guilds": ["iron"]}, data)
	_check(sim.origin_id == "", "missing profile origin stays legacy")
	_check(int(sim.guild_tier["iron"]) == -1, "legacy profile does not get free T0")
	var veteran_count := 0
	for u in sim.units:
		if u.def_id == "company_veteran":
			veteran_count += 1
	_check(veteran_count == 0, "legacy profile does not spawn veteran")
	_check(sim._catalog().size() == 8, "legacy catalog still eight cards")


func _test_origin_panel(data: GameData) -> void:
	var panel = load("res://ui/origin_panel.tscn").instantiate()
	root.add_child(panel)
	await process_frame
	panel.visible = true
	panel.open("", false)
	_check(panel.visible, "origin panel opens")
	_check(panel.origin_ids.size() == data.origin_defs.size(), "origin panel lists all origins")
	panel.queue_free()
