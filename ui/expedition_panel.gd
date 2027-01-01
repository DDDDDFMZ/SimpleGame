extends Control

const PlatformUIScript := preload("res://ui/platform_ui.gd")
const AppThemeScript := preload("res://ui/theme/app_theme.gd")

signal confirmed(patron_id: String, term_id: String, support_ids: Array)
signal closed

var contract_id: int = 0
var info: Dictionary = {}
var is_endless: bool = false
var is_choice: bool = false
var faction_ids: Array = []
var contracts: Array = []
var support_units: Array = []
var selected_patron: String = ""
var selected_term: String = ""
var selected_support: Array = []
var support_slots: int = 0
var story_view_mode: String = "auto"

var _panel: PanelContainer
var _portrait_rect: TextureRect
var _title_lbl: Label
var _meta_lbl: Label
var _brief_lbl: Label
var _mode_btn: Button
var _left_box: VBoxContainer
var _right_box: VBoxContainer
var _confirm_btn: Button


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
	dim.color = Color(0.0, 0.0, 0.0, 0.72)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	_panel = PanelContainer.new()
	_panel.position = Vector2(20.0, 14.0)
	_panel.size = Vector2(600.0, 332.0)
	AppThemeScript.apply_panel_frame(_panel, AppThemeScript.BORDER_GOLD)
	add_child(_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	_panel.add_child(margin)

	var root_box := VBoxContainer.new()
	root_box.add_theme_constant_override("separation", 6)
	margin.add_child(root_box)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	root_box.add_child(head)
	_portrait_rect = TextureRect.new()
	_portrait_rect.name = "ExpeditionPortrait"
	_portrait_rect.custom_minimum_size = Vector2(36.0, 36.0)
	_portrait_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_portrait_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_portrait_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_portrait_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	head.add_child(_portrait_rect)
	var head_info := VBoxContainer.new()
	head_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(head_info)

	_title_lbl = Label.new()
	_title_lbl.add_theme_font_size_override("font_size", 14)
	_title_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	head_info.add_child(_title_lbl)

	_meta_lbl = Label.new()
	_meta_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_meta_lbl.add_theme_font_size_override("font_size", 8)
	_meta_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_ACCENT)
	head_info.add_child(_meta_lbl)

	_mode_btn = Button.new()
	_mode_btn.custom_minimum_size = Vector2(150.0, 22.0)
	_mode_btn.pressed.connect(func() -> void:
		var mode := "custom" if GameState.formation_mode() == "auto" else "auto"
		GameState.set_formation_mode(mode)
		_refresh_header()
	)
	head.add_child(_mode_btn)

	_brief_lbl = Label.new()
	_brief_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_brief_lbl.add_theme_font_size_override("font_size", 8)
	_brief_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BODY)
	root_box.add_child(_brief_lbl)

	var cols := HBoxContainer.new()
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 10)
	root_box.add_child(cols)

	var left_scroll := ScrollContainer.new()
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_stretch_ratio = 1.25
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(left_scroll)
	_left_box = VBoxContainer.new()
	_left_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_left_box.add_theme_constant_override("separation", 4)
	left_scroll.add_child(_left_box)

	var right_scroll := ScrollContainer.new()
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	cols.add_child(right_scroll)
	_right_box = VBoxContainer.new()
	_right_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_right_box.add_theme_constant_override("separation", 4)
	right_scroll.add_child(_right_box)

	var footer := HBoxContainer.new()
	footer.alignment = BoxContainer.ALIGNMENT_END
	footer.add_theme_constant_override("separation", 8)
	root_box.add_child(footer)

	_confirm_btn = Button.new()
	_confirm_btn.text = "确认出征"
	_confirm_btn.custom_minimum_size = Vector2(124.0, 24.0)
	AppThemeScript.apply_btn_icon(_confirm_btn, AppThemeScript.ICON_BATTLE, 13)
	_confirm_btn.pressed.connect(_confirm)
	footer.add_child(_confirm_btn)

	var cancel_btn := Button.new()
	cancel_btn.text = "取消"
	cancel_btn.custom_minimum_size = Vector2(120.0, 24.0)
	cancel_btn.pressed.connect(close)
	footer.add_child(cancel_btn)


