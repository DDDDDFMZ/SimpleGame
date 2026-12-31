extends SceneTree

var failures := 0


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed to load")
		quit(1)
		return
	_test_rank_milestones_and_stipend(data)
	_test_guild_forging(data)
	_test_tactical_orders(data)
	_test_dismiss_rules(data)

	if failures == 0:
		print("ECONOMY V2 TESTS PASS")
		quit(0)
	else:
		printerr("ECONOMY V2 TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _make_sim(data: GameData, starting_gold: int = 1000, guilds: Array = ["iron", "verdant", "arcane"], patron_id: String = "") -> BattleSim:
	var level := {
		"mode": "defense",
		"base_hp": 20,
		"starting_gold": starting_gold,
		"stipend": 2.5,
		"available_guilds": guilds,
		"waves": [],
		"map": "res://data/maps/greyhaven_road.json",
	}
	var profile := {
		"unlocked_guilds": guilds,
		"origin_id": "iron_veteran",
	}
	if patron_id != "":
		profile["patron_id"] = patron_id
		profile["patron_rank"] = 1
		profile["patron_bonus"] = {"gold": 0, "pop": 0, "support_slots": 1}
	return BattleSim.new(42, 20, 1, level, true, profile, data)


func _test_rank_milestones_and_stipend(data: GameData) -> void:
	var sim := _make_sim(data, 800)
	_check(is_equal_approx(sim.economy.effective_stipend(), 2.5), "R0 stipend is base 2.5/s")
	_check(sim.promo_kills == [1, 2, 4], "promo_kills is [1, 2, 4]")
	_check(sim.promo_cost == [45, 90, 140], "promo_cost is [45, 90, 140]")

	# Spawn a swordsman before R2 to verify retroactive stat scaling
	sim.queue_spawn(BattleSim.PLAYER, 0, "swordsman")
	sim.tick()
	var sw: SimUnit = null
	for u in sim.units:
		if u.def_id == "swordsman":
			sw = u
			break
	_check(sw != null, "swordsman spawned before promotion")
	var base_hp := sw.max_hp
	var base_dmg := sw.damage

	# Promote to R1
	sim.fame = 1
	sim.queue_promote()
	sim.tick()
	_check(sim.rep_rank == 1, "promoted to R1 with fame=1")
	_check(is_equal_approx(sim.economy.effective_stipend(), 3.0), "R1 adds +0.5/s stipend")

	# R2 adds +5% HP/dmg & x1.20 bounty
	sw.hp = sw.max_hp * 0.5
	sim.fame = 2
	sim.queue_promote()
	sim.tick()
	_check(sim.rep_rank == 2, "promoted to R2 with fame=2")
	_check(absf(sw.max_hp / base_hp - 1.05) < 0.01, "R2 scales existing unit max_hp by +5%")
	_check(absf(sw.hp / sw.max_hp - 0.5) < 0.01, "R2 preserves HP ratio")
	_check(absf(sw.damage / base_dmg - 1.05) < 0.01, "R2 scales existing unit damage by +5%")

	# Bounty multiplier x1.20 at R2 (target swordsman: cost=30*0.35 + target=45 = 55.5; *1.2 = 66.6)
	sim._spawn_unit(BattleSim.ENEMY, 0, "swordsman", false, true)
	var enemy: SimUnit = sim.units[sim.units.size() - 1]
	var gold_before := sim.gold
	sim.combat_system.apply_damage(enemy, 9999.0, BattleSim.PLAYER)
	var gained := sim.gold - gold_before
	_check(absf(gained - 66.6) < 0.2, "R2 bounty_mult applies x1.20 to kill and target gold (got %.2f)" % gained)

	# R3 gives +10% cumulative HP/dmg, -20% order CD, and spawns 1 free emergency_veteran
	var vet_before := 0
	for u in sim.units:
		if u.def_id == "emergency_veteran":
			vet_before += 1
	sim.fame = 4
	sim.queue_promote()
	sim.tick()
	_check(sim.rep_rank == 3, "promoted to R3 with fame=4")
	_check(absf(sw.max_hp / base_hp - 1.10) < 0.01, "R3 scales existing unit max_hp to +10% cumulative")
	_check(absf(sw.damage / base_dmg - 1.10) < 0.01, "R3 scales existing unit damage to +10% cumulative")
	var vet_after := 0
	for u in sim.units:
		if u.def_id == "emergency_veteran":
			vet_after += 1
	_check(vet_after == vet_before + 1, "R3 spawns free emergency_veteran")


func _test_guild_forging(data: GameData) -> void:
	var sim := _make_sim(data, 1200)
	# Forging blocked before R2
	sim.queue_forge("iron")
	sim.tick()
	_check(sim.economy.forge_level("iron") == 0, "forge blocked before R2")
	_check(sim.last_error_code == "ERR_FORGE_LOCKED", "forge emits ERR_FORGE_LOCKED before R2")

	# Unlock verdant contact and reach R2
	sim.queue_guild_action("verdant")
	sim.fame = 2
	sim.queue_promote()
	sim.tick()
	sim.queue_promote()
	sim.tick()
	_check(sim.rep_rank == 2, "reached R2 for forging")

	sim.queue_spawn(BattleSim.PLAYER, 0, "swordsman")
	sim.queue_spawn(BattleSim.PLAYER, 0, "archer")
	sim.tick()
	var sw: SimUnit = null
	var ar: SimUnit = null
	for u in sim.units:
		if u.def_id == "swordsman":
			sw = u
		elif u.def_id == "archer":
			ar = u
	var sw_hp0 := sw.max_hp
	var ar_hp0 := ar.max_hp
	var ar_dmg0 := ar.damage
	sw.hp = sw.max_hp * 0.5

	var g_before := sim.gold
	sim.queue_forge("iron")
	sim.tick()
	_check(sim.economy.forge_level("iron") == 1, "iron forge upgraded to Lv1")
	_check(sim.gold_spent_forge == 90, "iron forge Lv1 costs 90 gold")
	_check(g_before - sim.gold < 92.0 and g_before - sim.gold > 88.0, "gold deducted for iron forge Lv1")
	_check(absf(sw.max_hp / sw_hp0 - 1.08) < 0.01, "iron forge Lv1 boosts existing swordsman max_hp +8%")
	_check(absf(sw.hp / sw.max_hp - 0.5) < 0.01, "iron forge preserves current HP ratio")
	_check(absf(ar.max_hp / ar_hp0 - 1.0) < 0.001, "iron forge does NOT affect verdant archer")

	# New unit cost reflects Lv1 -4% discount (round(30 * 0.96) = 29)
	var eff_sw: Dictionary = sim.economy.effective_def("swordsman")
	_check(int(eff_sw["cost"]) == 29, "iron forge Lv1 reduces swordsman cost to 29")

	# Upgrade iron forge Lv2 and Lv3, verify cap at 3
	sim.queue_forge("iron")
	sim.tick()
	sim.queue_forge("iron")
	sim.tick()
	sim.queue_forge("iron")
	sim.tick()
	_check(sim.economy.forge_level("iron") == 3, "iron forge caps at Lv3")
	_check(sim.last_error_code == "ERR_FORGE_MAX", "iron forge Lv4 emits ERR_FORGE_MAX")

	# Verdant forge boosts archer damage & range
	sim.queue_forge("verdant")
	sim.tick()
	_check(absf(ar.damage / ar_dmg0 - 1.08) < 0.01, "verdant forge Lv1 boosts archer damage +8%")


func _test_tactical_orders(data: GameData) -> void:
	var sim := _make_sim(data, 1000)
	# Locked at R0
	sim.queue_order("field_heal", Vector2(400, 450))
	sim.tick()
	_check(sim.last_error_code == "ERR_ORDER_LOCKED", "tactical orders locked at R0")

	sim.fame = 4
	sim.queue_promote()
	sim.tick()
	sim.queue_spawn(BattleSim.PLAYER, 0, "swordsman")
	sim.tick()
	var sw: SimUnit = null
	for u in sim.units:
		if u.def_id == "swordsman":
			sw = u
			break
	sw.set_position(Vector2(400.0, 450.0))
	sw.explicit_hold = true
	sw.hold_position = true
	sw.hp = sw.max_hp * 0.3

	# field_heal instant + HoT
	var hp_before := sw.hp
	sim.queue_order("field_heal", Vector2(400.0, 450.0))
	sim.tick()
	var instant_gain := sw.hp - hp_before
	_check(absf(instant_gain - sw.max_hp * 0.15) < 1.0, "field_heal grants 15% instant heal")
	for _t in range(90): # 4.5s > 4.0s duration
		sim.tick()
	_check(sw.hp - (hp_before + instant_gain) >= sw.max_hp * 0.18, "field_heal HoT pulses additional ~20% HP")
	_check(sim.active_field_heals.is_empty(), "field_heal zone pruned after duration")

	# march_drum speeds up unit & adds attack_interval/damage_dealt modifiers
	var base_spd := sw.effective_speed(sim.elapsed)
	sim.queue_order("march_drum", sw.pos)
	sim.tick()
	_check(absf(sw.effective_speed(sim.elapsed) / base_spd - 1.30) < 0.01, "march_drum boosts effective_speed +30%")
	var has_atk_mod := false
	for m in sw.modifiers:
		if m.source == "order_march_drum" and m.stat == "attack_interval":
			has_atk_mod = true
	_check(has_atk_mod, "march_drum applies attack_interval modifier")

	# signal_flare reveals concealed enemy and adds damage_taken x1.15
	sim._spawn_unit(BattleSim.ENEMY, 0, "swordsman", false, false)
	var en: SimUnit = sim.units[sim.units.size() - 1]
	en.set_position(Vector2(600.0, 450.0))
	en.concealed = true
	en.ambush_ready = true
	sim.queue_order("signal_flare", Vector2(600.0, 450.0))
	sim.tick()
	_check(not en.concealed and not en.ambush_ready, "signal_flare strips concealment and ambush")
	var en_hp := en.hp
	sim.combat_system.apply_damage(en, 100.0, BattleSim.PLAYER)
	_check(absf((en_hp - en.hp) - 115.0) < 0.5, "signal_flare increases damage taken by 1.15x")

	# emergency_veteran locked before R3
	sim.queue_order("emergency_veteran", Vector2.ZERO, 0)
	sim.tick()
	_check(sim.last_error_code == "ERR_ORDER_LOCKED", "emergency_veteran locked before R3")

	# Promote to R3 (cd_mult = 0.80) and test escalating emergency_veteran cost & pop guard
	sim.queue_promote()
	sim.tick()
	sim.queue_promote()
	sim.tick()
	_check(sim.rep_rank == 3, "reached R3")
	var c1: int = sim.economy.order_cost("emergency_veteran")
	_check(c1 == 85, "first emergency_veteran costs 85")
	sim.queue_order("emergency_veteran", Vector2.ZERO, 0)
	sim.tick()
	_check(sim.economy.order_cost("emergency_veteran") == 100, "second emergency_veteran escalates to 100")
	_check(absf(sim.economy.order_cooldown("emergency_veteran") - 36.0) < 1.0, "R3 reduces order cooldown by 20% (45 -> 36s)")


func _test_dismiss_rules(data: GameData) -> void:
	var sim := _make_sim(data, 1000, ["iron"], "crown")

	# 1. Grace period (<3s unhit) refunds 100% and rolls back guild_usage
	sim.queue_spawn(BattleSim.PLAYER, 0, "swordsman")
	sim.tick()
	var s1: SimUnit = sim.units[sim.units.size() - 1]
	var usage_after := int(sim.guild_usage.get("iron", 0))
	var gold_before := sim.gold
	sim.queue_dismiss([s1.id])
	sim.tick()
	_check(int(round(sim.gold - gold_before)) >= 30, "grace dismiss refunds 100% of paid_cost")
	_check(int(sim.guild_usage.get("iron", 0)) == usage_after - 1, "grace dismiss rolls back guild_usage")
	_check(sim.player_units_lost == 0, "dismiss never increments player_units_lost")

	# 2. Normal healthy dismiss (>3s, HP>=50%) refunds 60% (30*0.6 = 18)
	for _t in range(70): # wait past spawn cd
		sim.tick()
	sim.queue_spawn(BattleSim.PLAYER, 0, "swordsman")
	sim.tick()
	var s2: SimUnit = sim.units[sim.units.size() - 1]
	s2.spawn_time = sim.elapsed - 10.0
	var g2 := sim.gold
	sim.queue_dismiss([s2.id])
	sim.tick()
	_check(int(round(sim.gold - g2)) >= 18 and int(round(sim.gold - g2)) <= 19, "healthy dismiss refunds 60%")

	# 3. Wounded dismiss (HP<50%) refunds 40% (30*0.4 = 12)
	for _t in range(70):
		sim.tick()
	sim.queue_spawn(BattleSim.PLAYER, 0, "swordsman")
	sim.tick()
	var s3: SimUnit = sim.units[sim.units.size() - 1]
	s3.spawn_time = sim.elapsed - 10.0
	s3.hp = s3.max_hp * 0.2
	var g3 := sim.gold
	sim.queue_dismiss([s3.id])
	sim.tick()
	_check(int(round(sim.gold - g3)) >= 12 and int(round(sim.gold - g3)) <= 13, "wounded dismiss refunds 40%")
	_check(sim.player_units_lost == 0, "multiple dismisses keep player_units_lost at 0")

	# 4. Special units refund 0g & charter does NOT refund charter_slots
	var vet: SimUnit = null
	for u in sim.units:
		if u.def_id == "company_veteran":
			vet = u
			break
	_check(vet != null, "company_veteran present")
	_check(sim.economy.preview_dismiss_refund(vet) == 0, "company_veteran refunds 0g")

	sim.queue_charter_spawn("royal_knight", 0)
	sim.tick()
	var rk: SimUnit = sim.units[sim.units.size() - 1]
	var used_before := sim.charter_used
	var g_rk := sim.gold
	sim.queue_dismiss([rk.id])
	sim.tick()
	_check(sim.economy.preview_dismiss_refund(rk) == 0 and sim.gold - g_rk < 1.0, "charter unit dismiss refunds 0g")
	_check(sim.charter_used == used_before, "charter unit dismiss does NOT refund charter_slots")
