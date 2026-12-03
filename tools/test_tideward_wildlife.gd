extends SceneTree

const World = preload("res://scripts/tideward_world.gd")
const Data = preload("res://scripts/tideward_data.gd")
const Wild = preload("res://scripts/tideward_wildlife.gd")
const Encounters = preload("res://scripts/tideward_encounters.gd")
const Layout = preload("res://scripts/tideward_map_layout.gd")

var game: Node
var checks := 0
var failures := 0
var counted_slots := 0
var save_path := "user://wild-patrol-%d.save" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		if failures <= 20:
			push_error(message)

func enter_map(map_id: String) -> void:
	game.state = game.State.EXPLORE
	game.location = map_id
	game.room_id = ""
	game.player = World.waypoint_arrival(map_id)
	game.reset_trail()
	game.reset_encounter()
	game.walk(Vector2.ZERO, 0.05)
	game.walk(Vector2.ZERO, 0.05, 1.5)

func reachable_floor(map_id: String) -> Dictionary:
	var layout := World.layout(map_id)
	var step := 6
	var seed := Vector2i((World.waypoint_arrival(map_id) / step).round()) * step
	var reached := {seed: true}
	var queue: Array[Vector2i] = [seed]
	var index := 0
	while index < queue.size():
		var from := queue[index]
		index += 1
		for dir in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next: Vector2i = from + dir * step
			if not reached.has(next) and layout.segment_clear(from, next):
				queue.append(next)
				reached[next] = true
	return reached

func reachable_point(point: Vector2, reached: Dictionary, layout: Layout) -> bool:
	var near := Vector2i((point / 6.0).round()) * 6
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var cell := near + Vector2i(dx, dy) * 6
			if cell in reached and layout.segment_clear(cell, point):
				return true
	return false

func test_disconnected_floor() -> void:
	var layout := Layout.new([Rect2(0, 0, 96, 96), Rect2(121, 0, 95, 96)], {}, {})
	var floor_cells := Wild.connected_floor(layout, Vector2(30, 31), Rect2(0, 0, 216, 96))
	check(Vector2(84, 84) in floor_cells and layout.walkable(Vector2(144, 48)), "Both floor areas exist")
	check(not floor_cells.has(Vector2(144, 48)), "A walkable island disconnected from the entrance is excluded")

func test_habitats() -> void:
	for map_id in ["forest", "desert", "coast", "mine", "inner_relay", "office"]:
		enter_map(map_id)
		var reached := reachable_floor(map_id)
		var layout := World.layout(map_id)
		var capacity := 0
		var cells := 0
		for zone: String in Wild.zones(map_id):
			var area := Wild.habitat(map_id, zone)
			var density := Wild.OFFICE_AREA_PER_ANIMAL if map_id == "office" else Wild.AREA_PER_ANIMAL
			check(area.capacity == mini(Wild.MAX_ANIMALS, ceili(area.area / density)) and area.capacity > 0, zone + " scales capacity to eligible floor area")
			capacity += int(area.capacity)
			cells += area.cells.size()
			for point: Vector2 in area.cells:
				check(reachable_point(point, reached, layout), "%s floor component contains %s" % [map_id, point])
		for animal: Dictionary in game.wildlife.visible:
			var route: PackedVector2Array = animal.route
			var area := Wild.habitat(map_id, animal.zone)
			check(reachable_point(animal.point, reached, layout) and layout.walkable(route[0]) and layout.segment_clear(route[0], route[1]), map_id + " random patrol is reachable and walkable")
			check(Wild.safe_distance(route[0], route[1], area.protected), "The patrol keeps doors, bosses, waypoints and task sites clear")
			for part in range(11):
				check(World.encounter_zone(map_id, route[0].lerp(route[1], part / 10.0)) == animal.zone, "The whole patrol stays in its own roaming area")
		counted_slots += capacity
		check(game.wildlife.visible.size() == capacity, map_id + " fills the target density at its safe entrance")
		var start: Array = game.wildlife.visible.map(func(a: Dictionary) -> Vector2: return a.point)
		for frame in 45:
			game._process(1.0 / 30)
		var moved := 0
		for i in game.wildlife.visible.size():
			var animal: Dictionary = game.wildlife.visible[i]
			if animal.point.distance_to(start[i]) > 0.5:
				moved += 1
			check(animal.id in Data.SPECIES and not animal.get("awakened", false), "A patrol uses a real wild species")
			var levels := Encounters.levels(animal.zone, game.chapter)
			check(animal.level >= levels.x and animal.level <= levels.y, "Displayed level is in the habitat range")
		check(moved == capacity, "Every " + map_id + " animal patrols while the player stands still")
		for id in World.points(map_id):
			var site: Dictionary = World.points(map_id)[id]
			var can_approach := false
			for point: Vector2i in reached:
				if Vector2(point).distance_to(site.pos) < Data.INTERACT_DISTANCE:
					can_approach = true
					break
			check(can_approach, "%s has reachable ground inside the protected interaction radius of %s" % [map_id, id])
		print("DENSITY ", map_id, " ", capacity, " animals / ", cells * Wild.GRID * Wild.GRID, " square units")
	for map_id in ["village", "archive", "relay", "press", "inner_archive", "inner_press"]:
		enter_map(map_id)
		check(game.wildlife.visible.is_empty(), map_id + " keeps its safe areas")