func open(p_contract_id: int, current_patron: String = "", current_term: String = "", current_support: Array = []) -> void:
	is_endless = false
	contract_id = p_contract_id
	info = GameState.expedition_info(contract_id)
	is_choice = bool(info.get("choice", false))
	faction_ids.clear()
	if is_choice:
		for value in info.get("allowed_patrons", []):
			if GameState.game_data != null and GameState.game_data.faction_defs.has(String(value)):
				faction_ids.append(String(value))
	selected_patron = current_patron if faction_ids.has(current_patron) else (String(faction_ids[0]) if not faction_ids.is_empty() else "")
	selected_term = current_term
	selected_support = current_support.duplicate()
	story_view_mode = "auto"
	_relayout()
	_refresh_options()
	visible = true
	var audio := _audio()
	if audio != null:
		audio.play_ui("ui_panel_open")
		if audio.get_current_bgm() == "":
			audio.play_bgm("bgm_title_hub", 0.8)


func open_endless(current_support: Array = []) -> void:
	is_endless = true
	contract_id = 0
	info = GameState.endless_info()
	is_choice = false
	faction_ids.clear()
	selected_patron = ""
	selected_term = ""
	selected_support = current_support.duplicate()
	story_view_mode = "auto"
	_relayout()
	_refresh_options()
	visible = true
	var audio := _audio()
	if audio != null:
		audio.play_ui("ui_panel_open")
		if audio.get_current_bgm() == "":
			audio.play_bgm("bgm_title_hub", 0.8)


func close() -> void:
	if not visible:
		return
	visible = false
	var audio := _audio()
	if audio != null:
		audio.play_ui("ui_panel_close")
	closed.emit()


func _relayout() -> void:
	if _panel == null:
		return
	var vp := PlatformUIScript.viewport_size(self)
	var safe := PlatformUIScript.safe_margins(self)
	var avail_w := maxf(420.0, vp.x - float(safe["left"]) - float(safe["right"]) - 20.0)
	var avail_h := maxf(260.0, vp.y - float(safe["top"]) - float(safe["bottom"]) - 14.0)
	var w := minf(600.0, avail_w)
	var h := minf(332.0, avail_h)
	_panel.size = Vector2(w, h)
	_panel.position = Vector2(
		float(safe["left"]) + (vp.x - float(safe["left"]) - float(safe["right"]) - w) * 0.5,
		float(safe["top"]) + (vp.y - float(safe["top"]) - float(safe["bottom"]) - h) * 0.5
	)


func _refresh_options() -> void:
	contracts.clear()
	if is_choice and selected_patron == "freeports":
		contracts = GameState.faction_contracts("freeports")
		var term_ok := false
		for contract in contracts:
			if String(contract.get("id", "")) == selected_term:
				term_ok = true
				break
		if not term_ok:
			selected_term = String((contracts[0] as Dictionary).get("id", "")) if not contracts.is_empty() else ""
	else:
		selected_term = ""
	var bonus := GameState.faction_bonus(selected_patron) if selected_patron != "" else {}
	support_slots = int(bonus.get("support_slots", 0)) if not bonus.is_empty() else 0
	support_units.clear()
	if is_choice and selected_patron != "" and GameState.game_data != null:
		for def_id in GameState.game_data.unit_order:
			var def: Dictionary = GameState.game_data.unit_defs.get(String(def_id), {})
			if String(def.get("charter_faction", "")) != selected_patron:
				continue
			if GameState.faction_rank(selected_patron) < int(def.get("charter_rank", 1)):
				continue
			support_units.append(def.duplicate(true))
	var filtered: Array = []
	for value in selected_support:
		var def_id := String(value)
		for unit in support_units:
			if String(unit.get("id", "")) == def_id and not filtered.has(def_id):
				filtered.append(def_id)
				break
	selected_support = filtered.slice(0, support_slots)
	_refresh_header()
	_rebuild_columns()


