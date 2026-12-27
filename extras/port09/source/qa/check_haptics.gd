extends SceneTree

# All impulses are tested in simulation. Never write the user's settings or
# vibrate a physical controller while running this script.
var game
var checks := 0
var failed := 0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name() != "headless":
		push_error("Run check_haptics.gd with --headless and -- --verify")
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failed += 1
	print("HAPTIC_TEST ", "OK   " if ok else "FAIL ", label)

func tap(button: JoyButton, device := 0):
	var event := InputEventJoypadButton.new()
	event.device = device
	event.button_index = button
	for state in [true, false]:
		event.pressed = state
		game.pad.dispatch(event)

func silent() -> bool:
	var pad = game.pad
	return pad.pulse == 0.0 and pad.tail_time == 0.0 and pad.motors == Vector2.ZERO

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	for i in 8:
		await physics_frame
	var pad = game.pad
	pad.connection(0, true)
	check(not pad.hardware_enabled and not pad._can_send(), "verification hardware lockout")
	game.rumble_strength = 1.0
	pad.sync_beat(false,0)
	var good:Vector2=pad.motors
	check(good.x>0. and good.x>good.y and pad.pulse<.034,"good beat is a short light tap")
	pad.advance(.06)
	pad.sync_beat(true,1)
	var perfect:Vector2=pad.motors
	check(perfect.x>good.x and perfect.y>good.y and pad.pulse<.043,"perfect beat has a distinct accent")
	pad.advance(.06)
	pad.sync_beat(true,80)
	var streak:Vector2=pad.motors
	check(streak.x>perfect.x and streak.x<.8 and streak.y<.35,"long perfect streak accent is bounded")
	pad.contact(1,false,false)
	check(pad.priority>0 and pad.motors!=streak,"even a light contact can interrupt a beat click")
	pad.advance(.072)
	pad.pursuit_pulse(-1)
	var left:Vector2=pad.motors
	var duration:float=pad.pulse
	pad.advance(.1)
	pad.pursuit_pulse(1)
	check(left.y>left.x*2. and pad.motors.x>pad.motors.y*2. and pad.pulse<duration,"trigger cues have distinct bass, treble and length")
	pad.advance(.1)
	check(silent(),"no lingering pulse between 140 BPM taps")
	pad.contact(1, false, false)
	var jab: Vector2 = pad.motors
	check(jab.x > jab.y and pad.pulse < 0.05, "short high-frequency jab")
	pad.advance(0.033)
	check(pad.motors.x < jab.x and pad.motors.x > 0.0, "jab decays")
	pad.advance(0.03)
	check(silent(), "jab released")
	pad.contact(13, false, false)
	check(pad.motors.y > pad.motors.x and pad.pulse > 0.06, "kick has more bass")
	pad.stop_rumble()
	pad.contact(6, false, false)
	pad.advance(0.034)
	check(pad.motors.x > pad.motors.y and pad.motors.y > 0.0, "launcher shifts toward high frequency")
	pad.stop_rumble()
	pad.contact(4, false, true)
	check(pad.motors.y >= 0.94 and pad.motors.y <= 1.0 and pad.pulse > 0.09, "enhanced heavy is bounded")
	pad.advance(0.018)
	var remaining: float = pad.pulse
	pad.contact(4, false, true)
	pad.contact(1, false, false)
	check(pad.pulse == remaining, "group contact cannot retrigger or mask a heavy")
	pad.advance(0.035)
	check(pad.motors.y > pad.motors.x and pad.motors.y < 0.7, "heavy decays into bass")
	pad.advance(.049)
	var bass:Vector2=pad.motors
	pad.sync_beat(true,9)
	pad.pursuit_pulse(-1)
	check(pad.priority==3 and pad.motors==bass,"beat and pursuit preserve a heavy hit through its last tail")
	pad.stop_rumble()
	pad.contact(14, true, false)
	check(pad.motors.y > 0.9, "second kick finishes hard")
	pad.stop_rumble()
	pad.buzz(0.25, 0.84, 0.095)
	check(pad.motors.y > 3.0 * pad.motors.x and is_equal_approx(pad.pulse, 0.095), "low landing")
	pad.stop_rumble()
	game.rumble_strength = 0.4
	pad.contact(1, false, false)
	check(pad.motors.is_equal_approx(jab * 0.4), "both motors respect setting")
	game.rumble_strength = 0.0
	pad.advance(0.016)
	pad.contact(4, false, true)
	pad.buzz(0.89, 0.98, 0.14)
	pad.sync_beat(true,4)
	pad.pursuit_pulse(1)
	check(silent(), "zero stops existing and future hits")
	game.rumble_strength = 0.8
	pad.contact(4, false, true)
	game.menu(true, true)
	check(silent(), "pause clears pending impacts")
	tap(JOY_BUTTON_DPAD_LEFT)
	check(is_equal_approx(game.rumble_strength, 0.6), "pause D-pad left")
	for i in 5:
		tap(JOY_BUTTON_DPAD_LEFT)
	check(game.rumble_strength == 0.0 and silent(), "minimum is off")
	for i in 6:
		tap(JOY_BUTTON_DPAD_RIGHT)
	check(game.rumble_strength == 1.0 and silent(), "maximum has no delayed aftershock")
	game.menu(false)
	pad.contact(1, false, false)
	tap(JOY_BUTTON_LEFT_STICK, 1)
	check(silent() and pad.device == 1, "device change")
	pad.contact(4, false, false)
	pad.connection(1, false)
	check(silent() and not pad.active and game.paused, "unplug")
	pad.connection(0, true)
	game.menu(false)
	pad.contact(4, false, false)
	pad.use_keyboard()
	pad.contact(4, false, false)
	check(silent(), "keyboard takeover")
	tap(JOY_BUTTON_LEFT_STICK)
	pad.contact(4, false, false)
	game.testing = false
	game.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	game.testing = true
	check(game.paused and silent(), "lost focus cancels both stages")
	game.menu(false)
	game.direct("G")
	check(game.move == 1 and silent(), "no vibration during windup")
	for i in 25:
		await physics_frame
		if game.contacts:
			break
	check(game.contacts > 0 and pad.motors.x > pad.motors.y, "real jab contact drives pulse")
	pad.contact(4, false, false)
	pad.shutdown()
	check(silent(), "shutdown")
	print("HAPTIC_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	await preload("res://qa/release_fight.gd").finish(game)
	quit(1 if failed else 0)