func test_lifecycle() -> void:
	enter_map("forest")
	var slot: Dictionary = game.wildlife.populations.forest.slots[0]
	var original: Dictionary = slot.animal
	var original_point: Vector2 = original.point
	var now: float = game.wildlife.time
	game.handle_key(KEY_TAB)
	game._process(90)
	check(game.wildlife.time == now, "Browsing the catalog pauses lifetimes")
	game.handle_key(KEY_ESCAPE)
	enter_map("village")
	enter_map("forest")
	check(is_same(original, slot.animal), "A short map round trip keeps the same individual")
	game._process(original.expires - game.wildlife.time + 0.01)
	check(slot.animal.is_empty() and slot.ready > game.wildlife.time, "Natural expiry leaves a vacant site")
	check(slot.ready - original.expires >= Wild.RESPAWN.x and slot.ready - original.expires <= Wild.RESPAWN.y, "Expiry schedules the configured respawn interval")
	game._process(slot.ready - game.wildlife.time - 0.02)
	check(slot.animal.is_empty(), "No early respawn")
	game._process(0.05)
	check(not slot.animal.is_empty() and not is_same(slot.animal, original), "The replacement is a new individual")
	var route: PackedVector2Array = slot.animal.route
	check(Geometry2D.get_closest_point_to_segment(original_point, route[0], route[1]).distance_to(original_point) >= Wild.RELOCATE_DISTANCE, "The replacement patrol keeps clear of the departed animal")
	check(slot.animal.expires - slot.animal.born >= Wild.LIFETIME.x and slot.animal.expires - slot.animal.born <= Wild.LIFETIME.y, "The replacement has a full independent lifetime")
	check(slot.animal.point.distance_to(game.player) >= Wild.SPAWN_CLEARANCE, "New actors keep away from the player")
	game.room_id = "forest_hut"
	game._process(1)
	check(game.state == game.State.EXPLORE and game.wildlife.visible.is_empty(), "Indoor screens cannot inherit outdoor patrols")
	game.room_id = ""
	enter_map("village")
	game._process(Wild.LIFETIME.y + Wild.RESPAWN.y + 1)
	enter_map("forest")
	check(not is_same(slot.animal, original) and slot.animal.born > original.expires, "Unvisited populations age using exploration time")

