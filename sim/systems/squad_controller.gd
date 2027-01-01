class_name SquadController
extends RefCounted

## Manages player squad formations (AStarGrid2D group path + slot layout + rejoin)
## and enemy/unit steering (FlowField for base-pushing + SpatialGrid local avoidance).

const FormationLayoutScript := preload("res://sim/formation_layout.gd")
const SquadStateScript := preload("res://sim/models/squad_state.gd")

var _sim_ref: WeakRef
var sim: RefCounted:
	get:
		return _sim_ref.get_ref() as RefCounted if _sim_ref != null else null
var states: Dictionary = {}
var next_squad_id: int = 1


func _init(p_sim: RefCounted) -> void:
	_sim_ref = weakref(p_sim)


func clear() -> void:
	states.clear()
	sim.squads.clear()
	next_squad_id = 1


func sync_mirror() -> void:
	sim.squads.clear()
	for squad_id in states:
		sim.squads[squad_id] = states[squad_id].to_dict()


func mark_all_reflow_dirty() -> void:
	for squad_id in states:
		states[squad_id].reflow_dirty = true
	sync_mirror()


func apply_rally(route_id: String, world_pos: Vector2) -> void:
	var spawn_data: Dictionary = sim.map_data.spawn(route_id)
	if spawn_data.is_empty() or int(spawn_data.get("team", -1)) != sim.PLAYER:
		return
	var rally_pos: Vector2 = sim.map_nav.snap_to_walkable(world_pos, 6.0)
	sim.rallies[route_id] = {"pos": rally_pos, "custom": true}
	sim.route_paths[route_id] = sim.map_nav.find_path(spawn_data.get("pos", Vector2.ZERO), rally_pos, 6.0)
	for u in sim.units:
		if not u.alive or u.team != sim.PLAYER or u.route_id != route_id:
			continue
		if u.manual_order or u.hold_position or u.squad_id >= 0:
			continue
		u.goal_pos = rally_pos
		u.has_goal = true
		u.nav_path = sim.map_nav.find_path(u.pos, rally_pos, 6.0)
		u.nav_index = 0
		u.goal_dirty = false
		u.manual_order = false
		u.hold_position = false
		u.explicit_hold = false
		u.has_guard_pos = false


func apply_move_squad(unit_ids: Array, world_pos: Vector2) -> void:
	var members: Array = []
	for id in unit_ids:
		var u: SimUnit = sim._unit_by_id(int(id))
		if u == null or not u.alive or u.team != sim.PLAYER:
			continue
		clear_unit_squad(u)
		members.append(u)
	if members.is_empty():
		return
	var target_pos: Vector2 = sim.map_nav.snap_to_walkable(world_pos, 6.0)
	var start := Vector2.ZERO
	for u in members:
		start += u.pos
	start /= float(members.size())
	var start_pos: Vector2 = sim.map_nav.snap_to_walkable(start, 6.0)
	if start_pos.distance_to(start) > 0.1:
		start_pos = sim.map_nav.snap_to_walkable(members[0].pos, 6.0)
	var max_body := 12.0
	for u in members:
		max_body = maxf(max_body, u.body_width)
	var path: PackedVector2Array = sim.map_nav.find_path(start_pos, target_pos, max_body * 0.5, 0.2)
	if path.size() < 2 and start_pos.distance_to(target_pos) > 2.0:
		sim._error_code("ERR_UNREACHABLE", [], "无法抵达目标")
		return
	if path.is_empty():
		path = PackedVector2Array([start_pos, target_pos])
	var squad_id := next_squad_id
	next_squad_id += 1
	var sq := SquadStateScript.new()
	sq.id = squad_id
	sq.spacing = sim.station_spacing
	sq.path = path
	sq.path_length = sim.map_nav.path_length(path)
	sq.forward = sim.map_nav.heading_at(path, 0.0)
	var max_proj := 0.0
	for u in members:
		max_proj = maxf(max_proj, (u.pos - path[0]).dot(sq.forward))
	sq.anchor_s = clampf(max_proj, 0.0, sq.path_length * 0.45)
	sq.anchor_pos = sim.map_nav.sample_path(path, sq.anchor_s)
	sq.forward = sim.map_nav.heading_at(path, sq.anchor_s)
	sq.target_pos = target_pos
	sq.state = "forming"
	sq.arrived = false
	sq.move_priority = true
	sq.reflow_dirty = true
	states[squad_id] = sq

	var speed_cap := INF
	for i in range(members.size()):
		var u: SimUnit = members[i]
		speed_cap = minf(speed_cap, u.effective_speed(sim.elapsed))
		u.squad_id = squad_id
		u.squad_rank = i
		u.squad_state = "forming"
		u.move_priority = true
		u.manual_order = true
		u.hold_position = false
		u.explicit_hold = false
		u.has_guard_pos = false
		u.at_base = false
		u.group_arrived = false
		u.nav_path = PackedVector2Array()
		u.nav_index = 0
		u.has_goal = true
		u.goal_pos = target_pos
		u.goal_dirty = false
		sq.member_ids.append(u.id)
	sq.speed_cap = speed_cap
	_reflow_squad(sq, true)
	for u in members:
		u.move_speed_cap = sq.speed_cap
		u.squad_state = "forming"
	sync_mirror()


