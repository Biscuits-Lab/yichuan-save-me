extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")

static func skill_damage(attacker: Dictionary, defender: Dictionary, action: Dictionary, round_number: int) -> int:
	var route: String = action.get("evolution", "")
	if not route.is_empty():
		var step := Data.Evolution.stage(attacker.level)
		if route == "finish":
			var base := maxi(1, Data.skill_power(attacker, true) - 2)
			var finishing := 3 + step if int(defender.hp) * 2 <= Data.max_hp(defender) else 0
			return roundi(base * Data.affinity(attacker.id, defender.id)) + finishing
		var base := maxi(1, Data.skill_power(attacker) - (3 if route == "patch" else 2))
		if route == "steady" and int(attacker.hp) * 2 <= Data.max_hp(attacker):
			base += 4 + step
		return base
	var bonus: int = action.get("bonus", 0)
	if round_number == 1:
		bonus += action.get("first_bonus", 0)
	var cycle: int = action.get("surge_every", 0)
	if cycle > 0 and round_number % cycle == 0:
		bonus += action.surge_bonus
	if attacker.hp * 2 <= Data.max_hp(attacker):
		bonus += action.get("half_bonus", 0)
	return Data.damage(attacker, defender, int(action.get("kind", "") == "element")) + bonus

static func attack_preview(attacker: Dictionary, defender: Dictionary, action: Dictionary, round_number: int, bonus: int, guarded: bool) -> int:
	if action.is_empty() or action.get("kind", "") in ["guard", "heal", "focus"]:
		return 0
	var damage := skill_damage(attacker, defender, action, round_number) + bonus
	if not guarded:
		return damage
	var absorbed := floori(damage / 2.0)
	if action.get("evolution", "") == "pierce":
		absorbed = maxi(0, absorbed - 3 - Data.Evolution.stage(attacker.level))
	return damage - absorbed

static func catch_chance(opponent: Dictionary, is_meme: bool) -> int:
	var max_health := Data.max_hp(opponent)
	if opponent.hp * 4 <= max_health:
		return 100
	var health: float = float(opponent.hp) / max_health
	var penalty: int = {"常见": 0, "稀有": 8, "史诗": 16, "传说": 24}[Data.rarity(opponent.id)] if is_meme else 0
	return clampi(roundi(12.0 + (1.0 - health) * 95.0) - penalty, 5, 78)