func _refresh_header() -> void:
	if _title_lbl == null:
		return
	var is_opt := bool(info.get("optional", false))
	var stars := int(info.get("stars", 0))
	var star_txt := "★".repeat(stars) + "☆".repeat(maxi(0, 3 - stars))
	var tag := "[无尽]" if is_endless else ("[支线]" if is_opt else "[主线]")
	_title_lbl.text = "%s %s  %s" % [tag, String(info.get("title", "出征准备")), "" if is_endless else star_txt]
	var waves_text := "无尽" if is_endless else ("%d波" % int(info.get("waves", 0)))
	var strat_gold := int(info.get("strategic_gold", 0))
	var gold_text := "%d(+%d)" % [int(info.get("starting_gold", 0)), strat_gold] if strat_gold > 0 else "%d" % int(info.get("starting_gold", 0))
	var stipend_val := float(info.get("stipend", 0.0))
	var thresh: Array = info.get("star_thresholds", [])
	var star_cond := (" · 2★≥%d / 3★≥%d" % [int(thresh[0]), int(thresh[1])]) if thresh.size() >= 2 else ""
	_meta_lbl.text = "地图:%s · %s · 起始金%s (+%.1f/s) · 基地%d%s · %s" % [
		String(info.get("map_name", "")), waves_text, gold_text, stipend_val, int(info.get("base_hp", 20)), star_cond, GameState.hero_bonus_summary()
	]
	_meta_lbl.add_theme_font_size_override("font_size", 8)
	_brief_lbl.text = String(info.get("brief", ""))
	_mode_btn.text = "编队：自动" if GameState.formation_mode() == "auto" else "编队：自定义"
	if _portrait_rect != null:
		var pid := _resolve_portrait_id()
		var ptex := AppThemeScript.load_portrait(pid)
		_portrait_rect.texture = ptex
		_portrait_rect.visible = ptex != null


func _resolve_portrait_id() -> String:
	if is_endless:
		return "kyle"
	if is_choice:
		if selected_patron == "crown":
			return "aldrich"
		if selected_patron == "freeports":
			return "helena"
	if contract_id == 6:
		return "cohen"
	if contract_id == 7:
		return "red_captain"
	var itype := String(info.get("issuer_type", "neutral"))
	var gid := String(info.get("issuer_id", ""))
	if itype == "origin_guild":
		gid = GameState.origin_guild_id()
	elif itype == "other_guild":
		gid = GameState.other_guild_id()
	match gid:
		"iron":
			return "iron_rep"
		"verdant":
			return "verdant_rep"
		"arcane":
			return "arcane_rep"
	return "kyle"


func _add_section_header(parent: Control, text: String, icon_idx: int = -1) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	if icon_idx >= 0:
		var itex := AppThemeScript.make_hud_icon(icon_idx)
		if itex != null:
			var tr := TextureRect.new()
			tr.texture = itex
			tr.custom_minimum_size = Vector2(12.0, 12.0)
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			row.add_child(tr)
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD)
	row.add_child(lbl)
	parent.add_child(row)


