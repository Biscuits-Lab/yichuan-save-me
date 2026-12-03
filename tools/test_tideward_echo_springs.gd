extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const Save = preload("res://scripts/tideward_save.gd")
const Wildlife = preload("res://scripts/tideward_wildlife.gd")
const SITE := World.ECHO_SPRING_SITE

var game: Node
var failures := 0
var checks := 0
var directory := "user://echo-spring-test-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var pictures := OS.get_environment("TIDEWARD_SPRING_PROOF")

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)
	return ok

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func frames() -> void:
	for i in 4:
		await process_frame

func settle_battle() -> void:
	for i in 20:
		if game.timer <= 0.0:
			return
		game._process(game.timer + 0.001)
	check(false, "Battle transition settles")

func capture(label: String) -> void:
	if pictures.is_empty() or DisplayServer.get_name() == "headless":
		return
	if is_instance_valid(game):
		game.view.queue_redraw()
	await frames()
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(pictures.path_join(label + ".png")) == OK, "Screenshot " + label)

func reopen() -> void:
	change_scene_to_file("res://scenes/tideward.tscn")
	await frames()
	game = current_scene
	game.set_process(false)
	key(KEY_1)

func visit(map_id: String, chapter: int, step := Inner.Step.RECORD) -> void:
	game.location = map_id
	game.room_id = ""
	game.chapter = chapter
	game.inner_step = step
	game.player = World.points(map_id)[SITE].pos + Vector2(19, 12)
	game.state = game.State.EXPLORE
	game.facing = Vector2.LEFT
	game.mark_visit()
	game.reset_trail()
	game.tell("")

func spring_frame(map_id: String) -> Rect2:
	for item: Dictionary in game.view.scenery_in_view(World.layout(map_id), map_id, Vector2.ZERO, World.MAP_BOUNDS):
		if item.site_id == SITE:
			return item.source
	return Rect2()

func test_sites() -> void:
	var atlas: Image = World.layout("coast").elements[SITE].texture.get_image()
	if check(atlas != null and atlas.get_size() == Vector2i(224, 92), "Both frames load from the imported atlas"):
		for frame in 2:
			var cell := atlas.get_region(Rect2i(frame * 112, 0, 112, 92))
			check(cell.get_pixel(0, 0).a < 0.02 and cell.get_pixel(111, 91).a < 0.02 and cell.get_pixel(56, 80).a > 0.95, "Transparent border and grounded body in frame %d" % frame)
		check(atlas.get_pixel(52, 57).g > atlas.get_pixel(164, 57).g + 0.5, "Water glints in the charged frame and recedes in the spent frame")
	for id: String in World.LOCATIONS:
		check(World.points(id).has(SITE) == (id in ["coast", "mine", Inner.PRESS]), "Boss-only placement: " + id)
	for id: String in World.ECHO_SPRINGS:
		var chapter: int = World.ECHO_SPRINGS[id]
		var step := Inner.Step.PRESS if id == Inner.PRESS else Inner.Step.RECORD
		visit(id, chapter, step)
		var layout := World.layout(id)
		var art: Dictionary = layout.elements[SITE]
		var bounds: Rect2 = art.bounds
		check(World.walkable(id, game.player) and not layout.walkable(bounds.get_center()), "The spring rests on the bank beside walkable ground: " + id)
		check(game.interaction() == SITE, "The spring has its own interaction in " + id)
		var connected := Wildlife.connected_floor(layout, World.waypoint_arrival(id), World.MAP_BOUNDS)
		var reachable := false
		for point: Vector2 in connected:
			if point.distance_to(game.player) <= Wildlife.GRID and layout.segment_clear(point, game.player):
				reachable = true
				break
		check(reachable, "The approach connects to the normal map route: " + id)
		check(spring_frame(id) == Rect2(0, 0, 112, 92), "The charged frame is visible: " + id)
		await capture("field-" + id)
		game.chapter = chapter - 1
		check(not game.field_points().has(SITE) and not spring_frame(id).has_area(), "Hidden before unlock: " + id)
		game.chapter = chapter
		if id == Inner.PRESS:
			game.inner_step = Inner.Step.RELAY
			check(not game.field_points().has(SITE) and not spring_frame(id).has_area(), "The inner spring waits for the final calibration")
			game.inner_step = Inner.Step.COMPLETE
		else:
			game.chapter += 1
		check(game.interaction() != SITE and not game.field_points().has(SITE) and not spring_frame(id).has_area(), "Gone after the objective: " + id)
	visit("coast", World.Chapter.COAST)
	game.room_id = "lighthouse_room"
	check(not game.field_points().has(SITE), "No spring inside the lighthouse")

