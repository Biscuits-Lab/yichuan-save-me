extends RefCounted

const Monsters = preload("res://scripts/tideward_monsters.gd")
const Evolution = preload("res://scripts/tideward_evolution.gd")

const MAX_LEVEL := 10
const MAX_STARS := 3
const STAR_HP := 6
const STAR_POWER := 2
const CARRY_LIMIT := 3
const AWAKEN_LEVEL := 6
const AWAKEN_WINS := 3
const AWAKEN_HP := 8
const AWAKEN_POWER := 2
const PROBE_SUPPLY := 5
const KIT_SUPPLY := 3
const MAX_STACK := 99
const MAX_RANK := 3
const MAX_COINS := 9999
const HEAL_AMOUNT := 16
const BOOST_POWER := 4
const BOOST_HITS := 2
const MEAL_RECOVERY := 12
const SODA_RECOVERY := 8
const SIDESTEP_DAMAGE := 4
const DRAW_PRICE := 12
const DRAW_BATCH_SIZE := 5
const DRAW_WEIGHTS := {"常见": 52, "稀有": 28, "史诗": 16, "传说": 4}
const RARITY_COLORS := {
	"常见": Color("c2cdda"), "稀有": Color("98d6ff"),
	"史诗": Color("d6b7ff"), "传说": Color("ffcf85"),
}
# Minimum level for slots two, three and four. Zero means the species has no fourth slot.
const SKILL_LEVELS := {"常见": [2, 7, 0], "稀有": [2, 6, 10], "史诗": [2, 5, 9], "传说": [1, 4, 8]}
const RARITY_GROWTH := {"常见": 0, "稀有": 1, "史诗": 2, "传说": 3}
const FIELD_TECHNIQUES := {
	"纸": ["折页护身", "新页修复", "叠页蓄势"],
	"热": ["暖流护身", "余温调息", "聚热蓄势"],
	"冷": ["凝霜护身", "冰露调息", "凝冰蓄势"],
}
const RETRO_RARITIES := {
	"nailong": "史诗", "niulai": "稀有", "banana_cat": "稀有", "shiba": "稀有",
	"apple_cat": "稀有", "gpt_princess": "传说", "naiwa": "稀有", "doubao": "史诗",
	"milk_mouse": "稀有", "skate_cat": "稀有", "maodie": "史诗",
	"keycap_cat": "史诗", "rest_capybara": "稀有", "pop_mouth_cat": "稀有", "spin_raccoon": "史诗",
}
const ITEMS := {
	"ball": {"name": "宠物捕获球", "desc": "向野生伙伴投球。对方体力越低，捕获率越高。", "price": 5, "color": Color("fad39a")},
	"supply": {"name": "补给药剂", "desc": "为指定伙伴恢复最多 16 点体力。战斗中用在出战伙伴身上，消耗一回合。", "price": 8, "color": Color("a4e6dc")},
	"boost": {"name": "提升药剂", "desc": "下两次攻击各增加 4 点伤害，效果持续到本次战斗结束。", "price": 12, "color": Color("ffc58b")},
	"level": {"name": "升级卷轴", "desc": "指定伙伴提升一级，同时补满体力。可在地图上使用。", "price": 25, "color": Color("d8baff")},
	"rank": {"name": "强化卷轴", "desc": "指定伙伴永久增加 2 点攻击，最多强化三次。可在地图上使用。", "price": 30, "color": Color("a6d1ff")},
	"meal": {"name": "热乎便当", "desc": "在地图上食用，随身伙伴各恢复最多 12 点体力。", "price": 10, "color": Color("fad39a")},
	"soda": {"name": "冰汽水", "desc": "指定伙伴恢复 8 体力。战斗中喝下可使下一击伤害 +4。", "price": 9, "color": Color("ffa18e")},
}
const GEAR_ITEMS := ["ball", "supply", "boost", "level", "rank"]
const FOOD_ITEMS := ["meal", "soda"]
const BATTLE_ITEMS := ["supply", "boost", "soda"]
const STARTING_BAG := {"ball": PROBE_SUPPLY, "supply": KIT_SUPPLY, "boost": 1, "level": 0, "rank": 0, "meal": 1, "soda": 1}
const STARTING_COINS := 15
const MODE_NAME := "未刊之路"
const TEAM_PAGE_SIZE := 9
const STARTER_COUNT := 3
const ORIGINAL_SPECIES := [
	"moss", "ember", "tide",
	"nailong", "naidan", "naidou", "niulai", "banana_cat", "shiba", "apple_cat", "gpt_princess",
	"naiwa", "doubao", "milk_hen", "milk_mouse", "skate_cat", "maodie",
]
static var SPECIES := ORIGINAL_SPECIES + Monsters.ROSTER.keys().filter(Monsters.can_capture)
const TYPE_BEATS := {"热": "纸", "纸": "冷", "冷": "热"}
const CREATURES := {
	"moss": {
		"name": "糯糯龟", "type": "纸", "color": Color("cbdd8c"), "hp": 21, "force": 1,
		"moves": ["壳撞", "便签飞刃"],
		"description": "薄荷纸壳厚实，缩起身就像糯团。",
	},
	"ember": {
		"name": "绒绒蛾", "type": "热", "color": Color("ffc58b"), "hp": 17, "force": 3,
		"moves": ["散热翼撞", "焊火脉冲"],
		"description": "暖橘翅膀绒绒的，拍起来很有劲。",
	},
	"tide": {
		"name": "泡泡鲵", "type": "冷", "color": Color("9aebea"), "hp": 19, "force": 2,
		"moves": ["额顶", "冷凝回路"],
		"description": "卷尾挂颗水珠，攻守都拿手。",
	},
	"nailong": {
		"name": "奶龙", "type": "热", "color": Color("ffd587"), "hp": 22, "force": 2,
		"moves": ["肚皮撞", "喷热气"],
		"description": "围着发热的开发机转，等大家去拿下午茶。",
	},
	"naidan": {
		"name": "奶蛋", "type": "纸", "color": Color("f5d776"), "hp": 23, "force": 1,
		"moves": ["滚蛋撞", "便签飞片"],
		"description": "奶鸡生下的奶蛋，睁开眼就想看看工位上的便签。",
	},
	"naidou": {
		"name": "奶豆", "type": "冷", "color": Color("e1ed93"), "hp": 18, "force": 3,
		"moves": ["蹦蹦撞", "冰粒连弹"],
		"description": "靠两只短脚溜进试玩区，爱躲在手柄后面。",
	},
	"niulai": {
		"name": "牛来", "type": "热", "color": Color("ffc28a"), "hp": 22, "force": 3,
		"moves": ["牛来拳", "牛来冲锋"],
		"description": "从森林测试关跑来的熟面孔，认得毅川。",
	},
	"banana_cat": {
		"name": "香蕉猫", "type": "纸", "color": Color("ffdd89"), "hp": 18, "force": 3,
		"moves": ["猫爪拍", "蕉皮飞卷"],
		"description": "眼里含着泪，看到撕下来的便签纸就伸爪。",
	},
	"shiba": {
		"name": "柴犬", "type": "热", "color": Color("ffd5a6"), "hp": 20, "force": 2,
		"moves": ["前爪扑", "热风追尾"],
		"description": "趴在机柜旁交叉着爪子，悄悄侧过眼睛看人。",
	},
	"apple_cat": {
		"name": "苹果猫", "type": "冷", "color": Color("ffabb7"), "hp": 21, "force": 2,
		"moves": ["苹果滚撞", "苹果霜圈"],
		"description": "红苹果滚到桌底时，多半是它在找香蕉猫。",
	},
	"gpt_princess": {
		"name": "GPT公主", "type": "纸", "color": Color("adebda"), "hp": 19, "force": 3,
		"moves": ["盖章", "文档飞页"],
		"description": "城堡试玩包的客串搭档，连回归文档都带来了。",
	},
	"naiwa": {
		"name": "奶蛙", "type": "热", "color": Color("ffce7b"), "hp": 22, "force": 2,
		"moves": ["捧腹撞", "笑声震荡"],
		"description": "笑起来捂着肚子，遇到攻击时会用闪身步躲开。",
	},
	"doubao": {
		"name": "豆包", "type": "纸", "color": Color("a8ceff"), "hp": 19, "force": 3,
		"moves": ["回车敲击", "答复飞页"],
		"description": "把试玩意见写成答复卡，按下回车就发出去。",
	},
	"milk_hen": {
		"name": "奶鸡", "type": "热", "color": Color("ffcc7c"), "hp": 20, "force": 2,
		"moves": ["尾羽拍", "暖羽旋风"],
		"description": "在林间草场啄食。带它回归档村的鸡窝，它会生下奶蛋。",
	},
	"milk_mouse": {
		"name": "奶鼠（美团）", "type": "纸", "color": Color("ffce76"), "hp": 22, "force": 2,
		"moves": ["保温包撞", "餐单飞旋"],
		"description": "圆滚滚的长耳送餐员。常抄近路穿过沙海遗迹，便当到手还热着。",
	},
	"skate_cat": {
		"name": "滑板猫", "type": "冷", "color": Color("9edbed"), "hp": 20, "force": 2,
		"moves": ["板头撞", "冰浪豚跳"],
		"description": "戴着宽檐帽，踩着彩色滑板。海湾退潮时就来练豚跳。",
	},
	"maodie": {
		"name": "耄耋", "type": "热", "color": Color("efc489"), "hp": 21, "force": 2,
		"moves": ["八脚扑击", "飞轮冲刺"],
		"description": "平时用八条白色小脚跑得飞快，急起来就蹬上橙色小车。",
	},
}

