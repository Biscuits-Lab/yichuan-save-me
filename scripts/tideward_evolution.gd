extends RefCounted

const DESIGN = preload("res://assets/tideward/awakening.json")
const ATLAS_DIRECTORY := "res://assets/generated/tideward/awakened/"

static func form(id: String) -> Dictionary:
	return DESIGN.data.forms.get(id, {})

static func uses_base_art(id: String) -> bool:
	return form(id).get("same_appearance", false)

static func animation_row(id: String, slot: int, action: Dictionary) -> int:
	if not action.has("evolution"):
		return 8 if slot == 1 else 4
	if uses_base_art(id):
		return 8 if action.kind == "guard" else 4
	return 12

static func rule(id: String) -> Dictionary:
	var profile := form(id)
	return DESIGN.data.rules[profile.route] if not profile.is_empty() else {}

static func stage(level: int) -> int:
	return int(level >= 8) + int(level >= 10)

static func is_equippable(id: String) -> bool:
	return rule(id).get("category", "") == "新招"

static func move(member: Dictionary) -> Dictionary:
	var profile := form(member.id)
	var route: String = profile.route
	var kind := "guard" if route == "brace" else ("element" if route == "finish" else "hit")
	return {"name": profile.move, "kind": kind, "evolution": route, "cue": profile.appearance}

static func passive(member: Dictionary, slot: int, round_number: int, max_health: int) -> String:
	if not member.get("awakened", false):
		return ""
	var route: String = form(member.id).get("route", "")
	match route:
		"rhythm":
			if slot == 0 and round_number >= 3:
				return route
		"mend":
			if slot == 0 and int(member.hp) * 2 <= max_health:
				return route
		"guard_mend":
			if slot == 1:
				return route
	return ""

static func description(id: String, level: int) -> String:
	var result: String = rule(id).get("effect", "")
	var step := stage(level)
	for values: Array in [[2, 3, 4], [3, 4, 5], [4, 5, 6]]:
		result = result.replace("%d / %d / %d" % values, str(values[step]))
	return result
