extends SceneTree

const FieldArt = preload("res://scripts/tideward_field_art.gd")
const World = preload("res://scripts/tideward_world.gd")
const View = preload("res://scripts/tideward_view.gd")
const ROWS := [Vector2.RIGHT, Vector2.UP, Vector2.LEFT, Vector2.DOWN,
	Vector2(-1, -1), Vector2(-1, 1), Vector2(1, -1), Vector2(1, 1)]
const KEYS := [[KEY_RIGHT], [KEY_W], [KEY_LEFT], [KEY_S],
	[KEY_A, KEY_W], [KEY_LEFT, KEY_DOWN], [KEY_D, KEY_W], [KEY_RIGHT, KEY_DOWN]]
const ORIGINAL_FIELD_PIXELS := "21f822a2a8396c3da8fefbeb37c56dfcbec25b08887e393aef77457ca80789d0"
const STEP := 1.0 / 30.0
const PAD := 12

class CanopyFrame extends "res://scripts/tideward_fogfir_canopy_visibility.gd":
	var sampled := -1
	func apply(cl: float, pose_id: int, hero: Vector2, origin: Vector2, unit: Vector2, actors: Array) -> void:
		sampled = pose_id
		super.apply(cl, pose_id, hero, origin, unit, actors)

class PierFrame extends "res://scripts/tideward_coast_bridge.gd":
	var front := -1
	func draw_front_pier(hero: Vector2, foot: Vector2, frame: int, camera: Rect2) -> void:
		front = frame
		super.draw_front_pier(hero, foot, frame, camera)

var game: Node
var checks := 0
var failures := 0
var start: Vector2

func check(ok: bool, description: String) -> bool:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)
	return ok

func _initialize() -> void:
	call_deferred("run")

func key_state(code: Key, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)

func stick_state(vector: Vector2) -> void:
	for axis in [JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y]:
		var event := InputEventJoypadMotion.new()
		event.device = PAD
		event.axis = axis
		event.axis_value = vector.x if axis == JOY_AXIS_LEFT_X else vector.y
		Input.parse_input_event(event)
	Input.flush_buffered_events()

func walk_from_start() -> Vector2:
	game.player = start
	game._process(STEP)
	return game.player - start

func open_floor() -> Vector2:
	var layout := World.layout(game.location)
	for y in range(110, 470, 20):
		for x in range(160, 650, 20):
			var p := Vector2(x, y)
			if World.walkable(game.location, p) and ROWS.all(func(d: Vector2) -> bool:
					return game.field_segment_clear(layout, p, p + d.normalized() * 45)):
				return p
	return Vector2.INF

func test_controls() -> bool:
	for row in ROWS.size():
		var direction: Vector2 = ROWS[row].normalized()
		stick_state(Vector2.ZERO)
		for key in KEYS[row]:
			key_state(key, true)
		Input.flush_buffered_events()
		var displacement := walk_from_start()
		check(game.facing.is_equal_approx(direction) and displacement.distance_to(direction * game.WALK_SPEED * STEP) < 0.001, "Keyboard direction and speed, row %d" % row)
		for key in KEYS[row]:
			key_state(key, false)
		Input.flush_buffered_events()
		var position: Vector2 = game.player
		var gait: float = game.gait
		game._process(STEP)
		check(game.player == position and game.gait == gait and not game.walking and game.facing.is_equal_approx(direction), "Stop holds the same heading and stride, row %d" % row)
		check(View.hero_walk_frame(game.facing, gait, false) == row * 4, "Idle column, row %d" % row)
		for i in 4:
			check(View.hero_walk_frame(direction, i * 14.0, true) == row * 4 + (i + 1) % 4, "Walk cadence, row %d beat %d" % [row, i])
		for angle: float in [-22.4, 0.0, 22.4]:
			var stick := direction.rotated(deg_to_rad(angle)) * 0.62
			stick_state(stick)
			displacement = walk_from_start()
			check(game.pad.device == PAD and game.facing.is_equal_approx(direction) and displacement.distance_to(stick * game.WALK_SPEED * STEP) < 0.001,
				"Analog direction, length and angle %.1f degrees at row %d" % [angle, row])
	stick_state(Vector2(0.19, 0.13))
	var prior: Vector2 = game.facing
	check(walk_from_start().is_zero_approx() and game.facing == prior, "Stick dead zone preserves the last heading")
	stick_state(Vector2.ZERO)
	for pressed in [true, false]:
		for button in [JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT]:
			var event := InputEventJoypadButton.new()
			event.device = PAD
			event.button_index = button
			event.pressed = pressed
			Input.parse_input_event(event)
		Input.flush_buffered_events()
		var expected := Vector2(-1, 1).normalized() if pressed else Vector2.ZERO
		check(game.move_input().is_equal_approx(expected), "D-pad diagonal and release return a unit vector or rest")
	game.player = start
	game.walk(Vector2(1, -1), STEP)
	check(absf(game.player.distance_to(start) - game.WALK_SPEED * STEP) < 0.001 and is_equal_approx(game.facing.length(), 1.0), "A full diagonal step has unit speed and facing")
	game.trail.assign([start])
	game.player = start
	check(game.trail_point(11.0).distance_to(start - game.facing * 11.0) < 0.001, "The companion trail extends by its requested distance along a diagonal")
	return true

