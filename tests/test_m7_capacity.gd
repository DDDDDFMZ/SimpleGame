extends SceneTree

var failures := 0


func _initialize() -> void:
	_test_unlimited_path_and_rows()
	_test_station_order()
	if failures == 0:
		print("M7/M8 FORMATION CAPACITY TESTS PASS")
		quit(0)
	else:
		printerr("M7/M8 FORMATION CAPACITY TESTS FAIL: %d" % failures)
		quit(1)


func _test_unlimited_path_and_rows() -> void:
	var sim := BattleSim.new(1, 20, 1, {}, false)
	for i in range(12):
		sim._spawn_unit(BattleSim.PLAYER, 0, "swordsman")
	for i in range(30):
		sim.tick()
	var ids: Array = []
	for u in sim.units:
		ids.append(u.id)
	sim.queue_move_squad(ids, Vector2(800, 450))
	sim.tick()
	_check(sim.units.size() == 12, "a group can contain more units than one row")
	_check(not sim.squads.is_empty(), "group move creates a grid squad")
	var squad: Dictionary = sim.squads.values()[0] if not sim.squads.is_empty() else {}
	var slots: Array = squad.get("slots", [])
	_check(slots.size() == 12, "each unit receives one formation slot")
	_check(int(squad.get("rows", 0)) >= 2, "overflow units form additional rows")
	_check(int(squad.get("cols", 0)) >= 1, "formation exposes a positive column count")
	var used_slots := {}
	var queued := 0
	for u in sim.units:
		if u.state == "queue":
			queued += 1
		if u.slot_index >= 0:
			used_slots[u.slot_index] = true
	_check(queued == 0, "grid groups do not use the old node queue")
	_check(used_slots.size() == 12, "formation slots are unique inside the group")


func _test_station_order() -> void:
	var sim := BattleSim.new(2, 20, 1, {}, false)
	sim.set_station_order(["archer", "cleric", "swordsman", "spearman", "rogue", "knight", "mage", "catapult"])
	_check(sim.station_rank_by_id["cleric"] == 1, "station order updates ranks")
	sim.set_station_order(["cleric", "archer", "swordsman", "spearman", "rogue", "knight", "mage", "catapult"])
	_check(sim.station_rank_by_id["cleric"] == 0, "custom station order updates ranks")
	_check(sim.station_rank_by_id["archer"] == 1, "custom station order preserves order")


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)
