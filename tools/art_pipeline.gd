extends SceneTree

## Reusable Godot 4.7 headless pixel-art pipeline for external concept PNGs (e.g. Nano Banana).
## Supports:
##   - chroma-key flood-fill background removal (from borders inward)
##   - alpha binarization
##   - opaque bbox trim + nearest grid downsampling + foot/center anchor alignment
##   - nearest-palette quantization against assets/art/palette_master.json
##   - 4-neighbor 1px outline stamping (#14101C by default)
##
## Usage:
##   godot --headless --path . --script tools/art_pipeline.gd -- \
##     --input=res://raw/hero.png --output=res://assets/art/units/hero.png \
##     --size=24x24 --chroma=#00FF00 --chroma-tol=0.18 --anchor=foot \
##     --palette=res://assets/art/palette_master.json --outline=#14101C

const DEFAULT_PALETTE_PATH := "res://assets/art/palette_master.json"
const DEFAULT_OUTLINE_HEX := "#14101C"


func _initialize() -> void:
	var args := _parse_args(OS.get_cmdline_user_args())
	if args.has("self-test"):
		var ok := _run_self_test()
		quit(0 if ok else 1)
		return
	var input_path := String(args.get("input", ""))
	var output_path := String(args.get("output", ""))
	if input_path == "" or output_path == "":
		printerr("Usage: art_pipeline.gd -- --input=<src.png> --output=<dst.png> [--size=24x24] [--chroma=#RRGGBB] [--chroma-tol=0.15] [--anchor=foot|center] [--palette=path] [--outline=#14101C|none] [--alpha-threshold=0.5]")
		quit(1)
		return
	var img := Image.load_from_file(_to_abs(input_path))
	if img == null or img.is_empty():
		printerr("Failed to load input image: " + input_path)
		quit(1)
		return
	var target_size := _parse_size(String(args.get("size", "24x24")))
	var chroma_hex := String(args.get("chroma", "auto"))
	var chroma_tol := clampf(float(args.get("chroma-tol", "0.14")), 0.0, 1.0)
	var alpha_threshold := clampf(float(args.get("alpha-threshold", "0.5")), 0.0, 1.0)
	var anchor := String(args.get("anchor", "foot")).to_lower()
	var palette_path := String(args.get("palette", DEFAULT_PALETTE_PATH))
	var outline_hex := String(args.get("outline", DEFAULT_OUTLINE_HEX))
	var palette := load_palette(palette_path)
	var processed := process_image(img, target_size, chroma_hex, chroma_tol, alpha_threshold, anchor, palette, outline_hex)
	var abs_out := _to_abs(output_path)
	var dir_path := abs_out.get_base_dir()
	DirAccess.make_dir_recursive_absolute(dir_path)
	var err := processed.save_png(abs_out)
	if err != OK:
		printerr("Failed to save PNG (%d): %s" % [err, abs_out])
		quit(1)
		return
	print("ART PIPELINE OK -> %s (%dx%d, palette=%d)" % [abs_out, processed.get_width(), processed.get_height(), palette.size()])
	quit(0)


static func process_image(
	src: Image,
	target_size: Vector2i,
	chroma_hex: String = "auto",
	chroma_tol: float = 0.14,
	alpha_threshold: float = 0.5,
	anchor: String = "foot",
	palette: PackedColorArray = PackedColorArray(),
	outline_hex: String = DEFAULT_OUTLINE_HEX
) -> Image:
	var work := src.duplicate()
	work.convert(Image.FORMAT_RGBA8)
	if chroma_hex.to_lower() != "none":
		var key_color: Color = work.get_pixel(0, 0) if chroma_hex.to_lower() == "auto" else Color(chroma_hex)
		remove_background_flood_fill(work, key_color, chroma_tol)
	binarize_alpha(work, alpha_threshold)
	var has_outline := outline_hex.to_lower() != "none" and outline_hex != ""
	var pad := 1 if has_outline else 0
	var placed := trim_and_place(work, target_size, anchor, pad)
	if not palette.is_empty():
		quantize_to_palette(placed, palette)
	if has_outline:
		stamp_outline_4(placed, Color(outline_hex))
	return placed


static func remove_background_flood_fill(img: Image, key_color: Color, tol: float) -> void:
	var w := img.get_width()
	var h := img.get_height()
	if w <= 0 or h <= 0:
		return
	var visited := PackedByteArray()
	visited.resize(w * h)
	var queue: Array[Vector2i] = []
	for x in range(w):
		queue.append(Vector2i(x, 0))
		queue.append(Vector2i(x, h - 1))
	for y in range(1, h - 1):
		queue.append(Vector2i(0, y))
		queue.append(Vector2i(w - 1, y))
	var head := 0
	while head < queue.size():
		var p: Vector2i = queue[head]
		head += 1
		if p.x < 0 or p.y < 0 or p.x >= w or p.y >= h:
			continue
		var idx := p.y * w + p.x
		if visited[idx] != 0:
			continue
		visited[idx] = 1
		var c := img.get_pixel(p.x, p.y)
		if c.a <= 0.02 or _color_dist(c, key_color) <= tol:
			img.set_pixel(p.x, p.y, Color(0, 0, 0, 0))
			queue.append(Vector2i(p.x + 1, p.y))
			queue.append(Vector2i(p.x - 1, p.y))
			queue.append(Vector2i(p.x, p.y + 1))
			queue.append(Vector2i(p.x, p.y - 1))


static func binarize_alpha(img: Image, threshold: float = 0.5) -> void:
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			if c.a < threshold:
				img.set_pixel(x, y, Color(0, 0, 0, 0))
			else:
				img.set_pixel(x, y, Color(c.r, c.g, c.b, 1.0))


