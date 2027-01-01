extends SceneTree

const AppThemeScript := preload("res://ui/theme/app_theme.gd")

var failures := 0


func _initialize() -> void:
	await _test_unified_assets()
	await _test_battle_hud_no_overlap_640x360()
	await _test_level_select_and_expedition()
	await _test_map_editor_features()
	if failures == 0:
		print("UI POLISH & EDITOR TESTS PASS")
		quit(0)
	else:
		printerr("UI POLISH & EDITOR TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _test_unified_assets() -> void:
	AppThemeScript.clear_cache()
	for i in range(20):
		var ic := AppThemeScript.make_hud_icon(i)
		_check(ic != null and ic.region == Rect2(float(i) * 16.0, 0.0, 16.0, 16.0), "hud icon %d atlas region valid" % i)
	for m in range(6):
		var mk := AppThemeScript.make_campaign_marker(m)
		_check(mk != null and mk.region == Rect2(float(m) * 32.0, 0.0, 32.0, 32.0), "campaign marker %d atlas region valid" % m)


func _test_battle_hud_no_overlap_640x360() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	var set_svc: Node = root.get_node_or_null("SettingsService")
	var old_set_path := String(set_svc.settings_path) if set_svc != null else ""
	var old_set_corrupt := String(set_svc.corrupt_dir) if set_svc != null else ""
	if set_svc != null:
		set_svc.configure_paths("user://test_ui_polish_settings.json", "user://test_ui_polish_set_corrupt")
		set_svc.load_settings()
	var old_contract := int(gs.selected_contract) if gs != null else 1
	var old_endless := bool(gs.endless_mode) if gs != null else false
	var old_tut := bool(gs.tutorial_seen) if gs != null else false
	if gs != null:
		gs.selected_contract = 6
		gs.endless_mode = false
		gs.tutorial_seen = false

	root.size = Vector2i(640, 360)
	var battle: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(battle)
	await process_frame
	await process_frame
	var hud: BattleHUD = battle.get_node("HUD/Root")
	hud.relayout()
	await process_frame

	# Push a long wave message + long locked requirement card text + docked tutorial + story cue + queue + selection
	var snap: Dictionary = battle.sim.get_snapshot()
	snap["message"] = "码头混战开打！拖框编队调防两巷，善用暂停、战术指令与裁撤轮换！"
	var cat: Array = snap.get("catalog", [])
	for c in cat:
		c["unlocked"] = false
		c["requirement"] = "协会未开放"
	snap["recruit_queue"] = [
		{"id": 1, "def_id": "swordsman", "name": "剑士", "route_id": "north", "cost": 30, "pop": 1},
		{"id": 2, "def_id": "archer", "name": "弓手", "route_id": "north", "cost": 40, "pop": 1},
	]
	snap["recruit_queue_status"] = {"status": "gold", "wait_sec": 0.0, "need_gold": 12, "need_pop": 0, "count": 2, "max": 8}
	var select_ids: Array = []
	for u in snap.get("units", []):
		if int(u.get("team", 1)) == 0:
			select_ids.append(int(u.get("id", -1)))
			break
	hud.set_selection(select_ids)
	hud.update_snapshot(snap, 0)
	hud.show_story_cue("旧友酒保", "黑市混混堵在盐仓巷口，正好演练战术令与裁撤轮换！", 5.0)
	if hud.tutorial_overlay != null and hud.tutorial_overlay.is_active():
		hud.tutorial_overlay.step_animation(hud.tutorial_overlay.POPUP_HOLD_S + hud.tutorial_overlay.SHRINK_DURATION_S + 0.2)
	await process_frame

	_check(hud._msg_panel.visible and hud._msg_lbl.text != "", "message panel visible with non-empty text")
	_check(not hud._msg_lbl.clip_text and hud._msg_lbl.max_lines_visible == -1, "msg_lbl avoids Godot4 autowrap+clip_text bug")
	_check(hud._msg_lbl.get_line_count() >= 1, "msg_lbl actually lays out >= 1 visible line")
	_check(not hud._wave_lbl.clip_text and hud._wave_lbl.max_lines_visible == -1, "wave_lbl avoids Godot4 autowrap+clip_text bug")

	var vp_sz: Vector2 = root.get_visible_rect().size
	var vp := Rect2(0.0, 0.0, vp_sz.x, vp_sz.y)
	# Verify compact bottom-right 4x2 icon-only recruit matrix (8 regular cards max)
	var matrix_rect: Rect2 = hud._bottom_bar.get_global_rect()
	_check(matrix_rect.size.x <= 180.0 and matrix_rect.end.x <= vp.size.x + 0.5 and matrix_rect.position.x > vp.size.x * 0.65, "recruit matrix compact in bottom-right (%s)" % str(matrix_rect))
	_check(hud.card_buttons.size() == 8, "recruit matrix preserves exact 8 regular card cap")
	var card_rects: Array = []
	for i in range(8):
		var btn: Button = hud.card_buttons[i]
		if not btn.visible:
			continue
		var gr := btn.get_global_rect()
		_check(vp.grow(1.0).encloses(gr), "card %d contained in %.0fx%.0f (%s)" % [i + 1, vp.size.x, vp.size.y, str(gr)])
		_check(btn.text == "" and btn.icon != null, "card %d is icon-only with valid unit texture" % [i + 1])
		card_rects.append(gr)
	for i in range(card_rects.size()):
		for j in range(i + 1, card_rects.size()):
			var inter := (card_rects[i] as Rect2).intersection(card_rects[j] as Rect2)
			_check(not (inter.size.x > 0.5 and inter.size.y > 0.5), "card %d and %d do not overlap" % [i + 1, j + 1])
	# Verify bottom-to-top row order: row 0..3 sits below row 4..7
	if card_rects.size() >= 8:
		_check((card_rects[0] as Rect2).position.y > (card_rects[4] as Rect2).position.y + 10.0, "cards 1..4 sit on bottom row below cards 5..8")

	# Verify HUD widgets stay inside viewport and do not overlap pairwise
	var widgets := {
		"top_bar": hud._top_bar.get_global_rect(),
		"promote_top": hud._btn_promote_top.get_global_rect(),
		"core_action_bar": hud._core_action_bar.get_global_rect(),
		"msg_panel": hud._msg_panel.get_global_rect(),
		"wave_panel": hud._wave_panel.get_global_rect(),
		"minimap": hud.minimap_widget.get_global_rect(),
		"order_bar": hud._order_bar.get_global_rect(),
		"bottom_bar": hud._bottom_bar.get_global_rect(),
		"story_cue": hud._story_cue_panel.get_global_rect(),
	}
	if hud._queue_bar != null and hud._queue_bar.visible:
		widgets["queue_bar"] = hud._queue_bar.get_global_rect()
	if hud._selection_panel != null and hud._selection_panel.visible:
		widgets["selection_panel"] = hud._selection_panel.get_global_rect()
	if hud.tutorial_overlay != null and hud.tutorial_overlay.is_active():
		widgets["tutorial_docked"] = hud.tutorial_overlay._card.get_global_rect()

	for wname in widgets.keys():
		var wr: Rect2 = widgets[wname]
		_check(vp.grow(1.0).encloses(wr), "widget %s contained in %.0fx%.0f (%s)" % [wname, vp.size.x, vp.size.y, str(wr)])

	var keys := widgets.keys()
	for i in range(keys.size()):
		for j in range(i + 1, keys.size()):
			var a_name := String(keys[i])
			var b_name := String(keys[j])
			var ra: Rect2 = widgets[a_name]
			var rb: Rect2 = widgets[b_name]
			var inter := ra.intersection(rb)
			var overlap := inter.size.x > 0.5 and inter.size.y > 0.5
			_check(not overlap, "no overlap between %s and %s" % [a_name, b_name])

	battle.queue_free()
	if gs != null:
		gs.selected_contract = old_contract
		gs.endless_mode = old_endless
		gs.tutorial_seen = old_tut
	if set_svc != null:
		set_svc.configure_paths(old_set_path, old_set_corrupt)
		set_svc.load_settings()
	if FileAccess.file_exists("user://test_ui_polish_settings.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_ui_polish_settings.json"))
	await process_frame


