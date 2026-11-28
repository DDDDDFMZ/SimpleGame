extends Node

signal progress_changed

const FAVOR_CAP := 10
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
var last_faction_text: String = ""
var selected_contract: int = 1
var endless_mode: bool = false
var tutorial_seen: bool = false
var load_status: String = "missing"
var map_editor_auto_opened: bool = false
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
		"version": 6,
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
		var loaded_version := int(loaded.get("version", 1))
		if loaded_version < 4:
			var merged := _defaults()
			for key in merged:
				if loaded.has(key):
					merged[key] = loaded[key]
			merged["version"] = 4
			loaded = merged
			loaded_version = 4
		if loaded_version < 5:
			var merged_v5 := _defaults()
			for key in merged_v5:
				if not loaded.has(key):
					loaded[key] = merged_v5[key]
			if not loaded.has("origin_id") or String(loaded.get("origin_id", "")) == "":
				loaded["origin_id"] = String(merged_v5["origin_id"])
			# Existing saves keep the current Iron Oath opening; don't prompt.
			loaded["origin_chosen"] = true
			loaded["version"] = 5
			loaded_version = 5
		if loaded_version < 6:
			var merged_v6 := _defaults()
			for key in merged_v6:
				if not loaded.has(key):
					loaded[key] = merged_v6[key]
			# Legacy saves had no faction layer; clearing C3 (endless) unlocks it.
			loaded["factions_unlocked"] = bool(loaded.get("endless_unlocked", false))
			loaded["version"] = 6
	var settings_service := _settings_service()
	if settings_service != null:
		var legacy_settings: Variant = loaded.get("settings", {})
		if legacy_settings is Dictionary:
			settings_service.migrate_from_legacy(legacy_settings, _default_station_order())
		settings_service.bind_unit_order(_default_station_order())
	_apply_loaded(loaded)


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
	last_faction_text = ""
	var faction_ids: Array = game_data.faction_order if game_data != null else ["crown", "freeports"]
	for faction_id in faction_ids:
		if not faction_trust.has(faction_id):
			faction_trust[faction_id] = 0
	var order: Array = game_data.guild_order if game_data != null else ["iron"]
	for guild_id in order:
		if not guild_favor.has(guild_id):
			guild_favor[guild_id] = 0
	selected_contract = 1 if not unlocked_contracts.has(selected_contract) else selected_contract
	endless_mode = false
	progress_changed.emit()


func save(make_backup: bool = true) -> bool:
	var data := {
		"version": 6,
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
	load_status = "restored"
	_apply_loaded(data)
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
	return true


func is_contract_unlocked(contract_id: int) -> bool:
	return unlocked_contracts.has(contract_id)


func is_guild_unlocked(guild_id: String) -> bool:
	return unlocked_guilds.has(guild_id)


func star_for(contract_id: int) -> int:
	return int(stars.get(str(contract_id), 0))


func profile() -> Dictionary:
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
	last_faction_text = ""
	progress_changed.emit()
	return true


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


func get_level_path(contract_id: int) -> String:
	_ensure_data()
	return game_data.get_level_path(contract_id) if game_data != null else ""


func get_contracts() -> Array:
	_ensure_data()
	if game_data == null:
		return [1, 2, 3]
	var contracts: Array = []
	for contract in game_data.level_paths:
		contracts.append(int(contract))
	contracts.sort()
	return contracts


func get_max_contract() -> int:
	_ensure_data()
	return game_data.get_max_contract() if game_data != null else 3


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


func record_result(contract_id: int, earned_stars: int, usage: Dictionary, patron_id: String = "", result: Dictionary = {}) -> void:
	_ensure_data()
	if earned_stars <= 0:
		return
	var key := str(contract_id)
	var old_stars := int(stars.get(key, 0))
	stars[key] = maxi(old_stars, earned_stars)

	var max_contract := game_data.get_max_contract() if game_data != null else 3
	var next_contract := contract_id + 1
	if next_contract <= max_contract and not unlocked_contracts.has(next_contract):
		unlocked_contracts.append(next_contract)
		unlocked_contracts.sort()

	if game_data != null:
		for unlock in game_data.unlock_guilds:
			if int(unlock.get("after_contract", 0)) <= contract_id:
				var guild_id := String(unlock.get("guild", ""))
				if guild_id != "" and not unlocked_guilds.has(guild_id):
					unlocked_guilds.append(guild_id)
	if contract_id >= max_contract and earned_stars > 0:
		endless_unlocked = true
		factions_unlocked = true

	# Award favor only when the best star result improves, so retries cannot farm it.
	if earned_stars > old_stars:
		var guild_order: Array = game_data.guild_order if game_data != null else ["iron"]
		for guild_id in guild_order:
			var used := int(usage.get(guild_id, 0))
			if used <= 0:
				continue
			var gain := int(floor(used / 10.0))
			if earned_stars >= 2:
				gain += 1
			if earned_stars >= 3:
				gain += 1
			var cap_value := int(game_data.get_balance("favor_cap", FAVOR_CAP)) if game_data != null else FAVOR_CAP
			guild_favor[guild_id] = mini(cap_value, int(guild_favor.get(guild_id, 0)) + gain)

	last_faction_text = ""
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
		if int(stats.get("gold_unspent", result.get("gold", 0))) >= 40:
			delta += 1
			reasons.append("结余充足")
		if int(stats.get("units_recruited", 0)) > 0 and float(stats.get("avg_unit_cost", 999.0)) <= 40.0:
			delta += 1
			reasons.append("低成本阵容")
	return {"delta": mini(3, delta), "reasons": reasons}


func record_endless(score: int, waves: int) -> void:
	if score > int(best_endless.get("score", 0)):
		best_endless = {"score": score, "waves": waves}
		save()
		progress_changed.emit()


func guild_bonus_text(guild_id: String) -> String:
	var favor := int(guild_favor.get(guild_id, 0))
	if favor <= 0:
		return "暂无"
	var stat_per_point := float(game_data.get_balance("favor_hp_damage_per_point", 0.01)) * 100.0 if game_data != null else 1.0
	var cost_per_point := float(game_data.get_balance("favor_cost_per_point", 0.005)) * 100.0 if game_data != null else 0.5
	return "属性 +%.1f%% · 费用 -%.1f%%" % [favor * stat_per_point, favor * cost_per_point]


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
	last_faction_text = ""
	save()
	progress_changed.emit()
