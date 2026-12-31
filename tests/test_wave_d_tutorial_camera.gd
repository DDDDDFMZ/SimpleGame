extends SceneTree

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const TutorialOverlayScript := preload("res://ui/tutorial_overlay.gd")
const CameraRigScript := preload("res://view/camera_rig.gd")

var failures := 0


func _initialize() -> void:
	await _test_camera_director()
	await _test_tutorial_overlay_state_machine()
	await _test_battle_integration()
	PlatformUIScript.touch_ui_override = -1
	if failures == 0:
		print("WAVE D TUTORIAL & CAMERA TESTS PASS")
		quit(0)
	else:
		printerr("WAVE D TUTORIAL & CAMERA TESTS FAIL: %d" % failures)
		quit(1)


func _check(condition: bool, message: String) -> void:
	if condition:
		print("PASS: " + message)
	else:
		failures += 1
		printerr("FAIL: " + message)


func _test_camera_director() -> void:
	var cam := CameraRigScript.new()
	root.add_child(cam)
	await process_frame
	cam.set_world_size(Vector2(1600.0, 900.0))
	cam.set_zoom_level(0.8)
	cam.jump_to(Vector2(450.0, 450.0))
	var saved_pos: Vector2 = cam.camera_pos()
	var saved_zoom: float = cam.zoom_level

	var finishes: Array = []
	cam.director_finished.connect(func(interrupted: bool) -> void: finishes.append(interrupted))

	# Full lifecycle: MOVING -> HOLDING -> RETURNING -> IDLE
	cam.focus_world_point(Vector2(1100.0, 320.0), 1.0, 0.5, 0.4, true)
	_check(cam.director_state == CameraRigScript.DirectorState.MOVING, "focus_world_point enters MOVING")
	cam.step_director(0.2)
	_check(cam.camera_pos().x > saved_pos.x and cam.director_state == CameraRigScript.DirectorState.MOVING, "MOVING interpolates toward target")
	cam.step_director(0.25)
	_check(cam.director_state == CameraRigScript.DirectorState.HOLDING, "reaches HOLDING after transition")
	_check(cam.camera_pos().distance_to(Vector2(1100.0, 320.0)) < 2.0, "arrives at target world point")
	_check(absf(cam.zoom_level - 1.0) < 0.02, "reaches target zoom")
	cam.step_director(0.55)
	_check(cam.director_state == CameraRigScript.DirectorState.RETURNING, "enters RETURNING after hold")
	cam.step_director(0.45)
	_check(cam.director_state == CameraRigScript.DirectorState.IDLE, "returns to IDLE after return transition")
	_check(cam.camera_pos().distance_to(saved_pos) < 2.0, "returns to saved position")
	_check(absf(cam.zoom_level - saved_zoom) < 0.02, "returns to saved zoom")
	_check(finishes.size() == 1 and not bool(finishes[0]), "emits director_finished(false) when completed")

	# Pause freezes director progression
	cam.focus_world_point(Vector2(1000.0, 400.0), -1.0, 0.5, 0.5, true)
	cam.director_paused = true
	var paused_pos := cam.camera_pos()
	cam.step_director(0.3)
	_check(cam.camera_pos().distance_to(paused_pos) < 0.01 and cam.director_state == CameraRigScript.DirectorState.MOVING, "director_paused freezes focus motion")
	cam.director_paused = false

	# Immediate interruption via pan / pan_immediate / jump_to / zoom_by
	cam.step_director(0.25)
	var mid_pos := cam.camera_pos()
	cam.pan(Vector2(-25.0, 10.0))
	_check(cam.director_state == CameraRigScript.DirectorState.IDLE, "pan cancels active director immediately")
	_check(cam.camera_pos().distance_to(mid_pos + Vector2(-25.0, 10.0)) < 1.0, "pan does not snap back to saved pos")
	_check(finishes.size() == 2 and bool(finishes[1]), "emits director_finished(true) on pan interrupt")

	cam.focus_world_point(Vector2(1000.0, 400.0), -1.0, 0.5, 0.5, true)
	cam.pan_immediate(Vector2(15.0, 0.0))
	_check(not cam.is_director_active(), "pan_immediate cancels active director")

	cam.focus_world_point(Vector2(1000.0, 400.0), -1.0, 0.5, 0.5, true)
	cam.jump_to(Vector2(600.0, 460.0))
	_check(not cam.is_director_active() and cam.camera_pos().distance_to(Vector2(600.0, 460.0)) < 1.0, "jump_to cancels director and lands at target")

	cam.focus_world_point(Vector2(1000.0, 400.0), -1.0, 0.5, 0.5, true)
	cam.zoom_by(0.1)
	_check(not cam.is_director_active(), "zoom_by cancels active director")

	cam.queue_free()
	await process_frame


