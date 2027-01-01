class_name EconomySystem
extends RefCounted

## Owns gold, population cap, guild relation tiers/favor, guild armory forging,
## reputation rank milestones, paid tactical orders, unit dismissal/rotation,
## faction patron bonuses, contracts, support slots, and recruitment costs.

const UnitModifierScript := preload("res://sim/models/unit_modifier.gd")

const NEUTRAL_RANK_BONUS := {
	"rank": 0,
	"stipend_bonus": 0.0,
	"bounty_mult": 1.0,
	"hp_mult": 1.0,
	"damage_mult": 1.0,
	"order_cd_mult": 1.0,
	"unlock_orders": false,
	"unlock_forge": false,
	"unlock_ultimate_order": false,
	"free_veteran": false,
}

const NEUTRAL_FORGE_BONUS := {
	"hp_mult": 1.0,
	"damage_mult": 1.0,
	"range_mult": 1.0,
	"heal_mult": 1.0,
	"cost_mult": 1.0,
}

const ORDER_IDS := ["field_heal", "march_drum", "signal_flare", "emergency_veteran"]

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


func rank_bonus(rank: int = -1) -> Dictionary:
	var target_rank: int = sim.rep_rank if rank < 0 else rank
	if target_rank <= 0:
		return NEUTRAL_RANK_BONUS.duplicate()
	var raw: Variant = sim.data.get_balance("rank_bonuses", [])
	if raw is Array:
		for item in raw:
			if typeof(item) == TYPE_DICTIONARY and int(item.get("rank", -1)) == target_rank:
				var out := NEUTRAL_RANK_BONUS.duplicate()
				for k in item:
					out[k] = item[k]
				return out
	return NEUTRAL_RANK_BONUS.duplicate()


func effective_stipend() -> float:
	var feat_bonus := float(sim.map_features.stipend_bonus()) if sim.map_features != null else 0.0
	return sim.stipend + float(rank_bonus().get("stipend_bonus", 0.0)) + float(sim.endless_stipend_bonus) + feat_bonus


func forge_level(guild_id: String) -> int:
	return int(sim.guild_forge_level.get(guild_id, 0))


func forge_branch(guild_id: String) -> String:
	return String(sim.guild_forge_branch.get(guild_id, ""))


