extends Control

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const AppThemeScript := preload("res://ui/theme/app_theme.gd")

const VIEW_W := 640.0
const VIEW_H := 360.0
const NODE_W := 150.0
const NODE_H := 68.0
const TREE_TOP := 74.0

@onready var settings_panel: SettingsPanel = $SettingsPanel
@onready var origin_panel = $OriginPanel
@onready var expedition_panel = $ExpeditionPanel

var levels: Array = []
var contract_ids: Array = []
var levels_by_id: Dictionary = {}
var message: String = ""
var save_panel_open: bool = false
var pending_new_game: bool = false
var pending_contract_id: int = 0
var pending_endless: bool = false
var backups: Array = []
var selected_backup: int = 0
var save_confirm: String = ""
var selected_node: int = 0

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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	theme = AppThemeScript.get_theme()
	for contract in GameState.get_contracts():
		contract_ids.append(int(contract))
		var level := _load_json(GameState.get_level_path(int(contract)))
		levels.append(level)
		levels_by_id[int(contract)] = level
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

	# Top header
	_header = PanelContainer.new()
	_header.position = Vector2.ZERO
	_header.size = Vector2(VIEW_W, 62.0)
	_header.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(AppThemeScript.BG_HEADER, AppThemeScript.BORDER_MUTED, 1, 0))
	add_child(_header)

	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	_header.add_child(hrow)

	var title_box := VBoxContainer.new()
	title_box.custom_minimum_size = Vector2(310.0, 0.0)
	title_box.add_theme_constant_override("separation", 1)
	hrow.add_child(title_box)

	var title_line := HBoxContainer.new()
	title_line.add_theme_constant_override("separation", 8)
	title_box.add_child(title_line)
	var title := Label.new()
	title.text = "灰港委托"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	title_line.add_child(title)
	var sub := Label.new()
	sub.text = "灰鸦小队 · 冒险者协会委托板"
	sub.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
	sub.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	title_line.add_child(sub)

	var lead := Label.new()
	lead.text = "沿着委托树推进；前期只接旧职工会的活。"
	lead.add_theme_font_size_override("font_size", 9)
	lead.add_theme_color_override("font_color", AppThemeScript.TEXT_BODY)
	title_box.add_child(lead)

	var status_box := VBoxContainer.new()
	status_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_box.add_theme_constant_override("separation", 1)
	hrow.add_child(status_box)
	_origin_lbl = Label.new()
	_origin_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	status_box.add_child(_origin_lbl)
	_xp_lbl = Label.new()
	_xp_lbl.add_theme_font_size_override("font_size", 7)
	_xp_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	status_box.add_child(_xp_lbl)
	_faction_lbl = Label.new()
	_faction_lbl.add_theme_font_size_override("font_size", 7)
	_faction_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	status_box.add_child(_faction_lbl)

	_save_btn = Button.new()
	_save_btn.text = "存档" if PlatformUIScript.is_touch_ui() else "存档 [S]"
	_save_btn.custom_minimum_size = Vector2(56.0, 26.0)
	_save_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_save_btn.pressed.connect(_open_save_panel)
	hrow.add_child(_save_btn)

	_set_btn = Button.new()
	_set_btn.text = "设置" if PlatformUIScript.is_touch_ui() else "设置 [O]"
	_set_btn.custom_minimum_size = Vector2(56.0, 26.0)
	_set_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_set_btn.pressed.connect(_open_settings)
	hrow.add_child(_set_btn)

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

	for contract_id in contract_ids:
		var cid := int(contract_id)
		var rect := _node_rect(cid)
		var btn := Button.new()
		btn.position = rect.position
		btn.size = rect.size
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.pressed.connect(func() -> void:
			selected_node = cid
			_start_contract(cid)
		)
		_node_layer.add_child(btn)
		_node_buttons[cid] = btn

	# Bottom status & endless bar
	_selected_hint_lbl = Label.new()
	_selected_hint_lbl.position = Vector2(30.0, 278.0)
	_selected_hint_lbl.size = Vector2(390.0, 16.0)
	_selected_hint_lbl.add_theme_font_size_override("font_size", 7)
	add_child(_selected_hint_lbl)

	_favor_box = HBoxContainer.new()
	_favor_box.position = Vector2(30.0, 298.0)
	_favor_box.size = Vector2(390.0, 20.0)
	_favor_box.add_theme_constant_override("separation", 10)
	add_child(_favor_box)

	_endless_btn = Button.new()
	_endless_btn.position = Vector2(430.0, 294.0)
	_endless_btn.size = Vector2(180.0, 30.0)
	_endless_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_endless_btn.pressed.connect(_start_endless)
	add_child(_endless_btn)

	_msg_lbl = Label.new()
	_msg_lbl.position = Vector2(330.0, 326.0)
	_msg_lbl.size = Vector2(290.0, 14.0)
	_msg_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_RED)
	_msg_lbl.add_theme_font_size_override("font_size", 8)
	add_child(_msg_lbl)

	_footer_lbl = Label.new()
	_footer_lbl.position = Vector2(30.0, 338.0)
	_footer_lbl.size = Vector2(580.0, 16.0)
	_footer_lbl.add_theme_color_override("font_color", Color("#6B6B6B"))
	_update_footer_text()
	add_child(_footer_lbl)

	_build_save_modal()


