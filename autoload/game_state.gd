extends Node

signal progress_changed

const FALLBACK_FAVOR_MAX := 20
const FACTION_TRUST_CAP := 12

var game_data: GameData
var unlocked_contracts: Array = [1]
var stars: Dictionary = {}
var unlocked_guilds: Array = ["iron"]
var guild_favor: Dictionary = {"iron": 0, "verdant": 0, "arcane": 0}
var best_endless: Dictionary = {"score": 0, "waves": 0}
var endless_unlocked: bool = false
var origin_id: String = "iron_veteran"
var origin_chosen: bool = false
var factions_unlocked: bool = false
var faction_trust: Dictionary = {"crown": 0, "freeports": 0}
var faction_awards: Dictionary = {}
var selected_patron: String = ""
var selected_contract_term: String = ""
var selected_support_units: Array = []
var last_faction_text: String = ""
var last_favor_text: String = ""
var hero_level: int = 1
var hero_xp: int = 0
var selected_contract: int = 1
var endless_mode: bool = false
var tutorial_seen: bool = false
var load_status: String = "missing"
var map_editor_auto_opened: bool = false
var pending_prep_contract: int = 0
var save_service_override: Node = null
var settings_service_override: Node = null


func _ready() -> void:
	_ensure_data()
	_load()


func _ensure_data() -> void:
	if game_data == null:
		game_data = GameData.new()
		game_data.load_all()


func _defaults() -> Dictionary:
	_ensure_data()
	var favor := {}
	var starting_guilds: Array = []
	if game_data != null:
		for guild_id in game_data.guild_order:
			favor[guild_id] = 0
			if int(game_data.guild_defs[guild_id].get("unlock_after", 0)) == 0:
				starting_guilds.append(guild_id)
	if starting_guilds.is_empty():
		starting_guilds = ["iron"]
	var default_origin := "iron_veteran"
	if game_data != null and not game_data.origin_defs.has(default_origin) and not game_data.origin_order.is_empty():
		default_origin = String(game_data.origin_order[0])
	var faction_trust := {}
	if game_data != null:
		for faction_id in game_data.faction_order:
			faction_trust[faction_id] = 0
	return {
		"version": 7,
		"unlocked_contracts": [1],
		"stars": {},
		"unlocked_guilds": starting_guilds,
		"guild_favor": favor if not favor.is_empty() else {"iron": 0},
		"best_endless": {"score": 0, "waves": 0},
		"endless_unlocked": false,
		"origin_id": default_origin,
		"origin_chosen": false,
		"factions_unlocked": false,
		"faction_trust": faction_trust if not faction_trust.is_empty() else {"crown": 0, "freeports": 0},
		"faction_awards": {},
		"selected_patron": "",
		"selected_contract_term": "",
		"hero_level": 1,
		"hero_xp": 0,
		"tutorial_seen": false,
	}


func _save_service() -> Node:
	if save_service_override != null:
		return save_service_override
	return get_node_or_null("/root/SaveService")


func _settings_service() -> Node:
	if settings_service_override != null:
		return settings_service_override
	if not is_inside_tree():
		return null
	return get_node_or_null("/root/SettingsService")


func _load() -> void:
	_ensure_data()
	var save_service := _save_service()
	var loaded: Dictionary = save_service.load_game() if save_service != null else {}
	load_status = String(save_service.last_status) if save_service != null else "missing"
	if loaded.is_empty():
		loaded = _defaults()
	else:
		loaded = _migrate_loaded(loaded)
	var settings_service := _settings_service()
	if settings_service != null:
		var legacy_settings: Variant = loaded.get("settings", {})
		if legacy_settings is Dictionary:
			settings_service.migrate_from_legacy(legacy_settings, _default_station_order())
		settings_service.bind_unit_order(_default_station_order())
	_apply_loaded(loaded)


const CURRENT_SAVE_VERSION := 7


func _migrate_loaded(loaded: Dictionary) -> Dictionary:
	var result := loaded.duplicate(true)
	var ver := int(result.get("version", 1))
	while ver < CURRENT_SAVE_VERSION:
		if ver < 4:
			result = _migrate_to_v4(result)
		elif ver == 4:
			result = _migrate_to_v5(result)
		elif ver == 5:
			result = _migrate_to_v6(result)
		elif ver == 6:
			result = _migrate_to_v7(result)
		ver = int(result.get("version", CURRENT_SAVE_VERSION))
	return result


func _migrate_to_v4(loaded: Dictionary) -> Dictionary:
	var merged := _defaults()
	for key in merged:
		if loaded.has(key):
			merged[key] = loaded[key]
	merged["version"] = 4
	return merged


func _migrate_to_v5(loaded: Dictionary) -> Dictionary:
	var merged := _defaults()
	for key in merged:
		if not loaded.has(key):
			loaded[key] = merged[key]
	if not loaded.has("origin_id") or String(loaded.get("origin_id", "")) == "":
		loaded["origin_id"] = String(merged["origin_id"])
	# Existing saves keep the current Iron Oath opening; don't prompt.
	loaded["origin_chosen"] = true
	loaded["version"] = 5
	return loaded


