extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const Layout = preload("res://scripts/tideward_map_layout.gd")
const Encounters = preload("res://scripts/tideward_encounters.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")

const GRID := 12
const AREA_PER_ANIMAL := 15500.0
const OFFICE_AREA_PER_ANIMAL := 7000.0
const MAX_ANIMALS := 8
const PATROL_SPACING := 32.0
const RELOCATE_DISTANCE := 52.0
const PLACEMENT_ATTEMPTS := 48
const PREFERRED_ATTEMPTS := 12
const PREFERRED_CHANCE := 0.72
const LANDMARK_RADIUS := 90.0
const OFFICE_LANDMARK_RADIUS := 36.0
const SAFE_RADIUS := 38.0
const SPAWN_CLEARANCE := 42.0
const CONTACT_RADIUS := 20.0
const LIFETIME := Vector2(48, 82)
const RESPAWN := Vector2(8, 15)
const FADE_TIME := 0.55

# Keys refer to authored elements or sites. Species with a distinct foraging or movement habit
# override their element. These landmarks bias areas of floor, never individual spawn points.
const PATROL_LANDMARKS := {
	"forest": {
		"纸": ["TrailTree2", "MapleByNorthTrail", "MeadowFlowers2"],
		"热": ["EastRuin", "HutLamp"], "冷": ["BankCypress", "BridgeSideRock"],
		"milk_hen": ["MeadowFlowers2", "MeadowFlowers5", "MeadowFlowers7"],
		"niulai": ["cache", "forest_hut"],
	},
	"desert": {
		"纸": ["DatePalm2", "PumpCrates"], "热": ["EastSandstone", "CanyonLedge3"],
		"冷": ["oasis", "pump"], "milk_mouse": ["UpperRuins", "SouthernRuins"],
	},
	"coast": {
		"纸": ["CoastalPalm2", "BoardwalkSpan2"], "热": ["lighthouse_room", "BeachRock3"],
		"冷": ["BeachRock1", "BeachRock2", "echo_spring"],
		"skate_cat": ["BoardwalkSpan1", "BoardwalkSpan2", "BoardwalkSpan3"],
	},
	"mine": {
		"纸": ["MineSupport2", "OreCrates", "mine_watch"],
		"热": ["build", "HangingHoist"], "冷": ["echo_spring", "SingingOre"],
	},
	World.Inner.RELAY: {
		"纸": ["FieldLandmark1", "inner_tower"], "热": ["NightLamp1", "NightLamp3"],
		"冷": ["inner_valve", "fold_relay"],
	},
	"planning": {
		"纸": ["PlanningDraftDesk/Body", "PlanningMapDrawers/Body"],
		"热": ["PlanningPrototypeBench/Body"], "冷": ["PlanningBayPlant/Body"],
	},
	"render": {
		"纸": ["RenderBackupDrives/Body"], "热": ["RenderEastRack/Body", "RenderPatchRack/Body"],
		"冷": ["RenderGlassRack/Body"],
	},
	"qa": {
		"纸": ["PlaytestReadingDesk/Body"], "热": ["PlaytestRepairBench/Body"],
		"冷": ["PlaytestControllers/Body", "PlaytestSofa/Body"],
	},
}

# Cache only floor geometry and its landmark neighborhoods. All patrols are drawn at spawn time.
static var floors: Dictionary = {}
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

static func connected_floor(layout: Layout, origin: Vector2, bounds: Rect2) -> PackedVector2Array:
	var cells := PackedVector2Array()
	var reached := {}
	var nearest := origin.snapped(Vector2(GRID, GRID))
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var seed := nearest + Vector2(dx, dy) * GRID
			if bounds.has_point(seed) and layout.segment_clear(origin, seed):
				cells.append(seed)
				reached[seed] = true
	var cursor := 0
	while cursor < cells.size():
		var point := cells[cursor]
		cursor += 1
		for direction: Vector2 in [Vector2.UP, Vector2.RIGHT, Vector2.DOWN, Vector2.LEFT]:
			var next := point + direction * GRID
			if not reached.has(next) and bounds.has_point(next) and layout.segment_clear(point, next):
				reached[next] = true
				cells.append(next)
	return cells

