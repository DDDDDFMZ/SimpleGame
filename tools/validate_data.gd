extends SceneTree


func _initialize() -> void:
	var data := GameData.new()
	var ok := data.load_all()
	if ok and data.errors.is_empty():
		print("DATA VALID: units=%d guilds=%d maps=%d levels=%d origins=%d factions=%d nodes=%d" % [data.unit_defs.size(), data.guild_defs.size(), data.get_map_count(), data.level_paths.size(), data.origin_defs.size(), data.faction_defs.size(), data.campaign_nodes.size()])
		quit(0)
	else:
		for err in data.errors:
			printerr(err)
		quit(1)