func _test_level_select_and_expedition() -> void:
	var save_svc: Node = root.get_node_or_null("SaveService")
	var gs: Node = root.get_node_or_null("GameState")
	var old_save := String(save_svc.save_path) if save_svc != null else ""
	var old_bkp := String(save_svc.backup_dir) if save_svc != null else ""
	var old_corrupt := String(save_svc.corrupt_dir) if save_svc != null else ""
	var old_stars: Dictionary = gs.stars.duplicate(true)
	var old_origin_chosen := bool(gs.origin_chosen)
	if save_svc != null:
		save_svc.configure_paths("user://test_ui_polish_save.json", "user://test_ui_polish_bkp", "user://test_ui_polish_corrupt")
	gs.origin_chosen = true
	gs.stars = {}

	var ls: Control = load("res://main/level_select.tscn").instantiate()
	root.add_child(ls)
	await process_frame
	await process_frame

	# Scroll/banner marker icons exist and use campaign_markers.png
	var m1: TextureRect = ls._node_marker_rects.get(1)
	var m6: TextureRect = ls._node_marker_rects.get(6)
	_check(m1 != null and m1.texture is AtlasTexture, "node 1 uses AtlasTexture scroll marker")
	_check(m6 != null and m6.texture is AtlasTexture, "optional node 6 uses AtlasTexture banner marker")

	# Hover expand card animates open inside viewport
	ls.hovered_node = 1
	ls._hover_target_node = 1
	ls._update_hover_card_content(1)
	ls._process(0.25)
	_check(ls._hover_card.visible and ls._hover_card.size.y > 50.0, "hover card animates open")
	var ls_vp := Rect2(Vector2.ZERO, root.get_visible_rect().size)
	var hc_rect: Rect2 = ls._hover_card.get_global_rect()
	_check(ls_vp.grow(1.0).encloses(hc_rect), "hover card fits inside viewport %s (card=%s)" % [str(ls_vp.size), str(hc_rect)])
	_check(ls._hover_story_lbl.text.contains("预告"), "uncleared node hover card shows teaser")
	_check(ls._hover_story_lbl.max_lines_visible == -1 and not ls._hover_story_lbl.clip_text, "hover story label avoids autowrap+clip_text bug")

	# Header buttons and bottom endless button strictly inside 640px width with valid 320px-atlas icons
	for pair in [["world_btn", ls._world_btn], ["save_btn", ls._save_btn], ["set_btn", ls._set_btn], ["endless_btn", ls._endless_btn]]:
		var bname: String = pair[0]
		var btn: Button = pair[1]
		var gr := btn.get_global_rect()
		_check(gr.position.x >= -0.5 and gr.end.x <= 640.5, "level_select %s stays inside 640px (%.1f..%.1f)" % [bname, gr.position.x, gr.end.x])
		var ic := btn.icon as AtlasTexture
		_check(ic != null and ic.atlas != null and ic.atlas.get_width() >= 320, "level_select %s icon loads full 320px atlas" % bname)

	# Expedition panel shows teaser before clear & full story after clear
	ls._start_contract(1)
	var ep = ls.expedition_panel
	_check(ep.visible and not bool(ep.info.get("cleared", true)), "node 1 uncleared in expedition panel")
	_check(String(ep.info.get("story_preview_cn", "")).length() > 10, "node 1 exposes story_preview_cn")
	_check(String(ep.info.get("story_full_cn", "")).length() > 10, "node 1 exposes story_full_cn")
	_check((ep.info.get("enemy_units", []) as Array).size() >= 2, "node 1 exposes enemy_units list")
	_check((ep.info.get("star_thresholds", []) as Array).size() == 2, "node 1 exposes star_thresholds")
	ep.close()

	gs.stars = {"1": 3}
	ls._refresh_ui()
	ls._start_contract(1)
	_check(bool(ep.info.get("cleared", false)), "node 1 cleared unlocks full story in expedition panel")
	ep.close()

	ls.queue_free()
	gs.stars = old_stars
	gs.origin_chosen = old_origin_chosen
	if save_svc != null:
		save_svc.configure_paths(old_save, old_bkp, old_corrupt)
	if FileAccess.file_exists("user://test_ui_polish_save.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_ui_polish_save.json"))
	await process_frame