func apply_hold_squad(unit_ids: Array) -> void:
	for id in unit_ids:
		var u: SimUnit = sim._unit_by_id(int(id))
		if u == null or not u.alive or u.team != sim.PLAYER:
			continue
		clear_unit_squad(u)
		u.manual_order = true
		u.hold_position = true
		u.explicit_hold = true
		u.has_guard_pos = false
		u.move_priority = false
		u.at_base = false
		u.has_goal = false
		u.goal_pos = Vector2.ZERO
		u.nav_path = PackedVector2Array()
		u.nav_index = 0
		u.goal_dirty = false
		u.state = "hold"
	sync_mirror()


func apply_return_squad(unit_ids: Array) -> void:
	for id in unit_ids:
		var u: SimUnit = sim._unit_by_id(int(id))
		if u == null or not u.alive or u.team != sim.PLAYER:
			continue
		clear_unit_squad(u)
		u.manual_order = false
		u.hold_position = false
		u.explicit_hold = false
		u.has_guard_pos = false
		u.move_priority = false
		u.at_base = false
		u.goal_dirty = false
		var rally: Dictionary = sim.rallies.get(u.route_id, {})
		var rally_pos := Vector2(rally.get("pos", sim.map_data.base_pos(sim.PLAYER)))
		u.goal_pos = rally_pos
		u.has_goal = true
		u.nav_path = sim.map_nav.find_path(u.pos, rally_pos, 6.0)
		u.nav_index = 0
		u.state = "advance"
	sync_mirror()


func clear_unit_squad(u: SimUnit) -> void:
	if u.squad_id >= 0 and states.has(u.squad_id):
		var sq = states[u.squad_id]
		sq.member_ids.erase(u.id)
		sq.reflow_dirty = true
	u.squad_id = -1
	u.squad_rank = -1
	u.squad_state = ""
	u.move_speed_cap = INF
	u.move_priority = false
	u.slot_index = -1
	u.slot_row = 0
	u.slot_col = 0
	u.slot_depth = 0.0
	u.slot_world = Vector2.ZERO
	u.group_arrived = false


func _squad_members(sq) -> Array:
	var living: Array = []
	for id in sq.member_ids:
		var u: SimUnit = sim._unit_by_id(int(id))
		if u != null and u.alive:
			living.append(u)
	return living


func _member_info(u: SimUnit) -> Dictionary:
	return {
		"id": str(u.id),
		"attack_type": u.attack_type,
		"armor_type": u.armor_type,
		"range": u.attack_range,
		"body_width": u.body_width,
		"body_height": u.body_height,
		"station_rank": u.station_rank,
	}


func _squad_corridor_span(sq) -> Dictionary:
	if sq.path.is_empty():
		return {"left": 20.0, "right": 20.0, "total": 40.0, "center_offset": 0.0}
	var s0: float = sq.anchor_s
	var s1: float = clampf(sq.anchor_s + sim.formation_lookahead * 0.5, 0.0, sq.path_length)
	var s2: float = clampf(sq.anchor_s + sim.formation_lookahead, 0.0, sq.path_length)
	var best_span: Dictionary = {}
	var best_total := INF
	for s in [s0, s1, s2]:
		var p: Vector2 = sim.map_nav.sample_path(sq.path, s)
		var h: Vector2 = sim.map_nav.heading_at(sq.path, s)
		var span: Dictionary = sim.map_nav.corridor_span_at(p, h, 120.0)
		var total := float(span.get("total", 0.0))
		if total < best_total:
			best_total = total
			best_span = span
	return best_span if not best_span.is_empty() else {"left": 20.0, "right": 20.0, "total": 40.0, "center_offset": 0.0}


