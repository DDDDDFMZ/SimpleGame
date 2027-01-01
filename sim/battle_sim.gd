class_name BattleSim
extends RefCounted

## Slim battle simulation facade orchestrating five pure-logic subsystems:
## EconomySystem, WaveSpawner, SquadController, CombatSystem, and SnapshotBuilder.
## Zero SceneTree/Node dependencies; preserves compatibility methods for existing tests.

const PLAYER := 0
const ENEMY := 1
const TICK_DT := 0.05
const TICK_HZ := 20.0
const RECRUIT_QUEUE_MAX := 8

const MapNavScript := preload("res://sim/map_nav.gd")
const SpatialGridScript := preload("res://sim/spatial_grid.gd")
const BaseStateScript := preload("res://sim/models/base_state.gd")
const BattleEventScript := preload("res://sim/models/battle_event.gd")
const BattleCommandScript := preload("res://sim/models/battle_command.gd")
const EconomySystemScript := preload("res://sim/systems/economy_system.gd")
const WaveSpawnerScript := preload("res://sim/systems/wave_spawner.gd")
const SquadControllerScript := preload("res://sim/systems/squad_controller.gd")
const CombatSystemScript := preload("res://sim/systems/combat_system.gd")
const SnapshotBuilderScript := preload("res://sim/systems/snapshot_builder.gd")
const MapFeatureSystemScript := preload("res://sim/systems/map_feature_system.gd")

var seed: int = 1
var rng := RandomNumberGenerator.new()
var tick_count: int = 0
var elapsed: float = 0.0

var units: Array = []
var units_by_id: Dictionary = {}
var projectiles: Array = []
var commands: Array = []
var events: Array = []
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
var promo_kills: Array = [1, 2, 4]
var promo_cost: Array = [45, 90, 140]
var counter_matrix: Dictionary = {}
var next_id: int = 1
var next_projectile_id: int = 1

var map_data: MapData
var map_nav: RefCounted
var map_snapshot: Dictionary = {}
var spatial_grid: RefCounted
var world_width: float = 1600.0
var world_height: float = 900.0
var player_spawns: Array = []
var enemy_spawns: Array = []
var bases: Dictionary = {}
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
var melee_vision_bonus: float = 96.0
var ranged_vision_mult: float = 1.25
var retaliate_radius: float = 220.0
var melee_leash_radius: float = 160.0
var ranged_leash_radius: float = 90.0
var threat_memory: float = 2.5
var lateral_speed: float = 30.0
var unit_clusters: Dictionary = {}
var squads: Dictionary = {}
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
var recruit_queue: Array = []
var next_recruit_queue_id: int = 1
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
var strategic_gold_bonus: int = 0
var strategic_weaken_elites: int = 0
var strategic_text: String = ""
var hero_level: int = 0
var hero_gold_bonus: int = 0
var hero_order_cost_mult: float = 1.0
var early_calls: int = 0
var wave_time_offset: float = 0.0
var pending_endless_choices: Array = []
var active_endless_pacts: Array = []
var endless_enemy_hp_mult: float = 1.0
var endless_enemy_speed_mult: float = 1.0
var endless_bounty_mult: float = 1.0
var endless_order_cd_mult: float = 1.0
var endless_cost_mult: float = 1.0
var endless_stipend_bonus: float = 0.0
var endless_double_target: bool = false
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
var gold_spent_forge: int = 0
var gold_spent_orders: int = 0
var gold_refunded_dismiss: int = 0
var rep_rank: int = 0
var guild_tier: Dictionary = {}
var guild_forge_level: Dictionary = {}
var guild_forge_branch: Dictionary = {}
var guild_usage: Dictionary = {}
var order_cooldowns: Dictionary = {}
var order_uses: Dictionary = {}
var active_field_heals: Array = []
var meta_unlocked_guilds: Array = []
var guild_favor: Dictionary = {}
var level_available_guilds: Array = []

var level: Dictionary = {}
var waves: Array = []
var next_wave_index: int = 0
var wave_count: int = 0
var wave_message: String = ""
var wave_message_code: String = ""
var wave_message_args: Array = []
var message_timer: float = 0.0
var last_error: String = ""
var last_error_code: String = ""
var last_error_args: Array = []
var error_timer: float = 0.0
var defense_mode: bool = false
var endless_mode: bool = false
var economy_enabled: bool = true
var endless_wave: int = 0
var endless_timer: float = 10.0
var kills: int = 0
var score: int = 0
var econ_bonus_gold: float = 0.0
var finished: bool = false
var winner: int = -1

