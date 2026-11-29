extends SceneTree


func _initialize() -> void:
	var gs := root.get_node_or_null("GameState")
	if gs == null:
		printerr("GameState autoload missing")
		quit(1)
		return
	# Let the GameState autoload finish its first load before simulating first launch.
	await process_frame
	# First launch should prompt for an origin before the contract board is usable.
	gs.origin_chosen = false
	gs.factions_unlocked = false
	var select_scene: Node = load("res://main/level_select.tscn").instantiate()
	root.add_child(select_scene)
	await process_frame
	if not select_scene.origin_panel.visible:
		printerr("origin panel should open on first launch")
		quit(1)
		return
	gs.origin_chosen = true
	select_scene.origin_panel.visible = false
	select_scene.queue_redraw()
	select_scene._open_settings()
	if not select_scene.settings_panel.visible:
		printerr("settings overlay should open")
		quit(1)
		return
	select_scene.settings_panel.close()
	await process_frame
	select_scene._start_contract(1)
	await process_frame
	if not select_scene.expedition_panel.visible:
		printerr("expedition panel should open for node 1")
		quit(1)
		return
	if select_scene.expedition_panel.is_choice:
		printerr("node 1 should be a fixed-issuer confirmation")
		quit(1)
		return
	select_scene.expedition_panel._confirm()
	await process_frame
	await process_frame
	var current := current_scene
	if current == null:
		printerr("no current scene after start")
		quit(1)
		return
	if current.name != "Battle":
		printerr("expected Battle scene, got ", current.name)
		quit(1)
		return
	if gs.selected_contract != 1:
		printerr("selected contract should be 1")
		quit(1)
		return
	print("FLOW PASS scene=", current.name)
	quit(0)
