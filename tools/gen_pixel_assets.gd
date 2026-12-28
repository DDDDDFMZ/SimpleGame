extends SceneTree

## Generates handcrafted pixel-art sprite sheets into res://assets/art/:
##   - units/<def_id>.png for all 13 units (4 cols x 4 rows: idle, move, attack, hit/death)
##   - tiles/props_buildings.png (player/enemy camps healthy+damaged, signpost, rally flag)
##   - vfx/projectiles.png (arrow, heavy_bolt, arcane_orb, lead_shot)
##
## Run:
##   godot --headless --path . --script tools/gen_pixel_assets.gd

const OUTLINE := Color("#14101C")

# 4-tone faction key ramp (matches unit_sprite.gdshader)
const F0 := Color("#132642") # deep shadow
const F1 := Color("#1F3F66") # shadow
const F2 := Color("#3B75B8") # mid
const F3 := Color("#7AB6EB") # highlight

# Shared material ramps (top-left 45° lit)
const STEEL0 := Color("#343B46")
const STEEL1 := Color("#545C68")
const STEEL2 := Color("#8894A4")
const STEEL3 := Color("#B8C2CC")
const STEEL4 := Color("#E2E8F0")

const GOLD0 := Color("#7F5A1C")
const GOLD1 := Color("#B38229")
const GOLD2 := Color("#D9A441")
const GOLD3 := Color("#F5D46B")

const WOOD0 := Color("#3A2818")
const WOOD1 := Color("#5E4427")
const WOOD2 := Color("#8A6840")
const WOOD3 := Color("#B08B5B")

const LEATHER0 := Color("#30221C")
const LEATHER1 := Color("#4C3528")
const LEATHER2 := Color("#6E4E38")
const LEATHER3 := Color("#916B4B")

const SKIN0 := Color("#966850")
const SKIN1 := Color("#C28E6E")
const SKIN2 := Color("#DFB291")

const CLOTH0 := Color("#6B645A")
const CLOTH1 := Color("#9A9284")
const CLOTH2 := Color("#C7C0B2")
const CLOTH3 := Color("#EAE4D6")

const BOOTS := Color("#2A2226")
const BOOTS_HI := Color("#46393E")

const STONE0 := Color("#292526")
const STONE1 := Color("#3E3936")
const STONE2 := Color("#56504A")
const STONE3 := Color("#736B62")
const STONE4 := Color("#948B7E")

const EMBER0 := Color("#8C2B1A")
const EMBER1 := Color("#D95C24")
const EMBER2 := Color("#F2A03D")
const EMBER3 := Color("#FFF0A6")

const ARCANE0 := Color("#1E4448")
const ARCANE1 := Color("#3F8B87")
const ARCANE2 := Color("#7FD6C8")
const ARCANE3 := Color("#D9FFF6")

const HEAL0 := Color("#22593A")
const HEAL1 := Color("#3F9960")
const HEAL2 := Color("#82DC96")
const HEAL3 := Color("#E2FFE6")

# Enemy camp crimson ramp
const E0 := Color("#360E14")
const E1 := Color("#5E1A20")
const E2 := Color("#B83B3B")
const E3 := Color("#E86F64")

# Bespoke noble / veteran / maritime palettes
const VET0 := Color("#383E46")
const VET1 := Color("#545C66")
const VET2 := Color("#7D8791")
const VET3 := Color("#ABB4BD")
const OCHRE0 := Color("#543A1C")
const OCHRE1 := Color("#7C5629")
const OCHRE2 := Color("#A87B3A")
const OCHRE3 := Color("#CFA155")

const ROYAL0 := Color("#591822")
const ROYAL1 := Color("#852530")
const ROYAL2 := Color("#BA3A44")
const ROYAL3 := Color("#E66E6E")
const IVORY0 := Color("#6E7380")
const IVORY1 := Color("#9CA3B0")
const IVORY2 := Color("#CDD3DE")
const IVORY3 := Color("#F2F5FA")

const COURT0 := Color("#20183D")
const COURT1 := Color("#362863")
const COURT2 := Color("#5B4696")
const COURT3 := Color("#9680D4")

const SEA0 := Color("#12242C")
const SEA1 := Color("#1E3C4A")
const SEA2 := Color("#32667A")
const SEA3 := Color("#63A4BA")

const BRV0 := Color("#2A2628")
const BRV1 := Color("#463F3A")
const BRV2 := Color("#685E50")
const BRV3 := Color("#91846E")

const HORSE0 := Color("#2E1D15")
const HORSE1 := Color("#4A3022")
const HORSE2 := Color("#6E4932")
const HORSE3 := Color("#9C6C4A")

const SMOKE0 := Color("#26222B")
const SMOKE1 := Color("#433F4A")
const SMOKE2 := Color("#676370")


func _initialize() -> void:
	var units_dir := ProjectSettings.globalize_path("res://assets/art/units")
	var tiles_dir := ProjectSettings.globalize_path("res://assets/art/tiles")
	var vfx_dir := ProjectSettings.globalize_path("res://assets/art/vfx")
	DirAccess.make_dir_recursive_absolute(units_dir)
	DirAccess.make_dir_recursive_absolute(tiles_dir)
	DirAccess.make_dir_recursive_absolute(vfx_dir)

	var small_units := [
		"swordsman", "spearman", "archer", "rogue", "mage", "cleric",
		"company_veteran", "court_mage", "free_captain", "dock_bravo",
	]
	var large_units := ["knight", "royal_knight", "catapult"]

	for def_id in small_units:
		var sheet := _build_unit_sheet(String(def_id), 24)
		var out_path := units_dir.path_join("%s.png" % def_id)
		var err := sheet.save_png(out_path)
		if err != OK:
			printerr("Failed saving %s (%d)" % [out_path, err])
			quit(1)
			return
		print("GENERATED unit %s -> %dx%d" % [def_id, sheet.get_width(), sheet.get_height()])

	for def_id in large_units:
		var sheet := _build_unit_sheet(String(def_id), 32)
		var out_path := units_dir.path_join("%s.png" % def_id)
		var err := sheet.save_png(out_path)
		if err != OK:
			printerr("Failed saving %s (%d)" % [out_path, err])
			quit(1)
			return
		print("GENERATED unit %s -> %dx%d" % [def_id, sheet.get_width(), sheet.get_height()])

	var props_img := _build_props_atlas()
	var props_path := tiles_dir.path_join("props_buildings.png")
	if props_img.save_png(props_path) != OK:
		printerr("Failed saving props_buildings.png")
		quit(1)
		return
	print("GENERATED props_buildings -> %dx%d" % [props_img.get_width(), props_img.get_height()])

	var proj_img := _build_projectiles_atlas()
	var proj_path := vfx_dir.path_join("projectiles.png")
	if proj_img.save_png(proj_path) != OK:
		printerr("Failed saving projectiles.png")
		quit(1)
		return
	print("GENERATED projectiles -> %dx%d" % [proj_img.get_width(), proj_img.get_height()])

	print("ALL PIXEL ASSETS GENERATED SUCCESSFULLY")
	quit(0)


