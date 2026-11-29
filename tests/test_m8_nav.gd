extends SceneTree

var failures := 0
const NavScript := preload("res://sim/map_nav.gd")


func _initialize() -> void:
	_test_astar_around_wall()
	_test_one_cell_bridge()
	_test_snap_and_terrain()
	if failures == 0:
		print("M8 NAV TESTS PASS")
		quit(0)
	else:
		printerr("M8 NAV TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _fixture(wall_cols: Array, bridge_rows: Array = []) -> MapData:
	var rows: Array = []
	for y in range(20):
		var row := ""
		for x in range(40):
			var ch := "g"
			if x == 0 or y == 0 or x == 39 or y == 19:
				ch = "#"
			if x in wall_cols and not bridge_rows.has(y):
				ch = "~"
			if x == 20 and bridge_rows.has(y):
				ch = "b"
			row += ch
		rows.append(row)
	var source := {
		"version": 3,
		"id": "nav_fixture",
		"name_cn": "导航测试",
		"world": {"width": 800.0, "height": 400.0, "cell": 20.0},
		"terrain": {"rows": rows},
		"bases": [
			{"id": "p_base", "team": 0, "pos": [40, 200], "radius": 30},
			{"id": "e_base", "team": 1, "pos": [760, 200], "radius": 30},
		],
		"spawns": [
			{"id": "north", "team": 0, "base": "p_base", "pos": [80, 200], "rally": [160, 200]},
			{"id": "enemy_north", "team": 1, "base": "e_base", "pos": [720, 200], "rally": [640, 200]},
		],
	}
	var map := MapData.new()
	map.apply_dict(source)
	return map


func _test_astar_around_wall() -> void:
	var map := _fixture([20], [9])
	_check(map.errors.is_empty(), "nav fixture validates")
	var nav = NavScript.new(map, map.terrain_defs)
	var path: PackedVector2Array = nav.find_path(Vector2(80, 200), Vector2(720, 200), 6.0)
	_check(not path.is_empty(), "path exists through a wall opening")
	var crossed := false
	for point in path:
		_check(map.is_walkable_world(point), "path point stays walkable")
	var path_len := nav.path_length(path)
	var steps := maxi(1, int(ceil(path_len / 5.0)))
	for i in range(steps + 1):
		var point: Vector2 = nav.sample_path(path, path_len * float(i) / float(steps))
		if absf(point.x - 400.0) < 45.0:
			crossed = true
	_check(crossed, "path goes through the wall opening")
	_check(absf(nav.sample_path(path, 0.0).x - 80.0) < 3.0, "path starts near the requested point")


func _test_one_cell_bridge() -> void:
	var map := _fixture([20], [10])
	var nav = NavScript.new(map, map.terrain_defs)
	var path: PackedVector2Array = nav.find_path(Vector2(80, 200), Vector2(720, 200), 6.0)
	_check(not path.is_empty(), "one-cell bridge is traversable")
	var bridge_points := 0
	var path_len := nav.path_length(path)
	var steps := maxi(1, int(ceil(path_len / 5.0)))
	for i in range(steps + 1):
		var point: Vector2 = nav.sample_path(path, path_len * float(i) / float(steps))
		if map.terrain_char_at_world(point) == "b":
			bridge_points += 1
	_check(bridge_points >= 1, "path crosses the bridge tile")


func _test_snap_and_terrain() -> void:
	var map := _fixture([20], [9])
	var nav = NavScript.new(map, map.terrain_defs)
	var snapped: Vector2 = nav.snap_to_walkable(Vector2(410, 40), 6.0)
	_check(map.is_walkable_world(snapped), "blocked target snaps to walkable ground")
	_check(nav.terrain_char_at(Vector2(405, 40)) == "~", "water terrain is reported")
	_check(nav.speed_mult_at(Vector2(80, 200)) == 1.0, "grass does not slow movement")
