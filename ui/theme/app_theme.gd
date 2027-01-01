class_name AppTheme
extends RefCounted

## Single source of truth for UI font, colors, and Godot Theme styling.
## Medieval dark-slate & aged-parchment beveled StyleBoxFlat theme matching
## the dark-mist master palette. Uses crisp cross-platform SystemFont.

const PlatformUIScript := preload("res://ui/platform_ui.gd")

const BG_DARK := Color("#15121E")
const BG_HEADER := Color("#0C0A12")
const BG_PANEL := Color("#1B1826")
const BG_BUTTON := Color("#262234")
const BG_BUTTON_HOVER := Color("#39324A")
const BG_BUTTON_ACTIVE := Color("#1D1827")
const BORDER_MUTED := Color("#544E63")
const BORDER_GOLD := Color("#D9A441")
const BORDER_GOLD_HI := Color("#F5D46B")
const TEXT_GOLD := Color("#E8D5A9")
const TEXT_BODY := Color("#C2BACF")
const TEXT_MUTED := Color("#8A8498")
const TEXT_ACCENT := Color("#9CE3D4")
const TEXT_BLUE := Color("#7AB6EB")
const TEXT_RED := Color("#E86F64")
const TEXT_ORANGE := Color("#E08A3C")

const HUD_PANEL_TEX := "res://assets/art/ui/hud_panel_9slice.png"
const HUD_CAPSULE_TEX := "res://assets/art/ui/hud_capsule_9slice.png"
const HUD_BTN_NORMAL_TEX := "res://assets/art/ui/hud_btn_normal.png"
const HUD_BTN_HOVER_TEX := "res://assets/art/ui/hud_btn_hover.png"
const HUD_BTN_PRESSED_TEX := "res://assets/art/ui/hud_btn_pressed.png"
const HUD_BTN_DISABLED_TEX := "res://assets/art/ui/hud_btn_disabled.png"
const HUD_CARD_NORMAL_TEX := "res://assets/art/ui/hud_card_normal.png"
const HUD_CARD_LOCKED_TEX := "res://assets/art/ui/hud_card_locked.png"
const HUD_ICONS_TEX := "res://assets/art/ui/hud_icons.png"
const CAMPAIGN_MARKERS_TEX := "res://assets/art/ui/campaign_markers.png"
const PORTRAIT_DIR := "res://assets/art/portraits/"

const ICON_GOLD := 0
const ICON_POP := 1
const ICON_BASE_HP := 2
const ICON_RANK_STAR := 3
const ICON_WAVE_HORN := 4
const ICON_PAUSE := 5
const ICON_GUILD := 6
const ICON_SUPPORT := 7
const ICON_ROUTE := 8
const ICON_DOCK_PIN := 9
const ICON_COLLAPSE := 10
const ICON_SETTINGS := 11
const ICON_WORLD_MAP := 12
const ICON_SAVE := 13
const ICON_ENDLESS := 14
const ICON_BATTLE := 15
const ICON_SCROLL := 16
const ICON_FORGE := 17
const ICON_EDITOR_BRUSH := 18
const ICON_EDITOR_ROUTE := 19

const MARKER_SCROLL_OPEN := 0
const MARKER_SCROLL_DONE := 1
const MARKER_SCROLL_LOCKED := 2
const MARKER_BANNER_OPT_OPEN := 3
const MARKER_BANNER_OPT_DONE := 4
const MARKER_BANNER_BOSS := 5

static var _font: Font
static var _theme: Theme
static var _ui_textures: Dictionary = {}
static var _icon_cache: Dictionary = {}
static var _marker_cache: Dictionary = {}
static var _portrait_cache: Dictionary = {}


static func clear_cache() -> void:
	_theme = null
	_font = null
	_ui_textures.clear()
	_icon_cache.clear()
	_marker_cache.clear()
	_portrait_cache.clear()


static func load_ui_texture(path: String) -> Texture2D:
	if path == "":
		return null
	if _ui_textures.has(path):
		return _ui_textures[path]
	var tex: Texture2D = null
	if ResourceLoader.exists(path):
		tex = load(path) as Texture2D
	var abs_path := ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path) and (tex == null or OS.is_debug_build() or path.ends_with(".png")):
		var img := Image.load_from_file(abs_path)
		if img != null and not img.is_empty():
			if tex == null or int(round(tex.get_width())) != img.get_width() or int(round(tex.get_height())) != img.get_height():
				tex = ImageTexture.create_from_image(img)
	_ui_textures[path] = tex
	return tex