func _migrate_to_v6(loaded: Dictionary) -> Dictionary:
	var merged := _defaults()
	for key in merged:
		if not loaded.has(key):
			loaded[key] = merged[key]
	# Legacy saves had no faction layer; clearing C3 (endless) unlocks it.
	loaded["factions_unlocked"] = bool(loaded.get("endless_unlocked", false))
	loaded["version"] = 6
	return loaded


func _migrate_to_v7(loaded: Dictionary) -> Dictionary:
	var merged := _defaults()
	for key in merged:
		if not loaded.has(key):
			loaded[key] = merged[key]
	var favor: Dictionary = loaded.get("guild_favor", {})
	for guild_id in favor:
		favor[guild_id] = mini(_favor_max_points(), int(favor[guild_id]) * 2)
	loaded["guild_favor"] = favor
	loaded["hero_level"] = maxi(1, int(loaded.get("hero_level", 1)))
	loaded["hero_xp"] = maxi(0, int(loaded.get("hero_xp", 0)))
	loaded["version"] = 7
	return loaded


func _apply_loaded(loaded: Dictionary) -> void:
	unlocked_contracts = []
	for contract_value in loaded.get("unlocked_contracts", [1]):
		unlocked_contracts.append(int(contract_value))
	if unlocked_contracts.is_empty():
		unlocked_contracts = [1]
	stars = loaded.get("stars", {})
	unlocked_guilds = loaded.get("unlocked_guilds", ["iron"])
	guild_favor = loaded.get("guild_favor", {"iron": 0, "verdant": 0, "arcane": 0})
	best_endless = loaded.get("best_endless", {"score": 0, "waves": 0})
	endless_unlocked = bool(loaded.get("endless_unlocked", false))
	tutorial_seen = bool(loaded.get("tutorial_seen", false))
	origin_id = String(loaded.get("origin_id", "iron_veteran"))
	if game_data != null and not game_data.origin_defs.has(origin_id):
		origin_id = String(game_data.origin_order[0]) if not game_data.origin_order.is_empty() else "iron_veteran"
	origin_chosen = bool(loaded.get("origin_chosen", true))
	factions_unlocked = bool(loaded.get("factions_unlocked", endless_unlocked))
	faction_trust = loaded.get("faction_trust", {})
	faction_awards = loaded.get("faction_awards", {})
	selected_patron = String(loaded.get("selected_patron", ""))
	if selected_patron != "" and (game_data == null or not game_data.faction_defs.has(selected_patron)):
		selected_patron = ""
	selected_contract_term = String(loaded.get("selected_contract_term", ""))
	selected_support_units.clear()
	last_faction_text = ""
	last_favor_text = ""
	hero_level = maxi(1, int(loaded.get("hero_level", 1)))
	hero_xp = maxi(0, int(loaded.get("hero_xp", 0)))
	var faction_ids: Array = game_data.faction_order if game_data != null else ["crown", "freeports"]
	for faction_id in faction_ids:
		if not faction_trust.has(faction_id):
			faction_trust[faction_id] = 0
	var order: Array = game_data.guild_order if game_data != null else ["iron"]
	for guild_id in order:
		if not guild_favor.has(guild_id):
			guild_favor[guild_id] = 0
		guild_favor[guild_id] = mini(_favor_max_points(), int(guild_favor[guild_id]))
	selected_contract = 1 if not is_contract_unlocked(selected_contract) else selected_contract
	endless_mode = false
	progress_changed.emit()


func save(make_backup: bool = true) -> bool:
	var data := {
		"version": 7,
		"unlocked_contracts": unlocked_contracts,
		"stars": stars,
		"unlocked_guilds": unlocked_guilds,
		"guild_favor": guild_favor,
		"best_endless": best_endless,
		"endless_unlocked": endless_unlocked,
		"origin_id": origin_id,
		"origin_chosen": origin_chosen,
		"factions_unlocked": factions_unlocked,
		"faction_trust": faction_trust,
		"faction_awards": faction_awards,
		"selected_patron": selected_patron,
		"selected_contract_term": selected_contract_term,
		"hero_level": hero_level,
		"hero_xp": hero_xp,
		"tutorial_seen": tutorial_seen,
	}
	var save_service := _save_service()
	if save_service != null:
		var ok: bool = save_service.save_game(data, make_backup)
		load_status = String(save_service.last_status)
		return ok
	return false


func backup_progress(label: String = "manual") -> String:
	var save_service := _save_service()
	if save_service == null or not save_service.has_method("backup_current"):
		return ""
	return String(save_service.backup_current(label))


func list_backups() -> Array:
	var save_service := _save_service()
	if save_service == null or not save_service.has_method("list_backups"):
		return []
	return save_service.list_backups()


