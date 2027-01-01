class_name GameData
extends RefCounted

const UNITS_PATH := "res://data/units.json"
const GUILDS_PATH := "res://data/guilds.json"
const ORIGINS_PATH := "res://data/origins.json"
const FACTIONS_PATH := "res://data/factions.json"
const BALANCE_PATH := "res://data/balance.json"
const COUNTERS_PATH := "res://data/counters.json"
const CAMPAIGN_PATH := "res://data/campaign.json"
const TERRAIN_PATH := "res://data/terrain.json"
const TerrainDefsScript := preload("res://sim/terrain_defs.gd")

const VALID_ATTACK_TYPES := ["melee", "ranged", "siege"]
const VALID_ARMOR_TYPES := ["light", "heavy"]
const REQUIRED_UNIT_FIELDS := [
	"display_name_cn", "guild", "relation_tier", "role", "cost", "pop",
	"hp", "damage", "attack_interval", "range", "speed", "attack_type",
	"armor_type", "body_width", "body_height", "station_rank", "sort_order",
]
const REQUIRED_GUILD_FIELDS := [
	"name_cn", "short_cn", "identity_cn", "unlock_after", "sort_order", "tiers",
]
const REQUIRED_TIER_FIELDS := ["cost", "cap", "rank_gate"]
const REQUIRED_ORIGIN_FIELDS := [
	"name_cn", "short_cn", "description_cn", "starting_guild",
	"free_tier0", "company_veteran", "sort_order",
]
const REQUIRED_FACTION_FIELDS := [
	"name_cn", "short_cn", "identity_cn", "description_cn", "sort_order", "ranks",
]
const REQUIRED_FACTION_RANK_FIELDS := ["trust", "gold", "pop", "support_slots", "text"]
const REQUIRED_FACTION_CONTRACT_FIELDS := ["id", "text", "gold", "pop", "cost_mult"]
const BALANCE_SCHEMA := {
	"base_pop": {"type": "number", "required": true},
	"pop_per_rank": {"type": "number", "required": true},
	"promo_kills": {"type": "array", "required": true},
	"promo_cost": {"type": "array", "required": true},
	"rank_bonuses": {"type": "object_array", "required": false},
	"forge_rank_gate": {"type": "number", "required": false},
	"dismiss_refund_ratio": {"type": "number", "required": false},
	"dismiss_wounded_refund_ratio": {"type": "number", "required": false},
	"dismiss_wounded_hp_threshold": {"type": "number", "required": false},
	"dismiss_grace_seconds": {"type": "number", "required": false},
	"tactical_orders": {"type": "dict", "required": false},
	"wave_gold_base": {"type": "number", "required": true},
	"wave_gold_per_wave": {"type": "number", "required": true},
	"target_gold": {"type": "number", "required": true},
	"bounty_ratio": {"type": "number", "required": true},
	"elite_bounty_ratio": {"type": "number", "required": true},
	"favor_level_thresholds": {"type": "array", "required": true},
	"favor_level_hp_damage": {"type": "number", "required": true},
	"favor_level_cost": {"type": "number", "required": true},
	"hero_xp_base": {"type": "number", "required": true},
	"hero_xp_growth": {"type": "number", "required": true},
	"hero_max_level": {"type": "number", "required": true},
	"hero_xp_first_base": {"type": "number", "required": true},
	"hero_xp_per_star": {"type": "number", "required": true},
	"hero_xp_per_tier": {"type": "number", "required": true},
	"hero_xp_per_new_star": {"type": "number", "required": true},
	"endless_budget_base": {"type": "number", "required": true},
	"endless_budget_per_wave": {"type": "number", "required": true},
	"endless_budget_quadratic": {"type": "number", "required": true},
	"road_slot_width": {"type": "number", "required": true},
	"road_slot_padding": {"type": "number", "required": true},
	"squad_spacing": {"type": "number", "required": true},
	"squad_slot_tolerance": {"type": "number", "required": true},
	"squad_regroup_distance": {"type": "number", "required": true},
	"assist_radius": {"type": "number", "required": true},
	"vision_radius": {"type": "number", "required": true},
	"target_range_mult": {"type": "number", "required": true},
	"melee_vision_bonus": {"type": "number", "required": false},
	"ranged_vision_mult": {"type": "number", "required": false},
	"retaliate_radius": {"type": "number", "required": false},
	"melee_leash_radius": {"type": "number", "required": false},
	"ranged_leash_radius": {"type": "number", "required": false},
	"threat_memory": {"type": "number", "required": true},
	"lateral_speed": {"type": "number", "required": true},
	"ambush_setup_time": {"type": "number", "required": true},
	"ambush_detect_radius": {"type": "number", "required": true},
	"ambush_damage_mult": {"type": "number", "required": true},
	"ambush_reveal_time": {"type": "number", "required": true},
	"formation_slot_gap": {"type": "number", "required": true},
	"formation_row_gap": {"type": "number", "required": true},
	"formation_edge_margin": {"type": "number", "required": true},
	"formation_lookahead": {"type": "number", "required": true},
	"formation_refresh": {"type": "number", "required": true},
	"formation_slow_floor": {"type": "number", "required": true},
	"formation_max_frontage": {"type": "number", "required": true},
	"formation_regroup_distance": {"type": "number", "required": true},
	"local_avoid_radius": {"type": "number", "required": true},
	"local_avoid_weight": {"type": "number", "required": true},
	"stuck_sidestep_time": {"type": "number", "required": true},
	"stuck_rejoin_time": {"type": "number", "required": true},
	"base_arrival_padding": {"type": "number", "required": true},
	"elite_base_damage": {"type": "number", "required": false},
	"shield_wall_ranged_mult": {"type": "number", "required": false},
	"armor_pierce_heavy_mult": {"type": "number", "required": false},
	"siege_master_heavy_mult": {"type": "number", "required": false},
	"backstab_ranged_mult": {"type": "number", "required": false},
	"volley_interval_mult": {"type": "number", "required": false},
	"charge_damage_mult": {"type": "number", "required": false},
	"splash_ratio": {"type": "number", "required": false},
	"splash_radius": {"type": "number", "required": false},
	"threshold_2": {"type": "number", "required": false},
	"threshold_3": {"type": "number", "required": false},
	"road_capacity_px_per_unit": {"type": "number", "required": false},
	"road_capacity_max": {"type": "number", "required": false},
	"station_spacing": {"type": "number", "required": false},
	"stat_mult_cap": {"type": "number", "required": false},
	"early_call_gold_mult": {"type": "number", "required": false},
	"early_call_cd_ratio": {"type": "number", "required": false},
	"endless_wave_gold_base": {"type": "number", "required": false},
	"endless_wave_gold_per_wave": {"type": "number", "required": false},
	"hero_gold_per_level": {"type": "number", "required": false},
	"hero_order_cost_reduction_per_level": {"type": "number", "required": false},
	"high_ground_range_mult": {"type": "number", "required": false},
	"blight_burst_damage": {"type": "number", "required": false},
	"blight_burst_radius": {"type": "number", "required": false},
	"shield_breaker_heavy_mult": {"type": "number", "required": false},
	"altar_destroy_gold": {"type": "number", "required": false},
	"endless_scale_start_wave": {"type": "number", "required": false},
	"endless_enemy_hp_scale_per_wave": {"type": "number", "required": false},
	"endless_enemy_dmg_scale_per_wave": {"type": "number", "required": false},
	"pounce_backline_mult": {"type": "number", "required": false},
	"mud_regen_base": {"type": "number", "required": false},
	"mud_regen_swamp": {"type": "number", "required": false},
	"drowned_burst_damage": {"type": "number", "required": false},
	"drowned_burst_radius": {"type": "number", "required": false},
	"drowned_chill_mult": {"type": "number", "required": false},
	"drowned_chill_duration": {"type": "number", "required": false},
}

