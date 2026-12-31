extends SceneTree

## Generates the unified dark-mist forged-iron & aged-parchment HUD asset pack
## into res://assets/art/ui/:
##   - hud_panel_9slice.png    (24x24, 6px safe patch margins)
##   - hud_capsule_9slice.png  (24x24, 6px safe patch margins)
##   - hud_btn_normal.png      (24x24, 5px safe patch margins)
##   - hud_btn_hover.png       (24x24, 5px safe patch margins)
##   - hud_btn_pressed.png     (24x24, 5px safe patch margins)
##   - hud_btn_disabled.png    (24x24, 5px safe patch margins)
##   - hud_card_normal.png     (28x28, 5px safe patch margins)
##   - hud_card_locked.png     (28x28, 5px safe patch margins)
##   - hud_icons.png           (192x16, 12x1 atlas of 16x16 icons)
##
## Run:
##   godot --headless --path . --script tools/gen_hud_art.gd

# Master palette alignment (palette_master.json + ui/theme/app_theme.gd)
const OUTLINE := Color("#14101C")
const VOID_DEEP := Color("#0C0A12")

# Forged iron / slate ramp (bridges AppTheme BORDER_MUTED #544E63 and master steel)
const IRON_0 := Color("#23202E")
const IRON_1 := Color("#39324A")
const IRON_2 := Color("#544E63")
const IRON_3 := Color("#756F86")
const IRON_4 := Color("#9AA0B0")

# Cool steel accents (master L2 steel)
const STEEL_0 := Color("#343B46")
const STEEL_1 := Color("#545C68")
const STEEL_2 := Color("#8894A4")
const STEEL_3 := Color("#B8C2CC")
const STEEL_4 := Color("#E2E8F0")

# Antique gold & bronze ramp (master L2 gold + AppTheme BORDER_GOLD)
const BRONZE_0 := Color("#3A2B22")
const BRONZE_1 := Color("#5E4427")
const BRONZE_2 := Color("#7F5A1C")
const GOLD_1 := Color("#B38229")
const GOLD_2 := Color("#D9A441")
const GOLD_3 := Color("#F5D46B")

# Locked / tarnished card metals
const TARNISH_0 := Color("#201D2A")
const TARNISH_1 := Color("#2E2A38")
const TARNISH_2 := Color("#3E384A")
const TARNISH_3 := Color("#534B5E")
const BRASS_DIM_0 := Color("#38302B")
const BRASS_DIM_1 := Color("#4E4239")
const BRASS_DIM_2 := Color("#695849")

# Aged parchment & wood
const PARCH_0 := Color("#9A8A6E")
const PARCH_1 := Color("#C9B790")
const PARCH_2 := Color("#E8D5A9")
const PARCH_3 := Color("#FFF3CC")
const WOOD_1 := Color("#5E4427")
const WOOD_2 := Color("#8A6840")
const WOOD_3 := Color("#B08B5B")

# Semantic icon ramps (master L2 faction/accent hues)
const BLUE_0 := Color("#1F3F66")
const BLUE_1 := Color("#3B75B8")
const BLUE_2 := Color("#7AB6EB")

const CRIM_0 := Color("#5E1A20")
const CRIM_1 := Color("#B83B3B")
const CRIM_2 := Color("#E86F64")

const TEAL_0 := Color("#1E3336")
const TEAL_1 := Color("#4E8F85")
const TEAL_2 := Color("#9CE3D4")

const EMBER_1 := Color("#E08A3C")

# Semi-transparent dark slate interiors (alpha < 0.95 allows clean shader/layer separation
# while keeping all forged-iron rims, rivets, and outlines fully opaque alpha = 1.0)
const FILL_PANEL := Color(0.082, 0.071, 0.118, 0.85)       # #15121E @ 85%
const FILL_PANEL_HI := Color(0.165, 0.145, 0.220, 0.88)    # subtle inner top-left highlight
const FILL_PANEL_SH := Color(0.055, 0.047, 0.082, 0.88)    # subtle inner bottom-right shadow

const FILL_CAPSULE := Color(0.067, 0.055, 0.098, 0.84)     # #110E19 @ 84%
const FILL_CAPSULE_HI := Color(0.150, 0.132, 0.205, 0.88)
const FILL_CAPSULE_SH := Color(0.043, 0.035, 0.067, 0.88)

const FILL_BTN_NORM := Color(0.149, 0.133, 0.204, 0.88)    # #262234 @ 88%
const FILL_BTN_NORM_HI := Color(0.215, 0.192, 0.285, 0.90)
const FILL_BTN_NORM_SH := Color(0.106, 0.094, 0.149, 0.90)

const FILL_BTN_HOV := Color(0.224, 0.196, 0.290, 0.90)     # #39324A @ 90%
const FILL_BTN_HOV_HI := Color(0.305, 0.268, 0.388, 0.92)
const FILL_BTN_HOV_SH := Color(0.160, 0.138, 0.215, 0.92)

const FILL_BTN_PRS := Color(0.114, 0.094, 0.153, 0.92)     # #1D1827 @ 92%
const FILL_BTN_PRS_SH := Color(0.068, 0.055, 0.098, 0.94)
const FILL_BTN_PRS_HI := Color(0.165, 0.138, 0.220, 0.92)

const FILL_BTN_DIS := Color(0.090, 0.082, 0.118, 0.78)     # #17151E @ 78%

const FILL_CARD_NORM := Color(0.094, 0.082, 0.137, 0.86)   # #181523 @ 86%
const FILL_CARD_NORM_HI := Color(0.175, 0.153, 0.232, 0.88)
const FILL_CARD_NORM_SH := Color(0.055, 0.047, 0.082, 0.88)

const FILL_CARD_LOCK := Color(0.071, 0.063, 0.102, 0.78)   # #12101A @ 78%
const FILL_CARD_LOCK_HI := Color(0.118, 0.106, 0.157, 0.80)
const FILL_CARD_LOCK_SH := Color(0.043, 0.039, 0.063, 0.80)

const ICON_NAMES := [
	"gold", "pop", "base_hp", "rank_star",
	"wave_horn", "pause", "guild", "support",
	"route", "dock_pin", "collapse", "settings",
	"world_map", "save_book", "endless_crown", "battle_swords",
	"story_scroll", "forge_anvil", "editor_brush", "editor_route",
]

const MARKER_NAMES := [
	"scroll_main_open", "scroll_main_done", "scroll_locked",
	"banner_opt_open", "banner_opt_done", "banner_boss_open",
]


func _initialize() -> void:
	var ui_dir := ProjectSettings.globalize_path("res://assets/art/ui")
	DirAccess.make_dir_recursive_absolute(ui_dir)

	var assets: Dictionary = {
		"hud_panel_9slice.png": _build_panel_9slice(),
		"hud_capsule_9slice.png": _build_capsule_9slice(),
		"hud_btn_normal.png": _build_button_9slice("normal"),
		"hud_btn_hover.png": _build_button_9slice("hover"),
		"hud_btn_pressed.png": _build_button_9slice("pressed"),
		"hud_btn_disabled.png": _build_button_9slice("disabled"),
		"hud_card_normal.png": _build_card_9slice(false),
		"hud_card_locked.png": _build_card_9slice(true),
		"hud_icons.png": _build_icons_atlas(),
		"campaign_markers.png": _build_campaign_markers_atlas(),
	}

	for filename in assets.keys():
		var img: Image = assets[filename]
		var out_path := ui_dir.path_join(String(filename))
		var err := img.save_png(out_path)
		if err != OK:
			printerr("Failed saving %s (%d)" % [out_path, err])
			quit(1)
			return
		print("GENERATED ui/%s -> %dx%d" % [filename, img.get_width(), img.get_height()])

	print("ALL HUD ART ASSETS GENERATED SUCCESSFULLY")
	quit(0)


# ---------------------------------------------------------------------------
# Pixel Canvas Helper
# ---------------------------------------------------------------------------

