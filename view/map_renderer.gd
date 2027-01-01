class_name MapRenderer
extends Node2D

## Swappable map rendering component decoupled from simulation logic.
## Renders multi-variant grid terrain via TileMapLayer (ground + elevation overlays),
## dynamic neighbor edge transitions (3/4 cliff ledges, shorelines, road curbs,
## directional bridge railings), and styled curved road/river splines.

const TerrainTilesetFactoryScript := preload("res://view/terrain_tileset_factory.gd")

var ground_layer: TileMapLayer
var elevation_layer: TileMapLayer
var spline_container: Node2D
var transition_overlay: _TransitionOverlay
var props_layer: Node2D

var _char_to_coord: Dictionary = {}
var _char_to_variants: Dictionary = {}
var _elevation_coord: Vector2i = Vector2i(0, 4)
var _ramp_coord: Vector2i = Vector2i(1, 4)
var _current_key: String = ""
var _cell_size: int = 20
var _rows: Array[String] = []
var _elev_cells: PackedByteArray = PackedByteArray()
var _ramp_cells: PackedByteArray = PackedByteArray()
var _cols: int = 0
var _water_anim_timer: float = 0.0
var _water_phase: int = 0
var visual_paused: bool = false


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
	spline_container.z_index = 1
	add_child(spline_container)

	transition_overlay = _TransitionOverlay.new()
	transition_overlay.name = "TransitionOverlay"
	transition_overlay.renderer = self
	transition_overlay.z_index = 2
	add_child(transition_overlay)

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
	_char_to_variants = bundle.get("char_to_variants", {})
	_elevation_coord = bundle["elevation_coord"]
	_ramp_coord = bundle["ramp_coord"]

	ground_layer.tile_set = tileset
	elevation_layer.tile_set = tileset
	ground_layer.clear()
	elevation_layer.clear()

	_rows.clear()
	_cols = String(rows[0]).length()
	var elev_raw: Variant = map.get("elevation_cells", PackedByteArray())
	var ramp_raw: Variant = map.get("ramp_cells", PackedByteArray())
	_elev_cells = elev_raw.duplicate() if elev_raw is PackedByteArray else PackedByteArray()
	_ramp_cells = ramp_raw.duplicate() if ramp_raw is PackedByteArray else PackedByteArray()

	for y in range(rows.size()):
		var row := String(rows[y])
		_rows.append(row)
		for x in range(row.length()):
			var ch := row.substr(x, 1)
			ground_layer.set_cell(Vector2i(x, y), 0, _variant_coord(ch, x, y))
			var idx := y * _cols + x
			if idx < _ramp_cells.size() and _ramp_cells[idx] != 0:
				elevation_layer.set_cell(Vector2i(x, y), 0, _ramp_coord)
			elif idx < _elev_cells.size() and _elev_cells[idx] > 0:
				elevation_layer.set_cell(Vector2i(x, y), 0, _elevation_coord)

	_rebuild_splines(splines)
	transition_overlay.queue_redraw()


func set_cell_char(cell: Vector2i, ch: String) -> void:
	if _char_to_coord.is_empty():
		return
	ground_layer.set_cell(cell, 0, _variant_coord(ch, cell.x, cell.y))
	if ch == "h":
		elevation_layer.set_cell(cell, 0, _elevation_coord)
	else:
		elevation_layer.erase_cell(cell)
	if cell.y >= 0 and cell.y < _rows.size():
		var row: String = _rows[cell.y]
		if cell.x >= 0 and cell.x < row.length():
			_rows[cell.y] = row.substr(0, cell.x) + ch + row.substr(cell.x + 1)
		var idx := cell.y * _cols + cell.x
		if idx >= 0 and idx < _elev_cells.size():
			_elev_cells[idx] = 1 if ch == "h" else 0
	_current_key = ""
	transition_overlay.queue_redraw()


