extends SceneTree

var failures := 0


func _initialize() -> void:
	_test_target_range()
	_test_transitive_threat()
	_test_move_priority()
	_test_reverse_and_rally()
	_test_group_arrival()
	if failures == 0:
		print("M7/M8 FOCUS TESTS PASS")
		quit(0)
	else:
		printerr("M7/M8 FOCUS TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _sim(seed_value: int = 1) -> BattleSim:
	return BattleSim.new(seed_value, 20, 1, {}, false)


func _spawn(sim: BattleSim, team: int, def_id: String) -> SimUnit:
	sim._spawn_unit(team, 0 if team == 0 else "enemy_north", def_id, false, false, 0, true)
	return sim.units[sim.units.size() - 1]


func _hold(u: SimUnit, pos: Vector2) -> void:
	u.set_position(pos)
	u.nav_path = PackedVector2Array()
	u.nav_index = 0
	u.has_goal = false
	u.manual_order = true
	u.hold_position = true
	u.move_priority = false
	u.squad_id = -1
	u.target_id = -1


func _test_target_range() -> void:
	var sim := _sim()
	var player := _spawn(sim, BattleSim.PLAYER, "archer")
	var enemy := _spawn(sim, BattleSim.ENEMY, "swordsman")
	_hold(player, Vector2(300, 450))
	_hold(enemy, Vector2(540, 450))
	_check(sim._find_target(player) == null, "no target before the acquisition window")
	enemy.set_position(Vector2(495, 450))
	_check(sim._find_target(player) == enemy, "target acquired inside 120% range")
	enemy.set_position(Vector2(530, 450))
	_check(sim._find_target(player) == null, "target dropped beyond 120% range")


func _test_transitive_threat() -> void:
	var sim := _sim(2)
	var front := _spawn(sim, BattleSim.PLAYER, "swordsman")
	var back := _spawn(sim, BattleSim.PLAYER, "archer")
	var enemy := _spawn(sim, BattleSim.ENEMY, "rogue")
	_hold(front, Vector2(300, 450))
	_hold(back, Vector2(330, 450))
	_hold(enemy, Vector2(500, 450))
	front.last_attacker_id = enemy.id
	front.last_hit_time = sim.elapsed
	sim.tick()
	_check(sim.unit_clusters.get(front.cluster_id, []).has(back), "nearby allies share a combat cluster")
	var target := sim._find_target(back)
	_check(target == enemy, "fresh attacker is shared with the cluster")


func _test_move_priority() -> void:
	var sim := _sim(3)
	var player := _spawn(sim, BattleSim.PLAYER, "swordsman")
	var enemy := _spawn(sim, BattleSim.ENEMY, "archer")
	_hold(player, Vector2(300, 450))
	_hold(enemy, Vector2(320, 450))
	var start := player.pos
	sim.queue_move_squad([player.id], Vector2(700, 450))
	for i in range(30):
		sim.tick()
	_check(player.pos.distance_to(start) > 30.0, "move priority keeps a unit moving while in combat range")
	_check(player.move_priority, "move priority remains active before arrival")


func _test_reverse_and_rally() -> void:
	var sim := _sim(4)
	sim.queue_set_rally(0, Vector2(600, 430))
	sim.queue_spawn(BattleSim.PLAYER, 0, "swordsman")
	for i in range(250):
		sim.tick()
	var u: SimUnit = sim.units[0]
	_check(u.pos.distance_to(Vector2(600, 430)) < 30.0, "unit reaches its custom rally")
	sim.queue_set_rally(0, Vector2(420, 500))
	for i in range(220):
		sim.tick()
	_check(u.pos.distance_to(Vector2(420, 500)) < 30.0, "rally change retargets a unit")
	var before := u.pos
	sim.queue_move_squad([u.id], Vector2(250, 500))
	for i in range(60):
		sim.tick()
	_check(u.pos.x < before.x - 10.0, "manual order reverses direction")


func _test_group_arrival() -> void:
	var sim := _sim(5)
	for def_id in ["swordsman", "archer", "catapult"]:
		_spawn(sim, BattleSim.PLAYER, def_id)
	for i in range(10):
		sim.tick()
	var ids: Array = []
	for u in sim.units:
		ids.append(u.id)
	sim.queue_move_squad(ids, Vector2(700, 500))
	for i in range(500):
		sim.tick()
	var squad: Dictionary = sim.squads.values()[0] if not sim.squads.is_empty() else {}
	_check(not squad.is_empty(), "group survives to arrival")
	if not squad.is_empty():
		_check(bool(squad.get("arrived", false)), "group reaches its terminal formation")
		_check(int(squad.get("rows", 0)) >= 2, "terminal formation has front and back rows")
		var slots: Dictionary = squad.get("slot_by_id", {})
		_check(slots.size() == 3, "terminal formation assigns all slots")
		var holder := 0
		for u in sim.units:
			if u.hold_position:
				holder += 1
		_check(holder == 3, "arrived group holds position")
