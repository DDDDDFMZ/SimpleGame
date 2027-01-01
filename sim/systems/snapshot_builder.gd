class_name SnapshotBuilder
extends RefCounted

## Tiered snapshot builder: high-frequency entity state is assembled every tick,
## while low-frequency catalog/guild/preview/map blocks are cached behind dirty flags.

var _sim_ref: WeakRef
var sim: RefCounted:
	get:
		return _sim_ref.get_ref() as RefCounted if _sim_ref != null else null
var _cached_catalog: Array = []
var _cached_guilds: Array = []
var _cached_guilds_gold: int = -1
var _cached_result_stats: Dictionary = {}
var _result_stats_dirty: bool = true
var catalog_builds: int = 0
var guild_builds: int = 0


func _init(p_sim: RefCounted) -> void:
	_sim_ref = weakref(p_sim)


func mark_stats_dirty() -> void:
	_result_stats_dirty = true


func build_catalog() -> Array:
	if not sim.economy.dirty_catalog and not _cached_catalog.is_empty():
		return _cached_catalog
	catalog_builds += 1
	var result: Array = []
	for def_id in sim.unit_order:
		if not sim.unit_defs.has(def_id):
			continue
		var base: Dictionary = sim.unit_defs[def_id]
		if bool(base.get("hidden", false)):
			continue
		var effective: Dictionary = sim.economy.effective_def(def_id)
		var guild_id := String(base.get("guild", ""))
		var tier_needed := int(base.get("relation_tier", 0))
		var attack_type := String(base.get("attack_type", ""))
		var row: Dictionary = sim.counter_matrix.get(attack_type, {})
		var good_vs: Array = []
		var weak_vs: Array = []
		for armor in ["light", "heavy"]:
			var mult := float(row.get(armor, 1.0))
			if mult > 1.0:
				good_vs.append(armor)
			elif mult < 1.0:
				weak_vs.append(armor)
		var unlocked: bool = sim.economy.unit_unlocked(def_id)
		var guild_short := String(sim.guild_defs.get(guild_id, {}).get("short_cn", sim.guild_defs.get(guild_id, {}).get("short", guild_id)))
		var requirement := "" if unlocked else "%s关系%d" % [guild_short, tier_needed]
		if not sim.economy.guild_is_unlocked(guild_id):
			requirement = "协会未开放"
		elif int(sim.guild_tier.get(guild_id, -1)) < 0:
			requirement = "需先建交"
		result.append({
			"id": def_id,
			"name": String(base.get("display_name_cn", base.get("display_name", def_id))),
			"guild": guild_id,
			"guild_name": guild_short,
			"role": String(base.get("role", "")),
			"tier": tier_needed,
			"cost": int(effective.get("cost", 0)),
			"pop": int(effective.get("pop", 1)),
			"hp": float(effective.get("hp", 0.0)),
			"dps": float(effective.get("damage", 0.0)) / maxf(0.1, float(effective.get("attack_interval", 1.0))),
			"range": float(effective.get("range", 0.0)),
			"attack_type": attack_type,
			"armor_type": String(base.get("armor_type", "")),
			"passive": String(base.get("passive", "")),
			"good_vs": good_vs,
			"weak_vs": weak_vs,
			"unlocked": unlocked,
			"guild_unlocked": sim.economy.guild_is_unlocked(guild_id),
			"requirement": requirement,
			"station_rank": int(sim.station_rank_by_id.get(def_id, 99)),
		})
	_cached_catalog = result
	sim.economy.dirty_catalog = false
	return _cached_catalog


