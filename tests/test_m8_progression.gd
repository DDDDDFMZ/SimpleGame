extends SceneTree

var failures := 0
const SAVE_PATH := "user://test_m8_progression_save.json"
const BACKUP_DIR := "user://test_m8_progression_backups"
const SETTINGS_PATH := "user://test_m8_progression_settings.json"


func _initialize() -> void:
	_cleanup()
	var save_script: Script = load("res://autoload/save_service.gd")
	var save_service: Node = save_script.new()
	save_service.name = "SaveService"
	save_service.configure_paths(SAVE_PATH, BACKUP_DIR)
	root.add_child(save_service)
	var settings_script: Script = load("res://autoload/settings_service.gd")
	var settings_service: Node = settings_script.new()
	settings_service.name = "TestSettingsService"
	settings_service.configure_paths(SETTINGS_PATH)
	root.add_child(settings_service)
	settings_service.load_settings()
	var gs_script: Script = load("res://autoload/game_state.gd")
	var gs: Node = gs_script.new()
	gs.name = "GameState"
	gs.save_service_override = save_service
	gs.settings_service_override = settings_service
	root.add_child(gs)

	gs.reset_progress()
	gs.set_origin("verdant_ranger")
	_check(gs.hero_level == 1 and gs.hero_xp == 0, "hero starts at level 1 with no XP")

	gs.record_result(1, 3, {"iron": 10, "verdant": 0, "arcane": 0})
	_check(int(gs.guild_favor.get("verdant", 0)) == 6, "publisher guild gains 2 + stars + tier")
	_check(int(gs.guild_favor.get("iron", 0)) == 1, "other unlocked guild gains a small share")
	_check(gs.favor_level("verdant") == 2, "favor points map to level 2")
	_check(gs.hero_level == 2 and gs.hero_xp == 20, "first clear awards hero XP and levels up")

	gs.record_result(2, 2, {"iron": 0, "verdant": 5, "arcane": 0})
	_check(int(gs.guild_favor.get("verdant", 0)) == 11, "node 2 publisher favor stacks")
	_check(int(gs.guild_favor.get("arcane", 0)) == 1, "newly unlocked guild gains small favor")
	_check(gs.hero_level == 3 and gs.hero_xp == 16, "node 2 XP crosses the next threshold")

	var favor_before := int(gs.guild_favor.get("verdant", 0))
	var xp_before := int(gs.hero_xp)
	gs.record_result(1, 3, {"iron": 10, "verdant": 0, "arcane": 0})
	_check(int(gs.guild_favor.get("verdant", 0)) == favor_before, "replaying at the same stars cannot farm favor")
	_check(int(gs.hero_xp) == xp_before, "replaying at the same stars cannot farm hero XP")
	gs.record_result(1, 2, {"iron": 10})
	_check(int(gs.guild_favor.get("verdant", 0)) == favor_before, "lower-star replay cannot farm favor")

	gs.set_patron("crown")
	gs.record_result(4, 3, {"iron": 0, "verdant": 0, "arcane": 0}, "crown", {
		"winner": 0,
		"target_kills": 4,
		"result_stats": {"units_lost": 1, "gold_unspent": 60, "units_recruited": 12, "avg_unit_cost": 35.0},
	})
	_check(gs.faction_rank("crown") == 1, "noble contract awards faction trust")
	_check(int(gs.guild_favor.get("verdant", 0)) == 12, "origin guild brokers a faction contract")
	_check(int(gs.guild_favor.get("iron", 0)) == 3, "other guilds gain a small share on a 3-star faction contract")

	gs.guild_favor["iron"] = 9
	_check(gs.favor_level("iron") == 3, "9 points reaches favor level 3")
	_check(gs.favor_next_threshold("iron") == 14, "next favor threshold is 14")
	_check(gs.guild_bonus_text("iron").contains("Lv.3"), "favor text shows the level")

	var migrated: Dictionary = gs._migrate_loaded({
		"version": 6,
		"guild_favor": {"iron": 5, "verdant": 2, "arcane": 0},
		"stars": {"1": 3},
	})
	_check(int(migrated.get("version", 0)) == 7, "v6 migrates to v7")
	_check(int((migrated.get("guild_favor", {}) as Dictionary).get("iron", 0)) == 10, "v6 favor points double")
	_check(int(migrated.get("hero_level", 0)) == 1 and int(migrated.get("hero_xp", -1)) == 0, "v7 adds hero defaults")

	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(BACKUP_DIR))
	var backup_path := BACKUP_DIR + "/save_v6.json"
	var backup_file := FileAccess.open(backup_path, FileAccess.WRITE)
	backup_file.store_string(JSON.stringify({
		"version": 6,
		"unlocked_contracts": [1, 2, 3],
		"stars": {"1": 3, "2": 3, "3": 2},
		"unlocked_guilds": ["iron", "verdant", "arcane"],
		"guild_favor": {"iron": 5, "verdant": 2, "arcane": 0},
		"best_endless": {"score": 0, "waves": 0},
		"endless_unlocked": true,
		"origin_id": "iron_veteran",
		"origin_chosen": true,
		"factions_unlocked": true,
		"faction_trust": {"crown": 0, "freeports": 0},
		"faction_awards": {},
		"selected_patron": "",
		"selected_contract_term": "",
		"tutorial_seen": false,
	}))
	backup_file.close()
	_check(gs.restore_backup(backup_path), "v6 backup restores")
	_check(int(gs.guild_favor.get("iron", 0)) == 10, "restored v6 backup migrates favor")
	_check(gs.hero_level == 1 and gs.hero_xp == 0, "restored v6 backup gains hero defaults")
	_check(int(save_script.SAVE_VERSION) == 7, "save service writes v7")

	_cleanup()
	if failures == 0:
		print("M8 PROGRESSION TESTS PASS")
		quit(0)
	else:
		printerr("M8 PROGRESSION TESTS FAIL: %d" % failures)
		quit(1)


func _cleanup() -> void:
	for path in [SAVE_PATH, SETTINGS_PATH]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var dir := DirAccess.open(BACKUP_DIR)
	if dir != null:
		for file_name in dir.get_files():
			DirAccess.remove_absolute(ProjectSettings.globalize_path(BACKUP_DIR + "/" + String(file_name)))


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)
