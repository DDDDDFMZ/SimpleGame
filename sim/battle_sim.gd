class_name BattleSim
extends RefCounted

const PLAYER := 0
const ENEMY := 1
const TICK_DT := 0.05
const TICK_HZ := 20.0
const SQUAD_TRAIL_STEP := 2.0
const SQUAD_TRAIL_KEEP := 1200.0
const SQUAD_WAIT_LIMIT := 2.5
const MapNavScript := preload("res://sim/map_nav.gd")
const FormationLayoutScript := preload("res://sim/formation_layout.gd")
const TERRAIN_REFRESH := 0.05

var seed: int = 1
var rng := RandomNumberGenerator.new()
var tick_count: int = 0
var elapsed: float = 0.0

var units: Array = []
var projectiles: Array = []
var commands: Array = []
var data: GameData
var unit_defs: Dictionary = {}
var guild_defs: Dictionary = {}
var origin_defs: Dictionary = {}
var unit_order: Array = []
var guild_order: Array = []
var origin_order: Array = []
var origin_id: String = "iron_veteran"
var origin_guild: String = "iron"
var origin_name: String = "铁誓旧部"
var origin_free_tier0: bool = true
var company_veteran_id: String = "company_veteran"
var promo_kills: Array = [1, 3, 5]
var promo_cost: Array = [40, 80, 120]
var counter_matrix: Dictionary = {}
var next_id: int = 1
var next_projectile_id: int = 1

var map_data: MapData
var map_graph: MapGraph
var map_nav: RefCounted
var map_snapshot: Dictionary = {}
var world_width: float = 1600.0
var world_height: float = 900.0
var player_spawns: Array = []
var enemy_spawns: Array = []
var base_nodes: Array = ["", ""]
var base_hp: Array = [20, 20]
var base_hp_max: int = 20
var base_damage: int = 1
var rallies: Dictionary = {}
var station_order: Array = []
var station_rank_by_id: Dictionary = {}
var edge_slot_width: float = 14.0
var edge_slot_padding: float = 1.0
var station_spacing: float = 16.0
var squad_slot_tolerance: float = 3.0
var squad_regroup_distance: float = 80.0
var assist_radius: float = 150.0
var vision_radius: float = 180.0
var target_range_mult: float = 1.2
var threat_memory: float = 2.5
var lateral_speed: float = 30.0
var unit_clusters: Dictionary = {}
var squads: Dictionary = {}
var next_squad_id: int = 1
var formation_mode: String = "auto"
var formation_slot_gap: float = 4.0
var formation_row_gap: float = 6.0
var formation_edge_margin: float = 4.0
var formation_lookahead: float = 80.0
var formation_refresh: float = 0.25
var formation_slow_floor: float = 0.35
var formation_max_frontage: int = 8
var formation_regroup_distance: float = 80.0
var local_avoid_radius: float = 24.0
var local_avoid_weight: float = 0.55
var stuck_sidestep_time: float = 0.6
var stuck_rejoin_time: float = 1.5
var base_arrival_padding: float = 4.0
var ambush_setup_time: float = 1.0
var ambush_detect_radius: float = 64.0
var ambush_damage_mult: float = 1.35
var ambush_reveal_time: float = 2.0
var route_paths: Dictionary = {}
var enemy_route_paths: Dictionary = {}

var gold: float = 150.0
var stipend: float = 2.5
var pop_max: int = 8
var spawn_cd: Dictionary = {}
var patron_id: String = ""
var patron_name: String = ""
var patron_rank: int = 0
var patron_gold_bonus: int = 0
var patron_pop_bonus: int = 0
var patron_support_slots: int = -1
var contract_term: String = ""
var contract_text: String = ""
var contract_gold_bonus: int = 0
var contract_pop_bonus: int = 0
var contract_cost_mult: float = 1.0
var charter_used: int = 0
var charter_counts: Dictionary = {}
var player_units_lost: int = 0

var fame: int = 0
var target_kills: int = 0
var target_total: int = 0
var target_leaks: int = 0
var leaks_by_unit: Dictionary = {}
var leaks_by_route: Dictionary = {}
var leaks_by_edge: Dictionary = {}
var leaks_by_wave: Dictionary = {}
var gold_spent_units: int = 0
var gold_spent_guilds: int = 0
var gold_spent_promote: int = 0
var rep_rank: int = 0
var guild_tier: Dictionary = {}
var guild_usage: Dictionary = {}
var meta_unlocked_guilds: Array = []
var guild_favor: Dictionary = {}
var level_available_guilds: Array = []

var level: Dictionary = {}
var waves: Array = []
var next_wave_index: int = 0
var wave_count: int = 0
var wave_message: String = ""
var message_timer: float = 0.0
var last_error: String = ""
var error_timer: float = 0.0
var defense_mode: bool = false
var endless_mode: bool = false
var economy_enabled: bool = true
var endless_wave: int = 0
var endless_timer: float = 10.0
var kills: int = 0
var score: int = 0

var finished: bool = false
var winner: int = -1


func _init(p_seed: int = 1, p_base_hp: int = 20, p_base_damage: int = 1, p_level: Dictionary = {}, p_economy: bool = true, p_profile: Dictionary = {}, p_data: GameData = null) -> void:
	seed = p_seed
	rng.seed = seed
	level = p_level
	economy_enabled = p_economy
	data = p_data
	if data == null:
		data = GameData.new()
		data.load_all()
	unit_defs = data.unit_defs
	guild_defs = data.guild_defs
	origin_defs = data.origin_defs
	unit_order = data.unit_order
	guild_order = data.guild_order
	origin_order = data.origin_order
	var wants_origin := p_profile.has("origin_id")
	origin_id = String(p_profile.get("origin_id", ""))
	if wants_origin:
		if not origin_defs.has(origin_id) and not origin_order.is_empty():
			origin_id = String(origin_order[0])
		wants_origin = origin_defs.has(origin_id)
	if wants_origin:
		var origin_def: Dictionary = origin_defs[origin_id]
		origin_guild = String(origin_def.get("starting_guild", ""))
		origin_name = String(origin_def.get("name_cn", origin_id))
		origin_free_tier0 = bool(origin_def.get("free_tier0", true))
		company_veteran_id = String(origin_def.get("company_veteran", "company_veteran"))
	else:
		origin_id = ""
		origin_guild = ""
		origin_name = ""
		origin_free_tier0 = false
		company_veteran_id = ""
	patron_id = String(p_profile.get("patron_id", ""))
	patron_rank = int(p_profile.get("patron_rank", 0))
	var patron_bonus: Variant = p_profile.get("patron_bonus", {})
	if patron_bonus is Dictionary:
		patron_gold_bonus = int(patron_bonus.get("gold", 0))
		patron_pop_bonus = int(patron_bonus.get("pop", 0))
		patron_support_slots = int(patron_bonus.get("support_slots", -1))
	patron_name = String(p_profile.get("patron_name", patron_id))
	contract_term = String(p_profile.get("contract_term", ""))
	contract_text = String(p_profile.get("contract_text", ""))
	var contract_bonus: Variant = p_profile.get("contract_bonus", {})
	if contract_bonus is Dictionary:
		contract_gold_bonus = int(contract_bonus.get("gold", 0))
		contract_pop_bonus = int(contract_bonus.get("pop", 0))
		contract_cost_mult = maxf(0.1, float(contract_bonus.get("cost_mult", 1.0)))
	promo_kills = data.get_balance("promo_kills", [1, 3, 5])
	promo_cost = data.get_balance("promo_cost", [40, 80, 120])
	counter_matrix = data.counters
	pop_max = int(data.get_balance("base_pop", 8))
	edge_slot_width = float(data.get_balance("road_slot_width", 14.0))
	edge_slot_padding = float(data.get_balance("road_slot_padding", 1.0))
	station_spacing = float(data.get_balance("squad_spacing", 16.0))
	squad_slot_tolerance = float(data.get_balance("squad_slot_tolerance", 3.0))
	squad_regroup_distance = float(data.get_balance("squad_regroup_distance", 80.0))
	assist_radius = float(data.get_balance("assist_radius", 150.0))
	vision_radius = float(data.get_balance("vision_radius", 180.0))
	target_range_mult = float(data.get_balance("target_range_mult", 1.2))
	threat_memory = float(data.get_balance("threat_memory", 2.5))
	lateral_speed = float(data.get_balance("lateral_speed", 30.0))

	map_data = data.map_for_level(level)
	map_nav = MapNavScript.new(map_data, data.terrain_defs)
	map_snapshot = map_data.to_snapshot()
	world_width = map_data.world_width
	world_height = map_data.world_height
	base_nodes = [map_data.base_node_id(PLAYER), map_data.base_node_id(ENEMY)]
	player_spawns = map_data.spawns_for_team(PLAYER)
	enemy_spawns = map_data.spawns_for_team(ENEMY)
	formation_mode = String(p_profile.get("formation_mode", "auto"))
	if formation_mode != "custom":
		formation_mode = "auto"
	formation_slot_gap = float(data.get_balance("formation_slot_gap", 4.0))
	formation_row_gap = float(data.get_balance("formation_row_gap", 6.0))
	formation_edge_margin = float(data.get_balance("formation_edge_margin", 4.0))
	formation_lookahead = float(data.get_balance("formation_lookahead", 80.0))
	formation_refresh = float(data.get_balance("formation_refresh", 0.25))
	formation_slow_floor = float(data.get_balance("formation_slow_floor", 0.35))
	formation_max_frontage = int(data.get_balance("formation_max_frontage", 8))
	formation_regroup_distance = float(data.get_balance("formation_regroup_distance", 80.0))
	local_avoid_radius = float(data.get_balance("local_avoid_radius", 24.0))
	local_avoid_weight = float(data.get_balance("local_avoid_weight", 0.55))
	stuck_sidestep_time = float(data.get_balance("stuck_sidestep_time", 0.6))
	stuck_rejoin_time = float(data.get_balance("stuck_rejoin_time", 1.5))
	base_arrival_padding = float(data.get_balance("base_arrival_padding", 4.0))
	ambush_setup_time = float(data.get_balance("ambush_setup_time", 1.0))
	ambush_detect_radius = float(data.get_balance("ambush_detect_radius", 64.0))
	ambush_damage_mult = float(data.get_balance("ambush_damage_mult", 1.35))
	ambush_reveal_time = float(data.get_balance("ambush_reveal_time", 2.0))
	station_order = _build_station_order(p_profile)
	for i in range(station_order.size()):
		station_rank_by_id[String(station_order[i])] = i
	squads.clear()
	route_paths.clear()
	enemy_route_paths.clear()
	for spawn_data in player_spawns:
		var spawn_id := String(spawn_data.get("id", ""))
		var rally_pos := map_data.spawn_rally(spawn_id)
		rallies[spawn_id] = {
			"pos": rally_pos,
			"custom": false,
		}
		route_paths[spawn_id] = map_nav.find_path(spawn_data.get("pos", Vector2.ZERO), rally_pos, 6.0)
	for spawn_data in enemy_spawns:
		var spawn_id := String(spawn_data.get("id", ""))
		enemy_route_paths[spawn_id] = map_nav.route_path(spawn_id, PLAYER)
	for spawn_data in player_spawns + enemy_spawns:
		spawn_cd[String(spawn_data.get("id", ""))] = {}

	base_hp_max = int(level.get("base_hp", p_base_hp))
	base_damage = int(level.get("base_damage", p_base_damage))
	base_hp = [base_hp_max, base_hp_max]
	stipend = float(level.get("stipend", 2.5))
	gold = float(level.get("starting_gold", 150.0)) + patron_gold_bonus + contract_gold_bonus

	waves = level.get("waves", [])
	wave_count = waves.size()
	for wave in waves:
		for spawn in wave.get("spawns", []):
			if bool(spawn.get("target", false)):
				target_total += int(spawn.get("count", 1))
	var level_mode := String(level.get("mode", ""))
	defense_mode = level_mode == "defense" or level_mode == "endless"
	endless_mode = level_mode == "endless"
	wave_message = _preferred_text(level, "intro_message_cn", "intro_message")
	message_timer = 4.0

	meta_unlocked_guilds = p_profile.get("unlocked_guilds", [])
	guild_favor = p_profile.get("guild_favor", {})
	level_available_guilds = (level.get("available_guilds", guild_order) as Array).duplicate()
	if origin_guild != "" and not level_available_guilds.has(origin_guild):
		level_available_guilds.append(origin_guild)
	for guild_id in guild_order:
		guild_tier[guild_id] = 0 if origin_guild != "" and origin_free_tier0 and guild_id == origin_guild else -1
		guild_usage[guild_id] = 0
	_recompute_cap()
	pop_max += patron_pop_bonus + contract_pop_bonus
	if origin_guild != "":
		_spawn_company_veteran()
	var preselected: Variant = p_profile.get("preselected_support", [])
	if preselected is Array:
		for value in preselected:
			_spawn_preselected_support(String(value))


func _station_eligible(def_id: String) -> bool:
	if not unit_defs.has(def_id):
		return false
	var def: Dictionary = unit_defs[def_id]
	return bool(def.get("recruitable", true)) and not bool(def.get("hidden", false))