func _update_footer_text() -> void:
	if _footer_lbl == null:
		return
	if PlatformUIScript.is_touch_ui():
		_footer_lbl.text = "点击委托节点出征 · 顶部可管理存档与设置 · 通关终局解锁无尽悬赏 · 返回键退出"
	else:
		_footer_lbl.text = "1-5 选择 · 方向键选中 · Enter 出征 · E 无尽 · S 存档/备份 · O 设置 · Esc 退出" + (" · F3 地图编辑器（调试）" if (OS.is_debug_build() and not PlatformUIScript.is_android()) else "")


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
	_save_panel.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(Color(0.06, 0.05, 0.09, 0.99), AppThemeScript.BORDER_GOLD, 2))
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


func _move_modals_to_front() -> void:
	for modal in [settings_panel, origin_panel, expedition_panel]:
		if modal != null:
			move_child(modal, get_child_count() - 1)


func queue_redraw_compat() -> void:
	_refresh_ui()


func _refresh_ui() -> void:
	if _origin_lbl == null:
		return
	_origin_lbl.text = "旧职：%s · 凯尔 Lv.%d" % [GameState.origin_name(), GameState.hero_level]
	_xp_lbl.text = "XP %d/%d" % [GameState.hero_xp, GameState.hero_xp_to_next()]
	_faction_lbl.text = _faction_line()
	_msg_lbl.text = message

	for cid in _node_buttons:
		var btn: Button = _node_buttons[cid]
		var node := GameState.campaign_node(int(cid))
		var level: Dictionary = levels_by_id.get(int(cid), {})
		var unlocked := GameState.is_contract_unlocked(int(cid))
		var stars := GameState.star_for(int(cid))
		var selected := int(cid) == selected_node
		var title := String(node.get("title_cn", ""))
		if title == "":
			title = String(level.get("name_cn", level.get("name", "委托 %d" % int(cid))))
		var star_text := "★".repeat(stars) + "☆".repeat(maxi(0, 3 - stars))
		var tier := int(node.get("tier", 1))
		var status := "T%d·完成" % tier if stars > 0 else ("T%d·可接" % tier if unlocked else "T%d·需 %s" % [tier, _requires_text(node)])
		var brief := _truncate(String(level.get("brief_cn", level.get("brief", ""))), 18)
		btn.text = "%s\n发布：%s\n%s  %s\n%s" % [title, _issuer_text(node), star_text, status, brief]
		btn.disabled = false
		var border := Color("#F0C75E") if selected else (AppThemeScript.TEXT_BLUE if stars > 0 else AppThemeScript.BORDER_MUTED)
		var bg := AppThemeScript.BG_PANEL if unlocked else Color("#121019")
		btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(bg, border, 2 if selected else 1))
		btn.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD if unlocked else Color("#6B6B6B"))

	var sel_node := GameState.campaign_node(selected_node)
	_selected_hint_lbl.text = "" if sel_node.is_empty() else "选中：%s · 发布：%s · 前置：%s" % [
		String(sel_node.get("title_cn", "")), _issuer_text(sel_node), _requires_text(sel_node)
	]

	for c in _favor_box.get_children():
		c.queue_free()
	var guild_ids: Array = GameState.game_data.guild_order if GameState.game_data != null else ["iron", "verdant", "arcane"]
	for gid in guild_ids:
		var lbl := Label.new()
		lbl.text = "%s Lv.%d %d/%d" % [GameState.guild_short_name(String(gid)), GameState.favor_level(String(gid)), int(GameState.guild_favor.get(String(gid), 0)), GameState.favor_next_threshold(String(gid))]
		lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BLUE)
		lbl.add_theme_font_size_override("font_size", 7)
		_favor_box.add_child(lbl)

	var best := GameState.best_endless
	var detail := ("最佳 %d 分 / %d 波" % [int(best.get("score", 0)), int(best.get("waves", 0))]) if GameState.endless_unlocked else "通关终局后解锁"
	_endless_btn.text = "无尽悬赏 [E]\n%s" % detail
	_endless_btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(
		AppThemeScript.BG_PANEL if GameState.endless_unlocked else Color("#121019"),
		AppThemeScript.TEXT_BLUE if GameState.endless_unlocked else Color("#2A2635"), 1
	))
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
	if save_panel_open:
		if event.keycode == KEY_ESCAPE:
			save_panel_open = false
			save_confirm = ""
			_save_overlay.visible = false
		return
	match event.keycode:
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			var index: int = event.keycode - KEY_1
			if index >= 0 and index < contract_ids.size():
				selected_node = int(contract_ids[index])
				_start_contract(int(contract_ids[index]))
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
	_header.size = Vector2(usable_w, 62.0)
	var tree_x := sl + (usable_w - VIEW_W) * 0.5
	var tree_y := st + (vp.y - st - sb - VIEW_H) * 0.5
	_edge_layer.position = Vector2(tree_x, tree_y)
	_node_layer.position = Vector2(tree_x, tree_y)
	var foot_y := vp.y - sb
	_selected_hint_lbl.position = Vector2(sl + 30.0, foot_y - 82.0)
	_selected_hint_lbl.size = Vector2(maxf(280.0, usable_w - 230.0), 16.0)
	_favor_box.position = Vector2(sl + 30.0, foot_y - 62.0)
	_favor_box.size = Vector2(maxf(280.0, usable_w - 230.0), 20.0)
	_endless_btn.position = Vector2(sl + usable_w - 210.0, foot_y - 66.0)
	_endless_btn.size = Vector2(180.0, 30.0)
	_msg_lbl.position = Vector2(sl + usable_w - 320.0, foot_y - 34.0)
	_msg_lbl.size = Vector2(290.0, 14.0)
	_footer_lbl.position = Vector2(sl + 30.0, foot_y - 22.0)
	_footer_lbl.size = Vector2(maxf(320.0, usable_w - 60.0), 16.0)
	if _save_panel != null:
		var sw := minf(528.0, usable_w - 24.0)
		var sh := minf(242.0, vp.y - st - sb - 24.0)
		_save_panel.size = Vector2(sw, sh)
		_save_panel.position = Vector2(sl + (usable_w - sw) * 0.5, st + (vp.y - st - sb - sh) * 0.5)
	if _save_btn != null:
		_save_btn.text = "存档" if PlatformUIScript.is_touch_ui() else "存档 [S]"
	if _set_btn != null:
		_set_btn.text = "设置" if PlatformUIScript.is_touch_ui() else "设置 [O]"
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
		for edge in GameState.game_data.campaign_edges:
			var from_id := int(edge[0])
			var to_id := int(edge[1])
			var from_rect: Rect2 = owner_select._node_rect(from_id)
			var to_rect: Rect2 = owner_select._node_rect(to_id)
			var start := from_rect.position + Vector2(from_rect.size.x, from_rect.size.y * 0.5)
			var finish := to_rect.position + Vector2(0.0, to_rect.size.y * 0.5)
			var color := Color("#D9A441") if (GameState.star_for(from_id) > 0 and GameState.star_for(to_id) > 0) else Color("#4A4658")
			draw_line(start, finish, color, 1.5)


func _audio() -> Node:
	return get_node_or_null("/root/AudioService")


func _play_ui(sfx_id: String) -> void:
	var audio := _audio()
	if audio != null:
		audio.play_ui(sfx_id)
