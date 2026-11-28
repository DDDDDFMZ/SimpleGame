extends SceneTree

var failures := 0


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed to load")
		quit(1)
		return
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	if level.is_empty():
		printerr("level_01 missing")
		quit(1)
		return
	level["starting_gold"] = 300
	_test_crown_rank_one(data, level)
	_test_crown_rank_two(data, level)
	_test_freeports_rank_one(data, level)
	_test_freeports_rank_two(data, level)
	_test_preselected(data, level)

	if failures == 0:
		print("M8 CHARTER TESTS PASS")
		quit(0)
	else:
		printerr("M8 CHARTER TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _profile(rank: int, patron_id: String = "crown") -> Dictionary:
	return {
		"origin_id": "iron_veteran",
		"unlocked_guilds": ["iron"],
		"patron_id": patron_id,
		"patron_name": "王冠派" if patron_id == "crown" else "自由港同盟",
		"patron_rank": rank,
		"patron_bonus": {"support_slots": 2 if rank >= 2 else 1},
	}


func _support_count(sim: BattleSim, faction_id: String) -> int:
	var count := 0
	for u in sim.units:
		if u.team == BattleSim.PLAYER and String(u.def.get("charter_faction", "")) == faction_id:
			count += 1
	return count


func _test_crown_rank_one(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(11, 20, 1, level, true, _profile(1), data)
	_check(sim.charter_slots() == 1, "crown rank 1 grants one support slot")
	var support: Dictionary = sim.get_snapshot().get("charter", {})
	_check(int(support.get("slots", 0)) == 1, "support snapshot exposes slots")
	_check(int((support.get("units", []) as Array).size()) == 2, "snapshot lists two crown support units")
	var gold_before := sim.gold
	sim.queue_charter_spawn("royal_knight", 0)
	sim.tick()
	_check(sim.charter_used == 1, "rank 1 support spawn consumes the slot")
	_check(_support_count(sim, "crown") == 1, "rank 1 spawns one crown support unit")
	_check(int(sim.gold) == int(gold_before) - 90, "support unit pays its cost")
	sim.queue_charter_spawn("court_mage", 0)
	sim.tick()
	_check(_support_count(sim, "crown") == 1, "full support slots block a second unit")
	_check(sim.charter_used == 1, "blocked spawn does not consume another slot")


func _test_crown_rank_two(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(12, 20, 1, level, true, _profile(2), data)
	_check(sim.charter_slots() == 2, "crown rank 2 grants two support slots")
	sim.queue_charter_spawn("royal_knight", 0)
	sim.tick()
	sim.queue_charter_spawn("court_mage", 0)
	sim.tick()
	_check(sim.charter_used == 2, "crown rank 2 can bring both support units")
	_check(_support_count(sim, "crown") == 2, "both crown support units spawned")
	sim.queue_charter_spawn("royal_knight", 0)
	sim.tick()
	_check(_support_count(sim, "crown") == 2, "each support unit is limited to one")


func _test_freeports_rank_one(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(13, 20, 1, level, true, _profile(1, "freeports"), data)
	_check(sim.charter_slots() == 1, "free ports rank 1 grants one support slot")
	var support: Dictionary = sim.get_snapshot().get("charter", {})
	var units: Array = support.get("units", [])
	_check(units.size() == 2, "free ports lists its two support units")
	var factions_ok := true
	for unit in units:
		if String(unit.get("id", "")) in ["royal_knight", "court_mage"]:
			factions_ok = false
		if not bool(unit.get("unlocked", false)):
			factions_ok = false
	_check(factions_ok, "free ports does not list crown support units")
	var gold_before := sim.gold
	sim.queue_charter_spawn("free_captain", 0)
	sim.tick()
	_check(_support_count(sim, "freeports") == 1, "free ports can summon its captain")
	_check(int(sim.gold) == int(gold_before) - 85, "free captain pays its cost")
	sim.queue_charter_spawn("dock_bravo", 0)
	sim.tick()
	_check(_support_count(sim, "freeports") == 1, "one free ports slot blocks the second unit")
	sim.queue_charter_spawn("royal_knight", 0)
	sim.tick()
	_check(_support_count(sim, "crown") == 0, "free ports cannot summon crown support")


func _test_freeports_rank_two(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(14, 20, 1, level, true, _profile(2, "freeports"), data)
	_check(sim.charter_slots() == 2, "free ports rank 2 grants two support slots")
	sim.queue_charter_spawn("free_captain", 0)
	sim.tick()
	sim.queue_charter_spawn("dock_bravo", 0)
	sim.tick()
	_check(sim.charter_used == 2, "free ports rank 2 can bring both support units")
	_check(_support_count(sim, "freeports") == 2, "both free ports support units spawned")


func _test_preselected(data: GameData, level: Dictionary) -> void:
	var crown_profile := _profile(1)
	crown_profile["preselected_support"] = ["royal_knight"]
	var crown_sim := BattleSim.new(15, 20, 1, level, true, crown_profile, data)
	_check(crown_sim.charter_used == 1, "preselected crown support consumes a slot")
	_check(_support_count(crown_sim, "crown") == 1, "preselected crown support spawns at battle start")
	_check(int(crown_sim.gold) == int(level.get("starting_gold", 300)) - 90, "preselected support pays its cost")
	crown_sim.queue_charter_spawn("court_mage", 0)
	crown_sim.tick()
	_check(_support_count(crown_sim, "crown") == 1, "preselected support leaves no free slot at R1")

	var fp_profile := _profile(1, "freeports")
	fp_profile["preselected_support"] = ["free_captain"]
	var fp_sim := BattleSim.new(16, 20, 1, level, true, fp_profile, data)
	_check(fp_sim.charter_used == 1, "preselected free ports support consumes a slot")
	_check(_support_count(fp_sim, "freeports") == 1, "preselected free ports support spawns at battle start")

	var wrong_profile := _profile(1, "crown")
	wrong_profile["preselected_support"] = ["free_captain"]
	var wrong_sim := BattleSim.new(17, 20, 1, level, true, wrong_profile, data)
	_check(wrong_sim.charter_used == 0, "preselected cross-faction support is ignored")
	_check(_support_count(wrong_sim, "freeports") == 0, "cross-faction preselected unit does not spawn")