# ---------------------------------------------------------------------------
# Mini pixel canvas helpers (with clipping & outline stamping per frame)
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
		if x >= 1 and y >= 1 and x < w - 1 and y < h - 1:
			img.set_pixel(x, y, c)

	func raw_px(x: int, y: int, c: Color) -> void:
		if x >= 0 and y >= 0 and x < w and y < h:
			img.set_pixel(x, y, c)

	func rect(x: int, y: int, rw: int, rh: int, c: Color) -> void:
		for yy in range(y, y + rh):
			for xx in range(x, x + rw):
				px(xx, yy, c)

	func hline(x0: int, x1: int, y: int, c: Color) -> void:
		for x in range(mini(x0, x1), maxi(x0, x1) + 1):
			px(x, y, c)

	func vline(x: int, y0: int, y1: int, c: Color) -> void:
		for y in range(mini(y0, y1), maxi(y0, y1) + 1):
			px(x, y, c)

	func line(x0: int, y0: int, x1: int, y1: int, c: Color) -> void:
		var dx := absi(x1 - x0)
		var sx := 1 if x0 < x1 else -1
		var dy := -absi(y1 - y0)
		var sy := 1 if y0 < y1 else -1
		var err := dx + dy
		var x := x0
		var y := y0
		while true:
			px(x, y, c)
			if x == x1 and y == y1:
				break
			var e2 := 2 * err
			if e2 >= dy:
				err += dy
				x += sx
			if e2 <= dx:
				err += dx
				y += sy

	func disc(cx: int, cy: int, rx: float, ry: float, c: Color) -> void:
		var x0 := int(floor(cx - rx))
		var x1 := int(ceil(cx + rx))
		var y0 := int(floor(cy - ry))
		var y1 := int(ceil(cy + ry))
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var nx := (float(x) - float(cx)) / maxf(0.1, rx)
				var ny := (float(y) - float(cy)) / maxf(0.1, ry)
				if nx * nx + ny * ny <= 1.0:
					px(x, y, c)

	func ring(cx: int, cy: int, rx: float, ry: float, thickness: float, c: Color) -> void:
		var x0 := int(floor(cx - rx - thickness))
		var x1 := int(ceil(cx + rx + thickness))
		var y0 := int(floor(cy - ry - thickness))
		var y1 := int(ceil(cy + ry + thickness))
		for y in range(y0, y1 + 1):
			for x in range(x0, x1 + 1):
				var nx := (float(x) - float(cx)) / maxf(0.1, rx)
				var ny := (float(y) - float(cy)) / maxf(0.1, ry)
				var d := sqrt(nx * nx + ny * ny)
				if absf(d - 1.0) <= thickness / maxf(1.0, (rx + ry) * 0.5):
					px(x, y, c)

	func tri(p0: Vector2i, p1: Vector2i, p2: Vector2i, c: Color) -> void:
		var min_x := mini(p0.x, mini(p1.x, p2.x))
		var max_x := maxi(p0.x, maxi(p1.x, p2.x))
		var min_y := mini(p0.y, mini(p1.y, p2.y))
		var max_y := maxi(p0.y, maxi(p1.y, p2.y))
		for y in range(min_y, max_y + 1):
			for x in range(min_x, max_x + 1):
				if _point_in_tri(Vector2(x + 0.5, y + 0.5), Vector2(p0), Vector2(p1), Vector2(p2)):
					px(x, y, c)

	func _point_in_tri(p: Vector2, a: Vector2, b: Vector2, c: Vector2) -> bool:
		var d1 := (p.x - b.x) * (a.y - b.y) - (a.x - b.x) * (p.y - b.y)
		var d2 := (p.x - c.x) * (b.y - c.y) - (b.x - c.x) * (p.y - c.y)
		var d3 := (p.x - a.x) * (c.y - a.y) - (c.x - a.x) * (p.y - a.y)
		var has_neg := (d1 < 0) or (d2 < 0) or (d3 < 0)
		var has_pos := (d1 > 0) or (d2 > 0) or (d3 > 0)
		return not (has_neg and has_pos)

	func stamp_outline(col: Color) -> void:
		var copy := img.duplicate()
		var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
		for y in range(h):
			for x in range(w):
				if copy.get_pixel(x, y).a > 0.5:
					continue
				for d in dirs:
					var nx: int = x + d.x
					var ny: int = y + d.y
					if nx >= 0 and ny >= 0 and nx < w and ny < h and copy.get_pixel(nx, ny).a > 0.5:
						img.set_pixel(x, y, col)
						break

	func shift_into(dx: int, dy: int) -> PixelCanvas:
		var out := PixelCanvas.new(w, h)
		for y in range(h):
			for x in range(w):
				var c := img.get_pixel(x, y)
				if c.a > 0.5:
					out.px(x + dx, y + dy, c)
		return out

	func collapse_into(stage: int, base_y: int) -> PixelCanvas:
		var out := PixelCanvas.new(w, h)
		if stage == 0:
			# Hit recoil: lean back slightly + bright edge flash
			for y in range(h):
				for x in range(w):
					var c := img.get_pixel(x, y)
					if c.a > 0.5:
						var lean := -1 if y < base_y - 5 else 0
						var col := c.lightened(0.28) if (x + y) % 5 == 0 else c
						out.px(x + lean, y, col)
			return out
		elif stage == 1:
			# Kneeling / buckling downward
			for y in range(h):
				for x in range(w):
					var c := img.get_pixel(x, y)
					if c.a > 0.5:
						var sy := int(lerpf(float(base_y), float(y), 0.72)) + 1
						var sx := x - int(round((float(base_y - y)) * 0.14))
						out.px(sx, sy, c.darkened(0.08))
			return out
		elif stage == 2:
			# Collapsing sideways flat
			for y in range(h):
				for x in range(w):
					var c := img.get_pixel(x, y)
					if c.a > 0.5:
						var rx := w / 2 + int(round((float(y) - float(base_y) + 8.0) * 0.7))
						var ry := base_y - 3 + int(round((float(x) - float(w) * 0.5) * 0.35))
						out.px(rx, ry, c.darkened(0.20))
			return out
		else:
			# Fallen low corpse silhouette near baseline
			for y in range(h):
				for x in range(w):
					var c := img.get_pixel(x, y)
					if c.a > 0.5:
						var rx := w / 2 + int(round((float(y) - float(base_y) + 8.0) * 0.85))
						var ry := base_y - 1 + int(round((float(x) - float(w) * 0.5) * 0.22))
						out.px(rx, ry, c.darkened(0.32))
			return out


func _build_unit_sheet(def_id: String, frame_sz: int) -> Image:
	var sheet := Image.create(frame_sz * 4, frame_sz * 4, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0, 0, 0, 0))
	var base_y := 21 if frame_sz == 24 else 28
	for row in range(4):
		for col in range(4):
			var cv := PixelCanvas.new(frame_sz, frame_sz)
			if row == 3:
				# Row 3: hit (col 0) + death stages (col 1, 2, 3)
				_paint_unit_frame(cv, def_id, 0, 0)
				cv = cv.collapse_into(col, base_y)
			else:
				_paint_unit_frame(cv, def_id, row, col)
			cv.stamp_outline(OUTLINE)
			sheet.blit_rect(cv.img, Rect2i(0, 0, frame_sz, frame_sz), Vector2i(col * frame_sz, row * frame_sz))
	return sheet


func _paint_unit_frame(cv: PixelCanvas, def_id: String, row: int, col: int) -> void:
	match def_id:
		"swordsman": _draw_swordsman(cv, row, col)
		"spearman": _draw_spearman(cv, row, col)
		"archer": _draw_archer(cv, row, col)
		"rogue": _draw_rogue(cv, row, col)
		"mage": _draw_mage(cv, row, col)
		"cleric": _draw_cleric(cv, row, col)
		"company_veteran": _draw_company_veteran(cv, row, col)
		"court_mage": _draw_court_mage(cv, row, col)
		"free_captain": _draw_free_captain(cv, row, col)
		"dock_bravo": _draw_dock_bravo(cv, row, col)
		"knight": _draw_knight(cv, row, col, false)
		"royal_knight": _draw_knight(cv, row, col, true)
		"catapult": _draw_ballista(cv, row, col)


# Common human animation offsets
func _human_anim(row: int, col: int) -> Dictionary:
	var bob := 0
	var step := 0
	var atk := -1
	if row == 0: # idle 2f+2 repeat
		bob = 1 if (col == 1 or col == 3) else 0
	elif row == 1: # move 4f
		if col == 0:
			step = 1; bob = -1
		elif col == 1:
			step = 0; bob = 0
		elif col == 2:
			step = -1; bob = -1
		else:
			step = 0; bob = 0
	elif row == 2: # attack 4f
		atk = col
		bob = 1 if col == 1 else 0
	return {"bob": bob, "step": step, "atk": atk}


func _draw_legs(cv: PixelCanvas, cx: int, y_hip: int, step: int, pant_dark: Color, pant_mid: Color) -> void:
	var lx := cx - 2
	var rx := cx + 1
	var l_len := 2
	var r_len := 2
	if step > 0:
		lx = cx - 3
		rx = cx + 1
		l_len = 2
		r_len = 1
	elif step < 0:
		lx = cx - 2
		rx = cx + 2
		l_len = 1
		r_len = 2
	cv.rect(lx, y_hip, 2, 3, pant_dark)
	cv.rect(rx, y_hip, 2, 3, pant_mid)
	cv.rect(lx, y_hip + 3, 2, l_len, BOOTS)
	cv.px(lx, y_hip + 3, BOOTS_HI)
	cv.rect(rx, y_hip + 3, 2, r_len, BOOTS)
	cv.px(rx, y_hip + 3, BOOTS_HI)