# Coordinates match the 768×512 authored map. Actors collide at their feet.
const SPAWN := Vector2(230, 296)
const INTERACT_DISTANCE := 26.0
const STAFF := {
	"rhode": {"name": "罗德", "role": "工单", "pos": Vector2(222, 253), "color": Color("ffbe83"), "actor": true},
	"jiahao": {"name": "巡礼", "role": "补给", "pos": Vector2(141, 426), "color": Color("a6d1ff"), "actor": true},
	"ruoyu": {"name": "Moon Presence 月之血姬", "role": "QA 签字", "pos": Vector2(381, 356), "color": Color("9aebea"), "actor": true},
	"yang": {"name": "杨梓亮", "role": "提审", "pos": Vector2(565, 371), "color": Color("d8baff"), "actor": true, "mobile": true},
}
const ZONES := {
	"planning": {
		"name": "策划工位", "marker": Vector2(185, 170), "levels": Vector2i(2, 3),
		"area": Rect2(68, 131, 240, 73), "color": Color("cbdd8c"),
		"pets": ["moss", "naidan", "banana_cat", "apple_cat", "naiwa"],
	},
	"render": {
		"name": "渲染机房", "marker": Vector2(569, 147), "levels": Vector2i(2, 3),
		"area": Rect2(492, 137, 211, 62), "color": Color("ffc58b"),
		"pets": ["ember", "nailong", "niulai", "shiba"],
	},
	"qa": {
		"name": "QA 试玩区", "marker": Vector2(294, 392), "levels": Vector2i(2, 3),
		"area": Rect2(201, 373, 198, 71), "color": Color("9aebea"),
		"pets": ["tide", "naidou", "gpt_princess", "doubao"],
	},
}