static func habitat(map_id: String, zone: String) -> Dictionary:
	if habitats.has(zone):
		return habitats[zone]
	var layout := World.layout(map_id)
	if not floors.has(map_id):
		floors[map_id] = connected_floor(layout, World.waypoint_arrival(map_id), World.area_bounds(map_id))
	var protected: Array[Vector2] = []
	for site: Dictionary in layout.points.values():
		protected.append(site.pos)
	for id in World.LOCATIONS[map_id].gates:
		protected.append(World.GATES[id].core_edge)
	for id in Monsters.bosses_by_map.get(map_id, []):
		protected.append(Monsters.ROSTER[id].pos)
	var candidates := PackedVector2Array()
	for point: Vector2 in floors[map_id]:
		if World.encounter_zone(map_id, point) == zone and safe_distance(point, point, protected):
			candidates.append(point)
	var area := candidates.size() * GRID * GRID
	var density := OFFICE_AREA_PER_ANIMAL if map_id == "office" else AREA_PER_ANIMAL
	var town: Dictionary = World.TOWNS.get(map_id, {})
	var radius := OFFICE_LANDMARK_RADIUS if map_id == "office" else LANDMARK_RADIUS
	var result := {"cells": candidates, "preferred": preferred_cells(layout, zone, candidates, radius),
		"capacity": mini(World.WILD.get(map_id,{}).get("limit",MAX_ANIMALS), ceili(area / density)),
		"area": area, "protected": protected, "town": town.get("area", Rect2())}
	habitats[zone] = result
	return result

static func preferred_cells(layout: Layout, zone: String, cells: PackedVector2Array, radius: float) -> Dictionary:
	var result := {}
	var landmarks: Dictionary = PATROL_LANDMARKS.get(zone, {})
	if zone in World.ExpeditionBook.MAPS:
		landmarks = {"纸":["Landmark1"],"热":["Landmark3"],"冷":["Landmark5"]} if zone == "plain" else {
			"纸":["FieldLandmark0"],"热":["FieldLandmark1"],"冷":["FieldLandmark3"]}
	for key: String in landmarks:
		var anchors := PackedVector2Array()
		for id: String in landmarks[key]:
			if layout.elements.has(id):
				anchors.append(layout.elements[id].point)
		var nearby := PackedVector2Array()
		for cell in cells:
			for anchor in anchors:
				if cell.distance_squared_to(anchor) <= radius * radius:
					nearby.append(cell)
					break
		if not nearby.is_empty():
			result[key] = nearby
	return result

func arrive(after_battle := Vector2.INF) -> void:
	if after_battle.is_finite():
		# Uninvolved animals remain visible as the arena opens back onto the field.
		visible = visible.filter(func(animal: Dictionary) -> bool:
			return is_same(populations[animal.zone].slots[animal.slot].animal, animal))
	else:
		visible.clear()
		visible_map = ""
	grace_until = time + (2.5 if after_battle.is_finite() else 1.25)
	retreat_from = after_battle

func population(map_id: String, zone: String, chapter: int, inner_step: int) -> Dictionary:
	if not populations.has(zone):
		var spec := habitat(map_id, zone)
		var slots: Array[Dictionary] = []
		for i in spec.capacity:
			slots.append({"animal": {}, "ready": 0.0, "first": true, "pending_id": ""})
		populations[zone] = {"spec": spec, "slots": slots, "recent": [], "rows": [], "chapter": -1, "inner": -1}
	var group: Dictionary = populations[zone]
	if group.chapter != chapter or group.inner != inner_step:
		group.rows = Encounters.table(zone, chapter, inner_step)
		for slot: Dictionary in group.slots:
			slot.pending_id = ""
		group.chapter = chapter
		group.inner = inner_step
	return group

