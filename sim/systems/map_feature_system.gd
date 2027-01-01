class_name MapFeatureSystem
extends RefCounted

## Pure-simulation manager for Chapter 2+ story-driven economic strongpoints
## (star_lighthouse, salt_warehouse, tide_caravan, soul_furnace) and the
## dynamic tidal_shoal flood/recede cycle. Zero SceneTree/Node dependencies.

const UnitModifierScript := preload("res://sim/models/unit_modifier.gd")

const KIND_LIGHTHOUSE := "star_lighthouse"
const KIND_WAREHOUSE := "salt_warehouse"
const KIND_CARAVAN := "tide_caravan"
const KIND_FURNACE := "soul_furnace"

var _sim_ref: WeakRef
var sim: RefCounted:
	get:
		return _sim_ref.get_ref() as RefCounted if _sim_ref != null else null

var nodes: Array = []
var tidal_cells: Array[Vector2i] = []
var tide_enabled: bool = false
var tide_phase: String = "low"
var tide_period: float = 28.0
var tide_warn_duration: float = 3.0
var tide_flood_duration: float = 10.0
var tide_timer: float = 0.0
var tide_cycle_count: int = 0


func _init(p_sim: RefCounted) -> void:
	_sim_ref = weakref(p_sim)
	_setup_nodes()
	_setup_tide()


func _setup_nodes() -> void:
	nodes.clear()
	var seen_ids := {}
	var raw_sources: Array = []
	if sim != null and sim.map_data != null:
		for en in sim.map_data.econ_nodes():
			raw_sources.append(en)
	if sim != null and sim.level.has("econ_nodes") and sim.level["econ_nodes"] is Array:
		for en in sim.level["econ_nodes"]:
			if typeof(en) == TYPE_DICTIONARY:
				raw_sources.append(en)
	for raw in raw_sources:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var d: Dictionary = raw
		var nid := String(d.get("id", "econ_%d" % nodes.size()))
		if seen_ids.has(nid):
			continue
		seen_ids[nid] = true
		var kind := String(d.get("kind", KIND_LIGHTHOUSE))
		var default_owner := "enemy" if kind == KIND_FURNACE else "neutral"
		var owner := String(d.get("owner", default_owner))
		var payout_interval := float(d.get("payout_interval", 25.0 if kind == KIND_WAREHOUSE else (42.0 if kind == KIND_CARAVAN else 0.0)))
		var wps: Array = []
		for wp in d.get("waypoints", []):
			if wp is Vector2:
				wps.append(wp)
			elif wp is Array and (wp as Array).size() >= 2:
				wps.append(Vector2(float(wp[0]), float(wp[1])))
		var rt := {
			"id": nid,
			"kind": kind,
			"name_cn": String(d.get("name_cn", nid)),
			"pos": Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0))),
			"radius": clampf(float(d.get("radius", 64.0)), 16.0, 220.0),
			"owner": owner,
			"capture_time": maxf(0.5, float(d.get("capture_time", 4.0))),
			"capture_progress": 1.0 if owner == "player" else 0.0,
			"income_per_sec": maxf(0.0, float(d.get("income_per_sec", 1.2 if kind == KIND_LIGHTHOUSE else 0.0))),
			"reveal_radius": maxf(0.0, float(d.get("reveal_radius", 180.0 if kind == KIND_LIGHTHOUSE else 0.0))),
			"payout_gold": maxf(0.0, float(d.get("payout_gold", 45.0 if kind == KIND_WAREHOUSE else (80.0 if kind == KIND_CARAVAN else (90.0 if kind == KIND_FURNACE else 0.0))))),
			"payout_interval": maxf(0.0, payout_interval),
			"payout_timer": (payout_interval * 0.4) if kind == KIND_CARAVAN else payout_interval,
			"cost_discount": clampf(float(d.get("cost_discount", 0.05 if kind == KIND_WAREHOUSE else 0.0)), 0.0, 0.30),
			"reward_fame": maxi(0, int(d.get("reward_fame", 1 if (kind == KIND_CARAVAN or kind == KIND_FURNACE) else 0))),
			"waypoints": wps,
			"story_cue_capture": String(d.get("story_cue_capture", "")),
			"story_cue_lost": String(d.get("story_cue_lost", "")),
			"caravan_spawned": 0,
			"caravan_max": int(d.get("caravan_max", 3)),
			"active_caravan": {},
			"structure_unit_id": -1,
			"total_gold_earned": 0.0,
			"captured_once": owner == "player",
		}
		if kind == KIND_FURNACE and sim != null:
			_spawn_furnace_structure(rt)
		nodes.append(rt)


