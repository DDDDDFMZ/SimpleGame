class_name WaveSpawner
extends RefCounted

## Manages scripted defense waves, endless wave generation, and wave previews.

var _sim_ref: WeakRef
var sim: RefCounted:
	get:
		return _sim_ref.get_ref() as RefCounted if _sim_ref != null else null
var dirty_preview: bool = true
var _cached_preview: Dictionary = {}
var _cached_preview_index: int = -2


func _init(p_sim: RefCounted) -> void:
	_sim_ref = weakref(p_sim)


func update(dt: float) -> void:
	if sim.endless_mode:
		_update_endless(dt)
		return
	var eff_time: float = float(sim.elapsed) + float(sim.wave_time_offset)
	while sim.next_wave_index < sim.waves.size():
		var wave: Dictionary = sim.waves[sim.next_wave_index]
		if float(wave.get("time", 0.0)) > eff_time:
			break
		spawn_wave(wave, sim.next_wave_index + 1)
		var msg := String(wave.get("message_cn", wave.get("message", "")))
		sim._set_message("", [], msg, 4.0)
		sim.emit_event("wave_started", Vector2.ZERO, {"wave": sim.next_wave_index + 1})
		sim.next_wave_index += 1
		dirty_preview = true


func can_call_wave_early() -> Dictionary:
	var ready := false
	var rem := 0.0
	if sim.endless_mode:
		var any_enemy := false
		for u in sim.units:
			if u.alive and u.team == sim.ENEMY:
				any_enemy = true
				break
		if not any_enemy and float(sim.endless_timer) >= 2.0 and sim.pending_endless_choices.is_empty():
			ready = true
			rem = float(sim.endless_timer)
	elif sim.next_wave_index < sim.waves.size():
		rem = next_wave_in()
		ready = rem >= 2.0
	if not ready:
		return {"ready": false, "remaining": 0.0, "bonus_gold": 0, "cd_reduce": 0.0}
	var gold_mult := float(sim.data.get_balance("early_call_gold_mult", 1.5))
	var cd_ratio := float(sim.data.get_balance("early_call_cd_ratio", 0.5))
	var bonus_gold := int(floor(rem * float(sim.economy.effective_stipend()) * gold_mult))
	return {
		"ready": true,
		"remaining": rem,
		"bonus_gold": maxi(0, bonus_gold),
		"cd_reduce": rem * cd_ratio,
	}


func call_wave_early() -> bool:
	var info := can_call_wave_early()
	if not bool(info.get("ready", false)):
		return false
	var rem := float(info.get("remaining", 0.0))
	var bonus := int(info.get("bonus_gold", 0))
	var cd_reduce := float(info.get("cd_reduce", 0.0))
	if sim.economy_enabled and bonus > 0:
		sim.gold += float(bonus)
	for order_id in sim.order_cooldowns.keys():
		var left := float(sim.order_cooldowns[order_id]) - cd_reduce
		if left <= 0.0:
			sim.order_cooldowns.erase(order_id)
		else:
			sim.order_cooldowns[order_id] = left
	sim.early_calls += 1
	if sim.endless_mode:
		sim.endless_timer = 0.0
	else:
		sim.wave_time_offset += rem
	sim._set_message("", [], "提前召波！风险赏金 +%d金" % bonus, 2.5)
	sim.emit_event("wave_called_early", Vector2.ZERO, {"bonus_gold": bonus, "cd_reduce": cd_reduce})
	return true


func spawn_wave(wave: Dictionary, wave_number: int) -> void:
	if sim.economy_enabled:
		sim.gold += float(sim.data.get_balance("wave_gold_base", 30)) + float(sim.data.get_balance("wave_gold_per_wave", 5)) * wave_number
	var default_route: Variant = wave.get("route", wave.get("lane", 0))
	for spawn in wave.get("spawns", []):
		var route_value: Variant = spawn.get("route", spawn.get("lane", default_route))
		var unit_id := String(spawn.get("unit", "swordsman"))
		var count := int(spawn.get("count", 1))
		var elite := bool(spawn.get("elite", false))
		var target := bool(spawn.get("target", false))
		for _i in range(count):
			sim._spawn_unit(sim.ENEMY, route_value, unit_id, elite, target, wave_number)


