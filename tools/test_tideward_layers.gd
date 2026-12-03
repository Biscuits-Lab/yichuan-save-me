extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const UI = preload("res://scripts/tideward_ui.gd")

var game: Node
var checks := 0
var failures := 0
var save_path := "res://.tools/tideward-layers-%d.save" % Time.get_ticks_usec()
var graphics := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	root.push_input(event)

func capture_frame(tag: String) -> Image:
	game.view.queue_redraw()
	for i in range(4):
		await process_frame
	if not graphics:
		return null
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	check(frame.save_png("res://output/previews/tideward-layers-" + tag + ".png") == OK, "Captured " + tag)
	return frame

func sample_spread(frame: Image) -> float:
	var darkest := 1.0
	var brightest := 0.0
	for x in [3, frame.get_width() - 4]:
		for y in range(170, frame.get_height() - 140, 23):
			var pixel := frame.get_pixel(x, y)
			var luminance := (pixel.r + pixel.g + pixel.b) / 3.0
			darkest = minf(darkest, luminance)
			brightest = maxf(brightest, luminance)
	return brightest - darkest

func check_same_backdrop(before: Image, after: Image, label: String) -> void:
	var deviations := 0
	var samples := 0
	var shade := Color("100f0a5e")
	for x in [4, before.get_width() - 5]:
		for y in range(181, before.get_height() - 160, 21):
			var original := before.get_pixel(x, y)
			var dimmed := after.get_pixel(x, y)
			var expected := original.lerp(Color(shade, 1.0), shade.a)
			if absf(dimmed.r - expected.r) > 0.05 or absf(dimmed.g - expected.g) > 0.05 or absf(dimmed.b - expected.b) > 0.05:
				deviations += 1
			samples += 1
	check(deviations <= samples / 10, label)

func click_action(action: String) -> void:
	var actions: Array = game.view.buttons.filter(func(entry: Dictionary) -> bool: return entry.action == action)
	check(not actions.is_empty(), "Action is visible: " + action)
	if actions.is_empty():
		return
	var event := InputEventMouseButton.new()
	event.pressed = true
	event.button_index = MOUSE_BUTTON_LEFT
	# push_input expects window coordinates, including the root's stretch transform.
	var logical: Vector2 = game.view.get_global_transform_with_canvas() * actions[0].rect.get_center()
	event.position = root.get_final_transform() * logical
	event.global_position = event.position
	root.push_input(event)

func test_field_overlays() -> void:
	var field := await capture_frame("exploration")
	var camera: Rect2 = game.view.field_camera
	var position: Vector2 = game.player
	if graphics:
		check(sample_spread(field) > 0.17, "Scene art reaches the left and right edges")
		click_action("team")
	else:
		press(KEY_TAB)
	game.focus_catalog("snow_king")
	var book := await capture_frame("codex")
	check(game.state == game.State.TEAM and game.view.field_camera.is_equal_approx(camera) and game.player == position, "The book keeps the field camera and player in place")
	check(game.view.buttons.all(func(entry: Dictionary) -> bool: return entry.state == game.State.TEAM and entry.action not in ["interact", "bag", "world_map"]), "The book owns pointer and focus input")
	if graphics:
		check_same_backdrop(field, book, "The visible book margins show the same field picture")
		click_action("back")
	else:
		press(KEY_ESCAPE)
	check(game.state == game.State.EXPLORE and game.player == position, "Closing the book returns to the same spot")
	press(KEY_I)
	await capture_frame("backpack")
	check(game.state == game.State.BAG and game.view.field_camera.is_equal_approx(camera), "The field backpack is laid over the same camera")
	press(KEY_ESCAPE)
	press(KEY_M)
	game._process(.83)
	await capture_frame("atlas")
	check(game.state == game.State.WORLD_MAP and game.view.field_camera.is_equal_approx(camera), "The atlas retains the exploration backdrop")
	press(KEY_ESCAPE)
	game._process(.48)

func test_resize() -> void:
	if not graphics:
		return
	var original := root.size
	for shape in [Vector2i(1280, 800), Vector2i(1440, 720), Vector2i(1200, 900)]:
		root.size = shape
		var field := await capture_frame("%dx%d-field" % [shape.x, shape.y])
		var bounds: Rect2 = game.view.scene_bounds
		check(absf(bounds.size.aspect() - root.size.aspect()) < 0.03, "Scene follows the window aspect")
		check(sample_spread(field) > 0.12, "The resized viewport has scene art at its edges")
		click_action("team")
		var book := await capture_frame("%dx%d-book" % [shape.x, shape.y])
		check(game.state == game.State.TEAM, "The wider or taller viewport still selects the book")
		check_same_backdrop(field, book, "Resizing keeps the world behind the book")
		click_action("back")
		check(game.state == game.State.EXPLORE, "The centered overlay closes at its visual hit target")
	root.size = original
	await process_frame