var economy: RefCounted
var wave_spawner: RefCounted
var squad_controller: RefCounted
var combat_system: RefCounted
var snapshot_builder: RefCounted
var map_features: RefCounted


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
	_init_profile(p_profile)
	_load_balance_constants()

	map_data = data.map_for_level(level)
	map_nav = MapNavScript.new(map_data, data.terrain_defs)
	spatial_grid = SpatialGridScript.new(64.0)
	map_snapshot = map_data.to_snapshot()
	var lvl_atmo := String(level.get("atmosphere", ""))
	if lvl_atmo != "":
		map_snapshot["atmosphere"] = lvl_atmo
	var lvl_water := String(level.get("water_profile", ""))
	if lvl_water != "":
		map_snapshot["water_profile"] = lvl_water
	var extra_props: Variant = level.get("extra_props", [])
	if extra_props is Array and not (extra_props as Array).is_empty():
		var snap_props: Array = (map_snapshot.get("props", []) as Array).duplicate(true)
		for ep in extra_props:
			if ep is Dictionary:
				snap_props.append((ep as Dictionary).duplicate(true))
		map_snapshot["props"] = snap_props
	world_width = map_data.world_width
	world_height = map_data.world_height
	base_nodes = [map_data.base_node_id(PLAYER), map_data.base_node_id(ENEMY)]
	player_spawns = map_data.spawns_for_team(PLAYER)
	enemy_spawns = map_data.spawns_for_team(ENEMY)

	formation_mode = "custom" if String(p_profile.get("formation_mode", "auto")) == "custom" else "auto"
	station_order = _build_station_order(p_profile)
	for i in range(station_order.size()):
		station_rank_by_id[String(station_order[i])] = i

	economy = EconomySystemScript.new(self)
	wave_spawner = WaveSpawnerScript.new(self)
	squad_controller = SquadControllerScript.new(self)
	combat_system = CombatSystemScript.new(self)
	snapshot_builder = SnapshotBuilderScript.new(self)

	_init_bases(p_base_hp, p_base_damage)
	_init_routes()
	stipend = float(level.get("stipend", 2.5))
	gold = float(level.get("starting_gold", 150.0)) + patron_gold_bonus + contract_gold_bonus + strategic_gold_bonus + hero_gold_bonus

	waves = (level.get("waves", []) as Array).duplicate(true)
	if strategic_weaken_elites > 0 and not waves.is_empty():
		var left_to_weaken := strategic_weaken_elites
		for wi in range(waves.size() - 1, -1, -1):
			if left_to_weaken <= 0:
				break
			var spawns: Array = waves[wi].get("spawns", [])
			for si in range(spawns.size()):
				if left_to_weaken <= 0:
					break
				var sp: Dictionary = spawns[si]
				if bool(sp.get("elite", false)):
					sp["elite"] = false
					left_to_weaken -= 1
	wave_count = waves.size()
	for wave in waves:
		for spawn in wave.get("spawns", []):
			if bool(spawn.get("target", false)):
				target_total += int(spawn.get("count", 1))
	var level_mode := String(level.get("mode", ""))
	defense_mode = level_mode == "defense" or level_mode == "endless"
	endless_mode = level_mode == "endless"
	var intro := _preferred_text(level, "intro_message_cn", "intro_message")
	if strategic_text != "":
		intro = "%s · %s" % [strategic_text, intro] if intro != "" else strategic_text
	_set_message("", [], intro, 4.0)

	meta_unlocked_guilds = p_profile.get("unlocked_guilds", [])
	guild_favor = p_profile.get("guild_favor", {})
	level_available_guilds = (level.get("available_guilds", guild_order) as Array).duplicate()
	if origin_guild != "" and not level_available_guilds.has(origin_guild):
		level_available_guilds.append(origin_guild)
	for guild_id in guild_order:
		guild_tier[guild_id] = 0 if origin_guild != "" and origin_free_tier0 and guild_id == origin_guild else -1
		guild_forge_level[guild_id] = 0
		guild_forge_branch[guild_id] = ""
		guild_usage[guild_id] = 0
	economy.recompute_cap()
	if origin_guild != "":
		_spawn_company_veteran()
	var preselected: Variant = p_profile.get("preselected_support", [])
	if preselected is Array:
		for value in preselected:
			_spawn_preselected_support(String(value))
	var altar_raw: Variant = level.get("altar_spawn", {})
	if typeof(altar_raw) == TYPE_DICTIONARY and not (altar_raw as Dictionary).is_empty():
		var ad: Dictionary = altar_raw
		var altar_id := String(ad.get("unit", "outer_pact_altar"))
		var altar_route := String(ad.get("route", "enemy_mid"))
		if unit_defs.has(altar_id) and _spawn_unit(ENEMY, altar_route, altar_id, false, false, 0, true, false):
			var altar_u: SimUnit = units[units.size() - 1]
			var raw_pos: Variant = ad.get("pos", [])
			if raw_pos is Array and (raw_pos as Array).size() >= 2:
				var apos: Vector2 = map_nav.snap_to_walkable(Vector2(float(raw_pos[0]), float(raw_pos[1])), 6.0)
				altar_u.set_position(apos)
				altar_u.last_move_pos = apos
	map_features = MapFeatureSystemScript.new(self)


