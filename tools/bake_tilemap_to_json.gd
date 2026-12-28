extends SceneTree

## Utility to bake a Godot TileMapLayer scene (.tscn) into a v4 layered map JSON.
## Usage:
##   godot --headless --path . --script tools/bake_tilemap_to_json.gd -- --scene=res://maps/foo.tscn --out=res://data/maps/foo.json

func _initialize() -> void:
	var scene_path := ""
	var out_path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--scene="):
			scene_path = arg.substr("--scene=".length())
		elif arg.begins_with("--out="):
			out_path = arg.substr("--out=".length())
	if scene_path == "" or out_path == "":
		print("Usage: --scene=res://path/to/map.tscn --out=res://data/maps/out.json")
		quit(0)
		return
	var packed := load(scene_path)
	if packed == null or not (packed is PackedScene):
		printerr("Cannot load scene: " + scene_path)
		quit(1)
		return
	var inst: Node = packed.instantiate()
	var ground_layer := inst.get_node_or_null("GroundLayer") as TileMapLayer
	if ground_layer == null:
		printerr("Scene missing GroundLayer TileMapLayer node")
		inst.queue_free()
		quit(1)
		return
	var used := ground_layer.get_used_rect()
	var cell_size := 20.0
	var ground_rows: Array = []
	var elev_rows: Array = []
	var cover_rows: Array = []
	var elev_layer := inst.get_node_or_null("ElevationLayer") as TileMapLayer
	var cover_layer := inst.get_node_or_null("CoverLayer") as TileMapLayer
	for y in range(used.position.y, used.end.y):
		var g := ""
		var e := ""
		var c := ""
		for x in range(used.position.x, used.end.x):
			var cell := Vector2i(x, y)
			var g_atlas := ground_layer.get_cell_atlas_coords(cell)
			g += "." if g_atlas.x == 0 else ("," if g_atlas.x == 1 else ("s" if g_atlas.x == 3 else ("~" if g_atlas.x == 7 else ".")))
			if elev_layer != null and elev_layer.get_cell_source_id(cell) >= 0:
				var ea := elev_layer.get_cell_atlas_coords(cell)
				e += "r" if ea.x == 1 else "1"
			else:
				e += "0"
			if cover_layer != null and cover_layer.get_cell_source_id(cell) >= 0:
				var ca := cover_layer.get_cell_atlas_coords(cell)
				c += "g" if ca.x == 0 else ("f" if ca.x == 1 else "#")
			else:
				c += "."
		ground_rows.append(g)
		elev_rows.append(e)
		cover_rows.append(c)
	var out := {
		"version": 4,
		"id": out_path.get_file().get_basename(),
		"name_cn": out_path.get_file().get_basename(),
		"world": {"width": float(used.size.x) * cell_size, "height": float(used.size.y) * cell_size, "cell": cell_size},
		"grid": {"ground": ground_rows, "elevation": elev_rows, "cover": cover_rows},
		"splines": [],
		"regions": [],
		"bases": [],
		"spawns": [],
		"props": [],
	}
	var file := FileAccess.open(out_path, FileAccess.WRITE)
	if file == null:
		printerr("Cannot write: " + out_path)
		inst.queue_free()
		quit(1)
		return
	file.store_string(JSON.stringify(out, "\t"))
	file.close()
	inst.queue_free()
	print("BAKED v4 MAP -> " + out_path)
	quit(0)