# 1. SWORDSMAN (24x24, faction key 4-tone)
func _draw_swordsman(cv: PixelCanvas, row: int, col: int) -> void:
	var a := _human_anim(row, col)
	var bob: int = a["bob"]
	var atk: int = a["atk"]
	var cx := 12
	var hy := 16
	_draw_legs(cv, cx, hy, a["step"], F0, F1)
	# Tabard & torso
	cv.rect(cx - 3, 11 + bob, 6, 6, F2)
	cv.vline(cx - 3, 11 + bob, 16 + bob, F3)
	cv.vline(cx + 2, 11 + bob, 16 + bob, F1)
	cv.hline(cx - 3, cx + 2, 14 + bob, LEATHER1)
	cv.px(cx, 14 + bob, GOLD2)
	# Shoulder pauldrons
	cv.rect(cx - 4, 10 + bob, 2, 3, STEEL2)
	cv.px(cx - 4, 10 + bob, STEEL4)
	cv.rect(cx + 2, 10 + bob, 2, 3, STEEL1)
	# Kettle steel helm & face
	cv.rect(cx - 2, 8 + bob, 4, 3, SKIN1)
	cv.px(cx - 2, 8 + bob, SKIN2)
	cv.px(cx + 1, 9 + bob, Color("#1E1824")) # eye
	cv.rect(cx - 3, 5 + bob, 6, 3, STEEL2)
	cv.hline(cx - 4, cx + 3, 7 + bob, STEEL3)
	cv.hline(cx - 2, cx + 1, 5 + bob, STEEL4)
	cv.vline(cx + 2, 5 + bob, 7 + bob, STEEL1)
	cv.px(cx, 4 + bob, F2) # tiny crest tuft
	# Kite shield on left
	var sx := cx - 6 + (1 if atk == 0 else (0 if atk < 0 else -1))
	var sy := 10 + bob
	cv.rect(sx, sy, 4, 5, F2)
	cv.rect(sx, sy + 5, 3, 2, F1)
	cv.px(sx + 1, sy + 7, F0)
	cv.vline(sx, sy, sy + 4, F3)
	cv.hline(sx, sx + 3, sy, STEEL3)
	cv.px(sx + 1, sy + 2, GOLD3)
	cv.px(sx + 2, sy + 2, GOLD2)
	cv.px(sx + 1, sy + 3, GOLD1)
	# Broadsword on right
	var hilt := Vector2i(cx + 4, 12 + bob)
	var tip := Vector2i(cx + 8, 5 + bob)
	if atk == 0: # windup back-up
		hilt = Vector2i(cx + 3, 9 + bob)
		tip = Vector2i(cx - 1, 3 + bob)
	elif atk == 1: # slash forward!
		hilt = Vector2i(cx + 5, 11 + bob)
		tip = Vector2i(cx + 10, 12 + bob)
	elif atk == 2: # follow-through low
		hilt = Vector2i(cx + 5, 13 + bob)
		tip = Vector2i(cx + 9, 17 + bob)
	elif atk == 3: # recover
		hilt = Vector2i(cx + 4, 12 + bob)
		tip = Vector2i(cx + 8, 7 + bob)
	cv.line(hilt.x, hilt.y, tip.x, tip.y, STEEL3)
	cv.px(tip.x, tip.y, STEEL4)
	cv.px(hilt.x, hilt.y, GOLD2)
	cv.px(hilt.x - 1, hilt.y + 1, GOLD1)
	cv.px(hilt.x + 1, hilt.y - 1, GOLD2)
	if atk == 1:
		cv.line(cx + 8, 7, cx + 10, 11, STEEL4)
		cv.px(cx + 9, 13, GOLD3)


# 2. SPEARMAN (24x24, faction key 4-tone)
func _draw_spearman(cv: PixelCanvas, row: int, col: int) -> void:
	var a := _human_anim(row, col)
	var bob: int = a["bob"]
	var atk: int = a["atk"]
	var cx := 11
	_draw_legs(cv, cx, 16, a["step"], F0, F1)
	# Tunic & breastplate
	cv.rect(cx - 2, 10 + bob, 5, 7, F2)
	cv.vline(cx - 2, 10 + bob, 16 + bob, F3)
	cv.vline(cx + 2, 10 + bob, 16 + bob, F0)
	cv.rect(cx - 2, 10 + bob, 4, 3, STEEL2)
	cv.hline(cx - 2, cx + 1, 10 + bob, STEEL3)
	cv.hline(cx - 2, cx + 2, 14 + bob, LEATHER1)
	# Sallet helm with cheek guard
	cv.rect(cx - 2, 7 + bob, 4, 3, SKIN1)
	cv.px(cx + 1, 8 + bob, Color("#1E1824"))
	cv.rect(cx - 3, 5 + bob, 5, 2, STEEL2)
	cv.hline(cx - 3, cx + 1, 5 + bob, STEEL4)
	cv.line(cx - 4, 7 + bob, cx - 2, 9 + bob, STEEL1)
	cv.px(cx + 2, 6 + bob, STEEL3)
	# Small buckler on off-hand
	cv.disc(cx - 4, 13 + bob, 2.0, 2.2, F1)
	cv.px(cx - 4, 12 + bob, F3)
	cv.px(cx - 4, 13 + bob, GOLD2)
	# Long diagonal pike / spear
	var thrust := 0
	if atk == 0: thrust = -2
	elif atk == 1: thrust = 3
	elif atk == 2: thrust = 2
	elif atk == 3: thrust = 0
	var p0 := Vector2i(cx - 5 + thrust, 15 + bob - (1 if atk == 1 else 0))
	var p1 := Vector2i(cx + 8 + thrust, 6 + bob - (1 if atk == 1 else 0))
	if atk == 1:
		p0 = Vector2i(cx - 3, 12 + bob)
		p1 = Vector2i(cx + 10, 11 + bob)
	elif atk == 2:
		p0 = Vector2i(cx - 3, 13 + bob)
		p1 = Vector2i(cx + 9, 12 + bob)
	cv.line(p0.x, p0.y, p1.x, p1.y, WOOD2)
	cv.px(p1.x, p1.y, STEEL4)
	cv.px(p1.x + (1 if p1.x < 21 else 0), p1.y, STEEL3)
	cv.px(p1.x - 1, p1.y + (1 if atk != 1 else 0), STEEL2)
	# Tiny pennant below spearhead
	var fx := p1.x - 2
	var fy := p1.y + 1
	cv.px(fx, fy, F3)
	cv.px(fx - 1, fy + 1, F2)
	cv.px(fx, fy + 1, F1)


# 3. ARCHER (24x24, faction key 4-tone)
func _draw_archer(cv: PixelCanvas, row: int, col: int) -> void:
	var a := _human_anim(row, col)
	var bob: int = a["bob"]
	var atk: int = a["atk"]
	var cx := 11
	_draw_legs(cv, cx, 16, a["step"], LEATHER0, LEATHER1)
	# Quiver & fletched arrows behind back
	cv.line(cx - 5, 13 + bob, cx - 2, 8 + bob, LEATHER1)
	cv.px(cx - 3, 7 + bob, CLOTH2)
	cv.px(cx - 4, 7 + bob, F3)
	# Jerkin & cloak
	cv.rect(cx - 2, 10 + bob, 5, 6, F2)
	cv.vline(cx - 2, 10 + bob, 15 + bob, F3)
	cv.vline(cx + 2, 10 + bob, 15 + bob, F0)
	cv.hline(cx - 2, cx + 2, 13 + bob, LEATHER2)
	# Scarf fluttering back
	var sway := 1 if (col % 2 == 1) else 0
	cv.line(cx - 2, 10 + bob, cx - 6, 12 + bob + sway, F2)
	cv.px(cx - 6, 12 + bob + sway, F3)
	# Hooded head
	cv.rect(cx - 1, 7 + bob, 3, 3, SKIN1)
	cv.px(cx + 1, 8 + bob, Color("#1E1824"))
	cv.rect(cx - 3, 4 + bob, 6, 3, F2)
	cv.hline(cx - 3, cx + 1, 4 + bob, F3)
	cv.px(cx - 4, 6 + bob, F1)
	cv.px(cx - 3, 7 + bob, F0)
	# Recurve bow
	var bx := cx + 5
	var pull := 0
	if atk == 0: pull = -2
	elif atk == 1: pull = 0
	elif atk == 2: pull = 1
	cv.line(bx - 1, 6 + bob, bx + 2, 10 + bob, WOOD2)
	cv.line(bx + 2, 10 + bob, bx + 2, 13 + bob, WOOD3)
	cv.line(bx + 2, 13 + bob, bx - 1, 17 + bob, WOOD1)
	# Bowstring
	cv.line(bx - 1, 6 + bob, bx - 1 + pull, 11 + bob, CLOTH2)
	cv.line(bx - 1 + pull, 11 + bob, bx - 1, 17 + bob, CLOTH1)
	if atk == 0:
		# Drawn arrow
		cv.hline(bx - 3, bx + 4, 11 + bob, WOOD2)
		cv.px(bx + 4, 11 + bob, STEEL4)
	elif atk == 1:
		# Release flash!
		cv.hline(bx + 2, bx + 5, 11 + bob, GOLD3)
		cv.px(bx + 5, 10 + bob, CLOTH3)