func _init_profile(p_profile: Dictionary) -> void:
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
	strategic_gold_bonus = int(p_profile.get("strategic_gold", 0))
	strategic_weaken_elites = maxi(0, int(p_profile.get("strategic_weaken_elites", 0)))
	strategic_text = String(p_profile.get("strategic_text", ""))
	if p_profile.has("hero_level"):
		hero_level = clampi(int(p_profile.get("hero_level", 1)), 1, 5)
		var bonus_levels := maxi(0, hero_level - 1)
		var per_lv_gold := float(data.get_balance("hero_gold_per_level", 5.0))
		hero_gold_bonus = 0 if bonus_levels == 0 else (25 if bonus_levels >= 4 else int(round(float(bonus_levels) * (per_lv_gold + 1.0))))
		var red := float(data.get_balance("hero_order_cost_reduction_per_level", 0.04))
		hero_order_cost_mult = clampf(1.0 - float(bonus_levels) * red, 0.70, 1.0)
	else:
		hero_level = 0
		hero_gold_bonus = 0
		hero_order_cost_mult = 1.0


func _load_balance_constants() -> void:
	promo_kills = data.get_balance("promo_kills", [1, 2, 4])
	promo_cost = data.get_balance("promo_cost", [45, 90, 140])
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
	melee_vision_bonus = float(data.get_balance("melee_vision_bonus", 96.0))
	ranged_vision_mult = float(data.get_balance("ranged_vision_mult", 1.25))
	retaliate_radius = float(data.get_balance("retaliate_radius", 220.0))
	melee_leash_radius = float(data.get_balance("melee_leash_radius", 160.0))
	ranged_leash_radius = float(data.get_balance("ranged_leash_radius", 90.0))
	threat_memory = float(data.get_balance("threat_memory", 2.5))
	lateral_speed = float(data.get_balance("lateral_speed", 30.0))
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


func _init_bases(p_base_hp: int, p_base_damage: int) -> void:
	base_hp_max = int(level.get("base_hp", p_base_hp))
	base_damage = int(level.get("base_damage", p_base_damage))
	bases.clear()
	for raw_base in map_data.bases:
		var bid := String(raw_base.get("id", ""))
		var team := int(raw_base.get("team", 0))
		var b_hp := int(raw_base.get("hp", 0))
		if b_hp <= 0:
			b_hp = base_hp_max
		bases[bid] = BaseStateScript.new(
			bid,
			team,
			raw_base.get("pos", Vector2.ZERO),
			float(raw_base.get("radius", 30.0)),
			b_hp,
			String(raw_base.get("name_cn", raw_base.get("name", bid)))
		)
	sync_base_hp()


func _init_routes() -> void:
	squad_controller.clear()
	route_paths.clear()
	enemy_route_paths.clear()
	for spawn_data in player_spawns:
		var spawn_id := String(spawn_data.get("id", ""))
		var rally_pos := map_data.spawn_rally(spawn_id)
		rallies[spawn_id] = {"pos": rally_pos, "custom": false}
		route_paths[spawn_id] = map_nav.find_path(spawn_data.get("pos", Vector2.ZERO), rally_pos, 6.0)
	for spawn_data in enemy_spawns:
		var spawn_id := String(spawn_data.get("id", ""))
		enemy_route_paths[spawn_id] = map_nav.route_path(spawn_id, PLAYER)
	for spawn_data in player_spawns + enemy_spawns:
		spawn_cd[String(spawn_data.get("id", ""))] = {}


func sync_base_hp() -> void:
	var hp0 := 0
	var hp1 := 0
	for bid in bases:
		var b = bases[bid]
		if b.team == PLAYER:
			hp0 += maxi(0, b.hp)
		elif b.team == ENEMY:
			hp1 += maxi(0, b.hp)
	base_hp = [hp0, hp1]


func alive_base_positions(team: int) -> Array:
	var out: Array = []
	for bid in bases:
		var b = bases[bid]
		if b.team == team and b.is_alive():
			out.append(b.pos)
	return out


func base_flow_key(team: int) -> String:
	var ids: Array = []
	for bid in bases:
		var b = bases[bid]
		if b.team == team and b.is_alive():
			ids.append(bid)
	ids.sort()
	return "bases_%d_%s" % [team, ",".join(PackedStringArray(ids))]


func emit_event(event_type: String, pos: Vector2 = Vector2.ZERO, payload: Dictionary = {}) -> void:
	events.append(BattleEventScript.new(event_type, tick_count, pos, payload))