static func trim_and_place(img: Image, target_size: Vector2i, anchor: String = "foot", pad: int = 1) -> Image:
	var w := img.get_width()
	var h := img.get_height()
	var min_x := w
	var min_y := h
	var max_x := -1
	var max_y := -1
	for y in range(h):
		for x in range(w):
			if img.get_pixel(x, y).a > 0.5:
				min_x = mini(min_x, x)
				min_y = mini(min_y, y)
				max_x = maxi(max_x, x)
				max_y = maxi(max_y, y)
	var out := Image.create(maxi(1, target_size.x), maxi(1, target_size.y), false, Image.FORMAT_RGBA8)
	out.fill(Color(0, 0, 0, 0))
	if max_x < min_x or max_y < min_y:
		return out
	var crop_w := max_x - min_x + 1
	var crop_h := max_y - min_y + 1
	var cropped := img.get_region(Rect2i(min_x, min_y, crop_w, crop_h))
	var avail_w := maxi(1, out.get_width() - pad * 2)
	var avail_h := maxi(1, out.get_height() - pad * 2)
	var scale := minf(float(avail_w) / float(crop_w), float(avail_h) / float(crop_h))
	var fit_w := maxi(1, mini(avail_w, int(round(float(crop_w) * scale))))
	var fit_h := maxi(1, mini(avail_h, int(round(float(crop_h) * scale))))
	cropped.resize(fit_w, fit_h, Image.INTERPOLATE_NEAREST)
	var dst_x := (out.get_width() - fit_w) / 2
	var dst_y := out.get_height() - pad - fit_h
	if anchor == "center":
		dst_y = (out.get_height() - fit_h) / 2
	out.blit_rect(cropped, Rect2i(0, 0, fit_w, fit_h), Vector2i(dst_x, dst_y))
	return out


static func quantize_to_palette(img: Image, palette: PackedColorArray) -> void:
	if palette.is_empty():
		return
	var w := img.get_width()
	var h := img.get_height()
	for y in range(h):
		for x in range(w):
			var c := img.get_pixel(x, y)
			if c.a <= 0.5:
				continue
			var best := palette[0]
			var best_d := INF
			for p in palette:
				var d := _redmean_dist_sq(c, p)
				if d < best_d:
					best_d = d
					best = p
			img.set_pixel(x, y, Color(best.r, best.g, best.b, 1.0))


static func stamp_outline_4(img: Image, outline_color: Color) -> void:
	var w := img.get_width()
	var h := img.get_height()
	var copy := img.duplicate()
	var dirs := [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for y in range(h):
		for x in range(w):
			if copy.get_pixel(x, y).a > 0.5:
				continue
			var touches := false
			for d in dirs:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and ny >= 0 and nx < w and ny < h and copy.get_pixel(nx, ny).a > 0.5:
					touches = true
					break
			if touches:
				img.set_pixel(x, y, Color(outline_color.r, outline_color.g, outline_color.b, 1.0))


static func load_palette(path: String) -> PackedColorArray:
	var colors := PackedColorArray()
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return colors
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return colors
	for hex_val in parsed.get("colors", []):
		colors.append(Color(String(hex_val)))
	return colors


static func _color_dist(a: Color, b: Color) -> float:
	var dr := a.r - b.r
	var dg := a.g - b.g
	var db := a.b - b.b
	return sqrt(dr * dr + dg * dg + db * db)


static func _redmean_dist_sq(a: Color, b: Color) -> float:
	var rmean := (a.r + b.r) * 0.5
	var dr := a.r - b.r
	var dg := a.g - b.g
	var db := a.b - b.b
	return (2.0 + rmean) * dr * dr + 4.0 * dg * dg + (3.0 - rmean) * db * db


static func _parse_args(argv: PackedStringArray) -> Dictionary:
	var out := {}
	for raw in argv:
		if not raw.begins_with("--"):
			continue
		var body := raw.substr(2)
		var eq := body.find("=")
		if eq < 0:
			out[body] = true
		else:
			out[body.substr(0, eq)] = body.substr(eq + 1)
	return out


static func _parse_size(spec: String) -> Vector2i:
	var parts := spec.to_lower().split("x")
	if parts.size() >= 2:
		return Vector2i(maxi(4, int(parts[0])), maxi(4, int(parts[1])))
	var n := maxi(4, int(spec))
	return Vector2i(n, n)


static func _to_abs(path: String) -> String:
	if path.begins_with("res://") or path.begins_with("user://"):
		return ProjectSettings.globalize_path(path)
	return path


func _run_self_test() -> bool:
	var src := Image.create(48, 48, false, Image.FORMAT_RGBA8)
	src.fill(Color("#00FF00"))
	for y in range(12, 40):
		for x in range(16, 32):
			src.set_pixel(x, y, Color("#3B75B8"))
	var pal := load_palette(DEFAULT_PALETTE_PATH)
	var out := process_image(src, Vector2i(24, 24), "#00FF00", 0.2, 0.5, "foot", pal, DEFAULT_OUTLINE_HEX)
	var ok := out.get_width() == 24 and out.get_height() == 24 and out.get_pixel(0, 0).a < 0.1
	var found_outline := false
	for y in range(24):
		for x in range(24):
			if out.get_pixel(x, y).a > 0.5 and out.get_pixel(x, y).is_equal_approx(Color(DEFAULT_OUTLINE_HEX)):
				found_outline = true
	ok = ok and found_outline and not pal.is_empty()
	print("ART PIPELINE SELF-TEST: %s (palette=%d)" % ["PASS" if ok else "FAIL", pal.size()])
	return ok
