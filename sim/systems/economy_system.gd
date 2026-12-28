class_name EconomySystem
extends RefCounted

## Owns gold, population cap, guild relation tiers/favor, reputation rank,
## faction patron bonuses, contracts, support slots, and unit recruitment costs.

var _sim_ref: WeakRef
var sim: RefCounted:
	get:
		return _sim_ref.get_ref() as RefCounted if _sim_ref != null else null
var dirty_catalog: bool = true
var dirty_guilds: bool = true


func _init(p_sim: RefCounted) -> void:
	_sim_ref = weakref(p_sim)


func mark_dirty() -> void:
	dirty_catalog = true
	dirty_guilds = true


func guild_is_unlocked(guild_id: String) -> bool:
	if not sim.guild_defs.has(guild_id):
		return false
	if not sim.level_available_guilds.has(guild_id):
		return false
	if sim.origin_guild != "" and guild_id == sim.origin_guild:
		return true
	if sim.meta_unlocked_guilds.is_empty():
		return true
	return sim.meta_unlocked_guilds.has(guild_id)


func unit_unlocked(def_id: String) -> bool:
	if not sim.unit_defs.has(def_id):
		return false
	var def: Dictionary = sim.unit_defs[def_id]
	if not bool(def.get("recruitable", true)):
		return false
	var guild_id := String(def.get("guild", ""))
	if not guild_is_unlocked(guild_id):
		return false
	return int(sim.guild_tier.get(guild_id, -1)) >= int(def.get("relation_tier", 0))


func favor_level(guild_id: String) -> int:
	var points := int(sim.guild_favor.get(guild_id, 0))
	var raw: Variant = sim.data.get_balance("favor_level_thresholds", [])
	if not (raw is Array):
		return 0
	var level := 0
	for threshold in raw:
		if points >= int(threshold):
			level += 1
	return level


func effective_def(def_id: String) -> Dictionary:
	var d: Dictionary = sim.unit_defs[def_id].duplicate(true)
	var guild_id := String(d.get("guild", ""))
	var f_level := favor_level(guild_id)
	if f_level > 0:
		var stat_per_level := float(sim.data.get_balance("favor_level_hp_damage", 0.02))
		var cost_per_level := float(sim.data.get_balance("favor_level_cost", 0.01))
		var stat_mult := 1.0 + stat_per_level * f_level
		var cost_mult := maxf(0.5, 1.0 - cost_per_level * f_level)
		d["hp"] = float(d.get("hp", 100.0)) * stat_mult
		d["damage"] = float(d.get("damage", 10.0)) * stat_mult
		d["cost"] = int(round(float(d.get("cost", 0)) * cost_mult))
	if int(sim.guild_tier.get(guild_id, -1)) >= 3 and sim.guild_defs.has(guild_id):
		var bonus: Dictionary = sim.guild_defs[guild_id].get("t3_bonus", {})
		d["hp"] = float(d.get("hp", 100.0)) * float(bonus.get("hp_mult", 1.0))
		d["damage"] = float(d.get("damage", 10.0)) * float(bonus.get("damage_mult", 1.0))
		d["range"] = float(d.get("range", 0.0)) * float(bonus.get("range_mult", 1.0))
		d["heal_amount"] = float(d.get("heal_amount", 0.0)) * float(bonus.get("heal_mult", 1.0))
	if sim.contract_cost_mult != 1.0:
		d["cost"] = int(round(float(d.get("cost", 0)) * sim.contract_cost_mult))
	return d


func recompute_cap() -> void:
	var base_pop := int(sim.data.get_balance("base_pop", 8))
	var pop_per_rank := int(sim.data.get_balance("pop_per_rank", 2))
	sim.pop_max = base_pop + sim.rep_rank * pop_per_rank + sim.patron_pop_bonus + sim.contract_pop_bonus
	for guild_id in sim.guild_order:
		var tier := int(sim.guild_tier.get(guild_id, -1))
		if tier < 0 or not sim.guild_defs.has(guild_id):
			continue
		var tiers: Array = sim.guild_defs[guild_id].get("tiers", [])
		for i in range(mini(tier + 1, tiers.size())):
			sim.pop_max += int(tiers[i].get("cap", 0))