# 4. ROGUE (24x24, faction key 4-tone)
func _draw_rogue(cv: PixelCanvas, row: int, col: int) -> void:
	var a := _human_anim(row, col)
	var bob: int = a["bob"]
	var atk: int = a["atk"]
	var cx := 12
	var lean := 1 if (row == 1 or atk == 1) else 0
	# Nimble crouched legs
	_draw_legs(cv, cx - 1, 16, a["step"] * (2 if row == 1 else 1), F0, F1)
	# Low crouched torso + belt + dagger sheath
	cv.rect(cx - 3 + lean, 12 + bob, 6, 5, F1)
	cv.vline(cx - 3 + lean, 12 + bob, 16 + bob, F2)
	cv.px(cx - 2 + lean, 12 + bob, F3)
	cv.hline(cx - 3 + lean, cx + 2 + lean, 14 + bob, LEATHER1)
	cv.px(cx, 14 + bob, STEEL3)
	# Flowing scarf tail
	var sway := (col % 2)
	cv.line(cx - 2 + lean, 11 + bob, cx - 7, 10 + bob + sway, F2)
	cv.px(cx - 8, 11 + bob + sway, F3)
	cv.px(cx - 6, 12 + bob + sway, F1)
	# Deep hood & dark mask
	cv.rect(cx - 2 + lean, 7 + bob, 5, 4, F1)
	cv.hline(cx - 2 + lean, cx + 1 + lean, 7 + bob, F3)
	cv.px(cx - 3 + lean, 8 + bob, F0)
	cv.rect(cx + lean, 9 + bob, 3, 2, Color("#1D1924"))
	cv.px(cx + 2 + lean, 9 + bob, GOLD3) # glinting eye!
	# Twin curved daggers
	if atk == 1:
		cv.line(cx + 3, 12, cx + 9, 10, STEEL4)
		cv.line(cx + 2, 15, cx + 8, 14, STEEL3)
		cv.px(cx + 9, 11, GOLD3)
	elif atk == 0:
		cv.line(cx - 1, 12, cx - 5, 8, STEEL3)
		cv.line(cx + 2, 14, cx + 6, 12, STEEL4)
	else:
		cv.line(cx + 3 + lean, 13 + bob, cx + 7 + lean, 11 + bob, STEEL3)
		cv.px(cx + 7 + lean, 11 + bob, STEEL4)
		cv.line(cx - 3 + lean, 14 + bob, cx - 6 + lean, 16 + bob, STEEL2)


# 5. MAGE (24x24, faction key 4-tone)
func _draw_mage(cv: PixelCanvas, row: int, col: int) -> void:
	var a := _human_anim(row, col)
	var bob: int = a["bob"]
	var atk: int = a["atk"]
	var cx := 11
	# Long flowing robe reaching ground
	cv.rect(cx - 3, 12 + bob, 6, 9 - bob, F1)
	cv.rect(cx - 4, 18, 8, 3, F1)
	cv.vline(cx - 3, 12 + bob, 19, F2)
	cv.px(cx - 2, 12 + bob, F3)
	cv.hline(cx - 4, cx + 3, 20, GOLD2) # gold hem
	cv.vline(cx + 2, 12 + bob, 19, F0)
	cv.px(cx, 15 + bob, GOLD2) # chest sigil
	cv.px(cx, 16 + bob, GOLD3)
	# Face + tall pointed hat with curved brim
	cv.rect(cx - 1, 9 + bob, 3, 3, SKIN1)
	cv.px(cx + 1, 10 + bob, Color("#1E1824"))
	cv.hline(cx - 5, cx + 4, 9 + bob, F2)
	cv.hline(cx - 4, cx + 2, 8 + bob, F1)
	cv.rect(cx - 3, 6 + bob, 5, 2, F2)
	cv.hline(cx - 3, cx + 1, 7 + bob, GOLD2) # hat band
	cv.rect(cx - 2, 4 + bob, 3, 2, F3)
	cv.px(cx - 3, 3 + bob, F2)
	cv.px(cx - 4, 4 + bob, F1)
	# Gnarly arcane staff + glowing cyan orb
	var sx := cx + 5 + (1 if atk == 1 else 0)
	cv.line(sx, 20, sx, 8 + bob, WOOD1)
	cv.px(sx, 12 + bob, WOOD2)
	cv.px(sx - 1, 8 + bob, GOLD2)
	cv.px(sx + 1, 8 + bob, GOLD2)
	var orb_r := 1.8 if (atk == 1 or atk == 2) else (1.4 if col % 2 == 1 else 1.1)
	var oy := 6 + bob - (1 if atk == 1 else 0)
	cv.disc(sx, oy, orb_r, orb_r, ARCANE2)
	cv.px(sx, oy, ARCANE3)
	if atk == 1:
		cv.px(sx + 2, oy - 1, ARCANE3)
		cv.px(sx + 3, oy, ARCANE2)
		cv.px(sx + 2, oy + 2, ARCANE3)


# 6. CLERIC (24x24, faction key 4-tone)
func _draw_cleric(cv: PixelCanvas, row: int, col: int) -> void:
	var a := _human_anim(row, col)
	var bob: int = a["bob"]
	var atk: int = a["atk"]
	var cx := 11
	# Cream vestments + faction stole
	cv.rect(cx - 3, 11 + bob, 6, 9 - bob, CLOTH1)
	cv.rect(cx - 4, 18, 8, 3, CLOTH0)
	cv.vline(cx - 3, 11 + bob, 19, CLOTH2)
	cv.vline(cx - 1, 11 + bob, 20, F2)
	cv.vline(cx, 11 + bob, 20, F3)
	cv.px(cx - 1, 14 + bob, GOLD2)
	cv.px(cx, 14 + bob, GOLD3)
	cv.hline(cx - 4, cx + 3, 20, GOLD1)
	# Face + winged miter / wimple veil
	cv.rect(cx - 2, 8 + bob, 4, 3, SKIN1)
	cv.px(cx + 1, 9 + bob, Color("#1E1824"))
	cv.rect(cx - 3, 4 + bob, 6, 4, CLOTH2)
	cv.hline(cx - 2, cx + 1, 4 + bob, CLOTH3)
	cv.vline(cx - 1, 5 + bob, 7 + bob, F2)
	cv.hline(cx - 3, cx + 2, 6 + bob, GOLD2)
	cv.px(cx, 3 + bob, GOLD3)
	# Brass sun-mace / censer staff with emerald-gold heal sparkle
	var sx := cx + 5
	cv.vline(sx, 8 + bob, 20, WOOD2)
	cv.disc(sx, 7 + bob, 1.8, 1.8, GOLD2)
	cv.px(sx, 6 + bob, GOLD3)
	if atk == 1 or atk == 2 or col == 1:
		cv.px(sx, 4 + bob, HEAL3)
		cv.px(sx + 2, 6 + bob, HEAL2)
		cv.px(sx - 2, 6 + bob, HEAL2)
		if atk == 1:
			cv.px(sx + 3, 7 + bob, HEAL3)
			cv.px(sx, 7 + bob, HEAL3)