class PixelCanvas:
	var img: Image
	var w: int
	var h: int

	func _init(pw: int, ph: int) -> void:
		w = pw
		h = ph
		img = Image.create(pw, ph, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))

	func px(x: int, y: int, c: Color) -> void:
		if x >= 0 and y >= 0 and x < w and y < h:
			img.set_pixel(x, y, c)

	func safe_px(x: int, y: int, c: Color) -> void:
		# Reserves a 1px transparent border for outline stamping.
		if x >= 1 and y >= 1 and x < w - 1 and y < h - 1:
			img.set_pixel(x, y, c)

	func rect(x: int, y: int, rw: int, rh: int, c: Color) -> void:
		for yy in range(y, y + rh):
			for xx in range(x, x + rw):
				px(xx, yy, c)

	func safe_rect(x: int, y: int, rw: int, rh: int, c: Color) -> void:
		for yy in range(y, y + rh):
			for xx in range(x, x + rw):
				safe_px(xx, yy, c)

	func hline(x0: int, x1: int, y: int, c: Color) -> void:
		for x in range(mini(x0, x1), maxi(x0, x1) + 1):
			px(x, y, c)

	func vline(x: int, y0: int, y1: int, c: Color) -> void:
		for y in range(mini(y0, y1), maxi(y0, y1) + 1):
			px(x, y, c)

	func safe_hline(x0: int, x1: int, y: int, c: Color) -> void:
		for x in range(mini(x0, x1), maxi(x0, x1) + 1):
			safe_px(x, y, c)

	func safe_vline(x: int, y0: int, y1: int, c: Color) -> void:
		for y in range(mini(y0, y1), maxi(y0, y1) + 1):
			safe_px(x, y, c)

	func safe_line(x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
		var dx := absi(x1 - x0)
		var sx := 1 if x0 < x1 else -1
		var dy := -absi(y1 - y0)
		var sy := 1 if y0 < y1 else -1
		var err := dx + dy
		var x := x0
		var y := y0
		while true:
			safe_px(x, y, c)
			if x == x1 and y == y1:
				break
			var e2 := 2 * err
			if e2 >= dy:
				err += dy
				x += sx
			if e2 <= dx:
				err += dx
				y += sy

	func safe_disc(cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
		var x0 := int(floor(cx - rx))
		var x1 := int(ceil(cx + rx))
		var y0 := int(floor(cy - ry))
		var y1 := int(ceil(cy + ry))
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var nx := (float(x) - cx) / maxf(0.1, rx)
				var ny := (float(y) - cy) / maxf(0.1, ry)
				if nx * nx + ny * ny <= 1.0:
					safe_px(x, y, c)

	func stamp_outline(col: Color) -> void:
		var copy := img.duplicate()
		var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		for y in range(h):
			for x in range(w):
				if copy.get_pixel(x, y).a > 0.05:
					continue
				for d in dirs:
					var nx: int = x + d.x
					var ny: int = y + d.y
					if nx >= 0 and ny >= 0 and nx < w and ny < h and copy.get_pixel(nx, ny).a > 0.05:
						img.set_pixel(x, y, col)
						break

	func clear_corners_1px() -> void:
		px(0, 0, Color(0, 0, 0, 0))
		px(w - 1, 0, Color(0, 0, 0, 0))
		px(0, h - 1, Color(0, 0, 0, 0))
		px(w - 1, h - 1, Color(0, 0, 0, 0))

	func clear_corners_chamfer2() -> void:
		for c in [
			Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1),
			Vector2i(w - 1, 0), Vector2i(w - 2, 0), Vector2i(w - 1, 1),
			Vector2i(0, h - 1), Vector2i(1, h - 1), Vector2i(0, h - 2),
			Vector2i(w - 1, h - 1), Vector2i(w - 2, h - 1), Vector2i(w - 1, h - 2),
		]:
			px(c.x, c.y, Color(0, 0, 0, 0))


# ---------------------------------------------------------------------------
# 1. Main Panel Frame (24x24, 6px safe patch margins)
# ---------------------------------------------------------------------------

func _build_panel_9slice() -> Image:
	var cv := PixelCanvas.new(24, 24)
	# Base translucent dark slate fill
	cv.rect(0, 0, 24, 24, FILL_PANEL)

	# Outer ink ring (with 2px medieval chamfered corners)
	cv.hline(2, 21, 0, OUTLINE)
	cv.hline(2, 21, 23, OUTLINE)
	cv.vline(0, 2, 21, OUTLINE)
	cv.vline(23, 2, 21, OUTLINE)
	cv.px(1, 1, OUTLINE)
	cv.px(22, 1, OUTLINE)
	cv.px(1, 22, OUTLINE)
	cv.px(22, 22, OUTLINE)

	# Beveled forged-iron frame (uniform across stretch bands [6..17])
	# Top band (lit)
	cv.hline(2, 21, 1, IRON_3)
	cv.hline(2, 21, 2, IRON_2)
	cv.hline(2, 21, 3, IRON_1)
	cv.hline(4, 19, 4, OUTLINE)
	cv.hline(5, 18, 5, FILL_PANEL_HI)

	# Left band (lit)
	cv.vline(1, 2, 21, IRON_3)
	cv.vline(2, 2, 21, IRON_2)
	cv.vline(3, 2, 21, IRON_1)
	cv.vline(4, 4, 19, OUTLINE)
	cv.vline(5, 5, 18, FILL_PANEL_HI)

	# Bottom band (shadowed)
	cv.hline(5, 18, 18, FILL_PANEL_SH)
	cv.hline(4, 19, 19, OUTLINE)
	cv.hline(2, 21, 20, IRON_0)
	cv.hline(2, 21, 21, IRON_1)
	cv.hline(2, 21, 22, IRON_2)

	# Right band (shadowed)
	cv.vline(18, 5, 18, FILL_PANEL_SH)
	cv.vline(19, 4, 19, OUTLINE)
	cv.vline(20, 2, 21, IRON_0)
	cv.vline(21, 2, 21, IRON_1)
	cv.vline(22, 2, 21, IRON_2)

	# Keep inner bevel corners crisp (5,18) & (18,5) blended cleanly
	cv.px(5, 18, FILL_PANEL)
	cv.px(18, 5, FILL_PANEL)
	cv.px(1, 21, IRON_2)
	cv.px(21, 1, IRON_2)

	# Subtle top-left bevel specular glint on corner shoulders
	cv.px(2, 1, IRON_4)
	cv.px(1, 2, IRON_4)

	# Symmetric 4-corner recessed pockets + top-left lit antique-gold rivets
	var corners: Array[Vector2i] = [Vector2i(1, 1), Vector2i(19, 1), Vector2i(1, 19), Vector2i(19, 19)]
	for co: Vector2i in corners:
		var ox: int = co.x
		var oy: int = co.y
		# Dark forged corner bracket backing inside 4x4 plate
		cv.rect(ox, oy, 4, 4, IRON_1)
		# Crisp 1px outer chamfer ink retention
		if ox == 1 and oy == 1:
			cv.px(1, 1, OUTLINE)
			cv.px(2, 1, IRON_4); cv.px(1, 2, IRON_4)
			cv.px(4, 1, IRON_3); cv.px(1, 4, IRON_3)
		elif ox == 19 and oy == 1:
			cv.px(22, 1, OUTLINE)
			cv.px(21, 1, IRON_3); cv.px(22, 2, IRON_2)
			cv.px(19, 1, IRON_3); cv.px(22, 4, IRON_2)
		elif ox == 1 and oy == 19:
			cv.px(1, 22, OUTLINE)
			cv.px(1, 21, IRON_2); cv.px(2, 22, IRON_2)
			cv.px(1, 19, IRON_3); cv.px(4, 22, IRON_2)
		else:
			cv.px(22, 22, OUTLINE)
			cv.px(21, 22, IRON_1); cv.px(22, 21, IRON_1)
			cv.px(19, 22, IRON_2); cv.px(22, 19, IRON_2)

		# 2x2 antique-gold corner rivet centered inside [2..3] / [20..21]
		var rx := 2 if ox == 1 else 20
		var ry := 2 if oy == 1 else 20
		cv.px(rx, ry, GOLD_3)
		cv.px(rx + 1, ry, GOLD_2)
		cv.px(rx, ry + 1, GOLD_2)
		cv.px(rx + 1, ry + 1, GOLD_1)

		# Stepped inner corner ink framing rivet plate
		var ix := 4 if ox == 1 else 19
		var iy := 4 if oy == 1 else 19
		cv.px(ix, iy, OUTLINE)
		# Small bronze pin tick flanking the rivet towards the inner corner
		var bx := 5 if ox == 1 else 18
		var by := 5 if oy == 1 else 18
		cv.px(bx, by, IRON_0)

	# Clear outer 2px chamfer corners strictly transparent
	cv.clear_corners_chamfer2()
	return cv.img


# ---------------------------------------------------------------------------
# 2. Floating Pill / Capsule Bar (24x24, 6px safe patch margins)
# ---------------------------------------------------------------------------

func _build_capsule_9slice() -> Image:
	var cv := PixelCanvas.new(24, 24)

	# Exact rounded capsule distance field with corner radius centered at [5.5, 17.5]
	for y in range(24):
		for x in range(24):
			var cx := clampf(float(x), 5.5, 17.5)
			var cy := clampf(float(y), 5.5, 17.5)
			var dx := float(x) - cx
			var dy := float(y) - cy
			var d := sqrt(dx * dx + dy * dy)

			if d > 5.75:
				continue
			if d > 4.65:
				# Crisp dark ink outer contour
				cv.px(x, y, OUTLINE)
			elif d > 3.55:
				# Slim sleek forged-iron rim, top-left lit
				var lit := (dx + dy) * -0.5 + (1.0 if y < 6 else 0.0) - (1.0 if y > 17 else 0.0)
				if y <= 1:
					cv.px(x, y, IRON_4 if x <= 18 else IRON_3)
				elif y >= 22:
					cv.px(x, y, IRON_1)
				elif lit > 1.2:
					cv.px(x, y, IRON_3)
				elif lit < -1.2:
					cv.px(x, y, IRON_1)
				else:
					cv.px(x, y, IRON_2)
			elif d > 2.60:
				# Recessed dark bezel ring (gold hairline applied cleanly on straight bands below)
				cv.px(x, y, OUTLINE)
			else:
				# Clean translucent dark capsule interior
				if y == 3:
					cv.px(x, y, FILL_CAPSULE_HI)
				elif y == 20:
					cv.px(x, y, FILL_CAPSULE_SH)
				else:
					cv.px(x, y, FILL_CAPSULE)

	# Ensure middle horizontal/vertical stretch bands [6..17] are 100% uniform per row/col
	for x in range(6, 18):
		cv.px(x, 0, OUTLINE)
		cv.px(x, 1, IRON_3)
		cv.px(x, 2, GOLD_2)
		cv.px(x, 3, OUTLINE)
		cv.px(x, 4, FILL_CAPSULE_HI)
		cv.px(x, 5, FILL_CAPSULE)
		for y in range(6, 18):
			cv.px(x, y, FILL_CAPSULE)
		cv.px(x, 18, FILL_CAPSULE)
		cv.px(x, 19, FILL_CAPSULE_SH)
		cv.px(x, 20, OUTLINE)
		cv.px(x, 21, GOLD_1)
		cv.px(x, 22, IRON_1)
		cv.px(x, 23, OUTLINE)

	for y in range(6, 18):
		cv.px(0, y, OUTLINE)
		cv.px(1, y, IRON_3)
		cv.px(2, y, IRON_2)
		cv.px(3, y, OUTLINE)
		cv.px(4, y, FILL_CAPSULE_HI)
		cv.px(5, y, FILL_CAPSULE)
		cv.px(18, y, FILL_CAPSULE)
		cv.px(19, y, FILL_CAPSULE_SH)
		cv.px(20, y, OUTLINE)
		cv.px(21, y, IRON_1)
		cv.px(22, y, IRON_0)
		cv.px(23, y, OUTLINE)

	# Symmetric antique-gold end-cap clasps framing the top & bottom gold hairlines
	cv.px(4, 2, GOLD_1); cv.px(5, 2, GOLD_3)
	cv.px(18, 2, GOLD_3); cv.px(19, 2, GOLD_1)
	cv.px(4, 21, BRONZE_2); cv.px(5, 21, GOLD_2)
	cv.px(18, 21, GOLD_2); cv.px(19, 21, BRONZE_2)

	# Clean symmetrical inner ink bevel smoothing corner curves
	cv.px(4, 3, OUTLINE); cv.px(3, 4, OUTLINE)
	cv.px(19, 3, OUTLINE); cv.px(20, 4, OUTLINE)
	cv.px(4, 20, OUTLINE); cv.px(3, 19, OUTLINE)
	cv.px(19, 20, OUTLINE); cv.px(20, 19, OUTLINE)
	cv.px(5, 3, OUTLINE); cv.px(18, 3, OUTLINE)
	cv.px(5, 20, OUTLINE); cv.px(18, 20, OUTLINE)
	cv.px(3, 5, OUTLINE); cv.px(20, 5, OUTLINE)
	cv.px(3, 18, OUTLINE); cv.px(20, 18, OUTLINE)
	cv.px(4, 4, FILL_CAPSULE_HI); cv.px(19, 4, FILL_CAPSULE_HI)
	cv.px(4, 19, FILL_CAPSULE_SH); cv.px(19, 19, FILL_CAPSULE_SH)

	return cv.img


# ---------------------------------------------------------------------------
# 3. Medieval Beveled Forged-Iron Buttons (24x24, 5px safe patch margins)
# ---------------------------------------------------------------------------

func _build_button_9slice(state: String) -> Image:
	var cv := PixelCanvas.new(24, 24)

	var fill: Color = FILL_BTN_NORM
	var top_rim: Color = IRON_3
	var top_mid: Color = IRON_2
	var side_l: Color = IRON_3
	var side_l_in: Color = IRON_2
	var side_r: Color = IRON_1
	var side_r_in: Color = IRON_0
	var bot_mid: Color = IRON_0
	var bot_rim: Color = IRON_1
	var inner_top: Color = FILL_BTN_NORM_HI
	var inner_bot: Color = FILL_BTN_NORM_SH
	var inner_left: Color = FILL_BTN_NORM_HI
	var inner_right: Color = FILL_BTN_NORM_SH
	var stud_tl: Color = IRON_4
	var stud_other: Color = IRON_3
	var corner_hi: Color = IRON_4

	match state:
		"hover":
			fill = FILL_BTN_HOV
			top_rim = GOLD_3
			top_mid = GOLD_2
			side_l = GOLD_2
			side_l_in = GOLD_1
			side_r = GOLD_1
			side_r_in = BRONZE_2
			bot_mid = BRONZE_2
			bot_rim = GOLD_1
			inner_top = FILL_BTN_HOV_HI
			inner_bot = FILL_BTN_HOV_SH
			inner_left = FILL_BTN_HOV_HI
			inner_right = FILL_BTN_HOV_SH
			stud_tl = PARCH_3
			stud_other = GOLD_3
			corner_hi = PARCH_3
		"pressed":
			fill = FILL_BTN_PRS
			top_rim = BRONZE_1
			top_mid = GOLD_1
			side_l = BRONZE_2
			side_l_in = IRON_0
			side_r = GOLD_1
			side_r_in = IRON_1
			bot_mid = GOLD_2
			bot_rim = GOLD_1
			inner_top = FILL_BTN_PRS_SH
			inner_bot = FILL_BTN_PRS_HI
			inner_left = FILL_BTN_PRS_SH
			inner_right = FILL_BTN_PRS_HI
			stud_tl = GOLD_2
			stud_other = BRONZE_2
			corner_hi = GOLD_1
		"disabled":
			fill = FILL_BTN_DIS
			top_rim = TARNISH_2
			top_mid = TARNISH_1
			side_l = TARNISH_2
			side_l_in = TARNISH_1
			side_r = TARNISH_1
			side_r_in = TARNISH_0
			bot_mid = TARNISH_0
			bot_rim = TARNISH_1
			inner_top = FILL_BTN_DIS
			inner_bot = FILL_BTN_DIS
			inner_left = FILL_BTN_DIS
			inner_right = FILL_BTN_DIS
			stud_tl = TARNISH_3
			stud_other = TARNISH_2
			corner_hi = TARNISH_2

	# Clean solid translucent interior
	cv.rect(0, 0, 24, 24, fill)

	# Outer dark ink frame
	cv.hline(1, 22, 0, OUTLINE)
	cv.hline(1, 22, 23, OUTLINE)
	cv.vline(0, 1, 22, OUTLINE)
	cv.vline(23, 1, 22, OUTLINE)

	# Top bevel (uniform across [5..18])
	cv.hline(1, 22, 1, top_rim)
	cv.hline(2, 21, 2, top_mid)
	cv.hline(3, 20, 3, inner_top)
	cv.hline(4, 19, 4, fill)

	# Bottom bevel (uniform across [5..18])
	cv.hline(4, 19, 19, fill)
	cv.hline(3, 20, 20, inner_bot)
	cv.hline(2, 21, 21, bot_mid)
	cv.hline(1, 22, 22, bot_rim)

	# Left bevel (uniform across [5..18])
	cv.vline(1, 1, 22, side_l)
	cv.vline(2, 2, 21, side_l_in)
	cv.vline(3, 3, 20, inner_left)
	cv.vline(4, 4, 19, fill)

	# Right bevel (uniform across [5..18])
	cv.vline(19, 4, 19, fill)
	cv.vline(20, 3, 20, inner_right)
	cv.vline(21, 2, 21, side_r_in)
	cv.vline(22, 1, 22, side_r)

	# Pressed state: extra dark inner shadow line along top-left for sunken tactile feel
	if state == "pressed":
		cv.hline(3, 20, 3, FILL_BTN_PRS_SH)
		cv.hline(4, 19, 4, FILL_BTN_PRS_SH)
		cv.vline(3, 3, 20, FILL_BTN_PRS_SH)

	# Corner highlights & tiny crisp studs (strictly inside 5x5 corners)
	cv.px(1, 1, corner_hi)
	cv.px(2, 2, stud_tl)
	cv.px(21, 2, stud_other)
	cv.px(2, 21, stud_other)
	cv.px(21, 21, stud_other if state != "normal" else IRON_2)

	# Subtle dark inner corner framing dots
	cv.px(3, 3, top_mid if state == "hover" else (IRON_0 if state == "pressed" else inner_top))
	cv.px(20, 20, bot_mid if state == "hover" else inner_bot)

	# Crisp 1px chamfered outer corners
	cv.clear_corners_1px()
	return cv.img


# ---------------------------------------------------------------------------
# 4. Unit Recruitment Card Frames (28x28, 5px safe patch margins)
# ---------------------------------------------------------------------------

func _build_card_9slice(locked: bool) -> Image:
	var cv := PixelCanvas.new(28, 28)

	var fill: Color = FILL_CARD_LOCK if locked else FILL_CARD_NORM
	var fill_hi: Color = FILL_CARD_LOCK_HI if locked else FILL_CARD_NORM_HI
	var fill_sh: Color = FILL_CARD_LOCK_SH if locked else FILL_CARD_NORM_SH

	var top_hi: Color = BRASS_DIM_2 if locked else GOLD_3
	var top_mid: Color = BRASS_DIM_1 if locked else GOLD_2
	var top_low: Color = BRASS_DIM_0 if locked else GOLD_1

	var rim_l_out: Color = TARNISH_2 if locked else IRON_3
	var rim_l_in: Color = TARNISH_1 if locked else IRON_2
	var rim_r_out: Color = TARNISH_1 if locked else IRON_1
	var rim_r_in: Color = TARNISH_0 if locked else IRON_0
	var bot_out: Color = TARNISH_1 if locked else IRON_1
	var bot_in: Color = TARNISH_0 if locked else IRON_0

	var stud_hi: Color = BRASS_DIM_2 if locked else GOLD_3
	var stud_mid: Color = BRASS_DIM_1 if locked else GOLD_2
	var stud_lo: Color = BRASS_DIM_0 if locked else BRONZE_2

	cv.rect(0, 0, 28, 28, fill)

	# Outer ink perimeter
	cv.hline(1, 26, 0, OUTLINE)
	cv.hline(1, 26, 27, OUTLINE)
	cv.vline(0, 1, 26, OUTLINE)
	cv.vline(27, 1, 26, OUTLINE)

	# Top antique bronze/gold header trim (rows 0..4, uniform across [5..22])
	cv.hline(1, 26, 1, top_hi)
	cv.hline(1, 26, 2, top_mid)
	cv.hline(1, 26, 3, top_low)
	cv.hline(1, 26, 4, OUTLINE)

	# Left forged-iron side border (cols 0..4, uniform across [5..22])
	cv.vline(1, 5, 26, rim_l_out)
	cv.vline(2, 5, 26, rim_l_in)
	cv.vline(3, 5, 25, OUTLINE)
	cv.vline(4, 5, 23, fill_hi)

	# Right forged-iron side border (cols 23..27, uniform across [5..22])
	cv.vline(23, 5, 23, fill_sh)
	cv.vline(24, 5, 25, OUTLINE)
	cv.vline(25, 5, 26, rim_r_in)
	cv.vline(26, 5, 26, rim_r_out)

	# Bottom forged-iron lip (rows 23..27, uniform across [5..22])
	cv.hline(4, 23, 23, fill_sh)
	cv.hline(3, 24, 24, OUTLINE)
	cv.hline(2, 25, 25, bot_in)
	cv.hline(1, 26, 26, bot_out)

	# Inner top highlight right beneath header trim (row 5 inside corner only)
	cv.hline(4, 23, 5, fill_hi)
	cv.px(23, 5, fill)

	# Top ornate corner clasps (strictly inside [1..4, 1..4] and [23..26, 1..4])
	# Top-left finial
	cv.px(1, 1, OUTLINE if locked else GOLD_3)
	cv.px(2, 1, top_hi)
	cv.px(1, 2, stud_mid)
	cv.px(2, 2, stud_hi)
	cv.px(3, 2, stud_mid)
	cv.px(2, 3, stud_lo)
	cv.px(3, 3, stud_mid)
	cv.px(4, 2, top_mid)
	cv.px(4, 3, top_low)

	# Top-right finial
	cv.px(26, 1, top_mid)
	cv.px(25, 1, top_hi)
	cv.px(26, 2, stud_lo)
	cv.px(25, 2, stud_hi)
	cv.px(24, 2, stud_mid)
	cv.px(25, 3, stud_lo)
	cv.px(24, 3, stud_lo)
	cv.px(23, 2, top_mid)
	cv.px(23, 3, top_low)

	# Bottom corner bronze-pinned iron rivets
	cv.px(1, 25, stud_mid); cv.px(2, 25, stud_hi); cv.px(2, 26, stud_lo)
	cv.px(25, 25, stud_mid); cv.px(26, 25, stud_lo); cv.px(25, 26, stud_lo)

	# Stepped inner corner accent matching top trim
	cv.px(4, 4, OUTLINE)
	cv.px(23, 4, OUTLINE)

	# Clean 1px rounded outer corners
	cv.clear_corners_1px()
	return cv.img


# ---------------------------------------------------------------------------
# 5. HUD Icon Atlas (192x16, 12 crisp 16x16 icons)
# ---------------------------------------------------------------------------

func _build_icons_atlas() -> Image:
	var atlas := Image.create(ICON_NAMES.size() * 16, 16, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))

	for i in range(ICON_NAMES.size()):
		var cv := PixelCanvas.new(16, 16)
		var name_id: String = ICON_NAMES[i]
		match name_id:
			"gold": _icon_gold(cv)
			"pop": _icon_pop(cv)
			"base_hp": _icon_base_hp(cv)
			"rank_star": _icon_rank_star(cv)
			"wave_horn": _icon_wave_horn(cv)
			"pause": _icon_pause(cv)
			"guild": _icon_guild(cv)
			"support": _icon_support(cv)
			"route": _icon_route(cv)
			"dock_pin": _icon_dock_pin(cv)
			"collapse": _icon_collapse(cv)
			"settings": _icon_settings(cv)
			"world_map": _icon_world_map(cv)
			"save_book": _icon_save_book(cv)
			"endless_crown": _icon_endless_crown(cv)
			"battle_swords": _icon_battle_swords(cv)
			"story_scroll": _icon_story_scroll(cv)
			"forge_anvil": _icon_forge_anvil(cv)
			"editor_brush": _icon_editor_brush(cv)
			"editor_route": _icon_editor_route(cv)
		cv.stamp_outline(OUTLINE)
		atlas.blit_rect(cv.img, Rect2i(0, 0, 16, 16), Vector2i(i * 16, 0))
	return atlas