func _build_station_order(profile: Dictionary) -> Array:
	var result: Array = []
	var custom: Variant = profile.get("station_order", [])
	if custom is Array:
		for value in custom:
			var def_id := String(value)
			if _station_eligible(def_id) and not result.has(def_id):
				result.append(def_id)
	var defaults: Array = unit_order.duplicate()
	defaults.sort_custom(func(a, b) -> bool:
		var da: Dictionary = unit_defs.get(String(a), {})
		var db: Dictionary = unit_defs.get(String(b), {})
		var ra := int(da.get("station_rank", 99))
		var rb := int(db.get("station_rank", 99))
		if ra == rb:
			return String(a) < String(b)
		return ra < rb
	)
	for def_id in defaults:
		if _station_eligible(String(def_id)) and not result.has(def_id):
			result.append(String(def_id))
	return result


func set_station_order(order: Array) -> void:
	station_order = _build_station_order({"station_order": order})
	station_rank_by_id.clear()
	for i in range(station_order.size()):
		station_rank_by_id[String(station_order[i])] = i
	for u in units:
		u.station_rank = int(station_rank_by_id.get(u.def_id, 99))


func set_formation_mode(mode: String) -> void:
	formation_mode = "custom" if mode == "custom" else "auto"
	for squad_id in squads:
		var squad: Dictionary = squads[squad_id]
		squad["reflow_dirty"] = true


func _guild_is_unlocked(guild_id: String) -> bool:
	if not guild_defs.has(guild_id):
		return false
	if not level_available_guilds.has(guild_id):
		return false
	if origin_guild != "" and guild_id == origin_guild:
		return true
	if meta_unlocked_guilds.is_empty():
		return true
	return meta_unlocked_guilds.has(guild_id)


func _unit_unlocked(def_id: String) -> bool:
	if not unit_defs.has(def_id):
		return false
	var def: Dictionary = unit_defs[def_id]
	if not bool(def.get("recruitable", true)):
		return false
	var guild_id := String(def.get("guild", ""))
	if not _guild_is_unlocked(guild_id):
		return false
	return int(guild_tier.get(guild_id, -1)) >= int(def.get("relation_tier", 0))


func _favor_level(guild_id: String) -> int:
	var points := int(guild_favor.get(guild_id, 0))
	var raw: Variant = data.get_balance("favor_level_thresholds", [])
	if not (raw is Array):
		return 0
	var level := 0
	for threshold in raw:
		if points >= int(threshold):
			level += 1
	return level


func _effective_def(def_id: String) -> Dictionary:
	var d: Dictionary = unit_defs[def_id].duplicate(true)
	var guild_id := String(d.get("guild", ""))
	var favor_level := _favor_level(guild_id)
	if favor_level > 0:
		var stat_per_level := float(data.get_balance("favor_level_hp_damage", 0.02))
		var cost_per_level := float(data.get_balance("favor_level_cost", 0.01))
		var stat_mult := 1.0 + stat_per_level * favor_level
		var cost_mult := maxf(0.5, 1.0 - cost_per_level * favor_level)
		d["hp"] = float(d.get("hp", 100.0)) * stat_mult
		d["damage"] = float(d.get("damage", 10.0)) * stat_mult
		d["cost"] = int(round(float(d.get("cost", 0)) * cost_mult))
	if int(guild_tier.get(guild_id, -1)) >= 3 and guild_defs.has(guild_id):
		var bonus: Dictionary = guild_defs[guild_id].get("t3_bonus", {})
		d["hp"] = float(d.get("hp", 100.0)) * float(bonus.get("hp_mult", 1.0))
		d["damage"] = float(d.get("damage", 10.0)) * float(bonus.get("damage_mult", 1.0))
		d["range"] = float(d.get("range", 0.0)) * float(bonus.get("range_mult", 1.0))
		d["heal_amount"] = float(d.get("heal_amount", 0.0)) * float(bonus.get("heal_mult", 1.0))
	if contract_cost_mult != 1.0:
		d["cost"] = int(round(float(d.get("cost", 0)) * contract_cost_mult))
	return d


func _resolve_spawn(team: int, route_value: Variant) -> Dictionary:
	var list: Array = player_spawns if team == PLAYER else enemy_spawns
	if list.is_empty():
		return {}
	if route_value is String:
		var spawn_data := map_data.spawn(String(route_value))
		if not spawn_data.is_empty() and int(spawn_data.get("team", -1)) == team:
			return spawn_data
		return {}
	if route_value is int or route_value is float:
		var index := posmod(int(route_value), list.size())
		return list[index]
	return list[0]


func queue_spawn(team: int, route: Variant, def_id: String, elite: bool = false) -> void:
	if finished:
		return
	if not unit_defs.has(def_id):
		_error("未知职业")
		return
	var spawn_data := _resolve_spawn(team, route)
	if spawn_data.is_empty():
		_error("路线无效")
		return
	commands.append({"type": "spawn", "team": team, "route": String(spawn_data.get("id", "")), "def_id": def_id, "elite": elite})


func queue_charter_spawn(def_id: String, route: Variant) -> void:
	if finished:
		return
	if not unit_defs.has(def_id):
		_error("未知援军")
		return
	commands.append({"type": "charter_spawn", "def_id": def_id, "route": route})


func queue_guild_action(guild_id: String) -> void:
	if finished or not guild_defs.has(guild_id):
		return
	commands.append({"type": "guild_action", "guild": guild_id})


func queue_promote() -> void:
	if finished or rep_rank >= promo_kills.size():
		return
	commands.append({"type": "promote"})


func queue_set_rally(route: Variant, world_pos: Vector2) -> void:
	if finished:
		return
	var spawn_data := _resolve_spawn(PLAYER, route)
	if spawn_data.is_empty():
		return
	commands.append({
		"type": "rally",
		"route": String(spawn_data.get("id", "")),
		"pos": world_pos,
	})


func queue_set_advance_line(route: Variant, x: float) -> void:
	# Compatibility for old autoplay/debug callers: keep each spawn route on
	# its own lane height instead of projecting every route onto the base row.
	var spawn_data := _resolve_spawn(PLAYER, route)
	if spawn_data.is_empty():
		return
	var pos: Vector2 = spawn_data.get("pos", Vector2(x, map_data.base_y(PLAYER)))
	queue_set_rally(String(spawn_data.get("id", "")), Vector2(x, pos.y))


func queue_move_squad(unit_ids: Array, world_pos: Variant) -> void:
	if finished:
		return
	var pos := _as_world_pos(world_pos)
	commands.append({"type": "move_squad", "ids": unit_ids.duplicate(), "pos": pos})


func queue_hold_squad(unit_ids: Array) -> void:
	if finished:
		return
	commands.append({"type": "hold_squad", "ids": unit_ids.duplicate()})


func queue_return_squad(unit_ids: Array) -> void:
	if finished:
		return
	commands.append({"type": "return_squad", "ids": unit_ids.duplicate()})


