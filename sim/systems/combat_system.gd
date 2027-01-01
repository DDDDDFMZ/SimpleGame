class_name CombatSystem
extends RefCounted

## Handles SpatialGrid-accelerated clustering, target acquisition, ambush/elevation,
## unified Ability + UnitModifier damage pipeline, projectiles, healing, base hits,
## and BattleEvent emission.

var _sim_ref: WeakRef
var sim: RefCounted:
	get:
		return _sim_ref.get_ref() as RefCounted if _sim_ref != null else null


func _init(p_sim: RefCounted) -> void:
	_sim_ref = weakref(p_sim)


func effective_attack_range(u: SimUnit) -> float:
	if u.attack_type != "melee" and sim.map_data.elevation_at_world(u.pos) > 0:
		return u.attack_range * float(sim.data.get_balance("high_ground_range_mult", 1.10))
	return u.attack_range


func unit_vision_range(u: SimUnit) -> float:
	var eff_rng := effective_attack_range(u)
	if u.attack_type == "melee":
		return eff_rng + sim.melee_vision_bonus
	return eff_rng * sim.ranged_vision_mult


func build_combat_clusters() -> void:
	sim.unit_clusters.clear()
	for u in sim.units:
		u.cluster_id = -1
	var next_cluster := 1
	for start in sim.units:
		if not start.alive or start.cluster_id >= 0:
			continue
		var members: Array = []
		var stack: Array = [start]
		var detect_range := 0.0
		start.cluster_id = next_cluster
		while not stack.is_empty():
			var current: SimUnit = stack.pop_back()
			members.append(current)
			detect_range = maxf(detect_range, unit_vision_range(current))
			var nearby: Array = sim.spatial_grid.query_radius(current.pos, sim.assist_radius, current.team)
			for other in nearby:
				if other.cluster_id >= 0:
					continue
				other.cluster_id = next_cluster
				stack.append(other)
		for member in members:
			(member as SimUnit).cluster_detect_range = detect_range
		sim.unit_clusters[next_cluster] = members
		next_cluster += 1


func _can_acquire(u: SimUnit, e: SimUnit, dist: float, is_retaliate: bool = false) -> bool:
	if e.concealed and dist > sim.ambush_detect_radius:
		return false
	var limit := unit_vision_range(u)
	if is_retaliate:
		limit = maxf(limit, sim.retaliate_radius)
	return dist <= limit


func find_target(u: SimUnit) -> SimUnit:
	if u.target_id >= 0:
		var current: SimUnit = sim._unit_by_id(u.target_id)
		if current != null and current.alive and current.team != u.team:
			var current_dist := u.pos.distance_to(current.pos)
			var is_ret: bool = current.id == u.last_attacker_id and sim.elapsed - u.last_hit_time <= sim.threat_memory
			if _can_acquire(u, current, current_dist, is_ret):
				return current

	var attacker: SimUnit = sim._unit_by_id(u.last_attacker_id)
	if attacker != null and attacker.alive and attacker.team != u.team and sim.elapsed - u.last_hit_time <= sim.threat_memory:
		var hit_dist := u.pos.distance_to(attacker.pos)
		if _can_acquire(u, attacker, hit_dist, true):
			return attacker

	var assisted := {}
	var cluster: Array = sim.unit_clusters.get(u.cluster_id, [])
	var share_radius := maxf(sim.vision_radius, u.cluster_detect_range)
	for ally in cluster:
		if not ally.alive or ally.team != u.team or ally.id == u.id:
			continue
		if ally.last_attacker_id >= 0 and sim.elapsed - ally.last_hit_time <= sim.threat_memory:
			var ally_attacker: SimUnit = sim._unit_by_id(ally.last_attacker_id)
			if ally_attacker != null and ally_attacker.alive and ally.pos.distance_to(ally_attacker.pos) <= share_radius:
				assisted[int(ally.last_attacker_id)] = true

	var acq_radius: float = unit_vision_range(u)
	var enemy_team := 1 - u.team
	var candidates: Array = sim.spatial_grid.query_radius(u.pos, acq_radius, enemy_team)
	if candidates.is_empty():
		candidates = sim.units

	var assisted_best: SimUnit = null
	var assisted_dist := INF
	var backline_best: SimUnit = null
	var backline_dist := INF
	var best: SimUnit = null
	var best_dist := INF
	var prefers_backline: bool = u.has_ability("backline_pounce")
	for e in candidates:
		if not e.alive or e.team == u.team:
			continue
		var dist := u.pos.distance_to(e.pos)
		if not _can_acquire(u, e, dist):
			continue
		if prefers_backline and (e.attack_type != "melee" or e.heal_amount > 0.0):
			if backline_best == null or dist < backline_dist or (is_equal_approx(dist, backline_dist) and e.id < backline_best.id):
				backline_best = e
				backline_dist = dist
		if assisted.has(e.id):
			if assisted_best == null or dist < assisted_dist or (is_equal_approx(dist, assisted_dist) and e.id < assisted_best.id):
				assisted_best = e
				assisted_dist = dist
		if best == null or dist < best_dist or (is_equal_approx(dist, best_dist) and e.id < best.id):
			best = e
			best_dist = dist
	if backline_best != null:
		return backline_best
	return assisted_best if assisted_best != null else best


