extends SceneTree

const AppThemeScript := preload("res://ui/theme/app_theme.gd")
const UnitViewScript := preload("res://view/unit_view.gd")

var failures := 0


func _initialize() -> void:
	await _test_portraits_and_unit_icons()
	await _test_corpse_fade_camera_shake_and_vfx()
	await _test_story_cues_and_result_story()
	if failures == 0:
		print("V1.3-A IMMERSION TESTS PASS")
		quit(0)
	else:
		printerr("V1.3-A IMMERSION TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _test_portraits_and_unit_icons() -> void:
	AppThemeScript.clear_cache()
	UnitViewScript.clear_cache()
	var portraits := ["kyle", "cohen", "iron_rep", "verdant_rep", "arcane_rep", "aldrich", "helena", "red_captain"]
	for pid in portraits:
		var tex := AppThemeScript.load_portrait(pid)
		_check(tex != null and int(round(tex.get_width())) == 64 and int(round(tex.get_height())) == 64, "portrait %s loads as 64x64" % pid)
	var icon := UnitViewScript.make_unit_icon("swordsman")
	_check(icon != null and icon.region.position == Vector2.ZERO and icon.region.size.x >= 24.0, "make_unit_icon crops frame 0")


func _test_corpse_fade_camera_shake_and_vfx() -> void:
	var set_svc: Node = root.get_node_or_null("SettingsService")
	var old_set_path := String(set_svc.settings_path) if set_svc != null else ""
	var old_set_corrupt := String(set_svc.corrupt_dir) if set_svc != null else ""
	if set_svc != null:
		set_svc.configure_paths("user://test_v13a_settings.json", "user://test_v13a_set_corrupt")
		set_svc.load_settings()

	var battle: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(battle)
	await process_frame
	await process_frame

	var view: BattleView = battle.view
	var cam: CameraRig = battle.camera
	var vfx: VfxLayer = view.vfx_layer
	var hud: BattleHUD = battle.hud

	# 8 recruit cards have unit icons
	var icon_ok := 0
	for i in range(mini(8, hud.card_buttons.size())):
		var b: Button = hud.card_buttons[i]
		if b.visible and b.icon != null:
			icon_ok += 1
	_check(icon_ok == 8, "all 8 visible recruit cards display unit icons (got %d)" % icon_ok)

	# Camera shake drives offset and resets cleanly
	cam.director_paused = false
	cam.add_shake(3.0, 0.20)
	cam._process(0.05)
	_check(cam.offset.length() > 0.01, "camera shake drives Camera2D.offset")
	cam._process(0.25)
	_check(cam.offset == Vector2.ZERO, "camera shake returns offset to zero after duration")

	# Unit death transitions to corpse, plays row 3, fades, and expires
	battle.sim.economy_enabled = false
	battle.sim._spawn_unit(BattleSim.PLAYER, "north", "swordsman")
	battle.sim.tick()
	var uid: int = battle.sim.units[battle.sim.units.size() - 1].id
	view._on_ticked(battle.sim.get_snapshot())
	_check(view.unit_views.has(uid), "spawned unit has UnitView")
	var corpses_before: int = view.corpse_count()
	var alive_before: int = battle.sim.units.size()
	battle.sim.units.pop_back()
	view._on_ticked(battle.sim.get_snapshot())
	_check(not view.unit_views.has(uid) and view.corpse_count() == corpses_before + 1 and battle.sim.units.size() == alive_before - 1, "killed unit moves into corpse pool")
	var corpse: UnitView = view._corpses[view._corpses.size() - 1]
	corpse._process(0.25)
	_check(corpse._sprite.frame_coords.y == 3, "corpse plays row 3 death frame")
	corpse._process(5.6)
	_check(corpse.modulate.a < 0.99, "corpse begins fading after hold time")
	corpse._process(1.5)
	_check(corpse.is_corpse_expired(), "corpse expires after animation + hold + fade")
	view._process(0.02)
	_check(view.corpse_count() == corpses_before, "expired corpse removed cleanly")

	# VFX floating damage / heal / ambush popups
	vfx.reset()
	vfx.consume_events([
		{"tick": 50, "type": "unit_damaged", "pos": [100, 100], "payload": {"target_id": -1, "source_id": -1, "amount": 24, "team": 1, "is_charge": true, "is_splash": false, "attack_type": "melee"}},
		{"tick": 51, "type": "unit_healed", "pos": [120, 100], "payload": {"amount": 18}},
		{"tick": 52, "type": "ambush_triggered", "pos": [140, 100], "payload": {"damage": 32}},
	], view)
	_check(vfx.active_float_text_count() == 3, "VfxLayer spawns floating texts for damage/heal/ambush (got %d)" % vfx.active_float_text_count())
	vfx.reset()
	_check(vfx.active_float_text_count() == 0, "VfxLayer reset clears floating texts")

	battle.queue_free()
	if set_svc != null:
		set_svc.configure_paths(old_set_path, old_set_corrupt)
		set_svc.load_settings()
	if FileAccess.file_exists("user://test_v13a_settings.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_v13a_settings.json"))
	await process_frame


