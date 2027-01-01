class_name SettingsPanel
extends Control

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const AppThemeScript := preload("res://ui/theme/app_theme.gd")
const PlaytestLogScript := preload("res://ui/playtest_log.gd")

signal closed
signal station_order_changed(order: Array)
signal formation_mode_changed(mode: String)

const ZOOM_CHOICES := [0.6, 0.8, 1.0, 1.2]
const SCALE_CHOICES := [1.0, 1.25, 1.5]

var tab: int = 0
var station_order: Array = []

var _tabs: TabContainer
var _panel: PanelContainer
var _zoom_val: Label
var _scale_row: HBoxContainer
var _scale_val: Label
var _fullscreen_btn: CheckButton
var _touch_ui_btn: CheckButton
var _haptics_btn: CheckButton
var _hud_opacity_slider: HSlider
var _hud_opacity_val: Label
var _station_box: VBoxContainer
var _formation_btn: Button
var _replay_tut_btn: Button
var _tut_status_lbl: Label
var _log_count_lbl: Label
var _log_copy_btn: Button
var _log_open_dir_btn: Button
var _path_label: Label
var _master_slider: HSlider
var _master_val: Label
var _bgm_slider: HSlider
var _bgm_val: Label
var _sfx_slider: HSlider
var _sfx_val: Label
var _mute_btn: CheckButton


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	theme = AppThemeScript.get_theme()
	_build_ui()
	_relayout()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_relayout):
		get_viewport().size_changed.connect(_relayout)


