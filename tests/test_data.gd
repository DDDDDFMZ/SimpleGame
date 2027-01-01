extends SceneTree

var failures := 0


func _initialize() -> void:
	var data := GameData.new()
	var ok := data.load_all()
	_check(ok, "GameData loads")
	_check(data.errors.is_empty(), "GameData has no validation errors")
	_check(data.unit_defs.size() == 22, "twenty-two units loaded (8 recruitable + veteran + 4 support + emergency veteran + 3 Red-Banner + altar + boss + 3 Ch2 beasts)")
	var recruitable_count := 0
	for uid in data.unit_defs:
		if bool(data.unit_defs[uid].get("recruitable", false)) and not bool(data.unit_defs[uid].get("hidden", false)):
			recruitable_count += 1
	_check(recruitable_count == 8, "player regular recruitable cards remain strictly capped at 8 (got %d)" % recruitable_count)
	for eid in ["red_ambusher", "red_blight_thrall", "red_sapper", "outer_pact_altar", "white_crown_echo", "soul_wolf", "mud_troll", "sunken_drowned"]:
		_check(data.unit_defs.has(eid) and bool(data.unit_defs[eid]["hidden"]) and not bool(data.unit_defs[eid]["recruitable"]), "%s is hidden and non-recruitable" % eid)
	_check(data.chapter2_nodes.size() == 3, "three Chapter 2 sample nodes loaded")
	_check(data.guild_defs.size() == 3, "three guilds loaded")
	_check(data.origin_defs.size() == 3, "three origins loaded")
	_check(data.faction_defs.size() == 2, "two factions loaded")
	_check(int(data.faction_defs["crown"]["ranks"][0]["trust"]) == 3, "faction rank threshold loaded")
	_check(int(data.faction_defs["crown"]["ranks"][0]["support_slots"]) == 1, "crown rank 1 support slot loaded")
	_check(int(data.faction_defs["freeports"]["ranks"][1]["support_slots"]) == 2, "free ports rank 2 support slots loaded")
	_check(data.origin_defs["iron_veteran"]["starting_guild"] == "iron", "origin starting guild loaded")
	_check(bool(data.unit_defs["company_veteran"]["hidden"]), "company veteran is hidden")
	_check(not bool(data.unit_defs["company_veteran"]["enemy_pool"]), "company veteran is not in endless enemy pool")
	_check(data.unit_defs["royal_knight"]["charter_faction"] == "crown", "royal knight is a crown charter unit")
	_check(data.unit_defs["court_mage"]["charter_faction"] == "crown", "court mage is a crown charter unit")
	_check(data.unit_defs["free_captain"]["charter_faction"] == "freeports", "free captain is a free ports support unit")
	_check(data.unit_defs["dock_bravo"]["hidden"], "dock bravo is hidden from cards")
	_check(data.unit_defs.has("emergency_veteran"), "emergency veteran present")
	_check(bool(data.unit_defs["emergency_veteran"]["hidden"]) and not bool(data.unit_defs["emergency_veteran"]["recruitable"]) and not bool(data.unit_defs["emergency_veteran"]["enemy_pool"]), "emergency veteran is hidden, non-recruitable, and excluded from enemy pool")
	_check(data.unit_defs.has("cleric"), "cleric present")
	_check(data.unit_defs["swordsman"]["display_name_cn"] == "剑士", "Chinese unit display name loaded")
	_check(float(data.unit_defs["swordsman"]["body_width"]) > 0.0, "unit collision body loaded")
	_check(data.guild_defs["iron"]["name_cn"] == "铁誓会", "Chinese guild display name loaded")
	_check(data.guild_defs["iron"]["tiers"][2]["rank_gate"] == 1, "guild rank gate loaded")
	_check(int(data.guild_defs["iron"]["tiers"][1]["cap"]) == 3, "Iron tier 1 cap loaded")
	_check(int(data.guild_defs["verdant"]["tiers"][1]["cap"]) == 2 and int(data.guild_defs["verdant"]["tiers"][2]["cap"]) == 2, "Verdant tier 1/2 caps loaded")
	_check(int(data.guild_defs["arcane"]["tiers"][0]["cap"]) == 2, "Arcane tier 0 cap loaded")
	_check(is_equal_approx(float(data.guild_defs["iron"]["t3_bonus"].get("hp_mult", 0.0)), 1.08), "Iron T3 HP bonus loaded")
	_check(is_equal_approx(float(data.guild_defs["verdant"]["t3_bonus"].get("damage_mult", 0.0)), 1.08), "Verdant T3 damage bonus loaded")
	_check(is_equal_approx(float(data.guild_defs["arcane"]["t3_bonus"].get("heal_mult", 0.0)), 1.12), "Arcane T3 heal bonus loaded")
	_check((data.guild_defs["iron"].get("lv3_branches", []) as Array).size() == 2, "Iron Lv3 forge branches loaded")
	_check(data.counters["melee"]["heavy"] == 0.75, "counter matrix loaded")
	_check(int(data.get_balance("base_pop", 0)) == 8, "balance JSON load")
	_check(data.get_balance("promo_kills", []) == [1, 2, 4], "balance arrays load")
	_check((data.guild_defs["iron"].get("forge_levels", []) as Array).size() == 3, "iron forge levels loaded")
	_check((data.get_balance("tactical_orders", {}) as Dictionary).size() == 4, "four tactical orders loaded")
	_check(data.get_map_count() >= 6, "campaign maps loaded")
	_check(data.level_defs.size() == 8, "seven contracts and endless levels loaded")
	_check(data.campaign_nodes.size() == 7, "seven campaign nodes loaded")
	_check(data.campaign_order == [1, 6, 2, 7, 3, 4, 5], "campaign order loaded")
	_check(data.campaign_edges.size() == 8, "campaign tree edges loaded")
	_check(data.factions_unlock_after == 2, "factions unlock after node two")
	_check(data.endless_after_nodes == [5], "endless unlocks after the final node")
	_check(String(data.campaign_nodes[1]["issuer_type"]) == "origin_guild", "early node uses the origin guild")
	_check(String(data.campaign_nodes[3]["issuer_type"]) == "other_guild", "branch node uses another guild")
	_check((data.campaign_nodes[4]["allowed_patrons"] as Array).has("crown"), "noble node allows crown")
	var favor_thresholds: Array = data.get_balance("favor_level_thresholds", [])
	_check(favor_thresholds.size() == 5 and int(favor_thresholds[0]) == 2 and int(favor_thresholds[4]) == 20, "favor levels loaded")

	_test_negative_fixtures()

	if failures == 0:
		print("DATA TESTS PASS")
		quit(0)
	else:
		printerr("DATA TESTS FAIL: %d" % failures)
		quit(1)