func _as_world_pos(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2(float(value), map_data.base_y(PLAYER))


func tick() -> void:
	if finished:
		return
	elapsed += TICK_DT
	if economy_enabled:
		gold += stipend * TICK_DT
	_update_cooldowns(TICK_DT)
	_update_timers(TICK_DT)
	_apply_commands()
	_update_waves()
	_update_squads(TICK_DT)
	_build_combat_clusters()
	for u in units:
		if u.alive:
			_update_unit(u, TICK_DT)
	_update_projectiles(TICK_DT)
	_cleanup_dead()
	_check_finished()
	if endless_mode:
		score = endless_wave * 100 + kills * 10 + int(base_hp[PLAYER]) * 50
	tick_count += 1


func _update_cooldowns(dt: float) -> void:
	for route_id in spawn_cd:
		var cooldowns: Dictionary = spawn_cd[route_id]
		for def_id in cooldowns.keys():
			var remaining := float(cooldowns[def_id]) - dt
			if remaining <= 0.0:
				cooldowns.erase(def_id)
			else:
				cooldowns[def_id] = remaining


func _update_timers(dt: float) -> void:
	if message_timer > 0.0:
		message_timer = maxf(0.0, message_timer - dt)
		if message_timer == 0.0:
			wave_message = ""
	if error_timer > 0.0:
		error_timer = maxf(0.0, error_timer - dt)
		if error_timer == 0.0:
			last_error = ""


func _apply_commands() -> void:
	for cmd in commands:
		match String(cmd.get("type", "")):
			"spawn":
				_spawn_unit(int(cmd["team"]), String(cmd["route"]), String(cmd["def_id"]), bool(cmd.get("elite", false)))
			"charter_spawn":
				_apply_charter_spawn(String(cmd["def_id"]), cmd.get("route", 0))
			"guild_action":
				_apply_guild_action(String(cmd["guild"]))
			"promote":
				_apply_promote()
			"rally":
				_apply_rally(String(cmd["route"]), cmd["pos"])
			"move_squad":
				_apply_move_squad(cmd["ids"], cmd["pos"])
			"hold_squad":
				_apply_hold_squad(cmd["ids"])
			"return_squad":
				_apply_return_squad(cmd["ids"])
	commands.clear()


func _apply_charter_spawn(def_id: String, route: Variant) -> void:
	if patron_id == "" or charter_slots() <= 0:
		_error("当前没有支援位")
		return
	if not unit_defs.has(def_id):
		_error("未知支援单位")
		return
	var def: Dictionary = unit_defs[def_id]
	if String(def.get("charter_faction", "")) != patron_id:
		_error("该支援单位不属于当前委托方")
		return
	if patron_rank < int(def.get("charter_rank", 1)):
		_error("委托方信任不足")
		return
	if charter_used >= charter_slots():
		_error("支援位已满")
		return
	if int(charter_counts.get(def_id, 0)) >= 1:
		_error("该支援单位已出场")
		return
	if not _spawn_unit(PLAYER, route, def_id, false, false, 0, false, true):
		return
	charter_used += 1
	charter_counts[def_id] = int(charter_counts.get(def_id, 0)) + 1
	wave_message = "支援单位：%s" % String(def.get("display_name_cn", def_id))
	message_timer = 2.0


func _apply_guild_action(guild_id: String) -> void:
	if not _guild_is_unlocked(guild_id):
		_error("协会尚未解锁")
		return
	var guild: Dictionary = guild_defs[guild_id]
	var tiers: Array = guild.get("tiers", [])
	var next_tier := int(guild_tier.get(guild_id, -1)) + 1
	if next_tier >= tiers.size():
		_error("协会已达最高等级")
		return
	var tier: Dictionary = tiers[next_tier]
	var rank_gate := int(tier.get("rank_gate", 0))
	if rep_rank < rank_gate:
		_error("需要声望等级 %d" % rank_gate)
		return
	var cost := int(tier.get("cost", 0))
	if economy_enabled and gold < cost:
		_error("金币不足")
		return
	if economy_enabled:
		gold -= cost
		gold_spent_guilds += cost
	guild_tier[guild_id] = next_tier
	_recompute_cap()


func _apply_promote() -> void:
	if rep_rank >= promo_kills.size():
		_error("声望已达最高等级")
		return
	var needed := int(promo_kills[rep_rank])
	var cost := int(promo_cost[rep_rank])
	if fame < needed:
		_error("需要击杀 %d 个悬赏目标" % needed)
		return
	if economy_enabled and gold < cost:
		_error("金币不足")
		return
	if economy_enabled:
		gold -= cost
		gold_spent_promote += cost
	rep_rank += 1
	_recompute_cap()
	wave_message = "声望提升至 %d 级" % rep_rank
	message_timer = 2.0


func _recompute_cap() -> void:
	var base_pop := int(data.get_balance("base_pop", 8))
	var pop_per_rank := int(data.get_balance("pop_per_rank", 2))
	pop_max = base_pop + rep_rank * pop_per_rank
	for guild_id in guild_order:
		var tier := int(guild_tier.get(guild_id, -1))
		if tier < 0 or not guild_defs.has(guild_id):
			continue
		var tiers: Array = guild_defs[guild_id].get("tiers", [])
		for i in range(mini(tier + 1, tiers.size())):
			pop_max += int(tiers[i].get("cap", 0))


func _apply_rally(route_id: String, world_pos: Vector2) -> void:
	var spawn_data := map_data.spawn(route_id)
	if spawn_data.is_empty() or int(spawn_data.get("team", -1)) != PLAYER:
		return
	var rally_pos: Vector2 = map_nav.snap_to_walkable(world_pos, 6.0)
	rallies[route_id] = {"pos": rally_pos, "custom": true}
	route_paths[route_id] = map_nav.find_path(spawn_data.get("pos", Vector2.ZERO), rally_pos, 6.0)
	for u in units:
		if not u.alive or u.team != PLAYER or u.route_id != route_id:
			continue
		if u.manual_order or u.hold_position or u.squad_id >= 0:
			continue
		u.goal_pos = rally_pos
		u.has_goal = true
		u.nav_path = map_nav.find_path(u.pos, rally_pos, 6.0)
		u.nav_index = 0
		u.goal_dirty = false
		u.manual_order = false
		u.hold_position = false


func _apply_move_squad(unit_ids: Array, world_pos: Vector2) -> void:
	var members: Array = []
	for id in unit_ids:
		var u := _unit_by_id(int(id))
		if u == null or not u.alive or u.team != PLAYER:
			continue
		_clear_unit_squad(u)
		members.append(u)
	if members.is_empty():
		return
	var target_pos: Vector2 = map_nav.snap_to_walkable(world_pos, 6.0)
	var start := Vector2.ZERO
	for u in members:
		start += u.pos
	start /= float(members.size())
	var start_pos: Vector2 = map_nav.snap_to_walkable(start, 6.0)
	if start_pos.distance_to(start) > 0.1:
		start_pos = map_nav.snap_to_walkable(members[0].pos, 6.0)
	var max_body := 12.0
	for u in members:
		max_body = maxf(max_body, u.body_width)
	var path: PackedVector2Array = map_nav.find_path(start_pos, target_pos, max_body * 0.5, 0.2)
	if path.size() < 2 and start_pos.distance_to(target_pos) > 2.0:
		_error("无法抵达目标")
		return
	if path.is_empty():
		path = PackedVector2Array([start_pos, target_pos])
	var squad_id := next_squad_id
	next_squad_id += 1
	var squad := {
		"id": squad_id,
		"route_id": "",
		"member_ids": [],
		"leader_id": -1,
		"speed_cap": INF,
		"spacing": station_spacing,
		"path": path,
		"path_length": map_nav.path_length(path),
		"anchor_s": 0.0,
		"anchor_pos": path[0],
		"forward": map_nav.heading_at(path, 0.0),
		"target_pos": target_pos,
		"state": "forming",
		"arrived": false,
		"move_priority": true,
		"cols": 1,
		"rows": 1,
		"slots": [],
		"slot_by_id": {},
		"refresh_timer": 0.0,
		"reflow_dirty": true,
		"anchor_speed": 0.0,
	}
	squads[squad_id] = squad
	var speed_cap := INF
	for i in range(members.size()):
		var u: SimUnit = members[i]
		speed_cap = minf(speed_cap, u.speed)
		u.squad_id = squad_id
		u.squad_rank = i
		u.squad_state = "forming"
		u.move_priority = true
		u.manual_order = true
		u.hold_position = false
		u.at_base = false
		u.group_arrived = false
		u.nav_path = PackedVector2Array()
		u.nav_index = 0
		u.has_goal = true
		u.goal_pos = target_pos
		u.goal_dirty = false
		squad["member_ids"].append(u.id)
	squad["speed_cap"] = speed_cap
	_reflow_squad(squad, true)
	for u in members:
		u.move_speed_cap = float(squad.get("speed_cap", u.speed))
		u.squad_state = "forming"


func _squad_members(squad: Dictionary) -> Array:
	var living: Array = []
	for id in squad.get("member_ids", []):
		var u := _unit_by_id(int(id))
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


func _squad_corridor(squad: Dictionary) -> float:
	var path: PackedVector2Array = squad.get("path", PackedVector2Array())
	var anchor_s := float(squad.get("anchor_s", 0.0))
	if path.is_empty():
		return 40.0
	var here: float = map_nav.corridor_width_at(map_nav.sample_path(path, anchor_s))
	var ahead_pos: Vector2 = map_nav.sample_path(path, clampf(anchor_s + formation_lookahead, 0.0, float(squad.get("path_length", 0.0))))
	var ahead: float = map_nav.corridor_width_at(ahead_pos)
	return maxf(1.0, minf(here, ahead))


func _reflow_squad(squad: Dictionary, force: bool = false) -> void:
	var living := _squad_members(squad)
	if living.is_empty():
		return
	var ids: Array = []
	var members: Array = []
	for u in living:
		ids.append(u.id)
		members.append(_member_info(u))
	squad["member_ids"] = ids
	squad["leader_id"] = int(living[0].id)
	var base_cap := INF
	var effective_cap := INF
	for u in living:
		base_cap = minf(base_cap, u.speed)
		effective_cap = minf(effective_cap, u.speed * map_nav.speed_mult_at(u.pos))
	squad["speed_cap"] = base_cap
	squad["effective_cap"] = effective_cap
	for u in living:
		u.move_speed_cap = base_cap
	var slot_w := FormationLayoutScript.slot_width(members, formation_slot_gap)
	var row_d := FormationLayoutScript.row_depth(members, formation_row_gap)
	var cols := FormationLayoutScript.target_frontage(living.size(), _squad_corridor(squad), slot_w, formation_edge_margin, formation_max_frontage, row_d)
	if not force and int(squad.get("cols", cols)) == cols:
		# Keep the existing columns but refresh per-unit slot values if needed.
		pass
	squad["cols"] = cols
	var slots := FormationLayoutScript.layout(members, cols, formation_mode, station_rank_by_id, slot_w, row_d)
	squad["slots"] = slots
	squad["rows"] = 1
	var slot_by_id: Dictionary = {}
	for slot in slots:
		slot_by_id[String(slot.get("id", ""))] = slot
		squad["rows"] = maxi(int(squad["rows"]), int(slot.get("row", 0)) + 1)
	squad["slot_by_id"] = slot_by_id
	for u in living:
		var slot: Dictionary = slot_by_id.get(str(u.id), {})
		if slot.is_empty():
			continue
		u.slot_index = int(slot.get("row", 0)) * cols + int(slot.get("col", 0))
		u.slot_row = int(slot.get("row", 0))
		u.slot_col = int(slot.get("col", 0))
		u.slot_depth = float(slot.get("depth", 0.0))
		u.slot_world = _slot_world_for(squad, slot)
		u.station_slot = u.slot_index
	squad["reflow_dirty"] = false


func _slot_world_for(squad: Dictionary, slot: Dictionary) -> Vector2:
	var path: PackedVector2Array = squad.get("path", PackedVector2Array())
	if path.is_empty():
		return squad.get("target_pos", Vector2.ZERO)
	var anchor_s := float(squad.get("anchor_s", 0.0))
	var depth := float(slot.get("depth", 0.0))
	var s := anchor_s - depth
	var center: Vector2
	var heading: Vector2
	if s >= 0.0:
		center = map_nav.sample_path(path, s)
		heading = map_nav.heading_at(path, s)
	else:
		heading = map_nav.heading_at(path, 0.0)
		center = path[0] + heading * s
	var normal := Vector2(-heading.y, heading.x)
	var pos := center + normal * float(slot.get("lateral", 0.0))
	if not map_nav.is_circle_walkable(pos, 6.0):
		pos = map_nav.snap_to_walkable(pos, 6.0, 8)
	return pos


func _terminal_slots(squad: Dictionary, living: Array) -> Array:
	var members: Array = []
	for u in living:
		members.append(_member_info(u))
	var slot_w := FormationLayoutScript.slot_width(members, formation_slot_gap)
	var row_d := FormationLayoutScript.row_depth(members, formation_row_gap)
	var target: Vector2 = squad.get("target_pos", Vector2.ZERO)
	var forward: Vector2 = squad.get("forward", Vector2.RIGHT)
	if forward == Vector2.ZERO:
		forward = Vector2.RIGHT
	var corridor: float = map_nav.corridor_width_at(target)
	var cols := FormationLayoutScript.target_frontage(living.size(), corridor, slot_w, formation_edge_margin, formation_max_frontage, row_d)
	var layout := FormationLayoutScript.layout(members, cols, formation_mode, station_rank_by_id, slot_w, row_d)
	var best: Array = []
	var best_score := -1
	for angle in [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 180.0]:
		var dir := forward.rotated(deg_to_rad(angle))
		var normal := Vector2(-dir.y, dir.x)
		var candidate: Array = []
		var ok := 0
		var shift := 0.0
		for slot in layout:
			var pos := target - dir * float(slot.get("depth", 0.0)) + normal * float(slot.get("lateral", 0.0))
			if not map_nav.is_circle_walkable(pos, 6.0):
				pos = map_nav.snap_to_walkable(pos, 6.0, 4)
			if map_nav.is_circle_walkable(pos, 6.0):
				ok += 1
			candidate.append({
				"id": String(slot.get("id", "")),
				"row": int(slot.get("row", 0)),
				"col": int(slot.get("col", 0)),
				"world": pos,
			})
			shift += pos.distance_to(target)
		if ok > best_score or (ok == best_score and shift < _terminal_shift(best, target)):
			best_score = ok
			best = candidate
	return best


func _terminal_shift(slots: Array, target: Vector2) -> float:
	var total := 0.0
	for slot in slots:
		total += Vector2(slot.get("world", target)).distance_to(target)
	return total


func _apply_terminal_slots(squad: Dictionary, slots: Array) -> void:
	var by_id: Dictionary = {}
	for slot in slots:
		by_id[String(slot.get("id", ""))] = slot
	squad["terminal_slots"] = slots
	squad["slot_by_id"] = by_id
	for id in squad.get("member_ids", []):
		var u := _unit_by_id(int(id))
		if u == null or not u.alive:
			continue
		var slot: Dictionary = by_id.get(str(u.id), {})
		if slot.is_empty():
			continue
		u.slot_row = int(slot.get("row", 0))
		u.slot_col = int(slot.get("col", 0))
		u.slot_world = slot.get("world", u.pos)
		u.station_slot = u.slot_row * maxi(1, int(squad.get("cols", 1))) + u.slot_col


func _install_group_rejoin_paths(living: Array) -> void:
	for u in living:
		if not u.nav_path.is_empty() or u.slot_world == Vector2.ZERO:
			continue
		var threshold := maxf(80.0, formation_regroup_distance)
		if u.pos.distance_to(u.slot_world) <= threshold:
			continue
		var path: PackedVector2Array = map_nav.find_path(u.pos, u.slot_world, u.body_width * 0.5, 0.1)
		if path.size() >= 2:
			u.nav_path = path
			u.nav_index = 0


func _route_cost_to_point(u: SimUnit, target_edge: String, target_s: float) -> float:
	if u.edge_id == target_edge:
		return absf(u.edge_s - target_s)
	var target := map_data.edge(target_edge)
	var from_node := String(target.get("from", ""))
	var to_node := String(target.get("to", ""))
	var start_node := u.node_id
	var prefix := 0.0
	if u.edge_id != "":
		var edge := map_data.edge(u.edge_id)
		var edge_length := map_graph.edge_length(u.edge_id)
		var to_from := u.edge_s + map_graph.path_length(map_graph.shortest_path(String(edge.get("from", "")), from_node))
		var to_to := u.edge_s + map_graph.path_length(map_graph.shortest_path(String(edge.get("from", "")), to_node))
		var from_to := (edge_length - u.edge_s) + map_graph.path_length(map_graph.shortest_path(String(edge.get("to", "")), from_node))
		var to_to2 := (edge_length - u.edge_s) + map_graph.path_length(map_graph.shortest_path(String(edge.get("to", "")), to_node))
		var cost_from := minf(to_from, from_to) + target_s
		var cost_to := minf(to_to, to_to2) + (map_graph.edge_length(target_edge) - target_s)
		return minf(cost_from, cost_to)
	if start_node == "":
		return INF
	var a := map_graph.path_length(map_graph.shortest_path(start_node, from_node)) + target_s
	var b := map_graph.path_length(map_graph.shortest_path(start_node, to_node)) + (map_graph.edge_length(target_edge) - target_s)
	return minf(a, b)


func _is_squad_leader(u: SimUnit) -> bool:
	if u.squad_id < 0:
		return false
	var squad: Dictionary = squads.get(u.squad_id, {})
	return not squad.is_empty() and int(squad.get("leader_id", -1)) == u.id


func _mark_move_arrived(u: SimUnit) -> void:
	if u.squad_id >= 0 and not _is_squad_leader(u):
		return
	u.move_priority = false
	if u.squad_id < 0:
		return
	var squad: Dictionary = squads.get(u.squad_id, {})
	if squad.is_empty() or bool(squad.get("arrived", false)):
		return
	squad["move_priority"] = false
	squad["arrived"] = true
	var target_edge := String(squad.get("target_edge_id", ""))
	var target_s := float(squad.get("target_s", -1.0))
	var edge_length := map_graph.edge_length(target_edge)
	var lane_count := maxi(1, map_data.edge_slot_count(target_edge, edge_slot_width, edge_slot_padding))
	var direction := 1
	if u.edge_id == target_edge and u.edge_dir < 0:
		direction = -1
	var members: Array = []
	for id in squad.get("member_ids", []):
		var member := _unit_by_id(int(id))
		if member != null and member.alive:
			members.append(member)
	members.sort_custom(func(a: SimUnit, b: SimUnit) -> bool:
		if a.squad_rank == b.squad_rank:
			return a.id < b.id
		return a.squad_rank < b.squad_rank
	)
	for i in range(members.size()):
		var member: SimUnit = members[i]
		var row := int(i / lane_count)
		var row_spacing := maxf(station_spacing, member.body_height + 2.0)
		var member_s := clampf(target_s - float(direction) * float(row) * row_spacing, 0.0, edge_length)
		member.move_priority = false
		member.target_edge_id = target_edge
		member.target_edge_s = member_s
		member.goal_node = ""
		member.manual_order = true
		member.hold_position = false
		if member.edge_id == target_edge:
			member.goal_dirty = false
			member.path = []
			member.path_index = 0
		elif member.edge_id == "":
			_set_goal_edge(member, target_edge, member_s)
		else:
			member.goal_dirty = true


func _clear_unit_squad(u: SimUnit) -> void:
	if u.squad_id >= 0:
		var squad: Dictionary = squads.get(u.squad_id, {})
		if not squad.is_empty():
			var ids: Array = squad.get("member_ids", [])
			ids.erase(u.id)
			squad["member_ids"] = ids
			squad["reflow_dirty"] = true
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
	u.squad_wait = false


func _update_squads(dt: float = TICK_DT) -> void:
	for squad_id in squads.keys():
		var squad: Dictionary = squads[squad_id]
		var living := _squad_members(squad)
		if living.is_empty():
			squads.erase(squad_id)
			continue
		squad["member_ids"] = []
		for u in living:
			squad["member_ids"].append(u.id)
		squad["leader_id"] = int(living[0].id)
		var base_cap := INF
		var effective_cap := INF
		for u in living:
			base_cap = minf(base_cap, u.speed)
			effective_cap = minf(effective_cap, u.speed * map_nav.speed_mult_at(u.pos))
		squad["speed_cap"] = base_cap
		squad["effective_cap"] = effective_cap
		for u in living:
			u.move_speed_cap = base_cap
			u.squad_state = String(squad.get("state", "moving"))

		if bool(squad.get("arrived", false)):
			if (squad.get("terminal_slots", []) as Array).is_empty():
				var terminal := _terminal_slots(squad, living)
				_apply_terminal_slots(squad, terminal)
			_install_group_rejoin_paths(living)
			var all_close := true
			for u in living:
				if u.pos.distance_to(u.slot_world) > maxf(5.0, squad_slot_tolerance):
					all_close = false
					break
			var arrive_time := float(squad.get("arrive_time", 0.0)) + dt
			squad["arrive_time"] = arrive_time
			if all_close:
				squad["state"] = "holding"
				for u in living:
					u.hold_position = true
					u.move_priority = false
					u.group_arrived = true
					u.squad_state = "holding"
					u.state = "hold"
					u.nav_path = PackedVector2Array()
					u.nav_index = 0
					u.has_goal = false
			else:
				squad["state"] = "forming"
				for u in living:
					u.squad_state = "forming"
					u.move_priority = true
					u.group_arrived = true
			continue

		squad["refresh_timer"] = float(squad.get("refresh_timer", 0.0)) - dt
		if bool(squad.get("reflow_dirty", false)) or float(squad.get("refresh_timer", 0.0)) <= 0.0:
			_reflow_squad(squad, false)
			squad["refresh_timer"] = formation_refresh

		var max_error := 0.0
		var path: PackedVector2Array = squad.get("path", PackedVector2Array())
		for u in living:
			if u.slot_world != Vector2.ZERO:
				max_error = maxf(max_error, u.pos.distance_to(u.slot_world))
		var cohesion := clampf(1.0 - max_error / maxf(1.0, formation_regroup_distance), 0.0, 1.0)
		var factor := lerpf(formation_slow_floor, 1.0, cohesion)
		squad["anchor_speed"] = effective_cap * factor
		var new_s := float(squad.get("anchor_s", 0.0)) + float(squad.get("anchor_speed", 0.0)) * dt
		var path_length := float(squad.get("path_length", 0.0))
		if new_s >= path_length - 0.01:
			new_s = path_length
			squad["anchor_s"] = new_s
			squad["anchor_pos"] = map_nav.sample_path(path, new_s)
			squad["forward"] = map_nav.heading_at(path, maxf(0.0, new_s - 0.1))
			squad["arrived"] = true
			squad["arrive_time"] = 0.0
			squad["state"] = "forming"
			var terminal := _terminal_slots(squad, living)
			_apply_terminal_slots(squad, terminal)
			for u in living:
				u.group_arrived = true
				u.squad_state = "forming"
				u.move_priority = true
			continue
		squad["anchor_s"] = new_s
		squad["anchor_pos"] = map_nav.sample_path(path, new_s)
		squad["forward"] = map_nav.heading_at(path, new_s)
		var slot_by_id: Dictionary = squad.get("slot_by_id", {})
		for u in living:
			var slot: Dictionary = slot_by_id.get(str(u.id), {})
			if not slot.is_empty():
				u.slot_world = _slot_world_for(squad, slot)
		var state := "forming" if max_error > formation_regroup_distance * 0.75 else "moving"
		for u in living:
			if u.target_id >= 0:
				state = "fighting"
				break
		squad["state"] = state
		for u in living:
			u.squad_state = state


func _reset_squad_trail(squad: Dictionary, leader: SimUnit) -> void:
	squad["trail"] = [{
		"edge_id": leader.edge_id,
		"s": leader.edge_s,
		"pos": leader.pos,
		"dist": 0.0,
	}]
	squad["trail_total"] = 0.0


func _sample_squad_trail(squad: Dictionary, leader: SimUnit) -> void:
	var trail: Array = squad.get("trail", [])
	if trail.is_empty():
		_reset_squad_trail(squad, leader)
		return
	var last: Dictionary = trail[trail.size() - 1]
	var last_pos: Vector2 = last.get("pos", leader.pos)
	var moved := last_pos.distance_to(leader.pos)
	var same_edge := String(last.get("edge_id", "")) == leader.edge_id
	if moved < SQUAD_TRAIL_STEP and same_edge:
		return
	var total := float(squad.get("trail_total", 0.0)) + moved
	trail.append({
		"edge_id": leader.edge_id,
		"s": leader.edge_s,
		"pos": leader.pos,
		"dist": total,
	})
	while trail.size() > 2 and total - float(trail[0].get("dist", 0.0)) > SQUAD_TRAIL_KEEP:
		trail.pop_front()
	squad["trail"] = trail
	squad["trail_total"] = total


func _squad_trail_target(squad: Dictionary, behind: float) -> Dictionary:
	var trail: Array = squad.get("trail", [])
	if trail.is_empty():
		return {}
	var total := float(squad.get("trail_total", 0.0))
	var want := maxf(0.0, total - behind)
	var best: Dictionary = trail[0]
	for point in trail:
		var point_dist := float(point.get("dist", 0.0))
		if point_dist <= want:
			best = point
		else:
			break
	var edge_id := String(best.get("edge_id", ""))
	if edge_id == "":
		# The leader is crossing a node; keep the follower's current goal for
		# this tick and resume the trail as soon as the leader enters an edge.
		return {}
	return {
		"edge_id": edge_id,
		"s": float(best.get("s", 0.0)),
	}


func _squad_trail_progress(squad: Dictionary, pos: Vector2) -> float:
	var trail: Array = squad.get("trail", [])
	var best_distance := INF
	var best_progress := 0.0
	for point in trail:
		var point_pos: Vector2 = point.get("pos", Vector2.ZERO)
		var distance := point_pos.distance_squared_to(pos)
		if distance < best_distance:
			best_distance = distance
			best_progress = float(point.get("dist", 0.0))
	return best_progress


func _squad_tail_far(squad: Dictionary, living: Array) -> bool:
	var total := float(squad.get("trail_total", 0.0))
	if total <= 0.0:
		return false
	var min_progress := total
	for i in range(1, living.size()):
		var u: SimUnit = living[i]
		# A queued or fighting tail cannot catch up by definition. Waiting on
		# it would stall the whole squad, so the leader keeps advancing.
		if u.waiting or u.target_id >= 0 or u.hold_position:
			return false
		min_progress = minf(min_progress, _squad_trail_progress(squad, u.pos))
	return total - min_progress > squad_regroup_distance


func _apply_squad_target(u: SimUnit, target: Dictionary) -> void:
	var edge_id := String(target.get("edge_id", ""))
	if edge_id == "":
		return
	var target_s := float(target.get("s", 0.0))
	if u.edge_id == edge_id:
		u.goal_node = ""
		u.target_edge_id = edge_id
		u.target_edge_s = target_s
		u.goal_dirty = false
		u.path = []
		u.path_index = 0
		return
	if u.edge_id == "":
		var changed := u.target_edge_id != edge_id or absf(u.target_edge_s - target_s) > 0.25
		u.goal_node = ""
		u.target_edge_id = edge_id
		u.target_edge_s = target_s
		if changed or u.path_index >= u.path.size():
			_set_goal_edge(u, edge_id, target_s)
			u.manual_order = true
		return
	var changed := u.target_edge_id != edge_id
	u.goal_node = ""
	u.target_edge_id = edge_id
	u.target_edge_s = target_s
	# Choose the nearer end of the current edge immediately, so a destination
	# behind the unit reverses the column instead of walking to the far node.
	if changed or u.path.is_empty():
		if not _plan_from_edge(u, edge_id, target_s):
			u.goal_dirty = true
	else:
		u.goal_dirty = false


func _plan_from_edge(u: SimUnit, target_edge: String, target_s: float) -> bool:
	if u.edge_id == "" or u.edge_id == target_edge:
		return false
	if not map_data.edge_by_id.has(target_edge) or not map_data.edge_by_id.has(u.edge_id):
		return false
	var target: Dictionary = map_data.edge(target_edge)
	var current: Dictionary = map_data.edge(u.edge_id)
	var target_len := map_graph.edge_length(target_edge)
	var current_len := map_graph.edge_length(u.edge_id)
	var current_from := String(current.get("from", ""))
	var current_to := String(current.get("to", ""))
	var target_from := String(target.get("from", ""))
	var target_to := String(target.get("to", ""))
	var best_cost := INF
	var best_exit := ""
	var best_path: Array = []
	for exit_node in [current_from, current_to]:
		var along := u.edge_s if String(exit_node) == current_from else current_len - u.edge_s
		for goal_node in [target_from, target_to]:
			var suffix := target_s if String(goal_node) == target_from else target_len - target_s
			var path: Array = []
			if String(exit_node) != String(goal_node):
				path = map_graph.shortest_path(String(exit_node), String(goal_node), [u.edge_id])
				if path.is_empty():
					continue
			var cost := along + map_graph.path_length(path) + suffix
			if cost < best_cost:
				best_cost = cost
				best_exit = String(exit_node)
				best_path = path
	if best_exit == "":
		return false
	u.edge_dir = 1 if best_exit == current_to else -1
	u.path = [u.edge_id]
	u.path.append_array(best_path)
	if u.path.is_empty() or String(u.path[u.path.size() - 1]) != target_edge:
		u.path.append(target_edge)
	u.path_index = 0
	u.goal_node = ""
	u.target_edge_id = target_edge
	u.target_edge_s = target_s
	u.target_point = map_graph.edge_point(target_edge, target_s)
	u.goal_dirty = false
	u.manual_order = true
	return true


func _assign_manual_goal(u: SimUnit) -> void:
	if u.target_edge_id == "":
		u.path = []
		u.path_index = 0
		u.goal_dirty = false
		return
	u.goal_dirty = false
	if u.edge_id == u.target_edge_id:
		u.path = []
		u.path_index = 0
		return
	if u.edge_id != "":
		u.goal_dirty = true
		return
	_set_goal_edge(u, u.target_edge_id, u.target_edge_s)
	u.manual_order = true


func _apply_hold_squad(unit_ids: Array) -> void:
	for id in unit_ids:
		var u := _unit_by_id(int(id))
		if u == null or not u.alive or u.team != PLAYER:
			continue
		_clear_unit_squad(u)
		u.manual_order = true
		u.hold_position = true
		u.move_priority = false
		u.at_base = false
		u.has_goal = false
		u.goal_pos = Vector2.ZERO
		u.nav_path = PackedVector2Array()
		u.nav_index = 0
		u.goal_dirty = false
		u.state = "hold"


func _apply_return_squad(unit_ids: Array) -> void:
	for id in unit_ids:
		var u := _unit_by_id(int(id))
		if u == null or not u.alive or u.team != PLAYER:
			continue
		_clear_unit_squad(u)
		u.manual_order = false
		u.hold_position = false
		u.move_priority = false
		u.at_base = false
		u.goal_dirty = false
		var rally: Dictionary = rallies.get(u.route_id, {})
		var rally_pos := Vector2(rally.get("pos", map_data.base_pos(PLAYER)))
		u.goal_pos = rally_pos
		u.has_goal = true
		u.nav_path = map_nav.find_path(u.pos, rally_pos, 6.0)
		u.nav_index = 0
		u.state = "advance"


func _spawn_unit(team: int, route_value: Variant, def_id: String, elite: bool = false, is_target: bool = false, wave_number: int = 0, free: bool = false, charter: bool = false) -> bool:
	if not unit_defs.has(def_id):
		_error("未知职业")
		return false
	var spawn_data := _resolve_spawn(team, route_value)
	if spawn_data.is_empty():
		_error("路线无效")
		return false
	var route_id := String(spawn_data.get("id", ""))
	var def: Dictionary
	if team == PLAYER:
		if economy_enabled and not free and not charter and not _unit_unlocked(def_id):
			_error("职业尚未解锁")
			return false
		def = _effective_def(def_id)
	else:
		def = unit_defs[def_id]

	if team == PLAYER and free:
		var free_pop := int(def.get("pop", 1))
		if get_pop_used() + free_pop > pop_max:
			_error("已达招募上限")
			return false
	elif team == PLAYER and economy_enabled:
		var cost := int(def.get("cost", 0))
		var pop := int(def.get("pop", 1))
		if gold < cost:
			_error("金币不足")
			return false
		if get_pop_used() + pop > pop_max:
			_error("已达招募上限")
			return false
		var route_cooldowns: Dictionary = spawn_cd.get(route_id, {})
		var cd := float(route_cooldowns.get(def_id, 0.0))
		if cd > 0.0:
			_error("该职业仍在冷却")
			return false
		gold -= cost
		gold_spent_units += cost
		route_cooldowns[def_id] = float(def.get("cooldown", 3.0))
		spawn_cd[route_id] = route_cooldowns
		var guild_id := String(def.get("guild", ""))
		if guild_id != "":
			guild_usage[guild_id] = int(guild_usage.get(guild_id, 0)) + 1

	var base_id := String(spawn_data.get("base", ""))
	var spawn_pos: Vector2 = spawn_data.get("pos", map_data.base_pos(team))
	spawn_pos = map_nav.snap_to_walkable(spawn_pos, 6.0)
	var unit := SimUnit.new(next_id, team, def_id, def, spawn_pos, elite, is_target)
	unit.spawn_wave = wave_number
	unit.route_id = route_id
	unit.station_rank = int(station_rank_by_id.get(def_id, 99))
	if team == PLAYER:
		unit.station_slot = _reserve_station_slot(route_id)
	unit.terrain_char = map_data.terrain_char_at_world(spawn_pos)
	unit.last_move_pos = spawn_pos
	unit.goal_dirty = false
	unit.hold_position = false
	unit.manual_order = false
	unit.at_base = false
	if team == PLAYER:
		var rally_pos := Vector2(rallies.get(route_id, {}).get("pos", spawn_pos))
		var path: PackedVector2Array = route_paths.get(route_id, PackedVector2Array())
		if path.is_empty():
			path = map_nav.find_path(spawn_pos, rally_pos, 6.0)
		unit.has_goal = true
		unit.goal_pos = rally_pos
		unit.nav_path = path
		unit.nav_index = 0
	else:
		var target_pos := map_data.base_pos(PLAYER)
		var path: PackedVector2Array = enemy_route_paths.get(route_id, PackedVector2Array())
		if path.is_empty():
			path = map_nav.find_path(spawn_pos, target_pos, 6.0)
		unit.has_goal = true
		unit.goal_pos = target_pos
		unit.nav_path = path
		unit.nav_index = 0
	next_id += 1
	units.append(unit)
	return true


func _spawn_preselected_support(def_id: String) -> void:
	if patron_id == "" or charter_slots() <= 0 or player_spawns.is_empty():
		return
	if not unit_defs.has(def_id):
		return
	var def: Dictionary = unit_defs[def_id]
	if String(def.get("charter_faction", "")) != patron_id:
		return
	if patron_rank < int(def.get("charter_rank", 1)):
		return
	if charter_used >= charter_slots() or int(charter_counts.get(def_id, 0)) >= 1:
		return
	var spawn_id := String(player_spawns[0].get("id", ""))
	if _spawn_unit(PLAYER, spawn_id, def_id, false, false, 0, false, true):
		charter_used += 1
		charter_counts[def_id] = int(charter_counts.get(def_id, 0)) + 1


func _spawn_company_veteran() -> void:
	if player_spawns.is_empty():
		return
	if company_veteran_id == "" or not unit_defs.has(company_veteran_id):
		return
	var spawn_id := String(player_spawns[0].get("id", ""))
	if spawn_id == "":
		return
	_spawn_unit(PLAYER, spawn_id, company_veteran_id, false, false, 0, true)


func _update_waves() -> void:
	if endless_mode:
		_update_endless(TICK_DT)
		return
	while next_wave_index < waves.size():
		var wave: Dictionary = waves[next_wave_index]
		if float(wave.get("time", 0.0)) > elapsed:
			break
		_spawn_wave(wave, next_wave_index + 1)
		wave_message = _preferred_text(wave, "message_cn", "message")
		message_timer = 4.0
		next_wave_index += 1


func _spawn_wave(wave: Dictionary, wave_number: int) -> void:
	if economy_enabled:
		gold += float(data.get_balance("wave_gold_base", 30)) + float(data.get_balance("wave_gold_per_wave", 5)) * wave_number
	var default_route: Variant = wave.get("route", wave.get("lane", 0))
	for spawn in wave.get("spawns", []):
		var route_value: Variant = spawn.get("route", spawn.get("lane", default_route))
		var unit_id := String(spawn.get("unit", "swordsman"))
		var count := int(spawn.get("count", 1))
		var elite := bool(spawn.get("elite", false))
		var target := bool(spawn.get("target", false))
		for i in range(count):
			_spawn_unit(ENEMY, route_value, unit_id, elite, target, wave_number)


func _update_endless(dt: float) -> void:
	for u in units:
		if u.alive and u.team == ENEMY:
			return
	endless_timer = maxf(0.0, endless_timer - dt)
	if endless_timer > 0.0:
		return
	endless_wave += 1
	_spawn_endless_wave(endless_wave)
	endless_timer = maxf(8.0, 18.0 - endless_wave * 0.5)
	wave_message = "无尽第 %d 波" % endless_wave
	message_timer = 3.0


func _spawn_endless_wave(wave_number: int) -> void:
	if economy_enabled:
		gold += 30.0 + 5.0 * wave_number
	var budget := float(data.get_balance("endless_budget_base", 40.0)) + float(data.get_balance("endless_budget_per_wave", 14.0)) * wave_number + float(data.get_balance("endless_budget_quadratic", 1.2)) * wave_number * wave_number
	var spent := 0.0
	var spawned := 0
	var target_spawned := false
	if enemy_spawns.is_empty():
		return
	while spent < budget and spawned < 30:
		var remaining := budget - spent
		var candidates: Array = []
		for candidate_id in unit_order:
			if not unit_defs.has(candidate_id):
				continue
			var candidate: Dictionary = unit_defs[candidate_id]
			if not bool(candidate.get("enemy_pool", true)):
				continue
			if float(candidate.get("cost", 30)) <= remaining:
				candidates.append(candidate_id)
		if candidates.is_empty():
			break
		var def_id: String = String(candidates[rng.randi_range(0, candidates.size() - 1)])
		var base: Dictionary = unit_defs.get(def_id, {})
		if base.is_empty():
			break
		var cost := float(base.get("cost", 30))
		var spawn_data: Dictionary = enemy_spawns[rng.randi_range(0, enemy_spawns.size() - 1)]
		var elite := rng.randf() < minf(0.25, 0.04 + 0.01 * wave_number)
		var mark_target := wave_number % 3 == 0 and not target_spawned
		_spawn_unit(ENEMY, String(spawn_data.get("id", "")), def_id, elite, mark_target, wave_number)
		if mark_target:
			target_spawned = true
		spent += cost
		spawned += 1
	if spawned == 0:
		_spawn_unit(ENEMY, String(enemy_spawns[0].get("id", "")), "swordsman", false, false)


func _update_unit(u: SimUnit, dt: float) -> void:
	u.attack_cd = maxf(0.0, u.attack_cd - dt)
	u.combat_cooldown = maxf(0.0, u.combat_cooldown - dt)
	_update_heal(u, dt)

	var target := _find_target(u)
	var keep_target_id := -1
	var start_pos := u.pos
	if target != null and _distance(u, target) <= u.attack_range:
		u.state = "attack"
		u.target_id = target.id
		keep_target_id = target.id
		if u.attack_cd <= 0.0:
			_perform_attack(u, target)
			u.attack_cd = _attack_interval(u)
		if not u.move_priority:
			_settle_unit_state(u, dt, start_pos)
			_check_base_arrival(u)
			return

	if u.hold_position:
		u.state = "hold"
		u.target_id = target.id if target != null else -1
		_settle_unit_state(u, dt, start_pos)
		_check_base_arrival(u)
		return

	# Once all scheduled waves are out, idle defenders seek remaining enemies.
	if target == null and u.team == PLAYER and defense_mode and next_wave_index >= wave_count and not u.manual_order and not u.hold_position and not u.move_priority and u.nav_path.is_empty() and not u.has_goal:
		var seek := _nearest_enemy_elsewhere(u)
		if seek != null:
			_seek_enemy(u, seek)

	if u.squad_id >= 0:
		u.state = String(u.squad_state)
		if u.slot_world != Vector2.ZERO:
			if not u.nav_path.is_empty():
				_follow_group_rejoin(u, dt)
			else:
				_move_toward(u, u.slot_world, dt)
				if u.stuck_time >= stuck_sidestep_time and u.pos.distance_to(u.slot_world) > 8.0:
					var rejoin: PackedVector2Array = map_nav.find_path(u.pos, u.slot_world, u.body_width * 0.5, 0.1)
					if rejoin.size() >= 2:
						u.nav_path = rejoin
						u.nav_index = 0
						u.stuck_time = 0.0
		u.target_id = keep_target_id
		_settle_unit_state(u, dt, start_pos)
		_check_base_arrival(u)
		return

	if not u.nav_path.is_empty():
		_follow_nav_path(u, dt)
	elif u.has_goal:
		if u.pos.distance_to(u.goal_pos) > 1.0:
			_move_toward(u, u.goal_pos, dt)
		else:
			u.has_goal = false
			u.state = "hold"
	else:
		u.state = "hold"
	u.target_id = keep_target_id
	_settle_unit_state(u, dt, start_pos)
	_check_base_arrival(u)


func _settle_unit_state(u: SimUnit, dt: float, start_pos: Vector2) -> void:
	var moved := u.pos.distance_to(start_pos) > 0.05
	if moved:
		u.stationary_time = 0.0
		u.concealed = false
		u.ambush_ready = false
	else:
		u.stationary_time += dt
	u.last_move_pos = u.pos
	u.terrain_char = map_data.terrain_char_at_world(u.pos)
	if not map_nav.concealment_at(u.pos) or elapsed < u.reveal_until:
		u.concealed = false
		u.ambush_ready = false
	elif u.stationary_time >= ambush_setup_time and u.alive:
		u.concealed = true
		u.ambush_ready = true


func _follow_group_rejoin(u: SimUnit, dt: float) -> void:
	if u.nav_path.is_empty():
		return
	while u.nav_index < u.nav_path.size() and u.pos.distance_to(u.nav_path[u.nav_index]) <= maxf(4.0, u.body_width * 0.4):
		u.nav_index += 1
	if u.nav_index >= u.nav_path.size():
		u.nav_path = PackedVector2Array()
		u.nav_index = 0
		return
	_move_toward(u, u.nav_path[u.nav_index], dt)
	u.state = "regroup"


func _follow_nav_path(u: SimUnit, dt: float) -> void:
	if u.nav_path.is_empty():
		return
	while u.nav_index < u.nav_path.size() and u.pos.distance_to(u.nav_path[u.nav_index]) <= maxf(3.0, u.body_width * 0.35):
		u.nav_index += 1
	if u.nav_index >= u.nav_path.size():
		u.nav_path = PackedVector2Array()
		u.nav_index = 0
		u.has_goal = false
		u.state = "hold"
		return
	_move_toward(u, u.nav_path[u.nav_index], dt)
	u.state = "advance"


func _move_toward(u: SimUnit, target: Vector2, dt: float) -> void:
	var delta := target - u.pos
	var distance := delta.length()
	if distance <= 0.5:
		return
	var speed: float = minf(u.speed, u.move_speed_cap) * map_nav.speed_mult_at(u.pos)
	if speed <= 0.0:
		return
	var desired := delta / distance
	var avoid := _local_avoidance(u)
	var avoid_weight := local_avoid_weight
	if map_nav.corridor_width_at(u.pos) < u.body_width * 1.8:
		# On a one/two-cell bridge, separation would push units into the water.
		# Suppress it and let the path center them; they temporarily overlap.
		avoid_weight = 0.0
	desired = (desired + avoid * avoid_weight)
	if desired.length() < 0.001:
		desired = delta / distance
	desired = desired.normalized()
	var step := minf(speed * dt, distance)
	var moved := _try_step(u, desired, step)
	if not moved:
		var sign_value := -1.0 if (u.id % 2) == 0 else 1.0
		for angle in [45.0 * sign_value, -45.0 * sign_value, 90.0 * sign_value, -90.0 * sign_value, 180.0]:
			if _try_step(u, desired.rotated(deg_to_rad(angle)), step * 0.75):
				moved = true
				break
	if not moved:
		u.stuck_time += dt
	else:
		u.stuck_time = 0.0


func _try_step(u: SimUnit, direction: Vector2, step: float) -> bool:
	var candidate := u.pos + direction * step
	if _position_blocked(u, candidate):
		# Axis-separated sliding makes narrow corridors and small props less sticky.
		var x_only := u.pos + Vector2(direction.x * step, 0.0)
		var y_only := u.pos + Vector2(0.0, direction.y * step)
		if not _position_blocked(u, x_only):
			candidate = x_only
		elif not _position_blocked(u, y_only):
			candidate = y_only
		else:
			return false
	u.set_position(candidate)
	return true


func _position_blocked(u: SimUnit, pos: Vector2) -> bool:
	if not map_nav.is_circle_walkable(pos, u.body_width * 0.5):
		return true
	for prop in map_data.props:
		var radius := float(prop.get("radius", 8.0))
		if pos.distance_to(prop.get("pos", Vector2.ZERO)) < radius + u.body_width * 0.35:
			return true
	return false


func _local_avoidance(u: SimUnit) -> Vector2:
	var push := Vector2.ZERO
	for other in units:
		if other == u or not other.alive or other.team != u.team:
			continue
		var d := u.pos.distance_to(other.pos)
		var min_dist := maxf(14.0, (u.body_width + other.body_width) * 0.5 + 4.0)
		if d <= 0.01:
			push += Vector2.RIGHT if (u.id % 2) == 0 else Vector2.LEFT
			continue
		if d < min_dist:
			var weight := 1.0 if other.hold_position else 0.45
			push += (u.pos - other.pos) / d * (1.0 - d / min_dist) * weight
	for prop in map_data.props:
		var prop_pos: Vector2 = prop.get("pos", Vector2.ZERO)
		var d := u.pos.distance_to(prop_pos)
		var min_dist := float(prop.get("radius", 8.0)) + u.body_width * 0.55
		if d > 0.01 and d < min_dist:
			push += (u.pos - prop_pos) / d * (1.0 - d / min_dist)
	return push.limit_length(1.0)


func _update_at_node(u: SimUnit, dt: float) -> void:
	if u.forced_entry != "" and u.node_id != "":
		_try_enter_edge(u, u.forced_entry, u.node_id)
		return
	if u.goal_dirty:
		if u.manual_order:
			_assign_manual_goal(u)
		else:
			_assign_route_goal(u)
	if u.path_index >= u.path.size():
		if u.goal_node != "" and u.node_id == u.goal_node:
			_check_base_arrival(u)
			return
		if u.target_edge_id != "" and u.node_id != "":
			var target_edge := map_data.edge(u.target_edge_id)
			if String(target_edge.get("from", "")) == u.node_id or String(target_edge.get("to", "")) == u.node_id:
				if _try_enter_edge(u, u.target_edge_id, u.node_id):
					return
		if u.goal_node == "" and u.target_edge_id == "" and not u.manual_order and not u.hold_position:
			# Recover from a stale/empty goal (e.g. a path was cleared while
			# entering a forced route edge) instead of idling forever.
			u.goal_dirty = true
			_assign_route_goal(u)
			if u.path_index < u.path.size():
				u.state = "advance"
				return
		u.state = "hold"
		u.stationary_time += dt
		return
	var next_edge := String(u.path[u.path_index])
	if not _try_enter_edge(u, next_edge, u.node_id):
		u.state = "queue"
		u.stationary_time += dt
		return
	u.state = "advance"


func _reserve_station_slot(route_id: String) -> int:
	var used := {}
	for u in units:
		if u.alive and u.team == PLAYER and u.route_id == route_id and u.station_slot >= 0:
			used[u.station_slot] = true
	var slot := 0
	while used.has(slot):
		slot += 1
	return slot


func _rally_direction(route_id: String, target_node: String, rally_edge: String) -> int:
	var spawn_data := map_data.spawn(route_id)
	if spawn_data.is_empty() or not map_data.edge_by_id.has(rally_edge):
		return 1
	var path := map_graph.path_from_spawn(route_id, target_node)
	var index := path.find(rally_edge)
	var entry_node := String(spawn_data.get("base", ""))
	if index > 0 and index < path.size():
		var previous: Dictionary = map_data.edge(String(path[index - 1]))
		var rally_data: Dictionary = map_data.edge(rally_edge)
		for node_id in [rally_data.get("from", ""), rally_data.get("to", "")]:
			if String(node_id) == String(previous.get("from", "")) or String(node_id) == String(previous.get("to", "")):
				entry_node = String(node_id)
	var edge: Dictionary = map_data.edge(rally_edge)
	return 1 if String(edge.get("from", "")) == entry_node else -1


func _rally_target_s(u: SimUnit, rally: Dictionary) -> float:
	var edge_id := String(rally.get("edge_id", ""))
	if edge_id == "":
		return 0.0
	var lane_count := maxi(1, map_data.edge_slot_count(edge_id, edge_slot_width, edge_slot_padding))
	var slot := maxi(0, u.station_slot)
	var row := slot / lane_count
	var direction := int(rally.get("direction", 1))
	var spacing := maxf(station_spacing, u.body_height + 2.0)
	var edge_length := map_graph.edge_length(edge_id)
	return clampf(float(rally.get("s", 0.0)) - float(direction) * float(row) * spacing, 0.0, edge_length)


func _assign_route_goal(u: SimUnit) -> void:
	if u.route_id == "":
		u.goal_node = base_nodes[ENEMY] if u.team == PLAYER else base_nodes[PLAYER]
		_set_goal_node(u, u.goal_node)
		return
	if u.team == PLAYER and rallies.has(u.route_id):
		var rally: Dictionary = rallies[u.route_id]
		_set_goal_edge(u, String(rally.get("edge_id", "")), _rally_target_s(u, rally))
		return
	u.goal_node = base_nodes[ENEMY] if u.team == PLAYER else base_nodes[PLAYER]
	_set_goal_node(u, u.goal_node)


func _set_goal_node(u: SimUnit, node: String) -> void:
	u.goal_node = node
	u.target_edge_id = ""
	u.target_edge_s = -1.0
	u.goal_dirty = false
	u.path = []
	u.path_index = 0
	if u.edge_id != "":
		u.goal_dirty = true
		return
	if u.node_id == node:
		return
	u.path = map_graph.shortest_path(u.node_id, node)


func _set_goal_edge(u: SimUnit, edge_id: String, s: float) -> void:
	if edge_id == "" or not map_data.edge_by_id.has(edge_id):
		u.goal_dirty = false
		return
	u.goal_node = ""
	u.target_edge_id = edge_id
	u.target_edge_s = clampf(s, 0.0, map_graph.edge_length(edge_id))
	u.goal_dirty = false
	u.path = []
	u.path_index = 0
	if u.edge_id == edge_id:
		return
	if u.edge_id != "":
		u.goal_dirty = true
		return
	var edge: Dictionary = map_data.edge(edge_id)
	var from_node := String(edge.get("from", ""))
	var to_node := String(edge.get("to", ""))
	var path_from := map_graph.shortest_path(u.node_id, from_node)
	var path_to := map_graph.shortest_path(u.node_id, to_node)
	var cost_from := map_graph.path_length(path_from) + u.target_edge_s
	var cost_to := map_graph.path_length(path_to) + (map_graph.edge_length(edge_id) - u.target_edge_s)
	if cost_to < cost_from:
		u.path = path_to
		u.path.append(edge_id)
	else:
		u.path = path_from
		u.path.append(edge_id)
	u.path_index = 0


func _try_enter_edge(u: SimUnit, edge_id: String, entry_node: String) -> bool:
	if not map_data.edge_by_id.has(edge_id):
		return false
	var edge_length := map_graph.edge_length(edge_id)
	var entry_s := 0.0 if String(map_data.edge(edge_id).get("from", "")) == entry_node else edge_length
	if edge_id == u.target_edge_id and absf(u.target_edge_s - entry_s) <= 0.5:
		# Target point is exactly at the node; do not enter-and-exit in a loop.
		u.node_id = entry_node
		u.edge_id = ""
		u.path_index = u.path.size()
		u.target_edge_id = ""
		u.target_edge_s = -1.0
		u.goal_dirty = false
		u.hold_position = u.squad_id < 0
		u.state = "hold"
		_mark_move_arrived(u)
		return true
	u.edge_id = edge_id
	u.edge_slot = -1
	u.lateral = 0.0
	u.lateral_target = 0.0
	u.edge_s = 0.0 if String(map_data.edge(edge_id).get("from", "")) == entry_node else map_graph.edge_length(edge_id)
	u.edge_dir = 1 if String(map_data.edge(edge_id).get("from", "")) == entry_node else -1
	u.node_id = ""
	u.waiting = false
	u.wait_node = ""
	u.wait_edge = ""
	_place_on_edge(u)
	if u.forced_entry == edge_id:
		u.forced_entry = ""
		if u.target_edge_id != edge_id:
			u.goal_dirty = true
	if edge_id == u.target_edge_id:
		if u.target_edge_s < u.edge_s:
			u.edge_dir = -1
		elif u.target_edge_s > u.edge_s:
			u.edge_dir = 1
		# If the target point is at the entry node, the unit is already there.
		if absf(u.target_edge_s - u.edge_s) <= 0.5:
			_exit_edge(u, true)
	return true


func _place_on_edge(u: SimUnit) -> void:
	var center := map_graph.edge_point(u.edge_id, u.edge_s)
	var heading := map_graph.edge_heading(u.edge_id, u.edge_s)
	var normal := Vector2(-heading.y, heading.x)
	u.set_position(center + normal * u.lateral)


func _update_lateral_positions(dt: float) -> void:
	var by_edge := {}
	for u in units:
		if u.alive and u.edge_id != "":
			if not by_edge.has(u.edge_id):
				by_edge[u.edge_id] = []
			(by_edge[u.edge_id] as Array).append(u)
	for edge_id in by_edge:
		var list: Array = by_edge[edge_id]
		list.sort_custom(func(a: SimUnit, b: SimUnit) -> bool:
			if absf(a.edge_s - b.edge_s) < 0.01:
				return a.id < b.id
			return a.edge_s < b.edge_s
		)
		var groups: Array = []
		for u in list:
			var add_group := true
			if not groups.is_empty():
				var last_group: Array = groups[groups.size() - 1]
				var last_unit: SimUnit = last_group[last_group.size() - 1]
				if absf(u.edge_s - last_unit.edge_s) <= edge_slot_width:
					add_group = false
			if add_group:
				groups.append([])
			(groups[groups.size() - 1] as Array).append(u)
		for group in groups:
			_assign_lateral_group(String(edge_id), group)
	for u in units:
		if not u.alive or u.edge_id == "":
			continue
		u.lateral = move_toward(u.lateral, u.lateral_target, lateral_speed * dt)
		_place_on_edge(u)


func _assign_lateral_group(edge_id: String, group: Array) -> void:
	if group.is_empty():
		return
	var edge: Dictionary = map_data.edge(edge_id)
	var half_width := float(edge.get("width", 80.0)) * 0.5
	var max_body := 0.0
	for u in group:
		max_body = maxf(max_body, u.body_width)
	var spacing := maxf(edge_slot_width, max_body + 1.0)
	var buckets := {}
	for u in group:
		var direction := 1 if u.edge_dir >= 0 else -1
		var key := "%d:%d" % [u.team, direction]
		if not buckets.has(key):
			buckets[key] = []
		(buckets[key] as Array).append(u)
	# Friendly units travelling in opposite directions yield to each other.
	# Enemy traffic does not shift formations: excess enemies simply overlap
	# and are handled by combat, per the "do not yield to non-friendly" rule.
	for team in [PLAYER, ENEMY]:
		var plus: Array = buckets.get("%d:1" % team, [])
		var minus: Array = buckets.get("%d:-1" % team, [])
		if not plus.is_empty() and not minus.is_empty():
			var max_side := maxi(plus.size(), minus.size())
			var side_center := float(max_side) * spacing * 0.5
			_spread_lateral_team(plus, side_center, spacing, half_width, max_body)
			_spread_lateral_team(minus, -side_center, spacing, half_width, max_body)
		elif not plus.is_empty():
			_spread_lateral_team(plus, 0.0, spacing, half_width, max_body)
		elif not minus.is_empty():
			_spread_lateral_team(minus, 0.0, spacing, half_width, max_body)


func _spread_lateral_team(team_units: Array, center: float, spacing: float, half_width: float, max_body: float) -> void:
	if team_units.is_empty():
		return
	team_units.sort_custom(func(a: SimUnit, b: SimUnit) -> bool:
		if absf(a.edge_s - b.edge_s) <= 0.5 and a.station_rank != b.station_rank:
			return a.station_rank < b.station_rank
		if absf(a.edge_s - b.edge_s) <= 0.5:
			return a.id < b.id
		return a.edge_s < b.edge_s
	)
	var count := team_units.size()
	var span := float(count - 1) * spacing
	var limit := maxf(0.0, half_width - max_body * 0.5 - 1.0)
	for i in range(count):
		var u: SimUnit = team_units[i]
		var offset := center - span * 0.5 + float(i) * spacing
		u.lateral_target = clampf(offset, -limit, limit)
		u.edge_slot = i


func _move_on_current_edge(u: SimUnit, dt: float) -> void:
	if u.edge_id == "":
		return
	var length := map_graph.edge_length(u.edge_id)
	var target_s := length if u.edge_dir > 0 else 0.0
	if u.target_edge_id == u.edge_id:
		target_s = u.target_edge_s
	var move_speed := u.speed
	if u.squad_id >= 0:
		move_speed = minf(move_speed, u.move_speed_cap)
	var step := move_speed * dt
	var snap := 0.5
	if u.squad_id >= 0:
		snap = maxf(snap, squad_slot_tolerance)
	var delta := target_s - u.edge_s
	if absf(delta) <= maxf(snap, step):
		u.edge_s = target_s
		_place_on_edge(u)
		u.stationary_time += dt
		if u.target_edge_id == u.edge_id:
			u.state = "hold"
			_mark_move_arrived(u)
		else:
			_exit_edge(u, false)
		return
	u.edge_s += signf(delta) * step
	u.edge_dir = 1 if delta > 0.0 else -1
	_place_on_edge(u)
	u.state = "advance"
	u.stationary_time = 0.0


func _move_on_edge_toward(u: SimUnit, target_s: float, dt: float) -> void:
	var move_speed := u.speed
	if u.squad_id >= 0:
		move_speed = minf(move_speed, u.move_speed_cap)
	var step := move_speed * dt
	var delta := target_s - u.edge_s
	if absf(delta) <= maxf(1.0, step):
		u.edge_s = target_s
		_place_on_edge(u)
		return
	u.edge_s += signf(delta) * step
	_place_on_edge(u)


func _exit_edge(u: SimUnit, at_target: bool) -> void:
	if u.edge_id == "":
		return
	var edge: Dictionary = map_data.edge(u.edge_id)
	var exit_node := String(edge.get("to", "")) if u.edge_dir > 0 else String(edge.get("from", ""))
	var old_edge := u.edge_id
	u.edge_id = ""
	u.edge_s = 0.0
	u.lateral = 0.0
	u.lateral_target = 0.0
	u.node_id = exit_node
	u.set_position(map_data.node_pos(exit_node))
	u.path_index += 1
	u.stationary_time = 0.0
	if at_target:
		u.state = "hold"


func _build_combat_clusters() -> void:
	unit_clusters.clear()
	for u in units:
		u.cluster_id = -1
	var next_cluster := 1
	for start in units:
		if not start.alive or start.cluster_id >= 0:
			continue
		var members: Array = []
		var stack: Array = [start]
		var detect_range := 0.0
		start.cluster_id = next_cluster
		while not stack.is_empty():
			var current: SimUnit = stack.pop_back()
			members.append(current)
			detect_range = maxf(detect_range, current.attack_range * target_range_mult)
			for other in units:
				if not other.alive or other.team != current.team or other.cluster_id >= 0:
					continue
				if current.pos.distance_to(other.pos) <= assist_radius:
					other.cluster_id = next_cluster
					stack.append(other)
		for member in members:
			(member as SimUnit).cluster_detect_range = detect_range
		unit_clusters[next_cluster] = members
		next_cluster += 1


func _can_acquire(u: SimUnit, e: SimUnit, dist: float) -> bool:
	if e.concealed and dist > ambush_detect_radius:
		return false
	return dist <= u.attack_range * target_range_mult


func _find_target(u: SimUnit) -> SimUnit:
	# Keep the current target while it is still within the short acquisition
	# window. This preserves focus fire without infinite aggro.
	if u.target_id >= 0:
		var current := _unit_by_id(u.target_id)
		if current != null and current.alive and current.team != u.team:
			var current_dist := _distance(u, current)
			if _can_acquire(u, current, current_dist):
				return current

	# Immediate self-retaliation, still bounded by the same window.
	var attacker := _unit_by_id(u.last_attacker_id)
	if attacker != null and attacker.alive and attacker.team != u.team:
		var hit_dist := _distance(u, attacker)
		if _can_acquire(u, attacker, hit_dist):
			return attacker

	# Shared threat: the whole connected friendly cluster (transitive within
	# assist_radius) reports recent attackers. This only grants target
	# acquisition; a unit still has to be inside its own attack window to
	# fire, so shared vision never turns into a cross-map chase.
	var assisted := {}
	var cluster: Array = unit_clusters.get(u.cluster_id, [])
	var share_radius := maxf(vision_radius, u.cluster_detect_range)
	for ally in cluster:
		if not ally.alive or ally.team != u.team or ally.id == u.id:
			continue
		# Only fresh attackers are shared. Sharing ordinary targets made the
		# whole cluster focus-fire from safety, which overwhelmed melee lines;
		# the requested behavior is help for an ally who was actually hit.
		if ally.last_attacker_id >= 0 and elapsed - ally.last_hit_time <= threat_memory:
			var ally_attacker := _unit_by_id(ally.last_attacker_id)
			if ally_attacker != null and ally_attacker.alive and ally.pos.distance_to(ally_attacker.pos) <= share_radius:
				assisted[int(ally.last_attacker_id)] = true
	var assisted_best: SimUnit = null
	var assisted_dist := INF
	for e in units:
		if not e.alive or e.team == u.team or not assisted.has(e.id):
			continue
		var dist := _distance(u, e)
		if not _can_acquire(u, e, dist):
			continue
		if assisted_best == null or dist < assisted_dist or (is_equal_approx(dist, assisted_dist) and e.id < assisted_best.id):
			assisted_best = e
			assisted_dist = dist
	if assisted_best != null:
		return assisted_best

	var best: SimUnit = null
	var best_dist := INF
	for e in units:
		if not e.alive or e.team == u.team:
			continue
		var dist := _distance(u, e)
		if not _can_acquire(u, e, dist):
			continue
		if best == null or dist < best_dist or (is_equal_approx(dist, best_dist) and e.id < best.id):
			best = e
			best_dist = dist
	return best


func _nearest_enemy_elsewhere(u: SimUnit) -> SimUnit:
	var best: SimUnit = null
	var best_dist := INF
	for e in units:
		if not e.alive or e.team == u.team:
			continue
		var dist := u.pos.distance_to(e.pos)
		if e.concealed and dist > ambush_detect_radius:
			continue
		if best == null or dist < best_dist:
			best = e
			best_dist = dist
	return best


func _seek_enemy(u: SimUnit, enemy: SimUnit) -> void:
	if enemy == null:
		return
	u.goal_pos = enemy.pos
	u.has_goal = true
	u.nav_path = map_nav.find_path(u.pos, enemy.pos, 6.0)
	u.nav_index = 0
	u.manual_order = false
	u.hold_position = false


func _distance(a: SimUnit, b: SimUnit) -> float:
	return a.pos.distance_to(b.pos)


func _update_heal(u: SimUnit, dt: float) -> void:
	if u.heal_amount <= 0.0:
		return
	u.heal_cd = maxf(0.0, u.heal_cd - dt)
	if u.heal_cd > 0.0:
		return
	var best: SimUnit = null
	var best_ratio := 1.0
	for e in units:
		if not e.alive or e.team != u.team or e.hp >= e.max_hp:
			continue
		if u.pos.distance_to(e.pos) > u.heal_range:
			continue
		var ratio: float = float(e.hp) / maxf(1.0, float(e.max_hp))
		if ratio < best_ratio:
			best_ratio = ratio
			best = e
	if best != null:
		best.hp = minf(best.max_hp, best.hp + u.heal_amount)
		u.heal_cd = u.heal_interval


func _attack_interval(u: SimUnit) -> float:
	var interval := u.attack_interval
	if u.passive == "volley" and u.stationary_time >= 1.5:
		interval *= float(data.get_balance("volley_interval_mult", 0.8))
	return maxf(0.1, interval)


func _perform_attack(u: SimUnit, target: SimUnit) -> void:
	var mult := _damage_multiplier(u.attack_type, u.passive, target)
	var dmg := u.damage * mult
	if u.passive == "charge" and not u.charge_used:
		dmg *= float(data.get_balance("charge_damage_mult", 2.0))
		u.charge_used = true
	if u.terrain_char == "h" and target.terrain_char != "h":
		dmg *= float(map_nav.damage_mult_at(u.pos))
	if u.ambush_ready:
		dmg *= ambush_damage_mult
		u.ambush_ready = false
		u.concealed = false
		u.reveal_until = elapsed + ambush_reveal_time
	if u.projectile_speed > 0.0:
		_spawn_projectile(u, target, dmg)
	else:
		_apply_damage(target, dmg, u.team, u.id)


func _damage_multiplier(attack_type: String, source_passive: String, target: SimUnit) -> float:
	var row: Dictionary = counter_matrix.get(attack_type, {})
	var mult := float(row.get(target.armor_type, 1.0))
	if source_passive == "armor_pierce" and target.armor_type == "heavy":
		mult = maxf(mult, float(data.get_balance("armor_pierce_heavy_mult", 1.25)))
	if source_passive == "siege_master" and target.armor_type == "heavy":
		mult *= float(data.get_balance("siege_master_heavy_mult", 1.25))
	if source_passive == "backstab" and target.attack_type == "ranged":
		mult *= float(data.get_balance("backstab_ranged_mult", 1.5))
	if target.passive == "shield_wall" and attack_type == "ranged":
		mult *= float(data.get_balance("shield_wall_ranged_mult", 0.7))
	return mult


func _spawn_projectile(u: SimUnit, target: SimUnit, dmg: float) -> void:
	var p := SimProjectile.new()
	p.id = next_projectile_id
	next_projectile_id += 1
	p.team = u.team
	p.source_id = u.id
	p.pos = u.pos
	p.speed = u.projectile_speed
	p.target_id = target.id
	p.damage = dmg
	p.source_damage = u.damage
	p.attack_type = u.attack_type
	p.source_passive = u.passive
	projectiles.append(p)


func _update_projectiles(dt: float) -> void:
	for p in projectiles:
		if p.done:
			continue
		var target := _unit_by_id(int(p.target_id))
		if target == null or not target.alive:
			p.done = true
			continue
		var delta: Vector2 = target.pos - p.pos
		var distance: float = delta.length()
		if distance <= 10.0:
			_apply_damage(target, float(p.damage), int(p.team), int(p.source_id))
			if String(p.source_passive) == "splash":
				_apply_splash(p, target)
			p.done = true
		else:
			p.pos += delta.normalized() * minf(distance, float(p.speed) * dt)
	var alive: Array = []
	for p in projectiles:
		if not p.done:
			alive.append(p)
	projectiles = alive


func _apply_splash(p: SimProjectile, primary: SimUnit) -> void:
	var radius := float(data.get_balance("splash_radius", 50.0))
	var ratio := float(data.get_balance("splash_ratio", 0.5))
	for e in units:
		if not e.alive or e.team == p.team or e.id == primary.id:
			continue
		if e.pos.distance_to(primary.pos) <= radius:
			var mult := _damage_multiplier(String(p.attack_type), String(p.source_passive), e)
			_apply_damage(e, float(p.source_damage) * mult * ratio, int(p.team), int(p.source_id))


func _apply_damage(target: SimUnit, amount: float, source_team: int, source_id: int = -1) -> void:
	if not target.alive:
		return
	target.hp -= amount
	if source_id >= 0:
		target.last_attacker_id = source_id
		target.last_hit_time = elapsed
		target.concealed = false
		target.ambush_ready = false
		target.reveal_until = elapsed + ambush_reveal_time
	if target.hp <= 0.0:
		target.hp = 0.0
		target.alive = false
		_release_edge(target)
		_on_unit_killed(target, source_team)


func _release_edge(u: SimUnit) -> void:
	if u.edge_id != "":
		u.edge_id = ""
	u.edge_slot = -1


func _on_unit_killed(target: SimUnit, source_team: int) -> void:
	if target.team == ENEMY and source_team == PLAYER:
		kills += 1
	if target.team == PLAYER:
		player_units_lost += 1
	if not economy_enabled:
		return
	if target.team == ENEMY and source_team == PLAYER:
		var cost := float(target.def.get("cost", 0))
		var ratio := float(data.get_balance("elite_bounty_ratio", 0.3)) if target.is_elite else float(data.get_balance("bounty_ratio", 0.2))
		gold += maxf(1.0, cost * ratio)
		if target.is_target:
			fame += 1
			target_kills += 1
			gold += float(data.get_balance("target_gold", 15.0))


func _check_base_arrival(u: SimUnit) -> void:
	var enemy_base: Dictionary = map_data.base(ENEMY)
	var player_base: Dictionary = map_data.base(PLAYER)
	var enemy_base_pos: Vector2 = enemy_base.get("pos", Vector2.ZERO)
	var player_base_pos: Vector2 = player_base.get("pos", Vector2.ZERO)
	var enemy_radius := 18.0
	var player_radius := 18.0
	if u.team == PLAYER and u.pos.distance_to(enemy_base_pos) <= enemy_radius:
		if defense_mode:
			u.at_base = true
			u.hold_position = true
			u.move_priority = false
			u.state = "hold"
			u.has_goal = false
			u.nav_path = PackedVector2Array()
		else:
			base_hp[ENEMY] = maxi(0, int(base_hp[ENEMY]) - base_damage)
			u.alive = false
	elif u.team == ENEMY and u.pos.distance_to(player_base_pos) <= player_radius:
		var route_id := u.route_id
		leaks_by_unit[u.def_id] = int(leaks_by_unit.get(u.def_id, 0)) + 1
		leaks_by_route[route_id] = int(leaks_by_route.get(route_id, 0)) + 1
		if u.spawn_wave > 0:
			leaks_by_wave[u.spawn_wave] = int(leaks_by_wave.get(u.spawn_wave, 0)) + 1
		if u.is_target:
			target_leaks += 1
		var dmg := int(data.get_balance("elite_base_damage", 2)) if u.is_elite else base_damage
		base_hp[PLAYER] = maxi(0, int(base_hp[PLAYER]) - dmg)
		u.alive = false


func _cleanup_dead() -> void:
	var alive_units: Array = []
	for u in units:
		if u.alive:
			alive_units.append(u)
		else:
			_release_edge(u)
	units = alive_units
	_update_squads(0.0)


func _check_finished() -> void:
	if base_hp[PLAYER] <= 0 and base_hp[ENEMY] <= 0:
		finished = true
		winner = -1
		return
	if base_hp[PLAYER] <= 0:
		finished = true
		winner = ENEMY
		return
	if not defense_mode and base_hp[ENEMY] <= 0:
		finished = true
		winner = PLAYER
		return
	if defense_mode and wave_count > 0 and next_wave_index >= wave_count:
		for u in units:
			if u.alive and u.team == ENEMY:
				return
		for p in projectiles:
			if not p.done and p.team == ENEMY:
				return
		finished = true
		winner = PLAYER


func get_pop_used() -> int:
	var used := 0
	for u in units:
		if u.alive and u.team == PLAYER:
			used += int(u.def.get("pop", 1))
	return used


func _unit_by_id(p_id: int) -> SimUnit:
	for u in units:
		if u.id == p_id:
			return u
	return null


func get_unit_by_id(p_id: int) -> SimUnit:
	return _unit_by_id(p_id)


func is_finished() -> bool:
	return finished


func get_stars() -> int:
	if winner != PLAYER:
		return 0
	var thresholds: Array = level.get("star_thresholds", [])
	var two_star := int(data.get_balance("threshold_2", 12))
	var three_star := int(data.get_balance("threshold_3", 18))
	if thresholds.size() >= 2:
		two_star = int(thresholds[0])
		three_star = int(thresholds[1])
	if int(base_hp[PLAYER]) >= three_star:
		return 3
	if int(base_hp[PLAYER]) >= two_star:
		return 2
	return 1


func _error(text: String) -> void:
	last_error = text
	error_timer = 2.5


func _preferred_text(source: Dictionary, cn_key: String, fallback_key: String) -> String:
	var cn := String(source.get(cn_key, ""))
	if cn != "":
		return cn
	return String(source.get(fallback_key, ""))


func _next_wave_in() -> float:
	if next_wave_index >= waves.size():
		return 0.0
	return maxf(0.0, float(waves[next_wave_index].get("time", 0.0)) - elapsed)


func _route_name_for_value(route_value: Variant, team: int) -> String:
	var spawn_data := _resolve_spawn(team, route_value)
	if spawn_data.is_empty():
		return str(route_value)
	return String(spawn_data.get("name_cn", spawn_data.get("name", route_value)))


func _next_wave_preview() -> Dictionary:
	if endless_mode or next_wave_index >= waves.size():
		return {}
	var wave: Dictionary = waves[next_wave_index]
	var grouped := {}
	var default_route: Variant = wave.get("route", wave.get("lane", 0))
	for spawn in wave.get("spawns", []):
		var route_value: Variant = spawn.get("route", spawn.get("lane", default_route))
		var spawn_data := _resolve_spawn(ENEMY, route_value)
		var route_id := String(spawn_data.get("id", ""))
		var def_id := String(spawn.get("unit", "swordsman"))
		var def: Dictionary = unit_defs.get(def_id, {})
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
			"name": _route_name_for_value(route_id, ENEMY),
			"units": units_out,
		})
	return {
		"time": float(wave.get("time", 0.0)),
		"message": String(wave.get("message", "")),
		"routes": routes_out,
	}