func nearest_enemy_elsewhere(u: SimUnit) -> SimUnit:
	var best: SimUnit = null
	var best_dist := INF
	for e in sim.units:
		if not e.alive or e.team == u.team:
			continue
		var dist := u.pos.distance_to(e.pos)
		if e.concealed and dist > sim.ambush_detect_radius:
			continue
		if best == null or dist < best_dist:
			best = e
			best_dist = dist
	return best


func seek_enemy(u: SimUnit, enemy: SimUnit) -> void:
	if enemy == null:
		return
	u.goal_pos = enemy.pos
	u.has_goal = true
	u.nav_path = sim.map_nav.find_path(u.pos, enemy.pos, 6.0)
	u.nav_index = 0
	u.manual_order = false
	u.hold_position = false
	u.explicit_hold = false
	u.has_guard_pos = false


func update_heal(u: SimUnit, dt: float) -> void:
	if u.heal_amount <= 0.0:
		return
	u.heal_cd = maxf(0.0, u.heal_cd - dt)
	if u.heal_cd > 0.0:
		return
	var best: SimUnit = null
	var best_ratio := 1.0
	var allies: Array = sim.spatial_grid.query_radius(u.pos, u.heal_range, u.team)
	for e in allies:
		if not e.alive or e.hp >= e.max_hp:
			continue
		var ratio: float = float(e.hp) / maxf(1.0, float(e.max_hp))
		if ratio < best_ratio:
			best_ratio = ratio
			best = e
	if best != null:
		var raw_heal := u.heal_amount
		var missing := maxf(0.0, best.max_hp - best.hp)
		var healed := minf(missing, raw_heal)
		best.hp = minf(best.max_hp, best.hp + raw_heal)
		var overflow := maxf(0.0, raw_heal - missing)
		if overflow > 0.0 and u.team == sim.PLAYER and String(u.def.get("guild", "")) == "arcane" and String(sim.guild_forge_branch.get("arcane", "")) == "arcane_aegis":
			var cap := best.max_hp * 0.30
			best.shield_hp = minf(cap, best.shield_hp + overflow)
			best.shield_expire = sim.elapsed + 6.0
		u.heal_cd = u.heal_interval
		sim.emit_event("unit_healed", best.pos, {"target_id": best.id, "source_id": u.id, "amount": healed})