func _spawn_furnace_structure(rt: Dictionary) -> void:
	if not sim.unit_defs.has("outer_pact_altar"):
		return
	var route_id := String(sim.enemy_spawns[0].get("id", "")) if not sim.enemy_spawns.is_empty() else ""
	if route_id == "":
		return
	if sim._spawn_unit(sim.ENEMY, route_id, "outer_pact_altar", false, false, 0, true, false):
		var st_u: SimUnit = sim.units[sim.units.size() - 1]
		var target_pos: Vector2 = sim.map_nav.snap_to_walkable(rt["pos"], 6.0)
		st_u.set_position(target_pos)
		st_u.last_move_pos = target_pos
		st_u.linked_econ_node_id = String(rt["id"])
		rt["structure_unit_id"] = st_u.id
		rt["pos"] = target_pos


func _setup_tide() -> void:
	tidal_cells.clear()
	tide_enabled = false
	tide_phase = "low"
	tide_timer = 0.0
	if sim == null or sim.map_data == null:
		return
	tidal_cells = sim.map_data.tidal_shoal_cells()
	if tidal_cells.is_empty():
		return
	tide_enabled = true
	var cfg: Variant = sim.level.get("tidal_cycle", {})
	if typeof(cfg) == TYPE_DICTIONARY:
		var c: Dictionary = cfg
		tide_period = maxf(10.0, float(c.get("period", 28.0)))
		tide_warn_duration = clampf(float(c.get("warn_duration", 3.0)), 1.0, tide_period * 0.3)
		tide_flood_duration = clampf(float(c.get("flood_duration", 10.0)), 2.0, tide_period * 0.6)
	tide_timer = maxf(2.0, tide_period - tide_warn_duration - tide_flood_duration)


func stipend_bonus() -> float:
	var total := 0.0
	for rt in nodes:
		if String(rt["kind"]) == KIND_LIGHTHOUSE and String(rt["owner"]) == "player":
			total += float(rt["income_per_sec"])
	return total


func recruit_cost_mult() -> float:
	var mult := 1.0
	for rt in nodes:
		if String(rt["kind"]) == KIND_WAREHOUSE and String(rt["owner"]) == "player":
			mult *= (1.0 - float(rt["cost_discount"]))
	return maxf(0.70, mult)


func update(dt: float) -> void:
	if sim == null or sim.finished:
		return
	if tide_enabled:
		_update_tide(dt)
	for rt in nodes:
		var kind := String(rt["kind"])
		if kind == KIND_LIGHTHOUSE:
			_update_capturable(rt, dt)
			if String(rt["owner"]) == "player":
				var inc := float(rt["income_per_sec"]) * dt
				rt["total_gold_earned"] = float(rt["total_gold_earned"]) + inc
				sim.econ_bonus_gold += inc
				_apply_lighthouse_reveal(rt)
		elif kind == KIND_WAREHOUSE:
			_update_capturable(rt, dt)
			if String(rt["owner"]) == "player":
				_update_warehouse_payout(rt, dt)
		elif kind == KIND_CARAVAN:
			_update_caravan_node(rt, dt)
		elif kind == KIND_FURNACE:
			_update_furnace_node(rt)


