extends SceneTree

const Capture = preload("res://scripts/tideward_capture.gd")
const Save = preload("res://scripts/tideward_save.gd")
const GameScene = preload("res://scenes/tideward.tscn")

var failures := 0
var checks := 0
var game: Node
var save_path := "user://capture-feedback-%d.save" % OS.get_process_id()

class CueLog extends Node:
	var sounds: Array[String] = []
	func sfx(sound: String) -> void:
		sounds.append(sound)

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		push_error(label)
		failures += 1

func finish_step() -> void:
	game._process(game.timer)

func settle() -> void:
	for i in 18:
		if game.timer <= 0.0:
			return
		finish_step()
	check(false, "Battle settles")

func test_cues() -> void:
	var audio := CueLog.new()
	for reduced: bool in [false, true]:
		var sequence := Capture.new(reduced)
		audio.sounds.clear()
		for i in 180:
			sequence.advance(1.0 / 60.0, audio)
		var expected := ["capture_throw", "capture_shut"] if reduced else [
			"capture_throw", "capture_pull", "capture_shut", "capture_land", "capture_rock", "capture_rock",
		]
		check(audio.sounds == expected, "Each physical beat sounds exactly once")
	var from := Vector2(90, 400)
	var to := Vector2(710, 270)
	check(Capture.flight(from, to, 0.0) == from and Capture.flight(from, to, 1.0) == to
		and Capture.flight(from, to, 0.5).y < to.y, "The ball clears the ground and hits its target")
	audio.free()

func run() -> void:
	test_cues()
	game = GameScene.instantiate()
	game.save_path = save_path
	root.add_child(game)
	game.set_process(false)
	game.select_starter(0)
	game.location = "forest"
	game.begin_battle("moss", 3)
	settle()
	var balls: int = game.bag.ball
	var members: int = game.party.size()
	var target: Dictionary = game.enemy.duplicate()
	var probe := RandomNumberGenerator.new()
	for candidate in 100:
		probe.seed = candidate
		if probe.randi_range(1, 100) > game.catch_chance():
			game.rng.seed = candidate
			break

	game.handle_key(KEY_3)
	game.handle_key(KEY_3)
	game.handle_key(KEY_6)
	game.handle_key(KEY_I)
	check(game.capture_sequence != null and game.state == game.State.BATTLE and game.bag.ball == balls - 1,
		"A throw locks the commands and spends one ball")
	game._process(Capture.LAND + 0.01)
	check(game.party.size() == members and game.enemy == target and game.turn == 0
		and game.capture_sequence.result == Capture.Result.PENDING, "The shake comes before the catch roll")
	finish_step()
	check(game.capture_sequence.result == Capture.Result.ESCAPED and game.turn == 0 and not game.can_act(),
		"The breakout has time to finish before the opponent acts")
	finish_step()
	check(game.capture_sequence == null and game.turn == 1 and game.anim_side == 1,
		"The escaped opponent resumes its own attack exactly once")
	settle()
	check(game.can_act() and game.enemy.id == target.id and game.party.size() == members,
		"An escaped target remains available on the next turn")

	game.dialogue.reduced_motion = true
	game.enemy.hp = 1
	game.activate("recruit")
	check(game.timer < 1.0 and game.capture_sequence.reduced_motion, "Reduced motion shortens the throw")
	finish_step()
	check(game.capture_sequence.result == Capture.Result.CAUGHT and game.party.size() == members + 1
		and game.bag.ball == balls - 2 and game.enemy.hp == 1, "A retry seals the living pet and adds it once")
	game.activate("recruit")
	finish_step()
	check(game.state == game.State.BATTLE_CLOSING and game.capture_sequence.result == Capture.Result.CAUGHT,
		"The ball stays closed throughout the battle wipe")
	finish_step()
	check(game.state == game.State.FIELD_RETURN and game.capture_sequence == null, "Field return clears the ball")
	settle()
	check(Save.read(save_path).party.size() == members + 1, "The captured pet persists on return to the field")
	game.begin_battle("moss", 3)
	settle()
	game.bag.ball = 0
	game.handle_key(KEY_3)
	check(game.can_act() and game.capture_sequence == null, "An empty bag never starts a visual throw")
	game.bag.ball = 1
	game.enemy.hp = 1
	game.activate("recruit")
	finish_step()
	game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(Save.read(save_path).party.size() == members + 2 and game.state == game.State.FIELD_RETURN,
		"Closing the game while the latch is lit saves the captured pet once")
	game.free()
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(save_path + suffix)
	print("TIDEWARD CAPTURE: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
