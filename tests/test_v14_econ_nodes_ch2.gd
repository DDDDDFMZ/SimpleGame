extends SceneTree

const TMP_SAVE := "user://test_v14_save.json"
const TMP_BKP := "user://test_v14_backups"
const TMP_CORRUPT := "user://test_v14_corrupt"
const TMP_SETTINGS := "user://test_v14_settings.json"
const TMP_SETTINGS_CORRUPT := "user://test_v14_settings_corrupt"
const TMP_MAP := "user://test_v14_editor_map.json"

var failures := 0
var data: GameData


func _initialize() -> void:
	var save_svc: Node = root.get_node_or_null("SaveService")
	var set_svc: Node = root.get_node_or_null("SettingsService")
	var gs: Node = root.get_node_or_null("GameState")
	var old_save := String(save_svc.save_path) if save_svc != null else ""
	var old_bkp := String(save_svc.backup_dir) if save_svc != null else ""
	var old_corrupt := String(save_svc.corrupt_dir) if save_svc != null else ""
	var old_set := String(set_svc.settings_path) if set_svc != null else ""
	var old_set_corrupt := String(set_svc.corrupt_dir) if set_svc != null else ""
	var old_origin_chosen := bool(gs.origin_chosen) if gs != null else true
	if save_svc != null:
		save_svc.configure_paths(TMP_SAVE, TMP_BKP, TMP_CORRUPT)
	if set_svc != null:
		set_svc.configure_paths(TMP_SETTINGS, TMP_SETTINGS_CORRUPT)
	if gs != null:
		gs.origin_chosen = true

	data = GameData.new()
	_check(data.load_all() and data.errors.is_empty(), "GameData loads all Ch1+Ch2 data cleanly")

	_test_ch2_maps_and_tidal_shoal()
	_test_econ_nodes_four_kinds()
	_test_ch2_beasts_passives()
	_test_push_beats_turtle_on_econ_maps()
	await _test_map_editor_econ_mode()
	await _test_level_select_chapter2_switch()

	if gs != null:
		gs.origin_chosen = old_origin_chosen
	if save_svc != null:
		save_svc.configure_paths(old_save, old_bkp, old_corrupt)
	if set_svc != null:
		set_svc.configure_paths(old_set, old_set_corrupt)
	for p in [TMP_SAVE, TMP_SETTINGS, TMP_MAP]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	if failures == 0:
		print("V1.4 ECON NODES & CH2 TESTS PASS")
		quit(0)
	else:
		printerr("V1.4 ECON NODES & CH2 TESTS FAIL: %d" % failures)
		quit(1)


func _test_ch2_maps_and_tidal_shoal() -> void:
	for mp in [
		"res://data/maps/ch2_star_shoal.json",
		"res://data/maps/ch2_salt_ferry.json",
		"res://data/maps/ch2_drowned_furnace.json",
	]:
		var md := MapData.load_file(mp, data.terrain_defs)
		_check(md.errors.is_empty(), "Ch2 map valid: " + mp.get_file())
		_check(not md.econ_nodes().is_empty(), "Ch2 map has econ_nodes: " + mp.get_file())
		_check(not md.tidal_shoal_cells().is_empty(), "Ch2 map has tidal_shoal cells: " + mp.get_file())
		# Round-trip preserves econ_nodes & 't'
		var rt := MapData.new()
		rt.set_terrain_defs(data.terrain_defs)
		rt.apply_dict(md.to_dict())
		_check(rt.errors.is_empty() and rt.econ_nodes().size() == md.econ_nodes().size(), "round-trip preserves econ_nodes: " + mp.get_file())
		# Ensure permanent non-tidal connectivity at high tide
		var nav := MapNav.new(md, data.terrain_defs)
		for cell in md.tidal_shoal_cells():
			md.set_dynamic_blocked(cell, true)
		nav.rebuild_dynamic()
		var p_high := nav.find_path(md.base_pos(0), md.base_pos(1), 6.0)
		_check(p_high.size() >= 2, "main path stays navigable during high tide: " + mp.get_file())