func forge_bonus(guild_id: String, level: int = -1) -> Dictionary:
	var lv: int = forge_level(guild_id) if level < 0 else level
	if lv <= 0 or not sim.guild_defs.has(guild_id):
		return NEUTRAL_FORGE_BONUS.duplicate()
	var levels: Array = sim.guild_defs[guild_id].get("forge_levels", [])
	if levels.is_empty():
		return NEUTRAL_FORGE_BONUS.duplicate()
	var idx := clampi(lv - 1, 0, levels.size() - 1)
	var row: Dictionary = levels[idx]
	return {
		"hp_mult": float(row.get("hp_mult", 1.0)),
		"damage_mult": float(row.get("damage_mult", 1.0)),
		"range_mult": float(row.get("range_mult", 1.0)),
		"heal_mult": float(row.get("heal_mult", 1.0)),
		"cost_mult": float(row.get("cost_mult", 1.0)),
	}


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
	var base_cost := float(d.get("cost", 0))
	var stat_cap := float(sim.data.get_balance("stat_mult_cap", 1.38))
	var total_cost_mult := 1.0

	# Additive stacking across favor / guild T3 / reputation rank / forge layers
	var hp_add := 0.0
	var dmg_add := 0.0
	var rng_add := 0.0
	var heal_add := 0.0

	# 1. Guild favor bonus
	var f_level := favor_level(guild_id)
	if f_level > 0:
		var stat_per_level := float(sim.data.get_balance("favor_level_hp_damage", 0.02))
		var cost_per_level := float(sim.data.get_balance("favor_level_cost", 0.01))
		hp_add += stat_per_level * f_level
		dmg_add += stat_per_level * f_level
		total_cost_mult *= maxf(0.5, 1.0 - cost_per_level * f_level)

	# 2. Guild T3 bonus
	if int(sim.guild_tier.get(guild_id, -1)) >= 3 and sim.guild_defs.has(guild_id):
		var bonus: Dictionary = sim.guild_defs[guild_id].get("t3_bonus", {})
		hp_add += float(bonus.get("hp_mult", 1.0)) - 1.0
		dmg_add += float(bonus.get("damage_mult", 1.0)) - 1.0
		rng_add += float(bonus.get("range_mult", 1.0)) - 1.0
		heal_add += float(bonus.get("heal_mult", 1.0)) - 1.0

	# 3. Reputation rank bonus (applies globally to all player units)
	var rb := rank_bonus()
	hp_add += float(rb.get("hp_mult", 1.0)) - 1.0
	dmg_add += float(rb.get("damage_mult", 1.0)) - 1.0

	# 4. Guild Armory Forge bonus
	if guild_id != "" and forge_level(guild_id) > 0:
		var fb := forge_bonus(guild_id)
		hp_add += float(fb.get("hp_mult", 1.0)) - 1.0
		dmg_add += float(fb.get("damage_mult", 1.0)) - 1.0
		rng_add += float(fb.get("range_mult", 1.0)) - 1.0
		heal_add += float(fb.get("heal_mult", 1.0)) - 1.0
		total_cost_mult *= float(fb.get("cost_mult", 1.0))

	d["hp"] = float(d.get("hp", 100.0)) * minf(stat_cap, 1.0 + hp_add)
	d["damage"] = float(d.get("damage", 10.0)) * minf(stat_cap, 1.0 + dmg_add)
	d["range"] = float(d.get("range", 0.0)) * minf(stat_cap, 1.0 + rng_add)
	d["heal_amount"] = float(d.get("heal_amount", 0.0)) * minf(stat_cap, 1.0 + heal_add)

	# 5. Contract, endless pact & econ-node warehouse cost multipliers
	if sim.contract_cost_mult != 1.0:
		total_cost_mult *= sim.contract_cost_mult
	if sim.endless_cost_mult != 1.0:
		total_cost_mult *= sim.endless_cost_mult
	if sim.map_features != null:
		total_cost_mult *= float(sim.map_features.recruit_cost_mult())

	if base_cost > 0.0:
		d["cost"] = int(round(base_cost * maxf(0.5, total_cost_mult)))
	else:
		d["cost"] = 0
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


func _rescale_player_units(old_defs: Dictionary, guild_filter: String = "") -> void:
	for u in sim.units:
		if not u.alive or u.team != sim.PLAYER:
			continue
		if guild_filter != "" and String(u.def.get("guild", "")) != guild_filter:
			continue
		if not old_defs.has(u.def_id):
			continue
		var old_d: Dictionary = old_defs[u.def_id]
		var new_d := effective_def(u.def_id)
		var hp_ratio := float(new_d.get("hp", 1.0)) / maxf(0.01, float(old_d.get("hp", 1.0)))
		var dmg_ratio := float(new_d.get("damage", 1.0)) / maxf(0.01, float(old_d.get("damage", 1.0)))
		var rng_ratio := float(new_d.get("range", 0.0)) / maxf(0.01, float(old_d.get("range", 0.0))) if float(old_d.get("range", 0.0)) > 0.0 else 1.0
		var heal_ratio := float(new_d.get("heal_amount", 0.0)) / maxf(0.01, float(old_d.get("heal_amount", 0.0))) if float(old_d.get("heal_amount", 0.0)) > 0.0 else 1.0
		var cur_pct := clampf(u.hp / maxf(1.0, u.max_hp), 0.0, 1.0)
		u.max_hp *= hp_ratio
		u.hp = maxf(1.0, u.max_hp * cur_pct) if u.hp > 0.0 else 0.0
		u.damage *= dmg_ratio
		u.attack_range *= rng_ratio
		u.heal_amount *= heal_ratio