func clear_of_occupants(group: Dictionary, a: Vector2, b: Vector2) -> bool:
	for slot: Dictionary in group.slots:
		if slot.animal.is_empty():
			continue
		var route: PackedVector2Array = slot.animal.route
		var closest := Geometry2D.get_closest_points_between_segments(a, b, route[0], route[1])
		if closest[0].distance_squared_to(closest[1]) < PATROL_SPACING * PATROL_SPACING:
			return false
	for old: Dictionary in group.recent:
		if Geometry2D.get_closest_point_to_segment(old.point, a, b).distance_squared_to(old.point) < RELOCATE_DISTANCE * RELOCATE_DISTANCE:
			return false
	return true

func roll_patrol(group: Dictionary, zone: String, id: String, game) -> PackedVector2Array:
	var cells: PackedVector2Array = group.spec.cells
	var neighborhoods: Dictionary = group.spec.preferred
	var niche: String = id if neighborhoods.has(id) else Data.creature(id).type
	var local_cells: PackedVector2Array = neighborhoods.get(niche, PackedVector2Array())
	var use_local := not local_cells.is_empty() and rng.randf() < PREFERRED_CHANCE
	var layout := World.layout(game.location)
	var town: Rect2 = group.spec.town
	for attempt in PLACEMENT_ATTEMPTS:
		# Leave the full connected floor available if the player's route or other patrols occupy this habitat.
		var pool := local_cells if use_local and attempt < PREFERRED_ATTEMPTS else cells
		var cell := pool[rng.randi_range(0, pool.size() - 1)]
		var center := cell + Vector2(rng.randf() - 0.5, rng.randf() - 0.5) * GRID
		var offset := Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(9.0, 20.0)
		var a := center - offset
		var b := center + offset
		if World.encounter_zone(game.location, a) != zone or World.encounter_zone(game.location, b) != zone:
			continue
		if town.has_area() and Rect2(a, Vector2.ZERO).expand(b).grow(0.01).intersects(town):
			continue
		if Geometry2D.get_closest_point_to_segment(game.player, a, b).distance_squared_to(game.player) < SPAWN_CLEARANCE * SPAWN_CLEARANCE:
			continue
		if not safe_distance(a, b, group.spec.protected) or not clear_of_occupants(group, a, b):
			continue
		if layout.segment_clear(cell, center) and layout.walkable(a) and layout.segment_clear(a, b):
			return PackedVector2Array([a, b])
	return PackedVector2Array()

func retire(group: Dictionary, slot: Dictionary, when: float) -> void:
	group.recent.append({"point": slot.animal.point, "until": time + RESPAWN.y + 4.0})
	slot.animal = {}
	slot.ready = when + rng.randf_range(RESPAWN.x, RESPAWN.y)

func spawn(group: Dictionary, slot: Dictionary, index: int, zone: String, game) -> void:
	if slot.pending_id.is_empty():
		if slot.first and index == 0 and zone in Data.ZONES and Data.ZONES[zone].pets[0] not in game.seen:
			slot.pending_id = Data.ZONES[zone].pets[0]
		else:
			slot.pending_id = Encounters.choose(group.rows, rng)
	var id: String = slot.pending_id
	var route := roll_patrol(group, zone, id, game)
	if route.is_empty():
		slot.ready = time + 1.0
		return
	slot.pending_id = ""
	var levels := Encounters.levels(zone, game.chapter)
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
		while not group.recent.is_empty() and group.recent.front().until <= time:
			group.recent.pop_front()
		for slot: Dictionary in group.slots:
			if not slot.animal.is_empty() and time >= slot.animal.expires:
				retire(group, slot, slot.animal.expires)
		var can_meet: bool = time >= grace_until and not retreat_from.is_finite() and game.zone == zone and safe_distance(game.player, game.player, group.spec.protected)
		for index in group.slots.size():
			var slot: Dictionary = group.slots[index]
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
		var group: Dictionary = populations[contact.zone]
		retire(group, group.slots[contact.slot], time)
	return contact