var units_path: String = UNITS_PATH
var guilds_path: String = GUILDS_PATH
var origins_path: String = ORIGINS_PATH
var factions_path: String = FACTIONS_PATH
var balance_path: String = BALANCE_PATH
var counters_path: String = COUNTERS_PATH
var campaign_path: String = CAMPAIGN_PATH

var unit_defs: Dictionary = {}
var unit_order: Array = []
var guild_defs: Dictionary = {}
var guild_order: Array = []
var origin_defs: Dictionary = {}
var origin_order: Array = []
var faction_defs: Dictionary = {}
var faction_order: Array = []
var balance: Dictionary = {}
var counters: Dictionary = {}
var campaign: Dictionary = {}
var campaign_nodes: Dictionary = {}
var campaign_order: Array = []
var campaign_edges: Array = []
var chapter2_nodes: Dictionary = {}
var chapter2_order: Array = []
var chapter2_edges: Array = []
var chapter2_level_defs: Dictionary = {}
var factions_unlock_after: int = 0
var endless_after_nodes: Array = []
var level_paths: Dictionary = {}
var level_defs: Dictionary = {}
var map_defs: Dictionary = {}
var terrain_defs: RefCounted
var unlock_guilds: Array = []
var endless_path: String = ""
var errors: Array = []


func configure_paths(p_units: String = UNITS_PATH, p_guilds: String = GUILDS_PATH, p_balance: String = BALANCE_PATH, p_counters: String = COUNTERS_PATH, p_campaign: String = CAMPAIGN_PATH, p_origins: String = ORIGINS_PATH, p_factions: String = FACTIONS_PATH) -> void:
	units_path = p_units
	guilds_path = p_guilds
	origins_path = p_origins
	factions_path = p_factions
	balance_path = p_balance
	counters_path = p_counters
	campaign_path = p_campaign


func load_all() -> bool:
	errors.clear()
	unit_defs.clear()
	unit_order.clear()
	guild_defs.clear()
	guild_order.clear()
	origin_defs.clear()
	origin_order.clear()
	faction_defs.clear()
	faction_order.clear()
	balance.clear()
	counters.clear()
	campaign_nodes.clear()
	campaign_order.clear()
	campaign_edges.clear()
	chapter2_nodes.clear()
	chapter2_order.clear()
	chapter2_edges.clear()
	chapter2_level_defs.clear()
	factions_unlock_after = 0
	endless_after_nodes.clear()
	level_paths.clear()
	level_defs.clear()
	map_defs.clear()
	unlock_guilds.clear()

	_load_units()
	_load_guilds()
	_load_origins()
	_load_factions()
	_load_balance()
	_load_counters()
	_load_campaign()
	_load_terrain()
	_load_maps()
	_validate()

	if not errors.is_empty():
		for err in errors:
			push_error("GameData: " + String(err))
		return false
	return true


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		errors.append("%s: file missing" % path)
		return {}
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		errors.append("%s: file empty" % path)
		return {}
	var json := JSON.new()
	var parse_error := json.parse(text)
	if parse_error != OK:
		errors.append("%s: invalid JSON at line %d: %s" % [path, json.get_error_line(), json.get_error_message()])
		return {}
	if typeof(json.data) != TYPE_DICTIONARY:
		errors.append("%s: top level must be an object" % path)
		return {}
	return json.data


func _as_int(value: Variant, fallback: int = 0) -> int:
	if value is int:
		return value
	if value is float:
		return int(value)
	if value is String and String(value).is_valid_int():
		return int(String(value))
	return fallback


func _as_float(value: Variant, fallback: float = 0.0) -> float:
	if value is int or value is float:
		return float(value)
	if value is String and String(value).is_valid_float():
		return float(String(value))
	return fallback


func _as_bool(value: Variant, fallback: bool = false) -> bool:
	if value is bool:
		return value
	if value is int or value is float:
		return int(value) != 0
	if value is String:
		return String(value).strip_edges().to_lower() in ["true", "1", "yes"]
	return fallback


