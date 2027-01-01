class_name BattleHUD
extends Control

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const AppThemeScript := preload("res://ui/theme/app_theme.gd")
const MinimapWidgetScript := preload("res://view/minimap_widget.gd")
const DockablePanelScript := preload("res://ui/dockable_panel.gd")
const TutorialOverlayScript := preload("res://ui/tutorial_overlay.gd")
const UnitViewScript := preload("res://view/unit_view.gd")

signal spawn_requested(def_id: String)
signal spawn_batch_requested(def_id: String, count: int)
signal recruit_queue_cancel_requested(index: int)
signal recruit_queue_clear_requested
signal charter_requested(def_id: String)
signal guild_action_requested(guild_id: String)
signal guild_panel_opened
signal forge_requested(guild_id: String)
signal order_requested(order_id: String, world_pos: Vector2)
signal order_mode_changed(order_id: String, radius: float)
signal dismiss_requested(unit_ids: Array)
signal promote_requested
signal minimap_clicked(world_pos: Vector2)
signal minimap_select(world_rect: Rect2, additive: bool)
signal minimap_order(world_pos: Vector2, shift: bool)
signal drag_started(screen_pos: Vector2)
signal drag_updated(screen_pos: Vector2)
signal drag_finished(screen_pos: Vector2, additive: bool)
signal world_right_click(screen_pos: Vector2, shift: bool)
signal world_pan_dragged(screen_delta: Vector2)
signal result_action(action: String)
signal selection_changed(ids: Array)
signal zoom_requested(delta: float)
signal pinch_zoom_requested(new_zoom: float)
signal pause_action(action: String)
signal pause_requested
signal route_cycle_requested(delta: int)
signal order_hold_requested
signal order_return_requested
signal follow_toggle_requested
signal home_requested
signal world_touch_tap(screen_pos: Vector2)
signal guide_close_requested
signal station_order_changed(order: Array)

const VIEW_W := 640.0
const VIEW_H := 360.0
const TOP_H := 36.0
const BOTTOM_H := 48.0
const BOTTOM_Y := 312.0
const MINIMAP_RECT := Rect2(462.0, 6.0, 170.0, 96.0)
const MINIMAP_INNER := Rect2(467.0, 11.0, 160.0, 82.0)
const SELECTION_TABS := ["协会", "攻型", "甲型", "职业"]
const GUIDE_PAGE_COUNT := 2
const RMB_DRAG_THRESHOLD := 5.0
const TOUCH_DRAG_THRESHOLD := 10.0
const TOUCH_LONG_PRESS_S := 0.45
const CARD_LONG_PRESS_S := 0.35
const CARD_PULL_DEADZONE := 10.0
const RECRUIT_PANEL_W := 164.0
const RECRUIT_PANEL_H := 90.0
const QUEUE_BAR_W := 146.0
const QUEUE_BAR_H := 38.0
const RECRUIT_SORT_MODES := ["guild", "armor", "attack", "cost"]
const RECRUIT_SORT_LABELS := {
	"guild": "协会",
	"armor": "甲型",
	"attack": "攻型",
	"cost": "费用",
}
const GUILD_SORT_ORDER := {"iron": 0, "verdant": 1, "arcane": 2}
const ARMOR_SORT_ORDER := {"light": 0, "heavy": 1}
const ATTACK_SORT_ORDER := {"melee": 0, "ranged": 1, "siege": 2}
const ORDER_HOTKEYS := ["Z", "X", "C", "V"]
const ORDER_SHORT_NAMES := {
	"field_heal": "包扎",
	"march_drum": "战鼓",
	"signal_flare": "照明",
	"emergency_veteran": "老兵",
}

var snapshot: Dictionary = {}
var faction_text: String = ""
var active_route: int = 0
var panel_open: bool = false
var charter_open: bool = false
var paused: bool = false
var pause_menu: bool = false
var pause_confirm: String = ""
var pause_status: String = ""
var station_order_open: bool = false
var station_order: Array = []
var camera_pos: Vector2 = Vector2(800.0, 450.0)
var zoom_level: float = 0.75
var follow_mode: bool = true
var hover_card: int = -1
var company_seen: bool = false
var checklist_open: bool = false
var checklist_initialized: bool = false
var guide_open: bool = false
var guide_page: int = 0
var selected_ids: Array = []
var selection_tab: int = 0
var active_order_id: String = ""

var world_input_layer: Control
var minimap_widget: Control
var tutorial_overlay: TutorialOverlayScript
var card_buttons: Array = []
var _card_overlays: Array = []
var _btn_recruit_sort: Button
var _recruit_sort_mode: String = "guild"
var _queue_bar: Control
var _queue_bg: ColorRect
var _queue_status_lbl: Label
var _queue_clear_btn: Button
var _queue_icons_row: HBoxContainer
var _queue_icon_buttons: Array = []
var _queue_more_lbl: Label
var _pull_preview_panel: PanelContainer
var _pull_preview_lbl: Label
var guild_buttons: Array = []
var forge_buttons: Array = []
var order_buttons: Array = []
var promote_btn: Button
var selection_tab_buttons: Array = []
var selection_row_buttons: Array = []
var station_up_buttons: Array = []
var station_down_buttons: Array = []

var _top_bar: Control
var _top_bg: ColorRect
var _btn_promote_top: Button
var _promo_pulse_time: float = 0.0
var _wave_panel: DockablePanelScript
var _bottom_bar: Control
var _bottom_bg: ColorRect
var _order_bar: HBoxContainer
var _core_action_bar: HBoxContainer
var _touch_tool_bar: VBoxContainer
var _btn_pause: Button
var _btn_guild: Button
var _btn_support: Button
var _btn_route: Button
var _btn_box_mode: Button
var _btn_rally_mode: Button
var _btn_follow: Button
var _btn_home: Button
var _btn_hold: Button
var _btn_return: Button
var _btn_dismiss: Button
var _btn_deselect: Button
var _btn_minimap_toggle: Button
var _minimap_collapsed: bool = false
var _dismiss_confirm_until: float = 0.0
var _hud_clock: float = 0.0
var _hud_opacity: float = 0.82
var _hud_bg_rects: Array = []
var _dockables: Array = []
var _modal_panels: Array = []

var _gold_lbl: Label
var _pop_lbl: Label
var _hp_lbl: Label
var _wave_stat_lbl: Label
var _route_stat_lbl: Label
var _msg_panel: Control
var _msg_bg: ColorRect
var _msg_lbl: Label
var _story_cue_panel: PanelContainer
var _story_cue_portrait: TextureRect
var _story_cue_lbl: Label
var _story_cue_timer: float = 0.0
var _result_story_full: String = ""
var _result_story_expanded: bool = false
var _result_story_box: PanelContainer
var _result_story_lbl: Label
var _result_story_toggle_btn: Button
var _err_lbl: Label
var _wave_lbl: Label
var _tooltip_panel: PanelContainer
var _tooltip_lbl: Label
var _selection_panel: DockablePanelScript
var _selection_title: Label
var _selection_groups_box: VBoxContainer
var _checklist_panel: DockablePanelScript
var _checklist_lbl: Label
var _company_modal: Control
var _company_guilds_box: VBoxContainer
var _guild_row_containers: Array = []
var _charter_modal: Control
var _charter_hdr_lbl: Label
var _charter_box: VBoxContainer
var _charter_buttons: Array = []
var _selection_row_pool: Array = []
var _station_rows: Array = []
var _tab_style_active: StyleBoxFlat
var _tab_style_normal: StyleBoxFlat
var _promo_ready_style: StyleBoxFlat
var _promo_warn_style: StyleBoxFlat
var _promo_idle_style: StyleBoxFlat
var _card_style_normal: StyleBox
var _card_style_locked: StyleBox
var _last_selection_tab: int = -1
var _pause_modal: Control
var _pause_status_lbl: Label
var _pause_confirm_box: PanelContainer
var _pause_confirm_lbl: Label
var _station_modal: Control
var _station_box: VBoxContainer
var _guide_modal: Control
var _guide_lbl: Label
var _guide_close_btn: Button
var _result_modal: Control
var _result_title_lbl: Label
var _result_body_lbl: Label
var _drag_active: bool = false
var _rmb_pressed: bool = false
var _rmb_dragging: bool = false
var _rmb_press_pos: Vector2 = Vector2.ZERO
var _rmb_last_pos: Vector2 = Vector2.ZERO
var _rmb_shift: bool = false
var _touches: Dictionary = {}
var _touch_primary_id: int = -1
var _touch_press_pos: Vector2 = Vector2.ZERO
var _touch_last_pos: Vector2 = Vector2.ZERO
var _touch_press_elapsed: float = 0.0
var _touch_dragging: bool = false
var _touch_box_dragging: bool = false
var _touch_long_fired: bool = false
var _pinch_active: bool = false
var _pinch_start_dist: float = 0.0
var _pinch_start_zoom: float = 0.75
var _pinch_last_mid: Vector2 = Vector2.ZERO
var box_select_mode: bool = false
var rally_place_mode: bool = false
var _card_down_idx: int = -1
var _card_down_elapsed: float = 0.0
var _card_long_shown: bool = false
var _card_down_pos: Vector2 = Vector2.ZERO
var _card_down_def_id: String = ""
var _card_down_shift: bool = false
var _card_pull_active: bool = false
var _card_pull_count: int = 0
var _card_suppress_pressed: bool = false
var _card_active_touch_id: int = -1
var _ui_built: bool = false


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = AppThemeScript.get_theme()
	var svc := _settings_svc()
	if svc != null:
		_hud_opacity = float(svc.get_hud_opacity())
		_recruit_sort_mode = String(svc.get_recruit_sort_mode())
		if not svc.display_settings_changed.is_connected(_on_display_settings_changed):
			svc.display_settings_changed.connect(_on_display_settings_changed)
	_ensure_ui()
	_apply_hud_opacity(_hud_opacity)
	_relayout()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_relayout):
		get_viewport().size_changed.connect(_relayout)
	_refresh_all()


func _exit_tree() -> void:
	var svc := _settings_svc()
	if svc != null and svc.display_settings_changed.is_connected(_on_display_settings_changed):
		svc.display_settings_changed.disconnect(_on_display_settings_changed)


func _settings_svc() -> Node:
	return get_node_or_null("/root/SettingsService")


func _on_display_settings_changed() -> void:
	var svc := _settings_svc()
	if svc == null:
		return
	var next_sort := String(svc.get_recruit_sort_mode())
	if next_sort != _recruit_sort_mode:
		_recruit_sort_mode = next_sort
		_refresh_cards(int(snapshot.get("gold", 0)), int(snapshot.get("pop_used", 0)), int(snapshot.get("pop_max", 8)))
	_apply_hud_opacity(float(svc.get_hud_opacity()))
	_apply_saved_panel_layouts()
	if tutorial_overlay != null:
		tutorial_overlay.refresh_copy()


func _apply_hud_opacity(alpha: float) -> void:
	_hud_opacity = clampf(alpha, 0.45, 1.0)
	for rect_item in _hud_bg_rects:
		var r: ColorRect = rect_item
		if r != null and is_instance_valid(r):
			r.color = Color(0.082, 0.071, 0.118, _hud_opacity)
	for dock_item in _dockables:
		var d: DockablePanelScript = dock_item
		if d != null and is_instance_valid(d):
			d.set_bg_opacity(_hud_opacity)
	if minimap_widget != null and minimap_widget.has_method("set_bg_opacity"):
		minimap_widget.set_bg_opacity(_hud_opacity)
	if tutorial_overlay != null:
		tutorial_overlay.set_bg_opacity(_hud_opacity)


func _process(delta: float) -> void:
	_hud_clock += delta
	if _dismiss_confirm_until > 0.0 and _hud_clock >= _dismiss_confirm_until:
		_dismiss_confirm_until = 0.0
		_refresh_dismiss_button()
	if not paused and bool(snapshot.get("promo_ready", false)) and _btn_promote_top != null:
		_promo_pulse_time += delta
		var pulse := 0.5 + 0.5 * sin(_promo_pulse_time * 6.0)
		_promo_ready_style.border_color = AppThemeScript.BORDER_GOLD.lerp(Color("#FFF3CC"), pulse)
		_btn_promote_top.add_theme_stylebox_override("normal", _promo_ready_style)
	if paused or panel_open or charter_open or guide_open or station_order_open or bool(snapshot.get("finished", false)):
		return
	if _story_cue_timer > 0.0:
		_story_cue_timer = maxf(0.0, _story_cue_timer - delta)
		if _story_cue_timer <= 0.0 and _story_cue_panel != null:
			_story_cue_panel.visible = false
	if _touches.size() == 1 and _touch_primary_id >= 0 and not _pinch_active and not _touch_dragging and not _touch_box_dragging and not _touch_long_fired and not box_select_mode and not rally_place_mode:
		_touch_press_elapsed += delta
		if _touch_press_elapsed >= TOUCH_LONG_PRESS_S:
			_touch_long_fired = true
			world_right_click.emit(_touch_press_pos, true)
			PlatformUIScript.haptic(30)
	if _card_down_idx >= 0 and not _card_long_shown and not _card_pull_active:
		_card_down_elapsed += delta
		if _card_down_elapsed >= CARD_LONG_PRESS_S:
			_card_long_shown = true
			hover_card = _card_down_idx
			_refresh_tooltip()
			PlatformUIScript.haptic(15)


