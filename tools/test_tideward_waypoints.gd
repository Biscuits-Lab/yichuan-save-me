extends SceneTree

const World = preload("res://scripts/tideward_world.gd")
const Save = preload("res://scripts/tideward_save.gd")
const Inner = preload("res://scripts/tideward_inner.gd")

var game: Node
var failures := 0
var save_path := "user://waypoint-test-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()]
var graphics := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		push_error(label)

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func pad_confirm() -> void:
	var event := InputEventJoypadButton.new()
	event.device = 7
	event.button_index = JOY_BUTTON_A
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func choose_destination() -> void:
	if not graphics:
		game.activate("waypoint_destination", 0)
		return
	var entries: Array = game.view.buttons.filter(func(entry: Dictionary) -> bool: return entry.action == "waypoint_destination")
	check(entries.size() == 1, "One destination is drawn and clickable")
	if entries.size() != 1:
		return
	var event := InputEventMouseButton.new()
	event.pressed = true
	event.button_index = MOUSE_BUTTON_LEFT
	var logical: Vector2 = game.view.get_global_transform_with_canvas() * entries[0].rect.get_center()
	event.position = root.get_final_transform() * logical
	event.global_position = event.position
	root.push_input(event)

func capture(name: String) -> void:
	if not graphics:
		return
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://output/previews/waypoint-" + name + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, "Captured " + name)

func load_run() -> Node:
	var instance: Node = load("res://scenes/tideward.tscn").instantiate()
	instance.save_path = save_path
	root.add_child(instance)
	return instance

func check_arrival(map_id: String) -> void:
	check(game.state == game.State.EXPLORE and game.location == map_id, "Arrived at " + map_id)
	check(game.player == World.waypoint_arrival(map_id) and game.interaction() == World.WAYPOINT_SITE, "Can use the arrival device immediately at " + map_id)
	check(game.zone.is_empty() and game.trail == [game.player], "Arrival reset the encounter zone and follower trail")
	for follower: Dictionary in game.followers.values():
		check(follower.point.distance_to(game.player) < 64.0 and World.walkable(map_id, follower.point), "Follower arrived on walkable ground")

func run() -> void:
	graphics = DisplayServer.get_name() != "headless"
	if graphics:
		DirAccess.make_dir_recursive_absolute("res://output/previews")
		var title: Node = load("res://scenes/main.tscn").instantiate()
		root.add_child(title)
		check(title.state == "title", "The main menu initialized")
		await capture("title")
		title.queue_free()
		await process_frame
	for map_id: String in World.LOCATIONS:
		var arrival := World.waypoint_arrival(map_id)
		check(World.walkable(map_id, arrival) and World.encounter_zone(map_id, arrival).is_empty(), "Safe landing point at " + map_id)
		check(World.walkable(map_id, World.WAYPOINTS[map_id], "", true) and not World.walkable(map_id, World.WAYPOINTS[map_id]), "Device footprint sits on valid ground at " + map_id)
	game = load_run()
	game.select_starter(0)
	key(KEY_E)
	check(game.active_waypoints.is_empty(), "Interaction from a distance leaves the device inactive")
	game.player = World.waypoint_arrival("village")
	await capture("device")
	key(KEY_E)
	check(game.state == game.State.WAYPOINT and game.waypoint_destinations().is_empty(), "The first activation opens an empty list")
	check(Save.read(save_path).get("active_waypoints") == ["village"], "Activation is immediately written to the save")
	game.use_waypoint(0)
	check(game.state == game.State.WAYPOINT, "An unknown destination cannot trigger travel")
	key(KEY_ESCAPE)
	check(game.state == game.State.EXPLORE and game.player == World.waypoint_arrival("village"), "Cancel keeps the player at the device")

	game.player = World.SITES.village.steward.pos + Vector2(0, 17)
	key(KEY_E)
	var gate: Dictionary = World.GATES.to_forest
	game.player = gate.edge - Vector2(2, 0)
	game.walk(Vector2.RIGHT, 0.05)
	check(game.state == game.State.CROSSING, "The first trip still uses the unlocked road")
	await create_timer(0.7).timeout
	check(game.location == "forest", "Reached the forest through normal crossing")
	game.player = World.waypoint_arrival("forest")
	pad_confirm()
	check(game.state == game.State.WAYPOINT and game.waypoint_destinations() == ["village"], "Controller activation reveals the first return route")
	await capture("destinations")
	if graphics:
		pad_confirm()
	else:
		game.activate("waypoint_destination", 0)
	check(game.state == game.State.DOORWAY, "Selected destination starts a transition")
	await create_timer(0.9).timeout
	check_arrival("village")
	var coins: int = game.coins
	key(KEY_E)
	await capture("return-trip")
	choose_destination()
	await create_timer(0.9).timeout
	check_arrival("forest")
	check(game.coins == coins, "Travel is free")

	game.queue_free()
	await process_frame
	game = load_run()
	check(game.location == "forest" and game.active_waypoints == ["village", "forest"], "Reload restores destination and activations")
	var legacy := Save.read(save_path)
	legacy.erase("active_waypoints")
	legacy.player = World.WAYPOINTS.forest
	check(Save.write(save_path + ".legacy", legacy), "Created an old save with the player on the new device footprint")
	var restored := Save.read(save_path + ".legacy")
	check(restored.get("active_waypoints") == [] and restored.get("player") == World.waypoint_arrival("forest"), "Old saves load beside the new device and can activate it normally")

	game.chapter = World.Chapter.COMPLETE
	game.inner_step = Inner.Step.VALVE
	game.location = Inner.ARCHIVE
	game.player = World.waypoint_arrival(Inner.ARCHIVE)
	key(KEY_E)
	check(game.waypoint_destinations().is_empty(), "Surface waypoint activations are hidden in the inner world")
	key(KEY_ESCAPE)
	game.location = Inner.RELAY
	game.player = World.waypoint_arrival(Inner.RELAY)
	key(KEY_E)
	check(game.waypoint_destinations() == [Inner.ARCHIVE], "Inner-world travel uses its own activations")
	game.use_waypoint(0)
	await create_timer(0.9).timeout
	check_arrival(Inner.ARCHIVE)
	for suffix in ["", ".bak", ".tmp", ".legacy"]:
		var path: String = save_path + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("TIDEWARD WAYPOINTS: %d failures" % failures)
	quit(0 if failures == 0 else 1)
