extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Save = preload("res://scripts/tideward_save.gd")
const View = preload("res://scripts/tideward_view.gd")
const World = preload("res://scripts/tideward_world.gd")
const WING_AISLES := {
	Rooms.INN: Vector2(884, 307),
	Rooms.ARCHIVE: Vector2(-105, 346),
	"chart_store": Vector2(817, 302),
}
const OUTSIDE := {
	"village": World.VILLAGE_SPAWN,
	"archive": Vector2(381, 278),
	"forest": Vector2(626, 251),
	"relay": Vector2(400, 270),
	"desert": Vector2(393, 245),
	"coast": Vector2(613, 244),
	"mine": Vector2(280, 290),
}

var game: Node
var checks := 0
var failures := 0
var save_path := "res://.tools/tideward-rooms-%d.save" % Time.get_ticks_usec()

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
	return condition

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func settle() -> void:
	for _tick in range(4):
		if game.timer <= 0:
			return
		game._process(game.timer + 0.001)
	check(false, "A doorway transition must settle")

func snap(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	game.view.queue_redraw()
	for _frame in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png("res://output/previews/tideward-rooms-" + name + ".png") == OK, "Screenshot " + name)

func follow(target: Vector2) -> void:
	for _step in range(200):
		var offset: Vector2 = target - game.player
		if offset.length() < 0.2 or game.state != game.State.EXPLORE:
			return
		game.walk(offset.normalized(), minf(0.04, offset.length() / game.WALK_SPEED))
		if game.state == game.State.ENCOUNTER:
			settle()
			if game.can_act() and game.can_flee():
				press(KEY_6)
				settle()

func reach(target: Vector2, radius: float) -> bool:
	var first := Vector2i(game.player.round())
	var search: Array[Vector2i] = [first]
	var previous := {first: first}
	var steps := [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]
	var index := 0
	while index < search.size():
		var cell := search[index]
		index += 1
		if Vector2(cell).distance_to(target) < radius:
			var path: Array[Vector2] = []
			while cell != first:
				path.append(Vector2(cell))
				cell = previous[cell]
			path.reverse()
			for point in path:
				follow(point)
			return game.player.distance_to(target) < radius + 0.5
		for step: Vector2i in steps:
			var next := cell + step
			var point := Vector2(next)
			var safe: bool = game.location != "office" or not game.room_id.is_empty() or Data.encounter_zone(point).is_empty()
			if safe and not previous.has(next) and World.walkable(game.location, point, game.room_id):
				previous[next] = cell
				search.append(next)
	return false

func use_site(id: String) -> bool:
	var site: Dictionary = game.field_points()[id]
	if not check(reach(site.pos, 24) and game.interaction() == id, "Normal movement can reach " + id):
		return false
	press(KEY_E)
	return true

func test_legacy_save() -> void:
	var legacy := Save.read(save_path)
	legacy.version = 7
	legacy.erase("room")
	check(Save.write(save_path + ".v7", legacy), "Previous build save fixture is present")
	var current := Save.read(save_path + ".v7")
	check(current.get("room") == "" and current.get("player") == legacy.player and current.get("chronicle") == legacy.chronicle, "Version 7 loads outdoors with its saved route and story")

func test_tent_save_position() -> void:
	var old := Save.read(save_path)
	var path := save_path + ".tent"
	old.version = 11
	# One position was outside the new floor. The other belongs to both floor plans.
	for position: Vector2 in [Vector2(138, 361), Vector2(402, 354)]:
		old.player = position
		var door := Vector2(384, 470)
		var expected := door + (position - door) * Vector2(494.0 / 714.0, 236.0 / 374.0)
		check(Save.write(path, old), "Write an earlier tent checkpoint")
		var loaded := Save.read(path)
		if not check(loaded.get("room") == "desert_tent" and expected.is_equal_approx(loaded.player), "Resume at the same spot in the resized tent"):
			continue
		check(World.walkable("desert", loaded.player, loaded.room), "The migrated spot is on the tent floor")
		check(Save.write(path, loaded) and Save.read(path).get("player") == loaded.player, "Saving the migrated spot a second time preserves it")
	old.player = Vector2(10000, 10000)
	check(Save.write(path, old) and Save.read(path).is_empty(), "A corrupt old position is still rejected")

