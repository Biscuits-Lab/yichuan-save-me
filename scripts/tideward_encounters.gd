extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")

const RARITIES := ["常见", "稀有", "史诗", "传说"]
const FAVORED_ELEMENTS := {
	"forest": ["纸"], "desert": ["热"], "coast": ["冷"], "mine": ["热"],
	World.Inner.RELAY: ["纸", "冷"], "planning": ["纸"], "render": ["热"], "qa": ["冷"],
}
const PHASES := [
	{"chapter": World.Chapter.COMPLETE, "name": "表世界通关", "weights": [58, 27, 12, 3]},
	{"chapter": World.Chapter.MINE, "name": "航标已点亮", "weights": [66, 25, 8, 1]},
	{"chapter": World.Chapter.OASIS, "name": "林间通路已恢复", "weights": [74, 22, 4, 0]},
	{"chapter": World.Chapter.BRIEFING, "name": "外测初期", "weights": [84, 16, 0, 0]},
]

static func phase(chapter: int) -> Dictionary:
	for milestone in PHASES:
		if chapter >= milestone.chapter:
			return milestone
	return PHASES.back()

static func levels(zone: String, chapter: int) -> Vector2i:
	if zone in Data.ZONES:
		return Data.ZONES[zone].levels
	var span: Vector2i = World.WILD[zone].levels
	if chapter == World.Chapter.FOREST:
		span.y = mini(span.y, 3)
	return span

static func table(zone: String, chapter: int, inner_step: int) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var office := zone in Data.ZONES
	if not office and (zone not in World.WILD or not World.map_open(zone, chapter, inner_step)):
		return rows
	var habitat: Dictionary = Data.ZONES[zone] if office else World.WILD[zone]
	var weights: Array = [68, 23, 8, 1] if office else phase(chapter).weights.duplicate()
	var local_weights: Dictionary = habitat.get("weights", {}).duplicate()
	var favored: Array = FAVORED_ELEMENTS.get(zone, [])
	var groups := [[], [], [], []]
	for id in habitat.pets:
		var rarity := Data.rarity(id)
		groups[RARITIES.find(rarity)].append(id)
		# Legendary entries keep their authored shares, including the beacon unlock.
		if rarity != "传说" and Data.creature(id).type in favored:
			local_weights[id] = 1.5 * float(local_weights.get(id, 1))
	# If a habitat has no species in a rarity, its share goes to the next lower rarity.
	for tier in range(RARITIES.size() - 1, 0, -1):
		if groups[tier].is_empty():
			weights[tier - 1] += weights[tier]
			weights[tier] = 0
	# A habitat without common species assigns their share to its lowest available rarity.
	if groups[0].is_empty():
		for tier in range(1, groups.size()):
			if not groups[tier].is_empty():
				weights[tier] += weights[0]
				weights[0] = 0
				break
	for tier in range(RARITIES.size()):
		if weights[tier] <= 0:
			continue
		var total := 0.0
		for id in groups[tier]:
			total += float(local_weights.get(id, 1))
		for id in groups[tier]:
			var weight: float = local_weights.get(id, 1)
			rows.append({"id": id, "rarity": RARITIES[tier], "percent": float(weights[tier] * weight) / total})
	return rows

static func choose(rows: Array[Dictionary], rng: RandomNumberGenerator) -> String:
	var ticket := rng.randf() * 100.0
	for row in rows:
		ticket -= row.percent
		if ticket < 0.0:
			return row.id
	return "" if rows.is_empty() else rows.back().id

static func rarity_shares(rows: Array[Dictionary]) -> Dictionary:
	var shares := {}
	for rarity in RARITIES:
		shares[rarity] = 0.0
	for row in rows:
		shares[row.rarity] += row.percent
	return shares