func _make_layered_surface(tex_path: String, margin: int, p_pos: Vector2, p_size: Vector2) -> Dictionary:
	var root_ctrl := Control.new()
	root_ctrl.position = p_pos
	root_ctrl.size = p_size
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root_ctrl)

	var bg := ColorRect.new()
	bg.color = Color(0.082, 0.071, 0.118, _hud_opacity)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ctrl.add_child(bg)
	_hud_bg_rects.append(bg)

	var frame := Panel.new()
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.modulate = Color.WHITE
	var sb := AppThemeScript.make_tex_style(tex_path, margin, 0.0, 0.0, 0.0, 0.0, false)
	if sb != null:
		frame.add_theme_stylebox_override("panel", sb)
	else:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color(0, 0, 0, 0)
		flat.border_color = AppThemeScript.BORDER_MUTED
		flat.set_border_width_all(1)
		frame.add_theme_stylebox_override("panel", flat)
	root_ctrl.add_child(frame)

	return {"root": root_ctrl, "bg": bg, "frame": frame}


func _make_icon_rect(icon_index: int, sz: float = 12.0) -> TextureRect:
	var tr := TextureRect.new()
	tr.texture = AppThemeScript.make_hud_icon(icon_index)
	tr.custom_minimum_size = Vector2(sz, sz)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return tr