func test_transitions() -> bool:
	game.location = "village"
	game.chapter = World.Chapter.FOREST
	var gate: Dictionary = World.GATES.to_forest
	game.player = gate.edge - Vector2(gate.dir) * 0.3
	game.reset_trail()
	game.walk((Vector2(gate.dir) + Vector2(gate.dir).orthogonal()).normalized(), STEP)
	check(game.state == game.State.CROSSING and game.facing == gate.dir, "A diagonal approach enters the road facing its actual normal")
	if game.state == game.State.CROSSING:
		game._process(game.CROSSING_TIME + 0.02)
		check(game.location == gate.target and game.state == game.State.EXPLORE and game.facing == gate.dir, "Road arrival keeps its authored heading")
		for pet in game.followers.values():
			check(World.walkable(game.location, pet.point), "Companion arrives on traversable ground")
	game.location = "village"
	game.facing = Vector2(1, -1).normalized()
	game.change_room("general_store")
	for phase in 2:
		game._process(game.timer + 0.002)
	check(game.room_id == "general_store" and game.facing == Vector2.UP, "Interior entry uses its north-facing threshold")
	game.change_room("")
	for phase in 2:
		game._process(game.timer + 0.002)
	check(game.room_id.is_empty() and game.facing == Vector2.DOWN, "Interior exit returns to its south-facing landing")
	return true

func test_pixels_and_masks() -> bool:
	var art: Dictionary = game.view.field_hero_art
	var image: Image = art.texture.get_image()
	var cell := Vector2i(art.cell)
	check(cell == Vector2i(37, 37) and art.anchor == Vector2(19, 34), "The signed field pixel size and original foot anchor are preserved")
	if image.get_size() != Vector2i(148, 296):
		check(false, "The playfield atlas must provide 8 rows of 4 poses")
		return false
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(image.get_region(Rect2i(Vector2i.ZERO, cell * 4)).get_data())
	check(hash.finish().hex_encode() == ORIGINAL_FIELD_PIXELS, "All 16 original field frames retain their exact RGBA pixels")
	var native: Image = load("res://assets/generated/tideward/hero-diagonal-walk.png").get_image()
	check(native.get_size() == Vector2i(1252, 1252), "Diagonal source contains 4 rows and 4 columns of original 313x313 cells")
	check(game.view.canopy._poses.size() == 32 and game.view.relay_gate_canopy._poses.size() == 32, "Both canopy passes prepared all 32 silhouettes")
	for i in range(16, 32):
		@warning_ignore("integer_division")
		var grid := Vector2i(i % 4, i / 4)
		var tile := image.get_region(Rect2i(grid * cell, cell))
		var expected := native.get_region(Rect2i((grid - Vector2i(0, 4)) * 313, Vector2i(313, 313)))
		FieldArt.sample(expected, cell)
		check(tile.get_data() == expected.get_data(), "World pose uses its signed diagonal source cell %d" % i)
		var body := tile.get_used_rect()
		var shape: Dictionary = game.view.coast_bridge.foot_shape(i)
		check(body.has_area() and shape.origin == grid * cell and shape.lowest == body.end.y - 1 and not shape.columns.is_empty(), "Bridge contact uses the opaque sole of pose %d" % i)
		var silhouette := Rect2(Vector2(body.position) - Vector2(art.anchor), Vector2(body.size))
		check(game.view.canopy._poses[i].rect == silhouette and game.view.relay_gate_canopy._poses[i].rect == silhouette, "Both canopy silhouettes match the visible actor, pose %d" % i)
	return true