func _load_units() -> void:
	var source := _read_json(units_path)
	for key in source:
		var def_id := String(key).strip_edges()
		if def_id == "":
			errors.append("%s: empty unit id" % units_path)
			continue
		var row: Variant = source[key]
		if typeof(row) != TYPE_DICTIONARY:
			errors.append("%s.%s: unit must be an object" % [units_path, def_id])
			continue
		var d: Dictionary = row
		for field in REQUIRED_UNIT_FIELDS:
			if not d.has(field):
				errors.append("%s.%s: missing field %s" % [units_path, def_id, field])
		var sort_order := _as_int(d.get("sort_order"), unit_order.size())
		var def := {
			"id": def_id,
			"name_key": String(d.get("name_key", "")),
			"display_name": String(d.get("display_name", def_id)),
			"display_name_cn": String(d.get("display_name_cn", d.get("display_name", def_id))),
			"guild": String(d.get("guild", "")),
			"relation_tier": _as_int(d.get("relation_tier"), 0),
			"role": String(d.get("role", "")),
			"recruitable": _as_bool(d.get("recruitable"), true),
			"hidden": _as_bool(d.get("hidden"), false),
			"enemy_pool": _as_bool(d.get("enemy_pool"), true),
			"is_structure": _as_bool(d.get("is_structure"), false),
			"is_boss": _as_bool(d.get("is_boss"), false),
			"min_endless_wave": _as_int(d.get("min_endless_wave"), 1),
			"charter_faction": String(d.get("charter_faction", "")),
			"charter_rank": _as_int(d.get("charter_rank"), 0),
			"cost": _as_int(d.get("cost"), 0),
			"pop": _as_int(d.get("pop"), 1),
			"hp": _as_float(d.get("hp"), 100.0),
			"damage": _as_float(d.get("damage"), 10.0),
			"attack_interval": _as_float(d.get("attack_interval"), 1.0),
			"range": _as_float(d.get("range"), 24.0),
			"speed": _as_float(d.get("speed"), 50.0),
			"attack_type": String(d.get("attack_type", "melee")),
			"armor_type": String(d.get("armor_type", "light")),
			"passive": String(d.get("passive", "")),
			"projectile_speed": _as_float(d.get("projectile_speed"), 0.0),
			"cooldown": _as_float(d.get("cooldown"), 3.0),
			"heal_amount": _as_float(d.get("heal_amount"), 0.0),
			"heal_interval": _as_float(d.get("heal_interval"), 0.0),
			"heal_range": _as_float(d.get("heal_range"), 0.0),
			"body_width": _as_float(d.get("body_width"), 14.0),
			"body_height": _as_float(d.get("body_height"), 20.0),
			"station_rank": _as_int(d.get("station_rank"), sort_order),
			"sort_order": sort_order,
			"notes": String(d.get("notes", "")),
		}
		unit_defs[def_id] = def
		unit_order.append({"id": def_id, "sort_order": sort_order})
	unit_order.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["sort_order"]) == int(b["sort_order"]):
			return String(a["id"]) < String(b["id"])
		return int(a["sort_order"]) < int(b["sort_order"])
	)
	var ordered_ids: Array = []
	for entry in unit_order:
		ordered_ids.append(String(entry["id"]))
	unit_order = ordered_ids


func _load_guilds() -> void:
	var source := _read_json(guilds_path)
	for key in source:
		var guild_id := String(key).strip_edges()
		if guild_id == "":
			continue
		var row: Variant = source[key]
		if typeof(row) != TYPE_DICTIONARY:
			errors.append("%s.%s: guild must be an object" % [guilds_path, guild_id])
			continue
		var d: Dictionary = row
		for field in REQUIRED_GUILD_FIELDS:
			if not d.has(field):
				errors.append("%s.%s: missing field %s" % [guilds_path, guild_id, field])
		var tiers: Array = []
		var raw_tiers: Variant = d.get("tiers", [])
		if raw_tiers is Array:
			for raw_tier in raw_tiers:
				if typeof(raw_tier) != TYPE_DICTIONARY:
					errors.append("%s.%s: tier must be an object" % [guilds_path, guild_id])
					continue
				var tier: Dictionary = raw_tier
				for field in REQUIRED_TIER_FIELDS:
					if not tier.has(field):
						errors.append("%s.%s: tier missing field %s" % [guilds_path, guild_id, field])
				tiers.append({
					"cost": _as_int(tier.get("cost"), 0),
					"cap": _as_int(tier.get("cap"), 0),
					"rank_gate": _as_int(tier.get("rank_gate"), 0),
					"units": [],
				})
		var t3_bonus: Dictionary = {}
		var raw_bonus: Variant = d.get("t3_bonus", {})
		if raw_bonus is Dictionary:
			for bonus_key in raw_bonus:
				var key_name := String(bonus_key)
				if not (key_name in ["hp_mult", "damage_mult", "range_mult", "heal_mult"]):
					errors.append("%s.%s: unknown t3_bonus key %s" % [guilds_path, guild_id, key_name])
					continue
				var raw_value: Variant = raw_bonus[bonus_key]
				if not (raw_value is int or raw_value is float) or float(raw_value) <= 0.0:
					errors.append("%s.%s: t3_bonus.%s must be positive numeric" % [guilds_path, guild_id, key_name])
					continue
				t3_bonus[key_name] = float(raw_value)
		var forge_levels: Array = []
		var raw_forge: Variant = d.get("forge_levels", [])
		if raw_forge is Array:
			for raw_fl in raw_forge:
				if typeof(raw_fl) != TYPE_DICTIONARY:
					errors.append("%s.%s: forge_levels entry must be an object" % [guilds_path, guild_id])
					continue
				var fl: Dictionary = raw_fl
				var fl_cost := _as_int(fl.get("cost"), -1)
				if fl_cost < 0:
					errors.append("%s.%s: forge_levels cost must be non-negative" % [guilds_path, guild_id])
					continue
				var entry := {
					"cost": fl_cost,
					"hp_mult": _as_float(fl.get("hp_mult"), 1.0),
					"damage_mult": _as_float(fl.get("damage_mult"), 1.0),
					"range_mult": _as_float(fl.get("range_mult"), 1.0),
					"heal_mult": _as_float(fl.get("heal_mult"), 1.0),
					"cost_mult": _as_float(fl.get("cost_mult"), 1.0),
					"text_cn": String(fl.get("text_cn", "")),
				}
				for mk in ["hp_mult", "damage_mult", "range_mult", "heal_mult", "cost_mult"]:
					if float(entry[mk]) <= 0.0:
						errors.append("%s.%s: forge_levels.%s must be positive numeric" % [guilds_path, guild_id, mk])
				forge_levels.append(entry)
		var lv3_branches: Array = []
		var raw_branches: Variant = d.get("lv3_branches", [])
		if raw_branches is Array:
			for raw_br in raw_branches:
				if typeof(raw_br) == TYPE_DICTIONARY:
					var br: Dictionary = raw_br
					var br_id := String(br.get("id", "")).strip_edges()
					if br_id != "":
						lv3_branches.append({
							"id": br_id,
							"name_cn": String(br.get("name_cn", br_id)),
							"desc_cn": String(br.get("desc_cn", "")),
						})
		var name_cn := String(d.get("name_cn", d.get("name", guild_id)))
		guild_defs[guild_id] = {
			"id": guild_id,
			"name": String(d.get("name", guild_id)),
			"name_cn": name_cn,
			"short": String(d.get("short", guild_id)),
			"short_cn": String(d.get("short_cn", d.get("short", guild_id))),
			"identity_cn": String(d.get("identity_cn", "")),
			"unlock_after": _as_int(d.get("unlock_after"), 0),
			"sort_order": _as_int(d.get("sort_order"), 0),
			"t3_bonus": t3_bonus,
			"t3_bonus_text_cn": String(d.get("t3_bonus_text_cn", "")),
			"forge_name_cn": String(d.get("forge_name_cn", name_cn + "锻造")),
			"forge_levels": forge_levels,
			"lv3_branches": lv3_branches,
			"tiers": tiers,
		}
	for def_id in unit_order:
		var def: Dictionary = unit_defs[String(def_id)]
		var guild_id := String(def.get("guild", ""))
		if not bool(def.get("recruitable", true)) or not guild_defs.has(guild_id):
			continue
		var tier_index := int(def.get("relation_tier", 0))
		var tiers: Array = guild_defs[guild_id]["tiers"]
		if tier_index >= 0 and tier_index < tiers.size():
			tiers[tier_index]["units"].append(String(def_id))
	var sortable: Array = []
	for guild_id in guild_defs:
		sortable.append({"id": guild_id, "sort_order": int(guild_defs[guild_id]["sort_order"])})
	sortable.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["sort_order"]) == int(b["sort_order"]):
			return String(a["id"]) < String(b["id"])
		return int(a["sort_order"]) < int(b["sort_order"])
	)
	guild_order.clear()
	for entry in sortable:
		guild_order.append(String(entry["id"]))