func _squad_corridor(sq) -> float:
	return maxf(1.0, float(_squad_corridor_span(sq).get("total", 40.0)))


func _lateral_shift_for_span(half_w: float, span: Dictionary) -> float:
	var avail_neg := maxf(0.0, float(span.get("left", 0.0)) - 5.0)
	var avail_pos := maxf(0.0, float(span.get("right", 0.0)) - 5.0)
	if half_w > avail_neg and half_w <= avail_pos:
		return minf(half_w - avail_neg, avail_pos - half_w)
	if half_w > avail_pos and half_w <= avail_neg:
		return -minf(half_w - avail_pos, avail_neg - half_w)
	if half_w > avail_neg and half_w > avail_pos:
		return (avail_pos - avail_neg) * 0.5
	return 0.0


func _lateral_hints(living: Array, origin: Vector2, forward: Vector2) -> Dictionary:
	var dir := forward.normalized() if forward.length() > 0.001 else Vector2.RIGHT
	var normal := Vector2(-dir.y, dir.x)
	var hints: Dictionary = {}
	for u in living:
		hints[str(u.id)] = (u.pos - origin).dot(normal)
	return hints


func _reflow_squad(sq, force: bool = false) -> void:
	var living := _squad_members(sq)
	if living.is_empty():
		return
	var ids: Array = []
	var members: Array = []
	var base_cap := INF
	var effective_cap := INF
	for u in living:
		ids.append(u.id)
		members.append(_member_info(u))
		var u_spd: float = u.effective_speed(sim.elapsed)
		base_cap = minf(base_cap, u_spd)
		effective_cap = minf(effective_cap, u_spd * sim.map_nav.speed_mult_at(u.pos))
	sq.member_ids = ids
	sq.leader_id = int(living[0].id)
	sq.speed_cap = base_cap
	sq.effective_cap = effective_cap
	for u in living:
		u.move_speed_cap = base_cap
	var slot_w := FormationLayoutScript.slot_width(members, sim.formation_slot_gap)
	var row_d := FormationLayoutScript.row_depth(members, sim.formation_row_gap)
	var desired_cols := FormationLayoutScript.target_frontage(living.size(), _squad_corridor(sq), slot_w, sim.formation_edge_margin, sim.formation_max_frontage, row_d)
	var cols := desired_cols
	if force or sq.cols <= 0:
		sq.shrink_timer = 0.0
		sq.expand_timer = 0.0
	else:
		if desired_cols < sq.cols:
			sq.expand_timer = 0.0
			if sq.shrink_timer >= 0.25:
				sq.shrink_timer = 0.0
			else:
				cols = sq.cols
		elif desired_cols > sq.cols:
			sq.shrink_timer = 0.0
			if sq.expand_timer >= 0.55:
				sq.expand_timer = 0.0
			else:
				cols = sq.cols
		else:
			sq.shrink_timer = 0.0
			sq.expand_timer = 0.0
	sq.cols = cols
	var hints := _lateral_hints(living, sq.anchor_pos, sq.forward)
	var slots := FormationLayoutScript.layout(members, cols, sim.formation_mode, sim.station_rank_by_id, slot_w, row_d, hints)
	sq.slots = slots
	sq.rows = 1
	var slot_by_id: Dictionary = {}
	for slot in slots:
		slot_by_id[String(slot.get("id", ""))] = slot
		sq.rows = maxi(sq.rows, int(slot.get("row", 0)) + 1)
	sq.slot_by_id = slot_by_id
	for u in living:
		var slot: Dictionary = slot_by_id.get(str(u.id), {})
		if slot.is_empty():
			continue
		u.slot_index = int(slot.get("row", 0)) * cols + int(slot.get("col", 0))
		u.slot_row = int(slot.get("row", 0))
		u.slot_col = int(slot.get("col", 0))
		u.slot_depth = float(slot.get("depth", 0.0))
		u.slot_world = _slot_world_for(sq, slot)
		u.station_slot = u.slot_index
	sq.reflow_dirty = false


