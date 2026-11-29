extends SceneTree

var failures := 0
const Layout := preload("res://sim/formation_layout.gd")


func _initialize() -> void:
	_test_auto_front_and_back()
	_test_custom_can_break_first_row()
	_test_narrow_and_wide()
	_test_no_front_exception()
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
