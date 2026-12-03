extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")

static func purchase_blocker(id: String, count: int, coins: int) -> String:
	if count >= Data.MAX_STACK:
		return "背包已满"
	return "铜币不足" if coins < Data.ITEMS[id].price else ""

static func item_blocker(id: String, count: int, member: Dictionary, party: Array[Dictionary], boosts: Dictionary, in_battle: bool) -> String:
	if count <= 0:
		return "已用完"
	if id == "ball":
		return "在战斗指令中投掷"
	if in_battle and id not in Data.BATTLE_ITEMS:
		return "探索时使用"
	var at_full_health: bool = member.hp >= Data.max_hp(member)
	match id:
		"supply": return "体力已满" if at_full_health else ""
		"boost":
			if not in_battle:
				return "战斗中使用"
			return "攻势提升已生效" if boosts.get(Data.member_key(member), 0) > 0 else ""
		"level": return "等级已满" if member.level >= Data.MAX_LEVEL else ""
		"rank": return "强化已满" if member.rank >= Data.MAX_RANK else ""
		"meal":
			var injured := party.any(func(ally: Dictionary) -> bool: return ally.hp < Data.max_hp(ally))
			return "" if injured else "全队体力已满"
		"soda":
			var useful: bool = not at_full_health or (in_battle and boosts.get(Data.member_key(member), 0) == 0)
			return "" if useful else "状态良好"
	return "当前无法使用"

static func apply_item(id: String, member: Dictionary, party: Array[Dictionary], boosts: Dictionary, in_battle: bool) -> Dictionary:
	var name := Data.member_name(member)
	var key := Data.member_key(member)
	var result := {"line": "", "attack_bonus": false}
	match id:
		"supply", "soda":
			var amount := Data.SODA_RECOVERY if id == "soda" else Data.HEAL_AMOUNT
			var recovered := mini(amount, Data.max_hp(member) - int(member.hp))
			member.hp += recovered
			if id == "supply":
				result.line = "%s恢复了 %d 点体力。" % [name, recovered]
			else:
				if in_battle and boosts.get(key, 0) == 0:
					boosts[key] = 1
					result.attack_bonus = true
				result.line = "%s喝了冰汽水，恢复 %d 点体力。" % [name, recovered] if recovered > 0 else "%s喝了冰汽水，打起了精神。" % name
		"meal":
			for ally in party:
				ally.hp = mini(Data.max_hp(ally), ally.hp + Data.MEAL_RECOVERY)
			result.line = "大家吃了便当，各恢复最多 %d 点体力。" % Data.MEAL_RECOVERY
		"boost":
			boosts[key] = Data.BOOST_HITS
			result.line = "%s的下两次攻击各增加 %d 点伤害。" % [name, Data.BOOST_POWER]
		"level":
			var previous_count := Data.skill_count(member)
			member.level += 1
			if member.level == Data.MAX_LEVEL:
				member.xp = 0
			member.hp = Data.max_hp(member)
			result.line = "%s升至 Lv.%d，体力已恢复。" % [name, member.level]
			result.line += Data.learned_skills(member, previous_count)
		"rank":
			member.rank += 1
			result.line = "%s强化至 +%d，攻击永久提升。" % [name, member.rank]
	return result

static func draw_pool(party: Array[Dictionary], roster: Array = Monsters.DRAW_ROSTER) -> Dictionary:
	var owned := {}
	for member in party:
		owned[member.id] = true
	var pool := {}
	for rarity in Data.DRAW_WEIGHTS:
		pool[rarity] = []
	for id in roster:
		if not owned.has(id):
			pool[Data.rarity(id)].append(id)
	return pool

static func draw_weight(pool: Dictionary, weights: Dictionary = Data.DRAW_WEIGHTS) -> int:
	var total := 0
	for rarity in weights:
		if not pool[rarity].is_empty():
			total += weights[rarity]
	return total

static func choose_card(pool: Dictionary, rng: RandomNumberGenerator, weights: Dictionary = Data.DRAW_WEIGHTS) -> String:
	var total := draw_weight(pool, weights)
	if total == 0:
		return ""
	var ticket := rng.randi_range(1, total)
	for rarity in weights:
		var candidates: Array = pool[rarity]
		if candidates.is_empty():
			continue
		ticket -= weights[rarity]
		if ticket <= 0:
			return candidates[rng.randi_range(0, candidates.size() - 1)]
	return ""