func _build_ui() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.64)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.position = Vector2(80.0, 34.0)
	_panel.size = Vector2(480.0, 292.0)
	AppThemeScript.apply_panel_frame(_panel, AppThemeScript.BORDER_GOLD)
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_panel.add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 6)
	margin.add_child(root_box)

	var header := HBoxContainer.new()
	root_box.add_child(header)
	var title := Label.new()
	title.text = "设置"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_path_label = Label.new()
	_path_label.add_theme_font_size_override("font_size", 8)
	_path_label.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	header.add_child(_path_label)

	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(func(idx: int) -> void: tab = idx)
	root_box.add_child(_tabs)

	# Display tab
	var display_scroll := ScrollContainer.new()
	display_scroll.name = "显示"
	display_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	display_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(display_scroll)
	var display_tab := VBoxContainer.new()
	display_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	display_tab.add_theme_constant_override("separation", 5)
	display_scroll.add_child(display_tab)

	var zoom_row := HBoxContainer.new()
	zoom_row.add_theme_constant_override("separation", 6)
	display_tab.add_child(zoom_row)
	var zl := Label.new()
	zl.text = "默认镜头缩放"
	zl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zoom_row.add_child(zl)
	var z_dec := Button.new()
	z_dec.text = "<"
	z_dec.custom_minimum_size = Vector2(26.0, 22.0)
	z_dec.pressed.connect(func() -> void: _change_zoom(-1))
	zoom_row.add_child(z_dec)
	_zoom_val = Label.new()
	_zoom_val.custom_minimum_size = Vector2(88.0, 22.0)
	_zoom_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_zoom_val.add_theme_color_override("font_color", AppThemeScript.TEXT_BLUE)
	zoom_row.add_child(_zoom_val)
	var z_inc := Button.new()
	z_inc.text = ">"
	z_inc.custom_minimum_size = Vector2(26.0, 22.0)
	z_inc.pressed.connect(func() -> void: _change_zoom(1))
	zoom_row.add_child(z_inc)

	_scale_row = HBoxContainer.new()
	_scale_row.add_theme_constant_override("separation", 6)
	display_tab.add_child(_scale_row)
	var sl := Label.new()
	sl.text = "窗口缩放"
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scale_row.add_child(sl)
	var s_dec := Button.new()
	s_dec.text = "<"
	s_dec.custom_minimum_size = Vector2(26.0, 22.0)
	s_dec.pressed.connect(func() -> void: _change_scale(-1))
	_scale_row.add_child(s_dec)
	_scale_val = Label.new()
	_scale_val.custom_minimum_size = Vector2(88.0, 22.0)
	_scale_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_scale_val.add_theme_color_override("font_color", AppThemeScript.TEXT_BLUE)
	_scale_row.add_child(_scale_val)
	var s_inc := Button.new()
	s_inc.text = ">"
	s_inc.custom_minimum_size = Vector2(26.0, 22.0)
	s_inc.pressed.connect(func() -> void: _change_scale(1))
	_scale_row.add_child(s_inc)

	_fullscreen_btn = CheckButton.new()
	_fullscreen_btn.text = "全屏模式"
	_fullscreen_btn.toggled.connect(func(on: bool) -> void:
		SettingsService.set_fullscreen(on)
	)
	display_tab.add_child(_fullscreen_btn)

	_touch_ui_btn = CheckButton.new()
	_touch_ui_btn.text = "触控界面预览"
	_touch_ui_btn.toggled.connect(func(on: bool) -> void:
		SettingsService.set_touch_ui_enabled(on)
	)
	display_tab.add_child(_touch_ui_btn)

	_haptics_btn = CheckButton.new()
	_haptics_btn.text = "触感震动反馈"
	_haptics_btn.toggled.connect(func(on: bool) -> void:
		SettingsService.set_haptics_enabled(on)
	)
	display_tab.add_child(_haptics_btn)

	var opacity_row := HBoxContainer.new()
	opacity_row.add_theme_constant_override("separation", 8)
	display_tab.add_child(opacity_row)
	var ol := Label.new()
	ol.text = "HUD 背景透明度"
	ol.custom_minimum_size = Vector2(124.0, 20.0)
	opacity_row.add_child(ol)
	_hud_opacity_slider = HSlider.new()
	_hud_opacity_slider.min_value = 0.45
	_hud_opacity_slider.max_value = 1.0
	_hud_opacity_slider.step = 0.05
	_hud_opacity_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_hud_opacity_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_hud_opacity_slider.value_changed.connect(func(v: float) -> void:
		SettingsService.set_hud_opacity(v)
		_hud_opacity_val.text = "%d%%" % int(round(v * 100.0))
	)
	opacity_row.add_child(_hud_opacity_slider)
	_hud_opacity_val = Label.new()
	_hud_opacity_val.custom_minimum_size = Vector2(44.0, 20.0)
	_hud_opacity_val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hud_opacity_val.add_theme_color_override("font_color", AppThemeScript.TEXT_BLUE)
	opacity_row.add_child(_hud_opacity_val)

	var reset_pos_row := HBoxContainer.new()
	display_tab.add_child(reset_pos_row)
	var rpl := Label.new()
	rpl.text = "战斗信息框布局"
	rpl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	reset_pos_row.add_child(rpl)
	var reset_pos_btn := Button.new()
	reset_pos_btn.text = "重置信息框位置"
	reset_pos_btn.custom_minimum_size = Vector2(130.0, 22.0)
	reset_pos_btn.pressed.connect(func() -> void:
		SettingsService.reset_hud_panels()
	)
	reset_pos_row.add_child(reset_pos_btn)

	var hint := Label.new()
	hint.text = "默认缩放用于每场战斗开始；窗口缩放/全屏立即应用。"
	hint.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	hint.add_theme_font_size_override("font_size", 8)
	display_tab.add_child(hint)

	# Station order tab
	var station_tab := VBoxContainer.new()
	station_tab.name = "站位顺序"
	station_tab.add_theme_constant_override("separation", 3)
	_tabs.add_child(station_tab)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	station_tab.add_child(scroll)
	_station_box = VBoxContainer.new()
	_station_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_station_box.add_theme_constant_override("separation", 2)
	scroll.add_child(_station_box)

	var form_row := HBoxContainer.new()
	station_tab.add_child(form_row)
	var fl := Label.new()
	fl.text = "编队规则"
	fl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form_row.add_child(fl)
	_formation_btn = Button.new()
	_formation_btn.custom_minimum_size = Vector2(180.0, 22.0)
	_formation_btn.pressed.connect(func() -> void:
		var mode := "custom" if SettingsService.formation_mode() == "auto" else "auto"
		SettingsService.set_formation_mode(mode)
		formation_mode_changed.emit(mode)
		_refresh_values()
	)
	form_row.add_child(_formation_btn)

	# Controls tab
	var ctrl_scroll := ScrollContainer.new()
	ctrl_scroll.name = "操作"
	ctrl_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	ctrl_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_tabs.add_child(ctrl_scroll)
	var ctrl_tab := VBoxContainer.new()
	ctrl_tab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ctrl_tab.add_theme_constant_override("separation", 4)
	ctrl_scroll.add_child(ctrl_tab)
	var lines := [
		"1-8 / Alt+1-8  当前路线 / 下一路线招募",
		"Q/E  切换出生路线   左键/拖框 选中   Shift 加选",
		"右键拖动 平移地图   右键短按 移动   Shift+右键 设集结点",
		"H 驻守   R 归线   Del 遣散选中单位   P 快捷晋级",
		"Z/X/C/V  指挥官战术令（包扎/战鼓/照明/老兵）",
		"滚轮 / - / = 缩放    F 跟随    WASD 平移    Home 回基地",
		"B 协会    T 支援    Space 暂停菜单    F1 指南    F2 首局步骤",
		"O 设置    S（关卡选择）存档    Esc 关闭",
	]
	for line in lines:
		var l := Label.new()
		l.text = line
		l.add_theme_font_size_override("font_size", 8)
		ctrl_tab.add_child(l)
	var tut_row := HBoxContainer.new()
	tut_row.add_theme_constant_override("separation", 6)
	ctrl_tab.add_child(tut_row)
	var tut_lbl := Label.new()
	tut_lbl.text = "新手操作教学"
	tut_lbl.add_theme_font_size_override("font_size", 8)
	tut_row.add_child(tut_lbl)
	_tut_status_lbl = Label.new()
	_tut_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tut_status_lbl.add_theme_font_size_override("font_size", 8)
	_tut_status_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	tut_row.add_child(_tut_status_lbl)
	_replay_tut_btn = Button.new()
	_replay_tut_btn.name = "ReplayTutorialButton"
	_replay_tut_btn.text = "重播新手教学"
	_replay_tut_btn.custom_minimum_size = Vector2(104.0, 20.0)
	_replay_tut_btn.add_theme_font_size_override("font_size", 8)
	_replay_tut_btn.pressed.connect(func() -> void:
		GameState.reset_tutorial()
		if _tut_status_lbl != null:
			_tut_status_lbl.text = "已重置：进入 1-1 / 1-2S 将重新展示教学"
			_tut_status_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	)
	tut_row.add_child(_replay_tut_btn)

	var log_row := HBoxContainer.new()
	log_row.add_theme_constant_override("separation", 6)
	ctrl_tab.add_child(log_row)
	var log_lbl := Label.new()
	log_lbl.text = "盲测反馈日志"
	log_lbl.add_theme_font_size_override("font_size", 8)
	log_row.add_child(log_lbl)
	_log_count_lbl = Label.new()
	_log_count_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_count_lbl.add_theme_font_size_override("font_size", 8)
	_log_count_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	log_row.add_child(_log_count_lbl)
	_log_copy_btn = Button.new()
	_log_copy_btn.name = "CopyLatestLogButton"
	_log_copy_btn.text = "复制最近摘要"
	_log_copy_btn.custom_minimum_size = Vector2(88.0, 20.0)
	_log_copy_btn.add_theme_font_size_override("font_size", 8)
	_log_copy_btn.pressed.connect(func() -> void:
		var txt: String = PlaytestLogScript.latest_summary_text()
		if txt == "":
			if _log_count_lbl != null:
				_log_count_lbl.text = "暂无本地日志"
			return
		if DisplayServer.get_name() != "headless":
			DisplayServer.clipboard_set(txt)
		if _log_count_lbl != null:
			_log_count_lbl.text = "已复制最近摘要 ✓"
			_log_count_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	)
	log_row.add_child(_log_copy_btn)
	_log_open_dir_btn = Button.new()
	_log_open_dir_btn.name = "OpenLogDirButton"
	_log_open_dir_btn.text = "打开日志目录"
	_log_open_dir_btn.custom_minimum_size = Vector2(88.0, 20.0)
	_log_open_dir_btn.add_theme_font_size_override("font_size", 8)
	_log_open_dir_btn.pressed.connect(func() -> void:
		var d: String = PlaytestLogScript.effective_dir()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(d))
		if DisplayServer.get_name() != "headless":
			OS.shell_open(ProjectSettings.globalize_path(d))
	)
	log_row.add_child(_log_open_dir_btn)
	var log_hint := Label.new()
	log_hint.text = "纯本地脱敏记录（绝不联网上传），仅用于自愿提交盲测反馈。"
	log_hint.add_theme_font_size_override("font_size", 8)
	log_hint.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	ctrl_tab.add_child(log_hint)

	# Audio tab (index 3)
	var audio_tab := VBoxContainer.new()
	audio_tab.name = "音频"
	audio_tab.add_theme_constant_override("separation", 8)
	_tabs.add_child(audio_tab)

	var master_row := _make_volume_row("主音量", func(v: float) -> void:
		SettingsService.set_master_volume(v)
		_master_val.text = "%d%%" % int(round(v * 100.0))
	)
	_master_slider = master_row["slider"]
	_master_val = master_row["label"]
	audio_tab.add_child(master_row["node"])

	var bgm_row := _make_volume_row("背景音乐 (BGM)", func(v: float) -> void:
		SettingsService.set_bgm_volume(v)
		_bgm_val.text = "%d%%" % int(round(v * 100.0))
	)
	_bgm_slider = bgm_row["slider"]
	_bgm_val = bgm_row["label"]
	audio_tab.add_child(bgm_row["node"])

	var sfx_row := _make_volume_row("音效 / 界面 (SFX)", func(v: float) -> void:
		SettingsService.set_sfx_volume(v)
		_sfx_val.text = "%d%%" % int(round(v * 100.0))
	)
	_sfx_slider = sfx_row["slider"]
	_sfx_val = sfx_row["label"]
	audio_tab.add_child(sfx_row["node"])

	var opt_row := HBoxContainer.new()
	opt_row.add_theme_constant_override("separation", 10)
	audio_tab.add_child(opt_row)
	_mute_btn = CheckButton.new()
	_mute_btn.text = "静音"
	_mute_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mute_btn.toggled.connect(func(on: bool) -> void:
		SettingsService.set_muted(on)
	)
	opt_row.add_child(_mute_btn)

	var test_btn := Button.new()
	test_btn.text = "试听音效"
	test_btn.custom_minimum_size = Vector2(110.0, 22.0)
	test_btn.pressed.connect(func() -> void:
		var audio := get_node_or_null("/root/AudioService")
		if audio != null:
			audio.play_ui("ui_click")
	)
	opt_row.add_child(test_btn)

	var audio_hint := Label.new()
	audio_hint.text = "音量与静音即时生效，并自动保存在设置文件中。"
	audio_hint.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	audio_hint.add_theme_font_size_override("font_size", 8)
	audio_tab.add_child(audio_hint)

	# Footer
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	root_box.add_child(footer)
	var reset_btn := Button.new()
	reset_btn.text = "恢复默认设置"
	reset_btn.custom_minimum_size = Vector2(120.0, 22.0)
	reset_btn.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
	reset_btn.pressed.connect(func() -> void:
		SettingsService.reset_defaults(GameState.default_station_order())
		station_order = SettingsService.station_order(GameState.default_station_order())
		station_order_changed.emit(station_order.duplicate())
		_refresh_values()
		_rebuild_station_rows()
	)
	footer.add_child(reset_btn)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(120.0, 22.0)
	close_btn.pressed.connect(close)
	footer.add_child(close_btn)


