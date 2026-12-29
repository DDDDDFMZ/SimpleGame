extends SceneTree

## Generates pixel-art Greyhaven crest launcher icons for PC and Android Adaptive Icon:
## - res://assets/art/icons/app_icon_512.png (512x512 full icon)
## - res://assets/art/icons/app_icon_fg_432.png (432x432 transparent foreground, safe zone <= 66%)
## - res://assets/art/icons/app_icon_bg_432.png (432x432 dark mist slate background)

const OUT_DIR := "res://assets/art/icons"

# Dark-mist master palette
const C_CLEAR := Color(0, 0, 0, 0)
const C_BG_DARK := Color("#15121E")
const C_BG_MID := Color("#1E1A2B")
const C_BG_MIST := Color("#2B263B")
const C_BG_EDGE := Color("#0C0A12")
const C_GOLD_DK := Color("#8C6220")
const C_GOLD := Color("#D9A441")
const C_GOLD_HI := Color("#F5D46B")
const C_SHIELD_DK := Color("#1B3654")
const C_SHIELD_MID := Color("#3E6E9E")
const C_SHIELD_HI := Color("#6FA8DC")
const C_SHIELD_SHINE := Color("#A8D0F5")
const C_RAVEN_DK := Color("#181622")
const C_RAVEN := Color("#332E45")
const C_RAVEN_HI := Color("#5F5778")
const C_OUTLINE := Color("#09070D")

# 32x32 pixel crest pattern (rows 3..28 centered in 32x32)
# '.' transparent, 'o' outline, 'g' gold, 'G' gold hi, 'd' gold dk,
# 'b' shield mid, 'B' shield hi, 's' shield dk, 'w' shield shine,
# 'r' raven mid, 'R' raven hi, 'k' raven dk
const CREST_MAP := [
	"................................",
	"................................",
	"................................",
	"................................",
	"............oo.oo.oo............",
	"...........oGooGooGo............",
	"..........ooGGGGGGGo............",
	"........ooogggggggggooo.........",
	".......oGggggdGGGGdgggGo........",
	"......ogggdossBBBBssodggo.......",
	"......ogdoossBwwwwBssodgo.......",
	"......ogosssBwwBBwwBsssgo.......",
	"......ogosBBRrkookrRBBsgo.......",
	"......ogosBRrkRRRRkrRBsgo.......",
	"......ogosBrRkrrrrkRrBsgo.......",
	"......ogosBrrkrGGkrkrBsgo.......",
	"......ogosBkkrkGGkrkkBsgo.......",
	".......ogosBkkkrkrkkBsgo........",
	".......ogosBBkkrkkBBsgo.........",
	"........ogosBBkkkkBBsgo.........",
	"........ogossBBBBBBssgo.........",
	".........ogossBBBBssgo..........",
	"..........ogosssBsssgo..........",
	"...........ogdssssdgo...........",
	"............ogdGGdgo............",
	".............ogGGgo.............",
	"..............oooo..............",
	"...............oo...............",
	"................................",
	"................................",
	"................................",
	"................................",
]


func _initialize() -> void:
	var abs_dir := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_dir)

	var bg_base := _make_background_36()
	var fg_base := _make_crest_32()

	# 1. Full 512x512 icon (32x32 base -> 16x integer scale)
	var full_img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	_fill_bg_32(full_img)
	_blit_crest_centered(full_img, fg_base, 0, 0)
	_draw_gold_frame_32(full_img)
	full_img.resize(512, 512, Image.INTERPOLATE_NEAREST)
	var err1 := full_img.save_png(OUT_DIR + "/app_icon_512.png")

	# 2. Adaptive background 432x432 (36x36 base -> 12x integer scale)
	bg_base.resize(432, 432, Image.INTERPOLATE_NEAREST)
	var err2 := bg_base.save_png(OUT_DIR + "/app_icon_bg_432.png")

	# 3. Adaptive foreground 432x432 (crest kept inside central ~66% safe zone)
	# Render 32x32 crest at 9x = 288px (288/432 = 66.6%), centered with 72px padding
	var fg_scaled := fg_base.duplicate()
	fg_scaled.resize(288, 288, Image.INTERPOLATE_NEAREST)
	var fg_canvas := Image.create(432, 432, false, Image.FORMAT_RGBA8)
	fg_canvas.fill(C_CLEAR)
	fg_canvas.blend_rect(fg_scaled, Rect2i(0, 0, 288, 288), Vector2i(72, 72))
	var err3 := fg_canvas.save_png(OUT_DIR + "/app_icon_fg_432.png")

	if err1 == OK and err2 == OK and err3 == OK:
		print("APP ICONS GENERATED: %s (512, fg_432, bg_432)" % OUT_DIR)
		quit(0)
	else:
		printerr("APP ICON SAVE ERROR: full=%d bg=%d fg=%d" % [err1, err2, err3])
		quit(1)