# 0: gold — Gleaming antique medieval coin with vertical crown mark
func _icon_gold(cv: PixelCanvas) -> void:
	cv.safe_disc(7.5, 7.5, 5.2, 5.4, GOLD_1)
	cv.safe_disc(7.2, 7.2, 4.6, 4.7, GOLD_2)
	# Crisp recessed inner rim ring
	cv.safe_disc(7.5, 7.5, 3.6, 3.7, BRONZE_2)
	cv.safe_disc(7.5, 7.5, 2.8, 2.9, GOLD_2)
	# Top-left bright gold specular crescent
	cv.safe_px(5, 3, GOLD_3); cv.safe_px(6, 3, GOLD_3); cv.safe_px(7, 3, PARCH_3); cv.safe_px(8, 3, GOLD_3)
	cv.safe_px(4, 4, GOLD_3); cv.safe_px(3, 5, GOLD_3); cv.safe_px(3, 6, GOLD_3)
	cv.safe_px(10, 11, BRONZE_2); cv.safe_px(11, 10, BRONZE_2)
	# Classic centered raised coin diamond emblem (clean & symmetric)
	cv.safe_px(7, 5, PARCH_3); cv.safe_px(8, 5, GOLD_3)
	cv.safe_px(6, 6, GOLD_3); cv.safe_px(7, 6, PARCH_3); cv.safe_px(8, 6, GOLD_3); cv.safe_px(9, 6, GOLD_1)
	cv.safe_px(6, 7, GOLD_2); cv.safe_px(7, 7, GOLD_3); cv.safe_px(8, 7, GOLD_2); cv.safe_px(9, 7, BRONZE_2)
	cv.safe_px(7, 8, GOLD_2); cv.safe_px(8, 8, GOLD_1)
	cv.safe_px(7, 9, GOLD_1); cv.safe_px(8, 9, BRONZE_2)