func restore_backup(path: String) -> bool:
	var save_service := _save_service()
	if save_service == null or not save_service.has_method("restore_backup"):
		return false
	var data: Dictionary = save_service.restore_backup(path)
	if data.is_empty():
		return false
	data = _migrate_loaded(data)
	load_status = "restored"
	_apply_loaded(data)
	# Rewrite the restored backup in the current schema so the next load is stable.
	save(false)
	return true


func new_game(p_origin_id: String = "iron_veteran") -> bool:
	var save_service := _save_service()
	if save_service == null:
		return false
	_ensure_data()
	if game_data != null and not game_data.origin_defs.has(p_origin_id):
		p_origin_id = origin_id if game_data.origin_defs.has(origin_id) else "iron_veteran"
	var data := _defaults()
	data["origin_id"] = p_origin_id
	data["origin_chosen"] = true
	data["tutorial_seen"] = false
	var written: Dictionary = save_service.new_game_data(data)
	if written.is_empty():
		return false
	load_status = "new"
	_apply_loaded(written)
	selected_contract = 1
	endless_mode = false
	pending_prep_contract = 0
	return true


func is_contract_unlocked(contract_id: int) -> bool:
	var node := campaign_node(contract_id)
	if node.is_empty():
		return unlocked_contracts.has(contract_id)
	var requires: Array = node.get("requires", [])
	for required_id in requires:
		if star_for(int(required_id)) <= 0:
			return false
	return true


func campaign_node(contract_id: int) -> Dictionary:
	_ensure_data()
	if game_data == null:
		return {}
	var found: Dictionary = game_data.node_def(contract_id)
	return found.duplicate(true)


func chapter2_ids() -> Array:
	_ensure_data()
	if game_data == null:
		return []
	return game_data.chapter2_order.duplicate()


func get_chapter2_contracts() -> Array:
	return chapter2_ids()


func is_chapter2_unlocked() -> bool:
	return star_for(5) > 0


func campaign_ids() -> Array:
	_ensure_data()
	if game_data == null:
		return unlocked_contracts.duplicate()
	return game_data.campaign_order.duplicate()


func campaign_tier(contract_id: int) -> int:
	var node := campaign_node(contract_id)
	return int(node.get("tier", 1))


func origin_guild_id() -> String:
	_ensure_data()
	if game_data != null and game_data.origin_defs.has(origin_id):
		var origin: Dictionary = game_data.origin_defs[origin_id]
		return String(origin.get("starting_guild", ""))
	return ""


func other_guild_id() -> String:
	_ensure_data()
	if game_data == null:
		return ""
	var origin_guild := origin_guild_id()
	for guild_id in game_data.guild_order:
		if String(guild_id) != origin_guild:
			return String(guild_id)
	return origin_guild


func campaign_issuer(contract_id: int) -> Dictionary:
	var node := campaign_node(contract_id)
	if node.is_empty():
		return {"type": "neutral", "id": ""}
	var issuer_type := String(node.get("issuer_type", "neutral"))
	var issuer_id := String(node.get("issuer_id", ""))
	match issuer_type:
		"origin_guild":
			issuer_id = origin_guild_id()
		"other_guild":
			issuer_id = other_guild_id()
		"faction":
			if issuer_id == "" and selected_patron != "":
				issuer_id = selected_patron
	return {"type": issuer_type, "id": issuer_id}


func current_issuer() -> Dictionary:
	if endless_mode:
		return {"type": "neutral", "id": ""}
	return campaign_issuer(selected_contract)


func completed_node_count() -> int:
	var count := 0
	for contract_id in campaign_ids():
		if star_for(int(contract_id)) > 0:
			count += 1
	return count


func is_guild_unlocked(guild_id: String) -> bool:
	return unlocked_guilds.has(guild_id)


func star_for(contract_id: int) -> int:
	return int(stars.get(str(contract_id), 0))


func node_strategic_bonus(contract_id: int) -> Dictionary:
	_ensure_data()
	var total_gold := 0
	var total_weaken := 0
	var texts: Array = []
	if game_data != null and contract_id > 0:
		for node_id in game_data.campaign_order:
			var nid := int(node_id)
			var node: Dictionary = game_data.campaign_nodes.get(nid, {})
			if int(node.get("bonus_for_node", 0)) == contract_id and star_for(nid) > 0:
				var bg := int(node.get("bonus_gold", 0))
				total_gold += bg
				total_weaken += int(node.get("bonus_weaken_elites", 0))
				var bt := String(node.get("bonus_text_cn", ""))
				if bt != "":
					texts.append(bt)
	return {
		"gold": total_gold,
		"weaken_elites": total_weaken,
		"texts": texts,
		"text": "；".join(PackedStringArray(texts)),
	}


func hero_bonus_summary() -> String:
	var lv := clampi(hero_level, 1, 5)
	var bonus_lvs := maxi(0, lv - 1)
	var per_lv_gold := float(game_data.get_balance("hero_gold_per_level", 5.0)) if game_data != null else 5.0
	var gold_b := 0 if bonus_lvs == 0 else (25 if bonus_lvs >= 4 else int(round(float(bonus_lvs) * (per_lv_gold + 1.0))))
	var red_pct := int(round(float(bonus_lvs) * (float(game_data.get_balance("hero_order_cost_reduction_per_level", 0.04)) if game_data != null else 0.04) * 100.0))
	if bonus_lvs == 0:
		return "团长 Lv.%d（升级后享起始金与战术令折扣）" % lv
	return "团长 Lv.%d：起始金 +%d · 令费 -%d%%" % [lv, gold_b, red_pct]