func _test_econ_nodes_four_kinds() -> void:
	# 1) Star lighthouse + Salt warehouse on 2-1
	var lvl1: Dictionary = data.chapter2_level_defs.get("res://data/levels/level_ch2_01.json", {})
	var sim := BattleSim.new(42, 22, 1, lvl1, true, {"origin_id": "iron_veteran", "unlocked_guilds": ["iron", "verdant", "arcane"]}, data)
	sim.waves.clear()
	sim.wave_count = 0
	var base_stipend: float = sim.economy.effective_stipend()
	var base_sword_cost := int(sim.economy.effective_def("swordsman").get("cost", 0))
	sim._spawn_unit(BattleSim.PLAYER, "north", "swordsman")
	var u_north: SimUnit = sim.units[sim.units.size() - 1]
	u_north.set_position(Vector2(580.0, 280.0))
	u_north.hold_position = true
	u_north.explicit_hold = true
	sim._spawn_unit(BattleSim.PLAYER, "south", "swordsman")
	var u_south: SimUnit = sim.units[sim.units.size() - 1]
	u_south.set_position(Vector2(620.0, 610.0))
	u_south.hold_position = true
	u_south.explicit_hold = true
	# Place concealed enemy inside lighthouse reveal radius (100px away: outside capture, inside reveal)
	sim._spawn_unit(BattleSim.ENEMY, "enemy_north", "red_ambusher")
	var amb: SimUnit = sim.units[sim.units.size() - 1]
	amb.set_position(Vector2(680.0, 280.0))
	amb.hold_position = true
	amb.explicit_hold = true
	amb.concealed = true
	for _i in range(90):
		sim.tick()
	_check(sim.economy.effective_stipend() >= base_stipend + 1.3, "captured star_lighthouse boosts stipend (+1.4/s)")
	_check(not amb.concealed, "captured star_lighthouse reveals enemies within 180px")
	var disc_cost := int(sim.economy.effective_def("swordsman").get("cost", 0))
	_check(disc_cost < base_sword_cost, "captured salt_warehouse discounts recruit cost (%d < %d)" % [disc_cost, base_sword_cost])
	var gold_before_payout := sim.gold
	for _i in range(460):
		sim.tick()
	_check(sim.gold > gold_before_payout + 40.0, "salt_warehouse pays periodic gold bonus")

	# 2) Dynamic tidal shoal high-tide displacement
	var shoal_cells := sim.map_data.tidal_shoal_cells()
	_check(not shoal_cells.is_empty(), "tidal shoal cells exist")
	var tc := shoal_cells[int(shoal_cells.size() / 2)]
	var tpos := sim.map_data.cell_center(tc)
	u_north.set_position(tpos)
	sim.map_features.set_tide_high(true)
	_check(sim.map_data.is_dynamic_blocked(tc), "high tide marks tidal_shoal cell dynamic_blocked")
	_check(not sim.map_data.is_dynamic_blocked(sim.map_data.world_to_cell(u_north.pos)), "high tide displaces unit off flooded shoal")
	sim.map_features.set_tide_high(false)
	_check(not sim.map_data.is_dynamic_blocked(tc), "low tide clears dynamic_blocked")

	# 3) Tide caravan arrival & raid ambush on 2-2
	var lvl2: Dictionary = data.chapter2_level_defs.get("res://data/levels/level_ch2_02.json", {})
	var sim2 := BattleSim.new(77, 22, 1, lvl2, true, {"origin_id": "iron_veteran", "unlocked_guilds": ["iron"]}, data)
	sim2.waves.clear()
	sim2.wave_count = 0
	var fame_before := sim2.fame
	var gold_start := sim2.econ_bonus_gold
	var cv_node: Dictionary = {}
	for n in sim2.map_features.nodes:
		if String(n["kind"]) == "tide_caravan":
			cv_node = n
			break
	_check(not cv_node.is_empty(), "2-2 contains tide_caravan node")
	if not cv_node.is_empty():
		sim2.map_features._spawn_caravan(cv_node)
		var cv: Dictionary = cv_node["active_caravan"]
		cv["pos"] = Vector2(142.0, 450.0)
		cv["wp_index"] = (cv["waypoints"] as Array).size() - 1
		sim2.map_features._update_caravan_node(cv_node, 0.5)
		_check(sim2.fame == fame_before + 1 and sim2.econ_bonus_gold >= gold_start + 80.0, "caravan arrival grants +80g and +1 fame")
		# Raid ambush test
		sim2.map_features._spawn_caravan(cv_node)
		var units_before := sim2.units.size()
		(cv_node["active_caravan"] as Dictionary)["hp"] = 0.0
		sim2.map_features._update_caravan_node(cv_node, 0.1)
		_check(sim2.units.size() >= units_before + 2, "raided caravan spawns 2 ambush raiders")

	# 4) Soul furnace destruction on 2-3
	var lvl3: Dictionary = data.chapter2_level_defs.get("res://data/levels/level_ch2_03.json", {})
	var sim3 := BattleSim.new(99, 22, 1, lvl3, true, {"origin_id": "iron_veteran", "unlocked_guilds": ["iron"]}, data)
	sim3.waves.clear()
	sim3.wave_count = 0
	var f_unit: SimUnit = null
	for u in sim3.units:
		if u.linked_econ_node_id == "ruin_soul_furnace":
			f_unit = u
			break
	_check(f_unit != null, "2-3 spawns soul_furnace linked structure unit")
	if f_unit != null:
		var fg_before := sim3.gold
		var ff_before := sim3.fame
		sim3.combat_system.apply_damage(f_unit, 9999.0, BattleSim.PLAYER, -1)
		_check(sim3.gold - fg_before >= 90.0 and sim3.gold - fg_before <= 92.0 and sim3.fame == ff_before + 1, "destroying soul_furnace rewards +90g (+bounty) and +1 fame once (dg=%.1f df=%d)" % [sim3.gold - fg_before, sim3.fame - ff_before])


