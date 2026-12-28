class_name AppTheme
extends RefCounted

## Single source of truth for UI font, colors, and Godot Theme styling.
## Eliminates repeated SystemFont.new() allocations across views and panels.

const BG_DARK := Color("#15121E")
const BG_HEADER := Color("#0C0A12")
const BG_PANEL := Color("#1A1724")
const BG_BUTTON := Color("#252232")
const BG_BUTTON_HOVER := Color("#332E44")
const BG_BUTTON_ACTIVE := Color("#3B3348")
const BORDER_MUTED := Color("#4A4658")
const BORDER_GOLD := Color("#D9A441")
const TEXT_GOLD := Color("#E8D5A9")
const TEXT_BODY := Color("#B8B0C8")
const TEXT_MUTED := Color("#8A8498")
const TEXT_ACCENT := Color("#8FD3C7")
const TEXT_BLUE := Color("#6FA8DC")
const TEXT_RED := Color("#E06666")
const TEXT_ORANGE := Color("#E08A3C")

static var _font: Font
static var _theme: Theme


static func get_font() -> Font:
	if _font == null:
		var system_font := SystemFont.new()
		system_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
		_font = system_font
	return _font


static func make_panel_style(bg: Color = BG_DARK, border: Color = BORDER_MUTED, border_width: int = 1, radius: int = 2) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 3.0
	style.content_margin_bottom = 3.0
	return style


static func make_button_style(bg: Color, border: Color, border_width: int = 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(border_width)
	style.set_corner_radius_all(2)
	style.content_margin_left = 4.0
	style.content_margin_right = 4.0
	style.content_margin_top = 2.0
	style.content_margin_bottom = 2.0
	return style


static func get_theme() -> Theme:
	if _theme != null:
		return _theme
	var theme := Theme.new()
	var font := get_font()
	theme.default_font = font
	theme.default_font_size = 8

	theme.set_stylebox("panel", "PanelContainer", make_panel_style(BG_DARK, BORDER_MUTED, 1))
	theme.set_stylebox("normal", "Button", make_button_style(BG_BUTTON, BORDER_MUTED, 1))
	theme.set_stylebox("hover", "Button", make_button_style(BG_BUTTON_HOVER, BORDER_GOLD, 1))
	theme.set_stylebox("pressed", "Button", make_button_style(BG_BUTTON_ACTIVE, BORDER_GOLD, 1))
	theme.set_stylebox("focus", "Button", make_button_style(BG_BUTTON_ACTIVE, BORDER_GOLD, 1))
	theme.set_stylebox("disabled", "Button", make_button_style(Color("#1A1822"), Color("#33303D"), 1))
	theme.set_color("font_color", "Button", TEXT_GOLD)
	theme.set_color("font_hover_color", "Button", TEXT_GOLD)
	theme.set_color("font_pressed_color", "Button", TEXT_GOLD)
	theme.set_color("font_disabled_color", "Button", Color("#6B6B6B"))
	theme.set_font_size("font_size", "Button", 8)

	theme.set_color("font_color", "Label", TEXT_BODY)
	theme.set_font_size("font_size", "Label", 8)

	theme.set_stylebox("panel", "TabContainer", make_panel_style(BG_PANEL, BORDER_MUTED, 1))
	theme.set_stylebox("tab_selected", "TabContainer", make_button_style(BG_BUTTON_ACTIVE, BORDER_GOLD, 1))
	theme.set_stylebox("tab_unselected", "TabContainer", make_button_style(BG_BUTTON, BORDER_MUTED, 1))
	theme.set_color("font_selected_color", "TabContainer", TEXT_GOLD)
	theme.set_color("font_unselected_color", "TabContainer", TEXT_MUTED)
	theme.set_font_size("font_size", "TabContainer", 8)

	theme.set_color("font_color", "CheckButton", TEXT_GOLD)
	theme.set_font_size("font_size", "CheckButton", 8)

	_theme = theme
	return _theme
