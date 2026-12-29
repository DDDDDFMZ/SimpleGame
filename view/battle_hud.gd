class_name BattleHUD
extends Control

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const AppThemeScript := preload("res://ui/theme/app_theme.gd")
const MinimapWidgetScript := preload("res://view/minimap_widget.gd")

signal spawn_requested(def_id: String)
signal charter_requested(def_id: String)
signal guild_action_requested(guild_id: String)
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
signal station_order_changed(order: Array)

const VIEW_W := 640.0
const VIEW_H := 360.0
const TOP_H := 64.0
const BOTTOM_Y := 300.0
const MINIMAP_RECT := Rect2(462.0, 6.0, 170.0, 96.0)
const MINIMAP_INNER := Rect2(467.0, 11.0, 160.0, 82.0)
const SELECTION_TABS := ["协会", "攻型", "甲型", "职业"]
const GUIDE_PAGE_COUNT := 2
const RMB_DRAG_THRESHOLD := 5.0
const TOUCH_DRAG_THRESHOLD := 10.0
const TOUCH_LONG_PRESS_S := 0.45
const CARD_LONG_PRESS_S := 0.35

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

var world_input_layer: Control
var minimap_widget: Control
var card_buttons: Array = []
var guild_buttons: Array = []
var promote_btn: Button
var selection_tab_buttons: Array = []
var selection_row_buttons: Array = []
var station_up_buttons: Array = []
var station_down_buttons: Array = []

var _top_bar: PanelContainer
var _wave_panel: PanelContainer
var _bottom_bar: PanelContainer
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
var _btn_deselect: Button
var _modal_panels: Array = []
var _stat_l1: Label
var _stat_l2: Label
var _stat_l3: Label
var _msg_lbl: Label
var _err_lbl: Label
var _wave_lbl: Label
var _tooltip_panel: PanelContainer
var _tooltip_lbl: Label
var _selection_panel: PanelContainer
var _selection_title: Label
var _selection_groups_box: VBoxContainer
var _checklist_panel: PanelContainer
var _checklist_lbl: Label
var _company_modal: Control
var _company_guilds_box: VBoxContainer
var _charter_modal: Control
var _charter_hdr_lbl: Label
var _charter_box: VBoxContainer
var _charter_buttons: Array = []
var _selection_row_pool: Array = []
var _station_rows: Array = []
var _tab_style_active: StyleBoxFlat
var _tab_style_normal: StyleBoxFlat
var _last_selection_tab: int = -1
var _pause_modal: Control
var _pause_status_lbl: Label
var _pause_confirm_box: PanelContainer
var _pause_confirm_lbl: Label
var _station_modal: Control
var _station_box: VBoxContainer
var _guide_modal: Control
var _guide_lbl: Label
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
var _ui_built: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = AppThemeScript.get_theme()
	_ensure_ui()
	_relayout()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_relayout):
		get_viewport().size_changed.connect(_relayout)
	_refresh_all()


func _process(delta: float) -> void:
	if paused or panel_open or charter_open or guide_open or station_order_open or bool(snapshot.get("finished", false)):
		return
	if _touches.size() == 1 and _touch_primary_id >= 0 and not _pinch_active and not _touch_dragging and not _touch_box_dragging and not _touch_long_fired and not box_select_mode and not rally_place_mode:
		_touch_press_elapsed += delta
		if _touch_press_elapsed >= TOUCH_LONG_PRESS_S:
			_touch_long_fired = true
			world_right_click.emit(_touch_press_pos, true)
			PlatformUIScript.haptic(30)
	if _card_down_idx >= 0 and not _card_long_shown:
		_card_down_elapsed += delta
		if _card_down_elapsed >= CARD_LONG_PRESS_S:
			_card_long_shown = true
			hover_card = _card_down_idx
			_refresh_tooltip()
			PlatformUIScript.haptic(15)


