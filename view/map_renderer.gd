class_name MapRenderer
extends Node2D

## Swappable map rendering component decoupled from simulation logic.
## Renders multi-variant grid terrain via TileMapLayer (ground + elevation overlays),
## dynamic neighbor edge transitions (3/4 cliff ledges, shorelines, road curbs,
## directional bridge railings), and styled curved road/river splines.

const TerrainTilesetFactoryScript := preload("res://view/terrain_tileset_factory.gd")
const WATER_SHADER_PATH := "res://assets/art/shaders/water_surface.gdshader"
const WATER_MASK_SUB := 4
const WATER_NONE := 0
const WATER_POND := 1
const WATER_RIVER := 2

static var _shared_noise_tex: ImageTexture = null

var ground_layer: TileMapLayer
var elevation_layer: TileMapLayer
var water_overlay: ColorRect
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
var _water_mat: ShaderMaterial
var _water_meta_tex: ImageTexture
var _water_sdf_tex: ImageTexture
var _last_water_analysis: Dictionary = {}
var _water_time: float = 0.0
var _water_mask_dirty: bool = false
var _water_profile: String = "ash_afternoon"
var visual_paused: bool = false


static func clear_cache() -> void:
	_shared_noise_tex = null


static func _period_hash(x: int, y: int, period: int, seed_offset: int) -> float:
	var px := posmod(x, period)
	var py := posmod(y, period)
	var h: int = (px * 374761393 + py * 668265263 + seed_offset * 1442695041) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float((h ^ (h >> 16)) & 0xffff) / 65535.0


static func _tileable_value_noise(u: float, v: float, period: int, seed_offset: int) -> float:
	var fx := u * float(period)
	var fy := v * float(period)
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	var tx := fx - float(ix)
	var ty := fy - float(iy)
	var sx := tx * tx * (3.0 - 2.0 * tx)
	var sy := ty * ty * (3.0 - 2.0 * ty)
	var a := _period_hash(ix, iy, period, seed_offset)
	var b := _period_hash(ix + 1, iy, period, seed_offset)
	var c := _period_hash(ix, iy + 1, period, seed_offset)
	var d := _period_hash(ix + 1, iy + 1, period, seed_offset)
	return lerpf(lerpf(a, b, sx), lerpf(c, d, sx), sy)


static func _get_seamless_noise_tex() -> ImageTexture:
	if _shared_noise_tex != null:
		return _shared_noise_tex
	const SZ := 128
	var data := PackedByteArray()
	data.resize(SZ * SZ * 4)
	for y in range(SZ):
		var v := float(y) / float(SZ)
		for x in range(SZ):
			var u := float(x) / float(SZ)
			var r := _tileable_value_noise(u, v, 8, 11) * 0.62 + _tileable_value_noise(u, v, 16, 23) * 0.38
			var g := _tileable_value_noise(u, v, 16, 37) * 0.55 + _tileable_value_noise(u, v, 32, 53) * 0.45
			var b := _tileable_value_noise(u, v, 4, 71) * 0.65 + _tileable_value_noise(u, v, 8, 97) * 0.35
			var o := (y * SZ + x) * 4
			data[o] = int(round(clampf(r, 0.0, 1.0) * 255.0))
			data[o + 1] = int(round(clampf(g, 0.0, 1.0) * 255.0))
			data[o + 2] = int(round(clampf(b, 0.0, 1.0) * 255.0))
			data[o + 3] = 255
	var img := Image.create_from_data(SZ, SZ, false, Image.FORMAT_RGBA8, data)
	_shared_noise_tex = ImageTexture.create_from_image(img)
	return _shared_noise_tex