func _apply_btn_icon(btn: Button, icon_index: int) -> void:
	var tex := AppThemeScript.make_hud_icon(icon_index)
	if tex != null:
		btn.icon = tex
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", 13)


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	if theme == null:
		theme = AppThemeScript.get_theme()
	_tab_style_active = AppThemeScript.make_button_style(AppThemeScript.BG_BUTTON_ACTIVE, AppThemeScript.BORDER_GOLD, 1)
	_tab_style_normal = AppThemeScript.make_button_style(AppThemeScript.BG_BUTTON, AppThemeScript.BORDER_MUTED, 1)
	_promo_ready_style = AppThemeScript.make_button_style(Color(0.24, 0.17, 0.06, 0.94), AppThemeScript.BORDER_GOLD_HI, 2)
	_promo_warn_style = AppThemeScript.make_button_style(Color(0.16, 0.12, 0.08, 0.88), Color("#B38229"), 1)
	_promo_idle_style = AppThemeScript.make_button_style(Color(0.09, 0.08, 0.13, 0.80), AppThemeScript.BORDER_MUTED, 1)

	var cn := AppThemeScript.make_tex_style(AppThemeScript.HUD_CARD_NORMAL_TEX, 5, 5.0, 5.0, 5.0, 4.0, true)
	var cl := AppThemeScript.make_tex_style(AppThemeScript.HUD_CARD_LOCKED_TEX, 5, 5.0, 5.0, 5.0, 4.0, true)
	_card_style_normal = cn if cn != null else _tab_style_active
	_card_style_locked = cl if cl != null else _tab_style_normal

	# World gesture layer behind all HUD panels
	world_input_layer = Control.new()
	world_input_layer.name = "WorldInputLayer"
	world_input_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world_input_layer.mouse_filter = Control.MOUSE_FILTER_PASS
	world_input_layer.gui_input.connect(_on_world_gui_input)
	add_child(world_input_layer)

	# Compact floating top-left resource capsule (low viewport occlusion)
	var top_surf := _make_layered_surface(AppThemeScript.HUD_CAPSULE_TEX, 6, Vector2(6.0, 4.0), Vector2(286.0, TOP_H))
	_top_bar = top_surf["root"]
	_top_bar.clip_contents = true
	_top_bg = top_surf["bg"]

	var top_margin := MarginContainer.new()
	top_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_margin.add_theme_constant_override("margin_left", 7)
	top_margin.add_theme_constant_override("margin_right", 7)
	top_margin.add_theme_constant_override("margin_top", 3)
	top_margin.add_theme_constant_override("margin_bottom", 3)
	top_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_bar.add_child(top_margin)

	var top_vbox := VBoxContainer.new()
	top_vbox.add_theme_constant_override("separation", 1)
	top_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_margin.add_child(top_vbox)

	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 4)
	row1.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_vbox.add_child(row1)
	row1.add_child(_make_icon_rect(AppThemeScript.ICON_GOLD, 12.0))
	_gold_lbl = Label.new()
	_gold_lbl.add_theme_font_size_override("font_size", 8)
	_gold_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_gold_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row1.add_child(_gold_lbl)
	row1.add_child(_make_icon_rect(AppThemeScript.ICON_POP, 12.0))
	_pop_lbl = Label.new()
	_pop_lbl.add_theme_font_size_override("font_size", 8)
	_pop_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BLUE)
	row1.add_child(_pop_lbl)
	row1.add_child(_make_icon_rect(AppThemeScript.ICON_BASE_HP, 12.0))
	_hp_lbl = Label.new()
	_hp_lbl.add_theme_font_size_override("font_size", 8)
	_hp_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
	row1.add_child(_hp_lbl)

	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 4)
	row2.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_vbox.add_child(row2)
	row2.add_child(_make_icon_rect(AppThemeScript.ICON_WAVE_HORN, 11.0))
	_wave_stat_lbl = Label.new()
	_wave_stat_lbl.add_theme_font_size_override("font_size", 8)
	_wave_stat_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BODY)
	_wave_stat_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row2.add_child(_wave_stat_lbl)
	_route_stat_lbl = Label.new()
	_route_stat_lbl.add_theme_font_size_override("font_size", 8)
	_route_stat_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	row2.add_child(_route_stat_lbl)

	# Direct Top-Bar Promotion Capsule [P]
	_btn_promote_top = Button.new()
	_btn_promote_top.name = "PromoteTopButton"
	_btn_promote_top.position = Vector2(298.0, 6.0)
	_btn_promote_top.size = Vector2(156.0, 28.0)
	_btn_promote_top.clip_text = true
	_btn_promote_top.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_btn_promote_top.add_theme_font_size_override("font_size", 8)
	_btn_promote_top.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_apply_btn_icon(_btn_promote_top, AppThemeScript.ICON_RANK_STAR)
	_btn_promote_top.pressed.connect(func() -> void: promote_requested.emit())
	add_child(_btn_promote_top)

	# Floating wave / story message banner (unified forged-iron capsule in center safe lane)
	var msg_surf := _make_layered_surface(AppThemeScript.HUD_CAPSULE_TEX, 6, Vector2(225.0, 42.0), Vector2(231.0, 30.0))
	_msg_panel = msg_surf["root"]
	_msg_panel.name = "MessagePanel"
	_msg_panel.clip_contents = true
	_msg_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_msg_panel.visible = false
	_msg_bg = msg_surf["bg"]
	var msg_margin := MarginContainer.new()
	msg_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	msg_margin.add_theme_constant_override("margin_left", 7)
	msg_margin.add_theme_constant_override("margin_right", 7)
	msg_margin.add_theme_constant_override("margin_top", 3)
	msg_margin.add_theme_constant_override("margin_bottom", 3)
	msg_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_msg_panel.add_child(msg_margin)
	_msg_lbl = Label.new()
	_msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_msg_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_msg_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_msg_lbl.clip_text = false
	_msg_lbl.max_lines_visible = -1
	_msg_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_msg_lbl.add_theme_font_size_override("font_size", 8)
	_msg_lbl.add_theme_color_override("font_color", Color("#F5C469"))
	_msg_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	msg_margin.add_child(_msg_lbl)

	# Shared core action bar (PC + Android clickable)
	_core_action_bar = HBoxContainer.new()
	_core_action_bar.position = Vector2(6.0, TOP_H + 8.0)
	_core_action_bar.add_theme_constant_override("separation", 3)
	add_child(_core_action_bar)

	_btn_pause = Button.new()
	_btn_pause.text = "暂停"
	_btn_pause.custom_minimum_size = Vector2(48.0, 22.0)
	_btn_pause.clip_text = true
	_btn_pause.add_theme_font_size_override("font_size", 8)
	_apply_btn_icon(_btn_pause, AppThemeScript.ICON_PAUSE)
	_btn_pause.pressed.connect(func() -> void: pause_requested.emit())
	_core_action_bar.add_child(_btn_pause)

	_btn_guild = Button.new()
	_btn_guild.text = "协会"
	_btn_guild.custom_minimum_size = Vector2(48.0, 22.0)
	_btn_guild.clip_text = true
	_btn_guild.add_theme_font_size_override("font_size", 8)
	_apply_btn_icon(_btn_guild, AppThemeScript.ICON_GUILD)
	_btn_guild.pressed.connect(toggle_panel)
	_core_action_bar.add_child(_btn_guild)

	_btn_support = Button.new()
	_btn_support.text = "支援"
	_btn_support.custom_minimum_size = Vector2(54.0, 22.0)
	_btn_support.clip_text = true
	_btn_support.add_theme_font_size_override("font_size", 8)
	_apply_btn_icon(_btn_support, AppThemeScript.ICON_SUPPORT)
	_btn_support.pressed.connect(toggle_charter)
	_core_action_bar.add_child(_btn_support)

	_btn_route = Button.new()
	_btn_route.text = "切路"
	_btn_route.custom_minimum_size = Vector2(54.0, 22.0)
	_btn_route.clip_text = true
	_btn_route.add_theme_font_size_override("font_size", 8)
	_apply_btn_icon(_btn_route, AppThemeScript.ICON_ROUTE)
	_btn_route.pressed.connect(func() -> void: route_cycle_requested.emit(1))
	_core_action_bar.add_child(_btn_route)

	# Touch-only tactical tool bar (box select / rally / follow / home)
	_touch_tool_bar = VBoxContainer.new()
	_touch_tool_bar.position = Vector2(6.0, TOP_H + 34.0)
	_touch_tool_bar.add_theme_constant_override("separation", 4)
	_touch_tool_bar.visible = PlatformUIScript.is_touch_ui()
	add_child(_touch_tool_bar)

	_btn_box_mode = Button.new()
	_btn_box_mode.text = "框选"
	_btn_box_mode.custom_minimum_size = Vector2(44.0, 26.0)
	_btn_box_mode.pressed.connect(func() -> void:
		box_select_mode = not box_select_mode
		if box_select_mode:
			rally_place_mode = false
		_refresh_action_bars()
	)
	_touch_tool_bar.add_child(_btn_box_mode)

	_btn_rally_mode = Button.new()
	_btn_rally_mode.text = "集结"
	_btn_rally_mode.custom_minimum_size = Vector2(44.0, 26.0)
	_btn_rally_mode.pressed.connect(func() -> void:
		rally_place_mode = not rally_place_mode
		if rally_place_mode:
			box_select_mode = false
		_refresh_action_bars()
	)
	_touch_tool_bar.add_child(_btn_rally_mode)

	_btn_follow = Button.new()
	_btn_follow.text = "跟随"
	_btn_follow.custom_minimum_size = Vector2(44.0, 26.0)
	_btn_follow.pressed.connect(func() -> void: follow_toggle_requested.emit())
	_touch_tool_bar.add_child(_btn_follow)

	_btn_home = Button.new()
	_btn_home.text = "回基"
	_btn_home.custom_minimum_size = Vector2(44.0, 26.0)
	_btn_home.pressed.connect(func() -> void: home_requested.emit())
	_touch_tool_bar.add_child(_btn_home)

	# Dedicated minimap widget + small collapse pill
	minimap_widget = MinimapWidgetScript.new()
	minimap_widget.name = "MinimapWidget"
	minimap_widget.position = MINIMAP_RECT.position
	minimap_widget.size = MINIMAP_RECT.size
	minimap_widget.clicked.connect(func(wp: Vector2) -> void: minimap_clicked.emit(wp))
	minimap_widget.select_rect.connect(func(rect: Rect2, add: bool) -> void: minimap_select.emit(rect, add))
	minimap_widget.order_issued.connect(func(wp: Vector2, sh: bool) -> void: minimap_order.emit(wp, sh))
	minimap_widget.zoom_requested.connect(func(d: float) -> void: zoom_requested.emit(d))
	add_child(minimap_widget)

	_btn_minimap_toggle = Button.new()
	_btn_minimap_toggle.name = "MinimapToggle"
	_btn_minimap_toggle.text = "−"
	_btn_minimap_toggle.tooltip_text = "折叠/展开小地图"
	_btn_minimap_toggle.custom_minimum_size = Vector2(18.0, 16.0)
	_btn_minimap_toggle.size = Vector2(18.0, 16.0)
	_btn_minimap_toggle.add_theme_font_size_override("font_size", 8)
	_btn_minimap_toggle.pressed.connect(toggle_minimap_collapsed)
	add_child(_btn_minimap_toggle)

	# Dockable wave preview panel
	_wave_panel = DockablePanelScript.new("wave", "下波预告", Vector2(154.0, 68.0), AppThemeScript.ICON_WAVE_HORN, true)
	_wave_panel.name = "WavePanel"
	_wave_panel.clip_contents = true
	_wave_panel.layout_changed.connect(_on_dockable_layout_changed)
	add_child(_wave_panel)
	_dockables.append(_wave_panel)
	_wave_lbl = Label.new()
	_wave_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wave_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wave_lbl.clip_text = false
	_wave_lbl.max_lines_visible = -1
	_wave_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_wave_lbl.add_theme_font_size_override("font_size", 8)
	_wave_panel.body.add_child(_wave_lbl)

	# Dockable checklist box
	_checklist_panel = DockablePanelScript.new("checklist", "首局步骤 [F2]", Vector2(184.0, 88.0), AppThemeScript.ICON_SUPPORT, false)
	_checklist_panel.name = "ChecklistPanel"
	_checklist_panel.visible = false
	_checklist_panel.layout_changed.connect(_on_dockable_layout_changed)
	add_child(_checklist_panel)
	_dockables.append(_checklist_panel)
	_checklist_lbl = Label.new()
	_checklist_lbl.add_theme_font_size_override("font_size", 8)
	_checklist_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_checklist_lbl.text = "1. 按 B 打开协会建交/确认免费 T0\n2. 按 1-8 招募士兵\n3. Shift+右键设置集结点\n4. 击杀悬赏后按 P 晋级声望"
	_checklist_panel.body.add_child(_checklist_lbl)

	# Dockable selection panel (fits neatly between minimap and bottom-right 4x2 recruit matrix)
	_selection_panel = DockablePanelScript.new("selection", "选中单位", Vector2(196.0, 148.0), AppThemeScript.ICON_POP, false)
	_selection_panel.name = "SelectionPanel"
	_selection_panel.visible = false
	_selection_panel.layout_changed.connect(_on_dockable_layout_changed)
	add_child(_selection_panel)
	_dockables.append(_selection_panel)

	_selection_title = _selection_panel._title_lbl
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 2)
	_selection_panel.body.add_child(tab_row)
	for i in range(SELECTION_TABS.size()):
		var tb := Button.new()
		tb.text = SELECTION_TABS[i]
		tb.add_theme_font_size_override("font_size", 8)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var tidx := i
		tb.pressed.connect(func() -> void:
			selection_tab = tidx
			_refresh_selection()
		)
		tab_row.add_child(tb)
		selection_tab_buttons.append(tb)
	_selection_groups_box = VBoxContainer.new()
	_selection_groups_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_selection_groups_box.add_theme_constant_override("separation", 2)
	_selection_panel.body.add_child(_selection_groups_box)

	var order_row := HBoxContainer.new()
	order_row.add_theme_constant_override("separation", 2)
	_selection_panel.body.add_child(order_row)
	_btn_hold = Button.new()
	_btn_hold.text = "驻守"
	_btn_hold.add_theme_font_size_override("font_size", 8)
	_btn_hold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_hold.custom_minimum_size = Vector2(0.0, 20.0)
	_btn_hold.pressed.connect(func() -> void: order_hold_requested.emit())
	order_row.add_child(_btn_hold)
	_btn_return = Button.new()
	_btn_return.text = "归线"
	_btn_return.add_theme_font_size_override("font_size", 8)
	_btn_return.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_return.custom_minimum_size = Vector2(0.0, 20.0)
	_btn_return.pressed.connect(func() -> void: order_return_requested.emit())
	order_row.add_child(_btn_return)
	_btn_dismiss = Button.new()
	_btn_dismiss.name = "DismissButton"
	_btn_dismiss.text = "遣散"
	_btn_dismiss.add_theme_font_size_override("font_size", 8)
	_btn_dismiss.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
	_btn_dismiss.custom_minimum_size = Vector2(54.0, 20.0)
	_btn_dismiss.pressed.connect(request_dismiss_selected)
	order_row.add_child(_btn_dismiss)
	_btn_deselect = Button.new()
	_btn_deselect.text = "取消"
	_btn_deselect.add_theme_font_size_override("font_size", 8)
	_btn_deselect.custom_minimum_size = Vector2(30.0, 20.0)
	_btn_deselect.pressed.connect(func() -> void: selection_changed.emit([]))
	order_row.add_child(_btn_deselect)

	# Error toast
	_err_lbl = Label.new()
	_err_lbl.position = Vector2(8.0, BOTTOM_Y - 70.0)
	_err_lbl.size = Vector2(360.0, 16.0)
	_err_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_err_lbl.clip_text = true
	_err_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_err_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
	_err_lbl.add_theme_font_size_override("font_size", 9)
	_err_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_err_lbl)

	# Commander Tactical Orders Bar (docked bottom-left)
	_order_bar = HBoxContainer.new()
	_order_bar.name = "TacticalOrderBar"
	_order_bar.position = Vector2(6.0, VIEW_H - 26.0)
	_order_bar.add_theme_constant_override("separation", 3)
	add_child(_order_bar)
	for i in range(4):
		var obtn := Button.new()
		obtn.custom_minimum_size = Vector2(74.0, 22.0)
		obtn.clip_text = true
		obtn.text_overrun_behavior = TextServer.OVERRUN_TRIM_CHAR
		obtn.add_theme_font_size_override("font_size", 8)
		obtn.pressed.connect(func() -> void:
			var oid := String(obtn.get_meta("order_id", ""))
			if oid != "":
				trigger_order_by_id(oid)
		)
		_order_bar.add_child(obtn)
		order_buttons.append(obtn)

	# FIFO Recruit Queue Bar (docked immediately left of bottom-right 4x2 recruit matrix)
	var q_surf := _make_layered_surface(AppThemeScript.HUD_CAPSULE_TEX, 6, Vector2(318.0, VIEW_H - 42.0), Vector2(QUEUE_BAR_W, QUEUE_BAR_H))
	_queue_bar = q_surf["root"]
	_queue_bar.name = "RecruitQueueBar"
	_queue_bar.clip_contents = true
	_queue_bar.visible = false
	_queue_bg = q_surf["bg"]
	var q_margin := MarginContainer.new()
	q_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	q_margin.add_theme_constant_override("margin_left", 5)
	q_margin.add_theme_constant_override("margin_right", 5)
	q_margin.add_theme_constant_override("margin_top", 2)
	q_margin.add_theme_constant_override("margin_bottom", 2)
	q_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_queue_bar.add_child(q_margin)
	var q_vbox := VBoxContainer.new()
	q_vbox.add_theme_constant_override("separation", 1)
	q_vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_margin.add_child(q_vbox)
	var q_hdr := HBoxContainer.new()
	q_hdr.add_theme_constant_override("separation", 2)
	q_vbox.add_child(q_hdr)
	_queue_status_lbl = Label.new()
	_queue_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_queue_status_lbl.clip_text = true
	_queue_status_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_queue_status_lbl.add_theme_font_size_override("font_size", 7)
	_queue_status_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_queue_status_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	q_hdr.add_child(_queue_status_lbl)
	_queue_clear_btn = Button.new()
	_queue_clear_btn.name = "QueueClearButton"
	_queue_clear_btn.text = "×"
	_queue_clear_btn.tooltip_text = "清空招募队列"
	_queue_clear_btn.custom_minimum_size = Vector2(14.0, 12.0)
	_queue_clear_btn.add_theme_font_size_override("font_size", 7)
	_queue_clear_btn.pressed.connect(func() -> void: recruit_queue_clear_requested.emit())
	q_hdr.add_child(_queue_clear_btn)
	_queue_icons_row = HBoxContainer.new()
	_queue_icons_row.add_theme_constant_override("separation", 2)
	q_vbox.add_child(_queue_icons_row)
	for qi in range(6):
		var qbtn := Button.new()
		qbtn.custom_minimum_size = Vector2(19.0, 19.0)
		qbtn.expand_icon = true
		qbtn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		qbtn.add_theme_constant_override("icon_max_width", 15)
		qbtn.tooltip_text = "点击撤销此队列项"
		qbtn.visible = false
		var qidx := qi
		qbtn.pressed.connect(func() -> void: recruit_queue_cancel_requested.emit(qidx))
		_queue_icons_row.add_child(qbtn)
		_queue_icon_buttons.append(qbtn)
	_queue_more_lbl = Label.new()
	_queue_more_lbl.add_theme_font_size_override("font_size", 7)
	_queue_more_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	_queue_more_lbl.visible = false
	_queue_icons_row.add_child(_queue_more_lbl)

	# Compact bottom-right 4x2 icon-only recruit matrix (sorted bottom-to-top)
	var bot_surf := _make_layered_surface(AppThemeScript.HUD_PANEL_TEX, 6, Vector2(VIEW_W - RECRUIT_PANEL_W - 6.0, VIEW_H - RECRUIT_PANEL_H - 4.0), Vector2(RECRUIT_PANEL_W, RECRUIT_PANEL_H))
	_bottom_bar = bot_surf["root"]
	_bottom_bar.name = "RecruitMatrixBar"
	_bottom_bar.clip_contents = true
	_bottom_bg = bot_surf["bg"]

	var bot_margin := MarginContainer.new()
	bot_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bot_margin.add_theme_constant_override("margin_left", 4)
	bot_margin.add_theme_constant_override("margin_right", 4)
	bot_margin.add_theme_constant_override("margin_top", 3)
	bot_margin.add_theme_constant_override("margin_bottom", 3)
	_bottom_bar.add_child(bot_margin)

	var bot_vbox := VBoxContainer.new()
	bot_vbox.add_theme_constant_override("separation", 2)
	bot_margin.add_child(bot_vbox)

	var sort_hdr := HBoxContainer.new()
	sort_hdr.add_theme_constant_override("separation", 3)
	bot_vbox.add_child(sort_hdr)
	_btn_recruit_sort = Button.new()
	_btn_recruit_sort.name = "RecruitSortButton"
	_btn_recruit_sort.text = "排:协会 ▲"
	_btn_recruit_sort.tooltip_text = "切换兵种排列维度（自下而上：协会/甲型/攻型/费用）"
	_btn_recruit_sort.custom_minimum_size = Vector2(72.0, 16.0)
	_btn_recruit_sort.add_theme_font_size_override("font_size", 7)
	_btn_recruit_sort.pressed.connect(cycle_recruit_sort_mode)
	sort_hdr.add_child(_btn_recruit_sort)
	var sort_hint := Label.new()
	sort_hint.text = "上拉×5 · 长按详情"
	sort_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sort_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sort_hint.add_theme_font_size_override("font_size", 7)
	sort_hint.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	sort_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sort_hdr.add_child(sort_hint)

	var top_card_row := HBoxContainer.new()
	top_card_row.add_theme_constant_override("separation", 2)
	bot_vbox.add_child(top_card_row)
	var bottom_card_row := HBoxContainer.new()
	bottom_card_row.add_theme_constant_override("separation", 2)
	bot_vbox.add_child(bottom_card_row)

	card_buttons.resize(8)
	_card_overlays.resize(8)
	for i in range(8):
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(36.0, 31.0)
		btn.text = ""
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.expand_icon = true
		btn.add_theme_constant_override("icon_max_width", 22)
		btn.clip_text = true
		var idx := i
		btn.gui_input.connect(func(ev: InputEvent) -> void: _on_card_gui_input(idx, ev))
		btn.pressed.connect(func() -> void:
			if _card_suppress_pressed or _card_long_shown or _card_pull_active:
				_card_suppress_pressed = false
				_card_long_shown = false
				return
			var shown := displayed_catalog()
			if idx < shown.size():
				var def_id := String(shown[idx].get("id", ""))
				if Input.is_key_pressed(KEY_SHIFT):
					spawn_batch_requested.emit(def_id, 3)
				else:
					spawn_requested.emit(def_id)
		)
		btn.mouse_entered.connect(func() -> void:
			if PlatformUIScript.is_touch_ui() or _card_pull_active:
				return
			hover_card = idx
			_refresh_tooltip()
		)
		btn.mouse_exited.connect(func() -> void:
			if hover_card == idx and not _card_long_shown:
				hover_card = -1
				_refresh_tooltip()
		)
		var hk_lbl := Label.new()
		hk_lbl.text = str(i + 1)
		hk_lbl.position = Vector2(2.0, 0.0)
		hk_lbl.add_theme_font_size_override("font_size", 7)
		hk_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
		hk_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(hk_lbl)

		var q_badge := Label.new()
		q_badge.anchor_left = 1.0
		q_badge.anchor_right = 1.0
		q_badge.offset_left = -20.0
		q_badge.offset_right = -1.0
		q_badge.offset_top = 0.0
		q_badge.offset_bottom = 11.0
		q_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		q_badge.add_theme_font_size_override("font_size", 7)
		q_badge.add_theme_color_override("font_color", Color("#8EF0E4"))
		q_badge.visible = false
		q_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(q_badge)

		var cost_lbl := Label.new()
		cost_lbl.anchor_left = 0.0
		cost_lbl.anchor_right = 1.0
		cost_lbl.anchor_top = 1.0
		cost_lbl.anchor_bottom = 1.0
		cost_lbl.offset_left = 1.0
		cost_lbl.offset_right = -2.0
		cost_lbl.offset_top = -10.0
		cost_lbl.offset_bottom = 0.0
		cost_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cost_lbl.add_theme_font_size_override("font_size", 7)
		cost_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
		cost_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(cost_lbl)

		var shade := ColorRect.new()
		shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		shade.color = Color(0.05, 0.04, 0.08, 0.56)
		shade.visible = false
		shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(shade)

		var cd_lbl := Label.new()
		cd_lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cd_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cd_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		cd_lbl.add_theme_font_size_override("font_size", 8)
		cd_lbl.add_theme_color_override("font_color", Color("#FFF3CC"))
		cd_lbl.visible = false
		cd_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(cd_lbl)

		# Place indices 0..3 on the lower row (closest to bottom) and 4..7 on the upper row.
		if i < 4:
			bottom_card_row.add_child(btn)
		else:
			top_card_row.add_child(btn)
		card_buttons[i] = btn
		_card_overlays[i] = {"hk": hk_lbl, "q": q_badge, "cost": cost_lbl, "shade": shade, "cd": cd_lbl}

	# Pull-Up vertical batch scale preview
	_pull_preview_panel = PanelContainer.new()
	_pull_preview_panel.name = "PullPreviewPanel"
	_pull_preview_panel.visible = false
	_pull_preview_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	AppThemeScript.apply_panel_frame(_pull_preview_panel, AppThemeScript.BORDER_GOLD_HI)
	add_child(_pull_preview_panel)
	_pull_preview_lbl = Label.new()
	_pull_preview_lbl.custom_minimum_size = Vector2(78.0, 0.0)
	_pull_preview_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pull_preview_lbl.add_theme_font_size_override("font_size", 8)
	_pull_preview_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_pull_preview_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pull_preview_panel.add_child(_pull_preview_lbl)

	# Card tooltip
	_tooltip_panel = PanelContainer.new()
	_tooltip_panel.position = Vector2(12.0, 200.0)
	_tooltip_panel.size = Vector2(246.0, 78.0)
	_tooltip_panel.visible = false
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tooltip_panel)
	_tooltip_lbl = Label.new()
	_tooltip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_lbl.add_theme_font_size_override("font_size", 8)
	_tooltip_panel.add_child(_tooltip_lbl)

	_build_company_modal()
	_build_charter_modal()
	_build_pause_modal()
	_build_station_modal()
	_build_guide_modal()
	_build_result_modal()

	# Non-blocking story cue banner (bottom-left above tactical order bar, clears minimap/selection)
	_story_cue_panel = PanelContainer.new()
	_story_cue_panel.name = "StoryCuePanel"
	_story_cue_panel.position = Vector2(8.0, BOTTOM_Y - 53.0)
	_story_cue_panel.size = Vector2(360.0, 24.0)
	_story_cue_panel.clip_contents = true
	_story_cue_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_story_cue_panel.visible = false
	var cue_sb := AppThemeScript.make_tex_style(AppThemeScript.HUD_CAPSULE_TEX, 6, 6.0, 2.0, 6.0, 2.0, true)
	if cue_sb != null:
		_story_cue_panel.add_theme_stylebox_override("panel", cue_sb)
	else:
		AppThemeScript.apply_panel_frame(_story_cue_panel, AppThemeScript.BORDER_GOLD)
	add_child(_story_cue_panel)
	var cue_row := HBoxContainer.new()
	cue_row.add_theme_constant_override("separation", 4)
	cue_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_story_cue_panel.add_child(cue_row)
	_story_cue_portrait = TextureRect.new()
	_story_cue_portrait.name = "StoryCuePortrait"
	_story_cue_portrait.custom_minimum_size = Vector2(18.0, 18.0)
	_story_cue_portrait.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_story_cue_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_story_cue_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_story_cue_portrait.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_story_cue_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_story_cue_portrait.visible = false
	cue_row.add_child(_story_cue_portrait)
	_story_cue_lbl = Label.new()
	_story_cue_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_story_cue_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_story_cue_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_story_cue_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_story_cue_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	_story_cue_lbl.add_theme_font_size_override("font_size", 8)
	_story_cue_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_story_cue_lbl.clip_text = true
	_story_cue_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_story_cue_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cue_row.add_child(_story_cue_lbl)

	# Non-blocking operational tutorial overlay (below modals, above HUD panels)
	tutorial_overlay = TutorialOverlayScript.new()
	tutorial_overlay.name = "TutorialOverlay"
	add_child(tutorial_overlay)
	move_child(tutorial_overlay, _company_modal.get_index())
	move_child(_story_cue_panel, tutorial_overlay.get_index())


