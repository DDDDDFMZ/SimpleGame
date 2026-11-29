extends SceneTree

var failures := 0


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed")
		quit(1)
		return
	var map := MapData.load_file("res://tests/fixtures/maps/terrain_arena.json", data.terrain_defs)
	_check(map.errors.is_empty(), "terrain fixture validates")
	if not map.errors.is_empty():
		for e in map.errors:
			printerr(e)
		quit(1)
		return
	_test_terrain_queries(map)
	_test_swamp_speed(data)
	_test_high_ground_damage(data)
	_test_concealment(data)
	_test_ambush_damage(data)
	if failures == 0:
		print("M8 TERRAIN TESTS PASS")
		quit(0)
	else:
		printerr("M8 TERRAIN TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _sim(data: GameData) -> BattleSim:
	var level := {
		"mode": "defense",
		"base_hp": 50,
		"base_damage": 1,
		"starting_gold": 100,
		"stipend": 0.0,
		"map": "res://tests/fixtures/maps/terrain_arena.json",
		"waves": [],
		"available_guilds": ["iron"],
	}
	return BattleSim.new(9, 50, 1, level, false, {}, data)


func _spawn(sim: BattleSim, team: int, def_id: String) -> SimUnit:
	sim._spawn_unit(team, 0 if team == 0 else "enemy_north", def_id, false, false, 0, true)
	return sim.units[sim.units.size() - 1]


func _test_terrain_queries(map: MapData) -> void:
	var nav = load("res://sim/map_nav.gd").new(map, map.terrain_defs)
	_check(map.terrain_char_at_world(Vector2(150, 200)) == "h", "high-ground tile loaded")
	_check(map.terrain_char_at_world(Vector2(620, 200)) == "s", "swamp tile loaded")
	_check(is_equal_approx(nav.speed_mult_at(Vector2(620, 200)), 0.65), "swamp speed multiplier")
	_check(is_equal_approx(nav.damage_mult_at(Vector2(150, 200)), 1.1), "high-ground damage multiplier")
	_check(nav.concealment_at(Vector2(300, 100)), "grass supports concealment")


func _test_swamp_speed(data: GameData) -> void:
	var sim := _sim(data)
	var u := _spawn(sim, BattleSim.PLAYER, "swordsman")
	u.set_position(Vector2(620, 200))
	u.terrain_char = "s"
	var start := u.pos
	sim._move_toward(u, Vector2(700, 200), 1.0)
	var swamp_delta := u.pos.distance_to(start)
	u.set_position(Vector2(300, 100))
	u.terrain_char = "g"
	start = u.pos
	sim._move_toward(u, Vector2(380, 100), 1.0)
	var grass_delta := u.pos.distance_to(start)
	_check(swamp_delta < grass_delta, "swamp slows movement")
	_check(swamp_delta <= 55.0 * 0.66 + 0.1, "swamp applies its speed multiplier")


func _test_high_ground_damage(data: GameData) -> void:
	var sim := _sim(data)
	var attacker := _spawn(sim, BattleSim.PLAYER, "swordsman")
	var target_low := _spawn(sim, BattleSim.ENEMY, "swordsman")
	attacker.set_position(Vector2(150, 200))
	attacker.terrain_char = "h"
	target_low.set_position(Vector2(300, 100))
	var hp_before := target_low.hp
	sim._perform_attack(attacker, target_low)
	var high_damage := hp_before - target_low.hp
	var sim2 := _sim(data)
	var attacker2 := _spawn(sim2, BattleSim.PLAYER, "swordsman")
	var target2 := _spawn(sim2, BattleSim.ENEMY, "swordsman")
	attacker2.set_position(Vector2(300, 100))
	attacker2.terrain_char = "g"
	target2.set_position(Vector2(400, 100))
	var hp2 := target2.hp
	sim2._perform_attack(attacker2, target2)
	var flat_damage := hp2 - target2.hp
	_check(high_damage > flat_damage, "high ground increases damage")
	_check(absf(high_damage / maxf(0.01, flat_damage) - 1.1) < 0.02, "high-ground bonus is about 10%")


func _test_concealment(data: GameData) -> void:
	var sim := _sim(data)
	var player := _spawn(sim, BattleSim.PLAYER, "swordsman")
	var enemy := _spawn(sim, BattleSim.ENEMY, "archer")
	player.set_position(Vector2(300, 100))
	enemy.set_position(Vector2(320, 100))
	player.stationary_time = 2.0
	player.reveal_until = -999.0
	sim._settle_unit_state(player, 0.0, player.pos)
	_check(player.concealed, "stationary grass unit conceals")
	enemy.concealed = true
	enemy.terrain_char = "g"
	_check(sim._find_target(player) == enemy, "concealed enemy is targetable inside detection range")
	enemy.set_position(Vector2(500, 300))
	_check(sim._find_target(player) == null, "concealed enemy is not targetable beyond detection range")
	# Symmetric: player concealed, enemy cannot see them.
	var sim2 := _sim(data)
	var p2 := _spawn(sim2, BattleSim.PLAYER, "swordsman")
	var e2 := _spawn(sim2, BattleSim.ENEMY, "archer")
	p2.set_position(Vector2(300, 100))
	e2.set_position(Vector2(480, 100))
	p2.concealed = true
	_check(sim2._find_target(e2) == null, "concealment is symmetric")


func _test_ambush_damage(data: GameData) -> void:
	var sim := _sim(data)
	var attacker := _spawn(sim, BattleSim.PLAYER, "swordsman")
	var target := _spawn(sim, BattleSim.ENEMY, "swordsman")
	attacker.set_position(Vector2(300, 100))
	target.set_position(Vector2(320, 100))
	attacker.terrain_char = "g"
	target.terrain_char = "g"
	var hp := target.hp
	sim._perform_attack(attacker, target)
	var normal := hp - target.hp
	var sim2 := _sim(data)
	var a2 := _spawn(sim2, BattleSim.PLAYER, "swordsman")
	var t2 := _spawn(sim2, BattleSim.ENEMY, "swordsman")
	a2.set_position(Vector2(300, 100))
	t2.set_position(Vector2(320, 100))
	a2.terrain_char = "g"
	a2.ambush_ready = true
	t2.terrain_char = "g"
	var hp2 := t2.hp
	sim2._perform_attack(a2, t2)
	var ambush := hp2 - t2.hp
	_check(ambush > normal, "ambush increases first-hit damage")
	_check(absf(ambush / maxf(0.01, normal) - 1.35) < 0.03, "ambush bonus is about 35%")
	_check(not a2.ambush_ready, "ambush is consumed after one attack")
