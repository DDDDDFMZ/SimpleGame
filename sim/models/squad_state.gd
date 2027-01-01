class_name SquadState
extends RefCounted

var id: int = 0
var route_id: String = ""
var member_ids: Array = []
var leader_id: int = -1
var speed_cap: float = INF
var effective_cap: float = INF
var spacing: float = 16.0
var path: PackedVector2Array = PackedVector2Array()
var path_length: float = 0.0
var anchor_s: float = 0.0
var anchor_pos: Vector2 = Vector2.ZERO
var forward: Vector2 = Vector2.RIGHT
var target_pos: Vector2 = Vector2.ZERO
var state: String = "forming"
var arrived: bool = false
var arrive_time: float = 0.0
var move_priority: bool = true
var cols: int = 1
var rows: int = 1
var slots: Array = []
var slot_by_id: Dictionary = {}
var terminal_slots: Array = []
var refresh_timer: float = 0.0
var expand_timer: float = 0.0
var shrink_timer: float = 0.0
var reflow_dirty: bool = true
var anchor_speed: float = 0.0


func to_dict() -> Dictionary:
	return {
		"id": id,
		"route_id": route_id,
		"member_ids": member_ids.duplicate(),
		"leader_id": leader_id,
		"speed_cap": speed_cap,
		"effective_cap": effective_cap,
		"spacing": spacing,
		"path": path,
		"path_length": path_length,
		"anchor_s": anchor_s,
		"anchor_pos": anchor_pos,
		"forward": forward,
		"target_pos": target_pos,
		"state": state,
		"arrived": arrived,
		"arrive_time": arrive_time,
		"move_priority": move_priority,
		"cols": cols,
		"rows": rows,
		"slots": slots,
		"slot_by_id": slot_by_id,
		"terminal_slots": terminal_slots,
		"refresh_timer": refresh_timer,
		"reflow_dirty": reflow_dirty,
		"anchor_speed": anchor_speed,
	}