func _test_story_cues_and_result_story() -> void:
	var gs: Node = root.get_node_or_null("GameState")
	var set_svc: Node = root.get_node_or_null("SettingsService")
	var old_set_path := String(set_svc.settings_path) if set_svc != null else ""
	var old_set_corrupt := String(set_svc.corrupt_dir) if set_svc != null else ""
	if set_svc != null:
		set_svc.configure_paths("user://test_v13a_settings2.json", "user://test_v13a_set_corrupt2")
		set_svc.load_settings()
	var old_contract := int(gs.selected_contract)
	var old_origin := String(gs.origin_id)
	var old_patron := String(gs.selected_patron)
	var old_stars: Dictionary = gs.stars.duplicate(true)
	var old_tut := bool(gs.tutorial_seen)

	# All 7 levels define non-empty story_cues
	for cid in range(1, 8):
		var path := String(gs.get_level_path(cid))
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		_check(typeof(parsed) == TYPE_DICTIONARY and (parsed.get("story_cues", []) as Array).size() >= 2, "level %d defines >=2 story_cues" % cid)

	# Test origin-reactive cue on 1-1 + victory result story expand toggle
	gs.selected_contract = 1
	gs.origin_id = "arcane_scholar"
	gs.endless_mode = false
	gs.tutorial_seen = true
	var battle: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(battle)
	await process_frame
	await process_frame
	var hud: BattleHUD = battle.hud
	_check(hud._story_cue_lbl.text.contains("星环执事"), "level 1 arcane_scholar triggers origin-reactive cue")
	_check(hud._story_cue_portrait.visible and hud._story_cue_portrait.texture != null, "story cue displays portrait texture")

	var full_text := String(battle.level_data.get("story_full_cn", ""))
	hud.set_result_story(full_text)
	var win_snap: Dictionary = battle.sim.get_snapshot()
	win_snap["finished"] = true
	win_snap["winner"] = 0
	win_snap["stars"] = 3
	hud.update_snapshot(win_snap, 0)
	_check(hud._result_story_box.visible and hud._result_story_lbl.text.length() > 10, "victory result shows unlocked story_full_cn")
	if hud._result_story_toggle_btn.visible:
		hud._result_story_toggle_btn.emit_signal("pressed")
		_check(hud._result_story_lbl.text == full_text, "expand toggle reveals complete story_full_cn")
	_check(not hud._result_story_lbl.clip_text and hud._result_story_lbl.max_lines_visible == -1, "result story label avoids autowrap+clip_text bug")
	battle.queue_free()
	await process_frame

	# Test patron-reactive cue on 1-3B (contract 4)
	gs.selected_contract = 4
	gs.selected_patron = "freeports"
	var b4: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(b4)
	await process_frame
	await process_frame
	_check(b4.hud._story_cue_lbl.text.contains("海伦娜"), "1-3B freeports patron triggers Helena cue")
	b4.queue_free()
	await process_frame

	# Test 1-3S -> 1-4 bonus reactive cue
	gs.selected_contract = 5
	gs.stars = {"7": 2}
	var b5: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(b5)
	await process_frame
	await process_frame
	_check(b5.hud._story_cue_lbl.text.contains("黑仓铁链已断"), "1-4 triggers 1-3S bonus cue when node 7 cleared")
	b5.queue_free()
	await process_frame

	gs.selected_contract = old_contract
	gs.origin_id = old_origin
	gs.selected_patron = old_patron
	gs.stars = old_stars
	gs.tutorial_seen = old_tut
	if set_svc != null:
		set_svc.configure_paths(old_set_path, old_set_corrupt)
		set_svc.load_settings()
	if FileAccess.file_exists("user://test_v13a_settings2.json"):
		DirAccess.remove_absolute(ProjectSettings.globalize_path("user://test_v13a_settings2.json"))
