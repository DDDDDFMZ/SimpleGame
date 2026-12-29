class_name AppTheme
extends RefCounted

## Single source of truth for UI font, colors, and Godot Theme styling.
## Medieval dark-slate & aged-parchment beveled StyleBoxFlat theme matching
## the dark-mist pixel master palette.

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const PIXEL_FONT_PATH := "res://assets/fonts/fusion-pixel-10px-proportional-zh_hans.ttf"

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

static var _font: Font
static var _theme: Theme


static func clear_cache() -> void:
	_theme = null
	_font = null


static func get_font() -> Font:
	if _font == null:
		var sys_fallback := SystemFont.new()
		sys_fallback.font_names = PackedStringArray(["Noto Sans CJK SC", "Microsoft YaHei", "Droid Sans Fallback", "SimHei"])
		if ResourceLoader.exists(PIXEL_FONT_PATH):
			var loaded: Variant = load(PIXEL_FONT_PATH)
			if loaded is FontFile:
				var pf: FontFile = (loaded as FontFile).duplicate()
				pf.antialiasing = TextServer.FONT_ANTIALIASING_NONE
				pf.hinting = TextServer.HINTING_NONE
				pf.subpixel_positioning = TextServer.SUBPIXEL_POSITIONING_DISABLED
				pf.fallbacks = [sys_fallback]
				_font = pf
		if _font == null:
			_font = sys_fallback
	return _font


static func min_font_size(desktop_size: int) -> int:
	if PlatformUIScript.is_touch_ui():
		if desktop_size <= 7:
			return 8
		if desktop_size == 8:
			return 9
	return desktop_size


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
	theme.default_font_size = 8

	theme.set_stylebox("panel", "PanelContainer", make_panel_style(BG_DARK, BORDER_MUTED, 1, 1))
	theme.set_stylebox("panel", "TooltipPanel", make_panel_style(Color("#120F1A"), BORDER_GOLD, 1, 1))
	theme.set_color("font_color", "TooltipLabel", TEXT_GOLD)
	theme.set_font_size("font_size", "TooltipLabel", 8)

	theme.set_stylebox("normal", "Button", make_button_style(BG_BUTTON, BORDER_MUTED, 1))
	theme.set_stylebox("hover", "Button", make_button_style(BG_BUTTON_HOVER, BORDER_GOLD_HI, 1))
	theme.set_stylebox("pressed", "Button", _make_pressed_button_style(BG_BUTTON_ACTIVE, BORDER_GOLD))
	theme.set_stylebox("focus", "Button", make_button_style(BG_BUTTON_HOVER, BORDER_GOLD, 1))
	var disabled_style := make_button_style(Color("#17151E"), Color("#2E2A38"), 1)
	disabled_style.shadow_size = 0
	theme.set_stylebox("disabled", "Button", disabled_style)
	theme.set_color("font_color", "Button", TEXT_GOLD)
	theme.set_color("font_hover_color", "Button", Color("#FFF3CC"))
	theme.set_color("font_pressed_color", "Button", BORDER_GOLD_HI)
	theme.set_color("font_focus_color", "Button", Color("#FFF3CC"))
	theme.set_color("font_disabled_color", "Button", Color("#5C5868"))
	theme.set_font_size("font_size", "Button", 8)

	theme.set_color("font_color", "Label", TEXT_BODY)
	theme.set_font_size("font_size", "Label", 8)

	theme.set_stylebox("panel", "TabContainer", make_panel_style(BG_PANEL, BORDER_MUTED, 1, 1))
	theme.set_stylebox("tab_selected", "TabContainer", make_button_style(BG_BUTTON_HOVER, BORDER_GOLD_HI, 1))
	theme.set_stylebox("tab_hovered", "TabContainer", make_button_style(BG_BUTTON_HOVER, BORDER_GOLD, 1))
	theme.set_stylebox("tab_unselected", "TabContainer", make_button_style(BG_BUTTON, BORDER_MUTED, 1))
	theme.set_color("font_selected_color", "TabContainer", Color("#FFF3CC"))
	theme.set_color("font_unselected_color", "TabContainer", TEXT_MUTED)
	theme.set_font_size("font_size", "TabContainer", 8)

	theme.set_color("font_color", "CheckButton", TEXT_GOLD)
	theme.set_font_size("font_size", "CheckButton", 8)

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