func _snapshot_player_defs() -> Dictionary:
	var out: Dictionary = {}
	for u in sim.units:
		if u.alive and u.team == sim.PLAYER and not out.has(u.def_id):
			out[u.def_id] = effective_def(u.def_id)
	return out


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
	var old_defs := _snapshot_player_defs()
	if sim.economy_enabled:
		sim.gold -= cost
		sim.gold_spent_promote += cost
	sim.rep_rank += 1
	recompute_cap()
	_rescale_player_units(old_defs)
	var new_rb := rank_bonus(sim.rep_rank)
	var spawned_free_vet := false
	if bool(new_rb.get("free_veteran", false)) and not sim.player_spawns.is_empty():
		var spawn_id := String(sim.player_spawns[0].get("id", ""))
		if spawn_id != "" and sim.unit_defs.has("emergency_veteran"):
			spawned_free_vet = sim._spawn_unit(sim.PLAYER, spawn_id, "emergency_veteran", false, false, 0, true, false)
	mark_dirty()
	sim.snapshot_builder.mark_stats_dirty()
	var msg := "声望 R%d！" % sim.rep_rank
	if sim.rep_rank == 1:
		msg = "声望 R1！已解锁：战术令 · 协会 T2 · 津贴 +0.5/秒"
	elif sim.rep_rank == 2:
		msg = "声望 R2！已解锁：军械锻造 · 协会 T3 · 赏金 +20% · 全军 +5%"
	elif sim.rep_rank == 3:
		msg = "声望 R3！已解锁：紧急老兵征召 · 冷却 -20% · 全军 +10% · 老兵归队！"
	sim._set_message("MSG_PROMOTED" if sim.rep_rank > 3 else "", [sim.rep_rank], msg, 3.0)
	sim.emit_event("promoted", Vector2.ZERO, {
		"rank": sim.rep_rank,
		"free_veteran": spawned_free_vet,
	})


func apply_forge(guild_id: String, branch_id: String = "") -> void:
	if not guild_is_unlocked(guild_id) or int(sim.guild_tier.get(guild_id, -1)) < 0:
		sim._error_code("ERR_GUILD_LOCKED", [], "需先与协会建交")
		return
	var gate := int(sim.data.get_balance("forge_rank_gate", 2))
	if sim.rep_rank < gate:
		sim._error_code("ERR_FORGE_LOCKED", [gate], "需要声望 R%d 解锁军械锻造" % gate)
		return
	var guild: Dictionary = sim.guild_defs[guild_id]
	var levels: Array = guild.get("forge_levels", [])
	var cur_lv := forge_level(guild_id)
	if cur_lv >= levels.size():
		sim._error_code("ERR_FORGE_MAX", [], "军械锻造已达满级")
		return
	var next_row: Dictionary = levels[cur_lv]
	var cost := int(next_row.get("cost", 0))
	if sim.economy_enabled and sim.gold < cost:
		sim._error_code("ERR_NO_GOLD", [], "金币不足")
		return
	var old_defs := _snapshot_player_defs()
	if sim.economy_enabled:
		sim.gold -= cost
		sim.gold_spent_forge += cost
	var new_lv := cur_lv + 1
	sim.guild_forge_level[guild_id] = new_lv
	var chosen_branch := ""
	if new_lv >= 3:
		var branches: Array = guild.get("lv3_branches", [])
		if branch_id != "":
			for b in branches:
				if String(b.get("id", "")) == branch_id:
					chosen_branch = branch_id
					break
		if chosen_branch == "" and not branches.is_empty():
			chosen_branch = String(branches[0].get("id", ""))
		sim.guild_forge_branch[guild_id] = chosen_branch
	_rescale_player_units(old_defs, guild_id)
	mark_dirty()
	sim.snapshot_builder.mark_stats_dirty()
	var forge_name := String(guild.get("forge_name_cn", guild.get("name_cn", guild_id)))
	var b_suffix := ""
	if chosen_branch != "":
		for b in guild.get("lv3_branches", []):
			if String(b.get("id", "")) == chosen_branch:
				b_suffix = " · %s" % String(b.get("name_cn", chosen_branch))
				break
	sim._set_message("MSG_FORGED" if b_suffix == "" else "", [forge_name, new_lv], "%s 升至 Lv.%d%s" % [forge_name, new_lv, b_suffix], 2.5)
	sim.emit_event("forge_upgraded", Vector2.ZERO, {
		"guild_id": guild_id,
		"level": new_lv,
		"branch_id": chosen_branch,
		"cost": cost,
	})