func _make_modal_overlay(rect: Rect2, title_text: String, border: Color = AppThemeScript.BORDER_GOLD) -> Dictionary:
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.visible = false
	add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.58)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var panel := PanelContainer.new()
	panel.position = rect.position
	panel.size = rect.size
	var panel_sb := AppThemeScript.make_tex_style(AppThemeScript.HUD_PANEL_TEX, 6, 8.0, 6.0, 8.0, 7.0)
	if panel_sb != null:
		panel.add_theme_stylebox_override("panel", panel_sb)
	else:
		panel.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(Color(0.06, 0.05, 0.09, 0.99), border, 2))
	overlay.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 5)
	panel.add_child(vbox)
	_modal_panels.append(panel)
	var hdr := HBoxContainer.new()
	vbox.add_child(hdr)
	var t := Label.new()
	t.text = title_text
	t.add_theme_font_size_override("font_size", 11)
	t.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t)
	return {"overlay": overlay, "vbox": vbox, "header": hdr}


func _build_company_modal() -> void:
	var m := _make_modal_overlay(Rect2(96.0, 50.0, 448.0, 260.0), "协会、军械锻造与声望 [B]")
	_company_modal = m["overlay"]
	promote_btn = Button.new()
	promote_btn.text = "晋级声望"
	promote_btn.custom_minimum_size = Vector2(126.0, 22.0)
	promote_btn.add_theme_font_size_override("font_size", 8)
	_apply_btn_icon(promote_btn, AppThemeScript.ICON_RANK_STAR)
	promote_btn.pressed.connect(func() -> void: promote_requested.emit())
	m["header"].add_child(promote_btn)
	_company_guilds_box = VBoxContainer.new()
	_company_guilds_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_company_guilds_box.add_theme_constant_override("separation", 4)
	m["vbox"].add_child(_company_guilds_box)
	var close_btn := Button.new()
	close_btn.text = "关闭 [B/Esc]"
	close_btn.pressed.connect(close_panel)
	m["vbox"].add_child(close_btn)


func _build_charter_modal() -> void:
	var m := _make_modal_overlay(Rect2(160.0, 66.0, 320.0, 190.0), "派系支援 [T]")
	_charter_modal = m["overlay"]
	_charter_hdr_lbl = Label.new()
	m["vbox"].add_child(_charter_hdr_lbl)
	_charter_box = VBoxContainer.new()
	_charter_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_charter_box.add_theme_constant_override("separation", 4)
	m["vbox"].add_child(_charter_box)
	var close_btn := Button.new()
	close_btn.text = "关闭 [T/Esc]"
	close_btn.pressed.connect(close_charter)
	m["vbox"].add_child(close_btn)


func _build_pause_modal() -> void:
	var m := _make_modal_overlay(Rect2(180.0, 70.0, 280.0, 226.0), "暂停菜单")
	_pause_modal = m["overlay"]
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	m["vbox"].add_child(grid)
	for entry in [
		["继续", "resume"], ["战地指南", "guide"],
		["备份进度", "backup"], ["设置", "settings"],
		["重开本局", "restart"], ["返回委托", "levels"],
	]:
		var btn := Button.new()
		btn.text = entry[0]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0.0, 26.0)
		var act: String = entry[1]
		if act == "settings":
			_apply_btn_icon(btn, AppThemeScript.ICON_SETTINGS)
		elif act == "guide":
			_apply_btn_icon(btn, AppThemeScript.ICON_SCROLL)
		elif act == "backup":
			_apply_btn_icon(btn, AppThemeScript.ICON_SAVE)
		btn.pressed.connect(func() -> void:
			if act == "restart" or act == "levels":
				pause_confirm = act
				_refresh_pause()
			else:
				pause_action.emit(act)
		)
		grid.add_child(btn)
	_pause_confirm_box = PanelContainer.new()
	_pause_confirm_box.visible = false
	m["vbox"].add_child(_pause_confirm_box)
	var crow := HBoxContainer.new()
	_pause_confirm_box.add_child(crow)
	_pause_confirm_lbl = Label.new()
	_pause_confirm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	crow.add_child(_pause_confirm_lbl)
	var ybtn := Button.new()
	ybtn.text = "确认"
	ybtn.pressed.connect(func() -> void:
		var act := pause_confirm
		pause_confirm = ""
		_refresh_pause()
		pause_action.emit(act)
	)
	crow.add_child(ybtn)
	var nbtn := Button.new()
	nbtn.text = "取消"
	nbtn.pressed.connect(func() -> void:
		pause_confirm = ""
		_refresh_pause()
	)
	crow.add_child(nbtn)
	_pause_status_lbl = Label.new()
	_pause_status_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	m["vbox"].add_child(_pause_status_lbl)


func _build_station_modal() -> void:
	var m := _make_modal_overlay(Rect2(120.0, 52.0, 400.0, 256.0), "站位顺序")
	_station_modal = m["overlay"]
	_station_box = VBoxContainer.new()
	_station_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_station_box.add_theme_constant_override("separation", 2)
	m["vbox"].add_child(_station_box)
	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.pressed.connect(func() -> void:
		station_order_open = false
		_station_modal.visible = false
	)
	m["vbox"].add_child(close_btn)


func _build_guide_modal() -> void:
	var m := _make_modal_overlay(Rect2(110.0, 56.0, 420.0, 248.0), "战地指南 [F1]")
	_guide_modal = m["overlay"]
	_guide_lbl = Label.new()
	_guide_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_guide_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m["vbox"].add_child(_guide_lbl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	m["vbox"].add_child(row)
	var prev_btn := Button.new()
	prev_btn.text = "← 上一页"
	prev_btn.pressed.connect(func() -> void: change_guide_page(-1))
	row.add_child(prev_btn)
	var next_btn := Button.new()
	next_btn.text = "下一页 →"
	next_btn.pressed.connect(func() -> void: change_guide_page(1))
	row.add_child(next_btn)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	var close_btn := Button.new()
	close_btn.text = "关闭 [Esc]"
	close_btn.pressed.connect(func() -> void:
		if guide_close_requested.get_connections().is_empty():
			set_guide(false)
		else:
			guide_close_requested.emit()
	)
	_guide_close_btn = close_btn
	row.add_child(close_btn)


func _build_result_modal() -> void:
	var m := _make_modal_overlay(Rect2(130.0, 56.0, 380.0, 232.0), "战斗结算")
	_result_modal = m["overlay"]
	_result_title_lbl = Label.new()
	_result_title_lbl.add_theme_font_size_override("font_size", 14)
	_result_title_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	m["vbox"].add_child(_result_title_lbl)
	_result_body_lbl = Label.new()
	_result_body_lbl.custom_minimum_size = Vector2(348.0, 0.0)
	_result_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_body_lbl.clip_text = false
	_result_body_lbl.max_lines_visible = -1
	_result_body_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	m["vbox"].add_child(_result_body_lbl)
	_result_story_box = PanelContainer.new()
	_result_story_box.name = "ResultStoryBox"
	_result_story_box.visible = false
	_result_story_box.clip_contents = true
	_result_story_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_result_story_box.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(Color(0.08, 0.06, 0.11, 0.92), AppThemeScript.BORDER_GOLD, 1, 2))
	m["vbox"].add_child(_result_story_box)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 3)
	_result_story_box.add_child(sv)
	var shdr := HBoxContainer.new()
	sv.add_child(shdr)
	var stitle := Label.new()
	stitle.text = "卷宗真相解锁"
	stitle.add_theme_font_size_override("font_size", 8)
	stitle.add_theme_color_override("font_color", AppThemeScript.BORDER_GOLD_HI)
	stitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	shdr.add_child(stitle)
	_result_story_toggle_btn = Button.new()
	_result_story_toggle_btn.text = "展开完整卷宗"
	_result_story_toggle_btn.custom_minimum_size = Vector2(82.0, 18.0)
	_result_story_toggle_btn.add_theme_font_size_override("font_size", 8)
	_result_story_toggle_btn.pressed.connect(func() -> void:
		_result_story_expanded = not _result_story_expanded
		_refresh_result()
	)
	shdr.add_child(_result_story_toggle_btn)
	_result_story_lbl = Label.new()
	_result_story_lbl.custom_minimum_size = Vector2(336.0, 0.0)
	_result_story_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result_story_lbl.clip_text = false
	_result_story_lbl.max_lines_visible = -1
	_result_story_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_result_story_lbl.add_theme_font_size_override("font_size", 8)
	_result_story_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	sv.add_child(_result_story_lbl)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	m["vbox"].add_child(row)
	for entry in [["重试", "retry"], ["下一关", "next"], ["返回委托", "levels"]]:
		var btn := Button.new()
		btn.text = entry[0]
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var act: String = entry[1]
		btn.pressed.connect(func() -> void: result_action.emit(act))
		row.add_child(btn)


# --- public state API --------------------------------------------------------

func update_snapshot(p_snapshot: Dictionary, p_active_route: int) -> void:
	_ensure_ui()
	snapshot = p_snapshot
	active_route = clampi(p_active_route, 0, maxi(0, int(snapshot.get("routes", []).size()) - 1))
	if station_order.is_empty() or not station_order_open:
		station_order = snapshot.get("station_order", []).duplicate()
	if not checklist_initialized and int(snapshot.get("contract", 0)) == 1:
		checklist_initialized = true
	_refresh_all()


func set_faction_text(text: String) -> void:
	faction_text = text
	_refresh_result()


func set_selection(ids: Array) -> void:
	_ensure_ui()
	selected_ids = ids.duplicate()
	_dismiss_confirm_until = 0.0
	_refresh_selection()
	_refresh_modals()


func set_camera(pos: Vector2, zoom: float, follow: bool) -> void:
	camera_pos = pos
	zoom_level = maxf(0.1, zoom)
	follow_mode = follow
	if minimap_widget != null:
		minimap_widget.update_state(snapshot, active_route, camera_pos, zoom_level, PlatformUIScript.viewport_size(self))
	_refresh_action_bars()


func toggle_minimap_collapsed() -> void:
	_minimap_collapsed = not _minimap_collapsed
	_relayout()


func clear_active_order() -> void:
	if active_order_id == "":
		return
	active_order_id = ""
	order_mode_changed.emit("", 0.0)
	_refresh_orders()


func trigger_order_by_id(order_id: String) -> void:
	var orders: Array = snapshot.get("orders", [])
	var found: Dictionary = {}
	for entry in orders:
		if String(entry.get("id", "")) == order_id:
			found = entry
			break
	if found.is_empty():
		return
	if String(found.get("targeting", "world")) == "instant":
		clear_active_order()
		order_requested.emit(order_id, Vector2.ZERO)
		return
	if active_order_id == order_id:
		clear_active_order()
	else:
		active_order_id = order_id
		order_mode_changed.emit(order_id, float(found.get("radius", 140.0)))
		_refresh_orders()