func _result_stats() -> Dictionary:
	var final_comp := {}
	for u in units:
		if u.alive and u.team == PLAYER:
			final_comp[u.def_id] = int(final_comp.get(u.def_id, 0)) + 1
	var recruited := 0
	for guild_id in guild_usage:
		recruited += int(guild_usage[guild_id])
	var avg_unit_cost := float(gold_spent_units) / float(maxi(1, recruited))
	return {
		"leaks_by_unit": leaks_by_unit.duplicate(),
		"leaks_by_route": leaks_by_route.duplicate(),
		"leaks_by_edge": leaks_by_edge.duplicate(),
		"leaks_by_wave": leaks_by_wave.duplicate(),
		"target_total": target_total,
		"target_kills": target_kills,
		"target_leaks": target_leaks,
		"units_lost": player_units_lost,
		"units_recruited": recruited,
		"avg_unit_cost": avg_unit_cost,
		"gold_spent_units": gold_spent_units,
		"gold_spent_guilds": gold_spent_guilds,
		"gold_spent_promote": gold_spent_promote,
		"gold_unspent": int(floor(gold)),
		"final_comp": final_comp,
	}


func charter_slots() -> int:
	if patron_id == "" or patron_rank <= 0:
		return 0
	if patron_support_slots >= 0:
		return patron_support_slots
	if patron_rank >= 2:
		return 2
	return 1


