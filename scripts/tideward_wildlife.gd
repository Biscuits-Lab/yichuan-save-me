extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const Layout = preload("res://scripts/tideward_map_layout.gd")
const Encounters = preload("res://scripts/tideward_encounters.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")

const GRID := 12
const AREA_PER_ANIMAL := 4400.0
const MAX_ANIMALS := 9
const SITE_SPACING := 48.0
const SAFE_RADIUS := 38.0
const SPAWN_CLEARANCE := 42.0
const CONTACT_RADIUS := 20.0
const LIFETIME := Vector2(48, 82)
const RESPAWN := Vector2(8, 15)
const FADE_TIME := 0.55
const DIRECTIONS := [Vector2.RIGHT, Vector2(0.8, 0.6), Vector2.DOWN, Vector2(-0.8, 0.6)]

# Geometry is shared. The occupants, encounter rolls and cooldowns belong to one run.
static var habitats: Dictionary = {}
var populations: Dictionary = {}
var visible: Array[Dictionary] = []
var visible_map := ""
var time := 0.0
var grace_until := 0.0
var retreat_from := Vector2.INF
var rng := RandomNumberGenerator.new()

func _init() -> void:
	rng.randomize()

static func zones(map_id: String) -> Array:
	if map_id == "office":
		return Data.ZONES.keys()
	return [map_id] if map_id in World.WILD else []

static func safe_distance(from: Vector2, to: Vector2, protected: Array[Vector2]) -> bool:
	for point in protected:
		var nearest := Geometry2D.get_closest_point_to_segment(point, from, to) if from != to else from
		if nearest.distance_squared_to(point) < SAFE_RADIUS * SAFE_RADIUS:
			return false
	return true

static func patrol_line(center: Vector2, patch: Rect2, layout: Layout, protected: Array[Vector2]) -> PackedVector2Array:
	var first := posmod(floori(center.x / GRID) + floori(center.y / GRID), DIRECTIONS.size())
	for reach: float in [18.0, 12.0]:
		for i in DIRECTIONS.size():
			var offset: Vector2 = DIRECTIONS[(first + i) % DIRECTIONS.size()] * reach
			var a := center - offset
			var b := center + offset
			if patch.has_point(a) and patch.has_point(b) and layout.walkable(a) and layout.segment_clear(a, b) and safe_distance(a, b, protected):
				return PackedVector2Array([a, b])
	return PackedVector2Array()

static func habitat(map_id: String, zone: String) -> Dictionary:
	if habitats.has(zone):
		return habitats[zone]
	var layout := World.layout(map_id)
	var protected: Array[Vector2] = []
	for site: Dictionary in layout.points.values():
		protected.append(site.pos)
	for id in World.LOCATIONS[map_id].gates:
		protected.append(World.GATES[id].core_edge)
	for id in Monsters.bosses_by_map.get(map_id, []):
		protected.append(Monsters.ROSTER[id].pos)
	var patches := World.habitat_patches(zone)
	var candidates: Array[Vector2] = []
	var patch_for: Dictionary = {}
	for patch: Rect2 in patches:
		for y in range(ceili(patch.position.y / GRID) * GRID, ceili(patch.end.y), GRID):
			for x in range(ceili(patch.position.x / GRID) * GRID, ceili(patch.end.x), GRID):
				var point := Vector2(x, y)
				if not patch_for.has(point) and layout.walkable(point) and World.encounter_zone(map_id, point) == zone and safe_distance(point, point, protected):
					candidates.append(point)
					patch_for[point] = patch
	var area := candidates.size() * GRID * GRID
	var capacity := clampi(ceili(area / AREA_PER_ANIMAL), 1, MAX_ANIMALS)
	var routes: Array[PackedVector2Array] = []
	var centers: Array[Vector2] = []
	var primary: Vector2 = patches[0].get_center()
	while not candidates.is_empty() and routes.size() < capacity * 2:
		var best := -1
		var best_score := -INF
		for i in candidates.size():
			var point := candidates[i]
			var score := -point.distance_squared_to(primary)
			if not centers.is_empty():
				score = INF
				for center in centers:
					score = minf(score, point.distance_squared_to(center))
				if score < SITE_SPACING * SITE_SPACING:
					continue
			if score > best_score:
				best = i
				best_score = score
		if best < 0:
			break
		var point: Vector2 = candidates.pop_at(best)
		var line := patrol_line(point, patch_for[point], layout, protected)
		if not line.is_empty():
			centers.append(point)
			routes.append(line)
	var result := {"routes": routes, "capacity": mini(capacity, routes.size()), "area": area, "protected": protected}
	habitats[zone] = result
	return result

func arrive(after_battle := Vector2.INF) -> void:
	visible.clear()
	visible_map = ""
	grace_until = time + (2.5 if after_battle.is_finite() else 1.25)
	retreat_from = after_battle