# 7. COMPANY VETERAN (24x24, native bespoke slate-iron & greycrow amber-ochre)
func _draw_company_veteran(cv: PixelCanvas, row: int, col: int) -> void:
	var a := _human_anim(row, col)
	var bob: int = a["bob"]
	var atk: int = a["atk"]
	var cx := 12
	_draw_legs(cv, cx, 16, a["step"], VET0, VET1)
	# Tattered ochre greycrow cloak behind
	cv.rect(cx - 5, 11 + bob, 3, 7, OCHRE1)
	cv.px(cx - 5, 18 + bob, OCHRE0)
	cv.px(cx - 4, 17 + bob, OCHRE2)
	# Battle-worn iron brigandine + ochre surcoat
	cv.rect(cx - 3, 10 + bob, 6, 7, VET2)
	cv.vline(cx - 3, 10 + bob, 16 + bob, VET3)
	cv.rect(cx - 1, 12 + bob, 3, 5, OCHRE2)
	cv.px(cx, 12 + bob, OCHRE3)
	cv.hline(cx - 3, cx + 2, 14 + bob, LEATHER0)
	cv.px(cx, 14 + bob, GOLD2)
	# Heavy shoulder armor
	cv.rect(cx - 4, 10 + bob, 2, 3, STEEL2)
	cv.rect(cx + 2, 10 + bob, 2, 3, STEEL1)
	# Bearded scarred face + plumed open helm
	cv.rect(cx - 2, 7 + bob, 4, 4, SKIN1)
	cv.hline(cx - 2, cx + 1, 10 + bob, CLOTH0) # grey beard!
	cv.px(cx + 1, 8 + bob, Color("#1E1824"))
	cv.rect(cx - 3, 5 + bob, 6, 3, VET2)
	cv.hline(cx - 3, cx + 2, 5 + bob, VET3)
	cv.line(cx - 4, 4 + bob, cx - 1, 4 + bob, OCHRE2) # tattered amber plume
	cv.px(cx - 5, 5 + bob, OCHRE3)
	# Notched greatshield
	cv.rect(cx - 6, 11 + bob, 4, 6, VET1)
	cv.vline(cx - 6, 11 + bob, 16 + bob, VET3)
	cv.px(cx - 5, 13 + bob, OCHRE3)
	cv.px(cx - 4, 14 + bob, OCHRE2)
	cv.px(cx - 3, 12 + bob, STEEL4) # iron boss
	# Arming sword
	var tip := Vector2i(cx + 8, 6 + bob)
	var hilt := Vector2i(cx + 4, 12 + bob)
	if atk == 1:
		hilt = Vector2i(cx + 5, 11 + bob); tip = Vector2i(cx + 10, 13 + bob)
	elif atk == 0:
		hilt = Vector2i(cx + 3, 9 + bob); tip = Vector2i(cx, 3 + bob)
	cv.line(hilt.x, hilt.y, tip.x, tip.y, STEEL3)
	cv.px(tip.x, tip.y, STEEL4)
	cv.px(hilt.x, hilt.y, GOLD2)


# 8. COURT MAGE (24x24, native bespoke royal violet & crown gold)
func _draw_court_mage(cv: PixelCanvas, row: int, col: int) -> void:
	var a := _human_anim(row, col)
	var bob: int = a["bob"]
	var atk: int = a["atk"]
	var cx := 11
	# Ornate gilded royal robes
	cv.rect(cx - 3, 11 + bob, 6, 9 - bob, COURT1)
	cv.rect(cx - 4, 18, 8, 3, COURT0)
	cv.vline(cx - 3, 11 + bob, 19, COURT2)
	cv.vline(cx - 1, 12 + bob, 20, GOLD2)
	cv.px(cx, 12 + bob, GOLD3)
	cv.hline(cx - 4, cx + 3, 20, GOLD2)
	# High gilded collar
	cv.line(cx - 4, 9 + bob, cx - 2, 12 + bob, GOLD2)
	cv.line(cx + 3, 9 + bob, cx + 1, 12 + bob, GOLD1)
	# Face + tall crown diadem
	cv.rect(cx - 1, 8 + bob, 3, 3, SKIN2)
	cv.px(cx + 1, 9 + bob, Color("#1E1824"))
	cv.rect(cx - 3, 5 + bob, 6, 3, COURT2)
	cv.hline(cx - 3, cx + 2, 7 + bob, GOLD2)
	cv.px(cx - 2, 4 + bob, GOLD3)
	cv.px(cx, 3 + bob, GOLD3)
	cv.px(cx + 2, 4 + bob, GOLD3)
	# Star-crystal scepter
	var sx := cx + 5
	cv.vline(sx, 8 + bob, 20, GOLD1)
	cv.px(sx, 12 + bob, GOLD3)
	cv.disc(sx, 6 + bob, 2.0 if atk == 1 else 1.5, 2.0 if atk == 1 else 1.5, COURT3)
	cv.px(sx, 6 + bob, Color("#FFFFFF"))
	cv.px(sx, 4 + bob, GOLD3)
	if atk == 1:
		cv.px(sx + 2, 5, GOLD3)
		cv.px(sx + 3, 6, Color("#FFFFFF"))
		cv.px(sx + 2, 8, COURT3)


# 9. FREE CAPTAIN (24x24, native bespoke maritime teal-navy, crimson sash, tricorne & flintlock)
func _draw_free_captain(cv: PixelCanvas, row: int, col: int) -> void:
	var a := _human_anim(row, col)
	var bob: int = a["bob"]
	var atk: int = a["atk"]
	var cx := 11
	_draw_legs(cv, cx, 16, a["step"], SEA0, SEA1)
	# Maritime tailcoat + crimson sash + ivory waistcoat
	cv.rect(cx - 3, 11 + bob, 6, 6, SEA2)
	cv.vline(cx - 3, 11 + bob, 17 + bob, SEA3)
	cv.vline(cx, 11 + bob, 15 + bob, CLOTH2)
	cv.hline(cx - 3, cx + 2, 14 + bob, ROYAL2) # crimson sash!
	cv.px(cx - 4, 15 + bob, ROYAL3)
	cv.px(cx + 2, 11 + bob, GOLD2) # brass epaulette
	# Face & beard
	cv.rect(cx - 1, 8 + bob, 3, 3, SKIN1)
	cv.px(cx + 1, 9 + bob, Color("#1E1824"))
	# Tricorne hat with white feather plume
	cv.hline(cx - 5, cx + 4, 7 + bob, SEA0)
	cv.rect(cx - 3, 5 + bob, 6, 2, SEA1)
	cv.hline(cx - 3, cx + 2, 6 + bob, GOLD2)
	cv.line(cx - 4, 4 + bob, cx - 1, 5 + bob, CLOTH3) # white plume
	cv.px(cx - 5, 5 + bob, CLOTH2)
	# Cutlass hanging at side
	cv.line(cx - 3, 15 + bob, cx - 6, 18 + bob, STEEL2)
	# Flintlock pistol raised forward
	var px0 := cx + 3
	cv.hline(px0, px0 + 4, 11 + bob, WOOD1)
	cv.hline(px0 + 1, px0 + 5, 10 + bob, STEEL3)
	cv.px(px0 + 2, 10 + bob, GOLD2)
	if atk == 1:
		# Bright muzzle flash & smoke puff!
		cv.disc(px0 + 7, 10 + bob, 1.8, 1.4, EMBER2)
		cv.px(px0 + 7, 10 + bob, EMBER3)
		cv.px(px0 + 8, 9 + bob, SMOKE2)


# 10. DOCK BRAVO (24x24, native bespoke charcoal-ochre, striped bandana, heavy cutlass)
func _draw_dock_bravo(cv: PixelCanvas, row: int, col: int) -> void:
	var a := _human_anim(row, col)
	var bob: int = a["bob"]
	var atk: int = a["atk"]
	var cx := 12
	_draw_legs(cv, cx, 16, a["step"], BRV0, BRV1)
	# Broad brawler torso + riveted leather apron
	cv.rect(cx - 4, 10 + bob, 8, 7, BRV2)
	cv.vline(cx - 4, 10 + bob, 16 + bob, BRV3)
	cv.rect(cx - 2, 11 + bob, 4, 6, LEATHER2)
	cv.px(cx - 1, 12 + bob, STEEL3)
	cv.px(cx + 1, 12 + bob, STEEL3)
	cv.hline(cx - 4, cx + 3, 14 + bob, LEATHER0)
	# Head + striped maritime bandana
	cv.rect(cx - 2, 7 + bob, 4, 3, SKIN1)
	cv.px(cx + 1, 8 + bob, Color("#1E1824"))
	cv.rect(cx - 3, 5 + bob, 6, 2, ROYAL2)
	cv.px(cx - 2, 5 + bob, CLOTH2)
	cv.px(cx, 5 + bob, CLOTH2)
	cv.px(cx + 2, 5 + bob, CLOTH2)
	cv.px(cx - 4, 6 + bob, ROYAL1)
	cv.px(cx - 5, 7 + bob, ROYAL2)
	# Heavy curved boarding cutlass / cleaver
	var tip := Vector2i(cx + 8, 8 + bob)
	var hilt := Vector2i(cx + 4, 13 + bob)
	if atk == 0:
		hilt = Vector2i(cx + 4, 9 + bob); tip = Vector2i(cx + 1, 3 + bob)
	elif atk == 1:
		hilt = Vector2i(cx + 5, 11 + bob); tip = Vector2i(cx + 10, 14 + bob)
	elif atk == 2:
		hilt = Vector2i(cx + 5, 14 + bob); tip = Vector2i(cx + 9, 18 + bob)
	cv.line(hilt.x, hilt.y, tip.x, tip.y, STEEL2)
	cv.line(hilt.x, hilt.y - 1, tip.x, tip.y - 1, STEEL4)
	cv.px(hilt.x, hilt.y, GOLD2)


