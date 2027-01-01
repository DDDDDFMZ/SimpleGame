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
	image.fill(Color("#14101C"))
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


static func _hash_i(x: int, y: int, s: int) -> float:
	var h: int = ((x * 374761393) + (y * 668265263) + (s * 1442695041)) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h % 10000) / 10000.0


static func paint_tile_into(image: Image, ox: int, oy: int, tile_px: int, base: Color, pattern: String, gx: int, gy: int) -> void:
	if tile_px < 12:
		_paint_compact_tile(image, ox, oy, tile_px, base, pattern, gx, gy)
		return
	var vseed: int = (gx * 73 + gy * 199) & 0xFFFF
	match pattern:
		"road":
			_paint_road_tile(image, ox, oy, tile_px, vseed)
		"open":
			_paint_open_tile(image, ox, oy, tile_px, vseed)
		"grass":
			_paint_grass_tile(image, ox, oy, tile_px, vseed)
		"swamp":
			_paint_swamp_tile(image, ox, oy, tile_px, vseed)
		"high":
			_paint_high_tile(image, ox, oy, tile_px, vseed)
		"bridge":
			_paint_bridge_tile(image, ox, oy, tile_px, vseed)
		"forest":
			_paint_forest_tile(image, ox, oy, tile_px, vseed, false)
		"dense_forest":
			_paint_forest_tile(image, ox, oy, tile_px, vseed, true)
		"water":
			_paint_water_tile(image, ox, oy, tile_px, vseed)
		"rock":
			_paint_rock_tile(image, ox, oy, tile_px, vseed)
		"tidal_shoal":
			_paint_tidal_shoal_tile(image, ox, oy, tile_px, vseed)
		_:
			_paint_compact_tile(image, ox, oy, tile_px, base, pattern, gx, gy)


static func _paint_compact_tile(image: Image, ox: int, oy: int, tile_px: int, base: Color, pattern: String, gx: int, gy: int) -> void:
	# Master-aligned crisp colors for 8x8 minimap thumbnails
	var c := base
	match pattern:
		"road": c = Color("#6E6453")
		"open": c = Color("#4C5B44")
		"grass": c = Color("#2F5E48")
		"swamp": c = Color("#2D4F4C")
		"high": c = Color("#7D7452")
		"bridge": c = Color("#8A6840")
		"forest": c = Color("#284A32")
		"dense_forest": c = Color("#1C3625")
		"water": c = Color("#20445C")
		"rock": c = Color("#4E4842")
		"tidal_shoal": c = Color("#4E6866")
	for py in range(tile_px):
		for px in range(tile_px):
			var n := _hash_i(gx * 16 + px, gy * 16 + py, 7)
			var col := c
			if pattern == "water":
				col = c.lightened(0.08) if ((px + py * 2 + gx) % 7 == 0) else c.darkened(0.06 * n)
			elif pattern == "high":
				col = c.lightened(0.14 if py == 0 else 0.04 * n)
			elif pattern == "bridge":
				col = c.darkened(0.18 if (py == 1 or py == tile_px - 2) else 0.04 * n)
			elif pattern == "forest" or pattern == "dense_forest":
				col = c.darkened(0.20) if n < 0.28 else (c.lightened(0.10) if n > 0.80 else c)
			else:
				col = c.lightened(0.06) if n > 0.84 else (c.darkened(0.08) if n < 0.14 else c)
			image.set_pixel(ox + px, oy + py, col)


