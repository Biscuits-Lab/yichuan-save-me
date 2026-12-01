extends SceneTree

const World = preload("res://scripts/tideward_world.gd")
const Data = preload("res://scripts/tideward_data.gd")
const Wild = preload("res://scripts/tideward_wildlife.gd")
const Encounters = preload("res://scripts/tideward_encounters.gd")

var game: Node
var checks := 0
var failures := 0
var counted_sites := 0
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

func reachable_floor(map_id: String, safe_only := false) -> Dictionary:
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
			if safe_only and not World.encounter_zone(map_id, next).is_empty():
				continue
			if not reached.has(next) and layout.segment_clear(from, next):
				queue.append(next)
				reached[next] = true
	return reached

func test_habitats() -> void:
	var quota := {}
	for map_id in ["forest", "desert", "coast", "mine", "inner_relay", "office"]:
		enter_map(map_id)
		var reached := reachable_floor(map_id)
		var capacity := 0
		var sites := 0
		for zone: String in Wild.zones(map_id):
			var area := Wild.habitat(map_id, zone)
			check(area.capacity > 0 and area.capacity <= area.routes.size(), zone + " has spare sites")
			capacity += int(area.capacity)
			sites += area.routes.size()
			for route: PackedVector2Array in area.routes:
				var center := Vector2i(((route[0] + route[1]) * 0.5).round())
				check(center in reached, "%s reachable from its waypoint at %s" % [map_id, center])
				check(World.layout(map_id).segment_clear(route[0], route[1]), "The whole patrol stays on walkable ground")
				check(Wild.safe_distance(route[0], route[1], area.protected), "The patrol keeps doors, bosses, waypoints and task sites clear")
				for point in [route[0], Vector2(center), route[1]]:
					check(World.encounter_zone(map_id, point) == zone, "The animal stays inside its own habitat")
		quota[map_id] = capacity
		counted_sites += sites
		counted_slots += capacity
		check(game.wildlife.visible.size() == capacity, map_id + " fills its available population")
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
		var safe_floor := reachable_floor(map_id, true)
		for id in World.points(map_id):
			var site: Dictionary = World.points(map_id)[id]
			var can_approach := false
			for point: Vector2i in safe_floor:
				if Vector2(point).distance_to(site.pos) < Data.INTERACT_DISTANCE:
					can_approach = true
					break
			check(can_approach, "%s has a safe approach to %s" % [map_id, id])
		print("DENSITY ", map_id, " ", capacity, " animals / ", sites, " sites")
	check(quota.coast < quota.forest and quota.coast < quota.desert and quota.coast < quota.mine, "Larger usable habitats support more animals")
	for map_id in ["village", "archive", "relay", "press", "inner_archive", "inner_press"]:
		enter_map(map_id)
		check(game.wildlife.visible.is_empty(), map_id + " keeps its safe areas")

func test_lifecycle() -> void:
	enter_map("forest")
	var slot: Dictionary = game.wildlife.populations.forest.slots[0]
	var original: Dictionary = slot.animal
	var original_site: int = slot.site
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
	check(slot.site != original_site, "A replacement uses a different free site when available")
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
	var animal: Dictionary = game.wildlife.visible[0]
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
	var animal: Dictionary = game.wildlife.populations.planning.slots[0].animal
	animal.point = Vector2(324, 150)
	animal.rest = 1.0
	game.player = Vector2(342, 150)
	game.reset_trail()
	var layout := World.layout("office")
	check(layout.walkable(game.player) and layout.walkable(animal.point) and not layout.segment_clear(game.player, animal.point), "A real office partition separates two legal feet positions")
	game._process(0.02)
	check(game.state == game.State.EXPLORE and game.zone == "planning" and game.player.distance_to(animal.point) < Wild.CONTACT_RADIUS, "A visible animal across furniture cannot trigger battle")
	game.player = Vector2(324, 154)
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
	test_habitats()
	test_lifecycle()
	test_contact()
	test_office_partition()
	test_spawn_distribution()
	game.free()
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(save_path + suffix)
	print("WILD PATROLS: %d sites, %d active slots, %d checks, %d failures" % [counted_sites, counted_slots, checks, failures])
	quit(1 if failures else 0)