func clear_map() -> void:
	_current_key = ""
	_rows.clear()
	_elev_cells = PackedByteArray()
	_ramp_cells = PackedByteArray()
	_cols = 0
	ground_layer.clear()
	elevation_layer.clear()
	ground_layer.tile_set = null
	elevation_layer.tile_set = null
	for child in spline_container.get_children():
		spline_container.remove_child(child)
		child.queue_free()
	transition_overlay.queue_redraw()


func _process(delta: float) -> void:
	if visual_paused or _rows.is_empty():
		return
	_water_anim_timer += delta
	if _water_anim_timer >= 0.55:
		_water_anim_timer = fmod(_water_anim_timer, 0.55)
		_water_phase = 1 - _water_phase
		if transition_overlay != null:
			transition_overlay.queue_redraw()


func _exit_tree() -> void:
	clear_map()
	if transition_overlay != null:
		transition_overlay.renderer = null


func _variant_coord(ch: String, x: int, y: int) -> Vector2i:
	var variants: Array = _char_to_variants.get(ch, [])
	if variants.is_empty():
		return _char_to_coord.get(ch, Vector2i(0, 0))
	var h: int = ((x * 73 + y * 179) ^ (x * 13)) & 0x7fffffff
	return variants[h % variants.size()]


func _cell_char(x: int, y: int) -> String:
	if y < 0 or y >= _rows.size():
		return ""
	var row := _rows[y]
	if x < 0 or x >= row.length():
		return ""
	return row.substr(x, 1)


func _cell_elev(x: int, y: int) -> int:
	if y < 0 or y >= _rows.size() or x < 0 or x >= _cols:
		return 0
	var idx := y * _cols + x
	if idx < _elev_cells.size() and _elev_cells[idx] > 0:
		return int(_elev_cells[idx])
	return 1 if _cell_char(x, y) == "h" else 0


func _rebuild_splines(splines: Array) -> void:
	for child in spline_container.get_children():
		spline_container.remove_child(child)
		child.queue_free()
	for spline in splines:
		if not (spline is Dictionary):
			continue
		var pts := PackedVector2Array()
		for raw_pt in spline.get("points", []):
			if raw_pt is Array and raw_pt.size() >= 2:
				pts.append(Vector2(float(raw_pt[0]), float(raw_pt[1])))
			elif raw_pt is Vector2:
				pts.append(raw_pt)
		if pts.size() < 2:
			continue
		var width := maxf(6.0, float(spline.get("width", 40.0)))
		var kind := String(spline.get("type", "road"))
		# Multi-pass styled spline (outer bank shadow + soft surface wash + subtle highlight track)
		var border := Line2D.new()
		border.width = width + 4.0
		border.joint_mode = Line2D.LINE_JOINT_ROUND
		border.begin_cap_mode = Line2D.LINE_CAP_ROUND
		border.end_cap_mode = Line2D.LINE_CAP_ROUND
		border.default_color = Color("#142836", 0.36) if kind == "river" else Color("#3A3228", 0.34)
		border.points = pts
		spline_container.add_child(border)

		var fill := Line2D.new()
		fill.width = width
		fill.joint_mode = Line2D.LINE_JOINT_ROUND
		fill.begin_cap_mode = Line2D.LINE_CAP_ROUND
		fill.end_cap_mode = Line2D.LINE_CAP_ROUND
		fill.default_color = Color("#20445C", 0.38) if kind == "river" else Color("#6E6453", 0.30)
		fill.points = pts
		spline_container.add_child(fill)

		var crest := Line2D.new()
		crest.width = maxf(2.0, width * 0.22)
		crest.joint_mode = Line2D.LINE_JOINT_ROUND
		crest.begin_cap_mode = Line2D.LINE_CAP_ROUND
		crest.end_cap_mode = Line2D.LINE_CAP_ROUND
		crest.default_color = Color("#5B8DA8", 0.24) if kind == "river" else Color("#8C806A", 0.22)
		crest.points = pts
		spline_container.add_child(crest)