static func make_tex_style(path: String, margin: int, cl: float, ct: float, cr: float, cb: float, draw_center: bool = true) -> StyleBoxTexture:
	var tex := load_ui_texture(path)
	if tex == null:
		return null
	var sb := StyleBoxTexture.new()
	sb.texture = tex
	sb.texture_margin_left = margin
	sb.texture_margin_top = margin
	sb.texture_margin_right = margin
	sb.texture_margin_bottom = margin
	sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	sb.content_margin_left = cl
	sb.content_margin_top = ct
	sb.content_margin_right = cr
	sb.content_margin_bottom = cb
	sb.draw_center = draw_center
	return sb


static func make_hud_icon(index: int) -> AtlasTexture:
	if _icon_cache.has(index):
		return _icon_cache[index]
	var sheet := load_ui_texture(HUD_ICONS_TEX)
	if sheet == null:
		return null
	var at := AtlasTexture.new()
	at.atlas = sheet
	at.region = Rect2(float(index) * 16.0, 0.0, 16.0, 16.0)
	_icon_cache[index] = at
	return at


static func make_campaign_marker(index: int) -> AtlasTexture:
	if _marker_cache.has(index):
		return _marker_cache[index]
	var sheet := load_ui_texture(CAMPAIGN_MARKERS_TEX)
	if sheet == null:
		return null
	var at := AtlasTexture.new()
	at.atlas = sheet
	at.region = Rect2(float(index) * 32.0, 0.0, 32.0, 32.0)
	_marker_cache[index] = at
	return at


static func load_portrait(portrait_id: String) -> Texture2D:
	if portrait_id == "":
		return null
	if _portrait_cache.has(portrait_id):
		return _portrait_cache[portrait_id]
	var path := PORTRAIT_DIR + portrait_id + ".png"
	var tex := load_ui_texture(path)
	if tex != null:
		_portrait_cache[portrait_id] = tex
	return tex


static func apply_panel_frame(panel: PanelContainer, fallback_border: Color = BORDER_GOLD) -> void:
	if panel == null:
		return
	var sb := make_tex_style(HUD_PANEL_TEX, 6, 8.0, 6.0, 8.0, 7.0)
	if sb != null:
		panel.add_theme_stylebox_override("panel", sb)
	else:
		panel.add_theme_stylebox_override("panel", make_panel_style(Color(0.06, 0.05, 0.09, 0.96), fallback_border, 2))


static func apply_btn_icon(btn: Button, icon_index: int, max_w: int = 13) -> void:
	if btn == null:
		return
	var tex := make_hud_icon(icon_index)
	if tex != null:
		btn.icon = tex
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", max_w)


static func get_font() -> Font:
	if _font == null:
		var sys_font := SystemFont.new()
		sys_font.font_names = PackedStringArray([
			"Microsoft YaHei UI",
			"Microsoft YaHei",
			"MiSans",
			"HarmonyOS Sans SC",
			"OPPOSans",
			"Noto Sans CJK SC",
			"Noto Sans SC",
			"PingFang SC",
			"Droid Sans Fallback",
			"SimHei",
			"sans-serif",
		])
		sys_font.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		sys_font.hinting = TextServer.HINTING_LIGHT
		sys_font.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_AUTO
		_font = sys_font
	return _font


static func min_font_size(desktop_size: int) -> int:
	if PlatformUIScript.is_touch_ui():
		return maxi(9, desktop_size)
	return maxi(8, desktop_size)


