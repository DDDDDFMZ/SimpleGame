class_name BattleEvent
extends RefCounted

## Structured simulation event consumed by view/audio/floating-text layers.

var type: String = ""
var tick: int = 0
var pos: Vector2 = Vector2.ZERO
var payload: Dictionary = {}


func _init(p_type: String = "", p_tick: int = 0, p_pos: Vector2 = Vector2.ZERO, p_payload: Dictionary = {}) -> void:
	type = p_type
	tick = p_tick
	pos = p_pos
	payload = p_payload


func to_dict() -> Dictionary:
	return {
		"type": type,
		"tick": tick,
		"pos": [pos.x, pos.y],
		"payload": payload,
	}
