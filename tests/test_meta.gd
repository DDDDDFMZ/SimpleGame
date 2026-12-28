extends SceneTree

var failures := 0
const TEST_SAVE_PATH := "user://test_meta_save.json"
const TEST_BACKUP_DIR := "user://test_meta_backups"
const TEST_CORRUPT_DIR := "user://test_meta_corrupt"
const TEST_SETTINGS_PATH := "user://test_meta_settings.json"


func _initialize() -> void:
	_cleanup_temp()
	var save_script: Script = load("res://autoload/save_service.gd")
	var save_service: Node = save_script.new()
	save_service.name = "TestSaveService"
	save_service.configure_paths(TEST_SAVE_PATH, TEST_BACKUP_DIR, TEST_CORRUPT_DIR)
	root.add_child(save_service)
	var settings_script: Script = load("res://autoload/settings_service.gd")
	var settings_service: Node = settings_script.new()
	settings_service.name = "TestSettingsService"
	settings_service.configure_paths(TEST_SETTINGS_PATH)
	root.add_child(settings_service)
	settings_service.configure_paths(TEST_SETTINGS_PATH)
	settings_service.load_settings()
	var gs_script: Script = load("res://autoload/game_state.gd")
	var gs: Node = gs_script.new()
	gs.name = "GameState"
	gs.save_service_override = save_service
	gs.settings_service_override = settings_service
	root.add_child(gs)

	gs.reset_progress()
	_check(gs.origin_id == "iron_veteran", "reset defaults to Iron Oath origin")
	_check(not gs.origin_chosen, "reset leaves origin unchosen")
	_check(gs.default_station_order().size() == 8, "hidden veteran is not in station order")
	_check(gs.set_origin("verdant_ranger"), "set origin accepts a known origin")
	_check(gs.origin_id == "verdant_ranger" and gs.origin_chosen, "origin persists in memory")
	_check(not gs.set_origin("not_an_origin"), "set origin rejects unknown origin")
	gs._load()
	_check(gs.origin_id == "verdant_ranger", "origin survives save/load")
	gs.record_result(1, 3, {"iron": 10, "verdant": 0, "arcane": 0})
	_check(gs.is_contract_unlocked(2), "clearing contract 1 unlocks contract 2")
	_check(not gs.is_guild_unlocked("verdant"), "other guilds stay locked until node 2")
	_check(int(gs.guild_favor.get("verdant", 0)) == 6, "publisher guild receives the large favor share")
	_check(int(gs.guild_favor.get("iron", 0)) == 1, "other guilds receive a small favor share")

	gs._load()
	_check(gs.star_for(1) == 3, "stars survive save/load")
	_check(gs.is_contract_unlocked(2), "contract unlock survives save/load")

	gs.record_result(2, 2, {"iron": 0, "verdant": 5, "arcane": 0})
	_check(gs.is_contract_unlocked(3), "clearing node 2 unlocks the guild branch")
	_check(gs.is_contract_unlocked(4), "clearing node 2 unlocks the noble branch")
	_check(not gs.is_contract_unlocked(5), "final node waits for both branches")
	_check(gs.is_guild_unlocked("verdant") and gs.is_guild_unlocked("arcane"), "node 2 unlocks other guilds")
	_check(gs.factions_unlocked, "node 2 unlocks factions")

	gs.record_result(3, 1, {"iron": 0, "verdant": 0, "arcane": 2})
	_check(not gs.endless_unlocked, "one branch alone does not unlock endless")
	_check(not gs.is_contract_unlocked(5), "final node still waits for the noble branch")
	gs.set_patron("crown")
	gs.record_result(4, 2, {"iron": 0, "verdant": 0, "arcane": 0}, "crown", {})
	_check(gs.is_contract_unlocked(5), "both branches unlock the final node")
	_check(not gs.endless_unlocked, "final node still locks endless")
	gs.record_result(5, 1, {"iron": 0, "verdant": 0, "arcane": 0})
	_check(gs.endless_unlocked, "clearing the final node unlocks endless")
	_check(gs.factions_unlocked, "factions stay unlocked")
	gs.set_patron("crown")
	var faction_result := {
		"winner": 0,
		"target_kills": 4,
		"result_stats": {"units_lost": 1, "gold_unspent": 60, "units_recruited": 12, "avg_unit_cost": 35.0},
	}
	gs.record_result(1, 3, {"iron": 5}, "crown", faction_result)
	_check(gs.faction_rank("crown") == 1, "crown gains rank 1 from a strong run")
	_check(gs.last_faction_text.begins_with("王冠派 +3"), "result HUD text explains crown trust")
	_check(int(gs.faction_bonus("crown").get("gold", 0)) == 10, "crown rank 1 gold bonus")
	var crown_trust: int = int(gs.faction_trust_points("crown"))
	gs.record_result(1, 3, {"iron": 5}, "crown", faction_result)
	_check(gs.faction_trust_points("crown") == crown_trust, "same contract/patron cannot farm trust")
	gs.set_patron("freeports")
	gs.record_result(1, 3, {"verdant": 5}, "freeports", faction_result)
	_check(gs.faction_rank("freeports") == 1, "free ports gains rank 1 from prosperity")
	_check(int(gs.profile().get("patron_bonus", {}).get("gold", 0)) == 15, "profile carries free ports patron bonus")
	gs._load()
	_check(gs.faction_rank("crown") == 1, "faction trust survives save/load")
	_check(gs.faction_rank("freeports") == 1, "faction awards survive save/load")

	gs.record_endless(1234, 9)
	_check(int(gs.best_endless.get("score", 0)) == 1234, "endless best score is saved")

	gs.set_station_order(["archer", "swordsman", "mage"])
	_check(gs.new_game("arcane_scholar"), "new game writes a new profile")
	_check(gs.origin_id == "arcane_scholar" and gs.origin_chosen, "new game records chosen origin")
	_check(gs.unlocked_contracts == [1], "new game resets contract unlock")
	_check(gs.stars.is_empty(), "new game resets stars")
	_check(gs.station_order()[0] == "archer", "new game preserves station order")
	_check(not gs.list_backups().is_empty(), "new game creates a backup")

	# A v4 save has no origin fields; migrating it must keep the old Iron opening.
	var v4 := {
		"version": 4,
		"unlocked_contracts": [1, 2],
		"stars": {"1": 3},
		"unlocked_guilds": ["iron", "verdant"],
		"guild_favor": {"iron": 2, "verdant": 1, "arcane": 0},
		"best_endless": {"score": 0, "waves": 0},
		"endless_unlocked": false,
		"tutorial_seen": true,
	}
	var v4_file := FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	v4_file.store_string(JSON.stringify(v4))
	v4_file.close()
	gs._load()
	_check(gs.origin_id == "iron_veteran" and gs.origin_chosen, "v4 save migrates to Iron origin without prompt")
	_check(gs.unlocked_contracts.has(2), "v4 migration preserves progress")

	var v5 := {
		"version": 5,
		"unlocked_contracts": [1, 2, 3],
		"stars": {"1": 3, "2": 3, "3": 2},
		"unlocked_guilds": ["iron", "verdant", "arcane"],
		"guild_favor": {"iron": 2, "verdant": 1, "arcane": 0},
		"best_endless": {"score": 0, "waves": 0},
		"endless_unlocked": true,
		"origin_id": "verdant_ranger",
		"origin_chosen": true,
		"tutorial_seen": true,
	}
	var v5_file := FileAccess.open(TEST_SAVE_PATH, FileAccess.WRITE)
	v5_file.store_string(JSON.stringify(v5))
	v5_file.close()
	gs._load()
	_check(gs.factions_unlocked, "v5 save with C3 clear unlocks factions")
	_check(gs.origin_id == "verdant_ranger", "v5 migration preserves origin")
	_check(gs.faction_rank("crown") == 0, "v5 migration starts faction trust at zero")

	_cleanup_temp()

	if failures == 0:
		print("META TESTS PASS")
		quit(0)
	else:
		printerr("META TESTS FAIL: %d" % failures)
		quit(1)


func _cleanup_temp() -> void:
	for p in [TEST_SAVE_PATH, TEST_SETTINGS_PATH]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	for dir_path in [TEST_BACKUP_DIR, TEST_CORRUPT_DIR]:
		var abs_dir := ProjectSettings.globalize_path(dir_path)
		if DirAccess.dir_exists_absolute(abs_dir):
			var d := DirAccess.open(dir_path)
			if d != null:
				for f in d.get_files():
					DirAccess.remove_absolute(ProjectSettings.globalize_path(dir_path + "/" + f))
			DirAccess.remove_absolute(abs_dir)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)
