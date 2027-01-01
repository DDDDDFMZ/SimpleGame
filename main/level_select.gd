extends Control

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const AppThemeScript := preload("res://ui/theme/app_theme.gd")

const VIEW_W := 640.0
const VIEW_H := 360.0
const NODE_W := 138.0
const NODE_H := 56.0
const TREE_TOP := 68.0
const CH01_BG_PATH := "res://assets/art/ui/ch01_region_bg.jpg"
const WORLD_BG_PATH := "res://assets/art/ui/world_map_v4_bg.jpg"

@onready var settings_panel: SettingsPanel = $SettingsPanel
@onready var origin_panel = $OriginPanel
@onready var expedition_panel = $ExpeditionPanel

var levels: Array = []
var contract_ids: Array = []
var ch2_contract_ids: Array = []
var active_chapter: int = 1
var levels_by_id: Dictionary = {}
var _ch1_btn: Button
var _ch2_btn: Button
var message: String = ""
var save_panel_open: bool = false
var pending_new_game: bool = false
var pending_contract_id: int = 0
var pending_endless: bool = false
var backups: Array = []
var selected_backup: int = 0
var save_confirm: String = ""
var selected_node: int = 0
var hovered_node: int = 0
var _node_scales: Dictionary = {}
var _node_marker_rects: Dictionary = {}
var _node_name_labels: Dictionary = {}
var _node_star_labels: Dictionary = {}
var _node_plates: Dictionary = {}
var _hover_card: PanelContainer
var _hover_title_lbl: Label
var _hover_meta_lbl: Label
var _hover_story_lbl: Label
var _hover_hint_lbl: Label
var _hover_anim: float = 0.0
var _hover_target_node: int = 0
var _bottom_dock: PanelContainer
var _endless_card_normal: StyleBox
var _endless_card_locked: StyleBox

var _header: PanelContainer
var _edge_layer: Control
var _node_layer: Control
var _node_buttons: Dictionary = {}
var _origin_lbl: Label
var _xp_lbl: Label
var _faction_lbl: Label
var _selected_hint_lbl: Label
var _favor_box: HBoxContainer
var _endless_btn: Button
var _msg_lbl: Label
var _footer_lbl: Label
var _save_overlay: Control
var _save_panel: PanelContainer
var _backup_list_box: VBoxContainer
var _save_confirm_box: PanelContainer
var _save_confirm_lbl: Label
var _back_press_ms: int = -10000
var _save_btn: Button
var _set_btn: Button
var _world_btn: Button
var _world_overlay: Control
var _world_panel: PanelContainer
var world_map_open: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = AppThemeScript.get_theme()
	for contract in GameState.get_contracts():
		contract_ids.append(int(contract))
		var level := _load_json(GameState.get_level_path(int(contract)))
		levels.append(level)
		levels_by_id[int(contract)] = level
	for ch2_id in GameState.get_chapter2_contracts():
		var cid2 := int(ch2_id)
		ch2_contract_ids.append(cid2)
		levels_by_id[cid2] = _load_json(GameState.get_level_path(cid2))
	if not contract_ids.is_empty():
		selected_node = int(contract_ids[0])
	if GameState.load_status == "recovered":
		message = "主存档损坏，已从最近备份恢复"
	elif GameState.load_status == "corrupt":
		message = "主存档损坏且无可用备份，已使用默认进度"

	_build_ui()
	_move_modals_to_front()
	_relayout()
	if get_viewport() != null and not get_viewport().size_changed.is_connected(_relayout):
		get_viewport().size_changed.connect(_relayout)
	if PlatformUIScript.is_android():
		get_tree().set_auto_accept_quit(false)

	settings_panel.closed.connect(_refresh_ui)
	origin_panel.origin_selected.connect(_on_origin_selected)
	origin_panel.closed.connect(_on_origin_panel_closed)
	expedition_panel.confirmed.connect(_on_expedition_confirmed)
	expedition_panel.closed.connect(_on_expedition_closed)
	_refresh_ui()
	var audio := _audio()
	if audio != null:
		audio.set_paused(false)
		audio.play_bgm("bgm_title_hub", 0.8)
		audio.play_ambience("amb_tavern_hearth", 1.2)

	if not GameState.origin_chosen:
		call_deferred("_open_origin_panel", false)
	elif GameState.pending_prep_contract > 0:
		var requested := GameState.consume_requested_expedition()
		if requested > 0 and GameState.is_contract_unlocked(requested):
			selected_node = requested
			call_deferred("_start_contract", requested)
	if _has_map_editor_arg() and not GameState.map_editor_auto_opened:
		GameState.map_editor_auto_opened = true
		call_deferred("_open_map_editor", true)