func _ensure_ui() -> void:
	if _ui_built:
		return
	_ui_built = true
	if theme == null:
		theme = AppThemeScript.get_theme()
	_tab_style_active = AppThemeScript.make_button_style(AppThemeScript.BG_BUTTON_ACTIVE, AppThemeScript.BORDER_GOLD, 1)
	_tab_style_normal = AppThemeScript.make_button_style(AppThemeScript.BG_BUTTON, AppThemeScript.BORDER_MUTED, 1)

	# World gesture layer behind all HUD panels
	world_input_layer = Control.new()
	world_input_layer.name = "WorldInputLayer"
	world_input_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	world_input_layer.mouse_filter = Control.MOUSE_FILTER_PASS
	world_input_layer.gui_input.connect(_on_world_gui_input)
	add_child(world_input_layer)

	# Top bar
	_top_bar = PanelContainer.new()
	_top_bar.position = Vector2(0.0, 0.0)
	_top_bar.size = Vector2(VIEW_W, TOP_H)
	_top_bar.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(Color(0.07, 0.06, 0.10, 0.95), Color(0.2, 0.18, 0.26), 1, 0))
	add_child(_top_bar)

	var stats := VBoxContainer.new()
	stats.add_theme_constant_override("separation", 1)
	_top_bar.add_child(stats)
	_stat_l1 = Label.new()
	_stat_l1.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	stats.add_child(_stat_l1)
	_stat_l2 = Label.new()
	stats.add_child(_stat_l2)
	_stat_l3 = Label.new()
	_stat_l3.add_theme_font_size_override("font_size", 7)
	_stat_l3.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	stats.add_child(_stat_l3)
	_msg_lbl = Label.new()
	_msg_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ORANGE)
	stats.add_child(_msg_lbl)

	# Wave preview panel
	_wave_panel = PanelContainer.new()
	_wave_panel.position = Vector2(298.0, 6.0)
	_wave_panel.size = Vector2(158.0, 52.0)
	_wave_panel.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(Color(0.09, 0.08, 0.13, 0.95), AppThemeScript.BORDER_MUTED, 1))
	add_child(_wave_panel)
	_wave_lbl = Label.new()
	_wave_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_wave_lbl.add_theme_font_size_override("font_size", 7)
	_wave_panel.add_child(_wave_lbl)

	# Shared core action bar (PC + Android clickable)
	_core_action_bar = HBoxContainer.new()
	_core_action_bar.position = Vector2(6.0, TOP_H + 4.0)
	_core_action_bar.add_theme_constant_override("separation", 4)
	add_child(_core_action_bar)

	_btn_pause = Button.new()
	_btn_pause.text = "暂停"
	_btn_pause.custom_minimum_size = Vector2(40.0, 22.0)
	_btn_pause.pressed.connect(func() -> void: pause_requested.emit())
	_core_action_bar.add_child(_btn_pause)

	_btn_guild = Button.new()
	_btn_guild.text = "协会"
	_btn_guild.custom_minimum_size = Vector2(40.0, 22.0)
	_btn_guild.pressed.connect(toggle_panel)
	_core_action_bar.add_child(_btn_guild)

	_btn_support = Button.new()
	_btn_support.text = "支援"
	_btn_support.custom_minimum_size = Vector2(46.0, 22.0)
	_btn_support.pressed.connect(toggle_charter)
	_core_action_bar.add_child(_btn_support)

	_btn_route = Button.new()
	_btn_route.text = "切路"
	_btn_route.custom_minimum_size = Vector2(48.0, 22.0)
	_btn_route.pressed.connect(func() -> void: route_cycle_requested.emit(1))
	_core_action_bar.add_child(_btn_route)

	# Touch-only tactical tool bar (box select / rally / follow / home)
	_touch_tool_bar = VBoxContainer.new()
	_touch_tool_bar.position = Vector2(6.0, TOP_H + 30.0)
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

	# Dedicated minimap widget
	minimap_widget = MinimapWidgetScript.new()
	minimap_widget.name = "MinimapWidget"
	minimap_widget.position = MINIMAP_RECT.position
	minimap_widget.size = MINIMAP_RECT.size
	minimap_widget.clicked.connect(func(wp: Vector2) -> void: minimap_clicked.emit(wp))
	minimap_widget.select_rect.connect(func(rect: Rect2, add: bool) -> void: minimap_select.emit(rect, add))
	minimap_widget.order_issued.connect(func(wp: Vector2, sh: bool) -> void: minimap_order.emit(wp, sh))
	minimap_widget.zoom_requested.connect(func(d: float) -> void: zoom_requested.emit(d))
	add_child(minimap_widget)

	# Error toast
	_err_lbl = Label.new()
	_err_lbl.position = Vector2(120.0, 278.0)
	_err_lbl.size = Vector2(400.0, 18.0)
	_err_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_err_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
	_err_lbl.add_theme_font_size_override("font_size", 9)
	_err_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_err_lbl)

	# Bottom 8-card bar
	_bottom_bar = PanelContainer.new()
	_bottom_bar.position = Vector2(0.0, BOTTOM_Y)
	_bottom_bar.size = Vector2(VIEW_W, 60.0)
	_bottom_bar.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(Color(0.07, 0.06, 0.10, 0.96), Color(0.2, 0.18, 0.26), 1, 0))
	add_child(_bottom_bar)
	var card_row := HBoxContainer.new()
	card_row.add_theme_constant_override("separation", 3)
	_bottom_bar.add_child(card_row)
	for i in range(8):
		var btn := Button.new()
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(72.0, 48.0)
		var idx := i
		btn.button_down.connect(func() -> void:
			_card_down_idx = idx
			_card_down_elapsed = 0.0
			_card_long_shown = false
		)
		btn.button_up.connect(func() -> void:
			if _card_down_idx == idx:
				_card_down_idx = -1
		)
		btn.pressed.connect(func() -> void:
			if _card_long_shown:
				_card_long_shown = false
				hover_card = -1
				_refresh_tooltip()
				return
			var catalog: Array = snapshot.get("catalog", [])
			if idx < catalog.size():
				spawn_requested.emit(String(catalog[idx].get("id", "")))
		)
		btn.mouse_entered.connect(func() -> void:
			if PlatformUIScript.is_touch_ui():
				return
			hover_card = idx
			_refresh_tooltip()
		)
		btn.mouse_exited.connect(func() -> void:
			if hover_card == idx:
				hover_card = -1
				_refresh_tooltip()
		)
		card_row.add_child(btn)
		card_buttons.append(btn)

	# Card tooltip
	_tooltip_panel = PanelContainer.new()
	_tooltip_panel.position = Vector2(12.0, 212.0)
	_tooltip_panel.size = Vector2(240.0, 80.0)
	_tooltip_panel.visible = false
	_tooltip_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tooltip_panel.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(Color(0.06, 0.05, 0.09, 0.98), AppThemeScript.BORDER_GOLD, 1))
	add_child(_tooltip_panel)
	_tooltip_lbl = Label.new()
	_tooltip_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tooltip_lbl.add_theme_font_size_override("font_size", 7)
	_tooltip_panel.add_child(_tooltip_lbl)

	# Checklist box
	_checklist_panel = PanelContainer.new()
	_checklist_panel.position = Vector2(8.0, 72.0)
	_checklist_panel.size = Vector2(190.0, 86.0)
	_checklist_panel.visible = false
	add_child(_checklist_panel)
	_checklist_lbl = Label.new()
	_checklist_lbl.add_theme_font_size_override("font_size", 7)
	_checklist_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_checklist_lbl.text = "首局步骤 [F2 开关]\n1. 按 B 打开协会建交/确认免费 T0\n2. 按 1-8 招募士兵\n3. Shift+右键设置集结点\n4. 击杀悬赏后晋级声望"
	_checklist_panel.add_child(_checklist_lbl)

	# Selection panel
	_selection_panel = PanelContainer.new()
	_selection_panel.position = Vector2(444.0, 108.0)
	_selection_panel.size = Vector2(188.0, 181.0)
	_selection_panel.visible = false
	add_child(_selection_panel)
	var sel_box := VBoxContainer.new()
	sel_box.add_theme_constant_override("separation", 3)
	_selection_panel.add_child(sel_box)
	_selection_title = Label.new()
	_selection_title.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_selection_title.add_theme_font_size_override("font_size", 7)
	sel_box.add_child(_selection_title)
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 2)
	sel_box.add_child(tab_row)
	for i in range(SELECTION_TABS.size()):
		var tb := Button.new()
		tb.text = SELECTION_TABS[i]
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
	sel_box.add_child(_selection_groups_box)

	var order_row := HBoxContainer.new()
	order_row.add_theme_constant_override("separation", 3)
	sel_box.add_child(order_row)
	_btn_hold = Button.new()
	_btn_hold.text = "驻守"
	_btn_hold.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_hold.custom_minimum_size = Vector2(0.0, 22.0)
	_btn_hold.pressed.connect(func() -> void: order_hold_requested.emit())
	order_row.add_child(_btn_hold)
	_btn_return = Button.new()
	_btn_return.text = "回集结"
	_btn_return.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_btn_return.custom_minimum_size = Vector2(0.0, 22.0)
	_btn_return.pressed.connect(func() -> void: order_return_requested.emit())
	order_row.add_child(_btn_return)
	_btn_deselect = Button.new()
	_btn_deselect.text = "取消"
	_btn_deselect.custom_minimum_size = Vector2(36.0, 22.0)
	_btn_deselect.pressed.connect(func() -> void: selection_changed.emit([]))
	order_row.add_child(_btn_deselect)

	_build_company_modal()
	_build_charter_modal()
	_build_pause_modal()
	_build_station_modal()
	_build_guide_modal()
	_build_result_modal()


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
	t.add_theme_font_size_override("font_size", 12)
	t.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t)
	return {"overlay": overlay, "vbox": vbox, "header": hdr}


