class_name PlaytestLog
extends RefCounted

## Pure-local desensitized battle summary logger for blind playtesting.
## Zero network upload. Never records usernames, hostnames, absolute paths, or IPs.

const DEFAULT_DIR := "user://playtest_logs"
const MAX_LOGS := 30
const SCHEMA_VERSION := 1

static var log_dir_override: String = ""

var meta: Dictionary = {}
var tutorial_contract: int = 0
var _tutorial_started: Array = []
var _tutorial_completed: Array = []
var _tutorial_skipped: bool = false

var _recruit_clicks: int = 0
var _recruit_batches: int = 0
var _queue_cancels: int = 0
var _early_calls: int = 0
var _forge_upgrades: int = 0
var _forge_branches_chosen: Array = []
var _orders_cast: Dictionary = {}
var _guild_panel_opens: int = 0
var _promotions: int = 0
var _dismissals: int = 0
var _endless_pacts_chosen: Array = []

var _recruit_failed_clicks: int = 0
var _empty_ground_taps: int = 0
var _rapid_double_taps: int = 0
var _order_cancels: int = 0
var _pause_opens: int = 0
var _last_empty_tap_time: float = -10.0
var _last_empty_tap_pos: Vector2 = Vector2.ZERO


static func effective_dir() -> String:
	return log_dir_override if log_dir_override != "" else DEFAULT_DIR


func reset(p_meta: Dictionary = {}) -> void:
	meta = p_meta.duplicate(true)
	tutorial_contract = int(p_meta.get("tutorial_contract", 0))
	_tutorial_started.clear()
	_tutorial_completed.clear()
	_tutorial_skipped = false
	_recruit_clicks = 0
	_recruit_batches = 0
	_queue_cancels = 0
	_early_calls = 0
	_forge_upgrades = 0
	_forge_branches_chosen.clear()
	_orders_cast.clear()
	_guild_panel_opens = 0
	_promotions = 0
	_dismissals = 0
	_endless_pacts_chosen.clear()
	_recruit_failed_clicks = 0
	_empty_ground_taps = 0
	_rapid_double_taps = 0
	_order_cancels = 0
	_pause_opens = 0
	_last_empty_tap_time = -10.0
	_last_empty_tap_pos = Vector2.ZERO


func record_action(action_name: String, amount: int = 1) -> void:
	var n := maxi(1, amount)
	match action_name:
		"recruit_clicks":
			_recruit_clicks += n
		"recruit_batches":
			_recruit_batches += n
		"queue_cancels":
			_queue_cancels += n
		"early_calls":
			_early_calls += n
		"forge_upgrades":
			_forge_upgrades += n
		"guild_panel_opens":
			_guild_panel_opens += n
		"promotions":
			_promotions += n
		"dismissals":
			_dismissals += n


func record_order_cast(order_id: String) -> void:
	if order_id == "":
		return
	_orders_cast[order_id] = int(_orders_cast.get(order_id, 0)) + 1


func record_forge(branch_id: String = "") -> void:
	_forge_upgrades += 1
	if branch_id != "" and not _forge_branches_chosen.has(branch_id):
		_forge_branches_chosen.append(branch_id)


func record_endless_pact(pact_id: String) -> void:
	if pact_id != "":
		_endless_pacts_chosen.append(pact_id)


func record_tutorial_start(step_id: String) -> void:
	if step_id != "" and not _tutorial_started.has(step_id):
		_tutorial_started.append(step_id)


func record_tutorial_complete(step_id: String) -> void:
	if step_id != "" and not _tutorial_completed.has(step_id):
		_tutorial_completed.append(step_id)


func record_tutorial_finish(skipped: bool) -> void:
	if skipped:
		_tutorial_skipped = true


func record_empty_ground_tap(screen_pos: Vector2, now_s: float) -> void:
	_empty_ground_taps += 1
	if now_s - _last_empty_tap_time <= 0.45 and screen_pos.distance_to(_last_empty_tap_pos) <= 28.0:
		_rapid_double_taps += 1
	_last_empty_tap_time = now_s
	_last_empty_tap_pos = screen_pos


func record_order_cancel() -> void:
	_order_cancels += 1


func record_failed_recruit() -> void:
	_recruit_failed_clicks += 1


func record_pause() -> void:
	_pause_opens += 1


func _compute_stuck_step() -> String:
	for sid in _tutorial_started:
		if not _tutorial_completed.has(sid):
			return String(sid)
	return ""