# 1: pop — Medieval soldier helm & rounded shoulders bust
func _icon_pop(cv: PixelCanvas) -> void:
	# Rounded shoulders / player-blue surcoat
	cv.safe_hline(4, 11, 10, BLUE_2)
	cv.safe_rect(3, 11, 10, 3, BLUE_1)
	cv.safe_vline(3, 11, 13, BLUE_2)
	cv.safe_vline(12, 11, 13, BLUE_0)
	cv.safe_hline(4, 11, 13, BLUE_0)
	# Surcoat gold cross-strap & buckle
	cv.safe_vline(7, 10, 13, GOLD_2)
	cv.safe_vline(8, 10, 13, GOLD_1)
	cv.safe_px(7, 11, GOLD_3); cv.safe_px(8, 11, GOLD_2)
	# Shadowed neck / face opening
	cv.safe_rect(5, 8, 6, 2, STEEL_0)
	cv.safe_rect(6, 8, 4, 1, OUTLINE)
	cv.safe_px(6, 9, PARCH_0); cv.safe_px(9, 9, PARCH_0) # subtle cheek glint
	cv.safe_px(7, 8, PARCH_2); cv.safe_px(8, 8, PARCH_1) # eye/brow bridge glint
	# Kettle helm dome
	cv.safe_disc(7.5, 5.2, 3.6, 2.7, STEEL_2)
	cv.safe_rect(4, 5, 8, 2, STEEL_2)
	cv.safe_hline(5, 10, 3, STEEL_4)
	cv.safe_hline(4, 8, 4, STEEL_3)
	cv.safe_vline(11, 5, 6, STEEL_1)
	# Crisp wide iron brim
	cv.safe_hline(3, 12, 7, STEEL_3)
	cv.safe_hline(9, 12, 7, STEEL_1)
	# Subtle blue helm crest tuft
	cv.safe_px(7, 2, BLUE_2); cv.safe_px(8, 2, BLUE_1)