static func classify_water_components(rows: Array) -> Dictionary:
	var h := rows.size()
	var w := String(rows[0]).length() if h > 0 else 0
	var total := w * h
	var cell_kind := PackedByteArray()
	var cell_flow_x := PackedFloat32Array()
	var cell_flow_y := PackedFloat32Array()
	cell_kind.resize(total)
	cell_flow_x.resize(total)
	cell_flow_y.resize(total)
	cell_kind.fill(WATER_NONE)
	cell_flow_x.fill(0.0)
	cell_flow_y.fill(0.0)
	var visited := PackedByteArray()
	visited.resize(total)
	visited.fill(0)
	var components: Array = []
	var river_count := 0
	var pond_count := 0
	if w == 0 or h == 0:
		return {
			"cell_kind": cell_kind,
			"cell_flow_x": cell_flow_x,
			"cell_flow_y": cell_flow_y,
			"components": components,
			"river_count": 0,
			"pond_count": 0,
		}
	for sy in range(h):
		var srow := String(rows[sy])
		for sx in range(mini(w, srow.length())):
			var sidx := sy * w + sx
			if visited[sidx] != 0 or srow.substr(sx, 1) != "~":
				continue
			var queue: Array[Vector2i] = [Vector2i(sx, sy)]
			visited[sidx] = 1
			var head := 0
			var water_cells: Array[Vector2i] = []
			var min_x := sx
			var max_x := sx
			var min_y := sy
			var max_y := sy
			var has_bridge := false
			var touches_edge := false
			while head < queue.size():
				var cur := queue[head]
				head += 1
				var ch := String(rows[cur.y]).substr(cur.x, 1)
				if ch == "~":
					water_cells.append(cur)
				elif ch == "b":
					has_bridge = true
				if cur.x < min_x: min_x = cur.x
				if cur.x > max_x: max_x = cur.x
				if cur.y < min_y: min_y = cur.y
				if cur.y > max_y: max_y = cur.y
				if cur.x == 0 or cur.y == 0 or cur.x == w - 1 or cur.y == h - 1:
					touches_edge = true
				for off in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = cur.x + off.x
					var ny: int = cur.y + off.y
					if nx < 0 or ny < 0 or nx >= w or ny >= h:
						continue
					var nidx := ny * w + nx
					if visited[nidx] != 0:
						continue
					var nrow := String(rows[ny])
					if nx >= nrow.length():
						continue
					var nch := nrow.substr(nx, 1)
					if nch == "~" or nch == "b":
						visited[nidx] = 1
						queue.append(Vector2i(nx, ny))
			var bw := max_x - min_x + 1
			var bh := max_y - min_y + 1
			var long_span := maxi(bw, bh)
			var short_span := mini(bw, bh)
			var aspect := float(long_span) / float(maxi(1, short_span))
			var is_river := (has_bridge and long_span >= 6) or (aspect >= 2.2 and long_span >= 6) or (touches_edge and long_span >= 8)
			var kind := WATER_RIVER if is_river else WATER_POND
			var flow := Vector2.ZERO
			if is_river:
				flow = Vector2(0.0, 1.0) if bh >= bw else Vector2(1.0, 0.0)
				river_count += 1
			else:
				pond_count += 1
			for wc in water_cells:
				var idx := wc.y * w + wc.x
				cell_kind[idx] = kind
				cell_flow_x[idx] = flow.x
				cell_flow_y[idx] = flow.y
			components.append({
				"kind": "river" if is_river else "pond",
				"water_count": water_cells.size(),
				"width": bw,
				"height": bh,
				"aspect": aspect,
				"has_bridge": has_bridge,
				"touches_edge": touches_edge,
				"flow_dir": flow,
			})
	return {
		"cell_kind": cell_kind,
		"cell_flow_x": cell_flow_x,
		"cell_flow_y": cell_flow_y,
		"components": components,
		"river_count": river_count,
		"pond_count": pond_count,
	}


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ground_layer = TileMapLayer.new()
	ground_layer.name = "GroundLayer"
	ground_layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(ground_layer)

	water_overlay = ColorRect.new()
	water_overlay.name = "WaterSurfaceOverlay"
	water_overlay.z_index = 1
	water_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	water_overlay.color = Color.WHITE
	water_overlay.visible = false
	var wshader: Shader = null
	if ResourceLoader.exists(WATER_SHADER_PATH):
		wshader = load(WATER_SHADER_PATH) as Shader
	if wshader == null:
		var code := FileAccess.get_file_as_string(WATER_SHADER_PATH)
		if not code.is_empty():
			var s := Shader.new()
			s.code = code
			wshader = s
	if wshader != null:
		_water_mat = ShaderMaterial.new()
		_water_mat.shader = wshader
		water_overlay.material = _water_mat
		apply_water_profile("ash_afternoon")
	add_child(water_overlay)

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
	var wp := String(map.get("water_profile", ""))
	if wp == "":
		wp = String(map.get("atmosphere", "ash_afternoon"))
	if wp == "":
		wp = "ash_afternoon"
	var key := "%s|%d|%d|%d|%s|%s" % [String(map.get("id", "")), cell_size, rows.size(), splines.size(), wp, str(rows.hash())]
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
	apply_water_profile(wp)
	_rebuild_water_mask()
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
	_water_mask_dirty = true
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
	if water_overlay != null:
		water_overlay.visible = false
	_water_meta_tex = null
	_water_sdf_tex = null
	_last_water_analysis = {}
	_water_mask_dirty = false
	if _water_mat != null:
		_water_mat.set_shader_parameter("u_water_meta", null)
		_water_mat.set_shader_parameter("u_water_sdf", null)
		_water_mat.set_shader_parameter("u_noise_tex", null)
	transition_overlay.queue_redraw()