func profile() -> Dictionary:
	var strat := node_strategic_bonus(selected_contract) if not endless_mode else {"gold": 0, "weaken_elites": 0, "text": ""}
	return {
		"unlocked_guilds": unlocked_guilds.duplicate(),
		"guild_favor": guild_favor.duplicate(),
		"station_order": station_order(),
		"origin_id": origin_id,
		"patron_id": selected_patron,
		"patron_name": faction_name(selected_patron) if selected_patron != "" else "",
		"patron_rank": faction_rank(selected_patron) if selected_patron != "" else 0,
		"patron_bonus": patron_bonus(),
		"contract_term": selected_contract_term,
		"contract_text": String(contract_bonus().get("text", "")),
		"contract_bonus": contract_bonus(),
		"strategic_gold": int(strat.get("gold", 0)),
		"strategic_weaken_elites": int(strat.get("weaken_elites", 0)),
		"strategic_text": String(strat.get("text", "")),
		"preselected_support": selected_support_units.duplicate(),
		"hero_level": hero_level,
		"hero_xp": hero_xp,
		"formation_mode": formation_mode(),
	}


func origin_name() -> String:
	_ensure_data()
	if game_data != null and game_data.origin_defs.has(origin_id):
		return String(game_data.origin_defs[origin_id].get("name_cn", origin_id))
	return origin_id


func set_origin(p_origin_id: String) -> bool:
	_ensure_data()
	if game_data == null or not game_data.origin_defs.has(p_origin_id):
		return false
	origin_id = p_origin_id
	origin_chosen = true
	save()
	progress_changed.emit()
	return true


func set_patron(p_faction_id: String) -> bool:
	_ensure_data()
	if p_faction_id != "" and (game_data == null or not game_data.faction_defs.has(p_faction_id)):
		return false
	selected_patron = p_faction_id
	selected_contract_term = ""
	selected_support_units.clear()
	last_faction_text = ""
	progress_changed.emit()
	return true


func set_support_selection(ids: Array) -> void:
	selected_support_units.clear()
	for value in ids:
		var def_id := String(value)
		if not selected_support_units.has(def_id):
			selected_support_units.append(def_id)
	progress_changed.emit()


func faction_contracts(p_faction_id: String) -> Array:
	_ensure_data()
	if game_data == null or not game_data.faction_defs.has(p_faction_id):
		return []
	return (game_data.faction_defs[p_faction_id].get("contracts", []) as Array).duplicate(true)


func set_contract_term(p_term_id: String) -> bool:
	_ensure_data()
	if selected_patron != "freeports":
		return false
	var contracts := faction_contracts(selected_patron)
	for contract in contracts:
		if String(contract.get("id", "")) == p_term_id:
			selected_contract_term = p_term_id
			progress_changed.emit()
			return true
	return false


func contract_bonus() -> Dictionary:
	if selected_patron != "freeports" or selected_contract_term == "":
		return {}
	for contract in faction_contracts(selected_patron):
		if String(contract.get("id", "")) == selected_contract_term:
			return (contract as Dictionary).duplicate(true)
	return {}


func faction_trust_points(p_faction_id: String) -> int:
	return int(faction_trust.get(p_faction_id, 0))


func faction_rank(p_faction_id: String) -> int:
	_ensure_data()
	if game_data == null or not game_data.faction_defs.has(p_faction_id):
		return 0
	var ranks: Array = game_data.faction_defs[p_faction_id].get("ranks", [])
	var trust := faction_trust_points(p_faction_id)
	var rank := 0
	for i in range(ranks.size()):
		if trust >= int(ranks[i].get("trust", 0)):
			rank = i + 1
	return rank


func faction_name(p_faction_id: String) -> String:
	_ensure_data()
	if game_data != null and game_data.faction_defs.has(p_faction_id):
		return String(game_data.faction_defs[p_faction_id].get("name_cn", p_faction_id))
	return p_faction_id


func guild_name(guild_id: String) -> String:
	_ensure_data()
	if game_data != null and game_data.guild_defs.has(guild_id):
		return String(game_data.guild_defs[guild_id].get("name_cn", guild_id))
	return guild_id


func guild_short_name(guild_id: String) -> String:
	_ensure_data()
	if game_data != null and game_data.guild_defs.has(guild_id):
		return String(game_data.guild_defs[guild_id].get("short_cn", guild_id))
	return guild_id