func request_dismiss_selected() -> void:
	if selected_ids.is_empty():
		return
	var units := _selected_units()
	var has_special := false
	for u in units:
		if bool(u.get("is_special", false)):
			has_special = true
			break
	if has_special and _hud_clock >= _dismiss_confirm_until:
		_dismiss_confirm_until = _hud_clock + 2.5
		_refresh_dismiss_button()
		return
	_dismiss_confirm_until = 0.0
	dismiss_requested.emit(selected_ids.duplicate())


func relayout() -> void:
	_relayout()


func _safe_bounds() -> Rect2:
	var vp := PlatformUIScript.viewport_size(self)
	var safe := PlatformUIScript.safe_margins(self)
	var sl := float(safe["left"])
	var st := float(safe["top"])
	var sr := float(safe["right"])
	var sb := float(safe["bottom"])
	var bottom_y := vp.y - sb - RECRUIT_PANEL_H - 4.0
	return Rect2(sl, st + TOP_H + 4.0, maxf(200.0, vp.x - sl - sr), maxf(120.0, bottom_y - st - TOP_H - 8.0))


func _default_panel_positions() -> Dictionary:
	var vp := PlatformUIScript.viewport_size(self)
	var safe := PlatformUIScript.safe_margins(self)
	var sl := float(safe["left"])
	var st := float(safe["top"])
	var sr := float(safe["right"])
	var sb := float(safe["bottom"])
	var mm_y := st + 6.0
	var sel_y := mm_y + (22.0 if _minimap_collapsed else MINIMAP_RECT.size.y) + 6.0
	return {
		"wave": Vector2(sl + 6.0, st + TOP_H + 34.0),
		"checklist": Vector2(sl + (56.0 if PlatformUIScript.is_touch_ui() else 6.0), st + TOP_H + 102.0),
		"selection": Vector2(vp.x - sr - 202.0, sel_y),
	}


func _apply_saved_panel_layouts() -> void:
	if not _ui_built:
		return
	var bounds := _safe_bounds()
	var defaults := _default_panel_positions()
	var svc := _settings_svc()
	for d_item in _dockables:
		var dock: DockablePanelScript = d_item
		var saved: Dictionary = svc.get_hud_panel_layout(dock.panel_id) if svc != null else {}
		dock.apply_saved_layout(saved, defaults.get(dock.panel_id, bounds.position), bounds)


func _on_dockable_layout_changed(pid: String, layout: Dictionary) -> void:
	var svc := _settings_svc()
	if svc != null:
		svc.set_hud_panel_layout(pid, layout)


func _relayout() -> void:
	if not _ui_built:
		return
	var vp := PlatformUIScript.viewport_size(self)
	var safe := PlatformUIScript.safe_margins(self)
	var sl := float(safe["left"])
	var st := float(safe["top"])
	var sr := float(safe["right"])
	var sb := float(safe["bottom"])
	var usable_w := maxf(VIEW_W, vp.x - sl - sr)

	var mm_x := vp.x - sr - MINIMAP_RECT.size.x - 8.0
	var mm_y := st + 6.0
	minimap_widget.position = Vector2(mm_x, mm_y)
	minimap_widget.size = MINIMAP_RECT.size
	minimap_widget.visible = not _minimap_collapsed
	if _minimap_collapsed:
		_btn_minimap_toggle.text = "小地图"
		_btn_minimap_toggle.size = Vector2(46.0, 18.0)
		_btn_minimap_toggle.position = Vector2(vp.x - sr - 54.0, mm_y)
	else:
		_btn_minimap_toggle.text = "−"
		_btn_minimap_toggle.size = Vector2(18.0, 16.0)
		_btn_minimap_toggle.position = Vector2(mm_x + MINIMAP_RECT.size.x - 18.0, mm_y)

	var top_w := clampf(mm_x - sl - 172.0, 220.0, 292.0)
	_top_bar.position = Vector2(sl + 6.0, st + 4.0)
	_top_bar.size = Vector2(top_w, TOP_H)
	_btn_promote_top.position = Vector2(sl + 6.0 + top_w + 6.0, st + 8.0)
	_btn_promote_top.size = Vector2(clampf(mm_x - (_btn_promote_top.position.x + 6.0), 116.0, 156.0), 28.0)

	_core_action_bar.position = Vector2(sl + 6.0, st + TOP_H + 8.0)
	var action_w := maxf(213.0, _core_action_bar.get_combined_minimum_size().x)
	var mid_left := sl + 6.0 + action_w + 6.0
	var mid_right := mm_x - 6.0
	var mid_w := maxf(120.0, mid_right - mid_left)
	_msg_panel.position = Vector2(mid_left, st + TOP_H + 6.0)
	_msg_panel.size = Vector2(mid_w, 30.0)
	_touch_tool_bar.position = Vector2(sl + 6.0, st + TOP_H + 34.0)
	_touch_tool_bar.visible = PlatformUIScript.is_touch_ui()

	var recruit_x := vp.x - sr - RECRUIT_PANEL_W - 6.0
	var recruit_y := vp.y - sb - RECRUIT_PANEL_H - 4.0
	_bottom_bar.position = Vector2(recruit_x, recruit_y)
	_bottom_bar.size = Vector2(RECRUIT_PANEL_W, RECRUIT_PANEL_H)

	var queue_x := recruit_x - QUEUE_BAR_W - 6.0
	var queue_y := vp.y - sb - QUEUE_BAR_H - 4.0
	if _queue_bar != null:
		_queue_bar.position = Vector2(queue_x, queue_y)
		_queue_bar.size = Vector2(QUEUE_BAR_W, QUEUE_BAR_H)

	_order_bar.position = Vector2(sl + 6.0, vp.y - sb - 26.0)
	var left_lane_w := maxf(180.0, queue_x - sl - 12.0)
	if _story_cue_panel != null:
		var cue_w := minf(306.0, left_lane_w)
		_story_cue_panel.custom_minimum_size = Vector2(cue_w, 24.0)
		_story_cue_panel.size = Vector2(cue_w, 24.0)
		_story_cue_panel.position = Vector2(sl + 6.0, vp.y - sb - 54.0)
	if tutorial_overlay != null:
		var dock_slot := Rect2(mid_left, st + TOP_H + 40.0, mid_w, 42.0)
		tutorial_overlay.relayout(vp, safe, dock_slot)
	_tooltip_panel.position = Vector2(maxf(sl + 8.0, recruit_x - 252.0), vp.y - sb - 86.0)
	_err_lbl.size = Vector2(minf(306.0, left_lane_w), 16.0)
	_err_lbl.position = Vector2(sl + 6.0, vp.y - sb - 72.0)

	_apply_saved_panel_layouts()

	for p in _modal_panels:
		var panel: PanelContainer = p
		var pw := minf(panel.size.x, usable_w - 20.0)
		var ph := minf(panel.size.y, vp.y - st - sb - 16.0)
		panel.size = Vector2(pw, ph)
		panel.position = Vector2(sl + (usable_w - pw) * 0.5, st + (vp.y - st - sb - ph) * 0.5)

	minimap_widget.update_state(snapshot, active_route, camera_pos, zoom_level, vp)
	_refresh_action_bars()


func _refresh_action_bars() -> void:
	if not _ui_built:
		return
	var hide_bars := paused or panel_open or charter_open or guide_open or station_order_open or bool(snapshot.get("finished", false))
	_core_action_bar.visible = not hide_bars
	_order_bar.visible = not hide_bars
	_bottom_bar.visible = not hide_bars
	if _queue_bar != null:
		var q_items: Array = snapshot.get("recruit_queue", [])
		_queue_bar.visible = (not hide_bars) and (not q_items.is_empty())
	_btn_promote_top.visible = not hide_bars
	_btn_minimap_toggle.visible = not hide_bars
	minimap_widget.visible = not hide_bars and not _minimap_collapsed
	var show_touch := PlatformUIScript.is_touch_ui() and not hide_bars
	_touch_tool_bar.visible = show_touch
	var route_count: int = int(snapshot.get("routes", []).size())
	_btn_route.disabled = route_count <= 1
	var route := _active_route_data()
	_btn_route.text = "路:%s" % String(route.get("name", "切路")).left(2) if route_count > 1 else "单路"
	var charter: Dictionary = snapshot.get("charter", {})
	var slots := int(charter.get("slots", 0))
	var c_used := int(charter.get("used", 0))
	_btn_support.disabled = slots <= 0
	_btn_support.text = "援%d/%d" % [c_used, slots] if slots > 0 else "支援"
	var can_promo := bool(snapshot.get("promo_ready", false))
	_btn_guild.add_theme_stylebox_override("normal", _tab_style_active if (panel_open or can_promo) else _tab_style_normal)
	if show_touch:
		_btn_box_mode.add_theme_stylebox_override("normal", _tab_style_active if box_select_mode else _tab_style_normal)
		_btn_rally_mode.add_theme_stylebox_override("normal", _tab_style_active if rally_place_mode else _tab_style_normal)
		_btn_follow.add_theme_stylebox_override("normal", _tab_style_active if follow_mode else _tab_style_normal)


func set_paused(value: bool) -> void:
	paused = value
	if paused:
		clear_active_order()
		_reset_world_drag_state()
	_refresh_modals()


func set_pause_menu(value: bool) -> void:
	pause_menu = value
	if value:
		pause_status = ""
	if not value:
		pause_confirm = ""
		station_order_open = false
	_refresh_modals()


func set_pause_status(text: String) -> void:
	pause_status = text
	_refresh_pause()


func open_station_order() -> void:
	_ensure_ui()
	station_order_open = true
	station_order = snapshot.get("station_order", []).duplicate()
	_refresh_station()
	_refresh_modals()


func toggle_panel() -> void:
	if paused or station_order_open:
		return
	panel_open = not panel_open
	if panel_open:
		charter_open = false
		clear_active_order()
		guild_panel_opened.emit()
	company_seen = true
	_refresh_company()
	_refresh_modals()


func show_story_cue(speaker: String, text: String, duration: float = 4.2, portrait_id: String = "") -> void:
	_ensure_ui()
	if _story_cue_lbl == null or _story_cue_panel == null:
		return
	_story_cue_lbl.text = "%s：%s" % [speaker, text] if speaker != "" else text
	if _story_cue_portrait != null:
		var ptex: Texture2D = AppThemeScript.load_portrait(portrait_id) if portrait_id != "" else null
		_story_cue_portrait.texture = ptex
		_story_cue_portrait.visible = ptex != null
	_story_cue_timer = maxf(0.1, duration)
	_refresh_modals()


func clear_story_cue() -> void:
	_story_cue_timer = 0.0
	if _story_cue_portrait != null:
		_story_cue_portrait.visible = false
	if _story_cue_panel != null:
		_story_cue_panel.visible = false


func set_result_story(story_full: String) -> void:
	_result_story_full = story_full
	_result_story_expanded = false
	_refresh_result()


func toggle_charter() -> void:
	if paused or station_order_open:
		return
	panel_open = false
	charter_open = not charter_open
	if charter_open:
		clear_active_order()
	_refresh_charter()
	_refresh_modals()


func close_charter() -> void:
	charter_open = false
	_refresh_modals()


func toggle_checklist() -> void:
	checklist_open = not checklist_open
	_refresh_modals()


func toggle_guide() -> void:
	guide_open = not guide_open
	guide_page = 0
	_refresh_guide()
	_refresh_modals()


func set_guide(value: bool) -> void:
	guide_open = value
	_refresh_guide()
	_refresh_modals()


func change_guide_page(delta: int) -> void:
	guide_page = posmod(guide_page + delta, GUIDE_PAGE_COUNT)
	_refresh_guide()


func close_panel() -> void:
	panel_open = false
	_refresh_modals()


# --- refresh routines --------------------------------------------------------