# 11 & 12. KNIGHT (faction key 4-tone) / ROYAL KNIGHT (native ivory charger + crimson/gold barding)
func _draw_knight(cv: PixelCanvas, row: int, col: int, is_royal: bool) -> void:
	var c0 := ROYAL0 if is_royal else F0
	var c1 := ROYAL1 if is_royal else F1
	var c2 := ROYAL2 if is_royal else F2
	var c3 := ROYAL3 if is_royal else F3
	var h0 := IVORY0 if is_royal else HORSE0
	var h1 := IVORY1 if is_royal else HORSE1
	var h2 := IVORY2 if is_royal else HORSE2
	var h3 := IVORY3 if is_royal else HORSE3

	var bob := 0
	var gallop := 0
	var atk := -1
	if row == 0:
		bob = 1 if (col == 1 or col == 3) else 0
	elif row == 1:
		gallop = col
		bob = -1 if (col == 0 or col == 2) else 0
	elif row == 2:
		atk = col
		bob = -1 if col == 1 else 0

	# Animated horse legs
	var lf := 0; var rf := 0; var lb := 0; var rb := 0
	if row == 1:
		match gallop:
			0: lf = 2; rf = -1; lb = -2; rb = 1
			1: lf = 1; rf = 1; lb = -1; rb = -1
			2: lf = -2; rf = 2; lb = 2; rb = -2
			3: lf = 0; rf = 0; lb = 0; rb = 0
	elif atk == 1:
		lf = 3; rf = 2

	# Back legs
	cv.line(8, 22, 7 + lb, 27 - maxi(0, lb / 2), h0)
	cv.line(10, 22, 11 + rb, 27 - maxi(0, rb / 2), h1)
	cv.px(7 + lb, 28 - maxi(0, lb / 2), BOOTS)
	cv.px(11 + rb, 28 - maxi(0, rb / 2), BOOTS)
	# Front legs
	cv.line(19, 22, 19 + lf, 27 - maxi(0, lf / 2), h1)
	cv.line(21, 22, 22 + rf, 27 - maxi(0, rf / 2), h2)
	cv.px(19 + lf, 28 - maxi(0, lf / 2), BOOTS)
	cv.px(22 + rf, 28 - maxi(0, rf / 2), BOOTS)

	# Flowing horse tail
	var tail_sway := 1 if (col % 2 == 1) else 0
	cv.line(7, 17 + bob, 4, 21 + bob + tail_sway, h1)
	cv.line(6, 18 + bob, 3, 22 + bob + tail_sway, h0)

	# Horse barrel & neck
	cv.rect(7, 16 + bob, 16, 7, h2)
	cv.hline(8, 21, 16 + bob, h3)
	cv.hline(7, 21, 22 + bob, h0)
	# Caparison cloth barding draping over horse body
	cv.rect(8, 17 + bob, 14, 5, c2)
	cv.hline(8, 21, 17 + bob, c3)
	cv.hline(8, 21, 21 + bob, GOLD2)
	cv.vline(15, 17 + bob, 21 + bob, c1)
	# Horse neck & steel chanfron head
	cv.rect(20, 12 + bob, 4, 6, h2)
	cv.vline(20, 12 + bob, 17 + bob, h3)
	cv.rect(21, 10 + bob, 6, 4, h2)
	cv.hline(22, 26, 10 + bob, STEEL3) # chanfron armor
	cv.vline(26, 11 + bob, 13 + bob, STEEL2)
	cv.px(24, 11 + bob, Color("#1E1824")) # eye
	cv.px(21, 9 + bob, h1) # ear
	cv.line(19, 13 + bob, 25, 14 + bob, GOLD2) # bridle

	# Mounted Knight torso & armor
	cv.rect(12, 9 + bob, 6, 8, STEEL2)
	cv.vline(12, 9 + bob, 16 + bob, STEEL3)
	cv.rect(13, 11 + bob, 4, 5, c2)
	cv.px(14, 12 + bob, GOLD3)
	cv.rect(11, 9 + bob, 2, 3, STEEL3) # pauldron
	# Closed great-helm + crest/wings
	cv.rect(13, 4 + bob, 5, 5, STEEL2)
	cv.hline(13, 16, 4 + bob, STEEL4)
	cv.hline(15, 17, 6 + bob, Color("#1E1824")) # visor slit
	if is_royal:
		# Golden winged crest
		cv.line(12, 3 + bob, 10, 1 + bob, GOLD3)
		cv.line(13, 4 + bob, 11, 2 + bob, GOLD2)
		cv.px(15, 3 + bob, ROYAL3)
		cv.px(14, 2 + bob, GOLD3)
	else:
		# Flowing faction plume
		cv.line(12, 4 + bob, 8, 5 + bob + tail_sway, c2)
		cv.px(9, 4 + bob, c3)
		cv.px(7, 6 + bob + tail_sway, c1)

	# Heater / tower shield on side
	var sh_x := 11
	cv.rect(sh_x, 11 + bob, 4, 6, c2)
	cv.vline(sh_x, 11 + bob, 16 + bob, c3)
	cv.hline(sh_x, sh_x + 3, 11 + bob, GOLD3)
	cv.px(sh_x + 2, 13 + bob, GOLD2)

	# Couched steel lance (or gilded lance for royal knight)
	var l0 := Vector2i(13, 13 + bob)
	var l1 := Vector2i(30, 10 + bob)
	if atk == 0:
		l0 = Vector2i(11, 13 + bob); l1 = Vector2i(26, 8 + bob)
	elif atk == 1:
		l0 = Vector2i(16, 12 + bob); l1 = Vector2i(30, 12 + bob)
	elif atk == 2:
		l0 = Vector2i(15, 13 + bob); l1 = Vector2i(29, 14 + bob)
	cv.line(l0.x, l0.y, l1.x, l1.y, GOLD2 if is_royal else STEEL3)
	cv.px(l1.x, l1.y, STEEL4)
	cv.px(l1.x - 1, l1.y, STEEL4)
	# Pennant on lance
	cv.px(l1.x - 4, l1.y + 1, c3)
	cv.px(l1.x - 5, l1.y + 2, c2)
	if is_royal:
		cv.px(l1.x - 3, l1.y + 1, GOLD3)