func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = AppThemeScript.BG_DARK
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var region_tex := AppThemeScript.load_ui_texture(CH01_BG_PATH)
	if region_tex != null:
		var region_bg := TextureRect.new()
		region_bg.name = "RegionMapBg"
		region_bg.texture = region_tex
		region_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		region_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		region_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		region_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(region_bg)
		var scrim := ColorRect.new()
		scrim.color = Color(0.05, 0.04, 0.07, 0.44)
		scrim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(scrim)

	# Top forged-iron header (50px height, strict 640px budget)
	_header = PanelContainer.new()
	_header.position = Vector2.ZERO
	_header.size = Vector2(VIEW_W, 50.0)
	_header.clip_contents = true
	AppThemeScript.apply_panel_frame(_header, AppThemeScript.BORDER_GOLD)
	add_child(_header)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 6)
	hrow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_header.add_child(hrow)

	var title_box := VBoxContainer.new()
	title_box.custom_minimum_size = Vector2(174.0, 0.0)
	title_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_box.add_theme_constant_override("separation", 0)
	hrow.add_child(title_box)

	var title_line := HBoxContainer.new()
	title_line.add_theme_constant_override("separation", 5)
	title_box.add_child(title_line)
	var title := Label.new()
	title.text = "灰港委托"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	title_line.add_child(title)
	var sub := Label.new()
	sub.text = "第一章·灰港魂账"
	sub.add_theme_font_size_override("font_size", 8)
	sub.add_theme_color_override("font_color", AppThemeScript.TEXT_BODY)
	sub.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	sub.clip_text = true
	title_line.add_child(sub)

	var lead := Label.new()
	lead.text = "灰鸦小队 · 主线 5 / 可选支线 2"
	lead.add_theme_font_size_override("font_size", 8)
	lead.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	lead.clip_text = true
	title_box.add_child(lead)

	var status_panel := PanelContainer.new()
	status_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_panel.clip_contents = true
	var sp_sb := AppThemeScript.make_panel_style(Color(0.05, 0.04, 0.08, 0.72), Color("#6E5D46"), 1, 2)
	sp_sb.content_margin_left = 6.0
	sp_sb.content_margin_right = 6.0
	sp_sb.content_margin_top = 2.0
	sp_sb.content_margin_bottom = 2.0
	status_panel.add_theme_stylebox_override("panel", sp_sb)
	hrow.add_child(status_panel)

	var status_box := VBoxContainer.new()
	status_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_box.add_theme_constant_override("separation", 1)
	status_panel.add_child(status_box)
	_origin_lbl = Label.new()
	_origin_lbl.add_theme_font_size_override("font_size", 8)
	_origin_lbl.add_theme_color_override("font_color", Color("#E6D6B5"))
	_origin_lbl.clip_text = true
	_origin_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_box.add_child(_origin_lbl)
	_xp_lbl = Label.new()
	_xp_lbl.visible = false
	_xp_lbl.add_theme_font_size_override("font_size", 8)
	_xp_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	status_box.add_child(_xp_lbl)
	_faction_lbl = Label.new()
	_faction_lbl.add_theme_font_size_override("font_size", 8)
	_faction_lbl.add_theme_color_override("font_color", Color("#A7D1C6"))
	_faction_lbl.clip_text = true
	_faction_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	status_box.add_child(_faction_lbl)

	var btn_bar := HBoxContainer.new()
	btn_bar.add_theme_constant_override("separation", 4)
	btn_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(btn_bar)

	_world_btn = Button.new()
	_world_btn.text = "世界图"
	_world_btn.tooltip_text = "世界全景地图 [M]"
	_world_btn.custom_minimum_size = Vector2(66.0, 26.0)
	_world_btn.clip_text = true
	_world_btn.add_theme_font_size_override("font_size", 8)
	AppThemeScript.apply_btn_icon(_world_btn, AppThemeScript.ICON_WORLD_MAP, 13)
	_world_btn.pressed.connect(_open_world_map)
	btn_bar.add_child(_world_btn)

	_save_btn = Button.new()
	_save_btn.text = "存档"
	_save_btn.tooltip_text = "存档与备份 [S]"
	_save_btn.custom_minimum_size = Vector2(56.0, 26.0)
	_save_btn.clip_text = true
	_save_btn.add_theme_font_size_override("font_size", 8)
	AppThemeScript.apply_btn_icon(_save_btn, AppThemeScript.ICON_SAVE, 13)
	_save_btn.pressed.connect(_open_save_panel)
	btn_bar.add_child(_save_btn)

	_set_btn = Button.new()
	_set_btn.text = "设置"
	_set_btn.tooltip_text = "显示/音频/操作设置 [O]"
	_set_btn.custom_minimum_size = Vector2(56.0, 26.0)
	_set_btn.clip_text = true
	_set_btn.add_theme_font_size_override("font_size", 8)
	AppThemeScript.apply_btn_icon(_set_btn, AppThemeScript.ICON_SETTINGS, 13)
	_set_btn.pressed.connect(_open_settings)
	btn_bar.add_child(_set_btn)

	# Lightweight tree edge drawing layer
	_edge_layer = _EdgeLayer.new()
	_edge_layer.position = Vector2.ZERO
	_edge_layer.size = Vector2(VIEW_W, VIEW_H)
	_edge_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge_layer.owner_select = self
	add_child(_edge_layer)

	_node_layer = Control.new()
	_node_layer.position = Vector2.ZERO
	_node_layer.size = Vector2(VIEW_W, VIEW_H)
	_node_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_node_layer)

	var all_node_ids: Array = contract_ids.duplicate()
	for cid2 in ch2_contract_ids:
		all_node_ids.append(int(cid2))
	for contract_id in all_node_ids:
		var cid := int(contract_id)
		var rect := _node_rect(cid)
		var btn := Button.new()
		btn.position = rect.position
		btn.size = rect.size
		btn.focus_mode = Control.FOCUS_NONE
		btn.flat = true
		var empty_sb := StyleBoxEmpty.new()
		btn.add_theme_stylebox_override("normal", empty_sb)
		btn.add_theme_stylebox_override("hover", empty_sb)
		btn.add_theme_stylebox_override("pressed", empty_sb)
		btn.add_theme_stylebox_override("focus", empty_sb)
		btn.pressed.connect(func() -> void:
			selected_node = cid
			_start_contract(cid)
		)
		btn.mouse_entered.connect(func() -> void:
			hovered_node = cid
			_hover_target_node = cid
			_update_hover_card_content(cid)
		)
		btn.mouse_exited.connect(func() -> void:
			if hovered_node == cid:
				hovered_node = 0
		)
		_node_layer.add_child(btn)

		var marker := TextureRect.new()
		marker.name = "MarkerIcon_%d" % cid
		marker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		marker.custom_minimum_size = Vector2(34.0, 34.0)
		marker.size = Vector2(34.0, 34.0)
		marker.position = Vector2((rect.size.x - 34.0) * 0.5, 0.0)
		marker.pivot_offset = Vector2(17.0, 17.0)
		marker.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		marker.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
		btn.add_child(marker)

		var plate := PanelContainer.new()
		plate.position = Vector2((rect.size.x - 96.0) * 0.5, 34.0)
		plate.size = Vector2(96.0, 22.0)
		plate.clip_contents = true
		plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var psb := AppThemeScript.make_panel_style(Color(0.08, 0.06, 0.10, 0.84), Color("#8C7248"), 1, 2)
		psb.content_margin_left = 4.0
		psb.content_margin_right = 4.0
		psb.content_margin_top = 1.0
		psb.content_margin_bottom = 1.0
		plate.add_theme_stylebox_override("panel", psb)
		btn.add_child(plate)

		var pv := VBoxContainer.new()
		pv.add_theme_constant_override("separation", 0)
		pv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		plate.add_child(pv)

		var nlbl := Label.new()
		nlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nlbl.clip_text = true
		nlbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		nlbl.add_theme_font_size_override("font_size", 8)
		nlbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
		nlbl.add_theme_constant_override("shadow_offset_y", 1)
		nlbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pv.add_child(nlbl)

		var slbl := Label.new()
		slbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		slbl.add_theme_font_size_override("font_size", 7)
		slbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
		slbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pv.add_child(slbl)

		_node_buttons[cid] = btn
		_node_marker_rects[cid] = marker
		_node_name_labels[cid] = nlbl
		_node_star_labels[cid] = slbl
		_node_plates[cid] = plate
		_node_scales[cid] = 1.0

	# Compact chapter switcher positioned cleanly below header (no overlap with header or node 1)
	var ch_bar := HBoxContainer.new()
	ch_bar.name = "ChapterSwitchBar"
	ch_bar.position = Vector2(8.0, 52.0)
	ch_bar.add_theme_constant_override("separation", 3)
	add_child(ch_bar)
	_ch1_btn = Button.new()
	_ch1_btn.name = "Chapter1Button"
	_ch1_btn.text = "第一章"
	_ch1_btn.custom_minimum_size = Vector2(54.0, 18.0)
	_ch1_btn.add_theme_font_size_override("font_size", 8)
	_ch1_btn.pressed.connect(func() -> void: set_chapter(1))
	ch_bar.add_child(_ch1_btn)
	_ch2_btn = Button.new()
	_ch2_btn.name = "Chapter2Button"
	_ch2_btn.text = "第二章·雾渊"
	_ch2_btn.custom_minimum_size = Vector2(76.0, 18.0)
	_ch2_btn.add_theme_font_size_override("font_size", 8)
	_ch2_btn.pressed.connect(func() -> void: set_chapter(2))
	ch_bar.add_child(_ch2_btn)

	# Floating hover description card (animates open when hovering a scroll/banner marker)
	_hover_card = PanelContainer.new()
	_hover_card.name = "NodeHoverCard"
	_hover_card.custom_minimum_size = Vector2(228.0, 0.0)
	_hover_card.size = Vector2(228.0, 98.0)
	_hover_card.clip_contents = true
	_hover_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_card.visible = false
	AppThemeScript.apply_panel_frame(_hover_card, AppThemeScript.BORDER_GOLD)
	add_child(_hover_card)
	var hcv := VBoxContainer.new()
	hcv.custom_minimum_size = Vector2(212.0, 0.0)
	hcv.add_theme_constant_override("separation", 2)
	hcv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hover_card.add_child(hcv)
	_hover_title_lbl = Label.new()
	_hover_title_lbl.add_theme_font_size_override("font_size", 9)
	_hover_title_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_hover_title_lbl.clip_text = true
	_hover_title_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hcv.add_child(_hover_title_lbl)
	_hover_meta_lbl = Label.new()
	_hover_meta_lbl.add_theme_font_size_override("font_size", 8)
	_hover_meta_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	_hover_meta_lbl.clip_text = true
	_hover_meta_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hcv.add_child(_hover_meta_lbl)
	_hover_story_lbl = Label.new()
	_hover_story_lbl.custom_minimum_size = Vector2(212.0, 0.0)
	_hover_story_lbl.add_theme_font_size_override("font_size", 8)
	_hover_story_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BODY)
	_hover_story_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hover_story_lbl.clip_text = false
	_hover_story_lbl.max_lines_visible = -1
	_hover_story_lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	_hover_story_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_hover_story_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hcv.add_child(_hover_story_lbl)
	_hover_hint_lbl = Label.new()
	_hover_hint_lbl.add_theme_font_size_override("font_size", 7)
	_hover_hint_lbl.add_theme_color_override("font_color", AppThemeScript.BORDER_GOLD)
	_hover_hint_lbl.text = "点击展开准备页面与完整公开情报"
	_hover_hint_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hcv.add_child(_hover_hint_lbl)

	# Unified forged-iron bottom command dock (68px height)
	_endless_card_normal = AppThemeScript.make_tex_style(AppThemeScript.HUD_CARD_NORMAL_TEX, 5, 8.0, 4.0, 8.0, 4.0, true)
	_endless_card_locked = AppThemeScript.make_tex_style(AppThemeScript.HUD_CARD_LOCKED_TEX, 5, 8.0, 4.0, 8.0, 4.0, true)

	_bottom_dock = PanelContainer.new()
	_bottom_dock.name = "BottomCommandDock"
	_bottom_dock.position = Vector2(0.0, VIEW_H - 68.0)
	_bottom_dock.size = Vector2(VIEW_W, 68.0)
	_bottom_dock.clip_contents = true
	AppThemeScript.apply_panel_frame(_bottom_dock, AppThemeScript.BORDER_GOLD)
	add_child(_bottom_dock)

	var dock_v := VBoxContainer.new()
	dock_v.add_theme_constant_override("separation", 3)
	_bottom_dock.add_child(dock_v)

	var dock_top := HBoxContainer.new()
	dock_top.add_theme_constant_override("separation", 8)
	dock_top.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dock_v.add_child(dock_top)

	var dock_left := VBoxContainer.new()
	dock_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dock_left.add_theme_constant_override("separation", 3)
	dock_top.add_child(dock_left)

	var sel_row := HBoxContainer.new()
	sel_row.add_theme_constant_override("separation", 4)
	dock_left.add_child(sel_row)
	var sel_icon_tex := AppThemeScript.make_hud_icon(AppThemeScript.ICON_SCROLL)
	if sel_icon_tex != null:
		var sel_icon := TextureRect.new()
		sel_icon.texture = sel_icon_tex
		sel_icon.custom_minimum_size = Vector2(12.0, 12.0)
		sel_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sel_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		sel_icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sel_row.add_child(sel_icon)
	_selected_hint_lbl = Label.new()
	_selected_hint_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_selected_hint_lbl.clip_text = true
	_selected_hint_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_selected_hint_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	_selected_hint_lbl.add_theme_font_size_override("font_size", 8)
	sel_row.add_child(_selected_hint_lbl)

	_favor_box = HBoxContainer.new()
	_favor_box.add_theme_constant_override("separation", 6)
	dock_left.add_child(_favor_box)

	_endless_btn = Button.new()
	_endless_btn.custom_minimum_size = Vector2(164.0, 34.0)
	_endless_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_endless_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_endless_btn.clip_text = true
	_endless_btn.add_theme_font_size_override("font_size", 8)
	AppThemeScript.apply_btn_icon(_endless_btn, AppThemeScript.ICON_ENDLESS, 14)
	_endless_btn.pressed.connect(_start_endless)
	dock_top.add_child(_endless_btn)

	var dock_foot := HBoxContainer.new()
	dock_foot.add_theme_constant_override("separation", 6)
	dock_v.add_child(dock_foot)

	_footer_lbl = Label.new()
	_footer_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_footer_lbl.clip_text = true
	_footer_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_footer_lbl.add_theme_color_override("font_color", Color("#9A90A6"))
	_footer_lbl.add_theme_font_size_override("font_size", 8)
	_update_footer_text()
	dock_foot.add_child(_footer_lbl)

	_msg_lbl = Label.new()
	_msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_msg_lbl.custom_minimum_size = Vector2(140.0, 0.0)
	_msg_lbl.clip_text = true
	_msg_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
	_msg_lbl.add_theme_font_size_override("font_size", 8)
	dock_foot.add_child(_msg_lbl)

	_build_save_modal()
	_build_world_map_modal()