func _charter_snapshot() -> Dictionary:
	var units_out: Array = []
	for def_id in unit_order:
		if not unit_defs.has(def_id):
			continue
		var def: Dictionary = unit_defs[def_id]
		if String(def.get("charter_faction", "")) == "":
			continue
		if patron_id == "" or String(def.get("charter_faction", "")) != patron_id:
			continue
		var unlocked := patron_rank >= int(def.get("charter_rank", 1)) and charter_slots() > 0
		units_out.append({
			"id": String(def_id),
			"name": String(def.get("display_name_cn", def.get("display_name", def_id))),
			"role": String(def.get("role", "")),
			"cost": int(def.get("cost", 0)),
			"pop": int(def.get("pop", 1)),
			"unlocked": unlocked,
			"used": int(charter_counts.get(String(def_id), 0)),
			"max": 1,
		})
	return {
		"patron_id": patron_id,
		"patron_name": patron_name,
		"rank": patron_rank,
		"slots": charter_slots(),
		"used": charter_used,
		"units": units_out,
	}


func _catalog() -> Array:
	var result: Array = []
	for def_id in unit_order:
		if not unit_defs.has(def_id):
			continue
		var base: Dictionary = unit_defs[def_id]
		if bool(base.get("hidden", false)):
			continue
		var effective: Dictionary = _effective_def(def_id)
		var guild_id := String(base.get("guild", ""))
		var tier_needed := int(base.get("relation_tier", 0))
		var attack_type := String(base.get("attack_type", ""))
		var row: Dictionary = counter_matrix.get(attack_type, {})
		var good_vs: Array = []
		var weak_vs: Array = []
		for armor in ["light", "heavy"]:
			var mult := float(row.get(armor, 1.0))
			if mult > 1.0:
				good_vs.append(armor)
			elif mult < 1.0:
				weak_vs.append(armor)
		var unlocked := _unit_unlocked(def_id)
		var guild_short := String(guild_defs.get(guild_id, {}).get("short_cn", guild_defs.get(guild_id, {}).get("short", guild_id)))
		var requirement := "" if unlocked else "%s关系%d" % [guild_short, tier_needed]
		if not _guild_is_unlocked(guild_id):
			requirement = "协会未开放"
		elif int(guild_tier.get(guild_id, -1)) < 0:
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
			"guild_unlocked": _guild_is_unlocked(guild_id),
			"requirement": requirement,
			"station_rank": int(station_rank_by_id.get(def_id, 99)),
		})
	return result