func update_special_unit(u: SimUnit, dt: float) -> void:
	if not u.alive:
		return
	if u.has_ability("pact_altar"):
		u.ability_timer -= dt
		if u.ability_timer <= 0.0:
			u.ability_timer = 22.0
			var allies: Array = sim.spatial_grid.query_radius(u.pos, 220.0, u.team)
			for ally in allies:
				if ally.alive and not ally.is_structure:
					ally.shield_hp = maxf(ally.shield_hp, 25.0)
					ally.shield_expire = maxf(ally.shield_expire, sim.elapsed + 8.0)
			if _count_team_alive(u.team) < 24 and sim.unit_defs.has("red_blight_thrall"):
				_spawn_summon_near(u, "red_blight_thrall", Vector2(-18.0, 0.0))
			sim.emit_event("altar_pulse", u.pos, {"source_id": u.id})
	elif u.has_ability("white_crown_boss"):
		# Phase 2 transition at 50% HP
		if u.boss_phase == 1 and u.hp <= u.max_hp * 0.5:
			u.boss_phase = 2
			u.shield_hp = 0.0
			u.remove_modifiers_by_source("boss_phase_2")
			u.add_modifier(UnitModifier.new("boss_phase_2", "attack_interval", "mul", 0.78, 99999.0))
			u.add_modifier(UnitModifier.new("boss_phase_2", "speed", "mul", 1.20, 99999.0))
			var targets: Array = sim.spatial_grid.query_radius(u.pos, 130.0, 1 - u.team)
			for t in targets:
				if t.alive:
					apply_damage(t, 32.0, u.team, u.id, false, true, false)
			sim._set_message("", [], "白冠回响破盾狂暴！雾潮冲击波扩散！", 3.5)
			sim.emit_event("boss_phase_changed", u.pos, {"unit_id": u.id, "phase": 2})
		# Periodic guard summon during Phase 1
		if u.boss_phase == 1:
			u.ability_timer -= dt
			if u.ability_timer <= 0.0:
				u.ability_timer = 14.0
				if _count_team_alive(u.team) < 26:
					_spawn_summon_near(u, "swordsman", Vector2(-14.0, -16.0))
					if sim.unit_defs.has("red_blight_thrall"):
						_spawn_summon_near(u, "red_blight_thrall", Vector2(-14.0, 16.0))
	elif u.has_ability("mud_regen") and u.hp < u.max_hp:
		var ch: String = String(sim.map_data.terrain_char_at_world(u.pos))
		var rate := float(sim.data.get_balance("mud_regen_swamp", 14.0)) if (ch == "s" or ch == "t") else float(sim.data.get_balance("mud_regen_base", 8.0))
		u.hp = minf(u.max_hp, u.hp + rate * dt)


func _count_team_alive(team: int) -> int:
	var c := 0
	for u in sim.units:
		if u.alive and u.team == team and not u.is_structure:
			c += 1
	return c


func _spawn_summon_near(owner: SimUnit, def_id: String, offset: Vector2) -> void:
	if not sim.unit_defs.has(def_id):
		return
	var route_id: String = owner.route_id if owner.route_id != "" else (String(sim.enemy_spawns[0].get("id", "")) if not sim.enemy_spawns.is_empty() else "")
	if route_id == "":
		return
	if sim._spawn_unit(owner.team, route_id, def_id, false, false, owner.spawn_wave, true, false):
		var summoned: SimUnit = sim.units[sim.units.size() - 1]
		var target_pos: Vector2 = sim.map_nav.snap_to_walkable(owner.pos + offset, 6.0)
		summoned.set_position(target_pos)
		summoned.last_move_pos = target_pos


func settle_unit_state(u: SimUnit, dt: float, start_pos: Vector2) -> void:
	var moved := u.pos.distance_to(start_pos) > 0.05
	if moved:
		u.stationary_time = 0.0
		if not u.has_ability("mist_stalker"):
			u.concealed = false
			u.ambush_ready = false
	else:
		u.stationary_time += dt
	u.last_move_pos = u.pos
	u.terrain_char = sim.map_data.terrain_char_at_world(u.pos)
	if sim.elapsed < u.reveal_until:
		u.concealed = false
		u.ambush_ready = false
	elif u.has_ability("mist_stalker") and u.alive and sim.elapsed >= u.spawn_time + 1.5:
		var near_foe: Array = sim.spatial_grid.query_radius(u.pos, sim.ambush_detect_radius, 1 - u.team)
		if near_foe.is_empty():
			u.concealed = true
			u.ambush_ready = true
		else:
			u.concealed = false
			u.ambush_ready = false
	elif not sim.map_nav.concealment_at(u.pos):
		u.concealed = false
		u.ambush_ready = false
	elif u.stationary_time >= sim.ambush_setup_time and u.alive:
		u.concealed = true
		u.ambush_ready = true
	_update_facing(u, start_pos)


