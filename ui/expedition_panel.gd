extends Control

signal confirmed(patron_id: String, term_id: String, support_ids: Array)
signal closed

const PANEL_RECT := Rect2(20.0, 14.0, 600.0, 332.0)
const LEFT_X := 34.0
const RIGHT_X := 326.0
const ROW_W := 260.0
const PATRON_Y := 136.0
const PATRON_H := 30.0
const PATRON_GAP := 4.0
const CONTRACT_Y := 222.0
const CONTRACT_H := 24.0
const CONTRACT_GAP := 3.0
const SUPPORT_Y := 136.0
const SUPPORT_H := 32.0
const SUPPORT_GAP := 4.0
const MODE_RECT := Rect2(452.0, 98.0, 150.0, 22.0)
const CONFIRM_RECT := Rect2(326.0, 318.0, 120.0, 22.0)
const CANCEL_RECT := Rect2(456.0, 318.0, 120.0, 22.0)

var font: Font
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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	font = system_font
	queue_redraw()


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
	_refresh_options()
	visible = true
	queue_redraw()


func open_endless(current_support: Array = []) -> void:
	is_endless = true
	contract_id = 0
	info = GameState.endless_info()
	is_choice = false
	faction_ids.clear()
	selected_patron = ""
	selected_term = ""
	selected_support = current_support.duplicate()
	_refresh_options()
	visible = true
	queue_redraw()


func close() -> void:
	if not visible:
		return
	visible = false
	closed.emit()
	queue_redraw()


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


func _gui_input(event: InputEvent) -> void:
	if not visible or not (event is InputEventMouseButton) or not event.pressed:
		return
	if event.button_index != MOUSE_BUTTON_LEFT:
		return
	var pos: Vector2 = event.position
	if MODE_RECT.has_point(pos):
		var mode := "custom" if SettingsService.formation_mode() == "auto" else "auto"
		SettingsService.set_formation_mode(mode)
		queue_redraw()
		accept_event()
		return
	if not is_choice:
		if CONFIRM_RECT.has_point(pos):
			_confirm()
		elif CANCEL_RECT.has_point(pos):
			close()
		accept_event()
		return
	for i in range(faction_ids.size()):
		if _patron_rect(i).has_point(pos):
			selected_patron = String(faction_ids[i])
			_refresh_options()
			queue_redraw()
			accept_event()
			return
	for i in range(contracts.size()):
		if _contract_rect(i).has_point(pos):
			selected_term = String((contracts[i] as Dictionary).get("id", ""))
			queue_redraw()
			accept_event()
			return
	for i in range(support_units.size()):
		if _support_rect(i).has_point(pos):
			var def_id := String((support_units[i] as Dictionary).get("id", ""))
			if selected_support.has(def_id):
				selected_support.erase(def_id)
			elif selected_support.size() < support_slots:
				selected_support.append(def_id)
			queue_redraw()
			accept_event()
			return
	if CONFIRM_RECT.has_point(pos):
		_confirm()
		accept_event()
		return
	if CANCEL_RECT.has_point(pos):
		close()
		accept_event()


func _input(event: InputEvent) -> void:
	if not visible or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER:
		_confirm()
		get_viewport().set_input_as_handled()


func _confirm() -> void:
	if is_choice:
		if selected_patron == "":
			return
		if selected_patron == "freeports" and selected_term == "":
			return
	visible = false
	confirmed.emit(selected_patron, selected_term, selected_support.duplicate())
	queue_redraw()


func _patron_rect(index: int) -> Rect2:
	return Rect2(LEFT_X, PATRON_Y + index * (PATRON_H + PATRON_GAP), ROW_W, PATRON_H)


func _contract_rect(index: int) -> Rect2:
	return Rect2(LEFT_X, CONTRACT_Y + index * (CONTRACT_H + CONTRACT_GAP), ROW_W, CONTRACT_H)


func _support_rect(index: int) -> Rect2:
	return Rect2(RIGHT_X, SUPPORT_Y + index * (SUPPORT_H + SUPPORT_GAP), ROW_W, SUPPORT_H)