# --- station / formation configuration ---------------------------------------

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
		return String(a) < String(b) if ra == rb else ra < rb
	)
	for def_id in defaults:
		if _station_eligible(String(def_id)) and not result.has(String(def_id)):
			result.append(String(def_id))
	return result


func set_station_order(order: Array) -> void:
	station_order = _build_station_order({"station_order": order})
	station_rank_by_id.clear()
	for i in range(station_order.size()):
		station_rank_by_id[String(station_order[i])] = i
	for u in units:
		u.station_rank = int(station_rank_by_id.get(u.def_id, 99))
	economy.mark_dirty()


func set_formation_mode(mode: String) -> void:
	formation_mode = "custom" if mode == "custom" else "auto"
	squad_controller.mark_all_reflow_dirty()


# --- public command queue ----------------------------------------------------

func queue_spawn(team: int, route: Variant, def_id: String, elite: bool = false) -> void:
	if finished:
		return
	if not unit_defs.has(def_id):
		_error_code("ERR_UNKNOWN_UNIT", [], "未知职业")
		return
	var spawn_data := _resolve_spawn(team, route)
	if spawn_data.is_empty():
		_error_code("ERR_INVALID_ROUTE", [], "路线无效")
		return
	commands.append(BattleCommandScript.spawn(team, String(spawn_data.get("id", "")), def_id, elite))


func queue_recruit_batch(route: Variant, def_id: String, count: int = 1) -> void:
	if finished:
		return
	if not unit_defs.has(def_id):
		_error_code("ERR_UNKNOWN_UNIT", [], "未知职业")
		return
	var spawn_data := _resolve_spawn(PLAYER, route)
	if spawn_data.is_empty():
		_error_code("ERR_INVALID_ROUTE", [], "路线无效")
		return
	commands.append(BattleCommandScript.enqueue_recruit(String(spawn_data.get("id", "")), def_id, maxi(1, count)))


func queue_cancel_recruit(index: int) -> void:
	if finished or index < 0:
		return
	commands.append(BattleCommandScript.cancel_recruit_queue(index))


func queue_clear_recruit() -> void:
	if finished:
		return
	commands.append(BattleCommandScript.clear_recruit_queue())


func queue_charter_spawn(def_id: String, route: Variant) -> void:
	if finished:
		return
	if not unit_defs.has(def_id):
		_error_code("ERR_UNKNOWN_UNIT", [], "未知援军")
		return
	commands.append(BattleCommandScript.charter_spawn(def_id, route))


func queue_guild_action(guild_id: String) -> void:
	if finished or not guild_defs.has(guild_id):
		return
	commands.append(BattleCommandScript.guild_action(guild_id))


func queue_promote() -> void:
	if finished or rep_rank >= promo_kills.size():
		return
	commands.append(BattleCommandScript.promote())


func queue_forge(guild_id: String, branch_id: String = "") -> void:
	if finished or not guild_defs.has(guild_id):
		return
	commands.append(BattleCommandScript.forge_guild(guild_id, branch_id))


func queue_call_wave_early() -> void:
	if finished:
		return
	commands.append(BattleCommandScript.call_wave_early())


func queue_choose_endless_pact(pact_id: String) -> void:
	if finished or pact_id == "":
		return
	commands.append(BattleCommandScript.choose_endless_pact(pact_id))


func queue_order(order_id: String, world_pos: Vector2 = Vector2.ZERO, route: Variant = 0) -> void:
	if finished or order_id == "":
		return
	commands.append(BattleCommandScript.tactical_order(order_id, world_pos, route))


func queue_dismiss(unit_ids: Array) -> void:
	if finished or unit_ids.is_empty():
		return
	commands.append(BattleCommandScript.dismiss_units(unit_ids))


func queue_set_rally(route: Variant, world_pos: Vector2) -> void:
	if finished:
		return
	var spawn_data := _resolve_spawn(PLAYER, route)
	if spawn_data.is_empty():
		return
	commands.append(BattleCommandScript.rally(String(spawn_data.get("id", "")), world_pos))


func queue_set_advance_line(route: Variant, x: float) -> void:
	var spawn_data := _resolve_spawn(PLAYER, route)
	if spawn_data.is_empty():
		return
	var pos: Vector2 = spawn_data.get("pos", Vector2(x, map_data.base_y(PLAYER)))
	queue_set_rally(String(spawn_data.get("id", "")), Vector2(x, pos.y))


func queue_move_squad(unit_ids: Array, world_pos: Variant) -> void:
	if finished:
		return
	commands.append(BattleCommandScript.move_squad(unit_ids, _as_world_pos(world_pos)))


func queue_hold_squad(unit_ids: Array) -> void:
	if finished:
		return
	commands.append(BattleCommandScript.hold_squad(unit_ids))


