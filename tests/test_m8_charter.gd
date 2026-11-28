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
	_test_rank_one(data, level)
	_test_rank_two(data, level)
	_test_freeports(data, level)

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
		"patron_bonus": {},
	}


func _charter_count(sim: BattleSim) -> int:
	var count := 0
	for u in sim.units:
		if u.team == BattleSim.PLAYER and String(u.def.get("charter_faction", "")) == "crown":
			count += 1
	return count


func _test_rank_one(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(11, 20, 1, level, true, _profile(1), data)
	_check(sim.charter_slots() == 1, "rank 1 grants one charter slot")
	var charter: Dictionary = sim.get_snapshot().get("charter", {})
	_check(int(charter.get("slots", 0)) == 1, "charter snapshot exposes slots")
	_check(int((charter.get("units", []) as Array).size()) == 2, "charter snapshot lists two crown units")
	var gold_before := sim.gold
	sim.queue_charter_spawn("royal_knight", 0)
	sim.tick()
	_check(sim.charter_used == 1, "rank 1 charter spawn consumes the slot")
	_check(_charter_count(sim) == 1, "rank 1 spawns one charter unit")
	_check(int(sim.gold) == int(gold_before) - 90, "charter unit pays its cost")
	sim.queue_charter_spawn("court_mage", 0)
	sim.tick()
	_check(_charter_count(sim) == 1, "full charter slots block a second unit")
	_check(sim.charter_used == 1, "blocked spawn does not consume another slot")


func _test_rank_two(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(12, 20, 1, level, true, _profile(2), data)
	_check(sim.charter_slots() == 2, "rank 2 grants two charter slots")
	sim.queue_charter_spawn("royal_knight", 0)
	sim.tick()
	sim.queue_charter_spawn("court_mage", 0)
	sim.tick()
	_check(sim.charter_used == 2, "rank 2 can bring both crown units")
	_check(_charter_count(sim) == 2, "both crown units spawned")
	sim.queue_charter_spawn("royal_knight", 0)
	sim.tick()
	_check(_charter_count(sim) == 2, "each charter unit is limited to one")


func _test_freeports(data: GameData, level: Dictionary) -> void:
	var sim := BattleSim.new(13, 20, 1, level, true, _profile(3, "freeports"), data)
	_check(sim.charter_slots() == 0, "free ports has no crown charter slots")
	var charter: Dictionary = sim.get_snapshot().get("charter", {})
	var units: Array = charter.get("units", [])
	var any_unlocked := false
	for unit in units:
		if bool(unit.get("unlocked", false)):
			any_unlocked = true
	_check(not any_unlocked, "free ports cannot unlock crown charter units")
	sim.queue_charter_spawn("royal_knight", 0)
	sim.tick()
	_check(_charter_count(sim) == 0, "free ports cannot spawn crown units")
