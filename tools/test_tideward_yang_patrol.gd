extends SceneTree

const World = preload("res://scripts/tideward_world.gd")
const Layout = preload("res://scripts/tideward_map_layout.gd")
const Scene = preload("res://scenes/tideward.tscn")

var failures := 0
var count := 0

func check(ok: bool, label: String) -> void:
	count += 1
	if not ok:
		failures += 1
		push_error(label)

func _initialize() -> void:
	call_deferred("run")

func run() -> void:
	var game = Scene.instantiate()
	var save_path := "user://yang-test-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()]
	game.save_path = save_path
	root.add_child(game)
	game.set_process(false)
	game.select_starter(0)
	var gate: Dictionary = World.GATES["to_office"]
	game.player = World.approach(gate)
	check(game.start_crossing("to_office", gate.edge), "Enter the office from the village")
	for i in range(4):
		check(game.is_boundary_crossing() and int(game.crossing.boundary_phase) == i, "Door phase %d" % i)
		game._process(game.timer + 0.001)
	check(game.state == game.State.EXPLORE and game.location == "office", "Office and patrol are active after the reveal")
	var patrol = game.yang_patrol
	var layout := World.layout("office")
	var home: Vector2 = patrol.home
	var observer := home + Vector2(-83, 0)
	game.player = observer
	game.reset_trail()
	var stops: Array[int] = []
	var poses := {}
	var speech := []
	var last_line := ""
	var last_spoken := -100.0
	var valid_motion := true
	var readable := true
	var last_foot := home
	for i in 1050:
		var walking_before: bool = patrol.walking
		game._process(1.0 / 30.0)
		var foot: Vector2 = patrol.foot
		valid_motion = valid_motion and layout.segment_clear(last_foot, foot) and last_foot.distance_to(foot) <= 1.01
		valid_motion = valid_motion and game.field_points().yang.pos == foot
		poses[patrol.action_frame()] = true
		if walking_before and not patrol.walking:
			stops.append(patrol.stop)
			valid_motion = valid_motion and foot.is_equal_approx(home + Vector2(patrol.STOPS[patrol.stop]))
		if not patrol.line.is_empty() and last_line != patrol.line:
			readable = readable and float(i) / 30.0 - last_spoken >= patrol.BUBBLE_INTERVAL - 0.04 and not patrol.walking
			last_spoken = float(i) / 30.0
			speech.append(patrol.line)
		last_line = patrol.line
		last_foot = foot
	check(valid_motion and stops.slice(0, 6) == [1, 2, 0, 1, 2, 0], "Two closed patrol loops follow the walkable aisle")
	check(poses.size() == 7 and -1 in poses, "Neutral, three working poses and three walking poses played")
	check(readable and speech.size() >= 3 and speech[0] != speech[1], "Short distinct remarks are spaced out at the stops")
	check(game.scene_points("office", "").yang.pos == patrol.foot and World.points("office").yang.pos == home, "Runtime feet and immutable authored position")
	for i in 600:
		if patrol.walking and patrol.foot.distance_to(home) >= 35:
			break
		game._process(1.0 / 30.0)
	var talking_foot: Vector2 = patrol.foot
	var target: int = patrol.stop
	check(game.field_segment_clear(layout, home + Vector2(-9, 0), home + Vector2(9, 0)), "The vacated home position is walkable")
	check(not game.field_segment_clear(layout, talking_foot - Vector2(10, 0), talking_foot + Vector2(10, 0)), "The player and following party collide with the actual feet")
	game.player = talking_foot - Vector2(14, 0)
	for i in 15:
		game._process(1.0 / 30.0)
	check(game.interaction() == "yang" and patrol.foot == talking_foot and patrol.action_frame() == -1, "Yang waits in reach and faces the player")
	game.interact()
	check(game.dialogue.presenting() and game.note_speaker == "yang" and patrol.line.is_empty(), "The ordinary review interaction supersedes ambient text")
	for i in 75:
		game._process(1.0 / 30.0)
	check(patrol.foot == talking_foot, "Yang stays put for the conversation")
	game.dialogue.finish()
	game.player = observer
	game.open_menu(game.State.PAUSE)
	game._process(0.1)
	check(patrol.foot == talking_foot, "Opening a menu pauses the route")
	game.close_menu()
	game._process(1.0 / 30.0)
	check(patrol.foot != talking_foot and patrol.stop == target, "The interrupted leg resumes when the player leaves")
	for stage in 3:
		patrol.reset()
		for i in 33:
			patrol.advance(1.0 / 30, home + Vector2(-240, 0), layout, stage > 0, stage == 2)
		check(patrol.line.is_empty(), "Distant remarks stay silent")
		patrol.reset()
		for i in 33:
			patrol.advance(1.0 / 30, observer, layout, stage > 0, stage == 2)
		check(patrol.line == [patrol.UNSIGNED, patrol.SIGNED, patrol.RELEASED][stage][0], "Review progress selects the right remarks")
	patrol.reset(home)
	check(patrol.foot.distance_to(home) >= Layout.ACTOR_RADIUS, "Resuming at the original desk cannot trap the player")
	var tex: Image = game.view.YANG_ACTIONS.texture.get_image()
	check(tex.get_size() == Vector2i(180,34), "The six actual action frames load")
	for i in 6:
		var frame := tex.get_region(Rect2i(i * 30, 0, 30, 34))
		var rect := frame.get_used_rect()
		check(rect.position.y == 1 and rect.end.y == 33 and frame.get_pixel(0,0).a == 0, "Equal sole baseline and transparent cell " + str(i))
	game.queue_free()
	await process_frame
	for file in [save_path, save_path + ".bak"]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	print("YANG PATROL: %d checks, %d failures" % [count, failures])
	quit(1 if failures else 0)