func queue_return_squad(unit_ids: Array) -> void:
	if finished:
		return
	commands.append(BattleCommandScript.return_squad(unit_ids))


func _as_world_pos(value: Variant) -> Vector2:
	if value is Vector2:
		return value
	if value is Array and value.size() >= 2:
		return Vector2(float(value[0]), float(value[1]))
	return Vector2(float(value), map_data.base_y(PLAYER))


# --- main fixed-step loop ----------------------------------------------------

func tick() -> void:
	if finished:
		return
	events.clear()
	elapsed += TICK_DT
	if economy_enabled:
		gold += economy.effective_stipend() * TICK_DT
	economy.update_cooldowns(TICK_DT)
	_update_timers(TICK_DT)
	_apply_commands()
	economy.process_recruit_queue()
	wave_spawner.update(TICK_DT)
	if map_features != null:
		map_features.update(TICK_DT)
	spatial_grid.rebuild(units)
	squad_controller.update_squads(TICK_DT)
	combat_system.build_combat_clusters()
	for u in units:
		if u.alive:
			u.prev_pos = u.pos
			u.prune_modifiers(elapsed)
			_update_unit(u, TICK_DT)
	combat_system.update_projectiles(TICK_DT)
	_cleanup_dead()
	_check_finished()
	if endless_mode:
		score = endless_wave * 100 + kills * 10 + int(base_hp[PLAYER]) * 50
	tick_count += 1


func _update_timers(dt: float) -> void:
	if message_timer > 0.0:
		message_timer = maxf(0.0, message_timer - dt)
		if message_timer == 0.0:
			wave_message = ""
			wave_message_code = ""
			wave_message_args.clear()
	if error_timer > 0.0:
		error_timer = maxf(0.0, error_timer - dt)
		if error_timer == 0.0:
			last_error = ""
			last_error_code = ""
			last_error_args.clear()


func _apply_commands() -> void:
	for cmd in commands:
		var ctype: String = cmd["type"] if cmd is Dictionary else String(cmd.type)
		match ctype:
			"spawn":
				if cmd is Dictionary:
					_spawn_unit(int(cmd["team"]), String(cmd["route"]), String(cmd["def_id"]), bool(cmd.get("elite", false)))
				else:
					_spawn_unit(cmd.team, String(cmd.route), cmd.def_id, cmd.elite)
			"enqueue_recruit":
				if cmd is Dictionary:
					economy.apply_enqueue_recruit(cmd.get("route", 0), String(cmd.get("def_id", "")), int(cmd.get("count", 1)))
				else:
					economy.apply_enqueue_recruit(cmd.route, cmd.def_id, cmd.count)
			"cancel_recruit_queue":
				economy.apply_cancel_recruit_queue(int(cmd.get("index", -1)) if cmd is Dictionary else cmd.queue_index)
			"clear_recruit_queue":
				economy.apply_clear_recruit_queue()
			"charter_spawn":
				if cmd is Dictionary:
					economy.apply_charter_spawn(String(cmd["def_id"]), cmd.get("route", 0))
				else:
					economy.apply_charter_spawn(cmd.def_id, cmd.route)
			"guild_action":
				economy.apply_guild_action(String(cmd["guild"]) if cmd is Dictionary else cmd.guild_id)
			"promote":
				economy.apply_promote()
			"forge_guild":
				if cmd is Dictionary:
					economy.apply_forge(String(cmd["guild"]), String(cmd.get("branch_id", "")))
				else:
					economy.apply_forge(cmd.guild_id, cmd.branch_id)
			"call_wave_early":
				wave_spawner.call_wave_early()
			"choose_endless_pact":
				wave_spawner.apply_endless_pact(String(cmd.get("pact_id", "")) if cmd is Dictionary else cmd.def_id)
			"tactical_order":
				if cmd is Dictionary:
					economy.apply_order(String(cmd["order_id"]), cmd.get("pos", Vector2.ZERO), cmd.get("route", 0))
				else:
					economy.apply_order(cmd.def_id, cmd.world_pos, cmd.route)
			"dismiss_units":
				economy.apply_dismiss(cmd["ids"] if cmd is Dictionary else cmd.unit_ids)
			"rally":
				if cmd is Dictionary:
					squad_controller.apply_rally(String(cmd["route"]), cmd["pos"])
				else:
					squad_controller.apply_rally(String(cmd.route), cmd.world_pos)
			"move_squad":
				if cmd is Dictionary:
					squad_controller.apply_move_squad(cmd["ids"], cmd["pos"])
				else:
					squad_controller.apply_move_squad(cmd.unit_ids, cmd.world_pos)
			"hold_squad":
				squad_controller.apply_hold_squad(cmd["ids"] if cmd is Dictionary else cmd.unit_ids)
			"return_squad":
				squad_controller.apply_return_squad(cmd["ids"] if cmd is Dictionary else cmd.unit_ids)
	commands.clear()