func test_contact() -> void:
	enter_map("mine")
	var old_mine := [World.HABITAT.mine, Rect2(67,293,318,49), Rect2(475,211,70,61), Rect2(604,194,91,75)]
	var animal := {}
	for cycle in 8:
		for patrol: Dictionary in game.wildlife.visible:
			if not old_mine.any(func(rect: Rect2) -> bool: return rect.grow(Wild.CONTACT_RADIUS).has_point(patrol.point)):
				animal = patrol
				break
		if not animal.is_empty():
			break
		game.walk(Vector2.ZERO, 0.05, Wild.LIFETIME.y + Wild.RESPAWN.y + 1.0)
		game.walk(Vector2.ZERO, 0.05, 0.7)
	check(not animal.is_empty(), "Patrols can be encountered beyond all the former mine clearings")
	if animal.is_empty():
		return
	var slot: Dictionary = game.wildlife.populations.mine.slots[animal.slot]
	var route: PackedVector2Array = animal.route
	game.player = route[0] if route[0].distance_to(animal.point) > route[1].distance_to(animal.point) else route[1]
	game.reset_trail()
	for frame in 30:
		if game.state != game.State.EXPLORE:
			break
		game.walk(game.player.direction_to(animal.point), 1.0 / 60)
	check(game.state == game.State.ENCOUNTER and game.enemy.is_empty(), "Approach starts the normal encounter transition without a confirm key")
	check(slot.animal.is_empty() and slot.ready > game.wildlife.time, "A single contact consumes only its chosen occupant")
	check(game.wildlife.visible.has(animal), "The contacted actor remains on screen during the cue")
	game._process(game.timer + 0.01)
	check(game.enemy.get("id") == animal.id and game.enemy.get("level") == animal.level, "The battle uses exactly the visible species and level")
	var time_in_battle: float = game.wildlife.time
	game._process(game.timer + 0.01)
	check(game.can_act() and game.wildlife.time == time_in_battle, "A battle pauses the field clock")
	game.handle_key(KEY_6)
	var foot: Vector2 = game.player
	while game.timer > 0.0:
		game._process(game.timer + 0.01)
	game._process(3.0)
	check(game.state == game.State.EXPLORE and game.player == foot and game.wildlife.retreat_from == foot, "Waiting on the exit point cannot chain another battle")
	check(game.wildlife.visible.all(func(a: Dictionary) -> bool: return not is_same(a, animal)), "The fought individual is gone after retreat")
	game.player = World.waypoint_arrival("mine")
	game.reset_trail()
	game._process(0.02)
	check(not game.wildlife.retreat_from.is_finite(), "Moving away re-enables contact")

func test_office_partition() -> void:
	game.wildlife = Wild.new()
	game.wildlife.rng.seed = 71
	enter_map("office")
	var layout := World.layout("office")
	check(not layout.segment_clear(Vector2(324, 150), Vector2(342, 150)) and Data.encounter_zone(Vector2(342, 150)).is_empty(), "The meeting room is separated from the planning habitat")
	var animal: Dictionary = game.wildlife.populations.planning.slots[0].animal
	var trolley: Vector2 = layout.elements["PlanningPlanTrolley/Body"].point
	animal.point = trolley + Vector2(0, -12)
	animal.rest = 1.0
	game.player = trolley + Vector2(0, 2)
	game.reset_trail()
	check(layout.walkable(game.player) and layout.walkable(animal.point) and not layout.segment_clear(game.player, animal.point), "The plan trolley separates two legal feet positions inside the same habitat")
	game._process(0.02)
	check(game.state == game.State.EXPLORE and game.zone == "planning" and game.player.distance_to(animal.point) < Wild.CONTACT_RADIUS, "A visible animal across furniture cannot trigger battle")
	game.player = animal.point - Vector2(0, 4)
	game.reset_trail()
	game._process(0.02)
	check(game.state == game.State.ENCOUNTER, "Approaching the same animal on its own side opens battle")
	while game.timer > 0.0:
		game._process(game.timer + 0.01)
	game.handle_key(KEY_6)
	while game.timer > 0.0:
		game._process(game.timer + 0.01)