func _slot_world_for(sq, slot: Dictionary) -> Vector2:
	if sq.path.is_empty():
		return sq.target_pos
	var s: float = sq.anchor_s - float(slot.get("depth", 0.0))
	var center: Vector2
	var heading: Vector2
	if s >= 0.0:
		center = sim.map_nav.sample_path(sq.path, s)
		heading = sim.map_nav.heading_at(sq.path, s)
	else:
		heading = sim.map_nav.heading_at(sq.path, 0.0)
		center = sq.path[0] + heading * s
	var normal := Vector2(-heading.y, heading.x)
	var span: Dictionary = sim.map_nav.corridor_span_at(center, heading, 120.0)
	var slot_row := int(slot.get("row", 0))
	var half_w := maxf(absf(float(slot.get("lateral", 0.0))), float(maxi(0, sq.cols - 1)) * 0.5 * (12.0 + sim.formation_slot_gap)) + 6.0
	for other_slot in sq.slots:
		if int(other_slot.get("row", -1)) == slot_row:
			half_w = maxf(half_w, absf(float(other_slot.get("lateral", 0.0))) + 6.0)
	var shift := _lateral_shift_for_span(half_w, span)
	var pos := center + normal * (float(slot.get("lateral", 0.0)) + shift)
	if not sim.map_nav.is_circle_walkable(pos, 6.0):
		pos = sim.map_nav.snap_to_walkable(pos, 6.0, 8)
	return pos


func _terminal_slots(sq, living: Array) -> Array:
	var members: Array = []
	for u in living:
		members.append(_member_info(u))
	var slot_w := FormationLayoutScript.slot_width(members, sim.formation_slot_gap)
	var row_d := FormationLayoutScript.row_depth(members, sim.formation_row_gap)
	var target: Vector2 = sq.target_pos
	var forward: Vector2 = sq.forward if sq.forward != Vector2.ZERO else Vector2.RIGHT
	var target_span: Dictionary = sim.map_nav.corridor_span_at(target, forward, 120.0)
	var corridor: float = maxf(1.0, float(target_span.get("total", 40.0)))
	var cols := FormationLayoutScript.target_frontage(living.size(), corridor, slot_w, sim.formation_edge_margin, sim.formation_max_frontage, row_d)
	var hints := _lateral_hints(living, target, forward)
	var layout := FormationLayoutScript.layout(members, cols, sim.formation_mode, sim.station_rank_by_id, slot_w, row_d, hints)
	var row_half_w: Dictionary = {}
	for slot in layout:
		var r := int(slot.get("row", 0))
		row_half_w[r] = maxf(float(row_half_w.get(r, 0.0)), absf(float(slot.get("lateral", 0.0))) + 6.0)
	var best: Array = []
	var best_score := -1
	var best_angle := 999.0
	for angle in [0.0, 25.0, -25.0, 50.0, -50.0, 75.0, -75.0, 90.0, -90.0]:
		var dir := forward.rotated(deg_to_rad(angle))
		var normal := Vector2(-dir.y, dir.x)
		var dir_span: Dictionary = sim.map_nav.corridor_span_at(target, dir, 120.0)
		var candidate: Array = []
		var ok := 0
		var shift_sum := 0.0
		for slot in layout:
			var r := int(slot.get("row", 0))
			var hw := float(row_half_w.get(r, 6.0))
			var lat_shift := _lateral_shift_for_span(hw, dir_span)
			var pos := target - dir * float(slot.get("depth", 0.0)) + normal * (float(slot.get("lateral", 0.0)) + lat_shift)
			if not sim.map_nav.is_circle_walkable(pos, 6.0):
				pos = sim.map_nav.snap_to_walkable(pos, 6.0, 4)
			if sim.map_nav.is_circle_walkable(pos, 6.0):
				ok += 1
			candidate.append({
				"id": String(slot.get("id", "")),
				"row": r,
				"col": int(slot.get("col", 0)),
				"world": pos,
			})
			shift_sum += pos.distance_to(target)
		if ok > best_score or (ok == best_score and (absf(angle) < best_angle - 0.1 or (is_equal_approx(absf(angle), best_angle) and shift_sum < _terminal_shift(best, target)))):
			best_score = ok
			best_angle = absf(angle)
			best = candidate
	return best


func _terminal_shift(slots: Array, target: Vector2) -> float:
	var total := 0.0
	for slot in slots:
		total += Vector2(slot.get("world", target)).distance_to(target)
	return total


func _apply_terminal_slots(sq, slots: Array) -> void:
	var by_id: Dictionary = {}
	for slot in slots:
		by_id[String(slot.get("id", ""))] = slot
	sq.terminal_slots = slots
	sq.slot_by_id = by_id
	for id in sq.member_ids:
		var u: SimUnit = sim._unit_by_id(int(id))
		if u == null or not u.alive:
			continue
		var slot: Dictionary = by_id.get(str(u.id), {})
		if slot.is_empty():
			continue
		u.slot_row = int(slot.get("row", 0))
		u.slot_col = int(slot.get("col", 0))
		u.slot_world = slot.get("world", u.pos)
		u.station_slot = u.slot_row * maxi(1, sq.cols) + u.slot_col