func test_bedside_aisles() -> void:
	var layout := World.layout(game.location, Rooms.INN)
	for id: String in ["Beds", "EastGuestBeds"]:
		var bed: Dictionary = layout.elements[id]
		var bounds: Rect2 = bed.bounds
		var level := float(bed.point.y) - bounds.size.y * 0.4
		var left := Vector2(bounds.position.x - 12, level)
		var right := Vector2(bounds.end.x + 12, level)
		check(not layout.segment_clear(left, right), "The mattress blocks a shortcut through " + id)
		for side: Vector2 in [left, right]:
			check(reach(side, 4), "Walk to the long side of " + id)
			check(game.followers.values().all(func(pet: Dictionary) -> bool:
				return layout.walkable(pet.point) and game.player.distance_to(pet.point) < 132),
				"Companions reach the bedside aisle on walkable floor")

func test_services(id: String) -> void:
	match id:
		Rooms.STORE:
			if not use_site("merchant"):
				return
			var dialogue = game.dialogue
			check(not dialogue.presenting(), "The question waits for the counter camera")
			game._process(0.43)
			press(KEY_T)
			check(game.state == game.State.SHOP_SERVICES and not dialogue.presenting(), "Trade cannot bypass the settling camera")
			game._process(0.08)
			check(dialogue.presenting() and dialogue.speaker_name == Rooms.STOREKEEPER and dialogue.sentence == "你想做点什么？", "The clerk asks after the camera settles")
			press(KEY_E)
			check(game.state == game.State.SHOP_SERVICES and dialogue.shop_choices_ready(), "Finishing the question makes its choices available")
			await snap("shop")
			press(KEY_T)
			check(game.state == game.State.SHOP and not dialogue.presenting(), "The trade choice closes the dialogue and opens the catalog")
			press(KEY_PAGEDOWN)
			check(game.item_rows() == Data.FOOD_ITEMS, "The shop offers a separate food shelf")
			await snap("food")
			press(KEY_ESCAPE)
			check(dialogue.shop_choices_ready(), "Returning from the catalog restores the completed question")
			press(KEY_G)
			check(game.state == game.State.DRAW, "The counter gives access to its card box")
			press(KEY_ESCAPE)
			check(dialogue.shop_choices_ready(), "Returning from the card box restores the completed question")
			press(KEY_ESCAPE)
			check(game.state == game.State.EXPLORE and game.room_id == id and not dialogue.presenting(), "Closing the question keeps you beside the clerk")
		Rooms.INN:
			game.party[0].hp = 1
			game.bag.supply = 0
			if not use_site("inn"):
				return
			check(game.state == game.State.INN_SERVICE and game.party[0].hp == 1, "Speaking to the innkeeper opens the register")
			await snap("register")
			press(KEY_ESCAPE)
			check(game.party[0].hp == 1 and game.bag.supply == 0, "Cancelling the register does not apply recovery")
			press(KEY_E)
			if DisplayServer.get_name() == "headless":
				game.activate("check_in")
			else:
				await process_frame
				await RenderingServer.frame_post_draw
				press(KEY_ENTER)
			check(game.party[0].hp == Data.max_hp(game.party[0]) and game.bag.supply == Data.KIT_SUPPLY, "Checking in restores health and stocks basic supplies")
		_:
			for site in Rooms.ROSTER[id].points:
				if site not in Rooms.BOOKS or not use_site(site):
					continue
				check(game.state == game.State.READ_BOOK and game.book_site == site, "Opening " + site + " displays the room's record")
				if id in [Rooms.ARCHIVE, "relay_room"]:
					await snap(id + "-document")
				press(KEY_ESCAPE)