func _palette_color(ch: String) -> Color:
	match ch:
		"o": return C_OUTLINE
		"g": return C_GOLD
		"G": return C_GOLD_HI
		"d": return C_GOLD_DK
		"b": return C_SHIELD_MID
		"B": return C_SHIELD_HI
		"s": return C_SHIELD_DK
		"w": return C_SHIELD_SHINE
		"r": return C_RAVEN
		"R": return C_RAVEN_HI
		"k": return C_RAVEN_DK
		_: return C_CLEAR


func _make_crest_32() -> Image:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	img.fill(C_CLEAR)
	for y in range(mini(32, CREST_MAP.size())):
		var row: String = CREST_MAP[y]
		for x in range(mini(32, row.length())):
			var col := _palette_color(row[x])
			if col.a > 0.0:
				img.set_pixel(x, y, col)
	return img


func _fill_bg_32(img: Image) -> void:
	for y in range(32):
		for x in range(32):
			var dx := float(x) - 15.5
			var dy := float(y) - 15.5
			var dist := sqrt(dx * dx + dy * dy)
			var col := C_BG_DARK
			if dist < 10.0:
				col = C_BG_MIST if ((x + y) % 2 == 0 or dist < 6.5) else C_BG_MID
			elif dist < 14.0:
				col = C_BG_MID if ((x + y) % 3 != 0) else C_BG_DARK
			elif dist > 18.0:
				col = C_BG_EDGE
			# Subtle mist wave band at bottom
			if y >= 23 and y <= 27 and ((x + y * 2) % 5 == 0):
				col = C_BG_MIST
			img.set_pixel(x, y, col)


func _draw_gold_frame_32(img: Image) -> void:
	for i in range(32):
		img.set_pixel(i, 0, C_OUTLINE)
		img.set_pixel(i, 31, C_OUTLINE)
		img.set_pixel(0, i, C_OUTLINE)
		img.set_pixel(31, i, C_OUTLINE)
	for i in range(2, 30):
		img.set_pixel(i, 1, C_GOLD_DK)
		img.set_pixel(i, 30, C_GOLD_DK)
		img.set_pixel(1, i, C_GOLD_DK)
		img.set_pixel(30, i, C_GOLD_DK)
	# Corner rivets
	for pt in [Vector2i(2, 2), Vector2i(29, 2), Vector2i(2, 29), Vector2i(29, 29)]:
		img.set_pixel(pt.x, pt.y, C_GOLD_HI)


func _make_background_36() -> Image:
	var img := Image.create(36, 36, false, Image.FORMAT_RGBA8)
	for y in range(36):
		for x in range(36):
			var dx := float(x) - 17.5
			var dy := float(y) - 17.5
			var dist := sqrt(dx * dx + dy * dy)
			var col := C_BG_DARK
			if dist < 12.0:
				col = C_BG_MIST if ((x + y) % 2 == 0 or dist < 7.5) else C_BG_MID
			elif dist < 17.0:
				col = C_BG_MID
			elif dist > 21.0:
				col = C_BG_EDGE
			# Subtle horizontal fog ribbons
			if (y == 25 or y == 28) and ((x + y) % 4 != 0):
				col = col.lerp(C_BG_MIST, 0.5)
			img.set_pixel(x, y, col)
	# Faint golden corner brackets inside safe background band
	for offset in range(6, 10):
		img.set_pixel(offset, 6, C_GOLD_DK)
		img.set_pixel(6, offset, C_GOLD_DK)
		img.set_pixel(35 - offset, 6, C_GOLD_DK)
		img.set_pixel(29, offset, C_GOLD_DK)
		img.set_pixel(offset, 29, C_GOLD_DK)
		img.set_pixel(6, 35 - offset, C_GOLD_DK)
		img.set_pixel(35 - offset, 29, C_GOLD_DK)
		img.set_pixel(29, 35 - offset, C_GOLD_DK)
	return img


func _blit_crest_centered(dst: Image, src: Image, ox: int, oy: int) -> void:
	dst.blend_rect(src, Rect2i(0, 0, src.get_width(), src.get_height()), Vector2i(ox, oy))