static func encounter_zone(point: Vector2) -> String:
	for id in ZONES:
		if ZONES[id].area.has_point(point):
			return id
	return ""

static func pet_zone(id: String) -> Dictionary:
	for zone in ZONES.values():
		if id in zone.pets:
			return zone
	return {}

static func creature(id: String) -> Dictionary:
	return CREATURES[id] if id in CREATURES else Monsters.ROSTER[id]

static func portrait_frame(id: String) -> int:
	return creature(id).get("portrait_frame", 0)

static func rarity(id: String) -> String:
	var spec := creature(id)
	var default_rarity := "常见"
	match spec.get("tier", ""):
		"精英": default_rarity = "稀有"
		"首领": default_rarity = "传说"
	return spec.get("rarity", RETRO_RARITIES.get(id, default_rarity))

static func skill(id: String, index: int, awakened := false) -> Dictionary:
	var spec := creature(id)
	var moves: Array = spec.moves
	if index < 0 or index > 3 or (index == 3 and SKILL_LEVELS[rarity(id)][2] == 0):
		return {}
	if index < moves.size():
		if id in Monsters.ROSTER:
			var action: Dictionary = moves[index]
			if awakened:
				var upgrade: Dictionary = Evolution.form(id).get("signature_upgrade", {})
				if index == upgrade.get("slot", -1):
					var upgraded := action.duplicate()
					upgraded.name = upgrade.name
					upgraded.cue = upgrade.cue
					return upgraded
			return action
		return {"name": moves[index], "kind": "hit" if index == 0 else "element"}
	return {"name": FIELD_TECHNIQUES[spec.type][index - 1], "kind": ["guard", "heal", "focus"][index - 1], "technique": true}

static func skill_count(member: Dictionary) -> int:
	var levels: Array = SKILL_LEVELS[rarity(member.id)]
	var stars: int = member.get("stars", 1)
	var count := 1
	for slot in range(1, 4):
		var required: int = levels[slot - 1]
		if required == 0 or member.level < required or stars < slot:
			break
		count += 1
	return count

static func next_skill(member: Dictionary) -> String:
	var slot := skill_count(member)
	var action := skill(member.id, slot, member.get("awakened", false))
	if slot >= 4 or action.is_empty():
		return ""
	var level: int = SKILL_LEVELS[rarity(member.id)][slot - 1]
	return "%s · Lv.%d / %d星" % [action.name, level, slot]