func _build_company_modal() -> void:
	var m := _make_modal_overlay(Rect2(120.0, 66.0, 400.0, 236.0), "协会与声望 [B]")
	_company_modal = m["overlay"]
	promote_btn = Button.new()
	promote_btn.text = "晋级声望"
	promote_btn.custom_minimum_size = Vector2(104.0, 20.0)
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
	close_btn.pressed.connect(func() -> void: set_guide(false))
	row.add_child(close_btn)


func _build_result_modal() -> void:
	var m := _make_modal_overlay(Rect2(150.0, 88.0, 340.0, 168.0), "战斗结算")
	_result_modal = m["overlay"]
	_result_title_lbl = Label.new()
	_result_title_lbl.add_theme_font_size_override("font_size", 14)
	_result_title_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	m["vbox"].add_child(_result_title_lbl)
	_result_body_lbl = Label.new()
	_result_body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_result_body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m["vbox"].add_child(_result_body_lbl)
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
		checklist_open = true
		checklist_initialized = true
	_refresh_all()


func set_faction_text(text: String) -> void:
	faction_text = text
	_refresh_result()


func set_selection(ids: Array) -> void:
	_ensure_ui()
	selected_ids = ids.duplicate()
	_refresh_selection()
	_refresh_modals()


func set_camera(pos: Vector2, zoom: float, follow: bool) -> void:
	camera_pos = pos
	zoom_level = maxf(0.1, zoom)
	follow_mode = follow
	if minimap_widget != null:
		minimap_widget.update_state(snapshot, active_route, camera_pos, zoom_level, PlatformUIScript.viewport_size(self))
	_refresh_action_bars()