# 13. BALLISTA / CATAPULT (32x32, faction key 4-tone pennant & crew hood)
func _draw_ballista(cv: PixelCanvas, row: int, col: int) -> void:
	var roll := col if row == 1 else 0
	var atk := col if row == 2 else -1
	var jitter := 1 if (row == 1 and col % 2 == 1) else 0
	# Tiny crew operator hood behind ballista
	cv.rect(4, 15 + jitter, 5, 9, F1)
	cv.vline(4, 15 + jitter, 22 + jitter, F2)
	cv.rect(5, 12 + jitter, 4, 3, F2)
	cv.hline(5, 7, 12 + jitter, F3)
	cv.px(8, 13 + jitter, SKIN1)

	# Heavy timber chassis beam & rail
	cv.rect(7, 18 + jitter, 18, 4, WOOD1)
	cv.hline(7, 24, 18 + jitter, WOOD3)
	cv.rect(10, 14 + jitter, 16, 3, WOOD2)
	cv.hline(10, 25, 14 + jitter, WOOD3)
	# Iron brackets
	cv.vline(13, 14 + jitter, 21 + jitter, STEEL1)
	cv.vline(20, 14 + jitter, 21 + jitter, STEEL2)

	# Twin torsion bow arms
	var draw_back := 0
	if atk == 0: draw_back = -3
	elif atk == 1: draw_back = 2
	elif atk == 2: draw_back = 1
	cv.rect(20, 9 + jitter, 3, 11, WOOD0)
	cv.hline(20, 22, 9 + jitter, GOLD1)
	cv.hline(20, 22, 19 + jitter, GOLD1)
	# Upper & lower curved limbs
	cv.line(22, 10 + jitter, 19 + draw_back, 6 + jitter, WOOD3)
	cv.line(22, 18 + jitter, 19 + draw_back, 22 + jitter, WOOD2)
	# Bowstring
	cv.line(19 + draw_back, 6 + jitter, 12 + draw_back, 14 + jitter, CLOTH2)
	cv.line(19 + draw_back, 22 + jitter, 12 + draw_back, 14 + jitter, CLOTH1)

	# Loaded heavy steel-tipped ballista bolt
	if atk != 1 and atk != 2:
		var bx0 := 11 + draw_back
		cv.hline(bx0, 27 + draw_back, 13 + jitter, WOOD2)
		cv.px(28 + draw_back, 13 + jitter, STEEL4)
		cv.px(27 + draw_back, 12 + jitter, STEEL3)
		cv.px(27 + draw_back, 14 + jitter, STEEL3)
		cv.px(bx0, 12 + jitter, F3)
		cv.px(bx0, 14 + jitter, F2)
	elif atk == 1:
		# Snap flash!
		cv.hline(22, 29, 13 + jitter, EMBER2)
		cv.px(29, 13 + jitter, EMBER3)

	# Faction pennant on rear mast
	cv.vline(9, 7 + jitter, 18 + jitter, WOOD2)
	var psw := 1 if (col % 2 == 1) else 0
	cv.rect(5, 7 + jitter, 4, 3, F2)
	cv.hline(5, 8, 7 + jitter, F3)
	cv.px(4, 8 + jitter + psw, F2)
	cv.px(4, 9 + jitter, GOLD2)

	# Spoked iron-rimmed wheels (rotating spokes on move!)
	for wx in [11, 22]:
		var wy := 24
		cv.disc(wx, wy, 4.0, 4.0, STEEL1)
		cv.disc(wx, wy, 2.8, 2.8, WOOD0)
		cv.px(wx, wy, STEEL3)
		if roll % 2 == 0:
			cv.hline(wx - 2, wx + 2, wy, WOOD2)
			cv.vline(wx, wy - 2, wy + 2, WOOD2)
		else:
			cv.line(wx - 2, wy - 2, wx + 2, wy + 2, WOOD2)
			cv.line(wx - 2, wy + 2, wx + 2, wy - 2, WOOD2)
		cv.px(wx - 2, wy - 2, STEEL3)


# ---------------------------------------------------------------------------
# Props & Buildings Atlas (192 x 128)
#   [0,0,64,64]    Player camp healthy
#   [64,0,64,64]   Player camp damaged
#   [0,64,64,64]   Enemy camp healthy
#   [64,64,64,64]  Enemy camp damaged
#   [128,0,20,24]  Signpost / route banner
#   [148,0,16,20]  Rally flag
# ---------------------------------------------------------------------------

func _build_props_atlas() -> Image:
	var atlas := Image.create(192, 128, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))

	var p_ok := _draw_player_camp(false)
	var p_dmg := _draw_player_camp(true)
	var e_ok := _draw_enemy_camp(false)
	var e_dmg := _draw_enemy_camp(true)
	var sign_cv := _draw_signpost()
	var flag_cv := _draw_rally_flag()

	atlas.blit_rect(p_ok.img, Rect2i(0, 0, 64, 64), Vector2i(0, 0))
	atlas.blit_rect(p_dmg.img, Rect2i(0, 0, 64, 64), Vector2i(64, 0))
	atlas.blit_rect(e_ok.img, Rect2i(0, 0, 64, 64), Vector2i(0, 64))
	atlas.blit_rect(e_dmg.img, Rect2i(0, 0, 64, 64), Vector2i(64, 64))
	atlas.blit_rect(sign_cv.img, Rect2i(0, 0, 20, 24), Vector2i(128, 0))
	atlas.blit_rect(flag_cv.img, Rect2i(0, 0, 16, 20), Vector2i(148, 0))
	return atlas


func _draw_player_camp(damaged: bool) -> PixelCanvas:
	var cv := PixelCanvas.new(64, 64)
	# Ground stone courtyard base shadow
	cv.disc(32, 52, 26.0, 8.0, STONE0)
	cv.disc(32, 50, 24.0, 7.0, STONE1)

	# Back timber palisade stakes
	for i in range(11):
		var sx := 10 + i * 4
		if damaged and (i == 2 or i == 7 or i == 8):
			cv.rect(sx, 38, 3, 12, WOOD0)
		else:
			cv.rect(sx, 28 + (i % 2), 3, 21 - (i % 2), WOOD1)
			cv.vline(sx, 28 + (i % 2), 47, WOOD2)
			cv.px(sx + 1, 27 + (i % 2), WOOD3)

	# Command tent peaked canvas + royal cobalt trim
	var tent_drop := 3 if damaged else 0
	for y in range(16 + tent_drop, 46):
		var t := float(y - (16 + tent_drop)) / maxf(1.0, float(46 - (16 + tent_drop)))
		var half := int(round(lerpf(3.0, 18.0, t)))
		var col := CLOTH2 if not damaged else CLOTH0
		if y > 28 and (y % 2 == 0):
			col = F2 if not damaged else F1
		cv.hline(32 - half, 32 + half, y, col)
		cv.px(32 - half, y, CLOTH3 if not damaged else CLOTH1)
		cv.px(32 + half, y, F0)
		if y >= 22 + tent_drop and y <= 24 + tent_drop:
			cv.hline(32 - half, 32 + half, y, GOLD2 if not damaged else GOLD0)
	# Ridge pole & finial
	cv.rect(31, 12 + tent_drop, 2, 5, GOLD2)
	cv.px(32, 11 + tent_drop, GOLD3)
	# Doorway opening
	cv.rect(28, 36, 8, 10, Color("#15111C"))
	cv.hline(27, 36, 35, F2)
	if not damaged:
		cv.px(29, 39, EMBER2)
		cv.px(30, 39, EMBER3) # warm interior lantern glow!

	# Front stone masonry wall with crenellations
	for x in range(8, 56):
		if damaged and ((x >= 18 and x <= 25) or (x >= 42 and x <= 46)):
			if x % 2 == 0:
				cv.rect(x, 49, 2, 5, STONE1)
			continue
		cv.rect(x, 43, 1, 11, STONE2)
		if x % 6 == 0:
			cv.vline(x, 43, 53, STONE0)
		if x % 8 < 4:
			cv.rect(x, 40, 1, 3, STONE3)
	cv.hline(8, 55, 43, STONE4)
	cv.hline(8, 55, 53, STONE0)
	# Arch gate in front wall
	cv.rect(26, 45, 12, 9, Color("#15111C"))
	cv.hline(27, 36, 44, STONE4)
	cv.vline(25, 44, 53, STONE3)
	cv.vline(38, 44, 53, STONE3)

	# Tall banner mast on right with cobalt-gold swallowtail
	if not damaged:
		cv.vline(49, 7, 42, WOOD2)
		cv.px(49, 6, GOLD3)
		cv.rect(50, 8, 9, 7, F2)
		cv.hline(50, 58, 8, F3)
		cv.hline(50, 58, 14, GOLD2)
		cv.rect(57, 10, 2, 3, Color(0, 0, 0, 0)) # swallowtail notch
		cv.px(53, 11, GOLD3)
	else:
		# Broken tilted mast & torn banner + smoke wisps
		cv.line(49, 22, 52, 42, WOOD1)
		cv.rect(47, 23, 5, 5, F1)
		cv.disc(22, 32, 4.0, 3.0, SMOKE1)
		cv.disc(25, 26, 3.5, 2.5, SMOKE2)
		cv.disc(40, 28, 3.0, 2.5, SMOKE0)

	# Camp brazier / barrels on left
	cv.rect(13, 38, 5, 5, WOOD1)
	cv.hline(13, 17, 39, STEEL2)
	cv.hline(13, 17, 41, STEEL2)
	if not damaged:
		cv.disc(22, 41, 2.2, 2.0, EMBER1)
		cv.px(22, 39, EMBER3)
		cv.px(21, 40, EMBER2)
	else:
		cv.px(22, 42, EMBER0)
		cv.px(20, 48, STONE3) # rubble

	cv.stamp_outline(OUTLINE)
	return cv