func build_guilds() -> Array:
	var gold_int := int(floor(sim.gold))
	if not sim.economy.dirty_guilds and _cached_guilds_gold == gold_int and not _cached_guilds.is_empty():
		return _cached_guilds
	guild_builds += 1
	var result: Array = []
	for guild_id in sim.guild_order:
		if not sim.guild_defs.has(guild_id):
			continue
		var guild: Dictionary = sim.guild_defs[guild_id]
		var tiers: Array = guild.get("tiers", [])
		var tier := int(sim.guild_tier.get(guild_id, -1))
		var next_tier := tier + 1
		var next_cost := 0
		var next_cap := 0
		var next_units: Array = []
		var next_unit_names: Array = []
		var next_rank_gate := 0
		if next_tier < tiers.size():
			next_cost = int(tiers[next_tier].get("cost", 0))
			next_cap = int(tiers[next_tier].get("cap", 0))
			next_units = tiers[next_tier].get("units", [])
			next_rank_gate = int(tiers[next_tier].get("rank_gate", 0))
			for unit_id in next_units:
				var unit_def: Dictionary = sim.unit_defs.get(String(unit_id), {})
				next_unit_names.append(String(unit_def.get("display_name_cn", unit_def.get("display_name", unit_id))))
		var forge_levels: Array = guild.get("forge_levels", [])
		var forge_lv: int = sim.economy.forge_level(guild_id)
		var forge_gate := int(sim.data.get_balance("forge_rank_gate", 2))
		var forge_unlocked: bool = sim.economy.guild_is_unlocked(guild_id) and tier >= 0 and sim.rep_rank >= forge_gate
		var forge_next_cost := 0
		var forge_next_text := ""
		if forge_lv < forge_levels.size():
			var fl_row: Dictionary = forge_levels[forge_lv]
			forge_next_cost = int(fl_row.get("cost", 0))
			forge_next_text = String(fl_row.get("text_cn", ""))
		result.append({
			"id": guild_id,
			"name": String(guild.get("name_cn", guild.get("name", guild_id))),
			"short": String(guild.get("short_cn", guild.get("short", guild_id))),
			"unlocked": sim.economy.guild_is_unlocked(guild_id),
			"tier": tier,
			"max_tier": tiers.size() - 1,
			"next_cost": next_cost,
			"next_cap": next_cap,
			"next_units": next_units,
			"next_unit_names": next_unit_names,
			"rank_gate": next_rank_gate,
			"can_afford": sim.economy_enabled and next_tier < tiers.size() and sim.gold >= next_cost,
			"favor": int(sim.guild_favor.get(guild_id, 0)),
			"favor_level": sim.economy.favor_level(guild_id),
			"usage": int(sim.guild_usage.get(guild_id, 0)),
			"identity_cn": String(guild.get("identity_cn", "")),
			"t3_bonus_text_cn": String(guild.get("t3_bonus_text_cn", "")),
			"forge_name_cn": String(guild.get("forge_name_cn", "")),
			"forge_level": forge_lv,
			"forge_branch": sim.economy.forge_branch(guild_id),
			"forge_lv3_branches": (guild.get("lv3_branches", []) as Array).duplicate(true),
			"forge_max": forge_levels.size(),
			"forge_rank_gate": forge_gate,
			"forge_unlocked": forge_unlocked,
			"forge_next_cost": forge_next_cost,
			"forge_next_text": forge_next_text,
			"forge_can_afford": sim.economy_enabled and forge_unlocked and forge_lv < forge_levels.size() and sim.gold >= forge_next_cost,
		})
	_cached_guilds = result
	_cached_guilds_gold = gold_int
	sim.economy.dirty_guilds = false
	return _cached_guilds


func build_orders() -> Array:
	var out: Array = []
	var cd_mult := float(sim.economy.rank_bonus().get("order_cd_mult", 1.0)) * float(sim.endless_order_cd_mult)
	for order_id in ["field_heal", "march_drum", "signal_flare", "emergency_veteran"]:
		var od: Dictionary = sim.economy.order_def(order_id)
		if od.is_empty():
			continue
		var gate := int(od.get("rank_gate", 1))
		var cost: int = sim.economy.order_cost(order_id)
		var cd: float = sim.economy.order_cooldown(order_id)
		var unlocked: bool = sim.rep_rank >= gate
		out.append({
			"id": order_id,
			"name_cn": String(od.get("name_cn", order_id)),
			"rank_gate": gate,
			"unlocked": unlocked,
			"cost": cost,
			"cooldown": cd,
			"max_cooldown": float(od.get("cooldown", 20.0)) * cd_mult,
			"radius": float(od.get("radius", 0.0)),
			"duration": float(od.get("duration", 0.0)),
			"can_afford": unlocked and cd <= 0.0 and (not sim.economy_enabled or sim.gold >= cost),
			"targeting": "instant" if order_id == "emergency_veteran" else "world",
		})
	return out