# 2: base_hp — Clean symmetric faceted crimson heart
func _icon_base_hp(cv: PixelCanvas) -> void:
	# Exact symmetric hand-plotted pixel heart (x=2..13, y=3..13)
	cv.safe_hline(4, 5, 3, CRIM_2); cv.safe_hline(10, 11, 3, CRIM_1)
	cv.safe_hline(3, 6, 4, CRIM_1); cv.safe_hline(9, 12, 4, CRIM_1)
	cv.safe_hline(2, 13, 5, CRIM_1)
	cv.safe_hline(2, 13, 6, CRIM_1)
	cv.safe_hline(2, 13, 7, CRIM_1)
	cv.safe_hline(3, 12, 8, CRIM_1)
	cv.safe_hline(4, 11, 9, CRIM_1)
	cv.safe_hline(5, 10, 10, CRIM_1)
	cv.safe_hline(6, 9, 11, CRIM_0)
	cv.safe_hline(7, 8, 12, CRIM_0)
	cv.safe_px(7, 13, CRIM_0); cv.safe_px(8, 13, CRIM_0)
	# Upper-left bright bevel & glossy specular highlight
	cv.safe_px(3, 4, CRIM_2); cv.safe_px(4, 4, CRIM_2); cv.safe_px(5, 4, CRIM_2)
	cv.safe_px(3, 5, CRIM_2); cv.safe_px(4, 5, PARCH_3); cv.safe_px(5, 5, CRIM_2)
	cv.safe_px(3, 6, CRIM_2); cv.safe_px(4, 6, CRIM_2)
	cv.safe_px(9, 4, CRIM_2); cv.safe_px(10, 4, CRIM_2)
	# Crisp bottom-right shadow edge
	cv.safe_vline(13, 5, 7, CRIM_0)
	cv.safe_px(12, 8, CRIM_0); cv.safe_px(11, 9, CRIM_0); cv.safe_px(10, 10, CRIM_0)


# 3: rank_star — Crisp faceted antique-gold 5-pointed star
func _icon_rank_star(cv: PixelCanvas) -> void:
	# Exact crisp symmetric 5-pointed star (center x=7.5)
	cv.safe_px(7, 2, PARCH_3); cv.safe_px(8, 2, GOLD_3)
	cv.safe_px(7, 3, PARCH_3); cv.safe_px(8, 3, GOLD_3)
	cv.safe_hline(6, 7, 4, GOLD_3); cv.safe_hline(8, 9, 4, GOLD_2)
	cv.safe_hline(2, 7, 5, GOLD_3); cv.safe_hline(8, 13, 5, GOLD_2)
	cv.safe_hline(3, 7, 6, GOLD_3); cv.safe_hline(8, 12, 6, GOLD_2)
	cv.safe_hline(4, 7, 7, GOLD_2); cv.safe_hline(8, 11, 7, GOLD_1)
	cv.safe_hline(5, 7, 8, GOLD_2); cv.safe_hline(8, 10, 8, GOLD_1)
	cv.safe_hline(4, 6, 9, GOLD_2); cv.safe_hline(9, 11, 9, GOLD_1)
	cv.safe_hline(4, 5, 10, GOLD_1); cv.safe_hline(10, 11, 10, BRONZE_2)
	cv.safe_px(3, 11, GOLD_1); cv.safe_px(4, 11, BRONZE_2)
	cv.safe_px(11, 11, BRONZE_2); cv.safe_px(12, 11, BRONZE_2)
	cv.safe_px(3, 12, BRONZE_2); cv.safe_px(12, 12, BRONZE_2)
	# Bright facet core highlight
	cv.safe_px(7, 5, PARCH_3); cv.safe_px(7, 6, PARCH_3)
	cv.safe_px(8, 6, GOLD_3); cv.safe_px(6, 6, GOLD_3)
	# Subtle bottom shadow notch
	cv.safe_px(7, 9, GOLD_1); cv.safe_px(8, 9, BRONZE_2)


# 4: wave_horn — Curved brass medieval warhorn with bold call arcs
func _icon_wave_horn(cv: PixelCanvas) -> void:
	# Mouthpiece (bottom-left)
	cv.safe_rect(2, 10, 2, 2, GOLD_2)
	cv.safe_px(2, 10, GOLD_3); cv.safe_px(3, 11, BRONZE_2)
	# Curved tapered brass body
	cv.safe_hline(3, 5, 10, GOLD_3); cv.safe_hline(3, 6, 11, GOLD_1)
	cv.safe_hline(5, 7, 9, GOLD_3); cv.safe_hline(5, 8, 10, GOLD_2)
	cv.safe_hline(6, 8, 8, GOLD_3); cv.safe_hline(6, 9, 9, GOLD_2)
	# Flared conical bell pointing up-right
	cv.safe_rect(8, 6, 2, 4, GOLD_2)
	cv.safe_rect(9, 4, 2, 6, GOLD_2)
	cv.safe_px(10, 3, GOLD_3); cv.safe_px(10, 10, GOLD_1)
	cv.safe_px(11, 4, GOLD_2); cv.safe_px(11, 9, BRONZE_2)
	# Hollow dark bell opening
	cv.safe_vline(11, 5, 8, BRONZE_1)
	cv.safe_px(10, 6, BRONZE_1); cv.safe_px(10, 7, BRONZE_1)
	# Top highlights & bronze binding ring
	cv.safe_px(9, 4, GOLD_3); cv.safe_px(8, 6, PARCH_3); cv.safe_px(7, 7, GOLD_3)
	cv.safe_vline(6, 8, 10, BRONZE_1)
	# Crisp radiating sound ticks
	cv.safe_px(13, 3, PARCH_3)
	cv.safe_px(13, 6, GOLD_3); cv.safe_px(14, 6, PARCH_3)
	cv.safe_px(13, 9, PARCH_2)


