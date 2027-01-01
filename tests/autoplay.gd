extends SceneTree

const LEVELS := [
	{"id": 1, "path": "res://data/levels/level_01.json", "guilds": ["iron"]},
	{"id": 6, "path": "res://data/levels/level_06.json", "guilds": ["iron"]},
	{"id": 2, "path": "res://data/levels/level_02.json", "guilds": ["iron", "verdant"]},
	{"id": 7, "path": "res://data/levels/level_07.json", "guilds": ["iron", "verdant", "arcane"]},
	{"id": 3, "path": "res://data/levels/level_03.json", "guilds": ["iron", "verdant", "arcane"]},
	{"id": 4, "path": "res://data/levels/level_04.json", "guilds": ["iron", "verdant", "arcane"], "patron": "crown", "patron_bonus": {"gold": 10, "pop": 0}},
	{"id": 5, "path": "res://data/levels/level_05.json", "guilds": ["iron", "verdant", "arcane"]},
]
const SPAM := ["archer", "mage", "swordsman", "spearman", "rogue", "cleric", "knight", "catapult"]
const ORIGIN_GUILDS := {
	"iron_veteran": "iron",
	"verdant_ranger": "verdant",
	"arcane_scholar": "arcane",
}
const CONTRACT_BONUS := {
	"gold": {"text": "现货现结：起始金 +20", "gold": 20, "pop": 0, "cost_mult": 1.0},
	"supply": {"text": "长期供货：招募费用 -8%", "gold": 0, "pop": 0, "cost_mult": 0.92},
	"dock": {"text": "码头通行权：兵力上限 +1", "gold": 0, "pop": 1, "cost_mult": 1.0},
}


func _initialize() -> void:
	var origin_id := _origin_from_args()
	var patron_override := _arg_value("--patron")
	var term_override := _arg_value("--term")
	var strategy := _arg_value("--strategy")
	if strategy == "":
		strategy = "promo_first"
	print("origin=%s patron=%s term=%s strategy=%s" % [origin_id, patron_override if patron_override != "" else "default", term_override, strategy])
	var all_won := true
	for entry in LEVELS:
		var level := _load_json(String(entry["path"]))
		var run_guilds: Array = (entry["guilds"] as Array).duplicate()
		var origin_guild := String(ORIGIN_GUILDS.get(origin_id, ""))
		if origin_guild != "" and not run_guilds.has(origin_guild):
			run_guilds.append(origin_guild)
		var node_id := int(entry.get("id", 0))
		var patron := String(entry.get("patron", ""))
		var patron_bonus: Dictionary = entry.get("patron_bonus", {})
		var term := ""
		if node_id == 4 and patron_override != "":
			patron = "" if patron_override == "none" else patron_override
			if patron == "crown":
				patron_bonus = {"gold": 10, "pop": 0}
			elif patron == "freeports":
				patron_bonus = {"gold": 15, "pop": 0}
			else:
				patron_bonus = {}
		if node_id == 4 and patron == "freeports" and term_override != "":
			term = term_override
		var contract_bonus: Dictionary = CONTRACT_BONUS.get(term, {})
		var result := _run_level(level, run_guilds, origin_id, patron, patron_bonus, term, contract_bonus, strategy)
		print("node %d %s: finished=%s winner=%d t=%.1f base=%s wave=%d/%d gold=%.1f cap=%d/%d" % [
			node_id, String(entry["path"]).get_file(), result["finished"], result["winner"], result["elapsed"],
			str(result["base"]), result["wave"], result["wave_count"], result["gold"],
			result["pop"], result["pop_max"],
		])
		if not result["finished"] or result["winner"] != BattleSim.PLAYER:
			all_won = false

	var endless_level := _load_json("res://data/levels/endless.json")
	var endless := _run_level(endless_level, ["iron", "verdant", "arcane"], origin_id, "", {}, "", {}, strategy)
	print("endless: waves=%d finished=%s winner=%d base=%s score=%d" % [
		endless["endless_wave"], endless["finished"], endless["winner"], str(endless["base"]), endless["score"],
	])
	if int(endless["endless_wave"]) < 10:
		all_won = false
	quit(0 if all_won else 1)


func _origin_from_args() -> String:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		var arg := String(args[i])
		if arg.begins_with("--origin="):
			var value := arg.substr("--origin=".length())
			if ORIGIN_GUILDS.has(value):
				return value
		elif arg == "--origin" and i + 1 < args.size():
			var value := String(args[i + 1])
			if ORIGIN_GUILDS.has(value):
				return value
	return "iron_veteran"


func _arg_value(name: String) -> String:
	var args := OS.get_cmdline_user_args()
	for i in range(args.size()):
		var arg := String(args[i])
		if arg.begins_with(name + "="):
			return arg.substr(name.length() + 1)
		if arg == name and i + 1 < args.size():
			return String(args[i + 1])
	return ""


