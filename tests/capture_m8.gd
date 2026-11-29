extends SceneTree


func _initialize() -> void:
	var dir := ProjectSettings.globalize_path("res://build")
	DirAccess.make_dir_recursive_absolute(dir)
	var gs := root.get_node_or_null("GameState")
	if gs != null:
		gs.origin_chosen = true
		gs.origin_id = "iron_veteran"
		gs.factions_unlocked = true
		gs.endless_unlocked = true
		gs.stars = {"1": 3, "2": 3, "3": 2, "4": 2, "5": 1}
		gs.faction_trust["crown"] = 3
		gs.faction_trust["freeports"] = 3
	var errors: Array = []

	var select_scene: Node = load("res://main/level_select.tscn").instantiate()
	root.add_child(select_scene)
	await process_frame
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	errors.append(root.get_texture().get_image().save_png(dir.path_join("m8_level_select.png")))
	select_scene._start_contract(1)
	await create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	errors.append(root.get_texture().get_image().save_png(dir.path_join("m8_prep_fixed.png")))
	select_scene.expedition_panel.close()
	select_scene._start_contract(4)
	await create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	errors.append(root.get_texture().get_image().save_png(dir.path_join("m8_prep_noble.png")))
	select_scene.expedition_panel.close()
	select_scene._start_endless()
	await create_timer(0.2).timeout
	await RenderingServer.frame_post_draw
	errors.append(root.get_texture().get_image().save_png(dir.path_join("m8_prep_endless.png")))
	select_scene.expedition_panel.close()
	select_scene.queue_free()
	await process_frame

	if gs != null:
		gs.selected_contract = 1
		gs.endless_mode = false
		gs.set_patron("")
		gs.set_contract_term("")
		gs.set_support_selection([])
	var battle: Node = load("res://scenes/battle.tscn").instantiate()
	root.add_child(battle)
	await process_frame
	var sim = battle.sim
	var hud: Control = battle.get_node("HUD/Root")
	hud.checklist_open = false
	hud.queue_redraw()
	var was_economy: bool = sim.economy_enabled
	sim.economy_enabled = false
	for def_id in ["swordsman", "knight", "spearman", "rogue", "archer", "mage", "cleric", "catapult"]:
		sim._spawn_unit(BattleSim.PLAYER, 0, def_id, false, false, 0, true)
	sim.economy_enabled = was_economy
	for i in range(4):
		sim.tick()
	var ids: Array = []
	for u in sim.units:
		if u.team == BattleSim.PLAYER:
			ids.append(u.id)
	sim.queue_move_squad(ids, Vector2(620, 450))
	for i in range(130):
		sim.tick()
	battle.selected_ids = ids
	battle._update_selection_view()
	battle.camera.jump_to(Vector2(520, 450))
	battle.camera.set_zoom_level(1.0)
	hud.set_camera(battle.camera.camera_pos(), battle.camera.zoom_level, false)
	hud.queue_redraw()
	await create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	errors.append(root.get_texture().get_image().save_png(dir.path_join("m8_battle_formation.png")))
	battle.queue_free()
	await process_frame

	var editor: Node = load("res://main/map_editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	await create_timer(0.3).timeout
	await RenderingServer.frame_post_draw
	errors.append(root.get_texture().get_image().save_png(dir.path_join("m8_map_editor.png")))
	for error in errors:
		print("screenshot error: ", error)
	print("M8 CAPTURE DONE")
	quit(0)