func build_payload(snapshot: Dictionary, outcome: String, loss_reason: String, real_elapsed_s: float) -> Dictionary:
	var hp_arr: Array = snapshot.get("base_hp", [0, 0])
	var base_hp_left := int(hp_arr[0]) if not hp_arr.is_empty() else 0
	var stats: Dictionary = snapshot.get("result_stats", {})
	var ver := String(ProjectSettings.get_setting("application/config/version", "1.2.0"))
	var orders_total := 0
	for k in _orders_cast:
		orders_total += int(_orders_cast[k])
	var dt := Time.get_datetime_dict_from_system(false)
	var stamp := "%04d-%02d-%02dT%02d:%02d:%02d" % [
		int(dt.get("year", 2027)), int(dt.get("month", 1)), int(dt.get("day", 1)),
		int(dt.get("hour", 0)), int(dt.get("minute", 0)), int(dt.get("second", 0)),
	]
	return {
		"schema": SCHEMA_VERSION,
		"app_version": ver,
		"timestamp": stamp,
		"unix_time": int(Time.get_unix_time_from_system()),
		"platform": String(meta.get("platform", "desktop")),
		"touch_ui": bool(meta.get("touch_ui", false)),
		"contract": int(meta.get("contract", snapshot.get("contract", 0))),
		"endless": bool(meta.get("endless", String(snapshot.get("mode", "")) == "endless")),
		"level_id": String(meta.get("level_id", "")),
		"origin": String(meta.get("origin", "")),
		"patron": String(meta.get("patron", snapshot.get("patron_id", ""))),
		"contract_term": String(meta.get("contract_term", "")),
		"hero_level": int(meta.get("hero_level", snapshot.get("hero_level", 1))),
		"outcome": outcome,
		"loss_reason": loss_reason,
		"sim_time_s": roundf(float(snapshot.get("elapsed", snapshot.get("time", 0.0))) * 10.0) / 10.0,
		"real_time_s": roundf(maxf(0.0, real_elapsed_s) * 10.0) / 10.0,
		"stars": int(snapshot.get("stars", 0)),
		"wave_index": int(snapshot.get("wave_index", 0)),
		"base_hp_left": base_hp_left,
		"gold_unspent": int(snapshot.get("gold", 0)),
		"kills": int(snapshot.get("kills", 0)),
		"units_lost": int(stats.get("units_lost", 0)),
		"rep_rank": int(snapshot.get("rep_rank", 0)),
		"actions": {
			"recruit_clicks": _recruit_clicks,
			"recruit_batches": _recruit_batches,
			"queue_cancels": _queue_cancels,
			"early_calls": _early_calls,
			"forge_upgrades": _forge_upgrades,
			"forge_branches_chosen": _forge_branches_chosen.duplicate(),
			"orders_cast": _orders_cast.duplicate(),
			"orders_total": orders_total,
			"guild_panel_opens": _guild_panel_opens,
			"promotions": _promotions,
			"dismissals": _dismissals,
			"endless_pacts_chosen": _endless_pacts_chosen.duplicate(),
		},
		"tutorial": {
			"contract": tutorial_contract,
			"steps_started": _tutorial_started.duplicate(),
			"steps_completed": _tutorial_completed.duplicate(),
			"skipped": _tutorial_skipped,
			"stuck_step": _compute_stuck_step(),
		},
		"ux_friction": {
			"recruit_failed_clicks": _recruit_failed_clicks,
			"empty_ground_taps": _empty_ground_taps,
			"rapid_double_taps": _rapid_double_taps,
			"order_cancels": _order_cancels,
			"pause_opens": _pause_opens,
		},
	}


func write_summary(snapshot: Dictionary, outcome: String, loss_reason: String, real_elapsed_s: float) -> String:
	if DisplayServer.get_name() == "headless" and log_dir_override == "":
		return ""
	var payload := build_payload(snapshot, outcome, loss_reason, real_elapsed_s)
	var dir_path := effective_dir()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
	var tag := "endless" if bool(payload.get("endless", false)) else ("c%d" % int(payload.get("contract", 0)))
	var stamp := int(payload.get("unix_time", Time.get_unix_time_from_system()))
	var file_path := "%s/log_%d_%s.json" % [dir_path, stamp, tag]
	var counter := 1
	while FileAccess.file_exists(file_path):
		file_path = "%s/log_%d_%s_%d.json" % [dir_path, stamp, tag, counter]
		counter += 1
	var f := FileAccess.open(file_path, FileAccess.WRITE)
	if f == null:
		return ""
	f.store_string(JSON.stringify(payload, "\t"))
	f.close()
	_prune_logs(dir_path)
	return file_path