func order_def(order_id: String) -> Dictionary:
	var all_orders: Variant = sim.data.get_balance("tactical_orders", {})
	if typeof(all_orders) == TYPE_DICTIONARY and (all_orders as Dictionary).has(order_id):
		return (all_orders as Dictionary)[order_id]
	return {}


func order_cost(order_id: String) -> int:
	var od := order_def(order_id)
	if od.is_empty():
		return 0
	var base := int(od.get("cost", 0))
	var step := int(od.get("cost_step", 0))
	var cap := int(od.get("cost_cap", 0))
	var uses := int(sim.order_uses.get(order_id, 0))
	var total := base + step * uses
	if cap > 0:
		total = mini(total, cap)
	if sim.hero_order_cost_mult < 0.999 and total > 0:
		total = maxi(10, int(round(float(total) * sim.hero_order_cost_mult)))
	return total


func order_cooldown(order_id: String) -> float:
	return maxf(0.0, float(sim.order_cooldowns.get(order_id, 0.0)))


func apply_order(order_id: String, world_pos: Vector2, route: Variant = 0) -> void:
	var od := order_def(order_id)
	if od.is_empty():
		sim._error_code("ERR_ORDER_UNKNOWN", [], "未知战术令")
		return
	var gate := int(od.get("rank_gate", 1))
	if sim.rep_rank < gate:
		sim._error_code("ERR_ORDER_LOCKED", [gate], "需要声望 R%d 解锁" % gate)
		return
	var cd_rem := order_cooldown(order_id)
	if cd_rem > 0.0:
		sim._error_code("ERR_ORDER_COOLDOWN", [int(ceilf(cd_rem))], "战术令冷却中 (%ds)" % int(ceilf(cd_rem)))
		return
	var cost := order_cost(order_id)
	if sim.economy_enabled and sim.gold < cost:
		sim._error_code("ERR_NO_GOLD", [], "金币不足")
		return

	var radius := float(od.get("radius", 0.0))
	var duration := float(od.get("duration", 0.0))
	var fx_pos := world_pos

	if order_id == "emergency_veteran":
		var unit_id := String(od.get("unit_id", "emergency_veteran"))
		var udef: Dictionary = sim.unit_defs.get(unit_id, {})
		if udef.is_empty():
			sim._error_code("ERR_UNKNOWN_UNIT", [], "未知单位")
			return
		if sim.get_pop_used() + int(udef.get("pop", 1)) > sim.pop_max:
			sim._error_code("ERR_POP_FULL", [], "人口已满，可先遣散低阶兵轮换")
			return
		if not sim._spawn_unit(sim.PLAYER, route, unit_id, false, false, 0, true, false):
			return
		var spawned: SimUnit = sim.units[sim.units.size() - 1]
		fx_pos = spawned.pos
	elif order_id == "field_heal":
		var instant_ratio := float(od.get("instant_heal_ratio", 0.15))
		var hot_ratio := float(od.get("hot_heal_ratio", 0.20))
		var tick_interval := maxf(0.1, float(od.get("tick_interval", 0.5)))
		for u in sim.units:
			if not u.alive or u.team != sim.PLAYER or u.hp >= u.max_hp:
				continue
			if u.pos.distance_to(world_pos) > radius:
				continue
			var amount := minf(u.max_hp - u.hp, u.max_hp * instant_ratio)
			if amount > 0.0:
				u.hp = minf(u.max_hp, u.hp + amount)
				sim.emit_event("unit_healed", u.pos, {"target_id": u.id, "source_id": -1, "amount": amount})
		var ticks := maxf(1.0, floorf(duration / tick_interval))
		sim.active_field_heals.append({
			"pos": world_pos,
			"radius": radius,
			"remaining": duration,
			"tick_timer": tick_interval,
			"tick_interval": tick_interval,
			"tick_ratio": hot_ratio / ticks,
		})
	elif order_id == "march_drum":
		var spd_mult := float(od.get("speed_mult", 1.30))
		var atk_mult := float(od.get("attack_interval_mult", 0.82))
		var dmg_mult := float(od.get("damage_mult", 1.12))
		var exp: float = sim.elapsed + duration
		for u in sim.units:
			if not u.alive or u.team != sim.PLAYER:
				continue
			if u.pos.distance_to(world_pos) > radius:
				continue
			u.remove_modifiers_by_source("order_march_drum")
			u.add_modifier(UnitModifierScript.new("order_march_drum", "speed", "mul", spd_mult, exp))
			u.add_modifier(UnitModifierScript.new("order_march_drum", "attack_interval", "mul", atk_mult, exp))
			u.add_modifier(UnitModifierScript.new("order_march_drum", "damage_dealt", "mul", dmg_mult, exp))
	elif order_id == "signal_flare":
		var vuln_mult := float(od.get("damage_taken_mult", 1.15))
		var exp: float = sim.elapsed + duration
		for e in sim.units:
			if not e.alive or e.team != sim.ENEMY:
				continue
			if e.pos.distance_to(world_pos) > radius:
				continue
			e.reveal_until = maxf(e.reveal_until, exp)
			e.concealed = false
			e.ambush_ready = false
			e.remove_modifiers_by_source("order_signal_flare")
			e.add_modifier(UnitModifierScript.new("order_signal_flare", "damage_taken", "mul", vuln_mult, exp))
	else:
		sim._error_code("ERR_ORDER_UNKNOWN", [], "未知战术令")
		return

	if sim.economy_enabled:
		sim.gold -= cost
		sim.gold_spent_orders += cost
	sim.order_uses[order_id] = int(sim.order_uses.get(order_id, 0)) + 1
	var cd_mult := float(rank_bonus().get("order_cd_mult", 1.0)) * float(sim.endless_order_cd_mult)
	sim.order_cooldowns[order_id] = float(od.get("cooldown", 20.0)) * cd_mult
	mark_dirty()
	sim.snapshot_builder.mark_stats_dirty()
	var order_name := String(od.get("name_cn", order_id))
	sim._set_message("MSG_ORDER_USED", [order_name], "战术令：%s" % order_name, 2.0)
	sim.emit_event("tactical_order_used", fx_pos, {
		"order_id": order_id,
		"radius": radius,
		"duration": duration,
		"cost": cost,
	})


