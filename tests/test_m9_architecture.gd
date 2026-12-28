extends SceneTree

var failures := 0

const UnitModifierScript := preload("res://sim/models/unit_modifier.gd")
const SpatialGridScript := preload("res://sim/spatial_grid.gd")
const MapNavScript := preload("res://sim/map_nav.gd")


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed to load")
		quit(1)
		return
	_test_modifiers_and_events(data)
	_test_spatial_grid(data)
	_test_v4_layered_map_and_flow(data)
	_test_multi_base(data)
	_test_snapshot_caching(data)
	if failures == 0:
		print("M9 ARCHITECTURE TESTS PASS")
		quit(0)
	else:
		printerr("M9 ARCHITECTURE TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _test_modifiers_and_events(data: GameData) -> void:
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	level["waves"] = []
	var sim := BattleSim.new(1, 20, 1, level, false, {}, data)
	sim._spawn_unit(BattleSim.PLAYER, 0, "swordsman")
	sim._spawn_unit(BattleSim.ENEMY, 0, "swordsman")
	var p: SimUnit = sim.units[0]
	var e: SimUnit = sim.units[1]
	p.set_position(Vector2(400, 450))
	e.set_position(Vector2(416, 450))
	var base_hp := e.hp
	sim.events.clear()
	sim._perform_attack(p, e)
	var base_dmg := base_hp - e.hp
	var saw_damage := false
	for ev in sim.events:
		if ev.type == "unit_damaged":
			saw_damage = true
	_check(saw_damage, "combat emits unit_damaged BattleEvent")

	# Add a conditional +50% damage modifier against heavy armor expiring in 1.0s
	p.add_modifier(UnitModifierScript.new("hero_aura", "damage_dealt", "mul", 1.5, sim.elapsed + 1.0, {"target_armor": "heavy"}))
	var hp_before := e.hp
	sim._perform_attack(p, e)
	var boosted_dmg := hp_before - e.hp
	_check(absf(boosted_dmg / maxf(0.01, base_dmg) - 1.5) < 0.02, "UnitModifier applies conditional multiplier")

	# Advance past expiry
	sim.elapsed += 2.0
	p.prune_modifiers(sim.elapsed)
	_check(p.modifiers.is_empty(), "expired UnitModifier is pruned")

	# Kill event check
	sim.events.clear()
	sim.combat_system.apply_damage(e, 9999.0, BattleSim.PLAYER, p.id)
	var saw_kill := false
	for ev in sim.events:
		if ev.type == "unit_killed":
			saw_kill = true
	_check(saw_kill, "lethal damage emits unit_killed BattleEvent")


func _test_spatial_grid(data: GameData) -> void:
	var grid := SpatialGridScript.new(64.0)
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	level["waves"] = []
	var sim := BattleSim.new(1, 20, 1, level, false, {}, data)
	sim._spawn_unit(BattleSim.PLAYER, 0, "swordsman")
	sim._spawn_unit(BattleSim.PLAYER, 0, "archer")
	sim._spawn_unit(BattleSim.ENEMY, 0, "swordsman")
	sim.units[0].set_position(Vector2(200, 200))
	sim.units[1].set_position(Vector2(240, 200))
	sim.units[2].set_position(Vector2(600, 600))
	grid.rebuild(sim.units)
	var near_allies: Array = grid.query_radius(Vector2(200, 200), 60.0, BattleSim.PLAYER)
	_check(near_allies.size() == 2, "SpatialGrid finds nearby same-team units")
	var near_enemies: Array = grid.query_radius(Vector2(200, 200), 60.0, BattleSim.ENEMY)
	_check(near_enemies.is_empty(), "SpatialGrid respects team filter")


func _test_v4_layered_map_and_flow(data: GameData) -> void:
	var ground: Array = []
	var elev: Array = []
	var cover: Array = []
	for y in range(20):
		ground.append(",".repeat(40))
		elev.append("1".repeat(10) + "r" + "0".repeat(29) if y == 10 else ("1".repeat(10) + "0".repeat(30)))
		cover.append("g".repeat(40) if y == 10 else ".".repeat(40))
	var v4 := {
		"version": 4,
		"id": "v4_test",
		"name_cn": "分层测试图",
		"world": {"width": 800.0, "height": 400.0, "cell": 20.0},
		"grid": {"ground": ground, "elevation": elev, "cover": cover},
		"splines": [
			{"id": "curved_road", "type": "road", "width": 40.0, "points": [[60, 200], [400, 240], [740, 200]]},
		],
		"regions": [
			{"id": "ambush_zone", "rect": [5, 9, 6, 3], "tags": ["ambush"]},
		],
		"bases": [
			{"id": "p_base", "team": 0, "pos": [60, 200], "radius": 24, "hp": 10, "name_cn": "营地A"},
			{"id": "p_base_2", "team": 0, "pos": [60, 320], "radius": 24, "hp": 10, "name_cn": "营地B"},
			{"id": "e_base", "team": 1, "pos": [740, 200], "radius": 24, "hp": 10, "name_cn": "敌营"},
		],
		"spawns": [
			{"id": "north", "team": 0, "base": "p_base", "pos": [100, 200], "rally": [180, 200]},
			{"id": "enemy_north", "team": 1, "base": "e_base", "pos": [700, 200], "rally": [620, 200]},
		],
	}
	var map := MapData.new()
	map.set_terrain_defs(data.terrain_defs)
	map.apply_dict(v4)
	_check(map.errors.is_empty(), "v4 layered multi-base map validates cleanly")
	_check(map.elevation_at_cell(Vector2i(5, 10)) == 1 and map.cover_at_cell(Vector2i(5, 10)) == MapData.COVER_GRASS, "elevation and cover stack without conflict")
	_check(map.is_ramp_cell(Vector2i(10, 10)), "ramp cell parsed")
	_check(not map.can_step_elevation(Vector2i(9, 5), Vector2i(10, 5)), "cliff blocks non-ramp step in v4")
	_check(map.can_step_elevation(Vector2i(9, 10), Vector2i(10, 10)), "ramp allows elevation transition")
	_check(map.ground_at_cell(Vector2i(20, 12)) == MapData.GROUND_ROAD, "spline rasterizes into ground layer")
	_check(map.region_tags_at_world(Vector2(140, 210)).has("ambush"), "region tag query works")

	var nav := MapNavScript.new(map, data.terrain_defs)
	var field: Dictionary = nav.get_flow_field("test_goal", [Vector2(60, 200)])
	var dir: Vector2 = nav.sample_flow_direction(field, Vector2(600, 210))
	_check(dir.x < -0.5, "FlowField points west toward player base")
	_check(nav.elevation_advantage(Vector2(100, 210), Vector2(500, 210)) >= 1.0, "elevation_advantage compares grid heights")


func _test_multi_base(data: GameData) -> void:
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	level["waves"] = []
	var sim := BattleSim.new(1, 10, 1, level, false, {}, data)
	# Inject a second player base to verify loss only occurs when ALL bases fall.
	var p1_max: int = int(sim.bases["p_base"].max_hp)
	var BaseStateScript := preload("res://sim/models/base_state.gd")
	sim.bases["p_base_2"] = BaseStateScript.new("p_base_2", BattleSim.PLAYER, Vector2(140, 700), 30.0, 10, "分营")
	sim.sync_base_hp()
	_check(int(sim.base_hp[BattleSim.PLAYER]) == p1_max + 10, "base_hp sums multiple bases")
	sim.bases["p_base"].take_damage(p1_max)
	sim._check_finished()
	_check(not sim.finished, "losing 1 of 2 player bases does not end game")
	sim.bases["p_base_2"].take_damage(10)
	sim._check_finished()
	_check(sim.finished and sim.winner == BattleSim.ENEMY, "losing all player bases ends game")


func _test_snapshot_caching(data: GameData) -> void:
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	level["waves"] = []
	var sim := BattleSim.new(1, 20, 1, level, true, {"origin_id": "iron_veteran"}, data)
	sim.get_snapshot()
	var builds_after_first: int = sim.snapshot_builder.catalog_builds
	sim.get_snapshot()
	_check(sim.snapshot_builder.catalog_builds == builds_after_first, "catalog snapshot is cached when clean")
	sim.economy.mark_dirty()
	sim.get_snapshot()
	_check(sim.snapshot_builder.catalog_builds == builds_after_first + 1, "catalog snapshot rebuilds when dirty")