static func _paint_road_tile(image: Image, ox: int, oy: int, s: int, v: int) -> void:
	var mortar := Color("#4F473A")
	var base := Color("#6E6453")
	var hi := Color("#8C806A")
	var dust := Color("#5F5647")
	for py in range(s):
		for px in range(s):
			var row_h := 5
			var row_idx := py / row_h
			var stagger := (row_idx % 2) * 4 + (v % 3)
			var stone_w := 7
			var sx := (px + stagger) % stone_w
			var sy := py % row_h
			var n := _hash_i(px + (px + stagger) / stone_w * 5, py + row_idx * 11, v)
			var col := base
			if sy == 0 or sx == 0:
				col = mortar
			elif sy == 1 and sx >= 1 and sx <= stone_w - 2:
				col = hi if n > 0.35 else base.lightened(0.08)
			elif sy == row_h - 1 or sx == stone_w - 1:
				col = dust
			else:
				col = base.lightened(0.05) if n > 0.72 else (dust if n < 0.22 else base)
			# Subtle horizontal wagon wheel ruts
			if py == 4 or py == 5 or py == s - 5 or py == s - 6:
				col = col.darkened(0.12 if _hash_i(px, py, v + 3) > 0.25 else 0.04)
			# Tiny pebble fleck
			if n > 0.94 and sy > 1:
				col = hi.lightened(0.08)
			image.set_pixel(ox + px, oy + py, col)


static func _paint_open_tile(image: Image, ox: int, oy: int, s: int, v: int) -> void:
	var dark := Color("#3A4634")
	var base := Color("#4C5B44")
	var hi := Color("#637356")
	var dirt := Color("#544E40")
	for py in range(s):
		for px in range(s):
			var n := _hash_i(px, py, v)
			var wave := sin(float(px + v) * 0.45) * cos(float(py) * 0.5)
			var col := base
			if wave > 0.55 and n > 0.45:
				col = hi
			elif wave < -0.52 and n < 0.55:
				col = dark
			elif n > 0.93:
				col = dirt
			elif n < 0.08:
				col = dark
			image.set_pixel(ox + px, oy + py, col)
	# 2-3 small grass tufts
	for i in range(3):
		var tx := int(_hash_i(i, 1, v) * float(s - 4)) + 2
		var ty := int(_hash_i(i, 2, v) * float(s - 4)) + 2
		image.set_pixel(ox + tx, oy + ty, dark)
		image.set_pixel(ox + tx, oy + maxi(0, ty - 1), hi)
		image.set_pixel(ox + mini(s - 1, tx + 1), oy + maxi(0, ty - 1), hi.lightened(0.06))


static func _paint_grass_tile(image: Image, ox: int, oy: int, s: int, v: int) -> void:
	var deep := Color("#1E3E30")
	var base := Color("#2F5E48")
	var mid := Color("#3A7055")
	var tip := Color("#569670")
	for py in range(s):
		for px in range(s):
			var n := _hash_i(px, py, v)
			var col := deep if n < 0.25 else (mid if n > 0.72 else base)
			image.set_pixel(ox + px, oy + py, col)
	# Layered dark-mist tall ambush reeds
	var count := 6 + (v % 3)
	for i in range(count):
		var rx := int(_hash_i(i, 11, v) * float(s - 3)) + 1
		var ry := int(_hash_i(i, 17, v) * float(s - 5)) + 4
		var lean := 1 if (i % 2 == 0) else -1
		image.set_pixel(ox + rx, oy + ry, deep)
		image.set_pixel(ox + rx, oy + maxi(0, ry - 1), base)
		image.set_pixel(ox + clampi(rx + lean, 0, s - 1), oy + maxi(0, ry - 2), mid)
		image.set_pixel(ox + clampi(rx + lean, 0, s - 1), oy + maxi(0, ry - 3), tip)
		if i % 2 == 0:
			image.set_pixel(ox + clampi(rx - lean, 0, s - 1), oy + maxi(0, ry - 1), mid)


static func _paint_swamp_tile(image: Image, ox: int, oy: int, s: int, v: int) -> void:
	var mud := Color("#243A37")
	var base := Color("#2D4F4C")
	var pool_deep := Color("#1A2E2E")
	var glow := Color("#5EA696")
	var moss := Color("#3A5C46")
	var pcx := float(s) * (0.35 + 0.3 * _hash_i(1, 3, v))
	var pcy := float(s) * (0.38 + 0.26 * _hash_i(2, 5, v))
	var prx := 4.5 + 2.0 * _hash_i(3, 7, v)
	var pry := 3.0 + 1.5 * _hash_i(4, 9, v)
	for py in range(s):
		for px in range(s):
			var n := _hash_i(px, py, v)
			var dx := (float(px) - pcx) / prx
			var dy := (float(py) - pcy) / pry
			var d := dx * dx + dy * dy
			var col := base
			if d < 0.72:
				col = pool_deep
				if (px + py + v) % 7 == 0 and n > 0.55:
					col = Color("#3D7A72")
			elif d < 1.05:
				# Eerie glowing puddle edge
				col = glow if n > 0.30 else Color("#407E73")
			elif n < 0.22:
				col = mud
			elif n > 0.80:
				col = moss
			image.set_pixel(ox + px, oy + py, col)