func _update_unit(u: SimUnit, dt: float) -> void:
	u.attack_cd = maxf(0.0, u.attack_cd - dt)
	u.combat_cooldown = maxf(0.0, u.combat_cooldown - dt)
	combat_system.update_heal(u, dt)
	if u.is_structure:
		combat_system.update_special_unit(u, dt)
		return
	if u.is_boss or u.has_ability("mud_regen"):
		combat_system.update_special_unit(u, dt)

	var target: SimUnit = combat_system.find_target(u)
	var keep_target_id := -1
	var start_pos := u.pos
	var eff_range: float = combat_system.effective_attack_range(u)
	if target != null and u.pos.distance_to(target.pos) <= eff_range:
		u.state = "attack"
		u.target_id = target.id
		keep_target_id = target.id
		if u.attack_cd <= 0.0:
			combat_system.perform_attack(u, target)
			u.attack_cd = combat_system.attack_interval(u)
		if not u.move_priority:
			combat_system.settle_unit_state(u, dt, start_pos)
			combat_system.check_base_arrival(u)
			return

	if u.explicit_hold:
		u.state = "hold"
		u.target_id = target.id if target != null else -1
		combat_system.settle_unit_state(u, dt, start_pos)
		combat_system.check_base_arrival(u)
		return

	var engaged_target := false
	if target != null and not u.move_priority:
		var t_dist := u.pos.distance_to(target.pos)
		if t_dist > eff_range:
			var is_retaliating := target.id == u.last_attacker_id and elapsed - u.last_hit_time <= threat_memory
			var leash := melee_leash_radius if u.attack_type == "melee" else ranged_leash_radius
			if is_retaliating:
				leash = maxf(leash, retaliate_radius)
			var allow_engage := false
			if u.has_guard_pos:
				var max_target_dist := leash + eff_range
				allow_engage = target.pos.distance_to(u.guard_pos) <= max_target_dist and u.pos.distance_to(u.guard_pos) <= leash + 20.0
			elif u.team == ENEMY or u.squad_id < 0:
				allow_engage = true
			if allow_engage:
				engaged_target = true
				u.state = "engage"
				u.target_id = target.id
				squad_controller.steer_toward(u, target.pos, dt)
				if u.stuck_time >= 0.4:
					var chase_path: PackedVector2Array = map_nav.find_path(u.pos, target.pos, u.body_width * 0.5, 0.1)
					if chase_path.size() >= 2:
						squad_controller.steer_toward(u, chase_path[1], dt)
				combat_system.settle_unit_state(u, dt, start_pos)
				combat_system.check_base_arrival(u)
				return

	if target == null and u.team == PLAYER and defense_mode and next_wave_index >= wave_count and not u.manual_order and not u.explicit_hold and not u.move_priority and u.nav_path.is_empty() and not u.has_goal:
		var seek: SimUnit = combat_system.nearest_enemy_elsewhere(u)
		if seek != null:
			combat_system.seek_enemy(u, seek)

	if u.squad_id >= 0:
		if u.squad_state == "holding":
			if u.slot_world != Vector2.ZERO and u.pos.distance_to(u.slot_world) > 6.0:
				u.state = "regroup"
				squad_controller.steer_toward(u, u.slot_world, dt)
				if u.stuck_time >= stuck_sidestep_time:
					var rpath: PackedVector2Array = map_nav.find_path(u.pos, u.slot_world, u.body_width * 0.5, 0.1)
					if rpath.size() >= 2:
						squad_controller.steer_toward(u, rpath[1], dt)
						u.stuck_time = 0.0
			else:
				u.state = "hold"
		else:
			u.state = String(u.squad_state)
			if u.slot_world != Vector2.ZERO:
				if not u.nav_path.is_empty():
					squad_controller.follow_group_rejoin(u, dt)
				else:
					squad_controller.steer_toward(u, u.slot_world, dt)
					if u.stuck_time >= stuck_sidestep_time and u.pos.distance_to(u.slot_world) > 8.0:
						var rejoin: PackedVector2Array = map_nav.find_path(u.pos, u.slot_world, u.body_width * 0.5, 0.1)
						if rejoin.size() >= 2:
							u.nav_path = rejoin
							u.nav_index = 0
							u.stuck_time = 0.0
		u.target_id = keep_target_id if not engaged_target else target.id
		combat_system.settle_unit_state(u, dt, start_pos)
		combat_system.check_base_arrival(u)
		return

	if u.team == ENEMY and not u.manual_order and u.has_goal:
		if squad_controller.follow_enemy_flow(u, dt):
			u.target_id = keep_target_id
			combat_system.settle_unit_state(u, dt, start_pos)
			combat_system.check_base_arrival(u)
			return

	if not u.nav_path.is_empty():
		squad_controller.follow_nav_path(u, dt)
	elif u.has_goal:
		if u.pos.distance_to(u.goal_pos) > 1.0:
			squad_controller.steer_toward(u, u.goal_pos, dt)
		else:
			u.has_goal = false
			if u.team == PLAYER:
				u.guard_pos = u.goal_pos
				u.has_guard_pos = true
			u.state = "hold"
	elif u.has_guard_pos and u.pos.distance_to(u.guard_pos) > 10.0:
		squad_controller.steer_toward(u, u.guard_pos, dt)
		if u.stuck_time >= stuck_sidestep_time:
			var gpath: PackedVector2Array = map_nav.find_path(u.pos, u.guard_pos, u.body_width * 0.5, 0.1)
			if gpath.size() >= 2:
				squad_controller.steer_toward(u, gpath[1], dt)
				u.stuck_time = 0.0
		u.state = "regroup"
	else:
		u.state = "hold"
	u.target_id = keep_target_id
	combat_system.settle_unit_state(u, dt, start_pos)
	combat_system.check_base_arrival(u)