func is_special_unit(u: SimUnit) -> bool:
	if u.def_id == "company_veteran" or u.def_id == "emergency_veteran":
		return true
	if String(u.def.get("charter_faction", "")) != "":
		return true
	return false


func preview_dismiss_refund(u: SimUnit) -> int:
	if u == null or not u.alive or u.team != sim.PLAYER:
		return 0
	if is_special_unit(u) or u.paid_cost <= 0:
		return 0
	var grace := float(sim.data.get_balance("dismiss_grace_seconds", 3.0))
	if sim.elapsed - u.spawn_time <= grace and u.last_hit_time < 0.0:
		return u.paid_cost
	var hp_pct := u.hp / maxf(1.0, u.max_hp)
	var threshold := float(sim.data.get_balance("dismiss_wounded_hp_threshold", 0.50))
	var ratio := float(sim.data.get_balance("dismiss_refund_ratio", 0.60)) if hp_pct >= threshold else float(sim.data.get_balance("dismiss_wounded_refund_ratio", 0.40))
	return int(floor(float(u.paid_cost) * ratio))


func apply_dismiss(unit_ids: Array) -> void:
	var total_refund := 0
	var dismissed_count := 0
	var grace := float(sim.data.get_balance("dismiss_grace_seconds", 3.0))
	var seen := {}
	for raw_id in unit_ids:
		var uid := int(raw_id)
		if seen.has(uid):
			continue
		seen[uid] = true
		var u: SimUnit = sim._unit_by_id(uid)
		if u == null or not u.alive or u.team != sim.PLAYER:
			continue
		var refund := preview_dismiss_refund(u)
		var is_grace: bool = (not is_special_unit(u) and u.paid_cost > 0 and sim.elapsed - u.spawn_time <= grace and u.last_hit_time < 0.0)
		if is_grace:
			var guild_id := String(u.def.get("guild", ""))
			if guild_id != "" and int(sim.guild_usage.get(guild_id, 0)) > 0:
				sim.guild_usage[guild_id] = int(sim.guild_usage[guild_id]) - 1
			sim.gold_spent_units = maxi(0, sim.gold_spent_units - u.paid_cost)
		u.alive = false
		sim.squad_controller.clear_unit_squad(u)
		# Intentionally do NOT increment player_units_lost and do NOT refund charter_slots/charter_counts.
		if sim.economy_enabled and refund > 0:
			sim.gold += float(refund)
			sim.gold_refunded_dismiss += refund
		total_refund += refund
		dismissed_count += 1
		sim.emit_event("unit_dismissed", u.pos, {"unit_id": u.id, "def_id": u.def_id, "refund": refund})
	if dismissed_count > 0:
		mark_dirty()
		sim.snapshot_builder.mark_stats_dirty()
		sim._set_message("MSG_DISMISSED", [dismissed_count, total_refund], "遣散 %d 人 (+%d金)" % [dismissed_count, total_refund], 2.0)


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
	for order_id in sim.order_cooldowns.keys():
		var rem := float(sim.order_cooldowns[order_id]) - dt
		if rem <= 0.0:
			sim.order_cooldowns.erase(order_id)
		else:
			sim.order_cooldowns[order_id] = rem
	if not sim.active_field_heals.is_empty():
		var kept: Array = []
		for zone in sim.active_field_heals:
			zone["remaining"] = float(zone["remaining"]) - dt
			zone["tick_timer"] = float(zone["tick_timer"]) - dt
			if float(zone["tick_timer"]) <= 0.0001:
				zone["tick_timer"] = float(zone["tick_interval"])
				var zpos: Vector2 = zone["pos"]
				var zrad := float(zone["radius"])
				var zratio := float(zone["tick_ratio"])
				for u in sim.units:
					if not u.alive or u.team != sim.PLAYER or u.hp >= u.max_hp:
						continue
					if u.pos.distance_to(zpos) > zrad:
						continue
					var amount := minf(u.max_hp - u.hp, u.max_hp * zratio)
					if amount > 0.0:
						u.hp = minf(u.max_hp, u.hp + amount)
						sim.emit_event("unit_healed", u.pos, {"target_id": u.id, "source_id": -1, "amount": amount})
			if float(zone["remaining"]) > 0.0001:
				kept.append(zone)
		sim.active_field_heals = kept