func _update_footer_text() -> void:
	if _footer_lbl == null:
		return
	if PlatformUIScript.is_touch_ui():
		_footer_lbl.text = "点击节点出征 · 蓝虚线为可选支线 · 顶部可查世界图/存档/设置 · 返回键退出"
	else:
		_footer_lbl.text = "1-7 选择 · 方向键选中 · Enter 出征 · M 世界图 · E 无尽 · S 存档 · O 设置 · Esc 退出" + (" · F3 编辑器" if (OS.is_debug_build() and not PlatformUIScript.is_android()) else "")


func _build_save_modal() -> void:
	_save_overlay = Control.new()
	_save_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_save_overlay.visible = false
	add_child(_save_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_save_overlay.add_child(dim)

	_save_panel = PanelContainer.new()
	_save_panel.position = Vector2(56.0, 68.0)
	_save_panel.size = Vector2(528.0, 242.0)
	AppThemeScript.apply_panel_frame(_save_panel, AppThemeScript.BORDER_GOLD)
	_save_overlay.add_child(_save_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_save_panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)

	var hdr := HBoxContainer.new()
	box.add_child(hdr)
	var t := Label.new()
	t.text = "存档与备份"
	t.add_theme_font_size_override("font_size", 12)
	t.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(t)
	var path_lbl := Label.new()
	path_lbl.text = "主档：user://save.json"
	path_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	hdr.add_child(path_lbl)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(scroll)
	_backup_list_box = VBoxContainer.new()
	_backup_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_backup_list_box.add_theme_constant_override("separation", 2)
	scroll.add_child(_backup_list_box)

	_save_confirm_box = PanelContainer.new()
	_save_confirm_box.visible = false
	_save_confirm_box.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(AppThemeScript.BG_PANEL, AppThemeScript.TEXT_RED, 1))
	box.add_child(_save_confirm_box)
	var crow := HBoxContainer.new()
	crow.add_theme_constant_override("separation", 8)
	_save_confirm_box.add_child(crow)
	_save_confirm_lbl = Label.new()
	_save_confirm_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_confirm_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	crow.add_child(_save_confirm_lbl)
	var yes_btn := Button.new()
	yes_btn.text = "确认"
	yes_btn.custom_minimum_size = Vector2(72.0, 20.0)
	yes_btn.pressed.connect(_execute_save_confirm)
	crow.add_child(yes_btn)
	var no_btn := Button.new()
	no_btn.text = "取消"
	no_btn.custom_minimum_size = Vector2(72.0, 20.0)
	no_btn.pressed.connect(func() -> void:
		save_confirm = ""
		_refresh_save_panel()
	)
	crow.add_child(no_btn)

	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 6)
	box.add_child(foot)
	var mk_btn := Button.new()
	mk_btn.text = "立即备份"
	mk_btn.custom_minimum_size = Vector2(88.0, 22.0)
	mk_btn.pressed.connect(func() -> void:
		var bp := GameState.backup_progress("manual")
		message = "已创建备份" if bp != "" else "暂无主存档可备份"
		backups = GameState.list_backups()
		_refresh_save_panel()
		_refresh_ui()
	)
	foot.add_child(mk_btn)

	var rest_btn := Button.new()
	rest_btn.text = "恢复所选"
	rest_btn.custom_minimum_size = Vector2(88.0, 22.0)
	rest_btn.pressed.connect(func() -> void:
		if not backups.is_empty():
			save_confirm = "restore"
			_refresh_save_panel()
	)
	foot.add_child(rest_btn)

	var new_btn := Button.new()
	new_btn.text = "新存档"
	new_btn.custom_minimum_size = Vector2(88.0, 22.0)
	new_btn.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
	new_btn.pressed.connect(func() -> void:
		save_confirm = "new"
		_refresh_save_panel()
	)
	foot.add_child(new_btn)

	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(sp)

	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(88.0, 22.0)
	close_btn.pressed.connect(func() -> void:
		save_panel_open = false
		save_confirm = ""
		_save_overlay.visible = false
	)
	foot.add_child(close_btn)