func _install_group_rejoin_paths(living: Array) -> void:
	var threshold := maxf(80.0, sim.formation_regroup_distance)
	for u in living:
		if not u.nav_path.is_empty() or u.slot_world == Vector2.ZERO:
			continue
		if u.pos.distance_to(u.slot_world) <= threshold:
			continue
		var path: PackedVector2Array = sim.map_nav.find_path(u.pos, u.slot_world, u.body_width * 0.5, 0.1)
		if path.size() >= 2:
			u.nav_path = path
			u.nav_index = 0


func update_squads(dt: float = 0.05) -> void:
	for squad_id in states.keys():
		var sq = states[squad_id]
		var living := _squad_members(sq)
		if living.is_empty():
			states.erase(squad_id)
			continue
		sq.member_ids = []
		var base_cap := INF
		var effective_cap := INF
		for u in living:
			sq.member_ids.append(u.id)
			var u_spd: float = u.effective_speed(sim.elapsed)
			base_cap = minf(base_cap, u_spd)
			effective_cap = minf(effective_cap, u_spd * sim.map_nav.speed_mult_at(u.pos))
		sq.leader_id = int(living[0].id)
		sq.speed_cap = base_cap
		sq.effective_cap = effective_cap
		for u in living:
			u.move_speed_cap = base_cap
			u.squad_state = sq.state

		if sq.arrived:
			if sq.terminal_slots.is_empty():
				_apply_terminal_slots(sq, _terminal_slots(sq, living))
			if sq.state == "holding":
				for u in living:
					u.squad_state = "holding"
					u.move_priority = false
					u.group_arrived = true
					u.guard_pos = u.slot_world
					u.has_guard_pos = true
				continue
			_install_group_rejoin_paths(living)
			var all_close := true
			for u in living:
				if u.pos.distance_to(u.slot_world) > maxf(5.0, sim.squad_slot_tolerance):
					all_close = false
					break
			sq.arrive_time += dt
			if all_close:
				sq.state = "holding"
				for u in living:
					u.hold_position = true
					u.explicit_hold = false
					u.guard_pos = u.slot_world
					u.has_guard_pos = true
					u.move_priority = false
					u.group_arrived = true
					u.squad_state = "holding"
					u.state = "hold"
					u.nav_path = PackedVector2Array()
					u.nav_index = 0
					u.has_goal = false
			else:
				sq.state = "forming"
				for u in living:
					u.squad_state = "forming"
					u.move_priority = true
					u.group_arrived = true
			continue

		var cur_members: Array = []
		for u in living:
			cur_members.append(_member_info(u))
		var cur_slot_w := FormationLayoutScript.slot_width(cur_members, sim.formation_slot_gap)
		var cur_row_d := FormationLayoutScript.row_depth(cur_members, sim.formation_row_gap)
		var cur_span := _squad_corridor_span(sq)
		var cur_width := maxf(1.0, float(cur_span.get("total", 40.0)))
		var cur_desired_cols := FormationLayoutScript.target_frontage(living.size(), cur_width, cur_slot_w, sim.formation_edge_margin, sim.formation_max_frontage, cur_row_d)
		if cur_desired_cols < sq.cols:
			sq.expand_timer = 0.0
			var hard_narrow: bool = cur_desired_cols == 1 and cur_width < cur_slot_w + float(sim.formation_edge_margin) * 2.0
			sq.shrink_timer += dt * (2.0 if hard_narrow else 1.0)
		elif cur_desired_cols > sq.cols:
			sq.shrink_timer = 0.0
			var expand_min_w: float = float(sq.cols + 1) * cur_slot_w + float(sim.formation_edge_margin) * 2.0 + 10.0
			if cur_width >= expand_min_w:
				sq.expand_timer += dt
			else:
				sq.expand_timer = 0.0
		else:
			sq.shrink_timer = 0.0
			sq.expand_timer = 0.0

		sq.refresh_timer -= dt
		if sq.reflow_dirty or sq.refresh_timer <= 0.0:
			_reflow_squad(sq, false)
			sq.refresh_timer = sim.formation_refresh

		var max_error := 0.0
		for u in living:
			if u.slot_world != Vector2.ZERO:
				max_error = maxf(max_error, u.pos.distance_to(u.slot_world))
		var cohesion := clampf(1.0 - max_error / maxf(1.0, sim.formation_regroup_distance), 0.0, 1.0)
		var factor := lerpf(sim.formation_slow_floor, 1.0, cohesion)
		sq.anchor_speed = effective_cap * factor
		var new_s: float = sq.anchor_s + sq.anchor_speed * dt
		if new_s >= sq.path_length - 0.01:
			new_s = sq.path_length
			sq.anchor_s = new_s
			sq.anchor_pos = sim.map_nav.sample_path(sq.path, new_s)
			sq.forward = sim.map_nav.heading_at(sq.path, maxf(0.0, new_s - 0.1))
			sq.arrived = true
			sq.arrive_time = 0.0
			sq.state = "forming"
			_apply_terminal_slots(sq, _terminal_slots(sq, living))
			for u in living:
				u.group_arrived = true
				u.squad_state = "forming"
				u.move_priority = true
			continue
		sq.anchor_s = new_s
		sq.anchor_pos = sim.map_nav.sample_path(sq.path, new_s)
		sq.forward = sim.map_nav.heading_at(sq.path, new_s)
		for u in living:
			var slot: Dictionary = sq.slot_by_id.get(str(u.id), {})
			if not slot.is_empty():
				u.slot_world = _slot_world_for(sq, slot)
		var state := "forming" if max_error > sim.formation_regroup_distance * 0.75 else "moving"
		for u in living:
			if u.target_id >= 0:
				state = "fighting"
				break
		sq.state = state
		for u in living:
			u.squad_state = state
	sync_mirror()