func build_recruit_queue() -> Array:
	var out: Array = []
	for item in sim.recruit_queue:
		var def_id := String(item.get("def_id", ""))
		if not sim.unit_defs.has(def_id):
			continue
		var eff: Dictionary = sim.economy.effective_def(def_id)
		var base: Dictionary = sim.unit_defs[def_id]
		out.append({
			"id": int(item.get("id", 0)),
			"def_id": def_id,
			"name": String(base.get("display_name_cn", base.get("display_name", def_id))),
			"route_id": String(item.get("route_id", "")),
			"cost": int(eff.get("cost", 0)),
			"pop": int(eff.get("pop", 1)),
		})
	return out


func build_charter() -> Dictionary:
	var units_out: Array = []
	for def_id in sim.unit_order:
		if not sim.unit_defs.has(def_id):
			continue
		var def: Dictionary = sim.unit_defs[def_id]
		if String(def.get("charter_faction", "")) == "":
			continue
		if sim.patron_id == "" or String(def.get("charter_faction", "")) != sim.patron_id:
			continue
		var unlocked: bool = sim.patron_rank >= int(def.get("charter_rank", 1)) and sim.economy.charter_slots() > 0
		units_out.append({
			"id": String(def_id),
			"name": String(def.get("display_name_cn", def.get("display_name", def_id))),
			"role": String(def.get("role", "")),
			"cost": int(def.get("cost", 0)),
			"pop": int(def.get("pop", 1)),
			"unlocked": unlocked,
			"used": int(sim.charter_counts.get(String(def_id), 0)),
			"max": 1,
		})
	return {
		"patron_id": sim.patron_id,
		"patron_name": sim.patron_name,
		"rank": sim.patron_rank,
		"slots": sim.economy.charter_slots(),
		"used": sim.charter_used,
		"units": units_out,
	}


func build_result_stats() -> Dictionary:
	if not _result_stats_dirty and not sim.finished and not _cached_result_stats.is_empty():
		var copy := _cached_result_stats.duplicate()
		copy["gold_unspent"] = int(floor(sim.gold))
		return copy
	var final_comp := {}
	for u in sim.units:
		if u.alive and u.team == sim.PLAYER:
			final_comp[u.def_id] = int(final_comp.get(u.def_id, 0)) + 1
	var recruited := 0
	for guild_id in sim.guild_usage:
		recruited += int(sim.guild_usage[guild_id])
	var avg_unit_cost := float(sim.gold_spent_units) / float(maxi(1, recruited))
	_cached_result_stats = {
		"leaks_by_unit": sim.leaks_by_unit.duplicate(),
		"leaks_by_route": sim.leaks_by_route.duplicate(),
		"leaks_by_edge": sim.leaks_by_edge.duplicate(),
		"leaks_by_wave": sim.leaks_by_wave.duplicate(),
		"target_total": sim.target_total,
		"target_kills": sim.target_kills,
		"target_leaks": sim.target_leaks,
		"units_lost": sim.player_units_lost,
		"units_recruited": recruited,
		"avg_unit_cost": avg_unit_cost,
		"gold_spent_units": sim.gold_spent_units,
		"gold_spent_guilds": sim.gold_spent_guilds,
		"gold_spent_promote": sim.gold_spent_promote,
		"gold_spent_forge": sim.gold_spent_forge,
		"gold_spent_orders": sim.gold_spent_orders,
		"gold_refunded_dismiss": sim.gold_refunded_dismiss,
		"gold_unspent": int(floor(sim.gold)),
		"final_comp": final_comp,
	}
	_result_stats_dirty = false
	return _cached_result_stats