static func make_panel_style(bg: Color = BG_DARK, border: Color = BORDER_MUTED, border_width: int = 1, radius: int = 2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width + (1 if border_width > 0 else 0)
	style.border_width_bottom = border_width + (1 if border_width > 0 else 0)
	style.border_blend = false
	style.set_corner_radius_all(radius)
	style.shadow_color = Color(0.03, 0.02, 0.05, 0.48)
	style.shadow_size = 1
	style.shadow_offset = Vector2(0.0, 1.0)
	style.anti_aliasing = false
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 4.0
	return style


static func make_button_style(bg: Color, border: Color, border_width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width + (1 if border_width > 0 else 0)
	style.border_blend = false
	style.set_corner_radius_all(1)
	style.shadow_color = Color(0.04, 0.03, 0.06, 0.45)
	style.shadow_size = 1
	style.shadow_offset = Vector2(0.0, 1.0)
	style.anti_aliasing = false
	style.content_margin_left = 5.0
	style.content_margin_right = 5.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 3.0
	return style


static func _make_pressed_button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var style := make_button_style(bg, border, 1)
	style.border_width_top = 2
	style.border_width_bottom = 1
	style.shadow_size = 0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 2.0
	return style


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var theme := Theme.new()
	var font := get_font()
	theme.default_font = font
	theme.default_font_size = 9

	var panel_sb := make_tex_style(HUD_PANEL_TEX, 6, 6.0, 5.0, 6.0, 6.0)
	theme.set_stylebox("panel", "PanelContainer", panel_sb if panel_sb != null else make_panel_style(BG_DARK, BORDER_MUTED, 1, 1))
	theme.set_stylebox("panel", "TooltipPanel", make_panel_style(Color("#120F1A"), BORDER_GOLD, 1, 1))
	theme.set_color("font_color", "TooltipLabel", TEXT_GOLD)
	theme.set_font_size("font_size", "TooltipLabel", 9)

	var btn_n := make_tex_style(HUD_BTN_NORMAL_TEX, 5, 6.0, 3.0, 6.0, 4.0)
	var btn_h := make_tex_style(HUD_BTN_HOVER_TEX, 5, 6.0, 3.0, 6.0, 4.0)
	var btn_p := make_tex_style(HUD_BTN_PRESSED_TEX, 5, 6.0, 4.0, 6.0, 3.0)
	var btn_d := make_tex_style(HUD_BTN_DISABLED_TEX, 5, 6.0, 3.0, 6.0, 4.0)
	theme.set_stylebox("normal", "Button", btn_n if btn_n != null else make_button_style(BG_BUTTON, BORDER_MUTED, 1))
	theme.set_stylebox("hover", "Button", btn_h if btn_h != null else make_button_style(BG_BUTTON_HOVER, BORDER_GOLD_HI, 1))
	theme.set_stylebox("pressed", "Button", btn_p if btn_p != null else _make_pressed_button_style(BG_BUTTON_ACTIVE, BORDER_GOLD))
	theme.set_stylebox("focus", "Button", btn_h if btn_h != null else make_button_style(BG_BUTTON_HOVER, BORDER_GOLD, 1))
	if btn_d != null:
		theme.set_stylebox("disabled", "Button", btn_d)
	else:
		var disabled_style := make_button_style(Color("#17151E"), Color("#2E2A38"), 1)
		disabled_style.shadow_size = 0
		theme.set_stylebox("disabled", "Button", disabled_style)
	theme.set_color("font_color", "Button", TEXT_GOLD)
	theme.set_color("font_hover_color", "Button", Color("#FFF3CC"))
	theme.set_color("font_pressed_color", "Button", BORDER_GOLD_HI)
	theme.set_color("font_focus_color", "Button", Color("#FFF3CC"))
	theme.set_color("font_disabled_color", "Button", Color("#5C5868"))
	theme.set_font_size("font_size", "Button", 9)

	theme.set_color("font_color", "Label", TEXT_BODY)
	theme.set_font_size("font_size", "Label", 9)

	theme.set_stylebox("panel", "TabContainer", make_panel_style(BG_PANEL, BORDER_MUTED, 1, 1))
	theme.set_stylebox("tab_selected", "TabContainer", make_button_style(BG_BUTTON_HOVER, BORDER_GOLD_HI, 1))
	theme.set_stylebox("tab_hovered", "TabContainer", make_button_style(BG_BUTTON_HOVER, BORDER_GOLD, 1))
	theme.set_stylebox("tab_unselected", "TabContainer", make_button_style(BG_BUTTON, BORDER_MUTED, 1))
	theme.set_color("font_selected_color", "TabContainer", Color("#FFF3CC"))
	theme.set_color("font_unselected_color", "TabContainer", TEXT_MUTED)
	theme.set_font_size("font_size", "TabContainer", 9)

	theme.set_color("font_color", "CheckButton", TEXT_GOLD)
	theme.set_font_size("font_size", "CheckButton", 9)

	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color("#0E0C14")
	bar_bg.border_color = BORDER_MUTED
	bar_bg.set_border_width_all(1)
	bar_bg.anti_aliasing = false
	var bar_fg := StyleBoxFlat.new()
	bar_fg.bg_color = BORDER_GOLD
	bar_fg.anti_aliasing = false
	theme.set_stylebox("background", "ProgressBar", bar_bg)
	theme.set_stylebox("fill", "ProgressBar", bar_fg)

	_theme = theme
	return _theme