func follow_group_rejoin(u: SimUnit, dt: float) -> void:
	if u.nav_path.is_empty():
		return
	while u.nav_index < u.nav_path.size() and u.pos.distance_to(u.nav_path[u.nav_index]) <= maxf(4.0, u.body_width * 0.4):
		u.nav_index += 1
	if u.nav_index >= u.nav_path.size():
		u.nav_path = PackedVector2Array()
		u.nav_index = 0
		return
	steer_toward(u, u.nav_path[u.nav_index], dt)
	u.state = "regroup"


func follow_nav_path(u: SimUnit, dt: float) -> void:
	if u.nav_path.is_empty():
		return
	while u.nav_index < u.nav_path.size() and u.pos.distance_to(u.nav_path[u.nav_index]) <= maxf(3.0, u.body_width * 0.35):
		u.nav_index += 1
	if u.nav_index >= u.nav_path.size():
		u.nav_path = PackedVector2Array()
		u.nav_index = 0
		if u.team == sim.PLAYER and u.has_goal:
			u.guard_pos = u.goal_pos
			u.has_guard_pos = true
		u.has_goal = false
		u.state = "hold"
		return
	steer_toward(u, u.nav_path[u.nav_index], dt)
	u.state = "advance"


func _nearest_alive_base(team: int, from_pos: Vector2) -> RefCounted:
	var best: RefCounted = null
	var best_dist := INF
	for base_id in sim.bases:
		var base = sim.bases[base_id]
		if base.team != team or not base.is_alive():
			continue
		var d := from_pos.distance_to(base.pos)
		if d < best_dist:
			best_dist = d
			best = base
	return best


func _nearby_high_ground(from_pos: Vector2, base_pos: Vector2) -> Vector2:
	var cur_cell: Vector2i = sim.map_data.world_to_cell(from_pos)
	var base_dist := from_pos.distance_to(base_pos)
	var best := Vector2.ZERO
	var best_d := 60.0
	for dy in range(-3, 4):
		for dx in range(-3, 4):
			var c := Vector2i(cur_cell.x + dx, cur_cell.y + dy)
			if not sim.map_nav.is_walkable_cell(c):
				continue
			if sim.map_data.terrain_char_at_world(sim.map_nav.cell_center(c)) != "h":
				continue
			var cp: Vector2 = sim.map_nav.cell_center(c)
			var d := from_pos.distance_to(cp)
			if d < best_d and cp.distance_to(base_pos) <= base_dist + 20.0:
				best_d = d
				best = cp
	return best