func _update_facing(u: SimUnit, start_pos: Vector2) -> void:
	if u.target_id >= 0:
		var t: SimUnit = sim._unit_by_id(u.target_id)
		if t != null and t.alive and absf(t.pos.x - u.pos.x) > 2.0:
			u.facing_left = t.pos.x < u.pos.x
			u._facing_flip_ticks = 0
			return
	if u.squad_id >= 0 and sim.squad_controller.states.has(u.squad_id):
		var sq = sim.squad_controller.states[u.squad_id]
		if not sq.arrived and absf(sq.forward.x) > 0.25:
			u.facing_left = sq.forward.x < 0.0
			u._facing_flip_ticks = 0
			return
	var dx := u.pos.x - start_pos.x
	if absf(dx) > 0.8:
		var want_left := dx < 0.0
		if want_left != u.facing_left:
			u._facing_flip_ticks += 1
			if u._facing_flip_ticks >= 2:
				u.facing_left = want_left
				u._facing_flip_ticks = 0
		else:
			u._facing_flip_ticks = 0
	else:
		u._facing_flip_ticks = 0


func attack_interval(u: SimUnit) -> float:
	var interval := u.attack_interval
	if u.has_ability("volley") and u.stationary_time >= 1.5:
		interval *= float(sim.data.get_balance("volley_interval_mult", 0.8))
	var ctx := {"stationary_time": u.stationary_time}
	interval = _apply_modifiers(u, "attack_interval", interval, ctx)
	return maxf(0.1, interval)


func perform_attack(u: SimUnit, target: SimUnit) -> void:
	var mult := damage_multiplier(u, u.attack_type, u.passive, target)
	var dmg := u.damage * mult
	var did_charge := false
	if u.has_ability("charge") and not u.charge_used:
		dmg *= float(sim.data.get_balance("charge_damage_mult", 2.0))
		u.charge_used = true
		did_charge = true
	var ctx := {"target_armor": target.armor_type, "target_attack": target.attack_type, "stationary_time": u.stationary_time}
	dmg = _apply_modifiers(u, "damage_dealt", dmg, ctx)
	dmg *= sim.map_nav.elevation_advantage(u.pos, target.pos)
	if u.ambush_ready:
		dmg *= sim.ambush_damage_mult
		u.ambush_ready = false
		u.concealed = false
		u.reveal_until = sim.elapsed + sim.ambush_reveal_time
		if u.team == sim.PLAYER and String(u.def.get("guild", "")) == "verdant" and String(sim.guild_forge_branch.get("verdant", "")) == "verdant_shadow":
			_trigger_verdant_shadow(u)
		sim.emit_event("ambush_triggered", u.pos, {"attacker_id": u.id, "target_id": target.id, "damage": dmg})
	sim.emit_event("unit_attacked", u.pos, {
		"source_id": u.id,
		"target_id": target.id,
		"source_def_id": u.def_id,
		"attack_type": u.attack_type,
		"passive": u.passive,
		"team": u.team,
		"is_charge": did_charge,
	})
	if u.projectile_speed > 0.0:
		_spawn_projectile(u, target, dmg)
	else:
		apply_damage(target, dmg, u.team, u.id, did_charge, false)


