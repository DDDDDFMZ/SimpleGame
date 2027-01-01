extends SceneTree

const MapRendererScript := preload("res://view/map_renderer.gd")

var failures := 0


func _initialize() -> void:
	await _test_fifo_recruit_queue()
	await _test_sort_mode_persistence_and_catalog_order()
	await _test_pull_up_mapping_and_mutex()
	await _test_sim_runner_clamp()
	await _test_water_shader_and_profiles()
	await _test_non_blocking_props_no_stuck()
	if failures == 0:
		print("V1.3-A+ TESTS PASS")
		quit(0)
	else:
		printerr("V1.3-A+ TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _test_fifo_recruit_queue() -> void:
	var gd := GameData.new()
	gd.load_all()
	var sim := BattleSim.new(1, 20, 1, {"name_cn": "队列测试", "mode": "defense", "waves": [], "starting_gold": 40.0, "stipend": 0.0}, true, {"origin_id": "iron_veteran"}, gd)
	var base_units := sim.units.size()

	# Enqueue 3 swordsmen (30 gold each) with 40 gold: first spawns immediately, 2 stay queued waiting for gold
	sim.queue_recruit_batch("north", "swordsman", 3)
	sim.tick()
	_check(sim.units.size() == base_units + 1, "first queued swordsman spawns immediately when ready")
	_check(sim.recruit_queue.size() == 2, "remaining 2 stay in FIFO queue")
	var st_cd: Dictionary = sim.economy.recruit_queue_head_status()
	_check(String(st_cd["status"]) == "cooldown", "head status reports cooldown after spawn (%s)" % str(st_cd))

	# Wait out cooldown without enough gold -> status switches to gold
	for _i in range(45):
		sim.tick()
	var st_gold: Dictionary = sim.economy.recruit_queue_head_status()
	_check(String(st_gold["status"]) == "gold" and int(st_gold["need_gold"]) > 0, "head status reports gold deficit (%s)" % str(st_gold))
	_check(sim.units.size() == base_units + 1, "queue does not spend or spawn without gold")

	# Add gold -> second spawns
	sim.gold = 35.0
	sim.tick()
	_check(sim.units.size() == base_units + 2 and sim.recruit_queue.size() == 1, "adding gold releases next FIFO unit")

	# Reject locked unit from entering queue
	sim.queue_recruit_batch("north", "catapult", 1)
	_check(sim.recruit_queue.size() == 1, "locked unit rejected from queue")
	sim.tick()
	_check(sim.recruit_queue.size() == 1, "locked unit did not enter queue after tick")

	# Cancel single item & clamp max queue size to 8
	sim.queue_cancel_recruit(0)
	sim.tick()
	_check(sim.recruit_queue.is_empty(), "single cancel removes item")

	sim.gold = 0.0
	sim.queue_recruit_batch("north", "swordsman", 12)
	sim.tick()
	_check(sim.recruit_queue.size() == BattleSim.RECRUIT_QUEUE_MAX, "queue clamps at max 8")

	# Clear queue
	sim.queue_clear_recruit()
	sim.tick()
	_check(sim.recruit_queue.is_empty(), "clear removes all queued items")

	# Pop full blocking status (clear cooldown so pop check is tested directly)
	sim.spawn_cd["north"].clear()
	sim.gold = 500.0
	sim.pop_max = sim.get_pop_used()
	sim.queue_recruit_batch("north", "swordsman", 1)
	sim.tick()
	var st_pop: Dictionary = sim.economy.recruit_queue_head_status()
	_check(String(st_pop["status"]) == "pop" and int(st_pop["need_pop"]) == 1, "head status reports pop full (%s)" % str(st_pop))


func _test_sort_mode_persistence_and_catalog_order() -> void:
	var path := "user://test_v13ap_settings.json"
	var corrupt := "user://test_v13ap_corrupt"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var svc: Node = load("res://autoload/settings_service.gd").new()
	svc.configure_paths(path, corrupt)
	root.add_child(svc)
	svc.configure_paths(path, corrupt)
	svc.load_settings()

	_check(svc.get_recruit_sort_mode() == "guild", "default recruit_sort_mode is guild")
	svc.set_recruit_sort_mode("invalid_xyz")
	_check(svc.get_recruit_sort_mode() == "guild", "invalid recruit_sort_mode falls back to guild")
	svc.set_recruit_sort_mode("cost")

	var reloaded: Node = load("res://autoload/settings_service.gd").new()
	reloaded.configure_paths(path, corrupt)
	root.add_child(reloaded)
	reloaded.configure_paths(path, corrupt)
	reloaded.load_settings()
	_check(reloaded.get_recruit_sort_mode() == "cost", "recruit_sort_mode persists across reload")

	var sample := [
		{"id": "knight", "guild": "iron", "tier": 2, "armor_type": "heavy", "attack_type": "melee", "cost": 70},
		{"id": "archer", "guild": "verdant", "tier": 0, "armor_type": "light", "attack_type": "ranged", "cost": 40},
		{"id": "swordsman", "guild": "iron", "tier": 0, "armor_type": "heavy", "attack_type": "melee", "cost": 30},
		{"id": "catapult", "guild": "arcane", "tier": 2, "armor_type": "light", "attack_type": "siege", "cost": 85},
	]
	var by_guild := BattleHUD.sort_catalog(sample, "guild")
	_check(String(by_guild[0]["id"]) == "swordsman" and String(by_guild[1]["id"]) == "knight" and String(by_guild[2]["id"]) == "archer" and String(by_guild[3]["id"]) == "catapult", "guild sort orders iron->verdant->arcane by tier")
	var by_armor := BattleHUD.sort_catalog(sample, "armor")
	_check(String(by_armor[0]["armor_type"]) == "light" and String(by_armor[2]["armor_type"]) == "heavy", "armor sort orders light->heavy")
	var by_attack := BattleHUD.sort_catalog(sample, "attack")
	_check(String(by_attack[0]["attack_type"]) == "melee" and String(by_attack[2]["attack_type"]) == "ranged" and String(by_attack[3]["attack_type"]) == "siege", "attack sort orders melee->ranged->siege")
	var by_cost := BattleHUD.sort_catalog(sample, "cost")
	_check(int(by_cost[0]["cost"]) == 30 and int(by_cost[3]["cost"]) == 85, "cost sort orders ascending")

	reloaded.queue_free()
	svc.queue_free()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await process_frame


func _test_pull_up_mapping_and_mutex() -> void:
	# Pure Y hit-test mapping (100px..190px -> 5 rungs of 18px each)
	_check(BattleHUD.pull_up_count_from_y(191.0, 100.0, 190.0, 5) == 0, "y below bottom edge cancels")
	_check(BattleHUD.pull_up_count_from_y(190.0, 100.0, 190.0, 5) == 1, "y on bottom edge maps to x1")
	_check(BattleHUD.pull_up_count_from_y(181.0, 100.0, 190.0, 5) == 1, "y center of rung 1 maps to x1")
	_check(BattleHUD.pull_up_count_from_y(163.0, 100.0, 190.0, 5) == 2, "y center of rung 2 maps to x2")
	_check(BattleHUD.pull_up_count_from_y(145.0, 100.0, 190.0, 5) == 3, "y center of rung 3 maps to x3")
	_check(BattleHUD.pull_up_count_from_y(127.0, 100.0, 190.0, 5) == 4, "y center of rung 4 maps to x4")
	_check(BattleHUD.pull_up_count_from_y(109.0, 100.0, 190.0, 5) == 5, "y center of rung 5 maps to x5")
	_check(BattleHUD.pull_up_count_from_y(100.0, 100.0, 190.0, 5) == 5, "y on top edge maps to x5")
	_check(BattleHUD.pull_up_count_from_y(40.0, 100.0, 190.0, 5) == 5, "y above top edge clamps to x5")

	var hud := BattleHUD.new()
	root.add_child(hud)
	await process_frame
	hud.update_snapshot({
		"gold": 100, "pop_used": 0, "pop_max": 8, "base_hp": [20, 20], "base_hp_max": 20,
		"catalog": [{"id": "swordsman", "name": "剑士", "cost": 30, "pop": 1, "unlocked": true, "guild": "iron", "tier": 0, "attack_type": "melee", "armor_type": "heavy"}],
		"routes": [{"id": "north", "name": "北线", "used": 0, "rally": {}}],
		"cooldowns": {"north": {}},
	}, 0)
	await process_frame
	var card0: Dictionary = hud.displayed_catalog()[0]
	var btn_rect: Rect2 = (hud.card_buttons[0] as Button).get_global_rect()
	var batch_events: Array = []
	hud.spawn_batch_requested.connect(func(id: String, cnt: int) -> void: batch_events.append([id, cnt]))

	# 1. Start near TOP edge vs BOTTOM edge of card button -> exact WYSIWYG match with every rung rect
	var start_top := Vector2(btn_rect.get_center().x, btn_rect.position.y + 3.0)
	var start_bot := Vector2(btn_rect.get_center().x, btn_rect.end.y - 3.0)
	for start_label in [["top", start_top], ["bottom", start_bot]]:
		var lbl: String = start_label[0]
		var sp: Vector2 = start_label[1]
		hud._begin_card_press(0, card0, sp, false, -1)
		# Trigger pull-up activation above button
		hud._update_card_drag(0, card0, Vector2(sp.x, btn_rect.position.y - 4.0))
		_check(hud._card_pull_active and hud._pull_preview_panel.visible, "pull-up opens from %s edge" % lbl)
		var all_match := true
		for n in range(1, 6):
			var rrect := hud.get_pull_rung_global_rect(n)
			var target := rrect.get_center()
			hud._update_card_drag(0, card0, target)
			if hud._card_pull_count != n:
				all_match = false
				printerr("  mismatch (%s): target rung %d at y=%.1f gave %d" % [lbl, n, target.y, hud._card_pull_count])
		_check(all_match, "pull-up matches exact rendered rung rects from %s start" % lbl)
		hud._end_card_press(0, btn_rect.get_center()) # cancel inside button

	_check(batch_events.is_empty(), "releasing inside button cancels without emitting batch")

	# 2. Verify no missing-glyph U+25B8 ("▸") in pull preview labels
	var glyph_bad := hud._pull_header_lbl.text.contains("▸")
	for rl_item in hud._pull_rung_labels:
		if (rl_item as Label).text.contains("▸"):
			glyph_bad = true
	_check(not glyph_bad, "pull preview contains no missing-glyph U+25B8 character")

	# 3. 200x micro-drag inside rung 3 must cause 0 size changes and 0 visual updates
	hud._begin_card_press(0, card0, start_bot, false, -1)
	hud._update_card_drag(0, card0, Vector2(start_bot.x, btn_rect.position.y - 4.0))
	var r3 := hud.get_pull_rung_global_rect(3)
	hud._update_card_drag(0, card0, r3.get_center())
	var fixed_size: Vector2 = hud._pull_preview_panel.size
	var updates_before: int = hud._pull_visual_updates
	var size_stable := true
	for k in range(200):
		var jitter_y := r3.position.y + 2.0 + fmod(float(k) * 0.13, maxf(1.0, r3.size.y - 4.0))
		hud._update_card_drag(0, card0, Vector2(r3.get_center().x + float((k % 5) - 2), jitter_y))
		if hud._pull_preview_panel.size != fixed_size:
			size_stable = false
	_check(size_stable, "pull preview panel size stays constant during 200 micro-drags")
	_check(hud._pull_visual_updates == updates_before, "200 micro-drags inside x3 trigger 0 redundant visual updates (delta=%d)" % (hud._pull_visual_updates - updates_before))

	# Pull-up stays mutually exclusive with long-press tooltip and emits x3 on release
	hud._process(0.5)
	_check(not hud._card_long_shown, "pull-up stays mutually exclusive with long-press tooltip")
	hud._end_card_press(0, r3.get_center())
	_check(batch_events.size() == 1 and int(batch_events[0][1]) == 3, "releasing pull-up at rung 3 emits batch x3")

	# 4. Stationary long-press opens tooltip and suppresses pull-up
	hud._begin_card_press(0, card0, btn_rect.get_center(), false, -1)
	hud._process(0.4)
	_check(hud._card_long_shown and hud._tooltip_panel.visible, "stationary 0.4s long-press opens tooltip")
	hud._update_card_drag(0, card0, Vector2(btn_rect.get_center().x, btn_rect.position.y - 40.0))
	_check(not hud._card_pull_active, "long-press prevents subsequent pull-up activation")
	hud._end_card_press(0, Vector2(btn_rect.get_center().x, btn_rect.position.y - 40.0))
	_check(batch_events.size() == 1, "long-press release emits no batch spawn")

	hud.queue_free()
	await process_frame


func _test_sim_runner_clamp() -> void:
	var gd := GameData.new()
	gd.load_all()
	var sim := BattleSim.new(1, 20, 1, {"name_cn": "卡顿钳制测试", "mode": "defense", "waves": [], "starting_gold": 0.0, "stipend": 0.0}, true, {"origin_id": "iron_veteran"}, gd)
	var runner := SimRunner.new()
	runner.setup(sim)
	var emitted := [0]
	runner.ticked.connect(func(_snap: Dictionary) -> void: emitted[0] += 1)
	runner._physics_process(5.0)
	var step := 1.0 / SimRunner.TICK_HZ
	_check(emitted[0] == SimRunner.MAX_STEPS_PER_FRAME, "5s stall runs at most MAX_STEPS_PER_FRAME ticks (got %d)" % emitted[0])
	_check(runner._accumulator <= step + 0.0001, "accumulator does not retain stall backlog (got %.4f)" % runner._accumulator)
	runner._physics_process(0.0)
	_check(emitted[0] == SimRunner.MAX_STEPS_PER_FRAME, "no catch-up avalanche ticks after stall")
	runner.free()


func _test_water_shader_and_profiles() -> void:
	var gd := GameData.new()
	gd.load_all()
	var mr := MapRendererScript.new()
	root.add_child(mr)
	await process_frame
	_check(mr._water_mat != null and mr._water_mat.shader != null, "water_surface.gdshader compiles and loads")

	for profile in ["harbor_dusk", "ash_afternoon", "mist_dusk", "storm_gorge", "night_raid", "altar_storm", "night_mist"]:
		mr.apply_water_profile(profile)
		var expected: String = "altar_storm" if String(profile) == "night_mist" else String(profile)
		_check(mr.get_water_profile() == expected, "water profile applied: %s -> %s" % [profile, expected])

	var tdefs: Array = gd.terrain_defs.defs.values()
	var water_map := {
		"id": "wtest",
		"cell_size": 20.0,
		"terrain_rows": [
			"~~~~~~",
			"~~..~~",
			"~~bb~~",
			"~~~~~~",
		],
		"terrain_defs": tdefs,
		"atmosphere": "storm_gorge",
	}
	mr.load_map(water_map)
	_check(mr.water_overlay.visible and mr._water_meta_tex != null and mr._water_sdf_tex != null, "water map enables WaterSurfaceOverlay and bakes meta+SDF textures")
	_check(MapRendererScript._get_seamless_noise_tex() != null, "seamless noise texture generated cleanly")
	mr._process(0.1)

	# Verify shape detection on real campaign maps
	var gh_rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/greyhaven_road.json"))["terrain"]["rows"]
	var gh_info: Dictionary = MapRendererScript.classify_water_components(gh_rows)
	_check(int(gh_info["river_count"]) == 1 and int(gh_info["pond_count"]) == 0, "greyhaven_road bridges merge into 1 river (got %s)" % str([gh_info["river_count"], gh_info["pond_count"]]))
	if not (gh_info["components"] as Array).is_empty():
		var fd: Vector2 = ((gh_info["components"] as Array)[0] as Dictionary).get("flow_dir", Vector2.ZERO)
		_check(absf(fd.y) > 0.9, "greyhaven_road river detected as vertical flow (%s)" % str(fd))

	var lc_rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/ledger_causeway.json"))["terrain"]["rows"]
	var lc_info: Dictionary = MapRendererScript.classify_water_components(lc_rows)
	_check(int(lc_info["river_count"]) == 1 and int(lc_info["pond_count"]) == 3, "ledger_causeway classifies 1 river + 3 ponds (got %s)" % str([lc_info["river_count"], lc_info["pond_count"]]))

	var oa_rows: Array = JSON.parse_string(FileAccess.get_file_as_string("res://data/maps/outer_altar_ruin.json"))["terrain"]["rows"]
	var oa_info: Dictionary = MapRendererScript.classify_water_components(oa_rows)
	_check(int(oa_info["river_count"]) >= 1 and int(oa_info["pond_count"]) >= 1, "outer_altar_ruin separates bridged river and ponds (got %s)" % str([oa_info["river_count"], oa_info["pond_count"]]))

	var dry_map := {
		"id": "dtest",
		"cell_size": 20.0,
		"terrain_rows": [
			"......",
			"......",
		],
		"terrain_defs": tdefs,
		"atmosphere": "ash_afternoon",
	}
	mr.load_map(dry_map)
	_check(not mr.water_overlay.visible and mr._water_meta_tex == null and mr._water_sdf_tex == null, "dry map hides WaterSurfaceOverlay cleanly")

	mr.clear_map()
	mr.queue_free()
	MapRendererScript.clear_cache()
	await process_frame


func _test_non_blocking_props_no_stuck() -> void:
	var gd := GameData.new()
	gd.load_all()
	var lvl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/level_05.json"))
	lvl["waves"] = []
	var sim := BattleSim.new(1, 20, 1, lvl, false, {}, gd)

	# Locate outer_altar_core (blocking: false) and spawn an enemy directly on its right side heading left.
	var altar_pos := Vector2.ZERO
	for prop in sim.map_data.props:
		if String(prop.get("id", "")) == "outer_altar_core":
			altar_pos = prop.get("pos", Vector2.ZERO)
			break
	_check(altar_pos != Vector2.ZERO, "outer_altar_core found in level_05 map")
	sim._spawn_unit(BattleSim.ENEMY, "enemy_mid", "swordsman")
	var e: SimUnit = sim.units[sim.units.size() - 1]
	e.set_position(altar_pos + Vector2(36.0, 0.0))
	_check(not sim.squad_controller._position_blocked(e, altar_pos), "non-blocking altar does not block unit movement")
	var start_x: float = e.pos.x
	for _i in range(60): # 3.0s
		sim.tick()
	_check(e.pos.x < start_x - 80.0 and e.stuck_time < 0.2, "enemy walks cleanly across non-blocking altar without stalling (dx=%.1f stuck=%.2f)" % [e.pos.x - start_x, e.stuck_time])

	# Verify blocking rock prop on ledger_causeway still blocks collision.
	var lc_lvl: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://data/levels/level_04.json"))
	lc_lvl["waves"] = []
	var sim_lc := BattleSim.new(1, 20, 1, lc_lvl, false, {}, gd)
	var rock_pos := Vector2.ZERO
	for prop in sim_lc.map_data.props:
		if bool(prop.get("blocking", false)):
			rock_pos = prop.get("pos", Vector2.ZERO)
			break
	if rock_pos != Vector2.ZERO:
		sim_lc._spawn_unit(BattleSim.PLAYER, 0, "swordsman")
		var p: SimUnit = sim_lc.units[sim_lc.units.size() - 1]
		_check(sim_lc.squad_controller._position_blocked(p, rock_pos), "blocking rock prop remains solid")