func open(p_tab: int = 0) -> void:
	tab = clampi(p_tab, 0, 3)
	_tabs.current_tab = tab
	station_order = SettingsService.station_order(GameState.default_station_order())
	_relayout()
	_refresh_values()
	_rebuild_station_rows()
	visible = true


func _relayout() -> void:
	if _panel == null:
		return
	var vp := PlatformUIScript.viewport_size(self)
	var safe := PlatformUIScript.safe_margins(self)
	var avail_w := maxf(360.0, vp.x - float(safe["left"]) - float(safe["right"]) - 24.0)
	var avail_h := maxf(240.0, vp.y - float(safe["top"]) - float(safe["bottom"]) - 20.0)
	var w := minf(480.0, avail_w)
	var h := minf(292.0, avail_h)
	_panel.size = Vector2(w, h)
	_panel.position = Vector2(
		float(safe["left"]) + (vp.x - float(safe["left"]) - float(safe["right"]) - w) * 0.5,
		float(safe["top"]) + (vp.y - float(safe["top"]) - float(safe["bottom"]) - h) * 0.5
	)


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()


func _refresh_values() -> void:
	_path_label.text = "设置文件：%s" % SettingsService.settings_path
	_zoom_val.text = "%.1f×" % SettingsService.get_default_zoom()
	var sc := SettingsService.get_window_scale()
	_scale_val.text = "%.2f× (%d×%d)" % [sc, int(1280 * sc), int(720 * sc)]
	_fullscreen_btn.set_pressed_no_signal(SettingsService.is_fullscreen())
	var is_android := PlatformUIScript.is_android()
	if _scale_row != null:
		_scale_row.visible = not is_android
	if _fullscreen_btn != null:
		_fullscreen_btn.visible = not is_android
	if _touch_ui_btn != null:
		_touch_ui_btn.visible = not is_android
		_touch_ui_btn.set_pressed_no_signal(SettingsService.is_touch_ui_enabled())
	if _haptics_btn != null:
		_haptics_btn.visible = is_android
		_haptics_btn.set_pressed_no_signal(SettingsService.is_haptics_enabled())
	if _hud_opacity_slider != null:
		var ov := SettingsService.get_hud_opacity()
		_hud_opacity_slider.set_value_no_signal(ov)
		_hud_opacity_val.text = "%d%%" % int(round(ov * 100.0))
	_formation_btn.text = "自动（按职业前后排）" if SettingsService.formation_mode() == "auto" else "自定义（按站位顺序）"
	if _master_slider != null:
		var mv := SettingsService.get_master_volume()
		_master_slider.set_value_no_signal(mv)
		_master_val.text = "%d%%" % int(round(mv * 100.0))
	if _bgm_slider != null:
		var bv := SettingsService.get_bgm_volume()
		_bgm_slider.set_value_no_signal(bv)
		_bgm_val.text = "%d%%" % int(round(bv * 100.0))
	if _sfx_slider != null:
		var sv := SettingsService.get_sfx_volume()
		_sfx_slider.set_value_no_signal(sv)
		_sfx_val.text = "%d%%" % int(round(sv * 100.0))
	if _mute_btn != null:
		_mute_btn.set_pressed_no_signal(SettingsService.is_muted())
	if _tut_status_lbl != null:
		if GameState.tutorial_seen:
			_tut_status_lbl.text = "当前状态：已完成"
			_tut_status_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
		else:
			_tut_status_lbl.text = "当前状态：未完成（自动展示）"
			_tut_status_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BLUE)
	if _log_count_lbl != null:
		var log_files: Array = PlaytestLogScript.list_logs()
		_log_count_lbl.text = "已记录 %d 场本地日志" % log_files.size()
		_log_count_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	if _log_copy_btn != null:
		_log_copy_btn.disabled = PlaytestLogScript.list_logs().is_empty()
	if _log_open_dir_btn != null:
		_log_open_dir_btn.visible = not is_android