func faction_next_text(p_faction_id: String) -> String:
	_ensure_data()
	if game_data == null or not game_data.faction_defs.has(p_faction_id):
		return ""
	var ranks: Array = game_data.faction_defs[p_faction_id].get("ranks", [])
	var rank := faction_rank(p_faction_id)
	if rank >= ranks.size():
		return "信任已满"
	var next: Dictionary = ranks[rank]
	return "下一级：%s（信任 %d/%d）" % [String(next.get("text", "")), faction_trust_points(p_faction_id), int(next.get("trust", 0))]


func faction_bonus(p_faction_id: String) -> Dictionary:
	_ensure_data()
	if game_data == null or not game_data.faction_defs.has(p_faction_id):
		return {}
	var rank := faction_rank(p_faction_id)
	if rank <= 0:
		return {}
	var ranks: Array = game_data.faction_defs[p_faction_id].get("ranks", [])
	return (ranks[rank - 1] as Dictionary).duplicate()


func patron_bonus() -> Dictionary:
	if selected_patron == "":
		return {}
	return faction_bonus(selected_patron)


func default_station_order() -> Array:
	return _default_station_order()


func _default_station_order() -> Array:
	_ensure_data()
	if game_data == null:
		return []
	var order: Array = []
	for def_id in game_data.unit_order:
		var def: Dictionary = game_data.unit_defs.get(String(def_id), {})
		if not bool(def.get("recruitable", true)) or bool(def.get("hidden", false)):
			continue
		order.append(String(def_id))
	order.sort_custom(func(a, b) -> bool:
		var da: Dictionary = game_data.unit_defs.get(String(a), {})
		var db: Dictionary = game_data.unit_defs.get(String(b), {})
		var ra := int(da.get("station_rank", 99))
		var rb := int(db.get("station_rank", 99))
		if ra == rb:
			return String(a) < String(b)
		return ra < rb
	)
	return order


func station_order() -> Array:
	_ensure_data()
	var settings_service := _settings_service()
	if settings_service != null:
		return settings_service.station_order(_default_station_order())
	return _default_station_order()


func set_station_order(order: Array) -> void:
	var settings_service := _settings_service()
	if settings_service != null:
		settings_service.set_station_order(order, _default_station_order())


func formation_mode() -> String:
	var settings_service := _settings_service()
	if settings_service != null:
		return String(settings_service.formation_mode())
	return "auto"


func set_formation_mode(mode: String) -> void:
	var settings_service := _settings_service()
	if settings_service != null:
		settings_service.set_formation_mode(mode)


func request_expedition(contract_id: int) -> void:
	pending_prep_contract = contract_id


func consume_requested_expedition() -> int:
	var value := pending_prep_contract
	pending_prep_contract = 0
	return value


func _compile_level_intel(level: Dictionary) -> Dictionary:
	var unit_names: Array = []
	var bounty_count := 0
	var elite_count := 0
	for wave in level.get("waves", []):
		if typeof(wave) != TYPE_DICTIONARY:
			continue
		for sp in (wave as Dictionary).get("spawns", []):
			if typeof(sp) != TYPE_DICTIONARY:
				continue
			var spd: Dictionary = sp
			var uid := String(spd.get("unit", ""))
			var cnt := maxi(1, int(spd.get("count", 1)))
			if bool(spd.get("target", false)):
				bounty_count += cnt
			if bool(spd.get("elite", false)):
				elite_count += cnt
			if uid != "" and game_data != null and game_data.unit_defs.has(uid):
				var uname := String(game_data.unit_defs[uid].get("display_name_cn", uid))
				if not unit_names.has(uname):
					unit_names.append(uname)
	var guild_names: Array = []
	for gid in level.get("available_guilds", []):
		guild_names.append(guild_short_name(String(gid)))
	return {
		"enemy_units": unit_names,
		"bounty_count": bounty_count,
		"elite_count": elite_count,
		"available_guilds": guild_names,
	}


func expedition_info(contract_id: int) -> Dictionary:
	_ensure_data()
	if game_data == null:
		return {}
	var node := campaign_node(contract_id)
	var path := game_data.level_path_for(contract_id)
	var level: Dictionary = game_data.level_defs.get(path, game_data.chapter2_level_defs.get(path, {}))
	var map_path := String(level.get("map", ""))
	var map: MapData = game_data.map_for_level(level) if not level.is_empty() else null
	var choice := String(node.get("issuer_type", "")) == "faction" and not (node.get("allowed_patrons", []) as Array).is_empty()
	var strat := node_strategic_bonus(contract_id)
	var intel := _compile_level_intel(level)
	var brief_cn := String(level.get("brief_cn", level.get("brief", "")))
	var node_stars := star_for(contract_id)
	return {
		"contract_id": contract_id,
		"title": String(node.get("title_cn", level.get("name_cn", "委托"))),
		"issuer_type": String(node.get("issuer_type", "neutral")),
		"issuer_id": String(node.get("issuer_id", "")),
		"allowed_patrons": (node.get("allowed_patrons", []) as Array).duplicate(),
		"choice": choice,
		"optional": bool(node.get("optional", false)),
		"tier": int(node.get("tier", 1)),
		"cleared": node_stars > 0,
		"stars": node_stars,
		"star_thresholds": (level.get("star_thresholds", [12, 18]) as Array).duplicate(),
		"strategic_gold": int(strat.get("gold", 0)),
		"strategic_text": String(strat.get("text", "")),
		"bonus_text_cn": String(node.get("bonus_text_cn", "")),
		"level": level.duplicate(true),
		"map_name": String(map.name_cn) if map != null else "",
		"map_path": map_path,
		"atmosphere": String(level.get("atmosphere", map.atmosphere if map != null else "")),
		"waves": (level.get("waves", []) as Array).size(),
		"starting_gold": int(level.get("starting_gold", 0)),
		"stipend": float(level.get("stipend", 0.0)),
		"base_hp": int(level.get("base_hp", 20)),
		"brief": brief_cn,
		"story_preview_cn": String(level.get("story_preview_cn", brief_cn)),
		"story_full_cn": String(level.get("story_full_cn", brief_cn)),
		"intel_cn": String(level.get("intel_cn", "")),
		"enemy_units": intel["enemy_units"],
		"bounty_count": int(intel["bounty_count"]),
		"elite_count": int(intel["elite_count"]),
		"available_guilds": intel["available_guilds"],
	}