# 5: pause — Two balanced beveled gold/parchment bars
func _icon_pause(cv: PixelCanvas) -> void:
	for bx in [3, 9]:
		cv.safe_rect(bx, 3, 4, 10, GOLD_2)
		cv.safe_hline(bx, bx + 3, 3, PARCH_3)
		cv.safe_hline(bx, bx + 2, 4, GOLD_3)
		cv.safe_vline(bx, 3, 11, GOLD_3)
		cv.safe_vline(bx + 3, 4, 12, BRONZE_2)
		cv.safe_hline(bx, bx + 3, 12, GOLD_1)


# 6: guild — Heraldic company kite shield with blue field & crisp gold chevron
func _icon_guild(cv: PixelCanvas) -> void:
	# Gold outer shield plate
	cv.safe_rect(3, 2, 10, 7, GOLD_2)
	cv.safe_rect(4, 9, 8, 2, GOLD_2)
	cv.safe_rect(5, 11, 6, 1, GOLD_1)
	cv.safe_rect(6, 12, 4, 1, GOLD_1)
	cv.safe_rect(7, 13, 2, 1, BRONZE_2)
	cv.safe_hline(3, 12, 2, GOLD_3)
	cv.safe_vline(3, 2, 8, GOLD_3)
	cv.safe_vline(12, 3, 8, BRONZE_2)
	# Royal slate-blue inner field
	cv.safe_rect(4, 3, 8, 6, BLUE_1)
	cv.safe_rect(5, 9, 6, 1, BLUE_0)
	cv.safe_rect(6, 10, 4, 1, BLUE_0)
	cv.safe_rect(7, 11, 2, 1, BLUE_0)
	cv.safe_vline(4, 3, 8, BLUE_2)
	# Crisp parchment-gold upward chevron emblem
	cv.safe_px(7, 4, PARCH_3); cv.safe_px(8, 4, PARCH_3)
	cv.safe_px(6, 5, PARCH_3); cv.safe_px(7, 5, GOLD_3); cv.safe_px(8, 5, GOLD_3); cv.safe_px(9, 5, GOLD_2)
	cv.safe_px(5, 6, GOLD_3); cv.safe_px(6, 6, GOLD_2); cv.safe_px(9, 6, GOLD_2); cv.safe_px(10, 6, GOLD_1)
	cv.safe_px(5, 7, GOLD_2); cv.safe_px(10, 7, BRONZE_2)
	# Small central gold star/boss
	cv.safe_px(7, 8, PARCH_3); cv.safe_px(8, 8, GOLD_2)


# 7: support — Aged-parchment charter scroll with crimson wax seal
func _icon_support(cv: PixelCanvas) -> void:
	# Scroll rollers (top & bottom wood/gold rods)
	cv.safe_rect(2, 2, 12, 2, WOOD_2)
	cv.safe_hline(2, 12, 2, WOOD_3)
	cv.safe_px(2, 2, GOLD_3); cv.safe_px(13, 2, GOLD_2)
	cv.safe_rect(2, 12, 12, 2, WOOD_1)
	cv.safe_hline(2, 12, 12, WOOD_2)
	cv.safe_px(2, 12, GOLD_2); cv.safe_px(13, 12, BRONZE_2)
	# Parchment body
	cv.safe_rect(3, 4, 10, 8, PARCH_1)
	cv.safe_vline(3, 4, 11, PARCH_2)
	cv.safe_hline(4, 11, 4, PARCH_3)
	cv.safe_vline(12, 4, 11, PARCH_0)
	# Faint script lines
	cv.safe_hline(5, 10, 6, WOOD_1)
	cv.safe_hline(5, 8, 8, WOOD_1)
	# Crimson wax seal + ribbon tail
	cv.safe_rect(9, 8, 3, 3, CRIM_1)
	cv.safe_px(9, 8, CRIM_2); cv.safe_px(10, 9, CRIM_2)
	cv.safe_px(11, 10, CRIM_0)
	cv.safe_px(10, 11, CRIM_1)


# 8: route — Crossroads wooden signpost with mist-teal arrow tips
func _icon_route(cv: PixelCanvas) -> void:
	# Central post
	cv.safe_rect(7, 2, 2, 12, WOOD_2)
	cv.safe_vline(7, 2, 13, WOOD_3)
	cv.safe_px(7, 2, GOLD_3); cv.safe_px(8, 2, GOLD_2)
	# Right-pointing upper plaque
	cv.safe_rect(5, 4, 7, 3, WOOD_2)
	cv.safe_hline(5, 11, 4, WOOD_3)
	cv.safe_hline(5, 11, 6, WOOD_1)
	cv.safe_px(12, 4, TEAL_1); cv.safe_px(12, 5, TEAL_2); cv.safe_px(13, 5, TEAL_2); cv.safe_px(12, 6, TEAL_0)
	# Left-pointing lower plaque
	cv.safe_rect(4, 8, 7, 3, WOOD_2)
	cv.safe_hline(4, 10, 8, WOOD_3)
	cv.safe_hline(4, 10, 10, WOOD_1)
	cv.safe_px(3, 8, TEAL_1); cv.safe_px(3, 9, TEAL_2); cv.safe_px(2, 9, TEAL_2); cv.safe_px(3, 10, TEAL_0)
	# Small stone footing base
	cv.safe_hline(5, 10, 13, STEEL_1)


# 9: dock_pin — Crisp angled antique-gold & steel thumbtack pushpin
func _icon_dock_pin(cv: PixelCanvas) -> void:
	# Tapered steel pin needle pointing bottom-right
	cv.safe_line(8, 8, 12, 12, STEEL_2)
	cv.safe_px(10, 10, STEEL_3)
	cv.safe_px(11, 11, STEEL_4)
	cv.safe_px(12, 12, STEEL_2)
	cv.safe_px(13, 13, STEEL_1)
	# Wide flanged base disk (perpendicular to needle)
	cv.safe_line(5, 9, 9, 5, GOLD_3)
	cv.safe_line(6, 10, 10, 6, GOLD_2)
	cv.safe_px(10, 6, BRONZE_2); cv.safe_px(7, 9, GOLD_1)
	# Narrow tapered neck shaft
	cv.safe_px(5, 6, GOLD_2); cv.safe_px(6, 5, GOLD_3)
	cv.safe_px(6, 6, GOLD_2); cv.safe_px(5, 7, GOLD_1)
	# Compact flared top cap
	cv.safe_line(3, 5, 5, 3, PARCH_3)
	cv.safe_line(3, 6, 6, 3, GOLD_3)
	cv.safe_px(4, 5, GOLD_2)


# 10: collapse — Slim top anchor bar with bold upward fold chevron
func _icon_collapse(cv: PixelCanvas) -> void:
	# Top anchor bar
	cv.safe_rect(3, 3, 10, 2, GOLD_2)
	cv.safe_hline(3, 12, 3, PARCH_3)
	cv.safe_hline(3, 12, 4, BRONZE_2)
	# Bold crisp upward chevron (clean 2px diagonal strokes)
	cv.safe_px(7, 7, PARCH_3); cv.safe_px(8, 7, GOLD_3)
	cv.safe_px(6, 8, PARCH_3); cv.safe_px(7, 8, GOLD_3); cv.safe_px(8, 8, GOLD_2); cv.safe_px(9, 8, GOLD_2)
	cv.safe_px(5, 9, PARCH_2); cv.safe_px(6, 9, GOLD_2); cv.safe_px(9, 9, GOLD_2); cv.safe_px(10, 9, BRONZE_2)
	cv.safe_px(4, 10, PARCH_2); cv.safe_px(5, 10, GOLD_1); cv.safe_px(10, 10, GOLD_1); cv.safe_px(11, 10, BRONZE_2)
	cv.safe_px(3, 11, PARCH_2); cv.safe_px(4, 11, GOLD_1); cv.safe_px(11, 11, GOLD_1); cv.safe_px(12, 11, BRONZE_2)