func _build_left_intel_and_story() -> void:
	_add_section_header(_left_box, "公开军情与地形情报", AppThemeScript.ICON_ROUTE)
	var guilds: Array = info.get("available_guilds", [])
	var enemies: Array = info.get("enemy_units", [])
	var intel_lines: Array = [
		"委托方：%s" % _issuer_label(),
		"可用协会：%s" % ("、".join(PackedStringArray(guilds)) if not guilds.is_empty() else "无"),
		"已知敌军：%s" % ("、".join(PackedStringArray(enemies)) if not enemies.is_empty() else "未知"),
	]
	if not is_endless:
		intel_lines.append("悬赏目标：%d 个 · 精英单位：%d 个" % [int(info.get("bounty_count", 0)), int(info.get("elite_count", 0))])
	var intel_txt := String(info.get("intel_cn", ""))
	if intel_txt != "":
		intel_lines.append("战术提示：" + intel_txt)
	var strat_txt := String(info.get("strategic_text", ""))
	if int(info.get("strategic_gold", 0)) > 0 and strat_txt != "":
		intel_lines.append("【支线联动已生效】" + strat_txt)
	elif String(info.get("bonus_text_cn", "")) != "":
		intel_lines.append("【支线红利】" + String(info.get("bonus_text_cn", "")))
	var intel_lbl := Label.new()
	intel_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	intel_lbl.add_theme_font_size_override("font_size", 8)
	intel_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BODY)
	intel_lbl.text = "\n".join(PackedStringArray(intel_lines))
	_left_box.add_child(intel_lbl)

	# Story dossier: teaser before clear, full chronicle after clear
	var cleared := bool(info.get("cleared", false))
	var show_full := cleared and (story_view_mode == "full" or story_view_mode == "auto")
	var hdr_row := HBoxContainer.new()
	_left_box.add_child(hdr_row)
	_add_section_header(hdr_row, "本关卷宗 · 完整故事" if show_full else "本关卷宗 · 故事预告", AppThemeScript.ICON_SCROLL)
	if cleared:
		var sp := Control.new()
		sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr_row.add_child(sp)
		var toggle := Button.new()
		toggle.text = "看战前预告" if show_full else "看完整故事"
		toggle.custom_minimum_size = Vector2(76.0, 18.0)
		toggle.add_theme_font_size_override("font_size", 8)
		toggle.pressed.connect(func() -> void:
			story_view_mode = "preview" if show_full else "full"
			_rebuild_columns()
		)
		hdr_row.add_child(toggle)

	var story_panel := PanelContainer.new()
	story_panel.add_theme_stylebox_override("panel", AppThemeScript.make_panel_style(Color(0.08, 0.06, 0.11, 0.90), AppThemeScript.BORDER_GOLD if show_full else AppThemeScript.BORDER_MUTED, 1, 2))
	_left_box.add_child(story_panel)
	var story_lbl := Label.new()
	story_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	story_lbl.add_theme_font_size_override("font_size", 8)
	story_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_GOLD if show_full else AppThemeScript.TEXT_BODY)
	story_lbl.text = String(info.get("story_full_cn", "")) if show_full else String(info.get("story_preview_cn", ""))
	story_panel.add_child(story_lbl)

	if not cleared:
		var lock_lbl := Label.new()
		lock_lbl.text = "「通关本关后解锁本关完整故事卷宗」"
		lock_lbl.add_theme_font_size_override("font_size", 8)
		lock_lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
		_left_box.add_child(lock_lbl)