func _update_endless(dt: float) -> void:
	if not sim.pending_endless_choices.is_empty():
		return
	for u in sim.units:
		if u.alive and u.team == sim.ENEMY:
			return
	sim.endless_timer = maxf(0.0, sim.endless_timer - dt)
	if sim.endless_timer > 0.0:
		return
	sim.endless_wave += 1
	_spawn_endless_wave(sim.endless_wave)
	sim.endless_timer = maxf(8.0, 18.0 - sim.endless_wave * 0.5)
	sim._set_message("MSG_ENDLESS_WAVE", [sim.endless_wave], "无尽第 %d 波" % sim.endless_wave, 3.0)
	sim.emit_event("wave_started", Vector2.ZERO, {"wave": sim.endless_wave, "endless": true})
	if sim.endless_wave > 0 and sim.endless_wave % 3 == 0:
		_offer_endless_pacts()


func _offer_endless_pacts() -> void:
	var pool: Variant = sim.level.get("endless_pacts", [])
	if not (pool is Array) or (pool as Array).is_empty():
		return
	var candidates: Array = (pool as Array).duplicate(true)
	var picked: Array = []
	while picked.size() < 3 and not candidates.is_empty():
		var idx: int = sim.rng.randi_range(0, candidates.size() - 1)
		picked.append(candidates[idx])
		candidates.remove_at(idx)
	sim.pending_endless_choices = picked
	sim.emit_event("endless_pact_offered", Vector2.ZERO, {"wave": sim.endless_wave, "count": picked.size()})


func apply_endless_pact(pact_id: String) -> bool:
	var found: Dictionary = {}
	for item in sim.pending_endless_choices:
		if String(item.get("id", "")) == pact_id:
			found = item
			break
	if found.is_empty():
		return false
	sim.pending_endless_choices.clear()
	sim.active_endless_pacts.append(found.duplicate(true))
	sim.endless_enemy_hp_mult *= float(found.get("enemy_hp_mult", 1.0))
	sim.endless_enemy_speed_mult *= float(found.get("enemy_speed_mult", 1.0))
	sim.endless_bounty_mult *= float(found.get("bounty_mult", 1.0))
	sim.endless_order_cd_mult *= float(found.get("order_cd_mult", 1.0))
	sim.endless_cost_mult *= float(found.get("cost_mult", 1.0))
	sim.endless_stipend_bonus += float(found.get("stipend_bonus", 0.0))
	if bool(found.get("double_target", false)):
		sim.endless_double_target = true
	var instant_gold := int(found.get("instant_gold", 0))
	if instant_gold > 0 and sim.economy_enabled:
		sim.gold += float(instant_gold)
	sim.economy.mark_dirty()
	sim.snapshot_builder.mark_stats_dirty()
	sim._set_message("", [], "雾潮契约生效：%s" % String(found.get("name_cn", pact_id)), 3.0)
	sim.emit_event("endless_pact_chosen", Vector2.ZERO, {"pact_id": pact_id})
	return true