func _test_ch2_beasts_passives() -> void:
	var lvl1: Dictionary = data.chapter2_level_defs.get("res://data/levels/level_ch2_01.json", {})
	var sim := BattleSim.new(12, 22, 1, lvl1, false, {"origin_id": "iron_veteran", "unlocked_guilds": ["iron", "verdant", "arcane"]}, data)
	sim.waves.clear()
	sim.wave_count = 0
	# Soul wolf backline priority + bonus
	sim._spawn_unit(BattleSim.ENEMY, "enemy_north", "soul_wolf")
	var wolf: SimUnit = sim.units[sim.units.size() - 1]
	wolf.set_position(Vector2(500.0, 280.0))
	sim._spawn_unit(BattleSim.PLAYER, "north", "swordsman")
	var sw: SimUnit = sim.units[sim.units.size() - 1]
	sw.set_position(Vector2(515.0, 280.0))
	sim._spawn_unit(BattleSim.PLAYER, "north", "archer")
	var ar: SimUnit = sim.units[sim.units.size() - 1]
	ar.set_position(Vector2(560.0, 280.0))
	sim.spatial_grid.rebuild(sim.units)
	var picked: SimUnit = sim.combat_system.find_target(wolf)
	_check(picked != null and picked.id == ar.id, "soul_wolf prioritizes backline ranged target")
	var m_ar: float = sim.combat_system.damage_multiplier(wolf, wolf.attack_type, wolf.passive, ar)
	var m_sw: float = sim.combat_system.damage_multiplier(wolf, wolf.attack_type, wolf.passive, sw)
	_check(m_ar > m_sw * 1.3, "soul_wolf deals bonus pounce damage to backline")

	# Mud troll regeneration faster on swamp/tidal shoal
	sim._spawn_unit(BattleSim.ENEMY, "enemy_north", "mud_troll")
	var troll: SimUnit = sim.units[sim.units.size() - 1]
	troll.hp = 100.0
	troll.set_position(Vector2(480.0, 280.0)) # road
	sim.combat_system.update_special_unit(troll, 1.0)
	var road_heal := troll.hp - 100.0
	troll.hp = 100.0
	var sc := sim.map_data.tidal_shoal_cells()[0]
	troll.set_position(sim.map_data.cell_center(sc))
	sim.combat_system.update_special_unit(troll, 1.0)
	var shoal_heal := troll.hp - 100.0
	_check(road_heal >= 7.0 and shoal_heal > road_heal * 1.5, "mud_troll regens faster on tidal_shoal/swamp (%.1f vs %.1f)" % [shoal_heal, road_heal])

	# Sunken drowned death frost burst + slow
	sim._spawn_unit(BattleSim.ENEMY, "enemy_north", "sunken_drowned")
	var dr: SimUnit = sim.units[sim.units.size() - 1]
	dr.set_position(Vector2(540.0, 320.0))
	sw.set_position(Vector2(555.0, 320.0))
	sw.hp = 200.0
	sim.spatial_grid.rebuild(sim.units)
	sim.combat_system.apply_damage(dr, 999.0, BattleSim.PLAYER, sw.id)
	_check(sw.hp < 200.0 and not sw.modifiers.is_empty(), "sunken_drowned death burst damages and slows nearby player unit")