func check_rendered_pose(frame: int) -> void:
	var art: Dictionary = game.view.field_hero_art
	var sheet: Image = art.texture.get_image()
	var screen := root.get_texture().get_image()
	var cell := Vector2i(art.cell)
	var zoom: float = game.view.actor_scale(game.view.field_camera, false)
	var foot: Vector2 = game.view.project_point(game.player, game.view.field_camera).round()
	var light := FieldArt.light(game.location, game.room_id)
	var best := 0
	var other := 0
	for candidate in 32:
		@warning_ignore("integer_division")
		var tile := Vector2i(candidate % 4, candidate / 4) * cell
		var matches := 0
		for y in cell.y:
			for x in cell.x:
				var texel := sheet.get_pixelv(tile + Vector2i(x, y))
				if texel.a < 0.99:
					continue
				var pixel := Vector2i((foot + (Vector2(x + 0.5, y + 0.5) - Vector2(art.anchor)) * zoom).floor())
				var expected := texel * light
				var actual := screen.get_pixelv(pixel)
				if maxi(absi(actual.r8 - expected.r8), maxi(absi(actual.g8 - expected.g8), absi(actual.b8 - expected.b8))) <= 3:
					matches += 1
		if candidate == frame:
			best = matches
		else:
			other = maxi(other, matches)
	print("HERO WALK GPU frame %d matched %d opaque pixels, nearest other frame %d" % [frame, best, other])
	check(best > 100 and best > other, "The GPU screen matches pose %d (%d opaque pixels, nearest other pose %d)" % [frame, best, other])

func test_render_callbacks() -> bool:
	var probe := CanopyFrame.new()
	probe.prepare_hero(game.view.field_hero_art)
	game.view.canopy = probe
	game.location = "forest"
	game.player = Vector2(396, 314)
	game.reset_trail()
	game.facing = Vector2(-1, -1).normalized()
	game.walking = true
	game.gait = 14.0
	game.view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	check(probe.sampled == 18, "The normal forest view gives the actual upper-left stride to the canopy")
	var relay := CanopyFrame.new()
	relay.prepare_hero(game.view.field_hero_art)
	game.view.relay_gate_canopy = relay
	game.location = "inner_relay"
	game.player = World.approach(World.GATES.to_inner_archive)
	game.reset_trail()
	game.facing = Vector2(-1, 1).normalized()
	game.view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	check(relay.sampled == 20, "The relay road canopy uses the lower-left stopped silhouette")
	var pier := PierFrame.new(game.view)
	game.view.coast_bridge = pier
	game.location = "coast"
	game.player = Vector2(436, 278)
	game.reset_trail()
	for row in range(4, 8):
		game.facing = ROWS[row].normalized()
		game.walking = true
		game.gait = (row - 4) * 14.0
		var expected := row * 4 + (row - 3) % 4
		game.view.coast_bridge.soles_by_frame.clear()
		game.view.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		check(pier.soles_by_frame.has(expected) and pier.front == expected, "The live B01 bridge contact and front pier use the drawn shoe frame %d" % expected)
		check_rendered_pose(expected)
	return true

func run() -> void:
	var path := "user://test-tideward-hero-walk-%d.save" % Time.get_ticks_usec()
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = path
	root.add_child(game)
	current_scene = game
	if not check(is_instance_valid(game.get("view")), "The normal game view initialized"):
		game.free()
		quit(1)
		return
	game.set_process(false)
	game.select_starter(0)
	game.location = "office"
	start = open_floor()
	check(start.is_finite(), "A walkable field has straight and diagonal room for the controls")
	if start.is_finite():
		game.player = start
		game.reset_trail()
		check(test_controls(), "All controls cases completed")
		check(test_transitions(), "All crossings completed")
	if not "--inputs-only" in OS.get_cmdline_user_args():
		check(test_pixels_and_masks(), "All source and mask cases completed")
		if DisplayServer.get_name() != "headless":
			check(await test_render_callbacks(), "All real GPU callbacks completed")
	game.free()
	if DisplayServer.get_name() != "headless":
		await process_frame
		await create_timer(0.15).timeout
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(path + suffix)
	print("TIDEWARD HERO WALK: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