func _load_origins() -> void:
	var source := _read_json(origins_path)
	for key in source:
		var origin_id := String(key).strip_edges()
		if origin_id == "":
			errors.append("%s: empty origin id" % origins_path)
			continue
		var row: Variant = source[key]
		if typeof(row) != TYPE_DICTIONARY:
			errors.append("%s.%s: origin must be an object" % [origins_path, origin_id])
			continue
		var d: Dictionary = row
		for field in REQUIRED_ORIGIN_FIELDS:
			if not d.has(field):
				errors.append("%s.%s: missing field %s" % [origins_path, origin_id, field])
		origin_defs[origin_id] = {
			"id": origin_id,
			"name_cn": String(d.get("name_cn", origin_id)),
			"short_cn": String(d.get("short_cn", d.get("name_cn", origin_id))),
			"description_cn": String(d.get("description_cn", "")),
			"starting_guild": String(d.get("starting_guild", "")),
			"free_tier0": _as_bool(d.get("free_tier0"), true),
			"company_veteran": String(d.get("company_veteran", "")),
			"sort_order": _as_int(d.get("sort_order"), origin_order.size()),
			"recommended": _as_bool(d.get("recommended"), false),
		}
	var sortable: Array = []
	for origin_id in origin_defs:
		sortable.append({"id": origin_id, "sort_order": int(origin_defs[origin_id]["sort_order"])})
	sortable.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["sort_order"]) == int(b["sort_order"]):
			return String(a["id"]) < String(b["id"])
		return int(a["sort_order"]) < int(b["sort_order"])
	)
	origin_order.clear()
	for entry in sortable:
		origin_order.append(String(entry["id"]))


func _load_factions() -> void:
	var source := _read_json(factions_path)
	for key in source:
		var faction_id := String(key).strip_edges()
		if faction_id == "":
			errors.append("%s: empty faction id" % factions_path)
			continue
		var row: Variant = source[key]
		if typeof(row) != TYPE_DICTIONARY:
			errors.append("%s.%s: faction must be an object" % [factions_path, faction_id])
			continue
		var d: Dictionary = row
		for field in REQUIRED_FACTION_FIELDS:
			if not d.has(field):
				errors.append("%s.%s: missing field %s" % [factions_path, faction_id, field])
		var ranks: Array = []
		var raw_ranks: Variant = d.get("ranks", [])
		if raw_ranks is Array:
			for raw_rank in raw_ranks:
				if typeof(raw_rank) != TYPE_DICTIONARY:
					errors.append("%s.%s: rank must be an object" % [factions_path, faction_id])
					continue
				var rank: Dictionary = raw_rank
				for field in REQUIRED_FACTION_RANK_FIELDS:
					if not rank.has(field):
						errors.append("%s.%s rank: missing field %s" % [factions_path, faction_id, field])
				ranks.append({
					"trust": _as_int(rank.get("trust"), 0),
					"gold": _as_int(rank.get("gold"), 0),
					"pop": _as_int(rank.get("pop"), 0),
					"support_slots": _as_int(rank.get("support_slots"), 0),
					"text": String(rank.get("text", "")),
				})
		var contracts: Array = []
		var raw_contracts: Variant = d.get("contracts", [])
		if raw_contracts is Array:
			for raw_contract in raw_contracts:
				if typeof(raw_contract) != TYPE_DICTIONARY:
					errors.append("%s.%s: contract must be an object" % [factions_path, faction_id])
					continue
				var contract: Dictionary = raw_contract
				for field in REQUIRED_FACTION_CONTRACT_FIELDS:
					if not contract.has(field):
						errors.append("%s.%s contract: missing field %s" % [factions_path, faction_id, field])
				contracts.append({
					"id": String(contract.get("id", "")),
					"text": String(contract.get("text", "")),
					"gold": _as_int(contract.get("gold"), 0),
					"pop": _as_int(contract.get("pop"), 0),
					"cost_mult": _as_float(contract.get("cost_mult"), 1.0),
				})
		faction_defs[faction_id] = {
			"id": faction_id,
			"name_cn": String(d.get("name_cn", faction_id)),
			"short_cn": String(d.get("short_cn", d.get("name_cn", faction_id))),
			"identity_cn": String(d.get("identity_cn", "")),
			"description_cn": String(d.get("description_cn", "")),
			"sort_order": _as_int(d.get("sort_order"), faction_order.size()),
			"ranks": ranks,
			"contracts": contracts,
		}
	var sortable: Array = []
	for faction_id in faction_defs:
		sortable.append({"id": faction_id, "sort_order": int(faction_defs[faction_id]["sort_order"])})
	sortable.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["sort_order"]) == int(b["sort_order"]):
			return String(a["id"]) < String(b["id"])
		return int(a["sort_order"]) < int(b["sort_order"])
	)
	faction_order.clear()
	for entry in sortable:
		faction_order.append(String(entry["id"]))


func _load_balance() -> void:
	var source := _read_json(balance_path)
	for key in source:
		var value: Variant = source[key]
		if String(key) in ["promo_kills", "promo_cost"] and value is Array:
			var ints: Array = []
			for item in value:
				ints.append(_as_int(item))
			value = ints
		balance[String(key)] = value