func _rebuild_columns() -> void:
	if _left_box == null or _right_box == null:
		return
	for c in _left_box.get_children():
		c.queue_free()
	for c in _right_box.get_children():
		c.queue_free()

	_build_left_intel_and_story()

	if not is_choice:
		_add_section_header(_right_box, "出征配置", AppThemeScript.ICON_GUILD)
		var cfg_lines: Array = [
			"当前旧职：%s（Lv.%d）" % [GameState.origin_name(), GameState.hero_level],
			"编队规则：%s" % ("自动（按职业前后排）" if GameState.formation_mode() == "auto" else "自定义（按站位顺序）"),
			"固定委托方：%s" % _issuer_label(),
		]
		var favor_parts: Array = []
		if GameState.game_data != null:
			for gid in GameState.game_data.guild_order:
				var gstr := String(gid)
				if GameState.is_guild_unlocked(gstr):
					favor_parts.append("%s Lv.%d" % [GameState.guild_short_name(gstr), GameState.favor_level(gstr)])
		if not favor_parts.is_empty():
			cfg_lines.append("已解锁协会：" + " · ".join(PackedStringArray(favor_parts)))
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.add_theme_font_size_override("font_size", 8)
		lbl.add_theme_color_override("font_color", AppThemeScript.TEXT_BODY)
		lbl.text = "\n".join(PackedStringArray(cfg_lines))
		_right_box.add_child(lbl)
		var hint := Label.new()
		hint.text = "本委托无需额外选择势力或商约，确认即可出征。"
		hint.add_theme_font_size_override("font_size", 8)
		hint.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
		hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_right_box.add_child(hint)
		return

	_add_section_header(_right_box, "委托方", AppThemeScript.ICON_GUILD)
	for fid in faction_ids:
		var fid_str := String(fid)
		var rank := GameState.faction_rank(fid_str)
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0.0, 26.0)
		btn.add_theme_font_size_override("font_size", 8)
		btn.text = "%s  R%d  (信任 %d)" % [GameState.faction_name(fid_str), rank, GameState.faction_trust_points(fid_str)]
		if fid_str == selected_patron:
			btn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(AppThemeScript.BG_BUTTON_ACTIVE, AppThemeScript.BORDER_GOLD, 2))
		btn.pressed.connect(func() -> void:
			selected_patron = fid_str
			selected_support.clear()
			_refresh_options()
		)
		_right_box.add_child(btn)

	if selected_patron == "freeports" and not contracts.is_empty():
		_add_section_header(_right_box, "自由港商约（仅本场生效）", AppThemeScript.ICON_SUPPORT)
		for contract in contracts:
			var tid := String(contract.get("id", ""))
			var cbtn := Button.new()
			cbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			cbtn.custom_minimum_size = Vector2(0.0, 22.0)
			cbtn.add_theme_font_size_override("font_size", 8)
			cbtn.text = String(contract.get("text", tid))
			if tid == selected_term:
				cbtn.add_theme_stylebox_override("normal", AppThemeScript.make_button_style(AppThemeScript.BG_BUTTON_ACTIVE, AppThemeScript.BORDER_GOLD, 2))
			cbtn.pressed.connect(func() -> void:
				selected_term = tid
				_rebuild_columns()
			)
			_right_box.add_child(cbtn)

	_add_section_header(_right_box, "开局派系支援（已选 %d/%d）" % [selected_support.size(), support_slots], AppThemeScript.ICON_SUPPORT)
	if support_units.is_empty():
		var none := Label.new()
		none.text = "当前信任等级暂无可用支援单位（R1 解锁）"
		none.add_theme_font_size_override("font_size", 8)
		none.add_theme_color_override("font_color", AppThemeScript.TEXT_MUTED)
		none.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_right_box.add_child(none)
	else:
		for unit in support_units:
			var uid := String(unit.get("id", ""))
			var picked := selected_support.has(uid)
			var cb := CheckButton.new()
			cb.add_theme_font_size_override("font_size", 8)
			cb.text = "%s (%d金/%d人)" % [String(unit.get("display_name_cn", uid)), int(unit.get("cost", 0)), int(unit.get("pop", 1))]
			cb.button_pressed = picked
			cb.toggled.connect(func(on: bool) -> void:
				if on:
					if not selected_support.has(uid) and selected_support.size() < support_slots:
						selected_support.append(uid)
				else:
					selected_support.erase(uid)
				_rebuild_columns()
			)
			_right_box.add_child(cb)


func _issuer_label() -> String:
	if is_endless:
		return "无尽悬赏"
	var itype := String(info.get("issuer_type", "neutral"))
	var iid := String(info.get("issuer_id", ""))
	if itype == "origin_guild":
		return GameState.guild_name(GameState.origin_guild_id())
	if itype == "other_guild":
		return GameState.guild_name(GameState.other_guild_id())
	if itype == "guild":
		return GameState.guild_name(iid)
	return "冒险者协会"


func _confirm() -> void:
	visible = false
	var audio := _audio()
	if audio != null:
		audio.play_ui("contract_sign")
	confirmed.emit(selected_patron, selected_term, selected_support.duplicate())


func _audio() -> Node:
	return get_node_or_null("/root/AudioService")


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			close()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
			_confirm()
			get_viewport().set_input_as_handled()