func _cleanup_dead() -> void:
	var alive_units: Array = []
	for u in units:
		if u.alive:
			alive_units.append(u)
		else:
			units_by_id.erase(u.id)
	units = alive_units
	squad_controller.update_squads(0.0)


func _check_finished() -> void:
	var any_player_alive := false
	var any_enemy_alive := false
	for bid in bases:
		var b = bases[bid]
		if b.is_alive():
			if b.team == PLAYER:
				any_player_alive = true
			elif b.team == ENEMY:
				any_enemy_alive = true
	sync_base_hp()
	if not any_player_alive and not any_enemy_alive:
		finished = true
		winner = -1
		return
	if not any_player_alive:
		finished = true
		winner = ENEMY
		return
	if not defense_mode and not any_enemy_alive:
		finished = true
		winner = PLAYER
		return
	if defense_mode and wave_count > 0 and next_wave_index >= wave_count:
		for u in units:
			if u.alive and u.team == ENEMY and not u.is_structure:
				return
		for p in projectiles:
			if not p.done and p.team == ENEMY:
				return
		finished = true
		winner = PLAYER


# --- unit spawning -----------------------------------------------------------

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
		return list[posmod(int(route_value), list.size())]
	return list[0]


func _reserve_station_slot(route_id: String) -> int:
	var used := {}
	for u in units:
		if u.alive and u.team == PLAYER and u.route_id == route_id and u.station_slot >= 0:
			used[u.station_slot] = true
	var slot := 0
	while used.has(slot):
		slot += 1
	return slot


func _spawn_unit(team: int, route_value: Variant, def_id: String, elite: bool = false, is_target: bool = false, wave_number: int = 0, free: bool = false, charter: bool = false) -> bool:
	if not unit_defs.has(def_id):
		_error_code("ERR_UNKNOWN_UNIT", [], "未知职业")
		return false
	var spawn_data := _resolve_spawn(team, route_value)
	if spawn_data.is_empty():
		_error_code("ERR_INVALID_ROUTE", [], "路线无效")
		return false
	var route_id := String(spawn_data.get("id", ""))
	var def: Dictionary
	if team == PLAYER:
		if economy_enabled and not free and not charter and not economy.unit_unlocked(def_id):
			_error_code("ERR_UNIT_LOCKED", [], "职业尚未解锁")
			return false
		def = economy.effective_def(def_id)
	else:
		def = unit_defs[def_id]

	var paid_cost := 0
	if team == PLAYER and free:
		if get_pop_used() + int(def.get("pop", 1)) > pop_max:
			_error_code("ERR_POP_FULL", [], "已达招募上限")
			return false
	elif team == PLAYER and economy_enabled:
		var cost := int(def.get("cost", 0))
		var pop := int(def.get("pop", 1))
		if gold < cost:
			_error_code("ERR_NO_GOLD", [], "金币不足")
			return false
		if get_pop_used() + pop > pop_max:
			_error_code("ERR_POP_FULL", [], "已达招募上限")
			return false
		var route_cooldowns: Dictionary = spawn_cd.get(route_id, {})
		if float(route_cooldowns.get(def_id, 0.0)) > 0.0:
			_error_code("ERR_ON_COOLDOWN", [], "该职业仍在冷却")
			return false
		gold -= cost
		gold_spent_units += cost
		paid_cost = cost
		route_cooldowns[def_id] = float(def.get("cooldown", 3.0))
		spawn_cd[route_id] = route_cooldowns
		var guild_id := String(def.get("guild", ""))
		if guild_id != "":
			guild_usage[guild_id] = int(guild_usage.get(guild_id, 0)) + 1

	var spawn_pos: Vector2 = map_nav.snap_to_walkable(spawn_data.get("pos", map_data.base_pos(team)), 6.0)
	var unit := SimUnit.new(next_id, team, def_id, def, spawn_pos, elite, is_target)
	if team == ENEMY and endless_mode:
		unit.max_hp *= endless_enemy_hp_mult
		unit.hp = unit.max_hp
		unit.speed *= endless_enemy_speed_mult
	unit.spawn_wave = wave_number
	unit.spawn_time = elapsed
	unit.paid_cost = paid_cost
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
		unit.checkpoint_index = 0
		unit.has_goal = true
		unit.goal_pos = target_pos
		unit.nav_path = PackedVector2Array()
		unit.nav_index = 0
	next_id += 1
	units.append(unit)
	units_by_id[unit.id] = unit
	snapshot_builder.mark_stats_dirty()
	emit_event("unit_spawned", spawn_pos, {"unit_id": unit.id, "def_id": def_id, "team": team})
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
	if player_spawns.is_empty() or company_veteran_id == "" or not unit_defs.has(company_veteran_id):
		return
	var spawn_id := String(player_spawns[0].get("id", ""))
	if spawn_id != "":
		_spawn_unit(PLAYER, spawn_id, company_veteran_id, false, false, 0, true)