func _test_negative_fixtures() -> void:
	var bad_units_path := "user://test_bad_units.json"
	_write_text(bad_units_path, "{bad")
	var bad_units := GameData.new()
	_check(bad_units._read_json(bad_units_path).is_empty(), "malformed units JSON returns no data")
	_check(_has_error(bad_units, "invalid JSON"), "malformed units JSON reports a parse error")

	var unknown_guild_path := "user://test_unknown_guild_units.json"
	var units_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(GameData.UNITS_PATH))
	var units_dict: Dictionary = {}
	if units_data is Dictionary:
		units_dict = (units_data as Dictionary).duplicate(true)
	units_dict["lost_unit"] = {
		"display_name": "Lost",
		"guild": "missing_guild",
		"relation_tier": 0,
		"role": "vanguard",
		"cost": 10,
		"hp": 100,
		"damage": 10,
		"speed": 50,
		"attack_type": "melee",
		"armor_type": "light",
		"body_width": 12,
		"body_height": 18,
	}
	_write_json(unknown_guild_path, units_dict)
	var unknown_guild := GameData.new()
	unknown_guild.configure_paths(unknown_guild_path, GameData.GUILDS_PATH, GameData.BALANCE_PATH, GameData.COUNTERS_PATH, GameData.CAMPAIGN_PATH)
	_check(not unknown_guild.load_all(), "unit with unknown guild is rejected")
	_check(_has_error(unknown_guild, "unknown guild"), "unknown guild reports a path")

	var bad_balance_path := "user://test_bad_balance.json"
	var balance_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(GameData.BALANCE_PATH))
	var balance_dict: Dictionary = {}
	if balance_data is Dictionary:
		balance_dict = (balance_data as Dictionary).duplicate(true)
	balance_dict["typo_key"] = 1
	balance_dict["base_pop"] = "oops"
	_write_json(bad_balance_path, balance_dict)
	var bad_balance := GameData.new()
	bad_balance.configure_paths(GameData.UNITS_PATH, GameData.GUILDS_PATH, bad_balance_path, GameData.COUNTERS_PATH, GameData.CAMPAIGN_PATH)
	_check(not bad_balance.load_all(), "balance typo/type error is rejected")
	_check(_has_error(bad_balance, "unknown key typo_key"), "unknown balance key reports a path")
	_check(_has_error(bad_balance, "base_pop must be numeric"), "balance type error reports a path")

	var bad_origins_path := "user://test_bad_origins.json"
	var origins_data: Variant = JSON.parse_string(FileAccess.get_file_as_string(GameData.ORIGINS_PATH))
	var origins_dict: Dictionary = {}
	if origins_data is Dictionary:
		origins_dict = (origins_data as Dictionary).duplicate(true)
	if origins_dict.has("iron_veteran"):
		origins_dict["iron_veteran"]["starting_guild"] = "missing_guild"
	_write_json(bad_origins_path, origins_dict)
	var bad_origins := GameData.new()
	bad_origins.configure_paths(GameData.UNITS_PATH, GameData.GUILDS_PATH, GameData.BALANCE_PATH, GameData.COUNTERS_PATH, GameData.CAMPAIGN_PATH, bad_origins_path)
	_check(not bad_origins.load_all(), "origin with unknown starting guild is rejected")
	_check(_has_error(bad_origins, "unknown starting_guild"), "bad origin reports a path")

	for path in [bad_units_path, unknown_guild_path, bad_balance_path, bad_origins_path]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(String(path)))


func _write_text(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _write_json(path: String, value: Variant) -> void:
	_write_text(path, JSON.stringify(value, "\t"))


func _has_error(data: GameData, needle: String) -> bool:
	for error in data.errors:
		if String(error).contains(needle):
			return true
	return false


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)