func _load_counters() -> void:
	var source := _read_json(counters_path)
	for key in source:
		var row: Variant = source[key]
		if typeof(row) != TYPE_DICTIONARY:
			errors.append("%s.%s: counter row must be an object" % [counters_path, String(key)])
			continue
		var d: Dictionary = row
		counters[String(key)] = {
			"light": _as_float(d.get("light"), 1.0),
			"heavy": _as_float(d.get("heavy"), 1.0),
		}


func _load_campaign() -> void:
	var parsed := _read_json(campaign_path)
	if parsed.is_empty():
		return
	campaign = parsed
	var raw_nodes: Variant = campaign.get("nodes", [])
	if raw_nodes is Array and not (raw_nodes as Array).is_empty():
		_load_campaign_v2(raw_nodes as Array)
	else:
		_load_campaign_v1()
	for unlock in campaign.get("unlock_guilds", []):
		unlock_guilds.append({
			"after_node": _as_int(unlock.get("after_node", unlock.get("after_contract", 0)), 0),
			"guild": String(unlock.get("guild", "")),
		})
	if campaign.has("factions_unlock_after"):
		factions_unlock_after = _as_int(campaign.get("factions_unlock_after", 0), 0)
	var endless: Dictionary = campaign.get("endless", {})
	endless_path = String(endless.get("path", ""))
	if endless_path == "":
		errors.append("%s: endless.path missing" % campaign_path)
	elif not FileAccess.file_exists(endless_path):
		errors.append("%s: endless path missing %s" % [campaign_path, endless_path])
	var raw_after: Variant = endless.get("after_nodes", [])
	if raw_after is Array:
		for node_id in raw_after:
			endless_after_nodes.append(_as_int(node_id, 0))
	if endless_after_nodes.is_empty():
		for node_id in campaign_order:
			var has_outgoing := false
			for edge in campaign_edges:
				if int(edge[0]) == int(node_id):
					has_outgoing = true
					break
			if not has_outgoing:
				endless_after_nodes.append(int(node_id))


func _load_campaign_v2(raw_nodes: Array) -> void:
	for raw_node in raw_nodes:
		if typeof(raw_node) != TYPE_DICTIONARY:
			errors.append("%s: campaign node must be an object" % campaign_path)
			continue
		var node: Dictionary = raw_node
		var node_id := _as_int(node.get("id", 0), 0)
		if node_id <= 0:
			errors.append("%s: campaign node has invalid id" % campaign_path)
			continue
		if campaign_nodes.has(node_id):
			errors.append("%s: duplicate campaign node %d" % [campaign_path, node_id])
			continue
		var requires: Array = []
		var raw_requires: Variant = node.get("requires", [])
		if raw_requires is Array:
			for required in raw_requires:
				var required_id := _as_int(required, 0)
				if required_id > 0:
					requires.append(required_id)
		var allowed: Array = []
		var raw_allowed: Variant = node.get("allowed_patrons", [])
		if raw_allowed is Array:
			for faction_id in raw_allowed:
				allowed.append(String(faction_id))
		var x := _as_float(node.get("x", 40.0))
		var y := _as_float(node.get("y", 80.0))
		var entry := {
			"id": node_id,
			"path": String(node.get("path", "")),
			"requires": requires,
			"issuer_type": String(node.get("issuer_type", "neutral")),
			"issuer_id": String(node.get("issuer_id", "")),
			"allowed_patrons": allowed,
			"tier": _as_int(node.get("tier", 1), 1),
			"title_cn": String(node.get("title_cn", "")),
			"optional": _as_bool(node.get("optional", false), false),
			"bonus_for_node": _as_int(node.get("bonus_for_node", 0), 0),
			"bonus_gold": _as_int(node.get("bonus_gold", 0), 0),
			"bonus_weaken_elites": _as_int(node.get("bonus_weaken_elites", 0), 0),
			"bonus_text_cn": String(node.get("bonus_text_cn", "")),
			"x": x,
			"y": y,
			"sort_order": _as_int(node.get("sort_order", node_id), node_id),
		}
		campaign_nodes[node_id] = entry
		level_paths[node_id] = entry["path"]
		if String(entry["path"]) == "":
			errors.append("%s: node %d missing path" % [campaign_path, node_id])
		elif not FileAccess.file_exists(String(entry["path"])):
			errors.append("%s: node %d path missing %s" % [campaign_path, node_id, String(entry["path"])])
	var sortable: Array = []
	for node_id in campaign_nodes:
		var node: Dictionary = campaign_nodes[node_id]
		sortable.append({"id": int(node_id), "sort_order": int(node.get("sort_order", node_id))})
	sortable.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["sort_order"]) == int(b["sort_order"]):
			return int(a["id"]) < int(b["id"])
		return int(a["sort_order"]) < int(b["sort_order"])
	)
	campaign_order.clear()
	for entry in sortable:
		campaign_order.append(int(entry["id"]))
	var raw_edges: Variant = campaign.get("edges", [])
	if raw_edges is Array:
		for raw_edge in raw_edges:
			if not (raw_edge is Array) or (raw_edge as Array).size() < 2:
				errors.append("%s: campaign edge must be [from, to]" % campaign_path)
				continue
			var from_id := _as_int((raw_edge as Array)[0], 0)
			var to_id := _as_int((raw_edge as Array)[1], 0)
			campaign_edges.append([from_id, to_id])
	_load_chapter2_campaign()


