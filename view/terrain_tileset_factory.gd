class_name TerrainTilesetFactory
extends RefCounted

## Generates a cached Godot TileSet from TerrainDefs using MapPalette's procedural
## tile painter with 4 organic variants per terrain character plus elevation/ramp overlays.

const MapPaletteScript := preload("res://view/map_palette.gd")
const TerrainDefsScript := preload("res://sim/terrain_defs.gd")

const VARIANT_COUNT := 4

static var _cache: Dictionary = {}


static func clear_cache() -> void:
	_cache.clear()


static func get_bundle(defs_array: Array, cell_size: int = 20) -> Dictionary:
	var list := defs_array
	if list.is_empty():
		var fallback = TerrainDefsScript.new()
		list = fallback.as_array()
	var key := "%d|%d|%s" % [cell_size, list.size(), str(list.hash())]
	if _cache.has(key):
		return _cache[key]

	var tile_px := maxi(8, cell_size)
	var count := maxi(1, list.size())
	var atlas_rows := VARIANT_COUNT + 1
	var image := Image.create(count * tile_px, tile_px * atlas_rows, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))

	var char_to_coord := {}
	var char_to_variants := {}
	for i in range(list.size()):
		var entry: Dictionary = list[i]
		var ch := String(entry.get("char", ""))
		var base := Color(String(entry.get("color", "#3B4A3D")))
		var pattern := String(entry.get("pattern", "open"))
		var coords: Array = []
		for v in range(VARIANT_COUNT):
			MapPaletteScript.paint_tile_into(image, i * tile_px, v * tile_px, tile_px, base, pattern, i * 3 + v * 7, v * 5 + 1)
			coords.append(Vector2i(i, v))
		char_to_coord[ch] = Vector2i(i, 0)
		char_to_variants[ch] = coords

	var overlay_row := VARIANT_COUNT
	var oy := overlay_row * tile_px
	# (0, overlay_row): subtle elevation rim highlight (top rim + inner warmth)
	for py in range(tile_px):
		for px in range(tile_px):
			var rim := Color(0.95, 0.90, 0.72, 0.08)
			if py == 0:
				rim = Color(1.0, 0.95, 0.78, 0.34)
			elif py == 1:
				rim = Color(0.96, 0.90, 0.72, 0.16)
			elif py >= tile_px - 2:
				rim = Color(0.08, 0.06, 0.11, 0.22)
			image.set_pixel(px, oy + py, rim)
	# (1, overlay_row): carved stone ramp treads
	if count >= 2:
		for py in range(tile_px):
			for px in range(tile_px):
				var tread := (py % 4 == 0)
				var edge := (px < 2 or px >= tile_px - 2)
				var col := Color(0.0, 0.0, 0.0, 0.0)
				if edge:
					col = Color(0.20, 0.18, 0.16, 0.45)
				elif tread:
					col = Color(0.92, 0.85, 0.65, 0.35)
				else:
					col = Color(0.50, 0.46, 0.38, 0.18)
				image.set_pixel(tile_px + px, oy + py, col)

	var texture := ImageTexture.create_from_image(image)
	var atlas := TileSetAtlasSource.new()
	atlas.texture = texture
	atlas.texture_region_size = Vector2i(tile_px, tile_px)
	for i in range(list.size()):
		for v in range(VARIANT_COUNT):
			atlas.create_tile(Vector2i(i, v))
	atlas.create_tile(Vector2i(0, overlay_row))
	if count >= 2:
		atlas.create_tile(Vector2i(1, overlay_row))

	var tileset := TileSet.new()
	tileset.tile_size = Vector2i(tile_px, tile_px)
	tileset.add_source(atlas, 0)

	var bundle := {
		"tileset": tileset,
		"char_to_coord": char_to_coord,
		"char_to_variants": char_to_variants,
		"elevation_coord": Vector2i(0, overlay_row),
		"ramp_coord": Vector2i(1, overlay_row) if count >= 2 else Vector2i(0, overlay_row),
	}
	_cache[key] = bundle
	return bundle