func _advance_enemy_checkpoints(u: SimUnit, checkpoints: Array, base_pos: Vector2) -> void:
	if checkpoints.is_empty() or u.checkpoint_index >= checkpoints.size():
		return
	for k in range(checkpoints.size() - 1, u.checkpoint_index - 1, -1):
		var cp: Dictionary = checkpoints[k]
		var cp_pos: Vector2 = cp.get("pos", Vector2.ZERO)
		var cp_r := float(cp.get("radius", 85.0))
		if u.pos.distance_to(cp_pos) <= cp_r:
			u.checkpoint_index = k + 1
			break
	while u.checkpoint_index < checkpoints.size():
		var cp: Dictionary = checkpoints[u.checkpoint_index]
		var cp_pos: Vector2 = cp.get("pos", Vector2.ZERO)
		var d_u_base := u.pos.distance_to(base_pos)
		var d_cp_base := cp_pos.distance_to(base_pos)
		var d_u_cp := u.pos.distance_to(cp_pos)
		if d_u_base < d_cp_base * 0.85 and d_u_base < d_u_cp:
			u.checkpoint_index += 1
		else:
			break


func follow_enemy_flow(u: SimUnit, dt: float) -> bool:
	var nearest_base = _nearest_alive_base(sim.PLAYER, u.pos)
	if nearest_base == null:
		return false
	var cps: Array = sim.map_data.spawn_checkpoints(u.route_id)
	_advance_enemy_checkpoints(u, cps, nearest_base.pos)
	if u.checkpoint_index < cps.size():
		var cp: Dictionary = cps[u.checkpoint_index]
		var cp_pos: Vector2 = cp.get("pos", Vector2.ZERO)
		var cp_r := float(cp.get("radius", 85.0))
		var zone_key := "cp:%s:%d" % [u.route_id, u.checkpoint_index]
		var zfield: Dictionary = sim.map_nav.get_zone_flow_field(zone_key, cp_pos, cp_r)
		var ztarget: Vector2 = sim.map_nav.sample_flow_target(zfield, u.pos, 40.0)
		if ztarget == Vector2.ZERO:
			if u.pos.distance_to(cp_pos) <= cp_r + sim.map_data.cell_size:
				u.checkpoint_index += 1
			else:
				steer_toward(u, cp_pos, dt)
				u.state = "advance"
				return true
		else:
			steer_toward(u, ztarget, dt)
			u.state = "advance"
			return true

	# Lightweight enemy tactical AI: ranged units opportunistically step onto nearby high ground.
	if u.attack_type == "ranged" and not u.is_boss and sim.map_data.elevation_at_world(u.pos) <= 0:
		var hg_pos := _nearby_high_ground(u.pos, nearest_base.pos)
		if hg_pos != Vector2.ZERO:
			steer_toward(u, hg_pos, dt)
			u.state = "advance"
			return true

	# Final base push: direct pull without local avoidance near base to avoid oscillation.
	if u.pos.distance_to(nearest_base.pos) <= float(nearest_base.radius) + sim.map_data.cell_size * 1.5:
		steer_toward(u, nearest_base.pos, dt, false)
		u.state = "advance"
		return true
	var goals: Array = sim.alive_base_positions(sim.PLAYER)
	var field: Dictionary = sim.map_nav.get_flow_field(sim.base_flow_key(sim.PLAYER), goals)
	var target_pos: Vector2 = sim.map_nav.sample_flow_target(field, u.pos, 40.0)
	if target_pos == Vector2.ZERO:
		steer_toward(u, nearest_base.pos, dt, false)
	else:
		steer_toward(u, target_pos, dt)
	u.state = "advance"
	return true