func test_spawn_distribution() -> void:
	game.wildlife = Wild.new()
	game.wildlife.rng.seed = 8197
	enter_map("coast")
	var tally := [0, 0, 0, 0]
	for batch in 2600:
		game._process(Wild.LIFETIME.y + Wild.RESPAWN.y + 0.2)
		for animal: Dictionary in game.wildlife.visible:
			tally[Encounters.RARITIES.find(Data.rarity(animal.id))] += 1
	var total := 0
	for count: int in tally:
		total += count
	var shares := Encounters.rarity_shares(Encounters.table("coast", game.chapter, game.inner_step))
	for i in tally.size():
		var actual: float = tally[i] * 100.0 / total
		check(absf(actual - float(shares[Encounters.RARITIES[i]])) < 1.9, "Live spawn frequencies match the observation book")
	print("SPAWN ROLLS coast ", total, " / ", tally)

func test_ecological_distribution() -> void:
	var odds := {}
	for id: String in ["forest", "desert"]:
		odds[id] = {}
		for row in Encounters.table(id, World.Chapter.COMPLETE, World.Inner.Step.COMPLETE):
			odds[id][row.id] = row.percent
	check(is_equal_approx(5.0 * odds.forest.moss / odds.forest.milk_hen, 1.5),
		"Forest element affinity is applied on top of the milk hen's authored weight")
	check(is_equal_approx(odds.desert.ember / odds.desert.naidan, 1.5),
		"The desert favors heat over paper within the common tier")
	var total_slots := 0
	var previous_slots := 0
	for map_id: String in ["forest", "desert", "coast", "mine", "inner_relay", "office"]:
		game.wildlife = Wild.new()
		game.wildlife.rng.seed = 2237
		enter_map(map_id)
		var layout := World.layout(map_id)
		var radius := Wild.OFFICE_LANDMARK_RADIUS if map_id == "office" else Wild.LANDMARK_RADIUS
		var capacity := 0
		var previous_capacity := 0
		for zone: String in Wild.zones(map_id):
			var habitat := Wild.habitat(map_id, zone)
			capacity += int(habitat.capacity)
			previous_capacity += mini(9, ceili(habitat.area / (5000.0 if map_id == "office" else 13000.0)))
			for keys: Array in Wild.PATROL_LANDMARKS[zone].values():
				for id: String in keys:
					check(layout.elements.has(id), "%s has authored landmark %s" % [zone, id])
		check(capacity > 0 and capacity <= previous_capacity, map_id + " remains populated within its old density budget")
		total_slots += capacity
		previous_slots += previous_capacity
		var close := 0
		var samples := 0
		for rotation in 200:
			game.walk(Vector2.ZERO, 0.05, Wild.LIFETIME.y + Wild.RESPAWN.y + 0.2)
			for animal: Dictionary in game.wildlife.visible:
				var landmarks: Dictionary = Wild.PATROL_LANDMARKS[animal.zone]
				var keys: Array = landmarks.get(animal.id, landmarks[Data.creature(animal.id).type])
				var center: Vector2 = (animal.route[0] + animal.route[1]) * 0.5
				for id: String in keys:
					if center.distance_to(layout.elements[id].point) <= radius:
						close += 1
						break
				samples += 1
		check(samples > 200 and close > samples * 0.42 and close < samples * 0.93,
			map_id + " favors its species' landmarks and still produces patrols elsewhere")
		print("ECOLOGY ", map_id, " ", close, " of ", samples, " patrols near their landmarks")
	check(total_slots < previous_slots and total_slots >= previous_slots * 0.8,
		"The same reachable areas receive a modest overall density reduction")