func relayout() -> void:
	_relayout()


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

	_top_bar.position = Vector2(sl, st)
	_top_bar.size = Vector2(usable_w, TOP_H)

	var mm_x := vp.x - sr - MINIMAP_RECT.size.x - 8.0
	var mm_y := st + 6.0
	minimap_widget.position = Vector2(mm_x, mm_y)
	_wave_panel.position = Vector2(mm_x - 164.0, mm_y)
	_wave_panel.size = Vector2(158.0, 52.0)

	_core_action_bar.position = Vector2(sl + 6.0, st + TOP_H + 4.0)
	_touch_tool_bar.position = Vector2(sl + 6.0, st + TOP_H + 30.0)
	_touch_tool_bar.visible = PlatformUIScript.is_touch_ui()

	var bottom_y := vp.y - sb - 60.0
	_bottom_bar.position = Vector2(sl, bottom_y)
	_bottom_bar.size = Vector2(usable_w, 60.0)
	_tooltip_panel.position = Vector2(sl + 12.0, bottom_y - 88.0)
	_err_lbl.position = Vector2(sl + (usable_w - 400.0) * 0.5, bottom_y - 22.0)
	_checklist_panel.position = Vector2(sl + (56.0 if PlatformUIScript.is_touch_ui() else 8.0), st + TOP_H + 30.0)

	var sel_y := mm_y + MINIMAP_RECT.size.y + 6.0
	var sel_h := maxf(110.0, minf(181.0, bottom_y - sel_y - 10.0))
	_selection_panel.position = Vector2(vp.x - sr - 196.0, sel_y)
	_selection_panel.size = Vector2(188.0, sel_h)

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
	_btn_support.text = "支援 %d/%d" % [c_used, slots] if slots > 0 else "支援"
	var rank := int(snapshot.get("rep_rank", 0))
	var max_rank := int(snapshot.get("max_rank", 3))
	var can_promo := rank < max_rank and int(snapshot.get("fame", 0)) >= int(snapshot.get("promo_kills", 999)) and int(snapshot.get("gold", 0)) >= int(snapshot.get("promo_cost", 999999))
	_btn_guild.add_theme_stylebox_override("normal", _tab_style_active if (panel_open or can_promo) else _tab_style_normal)
	if show_touch:
		_btn_box_mode.add_theme_stylebox_override("normal", _tab_style_active if box_select_mode else _tab_style_normal)
		_btn_rally_mode.add_theme_stylebox_override("normal", _tab_style_active if rally_place_mode else _tab_style_normal)
		_btn_follow.add_theme_stylebox_override("normal", _tab_style_active if follow_mode else _tab_style_normal)