func _update_capturable(rt: Dictionary, dt: float) -> void:
	var center: Vector2 = rt["pos"]
	var rad := float(rt["radius"])
	var p_count := 0
	var e_count := 0
	for u in sim.units:
		if not u.alive or u.is_structure:
			continue
		if u.pos.distance_to(center) <= rad:
			if u.team == sim.PLAYER:
				p_count += 1
			else:
				e_count += 1
	var cap_time := maxf(0.5, float(rt["capture_time"]))
	var prog := float(rt["capture_progress"])
	var owner := String(rt["owner"])
	if p_count > 0 and e_count == 0:
		prog = minf(1.0, prog + dt / cap_time)
		if prog >= 1.0 and owner != "player":
			rt["owner"] = "player"
			rt["captured_once"] = true
			if String(rt["kind"]) == KIND_WAREHOUSE:
				rt["payout_timer"] = float(rt["payout_interval"])
			sim.economy.mark_dirty()
			var cue := String(rt["story_cue_capture"])
			if cue == "":
				cue = "%s 已由我军控制！" % String(rt["name_cn"])
			sim._set_message("", [], cue, 3.8)
			sim.emit_event("econ_node_captured", center, {
				"node_id": String(rt["id"]),
				"kind": String(rt["kind"]),
				"name_cn": String(rt["name_cn"]),
				"story_cue": cue,
			})
	elif e_count > 0 and p_count == 0:
		prog = maxf(0.0, prog - dt / cap_time)
		if prog <= 0.0 and owner == "player":
			rt["owner"] = "neutral"
			sim.economy.mark_dirty()
			var cue := String(rt["story_cue_lost"])
			if cue == "":
				cue = "%s 失守！" % String(rt["name_cn"])
			sim._set_message("", [], cue, 3.8)
			sim.emit_event("econ_node_lost", center, {
				"node_id": String(rt["id"]),
				"kind": String(rt["kind"]),
				"name_cn": String(rt["name_cn"]),
				"story_cue": cue,
			})
	rt["capture_progress"] = prog


func _apply_lighthouse_reveal(rt: Dictionary) -> void:
	var reveal_r := float(rt["reveal_radius"])
	if reveal_r <= 0.0:
		return
	var center: Vector2 = rt["pos"]
	var nearby: Array = sim.spatial_grid.query_radius(center, reveal_r, sim.ENEMY)
	for u in nearby:
		if u.alive:
			u.concealed = false
			u.ambush_ready = false
			u.reveal_until = maxf(u.reveal_until, sim.elapsed + 0.5)


func _update_warehouse_payout(rt: Dictionary, dt: float) -> void:
	var interval := float(rt["payout_interval"])
	if interval <= 0.0:
		return
	var timer := float(rt["payout_timer"]) - dt
	if timer <= 0.0:
		timer = interval
		var payout := float(rt["payout_gold"])
		if sim.economy_enabled:
			sim.gold += payout
		rt["total_gold_earned"] = float(rt["total_gold_earned"]) + payout
		sim.econ_bonus_gold += payout
		sim.emit_event("econ_node_payout", rt["pos"], {
			"node_id": String(rt["id"]),
			"kind": KIND_WAREHOUSE,
			"name_cn": String(rt["name_cn"]),
			"gold": int(round(payout)),
		})
	rt["payout_timer"] = timer


func _update_caravan_node(rt: Dictionary, dt: float) -> void:
	var caravan: Dictionary = rt["active_caravan"]
	if caravan.is_empty():
		if int(rt["caravan_spawned"]) >= int(rt["caravan_max"]):
			return
		var timer := float(rt["payout_timer"]) - dt
		if timer <= 0.0:
			_spawn_caravan(rt)
			timer = maxf(18.0, float(rt["payout_interval"]))
		rt["payout_timer"] = timer
		return

	var cpos: Vector2 = caravan["pos"]
	var wps: Array = caravan["waypoints"]
	var wp_idx := int(caravan["wp_index"])
	var escorted := false
	var healer_near := false
	for u in sim.units:
		if not u.alive or u.team != sim.PLAYER:
			continue
		if u.pos.distance_to(cpos) <= 95.0:
			escorted = true
			if u.heal_amount > 0.0:
				healer_near = true
	var hp := float(caravan["hp"])
	var max_hp := float(caravan["max_hp"])
	if healer_near and hp < max_hp:
		hp = minf(max_hp, hp + 8.0 * dt)
	for u in sim.units:
		if not u.alive or u.team != sim.ENEMY or u.is_structure:
			continue
		if u.pos.distance_to(cpos) <= 68.0:
			var dps: float = float(u.damage) / maxf(0.3, float(u.attack_interval))
			hp -= dps * dt
	caravan["hp"] = hp
	caravan["escorted"] = escorted
	if hp <= 0.0:
		var raid_pos := cpos
		rt["active_caravan"] = {}
		rt["owner"] = "neutral"
		var cue := String(rt["story_cue_lost"])
		if cue == "":
			cue = "%s 遭劫！赤旗伏兵现身！" % String(rt["name_cn"])
		sim._set_message("", [], cue, 4.0)
		sim.emit_event("caravan_raided", raid_pos, {
			"node_id": String(rt["id"]),
			"name_cn": String(rt["name_cn"]),
			"story_cue": cue,
		})
		_spawn_caravan_raiders(raid_pos)
		return

	if wp_idx < wps.size():
		var target: Vector2 = wps[wp_idx]
		var move_spd := 36.0 if escorted else 18.0
		var delta := target - cpos
		var dist := delta.length()
		if dist <= move_spd * dt + 4.0:
			cpos = target
			wp_idx += 1
		else:
			cpos += delta.normalized() * move_spd * dt
		caravan["pos"] = cpos
		caravan["wp_index"] = wp_idx

	if wp_idx >= wps.size():
		var payout := float(rt["payout_gold"])
		var fame_gain := int(rt["reward_fame"])
		if sim.economy_enabled:
			sim.gold += payout
		sim.fame += fame_gain
		rt["total_gold_earned"] = float(rt["total_gold_earned"]) + payout
		sim.econ_bonus_gold += payout
		rt["active_caravan"] = {}
		rt["owner"] = "player"
		rt["captured_once"] = true
		var cue := String(rt["story_cue_capture"])
		if cue == "":
			cue = "%s 平安抵港！入账 +%d金 · 功勋 +%d" % [String(rt["name_cn"]), int(round(payout)), fame_gain]
		sim._set_message("", [], cue, 4.0)
		sim.emit_event("caravan_arrived", cpos, {
			"node_id": String(rt["id"]),
			"name_cn": String(rt["name_cn"]),
			"gold": int(round(payout)),
			"fame": fame_gain,
			"story_cue": cue,
		})


