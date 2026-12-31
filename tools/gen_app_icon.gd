extends SceneTree

## Generates strictly symmetrical hand-painted Greyhaven crest launcher icons
## for PC and Android Adaptive Icon from tools/art_raw/app_icon_raw.png:
## - res://assets/art/icons/app_icon_512.png (512x512 full icon)
## - res://assets/art/icons/app_icon_fg_432.png (432x432 transparent foreground, safe zone <= 66%)
## - res://assets/art/icons/app_icon_bg_432.png (432x432 symmetric dark mist background)

const RAW_PATH := "res://tools/art_raw/app_icon_raw.png"
const OUT_DIR := "res://assets/art/icons"


func _initialize() -> void:
	var abs_out := ProjectSettings.globalize_path(OUT_DIR)
	DirAccess.make_dir_recursive_absolute(abs_out)

	var abs_raw := ProjectSettings.globalize_path(RAW_PATH)
	var raw := Image.load_from_file(abs_raw)
	if raw == null or raw.is_empty():
		printerr("MISSING RAW ICON: " + abs_raw)
		quit(1)
		return
	raw.convert(Image.FORMAT_RGBA8)
	var w := raw.get_width()
	var h := raw.get_height()

	# Sample uniform corner background color
	var bg_col := _sample_avg_corner(raw, 24)
	var bg_lum := bg_col.r * 0.299 + bg_col.g * 0.587 + bg_col.b * 0.114

	# Build foreground mask from color distance to dark slate background
	# then flood-fill from image border so interior dark raven feathers stay opaque!
	var fg := _extract_foreground_floodfill(raw, bg_col)
	var bbox := _find_bbox(fg)
	if bbox.size.x < 10 or bbox.size.y < 10:
		printerr("FAILED TO DETECT EMBLEM BBOX")
		quit(1)
		return

	# Find exact crest vertical centerline using the gold crown tip & shield bottom tip
	# (average weighted center of top 8% gold pixels and bottom 8% gold pixels)
	var center_x := _find_bilateral_axis(raw, bbox, bg_lum)
	print("RAW=%dx%d BBOX=%s CENTER_X=%.2f BG=%s" % [w, h, str(bbox), center_x, bg_col.to_html(false)])

	# Crop symmetric window centered on center_x with padding
	var half_span_x := int(ceil(maxf(center_x - float(bbox.position.x), float(bbox.end.x) - center_x))) + 18
	var span_y := bbox.size.y + 36
	var side := maxi(half_span_x * 2, span_y)
	var crop_top := int(floor(float(bbox.position.y + bbox.end.y) * 0.5 - float(side) * 0.5))
	var crop_left := int(round(center_x)) - int(side / 2)

	# Build strictly mirrored square RGBA emblem canvas (left half mirrored to right)
	var sym_fg := Image.create(side, side, false, Image.FORMAT_RGBA8)
	sym_fg.fill(Color(0, 0, 0, 0))
	var half_w := int(side / 2)
	for dy in range(side):
		var sy := crop_top + dy
		if sy < 0 or sy >= h:
			continue
		for dx in range(half_w):
			var sx := crop_left + dx
			var c := Color(0, 0, 0, 0)
			if sx >= 0 and sx < w:
				c = fg.get_pixel(sx, sy)
			sym_fg.set_pixel(dx, dy, c)
			sym_fg.set_pixel(side - 1 - dx, dy, c)
		if side % 2 == 1:
			var cx := crop_left + half_w
			var cc := fg.get_pixel(cx, sy) if (cx >= 0 and cx < w) else Color(0, 0, 0, 0)
			sym_fg.set_pixel(half_w, dy, cc)

	# Trim tightly around mirrored emblem for crisp safe-zone fitting
	var sym_bbox := _find_bbox(sym_fg)
	var tight_pad := 4
	var tight_x := maxi(0, sym_bbox.position.x - tight_pad)
	var tight_y := maxi(0, sym_bbox.position.y - tight_pad)
	var tight_w := mini(side - tight_x, sym_bbox.size.x + tight_pad * 2)
	var tight_h := mini(side - tight_y, sym_bbox.size.y + tight_pad * 2)
	var tight_side := maxi(tight_w, tight_h)
	var emblem_sq := Image.create(tight_side, tight_side, false, Image.FORMAT_RGBA8)
	emblem_sq.fill(Color(0, 0, 0, 0))
	var ox := int((tight_side - tight_w) / 2)
	var oy := int((tight_side - tight_h) / 2)
	emblem_sq.blit_rect(sym_fg, Rect2i(tight_x, tight_y, tight_w, tight_h), Vector2i(ox, oy))

	# 1. Symmetric dark-mist slate background 512x512 (and 432x432)
	var bg_512 := _make_symmetric_bg(512)
	var bg_432 := _make_symmetric_bg(432)

	# 2. Full 512x512 icon: emblem occupies ~82% of icon height, crisp antique gold border
	var full_img: Image = bg_512.duplicate() as Image
	var full_emblem: Image = emblem_sq.duplicate() as Image
	full_emblem.resize(420, 420, Image.INTERPOLATE_LANCZOS)
	full_img.blend_rect(full_emblem, Rect2i(0, 0, 420, 420), Vector2i(46, 46))
	_draw_subtle_frame(full_img)
	var err1: Error = full_img.save_png(OUT_DIR + "/app_icon_512.png")

	# 3. Android Adaptive foreground 432x432: emblem fits inside central 64% safe zone (276x276)
	var fg_emblem: Image = emblem_sq.duplicate() as Image
	fg_emblem.resize(276, 276, Image.INTERPOLATE_LANCZOS)
	var fg_432 := Image.create(432, 432, false, Image.FORMAT_RGBA8)
	fg_432.fill(Color(0, 0, 0, 0))
	fg_432.blend_rect(fg_emblem, Rect2i(0, 0, 276, 276), Vector2i(78, 78))
	var err2: Error = fg_432.save_png(OUT_DIR + "/app_icon_fg_432.png")

	# 4. Android Adaptive background 432x432
	var err3: Error = bg_432.save_png(OUT_DIR + "/app_icon_bg_432.png")

	if err1 == OK and err2 == OK and err3 == OK:
		print("SYMMETRIC HAND-PAINTED ICONS SAVED: %s" % OUT_DIR)
		quit(0)
	else:
		printerr("SAVE ERROR: full=%d fg=%d bg=%d" % [err1, err2, err3])
		quit(1)