func set_paused(value: bool) -> void:
	paused = value
	if paused:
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
	company_seen = true
	_refresh_company()
	_refresh_modals()


func toggle_charter() -> void:
	if paused or station_order_open:
		return
	panel_open = false
	charter_open = not charter_open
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
	var fame := int(snapshot.get("fame", 0))
	var promo_kills := int(snapshot.get("promo_kills", 0))
	var promo_cost := int(snapshot.get("promo_cost", 0))
	var target_kills := int(snapshot.get("target_kills", 0))
	var target_total := int(snapshot.get("target_total", 0))
	var mode := String(snapshot.get("mode", "defense"))
	var route := _active_route_data()
	var formation_text := "自动编队" if String(snapshot.get("formation_mode", "auto")) == "auto" else "自定义编队"
	var wave_text := ("无尽 第%d波 %.0f秒" % [wave_index, next_in]) if mode == "endless" else ("第%d/%d波 %.0f秒" % [wave_index, wave_count, next_in])
	var target_text := "悬赏击杀 %d" % target_kills if mode == "endless" else "悬赏 %d/%d" % [target_kills, target_total]

	_stat_l1.text = "金币 %d (+%.1f/秒)  兵力 %d/%d  基地 %d/%d" % [gold, stipend, used, cap, int(hp[0]), int(snapshot.get("base_hp_max", 20))]
	_stat_l2.text = "%s  声望 R%d  功勋 %d/%d  晋级 %d金  %s" % [wave_text, rank, fame, promo_kills, promo_cost, target_text]
	_stat_l3.text = ("出生口 %s %d人  %s  ×%.1f  %s" % [
		String(route.get("name", "路线")), int(route.get("used", 0)), formation_text, zoom_level,
		"单指拖图·双指缩放·长按设集结" if PlatformUIScript.is_touch_ui() else "Q/E 换路 · F1 指南"
	])
	_msg_lbl.text = UIText.format_sim_code(String(snapshot.get("message_code", "")), snapshot.get("message_args", []), String(snapshot.get("message", "")))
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
	_refresh_cards(gold, used, cap)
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


func _refresh_cards(gold: int, used: int, cap: int) -> void:
	var catalog: Array = snapshot.get("catalog", [])
	var route := _active_route_data()
	var cd_map: Dictionary = snapshot.get("cooldowns", {}).get(String(route.get("id", "")), {})
	for i in range(card_buttons.size()):
		var btn: Button = card_buttons[i]
		if i >= catalog.size():
			btn.visible = false
			continue
		btn.visible = true
		var card: Dictionary = catalog[i]
		var unlocked := bool(card.get("unlocked", false))
		var cost := int(card.get("cost", 0))
		var pop := int(card.get("pop", 1))
		var cd := float(cd_map.get(String(card.get("id", "")), 0.0))
		var can_afford := unlocked and gold >= cost and used + pop <= cap and cd <= 0.0
		var status := ("%.1fs" % cd) if cd > 0.0 else ("" if unlocked else String(card.get("requirement", "未解锁")))
		btn.text = "[%d] %s\n%d金/%d人%s" % [i + 1, String(card.get("name", "")), cost, pop, ("\n" + status) if status != "" else ""]
		btn.modulate = Color(1, 1, 1, 1.0) if can_afford else Color(0.65, 0.65, 0.7, 0.85)