static func _paint_high_tile(image: Image, ox: int, oy: int, s: int, v: int) -> void:
	var dark := Color("#635B40")
	var base := Color("#7D7452")
	var hi := Color("#9D926C")
	var bright := Color("#B5AA82")
	var stone := Color("#6C6658")
	for py in range(s):
		for px in range(s):
			var n := _hash_i(px, py, v)
			var col := base
			if py == 0:
				col = bright
			elif py == 1:
				col = hi if n > 0.25 else base
			elif n > 0.84:
				col = hi
			elif n < 0.14:
				col = dark
			elif n > 0.62 and n < 0.66:
				col = stone
			image.set_pixel(ox + px, oy + py, col)
	# Small sunlit limestone flecks
	var sx := int(_hash_i(5, 2, v) * float(s - 5)) + 2
	var sy := int(_hash_i(7, 3, v) * float(s - 5)) + 3
	image.set_pixel(ox + sx, oy + sy, stone)
	image.set_pixel(ox + sx + 1, oy + sy, dark)
	image.set_pixel(ox + sx, oy + maxi(0, sy - 1), bright)


static func _paint_bridge_tile(image: Image, ox: int, oy: int, s: int, v: int) -> void:
	var seam := Color("#3E2C18")
	var dark := Color("#5E4427")
	var base := Color("#8A6840")
	var hi := Color("#A88354")
	var nail := Color("#2B262B")
	for py in range(s):
		for px in range(s):
			var plank := px % 4
			var n := _hash_i(px / 4, py, v)
			var col := base
			if plank == 0:
				col = seam
			elif plank == 1:
				col = hi if n > 0.28 else base.lightened(0.06)
			elif plank == 3:
				col = dark
			else:
				col = base.lightened(0.05) if n > 0.65 else base
			if py == 2 or py == s - 3:
				col = col.darkened(0.14)
			if (py == 3 or py == s - 4) and plank == 2:
				col = nail # iron nails
			image.set_pixel(ox + px, oy + py, col)


static func _paint_forest_tile(image: Image, ox: int, oy: int, s: int, v: int, dense: bool) -> void:
	var floor_c := Color("#15291D") if dense else Color("#1F3B27")
	var dark := Color("#11221A") if dense else Color("#183020")
	var mid := Color("#1C3625") if dense else Color("#284A32")
	var hi := Color("#2E5438") if dense else Color("#3E6E47")
	var trunk := Color("#433020")
	for py in range(s):
		for px in range(s):
			var n := _hash_i(px, py, v)
			image.set_pixel(ox + px, oy + py, floor_c.darkened(0.10) if n < 0.35 else floor_c)

	var trees := 3 if dense else 2
	for i in range(trees):
		var cx := 5 + i * 6 + int((_hash_i(i, 4, v) - 0.5) * 4.0)
		var cy := 6 + int((_hash_i(i, 9, v) - 0.5) * 5.0) + (5 if i == 1 and dense else 0)
		cx = clampi(cx, 3, s - 4)
		cy = clampi(cy, 4, s - 6)
		# Cast shadow down-right
		for dy in range(1, 5):
			for dx in range(-2, 5):
				var sx := cx + dx
				var sy := cy + dy + 1
				if sx >= 0 and sy >= 0 and sx < s and sy < s and dx * dx + dy * dy <= 14:
					image.set_pixel(ox + sx, oy + sy, dark)
		# Trunk stub
		if cy + 3 < s:
			image.set_pixel(ox + cx, oy + cy + 3, trunk)
			image.set_pixel(ox + cx, oy + mini(s - 1, cy + 4), trunk.darkened(0.2))
		# Layered pine bough triangle canopy
		var tiers := 3 if dense else 2
		for t in range(tiers):
			var ty := cy - 3 + t * 2
			var hw := 1 + t + (1 if dense else 0)
			for row in range(3):
				var py := ty + row
				if py < 0 or py >= s:
					continue
				var span := mini(hw, row + 1)
				for dx in range(-span, span + 1):
					var px := cx + dx
					if px < 0 or px >= s:
						continue
					var col := mid
					if dx < 0 and row <= 1:
						col = hi
					elif dx > 0 and row >= 1:
						col = dark
					image.set_pixel(ox + px, oy + py, col)


