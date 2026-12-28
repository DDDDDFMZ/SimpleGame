class_name BaseState
extends RefCounted

var id: String = ""
var team: int = 0
var pos: Vector2 = Vector2.ZERO
var radius: float = 30.0
var hp: int = 20
var max_hp: int = 20
var name_cn: String = ""


func _init(p_id: String = "", p_team: int = 0, p_pos: Vector2 = Vector2.ZERO, p_radius: float = 30.0, p_max_hp: int = 20, p_name_cn: String = "") -> void:
	id = p_id
	team = p_team
	pos = p_pos
	radius = p_radius
	max_hp = maxi(1, p_max_hp)
	hp = max_hp
	name_cn = p_name_cn


func is_alive() -> bool:
	return hp > 0


func take_damage(amount: int) -> int:
	var dealt := mini(hp, maxi(0, amount))
	hp -= dealt
	return dealt


func to_dict() -> Dictionary:
	return {
		"id": id,
		"team": team,
		"pos": [pos.x, pos.y],
		"radius": radius,
		"hp": hp,
		"max_hp": max_hp,
		"name_cn": name_cn,
	}