func _refresh_all() -> void:
	if not _ui_built:
		return
	var hp: Array = snapshot.get("base_hp", [0, 0])
	var gold := int(snapshot.get("gold", 0))
	var stipend := float(snapshot.get("stipend", 0.0))
	var used := int(snapshot.get("pop_used", 0))
	var cap := int(snapshot.get("pop_max", 8))
	var wave_index := int(snapshot.get("wave_index", 0))
	var wave_count := int(snapshot.get("wave_count", 0))
	var next_in := float(snapshot.get("next_wave_in", 0.0))
	var rank := int(snapshot.get("rep_rank", 0))
	var max_rank := int(snapshot.get("max_rank", 3))
	var fame := int(snapshot.get("fame", 0))
	var promo_kills := int(snapshot.get("promo_kills", 0))
	var promo_cost := int(snapshot.get("promo_cost", 0))
	var target_kills := int(snapshot.get("target_kills", 0))
	var target_total := int(snapshot.get("target_total", 0))
	var mode := String(snapshot.get("mode", "defense"))
	var route := _active_route_data()
	var wave_text := ("无尽%d波 %.0fs" % [wave_index, next_in]) if mode == "endless" else ("波%d/%d %.0fs" % [wave_index, wave_count, next_in])
	var target_text := "赏%d" % target_kills if mode == "endless" else "赏%d/%d" % [target_kills, target_total]

	_gold_lbl.text = "%d (+%.1f/s)" % [gold, stipend]
	_pop_lbl.text = "%d/%d" % [used, cap]
	_hp_lbl.text = "%d/%d" % [int(hp[0]), int(snapshot.get("base_hp_max", 20))]
	_wave_stat_lbl.text = "%s · %s" % [wave_text, target_text]
	_route_stat_lbl.text = "%s(%d) ×%.1f" % [String(route.get("name", "路线")).left(2), int(route.get("used", 0)), zoom_level]

	# Direct Top-Bar Promotion Button
	if rank >= max_rank:
		_btn_promote_top.text = "声望已满 R%d" % rank
		_btn_promote_top.disabled = true
		_btn_promote_top.add_theme_stylebox_override("normal", _promo_idle_style)
	elif fame >= promo_kills and gold >= promo_cost:
		_btn_promote_top.text = "▲ 晋级 R%d (%d金) [P]" % [rank + 1, promo_cost]
		_btn_promote_top.disabled = false
		_btn_promote_top.add_theme_stylebox_override("normal", _promo_ready_style)
	elif fame >= promo_kills:
		_btn_promote_top.text = "晋级 R%d 差%d金" % [rank + 1, promo_cost - gold]
		_btn_promote_top.disabled = true
		_btn_promote_top.add_theme_stylebox_override("normal", _promo_warn_style)
	else:
		_btn_promote_top.text = "声望 R%d · 功勋 %d/%d" % [rank, fame, promo_kills]
		_btn_promote_top.disabled = true
		_btn_promote_top.add_theme_stylebox_override("normal", _promo_idle_style)

	var msg_txt := UIText.format_sim_code(String(snapshot.get("message_code", "")), snapshot.get("message_args", []), String(snapshot.get("message", "")))
	if msg_txt.length() > 45:
		msg_txt = msg_txt.left(44) + "…"
	_msg_lbl.text = msg_txt
	_msg_panel.visible = msg_txt != "" and not paused and not panel_open and not charter_open and not guide_open and not bool(snapshot.get("finished", false))
	_err_lbl.text = UIText.format_sim_code(String(snapshot.get("error_code", "")), snapshot.get("error_args", []), String(snapshot.get("error", "")))

	var preview: Dictionary = snapshot.get("next_wave_preview", {})
	if preview.is_empty():
		_wave_lbl.text = "下一波：等待中" if mode == "endless" else "全部波次已出兵"
	else:
		var lines: Array = ["下波 %.0f秒" % float(snapshot.get("next_wave_in", 0.0))]
		for r in preview.get("routes", []):
			var parts: Array = []
			for u in r.get("units", []):
				parts.append("%s×%d" % [_unit_name(String(u.get("id", ""))), int(u.get("count", 1))])
			lines.append("%s：%s" % [String(r.get("name", "")), " ".join(PackedStringArray(parts))])
		_wave_lbl.text = "\n".join(PackedStringArray(lines))

	minimap_widget.update_state(snapshot, active_route, camera_pos, zoom_level, PlatformUIScript.viewport_size(self))
	_refresh_action_bars()
	_refresh_orders()
	_refresh_cards(gold, used, cap)
	_refresh_recruit_queue()
	_refresh_selection()
	_refresh_tooltip()
	if panel_open:
		_refresh_company()
	if charter_open:
		_refresh_charter()
	if pause_menu:
		_refresh_pause()
	if station_order_open:
		_refresh_station()
	if guide_open:
		_refresh_guide()
	if bool(snapshot.get("finished", false)):
		_refresh_result()
	_refresh_modals()


func _refresh_orders() -> void:
	if not _ui_built:
		return
	var orders: Array = snapshot.get("orders", [])
	for i in range(order_buttons.size()):
		var btn: Button = order_buttons[i]
		if i >= orders.size():
			btn.visible = false
			continue
		var od: Dictionary = orders[i]
		var oid := String(od.get("id", ""))
		var unlocked := bool(od.get("unlocked", false))
		var cd := float(od.get("cooldown", 0.0))
		var cost := int(od.get("cost", 0))
		var can_afford := bool(od.get("can_afford", false))
		var short_name := String(ORDER_SHORT_NAMES.get(oid, od.get("name_cn", oid)))
		var hk: String = ORDER_HOTKEYS[i] if i < ORDER_HOTKEYS.size() else ""
		var label_txt := ""
		if not unlocked:
			label_txt = "[%s]%s R%d" % [hk, short_name, int(od.get("rank_gate", 1))]
		elif cd > 0.0:
			label_txt = "[%s]%s %.0fs" % [hk, short_name, ceilf(cd)]
		else:
			label_txt = "[%s]%s %d金" % [hk, short_name, cost]
		btn.set_meta("order_id", oid)
		btn.visible = true
		btn.text = label_txt
		btn.disabled = not unlocked or cd > 0.0 or (not can_afford and active_order_id != oid)
		btn.add_theme_stylebox_override("normal", _tab_style_active if active_order_id == oid else _tab_style_normal)


static func sort_catalog(catalog: Array, mode: String) -> Array:
	var indexed: Array = []
	for i in range(catalog.size()):
		indexed.append({"idx": i, "item": catalog[i]})
	indexed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ca: Dictionary = a["item"]
		var cb: Dictionary = b["item"]
		var ia := int(a["idx"])
		var ib := int(b["idx"])
		match mode:
			"armor":
				var aa := int(ARMOR_SORT_ORDER.get(String(ca.get("armor_type", "")), 9))
				var ab := int(ARMOR_SORT_ORDER.get(String(cb.get("armor_type", "")), 9))
				if aa != ab:
					return aa < ab
				var ac := int(ca.get("cost", 0))
				var bc := int(cb.get("cost", 0))
				return ia < ib if ac == bc else ac < bc
			"attack":
				var ka := int(ATTACK_SORT_ORDER.get(String(ca.get("attack_type", "")), 9))
				var kb := int(ATTACK_SORT_ORDER.get(String(cb.get("attack_type", "")), 9))
				if ka != kb:
					return ka < kb
				var ac2 := int(ca.get("cost", 0))
				var bc2 := int(cb.get("cost", 0))
				return ia < ib if ac2 == bc2 else ac2 < bc2
			"cost":
				var ac3 := int(ca.get("cost", 0))
				var bc3 := int(cb.get("cost", 0))
				return ia < ib if ac3 == bc3 else ac3 < bc3
			_:
				var ga := int(GUILD_SORT_ORDER.get(String(ca.get("guild", "")), 9))
				var gb := int(GUILD_SORT_ORDER.get(String(cb.get("guild", "")), 9))
				if ga != gb:
					return ga < gb
				var ta := int(ca.get("tier", 0))
				var tb := int(cb.get("tier", 0))
				return ia < ib if ta == tb else ta < tb
	)
	var out: Array = []
	for entry in indexed:
		out.append(entry["item"])
	return out


static func pull_up_count_from_dy(dy: float) -> int:
	if dy < 16.0:
		return 0
	if dy < 34.0:
		return 1
	if dy < 52.0:
		return 2
	if dy < 70.0:
		return 3
	if dy < 88.0:
		return 4
	return 5


func displayed_catalog() -> Array:
	var sorted := sort_catalog(snapshot.get("catalog", []), _recruit_sort_mode)
	if sorted.size() > 8:
		return sorted.slice(0, 8)
	return sorted


func get_recruit_sort_mode() -> String:
	return _recruit_sort_mode


func cycle_recruit_sort_mode() -> void:
	var cur := RECRUIT_SORT_MODES.find(_recruit_sort_mode)
	var next_mode: String = RECRUIT_SORT_MODES[(cur + 1) % RECRUIT_SORT_MODES.size()]
	_recruit_sort_mode = next_mode
	var svc := _settings_svc()
	if svc != null:
		svc.set_recruit_sort_mode(next_mode)
	_refresh_cards(int(snapshot.get("gold", 0)), int(snapshot.get("pop_used", 0)), int(snapshot.get("pop_max", 8)))
	_refresh_tooltip()


func _refresh_cards(gold: int, used: int, cap: int) -> void:
	if _btn_recruit_sort != null:
		_btn_recruit_sort.text = "排:%s ▲" % String(RECRUIT_SORT_LABELS.get(_recruit_sort_mode, "协会"))
	var catalog := displayed_catalog()
	var route := _active_route_data()
	var cd_map: Dictionary = snapshot.get("cooldowns", {}).get(String(route.get("id", "")), {})
	var q_counts: Dictionary = {}
	for qitem in snapshot.get("recruit_queue", []):
		var qdef := String(qitem.get("def_id", ""))
		q_counts[qdef] = int(q_counts.get(qdef, 0)) + 1
	for i in range(card_buttons.size()):
		var btn: Button = card_buttons[i]
		var ov: Dictionary = _card_overlays[i]
		if i >= catalog.size():
			btn.visible = false
			continue
		btn.visible = true
		var card: Dictionary = catalog[i]
		var uid := String(card.get("id", ""))
		var unlocked := bool(card.get("unlocked", false))
		var cost := int(card.get("cost", 0))
		var pop := int(card.get("pop", 1))
		var cd := float(cd_map.get(uid, 0.0))
		var can_afford := unlocked and gold >= cost and used + pop <= cap and cd <= 0.0
		var q_n := int(q_counts.get(uid, 0))
		btn.icon = UnitViewScript.make_unit_icon(uid)
		btn.text = ""
		btn.tooltip_text = "%s (%d金/%d人)" % [String(card.get("name", uid)), cost, pop]
		btn.add_theme_stylebox_override("normal", _card_style_normal if can_afford else _card_style_locked)
		btn.modulate = Color.WHITE
		var q_lbl: Label = ov["q"]
		q_lbl.visible = q_n > 0
		q_lbl.text = "×%d" % q_n
		var cost_lbl: Label = ov["cost"]
		if unlocked:
			cost_lbl.text = str(cost)
			cost_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD if gold >= cost else AppThemeScript.TEXT_RED)
		else:
			var req := String(card.get("requirement", "")).strip_edges()
			cost_lbl.text = "锁" if req == "" or req.contains("未开放") else "建交" if req.contains("建交") else "R" + req.right(1)
			cost_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
		var shade: ColorRect = ov["shade"]
		var cd_lbl: Label = ov["cd"]
		shade.visible = (not unlocked) or cd > 0.0
		cd_lbl.visible = cd > 0.0
		if cd > 0.0:
			cd_lbl.text = "%.1f" % cd


func _refresh_recruit_queue() -> void:
	if _queue_bar == null:
		return
	var hide_bars := paused or panel_open or charter_open or guide_open or station_order_open or bool(snapshot.get("finished", false))
	var q_items: Array = snapshot.get("recruit_queue", [])
	if hide_bars or q_items.is_empty():
		_queue_bar.visible = false
		return
	_queue_bar.visible = true
	var st: Dictionary = snapshot.get("recruit_queue_status", {})
	var max_n := int(st.get("max", 8))
	var status_txt := ""
	match String(st.get("status", "ready")):
		"cooldown":
			status_txt = "CD %.1fs" % float(st.get("wait_sec", 0.0))
		"gold":
			status_txt = "差%d金" % int(st.get("need_gold", 0))
		"pop":
			status_txt = "缺%d人口" % int(st.get("need_pop", 0))
		"locked":
			status_txt = "待解锁"
		_:
			status_txt = "出兵中"
	_queue_status_lbl.text = "队%d/%d · %s" % [q_items.size(), max_n, status_txt]
	for i in range(_queue_icon_buttons.size()):
		var qbtn: Button = _queue_icon_buttons[i]
		if i >= q_items.size():
			qbtn.visible = false
			continue
		var item: Dictionary = q_items[i]
		var def_id := String(item.get("def_id", ""))
		qbtn.visible = true
		qbtn.icon = UnitViewScript.make_unit_icon(def_id)
		qbtn.tooltip_text = "%s (%d金) · 点击撤销" % [String(item.get("name", def_id)), int(item.get("cost", 0))]
	var extra := q_items.size() - _queue_icon_buttons.size()
	_queue_more_lbl.visible = extra > 0
	if extra > 0:
		_queue_more_lbl.text = "+%d" % extra


func _on_card_gui_input(idx: int, ev: InputEvent) -> void:
	if paused or panel_open or charter_open or guide_open or station_order_open or bool(snapshot.get("finished", false)):
		return
	var shown := displayed_catalog()
	if idx < 0 or idx >= shown.size():
		return
	var card: Dictionary = shown[idx]
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.device == InputEvent.DEVICE_ID_EMULATION or mb.button_index != MOUSE_BUTTON_LEFT:
			return
		if mb.pressed:
			_begin_card_press(idx, card, mb.global_position, mb.shift_pressed, -1)
		else:
			_end_card_press(idx, mb.global_position)
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if mm.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if _card_down_idx == idx and _card_active_touch_id == -1:
			_update_card_drag(idx, card, mm.global_position)
	elif ev is InputEventScreenTouch:
		var st := ev as InputEventScreenTouch
		var gpos := st.position
		if idx < card_buttons.size():
			gpos = (card_buttons[idx] as Button).get_global_position() + st.position
		if st.pressed:
			_begin_card_press(idx, card, gpos, false, st.index)
		elif st.index == _card_active_touch_id:
			_end_card_press(idx, gpos)
	elif ev is InputEventScreenDrag:
		var sd := ev as InputEventScreenDrag
		if _card_down_idx == idx and sd.index == _card_active_touch_id:
			var gpos := sd.position
			if idx < card_buttons.size():
				gpos = (card_buttons[idx] as Button).get_global_position() + sd.position
			_update_card_drag(idx, card, gpos)


func _begin_card_press(idx: int, card: Dictionary, global_pos: Vector2, shift: bool, touch_id: int) -> void:
	_card_down_idx = idx
	_card_down_elapsed = 0.0
	_card_long_shown = false
	_card_down_pos = global_pos
	_card_down_def_id = String(card.get("id", ""))
	_card_down_shift = shift
	_card_pull_active = false
	_card_pull_count = 0
	_card_suppress_pressed = false
	_card_active_touch_id = touch_id