func _draw_enemy_camp(damaged: bool) -> PixelCanvas:
	var cv := PixelCanvas.new(64, 64)
	cv.disc(32, 52, 26.0, 8.0, Color("#18131A"))
	cv.disc(32, 50, 24.0, 7.0, STONE0)

	# Jagged iron-spiked stakes
	for i in range(11):
		var sx := 10 + i * 4
		if damaged and (i == 3 or i == 6 or i == 9):
			cv.rect(sx, 39, 3, 11, STEEL0)
		else:
			var top := 26 + (i % 2) * 3
			cv.rect(sx, top, 3, 49 - top, STEEL0)
			cv.px(sx + 1, top - 1, STEEL3)
			cv.vline(sx + 2, top, 47, STONE0)

	# Imposing crimson war pavilion / dark ritual altar
	var drop := 3 if damaged else 0
	for y in range(15 + drop, 46):
		var t := float(y - (15 + drop)) / maxf(1.0, float(46 - (15 + drop)))
		var half := int(round(lerpf(2.0, 19.0, t)))
		var col := E1 if damaged else E2
		if y % 3 == 0:
			col = E0
		cv.hline(32 - half, 32 + half, y, col)
		cv.px(32 - half, y, E3 if not damaged else E1)
		cv.px(32 + half, y, E0)
	# Crowned iron horns flanking peak
	cv.line(26, 17 + drop, 23, 10 + drop, STEEL2)
	cv.line(38, 17 + drop, 41, 10 + drop, STEEL2)
	# Ritual archway & glowing ember core
	cv.rect(26, 33, 12, 13, Color("#130E16"))
	if not damaged:
		cv.disc(32, 39, 3.0, 3.5, E2)
		cv.disc(32, 39, 1.5, 2.0, EMBER2)
		cv.px(32, 38, EMBER3)
	else:
		cv.px(32, 41, EMBER0)

	# Jagged obsidian bastion wall
	for x in range(8, 56):
		if damaged and ((x >= 16 and x <= 23) or (x >= 39 and x <= 48)):
			if x % 2 == 0:
				cv.rect(x, 49, 2, 5, STONE0)
			continue
		cv.rect(x, 43, 1, 11, STONE1)
		if x % 5 == 0:
			cv.vline(x, 43, 53, Color("#1B161F"))
		if x % 7 < 3:
			cv.rect(x, 39, 2, 4, STONE2)
	cv.hline(8, 55, 43, STONE3)
	cv.rect(25, 45, 14, 9, Color("#130E16"))
	cv.hline(25, 38, 44, E2 if not damaged else E0)

	# Twin horned war braziers
	for bx in [18, 46]:
		cv.rect(bx - 2, 40, 4, 4, STEEL1)
		if not damaged:
			cv.disc(bx, 37, 2.5, 2.2, EMBER1)
			cv.px(bx, 35, EMBER3)
			cv.px(bx - 1, 36, EMBER2)
		else:
			cv.px(bx, 39, EMBER0)

	# Crimson war banner on left
	if not damaged:
		cv.vline(13, 6, 42, STEEL1)
		cv.px(13, 5, E3)
		cv.rect(5, 8, 8, 9, E2)
		cv.hline(5, 12, 8, E3)
		cv.px(8, 12, EMBER3)
		cv.px(7, 17, E1)
		cv.px(11, 17, E1)
	else:
		cv.disc(26, 28, 4.0, 3.0, SMOKE1)
		cv.disc(34, 24, 3.5, 2.5, SMOKE2)
		cv.disc(42, 32, 3.5, 2.5, SMOKE0)

	cv.stamp_outline(OUTLINE)
	return cv


func _draw_signpost() -> PixelCanvas:
	var cv := PixelCanvas.new(20, 24)
	cv.disc(10, 21, 5.0, 2.0, STONE1)
	cv.rect(9, 4, 2, 18, WOOD1)
	cv.vline(9, 4, 21, WOOD2)
	cv.px(9, 3, GOLD2)
	# Directional wooden plaque
	cv.rect(4, 7, 11, 5, WOOD2)
	cv.hline(4, 14, 7, WOOD3)
	cv.hline(4, 14, 11, WOOD0)
	cv.tri(Vector2i(15, 6), Vector2i(18, 9), Vector2i(15, 12), WOOD2)
	# Small blue-gold ribbon
	cv.vline(7, 12, 16, F2)
	cv.px(7, 16, GOLD2)
	cv.stamp_outline(OUTLINE)
	return cv


func _draw_rally_flag() -> PixelCanvas:
	var cv := PixelCanvas.new(16, 20)
	cv.disc(7, 17, 3.5, 1.5, STONE1)
	cv.vline(5, 3, 17, STEEL2)
	cv.px(5, 2, GOLD3)
	# Crisp swallowtail pennant (white/gold neutral so modulate tints nicely per route/active)
	cv.rect(6, 3, 7, 6, CLOTH2)
	cv.hline(6, 12, 3, CLOTH3)
	cv.hline(6, 12, 8, GOLD2)
	cv.rect(11, 5, 2, 2, Color(0, 0, 0, 0))
	cv.px(8, 5, GOLD3)
	cv.px(8, 6, GOLD2)
	cv.stamp_outline(OUTLINE)
	return cv


# ---------------------------------------------------------------------------
# Projectiles Atlas (64 x 16, 4 frames of 16x16, pointing RIGHT +X)
# ---------------------------------------------------------------------------

func _build_projectiles_atlas() -> Image:
	var atlas := Image.create(64, 16, false, Image.FORMAT_RGBA8)
	atlas.fill(Color(0, 0, 0, 0))

	# 0: Arrow
	var arrow := PixelCanvas.new(16, 16)
	arrow.hline(3, 11, 8, WOOD2)
	arrow.hline(4, 10, 7, WOOD3)
	arrow.tri(Vector2i(11, 6), Vector2i(14, 8), Vector2i(11, 10), STEEL3)
	arrow.px(13, 8, STEEL4)
	arrow.px(3, 6, CLOTH3); arrow.px(2, 7, F3)
	arrow.px(3, 10, CLOTH2); arrow.px(2, 9, F2)
	arrow.stamp_outline(OUTLINE)
	atlas.blit_rect(arrow.img, Rect2i(0, 0, 16, 16), Vector2i(0, 0))

	# 1: Heavy bolt (ballista)
	var bolt := PixelCanvas.new(16, 16)
	bolt.px(1, 8, EMBER2); bolt.px(2, 8, EMBER3)
	bolt.rect(3, 7, 8, 3, WOOD1)
	bolt.hline(3, 10, 7, WOOD3)
	bolt.rect(5, 7, 1, 3, STEEL2)
	bolt.tri(Vector2i(10, 5), Vector2i(14, 8), Vector2i(10, 11), STEEL3)
	bolt.px(13, 8, STEEL4)
	bolt.px(3, 6, GOLD2); bolt.px(3, 10, GOLD2)
	bolt.stamp_outline(OUTLINE)
	atlas.blit_rect(bolt.img, Rect2i(0, 0, 16, 16), Vector2i(16, 0))

	# 2: Arcane orb
	var orb := PixelCanvas.new(16, 16)
	orb.px(2, 8, ARCANE1); orb.px(4, 6, ARCANE2); orb.px(4, 10, ARCANE2)
	orb.disc(9, 8, 3.6, 3.6, ARCANE1)
	orb.disc(9, 8, 2.5, 2.5, ARCANE2)
	orb.disc(10, 7, 1.3, 1.3, ARCANE3)
	orb.px(10, 7, Color("#FFFFFF"))
	orb.stamp_outline(Color("#1E3336"))
	atlas.blit_rect(orb.img, Rect2i(0, 0, 16, 16), Vector2i(32, 0))

	# 3: Lead shot (captain flintlock tracer)
	var shot := PixelCanvas.new(16, 16)
	shot.px(2, 8, SMOKE1); shot.px(4, 7, SMOKE2); shot.px(5, 9, SMOKE2)
	shot.hline(4, 9, 8, EMBER1)
	shot.hline(6, 10, 8, EMBER2)
	shot.disc(11, 8, 2.0, 2.0, EMBER3)
	shot.px(11, 8, Color("#FFFFFF"))
	shot.px(12, 8, STEEL4)
	shot.stamp_outline(OUTLINE)
	atlas.blit_rect(shot.img, Rect2i(0, 0, 16, 16), Vector2i(48, 0))

	return atlas
