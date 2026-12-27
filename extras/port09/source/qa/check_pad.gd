extends SceneTree

# Feed Godot's input router, including releases, without a physical controller.
const BOX := JOY_BUTTON_X
const TRI := JOY_BUTTON_Y
const CROSS := JOY_BUTTON_A
const CIRCLE := JOY_BUTTON_B
const L1 := JOY_BUTTON_LEFT_SHOULDER
const R1 := JOY_BUTTON_RIGHT_SHOULDER
const L2 := JOY_AXIS_TRIGGER_LEFT
const R2 := JOY_AXIS_TRIGGER_RIGHT
const OPTIONS := JOY_BUTTON_START
var game
var checks := 0
var failed := 0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name() != "headless":
		push_error("Run check_pad.gd with --headless and -- --verify")
		quit(2)
		return
	run.call_deferred()

func step(n := 1):
	for i in n:
		await physics_frame

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failed += 1
	print("PAD_TEST ", "OK   " if ok else "FAIL ", label)

func send(event: InputEvent):
	event.device = 0
	game.testing = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	game.testing = true

func tap(button: JoyButton):
	for state in [true, false]:
		var key := InputEventJoypadButton.new()
		key.button_index = button
		key.pressed = state
		key.pressure = 1.0 if state else 0.0
		send(key)

func axis(index: JoyAxis, value: float):
	var motion := InputEventJoypadMotion.new()
	motion.axis = index
	motion.axis_value = value
	send(motion)

func setup():
	game.reset_round(false)
	await step(8)