func _refresh_tooltip() -> void:
	var catalog: Array = snapshot.get("catalog", [])
	var show_tip := hover_card >= 0 and hover_card < catalog.size() and not panel_open and not charter_open and not guide_open and not paused and not bool(snapshot.get("finished", false))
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
	while guild_buttons.size() < guilds.size():
		var new_btn := Button.new()
		new_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		new_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		new_btn.custom_minimum_size = Vector2(0.0, 40.0)
		new_btn.pressed.connect(func() -> void:
			var id_val := String(new_btn.get_meta("guild_id", ""))
			if id_val != "":
				guild_action_requested.emit(id_val)
		)
		_company_guilds_box.add_child(new_btn)
		guild_buttons.append(new_btn)
	for i in range(guild_buttons.size()):
		var btn: Button = guild_buttons[i]
		if i >= guilds.size():
			btn.visible = false
			continue
		var g: Dictionary = guilds[i]
		var gid := String(g.get("id", ""))
		var tier := int(g.get("tier", -1))
		var max_t := int(g.get("max_tier", 3))
		var cost := int(g.get("next_cost", 0))
		var gate := int(g.get("rank_gate", 0))
		var state_txt := "已满级" if tier >= max_t else ("升级 %d金 (需R%d +%d人)" % [cost, gate, int(g.get("next_cap", 0))])
		var text_val := "%s  T%d/%d  人情 Lv.%d (%d)\n%s · T3：%s" % [
			String(g.get("name", gid)), maxi(0, tier), max_t, int(g.get("favor_level", 0)), int(g.get("favor", 0)),
			state_txt, String(g.get("t3_bonus_text_cn", ""))
		]
		btn.set_meta("guild_id", gid)
		btn.visible = true
		if btn.text != text_val:
			btn.text = text_val
	var rank := int(snapshot.get("rep_rank", 0))
	var max_rank := int(snapshot.get("max_rank", 3))
	var promo_txt := "声望已满" if rank >= max_rank else "晋级 %d金 (功勋%d)" % [int(snapshot.get("promo_cost", 0)), int(snapshot.get("promo_kills", 0))]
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


func _refresh_selection() -> void:
	if not _ui_built:
		return
	var units := _selected_units()
	var title_txt := ""
	if units.size() == 1:
		var u: Dictionary = units[0]
		title_txt = "%s · HP %.0f/%.0f · %s" % [String(u.get("name", "")), float(u.get("hp", 0.0)), float(u.get("max_hp", 1.0)), String(u.get("terrain_name", ""))]
	else:
		var mode := "自动" if String(snapshot.get("formation_mode", "auto")) == "auto" else "自定义"
		title_txt = "已选 %d 人 · %s编队" % [units.size(), mode]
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
		var txt := "%s ×%d  (HP %.0f/%.0f)" % [String(grp["label"]), int(grp["count"]), float(grp["hp"]), float(grp["max_hp"])]
		btn.set_meta("ids", ids)
		btn.visible = true
		if btn.text != txt:
			btn.text = txt
		selection_row_buttons.append(btn)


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
			_guide_lbl.text = "【触控操作】(1/2)\n单指拖动：平移地图  双指捏合：缩放视野\n点己方单位：选中；再点已选单位：快选周边小队\n选中后点地面：移动（边走边打）  长按地面：设集结点\n左侧按钮：框选模式 / 集结模式 / 跟随 / 回基地\n长按底部招募卡：查看兵种详情  顶部按钮：暂停 / 协会 / 支援 / 切路"
		else:
			_guide_lbl.text = "【操作与编队】(1/2)\n1-8：当前出生口招募；Alt+1-8：下一出生口招募\nQ/E：切换出生口  左键/拖框：选择  Shift：加选\n右键拖动：平移地图  右键短按：移动（边走边打）  Shift+右键：设集结点\nH：驻守  R：返回集结点  WASD/滚轮/Home/F：镜头\nB：协会  T：派系支援  Space/Esc：暂停菜单"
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
		"余金：%d  招募：%d 人" % [int(snapshot.get("gold", 0)), int(stats.get("units_recruited", 0))],
	]
	if faction_text != "":
		lines.append(faction_text)
	_result_body_lbl.text = "\n".join(PackedStringArray(lines))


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
	_checklist_panel.visible = checklist_open and not panel_open and not charter_open and not guide_open and not fin and not paused
	_selection_panel.visible = _selection_visible()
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
	_card_long_shown = false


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