func _update_card_drag(idx: int, card: Dictionary, global_pos: Vector2) -> void:
	if _card_long_shown:
		return
	var dy := _card_down_pos.y - global_pos.y
	if not _card_pull_active:
		if absf(global_pos.x - _card_down_pos.x) > CARD_PULL_DEADZONE or dy > 16.0:
			_card_down_elapsed = 0.0
		if dy >= 16.0:
			_card_pull_active = true
			hover_card = -1
			_refresh_tooltip()
	if _card_pull_active:
		_card_pull_count = pull_up_count_from_dy(dy)
		_refresh_pull_preview(idx, card)


func _end_card_press(idx: int, global_pos: Vector2) -> void:
	if _card_down_idx != idx:
		return
	var was_pull := _card_pull_active
	var was_long := _card_long_shown
	var pull_n := _card_pull_count
	var def_id := _card_down_def_id
	if was_pull:
		pull_n = pull_up_count_from_dy(_card_down_pos.y - global_pos.y)
		_card_suppress_pressed = true
		if pull_n > 0 and def_id != "":
			spawn_batch_requested.emit(def_id, pull_n)
			PlatformUIScript.haptic(20)
	elif was_long:
		_card_suppress_pressed = true
		hover_card = -1
		_refresh_tooltip()
	_hide_pull_preview()
	_card_down_idx = -1
	_card_active_touch_id = -1
	_card_pull_active = false
	_card_pull_count = 0
	_card_long_shown = false


func _refresh_pull_preview(idx: int, card: Dictionary) -> void:
	if _pull_preview_panel == null or _pull_preview_lbl == null:
		return
	_pull_preview_panel.visible = true
	var btn: Button = card_buttons[idx]
	var bpos := btn.get_global_position()
	var name_txt := String(card.get("name", ""))
	if _card_pull_count <= 0:
		_pull_preview_lbl.text = "%s\n拖回取消" % name_txt
	else:
		var tot_gold := int(card.get("cost", 0)) * _card_pull_count
		var tot_pop := int(card.get("pop", 1)) * _card_pull_count
		var rungs := ""
		for r in range(5, 0, -1):
			rungs += ("▸ ×%d\n" % r) if r == _card_pull_count else ("  ×%d\n" % r)
		_pull_preview_lbl.text = "%s\n%s%d金/%d人" % [name_txt, rungs, tot_gold, tot_pop]
	var psize := _pull_preview_panel.get_combined_minimum_size()
	_pull_preview_panel.size = psize
	_pull_preview_panel.position = Vector2(
		clampf(bpos.x + (btn.size.x - psize.x) * 0.5, 4.0, PlatformUIScript.viewport_size(self).x - psize.x - 4.0),
		maxf(4.0, bpos.y - psize.y - 6.0)
	)


func _hide_pull_preview() -> void:
	if _pull_preview_panel != null:
		_pull_preview_panel.visible = false


func _refresh_tooltip() -> void:
	var catalog := displayed_catalog()
	var show_tip := hover_card >= 0 and hover_card < catalog.size() and not _card_pull_active and not panel_open and not charter_open and not guide_open and not paused and not bool(snapshot.get("finished", false))
	_tooltip_panel.visible = show_tip
	if not show_tip:
		return
	var c: Dictionary = catalog[hover_card]
	_tooltip_lbl.text = "%s (%s)  HP %.0f  DPS %.1f  射程 %.0f\n攻：%s · 甲：%s · 利：%s\n被动：%s — %s" % [
		String(c.get("name", "")), String(c.get("guild_name", "")),
		float(c.get("hp", 0.0)), float(c.get("dps", 0.0)), float(c.get("range", 0.0)),
		UIText.attack_label(String(c.get("attack_type", ""))), UIText.armor_label(String(c.get("armor_type", ""))),
		UIText.join_armor(c.get("good_vs", [])),
		UIText.passive_name(String(c.get("passive", ""))), UIText.passive_desc(String(c.get("passive", "")))
	]


func _refresh_company() -> void:
	var guilds: Array = snapshot.get("guilds", [])
	while _guild_row_containers.size() < guilds.size():
		var row_box := VBoxContainer.new()
		row_box.add_theme_constant_override("separation", 2)
		var new_btn := Button.new()
		new_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		new_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		new_btn.custom_minimum_size = Vector2(0.0, 34.0)
		new_btn.add_theme_font_size_override("font_size", 8)
		new_btn.pressed.connect(func() -> void:
			var id_val := String(new_btn.get_meta("guild_id", ""))
			if id_val != "":
				guild_action_requested.emit(id_val)
		)
		row_box.add_child(new_btn)

		var f_btn := Button.new()
		f_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		f_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		f_btn.custom_minimum_size = Vector2(0.0, 22.0)
		f_btn.add_theme_font_size_override("font_size", 8)
		f_btn.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
		AppThemeScript.apply_btn_icon(f_btn, AppThemeScript.ICON_FORGE, 12)
		f_btn.pressed.connect(func() -> void:
			var id_val := String(f_btn.get_meta("guild_id", ""))
			if id_val != "":
				forge_requested.emit(id_val)
		)
		row_box.add_child(f_btn)

		_company_guilds_box.add_child(row_box)
		_guild_row_containers.append(row_box)
		guild_buttons.append(new_btn)
		forge_buttons.append(f_btn)

	for i in range(guild_buttons.size()):
		var row_box: VBoxContainer = _guild_row_containers[i]
		var btn: Button = guild_buttons[i]
		var f_btn: Button = forge_buttons[i]
		if i >= guilds.size():
			row_box.visible = false
			continue
		var g: Dictionary = guilds[i]
		var gid := String(g.get("id", ""))
		var tier := int(g.get("tier", -1))
		var max_t := int(g.get("max_tier", 3))
		var cost := int(g.get("next_cost", 0))
		var gate := int(g.get("rank_gate", 0))
		var state_txt := "已满级" if tier >= max_t else ("升级 %d金 (需R%d +%d人)" % [cost, gate, int(g.get("next_cap", 0))])
		var text_val := "%s  T%d/%d  人情 Lv.%d (%d)  ·  %s" % [
			String(g.get("name", gid)), maxi(0, tier), max_t, int(g.get("favor_level", 0)), int(g.get("favor", 0)),
			state_txt
		]
		btn.set_meta("guild_id", gid)
		row_box.visible = true
		if btn.text != text_val:
			btn.text = text_val

		var forge_name := String(g.get("forge_name_cn", "军械锻造"))
		var flv := int(g.get("forge_level", 0))
		var fmax := int(g.get("forge_max", 3))
		var fgate := int(g.get("forge_rank_gate", 2))
		var f_unlocked := bool(g.get("forge_unlocked", false))
		var f_can := bool(g.get("forge_can_afford", false))
		var f_txt := ""
		if flv >= fmax:
			f_txt = "%s Lv.%d/%d · 已满级" % [forge_name, flv, fmax]
		elif tier < 0:
			f_txt = "%s Lv.%d/%d · 需先建交" % [forge_name, flv, fmax]
		elif not f_unlocked:
			f_txt = "%s Lv.%d/%d · 需声望 R%d" % [forge_name, flv, fmax, fgate]
		else:
			f_txt = "%s Lv.%d/%d · %d金 (%s)" % [forge_name, flv, fmax, int(g.get("forge_next_cost", 0)), String(g.get("forge_next_text", ""))]
		f_btn.set_meta("guild_id", gid)
		if f_btn.text != f_txt:
			f_btn.text = f_txt
		f_btn.disabled = flv >= fmax or not f_unlocked or not f_can

	var rank := int(snapshot.get("rep_rank", 0))
	var max_rank := int(snapshot.get("max_rank", 3))
	var promo_txt := "声望已满" if rank >= max_rank else "晋级 R%d %d金 (功勋%d)" % [rank + 1, int(snapshot.get("promo_cost", 0)), int(snapshot.get("promo_kills", 0))]
	if promote_btn.text != promo_txt:
		promote_btn.text = promo_txt


func _refresh_charter() -> void:
	var charter: Dictionary = snapshot.get("charter", {})
	var hdr_txt := "%s  R%d · 支援位 %d/%d" % [String(charter.get("patron_name", "无")), int(charter.get("rank", 0)), int(charter.get("used", 0)), int(charter.get("slots", 0))]
	if _charter_hdr_lbl.text != hdr_txt:
		_charter_hdr_lbl.text = hdr_txt
	var units: Array = charter.get("units", [])
	while _charter_buttons.size() < units.size():
		var new_btn := Button.new()
		new_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		new_btn.pressed.connect(func() -> void:
			var id_val := String(new_btn.get_meta("unit_id", ""))
			if id_val != "":
				charter_requested.emit(id_val)
		)
		_charter_box.add_child(new_btn)
		_charter_buttons.append(new_btn)
	for i in range(_charter_buttons.size()):
		var btn: Button = _charter_buttons[i]
		if i >= units.size():
			btn.visible = false
			continue
		var unit: Dictionary = units[i]
		var uid := String(unit.get("id", ""))
		var txt := "%s  %d金/%d人  (%d/%d)" % [String(unit.get("name", uid)), int(unit.get("cost", 0)), int(unit.get("pop", 1)), int(unit.get("used", 0)), int(unit.get("max", 1))]
		var is_disabled := not bool(unit.get("unlocked", false)) or int(unit.get("used", 0)) >= int(unit.get("max", 1))
		btn.set_meta("unit_id", uid)
		btn.visible = true
		if btn.text != txt:
			btn.text = txt
		if btn.disabled != is_disabled:
			btn.disabled = is_disabled


func _refresh_dismiss_button() -> void:
	if _btn_dismiss == null:
		return
	var units := _selected_units()
	if units.is_empty():
		_btn_dismiss.text = "遣散"
		_btn_dismiss.disabled = true
		return
	_btn_dismiss.disabled = false
	if _dismiss_confirm_until > _hud_clock:
		_btn_dismiss.text = "确认遣散?"
		return
	var refund := 0
	for u in units:
		refund += int(u.get("dismiss_refund", 0))
	_btn_dismiss.text = ("遣散+%d" % refund) if refund > 0 else "遣散(0)"


func _refresh_selection() -> void:
	if not _ui_built:
		return
	var units := _selected_units()
	var title_txt := ""
	if units.size() == 1:
		var u: Dictionary = units[0]
		title_txt = "%s %.0f/%.0f · %s" % [String(u.get("name", "")), float(u.get("hp", 0.0)), float(u.get("max_hp", 1.0)), String(u.get("terrain_name", ""))]
	else:
		var mode := "自动" if String(snapshot.get("formation_mode", "auto")) == "auto" else "自定义"
		title_txt = "已选 %d 人 · %s" % [units.size(), mode]
	if _selection_title.text != title_txt:
		_selection_title.text = title_txt
	if _last_selection_tab != selection_tab:
		_last_selection_tab = selection_tab
		for i in range(selection_tab_buttons.size()):
			var tb: Button = selection_tab_buttons[i]
			tb.add_theme_stylebox_override("normal", _tab_style_active if i == selection_tab else _tab_style_normal)
	var groups := selection_groups(selection_tab)
	var visible_count := mini(groups.size(), 5)
	while _selection_row_pool.size() < visible_count:
		var new_btn := Button.new()
		new_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		new_btn.custom_minimum_size = Vector2(0.0, 18.0)
		new_btn.add_theme_font_size_override("font_size", 8)
		new_btn.pressed.connect(func() -> void:
			var ids_val: Variant = new_btn.get_meta("ids", [])
			if ids_val is Array:
				selection_changed.emit((ids_val as Array).duplicate())
		)
		_selection_groups_box.add_child(new_btn)
		_selection_row_pool.append(new_btn)
	selection_row_buttons.clear()
	for i in range(_selection_row_pool.size()):
		var btn: Button = _selection_row_pool[i]
		if i >= visible_count:
			btn.visible = false
			continue
		var grp: Dictionary = groups[i]
		var ids: Array = grp["ids"].duplicate()
		var txt := "%s ×%d  (%.0f/%.0f)" % [String(grp["label"]), int(grp["count"]), float(grp["hp"]), float(grp["max_hp"])]
		btn.set_meta("ids", ids)
		btn.visible = true
		if btn.text != txt:
			btn.text = txt
		selection_row_buttons.append(btn)
	_refresh_dismiss_button()


func _refresh_pause() -> void:
	_pause_status_lbl.text = pause_status
	_pause_confirm_box.visible = pause_confirm != ""
	if pause_confirm != "":
		_pause_confirm_lbl.text = "确认%s？" % ("重开本局" if pause_confirm == "restart" else "返回委托板")


func _refresh_station() -> void:
	var lookup := _catalog_lookup()
	var count := mini(station_order.size(), 8)
	while _station_rows.size() < count:
		var row := HBoxContainer.new()
		var lbl := Label.new()
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var up := Button.new()
		up.text = "↑"
		up.custom_minimum_size = Vector2(22.0, 18.0)
		up.pressed.connect(func() -> void: _move_station(int(up.get_meta("idx", 0)), -1))
		row.add_child(up)
		var dn := Button.new()
		dn.text = "↓"
		dn.custom_minimum_size = Vector2(22.0, 18.0)
		dn.pressed.connect(func() -> void: _move_station(int(dn.get_meta("idx", 0)), 1))
		row.add_child(dn)
		_station_box.add_child(row)
		_station_rows.append({"row": row, "lbl": lbl, "up": up, "dn": dn})
	station_up_buttons.clear()
	station_down_buttons.clear()
	for i in range(_station_rows.size()):
		var entry: Dictionary = _station_rows[i]
		var row: HBoxContainer = entry["row"]
		if i >= count:
			row.visible = false
			continue
		row.visible = true
		var lbl: Label = entry["lbl"]
		var txt := "%d  %s" % [i + 1, String(lookup.get(String(station_order[i]), station_order[i]))]
		if lbl.text != txt:
			lbl.text = txt
		var up: Button = entry["up"]
		var dn: Button = entry["dn"]
		up.set_meta("idx", i)
		dn.set_meta("idx", i)
		station_up_buttons.append(up)
		station_down_buttons.append(dn)