func _load_chapter2_campaign() -> void:
	var raw_ch2: Variant = campaign.get("chapter2_nodes", [])
	if not (raw_ch2 is Array):
		return
	var sortable: Array = []
	for raw in raw_ch2:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var node: Dictionary = raw
		var node_id := _as_int(node.get("id", 0), 0)
		if node_id <= 0 or chapter2_nodes.has(node_id):
			errors.append("%s: invalid/duplicate chapter2 node %d" % [campaign_path, node_id])
			continue
		var requires: Array = []
		var raw_req: Variant = node.get("requires", [])
		if raw_req is Array:
			for req in raw_req:
				var rid := _as_int(req, 0)
				if rid > 0:
					requires.append(rid)
		var entry := {
			"id": node_id,
			"chapter": 2,
			"path": String(node.get("path", "")),
			"requires": requires,
			"issuer_type": String(node.get("issuer_type", "origin_guild")),
			"issuer_id": String(node.get("issuer_id", "")),
			"allowed_patrons": [],
			"tier": _as_int(node.get("tier", 3), 3),
			"title_cn": String(node.get("title_cn", "")),
			"optional": _as_bool(node.get("optional", false), false),
			"x": _as_float(node.get("x", 40.0)),
			"y": _as_float(node.get("y", 120.0)),
			"sort_order": _as_int(node.get("sort_order", node_id), node_id),
		}
		chapter2_nodes[node_id] = entry
		sortable.append({"id": node_id, "sort_order": int(entry["sort_order"])})
		var lp := String(entry["path"])
		if lp == "" or not FileAccess.file_exists(lp):
			errors.append("%s: chapter2 node %d path missing %s" % [campaign_path, node_id, lp])
		else:
			var ldef := _read_json(lp)
			chapter2_level_defs[lp] = ldef
			var mp := String(ldef.get("map", ""))
			if mp == "":
				errors.append("%s: chapter2 level has no map path" % lp)
			elif not map_defs.has(mp):
				var md := MapData.load_file(mp, terrain_defs)
				map_defs[mp] = md
				for me in md.errors:
					errors.append("%s: %s" % [mp, String(me)])
	sortable.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["sort_order"]) == int(b["sort_order"]):
			return int(a["id"]) < int(b["id"])
		return int(a["sort_order"]) < int(b["sort_order"])
	)
	for item in sortable:
		chapter2_order.append(int(item["id"]))
	var raw_ch2_edges: Variant = campaign.get("chapter2_edges", [])
	if raw_ch2_edges is Array:
		for re in raw_ch2_edges:
			if re is Array and (re as Array).size() >= 2:
				chapter2_edges.append([_as_int((re as Array)[0], 0), _as_int((re as Array)[1], 0)])


func node_def(node_id: int) -> Dictionary:
	if campaign_nodes.has(node_id):
		return campaign_nodes[node_id]
	if chapter2_nodes.has(node_id):
		return chapter2_nodes[node_id]
	return {}


func level_path_for(node_id: int) -> String:
	if level_paths.has(node_id):
		return String(level_paths[node_id])
	if chapter2_nodes.has(node_id):
		return String(chapter2_nodes[node_id].get("path", ""))
	return ""


func _load_campaign_v1() -> void:
	var levels: Array = campaign.get("levels", [])
	levels.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("contract", 0)) < int(b.get("contract", 0))
	)
	var previous := 0
	for index in range(levels.size()):
		var level: Dictionary = levels[index]
		var contract := _as_int(level.get("contract", 0), 0)
		var path := String(level.get("path", ""))
		if contract <= 0 or path == "":
			errors.append("%s: invalid level entry" % campaign_path)
			continue
		var requires: Array = [] if previous <= 0 else [previous]
		campaign_nodes[contract] = {
			"id": contract,
			"path": path,
			"requires": requires,
			"issuer_type": "neutral",
			"issuer_id": "",
			"allowed_patrons": [],
			"tier": 1,
			"title_cn": "",
			"x": 40.0 + float(index) * 190.0,
			"y": 84.0,
			"sort_order": contract,
		}
		campaign_order.append(contract)
		level_paths[contract] = path
		if previous > 0:
			campaign_edges.append([previous, contract])
		previous = contract
		if not FileAccess.file_exists(path):
			errors.append("%s: level path missing %s" % [campaign_path, path])
	factions_unlock_after = levels.size()
	if previous > 0:
		endless_after_nodes = [previous]


func _load_terrain() -> void:
	terrain_defs = TerrainDefsScript.new()
	for terrain_error in terrain_defs.errors:
		errors.append("%s: %s" % [TERRAIN_PATH, String(terrain_error)])


func _load_maps() -> void:
	var level_files: Array = []
	for level_path in level_paths.values():
		level_files.append(String(level_path))
	if endless_path != "":
		level_files.append(endless_path)
	for level_path in level_files:
		if level_defs.has(level_path):
			continue
		var level := _read_json(level_path)
		level_defs[level_path] = level
		if level.is_empty():
			continue
		var map_path := String(level.get("map", ""))
		if map_path == "":
			errors.append("%s: level has no map path" % level_path)
			continue
		if map_defs.has(map_path):
			continue
		var map := MapData.load_file(map_path, terrain_defs)
		map_defs[map_path] = map
		for map_error in map.errors:
			errors.append("%s: %s" % [map_path, String(map_error)])


func map_for_level(level: Dictionary) -> MapData:
	var map_path := String(level.get("map", ""))
	if map_path == "":
		return MapData.new()
	if map_defs.has(map_path):
		return map_defs[map_path]
	var map := MapData.load_file(map_path, terrain_defs)
	map_defs[map_path] = map
	return map