func damage_multiplier(attacker: SimUnit, attack_type: String, source_passive: String, target: SimUnit) -> float:
	var row: Dictionary = sim.counter_matrix.get(attack_type, {})
	var mult := float(row.get(target.armor_type, 1.0))
	var has_ap := source_passive == "armor_pierce" or (attacker != null and attacker.has_ability("armor_pierce"))
	var has_sm := source_passive == "siege_master" or (attacker != null and attacker.has_ability("siege_master"))
	var has_bs := source_passive == "backstab" or source_passive == "mist_stalker" or (attacker != null and (attacker.has_ability("backstab") or attacker.has_ability("mist_stalker")))
	var has_sb := source_passive == "shield_breaker" or (attacker != null and attacker.has_ability("shield_breaker"))
	var has_pounce := source_passive == "backline_pounce" or (attacker != null and attacker.has_ability("backline_pounce"))
	if has_ap and target.armor_type == "heavy":
		mult = maxf(mult, float(sim.data.get_balance("armor_pierce_heavy_mult", 1.25)))
	if has_sb and target.armor_type == "heavy":
		mult *= float(sim.data.get_balance("shield_breaker_heavy_mult", 1.65))
	if has_sm and target.armor_type == "heavy":
		mult *= float(sim.data.get_balance("siege_master_heavy_mult", 1.25))
	if has_bs and target.attack_type == "ranged":
		mult *= float(sim.data.get_balance("backstab_ranged_mult", 1.5))
	if has_pounce and (target.attack_type != "melee" or target.heal_amount > 0.0):
		mult *= float(sim.data.get_balance("pounce_backline_mult", 1.40))
	if not has_sb and target.has_ability("shield_wall") and attack_type == "ranged":
		mult *= float(sim.data.get_balance("shield_wall_ranged_mult", 0.7))
	return mult


func _apply_modifiers(u: SimUnit, stat: String, base_value: float, ctx: Dictionary) -> float:
	if u.modifiers.is_empty():
		return base_value
	var add_sum := 0.0
	var mul_prod := 1.0
	for mod in u.modifiers:
		if mod.stat != stat or mod.is_expired(sim.elapsed) or not mod.matches(ctx):
			continue
		if mod.op == "add":
			add_sum += float(mod.value)
		else:
			mul_prod *= float(mod.value)
	return (base_value + add_sum) * mul_prod


func _spawn_projectile(u: SimUnit, target: SimUnit, dmg: float) -> void:
	var p := SimProjectile.new()
	p.id = sim.next_projectile_id
	sim.next_projectile_id += 1
	p.team = u.team
	p.source_id = u.id
	p.pos = u.pos
	p.speed = u.projectile_speed
	p.target_id = target.id
	p.damage = dmg
	p.source_damage = u.damage
	p.attack_type = u.attack_type
	p.source_passive = u.passive
	sim.projectiles.append(p)


func update_projectiles(dt: float) -> void:
	for p in sim.projectiles:
		if p.done:
			continue
		var target: SimUnit = sim._unit_by_id(int(p.target_id))
		if target == null or not target.alive:
			p.done = true
			continue
		var delta: Vector2 = target.pos - p.pos
		var distance: float = delta.length()
		if distance <= 10.0:
			apply_damage(target, float(p.damage), int(p.team), int(p.source_id))
			if String(p.source_passive) == "splash":
				_apply_splash(p, target)
			if int(p.team) == sim.PLAYER and String(p.attack_type) == "ranged" and String(sim.guild_forge_branch.get("verdant", "")) == "verdant_pierce":
				var src_u: SimUnit = sim._unit_by_id(int(p.source_id))
				if src_u != null and String(src_u.def.get("guild", "")) == "verdant":
					_apply_verdant_pierce(p, target)
			p.done = true
		else:
			p.pos += delta.normalized() * minf(distance, float(p.speed) * dt)
	var alive: Array = []
	for p in sim.projectiles:
		if not p.done:
			alive.append(p)
	sim.projectiles = alive


func _apply_splash(p: SimProjectile, primary: SimUnit) -> void:
	var radius := float(sim.data.get_balance("splash_radius", 50.0))
	var ratio := float(sim.data.get_balance("splash_ratio", 0.5))
	var enemy_team := 1 - int(p.team)
	var apply_frost: bool = int(p.team) == sim.PLAYER and String(sim.guild_forge_branch.get("arcane", "")) == "arcane_frost"
	if apply_frost:
		var src_u: SimUnit = sim._unit_by_id(int(p.source_id))
		apply_frost = src_u != null and String(src_u.def.get("guild", "")) == "arcane"
	var splash_targets: Array = sim.spatial_grid.query_radius(primary.pos, radius, enemy_team)
	for e in splash_targets:
		if not e.alive or e.id == primary.id:
			continue
		var mult := damage_multiplier(null, String(p.attack_type), String(p.source_passive), e)
		apply_damage(e, float(p.source_damage) * mult * ratio, int(p.team), int(p.source_id), false, true)
		if apply_frost and e.alive:
			e.remove_modifiers_by_source("forge_arcane_frost")
			e.add_modifier(UnitModifier.new("forge_arcane_frost", "speed", "mul", 0.75, sim.elapsed + 2.0))