func test_party_motion() -> void:
	const STEP := 1.0 / 60.0
	game.location = "village"
	game.player = World.VILLAGE_SPAWN
	game.facing = Vector2.RIGHT
	game.reset_trail()
	var pet_ids: Array = game.followers.keys()
	check(pet_ids.size() == 3 and pet_ids.all(func(id: String) -> bool: return id in game.carried), "All three carried partners appear at rest on entry")
	var start: Vector2 = game.player
	var smooth := true
	var following := true
	for direction in [Vector2.RIGHT, Vector2.UP, Vector2.LEFT, Vector2.RIGHT]:
		for _tick in range(24):
			var points: Array[Vector2] = []
			for id in pet_ids:
				points.append(game.followers[id].point)
			game.clock += STEP
			game.walk(direction, STEP)
			for index in range(pet_ids.size()):
				var point: Vector2 = game.followers[pet_ids[index]].point
				smooth = smooth and point.distance_to(points[index]) <= game.WALK_SPEED * 1.3 * STEP + 0.001
				following = following and World.walkable(game.location, point)
		if direction == Vector2.UP:
			check(game.player.y < start.y and game.gait > start.distance_to(game.player), "Hero gait accumulates ground covered through a turn")
	check(smooth and game.followers.keys() == pet_ids, "Turning and doubling back keeps every follower and advances them smoothly")
	check(following, "Partners stay on walkable ground while turning")
	var stopped: Vector2 = game.player
	var stopped_gait: float = game.gait
	for _tick in range(45):
		game.clock += STEP
		game.walk(Vector2.ZERO, STEP)
	var feet := {}
	var idle_distance := {}
	var clear_idle_steps := true
	var layout := World.layout(game.location, game.room_id)
	for id in pet_ids:
		feet[id] = game.followers[id].point
		idle_distance[id] = 0.0
	for _tick in range(150):
		game.clock += STEP
		game.walk(Vector2.ZERO, STEP)
		for id in pet_ids:
			var point: Vector2 = game.followers[id].point
			var step: float = point.distance_to(feet[id])
			idle_distance[id] += step
			clear_idle_steps = clear_idle_steps and step <= game.WALK_SPEED * 1.3 * STEP + 0.001 and game.field_segment_clear(layout, feet[id], point)
			feet[id] = point
	for id in pet_ids:
		check(idle_distance[id] > 3.0, "%s keeps moving independently when the hero stops" % id)
	check(clear_idle_steps, "Every idle step stays on unobstructed ground and within walking speed")
	check(game.player == stopped and game.gait == stopped_gait and not game.walking, "An idle hero stays on the standing frame while partners move")

	game.chapter = World.Chapter.FOREST
	var gate: Dictionary = World.GATES.to_forest
	game.facing = gate.dir
	game.player = gate.edge - game.facing * 1.0
	game.reset_trail()
	game.walk(game.facing, STEP)
	check(game.state == game.State.CROSSING, "The three-partner group enters the road transition")
	if game.state == game.State.CROSSING:
		var offset: Vector2 = game.crossing.offset
		var crossed_smoothly := true
		for _tick in range(ceili(game.CROSSING_TIME / STEP) + 1):
			if game.state != game.State.CROSSING:
				break
			var points: Array[Vector2] = []
			for id in pet_ids:
				points.append(game.followers[id].point)
			game._process(STEP)
			for index in range(pet_ids.size()):
				var point: Vector2 = game.followers[pet_ids[index]].point
				if game.state == game.State.EXPLORE:
					point += offset
				crossed_smoothly = crossed_smoothly and point.distance_to(points[index]) < 5.0
		check(crossed_smoothly, "Partners continue their motion across the map seam without jumping")
		check(game.location == gate.target and game.followers.keys() == pet_ids, "The same partners stay present across the road transition")
		for pet in game.followers.values():
			check(World.walkable(game.location, pet.point), "Every partner arrives on the destination road")

