class_name UnitModifier
extends RefCounted

## Unified stat/combat modifier pipeline for passives, guild T3 auras, favor,
## contracts, terrain effects, and future hero skills/buffs.
## op: "mul" or "add"
## stat: "hp", "damage", "attack_interval", "range", "heal_amount", "speed",
##       "damage_dealt", "damage_taken"
## expires_at: < 0 means permanent until removed by source.

var source: String = ""
var stat: String = ""
var op: String = "mul"
var value: float = 1.0
var expires_at: float = -1.0
var condition: Dictionary = {}


func _init(p_source: String = "", p_stat: String = "", p_op: String = "mul", p_value: float = 1.0, p_expires_at: float = -1.0, p_condition: Dictionary = {}) -> void:
	source = p_source
	stat = p_stat
	op = p_op
	value = p_value
	expires_at = p_expires_at
	condition = p_condition.duplicate()


func is_expired(now: float) -> bool:
	return expires_at >= 0.0 and now >= expires_at


func matches(context: Dictionary) -> bool:
	for key in condition:
		var want: Variant = condition[key]
		if key == "min_stationary":
			if float(context.get("stationary_time", 0.0)) < float(want):
				return false
		else:
			if context.get(key) != want:
				return false
	return true