func _draw() -> void:
	if not visible:
		return
	draw_rect(Rect2(0.0, 0.0, 640.0, 360.0), Color(0.02, 0.02, 0.04, 0.78))
	draw_rect(PANEL_RECT, Color("#15121E"))
	draw_rect(PANEL_RECT, Color("#4A4658"), false, 1.0)
	var title := "无尽出征" if is_endless else "出征准备"
	draw_string(font, Vector2(PANEL_RECT.position.x + 14.0, PANEL_RECT.position.y + 22.0), title, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color("#E8D5A9"))
	draw_string(font, Vector2(PANEL_RECT.position.x + 116.0, PANEL_RECT.position.y + 22.0), String(info.get("title", "委托")), HORIZONTAL_ALIGNMENT_LEFT, 430.0, 9, Color("#B8B0C8"))
	var brief := String(info.get("brief", ""))
	draw_multiline_string(font, Vector2(LEFT_X, PANEL_RECT.position.y + 42.0), brief, HORIZONTAL_ALIGNMENT_LEFT, 540.0, 8, 2, Color("#B8B0C8"))
	draw_string(font, Vector2(LEFT_X, PANEL_RECT.position.y + 66.0), "发布：%s · 地图：%s · 波次：%d" % [_issuer_text(), String(info.get("map_name", "地图")), int(info.get("waves", 0))], HORIZONTAL_ALIGNMENT_LEFT, 540.0, 8, Color("#8FD3C7"))
	draw_string(font, Vector2(LEFT_X, PANEL_RECT.position.y + 80.0), "起始金：%d · 津贴：%.1f/秒 · 基地：%d" % [int(info.get("starting_gold", 0)), float(info.get("stipend", 0.0)), int(info.get("base_hp", 20))], HORIZONTAL_ALIGNMENT_LEFT, 540.0, 8, Color("#B8B0C8"))
	var mode := "自动编队" if SettingsService.formation_mode() == "auto" else "自定义编队"
	draw_string(font, Vector2(LEFT_X, PANEL_RECT.position.y + 108.0), "编队规则", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#B8B0C8"))
	draw_rect(MODE_RECT, Color("#252232"))
	draw_rect(MODE_RECT, Color("#4A4658"), false, 1.0)
	_center_text_in(mode, MODE_RECT, 8, Color("#6FA8DC"))

	if is_choice:
		_draw_choice()
	else:
		draw_rect(Rect2(LEFT_X, 136.0, 540.0, 154.0), Color("#1A1724"))
		draw_rect(Rect2(LEFT_X, 136.0, 540.0, 154.0), Color("#4A4658"), false, 1.0)
		draw_string(font, Vector2(LEFT_X + 14.0, 164.0), "本委托发布方由剧情指定", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 11, Color("#D9A441"))
		draw_string(font, Vector2(LEFT_X + 14.0, 184.0), "发布方：%s" % _issuer_text(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color("#E8D5A9"))
		draw_string(font, Vector2(LEFT_X + 14.0, 204.0), "无需选择委托方、商约或支援单位；确认后直接出征。", HORIZONTAL_ALIGNMENT_LEFT, 500.0, 8, Color("#B8B0C8"))
		draw_string(font, Vector2(LEFT_X + 14.0, 224.0), "地图：%s · 波次：%d · 起始金：%d" % [String(info.get("map_name", "地图")), int(info.get("waves", 0)), int(info.get("starting_gold", 0))], HORIZONTAL_ALIGNMENT_LEFT, 500.0, 8, Color("#8FD3C7"))

	draw_rect(CONFIRM_RECT, Color("#3A3150"))
	draw_rect(CONFIRM_RECT, Color("#E8D5A9"), false, 1.0)
	_center_text_in("确认出征", CONFIRM_RECT, 9, Color("#E8D5A9"))
	draw_rect(CANCEL_RECT, Color("#252232"))
	draw_rect(CANCEL_RECT, Color("#4A4658"), false, 1.0)
	_center_text_in("取消", CANCEL_RECT, 9, Color("#B8B0C8"))


func _draw_choice() -> void:
	draw_string(font, Vector2(LEFT_X, 130.0), "委托方（剧情指定的多方委托）", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color("#D9A441"))
	for i in range(faction_ids.size()):
		var faction_id := String(faction_ids[i])
		var rect := _patron_rect(i)
		var selected := faction_id == selected_patron
		draw_rect(rect, Color("#2E2A3D") if selected else Color("#252232"))
		draw_rect(rect, Color("#E8D5A9") if selected else Color("#4A4658"), false, 1.0 if not selected else 2.0)
		draw_string(font, rect.position + Vector2(8.0, 13.0), GameState.faction_name(faction_id), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color("#E8D5A9"))
		var bonus := GameState.faction_bonus(faction_id)
		var slots := int(bonus.get("support_slots", 0)) if not bonus.is_empty() else 0
		draw_string(font, rect.position + Vector2(8.0, 25.0), "R%d · 支援位 %d · %s" % [GameState.faction_rank(faction_id), slots, _faction_bonus_text(bonus)], HORIZONTAL_ALIGNMENT_LEFT, ROW_W - 16.0, 7, Color("#8FD3C7"))
	draw_string(font, Vector2(LEFT_X, 208.0), "商约", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color("#D9A441"))
	if selected_patron == "freeports":
		for i in range(contracts.size()):
			var contract: Dictionary = contracts[i]
			var rect := _contract_rect(i)
			var selected := String(contract.get("id", "")) == selected_term
			draw_rect(rect, Color("#2E2A3D") if selected else Color("#252232"))
			draw_rect(rect, Color("#E8D5A9") if selected else Color("#4A4658"), false, 1.0 if not selected else 2.0)
			draw_string(font, rect.position + Vector2(8.0, 16.0), String(contract.get("text", contract.get("id", ""))), HORIZONTAL_ALIGNMENT_LEFT, ROW_W - 16.0, 8, Color("#E8D5A9"))
	elif selected_patron != "":
		draw_string(font, Vector2(LEFT_X, 224.0), "该委托方没有商约", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#8A8498"))

	draw_string(font, Vector2(RIGHT_X, 130.0), "支援单位（开局部署）", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color("#D9A441"))
	draw_string(font, Vector2(RIGHT_X + 168.0, 130.0), "%d/%d" % [selected_support.size(), support_slots], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#8FD3C7"))
	if support_units.is_empty():
		draw_string(font, Vector2(RIGHT_X, 158.0), "需委托方 R1 后解锁支援", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#8A8498"))
	else:
		for i in range(support_units.size()):
			var unit: Dictionary = support_units[i]
			var def_id := String(unit.get("id", ""))
			var rect := _support_rect(i)
			var selected := selected_support.has(def_id)
			draw_rect(rect, Color("#2E2A3D") if selected else Color("#252232"))
			draw_rect(rect, Color("#E8D5A9") if selected else Color("#4A4658"), false, 1.0 if not selected else 2.0)
			draw_string(font, rect.position + Vector2(8.0, 14.0), String(unit.get("display_name_cn", def_id)), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color("#E8D5A9"))
			draw_string(font, rect.position + Vector2(8.0, 26.0), "%d金 / %d兵 · %s" % [int(unit.get("cost", 0)), int(unit.get("pop", 1)), UIText.role_label(String(unit.get("role", "")))], HORIZONTAL_ALIGNMENT_LEFT, ROW_W - 16.0, 7, Color("#B8B0C8"))
			draw_string(font, rect.position + Vector2(rect.size.x - 42.0, 20.0), "已选" if selected else "可选", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, Color("#8FD3C7") if selected else Color("#8A8498"))
		var total_gold := 0
		var total_pop := 0
		for value in selected_support:
			for unit in support_units:
				if String(unit.get("id", "")) == String(value):
					total_gold += int(unit.get("cost", 0))
					total_pop += int(unit.get("pop", 1))
					break
		draw_string(font, Vector2(RIGHT_X, 240.0), "已选：%d 金 / %d 人口" % [total_gold, total_pop], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#B8B0C8"))
	draw_string(font, Vector2(RIGHT_X, 258.0), "支援在开局生成；死亡不返还支援位。", HORIZONTAL_ALIGNMENT_LEFT, 270.0, 7, Color("#6B6B6B"))


func _issuer_text() -> String:
	var issuer_type := String(info.get("issuer_type", "neutral"))
	if issuer_type == "faction":
		var names: Array = []
		for faction_id in faction_ids:
			names.append(GameState.faction_name(String(faction_id)))
		if not names.is_empty():
			return "/".join(PackedStringArray(names))
		return "贵族/国家"
	if issuer_type == "origin_guild":
		return GameState.guild_name(GameState.origin_guild_id())
	if issuer_type == "other_guild":
		return GameState.guild_name(GameState.other_guild_id())
	if issuer_type == "guild":
		return GameState.guild_name(String(info.get("issuer_id", "")))
	if is_endless:
		return "无派系（无尽悬赏）"
	return "无派系"


func _faction_bonus_text(bonus: Dictionary) -> String:
	if bonus.is_empty():
		return "无加成"
	var parts: Array = []
	if int(bonus.get("gold", 0)) > 0:
		parts.append("起始金 +%d" % int(bonus.get("gold", 0)))
	if int(bonus.get("pop", 0)) > 0:
		parts.append("兵力 +%d" % int(bonus.get("pop", 0)))
	return "、".join(PackedStringArray(parts)) if not parts.is_empty() else "无加成"


func _center_text_in(text: String, rect: Rect2, size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	draw_string(font, Vector2(rect.position.x + (rect.size.x - width) * 0.5, rect.position.y + rect.size.y * 0.5 + 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)