static func _paint_water_tile(image: Image, ox: int, oy: int, s: int, v: int) -> void:
	var deep := Color("#173244")
	var base := Color("#20445C")
	var mid := Color("#2E5C78")
	var spec := Color("#5B8DA8")
	for py in range(s):
		for px in range(s):
			var w := sin(float(px + (v % 11)) * 0.55 + float(py) * 0.9)
			var n := _hash_i(px, py, v)
			var col := deep if w < -0.45 else (mid if w > 0.48 else base)
			if n < 0.08:
				col = deep
			image.set_pixel(ox + px, oy + py, col)
	# Crisp horizontal pixel ripple glints
	for r in range(4):
		var rx := int(_hash_i(r, 3, v) * float(s - 5)) + 1
		var ry := int(_hash_i(r, 8, v) * float(s - 2)) + 1
		image.set_pixel(ox + rx, oy + ry, spec)
		image.set_pixel(ox + rx + 1, oy + ry, spec.lightened(0.10))
		if r % 2 == 0:
			image.set_pixel(ox + rx + 2, oy + ry, mid)


static func _paint_rock_tile(image: Image, ox: int, oy: int, s: int, v: int) -> void:
	var crevice := Color("#24201E")
	var dark := Color("#34302C")
	var base := Color("#4E4842")
	var hi := Color("#6E675E")
	var rim := Color("#8A8174")
	for py in range(s):
		for px in range(s):
			var n := _hash_i(px, py, v)
			var diag := px + py
			var col := base
			if diag < s / 2 + 2:
				col = rim if py < 3 else hi
			elif diag > s + s / 3:
				col = dark
			if py == s - 1 or px == s - 1:
				col = crevice
			elif py == 0 or px == 0:
				col = rim if px < s - 3 else base
			if absf(float(px - py) - float((v % 7) - 3)) < 1.0 and py > 4 and py < s - 3:
				col = crevice if n > 0.25 else dark
			elif n > 0.88:
				col = hi
			elif n < 0.12:
				col = dark
			image.set_pixel(ox + px, oy + py, col)


static func _paint_tidal_shoal_tile(image: Image, ox: int, oy: int, s: int, v: int) -> void:
	var silt := Color("#3D5554")
	var base := Color("#4E6866")
	var salt := Color("#7C948E")
	var puddle := Color("#2B4B56")
	var gleam := Color("#6E9DA8")
	for py in range(s):
		for px in range(s):
			var n := _hash_i(px, py, v)
			var wave := sin(float(py) * 0.65 + float(px + (v % 9)) * 0.25)
			var col := base
			if wave < -0.52 and n > 0.32:
				col = puddle
			elif wave > 0.65 and n > 0.55:
				col = salt
			elif n < 0.22:
				col = silt
			elif n > 0.88:
				col = salt
			image.set_pixel(ox + px, oy + py, col)
	# Subtle receding tide sheen streaks
	for r in range(3):
		var rx := int(_hash_i(r, 13, v) * float(s - 5)) + 1
		var ry := int(_hash_i(r, 19, v) * float(s - 2)) + 1
		image.set_pixel(ox + rx, oy + ry, gleam)
		image.set_pixel(ox + rx + 1, oy + ry, salt)