# 11: settings — Symmetric 8-tooth forged-steel & brass cogwheel
func _icon_settings(cv: PixelCanvas) -> void:
	# 4 cardinal teeth
	cv.safe_rect(6, 2, 4, 2, STEEL_2); cv.safe_hline(6, 8, 2, STEEL_4)
	cv.safe_rect(6, 12, 4, 2, STEEL_1); cv.safe_hline(6, 9, 13, STEEL_0)
	cv.safe_rect(2, 6, 2, 4, STEEL_2); cv.safe_vline(2, 6, 8, STEEL_4)
	cv.safe_rect(12, 6, 2, 4, STEEL_1); cv.safe_vline(13, 6, 9, STEEL_0)
	# 4 diagonal teeth
	cv.safe_rect(3, 3, 2, 2, STEEL_3); cv.safe_px(3, 3, STEEL_4)
	cv.safe_rect(11, 3, 2, 2, STEEL_2)
	cv.safe_rect(3, 11, 2, 2, STEEL_2)
	cv.safe_rect(11, 11, 2, 2, STEEL_0)
	# Outer steel wheel ring
	cv.safe_disc(7.5, 7.5, 4.4, 4.4, STEEL_2)
	cv.safe_px(5, 4, STEEL_4); cv.safe_px(6, 4, STEEL_4); cv.safe_px(4, 5, STEEL_4)
	cv.safe_px(10, 10, STEEL_0); cv.safe_px(11, 9, STEEL_0)
	# Antique brass inner collar
	cv.safe_disc(7.5, 7.5, 2.7, 2.7, GOLD_2)
	cv.safe_px(6, 6, GOLD_3); cv.safe_px(7, 5, GOLD_3)
	cv.safe_px(9, 9, BRONZE_2)
	# Hollow center hole (left transparent so stamp_outline rims the hole crisply)
	cv.safe_disc(7.5, 7.5, 1.3, 1.3, Color(0, 0, 0, 0))


# 12: world_map — Aged parchment map sheet with compass star
func _icon_world_map(cv: PixelCanvas) -> void:
	cv.safe_rect(2, 3, 4, 10, PARCH_1)
	cv.safe_rect(6, 2, 4, 10, PARCH_2)
	cv.safe_rect(10, 3, 4, 10, PARCH_0)
	cv.safe_vline(5, 3, 12, PARCH_0)
	cv.safe_vline(9, 2, 11, PARCH_1)
	# Coastline / mountain ink cues
	cv.safe_px(3, 6, TEAL_1); cv.safe_px(4, 7, TEAL_1); cv.safe_px(4, 8, TEAL_2)
	cv.safe_px(11, 8, WOOD_1); cv.safe_px(12, 7, WOOD_2); cv.safe_px(12, 9, WOOD_1)
	# Tiny gold compass star center
	cv.safe_px(7, 6, GOLD_3); cv.safe_px(8, 6, GOLD_2)
	cv.safe_px(7, 7, CRIM_1); cv.safe_px(8, 7, GOLD_3)


# 13: save_book — Bound leather ledger with gold clasp
func _icon_save_book(cv: PixelCanvas) -> void:
	cv.safe_rect(3, 2, 10, 12, WOOD_2)
	cv.safe_vline(3, 2, 13, WOOD_1)
	cv.safe_vline(4, 2, 13, WOOD_3)
	cv.safe_hline(5, 11, 3, PARCH_2)
	cv.safe_hline(5, 11, 12, WOOD_1)
	cv.safe_rect(6, 5, 5, 2, PARCH_1)
	cv.safe_rect(10, 7, 3, 3, GOLD_2)
	cv.safe_px(11, 8, GOLD_3)


# 14: endless_crown — Royal gold & slate crown emblem
func _icon_endless_crown(cv: PixelCanvas) -> void:
	cv.safe_rect(3, 9, 10, 4, GOLD_1)
	cv.safe_hline(3, 12, 10, GOLD_2)
	cv.safe_hline(3, 12, 12, BRONZE_2)
	# 3 peaks
	cv.safe_rect(3, 5, 2, 4, GOLD_2); cv.safe_px(3, 4, GOLD_3)
	cv.safe_rect(7, 4, 2, 5, GOLD_3); cv.safe_px(7, 3, PARCH_3)
	cv.safe_rect(11, 5, 2, 4, GOLD_2); cv.safe_px(12, 4, GOLD_3)
	# Center gems
	cv.safe_px(7, 10, BLUE_2); cv.safe_px(8, 10, BLUE_1)
	cv.safe_px(4, 10, CRIM_1); cv.safe_px(11, 10, CRIM_1)


# 15: battle_swords — Crossed forged-steel blades with antique gold hilts
func _icon_battle_swords(cv: PixelCanvas) -> void:
	cv.safe_line(3, 12, 12, 3, STEEL_3)
	cv.safe_line(4, 12, 12, 4, STEEL_2)
	cv.safe_line(12, 12, 3, 3, STEEL_3)
	cv.safe_line(11, 12, 3, 4, STEEL_1)
	cv.safe_px(12, 3, STEEL_4); cv.safe_px(3, 3, STEEL_4)
	# Hilts & pommels
	cv.safe_line(2, 9, 6, 13, GOLD_2); cv.safe_px(3, 12, GOLD_3)
	cv.safe_line(13, 9, 9, 13, GOLD_2); cv.safe_px(12, 12, GOLD_3)


# 16: story_scroll — Upright sealed chronicle scroll
func _icon_story_scroll(cv: PixelCanvas) -> void:
	cv.safe_rect(4, 2, 8, 12, PARCH_1)
	cv.safe_vline(4, 2, 13, PARCH_2)
	cv.safe_vline(11, 2, 13, PARCH_0)
	cv.safe_hline(3, 12, 2, GOLD_2); cv.safe_px(3, 2, GOLD_3)
	cv.safe_hline(3, 12, 13, WOOD_2)
	cv.safe_hline(6, 9, 5, WOOD_1)
	cv.safe_hline(6, 10, 7, WOOD_1)
	cv.safe_hline(6, 8, 9, WOOD_1)
	cv.safe_rect(8, 9, 3, 3, CRIM_1); cv.safe_px(9, 10, CRIM_2)


# 17: forge_anvil — Forged iron anvil with glowing ember spark
func _icon_forge_anvil(cv: PixelCanvas) -> void:
	cv.safe_rect(3, 6, 10, 3, STEEL_2)
	cv.safe_hline(3, 12, 6, STEEL_4)
	cv.safe_px(2, 7, STEEL_3)
	cv.safe_rect(6, 9, 4, 2, STEEL_1)
	cv.safe_rect(4, 11, 8, 2, STEEL_0)
	cv.safe_hline(4, 11, 11, IRON_2)
	# Sparkle embers above anvil
	cv.safe_px(7, 3, GOLD_3); cv.safe_px(9, 4, EMBER_1); cv.safe_px(5, 4, GOLD_2)


# 18: editor_brush — Angled painter's brush for terrain sculpting
func _icon_editor_brush(cv: PixelCanvas) -> void:
	cv.safe_line(4, 11, 12, 3, WOOD_2)
	cv.safe_line(5, 11, 12, 4, WOOD_3)
	cv.safe_rect(5, 9, 2, 2, STEEL_3)
	cv.safe_px(3, 11, TEAL_1); cv.safe_px(3, 12, TEAL_2); cv.safe_px(4, 12, TEAL_2)
	cv.safe_px(2, 12, TEAL_0)


# 19: editor_route — Tactical crimson-and-gold route pennant on stake
func _icon_editor_route(cv: PixelCanvas) -> void:
	cv.safe_vline(4, 2, 13, WOOD_3)
	cv.safe_px(4, 2, GOLD_3)
	cv.safe_rect(5, 3, 7, 5, CRIM_1)
	cv.safe_hline(5, 11, 3, CRIM_2)
	cv.safe_px(12, 4, CRIM_1); cv.safe_px(12, 5, CRIM_2); cv.safe_px(13, 5, GOLD_3)
	cv.safe_hline(5, 10, 7, CRIM_0)
	cv.safe_px(7, 5, GOLD_3); cv.safe_px(8, 5, GOLD_2)


# ---------------------------------------------------------------------------
# 6. Campaign Scroll & Banner Markers Atlas (192x32, six 32x32 markers)
# ---------------------------------------------------------------------------

