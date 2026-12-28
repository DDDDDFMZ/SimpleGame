class_name MapRenderer
extends Node2D

## Swappable map rendering component decoupled from simulation logic.
## Renders grid terrain via TileMapLayer (ground + elevation overlays) and
## renders smooth curved roads/rivers via Line2D splines. Can be replaced with
## a splatmap shader or hand-painted backdrop later with zero sim changes.

const TerrainTilesetFactoryScript := preload("res://view/terrain_tileset_factory.gd")

var ground_layer: TileMapLayer
var elevation_layer: TileMapLayer
var spline_container: Node2D
var props_layer: Node2D

var _char_to_coord: Dictionary = {}
var _elevation_coord: Vector2i = Vector2i(0, 1)
var _ramp_coord: Vector2i = Vector2i(1, 1)
var _current_key: String = ""
var _cell_size: int = 20


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ground_layer = TileMapLayer.new()
	ground_layer.name = "GroundLayer"
	ground_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(ground_layer)

	elevation_layer = TileMapLayer.new()
	elevation_layer.name = "ElevationLayer"
	elevation_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	elevation_layer.z_index = 1
	add_child(elevation_layer)

	spline_container = Node2D.new()
	spline_container.name = "SplineContainer"
	spline_container.z_index = 2
	add_child(spline_container)

	props_layer = Node2D.new()
	props_layer.name = "PropsLayer"
	props_layer.y_sort_enabled = true
	props_layer.z_index = 3
	add_child(props_layer)


func load_map(map: Dictionary) -> void:
	var rows: Array = map.get("terrain_rows", [])
	if rows.is_empty():
		return
	var cell_size := maxi(8, int(round(float(map.get("cell_size", 20.0)))))
	var splines: Array = map.get("splines", [])
	var key := "%s|%d|%d|%d|%s" % [String(map.get("id", "")), cell_size, rows.size(), splines.size(), str(rows.hash())]
	if key == _current_key:
		return
	_current_key = key
	_cell_size = cell_size
	var bundle: Dictionary = TerrainTilesetFactoryScript.get_bundle(map.get("terrain_defs", []), cell_size)
	var tileset: TileSet = bundle["tileset"]
	_char_to_coord = bundle["char_to_coord"]
	_elevation_coord = bundle["elevation_coord"]
	_ramp_coord = bundle["ramp_coord"]

	ground_layer.tile_set = tileset
	elevation_layer.tile_set = tileset
	ground_layer.clear()
	elevation_layer.clear()

	var elev_cells: Variant = map.get("elevation_cells", PackedByteArray())
	var ramp_cells: Variant = map.get("ramp_cells", PackedByteArray())
	var cols: int = String(rows[0]).length()
	for y in range(rows.size()):
		var row := String(rows[y])
		for x in range(row.length()):
			var ch := row.substr(x, 1)
			var coord: Vector2i = _char_to_coord.get(ch, Vector2i(0, 0))
			ground_layer.set_cell(Vector2i(x, y), 0, coord)
			var idx := y * cols + x
			if ramp_cells is PackedByteArray and idx < ramp_cells.size() and ramp_cells[idx] != 0:
				elevation_layer.set_cell(Vector2i(x, y), 0, _ramp_coord)
			elif elev_cells is PackedByteArray and idx < elev_cells.size() and elev_cells[idx] > 0:
				elevation_layer.set_cell(Vector2i(x, y), 0, _elevation_coord)

	_rebuild_splines(splines)


func set_cell_char(cell: Vector2i, ch: String) -> void:
	if _char_to_coord.is_empty():
		return
	var coord: Vector2i = _char_to_coord.get(ch, Vector2i(0, 0))
	ground_layer.set_cell(cell, 0, coord)
	if ch == "h":
		elevation_layer.set_cell(cell, 0, _elevation_coord)
	else:
		elevation_layer.erase_cell(cell)
	_current_key = ""


func clear_map() -> void:
	_current_key = ""
	ground_layer.clear()
	elevation_layer.clear()
	for child in spline_container.get_children():
		child.queue_free()


func _rebuild_splines(splines: Array) -> void:
	for child in spline_container.get_children():
		child.queue_free()
	for spline in splines:
		if not (spline is Dictionary):
			continue
		var line := Line2D.new()
		line.width = maxf(6.0, float(spline.get("width", 40.0)))
		line.joint_mode = Line2D.LINE_JOINT_ROUND
		line.begin_cap_mode = Line2D.LINE_CAP_ROUND
		line.end_cap_mode = Line2D.LINE_CAP_ROUND
		var kind := String(spline.get("type", "road"))
		line.default_color = Color("#294C66") if kind == "river" else Color("#736857")
		for raw_pt in spline.get("points", []):
			if raw_pt is Array and raw_pt.size() >= 2:
				line.add_point(Vector2(float(raw_pt[0]), float(raw_pt[1])))
			elif raw_pt is Vector2:
				line.add_point(raw_pt)
		if line.get_point_count() >= 2:
			spline_container.add_child(line)
		else:
			line.queue_free()
