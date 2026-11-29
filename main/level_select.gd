extends Control

const VIEW_W := 640.0
const VIEW_H := 360.0
const NODE_W := 150.0
const NODE_H := 68.0
const TREE_TOP := 74.0
const ENDLESS_RECT := Rect2(430.0, 296.0, 180.0, 30.0)
const SAVE_RECT := Rect2(56.0, 68.0, 528.0, 242.0)
const SETTINGS_BUTTON := Rect2(548.0, 12.0, 72.0, 24.0)

@onready var settings_panel: SettingsPanel = $SettingsPanel
@onready var origin_panel = $OriginPanel
@onready var patron_panel = $PatronPanel
@onready var contract_panel = $ContractPanel
@onready var expedition_panel = $ExpeditionPanel

var font: Font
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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var system_font := SystemFont.new()
	system_font.font_names = PackedStringArray(["Microsoft YaHei", "Noto Sans CJK SC", "SimHei"])
	font = system_font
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
	settings_panel.closed.connect(queue_redraw)
	origin_panel.origin_selected.connect(_on_origin_selected)
	origin_panel.closed.connect(_on_origin_panel_closed)
	patron_panel.patron_selected.connect(_on_patron_selected)
	patron_panel.closed.connect(_on_patron_panel_closed)
	contract_panel.contract_selected.connect(_on_contract_selected)
	contract_panel.closed.connect(_on_contract_panel_closed)
	expedition_panel.confirmed.connect(_on_expedition_confirmed)
	expedition_panel.closed.connect(_on_expedition_closed)
	queue_redraw()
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


func _has_map_editor_arg() -> bool:
	return "--map-editor" in OS.get_cmdline_args() or "--map-editor" in OS.get_cmdline_user_args()


func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}


