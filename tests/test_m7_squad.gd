extends SceneTree

var failures := 0


func _initialize() -> void:
	_test_mixed_speed_and_slots()
	_test_cross_route_group()
	_test_hold_and_return()
	_test_member_death_updates_speed()
	_test_retaliation_and_ranged_assist()
	if failures == 0:
		print("M7/M8 SQUAD TESTS PASS")
		quit(0)
	else:
		printerr("M7/M8 SQUAD TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _sim(seed_value: int = 1) -> BattleSim:
	return BattleSim.new(seed_value, 20, 1, {}, false)


func _spawn(sim: BattleSim, team: int, route: Variant, def_id: String) -> SimUnit:
	sim._spawn_unit(team, route, def_id, false, false, 0, true)
	return sim.units[sim.units.size() - 1]


func _test_mixed_speed_and_slots() -> void:
	var sim := _sim(1)
	for def_id in ["rogue", "swordsman", "catapult"]:
		_spawn(sim, BattleSim.PLAYER, 0, def_id)
	for i in range(8):
		sim.tick()
	var ids: Array = []
	for u in sim.units:
		ids.append(u.id)
	sim.queue_move_squad(ids, Vector2(760.0, 280.0))
	sim.tick()
	_check(sim.squads.size() == 1, "one selection creates one grid group")
	var squad: Dictionary = sim.squads.values()[0] if not sim.squads.is_empty() else {}
	_check(int(squad.get("member_ids", []).size()) == 3, "all selected units join the group")
	_check(is_equal_approx(float(squad.get("speed_cap", 0.0)), 30.0), "group speed uses the slowest member")
	_check(float(squad.get("anchor_s", 0.0)) > 0.0, "group moves on the same tick")
	var slots := 0
	for u in sim.units:
		_check(u.squad_id == int(squad.get("id", -1)), "each member belongs to the group")
		_check(u.move_speed_cap <= u.speed, "member speed cap never exceeds base speed")
		if u.slot_index >= 0:
			slots += 1
	_check(slots == 3, "each member receives a formation slot")


func _test_cross_route_group() -> void:
	var sim := _sim(2)
	_spawn(sim, BattleSim.PLAYER, 0, "swordsman")
	_spawn(sim, BattleSim.PLAYER, 1, "archer")
	for i in range(5):
		sim.tick()
	var ids: Array = []
	for u in sim.units:
		ids.append(u.id)
	sim.queue_move_squad(ids, Vector2(760.0, 450.0))
	sim.tick()
	_check(sim.squads.size() == 1, "cross-route selection forms one group")
	if not sim.squads.is_empty():
		var squad: Dictionary = sim.squads.values()[0]
		_check(int(squad.get("member_ids", []).size()) == 2, "cross-route members share the group")
		_check(String(squad.get("route_id", "x")) == "", "group is not tied to a spawn route")


func _test_hold_and_return() -> void:
	var sim := _sim(3)
	var unit := _spawn(sim, BattleSim.PLAYER, 0, "swordsman")
	for i in range(5):
		sim.tick()
	sim.queue_move_squad([unit.id], Vector2(700, 450))
	for i in range(20):
		sim.tick()
	sim.queue_hold_squad([unit.id])
	sim.tick()
	_check(unit.squad_id < 0, "hold dissolves group membership")
	_check(unit.hold_position, "hold sets the hold flag")
	_check(sim.squads.is_empty(), "empty group is removed")
	sim.queue_return_squad([unit.id])
	sim.tick()
	_check(not unit.hold_position, "return clears hold")
	_check(not unit.manual_order, "return returns to automatic route behavior")
	_check(not unit.nav_path.is_empty() or unit.has_goal, "return installs a route path")


func _test_member_death_updates_speed() -> void:
	var sim := _sim(4)
	var fast := _spawn(sim, BattleSim.PLAYER, 0, "rogue")
	var slow := _spawn(sim, BattleSim.PLAYER, 0, "catapult")
	for i in range(5):
		sim.tick()
	sim.queue_move_squad([fast.id, slow.id], Vector2(700, 450))
	sim.tick()
	_check(is_equal_approx(float(sim.squads.values()[0].get("speed_cap", 0.0)), 30.0), "group starts at the slowest member")
	sim._apply_damage(slow, 99999.0, BattleSim.ENEMY)
	sim.tick()
	_check(sim.squads.size() == 1, "group survives a member death")
	if not sim.squads.is_empty():
		_check(is_equal_approx(float(sim.squads.values()[0].get("speed_cap", 0.0)), 90.0), "group speed rises after the slow member dies")


func _test_retaliation_and_ranged_assist() -> void:
	var sim := _sim(5)
	var tank := _spawn(sim, BattleSim.PLAYER, 0, "swordsman")
	var ranged := _spawn(sim, BattleSim.PLAYER, 0, "archer")
	var enemy := _spawn(sim, BattleSim.ENEMY, 0, "swordsman")
	tank.set_position(Vector2(300, 450))
	ranged.set_position(Vector2(260, 450))
	enemy.set_position(Vector2(320, 450))
	tank.target_id = -1
	ranged.target_id = -1
	sim._build_combat_clusters()
	enemy.hp = 9999.0
	sim._apply_damage(tank, 5.0, BattleSim.ENEMY, enemy.id)
	var tank_target := sim._find_target(tank)
	var ranged_target := sim._find_target(ranged)
	_check(tank_target != null and tank_target.id == enemy.id, "melee retaliates against its attacker")
	_check(ranged_target != null and ranged_target.id == enemy.id, "nearby ranged assists against the attacker")
