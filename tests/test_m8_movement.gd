extends SceneTree

var failures := 0


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed")
		quit(1)
		return
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	if level.is_empty():
		printerr("level missing")
		quit(1)
		return
	level["waves"] = []
	_test_group_move(data, level)
	_test_front_back(data, level)
	_test_narrow_bridge(data)
	_test_no_backward_start_and_no_180_flip(data, level)
	if failures == 0:
		print("M8 MOVEMENT TESTS PASS")
		quit(0)
	else:
		printerr("M8 MOVEMENT TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _make_sim(data: GameData, level: Dictionary, profile: Dictionary = {}) -> BattleSim:
	var p := {
		"origin_id": "iron_veteran",
		"unlocked_guilds": ["iron"],
		"station_order": ["swordsman", "spearman", "knight", "rogue", "archer", "mage", "cleric", "catapult"],
	}
	for key in profile:
		p[key] = profile[key]
	return BattleSim.new(77, 20, 1, level, false, p, data)


func _spawn(sim: BattleSim, def_id: String) -> void:
	sim._spawn_unit(BattleSim.PLAYER, 0, def_id, false, false, 0, true)


func _test_group_move(data: GameData, level: Dictionary) -> void:
	var sim := _make_sim(data, level)
	for def_id in ["swordsman", "spearman", "archer", "mage", "cleric"]:
		_spawn(sim, def_id)
	for i in range(8):
		sim.tick()
	_check(sim.units.size() >= 5, "test units spawned (including the free veteran)")
	var ids: Array = []
	for u in sim.units:
		ids.append(u.id)
	var start_pos: Vector2 = sim.units[0].pos
	sim.queue_move_squad(ids, Vector2(760, 280))
	sim.tick()
	_check(not sim.squads.is_empty(), "group order creates one squad")
	var squad: Dictionary = sim.squads.values()[0] if not sim.squads.is_empty() else {}
	_check(int(squad.get("member_ids", []).size()) == sim.units.size(), "all selected units join one squad")
	_check(float(squad.get("speed_cap", 0.0)) == 45.0, "group speed uses the slowest member")
	_check(float(squad.get("anchor_s", 0.0)) > 0.0, "the group starts moving on the next tick")
	var max_steps := 700
	for i in range(max_steps):
		sim.tick()
		if sim.is_finished():
			break
	var group: Dictionary = sim.squads.get(int(squad.get("id", -1)), {})
	_check(not group.is_empty(), "group survives the move")
	if not group.is_empty():
		_check(bool(group.get("arrived", false)), "group reaches its destination")
	var all_walkable := true
	for u in sim.units:
		if not sim.map_data.is_walkable_world(u.pos):
			all_walkable = false
	_check(all_walkable, "all units stay on walkable terrain")
	_check(sim.units[0].pos.distance_to(start_pos) > 20.0, "units actually move")


func _test_narrow_bridge(data: GameData) -> void:
	var bridge_level := {
		"mode": "defense",
		"base_hp": 50,
		"base_damage": 1,
		"starting_gold": 100,
		"stipend": 0.0,
		"map": "res://tests/fixtures/maps/bridge_corridor.json",
		"waves": [],
		"available_guilds": ["iron"],
	}
	var sim := _make_sim(data, bridge_level)
	for i in range(8):
		_spawn(sim, "swordsman")
	for i in range(8):
		sim.tick()
	var ids: Array = []
	for u in sim.units:
		ids.append(u.id)
	sim.queue_move_squad(ids, Vector2(720, 200))
	var min_cols := 99
	var peak_crossed := 0
	for i in range(800):
		sim.tick()
		if not sim.squads.is_empty():
			min_cols = mini(min_cols, int(sim.squads.values()[0].get("cols", 99)))
		var crossed := 0
		for u in sim.units:
			if u.pos.x > 430.0:
				crossed += 1
		peak_crossed = maxi(peak_crossed, crossed)
		if sim.squads.is_empty():
			break
	_check(min_cols == 1, "one-cell bridge contracts the formation to one column")
	_check(peak_crossed == sim.units.size(), "all units cross the one-cell bridge")
	var blocked := 0
	for u in sim.units:
		if not sim.map_data.is_walkable_world(u.pos):
			blocked += 1
	_check(blocked == 0, "bridge crossing never enters blocked terrain")


func _test_front_back(data: GameData, level: Dictionary) -> void:
	var sim := _make_sim(data, level)
	_spawn(sim, "knight")
	_spawn(sim, "archer")
	_spawn(sim, "catapult")
	for i in range(5):
		sim.tick()
	var ids: Array = []
	for u in sim.units:
		ids.append(u.id)
	sim.queue_move_squad(ids, Vector2(600, 450))
	sim.tick()
	var squad: Dictionary = sim.squads.values()[0] if not sim.squads.is_empty() else {}
	var slots: Dictionary = squad.get("slot_by_id", {})
	var archer_id := ""
	var catapult_id := ""
	for u in sim.units:
		if u.def_id == "archer":
			archer_id = str(u.id)
		elif u.def_id == "catapult":
			catapult_id = str(u.id)
	var archer_slot: Dictionary = slots.get(archer_id, {})
	var catapult_slot: Dictionary = slots.get(catapult_id, {})
	_check(int(archer_slot.get("row", -1)) > 0, "archer is behind the first row")
	_check(int(catapult_slot.get("row", -1)) >= int(archer_slot.get("row", 0)), "catapult is at least as far back as the archer")


func _test_no_backward_start_and_no_180_flip(data: GameData, level: Dictionary) -> void:
	var sim := _make_sim(data, level)
	for def_id in ["swordsman", "swordsman", "archer", "mage"]:
		_spawn(sim, def_id)
	for i in range(6):
		sim.tick()
	var ids: Array = []
	var avg_x_start := 0.0
	for u in sim.units:
		ids.append(u.id)
		avg_x_start += u.pos.x
	avg_x_start /= float(sim.units.size())
	sim.queue_move_squad(ids, Vector2(760, 450))
	sim.tick()
	var prev_avg_x := 0.0
	for u in sim.units:
		prev_avg_x += u.pos.x
	prev_avg_x /= float(sim.units.size())
	var backward := false
	for i in range(10):
		sim.tick()
		var avg_x := 0.0
		for u in sim.units:
			avg_x += u.pos.x
		avg_x /= float(sim.units.size())
		if avg_x + 0.5 < avg_x_start:
			backward = true
		prev_avg_x = avg_x
	_check(not backward, "squad average x does not pull backward on move start")

	var sq = sim.squad_controller.states.values()[0] if not sim.squad_controller.states.is_empty() else null
	if sq != null:
		var fwd: Vector2 = sq.forward
		var slots: Array = sim.squad_controller._terminal_slots(sq, sim.units)
		var front_sum := Vector2.ZERO
		var front_n := 0
		var back_sum := Vector2.ZERO
		var back_n := 0
		for s in slots:
			if int(s.get("row", 0)) == 0:
				front_sum += Vector2(s.get("world", Vector2.ZERO))
				front_n += 1
			else:
				back_sum += Vector2(s.get("world", Vector2.ZERO))
				back_n += 1
		if front_n > 0 and back_n > 0:
			var facing := (front_sum / float(front_n)) - (back_sum / float(back_n))
			_check(facing.dot(fwd) > -0.1, "terminal formation never flips 180 degrees against forward")
