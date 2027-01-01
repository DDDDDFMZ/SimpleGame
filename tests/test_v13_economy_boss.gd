extends SceneTree

var failures := 0


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed to load")
		quit(1)
		return
	_test_additive_stacking_cap(data)
	_test_forge_lv3_branches(data)
	_test_early_call_wave(data)
	_test_endless_pacts_and_formula(data)
	_test_hero_level_and_freeports(data)
	_test_track_2c_enemies_altar_boss_and_terrain(data)

	if failures == 0:
		print("V1.3 ECONOMY A & C1 TESTS PASS")
		quit(0)
	else:
		printerr("V1.3 ECONOMY A & C1 TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _make_sim(data: GameData, profile: Dictionary = {}, level_override: Dictionary = {}) -> BattleSim:
	var level := {
		"mode": "defense",
		"base_hp": 20,
		"starting_gold": 2000,
		"stipend": 3.0,
		"available_guilds": ["iron", "verdant", "arcane"],
		"waves": [],
		"map": "res://data/maps/greyhaven_road.json",
	}
	for k in level_override:
		level[k] = level_override[k]
	var prof := {"unlocked_guilds": ["iron", "verdant", "arcane"], "origin_id": "iron_veteran"}
	for k in profile:
		prof[k] = profile[k]
	return BattleSim.new(101, 20, 1, level, true, prof, data)


func _test_additive_stacking_cap(data: GameData) -> void:
	var sim := _make_sim(data, {"guild_favor": {"iron": 20}}) # max favor Lv5 (+10%)
	sim.fame = 4
	sim.rep_rank = 3 # +10%
	sim.guild_tier["iron"] = 3 # +8% hp
	sim.guild_forge_level["iron"] = 3 # +12% hp, +6% dmg
	var base_hp := float(data.unit_defs["swordsman"]["hp"])
	var eff: Dictionary = sim.economy.effective_def("swordsman")
	var ratio := float(eff["hp"]) / base_hp
	# Additive: 1 + 0.10 + 0.08 + 0.10 + 0.12 = 1.40 -> clamped to stat_mult_cap 1.38
	_check(ratio <= 1.381 and ratio >= 1.35, "maxed additive HP stacking clamps near ~1.35-1.38x (got %.3f)" % ratio)


func _test_forge_lv3_branches(data: GameData) -> void:
	# 1. Iron thorns reflects 22% melee dmg
	var s1 := _make_sim(data)
	s1.rep_rank = 2
	s1.guild_forge_level["iron"] = 2
	s1.queue_forge("iron", "iron_thorns")
	s1.tick()
	_check(s1.economy.forge_branch("iron") == "iron_thorns", "iron_thorns branch selected")
	s1._spawn_unit(BattleSim.PLAYER, 0, "swordsman")
	var defender: SimUnit = s1.units[s1.units.size() - 1]
	s1._spawn_unit(BattleSim.ENEMY, 0, "swordsman")
	var attacker: SimUnit = s1.units[s1.units.size() - 1]
	var atk_hp0 := attacker.hp
	s1.combat_system.apply_damage(defender, 100.0, BattleSim.ENEMY, attacker.id)
	_check(absf((atk_hp0 - attacker.hp) - 22.0) < 0.5, "iron_thorns reflects 22% melee damage")

	# 2. Iron phalanx reduces incoming dmg by 12% when iron ally within 40px
	var s2 := _make_sim(data)
	s2.guild_forge_level["iron"] = 3
	s2.guild_forge_branch["iron"] = "iron_phalanx"
	s2._spawn_unit(BattleSim.PLAYER, 0, "swordsman")
	var guard: SimUnit = s2.units[s2.units.size() - 1]
	guard.set_position(Vector2(300.0, 450.0))
	s2._spawn_unit(BattleSim.PLAYER, 0, "archer")
	var ally: SimUnit = s2.units[s2.units.size() - 1]
	ally.set_position(Vector2(320.0, 450.0))
	s2.spatial_grid.rebuild(s2.units)
	var ally_hp0 := ally.hp
	s2.combat_system.apply_damage(ally, 100.0, BattleSim.ENEMY, -1)
	_check(absf((ally_hp0 - ally.hp) - 88.0) < 0.5, "iron_phalanx grants 12% dmg reduction within 40px")

	# 3. Verdant pierce hits secondary enemy for 65%
	var s3 := _make_sim(data)
	s3.guild_tier["verdant"] = 0
	s3.guild_forge_level["verdant"] = 3
	s3.guild_forge_branch["verdant"] = "verdant_pierce"
	s3._spawn_unit(BattleSim.PLAYER, 0, "archer")
	var arc: SimUnit = s3.units[s3.units.size() - 1]
	s3._spawn_unit(BattleSim.ENEMY, 0, "swordsman")
	var e1: SimUnit = s3.units[s3.units.size() - 1]
	e1.set_position(Vector2(500.0, 450.0))
	s3._spawn_unit(BattleSim.ENEMY, 0, "swordsman")
	var e2: SimUnit = s3.units[s3.units.size() - 1]
	e2.set_position(Vector2(525.0, 450.0))
	s3.spatial_grid.rebuild(s3.units)
	var p := SimProjectile.new()
	p.team = BattleSim.PLAYER
	p.source_id = arc.id
	p.attack_type = "ranged"
	p.damage = 40.0
	var e2_hp0 := e2.hp
	s3.combat_system._apply_verdant_pierce(p, e1)
	_check(absf((e2_hp0 - e2.hp) - 26.0) < 0.5, "verdant_pierce deals 65% damage to secondary target")

	# 4. Verdant shadow speeds up unit on ambush/kill
	s3.guild_forge_branch["verdant"] = "verdant_shadow"
	var spd0 := arc.effective_speed(s3.elapsed)
	s3.combat_system._trigger_verdant_shadow(arc)
	_check(absf(arc.effective_speed(s3.elapsed) / spd0 - 1.18) < 0.01, "verdant_shadow grants +18% move speed")

	# 5. Arcane aegis converts overflow heal into shield
	var s4 := _make_sim(data)
	s4.guild_tier["arcane"] = 1
	s4.guild_forge_level["arcane"] = 3
	s4.guild_forge_branch["arcane"] = "arcane_aegis"
	s4._spawn_unit(BattleSim.PLAYER, 0, "cleric")
	var pr: SimUnit = s4.units[s4.units.size() - 1]
	pr.set_position(Vector2(300.0, 450.0))
	s4._spawn_unit(BattleSim.PLAYER, 0, "swordsman")
	var tank: SimUnit = s4.units[s4.units.size() - 1]
	tank.set_position(Vector2(315.0, 450.0))
	tank.hp = tank.max_hp - 5.0
	s4.spatial_grid.rebuild(s4.units)
	s4.combat_system.update_heal(pr, 0.1)
	_check(tank.shield_hp > 0.0, "arcane_aegis converts overflow heal to shield (%.1f)" % tank.shield_hp)
	var sh0 := tank.shield_hp
	var thp0 := tank.hp
	s4.combat_system.apply_damage(tank, sh0 * 0.5, BattleSim.ENEMY, -1)
	_check(is_equal_approx(tank.hp, thp0) and tank.shield_hp > 0.0, "arcane_aegis shield absorbs damage before HP")

	# 6. Arcane frost slows splashed enemies
	s4.guild_forge_branch["arcane"] = "arcane_frost"
	s4._spawn_unit(BattleSim.PLAYER, 0, "mage")
	var mg: SimUnit = s4.units[s4.units.size() - 1]
	s4._spawn_unit(BattleSim.ENEMY, 0, "swordsman")
	var me1: SimUnit = s4.units[s4.units.size() - 1]
	me1.set_position(Vector2(600.0, 450.0))
	s4._spawn_unit(BattleSim.ENEMY, 0, "swordsman")
	var me2: SimUnit = s4.units[s4.units.size() - 1]
	me2.set_position(Vector2(620.0, 450.0))
	s4.spatial_grid.rebuild(s4.units)
	var mp := SimProjectile.new()
	mp.team = BattleSim.PLAYER
	mp.source_id = mg.id
	mp.attack_type = "ranged"
	mp.source_passive = "splash"
	mp.source_damage = 30.0
	var mspd0 := me2.effective_speed(s4.elapsed)
	s4.combat_system._apply_splash(mp, me1)
	_check(absf(me2.effective_speed(s4.elapsed) / mspd0 - 0.75) < 0.01, "arcane_frost slows splash targets by 25%")


func _test_early_call_wave(data: GameData) -> void:
	var waves := [
		{"time": 20.0, "spawns": [{"unit": "swordsman", "count": 1, "route": 0}]},
		{"time": 50.0, "spawns": [{"unit": "swordsman", "count": 1, "route": 0}]},
	]
	var sim := _make_sim(data, {}, {"waves": waves, "starting_gold": 100, "stipend": 3.0})
	sim.order_cooldowns["field_heal"] = 20.0
	var ec: Dictionary = sim.wave_spawner.can_call_wave_early()
	_check(bool(ec["ready"]) and int(ec["bonus_gold"]) >= 85, "early call reports ready and ~90g bonus (%s)" % str(ec))
	var g0 := sim.gold
	sim.queue_call_wave_early()
	sim.tick()
	_check(sim.early_calls == 1 and sim.next_wave_index == 1, "early call launches wave 1 immediately")
	_check(sim.gold > g0 + 100.0, "early call grants bonus gold + wave gold")
	_check(float(sim.order_cooldowns.get("field_heal", 20.0)) < 11.0, "early call trims active order cooldown")
	_check(sim.wave_spawner.next_wave_in() > 25.0, "subsequent wave keeps ~30s gap after early call (got %.1f)" % sim.wave_spawner.next_wave_in())


func _test_endless_pacts_and_formula(data: GameData) -> void:
	var endless_lvl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/endless.json"))
	var sim := BattleSim.new(7, 20, 1, endless_lvl, true, {"origin_id": "iron_veteran"}, data)
	_check((endless_lvl.get("endless_pacts", []) as Array).size() >= 6, "endless.json defines >=6 fog contracts")
	sim.endless_wave = 2
	sim.endless_timer = 0.0
	sim.wave_spawner._update_endless(0.05)
	_check(sim.endless_wave == 3 and sim.pending_endless_choices.size() == 3, "every 3rd endless wave offers 3 fog pacts")
	var chosen_id := String(sim.pending_endless_choices[0]["id"])
	sim.queue_choose_endless_pact(chosen_id)
	sim.tick()
	_check(sim.pending_endless_choices.is_empty() and sim.active_endless_pacts.size() == 1, "choosing endless pact clears choices and activates pact")


func _test_hero_level_and_freeports(data: GameData) -> void:
	var s_lv1 := _make_sim(data, {"hero_level": 1}, {"starting_gold": 100})
	var s_lv5 := _make_sim(data, {"hero_level": 5}, {"starting_gold": 100})
	_check(is_equal_approx(s_lv1.gold, 100.0), "hero_level 1 keeps baseline starting gold (+0)")
	_check(is_equal_approx(s_lv5.gold, 125.0), "hero_level 5 grants +25 starting gold")
	_check(s_lv5.economy.order_cost("field_heal") < s_lv1.economy.order_cost("field_heal"), "hero_level 5 discounts tactical order cost")
	_check(s_lv5.economy.order_cost("field_heal") == 38, "hero_level 5 discounts 45g field_heal by -16%% to 38g (got %d)" % s_lv5.economy.order_cost("field_heal"))

	# Freeports prosperity check rewards high-efficiency play even with expensive units
	var gs: Node = root.get_node_or_null("GameState")
	if gs != null:
		var old_term := String(gs.selected_contract_term)
		gs.selected_contract_term = "gold"
		var res: Dictionary = gs._faction_delta("freeports", 3, {
			"winner": 0,
			"contract_term": "gold",
			"result_stats": {"gold_unspent": 80, "units_recruited": 6, "avg_unit_cost": 70.0, "units_lost": 2},
		})
		_check(int(res["delta"]) == 3, "freeports rewards high-tier low-loss efficiency (%s)" % str(res))
		gs.selected_contract_term = old_term


func _test_track_2c_enemies_altar_boss_and_terrain(data: GameData) -> void:
	# 1. Counter & high-ground hardening
	var s := _make_sim(data)
	s._spawn_unit(BattleSim.PLAYER, 0, "archer")
	var arc: SimUnit = s.units[s.units.size() - 1]
	s._spawn_unit(BattleSim.ENEMY, 0, "swordsman")
	var h_target: SimUnit = s.units[s.units.size() - 1]
	var r_mult: float = s.combat_system.damage_multiplier(arc, "ranged", "", h_target)
	_check(absf(r_mult - 0.525) < 0.01, "ranged vs heavy shield_wall is 0.75 * 0.7 = 0.525 (got %.3f)" % r_mult)
	_check(is_equal_approx(float(data.counters["ranged"]["heavy"]), 0.75), "counters.json ranged.heavy is 0.75")
	_check(is_equal_approx(float(data.terrain_defs.by_char["h"]["damage_mult"]), 1.2), "high_ground damage_mult is 1.20")

	# 2. High ground range boost +10%
	var lc_lvl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/level_04.json"))
	lc_lvl["waves"] = []
	var s_lc := BattleSim.new(1, 20, 1, lc_lvl, false, {"origin_id": "iron_veteran"}, data)
	var hg_pos := Vector2.ZERO
	for y in range(s_lc.map_data._rows()):
		for x in range(s_lc.map_data._cols()):
			var p := s_lc.map_data.cell_center(Vector2i(x, y))
			if s_lc.map_data.elevation_at_world(p) > 0:
				hg_pos = p
				break
		if hg_pos != Vector2.ZERO:
			break
	if hg_pos != Vector2.ZERO:
		s_lc._spawn_unit(BattleSim.PLAYER, 0, "archer")
		var hg_arc: SimUnit = s_lc.units[s_lc.units.size() - 1]
		hg_arc.set_position(hg_pos)
		_check(absf(s_lc.combat_system.effective_attack_range(hg_arc) / hg_arc.attack_range - 1.10) < 0.01, "high_ground boosts ranged attack_range by +10%")

	# 3. Shield breaker ignores shield_wall & hits heavy for 1.65x base (0.75*1.65 = 1.2375)
	s._spawn_unit(BattleSim.ENEMY, 0, "red_sapper")
	var sap: SimUnit = s.units[s.units.size() - 1]
	var sb_mult: float = s.combat_system.damage_multiplier(sap, sap.attack_type, sap.passive, h_target)
	_check(sb_mult > 1.20, "red_sapper shield_breaker strongly counters heavy armor (%.3f)" % sb_mult)

	# 4. Blight thrall death splashes nearby foes
	s._spawn_unit(BattleSim.ENEMY, 0, "red_blight_thrall")
	var thr: SimUnit = s.units[s.units.size() - 1]
	thr.set_position(Vector2(500.0, 450.0))
	arc.set_position(Vector2(520.0, 450.0))
	s.spatial_grid.rebuild(s.units)
	var arc_hp0 := arc.hp
	s.combat_system.apply_damage(thr, 999.0, BattleSim.PLAYER)
	_check(arc.hp < arc_hp0 - 20.0, "red_blight_thrall explodes on death dealing splash damage")

	# 5. Red ambusher stays concealed in open ground until flare / close proximity
	s._spawn_unit(BattleSim.ENEMY, 0, "red_ambusher")
	var amb: SimUnit = s.units[s.units.size() - 1]
	amb.set_position(Vector2(900.0, 450.0))
	s.elapsed = 3.0
	amb.spawn_time = 0.0
	s.spatial_grid.rebuild(s.units)
	s.combat_system.settle_unit_state(amb, 0.05, amb.pos)
	_check(amb.concealed and amb.ambush_ready, "red_ambusher self-conceals on open ground away from foes")
	s.fame = 1
	s.rep_rank = 1
	s.queue_order("signal_flare", amb.pos)
	s.tick()
	_check(not amb.concealed, "signal_flare reveals red_ambusher")

	# 6. Outer pact altar spawns in level_05, grants +90g/+1 fame when shattered
	var l5: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/level_05.json"))
	var s5 := BattleSim.new(1, 20, 1, l5, true, {"origin_id": "iron_veteran"}, data)
	var altar: SimUnit = null
	for u in s5.units:
		if u.def_id == "outer_pact_altar":
			altar = u
			break
	_check(altar != null and altar.is_structure, "level_05 spawns destructible outer_pact_altar")
	var g0 := s5.gold
	var f0 := s5.fame
	s5.combat_system.apply_damage(altar, 9999.0, BattleSim.PLAYER)
	_check(s5.gold >= g0 + 90.0 and s5.fame == f0 + 1, "destroying outer_pact_altar awards +90g and +1 fame")

	# 7. White Crown Echo 2-phase boss transitions at 50% HP
	s5._spawn_unit(BattleSim.ENEMY, "enemy_mid", "white_crown_echo")
	var boss: SimUnit = s5.units[s5.units.size() - 1]
	_check(boss.is_boss and boss.boss_phase == 1 and boss.shield_hp > 0.0, "white_crown_echo starts in Phase 1 with shield")
	boss.hp = boss.max_hp * 0.45
	s5.spatial_grid.rebuild(s5.units)
	s5.combat_system.update_special_unit(boss, 0.05)
	_check(boss.boss_phase == 2 and is_equal_approx(boss.shield_hp, 0.0), "white_crown_echo transitions to Phase 2 enraged at <=50% HP")
