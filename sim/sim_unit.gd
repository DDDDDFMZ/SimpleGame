class_name SimUnit
extends RefCounted

const UnitModifierScript := preload("res://sim/models/unit_modifier.gd")

var id: int
var team: int
var def_id: String
var def: Dictionary
var pos: Vector2 = Vector2.ZERO
var prev_pos: Vector2 = Vector2.ZERO
var x: float = 0.0
var y: float = 0.0

var cluster_id: int = -1
var cluster_detect_range: float = 0.0
var goal_dirty: bool = true
var route_id: String = ""
var station_rank: int = 0
var station_slot: int = -1
var squad_id: int = -1
var squad_rank: int = -1
var squad_state: String = ""
var move_priority: bool = false
var move_speed_cap: float = INF

var hp: float
var max_hp: float
var damage: float
var attack_interval: float
var attack_range: float
var speed: float
var attack_type: String
var armor_type: String
var passive: String
var abilities: Array[String] = []
var modifiers: Array = []
var projectile_speed: float
var aggro_range: float
var body_width: float = 14.0
var body_height: float = 20.0

var attack_cd: float = 0.0
var target_id: int = -1
var last_attacker_id: int = -1
var last_hit_time: float = -999.0
var state: String = "advance"
var alive: bool = true
var slot: int = 0
var charge_used: bool = false
var stationary_time: float = 0.0
var is_elite: bool = false
var is_target: bool = false
var is_structure: bool = false
var linked_econ_node_id: String = ""
var is_boss: bool = false
var boss_phase: int = 1
var ability_timer: float = 0.0
var spawn_wave: int = 0
var paid_cost: int = 0
var spawn_time: float = -999.0
var manual_order: bool = false
var target_point: Vector2 = Vector2.ZERO
var hold_position: bool = false
var explicit_hold: bool = false
var guard_pos: Vector2 = Vector2.ZERO
var has_guard_pos: bool = false
var at_base: bool = false
var facing_left: bool = false
var _facing_flip_ticks: int = 0
var combat_cooldown: float = 0.0
var heal_cd: float = 0.0
var heal_amount: float = 0.0
var heal_interval: float = 0.0
var heal_range: float = 0.0
var shield_hp: float = 0.0
var shield_expire: float = 0.0

# M8.6 grid movement / formation state.
var goal_pos: Vector2 = Vector2.ZERO
var has_goal: bool = false
var nav_path: PackedVector2Array = PackedVector2Array()
var nav_index: int = 0
var checkpoint_index: int = 0
var slot_world: Vector2 = Vector2.ZERO
var slot_index: int = -1
var slot_row: int = 0
var slot_col: int = 0
var slot_depth: float = 0.0
var terrain_char: String = "."
var concealed: bool = false
var ambush_ready: bool = false
var reveal_until: float = -999.0
var stuck_time: float = 0.0
var last_move_pos: Vector2 = Vector2.ZERO
var group_arrived: bool = false


func _init(p_id: int, p_team: int, p_def_id: String, p_def: Dictionary, p_pos: Vector2, p_elite: bool = false, p_target: bool = false) -> void:
	id = p_id
	team = p_team
	def_id = p_def_id
	def = p_def
	pos = p_pos
	prev_pos = p_pos
	x = p_pos.x
	y = p_pos.y
	is_elite = p_elite
	is_target = p_target
	facing_left = p_team != 0

	max_hp = float(def.get("hp", 100.0))
	if is_elite:
		max_hp *= 1.5
	hp = max_hp
	damage = float(def.get("damage", 10.0))
	attack_interval = float(def.get("attack_interval", 1.0))
	attack_range = float(def.get("range", 24.0))
	speed = float(def.get("speed", 50.0))
	attack_type = String(def.get("attack_type", "melee"))
	armor_type = String(def.get("armor_type", "light"))
	passive = String(def.get("passive", ""))
	abilities.clear()
	var raw_abilities: Variant = def.get("abilities", [])
	if raw_abilities is Array and not (raw_abilities as Array).is_empty():
		for ab in raw_abilities:
			var ab_id := String(ab)
			if ab_id != "" and not abilities.has(ab_id):
				abilities.append(ab_id)
		if passive == "" and not abilities.is_empty():
			passive = abilities[0]
	elif passive != "":
		abilities.append(passive)
	projectile_speed = float(def.get("projectile_speed", 0.0))
	aggro_range = maxf(110.0, attack_range + 30.0)
	body_width = float(def.get("body_width", 14.0))
	body_height = float(def.get("body_height", 20.0))
	heal_amount = float(def.get("heal_amount", 0.0))
	heal_interval = float(def.get("heal_interval", 0.0))
	heal_range = float(def.get("heal_range", 0.0))
	is_structure = bool(def.get("is_structure", false))
	is_boss = bool(def.get("is_boss", false))
	boss_phase = 1
	if is_boss:
		shield_hp = max_hp * 0.22
		shield_expire = 99999.0
		ability_timer = 10.0
	elif is_structure:
		ability_timer = 18.0


func set_position(new_pos: Vector2) -> void:
	pos = new_pos
	x = new_pos.x
	y = new_pos.y


func has_ability(ability_id: String) -> bool:
	return abilities.has(ability_id) or passive == ability_id


func add_modifier(mod: RefCounted) -> void:
	if mod != null:
		modifiers.append(mod)


func remove_modifiers_by_source(source_name: String) -> void:
	var kept: Array = []
	for mod in modifiers:
		if String(mod.source) != source_name:
			kept.append(mod)
	modifiers = kept


func prune_modifiers(now: float) -> void:
	if modifiers.is_empty():
		return
	var kept: Array = []
	for mod in modifiers:
		if not mod.is_expired(now):
			kept.append(mod)
	modifiers = kept


func effective_speed(now: float) -> float:
	if modifiers.is_empty():
		return speed
	var add_sum := 0.0
	var mul_prod := 1.0
	for mod in modifiers:
		if mod.stat != "speed" or mod.is_expired(now):
			continue
		if mod.op == "add":
			add_sum += float(mod.value)
		else:
			mul_prod *= float(mod.value)
	return maxf(5.0, (speed + add_sum) * mul_prod)