func test_entry(id: String) -> void:
	var room: Dictionary = Rooms.ROSTER[id]
	game.location = room.map
	game.player = OUTSIDE[room.map]
	game.zone = ""
	game.room_id = ""
	game.reset_trail()
	var bounds := World.area_bounds(room.map, id)
	var layout := World.layout(room.map, id)
	check(layout.texture_rect.is_equal_approx(bounds) and layout.texture.get_size() == bounds.size * 2.0 and bounds.has_point(room.exit), "The room's artwork covers its authored bounds and door: " + id)
	if not check(reach(room.front, 24) and game.interaction() == id, "Normal movement can reach the door: " + id):
		return
	await snap("entrance-" + id)
	press(KEY_E)
	check(game.state == game.State.DOORWAY and game.room_id.is_empty(), "Entering starts from the exterior threshold: " + id)
	check(not game.atlas_registered(id), "Starting the doorway does not register an unvisited room: " + id)
	settle()
	if not check(game.room_id == id and game.state == game.State.EXPLORE, "Door leads to its own room: " + id):
		return
	var saved := Save.read(save_path)
	check(saved.get("room") == id, "The door checkpoint records its interior: " + id)
	check(id in saved.get("visited_rooms", []) and game.atlas_registration == room.name, "A new interior is announced and persisted on arrival: " + id)
	if id == "desert_tent":
		test_tent_save_position()
	if id == Rooms.INN:
		test_bedside_aisles()
	await snap(id)
	press(KEY_M)
	game._process(.83)
	check(game.state == game.State.WORLD_MAP and game.map_selected == room.map and game.atlas_room == id and id in game.atlas_rooms(),
		"Indoor world map opens the registered interior on its parent card: " + id)
	press(KEY_ESCAPE)
	game._process(.48)
	await test_services(id)
	if WING_AISLES.has(id):
		game.view.scene_bounds = Rect2(0, 0, 1280, 720)
		game.view.field_frame(bounds, room.exit, true)
		var entrance_camera: Rect2 = game.view.field_camera
		check(reach(WING_AISLES[id], 5), "Walk from the service area into the furnished wing: " + id)
		game.view.field_frame(bounds, game.player, true)
		var wing_camera: Rect2 = game.view.field_camera
		check(wing_camera.has_point(game.player) and absf(wing_camera.position.x - entrance_camera.position.x) > 100.0,
			"The indoor camera pans to the wing: " + id)
		check(game.followers.size() == 3 and game.followers.values().all(func(pet: Dictionary) -> bool:
			return World.walkable(room.map, pet.point, id) and game.player.distance_to(pet.point) < 132),
			"All three companions reach the wing aisle: " + id)
		check(game.checkpoint() and Save.read(save_path).get("player") == game.player, "The wing position survives saving and loading: " + id)
	check(reach(Vector2(room.exit) - Vector2(0, 13), 4), "Floor reaches the inside threshold: " + id)
	for _step in range(9):
		if game.state == game.State.DOORWAY:
			break
		game.walk(Vector2.DOWN, 0.041)
	settle()
	check(game.room_id.is_empty() and game.location == room.map and game.player == room["return"], "Walking out returns to this building's doorstep: " + id)

func test_resume() -> void:
	game.location = "village"
	game.player = World.VILLAGE_SPAWN
	game.reset_trail()
	if not use_site(Rooms.STORE):
		return
	settle()
	var position: Vector2 = game.player
	game.free()
	make_game()
	check(game.room_id == Rooms.STORE and game.player == position and game.state == game.State.EXPLORE, "Reopening the game resumes inside the correct building")
	check(game.atlas_registered(Rooms.STORE) and game.atlas_registration.is_empty(), "Restoring a saved room keeps its registration without announcing a new one")
	var old := Save.read(save_path)
	old.erase("visited_rooms")
	check(Save.normalize_progress(old).get("visited_rooms") == [Rooms.STORE], "An older save registers the known current room without inferring the other interiors")

func make_game() -> void:
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = save_path
	root.add_child(game)
	current_scene = game
	game.set_process(false)

func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tools")
	DirAccess.make_dir_recursive_absolute("res://output/previews")
	make_game()
	game.select_starter(0)
	for partner: String in Data.SPECIES.slice(1, 3):
		game.party.append(Data.member(partner, 3))
		game.carried.append(partner)
		game.seen.append(partner)
	game.reset_trail()
	test_legacy_save()
	game.chapter = World.Chapter.RETURN
	for id in Rooms.ROSTER:
		await test_entry(id)
	test_resume()
	for suffix in ["", ".bak", ".tmp", ".v7", ".tent", ".tent.bak"]:
		DirAccess.remove_absolute(save_path + suffix)
	print("TIDEWARD ROOMS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