func on_unit_killed(target: SimUnit, source_team: int) -> void:
	if target.team == sim.ENEMY and source_team == sim.PLAYER:
		sim.kills += 1
	if target.team == sim.PLAYER:
		sim.player_units_lost += 1
	if not sim.economy_enabled:
		return
	if target.team == sim.ENEMY and source_team == sim.PLAYER:
		var bounty_mult := float(rank_bonus().get("bounty_mult", 1.0)) * float(sim.endless_bounty_mult)
		var cost := float(target.def.get("cost", 0))
		var ratio := float(sim.data.get_balance("elite_bounty_ratio", 0.55)) if target.is_elite else float(sim.data.get_balance("bounty_ratio", 0.35))
		sim.gold += maxf(1.0, cost * ratio) * bounty_mult
		if target.is_target:
			sim.fame += 1
			sim.target_kills += 1
			sim.gold += float(sim.data.get_balance("target_gold", 45.0)) * bounty_mult


# --- FIFO recruit queue (pay-on-spawn) ---------------------------------------

func apply_enqueue_recruit(route_value: Variant, def_id: String, count: int = 1) -> void:
	if not sim.unit_defs.has(def_id):
		sim._error_code("ERR_UNKNOWN_UNIT", [], "未知职业")
		return
	var spawn_data: Dictionary = sim._resolve_spawn(sim.PLAYER, route_value)
	if spawn_data.is_empty():
		sim._error_code("ERR_INVALID_ROUTE", [], "路线无效")
		return
	if sim.economy_enabled and not unit_unlocked(def_id):
		sim._error_code("ERR_UNIT_LOCKED", [], "职业尚未解锁")
		return
	var route_id := String(spawn_data.get("id", ""))
	var room: int = int(sim.RECRUIT_QUEUE_MAX) - sim.recruit_queue.size()
	if room <= 0:
		sim._error_code("ERR_QUEUE_FULL", [int(sim.RECRUIT_QUEUE_MAX)], "招募队列已满(%d)" % int(sim.RECRUIT_QUEUE_MAX))
		return
	var add_n := mini(maxi(1, count), room)
	for _i in range(add_n):
		sim.recruit_queue.append({
			"id": sim.next_recruit_queue_id,
			"def_id": def_id,
			"route_id": route_id,
		})
		sim.next_recruit_queue_id += 1
	if add_n < count:
		sim._set_message("MSG_QUEUE_CLAMPED", [add_n], "队列将满，已入队 %d 名" % add_n, 2.0)
	sim.emit_event("recruit_queue_changed", Vector2.ZERO, {"count": sim.recruit_queue.size()})
	process_recruit_queue()


