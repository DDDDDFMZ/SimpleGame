extends SceneTree

var failures := 0

const UnitModifierScript := preload("res://sim/models/unit_modifier.gd")
const SpatialGridScript := preload("res://sim/spatial_grid.gd")
const MapNavScript := preload("res://sim/map_nav.gd")


func _initialize() -> void:
	var data := GameData.new()
	if not data.load_all():
		printerr("GameData failed to load")
		quit(1)
		return
	_test_modifiers_and_events(data)
	_test_spatial_grid(data)
	_test_v4_layered_map_and_flow(data)
	_test_multi_base(data)
	_test_snapshot_caching(data)
	_test_base_entry_no_oscillation(data)
	_test_enemy_area_checkpoints(data)
	_test_narrow_bridge_corner_crossing(data)
	await _test_hud_button_reuse()
	await _test_rmb_anchor_drag()
	if failures == 0:
		print("M9 ARCHITECTURE TESTS PASS")
		quit(0)
	else:
		printerr("M9 ARCHITECTURE TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _test_modifiers_and_events(data: GameData) -> void:
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	level["waves"] = []
	var sim := BattleSim.new(1, 20, 1, level, false, {}, data)
	sim._spawn_unit(BattleSim.PLAYER, 0, "swordsman")
	sim._spawn_unit(BattleSim.ENEMY, 0, "swordsman")
	var p: SimUnit = sim.units[0]
	var e: SimUnit = sim.units[1]
	p.set_position(Vector2(400, 450))
	e.set_position(Vector2(416, 450))
	var base_hp := e.hp
	sim.events.clear()
	sim._perform_attack(p, e)
	var base_dmg := base_hp - e.hp
	var saw_damage := false
	for ev in sim.events:
		if ev.type == "unit_damaged":
			saw_damage = true
	_check(saw_damage, "combat emits unit_damaged BattleEvent")

	# Add a conditional +50% damage modifier against heavy armor expiring in 1.0s
	p.add_modifier(UnitModifierScript.new("hero_aura", "damage_dealt", "mul", 1.5, sim.elapsed + 1.0, {"target_armor": "heavy"}))
	var hp_before := e.hp
	sim._perform_attack(p, e)
	var boosted_dmg := hp_before - e.hp
	_check(absf(boosted_dmg / maxf(0.01, base_dmg) - 1.5) < 0.02, "UnitModifier applies conditional multiplier")

	# Advance past expiry
	sim.elapsed += 2.0
	p.prune_modifiers(sim.elapsed)
	_check(p.modifiers.is_empty(), "expired UnitModifier is pruned")

	# Kill event check
	sim.events.clear()
	sim.combat_system.apply_damage(e, 9999.0, BattleSim.PLAYER, p.id)
	var saw_kill := false
	for ev in sim.events:
		if ev.type == "unit_killed":
			saw_kill = true
	_check(saw_kill, "lethal damage emits unit_killed BattleEvent")


func _test_spatial_grid(data: GameData) -> void:
	var grid := SpatialGridScript.new(64.0)
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	level["waves"] = []
	var sim := BattleSim.new(1, 20, 1, level, false, {}, data)
	sim._spawn_unit(BattleSim.PLAYER, 0, "swordsman")
	sim._spawn_unit(BattleSim.PLAYER, 0, "archer")
	sim._spawn_unit(BattleSim.ENEMY, 0, "swordsman")
	sim.units[0].set_position(Vector2(200, 200))
	sim.units[1].set_position(Vector2(240, 200))
	sim.units[2].set_position(Vector2(600, 600))
	grid.rebuild(sim.units)
	var near_allies: Array = grid.query_radius(Vector2(200, 200), 60.0, BattleSim.PLAYER)
	_check(near_allies.size() == 2, "SpatialGrid finds nearby same-team units")
	var near_enemies: Array = grid.query_radius(Vector2(200, 200), 60.0, BattleSim.ENEMY)
	_check(near_enemies.is_empty(), "SpatialGrid respects team filter")


func _test_v4_layered_map_and_flow(data: GameData) -> void:
	var ground: Array = []
	var elev: Array = []
	var cover: Array = []
	for y in range(20):
		ground.append(",".repeat(40))
		elev.append("1".repeat(10) + "r" + "0".repeat(29) if y == 10 else ("1".repeat(10) + "0".repeat(30)))
		cover.append("g".repeat(40) if y == 10 else ".".repeat(40))
	var v4 := {
		"version": 4,
		"id": "v4_test",
		"name_cn": "分层测试图",
		"world": {"width": 800.0, "height": 400.0, "cell": 20.0},
		"grid": {"ground": ground, "elevation": elev, "cover": cover},
		"splines": [
			{"id": "curved_road", "type": "road", "width": 40.0, "points": [[60, 200], [400, 240], [740, 200]]},
		],
		"regions": [
			{"id": "ambush_zone", "rect": [5, 9, 6, 3], "tags": ["ambush"]},
		],
		"bases": [
			{"id": "p_base", "team": 0, "pos": [60, 200], "radius": 24, "hp": 10, "name_cn": "营地A"},
			{"id": "p_base_2", "team": 0, "pos": [60, 320], "radius": 24, "hp": 10, "name_cn": "营地B"},
			{"id": "e_base", "team": 1, "pos": [740, 200], "radius": 24, "hp": 10, "name_cn": "敌营"},
		],
		"spawns": [
			{"id": "north", "team": 0, "base": "p_base", "pos": [100, 200], "rally": [180, 200]},
			{"id": "enemy_north", "team": 1, "base": "e_base", "pos": [700, 200], "rally": [620, 200]},
		],
	}
	var map := MapData.new()
	map.set_terrain_defs(data.terrain_defs)
	map.apply_dict(v4)
	_check(map.errors.is_empty(), "v4 layered multi-base map validates cleanly")
	_check(map.elevation_at_cell(Vector2i(5, 10)) == 1 and map.cover_at_cell(Vector2i(5, 10)) == MapData.COVER_GRASS, "elevation and cover stack without conflict")
	_check(map.is_ramp_cell(Vector2i(10, 10)), "ramp cell parsed")
	_check(not map.can_step_elevation(Vector2i(9, 5), Vector2i(10, 5)), "cliff blocks non-ramp step in v4")
	_check(map.can_step_elevation(Vector2i(9, 10), Vector2i(10, 10)), "ramp allows elevation transition")
	_check(map.ground_at_cell(Vector2i(20, 12)) == MapData.GROUND_ROAD, "spline rasterizes into ground layer")
	_check(map.region_tags_at_world(Vector2(140, 210)).has("ambush"), "region tag query works")

	var nav := MapNavScript.new(map, data.terrain_defs)
	var field: Dictionary = nav.get_flow_field("test_goal", [Vector2(60, 200)])
	var dir: Vector2 = nav.sample_flow_direction(field, Vector2(600, 210))
	_check(dir.x < -0.5, "FlowField points west toward player base")
	_check(nav.elevation_advantage(Vector2(100, 210), Vector2(500, 210)) >= 1.0, "elevation_advantage compares grid heights")


func _test_multi_base(data: GameData) -> void:
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	level["waves"] = []
	var sim := BattleSim.new(1, 10, 1, level, false, {}, data)
	# Inject a second player base to verify loss only occurs when ALL bases fall.
	var p1_max: int = int(sim.bases["p_base"].max_hp)
	var BaseStateScript := preload("res://sim/models/base_state.gd")
	sim.bases["p_base_2"] = BaseStateScript.new("p_base_2", BattleSim.PLAYER, Vector2(140, 700), 30.0, 10, "分营")
	sim.sync_base_hp()
	_check(int(sim.base_hp[BattleSim.PLAYER]) == p1_max + 10, "base_hp sums multiple bases")
	sim.bases["p_base"].take_damage(p1_max)
	sim._check_finished()
	_check(not sim.finished, "losing 1 of 2 player bases does not end game")
	sim.bases["p_base_2"].take_damage(10)
	sim._check_finished()
	_check(sim.finished and sim.winner == BattleSim.ENEMY, "losing all player bases ends game")


func _test_snapshot_caching(data: GameData) -> void:
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	level["waves"] = []
	var sim := BattleSim.new(1, 20, 1, level, true, {"origin_id": "iron_veteran"}, data)
	sim.get_snapshot()
	var builds_after_first: int = sim.snapshot_builder.catalog_builds
	sim.get_snapshot()
	_check(sim.snapshot_builder.catalog_builds == builds_after_first, "catalog snapshot is cached when clean")
	sim.economy.mark_dirty()
	sim.get_snapshot()
	_check(sim.snapshot_builder.catalog_builds == builds_after_first + 1, "catalog snapshot rebuilds when dirty")


func _test_base_entry_no_oscillation(data: GameData) -> void:
	var level: Dictionary = data.level_defs.get("res://data/levels/level_01.json", {}).duplicate(true)
	level["waves"] = []
	level["map"] = "res://data/maps/greyhaven_road.json"
	var sim := BattleSim.new(1, 20, 1, level, false, {}, data)
	var hp_before: int = int(sim.bases["p_base"].hp)
	for i in range(4):
		sim._spawn_unit(BattleSim.ENEMY, "enemy_north", "swordsman", false, false, 1)
		var u: SimUnit = sim.units[sim.units.size() - 1]
		u.set_position(Vector2(160.0, 442.0 + float(i) * 5.0))
		u.checkpoint_index = sim.map_data.spawn_checkpoints("enemy_north").size()
	for _t in range(60):
		sim.tick()
	var alive_enemies := 0
	for u in sim.units:
		if u.alive and u.team == BattleSim.ENEMY:
			alive_enemies += 1
	_check(alive_enemies == 0, "enemies at base edge all enter base without oscillating")
	_check(int(sim.bases["p_base"].hp) == hp_before - 4 * int(sim.base_damage), "all 4 edge enemies deal base damage")


func _test_enemy_area_checkpoints(data: GameData) -> void:
	# Greyhaven 2-route separation
	var g_level: Dictionary = {
		"mode": "defense",
		"base_hp": 20,
		"waves": [],
		"available_guilds": ["iron"],
		"map": "res://data/maps/greyhaven_road.json",
	}
	var gsim := BattleSim.new(1, 20, 1, g_level, false, {}, data)
	gsim._spawn_unit(BattleSim.ENEMY, "enemy_north", "swordsman", false, false, 1)
	gsim._spawn_unit(BattleSim.ENEMY, "enemy_south", "swordsman", false, false, 1)
	var gn: SimUnit = gsim.units[0]
	var gs: SimUnit = gsim.units[1]
	var gn_min_y: float = gn.pos.y
	var gs_max_y: float = gs.pos.y
	for _t in range(900):
		gsim.tick()
		if gn.alive:
			gn_min_y = minf(gn_min_y, gn.pos.y)
		if gs.alive:
			gs_max_y = maxf(gs_max_y, gs.pos.y)
		if not gn.alive and not gs.alive:
			break
	_check(gn_min_y < 360.0, "greyhaven enemy_north routes through north lane (min_y=%.1f)" % gn_min_y)
	_check(gs_max_y > 540.0, "greyhaven enemy_south routes through south lane (max_y=%.1f)" % gs_max_y)
	_check(not gn.alive and not gs.alive, "greyhaven north & south enemies both reach player base")

	# Mistmarsh 3-route separation
	var m_level: Dictionary = {
		"mode": "defense",
		"base_hp": 20,
		"waves": [],
		"available_guilds": ["iron"],
		"map": "res://data/maps/mistmarsh_road.json",
	}
	var msim := BattleSim.new(1, 20, 1, m_level, false, {}, data)
	msim._spawn_unit(BattleSim.ENEMY, "enemy_north", "swordsman", false, false, 1)
	msim._spawn_unit(BattleSim.ENEMY, "enemy_mid", "swordsman", false, false, 1)
	msim._spawn_unit(BattleSim.ENEMY, "enemy_south", "swordsman", false, false, 1)
	var mn: SimUnit = msim.units[0]
	var mm: SimUnit = msim.units[1]
	var ms: SimUnit = msim.units[2]
	var mn_min_y: float = mn.pos.y
	var ms_max_y: float = ms.pos.y
	var mm_min_y: float = mm.pos.y
	var mm_max_y: float = mm.pos.y
	for _t in range(900):
		msim.tick()
		if mn.alive:
			mn_min_y = minf(mn_min_y, mn.pos.y)
		if mm.alive:
			mm_min_y = minf(mm_min_y, mm.pos.y)
			mm_max_y = maxf(mm_max_y, mm.pos.y)
		if ms.alive:
			ms_max_y = maxf(ms_max_y, ms.pos.y)
		if not mn.alive and not mm.alive and not ms.alive:
			break
	_check(mn_min_y < 360.0, "mistmarsh enemy_north routes through north lane (min_y=%.1f)" % mn_min_y)
	_check(ms_max_y > 540.0, "mistmarsh enemy_south routes through south lane (max_y=%.1f)" % ms_max_y)
	_check(mm_min_y >= 390.0 and mm_max_y <= 510.0, "mistmarsh enemy_mid stays in middle lane (%.1f..%.1f)" % [mm_min_y, mm_max_y])
	_check(not mn.alive and not mm.alive and not ms.alive, "mistmarsh all 3 lane enemies reach player base")

	# Anti-backtrack: unit placed near base with checkpoint_index=0 skips ahead and moves west
	var absim := BattleSim.new(1, 20, 1, g_level, false, {}, data)
	absim._spawn_unit(BattleSim.ENEMY, "enemy_north", "swordsman", false, false, 1)
	var abu: SimUnit = absim.units[0]
	abu.set_position(Vector2(300.0, 450.0))
	abu.checkpoint_index = 0
	var start_x: float = abu.pos.x
	for _t in range(5):
		absim.tick()
	_check(abu.checkpoint_index > 0, "anti-backtrack skips passed checkpoints")
	_check(abu.pos.x < start_x, "unit past checkpoints continues west toward base")


func _test_hud_button_reuse() -> void:
	var hud := BattleHUD.new()
	hud.size = Vector2(640, 360)
	root.add_child(hud)
	var snap := {
		"catalog": [{"id": "swordsman", "name": "剑士", "cost": 30, "pop": 1, "unlocked": true}],
		"cooldowns": {"north": {}},
		"routes": [{"id": "north", "name": "北路", "used": 0, "rally": {}}],
		"guilds": [
			{"id": "iron", "name": "铁誓会", "tier": 0, "max_tier": 3, "next_cost": 55, "next_cap": 3, "rank_gate": 0, "favor_level": 1, "favor": 10, "t3_bonus_text_cn": "生命+10%"},
			{"id": "verdant", "name": "绿荫", "tier": 0, "max_tier": 3, "next_cost": 34, "next_cap": 1, "rank_gate": 0, "favor_level": 1, "favor": 5, "t3_bonus_text_cn": "伤害+10%"},
		],
		"charter": {
			"patron_name": "王冠",
			"rank": 1,
			"used": 0,
			"slots": 1,
			"units": [{"id": "crown_guard", "name": "王冠卫", "cost": 40, "pop": 1, "used": 0, "max": 1, "unlocked": true}],
		},
		"units": [
			{"id": 1, "team": 0, "pos": [300.0, 450.0], "hp": 100.0, "max_hp": 100.0, "def_id": "swordsman", "name": "剑士", "guild": "iron", "guild_name": "铁誓", "attack_type": "melee", "armor_type": "heavy"},
		],
		"finished": false,
		"mode": "defense",
		"rep_rank": 0,
		"max_rank": 3,
		"promo_cost": 40,
		"promo_kills": 1,
		"world_width": 1600.0,
		"world_height": 900.0,
		"map": {"edges": [], "nodes": []},
	}
	hud.update_snapshot(snap, 0)
	hud.toggle_panel()
	var guild_btn_before: Button = hud.guild_buttons[0]
	var clicked_guilds: Array = []
	hud.guild_action_requested.connect(func(gid: String) -> void: clicked_guilds.append(gid))
	for i in range(20):
		snap["gold"] = 50 + i
		hud.update_snapshot(snap, 0)
	_check(hud.guild_buttons[0] == guild_btn_before, "company guild button instance survives 20 refreshes")
	hud.guild_buttons[0].emit_signal("pressed")
	_check(clicked_guilds == ["iron"], "reused guild button emits correct guild_id")
	hud.close_panel()

	hud.toggle_charter()
	var charter_btn_before: Button = hud._charter_buttons[0]
	for _i in range(10):
		hud.update_snapshot(snap, 0)
	_check(hud._charter_buttons[0] == charter_btn_before, "charter button instance survives repeated refreshes")
	hud.close_charter()

	hud.set_selection([1])
	var sel_btn_before: Button = hud.selection_row_buttons[0]
	for _i in range(10):
		hud.update_snapshot(snap, 0)
	_check(hud.selection_row_buttons[0] == sel_btn_before, "selection group button instance survives repeated refreshes")
	hud.queue_free()
	await process_frame


func _test_rmb_anchor_drag() -> void:
	var scene: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	await process_frame
	scene.runner.paused = true
	scene.camera.set_zoom_level(1.0)
	scene.camera.jump_to(Vector2(800.0, 450.0))
	scene.follow_camera = true
	var hud: BattleHUD = scene.get_node("HUD/Root")
	var right_clicks: Array = []
	var pan_events: Array = []
	hud.world_right_click.connect(func(pos: Vector2, shift: bool) -> void: right_clicks.append([pos, shift]))
	hud.world_pan_dragged.connect(func(delta: Vector2) -> void: pan_events.append(delta))

	# Drag >= 5px pans camera and does NOT fire world_right_click
	var r_press := InputEventMouseButton.new()
	r_press.button_index = MOUSE_BUTTON_RIGHT
	r_press.pressed = true
	r_press.position = Vector2(300.0, 180.0)
	hud.world_input_layer.gui_input.emit(r_press)
	var r_move := InputEventMouseMotion.new()
	r_move.position = Vector2(320.0, 190.0)
	hud.world_input_layer.gui_input.emit(r_move)
	var r_rel := InputEventMouseButton.new()
	r_rel.button_index = MOUSE_BUTTON_RIGHT
	r_rel.pressed = false
	r_rel.position = Vector2(320.0, 190.0)
	hud.world_input_layer.gui_input.emit(r_rel)
	_check(scene.camera.camera_pos().distance_to(Vector2(780.0, 440.0)) < 0.5, "RMB drag pans camera 1:1 immediately")
	_check(not scene.follow_camera, "RMB drag disables camera follow")
	_check(right_clicks.is_empty(), "RMB drag does not emit world_right_click")

	# Short press (< 5px) does NOT pan and DOES fire world_right_click
	var cam_before: Vector2 = scene.camera.camera_pos()
	var s_press := InputEventMouseButton.new()
	s_press.button_index = MOUSE_BUTTON_RIGHT
	s_press.pressed = true
	s_press.shift_pressed = true
	s_press.position = Vector2(300.0, 180.0)
	hud.world_input_layer.gui_input.emit(s_press)
	var s_move := InputEventMouseMotion.new()
	s_move.position = Vector2(301.0, 180.0)
	hud.world_input_layer.gui_input.emit(s_move)
	var s_rel := InputEventMouseButton.new()
	s_rel.button_index = MOUSE_BUTTON_RIGHT
	s_rel.pressed = false
	s_rel.position = Vector2(301.0, 180.0)
	hud.world_input_layer.gui_input.emit(s_rel)
	_check(scene.camera.camera_pos().distance_to(cam_before) < 0.1, "RMB short press does not pan camera")
	_check(right_clicks.size() == 1 and bool(right_clicks[0][1]), "RMB short press emits world_right_click with shift")

	# Minimap RMB stays isolated from world anchor drag
	var pan_before: int = pan_events.size()
	var mm_orders: Array = []
	hud.minimap_order.connect(func(wp: Vector2, shift: bool) -> void: mm_orders.append([wp, shift]))
	var mm_r := InputEventMouseButton.new()
	mm_r.button_index = MOUSE_BUTTON_RIGHT
	mm_r.pressed = true
	mm_r.position = Vector2(80.0, 40.0)
	hud.minimap_widget._gui_input(mm_r)
	_check(mm_orders.size() == 1, "minimap RMB still emits minimap_order")
	_check(pan_events.size() == pan_before, "minimap RMB does not trigger world pan drag")

	scene.queue_free()
	await process_frame


func _test_narrow_bridge_corner_crossing(data: GameData) -> void:
	var level := {
		"name": "Bridge Corner Test",
		"map": "res://data/maps/ledger_causeway.json",
		"available_guilds": ["iron", "verdant", "arcane"],
		"waves": [],
	}
	var sim := BattleSim.new(109, 20, 1, level, false, {}, data)
	var enemy_specs := [
		["swordsman", "enemy_bridge_main", Vector2(845.0, 319.2)],
		["swordsman", "enemy_bridge_main", Vector2(850.0, 330.0)],
		["knight", "enemy_bridge_main", Vector2(845.0, 281.0)],
		["swordsman", "enemy_ridge_flank", Vector2(845.0, 155.5)],
	]
	var enemies: Array = []
	for spec in enemy_specs:
		sim._spawn_unit(BattleSim.ENEMY, String(spec[1]), String(spec[0]), false, false, 0, true)
		var e: SimUnit = sim.units[sim.units.size() - 1]
		e.set_position(spec[2])
		e.checkpoint_index = 1
		enemies.append(e)

	# Keep enemies out of combat with player squad by using a separate sim for player crossings
	for _i in range(260):
		sim.tick()
	var stuck_enemies := 0
	for idx in range(enemies.size()):
		var e: SimUnit = enemies[idx]
		if e.alive and e.pos.x >= 720.0:
			stuck_enemies += 1
			printerr("DEBUG stuck enemy #%d route=%s pos=%s stuck=%.2f" % [idx, e.route_id, str(e.pos), e.stuck_time])
	_check(stuck_enemies == 0, "all 4 bridge-corner enemies cross narrow bridges cleanly")

	var psim := BattleSim.new(110, 20, 1, level, false, {}, data)
	var squad_defs := ["swordsman", "royal_knight", "archer", "catapult"]
	var squad_ids: Array = []
	var squad_units: Array = []
	for i in range(squad_defs.size()):
		psim._spawn_unit(BattleSim.PLAYER, "north_bridge", String(squad_defs[i]), false, false, 0, true)
		var u: SimUnit = psim.units[psim.units.size() - 1]
		u.set_position(Vector2(690.0 - float(i) * 18.0, 300.0 + float((i % 2) * 14 - 7)))
		squad_ids.append(u.id)
		squad_units.append(u)
	psim.queue_move_squad(squad_ids, Vector2(1050.0, 300.0))

	psim._spawn_unit(BattleSim.PLAYER, "north_bridge", "royal_knight", false, false, 0, true)
	var wide_knight: SimUnit = psim.units[psim.units.size() - 1]
	wide_knight.set_position(Vector2(720.0, 150.0))
	psim.queue_move_squad([wide_knight.id], Vector2(900.0, 150.0))

	for _i in range(360):
		psim.tick()
	var stuck_squad := 0
	for u in squad_units:
		if u.pos.x <= 880.0:
			stuck_squad += 1
			printerr("DEBUG stuck squad %s pos=%s stuck=%.2f" % [u.def_id, str(u.pos), u.stuck_time])
	_check(stuck_squad == 0, "player squad (incl. royal_knight & catapult) crosses 2-cell bridge cleanly")
	_check(wide_knight.pos.x > 860.0, "wide royal_knight crosses 1-cell north bridge cleanly (x=%.1f)" % wide_knight.pos.x)