func _build_world_map_modal() -> void:
	_world_overlay = Control.new()
	_world_overlay.name = "WorldMapOverlay"
	_world_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_world_overlay.visible = false
	add_child(_world_overlay)

	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_world_overlay.add_child(dim)

	_world_panel = PanelContainer.new()
	_world_panel.position = Vector2(24.0, 18.0)
	_world_panel.size = Vector2(592.0, 324.0)
	AppThemeScript.apply_panel_frame(_world_panel, AppThemeScript.BORDER_GOLD)
	_world_overlay.add_child(_world_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 8)
	margin.add_theme_constant_override("margin_top", 6)
	margin.add_theme_constant_override("margin_bottom", 6)
	_world_panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	margin.add_child(box)

	var hdr := HBoxContainer.new()
	box.add_child(hdr)
	var title := Label.new()
	title.text = "《灰港契约：雾潮纪元》次大陆全景 ｜ 比例尺 1 : 5,000,000"
	title.add_theme_font_size_override("font_size", 11)
	title.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(title)
	var close_btn := Button.new()
	close_btn.text = "关闭"
	close_btn.custom_minimum_size = Vector2(56.0, 22.0)
	close_btn.pressed.connect(_close_world_map)
	hdr.add_child(close_btn)

	var map_frame := Control.new()
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_frame.clip_contents = true
	box.add_child(map_frame)

	var world_tex := AppThemeScript.load_ui_texture(WORLD_BG_PATH)
	if world_tex != null:
		var world_img := TextureRect.new()
		world_img.name = "WorldMapTexture"
		world_img.texture = world_tex
		world_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		world_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		world_img.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		map_frame.add_child(world_img)

	var note := Label.new()
	note.text = "▶ 当前已开放：第 1 章《灰港魂账》（灰港—雾沼 30×17 km 战区） ｜ 第 2–10 章规划中"
	note.add_theme_font_size_override("font_size", 9)
	note.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	box.add_child(note)