func _run_level(level: Dictionary, guilds: Array, origin_id: String, patron: String = "", patron_bonus: Dictionary = {}, term: String = "", contract_bonus: Dictionary = {}, strategy: String = "promo_first") -> Dictionary:
	var profile := {
		"unlocked_guilds": guilds,
		"origin_id": origin_id,
		"patron_id": patron,
		"patron_name": patron,
		"patron_rank": 1 if patron != "" else 0,
		"patron_bonus": patron_bonus,
		"contract_term": term,
		"contract_text": String(contract_bonus.get("text", "")),
		"contract_bonus": contract_bonus,
	}
	var sim := BattleSim.new(12345, 20, 1, level, true, profile)
	var lines_set := false

	for i in range(18000):
		if not sim.pending_endless_choices.is_empty():
			sim.queue_choose_endless_pact(String(sim.pending_endless_choices[0].get("id", "")))
		var route_count := sim.player_spawns.size()
		var use_routes := mini(route_count, 3)
		if not lines_set:
			var base_pos: Vector2 = sim.map_data.base_pos(BattleSim.PLAYER)
			for route_index in range(use_routes):
				sim.queue_set_rally(route_index, base_pos + Vector2(20, 0))
			lines_set = true

		# Establish cheap contacts first; only expand when the war chest is healthy.
		for guild_id in guilds:
			if int(sim.guild_tier.get(String(guild_id), -1)) < 0:
				sim.queue_guild_action(String(guild_id))
		var reserve_promo := 0
		if sim.rep_rank < sim.promo_kills.size() and sim.fame >= int(sim.promo_kills[sim.rep_rank]):
			var p_cost := int(sim.promo_cost[sim.rep_rank])
			if sim.gold >= p_cost:
				sim.queue_promote()
			elif strategy == "promo_first":
				reserve_promo = p_cost
		if sim.gold > 60.0 + float(reserve_promo):
			for guild_id in guilds:
				if int(sim.guild_tier.get(String(guild_id), -1)) < 2:
					sim.queue_guild_action(String(guild_id))
					break
		# Opportunistically forge unlocked guilds at R2+.
		if sim.rep_rank >= 2 and sim.gold > 150.0 + float(reserve_promo):
			for guild_id in guilds:
				var gid := String(guild_id)
				if int(sim.guild_tier.get(gid, -1)) >= 0 and sim.economy.forge_level(gid) < 3:
					var f_levels: Array = sim.guild_defs.get(gid, {}).get("forge_levels", [])
					var flv: int = sim.economy.forge_level(gid)
					if flv < f_levels.size() and sim.gold >= int(f_levels[flv].get("cost", 999)) + reserve_promo:
						sim.queue_forge(gid)
						break
		# Periodically exercise tactical orders when enemies are present.
		if sim.rep_rank >= 1 and (i % 40 == 0):
			var first_enemy: SimUnit = null
			var injured_ally: SimUnit = null
			var first_ally: SimUnit = null
			for u in sim.units:
				if not u.alive:
					continue
				if u.team == BattleSim.ENEMY and first_enemy == null:
					first_enemy = u
				elif u.team == BattleSim.PLAYER:
					if first_ally == null:
						first_ally = u
					if injured_ally == null and u.hp < u.max_hp * 0.72:
						injured_ally = u
			if first_enemy != null:
				if injured_ally != null and sim.economy.order_cooldown("field_heal") <= 0.0 and sim.gold >= sim.economy.order_cost("field_heal") + reserve_promo:
					sim.queue_order("field_heal", injured_ally.pos)
				elif first_ally != null and sim.economy.order_cooldown("march_drum") <= 0.0 and sim.gold >= sim.economy.order_cost("march_drum") + reserve_promo + 50:
					sim.queue_order("march_drum", first_ally.pos)
				elif sim.rep_rank >= 3 and sim.get_pop_used() < sim.pop_max and sim.economy.order_cooldown("emergency_veteran") <= 0.0 and sim.gold >= sim.economy.order_cost("emergency_veteran") + reserve_promo:
					sim.queue_order("emergency_veteran", Vector2.ZERO, 0)

		if reserve_promo == 0 or sim.gold > float(reserve_promo) + 40.0:
			for def_id in SPAM:
				for route_index in range(use_routes):
					sim.queue_spawn(BattleSim.PLAYER, route_index, String(def_id))
		sim.tick()
		if sim.is_finished():
			break

	return {
		"finished": sim.is_finished(),
		"winner": sim.winner,
		"elapsed": sim.elapsed,
		"base": sim.base_hp.duplicate(),
		"wave": sim.next_wave_index,
		"wave_count": sim.wave_count,
		"gold": sim.gold,
		"pop": sim.get_pop_used(),
		"pop_max": sim.pop_max,
		"endless_wave": sim.endless_wave,
		"score": sim.score if sim.endless_mode else 0,
	}


func _load_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty():
		return {}
	var parsed: Variant = JSON.parse_string(text)
	return parsed if typeof(parsed) == TYPE_DICTIONARY else {}
