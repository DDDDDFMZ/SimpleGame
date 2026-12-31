extends SceneTree

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const AppThemeScript := preload("res://ui/theme/app_theme.gd")

var failures := 0


func _initialize() -> void:
	await _test_platform_and_font()
	await _test_settings_mobile_fields()
	await _test_level_select_mobile()
	await _test_battle_hud_touch_and_gestures()
	# Reset overrides to avoid polluting anything
	PlatformUIScript.android_override = -1
	PlatformUIScript.touch_ui_override = -1
	if failures == 0:
		print("ANDROID PORT TESTS PASS")
		quit(0)
	else:
		printerr("ANDROID PORT TESTS FAIL: %d" % failures)
		quit(1)


func _test_platform_and_font() -> void:
	PlatformUIScript.android_override = 0
	PlatformUIScript.touch_ui_override = 0
	_check(not PlatformUIScript.is_android(), "android_override=0 returns false")
	_check(not PlatformUIScript.is_touch_ui(), "touch_ui_override=0 returns false")
	_check(AppThemeScript.min_font_size(7) >= 8, "desktop min_font_size bumps 7 to >=8")

	PlatformUIScript.android_override = 1
	PlatformUIScript.touch_ui_override = -1
	_check(PlatformUIScript.is_android(), "android_override=1 returns true")
	_check(PlatformUIScript.is_touch_ui(), "is_touch_ui enables automatically on android")
	_check(AppThemeScript.min_font_size(7) >= 9, "touch min_font_size bumps 7 to >=9")

	AppThemeScript.clear_cache()
	var font: Font = AppThemeScript.get_font()
	_check(font != null, "AppTheme returns valid font")
	_check(font is SystemFont, "AppTheme uses crisp SystemFont")
	var safe: Dictionary = PlatformUIScript.safe_margins()
	_check(float(safe.get("left", -1.0)) == 0.0 and float(safe.get("right", -1.0)) == 0.0, "safe_margins zero in headless")

	PlatformUIScript.android_override = -1
	PlatformUIScript.touch_ui_override = -1


func _test_settings_mobile_fields() -> void:
	var path := "user://test_settings_android.json"
	var corrupt := "user://test_settings_android_corrupt"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var svc: Node = load("res://autoload/settings_service.gd").new()
	svc.configure_paths(path, corrupt)
	root.add_child(svc)
	svc.configure_paths(path, corrupt)
	svc.load_settings()
	_check(not svc.is_touch_ui_enabled(), "touch_ui defaults to false")
	_check(svc.is_haptics_enabled(), "haptics defaults to true")
	svc.set_touch_ui_enabled(true)
	svc.set_haptics_enabled(false)

	var reloaded: Node = load("res://autoload/settings_service.gd").new()
	reloaded.configure_paths(path, corrupt)
	root.add_child(reloaded)
	reloaded.configure_paths(path, corrupt)
	reloaded.load_settings()
	_check(reloaded.is_touch_ui_enabled(), "touch_ui persists across reload")
	_check(not reloaded.is_haptics_enabled(), "haptics persists across reload")

	reloaded.queue_free()
	svc.queue_free()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await process_frame


func _test_level_select_mobile() -> void:
	var save_svc: Node = root.get_node_or_null("SaveService")
	var gs: Node = root.get_node_or_null("GameState")
	var old_save_path: String = String(save_svc.save_path) if save_svc != null else ""
	var old_backup_dir: String = String(save_svc.backup_dir) if save_svc != null else ""
	var old_corrupt_dir: String = String(save_svc.corrupt_dir) if save_svc != null else ""
	var tmp_save := "user://test_android_ls_save.json"
	var tmp_bkp := "user://test_android_ls_backups"
	var tmp_corrupt := "user://test_android_ls_corrupt"
	if save_svc != null:
		save_svc.configure_paths(tmp_save, tmp_bkp, tmp_corrupt)
	if gs != null:
		gs.origin_chosen = true

	PlatformUIScript.android_override = 1
	PlatformUIScript.touch_ui_override = 1
	var ls: Control = load("res://main/level_select.tscn").instantiate()
	root.add_child(ls)
	await process_frame
	await process_frame
	_check(ls._save_btn != null and ls._save_btn.visible, "level_select exposes clickable save button")
	_check(ls._set_btn != null and ls._set_btn.visible, "level_select exposes clickable settings button")
	ls._open_save_panel()
	_check(ls.save_panel_open, "save panel opens via method/button")
	ls._handle_back_request()
	_check(not ls.save_panel_open, "back request closes save panel first")
	ls._handle_back_request()
	_check(ls.message.find("再按一次") >= 0, "second back request shows exit toast first")
	ls.queue_free()
	await process_frame

	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
	if save_svc != null:
		save_svc.configure_paths(old_save_path, old_backup_dir, old_corrupt_dir)