func _open_world_map() -> void:
	_play_ui("ui_panel_open")
	save_panel_open = false
	save_confirm = ""
	if _save_overlay != null:
		_save_overlay.visible = false
	world_map_open = true
	if _world_overlay != null:
		_world_overlay.visible = true


func _close_world_map() -> void:
	if not world_map_open:
		return
	_play_ui("ui_panel_close")
	world_map_open = false
	if _world_overlay != null:
		_world_overlay.visible = false


func _move_modals_to_front() -> void:
	for modal in [_hover_card, _world_overlay, settings_panel, origin_panel, expedition_panel]:
		if modal != null:
			move_child(modal, get_child_count() - 1)


func _process(delta: float) -> void:
	for cid in _node_marker_rects:
		var marker: TextureRect = _node_marker_rects[cid]
		var is_active := int(cid) == hovered_node or (hovered_node == 0 and int(cid) == selected_node)
		var target_sc := 1.16 if int(cid) == hovered_node else (1.06 if is_active else 1.0)
		var cur_sc := lerpf(float(_node_scales.get(cid, 1.0)), target_sc, minf(1.0, delta * 12.0))
		_node_scales[cid] = cur_sc
		marker.scale = Vector2(cur_sc, cur_sc)
	var modal_busy: bool = world_map_open or save_panel_open or (settings_panel != null and settings_panel.visible) or (origin_panel != null and origin_panel.visible) or (expedition_panel != null and expedition_panel.visible)
	var want_card: bool = hovered_node > 0 and not modal_busy
	_hover_anim = clampf(_hover_anim + (delta * 8.0 if want_card else -delta * 10.0), 0.0, 1.0)
	if _hover_card != null:
		if _hover_anim <= 0.01:
			_hover_card.visible = false
		else:
			_hover_card.visible = true
			var e := 1.0 - pow(1.0 - _hover_anim, 3.0)
			_hover_card.modulate = Color(1.0, 1.0, 1.0, e)
			_hover_card.size = Vector2(228.0, lerpf(32.0, 98.0, e))
			_position_hover_card(_hover_target_node)


func _update_hover_card_content(cid: int) -> void:
	if _hover_card == null or cid <= 0:
		return
	var info := GameState.expedition_info(cid)
	if info.is_empty():
		return
	var is_opt := bool(info.get("optional", false))
	var unlocked := GameState.is_contract_unlocked(cid)
	var cleared := bool(info.get("cleared", false))
	var stars := int(info.get("stars", 0))
	var tag := "[支线]" if is_opt else "[主线]"
	var star_txt := "★".repeat(stars) + "☆".repeat(maxi(0, 3 - stars))
	_hover_title_lbl.text = "%s %s  %s" % [tag, String(info.get("title", "")), star_txt]
	_hover_meta_lbl.text = "%s · %d波 · 起始%d金 · 基地%d" % [
		String(info.get("map_name", "")), int(info.get("waves", 0)), int(info.get("starting_gold", 0)), int(info.get("base_hp", 20))
	]
	if cleared:
		_hover_story_lbl.text = "【已通关·完整卷宗已解锁】" + _truncate(String(info.get("story_full_cn", "")), 46)
	elif unlocked:
		_hover_story_lbl.text = "【预告】" + _truncate(String(info.get("story_preview_cn", "")), 52)
	else:
		_hover_story_lbl.text = "未解锁（前置：%s）\n" % _requires_text(GameState.campaign_node(cid)) + _truncate(String(info.get("story_preview_cn", "")), 40)
	_hover_hint_lbl.text = "点击打开出征准备与全部公开情报" if unlocked else "完成前置委托后可出征"
	_position_hover_card(cid)


func _position_hover_card(cid: int) -> void:
	if _hover_card == null or cid <= 0:
		return
	var vp := PlatformUIScript.viewport_size(self)
	var safe := PlatformUIScript.safe_margins(self)
	var sl := float(safe["left"])
	var st := float(safe["top"])
	var sr := float(safe["right"])
	var sb := float(safe["bottom"])
	var nrect := _node_rect(cid)
	var world_rect := Rect2(_node_layer.position + nrect.position, nrect.size)
	var cw := maxf(_hover_card.size.x, _hover_card.get_combined_minimum_size().x)
	var ch := maxf(98.0, maxf(_hover_card.size.y, _hover_card.get_combined_minimum_size().y))
	var px := world_rect.end.x + 6.0
	if px + cw > vp.x - sr - 8.0:
		px = world_rect.position.x - cw - 6.0
	px = clampf(px, sl + 8.0, maxf(sl + 8.0, vp.x - sr - cw - 8.0))
	var py := clampf(world_rect.position.y - 10.0, st + 54.0, maxf(st + 54.0, vp.y - sb - 72.0 - ch))
	_hover_card.position = Vector2(px, py)


func queue_redraw_compat() -> void:
	_refresh_ui()


func set_chapter(chapter: int) -> void:
	if chapter == 2 and ch2_contract_ids.is_empty():
		return
	active_chapter = 2 if chapter == 2 else 1
	hovered_node = 0
	if active_chapter == 2 and not ch2_contract_ids.is_empty():
		selected_node = int(ch2_contract_ids[0])
	elif not contract_ids.is_empty():
		selected_node = int(contract_ids[0])
	_refresh_ui()
	if _edge_layer != null:
		_edge_layer.queue_redraw()