func _test_tutorial_overlay_state_machine() -> void:
	var ov := TutorialOverlayScript.new()
	root.add_child(ov)
	await process_frame
	ov.relayout(Vector2(640.0, 360.0), {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0})

	var started: Array = []
	var completed: Array = []
	var finished: Array = []
	ov.step_started.connect(func(sid: String, _s: Dictionary) -> void: started.append(sid))
	ov.step_completed.connect(func(sid: String) -> void: completed.append(sid))
	ov.sequence_finished.connect(func(skipped: bool) -> void: finished.append(skipped))

	var sample_steps := [
		{
			"id": "s1",
			"title": "第一步",
			"pc_popup": "PC弹窗文案",
			"touch_popup": "触控弹窗文案",
			"pc_docked": "PC停靠文案",
			"touch_docked": "触控停靠文案",
			"action": "act_1",
		},
		{
			"id": "s2",
			"title": "第二步",
			"pc_popup": "PC第二步",
			"touch_popup": "触控第二步",
			"pc_docked": "PC停靠二",
			"touch_docked": "触控停靠二",
			"action": "act_2",
		},
	]
	PlatformUIScript.touch_ui_override = 0
	ov.start_sequence(sample_steps, 1)
	_check(ov.state == TutorialOverlayScript.StepState.POPUP and ov.visible, "start_sequence enters POPUP and becomes visible")
	_check(ov.mouse_filter == Control.MOUSE_FILTER_IGNORE, "TutorialOverlay root is non-blocking MOUSE_FILTER_IGNORE")
	_check(ov._desc_lbl.text == "PC弹窗文案", "desktop mode uses PC popup copy")

	# Touch UI live copy switching
	PlatformUIScript.touch_ui_override = 1
	ov.refresh_copy()
	_check(ov._desc_lbl.text == "触控弹窗文案", "touch mode switches copy cleanly")
	PlatformUIScript.touch_ui_override = 0
	ov.refresh_copy()

	# POPUP -> SHRINKING -> DOCKED
	ov.step_animation(TutorialOverlayScript.POPUP_HOLD_S + 0.05)
	_check(ov.state == TutorialOverlayScript.StepState.SHRINKING, "transitions from POPUP to SHRINKING")
	ov.step_animation(TutorialOverlayScript.SHRINK_DURATION_S + 0.05)
	_check(ov.state == TutorialOverlayScript.StepState.DOCKED, "transitions from SHRINKING to DOCKED")
	_check(ov._desc_lbl.text == "PC停靠文案", "DOCKED uses compact copy")

	# DOCKED must stay visible indefinitely without matching action
	ov.step_animation(120.0)
	_check(ov.state == TutorialOverlayScript.StepState.DOCKED and ov.visible, "DOCKED persists indefinitely until player acts")
	_check(not ov.notify_action("wrong_action"), "unrelated action does not complete step")
	_check(ov.notify_action("act_1"), "matching action completes step")
	_check(ov.state == TutorialOverlayScript.StepState.COMPLETED and completed == ["s1"], "enters COMPLETED and emits step_completed")

	# Pause freezes COMPLETED timer
	ov.set_paused_state(true)
	ov._process(2.0)
	_check(ov.state == TutorialOverlayScript.StepState.COMPLETED, "paused state freezes completion advance")
	ov.set_paused_state(false)

	# Advance to step 2
	ov.step_animation(TutorialOverlayScript.COMPLETE_HOLD_S + 0.05)
	_check(ov.state == TutorialOverlayScript.StepState.POPUP and ov.current_step_id() == "s2", "advances to step 2 in POPUP")

	# Manual shrink_now button
	ov.shrink_now()
	_check(ov.state == TutorialOverlayScript.StepState.SHRINKING, "shrink_now triggers immediate shrink")

	# Complete early during SHRINKING
	_check(ov.notify_action("act_2"), "matching action completes step during SHRINKING")
	ov.step_animation(TutorialOverlayScript.COMPLETE_HOLD_S + 0.05)
	_check(ov.state == TutorialOverlayScript.StepState.IDLE and not ov.visible, "sequence returns to IDLE after last step")
	_check(finished.size() == 1 and not bool(finished[0]), "sequence_finished(false) emitted on natural completion")

	# Skip flow
	ov.start_sequence(sample_steps, 1)
	ov.skip_all()
	_check(ov.state == TutorialOverlayScript.StepState.IDLE and finished.size() == 2 and bool(finished[1]), "skip_all clears sequence and emits skipped=true")

	# Non-overlap check against top bar, wave panel, and minimap at 640x360
	_check(ov._docked_rect.position.y >= 62.0, "docked tutorial clears top bar and message banner")
	_check(ov._docked_rect.position.x > 164.0 and ov._docked_rect.end.x < 462.0, "docked tutorial clears wave panel and minimap")

	ov.queue_free()
	await process_frame