func apply_guild_action(guild_id: String) -> void:
	if not guild_is_unlocked(guild_id):
		sim._error_code("ERR_GUILD_LOCKED", [], "协会尚未解锁")
		return
	var guild: Dictionary = sim.guild_defs[guild_id]
	var tiers: Array = guild.get("tiers", [])
	var next_tier := int(sim.guild_tier.get(guild_id, -1)) + 1
	if next_tier >= tiers.size():
		sim._error_code("ERR_GUILD_MAX", [], "协会已达最高等级")
		return
	var tier: Dictionary = tiers[next_tier]
	var rank_gate := int(tier.get("rank_gate", 0))
	if sim.rep_rank < rank_gate:
		sim._error_code("ERR_NEED_RANK", [rank_gate], "需要声望等级 %d" % rank_gate)
		return
	var cost := int(tier.get("cost", 0))
	if sim.economy_enabled and sim.gold < cost:
		sim._error_code("ERR_NO_GOLD", [], "金币不足")
		return
	if sim.economy_enabled:
		sim.gold -= cost
		sim.gold_spent_guilds += cost
	sim.guild_tier[guild_id] = next_tier
	recompute_cap()
	mark_dirty()
	sim.emit_event("guild_upgraded", Vector2.ZERO, {
		"guild_id": guild_id,
		"tier": next_tier,
		"is_contact": next_tier == 0,
	})


func apply_promote() -> void:
	if sim.rep_rank >= sim.promo_kills.size():
		sim._error_code("ERR_RANK_MAX", [], "声望已达最高等级")
		return
	var needed := int(sim.promo_kills[sim.rep_rank])
	var cost := int(sim.promo_cost[sim.rep_rank])
	if sim.fame < needed:
		sim._error_code("ERR_NEED_FAME", [needed], "需要击杀 %d 个悬赏目标" % needed)
		return
	if sim.economy_enabled and sim.gold < cost:
		sim._error_code("ERR_NO_GOLD", [], "金币不足")
		return
	if sim.economy_enabled:
		sim.gold -= cost
		sim.gold_spent_promote += cost
	sim.rep_rank += 1
	recompute_cap()
	mark_dirty()
	sim._set_message("MSG_PROMOTED", [sim.rep_rank], "声望提升至 %d 级" % sim.rep_rank, 2.0)
	sim.emit_event("promoted", Vector2.ZERO, {"rank": sim.rep_rank})


func charter_slots() -> int:
	if sim.patron_id == "" or sim.patron_rank <= 0:
		return 0
	if sim.patron_support_slots >= 0:
		return sim.patron_support_slots
	return 2 if sim.patron_rank >= 2 else 1


func apply_charter_spawn(def_id: String, route: Variant) -> void:
	if sim.patron_id == "" or charter_slots() <= 0:
		sim._error_code("ERR_NO_SUPPORT_SLOT", [], "当前没有支援位")
		return
	if not sim.unit_defs.has(def_id):
		sim._error_code("ERR_UNKNOWN_UNIT", [], "未知支援单位")
		return
	var def: Dictionary = sim.unit_defs[def_id]
	if String(def.get("charter_faction", "")) != sim.patron_id:
		sim._error_code("ERR_SUPPORT_WRONG_FACTION", [], "该支援单位不属于当前委托方")
		return
	if sim.patron_rank < int(def.get("charter_rank", 1)):
		sim._error_code("ERR_SUPPORT_TRUST", [], "委托方信任不足")
		return
	if sim.charter_used >= charter_slots():
		sim._error_code("ERR_SUPPORT_FULL", [], "支援位已满")
		return
	if int(sim.charter_counts.get(def_id, 0)) >= 1:
		sim._error_code("ERR_SUPPORT_USED", [], "该支援单位已出场")
		return
	if not sim._spawn_unit(sim.PLAYER, route, def_id, false, false, 0, false, true):
		return
	sim.charter_used += 1
	sim.charter_counts[def_id] = int(sim.charter_counts.get(def_id, 0)) + 1
	var unit_name := String(def.get("display_name_cn", def_id))
	sim._set_message("MSG_SUPPORT_SUMMONED", [unit_name], "支援单位：%s" % unit_name, 2.0)
	sim.emit_event("charter_spawned", Vector2.ZERO, {
		"faction_id": sim.patron_id,
		"def_id": def_id,
		"used": sim.charter_used,
	})


func update_cooldowns(dt: float) -> void:
	for route_id in sim.spawn_cd:
		var cooldowns: Dictionary = sim.spawn_cd[route_id]
		for def_id in cooldowns.keys():
			var remaining := float(cooldowns[def_id]) - dt
			if remaining <= 0.0:
				cooldowns.erase(def_id)
			else:
				cooldowns[def_id] = remaining


func on_unit_killed(target: SimUnit, source_team: int) -> void:
	if target.team == sim.ENEMY and source_team == sim.PLAYER:
		sim.kills += 1
	if target.team == sim.PLAYER:
		sim.player_units_lost += 1
	if not sim.economy_enabled:
		return
	if target.team == sim.ENEMY and source_team == sim.PLAYER:
		var cost := float(target.def.get("cost", 0))
		var ratio := float(sim.data.get_balance("elite_bounty_ratio", 0.3)) if target.is_elite else float(sim.data.get_balance("bounty_ratio", 0.2))
		sim.gold += maxf(1.0, cost * ratio)
		if target.is_target:
			sim.fame += 1
			sim.target_kills += 1
			sim.gold += float(sim.data.get_balance("target_gold", 15.0))
