class_name TerrainTilesetFactory
extends RefCounted

## Generates a cached Godot TileSet from TerrainDefs using MapPalette's procedural
## tile painter. Future art upgrades can swap the generated atlas texture for a
## hand-painted PNG TileSet with zero changes to simulation code.

const MapPaletteScript := preload("res://view/map_palette.gd")
const TerrainDefsScript := preload("res://sim/terrain_defs.gd")

static var _cache: Dictionary = {}


static func get_bundle(defs_array: Array, cell_size: int = 20) -> Dictionary:
	var list := defs_array
	if list.is_empty():
		var fallback = TerrainDefsScript.new()
		list = fallback.as_array()
	var key := "%d|%d" % [cell_size, list.size()]
	if _cache.has(key):
		return _cache[key]

	var tile_px := maxi(8, cell_size)
	var count := maxi(1, list.size())
	var image := Image.create(count * tile_px, tile_px * 2, false, Image.FORMAT_RGBA8)
	image.fill(Color(0, 0, 0, 0))

	var char_to_coord := {}
	for i in range(list.size()):
		var entry: Dictionary = list[i]
		var ch := String(entry.get("char", ""))
		var base := Color(String(entry.get("color", "#3B4A3D")))
		var pattern := String(entry.get("pattern", "open"))
		MapPaletteScript.paint_tile_into(image, i * tile_px, 0, tile_px, base, pattern, i, 0)
		char_to_coord[ch] = Vector2i(i, 0)

	# Row 1: elevation overlay rim (coord (0,1)) and ramp marker (coord (1,1))
	for py in range(tile_px):
		for px in range(tile_px):
			var rim := Color(1.0, 0.96, 0.80, 0.12)
			if py < 2:
				rim = Color(1.0, 0.95, 0.78, 0.28)
			elif py >= tile_px - 2:
				rim = Color(0.0, 0.0, 0.0, 0.30)
			image.set_pixel(px, tile_px + py, rim)
	if count >= 2:
		for py in range(tile_px):
			for px in range(tile_px):
				var stripe := Color(0.85, 0.78, 0.56, 0.26) if ((px + py) % 6 < 3) else Color(0.0, 0.0, 0.0, 0.0)
				image.set_pixel(tile_px + px, tile_px + py, stripe)

	var texture := ImageTexture.create_from_image(image)
	var atlas := TileSetAtlasSource.new()
	atlas.texture = texture
	atlas.texture_region_size = Vector2i(tile_px, tile_px)
	for i in range(list.size()):
		atlas.create_tile(Vector2i(i, 0))
	atlas.create_tile(Vector2i(0, 1))
	if count >= 2:
		atlas.create_tile(Vector2i(1, 1))

	var tileset := TileSet.new()
	tileset.tile_size = Vector2i(tile_px, tile_px)
	tileset.add_source(atlas, 0)

	var bundle := {
		"tileset": tileset,
		"char_to_coord": char_to_coord,
		"elevation_coord": Vector2i(0, 1),
		"ramp_coord": Vector2i(1, 1) if count >= 2 else Vector2i(0, 1),
	}
	_cache[key] = bundle
	return bundle