func test_blocked_species_retry() -> void:
	enter_map("forest")
	var wildlife := Wild.new()
	wildlife.rng.seed = 73
	var group := wildlife.population("forest", "forest", game.chapter, game.inner_step)
	var slot: Dictionary = group.slots[0]
	var spec: Dictionary = group.spec
	group.spec = spec.duplicate()
	var blocked: Array[Vector2] = []
	blocked.assign(spec.cells)
	group.spec.protected = blocked
	wildlife.spawn(group, slot, 0, "forest", game)
	var chosen: String = slot.pending_id
	wildlife.spawn(group, slot, 0, "forest", game)
	check(not chosen.is_empty() and slot.animal.is_empty() and slot.pending_id == chosen,
		"A blocked habitat retains its rolled species across retries")
	group.spec = spec
	wildlife.spawn(group, slot, 0, "forest", game)
	check(slot.animal.get("id") == chosen and slot.pending_id.is_empty(),
		"The same species gets a fresh safe route when floor becomes available")

func test_random_space() -> void:
	var first_positions := {}
	var forest_layout := World.layout("forest")
	var reached := reachable_floor("forest")
	var sections := {}
	var continuous_centers := {}
	var old_areas := [World.HABITAT.forest, Rect2(454,109,246,76), Rect2(467,274,214,53), Rect2(124,270,160,49)]
	var beyond_old_areas := 0
	var replacements := 0
	for seed_value in range(1, 17):
		game.wildlife = Wild.new()
		game.wildlife.rng.seed = seed_value
		enter_map("forest")
		var first: Dictionary = game.wildlife.visible[0]
		first_positions[Vector2i((first.route[0] + first.route[1]) / 2.0)] = true
		for rotation in 12:
			var retired: Array = game.wildlife.visible.map(func(a: Dictionary) -> Vector2: return a.point)
			game._process(Wild.LIFETIME.y + Wild.RESPAWN.y + 0.2)
			var neighbors: Array[PackedVector2Array] = []
			for a: Dictionary in game.wildlife.visible:
				var route: PackedVector2Array = a.route
				var center: Vector2 = (route[0] + route[1]) * 0.5
				sections[Vector2i((center / 64.0).floor())] = true
				continuous_centers[center] = true
				replacements += 1
				if not old_areas.any(func(rect: Rect2) -> bool: return rect.has_point(center)):
					beyond_old_areas += 1
				check(reachable_point(center, reached, forest_layout) and forest_layout.segment_clear(route[0], route[1]), "Random sample stays on the connected component")
				check(retired.all(func(p: Vector2) -> bool: return Geometry2D.get_closest_point_to_segment(p, route[0], route[1]).distance_to(p) >= Wild.RELOCATE_DISTANCE - 0.001), "All recently retired positions remain clear")
				for other in neighbors:
					var close := Geometry2D.get_closest_points_between_segments(route[0], route[1], other[0], other[1])
					check(close[0].distance_to(close[1]) >= Wild.PATROL_SPACING - 0.001, "Population stays spread along whole patrol paths")
				neighbors.append(route)
	check(first_positions.size() == 16, "New games randomly locate their first occupant")
	check(sections.size() >= 24 and beyond_old_areas > replacements / 2 and continuous_centers.size() == replacements, "Replacements explore land beyond the old static footprints")
	print("SPATIAL forest: ", replacements, " replacements, ", continuous_centers.size(), " unique centers, ", sections.size(), " 64-unit squares, ", beyond_old_areas, " outside all old clearings; ", first_positions.size(), " distinct starts")

func run() -> void:
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = save_path
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	game.select_starter(0)
	game.dialogue.clear()
	game.chapter = World.Chapter.COMPLETE
	game.inner_step = World.Inner.Step.COMPLETE
	game.wildlife.rng.seed = 7041
	test_disconnected_floor()
	test_habitats()
	test_lifecycle()
	test_contact()
	test_office_partition()
	test_spawn_distribution()
	test_random_space()
	test_ecological_distribution()
	test_blocked_species_retry()
	game.free()
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(save_path + suffix)
	print("WILD PATROLS: %d active slots, %d checks, %d failures" % [counted_slots, checks, failures])
	quit(1 if failures else 0)