func _guild_snapshot() -> Array:
	var result: Array = []
	for guild_id in guild_order:
		if not guild_defs.has(guild_id):
			continue
		var guild: Dictionary = guild_defs[guild_id]
		var tiers: Array = guild.get("tiers", [])
		var tier := int(guild_tier.get(guild_id, -1))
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
				var unit_def: Dictionary = unit_defs.get(String(unit_id), {})
				next_unit_names.append(String(unit_def.get("display_name_cn", unit_def.get("display_name", unit_id))))
		result.append({
			"id": guild_id,
			"name": String(guild.get("name_cn", guild.get("name", guild_id))),
			"short": String(guild.get("short_cn", guild.get("short", guild_id))),
			"unlocked": _guild_is_unlocked(guild_id),
			"tier": tier,
			"max_tier": tiers.size() - 1,
			"next_cost": next_cost,
			"next_cap": next_cap,
			"next_units": next_units,
			"next_unit_names": next_unit_names,
			"rank_gate": next_rank_gate,
			"can_afford": economy_enabled and next_tier < tiers.size() and gold >= next_cost,
			"favor": int(guild_favor.get(guild_id, 0)),
			"favor_level": _favor_level(guild_id),
			"usage": int(guild_usage.get(guild_id, 0)),
			"identity_cn": String(guild.get("identity_cn", "")),
			"t3_bonus_text_cn": String(guild.get("t3_bonus_text_cn", "")),
		})
	return result