func _refresh_ui() -> void:
	if _origin_lbl == null:
		return
	_origin_lbl.text = "旧职：%s · 凯尔 Lv.%d (%d/%d)" % [GameState.origin_name(), GameState.hero_level, GameState.hero_xp, GameState.hero_xp_to_next()]
	_xp_lbl.text = "XP %d/%d" % [GameState.hero_xp, GameState.hero_xp_to_next()]
	_faction_lbl.text = _faction_line()
	_msg_lbl.text = message
	if _ch1_btn != null:
		_ch1_btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(
			AppThemeScript.BG_BUTTON_ACTIVE if active_chapter == 1 else AppThemeScript.BG_BUTTON,
			AppThemeScript.BORDER_GOLD if active_chapter == 1 else AppThemeScript.BORDER_MUTED, 1
		))
	if _ch2_btn != null:
		_ch2_btn.visible = not ch2_contract_ids.is_empty()
		_ch2_btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(
			AppThemeScript.BG_BUTTON_ACTIVE if active_chapter == 2 else AppThemeScript.BG_BUTTON,
			AppThemeScript.BORDER_GOLD if active_chapter == 2 else AppThemeScript.BORDER_MUTED, 1
		))

	for cid in _node_buttons:
		var cid_i := int(cid)
		var btn: Button = _node_buttons[cid]
		var in_active_ch: bool = (active_chapter == 2 and ch2_contract_ids.has(cid_i)) or (active_chapter == 1 and contract_ids.has(cid_i))
		btn.visible = in_active_ch
		if not in_active_ch:
			continue
		var marker: TextureRect = _node_marker_rects[cid]
		var nlbl: Label = _node_name_labels[cid]
		var slbl: Label = _node_star_labels[cid]
		var plate: PanelContainer = _node_plates[cid]
		var node := GameState.campaign_node(cid_i)
		var level: Dictionary = levels_by_id.get(cid_i, {})
		var unlocked := GameState.is_contract_unlocked(cid_i)
		var stars := GameState.star_for(cid_i)
		var cleared := stars > 0
		var selected := cid_i == selected_node
		var title := String(node.get("title_cn", ""))
		if title == "":
			title = String(level.get("name_cn", level.get("name", "委托 %d" % cid_i)))
		var is_opt := bool(node.get("optional", false))
		var is_boss := cid_i == 5 or int(node.get("tier", 1)) >= 3
		var marker_idx := AppThemeScript.MARKER_SCROLL_LOCKED
		if unlocked:
			if is_boss:
				marker_idx = AppThemeScript.MARKER_BANNER_BOSS
			elif is_opt:
				marker_idx = AppThemeScript.MARKER_BANNER_OPT_DONE if cleared else AppThemeScript.MARKER_BANNER_OPT_OPEN
			else:
				marker_idx = AppThemeScript.MARKER_SCROLL_DONE if cleared else AppThemeScript.MARKER_SCROLL_OPEN
		marker.texture = AppThemeScript.make_campaign_marker(marker_idx)
		marker.modulate = Color.WHITE if unlocked else Color(0.82, 0.80, 0.86, 0.90)
		var bg_col := Color("#221D1A", 0.88)
		var border := Color("#5A4D3E")
		if unlocked and is_boss:
			bg_col = Color("#311818", 0.92)
			border = Color("#D96852")
		elif unlocked and is_opt:
			bg_col = Color("#1B2A29", 0.90)
			border = Color("#6AB8AE")
		elif unlocked and cleared:
			bg_col = Color("#332619", 0.92)
			border = Color("#D9A84E")
		elif unlocked:
			bg_col = Color("#2B2118", 0.92)
			border = Color("#C89B54")
		if selected:
			border = Color("#F5D46B")
		var psb := AppThemeScript.make_panel_style(bg_col, border, 2 if selected else 1, 2)
		psb.content_margin_left = 4.0
		psb.content_margin_right = 4.0
		psb.content_margin_top = 1.0
		psb.content_margin_bottom = 1.0
		plate.add_theme_stylebox_override("panel", psb)
		nlbl.text = title
		var title_col := Color("#9E9284") if not unlocked else (Color("#C2F0E6") if is_opt else (Color("#FFE2D4") if is_boss else Color("#F7E8C8")))
		nlbl.add_theme_color_override("font_color", title_col)
		var star_text := "★".repeat(stars) + "☆".repeat(maxi(0, 3 - stars))
		slbl.text = (star_text if cleared else ("支线可选" if is_opt else "主线可接")) if unlocked else "未解锁"
		var sub_col := Color("#F5D46B") if cleared else (Color("#76C8BF") if (unlocked and is_opt) else (Color("#C8B48E") if unlocked else Color("#7A6E62")))
		slbl.add_theme_color_override("font_color", sub_col)
		btn.disabled = false

	var sel_node := GameState.campaign_node(selected_node)
	_selected_hint_lbl.text = "" if sel_node.is_empty() else "选中：%s · 发布：%s · 前置：%s" % [
		String(sel_node.get("title_cn", "")), _issuer_text(sel_node), _requires_text(sel_node)
	]

	for c in _favor_box.get_children():
		c.queue_free()
	var guild_ids: Array = GameState.game_data.guild_order if GameState.game_data != null else ["iron", "verdant", "arcane"]
	for gid in guild_ids:
		var gstr := String(gid)
		var pill := PanelContainer.new()
		var g_sb := AppThemeScript.make_panel_style(Color(0.06, 0.05, 0.09, 0.80), Color("#6E5D46"), 1, 2)
		g_sb.content_margin_left = 5.0
		g_sb.content_margin_right = 5.0
		g_sb.content_margin_top = 1.0
		g_sb.content_margin_bottom = 1.0
		pill.add_theme_stylebox_override("panel", g_sb)
		var lbl := Label.new()
		lbl.text = "%s Lv.%d  %d/%d" % [GameState.guild_short_name(gstr), GameState.favor_level(gstr), int(GameState.guild_favor.get(gstr, 0)), GameState.favor_next_threshold(gstr)]
		lbl.add_theme_color_override("font_color", Color("#DFD2B5"))
		lbl.add_theme_font_size_override("font_size", 8)
		pill.add_child(lbl)
		_favor_box.add_child(pill)

	var best := GameState.best_endless
	var detail := ("最佳 %d 分 · %d 波" % [int(best.get("score", 0)), int(best.get("waves", 0))]) if GameState.endless_unlocked else "通关终局后解锁"
	_endless_btn.text = "无尽悬赏 [E]\n%s" % detail
	var e_style: StyleBox = _endless_card_normal if GameState.endless_unlocked else _endless_card_locked
	if e_style != null:
		_endless_btn.add_theme_stylebox_override("normal", e_style)
	_endless_btn.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD if GameState.endless_unlocked else Color("#8A8498"))
	_edge_layer.queue_redraw()