func build_routes() -> Array:
	var result: Array = []
	for spawn_data in sim.player_spawns:
		var route_id := String(spawn_data.get("id", ""))
		var used := 0
		for u in sim.units:
			if u.alive and u.team == sim.PLAYER and u.route_id == route_id:
				used += 1
		var rally: Dictionary = sim.rallies.get(route_id, {})
		var pos: Vector2 = spawn_data.get("pos", Vector2.ZERO)
		var rally_pos: Vector2 = rally.get("pos", sim.map_data.spawn_rally(route_id))
		result.append({
			"id": route_id,
			"name": String(spawn_data.get("name_cn", spawn_data.get("name", route_id))),
			"pos": [pos.x, pos.y],
			"used": used,
			"rally": {
				"pos": [rally_pos.x, rally_pos.y],
				"custom": bool(rally.get("custom", false)),
			},
		})
	return result


func build_squads() -> Array:
	var result: Array = []
	for squad_id in sim.squads:
		var squad: Variant = sim.squads[squad_id]
		var is_dict := squad is Dictionary
		var leader_id := int(squad.get("leader_id", -1)) if is_dict else int(squad.leader_id)
		var leader: SimUnit = sim._unit_by_id(leader_id)
		var target_pos: Vector2 = squad.get("target_pos", Vector2.ZERO) if is_dict else squad.target_pos
		var members: Array = squad.get("member_ids", []) if is_dict else squad.member_ids
		result.append({
			"id": int(squad_id),
			"route_id": String(squad.get("route_id", "")) if is_dict else String(squad.route_id),
			"leader_id": leader_id,
			"leader_name": String(leader.def.get("display_name_cn", leader.def_id)) if leader != null else "",
			"member_count": members.size(),
			"speed_cap": float(squad.get("speed_cap", 0.0)) if is_dict else float(squad.speed_cap),
			"effective_cap": float(squad.get("effective_cap", 0.0)) if is_dict else float(squad.effective_cap),
			"spacing": float(squad.get("spacing", sim.station_spacing)) if is_dict else float(squad.spacing),
			"state": String(squad.get("state", "")) if is_dict else String(squad.state),
			"mode": sim.formation_mode,
			"cols": int(squad.get("cols", 1)) if is_dict else int(squad.cols),
			"rows": int(squad.get("rows", 1)) if is_dict else int(squad.rows),
			"member_ids": members.duplicate(),
			"target_pos": [target_pos.x, target_pos.y],
			"move_priority": bool(squad.get("move_priority", true)) if is_dict else bool(squad.move_priority),
			"arrived": bool(squad.get("arrived", false)) if is_dict else bool(squad.arrived),
		})
	return result


func build_bases() -> Array:
	var out: Array = []
	for base_id in sim.bases:
		out.append(sim.bases[base_id].to_dict())
	return out