func steer_toward(u: SimUnit, target: Vector2, dt: float, allow_avoid: bool = true) -> void:
	var delta := target - u.pos
	var distance := delta.length()
	if distance <= 0.5:
		return
	var speed: float = minf(u.effective_speed(sim.elapsed), u.move_speed_cap) * sim.map_nav.speed_mult_at(u.pos)
	if speed <= 0.0:
		return
	var desired := delta / distance
	var avoid := _local_avoidance(u) if allow_avoid else Vector2.ZERO
	var avoid_weight: float = sim.local_avoid_weight if allow_avoid else 0.0
	var ahead_pos := u.pos + desired * minf(distance, sim.map_data.cell_size)
	var span_here := float(sim.map_nav.corridor_span_at(u.pos, desired, 60.0).get("total", 0.0))
	var span_ahead := float(sim.map_nav.corridor_span_at(ahead_pos, desired, 60.0).get("total", 0.0))
	if span_here < u.body_width * 1.8 or span_ahead < u.body_width * 1.8:
		avoid_weight = 0.0
	desired = (desired + avoid * avoid_weight)
	if desired.length() < 0.001:
		desired = delta / distance
	desired = desired.normalized()
	var step := minf(speed * dt, distance)
	var moved := _try_step(u, desired, step)
	if not moved:
		var probe_dist: float = sim.map_data.cell_size * 0.75
		var clear_pos: float = sim.map_nav.clearance_at(u.pos + desired.rotated(PI * 0.25) * probe_dist)
		var clear_neg: float = sim.map_nav.clearance_at(u.pos + desired.rotated(-PI * 0.25) * probe_dist)
		var sign_value: float
		if absf(clear_pos - clear_neg) > 0.05:
			sign_value = 1.0 if clear_pos > clear_neg else -1.0
		else:
			sign_value = -1.0 if (u.id % 2) == 0 else 1.0
		for angle in [30.0 * sign_value, -30.0 * sign_value, 60.0 * sign_value, -60.0 * sign_value, 90.0 * sign_value, -90.0 * sign_value, 135.0 * sign_value, -135.0 * sign_value]:
			if _try_step(u, desired.rotated(deg_to_rad(angle)), step * 0.8):
				moved = true
				break
	if not moved:
		var center: Vector2 = sim.map_nav.cell_center(sim.map_data.world_to_cell(u.pos))
		var to_center := center - u.pos
		if to_center.length() > 0.5:
			moved = _try_step(u, to_center.normalized(), minf(step * 0.8, to_center.length()))
	if not moved:
		u.stuck_time += dt
	else:
		u.stuck_time = 0.0


func _try_step(u: SimUnit, direction: Vector2, step: float) -> bool:
	var candidate := u.pos + direction * step
	if _position_blocked(u, candidate):
		var dx := direction.x * step
		var dy := direction.y * step
		var x_ok := absf(dx) > 0.05 and not _position_blocked(u, u.pos + Vector2(dx, 0.0))
		var y_ok := absf(dy) > 0.05 and not _position_blocked(u, u.pos + Vector2(0.0, dy))
		if x_ok and y_ok:
			if absf(dx) > absf(dy) + 0.01:
				candidate = u.pos + Vector2(dx, 0.0)
			elif absf(dy) > absf(dx) + 0.01:
				candidate = u.pos + Vector2(0.0, dy)
			else:
				var cx: float = sim.map_nav.clearance_at(u.pos + Vector2(dx, 0.0))
				var cy: float = sim.map_nav.clearance_at(u.pos + Vector2(0.0, dy))
				candidate = u.pos + (Vector2(dx, 0.0) if cx >= cy else Vector2(0.0, dy))
		elif x_ok:
			candidate = u.pos + Vector2(dx, 0.0)
		elif y_ok:
			candidate = u.pos + Vector2(0.0, dy)
		else:
			return false
	if candidate.distance_to(u.pos) <= 0.01:
		return false
	u.set_position(candidate)
	return true


func _position_blocked(u: SimUnit, pos: Vector2) -> bool:
	if not sim.map_nav.is_circle_walkable(pos, u.body_width * 0.5):
		return true
	for prop in sim.map_data.props:
		if not bool(prop.get("blocking", false)):
			continue
		var radius := float(prop.get("radius", 8.0))
		if pos.distance_to(prop.get("pos", Vector2.ZERO)) < radius + u.body_width * 0.2:
			return true
	return false


func _local_avoidance(u: SimUnit) -> Vector2:
	var push := Vector2.ZERO
	var search_r := maxf(sim.local_avoid_radius, u.body_width + 18.0)
	var neighbors: Array = sim.spatial_grid.query_radius(u.pos, search_r, u.team)
	for other in neighbors:
		if other == u or not other.alive:
			continue
		var d := u.pos.distance_to(other.pos)
		var min_dist := maxf(14.0, (u.body_width + other.body_width) * 0.5 + 4.0)
		if d <= 0.01:
			push += Vector2.RIGHT if (u.id % 2) == 0 else Vector2.LEFT
			continue
		if d < min_dist:
			var weight := 1.0 if other.hold_position else 0.45
			push += (u.pos - other.pos) / d * (1.0 - d / min_dist) * weight
	for prop in sim.map_data.props:
		if not bool(prop.get("blocking", false)):
			continue
		var prop_pos: Vector2 = prop.get("pos", Vector2.ZERO)
		var d := u.pos.distance_to(prop_pos)
		var min_dist := float(prop.get("radius", 8.0)) + u.body_width * 0.55
		if d > 0.01 and d < min_dist:
			push += (u.pos - prop_pos) / d * (1.0 - d / min_dist)
	return push.limit_length(1.0)