func take_water() -> void:
	if DisplayServer.get_name() == "headless":
		game.activate("drink_echo_spring")
	else:
		await frames()
		key(KEY_ENTER)

func take_beacon_step(site: String) -> bool:
	game.player = game.field_points()[site].pos + Vector2(0, 6)
	key(KEY_E)
	if not check(game.state == game.State.EXPEDITION, "Interacting opens the beacon quest at " + site):
		return false
	var panel = game.expedition.panel
	for option: Button in panel.options:
		if option.text == game.expedition.Book.QUESTS.M43.title:
			option.pressed.emit()
			break
	panel.options[0].pressed.emit()
	return true

func test_supply(path: String) -> void:
	visit("coast", World.Chapter.COAST)
	game.add_partner(Data.member("ember", 3))
	game.add_partner(Data.member("tide", 5))
	game.add_partner(Data.member("moss", 6))
	var reserve: Dictionary = game.party.back()
	check(Data.member_key(reserve) not in game.carried, "A separate same-species pet is in reserve")
	key(KEY_E)
	game.activate("drink_echo_spring")
	check(game.state == game.State.ECHO_SPRING and game.echo_springs_used.is_empty(), "A full roster keeps the charge")
	key(KEY_ESCAPE)
	game.party[0].hp = 4
	game.party[1].hp = 0
	reserve.hp = 0
	reserve.stars = 3
	game.bag.supply = 0
	game.bag.ball = 0
	var before: Array = game.party.duplicate(true)
	var bag: Dictionary = game.bag.duplicate()
	var coins: int = game.coins
	# A real v15 file contains a separate mirror record, neither half knows about springs.
	var legacy: Dictionary = game.progress_snapshot().duplicate(true)
	legacy.version = 15
	legacy.erase("echo_springs_used")
	legacy.rewind = Save.make_record("mirror", legacy)
	check(Save.write(path, legacy), "Created the pre-spring save")
	await reopen()
	check(game.state == game.State.EXPLORE and game.rewind_record.kind == "mirror" and game.echo_springs_used.is_empty(), "Legacy save and mirror both migrate")
	key(KEY_E)
	await capture("spring-confirm")
	check(game.state == game.State.ECHO_SPRING and game.party == before, "Inspecting is free and leaves HP untouched")
	key(KEY_ESCAPE)
	check(game.state == game.State.EXPLORE and game.party == before and game.echo_springs_used.is_empty(), "Leaving preserves the charge")
	game.activate("drink_echo_spring")
	check(game.party == before, "A field shortcut cannot bypass confirmation")
	key(KEY_E)
	game.save_path = path + "/unwritable"
	await take_water()
	check(game.state == game.State.ECHO_SPRING and game.save_failed and game.party == before and game.echo_springs_used.is_empty(), "A failed save spends neither the heal nor the charge")
	game.save_path = path
	await take_water()
	var expected := before.duplicate(true)
	for pet: Dictionary in expected:
		pet.hp = Data.max_hp(pet)
	check(game.state == game.State.EXPLORE and game.party == expected, "Every carried, fainted, and reserve instance returns to its own maximum")
	check(game.bag == bag and game.coins == coins and game.echo_springs_used == ["coast"], "Only pet health and this spring's charge change")
	var saved := Save.read(path)
	if not check(saved.has("rewind") and saved.get("echo_springs_used") == ["coast"] and saved.party == expected, "Health and spent charge are saved together"):
		return
	check(saved.rewind.progress.party == before and saved.rewind.progress.echo_springs_used.is_empty(), "The pre-use mirror retains the matching wounds and unused charge")
	check(game.Recovery.rescue(saved).echo_springs_used == ["coast"], "Defeat rescue keeps the spent charge")
	await capture("field-spent")
	await reopen()
	game.party[0].hp = 5
	key(KEY_E)
	game.activate("drink_echo_spring")
	check(game.state == game.State.ECHO_SPRING and game.party[0].hp == 5 and spring_frame("coast").position.x == 112, "Reopening and repeat input cannot refill the spent spring")
	await capture("spring-spent")
	key(KEY_ESCAPE)
	var beacon_record: Dictionary = game.expedition.Progress.migrate(World.Chapter.MINE)
	beacon_record.done.erase("M43")
	game.expedition.reset(beacon_record)
	if not take_beacon_step("beacon"):
		return
	settle_battle()
	if not check(game.state == game.State.BATTLE and game.chapter_battle and game.enemy.get("id") == "naiwa", "The normal beacon interaction starts the story boss"):
		return
	game.activate("drink_echo_spring")
	check(game.party[0].hp == 5, "Field healing cannot be used during a boss fight")
	game.enemy.hp = 1
	game.attack(0)
	settle_battle()
	if not take_beacon_step("jetty"):
		return
	game.expedition.close()
	check(game.chapter == World.Chapter.MINE and not game.field_points().has(SITE), "Finishing the beacon quest at the jetty removes the coastal spring")
	visit("mine", World.Chapter.MINE)
	game.party[0].hp = 5
	key(KEY_E)
	await take_water()
	check(game.echo_springs_used == ["coast", "mine"] and game.party[0].hp == Data.max_hp(game.party[0]), "The next boss has an independent charge")
	visit("coast", World.Chapter.MINE)
	check(not game.field_points().has(SITE), "Backtracking after the boss does not reveal the spring")
	var invalid: Dictionary = game.progress_snapshot().duplicate(true)
	invalid.echo_springs_used.append("mine")
	check(Save.normalize_progress(invalid).is_empty(), "Duplicate used-spring records are rejected")
	invalid.echo_springs_used = ["village"]
	check(Save.normalize_progress(invalid).is_empty(), "Non-spring maps cannot be marked used")
	game.visited.append(Inner.ARCHIVE)
	game.visited.append(Inner.RELAY)
	visit(Inner.PRESS, World.Chapter.COMPLETE, Inner.Step.PRESS)
	game.party[0].hp = 2
	key(KEY_E)
	await take_water()
	check(Save.read(path).get("echo_springs_used") == ["coast", "mine", Inner.PRESS], "All three sites have separate, saved uses")
	game.begin_battle("moss", 5)
	settle_battle()
	for pet in game.carried_members():
		pet.hp = 0
	game.handle_knockout()
	settle_battle()
	game.review_rewind()
	game.settle_defeat(true)
	settle_battle()
	check(game.location == "coast" and game.party == before and game.echo_springs_used.is_empty(), "A full timeline rewind restores both the old injuries and the old charge")
	await reopen()
	check(game.rewind_record.kind == "mirror" and game.party == before and game.echo_springs_used.is_empty(), "The old mirror is still usable after reopening the rewound slot")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	if not pictures.is_empty():
		DirAccess.make_dir_recursive_absolute(pictures)
	node_added.connect(func(node: Node) -> void:
		if node.scene_file_path == "res://scenes/tideward.tscn":
			node.save_directory = directory)
	change_scene_to_file("res://scenes/main.tscn")
	await frames()
	await capture("title")
	key(KEY_C)
	key(KEY_ENTER)
	await frames()
	game = current_scene
	if not check(game.scene_file_path == "res://scenes/tideward.tscn", "Title opens Tideward"):
		quit(1)
		return
	game.set_process(false)
	key(KEY_1)
	for i in game.OpeningScene.LINES.size() * 2:
		if game.state != game.State.OPENING:
			break
		key(KEY_E)
	key(KEY_1)
	var path := Save.slot_path(0, directory)
	var starter: Dictionary = game.progress_snapshot().duplicate(true)
	await test_sites()
	game.restore_progress(starter)
	await test_supply(path)
	current_scene.queue_free()
	game = null
	await frames()
	for name in [path, path + ".bak"]:
		if FileAccess.file_exists(name):
			DirAccess.remove_absolute(name)
	DirAccess.remove_absolute(directory)
	print("ECHO SPRINGS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