func build_units() -> Array:
	var unit_data: Array = []
	for u in sim.units:
		if not u.alive:
			continue
		var unit_guild := String(u.def.get("guild", ""))
		var guild_def: Dictionary = sim.guild_defs.get(unit_guild, {})
		var guild_name := String(guild_def.get("short_cn", guild_def.get("short", unit_guild)))
		var squad: Variant = sim.squads.get(u.squad_id, null)
		var is_leader := false
		if squad != null:
			is_leader = (int(squad.get("leader_id", -1)) if squad is Dictionary else int(squad.leader_id)) == u.id
		unit_data.append({
			"id": u.id,
			"team": u.team,
			"pos": [u.pos.x, u.pos.y],
			"x": u.pos.x,
			"y": u.pos.y,
			"body_width": u.body_width,
			"body_height": u.body_height,
			"route_id": u.route_id,
			"station_rank": u.station_rank,
			"squad_id": u.squad_id,
			"squad_rank": u.squad_rank,
			"squad_state": u.squad_state,
			"squad_speed_cap": u.move_speed_cap if u.squad_id >= 0 else 0.0,
			"move_priority": u.move_priority,
			"cluster_id": u.cluster_id,
			"is_leader": is_leader,
			"hp": u.hp,
			"max_hp": u.max_hp,
			"def_id": u.def_id,
			"name": String(u.def.get("display_name_cn", u.def.get("display_name", u.def_id))),
			"guild": unit_guild,
			"guild_name": guild_name,
			"role": String(u.def.get("role", "")),
			"attack_type": u.attack_type,
			"armor_type": u.armor_type,
			"state": u.state,
			"target_id": u.target_id,
			"is_elite": u.is_elite,
			"is_target": u.is_target,
			"manual_order": u.manual_order,
			"hold_position": u.hold_position,
			"explicit_hold": u.explicit_hold,
			"facing_left": u.facing_left,
			"at_base": u.at_base,
			"station_slot": u.station_slot,
			"terrain_char": u.terrain_char,
			"terrain_name": String(sim.map_data.terrain_def_at_world(u.pos).get("name_cn", "")),
			"concealed": u.concealed,
			"ambush_ready": u.ambush_ready,
			"group_arrived": u.group_arrived,
			"slot_row": u.slot_row,
			"slot_col": u.slot_col,
			"slot_index": u.slot_index,
			"paid_cost": u.paid_cost,
			"dismiss_refund": sim.economy.preview_dismiss_refund(u) if u.team == sim.PLAYER else 0,
			"is_special": sim.economy.is_special_unit(u) if u.team == sim.PLAYER else false,
		})
	return unit_data


func build_projectiles() -> Array:
	var projectile_data: Array = []
	for p in sim.projectiles:
		projectile_data.append({
			"id": p.id,
			"team": p.team,
			"pos": [p.pos.x, p.pos.y],
			"target_id": p.target_id,
			"attack_type": p.attack_type,
			"source_passive": p.source_passive,
			"source_id": p.source_id,
		})
	return projectile_data


func build_events() -> Array:
	var out: Array = []
	for ev in sim.events:
		out.append(ev.to_dict())
	return out


func build_dynamic() -> Dictionary:
	return {
		"tick": sim.tick_count,
		"elapsed": sim.elapsed,
		"base_hp": sim.base_hp.duplicate(),
		"bases": build_bases(),
		"units": build_units(),
		"projectiles": build_projectiles(),
		"squads": build_squads(),
		"events": build_events(),
		"finished": sim.finished,
		"winner": sim.winner,
		"gold": int(floor(sim.gold)),
		"pop_used": sim.get_pop_used(),
		"pop_max": sim.pop_max,
		"message": sim.wave_message,
		"message_code": sim.wave_message_code,
		"message_args": sim.wave_message_args.duplicate(),
		"error": sim.last_error,
		"error_code": sim.last_error_code,
		"error_args": sim.last_error_args.duplicate(),
	}