func _test_push_beats_turtle_on_econ_maps() -> void:
	for level_path in ["res://data/levels/level_ch2_01.json", "res://data/levels/level_ch2_02.json"]:
		var lvl: Dictionary = data.chapter2_level_defs.get(level_path, {})
		var sim_turtle := BattleSim.new(101, 22, 1, lvl, true, {"origin_id": "iron_veteran", "unlocked_guilds": ["iron"]}, data)
		var sim_push := BattleSim.new(101, 22, 1, lvl, true, {"origin_id": "iron_veteran", "unlocked_guilds": ["iron"]}, data)
		sim_turtle.waves.clear()
		sim_turtle.wave_count = 0
		sim_push.waves.clear()
		sim_push.wave_count = 0
		# Place 2 units on turtle (stay at base) vs push (claim strongpoints / escort caravan)
		sim_turtle._spawn_unit(BattleSim.PLAYER, "north", "swordsman")
		(sim_turtle.units[sim_turtle.units.size() - 1] as SimUnit).set_position(Vector2(220.0, 450.0))
		(sim_turtle.units[sim_turtle.units.size() - 1] as SimUnit).hold_position = true
		(sim_turtle.units[sim_turtle.units.size() - 1] as SimUnit).explicit_hold = true

		sim_push._spawn_unit(BattleSim.PLAYER, "north", "swordsman")
		var pu1: SimUnit = sim_push.units[sim_push.units.size() - 1]
		pu1.hold_position = true
		pu1.explicit_hold = true
		sim_push._spawn_unit(BattleSim.PLAYER, "south", "swordsman")
		var pu2: SimUnit = sim_push.units[sim_push.units.size() - 1]
		pu2.hold_position = true
		pu2.explicit_hold = true
		if level_path.ends_with("01.json"):
			pu1.set_position(Vector2(580.0, 280.0))
			pu2.set_position(Vector2(620.0, 610.0))
		else:
			pu1.set_position(Vector2(760.0, 270.0))
			pu2.set_position(Vector2(640.0, 650.0))
		for _i in range(900):
			sim_turtle.tick()
			sim_push.tick()
		_check(sim_push.econ_bonus_gold > sim_turtle.econ_bonus_gold + 40.0, "pushing econ nodes beats turtling on %s (push=%.1f vs turtle=%.1f)" % [level_path.get_file(), sim_push.econ_bonus_gold, sim_turtle.econ_bonus_gold])


func _test_map_editor_econ_mode() -> void:
	var editor: Control = load("res://main/map_editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	editor.set_edit_mode(editor.EditMode.ECON_NODE)
	var before: int = editor.econ_node_count()
	editor.place_econ_node("star_lighthouse", Vector2(520.0, 320.0))
	_check(editor.econ_node_count() == before + 1, "MapEditor ECON_NODE mode places star_lighthouse")
	editor.adjust_selected_econ_radius(20.0)
	var sel: Dictionary = editor._selected_econ_node()
	_check(is_equal_approx(float(sel.get("radius", 0.0)), 84.0), "MapEditor adjusts econ node radius to 84")
	var saved_dict: Dictionary = editor.map.to_dict()
	var reloaded := MapData.new()
	reloaded.set_terrain_defs(data.terrain_defs)
	reloaded.apply_dict(saved_dict)
	_check(reloaded.errors.is_empty() and reloaded.econ_nodes().size() == before + 1, "MapEditor econ node survives save/reload")
	editor.remove_selected_econ_node()
	_check(editor.econ_node_count() == before, "MapEditor removes selected econ node cleanly")
	editor.queue_free()
	await process_frame


func _test_level_select_chapter2_switch() -> void:
	var sel: Control = load("res://main/level_select.tscn").instantiate()
	root.add_child(sel)
	await process_frame
	_check(sel.active_chapter == 1 and sel.contract_ids.size() == 7, "level_select defaults to Chapter 1 with 7 nodes")
	sel.set_chapter(2)
	_check(sel.active_chapter == 2 and sel.ch2_contract_ids == [101, 102, 103], "level_select switches to Chapter 2 with 3 sample nodes")
	_check(sel._node_buttons[101].visible and not sel._node_buttons[1].visible, "Chapter 2 toggle shows Ch2 nodes and hides Ch1 nodes")
	sel.queue_free()
	await process_frame


func _check(cond: bool, msg: String) -> void:
	if cond:
		print("PASS: " + msg)
	else:
		failures += 1
		printerr("FAIL: " + msg)