func test_encounter_intro() -> void:
	game.player = Vector2(562, 432)
	game.reset_trail()
	game.zone = ""
	game.walk(Vector2.RIGHT, 0.025)
	check(game.state == game.State.EXPLORE and game.zone == "forest" and game.meadow_hint_until > game.clock, "Entering the meadow shows a clue without stopping exploration")
	await capture_frame("meadow-footsteps")
	game.walk(Vector2.ZERO, 0.05, 1.5)
	var target := {}
	for animal: Dictionary in game.wildlife.visible:
		if animal.id not in game.seen and Data.SPECIES.find(animal.id) >= Data.STARTER_COUNT:
			target = animal
			break
	if target.is_empty():
		check(false, "A visible meadow patrol is available for the tutorial")
		return
	game.player = target.point
	game.reset_trail()
	var seen: Array = game.seen.duplicate()
	game.walk(Vector2.ZERO, 0.025)
	check(game.state == game.State.ENCOUNTER and game.enemy.is_empty() and game.seen == seen, "Approaching a visible patrol triggers one event before recording the sighting")
	var position: Vector2 = game.player
	game.walk(Vector2.DOWN, 0.04)
	for key in [KEY_E, KEY_I, KEY_ESCAPE, KEY_1, KEY_6]:
		press(key)
	check(game.state == game.State.ENCOUNTER and game.player == position and not game.walking, "Encounter cue locks movement and field or battle actions")
	game._process(0.14)
	var cue := await capture_frame("encounter-cue")
	check(game.state == game.State.ENCOUNTER and game.view.buttons.is_empty(), "The cue stays on the field without interactive UI")
	game._process(float(game.ENCOUNTER_CUE_TIME) + 0.04)
	await capture_frame("encounter-closing")
	check(game.battle_ink_coverage() > 0.0 and game.battle_ink_coverage() < 1.0, "Ink travels across the field before replacing it")
	game._process(game.timer - game.INK_HOLD_TIME * 0.5)
	var field_covered := await capture_frame("encounter-field-covered")
	game._process(game.timer + 0.001)
	check(game.state == game.State.BATTLE and game.battle_ink_coverage() == 1.0 and game.enemy.get("id") in World.WILD.forest.pets and not game.can_act(), "The covered transition loads exactly one habitat opponent before commands")
	var covered := await capture_frame("encounter-cover")
	game._process(float(game.ENCOUNTER_REVEAL_TIME) + 0.001)
	var revealed := await capture_frame("encounter-open")
	check(game.view.buttons.is_empty(), "The opponent is introduced before drawing battle commands")
	if graphics:
		check(sample_spread(cue) > 0.10 and field_covered.get_data() == covered.get_data() and sample_spread(revealed) > 0.10, "The entire window is pixel-identical across the covered scene switch, between field and arena")
	check(game.capture_hint_pending, "The first recruitable meadow opponent sets up a capture clue")
	game.enemy.hp = 1
	game._process(game.timer + 0.001)
	check(game.can_act(), "Battle input becomes available after the opening")
	check(not game.capture_hint_pending and game.battle_detail.contains("喘气") and game.catch_chance() == 100, "The weak opponent reacts at the guaranteed capture threshold")
	await capture_frame("meadow-capture-clue")
	var foe_id: String = game.enemy.id
	press(KEY_6)
	check(game.state == game.State.BATTLE_CLOSING and game.battle_active() and game.enemy.id == foe_id, "Retreat keeps the arena and its fighters until the ink closes")
	game._process(game.timer * 0.5)
	press(KEY_1)
	press(KEY_I)
	await capture_frame("retreat-closing")
	check(game.state == game.State.BATTLE_CLOSING and not game.can_act() and game.view.buttons.is_empty(), "Leaving the arena locks both commands and field controls")
	game._process(game.timer - game.INK_HOLD_TIME * 0.5)
	var arena_covered := await capture_frame("retreat-arena-covered")
	game._process(game.timer + 0.001)
	var return_covered := await capture_frame("retreat-field-covered")
	check(game.state == game.State.FIELD_RETURN and game.battle_ink_coverage() == 1.0 and game.enemy.is_empty(), "Retreat restores the field behind the full ink impression")
	if graphics:
		check(arena_covered.get_data() == return_covered.get_data(), "The returning field has no visible seam with the arena")
	game._process(game.timer * 0.5)
	await capture_frame("retreat-opening")
	check(game.battle_ink_coverage() > 0.0 and game.battle_ink_coverage() < 1.0, "The ink reveals the return location over time")
	game._process(game.timer + 0.001)
	check(game.state == game.State.EXPLORE and game.player == position, "Retreat restores the encounter position")
	check(not game.unfamiliar_meadow(), "A recorded meadow encounter suppresses the beginner cue on return")