func _validate() -> void:
	var seen_units := {}
	for def_id in unit_order:
		var def: Dictionary = unit_defs[String(def_id)]
		if seen_units.has(def_id):
			errors.append("%s.%s: duplicate unit" % [units_path, def_id])
		seen_units[def_id] = true
		if not VALID_ATTACK_TYPES.has(String(def.get("attack_type", ""))):
			errors.append("%s.%s: bad attack_type" % [units_path, def_id])
		if not VALID_ARMOR_TYPES.has(String(def.get("armor_type", ""))):
			errors.append("%s.%s: bad armor_type" % [units_path, def_id])
		if float(def.get("body_width", 0.0)) <= 0.0 or float(def.get("body_height", 0.0)) <= 0.0:
			errors.append("%s.%s: body size must be positive" % [units_path, def_id])
		if bool(def.get("recruitable", true)) and not guild_defs.has(String(def.get("guild", ""))):
			errors.append("%s.%s: unknown guild" % [units_path, def_id])
		if bool(def.get("recruitable", true)):
			var guild_id := String(def.get("guild", ""))
			if guild_defs.has(guild_id):
				var tier_count := (guild_defs[guild_id]["tiers"] as Array).size()
				var relation_tier := int(def.get("relation_tier", 0))
				if relation_tier < 0 or relation_tier >= tier_count:
					errors.append("%s.%s: relation_tier outside guild tiers" % [units_path, def_id])
		var charter_faction := String(def.get("charter_faction", ""))
		if charter_faction != "":
			if not faction_defs.has(charter_faction):
				errors.append("%s.%s: unknown charter_faction %s" % [units_path, def_id, charter_faction])
			if bool(def.get("recruitable", true)) or not bool(def.get("hidden", false)):
				errors.append("%s.%s: charter unit must be non-recruitable and hidden" % [units_path, def_id])
			if int(def.get("charter_rank", 0)) < 1:
				errors.append("%s.%s: charter_rank must be >= 1" % [units_path, def_id])
	for guild_id in guild_order:
		var tiers: Array = guild_defs[guild_id]["tiers"]
		if tiers.is_empty():
			errors.append("%s.%s: no tiers" % [guilds_path, guild_id])
		var previous_gate := 0
		for i in range(tiers.size()):
			var tier: Dictionary = tiers[i]
			if tier.is_empty():
				errors.append("%s.%s: missing tier %d" % [guilds_path, guild_id, i])
				continue
			if int(tier.get("cost", 0)) < 0 or int(tier.get("cap", 0)) < 0:
				errors.append("%s.%s tier %d: negative cost/cap" % [guilds_path, guild_id, i])
			var gate := int(tier.get("rank_gate", 0))
			if gate < previous_gate or gate < 0:
				errors.append("%s.%s tier %d: rank_gate must be non-decreasing" % [guilds_path, guild_id, i])
			previous_gate = gate
	for unlock in unlock_guilds:
		if not guild_defs.has(String(unlock.get("guild", ""))):
			errors.append("%s: unlock references unknown guild %s" % [campaign_path, String(unlock.get("guild", ""))])
	if origin_order.is_empty():
		errors.append("%s: no origins loaded" % origins_path)
	var seen_origin_guilds := {}
	for origin_id in origin_order:
		var origin: Dictionary = origin_defs[String(origin_id)]
		var guild_id := String(origin.get("starting_guild", ""))
		if not guild_defs.has(guild_id):
			errors.append("%s.%s: unknown starting_guild %s" % [origins_path, origin_id, guild_id])
		elif seen_origin_guilds.has(guild_id):
			errors.append("%s.%s: duplicate starting_guild %s" % [origins_path, origin_id, guild_id])
		else:
			seen_origin_guilds[guild_id] = true
		var veteran_id := String(origin.get("company_veteran", ""))
		if veteran_id == "" or not unit_defs.has(veteran_id):
			errors.append("%s.%s: unknown company_veteran %s" % [origins_path, origin_id, veteran_id])
		elif bool(unit_defs[veteran_id].get("recruitable", true)):
			errors.append("%s.%s: company_veteran must be non-recruitable" % [origins_path, origin_id])
	if faction_order.is_empty():
		errors.append("%s: no factions loaded" % factions_path)
	for faction_id in faction_order:
		var faction: Dictionary = faction_defs[String(faction_id)]
		var ranks: Array = faction.get("ranks", [])
		if ranks.is_empty():
			errors.append("%s.%s: no ranks" % [factions_path, faction_id])
		var previous_trust := -1
		for i in range(ranks.size()):
			var rank: Dictionary = ranks[i]
			var trust := int(rank.get("trust", 0))
			if trust <= previous_trust or trust <= 0:
				errors.append("%s.%s rank %d: trust must increase" % [factions_path, faction_id, i])
			previous_trust = trust
			if int(rank.get("gold", 0)) < 0 or int(rank.get("pop", 0)) < 0:
				errors.append("%s.%s rank %d: negative gold/pop" % [factions_path, faction_id, i])
			if int(rank.get("support_slots", 0)) < 0 or int(rank.get("support_slots", 0)) > 4:
				errors.append("%s.%s rank %d: support_slots must be 0-4" % [factions_path, faction_id, i])
			if String(rank.get("text", "")) == "":
				errors.append("%s.%s rank %d: empty text" % [factions_path, faction_id, i])
		var contracts: Array = faction.get("contracts", [])
		var seen_contracts := {}
		for contract in contracts:
			var contract_id := String(contract.get("id", ""))
			if contract_id == "" or seen_contracts.has(contract_id):
				errors.append("%s.%s: duplicate/empty contract id" % [factions_path, faction_id])
			seen_contracts[contract_id] = true
			if String(contract.get("text", "")) == "":
				errors.append("%s.%s contract %s: empty text" % [factions_path, faction_id, contract_id])
			if int(contract.get("gold", 0)) < 0 or int(contract.get("pop", 0)) < 0:
				errors.append("%s.%s contract %s: negative gold/pop" % [factions_path, faction_id, contract_id])
			if float(contract.get("cost_mult", 1.0)) <= 0.0:
				errors.append("%s.%s contract %s: cost_mult must be positive" % [factions_path, faction_id, contract_id])
	if campaign_nodes.is_empty():
		errors.append("%s: no campaign nodes loaded" % campaign_path)
	var seen_edges := {}
	for edge in campaign_edges:
		var from_id := int(edge[0])
		var to_id := int(edge[1])
		if not campaign_nodes.has(from_id) or not campaign_nodes.has(to_id):
			errors.append("%s: edge references unknown node %d->%d" % [campaign_path, from_id, to_id])
			continue
		var edge_key := "%d:%d" % [from_id, to_id]
		if seen_edges.has(edge_key):
			errors.append("%s: duplicate edge %s" % [campaign_path, edge_key])
		seen_edges[edge_key] = true
	var roots: Array = []
	for node_id in campaign_order:
		var node: Dictionary = campaign_nodes[node_id]
		var requires: Array = node.get("requires", [])
		if requires.is_empty():
			roots.append(int(node_id))
		for required_id in requires:
			if not campaign_nodes.has(int(required_id)):
				errors.append("%s: node %d requires unknown node %d" % [campaign_path, int(node_id), int(required_id)])
			if int(required_id) == int(node_id):
				errors.append("%s: node %d requires itself" % [campaign_path, int(node_id)])
		var issuer_type := String(node.get("issuer_type", "neutral"))
		if not ["origin_guild", "other_guild", "guild", "faction", "neutral"].has(issuer_type):
			errors.append("%s.node %d: bad issuer_type %s" % [campaign_path, int(node_id), issuer_type])
		if issuer_type == "guild" and not guild_defs.has(String(node.get("issuer_id", ""))):
			errors.append("%s.node %d: unknown issuer guild %s" % [campaign_path, int(node_id), String(node.get("issuer_id", ""))])
		var allowed: Array = node.get("allowed_patrons", [])
		for faction_id in allowed:
			if not faction_defs.has(String(faction_id)):
				errors.append("%s.node %d: unknown allowed patron %s" % [campaign_path, int(node_id), String(faction_id)])
		if issuer_type == "faction" and allowed.is_empty() and not faction_defs.has(String(node.get("issuer_id", ""))):
			errors.append("%s.node %d: unknown issuer faction %s" % [campaign_path, int(node_id), String(node.get("issuer_id", ""))])
		if int(node.get("tier", 0)) < 1:
			errors.append("%s.node %d: tier must be >= 1" % [campaign_path, int(node_id)])
		if float(node.get("x", -1.0)) < 0.0 or float(node.get("y", -1.0)) < 0.0:
			errors.append("%s.node %d: negative layout position" % [campaign_path, int(node_id)])
	if roots.is_empty() and not campaign_nodes.is_empty():
		errors.append("%s: campaign has no root node" % campaign_path)
	var reachable := _campaign_reachable(roots)
	for node_id in campaign_nodes:
		if not reachable.has(int(node_id)):
			errors.append("%s: node %d is unreachable" % [campaign_path, int(node_id)])
	if _campaign_has_cycle():
		errors.append("%s: campaign has a cycle" % campaign_path)
	for node_id in endless_after_nodes:
		if not campaign_nodes.has(int(node_id)):
			errors.append("%s: endless.after_nodes references unknown node %d" % [campaign_path, int(node_id)])
	if factions_unlock_after < 0 or factions_unlock_after > campaign_nodes.size():
		errors.append("%s: factions_unlock_after out of range" % campaign_path)
	for unlock in unlock_guilds:
		if not campaign_nodes.has(int(unlock.get("after_node", 0))):
			errors.append("%s: unlock references unknown node %d" % [campaign_path, int(unlock.get("after_node", 0))])
	for schema_key in BALANCE_SCHEMA:
		var spec: Dictionary = BALANCE_SCHEMA[schema_key]
		if bool(spec.get("required", false)) and not balance.has(schema_key):
			errors.append("%s: missing key %s" % [balance_path, schema_key])
		if balance.has(schema_key):
			var field_type := String(spec.get("type", "number"))
			var val: Variant = balance[schema_key]
			if field_type == "number":
				if not (val is int or val is float):
					errors.append("%s: %s must be numeric" % [balance_path, schema_key])
			elif field_type == "array":
				if not (val is Array):
					errors.append("%s: %s must be an array" % [balance_path, schema_key])
				elif (val as Array).is_empty():
					errors.append("%s: %s must not be empty" % [balance_path, schema_key])
				else:
					for item in val:
						if not (item is int or item is float) or int(item) <= 0:
							errors.append("%s: %s must contain positive numbers" % [balance_path, schema_key])
							break
			elif field_type == "object_array":
				if not (val is Array):
					errors.append("%s: %s must be an array of objects" % [balance_path, schema_key])
				elif (val as Array).is_empty():
					errors.append("%s: %s must not be empty" % [balance_path, schema_key])
				else:
					for item in val:
						if typeof(item) != TYPE_DICTIONARY:
							errors.append("%s: %s must contain objects" % [balance_path, schema_key])
							break
			elif field_type == "dict":
				if typeof(val) != TYPE_DICTIONARY:
					errors.append("%s: %s must be an object" % [balance_path, schema_key])
				elif (val as Dictionary).is_empty():
					errors.append("%s: %s must not be empty" % [balance_path, schema_key])
	for key in balance:
		if not BALANCE_SCHEMA.has(String(key)):
			errors.append("%s: unknown key %s" % [balance_path, String(key)])
	for attack_type in VALID_ATTACK_TYPES:
		if not counters.has(attack_type):
			errors.append("%s: missing attack_type %s" % [counters_path, attack_type])
	for attack_type in counters:
		if not VALID_ATTACK_TYPES.has(String(attack_type)):
			errors.append("%s: bad attack_type %s" % [counters_path, attack_type])
		for armor in ["light", "heavy"]:
			if float(counters[attack_type].get(armor, 0.0)) <= 0.0:
				errors.append("%s: non-positive multiplier %s/%s" % [counters_path, attack_type, armor])
	if map_defs.is_empty():
		errors.append("没有加载任何地图")
	for level_path in level_defs:
		var level: Dictionary = level_defs[level_path]
		var map_path := String(level.get("map", ""))
		var map: MapData = map_defs.get(map_path, null)
		if map == null:
			continue
		var enemy_routes := map.spawns_for_team(1)
		for wave in level.get("waves", []):
			var default_route: Variant = wave.get("route", wave.get("lane", 0))
			for spawn in wave.get("spawns", []):
				var route_value: Variant = spawn.get("route", spawn.get("lane", default_route))
				if not _route_value_exists(enemy_routes, route_value):
					errors.append("%s: wave route %s is invalid" % [level_path, str(route_value)])
				var unit_id := String(spawn.get("unit", ""))
				if unit_id != "" and not unit_defs.has(unit_id):
					errors.append("%s: unknown wave unit %s" % [level_path, unit_id])