# --- compatibility facade wrappers -------------------------------------------

func _guild_is_unlocked(guild_id: String) -> bool:
	return economy.guild_is_unlocked(guild_id)


func _unit_unlocked(def_id: String) -> bool:
	return economy.unit_unlocked(def_id)


func _favor_level(guild_id: String) -> int:
	return economy.favor_level(guild_id)


func _effective_def(def_id: String) -> Dictionary:
	return economy.effective_def(def_id)


func _recompute_cap() -> void:
	economy.recompute_cap()


func charter_slots() -> int:
	return economy.charter_slots()


func _catalog() -> Array:
	return snapshot_builder.build_catalog()


func _move_toward(u: SimUnit, target: Vector2, dt: float) -> void:
	squad_controller.steer_toward(u, target, dt)


func _perform_attack(u: SimUnit, target: SimUnit) -> void:
	combat_system.perform_attack(u, target)


func _apply_damage(target: SimUnit, amount: float, source_team: int, source_id: int = -1) -> void:
	combat_system.apply_damage(target, amount, source_team, source_id)


func _damage_multiplier(attack_type: String, source_passive: String, target: SimUnit) -> float:
	return combat_system.damage_multiplier(null, attack_type, source_passive, target)


func _settle_unit_state(u: SimUnit, dt: float, start_pos: Vector2) -> void:
	combat_system.settle_unit_state(u, dt, start_pos)


func _find_target(u: SimUnit) -> SimUnit:
	return combat_system.find_target(u)


func _build_combat_clusters() -> void:
	spatial_grid.rebuild(units)
	combat_system.build_combat_clusters()


func _clear_unit_squad(u: SimUnit) -> void:
	squad_controller.clear_unit_squad(u)


func _unit_by_id(p_id: int) -> SimUnit:
	if p_id < 0:
		return null
	var cached: Variant = units_by_id.get(p_id, null)
	if cached != null and cached.alive:
		return cached
	for u in units:
		if u.id == p_id:
			units_by_id[p_id] = u
			return u
	return null


func get_unit_by_id(p_id: int) -> SimUnit:
	return _unit_by_id(p_id)


func get_pop_used() -> int:
	var used := 0
	for u in units:
		if u.alive and u.team == PLAYER:
			used += int(u.def.get("pop", 1))
	return used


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


func get_snapshot() -> Dictionary:
	return snapshot_builder.build_full()


func get_dynamic_snapshot() -> Dictionary:
	return snapshot_builder.build_dynamic()


func _error(text: String) -> void:
	_error_code("", [], text)


func _error_code(code: String, args: Array, fallback_text: String) -> void:
	last_error_code = code
	last_error_args = args.duplicate()
	last_error = fallback_text
	error_timer = 2.5
	emit_event("error", Vector2.ZERO, {"code": code, "args": args, "text": fallback_text})


func _set_message(code: String, args: Array, fallback_text: String, duration: float = 2.0) -> void:
	wave_message_code = code
	wave_message_args = args.duplicate()
	wave_message = fallback_text
	message_timer = duration


func _preferred_text(source: Dictionary, cn_key: String, fallback_key: String) -> String:
	var cn := String(source.get(cn_key, ""))
	return cn if cn != "" else String(source.get(fallback_key, ""))


func _route_name_for_value(route_value: Variant, team: int) -> String:
	var spawn_data := _resolve_spawn(team, route_value)
	if spawn_data.is_empty():
		return str(route_value)
	return String(spawn_data.get("name_cn", spawn_data.get("name", route_value)))
