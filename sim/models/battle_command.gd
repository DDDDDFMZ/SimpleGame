class_name BattleCommand
extends RefCounted

var type: String = ""
var team: int = 0
var route: Variant = 0
var def_id: String = ""
var elite: bool = false
var guild_id: String = ""
var branch_id: String = ""
var unit_ids: Array = []
var world_pos: Vector2 = Vector2.ZERO
var count: int = 1
var queue_index: int = -1


static func spawn(p_team: int, p_route: Variant, p_def_id: String, p_elite: bool = false) -> RefCounted:
	var c := new()
	c.type = "spawn"
	c.team = p_team
	c.route = p_route
	c.def_id = p_def_id
	c.elite = p_elite
	return c


static func charter_spawn(p_def_id: String, p_route: Variant) -> RefCounted:
	var c := new()
	c.type = "charter_spawn"
	c.def_id = p_def_id
	c.route = p_route
	return c


static func guild_action(p_guild_id: String) -> RefCounted:
	var c := new()
	c.type = "guild_action"
	c.guild_id = p_guild_id
	return c


static func promote() -> RefCounted:
	var c := new()
	c.type = "promote"
	return c


static func rally(p_route: Variant, p_pos: Vector2) -> RefCounted:
	var c := new()
	c.type = "rally"
	c.route = p_route
	c.world_pos = p_pos
	return c


static func move_squad(p_ids: Array, p_pos: Vector2) -> RefCounted:
	var c := new()
	c.type = "move_squad"
	c.unit_ids = p_ids.duplicate()
	c.world_pos = p_pos
	return c


static func hold_squad(p_ids: Array) -> RefCounted:
	var c := new()
	c.type = "hold_squad"
	c.unit_ids = p_ids.duplicate()
	return c


static func return_squad(p_ids: Array) -> RefCounted:
	var c := new()
	c.type = "return_squad"
	c.unit_ids = p_ids.duplicate()
	return c


static func forge_guild(p_guild_id: String, p_branch_id: String = "") -> RefCounted:
	var c := new()
	c.type = "forge_guild"
	c.guild_id = p_guild_id
	c.branch_id = p_branch_id
	return c


static func call_wave_early() -> RefCounted:
	var c := new()
	c.type = "call_wave_early"
	return c


static func choose_endless_pact(p_pact_id: String) -> RefCounted:
	var c := new()
	c.type = "choose_endless_pact"
	c.def_id = p_pact_id
	return c


static func tactical_order(p_order_id: String, p_world_pos: Vector2, p_route: Variant = 0) -> RefCounted:
	var c := new()
	c.type = "tactical_order"
	c.def_id = p_order_id
	c.world_pos = p_world_pos
	c.route = p_route
	return c


static func dismiss_units(p_ids: Array) -> RefCounted:
	var c := new()
	c.type = "dismiss_units"
	c.unit_ids = p_ids.duplicate()
	return c


static func enqueue_recruit(p_route: Variant, p_def_id: String, p_count: int = 1) -> RefCounted:
	var c := new()
	c.type = "enqueue_recruit"
	c.route = p_route
	c.def_id = p_def_id
	c.count = maxi(1, p_count)
	return c


static func cancel_recruit_queue(p_index: int) -> RefCounted:
	var c := new()
	c.type = "cancel_recruit_queue"
	c.queue_index = p_index
	return c


static func clear_recruit_queue() -> RefCounted:
	var c := new()
	c.type = "clear_recruit_queue"
	return c
