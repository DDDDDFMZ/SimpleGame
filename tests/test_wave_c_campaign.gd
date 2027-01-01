extends SceneTree

var failures := 0
const TEST_SAVE_PATH := "user://test_wave_c_save.json"
const TEST_BACKUP_DIR := "user://test_wave_c_backups"
const TEST_CORRUPT_DIR := "user://test_wave_c_corrupt"
var _prev_save_service: Node = null


func _initialize() -> void:
	_cleanup_temp()
	var data := GameData.new()
	_check(data.load_all(), "GameData loads all Wave C maps and levels")
	_check(data.errors.is_empty(), "GameData has zero errors")

	# 1. Verify all 6 maps load cleanly and are navigable
	var expected_maps := [
		"res://data/maps/greyhaven_road.json",
		"res://data/maps/greyhaven_docks.json",
		"res://data/maps/mistmarsh_road.json",
		"res://data/maps/ledger_causeway.json",
		"res://data/maps/outer_altar_ruin.json",
		"res://data/maps/endless_altar_night.json",
	]
	for mp in expected_maps:
		var md := MapData.load_file(mp, data.terrain_defs)
		_check(md.errors.is_empty(), "Map loads cleanly: " + mp.get_file())
		var nav := MapNav.new(md, data.terrain_defs)
		var path := nav.find_path(md.base_pos(0), md.base_pos(1), 6.0)
		_check(path.size() >= 2, "Map navigable player->enemy: " + mp.get_file())

	# 2. Verify specific map variants & props
	var docks := MapData.load_file("res://data/maps/greyhaven_docks.json", data.terrain_defs)
	_check(docks.atmosphere == "harbor_dusk", "greyhaven_docks has harbor_dusk atmosphere")
	_check(_has_prop_type(docks.props, "crate"), "greyhaven_docks has crate props")

	var altar := MapData.load_file("res://data/maps/outer_altar_ruin.json", data.terrain_defs)
	_check(altar.atmosphere == "altar_storm", "outer_altar_ruin has altar_storm atmosphere")
	_check(_has_prop_type(altar.props, "altar"), "outer_altar_ruin has altar landmark prop")
	_check(_has_prop_type(altar.props, "stake"), "outer_altar_ruin has boundary stake props")

	var endless_map := MapData.load_file("res://data/maps/endless_altar_night.json", data.terrain_defs)
	_check(endless_map.atmosphere == "night_mist", "endless_altar_night has night_mist atmosphere")
	_check(_has_prop_type(endless_map.props, "altar"), "endless_altar_night has altar landmark prop")

	# 3. Verify level_02 extra_props (wagon) and atmosphere propagate into BattleSim snapshot
	var lvl2: Dictionary = data.level_defs.get("res://data/levels/level_02.json", {})
	var sim2 := BattleSim.new(1, 20, 1, lvl2, true, {"unlocked_guilds": ["iron", "verdant"], "origin_id": "iron_veteran"}, data)
	_check(String(sim2.map_snapshot.get("atmosphere", "")) == "mist_dusk", "level_02 atmosphere overrides snapshot")
	_check(_has_prop_type(sim2.map_snapshot.get("props", []), "wagon"), "level_02 extra wagon props appear in snapshot")

	# 4. Verify optional node 7 -> node 5 strategic bonus wiring (+25 starting gold)
	var gs := root.get_node_or_null("GameState")
	_check(gs != null, "GameState autoload present")
	await process_frame
	var save_script: Script = load("res://autoload/save_service.gd")
	var isolated_save: Node = save_script.new()
	isolated_save.name = "IsolatedSaveServiceWaveC"
	isolated_save.configure_paths(TEST_SAVE_PATH, TEST_BACKUP_DIR, TEST_CORRUPT_DIR)
	root.add_child(isolated_save)
	_prev_save_service = gs.save_service_override
	gs.save_service_override = isolated_save
	gs.origin_chosen = true
	gs.selected_patron = ""
	gs.selected_contract_term = ""
	var old_hero_level: int = int(gs.hero_level)
	gs.hero_level = 1
	gs.stars = {"1": 3, "2": 3, "3": 2, "4": 2}
	gs.selected_contract = 5
	gs.endless_mode = false
	var bonus_before: Dictionary = gs.node_strategic_bonus(5)
	_check(int(bonus_before.get("gold", -1)) == 0, "no strategic bonus before clearing 1-3S")
	var lvl5: Dictionary = data.level_defs.get("res://data/levels/level_05.json", {})
	var base_gold := float(lvl5.get("starting_gold", 0.0))
	var sim5_before := BattleSim.new(1, 20, 1, lvl5, true, gs.profile(), data)
	_check(is_equal_approx(sim5_before.gold, base_gold), "node 5 starts at base gold before 1-3S")

	gs.stars["7"] = 2
	var bonus_after: Dictionary = gs.node_strategic_bonus(5)
	_check(int(bonus_after.get("gold", 0)) == 60, "clearing 1-3S grants +60 gold bonus to node 5")
	_check(int(bonus_after.get("weaken_elites", 0)) == 2, "clearing 1-3S weakens 2 elites in node 5")
	_check(String(bonus_after.get("text", "")).contains("+60"), "strategic bonus text mentions +60")
	var sim5_after := BattleSim.new(1, 20, 1, lvl5, true, gs.profile(), data)
	_check(is_equal_approx(sim5_after.gold, base_gold + 60.0), "node 5 BattleSim receives +60 strategic gold")
	var exp_info: Dictionary = gs.expedition_info(5)
	_check(int(exp_info.get("strategic_gold", 0)) == 60, "expedition_info carries strategic_gold=60")

	# 5. Verify level_select mounts Ch01 region bg and non-overlapping 7 node rects
	var sel: Node = load("res://main/level_select.tscn").instantiate()
	root.add_child(sel)
	await process_frame
	var region_bg := sel.get_node_or_null("RegionMapBg")
	_check(region_bg != null and region_bg.texture != null, "level_select loads Ch.1 region background texture")
	var ids: Array = sel.contract_ids
	var overlap := false
	for i in range(ids.size()):
		var ra: Rect2 = sel._node_rect(int(ids[i]))
		for j in range(i + 1, ids.size()):
			var rb: Rect2 = sel._node_rect(int(ids[j]))
			if ra.intersects(rb):
				overlap = true
	_check(not overlap, "all 7 campaign node buttons are non-overlapping")
	var world_tex := sel.find_child("WorldMapTexture", true, false) as TextureRect
	_check(world_tex != null and world_tex.texture != null, "world map modal loads V4 continental texture")
	sel.queue_free()
	await process_frame

	gs.hero_level = old_hero_level
	gs.save_service_override = _prev_save_service
	isolated_save.queue_free()
	_cleanup_temp()
	if failures == 0:
		print("WAVE C CAMPAIGN TESTS PASS")
		quit(0)
	else:
		printerr("WAVE C CAMPAIGN TESTS FAIL: %d" % failures)
		quit(1)


func _has_prop_type(props: Array, target_type: String) -> bool:
	for p in props:
		if p is Dictionary and String((p as Dictionary).get("type", "")) == target_type:
			return true
	return false


func _cleanup_temp() -> void:
	if FileAccess.file_exists(TEST_SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(TEST_SAVE_PATH))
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