func _refresh_save_panel() -> void:
	_save_overlay.visible = save_panel_open
	if not save_panel_open:
		return
	for c in _backup_list_box.get_children():
		c.queue_free()
	if backups.is_empty():
		var empty := Label.new()
		empty.text = "暂无备份文件"
		empty.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
		_backup_list_box.add_child(empty)
	else:
		for i in range(mini(backups.size(), 8)):
			var entry: Dictionary = backups[i]
			var btn := Button.new()
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.custom_minimum_size = Vector2(0.0, 22.0)
			btn.text = "%s  ·  v%d  ·  ★%d" % [String(entry.get("name", "")), int(entry.get("version", 0)), int(entry.get("stars", 0))]
			if i == selected_backup:
				btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(AppThemeScript.BG_BUTTON_ACTIVE, AppThemeScript.BORDER_GOLD, 1))
			var idx := i
			btn.pressed.connect(func() -> void:
				selected_backup = idx
				_refresh_save_panel()
			)
			_backup_list_box.add_child(btn)
	_save_confirm_box.visible = save_confirm != ""
	if save_confirm != "":
		_save_confirm_lbl.text = "确认%s？此操作会先备份当前进度。" % ("新存档" if save_confirm == "new" else "恢复所选备份")


func _execute_save_confirm() -> void:
	var action := save_confirm
	save_confirm = ""
	if action == "restore" and selected_backup >= 0 and selected_backup < backups.size():
		var ok := GameState.restore_backup(String(backups[selected_backup].get("path", "")))
		message = "已恢复备份" if ok else "恢复失败"
		save_panel_open = false
		_save_overlay.visible = false
		_refresh_ui()
	elif action == "new":
		save_panel_open = false
		_save_overlay.visible = false
		pending_new_game = true
		_open_origin_panel(true)


func _has_map_editor_arg() -> bool:
	return "--map-editor" in OS.get_cmdline_args() or "--map-editor" in OS.get_cmdline_user_args()


func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _faction_line() -> String:
	if not GameState.factions_unlocked:
		return "势力：完成节点 2 后解锁"
	if GameState.game_data == null:
		return "势力：未开启"
	var parts: Array = []
	for faction_id in GameState.game_data.faction_order:
		parts.append("%s R%d" % [GameState.faction_name(String(faction_id)), GameState.faction_rank(String(faction_id))])
	return "势力：" + " · ".join(PackedStringArray(parts))


func _issuer_text(node: Dictionary) -> String:
	var issuer_type := String(node.get("issuer_type", "neutral"))
	var allowed: Array = node.get("allowed_patrons", [])
	if issuer_type == "faction":
		if not allowed.is_empty():
			var names: Array = []
			for faction_id in allowed:
				names.append(GameState.faction_name(String(faction_id)))
			return "/".join(PackedStringArray(names))
		return GameState.faction_name(String(node.get("issuer_id", "")))
	if issuer_type == "origin_guild":
		return GameState.guild_name(GameState.origin_guild_id())
	if issuer_type == "other_guild":
		return GameState.guild_name(GameState.other_guild_id())
	if issuer_type == "guild":
		return GameState.guild_name(String(node.get("issuer_id", "")))
	return "无派系"


func _requires_text(node: Dictionary) -> String:
	var parts: Array = []
	for required_id in node.get("requires", []):
		parts.append(str(int(required_id)))
	return "、".join(PackedStringArray(parts)) if not parts.is_empty() else "无"


func _node_rect(contract_id: int) -> Rect2:
	var node := GameState.campaign_node(contract_id)
	if node.is_empty():
		var index := contract_ids.find(contract_id)
		return Rect2(40.0 + maxi(0, index) * 180.0, TREE_TOP + 60.0, NODE_W, NODE_H)
	return Rect2(float(node.get("x", 40.0)), float(node.get("y", TREE_TOP)), NODE_W, NODE_H)


func _truncate(text: String, limit: int) -> String:
	if text.length() <= limit:
		return text
	return text.substr(0, limit - 1) + "…"


func _open_save_panel() -> void:
	_play_ui("ui_panel_open")
	save_panel_open = true
	save_confirm = ""
	backups = GameState.list_backups()
	selected_backup = 0
	_refresh_save_panel()


func _open_settings() -> void:
	_play_ui("ui_click")
	save_panel_open = false
	save_confirm = ""
	if _save_overlay != null:
		_save_overlay.visible = false
	settings_panel.open(0)


func _open_origin_panel(allow_cancel: bool) -> void:
	origin_panel.open(GameState.origin_id if pending_new_game else "", allow_cancel)


func _on_origin_selected(origin_id: String) -> void:
	if pending_new_game:
		pending_new_game = false
		if GameState.new_game(origin_id):
			message = "已开启新存档：%s" % GameState.origin_name()
		else:
			message = "新存档创建失败"
	else:
		GameState.set_origin(origin_id)
		message = "已选择旧职：%s" % GameState.origin_name()
	_refresh_ui()


func _on_origin_panel_closed() -> void:
	pending_new_game = false
	_refresh_ui()


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if origin_panel.visible or expedition_panel.visible or settings_panel.visible:
		return
	if world_map_open:
		if event.keycode == KEY_ESCAPE or event.keycode == KEY_M:
			_close_world_map()
		return
	if save_panel_open:
		if event.keycode == KEY_ESCAPE:
			save_panel_open = false
			save_confirm = ""
			_save_overlay.visible = false
		return
	match event.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7:
			var index: int = event.keycode - KEY_1
			if index >= 0 and index < contract_ids.size():
				selected_node = int(contract_ids[index])
				_start_contract(int(contract_ids[index]))
		KEY_M:
			_open_world_map()
		KEY_LEFT, KEY_UP:
			_move_selection(-1)
		KEY_RIGHT, KEY_DOWN:
			_move_selection(1)
		KEY_ENTER, KEY_KP_ENTER:
			_start_contract(selected_node)
		KEY_E:
			_start_endless()
		KEY_S:
			_open_save_panel()
		KEY_O:
			_open_settings()
		KEY_F3:
			_open_map_editor()
		KEY_ESCAPE:
			get_tree().quit()


func _move_selection(delta: int) -> void:
	if contract_ids.is_empty():
		return
	var index := contract_ids.find(selected_node)
	if index < 0:
		index = 0
	selected_node = int(contract_ids[posmod(index + delta, contract_ids.size())])
	_play_ui("ui_click")
	_refresh_ui()