func test_battle_layers() -> void:
	game.begin_battle("spin_raccoon", 4)
	game._process(game.timer + 0.001)
	game._process(game.timer + 0.001)
	var fight := await capture_frame("battle")
	var hp: int = game.enemy.hp
	check(game.state == game.State.BATTLE and game.can_act(), "The overlaid battle still accepts actions")
	if graphics:
		check(sample_spread(fight) > 0.16, "Battle art reaches the window edges")
		click_action("carried")
	else:
		press(KEY_5)
	var party := await capture_frame("battle-party")
	check(game.team_in_battle and game.enemy.hp == hp and game.turn == 0, "Inspecting the party leaves the battle and turn intact")
	if graphics:
		check_same_backdrop(fight, party, "Opening the party leaves the arena under the modal")
	press(KEY_ESCAPE)
	press(KEY_I)
	var bag := await capture_frame("battle-bag")
	check(game.bag_in_battle and game.enemy.hp == hp and game.turn == 0, "The battle bag uses the battle backdrop and resumes the same turn")
	if graphics:
		check_same_backdrop(fight, bag, "Opening the battle bag leaves the arena under the modal")
	press(KEY_ESCAPE)
	check(game.state == game.State.BATTLE and game.can_act(), "Closing the battle sheet restores the commands")

func test_round_change_and_recovery() -> void:
	game.flee()
	game._process(game.timer + 0.001)
	game._process(game.timer + 0.001)
	game.dialogue.reduced_motion = true
	game.begin_battle("tide", 4, 1)
	game._process(game.timer - game.INK_HOLD_TIME * 0.5)
	var field_seal := await capture_frame("reduced-field-seal")
	game._process(game.timer + 0.001)
	var arena_seal := await capture_frame("reduced-arena-seal")
	if graphics:
		check(field_seal.get_data() == arena_seal.get_data(), "Reduced motion also covers every pixel at the switch")
	game._process(game.timer + 0.001)
	game.enemy.hp = 0
	game.defeat_enemy()
	game._process(game.timer + 0.001)
	check(game.state == game.State.BATTLE_CLOSING and game.enemy.id == "tide" and game.trial_round == 1, "The first trial opponent stays on screen during the cover")
	game._process(game.timer + 0.001)
	check(game.state == game.State.BATTLE and game.battle_ink_coverage() == 1.0 and game.enemy.id == "ember" and game.trial_round == 2, "The second opponent replaces the first under the same full impression")
	game._process(game.timer + 0.001)
	for member in game.party:
		member.hp = 0
	game.handle_knockout()
	game._process(game.timer + 0.001)
	check(game.state == game.State.BATTLE_CLOSING and game.location == "forest" and game.active_member().hp == 0, "Knockout keeps the old battlefield and the fallen party during the close")
	game._process(game.timer + 0.001)
	check(game.state == game.State.DEFEAT and game.location == "forest" and game.active_member().hp == 0, "The decision screen keeps the defeated party at the battle site")
	game.activate("defeat_rescue")
	check(game.state == game.State.FIELD_RETURN and game.battle_ink_coverage() == 1.0 and game.room_id == game.Rooms.INN and game.active_member().hp > 0, "The inn and the healed party appear only under the full impression")
	check(game.dialogue.active and not game.dialogue.visible, "The recovery dialogue waits for the returning field")
	game._process(game.timer + 0.001)
	game._process(0.01)
	check(game.state == game.State.EXPLORE and game.dialogue.presenting() and game.dialogue.visible, "The recovery dialogue is readable on arrival")

func run() -> void:
	graphics = DisplayServer.get_name() != "headless"
	DirAccess.make_dir_recursive_absolute("res://.tools")
	DirAccess.make_dir_recursive_absolute("res://output/previews")
	var before_aspect := root.content_scale_aspect
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = save_path
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	game.select_starter(0)
	game.wildlife.rng.seed = 641
	game.add_partner(Data.member("snow_king", 5))
	game.add_partner(Data.member("naiwa", 4))
	game.location = "forest"
	game.chapter = World.Chapter.FOREST
	game.player = Vector2(418, 240)
	game.reset_trail()
	game.note = ""
	await test_field_overlays()
	await test_resize()
	await test_encounter_intro()
	await test_battle_layers()
	await test_round_change_and_recovery()
	game.dialogue.reduced_motion = false
	game.dialogue.clear()
	game.location = "forest"
	game.room_id = ""
	test_party_motion()
	game.free()
	if graphics:
		# Give the audio mixer time to release both streams from the battle-to-field crossfade.
		await process_frame
		await create_timer(0.15).timeout
	check(root.content_scale_aspect == before_aspect, "Leaving RPG restores the shared window layout")
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(save_path + suffix)
	print("TIDEWARD LAYERS: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