func _spawn_caravan(rt: Dictionary) -> void:
	var start_pos: Vector2 = rt["pos"]
	var wps: Array = []
	for wp in rt["waypoints"]:
		wps.append(wp)
	var base_pos: Vector2 = sim.map_data.base_pos(sim.PLAYER)
	if wps.is_empty() or (wps[wps.size() - 1] as Vector2).distance_to(base_pos) > 40.0:
		wps.append(base_pos)
	rt["caravan_spawned"] = int(rt["caravan_spawned"]) + 1
	rt["active_caravan"] = {
		"pos": start_pos,
		"hp": 220.0,
		"max_hp": 220.0,
		"wp_index": 0,
		"waypoints": wps,
		"escorted": false,
	}
	sim.emit_event("caravan_departed", start_pos, {
		"node_id": String(rt["id"]),
		"name_cn": String(rt["name_cn"]),
	})


func _spawn_caravan_raiders(raid_pos: Vector2) -> void:
	var raider_def := "soul_wolf" if sim.unit_defs.has("soul_wolf") else ("raider" if sim.unit_defs.has("raider") else "swordsman")
	if sim.enemy_spawns.is_empty() or not sim.unit_defs.has(raider_def):
		return
	var route_id := String(sim.enemy_spawns[0].get("id", ""))
	for i in range(2):
		if sim._spawn_unit(sim.ENEMY, route_id, raider_def, false, false, 0, true, false):
			var ru: SimUnit = sim.units[sim.units.size() - 1]
			var off := Vector2(18.0 if i == 0 else -18.0, 12.0 if i == 0 else -12.0)
			var snapped: Vector2 = sim.map_nav.snap_to_walkable(raid_pos + off, 6.0)
			ru.set_position(snapped)
			ru.last_move_pos = snapped


func _update_furnace_node(rt: Dictionary) -> void:
	if String(rt["owner"]) == "destroyed":
		return
	var sid := int(rt["structure_unit_id"])
	if sid < 0:
		return
	var u: SimUnit = sim._unit_by_id(sid)
	if u == null or not u.alive:
		_complete_furnace_destroyed(rt, u.pos if u != null else rt["pos"])


func on_structure_destroyed(unit: SimUnit) -> bool:
	if unit == null or unit.linked_econ_node_id == "":
		return false
	for rt in nodes:
		if String(rt["id"]) == unit.linked_econ_node_id and String(rt["owner"]) != "destroyed":
			_complete_furnace_destroyed(rt, unit.pos)
			return true
	return false