func _test_map_editor_features() -> void:
	var ed: Control = load("res://main/map_editor.tscn").instantiate()
	root.add_child(ed)
	await process_frame
	await process_frame

	# Feature 1: tile property inspector
	var grass_desc: String = ed.format_terrain_properties("g")
	_check(grass_desc.contains("可通行") and grass_desc.contains("隐蔽"), "grass tile inspector shows walkable + concealment")
	var high_desc: String = ed.format_terrain_properties("h")
	_check(high_desc.contains("高地增伤"), "high_ground tile inspector shows damage bonus")
	var water_desc: String = ed.format_terrain_properties("~")
	_check(water_desc.contains("不可通行"), "water tile inspector shows impassable")

	# Feature 2: enemy route editing
	ed.set_edit_mode(ed.EditMode.ROUTE)
	_check(ed.edit_mode == ed.EditMode.ROUTE and ed._route_section.visible, "switching to ROUTE mode shows enemy route panel")
	var count_before: int = ed._enemy_spawns().size()
	var new_id: String = ed.add_enemy_route()
	_check(new_id != "" and ed._enemy_spawns().size() == count_before + 1, "add_enemy_route creates new enemy spawn")
	var cp_idx: int = ed.append_enemy_checkpoint(Vector2(900.0, 420.0), 80.0)
	_check(cp_idx == 0, "append_enemy_checkpoint adds first checkpoint")
	_check(ed.adjust_selected_checkpoint_radius(20.0), "adjust_selected_checkpoint_radius succeeds")
	var sp: Dictionary = ed._selected_enemy_spawn()
	var r_after := float(((sp["checkpoints"] as Array)[0] as Dictionary).get("radius", 0.0))
	_check(is_equal_approx(r_after, 100.0), "checkpoint radius updated to 100")

	# Atmosphere & checkpoint round-trip through MapData.to_dict / apply_dict
	ed.map.atmosphere = "night_raid"
	var serialized: Dictionary = ed.map.to_dict()
	_check(String(serialized.get("atmosphere", "")) == "night_raid", "MapData.to_dict preserves atmosphere")
	var roundtrip := MapData.new()
	roundtrip.set_terrain_defs(ed.terrain_defs)
	roundtrip.apply_dict(serialized)
	_check(roundtrip.errors.is_empty(), "edited map with new enemy route validates cleanly")
	_check(String(roundtrip.atmosphere) == "night_raid", "atmosphere survives round-trip")
	_check(roundtrip.spawn_checkpoints(new_id).size() == 1, "edited enemy checkpoints survive round-trip")

	_check(ed.pop_enemy_checkpoint(), "pop_enemy_checkpoint removes last checkpoint")
	_check(ed.remove_selected_enemy_route(), "remove_selected_enemy_route removes added enemy lane")
	_check(ed._enemy_spawns().size() == count_before, "enemy spawn count restored after removal")

	ed.queue_free()
	await process_frame