func _apply_verdant_pierce(p: SimProjectile, primary: SimUnit) -> void:
	var enemy_team := 1 - int(p.team)
	var nearby: Array = sim.spatial_grid.query_radius(primary.pos, 65.0, enemy_team)
	var best: SimUnit = null
	var best_d := INF
	for e in nearby:
		if not e.alive or e.id == primary.id:
			continue
		var d := primary.pos.distance_to(e.pos)
		if d < best_d:
			best_d = d
			best = e
	if best != null:
		apply_damage(best, float(p.damage) * 0.65, int(p.team), int(p.source_id), false, true)


func _trigger_verdant_shadow(u: SimUnit) -> void:
	u.reveal_until = minf(u.reveal_until, sim.elapsed + 0.6)
	u.remove_modifiers_by_source("forge_verdant_shadow")
	u.add_modifier(UnitModifier.new("forge_verdant_shadow", "speed", "mul", 1.18, sim.elapsed + 2.5))


func apply_damage(target: SimUnit, amount: float, source_team: int, source_id: int = -1, is_charge: bool = false, is_splash: bool = false, allow_reflect: bool = true) -> void:
	if not target.alive:
		return
	var incoming_attack := ""
	var source_def_id := ""
	var src: SimUnit = null
	if source_id >= 0:
		src = sim._unit_by_id(source_id)
		if src != null:
			incoming_attack = src.attack_type
			source_def_id = src.def_id
	var final_amount := maxf(0.0, _apply_modifiers(target, "damage_taken", amount, {"incoming_attack": incoming_attack}))
	# Iron forge Lv3 branch: iron_phalanx (40px ally aura -12% dmg taken)
	if target.team == sim.PLAYER and String(sim.guild_forge_branch.get("iron", "")) == "iron_phalanx":
		var allies: Array = sim.spatial_grid.query_radius(target.pos, 40.0, sim.PLAYER)
		for ally in allies:
			if ally.alive and String(ally.def.get("guild", "")) == "iron":
				final_amount *= 0.88
				break
	# Arcane forge Lv3 branch: arcane_aegis shield absorption
	if target.shield_hp > 0.0:
		if sim.elapsed > target.shield_expire:
			target.shield_hp = 0.0
		else:
			var absorbed := minf(target.shield_hp, final_amount)
			target.shield_hp -= absorbed
			final_amount -= absorbed
	target.hp -= final_amount
	sim.emit_event("unit_damaged", target.pos, {
		"target_id": target.id,
		"source_id": source_id,
		"amount": final_amount,
		"team": target.team,
		"source_def_id": source_def_id,
		"attack_type": incoming_attack,
		"is_charge": is_charge,
		"is_splash": is_splash,
		"target_def_id": target.def_id,
	})
	if source_id >= 0:
		target.last_attacker_id = source_id
		target.last_hit_time = sim.elapsed
		target.concealed = false
		target.ambush_ready = false
		target.reveal_until = sim.elapsed + sim.ambush_reveal_time
	# Iron forge Lv3 branch: iron_thorns (reflect 22% melee dmg on shield_wall iron units)
	if allow_reflect and src != null and src.alive and incoming_attack == "melee" and target.team == sim.PLAYER and target.has_ability("shield_wall") and String(target.def.get("guild", "")) == "iron" and String(sim.guild_forge_branch.get("iron", "")) == "iron_thorns":
		apply_damage(src, final_amount * 0.22, target.team, target.id, false, false, false)
	if target.hp <= 0.0:
		target.hp = 0.0
		target.alive = false
		if target.has_ability("blight_burst"):
			var blast_r := float(sim.data.get_balance("blight_burst_radius", 56.0))
			var blast_d := float(sim.data.get_balance("blight_burst_damage", 38.0))
			var victims: Array = sim.spatial_grid.query_radius(target.pos, blast_r, 1 - target.team)
			for v in victims:
				if v.alive and not v.is_structure:
					apply_damage(v, blast_d, target.team, target.id, false, true, false)
			sim.emit_event("blight_burst", target.pos, {"radius": blast_r, "damage": blast_d})
		if target.has_ability("drowned_mist_burst"):
			var dr_r := float(sim.data.get_balance("drowned_burst_radius", 64.0))
			var dr_d := float(sim.data.get_balance("drowned_burst_damage", 30.0))
			var chill_m := float(sim.data.get_balance("drowned_chill_mult", 0.72))
			var chill_dur := float(sim.data.get_balance("drowned_chill_duration", 3.5))
			var d_victims: Array = sim.spatial_grid.query_radius(target.pos, dr_r, 1 - target.team)
			for dv in d_victims:
				if dv.alive and not dv.is_structure:
					apply_damage(dv, dr_d, target.team, target.id, false, true, false)
					if dv.alive:
						dv.remove_modifiers_by_source("drowned_chill")
						dv.add_modifier(UnitModifier.new("drowned_chill", "speed", "mul", chill_m, sim.elapsed + chill_dur))
			sim.emit_event("drowned_burst", target.pos, {"radius": dr_r, "damage": dr_d})
		if target.has_ability("pact_altar"):
			var handled_by_feat := false
			if target.linked_econ_node_id != "" and sim.map_features != null:
				handled_by_feat = bool(sim.map_features.on_structure_destroyed(target))
			if not handled_by_feat and source_team == sim.PLAYER:
				var altar_gold := int(sim.data.get_balance("altar_destroy_gold", 90))
				if sim.economy_enabled:
					sim.gold += float(altar_gold)
				sim.fame += 1
				sim._set_message("", [], "外环伪契祭坛已碎！缴获黑账 +%d金 · 功勋 +1" % altar_gold, 4.0)
				sim.emit_event("altar_shattered", target.pos, {"gold": altar_gold, "fame": 1})
		if src != null and src.alive and src.team == sim.PLAYER and String(src.def.get("guild", "")) == "verdant" and String(sim.guild_forge_branch.get("verdant", "")) == "verdant_shadow":
			_trigger_verdant_shadow(src)
		sim.economy.on_unit_killed(target, source_team)
		sim.snapshot_builder.mark_stats_dirty()
		sim.emit_event("unit_killed", target.pos, {
			"target_id": target.id,
			"def_id": target.def_id,
			"team": target.team,
			"source_team": source_team,
			"is_target": target.is_target,
			"is_elite": target.is_elite,
		})