func endless_info() -> Dictionary:
	_ensure_data()
	var path := get_endless_path()
	var level: Dictionary = game_data.level_defs.get(path, {}) if game_data != null else {}
	var map: MapData = game_data.map_for_level(level) if game_data != null and not level.is_empty() else null
	var intel := _compile_level_intel(level)
	var brief_cn := String(level.get("brief_cn", "无尽模式：坚持更多波次，刷新最高分。"))
	return {
		"contract_id": 0,
		"title": "无尽悬赏",
		"issuer_type": "neutral",
		"issuer_id": "",
		"allowed_patrons": [],
		"choice": false,
		"optional": false,
		"tier": 3,
		"cleared": int(best_endless.get("waves", 0)) > 0,
		"stars": 0,
		"star_thresholds": [],
		"strategic_gold": 0,
		"strategic_text": "",
		"bonus_text_cn": "",
		"level": level.duplicate(true),
		"map_name": String(map.name_cn) if map != null else "",
		"map_path": String(level.get("map", "")),
		"atmosphere": String(level.get("atmosphere", map.atmosphere if map != null else "")),
		"waves": 0,
		"starting_gold": int(level.get("starting_gold", 0)),
		"stipend": float(level.get("stipend", 0.0)),
		"base_hp": int(level.get("base_hp", 20)),
		"brief": brief_cn,
		"story_preview_cn": String(level.get("story_preview_cn", brief_cn)),
		"story_full_cn": String(level.get("story_full_cn", brief_cn)),
		"intel_cn": String(level.get("intel_cn", "双坛夜雾地形，无尽波次持续升温。")),
		"enemy_units": ["剑士", "矛兵", "弓手", "盗贼", "骑士", "法师"],
		"bounty_count": 0,
		"elite_count": 0,
		"available_guilds": intel["available_guilds"],
	}


func get_level_path(contract_id: int) -> String:
	_ensure_data()
	return game_data.level_path_for(contract_id) if game_data != null else ""


func get_contracts() -> Array:
	return campaign_ids()


func get_max_contract() -> int:
	_ensure_data()
	if game_data == null:
		return 3
	var maximum := 0
	for contract_id in game_data.campaign_order:
		maximum = maxi(maximum, int(contract_id))
	for ch2_id in game_data.chapter2_order:
		maximum = maxi(maximum, int(ch2_id))
	return maximum


func get_endless_path() -> String:
	return game_data.endless_path if game_data != null else ""


func select_contract(contract_id: int) -> bool:
	if contract_id > get_max_contract():
		return false
	if not is_contract_unlocked(contract_id):
		return false
	selected_contract = contract_id
	endless_mode = false
	return true


func select_endless() -> bool:
	if not endless_unlocked:
		return false
	endless_mode = true
	return true