func _process(delta: float) -> void:
	if _water_mask_dirty and not _rows.is_empty():
		_water_mask_dirty = false
		_rebuild_water_mask()
	if visual_paused or _rows.is_empty() or water_overlay == null or not water_overlay.visible:
		return
	_water_time += delta
	if _water_mat != null:
		_water_mat.set_shader_parameter("u_time", _water_time)


func _exit_tree() -> void:
	clear_map()
	if water_overlay != null:
		water_overlay.material = null
	_water_mat = null
	_water_meta_tex = null
	_water_sdf_tex = null
	if transition_overlay != null:
		transition_overlay.renderer = null


func get_water_profile() -> String:
	return _water_profile


func get_last_water_analysis() -> Dictionary:
	return _last_water_analysis


func apply_water_profile(profile_name: String) -> void:
	var key := profile_name.strip_edges()
	if key == "night_mist" or key == "sunken_tide":
		key = "altar_storm"
	if not (key in ["harbor_dusk", "ash_afternoon", "mist_dusk", "storm_gorge", "night_raid", "altar_storm"]):
		key = "ash_afternoon"
	_water_profile = key
	if _water_mat == null:
		return
	var deep := Color(0.11, 0.21, 0.28, 1.0)
	var shallow := Color(0.20, 0.34, 0.42, 1.0)
	var bank_shadow := Color(0.05, 0.09, 0.13, 0.52)
	var foam := Color(0.76, 0.84, 0.88, 0.72)
	var glint := Color(0.92, 0.94, 0.90, 0.46)
	var aether := Color(0.18, 0.58, 0.60, 0.0)
	var flow_speed := 0.16
	var wave_strength := 0.42
	var pond_activity := 0.40
	match key:
		"harbor_dusk":
			deep = Color(0.12, 0.20, 0.28, 1.0)
			shallow = Color(0.24, 0.35, 0.42, 1.0)
			bank_shadow = Color(0.07, 0.08, 0.11, 0.50)
			foam = Color(0.84, 0.80, 0.72, 0.68)
			glint = Color(0.98, 0.86, 0.62, 0.52)
			flow_speed = 0.14
			wave_strength = 0.40
			pond_activity = 0.35
		"ash_afternoon":
			deep = Color(0.12, 0.22, 0.28, 1.0)
			shallow = Color(0.22, 0.36, 0.42, 1.0)
			bank_shadow = Color(0.06, 0.09, 0.12, 0.48)
			foam = Color(0.78, 0.84, 0.85, 0.66)
			glint = Color(0.94, 0.92, 0.84, 0.42)
			flow_speed = 0.15
			wave_strength = 0.38
			pond_activity = 0.32
		"mist_dusk":
			deep = Color(0.10, 0.17, 0.24, 1.0)
			shallow = Color(0.18, 0.28, 0.36, 1.0)
			bank_shadow = Color(0.04, 0.07, 0.11, 0.55)
			foam = Color(0.68, 0.76, 0.82, 0.58)
			glint = Color(0.80, 0.86, 0.92, 0.34)
			flow_speed = 0.10
			wave_strength = 0.32
			pond_activity = 0.28
		"storm_gorge":
			deep = Color(0.08, 0.16, 0.23, 1.0)
			shallow = Color(0.16, 0.30, 0.38, 1.0)
			bank_shadow = Color(0.03, 0.06, 0.10, 0.58)
			foam = Color(0.82, 0.88, 0.92, 0.82)
			glint = Color(0.92, 0.96, 1.0, 0.54)
			flow_speed = 0.28
			wave_strength = 0.58
			pond_activity = 0.75
		"night_raid":
			deep = Color(0.06, 0.11, 0.19, 1.0)
			shallow = Color(0.12, 0.20, 0.30, 1.0)
			bank_shadow = Color(0.02, 0.04, 0.09, 0.60)
			foam = Color(0.58, 0.70, 0.80, 0.58)
			glint = Color(0.72, 0.82, 0.94, 0.38)
			flow_speed = 0.16
			wave_strength = 0.42
			pond_activity = 0.65
		"altar_storm":
			deep = Color(0.07, 0.15, 0.20, 1.0)
			shallow = Color(0.14, 0.27, 0.32, 1.0)
			bank_shadow = Color(0.03, 0.07, 0.10, 0.58)
			foam = Color(0.64, 0.80, 0.80, 0.68)
			glint = Color(0.74, 0.92, 0.90, 0.44)
			aether = Color(0.20, 0.62, 0.64, 0.22)
			flow_speed = 0.20
			wave_strength = 0.48
			pond_activity = 0.50
	_water_mat.set_shader_parameter("u_deep_color", deep)
	_water_mat.set_shader_parameter("u_shallow_color", shallow)
	_water_mat.set_shader_parameter("u_bank_shadow_color", bank_shadow)
	_water_mat.set_shader_parameter("u_foam_color", foam)
	_water_mat.set_shader_parameter("u_glint_color", glint)
	_water_mat.set_shader_parameter("u_aether_tint", aether)
	_water_mat.set_shader_parameter("u_flow_speed", flow_speed)
	_water_mat.set_shader_parameter("u_wave_strength", wave_strength)
	_water_mat.set_shader_parameter("u_pond_activity", pond_activity)