func _build_campaign_markers_atlas() -> Image:
	var atlas := Image.create(MARKER_NAMES.size() * 32, 32, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))
	for i in range(MARKER_NAMES.size()):
		var cv := PixelCanvas.new(32, 32)
		match MARKER_NAMES[i]:
			"scroll_main_open": _marker_scroll(cv, false, false)
			"scroll_main_done": _marker_scroll(cv, true, false)
			"scroll_locked": _marker_scroll(cv, false, true)
			"banner_opt_open": _marker_banner(cv, TEAL_0, TEAL_1, TEAL_2, false, false)
			"banner_opt_done": _marker_banner(cv, TEAL_0, TEAL_1, GOLD_3, true, false)
			"banner_boss_open": _marker_banner(cv, CRIM_0, CRIM_1, CRIM_2, false, true)
		cv.stamp_outline(OUTLINE)
		atlas.blit_rect(cv.img, Rect2i(0, 0, 32, 32), Vector2i(i * 32, 0))
	return atlas


func _marker_scroll(cv: PixelCanvas, done: bool, locked: bool) -> void:
	var body_lo := TARNISH_1 if locked else PARCH_0
	var body_mid := TARNISH_2 if locked else (PARCH_2 if done else PARCH_1)
	var body_hi := TARNISH_3 if locked else PARCH_3
	var rod_lo := IRON_0 if locked else WOOD_1
	var rod_mid := IRON_2 if locked else WOOD_2
	var rod_hi := IRON_3 if locked else GOLD_3

	# Drop shadow base
	cv.safe_disc(16.0, 26.5, 9.0, 2.2, Color(0.05, 0.04, 0.08, 0.45))

	# Wooden/gold top & bottom scroll rollers
	cv.safe_rect(5, 5, 22, 4, rod_mid)
	cv.safe_hline(5, 26, 5, rod_hi)
	cv.safe_hline(5, 26, 8, rod_lo)
	cv.safe_rect(3, 5, 2, 4, BRASS_DIM_1 if locked else GOLD_2)
	cv.safe_rect(27, 5, 2, 4, BRASS_DIM_0 if locked else GOLD_1)

	cv.safe_rect(5, 22, 22, 4, rod_mid)
	cv.safe_hline(5, 26, 22, rod_hi if done else WOOD_3 if not locked else IRON_2)
	cv.safe_hline(5, 26, 25, rod_lo)
	cv.safe_rect(3, 22, 2, 4, BRASS_DIM_1 if locked else GOLD_2)
	cv.safe_rect(27, 22, 2, 4, BRASS_DIM_0 if locked else GOLD_1)

	# Parchment body
	cv.safe_rect(7, 9, 18, 13, body_mid)
	cv.safe_vline(7, 9, 21, body_hi)
	cv.safe_vline(8, 9, 21, body_hi if done else body_mid)
	cv.safe_vline(24, 9, 21, body_lo)
	cv.safe_hline(7, 24, 9, body_hi)
	cv.safe_hline(7, 24, 21, body_lo)

	if locked:
		# Tarnished iron padlock bar across closed scroll
		cv.safe_rect(7, 14, 18, 3, IRON_1)
		cv.safe_hline(7, 24, 14, IRON_3)
		cv.safe_rect(13, 12, 6, 7, IRON_2)
		cv.safe_rect(14, 10, 4, 3, IRON_3)
		cv.safe_px(15, 11, OUTLINE); cv.safe_px(16, 11, OUTLINE)
		cv.safe_px(15, 15, OUTLINE); cv.safe_px(16, 15, OUTLINE)
	elif done:
		# Gold border trim + bright victory seal star
		cv.safe_hline(9, 22, 11, GOLD_2)
		cv.safe_hline(9, 22, 19, GOLD_1)
		cv.safe_hline(10, 21, 13, WOOD_1)
		cv.safe_hline(10, 18, 15, WOOD_1)
		cv.safe_disc(20.5, 17.5, 3.2, 3.2, GOLD_2)
		cv.safe_disc(20.5, 17.5, 2.0, 2.0, GOLD_3)
		cv.safe_px(20, 16, PARCH_3)
	else:
		# Crisp text ink strokes + crimson wax seal
		cv.safe_hline(10, 20, 12, WOOD_1)
		cv.safe_hline(10, 22, 14, WOOD_1)
		cv.safe_hline(10, 17, 16, WOOD_1)
		cv.safe_disc(20.0, 18.0, 3.1, 3.1, CRIM_1)
		cv.safe_px(19, 17, CRIM_2); cv.safe_px(20, 17, CRIM_2)
		cv.safe_px(21, 19, CRIM_0)
		cv.safe_px(19, 21, CRIM_1); cv.safe_px(21, 21, CRIM_0)


func _marker_banner(cv: PixelCanvas, cloth_lo: Color, cloth_mid: Color, cloth_hi: Color, done: bool, boss: bool) -> void:
	# Shadow base
	cv.safe_disc(16.0, 28.0, 8.0, 2.0, Color(0.05, 0.04, 0.08, 0.45))

	# Vertical golden spear pole & finial
	cv.safe_rect(15, 2, 2, 26, WOOD_2)
	cv.safe_vline(15, 2, 27, WOOD_3)
	if boss:
		# Crown finial for Act I Finale boss banner
		cv.safe_rect(12, 2, 8, 3, GOLD_2)
		cv.safe_px(12, 1, GOLD_3); cv.safe_px(15, 1, PARCH_3); cv.safe_px(16, 1, GOLD_3); cv.safe_px(19, 1, GOLD_3)
	else:
		cv.safe_px(15, 2, GOLD_3); cv.safe_px(16, 2, GOLD_2)
		cv.safe_px(15, 1, PARCH_3)

	# Crossbar rod with gold caps
	cv.safe_rect(6, 6, 20, 3, GOLD_2 if (boss or done) else WOOD_2)
	cv.safe_hline(6, 25, 6, GOLD_3)
	cv.safe_hline(6, 25, 8, BRONZE_2)
	cv.safe_rect(4, 6, 2, 3, GOLD_3)
	cv.safe_rect(26, 6, 2, 3, GOLD_1)

	# Swallowtail banner cloth hanging down
	cv.safe_rect(8, 9, 16, 14, cloth_mid)
	cv.safe_vline(8, 9, 25, cloth_hi)
	cv.safe_vline(9, 9, 23, GOLD_2 if (boss or done) else cloth_hi)
	cv.safe_vline(23, 9, 25, cloth_lo)
	cv.safe_vline(22, 9, 23, GOLD_1 if (boss or done) else cloth_lo)
	cv.safe_hline(8, 23, 9, cloth_hi)
	# Twin swallowtail tips
	cv.safe_rect(8, 23, 5, 3, cloth_mid)
	cv.safe_rect(19, 23, 5, 3, cloth_mid)
	cv.safe_px(9, 26, cloth_lo); cv.safe_px(10, 26, cloth_mid)
	cv.safe_px(21, 26, cloth_mid); cv.safe_px(22, 26, cloth_lo)
	cv.safe_hline(10, 21, 22, GOLD_2 if (boss or done) else cloth_hi)

	# Center heraldic emblem
	if boss:
		cv.safe_disc(15.5, 15.5, 4.2, 4.2, GOLD_2)
		cv.safe_disc(15.5, 15.5, 2.7, 2.7, CRIM_0)
		cv.safe_px(15, 14, PARCH_3); cv.safe_px(16, 14, GOLD_3)
		cv.safe_px(15, 15, GOLD_3); cv.safe_px(16, 15, GOLD_2)
		cv.safe_px(15, 16, GOLD_2); cv.safe_px(16, 16, GOLD_1)
	elif done:
		cv.safe_px(15, 13, PARCH_3); cv.safe_px(16, 13, GOLD_3)
		cv.safe_hline(13, 18, 15, GOLD_3)
		cv.safe_rect(14, 14, 4, 4, GOLD_2)
		cv.safe_px(15, 15, PARCH_3)
	else:
		cv.safe_hline(12, 19, 15, PARCH_2)
		cv.safe_vline(15, 12, 18, PARCH_2)
		cv.safe_vline(16, 12, 18, GOLD_2)


func _point_in_poly(p: Vector2, poly: Array) -> bool:
	var inside := false
	var j := poly.size() - 1
	for i in range(poly.size()):
		var pi: Vector2 = poly[i]
		var pj: Vector2 = poly[j]
		if ((pi.y > p.y) != (pj.y > p.y)) and (p.x < (pj.x - pi.x) * (p.y - pi.y) / (pj.y - pi.y + 0.0001) + pi.x):
			inside = not inside
		j = i
	return inside