class _TransitionOverlay extends Node2D:
	var renderer: MapRenderer

	func _draw() -> void:
		if renderer == null or renderer._rows.is_empty():
			return
		var s := float(renderer._cell_size)
		var rows := renderer._rows
		var h := rows.size()
		var cliff_dark := Color("#2B2626")
		var cliff_mid := Color("#463F39")
		var cliff_seam := Color("#1B171E")
		var cliff_shadow := Color(0.06, 0.04, 0.09, 0.42)
		var rim_hi := Color("#B8AC82", 0.65)
		var water_under := Color("#142A3A")
		var foam := Color("#5B8DA8", 0.80)
		var foam_hi := Color("#9CCBE0", 0.55)
		var curb_dark := Color("#423B30", 0.72)
		var curb_hi := Color("#8C806A", 0.42)
		var rail_ink := Color("#14101C")
		var rail_wood := Color("#6E4E2E")
		var rail_hi := Color("#B08B5B")
		var canopy_shadow := Color(0.05, 0.07, 0.06, 0.36)

		for y in range(h):
			var row: String = rows[y]
			var w := row.length()
			for x in range(w):
				var ch := row.substr(x, 1)
				var px := float(x) * s
				var py := float(y) * s
				var n_ch := renderer._cell_char(x, y - 1)
				var s_ch := renderer._cell_char(x, y + 1)
				var w_ch := renderer._cell_char(x - 1, y)
				var e_ch := renderer._cell_char(x + 1, y)

				# 1. Elevated high ground 3/4 south-facing cliff face & north bright rim
				var elev := renderer._cell_elev(x, y)
				if elev > 0:
					if y + 1 < h and renderer._cell_elev(x, y + 1) < elev:
						var ledge_h := maxf(5.0, roundf(s * 0.35))
						draw_rect(Rect2(px, py + s - 2.0, s, ledge_h), cliff_mid)
						draw_rect(Rect2(px, py + s + ledge_h - 4.0, s, 2.0), cliff_dark)
						draw_rect(Rect2(px, py + s - 2.0, s, 1.0), rim_hi)
						# Vertical rock seams
						var sx1 := px + float(((x * 7 + y * 3) % 5) + 3)
						var sx2 := px + float(((x * 11 + y * 5) % 6) + 11)
						draw_line(Vector2(sx1, py + s - 1.0), Vector2(sx1, py + s + ledge_h - 3.0), cliff_seam, 1.0)
						draw_line(Vector2(sx2, py + s), Vector2(sx2, py + s + ledge_h - 3.0), cliff_seam, 1.0)
						# Grounded cast shadow below cliff
						draw_rect(Rect2(px, py + s + ledge_h - 2.0, s, 3.0), cliff_shadow)
					if y > 0 and renderer._cell_elev(x, y - 1) < elev:
						draw_rect(Rect2(px, py, s, 2.0), rim_hi)
					if x > 0 and renderer._cell_elev(x - 1, y) < elev:
						draw_rect(Rect2(px, py, 2.0, s), Color("#B8AC82", 0.35))
					if x + 1 < w and renderer._cell_elev(x + 1, y) < elev:
						draw_rect(Rect2(px + s - 2.0, py, 2.0, s), Color(0.08, 0.06, 0.10, 0.42))

				# 2. Shoreline foam edges where water meets land (excluding bridges)
				if ch == "~":
					if n_ch != "" and n_ch != "~" and n_ch != "b":
						draw_rect(Rect2(px, py, s, 2.0), water_under)
						draw_rect(Rect2(px, py + 2.0, s, 1.0), foam)
						if (x + y) % 2 == 0:
							draw_rect(Rect2(px + 2.0, py + 2.0, 5.0, 1.0), foam_hi)
					if s_ch != "" and s_ch != "~" and s_ch != "b":
						draw_rect(Rect2(px, py + s - 2.0, s, 1.0), foam)
						draw_rect(Rect2(px, py + s - 1.0, s, 1.0), water_under)
					if w_ch != "" and w_ch != "~" and w_ch != "b":
						draw_rect(Rect2(px, py, 1.0, s), water_under)
						draw_rect(Rect2(px + 1.0, py, 1.0, s), foam)
					if e_ch != "" and e_ch != "~" and e_ch != "b":
						draw_rect(Rect2(px + s - 2.0, py, 1.0, s), foam)
						draw_rect(Rect2(px + s - 1.0, py, 1.0, s), water_under)
					# 2-frame pixel shimmer ripples
					var shift := 3.0 if renderer._water_phase == 1 else 0.0
					if (x * 3 + y * 5 + renderer._water_phase) % 4 == 0:
						draw_rect(Rect2(px + 3.0 + shift, py + 7.0, 5.0, 1.0), Color("#8CC4DC", 0.34))
					if (x * 7 + y * 2 + renderer._water_phase) % 5 == 0:
						draw_rect(Rect2(px + 10.0 - shift, py + 14.0, 4.0, 1.0), Color("#B4E0F0", 0.28))

				# 3. Road curb edges where '.' meets non-road/non-bridge
				elif ch == ".":
					if n_ch != "" and n_ch != "." and n_ch != "b":
						draw_rect(Rect2(px, py, s, 1.0), curb_dark)
						draw_rect(Rect2(px, py + 1.0, s, 1.0), curb_hi)
					if s_ch != "" and s_ch != "." and s_ch != "b":
						draw_rect(Rect2(px, py + s - 1.0, s, 1.0), curb_dark)
						draw_rect(Rect2(px, py + s - 2.0, s, 1.0), Color("#4F473A", 0.35))
					if w_ch != "" and w_ch != "." and w_ch != "b":
						draw_rect(Rect2(px, py, 1.0, s), curb_dark)
					if e_ch != "" and e_ch != "." and e_ch != "b":
						draw_rect(Rect2(px + s - 1.0, py, 1.0, s), curb_dark)

				# 4. Directional bridge railings (horizontal vs vertical)
				elif ch == "b":
					var water_ns := (n_ch == "~" or s_ch == "~")
					var water_ew := (w_ch == "~" or e_ch == "~")
					var span_h := water_ns or (not water_ew and (w_ch == "b" or w_ch == "." or e_ch == "b" or e_ch == "."))
					if span_h:
						if n_ch != "b":
							draw_rect(Rect2(px, py, s, 3.0), rail_ink)
							draw_rect(Rect2(px, py + 1.0, s, 1.0), rail_hi)
							draw_rect(Rect2(px + 1.0, py, 2.0, 3.0), rail_hi)
							draw_rect(Rect2(px + s - 3.0, py, 2.0, 3.0), rail_hi)
						if s_ch != "b":
							draw_rect(Rect2(px, py + s - 3.0, s, 3.0), rail_ink)
							draw_rect(Rect2(px, py + s - 2.0, s, 1.0), rail_wood)
							draw_rect(Rect2(px + 1.0, py + s - 4.0, 2.0, 4.0), rail_wood)
							draw_rect(Rect2(px + s - 3.0, py + s - 4.0, 2.0, 4.0), rail_wood)
					else:
						if w_ch != "b":
							draw_rect(Rect2(px, py, 3.0, s), rail_ink)
							draw_rect(Rect2(px + 1.0, py, 1.0, s), rail_hi)
							draw_rect(Rect2(px, py + 1.0, 3.0, 2.0), rail_hi)
							draw_rect(Rect2(px, py + s - 3.0, 3.0, 2.0), rail_hi)
						if e_ch != "b":
							draw_rect(Rect2(px + s - 3.0, py, 3.0, s), rail_ink)
							draw_rect(Rect2(px + s - 2.0, py, 1.0, s), rail_wood)
							draw_rect(Rect2(px + s - 3.0, py + 1.0, 3.0, 2.0), rail_wood)
							draw_rect(Rect2(px + s - 3.0, py + s - 3.0, 3.0, 2.0), rail_wood)

				# 5. Subtle forest canopy southern overhang shadow
				elif (ch == "#" or ch == "f") and s_ch != "" and s_ch != "#" and s_ch != "f" and s_ch != "~":
					draw_rect(Rect2(px, py + s, s, 3.0), canopy_shadow)