func _make_volume_row(label_text: String, on_changed: Callable) -> Dictionary:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var lbl := Label.new()
	lbl.text = label_text
	lbl.custom_minimum_size = Vector2(124.0, 20.0)
	row.add_child(lbl)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	slider.value_changed.connect(on_changed)
	row.add_child(slider)
	var val := Label.new()
	val.custom_minimum_size = Vector2(44.0, 20.0)
	val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	val.add_theme_color_override("font_color", AppThemeScript.TEXT_BLUE)
	row.add_child(val)
	return {"node": row, "slider": slider, "label": val}


func _rebuild_station_rows() -> void:
	for child in _station_box.get_children():
		child.queue_free()
	var lookup := {}
	if GameState.game_data != null:
		for def_id in GameState.game_data.unit_order:
			var def: Dictionary = GameState.game_data.unit_defs[String(def_id)]
			lookup[String(def_id)] = String(def.get("display_name_cn", def.get("display_name", def_id)))
	for i in range(mini(station_order.size(), 8)):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var name_lbl := Label.new()
		name_lbl.text = "%d  %s" % [i + 1, String(lookup.get(String(station_order[i]), station_order[i]))]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
		row.add_child(name_lbl)
		var up := Button.new()
		up.text = "↑"
		up.custom_minimum_size = Vector2(22.0, 16.0)
		var idx := i
		up.pressed.connect(func() -> void: _move_station(idx, -1))
		row.add_child(up)
		var dn := Button.new()
		dn.text = "↓"
		dn.custom_minimum_size = Vector2(22.0, 16.0)
		dn.pressed.connect(func() -> void: _move_station(idx, 1))
		row.add_child(dn)
		_station_box.add_child(row)


