extends SceneTree

var failures := 0


func _initialize() -> void:
	_test_swordsman_engages_spearman()
	_test_swordsman_retaliates_against_archer()
	_test_archer_vision_exceeds_range()
	_test_explicit_hold_stays_still()
	_test_guard_returns_after_kill()
	if failures == 0:
		print("COMBAT VISION TESTS PASS")
		quit(0)
	else:
		printerr("COMBAT VISION TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _new_sim(seed_value: int = 10) -> BattleSim:
	var level := {"mode": "defense", "base_hp": 50, "waves": []}
	return BattleSim.new(seed_value, 50, 1, level, false)


func _spawn(sim: BattleSim, team: int, def_id: String, pos: Vector2) -> SimUnit:
	sim._spawn_unit(team, 0, def_id, false, false, 0, true)
	var u: SimUnit = sim.units[sim.units.size() - 1]
	u.set_position(pos)
	u.nav_path = PackedVector2Array()
	u.nav_index = 0
	u.has_goal = false
	u.manual_order = false
	u.hold_position = false
	u.explicit_hold = false
	u.guard_pos = pos
	u.has_guard_pos = true
	return u


func _test_swordsman_engages_spearman() -> void:
	var sim := _new_sim(11)
	var sword := _spawn(sim, BattleSim.PLAYER, "swordsman", Vector2(400.0, 450.0))
	var spear := _spawn(sim, BattleSim.ENEMY, "spearman", Vector2(427.0, 450.0))
	spear.has_goal = false
	spear.manual_order = true
	var spear_hp_start := spear.hp
	var sword_start := sword.pos
	for i in range(40):
		sim.tick()
		if not spear.alive:
			break
	_check(sword.pos.distance_to(sword_start) > 1.0 or spear.hp < spear_hp_start, "swordsman closes in against spearman")
	_check(spear.hp < spear_hp_start, "swordsman deals damage to spearman instead of standing idle")


func _test_swordsman_retaliates_against_archer() -> void:
	var sim := _new_sim(12)
	var sword := _spawn(sim, BattleSim.PLAYER, "swordsman", Vector2(400.0, 450.0))
	var archer := _spawn(sim, BattleSim.ENEMY, "archer", Vector2(560.0, 450.0))
	archer.has_goal = false
	archer.manual_order = true
	archer.explicit_hold = true
	var sword_start_x := sword.pos.x
	sim._build_combat_clusters()
	sim._apply_damage(sword, 5.0, BattleSim.ENEMY, archer.id)
	var tgt := sim._find_target(sword)
	_check(tgt != null and tgt.id == archer.id, "swordsman acquires distant archer via retaliation")
	for i in range(30):
		sim.tick()
	_check(sword.pos.x > sword_start_x + 20.0, "swordsman advances toward archer after being hit")


func _test_archer_vision_exceeds_range() -> void:
	var sim := _new_sim(13)
	var archer := _spawn(sim, BattleSim.PLAYER, "archer", Vector2(400.0, 450.0))
	var enemy := _spawn(sim, BattleSim.ENEMY, "swordsman", Vector2(595.0, 450.0))
	enemy.has_goal = false
	enemy.manual_order = true
	enemy.explicit_hold = true
	var vision: float = sim.combat_system.unit_vision_range(archer)
	_check(vision > archer.attack_range, "ranged unit vision exceeds attack range")
	var start_x := archer.pos.x
	var hp_before := enemy.hp
	for i in range(60):
		sim.tick()
	_check(archer.pos.x > start_x + 5.0, "archer walks into firing range when enemy is inside vision")
	_check(enemy.hp < hp_before, "archer attacks after closing into range")


func _test_explicit_hold_stays_still() -> void:
	var sim := _new_sim(14)
	var sword := _spawn(sim, BattleSim.PLAYER, "swordsman", Vector2(400.0, 450.0))
	var enemy := _spawn(sim, BattleSim.ENEMY, "swordsman", Vector2(460.0, 450.0))
	enemy.has_goal = false
	enemy.manual_order = true
	enemy.explicit_hold = true
	sim.queue_hold_squad([sword.id])
	sim.tick()
	var start_pos := sword.pos
	for i in range(40):
		sim.tick()
	_check(sword.explicit_hold, "hold command sets explicit_hold")
	_check(sword.pos.distance_to(start_pos) < 0.5, "explicitly held unit stays strictly stationary")


func _test_guard_returns_after_kill() -> void:
	var sim := _new_sim(15)
	var guard_pos := Vector2(400.0, 450.0)
	var sword := _spawn(sim, BattleSim.PLAYER, "swordsman", guard_pos)
	var enemy := _spawn(sim, BattleSim.ENEMY, "swordsman", Vector2(475.0, 450.0))
	enemy.has_goal = false
	enemy.manual_order = true
	enemy.explicit_hold = true
	enemy.hp = 10.0
	var max_away := 0.0
	for i in range(200):
		sim.tick()
		max_away = maxf(max_away, sword.pos.distance_to(guard_pos))
	_check(max_away > 20.0, "guard unit chased enemy inside leash")
	_check(not enemy.alive, "guard unit killed enemy")
	_check(sword.pos.distance_to(guard_pos) <= 14.0, "guard unit returned near guard_pos after kill")