func _move_station(index: int, delta: int) -> void:
	var other := index + delta
	if other < 0 or other >= station_order.size():
		return
	var tmp: Variant = station_order[index]
	station_order[index] = station_order[other]
	station_order[other] = tmp
	station_order_changed.emit(station_order.duplicate())
	_refresh_station()


func _refresh_guide() -> void:
	if guide_page == 0:
		if PlatformUIScript.is_touch_ui():
			_guide_lbl.text = "【触控操作】(1/2)\n单指拖动：平移地图  双指捏合：缩放视野\n点己方单位：选中；再点已选单位：快选周边小队\n选中后点地面：移动（边走边打）  长按地面：设集结点\n左侧按钮：框选模式 / 集结模式 / 跟随 / 回基地\n长按底部招募卡：查看兵种详情  顶部按钮：暂停 / 晋级 / 协会 / 支援"
		else:
			_guide_lbl.text = "【操作与编队】(1/2)\n1-8：当前出生口招募；Alt+1-8：下一出生口招募\nQ/E：切换出生口  左键/拖框：选择  Shift：加选\n右键拖动：平移地图  右键短按：移动  Shift+右键：设集结点\nZ/X/C/V：战术令  P：快捷晋级  Del：遣散  H：驻守  R：归线\nB：协会/锻造  T：派系支援  Space/Esc：暂停菜单"
	else:
		_guide_lbl.text = "【地形与克制】(2/2)\n草丛：停驻1秒隐蔽，首击伏击 ×1.35\n沼泽：移速 ×0.65，寻路自动偏好绕行\n高地：打非高地伤害 ×1.10\n自动编队：前排重甲/近战，后排按射程排序\n密林/水域/岩壁不可通行，窄桥自动收为纵队"


func _refresh_result() -> void:
	if not _ui_built:
		return
	var winner := int(snapshot.get("winner", -1))
	var stars := int(snapshot.get("stars", 0))
	_result_title_lbl.text = ("胜利  " + "★".repeat(stars) + "☆".repeat(maxi(0, 3 - stars))) if winner == 0 else "失守"
	var stats: Dictionary = snapshot.get("result_stats", {})
	var lines := [
		"击杀：%d  战损：%d  悬赏：%d/%d" % [int(snapshot.get("kills", 0)), int(stats.get("units_lost", 0)), int(snapshot.get("target_kills", 0)), int(snapshot.get("target_total", 0))],
		"余金：%d  招募：%d 人  锻造：%d  战术令：%d" % [int(snapshot.get("gold", 0)), int(stats.get("units_recruited", 0)), int(stats.get("gold_spent_forge", 0)), int(stats.get("gold_spent_orders", 0))],
	]
	if faction_text != "":
		lines.append(faction_text)
	_result_body_lbl.text = "\n".join(PackedStringArray(lines))
	if _result_story_box != null and _result_story_lbl != null:
		var show_story := winner == 0 and _result_story_full != ""
		_result_story_box.visible = show_story
		if show_story:
			var can_toggle := _result_story_full.length() > 58
			if _result_story_toggle_btn != null:
				_result_story_toggle_btn.visible = can_toggle
				_result_story_toggle_btn.text = "收起卷宗" if _result_story_expanded else "展开完整卷宗"
			if _result_story_expanded or not can_toggle:
				_result_story_lbl.text = _result_story_full
			else:
				_result_story_lbl.text = _result_story_full.left(57) + "…"


func _refresh_modals() -> void:
	if not _ui_built:
		return
	var fin := bool(snapshot.get("finished", false))
	if paused or panel_open or charter_open or guide_open or station_order_open or fin:
		_reset_world_drag_state()
	_company_modal.visible = panel_open
	_charter_modal.visible = charter_open
	_pause_modal.visible = paused and pause_menu and not station_order_open
	_station_modal.visible = station_order_open
	_guide_modal.visible = guide_open
	_result_modal.visible = fin
	_wave_panel.visible = not paused and not panel_open and not charter_open and not guide_open and not fin
	_checklist_panel.visible = checklist_open and not panel_open and not charter_open and not guide_open and not fin and not paused
	_selection_panel.visible = _selection_visible()
	var suppress_overlays := paused or panel_open or charter_open or guide_open or station_order_open or fin
	if tutorial_overlay != null:
		tutorial_overlay.set_suppressed(suppress_overlays)
	if _story_cue_panel != null:
		_story_cue_panel.visible = (not suppress_overlays) and _story_cue_timer > 0.0
	_refresh_action_bars()


func _reset_world_drag_state() -> void:
	_drag_active = false
	_rmb_pressed = false
	_rmb_dragging = false
	_touches.clear()
	_touch_primary_id = -1
	_touch_dragging = false
	_touch_box_dragging = false
	_touch_long_fired = false
	_pinch_active = false
	_card_down_idx = -1
	_card_active_touch_id = -1
	_card_pull_active = false
	_card_pull_count = 0
	_card_long_shown = false
	_card_suppress_pressed = false
	_hide_pull_preview()


# --- selection & world input -------------------------------------------------

func _selected_units() -> Array:
	var result: Array = []
	for u in snapshot.get("units", []):
		if int(u.get("team", 1)) == 0 and selected_ids.has(int(u.get("id", -1))):
			result.append(u)
	return result


func selection_groups(tab_index: int = -1) -> Array:
	var tab := selection_tab if tab_index < 0 else tab_index
	var groups := {}
	for unit in _selected_units():
		var key := ""
		var label := ""
		match tab:
			0:
				key = String(unit.get("guild", ""))
				label = String(unit.get("guild_name", key))
				if label == "":
					label = "无协会"
			1:
				key = String(unit.get("attack_type", ""))
				label = UIText.attack_label(key)
			2:
				key = String(unit.get("armor_type", ""))
				label = UIText.armor_label(key)
			_:
				key = String(unit.get("def_id", ""))
				label = String(unit.get("name", key))
		if not groups.has(key):
			groups[key] = {"key": key, "label": label, "count": 0, "hp": 0.0, "max_hp": 0.0, "ids": []}
		var grp: Dictionary = groups[key]
		grp["count"] = int(grp["count"]) + 1
		grp["hp"] = float(grp["hp"]) + float(unit.get("hp", 0.0))
		grp["max_hp"] = float(grp["max_hp"]) + float(unit.get("max_hp", 0.0))
		grp["ids"].append(int(unit.get("id", -1)))
	var result: Array = groups.values()
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["count"]) == int(b["count"]):
			return String(a["label"]) < String(b["label"])
		return int(a["count"]) > int(b["count"])
	)
	return result


func _selection_visible() -> bool:
	return not selected_ids.is_empty() and not panel_open and not charter_open and not guide_open and not bool(snapshot.get("finished", false)) and not paused


func _catalog_lookup() -> Dictionary:
	var result := {}
	for card in snapshot.get("catalog", []):
		result[String(card.get("id", ""))] = String(card.get("name", ""))
	return result


func _active_route_data() -> Dictionary:
	var routes: Array = snapshot.get("routes", [])
	return routes[active_route] if (active_route >= 0 and active_route < routes.size()) else {}


func _unit_name(def_id: String) -> String:
	for card in snapshot.get("catalog", []):
		if String(card.get("id", "")) == def_id:
			return String(card.get("name", def_id))
	return def_id


func _minimap_point(world_pos_value: Variant, world_w: float, world_h: float) -> Vector2:
	_ensure_ui()
	return minimap_widget.position + minimap_widget.world_to_local(world_pos_value, world_w, world_h)


func _minimap_world(global_pos: Vector2, world_w: float, world_h: float) -> Vector2:
	_ensure_ui()
	return minimap_widget.local_to_world(global_pos - minimap_widget.position, world_w, world_h)


func _on_world_gui_input(event: InputEvent) -> void:
	if paused or panel_open or charter_open or guide_open or station_order_open or bool(snapshot.get("finished", false)):
		return
	if event is InputEventScreenTouch:
		_handle_screen_touch(event as InputEventScreenTouch)
		accept_event()
		return
	if event is InputEventScreenDrag:
		_handle_screen_drag(event as InputEventScreenDrag)
		accept_event()
		return
	if event is InputEventMouseButton or event is InputEventMouseMotion:
		if event.device == InputEvent.DEVICE_ID_EMULATION:
			return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_requested.emit(0.1)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_requested.emit(-0.1)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				_drag_active = true
				drag_started.emit(event.position)
			elif _drag_active:
				_drag_active = false
				drag_finished.emit(event.position, event.shift_pressed)
			accept_event()
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				_rmb_pressed = true
				_rmb_dragging = false
				_rmb_press_pos = event.position
				_rmb_last_pos = event.position
				_rmb_shift = event.shift_pressed
				accept_event()
			elif _rmb_pressed:
				var was_dragging := _rmb_dragging
				var shift := _rmb_shift
				_rmb_pressed = false
				_rmb_dragging = false
				if not was_dragging:
					world_right_click.emit(event.position, shift)
				accept_event()
	elif event is InputEventMouseMotion:
		if _rmb_pressed:
			if not _rmb_dragging and event.position.distance_to(_rmb_press_pos) >= RMB_DRAG_THRESHOLD:
				_rmb_dragging = true
			if _rmb_dragging:
				var delta: Vector2 = event.position - _rmb_last_pos
				_rmb_last_pos = event.position
				world_pan_dragged.emit(delta)
			accept_event()
		elif _drag_active:
			drag_updated.emit(event.position)
			accept_event()


func _handle_screen_touch(ev: InputEventScreenTouch) -> void:
	if ev.pressed:
		_touches[ev.index] = ev.position
		if _touches.size() == 1:
			_touch_primary_id = ev.index
			_touch_press_pos = ev.position
			_touch_last_pos = ev.position
			_touch_press_elapsed = 0.0
			_touch_dragging = false
			_touch_box_dragging = false
			_touch_long_fired = false
			_pinch_active = false
		elif _touches.size() == 2:
			_start_pinch()
	else:
		var was_primary := ev.index == _touch_primary_id
		var was_box := _touch_box_dragging
		var was_drag := _touch_dragging
		var was_long := _touch_long_fired
		var was_pinch := _pinch_active
		_touches.erase(ev.index)
		if _pinch_active:
			if _touches.size() < 2:
				_pinch_active = false
				if _touches.size() == 1:
					var remaining_id: int = int(_touches.keys()[0])
					_touch_primary_id = remaining_id
					_touch_press_pos = _touches[remaining_id]
					_touch_last_pos = _touches[remaining_id]
					_touch_dragging = true
					_touch_long_fired = true
			return
		if was_primary and not was_pinch:
			if rally_place_mode:
				rally_place_mode = false
				world_right_click.emit(ev.position, true)
				PlatformUIScript.haptic(25)
				_refresh_action_bars()
			elif was_box:
				drag_finished.emit(ev.position, false)
				box_select_mode = false
				_refresh_action_bars()
			elif not was_drag and not was_long:
				world_touch_tap.emit(ev.position)
			_touch_primary_id = -1
			_touch_dragging = false
			_touch_box_dragging = false
			_touch_long_fired = false


func _handle_screen_drag(ev: InputEventScreenDrag) -> void:
	if not _touches.has(ev.index):
		return
	_touches[ev.index] = ev.position
	if _touches.size() >= 2:
		if not _pinch_active:
			_start_pinch()
		var keys := _touches.keys()
		var p0: Vector2 = _touches[keys[0]]
		var p1: Vector2 = _touches[keys[1]]
		var mid := (p0 + p1) * 0.5
		var dist := maxf(10.0, p0.distance_to(p1))
		if _pinch_start_dist > 10.0:
			var target_zoom := _pinch_start_zoom * (dist / _pinch_start_dist)
			pinch_zoom_requested.emit(target_zoom)
		var mid_delta := mid - _pinch_last_mid
		_pinch_last_mid = mid
		if mid_delta.length() > 0.5:
			world_pan_dragged.emit(mid_delta)
		return
	if ev.index != _touch_primary_id or _touch_long_fired or rally_place_mode:
		return
	if box_select_mode:
		if not _touch_box_dragging:
			_touch_box_dragging = true
			drag_started.emit(_touch_press_pos)
		drag_updated.emit(ev.position)
		return
	if not _touch_dragging and ev.position.distance_to(_touch_press_pos) >= TOUCH_DRAG_THRESHOLD:
		_touch_dragging = true
	if _touch_dragging:
		var delta := ev.position - _touch_last_pos
		_touch_last_pos = ev.position
		world_pan_dragged.emit(delta)


func _start_pinch() -> void:
	var keys := _touches.keys()
	if keys.size() < 2:
		return
	if _touch_box_dragging:
		drag_finished.emit(_touch_last_pos, false)
		_touch_box_dragging = false
	_pinch_active = true
	_touch_long_fired = true
	var p0: Vector2 = _touches[keys[0]]
	var p1: Vector2 = _touches[keys[1]]
	_pinch_start_dist = maxf(10.0, p0.distance_to(p1))
	_pinch_start_zoom = zoom_level
	_pinch_last_mid = (p0 + p1) * 0.5