func process_recruit_queue() -> void:
	if sim.recruit_queue.is_empty():
		return
	var head: Dictionary = sim.recruit_queue[0]
	var def_id := String(head.get("def_id", ""))
	var route_id := String(head.get("route_id", ""))
	if not sim.unit_defs.has(def_id) or (sim.economy_enabled and not unit_unlocked(def_id)):
		sim.recruit_queue.pop_front()
		sim.emit_event("recruit_queue_changed", Vector2.ZERO, {"count": sim.recruit_queue.size()})
		return
	var def := effective_def(def_id)
	var cost := int(def.get("cost", 0))
	var pop := int(def.get("pop", 1))
	var route_cds: Dictionary = sim.spawn_cd.get(route_id, {})
	var cd := float(route_cds.get(def_id, 0.0))
	if cd > 0.0:
		return
	if sim.economy_enabled and sim.gold < cost:
		return
	if sim.get_pop_used() + pop > sim.pop_max:
		return
	if sim._spawn_unit(sim.PLAYER, route_id, def_id):
		sim.recruit_queue.pop_front()
		sim.emit_event("recruit_queue_changed", Vector2.ZERO, {"count": sim.recruit_queue.size()})


func apply_cancel_recruit_queue(index: int) -> void:
	if index < 0 or index >= sim.recruit_queue.size():
		return
	sim.recruit_queue.remove_at(index)
	sim.emit_event("recruit_queue_changed", Vector2.ZERO, {"count": sim.recruit_queue.size()})


func apply_clear_recruit_queue() -> void:
	if sim.recruit_queue.is_empty():
		return
	sim.recruit_queue.clear()
	sim.emit_event("recruit_queue_changed", Vector2.ZERO, {"count": 0})


func recruit_queue_head_status() -> Dictionary:
	var q_size: int = sim.recruit_queue.size()
	var q_max: int = int(sim.RECRUIT_QUEUE_MAX)
	if q_size == 0:
		return {"status": "empty", "wait_sec": 0.0, "need_gold": 0, "need_pop": 0, "count": 0, "max": q_max}
	var head: Dictionary = sim.recruit_queue[0]
	var def_id := String(head.get("def_id", ""))
	var route_id := String(head.get("route_id", ""))
	if not sim.unit_defs.has(def_id) or (sim.economy_enabled and not unit_unlocked(def_id)):
		return {"status": "locked", "wait_sec": 0.0, "need_gold": 0, "need_pop": 0, "count": q_size, "max": q_max}
	var def := effective_def(def_id)
	var cost := int(def.get("cost", 0))
	var pop := int(def.get("pop", 1))
	var cd := float(sim.spawn_cd.get(route_id, {}).get(def_id, 0.0))
	if cd > 0.0:
		return {"status": "cooldown", "wait_sec": cd, "need_gold": 0, "need_pop": 0, "count": q_size, "max": q_max}
	if sim.economy_enabled and sim.gold < cost:
		return {"status": "gold", "wait_sec": 0.0, "need_gold": maxi(1, int(ceilf(float(cost) - sim.gold))), "need_pop": 0, "count": q_size, "max": q_max}
	var over_pop: int = int(sim.get_pop_used()) + pop - int(sim.pop_max)
	if over_pop > 0:
		return {"status": "pop", "wait_sec": 0.0, "need_gold": 0, "need_pop": over_pop, "count": q_size, "max": q_max}
	return {"status": "ready", "wait_sec": 0.0, "need_gold": 0, "need_pop": 0, "count": q_size, "max": q_max}
