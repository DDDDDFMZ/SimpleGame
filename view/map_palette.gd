class_name MapPalette
extends RefCounted

const TerrainDefsScript := preload("res://sim/terrain_defs.gd")
const TILE_PX := 8
const MAX_CACHE_ENTRIES := 8

static var _cache: Dictionary = {}
static var _cache_order: Array[String] = []


static func clear_cache() -> void:
	_cache.clear()
	_cache_order.clear()


static func texture(map: Dictionary) -> Texture2D:
	var rows: Array = map.get("terrain_rows", [])
	if rows.is_empty():
		return null
	var defs_by_char := {}
	var defs: Array = map.get("terrain_defs", [])
	for entry in defs:
		if entry is Dictionary:
			defs_by_char[String(entry.get("char", ""))] = entry
	if defs_by_char.is_empty():
		var fallback = TerrainDefsScript.new()
		for entry in fallback.as_array():
			defs_by_char[String(entry.get("char", ""))] = entry
	var key := "%s|%d|%d|%s" % [String(map.get("id", "map")), rows.size(), String(rows[0]).length(), str(rows.hash())]
	if _cache.has(key):
		_touch_cache_key(key)
		return _cache[key]
	var cols: int = maxi(1, String(rows[0]).length())
	var image := Image.create(cols * TILE_PX, rows.size() * TILE_PX, false, Image.FORMAT_RGBA8)
	image.fill(Color("#151A18"))
	for y in range(rows.size()):
		var row := String(rows[y])
		for x in range(cols):
			var ch := row.substr(x, 1)
			var entry: Dictionary = defs_by_char.get(ch, {})
			var base := Color(String(entry.get("color", "#3B4A3D")))
			var pattern := String(entry.get("pattern", "open"))
			paint_tile_into(image, x * TILE_PX, y * TILE_PX, TILE_PX, base, pattern, x, y)
	var tex := ImageTexture.create_from_image(image)
	_put_cache(key, tex)
	return tex


static func _touch_cache_key(key: String) -> void:
	var idx := _cache_order.find(key)
	if idx >= 0:
		_cache_order.remove_at(idx)
	_cache_order.append(key)


static func _put_cache(key: String, tex: Texture2D) -> void:
	while _cache.size() >= MAX_CACHE_ENTRIES and not _cache_order.is_empty():
		var oldest: String = _cache_order.pop_front()
		_cache.erase(oldest)
	_cache[key] = tex
	_touch_cache_key(key)


static func paint_tile_into(image: Image, ox: int, oy: int, tile_px: int, base: Color, pattern: String, gx: int, gy: int) -> void:
	var seed_value := (gx * 73856093) ^ (gy * 19349663)
	for py in range(tile_px):
		for px in range(tile_px):
			var n := float((seed_value + px * 131 + py * 197) % 1000) / 1000.0
			var color := base
			if pattern == "road" or pattern == "bridge":
				color = base.lightened(0.03 * n)
				if pattern == "bridge" and (py == maxi(1, int(tile_px * 0.25)) or py == mini(tile_px - 2, int(tile_px * 0.75))):
					color = base.darkened(0.18)
				if px == 0 or py == 0:
					color = base.darkened(0.08)
			elif pattern == "grass":
				if n > 0.84:
					color = base.lightened(0.12)
				elif n < 0.10:
					color = base.darkened(0.12)
			elif pattern == "swamp":
				if n > 0.76:
					color = base.lightened(0.08)
				elif n < 0.18:
					color = base.darkened(0.15)
			elif pattern == "water":
				var wave := sin(float(px + gx * 2) * 0.8 + float(py) * 0.3)
				color = base.lightened(0.05 + 0.04 * wave)
			elif pattern == "forest" or pattern == "dense_forest":
				if n > 0.78:
					color = base.lightened(0.10)
				elif n < 0.22:
					color = base.darkened(0.18)
			elif pattern == "high":
				color = base.lightened(0.04 * sin(float(px + py) * 0.5))
				if py == 0:
					color = base.lightened(0.16)
			elif pattern == "rock":
				if n > 0.7:
					color = base.lightened(0.12)
			image.set_pixel(ox + px, oy + py, color)