func _draw() -> void:
	draw_rect(Rect2(0.0, 0.0, VIEW_W, VIEW_H), Color("#15121E"))
	draw_rect(Rect2(0.0, 0.0, VIEW_W, 62.0), Color("#0C0A12"))
	draw_string(font, Vector2(30.0, 30.0), "灰港委托", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 22, Color("#E8D5A9"))
	draw_string(font, Vector2(150.0, 30.0), "灰鸦小队 · 冒险者协会委托板", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color("#8A8498"))
	draw_string(font, Vector2(30.0, 50.0), "沿着委托树推进；前期只接旧职工会的活。", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10, Color("#B8B0C8"))
	draw_string(font, Vector2(350.0, 22.0), "旧职：%s · 凯尔 Lv.%d" % [GameState.origin_name(), GameState.hero_level], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#8FD3C7"))
	draw_string(font, Vector2(350.0, 35.0), "XP %d/%d" % [GameState.hero_xp, GameState.hero_xp_to_next()], HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, Color("#8FD3C7"))
	draw_string(font, Vector2(350.0, 49.0), _faction_line(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, Color("#8FD3C7"))
	draw_rect(SETTINGS_BUTTON, Color("#252232"))
	draw_rect(SETTINGS_BUTTON, Color("#4A4658"), false, 1.0)
	_center_text_in("设置 [O]", SETTINGS_BUTTON, 8, Color("#E8D5A9"))

	_draw_tree_edges()
	for contract_id in contract_ids:
		_draw_node(int(contract_id))
	_draw_selected_hint()
	_draw_favor()
	_draw_endless()
	var footer := "1-5 选择 · 方向键选中 · Enter 出征 · E 无尽 · S 存档/备份 · O 设置 · Esc 退出"
	if OS.is_debug_build():
		footer += " · F3 地图编辑器（调试）"
	draw_string(font, Vector2(30.0, 344.0), footer, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#6B6B6B"))
	if message != "":
		draw_string(font, Vector2(330.0, 332.0), message, HORIZONTAL_ALIGNMENT_LEFT, 290.0, 8, Color("#E06666"))
	if save_panel_open:
		_draw_save_panel()


func _faction_line() -> String:
	if not GameState.factions_unlocked:
		return "势力：完成节点 2 后解锁"
	if GameState.game_data == null:
		return "势力：未开启"
	var parts: Array = []
	for faction_id in GameState.game_data.faction_order:
		parts.append("%s R%d" % [GameState.faction_name(String(faction_id)), GameState.faction_rank(String(faction_id))])
	return "势力：" + " · ".join(PackedStringArray(parts))


func _draw_tree_edges() -> void:
	if GameState.game_data == null:
		return
	for edge in GameState.game_data.campaign_edges:
		var from_id := int(edge[0])
		var to_id := int(edge[1])
		var from_rect := _node_rect(from_id)
		var to_rect := _node_rect(to_id)
		if from_rect.size == Vector2.ZERO or to_rect.size == Vector2.ZERO:
			continue
		var start := from_rect.position + Vector2(from_rect.size.x, from_rect.size.y * 0.5)
		var finish := to_rect.position + Vector2(0.0, to_rect.size.y * 0.5)
		var color := Color("#4A4658")
		if GameState.star_for(from_id) > 0 and GameState.star_for(to_id) > 0:
			color = Color("#D9A441")
		draw_line(start, finish, color, 1.5)


func _draw_node(contract_id: int) -> void:
	var node := GameState.campaign_node(contract_id)
	if node.is_empty():
		return
	var level: Dictionary = levels_by_id.get(contract_id, {})
	var unlocked := GameState.is_contract_unlocked(contract_id)
	var stars := GameState.star_for(contract_id)
	var rect := _node_rect(contract_id)
	var hover := rect.has_point(get_local_mouse_position())
	var selected := contract_id == selected_node
	var border := Color("#4A4658")
	if selected:
		border = Color("#F0C75E")
	elif unlocked and hover:
		border = Color("#D9A441")
	elif stars > 0:
		border = Color("#6FA8DC")
	draw_rect(rect, Color("#1A1724") if unlocked else Color("#121019"))
	draw_rect(rect, border, false, 2.0 if selected else 1.0)
	var title := String(node.get("title_cn", ""))
	if title == "":
		title = String(level.get("name_cn", level.get("name", "委托 %d" % contract_id)))
	draw_string(font, rect.position + Vector2(8.0, 17.0), title, HORIZONTAL_ALIGNMENT_LEFT, 134.0, 9, Color("#E8D5A9") if unlocked else Color("#6B6B6B"))
	draw_string(font, rect.position + Vector2(8.0, 31.0), "发布：" + _issuer_text(node), HORIZONTAL_ALIGNMENT_LEFT, 134.0, 7, Color("#8FD3C7") if unlocked else Color("#4A4658"))
	var star_text := ""
	for i in range(3):
		star_text += "★" if i < stars else "☆"
	draw_string(font, rect.position + Vector2(8.0, 47.0), star_text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color("#D9A441"))
	var tier := int(node.get("tier", 1))
	var status := "T%d · 已完成" % tier if stars > 0 else ("T%d · 可接取" % tier if unlocked else "T%d · 需前置 %s" % [tier, _requires_text(node)])
	draw_string(font, rect.position + Vector2(82.0, 47.0), status, HORIZONTAL_ALIGNMENT_LEFT, 60.0, 6, Color("#B8B0C8") if unlocked else Color("#6B6B6B"))
	var brief := _truncate(String(level.get("brief_cn", level.get("brief", ""))), 20)
	draw_string(font, rect.position + Vector2(8.0, 61.0), brief, HORIZONTAL_ALIGNMENT_LEFT, 134.0, 6, Color("#8A8498") if unlocked else Color("#3A3548"))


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


func _draw_selected_hint() -> void:
	var node := GameState.campaign_node(selected_node)
	if node.is_empty():
		return
	var text := "选中：%s · 发布：%s · 前置：%s" % [
		String(node.get("title_cn", "")),
		_issuer_text(node),
		_requires_text(node),
	]
	draw_string(font, Vector2(30.0, 288.0), text, HORIZONTAL_ALIGNMENT_LEFT, 390.0, 7, Color("#B8B0C8"))


func _draw_favor() -> void:
	var y := 306.0
	var x := 30.0
	var guild_ids: Array = GameState.game_data.guild_order if GameState.game_data != null else ["iron", "verdant", "arcane"]
	for guild_id in guild_ids:
		var level := GameState.favor_level(String(guild_id))
		var points := int(GameState.guild_favor.get(String(guild_id), 0))
		var next := GameState.favor_next_threshold(String(guild_id))
		var text := "%s Lv.%d %d/%d" % [GameState.guild_short_name(String(guild_id)), level, points, next]
		draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, 130.0, 7, Color("#6FA8DC"))
		x += 132.0


func _draw_endless() -> void:
	var rect := ENDLESS_RECT
	var unlocked := GameState.endless_unlocked
	draw_rect(rect, Color("#1A1724") if unlocked else Color("#121019"))
	draw_rect(rect, Color("#6FA8DC") if unlocked else Color("#2A2635"), false, 1.0)
	draw_string(font, rect.position + Vector2(10.0, 13.0), "无尽悬赏 [E]", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 9, Color("#E8D5A9") if unlocked else Color("#6B6B6B"))
	var best := GameState.best_endless
	var detail := "最佳 %d 分 / %d 波" % [int(best.get("score", 0)), int(best.get("waves", 0))]
	if not unlocked:
		detail = "通关终局后解锁"
	draw_string(font, rect.position + Vector2(10.0, 25.0), detail, HORIZONTAL_ALIGNMENT_LEFT, 160.0, 6, Color("#B8B0C8") if unlocked else Color("#8A8498"))


func _node_rect(contract_id: int) -> Rect2:
	var node := GameState.campaign_node(contract_id)
	if node.is_empty():
		var index := contract_ids.find(contract_id)
		return Rect2(40.0 + maxi(0, index) * 180.0, TREE_TOP + 60.0, NODE_W, NODE_H)
	return Rect2(float(node.get("x", 40.0)), float(node.get("y", TREE_TOP)), NODE_W, NODE_H)


func _guild_name(guild_id: String) -> String:
	return GameState.guild_name(guild_id)


func _truncate(text: String, limit: int) -> String:
	if text.length() <= limit:
		return text
	return text.substr(0, limit - 1) + "…"


func _draw_wrapped(pos: Vector2, text: String, size: int, max_chars: int, color: Color) -> void:
	var line := ""
	var y := pos.y
	for ch in text:
		line += ch
		if line.length() >= max_chars or ch == "\n":
			draw_string(font, Vector2(pos.x, y), line.strip_edges(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)
			line = ""
			y += size + 4.0
	if line != "":
		draw_string(font, Vector2(pos.x, y), line, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _draw_save_panel() -> void:
	draw_rect(Rect2(0.0, 0.0, VIEW_W, VIEW_H), Color(0.0, 0.0, 0.0, 0.55))
	draw_rect(SAVE_RECT, Color(0.06, 0.05, 0.09, 0.99))
	draw_rect(SAVE_RECT, Color("#D9A441"), false, 1.5)
	draw_string(font, SAVE_RECT.position + Vector2(14.0, 20.0), "存档与备份", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 12, Color("#E8D5A9"))
	draw_string(font, SAVE_RECT.position + Vector2(150.0, 20.0), "当前主档：user://save.json", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 7, Color("#8A8498"))
	if save_confirm != "":
		var confirm := Rect2(140.0, 130.0, 360.0, 80.0)
		draw_rect(confirm, Color("#1A1724"))
		draw_rect(confirm, Color("#E06666"), false, 1.0)
		_center_text_in("确认%s？此操作会先备份当前进度。" % ("新存档" if save_confirm == "new" else "恢复所选备份"), Rect2(150.0, 142.0, 340.0, 26.0), 9, Color("#E8D5A9"))
		draw_rect(Rect2(210.0, 178.0, 90.0, 22.0), Color("#3A2020"))
		draw_rect(Rect2(340.0, 178.0, 90.0, 22.0), Color("#252232"))
		_center_text_in("确认", Rect2(210.0, 178.0, 90.0, 22.0), 8, Color("#E06666"))
		_center_text_in("取消", Rect2(340.0, 178.0, 90.0, 22.0), 8, Color("#B8B0C8"))
		return
	if backups.is_empty():
		draw_string(font, SAVE_RECT.position + Vector2(14.0, 62.0), "暂无备份。每次保存会轮换保留最近 8 个备份。", HORIZONTAL_ALIGNMENT_LEFT, -1.0, 8, Color("#8A8498"))
	for i in range(mini(backups.size(), 4)):
		var row := Rect2(SAVE_RECT.position.x + 12.0, SAVE_RECT.position.y + 48.0 + i * 30.0, SAVE_RECT.size.x - 24.0, 26.0)
		var backup: Dictionary = backups[i]
		draw_rect(row, Color("#252232") if i != selected_backup else Color("#3B3348"))
		draw_rect(row, Color("#D9A441") if i == selected_backup else Color("#4A4658"), false, 1.0)
		var contracts: Array = backup.get("contracts", [])
		draw_string(font, row.position + Vector2(8.0, 17.0), "%s   委托 %d   ★%d" % [_format_backup_time(int(backup.get("modified", 0))), contracts.size(), int(backup.get("stars", 0))], HORIZONTAL_ALIGNMENT_LEFT, 450.0, 7, Color("#B8B0C8"))
	var button_y := SAVE_RECT.position.y + SAVE_RECT.size.y - 36.0
	var buttons := [
		["手动备份", Rect2(SAVE_RECT.position.x + 14.0, button_y, 108.0, 24.0)],
		["恢复选中", Rect2(SAVE_RECT.position.x + 132.0, button_y, 108.0, 24.0)],
		["新存档", Rect2(SAVE_RECT.position.x + 250.0, button_y, 88.0, 24.0)],
		["关闭", Rect2(SAVE_RECT.position.x + 348.0, button_y, 88.0, 24.0)],
	]
	for entry in buttons:
		var rect: Rect2 = entry[1]
		draw_rect(rect, Color("#252232"))
		draw_rect(rect, Color("#4A4658"), false, 1.0)
		_center_text_in(String(entry[0]), rect, 8, Color("#E8D5A9"))


func _format_backup_time(timestamp: int) -> String:
	if timestamp <= 0:
		return "未知时间"
	var dt: Dictionary = Time.get_datetime_dict_from_unix_time(timestamp)
	return "%02d-%02d %02d:%02d" % [int(dt.get("month", 1)), int(dt.get("day", 1)), int(dt.get("hour", 0)), int(dt.get("minute", 0))]


func _handle_save_click(pos: Vector2) -> void:
	if not SAVE_RECT.has_point(pos):
		return
	if save_confirm != "":
		if Rect2(210.0, 178.0, 90.0, 22.0).has_point(pos):
			_apply_save_confirm()
		elif Rect2(340.0, 178.0, 90.0, 22.0).has_point(pos):
			save_confirm = ""
		queue_redraw()
		return
	for i in range(mini(backups.size(), 4)):
		if Rect2(SAVE_RECT.position.x + 12.0, SAVE_RECT.position.y + 48.0 + i * 30.0, SAVE_RECT.size.x - 24.0, 26.0).has_point(pos):
			selected_backup = i
			queue_redraw()
			return
	var button_y := SAVE_RECT.position.y + SAVE_RECT.size.y - 36.0
	if Rect2(SAVE_RECT.position.x + 14.0, button_y, 108.0, 24.0).has_point(pos):
		GameState.backup_progress("manual")
		_refresh_backups()
		message = "已创建手动备份"
		return
	if Rect2(SAVE_RECT.position.x + 132.0, button_y, 108.0, 24.0).has_point(pos):
		if not backups.is_empty():
			save_confirm = "restore"
		return
	if Rect2(SAVE_RECT.position.x + 250.0, button_y, 88.0, 24.0).has_point(pos):
		save_confirm = "new"
		return
	if Rect2(SAVE_RECT.position.x + 348.0, button_y, 88.0, 24.0).has_point(pos):
		save_panel_open = false
		queue_redraw()


func _apply_save_confirm() -> void:
	var action := save_confirm
	save_confirm = ""
	if action == "restore":
		if selected_backup < 0 or selected_backup >= backups.size():
			return
		var path := String(backups[selected_backup].get("path", ""))
		if GameState.restore_backup(path):
			message = "已恢复备份"
		else:
			message = "恢复失败：备份文件无效"
	elif action == "new":
		save_panel_open = false
		pending_new_game = true
		origin_panel.open(GameState.origin_id, true)
		queue_redraw()
		return
	_refresh_backups()
	queue_redraw()


func _refresh_backups() -> void:
	backups = GameState.list_backups()
	selected_backup = clampi(selected_backup, 0, maxi(0, backups.size() - 1))


func _open_save_panel() -> void:
	save_panel_open = true
	save_confirm = ""
	selected_backup = 0
	_refresh_backups()
	queue_redraw()


func _open_settings() -> void:
	save_panel_open = false
	save_confirm = ""
	settings_panel.open(0)


func _open_origin_panel(for_new_game: bool) -> void:
	pending_new_game = for_new_game
	save_panel_open = false
	save_confirm = ""
	if settings_panel.visible:
		settings_panel.close()
	origin_panel.open(GameState.origin_id, for_new_game)
	queue_redraw()


func _on_origin_selected(origin_id: String) -> void:
	var was_new_game := pending_new_game
	pending_new_game = false
	if was_new_game:
		if GameState.new_game(origin_id):
			message = "已开始新存档（旧进度已备份）"
		else:
			message = "新存档失败"
	else:
		if GameState.set_origin(origin_id):
			message = "旧职已记录：%s" % GameState.origin_name()
		else:
			message = "旧职选择失败"
	_refresh_backups()
	queue_redraw()


func _on_origin_panel_closed() -> void:
	pending_new_game = false
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton) or not event.pressed or event.button_index != MOUSE_BUTTON_LEFT:
		return
	if origin_panel.visible or patron_panel.visible or contract_panel.visible or expedition_panel.visible:
		return
	if settings_panel.visible:
		return
	var pos: Vector2 = event.position
	if SETTINGS_BUTTON.has_point(pos):
		_open_settings()
		accept_event()
		return
	if save_panel_open:
		_handle_save_click(pos)
		accept_event()
		return
	for contract_id in contract_ids:
		if _node_rect(int(contract_id)).has_point(pos):
			selected_node = int(contract_id)
			_start_contract(int(contract_id))
			accept_event()
			return
	if ENDLESS_RECT.has_point(pos):
		_start_endless()
		accept_event()


func _center_text_in(text: String, rect: Rect2, size: int, color: Color) -> void:
	var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x
	draw_string(font, Vector2(rect.position.x + (rect.size.x - width) * 0.5, rect.position.y + rect.size.y * 0.5 + 3.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size, color)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if origin_panel.visible or patron_panel.visible or contract_panel.visible or expedition_panel.visible:
		return
	if settings_panel.visible:
		return
	if save_panel_open:
		if event.keycode == KEY_ESCAPE:
			save_panel_open = false
			save_confirm = ""
			queue_redraw()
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
	index = posmod(index + delta, contract_ids.size())
	selected_node = int(contract_ids[index])
	queue_redraw()


func _open_map_editor(force := false) -> void:
	if not force and not OS.is_debug_build():
		message = "按 F3 只在调试版开放；发行版用 --map-editor 启动"
		queue_redraw()
		return
	get_tree().change_scene_to_file("res://main/map_editor.tscn")


func _start_contract(contract_id: int) -> void:
	selected_node = contract_id
	if not GameState.is_contract_unlocked(contract_id):
		message = "前置委托尚未完成"
		queue_redraw()
		return
	pending_contract_id = contract_id
	pending_endless = false
	expedition_panel.open(contract_id, GameState.selected_patron, GameState.selected_contract_term, GameState.selected_support_units)
	queue_redraw()


func _begin_contract(contract_id: int) -> void:
	if not GameState.select_contract(contract_id):
		message = "该委托尚未解锁"
		queue_redraw()
		return
	get_tree().change_scene_to_file("res://scenes/battle.tscn")


func _on_patron_selected(patron_id: String) -> void:
	GameState.set_patron(patron_id)
	if patron_id == "freeports":
		contract_panel.open(GameState.selected_contract_term)
		queue_redraw()
		return
	GameState.set_contract_term("")
	var contract_id := pending_contract_id
	pending_contract_id = 0
	_begin_contract(contract_id)


func _on_contract_selected(term_id: String) -> void:
	if not GameState.set_contract_term(term_id):
		message = "商约无效"
		queue_redraw()
		return
	var contract_id := pending_contract_id
	pending_contract_id = 0
	_begin_contract(contract_id)


func _on_contract_panel_closed() -> void:
	pending_contract_id = 0
	queue_redraw()


func _on_patron_panel_closed() -> void:
	pending_contract_id = 0
	queue_redraw()


func _on_expedition_confirmed(patron_id: String, term_id: String, support_ids: Array) -> void:
	if not GameState.set_patron(patron_id):
		message = "委托方无效"
		queue_redraw()
		return
	if patron_id == "freeports" and not GameState.set_contract_term(term_id):
		message = "商约无效"
		queue_redraw()
		return
	GameState.set_support_selection(support_ids)
	if pending_endless:
		pending_endless = false
		pending_contract_id = 0
		if not GameState.select_endless():
			message = "通关终局委托后解锁无尽"
			queue_redraw()
			return
		get_tree().change_scene_to_file("res://scenes/battle.tscn")
		return
	var contract_id := pending_contract_id
	pending_contract_id = 0
	_begin_contract(contract_id)


func _on_expedition_closed() -> void:
	pending_contract_id = 0
	pending_endless = false
	queue_redraw()


func _start_endless() -> void:
	if not GameState.endless_unlocked:
		message = "通关终局委托后解锁无尽"
		queue_redraw()
		return
	pending_endless = true
	pending_contract_id = 0
	expedition_panel.open_endless(GameState.selected_support_units)
	queue_redraw()