func _sample_avg_corner(img: Image, pad: int) -> Color:
	var w := img.get_width()
	var h := img.get_height()
	var sum := Color(0, 0, 0, 0)
	var n := 0
	for corner in [Vector2i(0, 0), Vector2i(w - pad, 0), Vector2i(0, h - pad), Vector2i(w - pad, h - pad)]:
		for y in range(corner.y, corner.y + pad, 4):
			for x in range(corner.x, corner.x + pad, 4):
				var c := img.get_pixel(x, y)
				sum.r += c.r
				sum.g += c.g
				sum.b += c.b
				n += 1
	return Color(sum.r / maxf(1.0, float(n)), sum.g / maxf(1.0, float(n)), sum.b / maxf(1.0, float(n)), 1.0)


func _color_dist(a: Color, b: Color) -> float:
	var dr := a.r - b.r
	var dg := a.g - b.g
	var db := a.b - b.b
	return sqrt(dr * dr + dg * dg + db * db)


func _extract_foreground_floodfill(raw: Image, bg_col: Color) -> Image:
	var w := raw.get_width()
	var h := raw.get_height()
	var is_bg := PackedByteArray()
	is_bg.resize(w * h)
	is_bg.fill(0)

	# 1. Identify pure mist-background pixels (tight distance to corner color + low saturation)
	# so the floodfill cleanly peels off the mist halo & lower side clouds without entering
	# the dark-inked raven feathers.
	var queue := PackedInt32Array()
	for x in range(w):
		for y in [0, h - 1]:
			var i: int = int(y) * w + x
			if is_bg[i] == 0:
				is_bg[i] = 1
				queue.append(i)
	for y in range(1, h - 1):
		for x in [0, w - 1]:
			var i: int = y * w + int(x)
			if is_bg[i] == 0:
				is_bg[i] = 1
				queue.append(i)

	var head := 0
	var dirs := [1, -1, w, -w]
	while head < queue.size():
		var idx := queue[head]
		head += 1
		var cx := idx % w
		var cy := int(idx / w)
		for d in dirs:
			var nx := cx
			var ny := cy
			if d == 1:
				nx += 1
				if nx >= w: continue
			elif d == -1:
				nx -= 1
				if nx < 0: continue
			elif d == w:
				ny += 1
				if ny >= h: continue
			else:
				ny -= 1
				if ny < 0: continue
			var nidx := ny * w + nx
			if is_bg[nidx] != 0:
				continue
			var nc := raw.get_pixel(nx, ny)
			var dist := _color_dist(nc, bg_col)
			# Mist clouds are smooth, dark, low-chroma near #191723..#282834;
			# lower side clouds have higher luminance only slightly above bg and no warm gold / cool blue hue
			var lum := nc.r * 0.299 + nc.g * 0.587 + nc.b * 0.114
			var sat := maxf(nc.r, maxf(nc.g, nc.b)) - minf(nc.r, minf(nc.g, nc.b))
			var in_lower_mist := ny > int(h * 0.55) and lum < 0.27 and sat < 0.11
			if dist < 0.085 or (dist < 0.145 and sat < 0.095) or in_lower_mist:
				is_bg[nidx] = 1
				queue.append(nidx)

	# 2. Fill ANY interior holes completely (every pixel strictly inside left..right opaque span
	# on the shield body is guaranteed opaque, keeping dark raven feathers solid; narrow gaps
	# inside upper wingtips are closed while leaving open sky between wings and crown).
	for y in range(int(h * 0.30), int(h * 0.90)):
		if y >= int(h * 0.39):
			var lx := -1
			var rx := -1
			for x in range(w):
				if is_bg[y * w + x] == 0:
					if lx < 0:
						lx = x
					rx = x
			if lx >= 0 and rx > lx:
				for x in range(lx + 1, rx):
					is_bg[y * w + x] = 0
		else:
			# Close interior transparent runs up to 80px wide between opaque wing pixels
			var x := 0
			while x < w:
				if is_bg[y * w + x] == 0:
					var end_x := x + 1
					while end_x < w and is_bg[y * w + end_x] != 0:
						end_x += 1
					if end_x < w and (end_x - x - 1) > 0 and (end_x - x - 1) <= 80:
						for fx in range(x + 1, end_x):
							is_bg[y * w + fx] = 0
					x = end_x
				else:
					x += 1

	var out := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in range(h):
		for x in range(w):
			var idx := y * w + x
			var c := raw.get_pixel(x, y)
			if is_bg[idx] != 0:
				out.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				c.a = 1.0
				out.set_pixel(x, y, c)
	return out