func record_result(contract_id: int, earned_stars: int, usage: Dictionary, patron_id: String = "", result: Dictionary = {}, issuer_type: String = "", issuer_id: String = "") -> void:
	_ensure_data()
	if earned_stars <= 0:
		return
	var key := str(contract_id)
	var old_stars := int(stars.get(key, 0))
	stars[key] = maxi(old_stars, earned_stars)

	if game_data != null:
		for unlock in game_data.unlock_guilds:
			var after_node := int(unlock.get("after_node", unlock.get("after_contract", 0)))
			if after_node > 0 and star_for(after_node) > 0:
				var guild_id := String(unlock.get("guild", ""))
				if guild_id != "" and not unlocked_guilds.has(guild_id):
					unlocked_guilds.append(guild_id)

	if not factions_unlocked and int(game_data.factions_unlock_after if game_data != null else 0) > 0:
		if completed_node_count() >= int(game_data.factions_unlock_after):
			factions_unlocked = true
	for node_id in campaign_ids():
		if is_contract_unlocked(int(node_id)) and not unlocked_contracts.has(int(node_id)):
			unlocked_contracts.append(int(node_id))
	unlocked_contracts.sort()
	if not endless_unlocked and game_data != null and not game_data.endless_after_nodes.is_empty():
		var all_final := true
		for node_id in game_data.endless_after_nodes:
			if star_for(int(node_id)) <= 0:
				all_final = false
				break
		if all_final:
			endless_unlocked = true

	last_faction_text = ""
	last_favor_text = ""
	var issuer := {"type": issuer_type, "id": issuer_id}
	if issuer_type == "":
		issuer = campaign_issuer(contract_id)
	if earned_stars > old_stars:
		_award_favor(contract_id, earned_stars, usage, issuer)
		_award_hero_xp(contract_id, old_stars, earned_stars)

	if factions_unlocked and patron_id != "" and game_data != null and game_data.faction_defs.has(patron_id):
		var award_key := "%d:%s" % [contract_id, patron_id]
		if not faction_awards.has(award_key):
			var faction_delta := _faction_delta(patron_id, earned_stars, result)
			var delta := int(faction_delta.get("delta", 0))
			var faction_label := faction_name(patron_id)
			if delta > 0:
				faction_trust[patron_id] = mini(FACTION_TRUST_CAP, faction_trust_points(patron_id) + delta)
				faction_awards[award_key] = true
				last_faction_text = "%s +%d（%s）→ R%d" % [faction_label, delta, "、".join(PackedStringArray(faction_delta.get("reasons", []))), faction_rank(patron_id)]
			else:
				last_faction_text = "%s +0（未满足追加条件）" % faction_label
		else:
			last_faction_text = "%s 本委托已结算" % faction_name(patron_id)

	save()
	progress_changed.emit()


func _award_favor(contract_id: int, stars: int, usage: Dictionary, issuer: Dictionary) -> void:
	var issuer_type := String(issuer.get("type", "neutral"))
	var issuer_id := String(issuer.get("id", ""))
	var issuer_guild := ""
	if issuer_type == "origin_guild":
		issuer_guild = origin_guild_id()
	elif issuer_type == "other_guild":
		issuer_guild = other_guild_id()
	elif issuer_type == "guild":
		issuer_guild = issuer_id
	var tier := campaign_tier(contract_id)
	var gains: Array = []
	if issuer_guild != "":
		var gain := 2 + stars + tier
		_add_favor(issuer_guild, gain)
		gains.append("%s +%d" % [guild_short_name(issuer_guild), gain])
	else:
		var broker := origin_guild_id()
		if broker != "" and stars >= 2:
			_add_favor(broker, 1)
			gains.append("%s +1" % guild_short_name(broker))
	var other_gain := 0
	if issuer_type == "faction":
		other_gain = 1 if stars >= 3 else 0
	else:
		other_gain = 1 if stars >= 2 else 0
	if other_gain > 0:
		for guild_id in game_data.guild_order if game_data != null else []:
			var gid := String(guild_id)
			if gid == issuer_guild or gid == origin_guild_id():
				continue
			if not unlocked_guilds.has(gid):
				continue
			_add_favor(gid, other_gain)
			gains.append("%s +%d" % [guild_short_name(gid), other_gain])
	if not gains.is_empty():
		var issuer_label := _issuer_label(issuer)
		last_favor_text = "发布：%s · 人情 %s" % [issuer_label, "，".join(PackedStringArray(gains))]


func _issuer_label(issuer: Dictionary) -> String:
	var issuer_type := String(issuer.get("type", "neutral"))
	var issuer_id := String(issuer.get("id", ""))
	if issuer_type == "origin_guild" or issuer_type == "other_guild" or issuer_type == "guild":
		return guild_name(issuer_id)
	if issuer_type == "faction" and issuer_id != "":
		return faction_name(issuer_id)
	return "无派系"


func _add_favor(guild_id: String, amount: int) -> void:
	if guild_id == "" or amount <= 0:
		return
	guild_favor[guild_id] = mini(_favor_max_points(), int(guild_favor.get(guild_id, 0)) + amount)


func _award_hero_xp(contract_id: int, old_stars: int, earned_stars: int) -> void:
	var xp := 0
	if old_stars <= 0:
		xp = int(game_data.get_balance("hero_xp_first_base", 20)) if game_data != null else 20
		xp += (int(game_data.get_balance("hero_xp_per_star", 10)) if game_data != null else 10) * earned_stars
		xp += (int(game_data.get_balance("hero_xp_per_tier", 10)) if game_data != null else 10) * campaign_tier(contract_id)
	elif earned_stars > old_stars:
		xp = (int(game_data.get_balance("hero_xp_per_new_star", 5)) if game_data != null else 5) * (earned_stars - old_stars)
	if xp <= 0:
		return
	hero_xp += xp
	var max_level := int(game_data.get_balance("hero_max_level", 5)) if game_data != null else 5
	while hero_level < max_level and hero_xp >= hero_xp_to_next(hero_level):
		hero_xp -= hero_xp_to_next(hero_level)
		hero_level += 1