func build_full() -> Dictionary:
	var cooldowns_out: Dictionary = {}
	for route_id in sim.spawn_cd:
		cooldowns_out[route_id] = sim.spawn_cd[route_id].duplicate()
	var dyn := build_dynamic()
	dyn.merge({
		"origin_id": sim.origin_id,
		"origin_name": sim.origin_name,
		"origin_guild": sim.origin_guild,
		"patron_id": sim.patron_id,
		"patron_name": sim.patron_name,
		"patron_rank": sim.patron_rank,
		"patron_gold_bonus": sim.patron_gold_bonus,
		"patron_pop_bonus": sim.patron_pop_bonus,
		"contract_term": sim.contract_term,
		"contract_text": sim.contract_text,
		"contract_gold_bonus": sim.contract_gold_bonus,
		"contract_pop_bonus": sim.contract_pop_bonus,
		"contract_cost_mult": sim.contract_cost_mult,
		"charter": build_charter(),
		"base_hp_max": sim.base_hp_max,
		"base_damage": sim.base_damage,
		"base_nodes": sim.base_nodes.duplicate(),
		"stars": sim.get_stars(),
		"world_width": sim.world_width,
		"world_height": sim.world_height,
		"player_base_x": sim.map_data.base_x(sim.PLAYER),
		"player_base_y": sim.map_data.base_y(sim.PLAYER),
		"enemy_base_x": sim.map_data.base_x(sim.ENEMY),
		"enemy_base_y": sim.map_data.base_y(sim.ENEMY),
		"player_base_name": sim.map_data.base_name(sim.PLAYER),
		"enemy_base_name": sim.map_data.base_name(sim.ENEMY),
		"map": sim.map_snapshot,
		"routes": build_routes(),
		"station_order": sim.station_order.duplicate(),
		"formation_mode": sim.formation_mode,
		"favor_hp_per_level": float(sim.data.get_balance("favor_level_hp_damage", 0.02)),
		"favor_cost_per_level": float(sim.data.get_balance("favor_level_cost", 0.01)),
		"enemy_spawns": sim.enemy_spawns.duplicate(true),
		"level_name": String(sim.level.get("name_cn", sim.level.get("name", "沙盒"))),
		"contract": int(sim.level.get("contract", 0)),
		"brief": String(sim.level.get("brief", "")),
		"gold_exact": sim.gold,
		"stipend": sim.economy.effective_stipend(),
		"income": sim.economy.effective_stipend(),
		"fame": sim.fame,
		"target_kills": sim.target_kills,
		"target_total": sim.target_total,
		"next_wave_preview": sim.wave_spawner.next_wave_preview(),
		"result_stats": build_result_stats(),
		"rep_rank": sim.rep_rank,
		"max_rank": sim.promo_kills.size(),
		"promo_kills": int(sim.promo_kills[sim.rep_rank]) if sim.rep_rank < sim.promo_kills.size() else 0,
		"promo_cost": int(sim.promo_cost[sim.rep_rank]) if sim.rep_rank < sim.promo_cost.size() else 0,
		"promo_ready": sim.rep_rank < sim.promo_kills.size() and sim.fame >= int(sim.promo_kills[sim.rep_rank]) and (not sim.economy_enabled or sim.gold >= int(sim.promo_cost[sim.rep_rank])),
		"rank_bonus": sim.economy.rank_bonus(),
		"forge_levels": sim.guild_forge_level.duplicate(),
		"forge_branches": sim.guild_forge_branch.duplicate(),
		"early_call": sim.wave_spawner.can_call_wave_early(),
		"early_calls": sim.early_calls,
		"econ_nodes": sim.map_features.build_snapshot() if sim.map_features != null else [],
		"tide_state": sim.map_features.build_tide_snapshot() if sim.map_features != null else {"enabled": false, "phase": "low", "timer": 0.0, "cycle_count": 0},
		"econ_bonus_gold": int(floor(sim.econ_bonus_gold)),
		"hero_level": sim.hero_level,
		"hero_gold_bonus": sim.hero_gold_bonus,
		"hero_order_discount_pct": int(round((1.0 - sim.hero_order_cost_mult) * 100.0)),
		"pending_endless_choices": sim.pending_endless_choices.duplicate(true),
		"active_endless_pacts": sim.active_endless_pacts.duplicate(true),
		"orders": build_orders(),
		"catalog": build_catalog(),
		"guilds": build_guilds(),
		"guild_usage": sim.guild_usage.duplicate(),
		"cooldowns": cooldowns_out,
		"recruit_queue": build_recruit_queue(),
		"recruit_queue_status": sim.economy.recruit_queue_head_status(),
		"wave_index": sim.endless_wave if sim.endless_mode else sim.next_wave_index,
		"wave_count": 0 if sim.endless_mode else sim.wave_count,
		"next_wave_in": sim.endless_timer if sim.endless_mode else sim.wave_spawner.next_wave_in(),
		"kills": sim.kills,
		"score": (sim.endless_wave * 100 + sim.kills * 10 + int(sim.base_hp[sim.PLAYER]) * 50) if sim.endless_mode else 0,
		"mode": "endless" if sim.endless_mode else ("defense" if sim.defense_mode else "debug"),
	})
	return dyn