func _find_bbox(img: Image) -> Rect2i:
	var w := img.get_width()
	var h := img.get_height()
	var min_x := w
	var min_y := h
	var max_x := -1
	var max_y := -1
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.25:
				if x < min_x: min_x = x
				if y < min_y: min_y = y
				if x > max_x: max_x = x
				if y > max_y: max_y = y
	if max_x < min_x or max_y < min_y:
		return Rect2i()
	return Rect2i(min_x, min_y, max_x - min_x + 1, max_y - min_y + 1)


func _find_bilateral_axis(raw: Image, bbox: Rect2i, _bg_lum: float) -> float:
	# Search near bbox center for the axis minimizing left-right L1 color difference
	var mid_init := float(bbox.position.x + bbox.end.x) * 0.5
	var best_cx := mid_init
	var best_err := INF
	var w := raw.get_width()
	var y_start := bbox.position.y + int(bbox.size.y * 0.05)
	var y_end := bbox.end.y - int(bbox.size.y * 0.05)
	var half_check := mini(int(bbox.size.x * 0.42), int(minf(mid_init, float(w - 1) - mid_init) - 16.0))
	for shift in range(-28, 29):
		var cx := int(round(mid_init)) + shift
		var err := 0.0
		var count := 0
		for y in range(y_start, y_end, 4):
			for dx in range(4, half_check, 4):
				var lx := cx - dx
				var rx := cx + dx
				if lx < 0 or rx >= w:
					continue
				var cl := raw.get_pixel(lx, y)
				var cr := raw.get_pixel(rx, y)
				err += absf(cl.r - cr.r) + absf(cl.g - cr.g) + absf(cl.b - cr.b)
				count += 1
		if count > 0:
			var mean_err := err / float(count)
			if mean_err < best_err:
				best_err = mean_err
				best_cx = float(cx)
	return best_cx


func _make_symmetric_bg(size: int) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c_center := Color("#231E31")
	var c_mid := Color("#161320")
	var c_edge := Color("#0B0911")
	var half := float(size - 1) * 0.5
	for y in range(size):
		var dy := (float(y) - half) / half
		for x in range(size):
			var dx := (float(x) - half) / half
			var r := sqrt(dx * dx + dy * dy)
			var col := c_center.lerp(c_mid, clampf(r / 0.72, 0.0, 1.0))
			if r > 0.72:
				col = c_mid.lerp(c_edge, clampf((r - 0.72) / 0.7, 0.0, 1.0))
			img.set_pixel(x, y, col)
	return img


func _draw_subtle_frame(img: Image) -> void:
	var s := img.get_width()
	var c_out := Color("#09070D")
	var c_gold_dk := Color("#6E4E1B")
	var c_gold := Color("#D9A441")
	for i in range(s):
		for k in range(3):
			img.set_pixel(i, k, c_out)
			img.set_pixel(i, s - 1 - k, c_out)
			img.set_pixel(k, i, c_out)
			img.set_pixel(s - 1 - k, i, c_out)
		if i >= 6 and i < s - 6:
			for k in range(6, 10):
				var col := c_gold if (k == 7 or k == 8) else c_gold_dk
				img.set_pixel(i, k, col)
				img.set_pixel(i, s - 1 - k, col)
				img.set_pixel(k, i, col)
				img.set_pixel(s - 1 - k, i, col)