func hero_xp_to_next(level: int = -1) -> int:
	var current := hero_level if level < 0 else level
	var base := float(game_data.get_balance("hero_xp_base", 40)) if game_data != null else 40.0
	var growth := float(game_data.get_balance("hero_xp_growth", 1.35)) if game_data != null else 1.35
	return maxi(1, int(round(base * pow(growth, maxi(0, current - 1)))))


func _favor_max_points() -> int:
	if game_data == null:
		return FALLBACK_FAVOR_MAX
	var raw: Variant = game_data.get_balance("favor_level_thresholds", [])
	if raw is Array and not (raw as Array).is_empty():
		return int((raw as Array)[(raw as Array).size() - 1])
	return FALLBACK_FAVOR_MAX


func favor_level(guild_id: String) -> int:
	var points := int(guild_favor.get(guild_id, 0))
	if game_data == null:
		return 0
	var raw: Variant = game_data.get_balance("favor_level_thresholds", [])
	if not (raw is Array):
		return 0
	var level := 0
	for threshold in raw:
		if points >= int(threshold):
			level += 1
	return level


func favor_next_threshold(guild_id: String) -> int:
	if game_data == null:
		return _favor_max_points()
	var raw: Variant = game_data.get_balance("favor_level_thresholds", [])
	if not (raw is Array):
		return _favor_max_points()
	var points := int(guild_favor.get(guild_id, 0))
	for threshold in raw:
		if points < int(threshold):
			return int(threshold)
	return _favor_max_points()


func _faction_delta(faction_id: String, earned_stars: int, result: Dictionary) -> Dictionary:
	var delta := 0
	var reasons: Array = []
	if int(result.get("winner", 0)) != 0:
		return {"delta": 0, "reasons": ["未完成"]}
	if earned_stars >= 1:
		delta += 1
		reasons.append("完成委托")
	var stats: Dictionary = result.get("result_stats", {})
	if faction_id == "crown":
		if int(result.get("target_kills", stats.get("target_kills", 0))) >= 3:
			delta += 1
			reasons.append("击杀悬赏")
		if int(stats.get("units_lost", 0)) <= 2:
			delta += 1
			reasons.append("低战损")
	elif faction_id == "freeports":
		var unspent := int(stats.get("gold_unspent", result.get("gold", 0)))
		var recruited := int(stats.get("units_recruited", 0))
		var lost := int(stats.get("units_lost", 0))
		var has_term := String(result.get("contract_term", selected_contract_term)) != ""
		if unspent >= 40:
			delta += 1
			reasons.append("结余充足")
		if recruited > 0 and ((has_term and lost <= 5) or (lost <= 3 and unspent >= 50)):
			delta += 1
			reasons.append("高效商约")
	return {"delta": mini(3, delta), "reasons": reasons}


func record_endless(score: int, waves: int) -> void:
	if score > int(best_endless.get("score", 0)):
		best_endless = {"score": score, "waves": waves}
		save()
		progress_changed.emit()


func guild_bonus_text(guild_id: String) -> String:
	var points := int(guild_favor.get(guild_id, 0))
	var level := favor_level(guild_id)
	var next := favor_next_threshold(guild_id)
	if level <= 0:
		return "Lv.0（%d/%d）" % [points, next]
	var stat_per_level := float(game_data.get_balance("favor_level_hp_damage", 0.02)) * 100.0 if game_data != null else 2.0
	var cost_per_level := float(game_data.get_balance("favor_level_cost", 0.01)) * 100.0 if game_data != null else 1.0
	return "Lv.%d 属性 +%.0f%% · 费用 -%.0f%%（%d/%d）" % [level, level * stat_per_level, level * cost_per_level, points, next]


func mark_tutorial_seen() -> void:
	if tutorial_seen:
		return
	tutorial_seen = true
	save(false)
	progress_changed.emit()


func reset_tutorial() -> void:
	tutorial_seen = false
	save(false)
	progress_changed.emit()


func reset_progress() -> void:
	var defaults := _defaults()
	unlocked_contracts = defaults["unlocked_contracts"]
	stars = defaults["stars"]
	unlocked_guilds = defaults["unlocked_guilds"]
	guild_favor = defaults["guild_favor"]
	best_endless = defaults["best_endless"]
	endless_unlocked = false
	origin_id = String(defaults["origin_id"])
	origin_chosen = bool(defaults["origin_chosen"])
	factions_unlocked = bool(defaults.get("factions_unlocked", false))
	faction_trust = defaults.get("faction_trust", {}).duplicate(true)
	faction_awards = {}
	selected_patron = ""
	selected_contract_term = ""
	selected_support_units.clear()
	pending_prep_contract = 0
	selected_contract = 1
	endless_mode = false
	last_faction_text = ""
	last_favor_text = ""
	hero_level = int(defaults.get("hero_level", 1))
	hero_xp = int(defaults.get("hero_xp", 0))
	save()
	progress_changed.emit()
