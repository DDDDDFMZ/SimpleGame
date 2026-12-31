class_name UIText
extends RefCounted

## Shared Chinese labels for UI. Data display names live in CSV/JSON; these are
## for enum values and short explanations that are not worth another data file.

const ROLE := {
	"vanguard": "先锋",
	"anti_armor": "破甲",
	"shock": "突击",
	"ranged": "远程",
	"flanker": "游击",
	"siege": "攻城",
	"aoe": "范围",
	"support": "辅助",
}

const ATTACK := {
	"melee": "近战",
	"ranged": "远程",
	"siege": "攻城",
}

const ATTACK_SHORT := {
	"melee": "近",
	"ranged": "远",
	"siege": "攻",
}

const ARMOR := {
	"light": "轻甲",
	"heavy": "重甲",
}

const ARMOR_SHORT := {
	"light": "轻",
	"heavy": "重",
}

const PASSIVE_NAME := {
	"shield_wall": "盾墙",
	"armor_pierce": "破甲",
	"volley": "齐射",
	"charge": "冲锋",
	"splash": "溅射",
	"siege_master": "攻城精通",
	"backstab": "背刺",
	"heal": "治疗",
}

const PASSIVE_DESC := {
	"shield_wall": "受到远程伤害 -30%",
	"armor_pierce": "对重甲伤害 1.25×",
	"volley": "站定后攻速 +25%",
	"charge": "首次攻击 2×",
	"splash": "命中后对附近 50% 溅射",
	"siege_master": "对重甲伤害 1.25×",
	"backstab": "对远程伤害 1.5×",
	"heal": "治疗最残血的友军",
}

const STATE := {
	"advance": "推进",
	"engage": "接敌",
	"attack": "攻击",
	"hold": "驻守",
	"forming": "成阵",
	"moving": "行军",
	"holding": "驻守",
	"fighting": "交战",
}


static func role_label(role: String) -> String:
	return String(ROLE.get(role, role))


static func attack_label(attack_type: String) -> String:
	return String(ATTACK.get(attack_type, attack_type))


static func attack_short(attack_type: String) -> String:
	return String(ATTACK_SHORT.get(attack_type, attack_type.substr(0, 1)))


static func armor_label(armor_type: String) -> String:
	return String(ARMOR.get(armor_type, armor_type))


static func armor_short(armor_type: String) -> String:
	return String(ARMOR_SHORT.get(armor_type, armor_type.substr(0, 1)))


static func passive_name(passive: String) -> String:
	if passive == "":
		return "无"
	return String(PASSIVE_NAME.get(passive, passive))


static func passive_desc(passive: String) -> String:
	if passive == "":
		return "无"
	return String(PASSIVE_DESC.get(passive, passive))


static func state_label(state: String) -> String:
	return String(STATE.get(state, state))


static func join_armor(values: Array) -> String:
	if values.is_empty():
		return "无"
	var parts: Array = []
	for value in values:
		parts.append(armor_label(String(value)))
	return "、".join(PackedStringArray(parts))


const SIM_CODES := {
	"ERR_UNKNOWN_UNIT": "未知职业",
	"ERR_INVALID_ROUTE": "路线无效",
	"ERR_NO_GOLD": "金币不足",
	"ERR_POP_FULL": "已达招募上限",
	"ERR_ON_COOLDOWN": "该职业仍在冷却",
	"ERR_UNIT_LOCKED": "职业尚未解锁",
	"ERR_GUILD_LOCKED": "协会尚未解锁",
	"ERR_GUILD_MAX": "协会已达最高等级",
	"ERR_RANK_MAX": "声望已达最高等级",
	"ERR_NEED_RANK": "需要声望等级 %d",
	"ERR_NEED_FAME": "需要击杀 %d 个悬赏目标",
	"ERR_NO_SUPPORT_SLOT": "当前没有支援位",
	"ERR_SUPPORT_WRONG_FACTION": "该支援单位不属于当前委托方",
	"ERR_SUPPORT_TRUST": "委托方信任不足",
	"ERR_SUPPORT_FULL": "支援位已满",
	"ERR_SUPPORT_USED": "该支援单位已出场",
	"ERR_UNREACHABLE": "无法抵达目标",
	"ERR_FORGE_LOCKED": "需要声望 R%d 解锁军械锻造",
	"ERR_FORGE_MAX": "军械锻造已达满级",
	"ERR_ORDER_LOCKED": "需要声望 R%d 解锁",
	"ERR_ORDER_COOLDOWN": "战术令冷却中 (%ds)",
	"ERR_ORDER_UNKNOWN": "未知战术令",
	"MSG_PROMOTED": "声望提升至 %d 级",
	"MSG_FORGED": "%s 升至 Lv.%d",
	"MSG_ORDER_USED": "战术令：%s",
	"MSG_DISMISSED": "遣散 %d 人 (+%d金)",
	"MSG_ENDLESS_WAVE": "无尽第 %d 波",
	"MSG_SUPPORT_SUMMONED": "支援单位：%s",
}


static func format_sim_code(code: String, args: Array = [], fallback: String = "") -> String:
	if code == "" or not SIM_CODES.has(code):
		return fallback
	var template := String(SIM_CODES[code])
	if args.is_empty():
		return template
	return template % args


static func join_names(values: Array) -> String:
	if values.is_empty():
		return "无"
	var parts: Array = []
	for value in values:
		parts.append(String(value))
	return "、".join(PackedStringArray(parts))