func _rebuild_water_mask() -> void:
	if water_overlay == null or _water_mat == null or _rows.is_empty() or _cols <= 0:
		return
	var rows_n := _rows.size()
	var has_water := false
	for y in range(rows_n):
		if _rows[y].contains("~"):
			has_water = true
			break
	if not has_water:
		water_overlay.visible = false
		_water_meta_tex = null
		_water_sdf_tex = null
		_last_water_analysis = {"river_count": 0, "pond_count": 0, "components": []}
		_water_mat.set_shader_parameter("u_water_meta", null)
		_water_mat.set_shader_parameter("u_water_sdf", null)
		_water_mat.set_shader_parameter("u_noise_tex", null)
		return

	_last_water_analysis = classify_water_components(_rows)
	var cell_kind: PackedByteArray = _last_water_analysis["cell_kind"]
	var cell_fx: PackedFloat32Array = _last_water_analysis["cell_flow_x"]
	var cell_fy: PackedFloat32Array = _last_water_analysis["cell_flow_y"]

	# Tile-resolution metadata texture (nearest-filtered): R=kind, G=flow_x, B=flow_y
	var meta_data := PackedByteArray()
	meta_data.resize(_cols * rows_n * 4)
	for i in range(_cols * rows_n):
		var k := cell_kind[i]
		var r_byte := 0
		if k == WATER_POND:
			r_byte = 128
		elif k == WATER_RIVER:
			r_byte = 255
		var o := i * 4
		meta_data[o] = r_byte
		meta_data[o + 1] = int(round(clampf(cell_fx[i] * 0.5 + 0.5, 0.0, 1.0) * 255.0))
		meta_data[o + 2] = int(round(clampf(cell_fy[i] * 0.5 + 0.5, 0.0, 1.0) * 255.0))
		meta_data[o + 3] = 255
	var meta_img := Image.create_from_data(_cols, rows_n, false, Image.FORMAT_RGBA8, meta_data)
	_water_meta_tex = ImageTexture.create_from_image(meta_img)

	# Sub-cell SDF texture (linear-filtered): distance from water sub-cells to nearest true land
	var mw := _cols * WATER_MASK_SUB
	var mh := rows_n * WATER_MASK_SUB
	var total := mw * mh
	var is_water := PackedByteArray()
	var d_water := PackedFloat32Array()
	is_water.resize(total)
	d_water.resize(total)
	const INF_D := 999.0
	for y in range(rows_n):
		var row := _rows[y]
		for x in range(row.length()):
			var ch := row.substr(x, 1)
			var w_flag := 1 if ch == "~" else 0
			var l_flag := 1 if (ch != "~" and ch != "b") else 0
			for sy in range(WATER_MASK_SUB):
				var py := y * WATER_MASK_SUB + sy
				var base_idx := py * mw + x * WATER_MASK_SUB
				for sx in range(WATER_MASK_SUB):
					var idx := base_idx + sx
					is_water[idx] = w_flag
					d_water[idx] = 0.0 if l_flag == 1 else INF_D
	_chamfer_pass(d_water, mw, mh)
	var sdf_data := PackedByteArray()
	sdf_data.resize(total * 4)
	for i in range(total):
		var g_norm := clampf(d_water[i] / 10.0, 0.0, 1.0) if is_water[i] == 1 else 0.0
		var b_byte := int(round(g_norm * 255.0))
		var o := i * 4
		sdf_data[o] = b_byte
		sdf_data[o + 1] = b_byte
		sdf_data[o + 2] = 0
		sdf_data[o + 3] = 255
	var sdf_img := Image.create_from_data(mw, mh, false, Image.FORMAT_RGBA8, sdf_data)
	_water_sdf_tex = ImageTexture.create_from_image(sdf_img)

	var world_sz := Vector2(float(_cols * _cell_size), float(rows_n * _cell_size))
	water_overlay.position = Vector2.ZERO
	water_overlay.size = world_sz
	water_overlay.visible = true
	_water_mat.set_shader_parameter("u_water_meta", _water_meta_tex)
	_water_mat.set_shader_parameter("u_water_sdf", _water_sdf_tex)
	_water_mat.set_shader_parameter("u_noise_tex", _get_seamless_noise_tex())
	_water_mat.set_shader_parameter("u_world_size", world_sz)
	_water_mat.set_shader_parameter("u_time", _water_time)


