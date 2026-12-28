extends SceneTree

var failures := 0


func _initialize() -> void:
	_test_map_data()
	_test_palette_lru()
	_test_sim_map_geometry()
	_test_selection_groups()
	await _test_map_editor_scene()
	if failures == 0:
		print("M6/M8 MAP TESTS PASS")
		quit(0)
	else:
		printerr("M6/M8 MAP TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _test_map_data() -> void:
	var map := MapData.load_file("res://data/maps/greyhaven_road.json")
	_check(map.errors.is_empty(), "greyhaven terrain map validates")
	_check(map.version == 3, "greyhaven uses map v3")
	_check(map.spawns_for_team(0).size() == 2, "map has two player routes")
	_check(map.spawns_for_team(1).size() == 2, "map has two enemy routes")
	_check(is_equal_approx(map.base_x(0), 140.0), "player base x loaded")
	_check(is_equal_approx(map.base_x(1), 1460.0), "enemy base x loaded")
	_check(map.terrain_rows.size() == 45, "terrain has 45 rows")
	_check(String(map.terrain_rows[0]).length() == 80, "terrain has 80 columns")
	_check(map.terrain_defs.has_char("g") and map.terrain_defs.has_char("s"), "terrain definitions loaded")
	_check(map.spawns.has(map.spawn("north")), "spawn point loaded")
	_check(map.bases.size() == 2, "two bases loaded")
	var roundtrip := MapData.new()
	roundtrip.apply_dict(map.to_dict())
	_check(roundtrip.errors.is_empty(), "terrain JSON roundtrip validates")
	var broken_dict: Dictionary = map.to_dict()
	var broken_rows: Array = broken_dict["terrain"]["rows"].duplicate()
	broken_rows[5] = "!" + String(broken_rows[5]).substr(1)
	broken_dict["terrain"]["rows"] = broken_rows
	var broken := MapData.new()
	broken.apply_dict(broken_dict)
	_check(not broken.errors.is_empty(), "terrain validation catches invalid characters")


func _test_palette_lru() -> void:
	var palette := preload("res://view/map_palette.gd")
	palette.clear_cache()
	for i in range(12):
		palette.texture({"id": "lru_%d" % i, "terrain_rows": [".".repeat(4)]})
	_check(palette._cache.size() <= palette.MAX_CACHE_ENTRIES, "MapPalette LRU caps texture cache size")
	palette.clear_cache()


func _test_sim_map_geometry() -> void:
	var data := GameData.new()
	_check(data.load_all(), "GameData loads graph maps")
	_check(data.get_map_count() >= 2, "campaign references multiple maps")
	var level := _load_json("res://data/levels/level_01.json")
	var sim := BattleSim.new(1, 20, 1, level, true, {"unlocked_guilds": ["iron"]}, data)
	_check(sim.map_data.id == "greyhaven_crossroads", "sim loads the level map")
	_check(is_equal_approx(sim.map_data.base_x(0), 140.0), "sim uses player base")
	_check(is_equal_approx(sim.map_data.base_x(1), 1460.0), "sim uses enemy base")
	_check(sim.player_spawns.size() == 2, "sim has two player routes")
	var snapshot := sim.get_snapshot()
	_check((snapshot.get("map", {}).get("terrain_rows", []) as Array).size() == 45, "snapshot carries terrain")
	_check(snapshot.get("routes", []).size() == 2, "snapshot carries routes")
	_check(is_equal_approx(float(snapshot.get("world_width", 0.0)), 1600.0), "snapshot world width")
	sim.queue_guild_action("iron")
	sim.tick()
	sim.queue_spawn(BattleSim.PLAYER, "north", "swordsman")
	sim.tick()
	_check(sim.units.size() == 1, "unit spawns on terrain map")
	if sim.units.size() > 0:
		var unit: SimUnit = sim.units[0]
		_check(unit.route_id == "north", "unit remembers spawn route")
		_check(unit.nav_path.size() >= 1, "unit receives a route path")
		_check(unit.pos != sim.map_data.base_pos(BattleSim.PLAYER), "unit spawns at its route point")
		for i in range(40):
			sim.tick()
		_check(unit.pos != sim.map_data.spawn_pos("north"), "unit moves toward its rally")


func _test_selection_groups() -> void:
	var hud := BattleHUD.new()
	hud.size = Vector2(640, 360)
	root.add_child(hud)
	hud.snapshot = {
		"units": [
			{"id": 1, "team": 0, "pos": [300.0, 300.0], "x": 300.0, "y": 300.0, "hp": 100.0, "max_hp": 200.0, "def_id": "swordsman", "name": "剑士", "guild": "iron", "guild_name": "铁誓", "role": "vanguard", "attack_type": "melee", "armor_type": "heavy", "state": "advance", "edge_id": "p_jn"},
			{"id": 2, "team": 0, "pos": [350.0, 300.0], "x": 350.0, "y": 300.0, "hp": 50.0, "max_hp": 85.0, "def_id": "archer", "name": "弓手", "guild": "verdant", "guild_name": "绿荫", "role": "ranged", "attack_type": "ranged", "armor_type": "light", "state": "attack", "edge_id": "p_jn"},
			{"id": 3, "team": 0, "pos": [360.0, 320.0], "x": 360.0, "y": 320.0, "hp": 70.0, "max_hp": 85.0, "def_id": "archer", "name": "弓手", "guild": "verdant", "guild_name": "绿荫", "role": "ranged", "attack_type": "ranged", "armor_type": "light", "state": "engage", "edge_id": "p_js"},
		],
		"catalog": [],
		"routes": [],
		"finished": false,
	}
	hud.set_selection([1, 2, 3])
	_check(hud._selected_units().size() == 3, "selection panel finds selected units")
	var factions := hud.selection_groups(0)
	_check(factions.size() == 2, "selection groups by faction/guild")
	var ranged := hud.selection_groups(1)
	_check(ranged.size() == 2 and int(ranged[0]["count"]) == 2, "selection groups by attack type")
	var armor := hud.selection_groups(2)
	_check(armor.size() == 2, "selection groups by armor type")
	var classes := hud.selection_groups(3)
	_check(classes.size() == 2, "selection groups by class")
	var picked: Array = []
	hud.selection_changed.connect(func(ids: Array) -> void: picked.append(ids))
	hud.selection_tab = 0
	hud.set_selection([1, 2, 3])
	hud.selection_row_buttons[0].emit_signal("pressed")
	_check(picked.size() == 1 and picked[0].size() == 2, "clicking a group emits its unit ids")
	hud.selection_tab = 2
	hud.queue_free()


func _test_map_editor_scene() -> void:
	var editor: Node = load("res://main/map_editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	_check(editor.map != null, "map editor loads a terrain map")
	_check(editor.map_paths.size() >= 2, "map editor lists map files")
	_check(not editor.levels.is_empty(), "map editor finds levels referencing the map")
	var spawn_ids_before: Array = []
	for spawn in editor.map.spawns:
		spawn_ids_before.append(String(spawn.get("id", "")))
	editor._validate_map()
	_check(editor.validation_errors.is_empty(), "map editor validates current map")
	var spawn_ids_after: Array = []
	for spawn in editor.map.spawns:
		spawn_ids_after.append(String(spawn.get("id", "")))
	_check(spawn_ids_before == spawn_ids_after, "map validation does not rewrite spawn ids")
	editor._set_cell(Vector2i(10, 10), "s")
	editor._validate_map()
	_check(editor.validation_errors.is_empty(), "painted terrain validates")
	var test_path := "user://m8_editor_save_test.json"
	editor.map.source_path = test_path
	editor._save_map()
	_check(FileAccess.file_exists(test_path), "map editor saves terrain JSON")
	var saved := MapData.load_file(test_path, editor.terrain_defs)
	_check(saved.errors.is_empty(), "saved terrain map reloads and validates")
	_check(saved.terrain_char_at_world(Vector2(210, 210)) == "s", "saved terrain keeps painted cell")
	var saved_ids: Array = []
	for spawn in saved.spawns:
		saved_ids.append(String(spawn.get("id", "")))
	_check(saved_ids == spawn_ids_before, "map save preserves curated spawn ids/order")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(test_path))
	editor.queue_free()
	await process_frame


func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}