func _test_battle_hud_touch_and_gestures() -> void:
	PlatformUIScript.android_override = 0
	PlatformUIScript.touch_ui_override = 0
	var battle: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(battle)
	await process_frame
	await process_frame
	var hud: Control = battle.get_node("HUD/Root")
	_check(hud.minimap_widget.position.distance_to(BattleHUD.MINIMAP_RECT.position) < 0.5, "640x360 desktop minimap stays at MINIMAP_RECT.position")
	_check(hud._core_action_bar.visible, "core action bar visible on desktop")
	_check(not hud._touch_tool_bar.visible, "touch tool bar hidden on desktop")

	# Enable touch UI and verify toolbar appears
	PlatformUIScript.android_override = 1
	PlatformUIScript.touch_ui_override = 1
	hud.relayout()
	_check(hud._touch_tool_bar.visible, "touch tool bar visible in touch UI mode")

	# Spawn a player unit for touch tap selection & order testing
	battle.sim.economy_enabled = false
	battle.sim._spawn_unit(BattleSim.PLAYER, "north", "swordsman")
	battle.sim.tick()
	var unit: SimUnit = battle.sim.units[0]
	unit.pos = Vector2(360.0, 420.0)
	unit.hold_position = true
	battle.runner.paused = true
	battle.selected_ids.clear()
	battle.camera.jump_to(unit.pos)
	await process_frame
	var xform: Transform2D = battle.get_viewport().get_canvas_transform()
	var unit_screen := xform * unit.pos

	# Single-finger tap selects player unit
	var down := InputEventScreenTouch.new()
	down.index = 0
	down.pressed = true
	down.position = unit_screen
	hud._on_world_gui_input(down)
	var up := InputEventScreenTouch.new()
	up.index = 0
	up.pressed = false
	up.position = unit_screen
	hud._on_world_gui_input(up)
	_check(battle.selected_ids.has(unit.id), "single-finger touch tap selects player unit")

	# Single-finger tap on empty ground issues move order
	var ground_world := unit.pos + Vector2(60.0, 0.0)
	var ground_screen := xform * ground_world
	down.position = ground_screen
	hud._on_world_gui_input(down)
	up.position = ground_screen
	hud._on_world_gui_input(up)
	battle.sim.tick()
	_check(unit.manual_order and unit.has_goal and unit.move_priority and not unit.hold_position, "single-finger tap on ground moves selected unit")

	# Long press triggers rally point without dragging
	var rally_down := InputEventScreenTouch.new()
	rally_down.index = 0
	rally_down.pressed = true
	rally_down.position = ground_screen
	hud._on_world_gui_input(rally_down)
	hud._process(0.5)
	_check(hud._touch_long_fired, "long press fires rally point event")
	var rally_up := InputEventScreenTouch.new()
	rally_up.index = 0
	rally_up.pressed = false
	rally_up.position = ground_screen
	hud._on_world_gui_input(rally_up)

	# Pinch zoom adjusts camera continuously
	var z_before: float = battle.camera.zoom_level
	var t0 := InputEventScreenTouch.new()
	t0.index = 0
	t0.pressed = true
	t0.position = Vector2(200.0, 180.0)
	var t1 := InputEventScreenTouch.new()
	t1.index = 1
	t1.pressed = true
	t1.position = Vector2(300.0, 180.0)
	hud._on_world_gui_input(t0)
	hud._on_world_gui_input(t1)
	var d1 := InputEventScreenDrag.new()
	d1.index = 1
	d1.position = Vector2(360.0, 180.0)
	hud._on_world_gui_input(d1)
	_check(battle.camera.zoom_level > z_before, "two-finger pinch zooms camera in continuously")
	t0.pressed = false
	t1.pressed = false
	hud._on_world_gui_input(t0)
	hud._on_world_gui_input(t1)

	# Android background notification auto-pauses active battle
	battle.pause_mode = battle.PauseMode.NONE
	battle._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(battle.pause_mode == battle.PauseMode.MENU, "application paused auto-opens pause menu on android")

	# Back button closes pause menu
	battle._handle_back_request()
	_check(battle.pause_mode == battle.PauseMode.NONE, "back request resumes from pause menu")

	# Verify camera continuous zoom clamps properly
	battle.camera.set_zoom_continuous(5.0)
	_check(battle.camera.zoom_level <= CameraRig.MAX_ZOOM, "pinch zoom clamps to MAX_ZOOM")

	battle.queue_free()
	await process_frame


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)
