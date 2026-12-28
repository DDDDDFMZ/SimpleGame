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
	while sim.next_wave_index < sim.waves.size():
		var wave: Dictionary = sim.waves[sim.next_wave_index]
		if float(wave.get("time", 0.0)) > sim.elapsed:
			break
		spawn_wave(wave, sim.next_wave_index + 1)
		var msg := String(wave.get("message_cn", wave.get("message", "")))
		sim._set_message("", [], msg, 4.0)
		sim.emit_event("wave_started", Vector2.ZERO, {"wave": sim.next_wave_index + 1})
		sim.next_wave_index += 1
		dirty_preview = true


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


func _spawn_endless_wave(wave_number: int) -> void:
	if sim.economy_enabled:
		sim.gold += 30.0 + 5.0 * wave_number
	var budget := float(sim.data.get_balance("endless_budget_base", 40.0)) + float(sim.data.get_balance("endless_budget_per_wave", 14.0)) * wave_number + float(sim.data.get_balance("endless_budget_quadratic", 1.2)) * wave_number * wave_number
	var spent := 0.0
	var spawned := 0
	var target_spawned := false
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
		var mark_target := wave_number % 3 == 0 and not target_spawned
		sim._spawn_unit(sim.ENEMY, String(spawn_data.get("id", "")), def_id, elite, mark_target, wave_number)
		if mark_target:
			target_spawned = true
		spent += cost
		spawned += 1
	if spawned == 0:
		sim._spawn_unit(sim.ENEMY, String(sim.enemy_spawns[0].get("id", "")), "swordsman", false, false)


func next_wave_in() -> float:
	if sim.next_wave_index >= sim.waves.size():
		return 0.0
	return maxf(0.0, float(sim.waves[sim.next_wave_index].get("time", 0.0)) - sim.elapsed)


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
