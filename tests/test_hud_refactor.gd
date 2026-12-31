extends SceneTree

const AppThemeScript := preload("res://ui/theme/app_theme.gd")
const DockablePanelScript := preload("res://ui/dockable_panel.gd")

var failures := 0


func _initialize() -> void:
	await _test_theme_assets()
	await _test_settings_hud_fields()
	await _test_dockable_panel()
	await _test_battle_hud_controls()

	if failures == 0:
		print("HUD REFACTOR TESTS PASS")
		quit(0)
	else:
		printerr("HUD REFACTOR TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _test_theme_assets() -> void:
	AppThemeScript.clear_cache()
	var paths := [
		AppThemeScript.HUD_PANEL_TEX,
		AppThemeScript.HUD_CAPSULE_TEX,
		AppThemeScript.HUD_BTN_NORMAL_TEX,
		AppThemeScript.HUD_BTN_HOVER_TEX,
		AppThemeScript.HUD_BTN_PRESSED_TEX,
		AppThemeScript.HUD_BTN_DISABLED_TEX,
		AppThemeScript.HUD_CARD_NORMAL_TEX,
		AppThemeScript.HUD_CARD_LOCKED_TEX,
		AppThemeScript.HUD_ICONS_TEX,
	]
	for p in paths:
		_check(AppThemeScript.load_ui_texture(p) != null, "loaded HUD texture: " + p.get_file())
	for idx in range(12):
		var ic := AppThemeScript.make_hud_icon(idx)
		_check(ic != null and ic.region.size == Vector2(16, 16), "HUD icon %d region valid" % idx)
	var th := AppThemeScript.get_theme()
	_check(th.get_stylebox("panel", "PanelContainer") is StyleBoxTexture, "PanelContainer uses StyleBoxTexture")
	_check(th.get_stylebox("normal", "Button") is StyleBoxTexture, "Button normal uses StyleBoxTexture")


func _test_settings_hud_fields() -> void:
	var path := "user://test_settings_hud_v2.json"
	var corrupt := "user://test_settings_hud_v2_corrupt"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var svc: Node = load("res://autoload/settings_service.gd").new()
	svc.configure_paths(path, corrupt)
	root.add_child(svc)
	svc.configure_paths(path, corrupt)
	svc.load_settings()

	_check(is_equal_approx(svc.get_hud_opacity(), 0.82), "default hud_opacity is 0.82")
	svc.set_hud_opacity(0.1)
	_check(is_equal_approx(svc.get_hud_opacity(), 0.45), "hud_opacity clamps low to 0.45")
	svc.set_hud_opacity(0.65)
	svc.set_hud_panel_layout("wave", {"dock": "SW", "pos": [12.0, 200.0], "collapsed": true})

	var reloaded: Node = load("res://autoload/settings_service.gd").new()
	reloaded.configure_paths(path, corrupt)
	root.add_child(reloaded)
	reloaded.configure_paths(path, corrupt)
	reloaded.load_settings()
	_check(is_equal_approx(reloaded.get_hud_opacity(), 0.65), "hud_opacity persists across reload")
	var wl: Dictionary = reloaded.get_hud_panel_layout("wave")
	_check(String(wl.get("dock", "")) == "SW" and bool(wl.get("collapsed", false)), "hud_panels layout persists")
	reloaded.reset_hud_panels()
	_check(reloaded.get_hud_panel_layout("wave").is_empty(), "reset_hud_panels clears saved layout")

	reloaded.queue_free()
	svc.queue_free()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	await process_frame


func _test_dockable_panel() -> void:
	var dp := DockablePanelScript.new("test_box", "测试框", Vector2(160.0, 100.0), AppThemeScript.ICON_WAVE_HORN, false)
	root.add_child(dp)
	await process_frame
	var bounds := Rect2(0.0, 40.0, 640.0, 270.0)
	dp.set_bg_opacity(0.50)
	_check(absf(dp._bg.color.a - 0.50) < 0.01, "DockablePanel background alpha updates independently")
	_check(is_equal_approx(dp._frame.modulate.a, 1.0), "DockablePanel forged-iron frame stays opaque")

	dp.position = Vector2(900.0, -50.0)
	dp.clamp_to_bounds(bounds)
	_check(dp.position.x <= bounds.end.x - dp.size.x + 0.1 and dp.position.y >= bounds.position.y - 0.1, "DockablePanel clamps strictly inside bounds")

	dp.apply_dock("NE", bounds, false)
	dp.cycle_dock(bounds)
	_check(dp.dock_preset == "NW", "cycle_dock advances NE -> NW")

	dp.set_collapsed(true, false)
	_check(dp.collapsed and is_equal_approx(dp.size.y, DockablePanelScript.COLLAPSED_H), "collapse shrinks panel height")
	dp.set_collapsed(false, false)
	_check(not dp.collapsed and is_equal_approx(dp.size.y, 100.0), "expand restores panel height")

	dp.queue_free()
	await process_frame


func _test_battle_hud_controls() -> void:
	var battle: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(battle)
	await process_frame
	await process_frame
	var hud: BattleHUD = battle.get_node("HUD/Root")
	_check(hud._btn_promote_top != null, "top-bar promote button present")
	_check(hud.order_buttons.size() == 4, "4 tactical order buttons present")
	_check(hud._btn_dismiss != null, "selection dismiss button present")

	# Verify top-bar promote button triggers promotion when ready
	battle.sim.fame = 1
	battle.sim.gold = 200.0
	battle.sim.tick()
	hud.update_snapshot(battle.sim.get_snapshot(), 0)
	_check(not hud._btn_promote_top.disabled and hud._btn_promote_top.text.contains("晋级 R1"), "top-bar promote button lights up at R1 ready")
	hud._btn_promote_top.emit_signal("pressed")
	battle.sim.tick()
	_check(battle.sim.rep_rank == 1, "clicking top-bar promote button promotes to R1")

	# Verify guild modal exposes forge buttons
	hud.update_snapshot(battle.sim.get_snapshot(), 0)
	hud.toggle_panel()
	_check(hud.forge_buttons.size() == hud.guild_buttons.size() and hud.forge_buttons.size() > 0, "guild modal exposes forge buttons")
	hud.close_panel()

	# Verify AoE order arming and canceling via HUD
	hud.trigger_order_by_id("field_heal")
	_check(hud.active_order_id == "field_heal", "clicking field_heal arms AoE targeting")
	hud.clear_active_order()
	_check(hud.active_order_id == "", "clear_active_order disarms AoE targeting")

	# Verify dismiss 2-step confirm for special unit (company_veteran)
	var vet_id := -1
	for u in battle.sim.units:
		if u.def_id == "company_veteran":
			vet_id = u.id
			break
	if vet_id >= 0:
		battle.selected_ids = [vet_id]
		hud.set_selection([vet_id])
		hud.update_snapshot(battle.sim.get_snapshot(), 0)
		var dismissed_ids: Array = []
		hud.dismiss_requested.connect(func(ids: Array) -> void: dismissed_ids.append_array(ids))
		hud.request_dismiss_selected()
		_check(dismissed_ids.is_empty() and hud._btn_dismiss.text.contains("确认"), "special unit dismiss requires 2-step confirm")
		hud.request_dismiss_selected()
		_check(dismissed_ids.has(vet_id), "second click confirms special unit dismiss")

	# Verify minimap collapse toggle
	_check(hud.minimap_widget.visible, "minimap visible by default")
	hud.toggle_minimap_collapsed()
	_check(not hud.minimap_widget.visible, "minimap hides when collapsed")
	hud.toggle_minimap_collapsed()
	_check(hud.minimap_widget.visible, "minimap shows when expanded")

	battle.queue_free()
	await process_frame