static func learned_skills(member: Dictionary, previous_count: int) -> String:
	var names := PackedStringArray()
	for index in range(previous_count, skill_count(member)):
		names.append(skill(member.id, index, member.get("awakened", false)).name)
	return "" if names.is_empty() else " · 学会" + "、".join(names)

static func encounter_member(id: String, level: int) -> Dictionary:
	var result := member(id, level)
	match creature(id).get("tier", ""):
		"首领": result.stars = 3
		"精英": result.stars = 2 if level >= 6 else 1
	result.hp = max_hp(result)
	return result

static func max_hp(member: Dictionary) -> int:
	var bonus: int = (member.get("stars", 1) - 1) * STAR_HP
	var evolved_hp := int(Evolution.rule(member.id).hp) if member.get("awakened", false) else 0
	var base: int = creature(member.id).hp + member.level * 4 + bonus + evolved_hp
	return maxi(1,roundi(base * float(member.get("road_hp",1.0))))

static func awakened_name(id: String) -> String:
	var prefix: String = Evolution.form(id).get("prefix", "")
	return prefix + creature(id).name

static func member_name(member: Dictionary) -> String:
	var id: String = member.id
	return awakened_name(id) if member.get("awakened", false) else creature(id).name

static func member(id: String, level: int) -> Dictionary:
	var creature := {
		"id": id, "uid": id, "level": level, "xp": 0, "rank": 0, "stars": 1,
		"wins": 0, "awakened": false, "evolution_prepared": false,
	}
	creature["hp"] = max_hp(creature)
	return creature

static func member_key(member: Dictionary) -> String:
	return member.get("uid", member.id)

static func new_member_key(id: String, members: Array) -> String:
	var used := {}
	for pet in members:
		if pet.id == id:
			used[member_key(pet)] = true
	if not used.has(id):
		return id
	var number := 2
	while used.has("%s@%d" % [id, number]):
		number += 1
	return "%s@%d" % [id, number]

static func xp_goal(level: int) -> int:
	return 8 + level * 2 if level < 3 else 36 + (level - 3) * 24

static func can_awaken(member: Dictionary) -> bool:
	return not member.get("awakened", false) and member.level >= AWAKEN_LEVEL and member.get("wins", 0) >= AWAKEN_WINS and not Evolution.form(member.id).is_empty()

static func apply_xp(member: Dictionary, amount: int) -> bool:
	var old_level: int = member.level
	if old_level == MAX_LEVEL:
		return false
	member.xp += amount
	while member.level < MAX_LEVEL and member.xp >= xp_goal(member.level):
		member.xp -= xp_goal(member.level)
		member.level += 1
		if member.hp > 0:
			member.hp += 4
	if member.level == MAX_LEVEL:
		member.xp = 0
	return member.level > old_level

static func affinity(attacker: String, defender: String) -> float:
	var attacker_type: String = creature(attacker).type
	var defender_type: String = creature(defender).type
	if TYPE_BEATS[attacker_type] == defender_type:
		return 1.55
	if TYPE_BEATS[defender_type] == attacker_type:
		return 0.65
	return 1.0

static func power(member: Dictionary) -> int:
	var rank_bonus: int = member.get("rank", 0) * 2
	var star_bonus: int = (member.get("stars", 1) - 1) * STAR_POWER
	var evolved_power := int(Evolution.rule(member.id).attack) if member.get("awakened", false) else 0
	return 2 + member.level + creature(member.id).force + rank_bonus + star_bonus + evolved_power

static func skill_grade(member: Dictionary) -> int:
	return 1 + floori((member.level - 1) / 3.0)

static func skill_power(member: Dictionary, elemental: bool = false) -> int:
	var rarity_step: int = RARITY_GROWTH[rarity(member.id)]
	var base := power(member) + floori((member.level - 1) * rarity_step / 8.0)
	return base + (1 + skill_grade(member) if elemental else 0)

static func heal_power(member: Dictionary) -> int:
	return 8 + int(member.level) + 3 * (int(member.get("stars", 1)) - 1) + int(RARITY_GROWTH[rarity(member.id)])

static func focus_power(member: Dictionary) -> int:
	return skill_power(member) + 4 + skill_grade(member)

static func damage(attacker: Dictionary, defender: Dictionary, move: int) -> int:
	return skill_power(attacker) if move == 0 else roundi(skill_power(attacker, true) * affinity(attacker.id, defender.id))