func _chamfer_pass(dist: PackedFloat32Array, w: int, h: int) -> void:
	const ORTHO := 1.0
	const DIAG := 1.41421356
	for y in range(h):
		var row_off := y * w
		for x in range(w):
			var idx := row_off + x
			var best := dist[idx]
			if x > 0:
				best = minf(best, dist[idx - 1] + ORTHO)
			if y > 0:
				var up := idx - w
				best = minf(best, dist[up] + ORTHO)
				if x > 0:
					best = minf(best, dist[up - 1] + DIAG)
				if x + 1 < w:
					best = minf(best, dist[up + 1] + DIAG)
			dist[idx] = best
	for y in range(h - 1, -1, -1):
		var row_off := y * w
		for x in range(w - 1, -1, -1):
			var idx := row_off + x
			var best := dist[idx]
			if x + 1 < w:
				best = minf(best, dist[idx + 1] + ORTHO)
			if y + 1 < h:
				var dn := idx + w
				best = minf(best, dist[dn] + ORTHO)
				if x + 1 < w:
					best = minf(best, dist[dn + 1] + DIAG)
				if x > 0:
					best = minf(best, dist[dn - 1] + DIAG)
			dist[idx] = best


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

				# 2. Road curb edges where '.' meets non-road/non-bridge
				if ch == ".":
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

				# 3. Directional bridge railings (horizontal vs vertical)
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
