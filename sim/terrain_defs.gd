class_name TerrainDefs
extends RefCounted

const DEFAULT_PATH := "res://data/terrain.json"
const REQUIRED_KEYS := [
	"id", "char", "name_cn", "walkable", "nav_cost", "speed_mult",
	"damage_mult", "concealment", "color", "pattern",
]

var defs: Dictionary = {}
var order: Array = []
var by_char: Dictionary = {}
var errors: Array = []
var source_path: String = ""


func _init() -> void:
	load_file(DEFAULT_PATH)


func load_file(path: String) -> bool:
	defs.clear()
	order.clear()
	by_char.clear()
	errors.clear()
	source_path = path
	if not FileAccess.file_exists(path):
		errors.append("地形文件不存在：%s" % path)
		return false
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		errors.append("地形文件为空：%s" % path)
		return false
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		errors.append("地形 JSON 格式错误：%s" % path)
		return false
	var raw_defs: Variant = (parsed as Dictionary).get("defs", [])
	if not (raw_defs is Array):
		errors.append("地形 defs 必须是数组")
		return false
	for raw in raw_defs:
		if typeof(raw) != TYPE_DICTIONARY:
			errors.append("地形条目不是对象")
			continue
		var d: Dictionary = raw
		for key in REQUIRED_KEYS:
			if not d.has(key):
				errors.append("地形 %s 缺少字段 %s" % [String(d.get("id", "?")), key])
		var def_id := String(d.get("id", "")).strip_edges()
		var ch := String(d.get("char", ""))
		if def_id == "" or ch.length() != 1:
			errors.append("地形 id/char 无效")
			continue
		if defs.has(def_id):
			errors.append("重复地形 id：%s" % def_id)
			continue
		if by_char.has(ch):
			errors.append("重复地形字符：%s" % ch)
			continue
		var entry := {
			"id": def_id,
			"char": ch,
			"name_cn": String(d.get("name_cn", def_id)),
			"walkable": bool(d.get("walkable", true)),
			"nav_cost": maxf(0.01, float(d.get("nav_cost", 1.0))),
			"speed_mult": maxf(0.01, float(d.get("speed_mult", 1.0))),
			"damage_mult": maxf(0.01, float(d.get("damage_mult", 1.0))),
			"concealment": bool(d.get("concealment", false)),
			"color": String(d.get("color", "#555555")),
			"pattern": String(d.get("pattern", def_id)),
		}
		if not entry["walkable"]:
			entry["nav_cost"] = 999.0
			entry["speed_mult"] = 0.0
		defs[def_id] = entry
		order.append(def_id)
		by_char[ch] = entry
	if defs.is_empty():
		errors.append("地形定义为空")
	return errors.is_empty()


func apply_dict(source: Dictionary) -> bool:
	var text := JSON.stringify(source)
	var temp := FileAccess.open("user://terrain_defs_tmp.json", FileAccess.WRITE)
	if temp == null:
		return false
	temp.store_string(text)
	temp.close()
	var path := "user://terrain_defs_tmp.json"
	var ok := load_file(path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return ok


func get_def(def_id: String) -> Dictionary:
	return defs.get(def_id, {})


func def_for_char(ch: String) -> Dictionary:
	return by_char.get(ch, {})


func has_char(ch: String) -> bool:
	return by_char.has(ch)


func char_for_id(def_id: String) -> String:
	var entry: Dictionary = defs.get(def_id, {})
	return String(entry.get("char", ""))


func id_for_char(ch: String) -> String:
	return String(by_char.get(ch, {}).get("id", ""))


func name_for_char(ch: String) -> String:
	return String(by_char.get(ch, {}).get("name_cn", "未知地形"))


func is_walkable_char(ch: String) -> bool:
	return bool(by_char.get(ch, {}).get("walkable", false))


func nav_cost(ch: String) -> float:
	return float(by_char.get(ch, {}).get("nav_cost", 999.0))


func speed_mult(ch: String) -> float:
	return float(by_char.get(ch, {}).get("speed_mult", 1.0))


func damage_mult(ch: String) -> float:
	return float(by_char.get(ch, {}).get("damage_mult", 1.0))


func has_concealment(ch: String) -> bool:
	return bool(by_char.get(ch, {}).get("concealment", false))


func color_for_char(ch: String) -> Color:
	var entry: Dictionary = by_char.get(ch, {})
	return Color(String(entry.get("color", "#555555")))


func pattern_for_char(ch: String) -> String:
	return String(by_char.get(ch, {}).get("pattern", "open"))


func as_array() -> Array:
	var result: Array = []
	for def_id in order:
		result.append((defs[def_id] as Dictionary).duplicate(true))
	return result