func _relayout() -> void:
	if _header == null:
		return
	var vp := PlatformUIScript.viewport_size(self)
	var safe := PlatformUIScript.safe_margins(self)
	var sl := float(safe["left"])
	var st := float(safe["top"])
	var sr := float(safe["right"])
	var sb := float(safe["bottom"])
	var usable_w := maxf(VIEW_W - 20.0, vp.x - sl - sr)
	_header.position = Vector2(sl, st)
	_header.size = Vector2(usable_w, 50.0)
	var foot_h := 68.0
	var foot_y := vp.y - sb
	if _bottom_dock != null:
		_bottom_dock.position = Vector2(sl, foot_y - foot_h)
		_bottom_dock.size = Vector2(usable_w, foot_h)
	var mid_h := maxf(220.0, foot_y - foot_h - (st + 50.0))
	var tree_x := sl + (usable_w - VIEW_W) * 0.5
	var tree_y := st + 50.0 + (mid_h - 220.0) * 0.5 - 50.0
	_edge_layer.position = Vector2(tree_x, tree_y)
	_node_layer.position = Vector2(tree_x, tree_y)
	if _save_panel != null:
		var sw := minf(528.0, usable_w - 24.0)
		var sh := minf(242.0, vp.y - st - sb - 24.0)
		_save_panel.size = Vector2(sw, sh)
		_save_panel.position = Vector2(sl + (usable_w - sw) * 0.5, st + (vp.y - st - sb - sh) * 0.5)
	if _world_panel != null:
		var ww := minf(592.0, usable_w - 16.0)
		var wh := minf(324.0, vp.y - st - sb - 16.0)
		_world_panel.size = Vector2(ww, wh)
		_world_panel.position = Vector2(sl + (usable_w - ww) * 0.5, st + (vp.y - st - sb - wh) * 0.5)
	if _world_btn != null:
		_world_btn.text = "世界图"
	if _save_btn != null:
		_save_btn.text = "存档"
	if _set_btn != null:
		_set_btn.text = "设置"
	_update_footer_text()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back_request()


func _handle_back_request() -> void:
	if settings_panel.visible:
		settings_panel.close()
		return
	if expedition_panel.visible:
		expedition_panel.close()
		return
	if origin_panel.visible:
		if origin_panel.allow_cancel:
			origin_panel.close()
		return
	if world_map_open:
		_close_world_map()
		return
	if save_panel_open:
		save_panel_open = false
		save_confirm = ""
		_save_overlay.visible = false
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms - _back_press_ms <= 2000:
		get_tree().quit()
		return
	_back_press_ms = now_ms
	message = "再按一次返回键退出游戏"
	_refresh_ui()


func _open_map_editor(force := false) -> void:
	if PlatformUIScript.is_android() and not force:
		message = "地图编辑器仅在桌面端开放"
		_refresh_ui()
		return
	if not force and not OS.is_debug_build():
		message = "按 F3 只在调试版开放；发行版用 --map-editor 启动"
		_refresh_ui()
		return
	get_tree().change_scene_to_file("res://main/map_editor.tscn")


func _start_contract(contract_id: int) -> void:
	selected_node = contract_id
	if not GameState.is_contract_unlocked(contract_id):
		message = "前置委托尚未完成"
		_refresh_ui()
		return
	pending_contract_id = contract_id
	pending_endless = false
	expedition_panel.open(contract_id, GameState.selected_patron, GameState.selected_contract_term, GameState.selected_support_units)
	_refresh_ui()


func _begin_contract(contract_id: int) -> void:
	if not GameState.select_contract(contract_id):
		message = "该委托尚未解锁"
		_refresh_ui()
		return
	get_tree().change_scene_to_file("res://scenes/battle.tscn")


func _on_expedition_confirmed(patron_id: String, term_id: String, support_ids: Array) -> void:
	if not GameState.set_patron(patron_id):
		message = "委托方无效"
		_refresh_ui()
		return
	if patron_id == "freeports" and not GameState.set_contract_term(term_id):
		message = "商约无效"
		_refresh_ui()
		return
	GameState.set_support_selection(support_ids)
	if pending_endless:
		pending_endless = false
		pending_contract_id = 0
		if not GameState.select_endless():
			message = "通关终局委托后解锁无尽"
			_refresh_ui()
			return
		get_tree().change_scene_to_file("res://scenes/battle.tscn")
		return
	var contract_id := pending_contract_id
	pending_contract_id = 0
	_begin_contract(contract_id)


func _on_expedition_closed() -> void:
	pending_contract_id = 0
	pending_endless = false
	_refresh_ui()


func _start_endless() -> void:
	if not GameState.endless_unlocked:
		message = "通关终局委托后解锁无尽"
		_refresh_ui()
		return
	pending_endless = true
	pending_contract_id = 0
	expedition_panel.open_endless(GameState.selected_support_units)
	_refresh_ui()


class _EdgeLayer extends Control:
	var owner_select: Control
	func _draw() -> void:
		if owner_select == null or GameState.game_data == null:
			return
		var edges: Array = GameState.game_data.chapter2_edges if owner_select.active_chapter == 2 else GameState.game_data.campaign_edges
		for edge in edges:
			var from_id := int(edge[0])
			var to_id := int(edge[1])
			var from_node := GameState.campaign_node(from_id)
			var to_node := GameState.campaign_node(to_id)
			var is_opt := bool(from_node.get("optional", false)) or bool(to_node.get("optional", false))
			var from_rect: Rect2 = owner_select._node_rect(from_id)
			var to_rect: Rect2 = owner_select._node_rect(to_id)
			var start := from_rect.position + Vector2(from_rect.size.x * 0.5, 18.0)
			var finish := to_rect.position + Vector2(to_rect.size.x * 0.5, 18.0)
			if is_opt:
				var ocol := Color("#69B8B2") if GameState.star_for(from_id) > 0 else Color("#4A6668")
				draw_dashed_line(start, finish, ocol, 1.8, 5.0)
			else:
				var color := Color("#D9A441") if (GameState.star_for(from_id) > 0 and GameState.star_for(to_id) > 0) else Color("#8A7658")
				draw_line(start, finish, Color(0.06, 0.04, 0.07, 0.78), 4.0)
				draw_line(start, finish, color, 2.0)


func _audio() -> Node:
	return get_node_or_null("/root/AudioService")


func _play_ui(sfx_id: String) -> void:
	var audio := _audio()
	if audio != null:
		audio.play_ui(sfx_id)