func _route_snapshot() -> Array:
	var result: Array = []
	for spawn_data in player_spawns:
		var route_id := String(spawn_data.get("id", ""))
		var used := 0
		for u in units:
			if u.alive and u.team == PLAYER and u.route_id == route_id:
				used += 1
		var rally: Dictionary = rallies.get(route_id, {})
		var pos: Vector2 = spawn_data.get("pos", Vector2.ZERO)
		var rally_pos: Vector2 = rally.get("pos", map_data.spawn_rally(route_id))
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


func _squads_snapshot() -> Array:
	var result: Array = []
	for squad_id in squads:
		var squad: Dictionary = squads[squad_id]
		var leader := _unit_by_id(int(squad.get("leader_id", -1)))
		var target_pos: Vector2 = squad.get("target_pos", Vector2.ZERO)
		result.append({
			"id": int(squad_id),
			"route_id": String(squad.get("route_id", "")),
			"leader_id": int(squad.get("leader_id", -1)),
			"leader_name": String(leader.def.get("display_name_cn", leader.def_id)) if leader != null else "",
			"member_count": (squad.get("member_ids", []) as Array).size(),
			"speed_cap": float(squad.get("speed_cap", 0.0)),
			"effective_cap": float(squad.get("effective_cap", 0.0)),
			"spacing": float(squad.get("spacing", station_spacing)),
			"state": String(squad.get("state", "")),
			"mode": formation_mode,
			"cols": int(squad.get("cols", 1)),
			"rows": int(squad.get("rows", 1)),
			"member_ids": (squad.get("member_ids", []) as Array).duplicate(),
			"target_pos": [target_pos.x, target_pos.y],
			"move_priority": bool(squad.get("move_priority", true)),
			"arrived": bool(squad.get("arrived", false)),
		})
	return result