func population(map_id: String, zone: String, chapter: int, inner_step: int) -> Dictionary:
	if not populations.has(zone):
		var spec := habitat(map_id, zone)
		var slots: Array[Dictionary] = []
		for i in spec.capacity:
			slots.append({"site": -1, "animal": {}, "ready": 0.0, "first": true})
		populations[zone] = {"spec": spec, "slots": slots, "rows": [], "chapter": -1, "inner": -1}
	var group: Dictionary = populations[zone]
	if group.chapter != chapter or group.inner != inner_step:
		group.rows = Encounters.table(zone, chapter, inner_step)
		group.chapter = chapter
		group.inner = inner_step
	return group

func spawn(group: Dictionary, slot: Dictionary, index: int, zone: String, game) -> void:
	var choices: Array[int] = []
	var routes: Array = group.spec.routes
	for site in routes.size():
		var route: PackedVector2Array = routes[site]
		var nearest := Geometry2D.get_closest_point_to_segment(game.player, route[0], route[1])
		if nearest.distance_to(game.player) < SPAWN_CLEARANCE:
			continue
		if not group.slots.any(func(other: Dictionary) -> bool: return not other.animal.is_empty() and other.site == site):
			choices.append(site)
	if choices.is_empty():
		slot.ready = time + 1.0
		return
	if choices.size() > 1:
		choices.erase(slot.site)
	slot.site = index if slot.first and index in choices else choices[rng.randi_range(0, choices.size() - 1)]
	var id := Encounters.choose(group.rows, rng)
	if slot.first and index == 0 and zone in Data.ZONES and Data.ZONES[zone].pets[0] not in game.seen:
		id = Data.ZONES[zone].pets[0]
	var levels := Encounters.levels(zone, game.chapter)
	var route: PackedVector2Array = routes[slot.site]
	var target := rng.randi_range(0, 1)
	var point := route[1 - target].lerp(route[target], rng.randf_range(0.1, 0.7))
	slot.animal = {"id": id, "level": rng.randi_range(levels.x, levels.y), "zone": zone, "slot": index,
		"kind": "wild", "point": point, "route": route, "target": target, "mirror": route[target].x > point.x,
		"speed": rng.randf_range(12.0, 21.0), "rest": rng.randf_range(0.0, 0.8), "distance": 0.0,
		"moving": false, "born": time, "expires": time + rng.randf_range(LIFETIME.x, LIFETIME.y), "opacity": 0.0}
	slot.first = false

func advance_animal(animal: Dictionary, delta: float) -> void:
	animal.opacity = clampf(minf(time - animal.born, animal.expires - time) / FADE_TIME, 0.0, 1.0)
	animal.moving = false
	if animal.rest > 0.0:
		animal.rest -= delta
		return
	var goal: Vector2 = animal.route[animal.target]
	var from: Vector2 = animal.point
	var next := from.move_toward(goal, animal.speed * delta)
	animal.distance += from.distance_to(next)
	animal.moving = next != from
	if not is_equal_approx(next.x, from.x):
		animal.mirror = next.x > from.x
	animal.point = next
	if next == goal:
		animal.target = 1 - int(animal.target)
		animal.rest = rng.randf_range(0.6, 1.8)

func advance(game, elapsed: float) -> Dictionary:
	time += elapsed
	visible_map = game.location if game.room_id.is_empty() else ""
	visible.clear()
	if visible_map.is_empty() or game.party.is_empty():
		return {}
	if retreat_from.is_finite() and retreat_from.distance_to(game.player) >= CONTACT_RADIUS + 4.0:
		retreat_from = Vector2.INF
	var contact := {}
	var closest := CONTACT_RADIUS * CONTACT_RADIUS
	for zone: String in zones(visible_map):
		var group := population(visible_map, zone, game.chapter, game.inner_step)
		if group.rows.is_empty():
			continue
		var can_meet: bool = time >= grace_until and not retreat_from.is_finite() and game.zone == zone and safe_distance(game.player, game.player, group.spec.protected)
		for index in group.slots.size():
			var slot: Dictionary = group.slots[index]
			if not slot.animal.is_empty() and time >= slot.animal.expires:
				slot.ready = slot.animal.expires + rng.randf_range(RESPAWN.x, RESPAWN.y)
				slot.animal = {}
			if slot.animal.is_empty() and time >= slot.ready:
				spawn(group, slot, index, zone, game)
			var animal: Dictionary = slot.animal
			if animal.is_empty():
				continue
			advance_animal(animal, minf(elapsed, 0.1))
			visible.append(animal)
			if can_meet and animal.opacity >= 0.99:
				var distance: float = game.player.distance_squared_to(animal.point)
				if distance <= closest and game.field_segment_clear(World.layout(visible_map), game.player, animal.point):
					contact = animal
					closest = distance
	if not contact.is_empty():
		var slot: Dictionary = populations[contact.zone].slots[contact.slot]
		slot.animal = {}
		slot.ready = time + rng.randf_range(RESPAWN.x, RESPAWN.y)
	return contact