func _test_battle_integration() -> void:
	var save_svc: Node = root.get_node_or_null("SaveService")
	var gs: Node = root.get_node_or_null("GameState")
	if gs == null:
		_check(false, "GameState autoload available")
		return
	var old_save := String(save_svc.save_path) if save_svc != null else ""
	var old_bkp := String(save_svc.backup_dir) if save_svc != null else ""
	var old_corrupt := String(save_svc.corrupt_dir) if save_svc != null else ""
	var old_contract := int(gs.selected_contract)
	var old_endless := bool(gs.endless_mode)
	var old_tut := bool(gs.tutorial_seen)
	var tmp_save := "user://test_wave_d_save.json"
	if save_svc != null:
		save_svc.configure_paths(tmp_save, "user://test_wave_d_bkp", "user://test_wave_d_corrupt")

	# Contract 1: 4-step tutorial completes via real actions and marks tutorial_seen
	gs.selected_contract = 1
	gs.endless_mode = false
	gs.tutorial_seen = false
	var b1: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(b1)
	await process_frame
	await process_frame
	var ov1: TutorialOverlayScript = b1.hud.tutorial_overlay
	_check(ov1 != null and ov1.is_active() and ov1.current_step_id() == "open_guild", "contract 1 starts with open_guild tutorial")
	_check(not b1.hud.checklist_open, "legacy static checklist does not auto-open on contract 1")

	b1.hud.toggle_panel()
	_check(ov1.state == TutorialOverlayScript.StepState.COMPLETED, "opening guild panel completes open_guild")
	b1.hud.close_panel()
	ov1.step_animation(TutorialOverlayScript.COMPLETE_HOLD_S + 0.05)
	_check(ov1.current_step_id() == "recruit_unit", "advances to recruit_unit")

	b1._on_hud_spawn("swordsman")
	_check(ov1.state == TutorialOverlayScript.StepState.COMPLETED, "recruiting unit completes recruit_unit")
	ov1.step_animation(TutorialOverlayScript.COMPLETE_HOLD_S + 0.05)
	_check(ov1.current_step_id() == "command_squad", "advances to command_squad")
	_check(b1.camera.is_director_active(), "command_squad glides camera toward enemy approach")

	b1._on_world_right_click(Vector2(320.0, 180.0), true)
	_check(ov1.state == TutorialOverlayScript.StepState.COMPLETED, "issuing rally order completes command_squad")
	ov1.step_animation(TutorialOverlayScript.COMPLETE_HOLD_S + 0.05)
	_check(ov1.current_step_id() == "promote_rank", "advances to promote_rank")

	b1._on_promote()
	_check(ov1.state == TutorialOverlayScript.StepState.COMPLETED, "promote action completes promote_rank")
	ov1.step_animation(TutorialOverlayScript.COMPLETE_HOLD_S + 0.05)
	_check(not ov1.is_active() and gs.tutorial_seen, "finishing contract 1 tutorial sets GameState.tutorial_seen=true")

	# Reset helper works
	gs.reset_tutorial()
	_check(not gs.tutorial_seen, "reset_tutorial sets tutorial_seen back to false")

	b1.queue_free()
	await process_frame

	# Contract 6 (1-2S): 2-step drill + camera sweep
	gs.selected_contract = 6
	gs.endless_mode = false
	gs.tutorial_seen = false
	var b6: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(b6)
	await process_frame
	await process_frame
	var ov6: TutorialOverlayScript = b6.hud.tutorial_overlay
	_check(ov6.is_active() and ov6.current_step_id() == "tactical_order", "contract 6 starts with tactical_order drill")
	_check(b6.camera.is_director_active(), "contract 6 opens with interruptible dock camera sweep")
	b6._on_world_pan_dragged(Vector2(18.0, 0.0))
	_check(not b6.camera.is_director_active(), "player pan drag immediately cancels contract 6 camera sweep")
	b6.queue_free()
	await process_frame

	# Contract 5 (1-4): altar camera focus + story cue
	gs.selected_contract = 5
	gs.endless_mode = false
	var b5: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(b5)
	await process_frame
	await process_frame
	_check(b5.camera.is_director_active(), "contract 5 triggers altar camera focus cue")
	_check(b5.hud._story_cue_panel.visible, "contract 5 shows opening story cue")
	b5._on_world_pan_dragged(Vector2(-12.0, 4.0))
	_check(not b5.camera.is_director_active(), "player drag immediately cancels contract 5 altar cue")
	b5.queue_free()
	await process_frame

	# Restore isolated save/state
	gs.selected_contract = old_contract
	gs.endless_mode = old_endless
	gs.tutorial_seen = old_tut
	if save_svc != null:
		save_svc.configure_paths(old_save, old_bkp, old_corrupt)
	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))