func _campaign_reachable(roots: Array) -> Dictionary:
	var adjacency := {}
	for edge in campaign_edges:
		var from_id := int(edge[0])
		if not adjacency.has(from_id):
			adjacency[from_id] = []
		(adjacency[from_id] as Array).append(int(edge[1]))
	var seen := {}
	var stack: Array = roots.duplicate()
	while not stack.is_empty():
		var node_id := int(stack.pop_back())
		if seen.has(node_id):
			continue
		seen[node_id] = true
		for next_id in adjacency.get(node_id, []):
			if not seen.has(int(next_id)):
				stack.append(int(next_id))
	return seen


func _campaign_has_cycle() -> bool:
	var state := {}
	for node_id in campaign_order:
		state[int(node_id)] = 0
	for node_id in campaign_order:
		if int(state[int(node_id)]) == 0 and _campaign_cycle_visit(int(node_id), state):
			return true
	return false


func _campaign_cycle_visit(node_id: int, state: Dictionary) -> bool:
	state[node_id] = 1
	for edge in campaign_edges:
		if int(edge[0]) != node_id:
			continue
		var next_id := int(edge[1])
		if not state.has(next_id):
			continue
		var next_state := int(state[next_id])
		if next_state == 1:
			return true
		if next_state == 0 and _campaign_cycle_visit(next_id, state):
			return true
	state[node_id] = 2
	return false


func _route_value_exists(routes: Array, value: Variant) -> bool:
	if value is String:
		for route in routes:
			if String(route.get("id", "")) == String(value):
				return true
		return false
	if value is int or value is float:
		return int(value) >= 0 and int(value) < routes.size()
	return false


func get_balance(key: String, default_value: Variant = 0) -> Variant:
	return balance.get(key, default_value)


func get_level_path(contract: int) -> String:
	return String(level_paths.get(contract, ""))


func get_max_contract() -> int:
	var maximum := 0
	for contract in level_paths:
		maximum = maxi(maximum, int(contract))
	return maximum


func get_map_count() -> int:
	return map_defs.size()


func get_map_for_path(path: String) -> MapData:
	if map_defs.has(path):
		return map_defs[path]
	var map := MapData.load_file(path)
	map_defs[path] = map
	return map
