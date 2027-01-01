extends SceneTree

var failures := 0
const Layout := preload("res://sim/formation_layout.gd")


func _initialize() -> void:
	_test_auto_front_and_back()
	_test_custom_can_break_first_row()
	_test_narrow_and_wide()
	_test_no_front_exception()
	_test_asymmetric_one_sided_obstacle()
	_test_corridor_hysteresis_no_oscillation()
	_test_true_narrow_bridge_single_file()
	if failures == 0:
		print("M8 FORMATION TESTS PASS")
		quit(0)
	else:
		printerr("M8 FORMATION TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _member(id: int, attack: String, armor: String, attack_range: float, rank: int = 0) -> Dictionary:
	return {
		"id": str(id),
		"attack_type": attack,
		"armor_type": armor,
		"range": attack_range,
		"body_width": 12.0,
		"body_height": 18.0,
		"station_rank": rank,
	}


func _by_id(slots: Array) -> Dictionary:
	var result := {}
	for slot in slots:
		result[String(slot.get("id", ""))] = slot
	return result


func _test_auto_front_and_back() -> void:
	var members: Array = [
		_member(1, "melee", "heavy", 24.0, 0),
		_member(2, "melee", "heavy", 26.0, 1),
		_member(3, "melee", "light", 22.0, 3),
		_member(4, "melee", "light", 28.0, 2),
		_member(5, "ranged", "light", 170.0, 4),
		_member(6, "ranged", "light", 150.0, 6),
		_member(7, "siege", "light", 220.0, 5),
		_member(8, "ranged", "light", 150.0, 7),
		_member(9, "ranged", "light", 170.0, 8),
		_member(10, "ranged", "light", 150.0, 9),
	]
	var slots := Layout.layout(members, 4, "auto", {}, 16.0, 24.0)
	_check(slots.size() == members.size(), "all units receive formation slots")
	var by_id := _by_id(slots)
	_check(int(by_id["1"]["row"]) == 0, "heavy melee is in the first row")
	_check(int(by_id["2"]["row"]) == 0, "second heavy melee is in the first row")
	var first_row_back := false
	for id in ["5", "6", "7", "8", "9", "10"]:
		if int(by_id[id]["row"]) == 0:
			first_row_back = true
	_check(not first_row_back, "auto first row never contains back-line units")
	var siege_row := int(by_id["7"]["row"])
	var archer_row := int(by_id["5"]["row"])
	var short_row := int(by_id["6"]["row"])
	_check(siege_row >= archer_row and archer_row >= short_row, "longer range sits farther back")
	_check(int(by_id["3"]["row"]) >= int(by_id["1"]["row"]), "light melee sits behind heavy melee")


func _test_custom_can_break_first_row() -> void:
	var members: Array = [
		_member(1, "ranged", "light", 170.0, 0),
		_member(2, "melee", "heavy", 24.0, 1),
	]
	var ranks := {"1": 0, "2": 1}
	var slots := Layout.layout(members, 2, "custom", ranks, 16.0, 24.0)
	var by_id := _by_id(slots)
	_check(int(by_id["1"]["row"]) == 0, "custom ordering can put ranged in the first row")
	_check(int(by_id["2"]["row"]) == 0, "custom ordering keeps both units in row zero when it fits")


func _test_narrow_and_wide() -> void:
	var members: Array = []
	for i in range(10):
		members.append(_member(i + 1, "melee" if i < 4 else "ranged", "heavy" if i < 4 else "light", 24.0 if i < 4 else 150.0, i))
	var narrow := Layout.target_frontage(10, 20.0, 16.0, 4.0, 8, 24.0)
	var wide := Layout.target_frontage(10, 300.0, 16.0, 4.0, 8, 24.0)
	_check(narrow == 1, "one-cell corridor narrows formation to one column")
	_check(wide >= 3, "open ground expands formation")
	var narrow_slots := Layout.layout(members, narrow, "auto", {}, 16.0, 24.0)
	var narrow_rows := {}
	for slot in narrow_slots:
		narrow_rows[int(slot.get("row", 0))] = true
	_check(narrow_rows.size() == 10, "narrow formation becomes a single-file column")


func _test_no_front_exception() -> void:
	var members: Array = [
		_member(1, "ranged", "light", 170.0, 0),
		_member(2, "ranged", "light", 150.0, 1),
	]
	var slots := Layout.layout(members, 2, "auto", {}, 16.0, 24.0)
	var by_id := _by_id(slots)
	_check(int(by_id["1"]["row"]) == 0, "all-ranged group may start on the first row")


func _make_sim_with_rows(rows: Array) -> BattleSim:
	var map_dict := {
		"version": 3,
		"id": "test_corridor_map",
		"name": "Test Corridor",
		"name_cn": "测试走廊",
		"world_width": float(String(rows[0]).length()) * 20.0,
		"world_height": float(rows.size()) * 20.0,
		"cell_size": 20.0,
		"terrain": {"rows": rows},
		"bases": [
			{"id": "p_base", "team": 0, "pos": [60.0, 120.0], "radius": 24.0, "name_cn": "友方"},
			{"id": "e_base", "team": 1, "pos": [float(String(rows[0]).length() - 3) * 20.0, 120.0], "radius": 24.0, "name_cn": "敌方"},
		],
		"spawns": [
			{"id": "north", "team": 0, "base": "p_base", "pos": [100.0, 120.0], "rally": [140.0, 120.0], "has_rally": true, "name_cn": "北线"},
			{"id": "enemy_north", "team": 1, "base": "e_base", "pos": [float(String(rows[0]).length() - 5) * 20.0, 120.0], "rally": [float(String(rows[0]).length() - 7) * 20.0, 120.0], "has_rally": true, "name_cn": "敌线"},
		],
		"props": [],
	}
	var gd := GameData.new()
	gd.load_all()
	var md := MapData.new()
	md.set_terrain_defs(gd.terrain_defs)
	md.apply_dict(map_dict)
	var sim := BattleSim.new(1, 20, 1, {"name_cn": "编队测试", "mode": "defense", "waves": []}, false, {}, gd)
	sim.map_data = md
	sim.map_nav = MapNav.new(md, gd.terrain_defs)
	sim.world_width = md.world_width
	sim.world_height = md.world_height
	sim._init_routes()
	return sim


func _test_asymmetric_one_sided_obstacle() -> void:
	# Rows 0..1 water, rows 2..11 open stone road (10 cells = 200px wide).
	var cols := 32
	var rows: Array = []
	for y in range(12):
		if y <= 1:
			rows.append("~".repeat(cols))
		else:
			rows.append(".".repeat(cols))
	var sim := _make_sim_with_rows(rows)
	var edge_pos := Vector2(200.0, 52.0) # close to water bank on north side, wide open to south
	var span: Dictionary = sim.map_nav.corridor_span_at(edge_pos, Vector2.RIGHT, 120.0)
	_check(float(span["left"]) < 25.0 and float(span["right"]) > 90.0 and float(span["total"]) > 100.0, "corridor_span_at measures asymmetric clearance accurately (%s)" % str(span))
	_check(sim.map_nav.corridor_width_at(edge_pos) < 40.0, "legacy corridor_width_at would under-report one-sided road")

	var ids: Array = []
	for i in range(5):
		sim._spawn_unit(BattleSim.PLAYER, "north", "swordsman")
		var u: SimUnit = sim.units[sim.units.size() - 1]
		u.set_position(Vector2(140.0, 54.0 + float(i) * 14.0))
		ids.append(u.id)
	sim.squad_controller.apply_move_squad(ids, Vector2(460.0, 54.0))
	sim.squad_controller.update_squads(0.1)
	var sq = sim.squad_controller.states.values()[0]
	_check(sq.cols >= 2, "squad walking beside one-sided water stays multi-column (cols=%d)" % sq.cols)
	var all_walkable := true
	for u in sim.units:
		if u.alive and not sim.map_nav.is_circle_walkable(u.slot_world, 4.0):
			all_walkable = false
	_check(all_walkable, "shifted formation slots remain strictly walkable away from water")


func _test_corridor_hysteresis_no_oscillation() -> void:
	# Road with an alternating 3-cell / 4-cell obstacle notch along the top edge.
	var cols := 40
	var rows: Array = []
	for y in range(10):
		var line := ""
		for x in range(cols):
			if y == 0 or y == 9:
				line += "~"
			elif y == 1 and ((x >= 10 and x <= 12) or (x >= 18 and x <= 20) or (x >= 26 and x <= 28)):
				line += "~"
			else:
				line += "."
		rows.append(line)
	var sim := _make_sim_with_rows(rows)
	var ids: Array = []
	for i in range(6):
		sim._spawn_unit(BattleSim.PLAYER, "north", "swordsman")
		var u: SimUnit = sim.units[sim.units.size() - 1]
		u.set_position(Vector2(100.0, 60.0 + float(i % 2) * 18.0))
		ids.append(u.id)
	sim.squad_controller.apply_move_squad(ids, Vector2(680.0, 90.0))
	var sq = sim.squad_controller.states.values()[0]
	var last_cols: int = sq.cols
	var changes := 0
	for _t in range(200): # 10.0 seconds at 20Hz
		sim.tick()
		if not sim.squad_controller.states.is_empty():
			var cur_cols: int = sim.squad_controller.states.values()[0].cols
			if cur_cols != last_cols:
				changes += 1
				last_cols = cur_cols
	_check(changes <= 2, "corridor hysteresis avoids rapid column oscillation over 10s (changes=%d)" % changes)


func _test_true_narrow_bridge_single_file() -> void:
	var cols := 30
	var rows: Array = []
	for y in range(9):
		if y == 4:
			rows.append(".".repeat(10) + "b".repeat(10) + ".".repeat(10))
		else:
			rows.append(".".repeat(10) + "~".repeat(10) + ".".repeat(10))
	var sim := _make_sim_with_rows(rows)
	var ids: Array = []
	for i in range(4):
		sim._spawn_unit(BattleSim.PLAYER, "north", "swordsman")
		var u: SimUnit = sim.units[sim.units.size() - 1]
		u.set_position(Vector2(160.0, 90.0))
		ids.append(u.id)
	sim.squad_controller.apply_move_squad(ids, Vector2(440.0, 90.0))
	for _i in range(40):
		sim.tick()
	var sq = sim.squad_controller.states.values()[0]
	_check(sq.cols == 1, "true 1-cell narrow bridge converges formation to single file (cols=%d)" % sq.cols)
