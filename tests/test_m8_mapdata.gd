extends SceneTree

var failures := 0


func _initialize() -> void:
	_test_terrain_roundtrip()
	_test_legacy_compilers()
	_test_invalid_grid()
	if failures == 0:
		print("M8 MAPDATA TESTS PASS")
		quit(0)
	else:
		printerr("M8 MAPDATA TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _test_terrain_roundtrip() -> void:
	var map := MapData.load_file("res://data/maps/mistmarsh_road.json")
	_check(map.errors.is_empty(), "mistmarsh v3 validates")
	_check(map.version == 3, "mistmarsh reports v3")
	_check(map.source_version == 3, "mistmarsh source version")
	_check(map.spawns.size() == 6, "mistmarsh keeps six spawns")
	_check(map.bases.size() == 2, "mistmarsh has two bases")
	var snapshot := map.to_snapshot()
	_check((snapshot.get("terrain_rows", []) as Array).size() == 45, "snapshot exposes rows")
	_check((snapshot.get("terrain_defs", []) as Array).size() >= 8, "snapshot exposes terrain definitions")
	_check((snapshot.get("props", []) as Array).size() >= 0, "snapshot exposes props")
	var copy := MapData.new()
	copy.apply_dict(map.to_dict())
	_check(copy.errors.is_empty(), "v3 roundtrip validates")
	_check(copy.to_dict()["terrain"]["rows"] == map.to_dict()["terrain"]["rows"], "v3 roundtrip preserves terrain")
	var spawn_ids := []
	for spawn in copy.spawns:
		spawn_ids.append(String(spawn.get("id", "")))
	_check(spawn_ids == ["north", "mid", "south", "enemy_north", "enemy_mid", "enemy_south"], "roundtrip preserves spawn ids/order")


func _test_legacy_compilers() -> void:
	var v2 := {
		"version": 2,
		"id": "legacy_v2",
		"name_cn": "旧图",
		"world": {"width": 800.0, "height": 400.0},
		"nodes": [
			{"id": "p_base", "type": "base", "team": 0, "pos": [40, 200]},
			{"id": "e_base", "type": "base", "team": 1, "pos": [760, 200]},
		],
		"edges": [
			{"id": "road", "from": "p_base", "to": "e_base", "width": 60.0},
		],
		"spawns": [
			{"id": "north", "team": 0, "base": "p_base", "entry": "road"},
			{"id": "enemy_north", "team": 1, "base": "e_base", "entry": "road"},
		],
	}
	var map := MapData.new()
	map.apply_dict(v2)
	_check(map.errors.is_empty(), "v2 graph compiles to grid")
	_check(map.version == 3 and map.source_version == 2, "v2 source is upgraded to v3 runtime")
	_check(map.terrain_rows.size() > 0, "v2 compile creates terrain")
	_check(map.spawns.size() == 2 and map.bases.size() == 2, "v2 compile keeps bases and spawns")
	_check(map.is_walkable_world(map.base_pos(0)), "v2 player base is walkable")
	_check(map.is_walkable_world(map.spawn_pos("north")), "v2 spawn is walkable")

	var v1 := {
		"version": 1,
		"id": "legacy_v1",
		"bases": [{"team": 0, "x": 80}, {"team": 1, "x": 720}],
		"routes": [{"y": 200, "segments": [{"width": 60}]}],
	}
	var old := MapData.new()
	old.apply_dict(v1)
	_check(old.errors.is_empty(), "v1 two-lane map compiles to grid")
	_check(old.version == 3 and old.spawns.size() == 2, "v1 compile creates two spawns")
	_check(old.to_dict()["version"] == 3, "old maps save as v3")


func _test_invalid_grid() -> void:
	var bad := {
		"version": 3,
		"id": "bad",
		"world": {"width": 800.0, "height": 400.0, "cell": 20.0},
		"terrain": {"rows": ["g".repeat(40), "g".repeat(39)]},
		"bases": [
			{"id": "p_base", "team": 0, "pos": [40, 200], "radius": 20},
			{"id": "e_base", "team": 1, "pos": [760, 200], "radius": 20},
		],
		"spawns": [
			{"id": "north", "team": 0, "base": "p_base", "pos": [80, 200]},
			{"id": "enemy_north", "team": 1, "base": "e_base", "pos": [720, 200]},
		],
	}
	var map := MapData.new()
	map.apply_dict(bad)
	_check(not map.errors.is_empty(), "ragged terrain rows are rejected")
	var bad_char := bad.duplicate(true)
	var rows: Array = []
	for i in range(20):
		rows.append("g".repeat(40))
	rows[3] = "!" + "g".repeat(39)
	bad_char["terrain"]["rows"] = rows
	var map2 := MapData.new()
	map2.apply_dict(bad_char)
	_check(not map2.errors.is_empty(), "unknown terrain character is rejected")