static func _prune_logs(dir_path: String) -> void:
	var files := list_logs(dir_path)
	if files.size() <= MAX_LOGS:
		return
	for i in range(MAX_LOGS, files.size()):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(String(files[i])))


static func list_logs(p_dir: String = "") -> Array:
	var dir_path := p_dir if p_dir != "" else effective_dir()
	var abs_dir := ProjectSettings.globalize_path(dir_path)
	if not DirAccess.dir_exists_absolute(abs_dir):
		return []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return []
	var entries: Array = []
	for file_name in dir.get_files():
		var name_s := String(file_name)
		if not name_s.ends_with(".json"):
			continue
		var full_p := dir_path + "/" + name_s
		entries.append({
			"path": full_p,
			"mtime": FileAccess.get_modified_time(full_p),
			"name": name_s,
		})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ma := int(a["mtime"])
		var mb := int(b["mtime"])
		if ma == mb:
			return String(a["name"]) > String(b["name"])
		return ma > mb
	)
	var out: Array = []
	for e in entries:
		out.append(String(e["path"]))
	return out


static func format_summary_text(payload: Dictionary) -> String:
	var mode_txt := "无尽悬赏" if bool(payload.get("endless", false)) else ("委托 %d" % int(payload.get("contract", 0)))
	var out_raw := String(payload.get("outcome", ""))
	var out_txt := "胜利" if out_raw == "victory" else ("失守" if out_raw == "defeat" else "中途退出")
	var reason := String(payload.get("loss_reason", ""))
	if reason != "":
		out_txt += "(%s)" % reason
	var plat_txt := "Android" if String(payload.get("platform", "desktop")) == "android" else "PC"
	var act: Dictionary = payload.get("actions", {})
	var ux: Dictionary = payload.get("ux_friction", {})
	var tut: Dictionary = payload.get("tutorial", {})
	var branches: Array = act.get("forge_branches_chosen", [])
	var branch_txt := "/".join(PackedStringArray(branches)) if not branches.is_empty() else "无"
	var stuck := String(tut.get("stuck_step", ""))
	var line1 := "[灰港盲测 v%s | %s] %s · %s · 星%d · 波%d · 余血%d · %.0fs" % [
		String(payload.get("app_version", "1.2.0")), plat_txt, mode_txt, out_txt,
		int(payload.get("stars", 0)), int(payload.get("wave_index", 0)),
		int(payload.get("base_hp_left", 0)), float(payload.get("sim_time_s", 0.0)),
	]
	var line2 := "出身:%s 委托方:%s 团长Lv.%d | 余金:%d 击杀:%d 战损:%d 声望R%d" % [
		String(payload.get("origin", "-")), String(payload.get("patron", "-")),
		int(payload.get("hero_level", 1)), int(payload.get("gold_unspent", 0)),
		int(payload.get("kills", 0)), int(payload.get("units_lost", 0)), int(payload.get("rep_rank", 0)),
	]
	var line3 := "招募:%d(批量%d/撤%d) 提前波:%d 锻造:%d(分支:%s) 号令:%d 晋级:%d 遣散:%d" % [
		int(act.get("recruit_clicks", 0)), int(act.get("recruit_batches", 0)), int(act.get("queue_cancels", 0)),
		int(act.get("early_calls", 0)), int(act.get("forge_upgrades", 0)), branch_txt,
		int(act.get("orders_total", 0)), int(act.get("promotions", 0)), int(act.get("dismissals", 0)),
	]
	var line4 := "教学卡点:%s | 摩擦: 招募失败%d 空地点%d 连点%d 暂停%d" % [
		stuck if stuck != "" else "无",
		int(ux.get("recruit_failed_clicks", 0)), int(ux.get("empty_ground_taps", 0)),
		int(ux.get("rapid_double_taps", 0)), int(ux.get("pause_opens", 0)),
	]
	return "\n".join(PackedStringArray([line1, line2, line3, line4]))


static func latest_summary_text(p_dir: String = "") -> String:
	var files := list_logs(p_dir)
	if files.is_empty():
		return ""
	var text := FileAccess.get_file_as_string(String(files[0]))
	if text.is_empty():
		return ""
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return ""
	return format_summary_text(parsed)