func get_snapshot() -> Dictionary:
	var unit_data: Array = []
	for u in units:
		if not u.alive:
			continue
		var unit_guild := String(u.def.get("guild", ""))
		var guild_def: Dictionary = guild_defs.get(unit_guild, {})
		var guild_name := String(guild_def.get("short_cn", guild_def.get("short", unit_guild)))
		unit_data.append({
			"id": u.id,
			"team": u.team,
			"pos": [u.pos.x, u.pos.y],
			"x": u.pos.x,
			"y": u.pos.y,
			"edge_id": u.edge_id,
			"edge_s": u.edge_s,
			"lateral": u.lateral,
			"edge_slot": u.edge_slot,
			"body_width": u.body_width,
			"body_height": u.body_height,
			"route_id": u.route_id,
			"waiting": u.waiting,
			"station_rank": u.station_rank,
			"squad_id": u.squad_id,
			"squad_rank": u.squad_rank,
			"squad_state": u.squad_state,
			"squad_speed_cap": u.move_speed_cap if u.squad_id >= 0 else 0.0,
			"move_priority": u.move_priority,
			"cluster_id": u.cluster_id,
			"is_leader": u.squad_id >= 0 and int(squads.get(u.squad_id, {}).get("leader_id", -1)) == u.id,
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
			"at_base": u.at_base,
			"station_slot": u.station_slot,
			"terrain_char": u.terrain_char,
			"terrain_name": String(map_data.terrain_def_at_world(u.pos).get("name_cn", "")),
			"concealed": u.concealed,
			"ambush_ready": u.ambush_ready,
			"group_arrived": u.group_arrived,
			"slot_row": u.slot_row,
			"slot_col": u.slot_col,
			"slot_index": u.slot_index,
		})
	var projectile_data: Array = []
	for p in projectiles:
		projectile_data.append({
			"id": p.id,
			"team": p.team,
			"pos": [p.pos.x, p.pos.y],
			"target_id": p.target_id,
		})
	var cooldowns_out: Dictionary = {}
	for route_id in spawn_cd:
		cooldowns_out[route_id] = spawn_cd[route_id].duplicate()
	return {
		"tick": tick_count,
		"elapsed": elapsed,
		"origin_id": origin_id,
		"origin_name": origin_name,
		"origin_guild": origin_guild,
		"patron_id": patron_id,
		"patron_name": patron_name,
		"patron_rank": patron_rank,
		"patron_gold_bonus": patron_gold_bonus,
		"patron_pop_bonus": patron_pop_bonus,
		"contract_term": contract_term,
		"contract_text": contract_text,
		"contract_gold_bonus": contract_gold_bonus,
		"contract_pop_bonus": contract_pop_bonus,
		"contract_cost_mult": contract_cost_mult,
		"charter": _charter_snapshot(),
		"base_hp": base_hp.duplicate(),
		"base_hp_max": base_hp_max,
		"base_damage": base_damage,
		"base_nodes": base_nodes.duplicate(),
		"units": unit_data,
		"projectiles": projectile_data,
		"finished": finished,
		"winner": winner,
		"stars": get_stars(),
		"world_width": world_width,
		"world_height": world_height,
		"player_base_x": map_data.base_x(PLAYER),
		"player_base_y": map_data.base_y(PLAYER),
		"enemy_base_x": map_data.base_x(ENEMY),
		"enemy_base_y": map_data.base_y(ENEMY),
		"player_base_name": map_data.base_name(PLAYER),
		"enemy_base_name": map_data.base_name(ENEMY),
		"map": map_snapshot,
		"routes": _route_snapshot(),
		"squads": _squads_snapshot(),
		"station_order": station_order.duplicate(),
		"formation_mode": formation_mode,
		"favor_hp_per_level": float(data.get_balance("favor_level_hp_damage", 0.02)),
		"favor_cost_per_level": float(data.get_balance("favor_level_cost", 0.01)),
		"enemy_spawns": enemy_spawns.duplicate(true),
		"level_name": String(level.get("name_cn", level.get("name", "沙盒"))),
		"contract": int(level.get("contract", 0)),
		"brief": String(level.get("brief", "")),
		"gold": int(floor(gold)),
		"gold_exact": gold,
		"stipend": stipend,
		"income": stipend,
		"pop_used": get_pop_used(),
		"pop_max": pop_max,
		"fame": fame,
		"target_kills": target_kills,
		"target_total": target_total,
		"next_wave_preview": _next_wave_preview(),
		"result_stats": _result_stats(),
		"rep_rank": rep_rank,
		"max_rank": promo_kills.size(),
		"promo_kills": int(promo_kills[rep_rank]) if rep_rank < promo_kills.size() else 0,
		"promo_cost": int(promo_cost[rep_rank]) if rep_rank < promo_cost.size() else 0,
		"catalog": _catalog(),
		"guilds": _guild_snapshot(),
		"guild_usage": guild_usage.duplicate(),
		"cooldowns": cooldowns_out,
		"wave_index": endless_wave if endless_mode else next_wave_index,
		"wave_count": 0 if endless_mode else wave_count,
		"next_wave_in": endless_timer if endless_mode else _next_wave_in(),
		"kills": kills,
		"score": (endless_wave * 100 + kills * 10 + int(base_hp[PLAYER]) * 50) if endless_mode else 0,
		"message": wave_message,
		"error": last_error,
		"mode": "endless" if endless_mode else ("defense" if defense_mode else "debug"),
	}