func _spawn_endless_wave(wave_number: int) -> void:
	if sim.economy_enabled:
		var ew_base := float(sim.data.get_balance("endless_wave_gold_base", 30.0))
		var ew_step := float(sim.data.get_balance("endless_wave_gold_per_wave", 5.0))
		sim.gold += ew_base + ew_step * wave_number
	var budget := float(sim.data.get_balance("endless_budget_base", 40.0)) + float(sim.data.get_balance("endless_budget_per_wave", 14.0)) * wave_number + float(sim.data.get_balance("endless_budget_quadratic", 1.2)) * wave_number * wave_number
	var spent := 0.0
	var spawned := 0
	var target_quota := 2 if (wave_number % 3 == 0 and sim.endless_double_target) else (1 if wave_number % 3 == 0 else 0)
	var targets_spawned := 0
	if sim.enemy_spawns.is_empty():
		return
	while spent < budget and spawned < 30:
		var remaining := budget - spent
		var candidates: Array = []
		for candidate_id in sim.unit_order:
			if not sim.unit_defs.has(candidate_id):
				continue
			var candidate: Dictionary = sim.unit_defs[candidate_id]
			if not bool(candidate.get("enemy_pool", true)):
				continue
			if wave_number < int(candidate.get("min_endless_wave", 1)):
				continue
			if float(candidate.get("cost", 30)) <= remaining:
				candidates.append(candidate_id)
		if candidates.is_empty():
			break
		var def_id: String = String(candidates[sim.rng.randi_range(0, candidates.size() - 1)])
		var base: Dictionary = sim.unit_defs.get(def_id, {})
		if base.is_empty():
			break
		var cost := float(base.get("cost", 30))
		var spawn_data: Dictionary = sim.enemy_spawns[sim.rng.randi_range(0, sim.enemy_spawns.size() - 1)]
		var elite: bool = sim.rng.randf() < minf(0.25, 0.04 + 0.01 * wave_number)
		var mark_target := targets_spawned < target_quota
		if sim._spawn_unit(sim.ENEMY, String(spawn_data.get("id", "")), def_id, elite, mark_target, wave_number):
			var start_w := int(sim.data.get_balance("endless_scale_start_wave", 8))
			if wave_number >= start_w:
				var extra_w := wave_number - start_w + 1
				var hp_s := 1.0 + float(extra_w) * float(sim.data.get_balance("endless_enemy_hp_scale_per_wave", 0.06))
				var dmg_s := 1.0 + float(extra_w) * float(sim.data.get_balance("endless_enemy_dmg_scale_per_wave", 0.035))
				var spawned_u: SimUnit = sim.units[sim.units.size() - 1]
				spawned_u.max_hp *= hp_s
				spawned_u.hp = spawned_u.max_hp
				spawned_u.damage *= dmg_s
		if mark_target:
			targets_spawned += 1
		spent += cost
		spawned += 1
	if spawned == 0:
		sim._spawn_unit(sim.ENEMY, String(sim.enemy_spawns[0].get("id", "")), "swordsman", false, false)


func next_wave_in() -> float:
	if sim.next_wave_index >= sim.waves.size():
		return 0.0
	var eff_time: float = float(sim.elapsed) + float(sim.wave_time_offset)
	return maxf(0.0, float(sim.waves[sim.next_wave_index].get("time", 0.0)) - eff_time)


func next_wave_preview() -> Dictionary:
	if sim.endless_mode or sim.next_wave_index >= sim.waves.size():
		return {}
	if not dirty_preview and _cached_preview_index == sim.next_wave_index:
		return _cached_preview
	var wave: Dictionary = sim.waves[sim.next_wave_index]
	var grouped := {}
	var default_route: Variant = wave.get("route", wave.get("lane", 0))
	for spawn in wave.get("spawns", []):
		var route_value: Variant = spawn.get("route", spawn.get("lane", default_route))
		var spawn_data: Dictionary = sim._resolve_spawn(sim.ENEMY, route_value)
		var route_id := String(spawn_data.get("id", ""))
		var def_id := String(spawn.get("unit", "swordsman"))
		var def: Dictionary = sim.unit_defs.get(def_id, {})
		if not grouped.has(route_id):
			grouped[route_id] = {}
		var key := def_id + ":" + str(bool(spawn.get("target", false)))
		var entry: Dictionary = grouped[route_id].get(key, {
			"id": def_id,
			"count": 0,
			"role": String(def.get("role", "")),
			"attack_type": String(def.get("attack_type", "")),
			"armor_type": String(def.get("armor_type", "")),
			"target": bool(spawn.get("target", false)),
		})
		entry["count"] = int(entry["count"]) + int(spawn.get("count", 1))
		grouped[route_id][key] = entry
	var routes_out: Array = []
	for route_id in grouped:
		var units_out: Array = []
		for entry in grouped[route_id].values():
			units_out.append(entry)
		routes_out.append({
			"route": String(route_id),
			"name": sim._route_name_for_value(route_id, sim.ENEMY),
			"units": units_out,
		})
	_cached_preview = {
		"time": float(wave.get("time", 0.0)),
		"message": String(wave.get("message", "")),
		"routes": routes_out,
	}
	_cached_preview_index = sim.next_wave_index
	dirty_preview = false
	return _cached_preview