func beat(tag: String, button: JoyButton, symbol: String):
	for i in 64:
		if game.cue == tag and game.cue_age >= 0.40 * game.cue_span:
			break
		await step()
	var prev: int = game.tally
	check(game.cue == tag and game.pad.prompt() == symbol, "%s -> %s, got %s %s" % [tag, symbol, game.cue, game.pad.prompt()])
	tap(button)
	check(game.tally == prev + 1, "%s accepted at %s" % [tag, game.history])

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	await step(12)
	tap(JOY_BUTTON_RIGHT_STICK)
	var origin = game.locked
	check(game.pad.active and origin != null, "R3 selects and switches HUD")
	axis(JOY_AXIS_RIGHT_X, 0.94)
	await step(2)
	var other = game.locked
	check(other != null and other != origin, "right flick cycles")
	for v in [0.89, 0.97, 0.82]:
		axis(JOY_AXIS_RIGHT_X, v)
		await step(8)
	check(game.locked == other, "held right stick cannot skip targets")
	axis(JOY_AXIS_RIGHT_X, 0.0)
	await step(16)
	axis(JOY_AXIS_RIGHT_X, -0.96)
	await step(2)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	check(game.locked == origin, "recenter then flick left")
	tap(JOY_BUTTON_DPAD_RIGHT)
	check(game.locked == other, "D-pad right")
	tap(JOY_BUTTON_DPAD_LEFT)
	check(game.locked == origin, "D-pad left")
	tap(JOY_BUTTON_RIGHT_STICK)
	check(game.locked == null, "R3 releases")
	var yaw_before: float = game.yaw
	axis(JOY_AXIS_RIGHT_X, 0.80)
	await step(5)
	axis(JOY_AXIS_RIGHT_X, 0.0)
	check(absf(game.yaw - yaw_before) > 0.04, "unlocked right stick turns camera")
	axis(JOY_AXIS_LEFT_X, 0.06)
	check(game.pad.move_axis().is_zero_approx(), "left stick center dead zone")
	axis(JOY_AXIS_LEFT_X, 0.68)
	var travel: Vector2 = game.pad.move_axis()
	check(travel.x > 0.25 and travel.x < 1.0 and absf(travel.y) < 0.01, "analog movement " + str(travel))
	axis(JOY_AXIS_LEFT_Y, -1.0)
	var diagonal: Vector2 = game.pad.move_axis()
	check(diagonal.y < -0.5 and diagonal.length() <= 1.001, "diagonal movement clamped")
	axis(JOY_AXIS_LEFT_X, 0.0)
	axis(JOY_AXIS_LEFT_Y, 0.0)

	await setup()
	tap(BOX)
	await step(1)
	tap(BOX)
	await step(28)
	check(game.history == ["Press", "Shear"], "early square retained until link opens")
	await setup()
	tap(BOX)
	await step(10)
	tap(TRI)
	await step(37)
	check(game.contacts == 2 and game.history.has("K2FromJab"), "kick during punch impact links")
	await setup()
	tap(BOX)
	await step(17)
	tap(BOX)
	await beat("RUSH", BOX, "□")
	await beat("BODY  1/2", BOX, "□")
	await beat("CRUSH  2/2", TRI, "△")
	await step(70)
	check(game.pair_score == 2 and game.kills == 1 and game.history.has("Shear"), "square chain to double finisher " + str(game.history))
	await setup()
	tap(TRI)
	await beat("HIGH KICK", TRI, "△")
	await beat("DRIVE", TRI, "△")
	await beat("CYCLONE", TRI, "△")
	await step(74)
	check(game.kills > 0 and game.history == ["K1","K2","K3","Finish"], "triangle chain " + str(game.history))
	await setup()
	tap(R1)
	await beat("BREAK", TRI, "△")
	await beat("CYCLONE", TRI, "△")
	await step(62)
	check(game.kills > 0 and game.history == ["Hammer","K3","Finish"], "R1 into double kick " + str(game.history))
	await setup()
	tap(L1)
	await beat("CHASE", L1, "L1")
	await beat("AIR RUSH", BOX, "□")
	await beat("SPIKE", TRI, "△")
	await step(78)
	check(game.kills > 0 and game.contacts == 5 and game.history.has("Dive"), "air chain " + str(game.history))
	for item in [[BOX, 2], [TRI, 13], [R1, 14], [L1, 12]]:
		await setup()
		axis(L2, 0.96)
		tap(item[0])
		check(game.pad.modified and game.move == item[1], "L2 modifier -> %d, got %d" % [item[1], game.move])
		axis(L2, 0.0)
		check(not game.pad.modified, "L2 release")
	await setup()
	axis(R2, 0.07)
	check(game.move == 0, "R2 rests below threshold")
	axis(R2, 0.9)
	check(game.move == 15 and game.locked != null, "R2 rush from neutral")
	axis(R2, 0.0)
	await step(23)
	check(game.contacts > 0, "knee connects")
	await setup()
	game.offer_relay()
	check(game.cue == "RELAY" and game.pad.prompt() == "R2", "relay hint")
	axis(R2, 0.9)
	axis(R2, 0.0)
	check(game.relay_queued, "R2 queues relay")
	await step(24)
	check(game.history.has("Reap"), "relay fires")
	await setup()
	tap(CROSS)
	await step(5)
	check(game.player.position.y > 0.15 and game.jumps == 1, "cross jumps")
	await setup()
	tap(CIRCLE)
	check(game.dash > 0, "circle dodges")
	await setup()
	game.energy = 100
	tap(JOY_BUTTON_LEFT_STICK)
	check(game.burst_time > 0 and game.energy == 0, "L3 activates burst")
	tap(JOY_BUTTON_DPAD_UP)
	check(game.route == 1 and not game.trial, "D-pad up starts arcade")
	tap(OPTIONS)
	check(game.paused and game.help, "Options opens pad help")
	tap(CROSS)
	check(not game.paused and not game.jumps, "cross resumes without jump")
	tap(OPTIONS)
	tap(CIRCLE)
	check(not game.paused and not game.dash, "circle resumes without dodge")
	game.life = 51
	tap(OPTIONS)
	tap(BOX)
	check(not game.paused and game.route == 1 and game.life == 100 and not game.move, "square restarts current mode")
	tap(OPTIONS)
	tap(TRI)
	check(not game.paused and game.route == 0 and not game.trial and not game.move, "triangle returns to practice")
	tap(JOY_BUTTON_DPAD_DOWN)
	check(game.trial and game.time_left > 44.0, "D-pad down starts time attack")
	for state in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_TAB
		key.physical_keycode = KEY_TAB
		key.pressed = state
		send(key)
	check(not game.pad.active and game.locked != null, "keyboard restores keyboard HUD and locks")
	await setup()
	tap(BOX)
	await step(9)
	tap(BOX)
	await step(10)
	tap(BOX)
	await step(41)
	check(game.pair!=null and game.tally==0, "pre-buffered third square enters pair without a free timing bonus")
	await setup()
	tap(R1)
	await step(34)
	var actor=game.reactions.actor
	check(game.reactions.visible and actor!=null and (actor.rig.body.layers&4)==4 and game.reactions.view.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"isolate struck opponent in live view")
	var previous_eye:Transform3D=game.reactions.eye.transform
	await step(4)
	check(not game.reactions.eye.transform.is_equal_approx(previous_eye),"reaction camera follows the hit")
	tap(TRI)
	await step(31)
	check(game.reactions.visible and game.panels.visible,"opponent and player panels overlap on follow-up")
	await step(64)
	check(not game.reactions.visible and actor.rig.body.layers==1 and game.reactions.view.render_target_update_mode==SubViewport.UPDATE_DISABLED,"restore enemy layer and stop render")
	await setup()
	tap(L1)
	await step(17)
	check(game.reactions.visible,"launch cut-in")
	game.reset_round(false)
	check(not game.reactions.visible and game.reactions.actor==null,"reset releases subject before despawn")
	await step(9)
	axis(L2,.92)
	tap(TRI)
	await beat("CYCLONE",TRI,"△")
	axis(L2,.0)
	await step(57)
	check(game.history.has("Finish"),"held L2 respects QTE symbol")
	await setup()
	tap(BOX)
	await step(1)
	tap(BOX)
	tap(OPTIONS)
	tap(CROSS)
	await step(50)
	check(game.history==["Press"],"pause discards buffered inputs")
	axis(JOY_AXIS_LEFT_X,.85)
	game.pad.connection(0,false)
	check(game.paused and game.pad.move_axis()==Vector2.ZERO and not game.pad.active,"disconnect pauses and neutralizes movement")
	game.pad.connection(0,true)
	tap(CROSS)
	check(not game.paused and game.pad.active,"reconnect and resume")
	await preload("res://qa/release_fight.gd").finish(game)
	print("PAD_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	quit(1 if failed else 0)
