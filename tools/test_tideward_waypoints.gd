extends SceneTree

const World = preload("res://scripts/tideward_world.gd")
const Save = preload("res://scripts/tideward_save.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const WaypointPanel = preload("res://scripts/tideward_waypoint_panel.gd")
const WaypointFx = preload("res://scripts/tideward_waypoint_fx.gd")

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

func pad_button(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.device = 7
	event.button_index = button
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func buttons_for(action: String) -> Array[Dictionary]:
	return game.view.buttons.filter(func(entry: Dictionary) -> bool: return entry.action == action)

func click_action(action: String, index: int = 0) -> void:
	if not graphics:
		game.activate(action, index)
		return
	for entry in buttons_for(action):
		if entry.index == index:
			click(entry.rect.get_center())
			return
	check(false, "Clickable action %s exists at %d" % [action, index])

func click(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.pressed = true
	event.button_index = MOUSE_BUTTON_LEFT
	var logical: Vector2 = game.view.get_global_transform_with_canvas() * point
	event.position = root.get_final_transform() * logical
	event.global_position = event.position
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func capture(name: String) -> void:
	if not graphics:
		return
	await draw_frames()
	var path := "res://output/previews/waypoint-" + name + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, "Captured " + name)

func draw_frames() -> void:
	if not graphics:
		return
	for i in range(4):
		await process_frame
	await RenderingServer.frame_post_draw

func test_glass() -> void:
	var frame := WaypointPanel.FRAME.get_image()
	check(frame.get_pixelv(Vector2i(WaypointPanel.FRAME_CENTER)).a < 0.01 and frame.get_pixel(624, 73).a > 0.9, "The imported frame has a transparent aperture and an opaque rim")
	var texture: Texture2D = game.view.waypoint_panel.glass.lens.get_texture()
	var before := texture.get_image()
	check(before.get_pixel(0, 0).a < 0.01 and before.get_pixel(256, 256).a > 0.9, "The glass projection is circular and has a visible center")
	await create_timer(0.20).timeout
	await draw_frames()
	check(before.get_data() != texture.get_image().get_data(), "Water refraction animates while the mirror is open")
	game.dialogue.reduced_motion = true
	await draw_frames()
	var still := texture.get_image().get_data()
	await create_timer(0.20).timeout
	await draw_frames()
	check(still == texture.get_image().get_data(), "Reduced motion keeps the mirror still")
	game.dialogue.reduced_motion = false

func load_run() -> Node:
	var instance: Node = load("res://scenes/tideward.tscn").instantiate()
	instance.save_path = save_path
	root.add_child(instance)
	return instance

func check_field_waypoint(map_id: String, registered: bool) -> void:
	var layout := World.layout(map_id)
	var raw: Dictionary = layout.elements[World.WAYPOINT_SITE]
	for item: Dictionary in game.view.scenery_in_view(layout, map_id, Vector2.ZERO, World.MAP_BOUNDS):
		if item.site_id != World.WAYPOINT_SITE:
			continue
		check(item.texture == WaypointFx.ATLAS and item.source.size == WaypointFx.CELL, "Field renders the waypoint atlas in " + map_id)
		check((item.source.position.y >= WaypointFx.ATLAS.get_height() / 2.0) == registered, "Field uses this map's registration in " + map_id)
		check(item.point == raw.point and item.rect.end.y == raw.rect.end.y and item.footprint == raw.footprint, "Fire is anchored to the original foot and collision in " + map_id)
		return
	check(false, "Visible waypoint in " + map_id)

func test_flame_frames() -> void:
	var raw: Dictionary = World.layout("office").elements[World.WAYPOINT_SITE]
	var atlas: Image = WaypointFx.ATLAS.get_image()
	for registered: bool in [false, true]:
		var start := raw.duplicate()
		var moving := raw.duplicate()
		var still := raw.duplicate()
		WaypointFx.apply(start, registered, 0.0, false)
		WaypointFx.apply(moving, registered, 0.6, false)
		WaypointFx.apply(still, registered, 0.6, true)
		var first := atlas.get_region(Rect2i(start.source))
		var next := atlas.get_region(Rect2i(moving.source))
		check(still.source == start.source and moving.source != start.source, "Reduced motion holds a representative frame")
		check(first.get_region(Rect2i(8, 7, 58, 23)).get_data() != next.get_region(Rect2i(8, 7, 58, 23)).get_data(), "Flame tips move in both states")
		var opening := Rect2i(31, 42, 12, 12)
		check(first.get_region(opening).get_data() != next.get_region(opening).get_data(), "The portal core moves in both registration states")
		if registered:
			check(first.get_pixel(37, 48).a > 0.9, "The lit currents fill the aperture")
		else:
			var ember := first.get_pixel(37, 48)
			check(ember.r > ember.g and ember.g > ember.b and ember.a > 0.25 and ember.a < 0.75, "A translucent orange wisp is visible at the dormant center")
			check(first.get_pixel(48, 48).a < 0.05 and next.get_pixel(48, 48).a < 0.05, "The scenery remains visible beside the wisp")
		var cap := first.get_pixel(23, 59)
		check(cap.g > cap.r if registered else cap.r > cap.g and cap.g > cap.b, "The lamp cap follows registration")
		var stone := Rect2i(17, 77, 40, 11)
		check(first.get_region(stone).get_data() == next.get_region(stone).get_data(), "The plinth stays still")
	# Compare the silhouettes above the plinth over both complete, independently timed loops.
	var row_size := Vector2i(WaypointFx.CELL)
	var upper := Vector2i(row_size.x, 63)
	var warm_bounds := Rect2i()
	var lit_bounds := Rect2i(Vector2i.ZERO, upper)
	for index in WaypointFx.FRAMES:
		@warning_ignore("integer_division")
		var origin := Vector2i(index % WaypointFx.COLUMNS, index / WaypointFx.COLUMNS) * row_size
		var warm := atlas.get_region(Rect2i(origin, upper)).get_used_rect()
		warm_bounds = warm if index == 0 else warm_bounds.merge(warm)
		origin.y += roundi(atlas.get_height() * 0.5)
		lit_bounds = lit_bounds.intersection(atlas.get_region(Rect2i(origin, upper)).get_used_rect())
	check(lit_bounds.encloses(warm_bounds) and warm_bounds.position.y > lit_bounds.position.y, "The widest and tallest dormant flames stay within the active fire at every phase")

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
	var village_people: String = game.view.waypoint_panel.residents("village", 252, 15)
	var inn_hint := "%s · %s" % [Rooms.INNKEEPER, Rooms.ROSTER[Rooms.INN].name]
	check(village_people.contains(World.SITES.village.steward.name) and village_people.contains(inn_hint), "Current map lists outdoor residents and names the rooms of indoor residents")
	var hut: Dictionary = Rooms.ROSTER.forest_hut
	check(game.view.waypoint_panel.residents("forest", 252, 15) == "%s · %s" % [hut.points.sekiro.name, hut.name], "Destination summary lists the resident and the hut")
	check(game.view.waypoint_panel.residents(Inner.ARCHIVE, 252, 15) == "暂无常驻人物", "A map without residents has an empty roster message")
	game.select_starter(0)
	test_flame_frames()
	for map_id: String in World.WAYPOINTS:
		check_field_waypoint(map_id, false)
	key(KEY_E)
	check(game.active_waypoints.is_empty(), "Interaction from a distance leaves the device inactive")
	game.player = World.waypoint_arrival("village")
	await capture("device")
	key(KEY_E)
	check(game.state == game.State.WAYPOINT and game.waypoint_destinations().is_empty(), "The first activation has no travel destinations")
	check_field_waypoint("village", true)
	check_field_waypoint("office", false)
	await capture("mirror-first-activation")
	if graphics:
		check(buttons_for("waypoint_picker").is_empty() and buttons_for("waypoint_travel").is_empty(), "The first activation has no destination buttons")
	key(KEY_E)
	check(not game.waypoint_picker_open, "A waypoint without routes keeps the picker closed")
	check(Save.read(save_path).get("active_waypoints") == ["village"], "Activation is immediately written to the save")
	game.use_waypoint(0)
	check(game.state == game.State.WAYPOINT, "An unknown destination cannot trigger travel")
	key(KEY_ESCAPE)
	check(game.state == game.State.EXPLORE and game.player == World.waypoint_arrival("village"), "Cancel keeps the player at the device")

	# M14 now opens this road. The expedition suite plays both introductory encounters.
	game.chapter = World.Chapter.FOREST
	game.expedition.reset(game.expedition.Progress.migrate(game.chapter))
	var gate: Dictionary = World.GATES.to_forest
	game.player = gate.edge - Vector2(2, 0)
	game.walk(Vector2.RIGHT, 0.05)
	check(game.state == game.State.CROSSING, "The first trip still uses the unlocked road")
	await create_timer(0.7).timeout
	check(game.location == "forest", "Reached the forest through normal crossing")
	game.player = World.waypoint_arrival("forest")
	pad_button(JOY_BUTTON_A)
	check(game.state == game.State.WAYPOINT and game.waypoint_destinations() == ["village"], "Controller activation reveals the first return route")
	await draw_frames()
	if graphics:
		pad_button(JOY_BUTTON_A)
	else:
		game.activate("waypoint_travel")
	check(game.state == game.State.DOORWAY, "Selected destination starts a transition")
	await create_timer(0.9).timeout
	check_arrival("village")
	var coins: int = game.coins
	key(KEY_E)
	await draw_frames()
	if graphics:
		var controls := buttons_for("waypoint_picker")
		check(controls.size() == 1 and controls[0].circular, "The preview registers one circular mirror")
		if not controls.is_empty():
			click(controls[0].rect.position + Vector2(3, 3))
			check(not game.waypoint_picker_open, "A click in a transparent corner leaves the picker closed")
	click_action("waypoint_picker")
	check(game.waypoint_picker_open, "Clicking the mirror opens the destination picker")
	await draw_frames()
	click_action("waypoint_destination")
	check(not game.waypoint_picker_open and game.state == game.State.WAYPOINT, "Picking a destination only updates the preview")
	await draw_frames()
	click_action("waypoint_travel")
	await create_timer(0.9).timeout
	check_arrival("forest")
	check(game.coins == coins, "Travel is free")

	game.queue_free()
	await process_frame
	game = load_run()
	check(game.location == "forest" and game.active_waypoints == ["village", "forest"], "Reload restores destination and activations")
	check_field_waypoint("forest", true)
	check_field_waypoint("office", false)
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

	game.location = "village"
	game.player = World.waypoint_arrival("village")
	game.inner_step = Inner.Step.COMPLETE
	game.visited.assign(World.LOCATIONS.keys())
	game.active_waypoints.assign(World.WAYPOINTS.keys())
	for map_id: String in World.WAYPOINTS:
		check_field_waypoint(map_id, true)
	key(KEY_E)
	var destinations: Array[String] = game.waypoint_destinations()
	check(destinations.size() == World.WAYPOINTS.size() - Inner.MAPS.size() - 1, "Only other waypoints in the same world are offered")
	key(KEY_LEFT)
	check(game.waypoint_selection == destinations.size() - 1, "The left key wraps to the last destination")
	pad_button(JOY_BUTTON_DPAD_RIGHT)
	check(game.waypoint_selection == 0, "The controller wraps back to the first destination")
	await draw_frames()
	click_action("waypoint_cycle", 1)
	key(KEY_RIGHT)
	check(destinations[game.waypoint_selection] == "forest", "The right arrow and right key switch the preview")
	await capture("mirror-preview")
	if graphics:
		await test_glass()
	pad_button(JOY_BUTTON_X)
	check(game.waypoint_picker_open, "The controller opens the destination picker")
	await capture("mirror-picker")
	if graphics:
		var entries := buttons_for("waypoint_destination")
		var screen: Rect2 = game.view.scene_bounds
		check(entries.size() == mini(destinations.size(),game.view.waypoint_panel.ROWS_PER_PAGE), "The picker fits one page of destinations")
		for i in range(entries.size()):
			var row: Rect2 = entries[i].rect
			check(entries[i].index == i and screen.encloses(row), "Destination %d is clickable on screen" % i)
			for j in range(i):
				check(not row.intersects(entries[j].rect), "Picker rows have separate hit areas")
	if graphics and destinations.size()>game.view.waypoint_panel.ROWS_PER_PAGE:
		click_action("waypoint_page",1)
		await draw_frames()
		check(buttons_for("waypoint_destination")[0].index==game.view.waypoint_panel.ROWS_PER_PAGE, "Next page exposes the later destinations")
		click_action("waypoint_page",-1)
		game.cycle_waypoint(2)
	key(KEY_DOWN)
	check(game.waypoint_selection == 3, "The list previews the destination highlighted with the down key")
	key(KEY_ESCAPE)
	check(not game.waypoint_picker_open and game.state == game.State.WAYPOINT, "Back dismisses the picker first")
	key(KEY_E)
	await draw_frames()
	click_action("waypoint_destination", 5)
	check(game.waypoint_selection == 5 and game.state == game.State.WAYPOINT, "A lower picker row can be selected without traveling")
	await draw_frames()
	if graphics:
		key(KEY_ENTER)
	else:
		game.activate("waypoint_travel")
	await create_timer(0.9).timeout
	check_arrival(destinations[5])
	for suffix in ["", ".bak", ".tmp", ".legacy"]:
		var path: String = save_path + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("TIDEWARD WAYPOINTS: %d failures" % failures)
	quit(0 if failures == 0 else 1)