func check_base_arrival(u: SimUnit) -> void:
	var target_team := 1 - u.team
	var hit_radius := 22.0
	for base_id in sim.bases:
		var base = sim.bases[base_id]
		if base.team != target_team or not base.is_alive():
			continue
		if u.pos.distance_to(base.pos) > maxf(hit_radius, base.radius * 0.85):
			continue
		if u.team == sim.PLAYER and sim.defense_mode:
			u.at_base = true
			u.hold_position = true
			u.explicit_hold = true
			u.move_priority = false
			u.state = "hold"
			u.has_goal = false
			u.nav_path = PackedVector2Array()
			return
		var dmg: int = int(sim.data.get_balance("elite_base_damage", 2)) if (u.team == sim.ENEMY and u.is_elite) else int(sim.base_damage)
		base.take_damage(dmg)
		sim.sync_base_hp()
		sim.emit_event("base_hit", base.pos, {"base_id": base.id, "team": base.team, "damage": dmg, "hp": base.hp})
		if u.team == sim.ENEMY:
			sim.leaks_by_unit[u.def_id] = int(sim.leaks_by_unit.get(u.def_id, 0)) + 1
			sim.leaks_by_route[u.route_id] = int(sim.leaks_by_route.get(u.route_id, 0)) + 1
			if u.spawn_wave > 0:
				sim.leaks_by_wave[u.spawn_wave] = int(sim.leaks_by_wave.get(u.spawn_wave, 0)) + 1
			if u.is_target:
				sim.target_leaks += 1
			sim.snapshot_builder.mark_stats_dirty()
		u.alive = false
		return