func _complete_furnace_destroyed(rt: Dictionary, pos: Vector2) -> void:
	rt["owner"] = "destroyed"
	rt["capture_progress"] = 1.0
	rt["captured_once"] = true
	var payout := float(rt["payout_gold"])
	var fame_gain := int(rt["reward_fame"])
	if sim.economy_enabled:
		sim.gold += payout
	sim.fame += fame_gain
	rt["total_gold_earned"] = float(rt["total_gold_earned"]) + payout
	sim.econ_bonus_gold += payout
	var cue := String(rt["story_cue_capture"])
	if cue == "":
		cue = "%s 已摧毁！缴获魂账 +%d金 · 功勋 +%d" % [String(rt["name_cn"]), int(round(payout)), fame_gain]
	sim._set_message("", [], cue, 4.0)
	sim.emit_event("econ_node_destroyed", pos, {
		"node_id": String(rt["id"]),
		"kind": KIND_FURNACE,
		"name_cn": String(rt["name_cn"]),
		"gold": int(round(payout)),
		"fame": fame_gain,
		"story_cue": cue,
	})


func _update_tide(dt: float) -> void:
	tide_timer -= dt
	if tide_timer > 0.0:
		return
	if tide_phase == "low":
		tide_phase = "rising"
		tide_timer = tide_warn_duration
		sim.emit_event("tide_warning", Vector2(sim.world_width * 0.5, sim.world_height * 0.5), {
			"story_cue": "暗潮将涨！滩涂即将淹没，请立即撤离浅滩！",
			"duration": tide_warn_duration,
		})
	elif tide_phase == "rising":
		set_tide_high(true)
	else:
		set_tide_high(false)


func set_tide_high(high: bool) -> void:
	if not tide_enabled:
		return
	if high:
		tide_phase = "high"
		tide_timer = tide_flood_duration
		tide_cycle_count += 1
		for cell in tidal_cells:
			sim.map_data.set_dynamic_blocked(cell, true)
		sim.map_nav.rebuild_dynamic()
		_displace_units_off_shoal()
		sim.emit_event("tide_flooded", Vector2(sim.world_width * 0.5, sim.world_height * 0.5), {})
	else:
		tide_phase = "low"
		tide_timer = maxf(2.0, tide_period - tide_warn_duration - tide_flood_duration)
		for cell in tidal_cells:
			sim.map_data.set_dynamic_blocked(cell, false)
		sim.map_nav.rebuild_dynamic()
		sim.emit_event("tide_receded", Vector2(sim.world_width * 0.5, sim.world_height * 0.5), {})


func _displace_units_off_shoal() -> void:
	for u in sim.units:
		if not u.alive or u.is_structure:
			continue
		var c: Vector2i = sim.map_data.world_to_cell(u.pos)
		if sim.map_data.is_dynamic_blocked(c):
			var safe: Vector2 = sim.map_nav.snap_to_walkable(u.pos, 6.0)
			u.set_position(safe)
			u.last_move_pos = safe
			u.nav_path = PackedVector2Array()
			u.remove_modifiers_by_source("tide_drag")
			u.add_modifier(UnitModifierScript.new("tide_drag", "speed", "mul", 0.60, sim.elapsed + 2.5))


func build_snapshot() -> Array:
	var out: Array = []
	for rt in nodes:
		var pos: Vector2 = rt["pos"]
		var item := {
			"id": String(rt["id"]),
			"kind": String(rt["kind"]),
			"name_cn": String(rt["name_cn"]),
			"pos": [pos.x, pos.y],
			"radius": float(rt["radius"]),
			"owner": String(rt["owner"]),
			"capture_progress": float(rt["capture_progress"]),
			"income_per_sec": float(rt["income_per_sec"]),
			"reveal_radius": float(rt["reveal_radius"]),
			"payout_gold": float(rt["payout_gold"]),
			"payout_interval": float(rt["payout_interval"]),
			"payout_timer": float(rt["payout_timer"]),
			"total_gold_earned": float(rt["total_gold_earned"]),
			"structure_unit_id": int(rt["structure_unit_id"]),
		}
		var caravan: Dictionary = rt["active_caravan"]
		if not caravan.is_empty():
			var cp: Vector2 = caravan["pos"]
			item["caravan"] = {
				"pos": [cp.x, cp.y],
				"hp": float(caravan["hp"]),
				"max_hp": float(caravan["max_hp"]),
				"escorted": bool(caravan["escorted"]),
			}
		out.append(item)
	return out


func build_tide_snapshot() -> Dictionary:
	return {
		"enabled": tide_enabled,
		"phase": tide_phase,
		"timer": maxf(0.0, tide_timer),
		"cycle_count": tide_cycle_count,
	}