func _change_zoom(delta: int) -> void:
	var current := SettingsService.get_default_zoom()
	var idx := 0
	for i in range(ZOOM_CHOICES.size()):
		if absf(float(ZOOM_CHOICES[i]) - current) < 0.01:
			idx = i
			break
	idx = clampi(idx + delta, 0, ZOOM_CHOICES.size() - 1)
	SettingsService.set_default_zoom(float(ZOOM_CHOICES[idx]))
	_refresh_values()


func _change_scale(delta: int) -> void:
	var current := SettingsService.get_window_scale()
	var idx := 0
	for i in range(SCALE_CHOICES.size()):
		if absf(float(SCALE_CHOICES[i]) - current) < 0.01:
			idx = i
			break
	idx = clampi(idx + delta, 0, SCALE_CHOICES.size() - 1)
	SettingsService.set_window_scale(float(SCALE_CHOICES[idx]))
	_refresh_values()


func _move_station(index: int, delta: int) -> void:
	var other := index + delta
	if other < 0 or other >= station_order.size():
		return
	var temp: Variant = station_order[index]
	station_order[index] = station_order[other]
	station_order[other] = temp
	SettingsService.set_station_order(station_order, GameState.default_station_order())
	station_order_changed.emit(station_order.duplicate())
	_rebuild_station_rows()


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
