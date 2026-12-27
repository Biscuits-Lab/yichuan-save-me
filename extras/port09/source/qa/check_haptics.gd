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

func desktop_noise():
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_G
		key.physical_keycode = KEY_G
		key.pressed = pressed
		game.pad.dispatch(key)
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.pressed = pressed
		game.pad.dispatch(mouse)

func intro_haptics():
	var pad = game.pad
	game.music.play()
	pad.connection(0, true)
	pad.advance(1.0 / 60.0)
	check(game.music.playing and not game.intro_active and silent(), "no unattended vibration after choosing a mode")
	pad.connection(0, false)
	check(game.paused and not pad.active and silent(), "disconnect in the arena pauses safely")
	game.menu(false)
	game.music.stop()

func impact_controls():
	# An idle pad remains silent even with the background track looping.
	var pad = game.pad
	game.reset_round(false)
	game.rumble_strength = 1.0
	game.contact_rumble = 1.0
	game.music.play()
	var quiet := true
	for i in 600:
		pad.advance(1.0 / 60.0)
		if not silent(): quiet = false
	check(game.music.playing and game.music.stream.loop and quiet, "idle BGM never pulses the motors")
	pad.contact(4, false, false)
	var heavy: Vector2 = pad.motors
	var total: float = pad.pulse
	pad.advance(0.05)
	var after: Vector2 = pad.motors
	check(after.y > after.x and after.y < heavy.y, "measured normal heavy aftershock")
	game.toggle_music()
	check(not game.music_on and game.music.volume_db <= -79.0 and pad.motors == after, "muting BGM preserves active contact")
	pad.advance(0.12)
	check(silent(), "contact ends normally with BGM muted")
	pad.contact(4, false, false)
	check(pad.motors == heavy and pad.pulse == total, "muted BGM leaves punch strength alone")
	game.menu(true, true)
	check(game.paused and silent(), "pause clears the impact and its tail")
	tap(JOY_BUTTON_LEFT_STICK)
	check(game.music_on and game.music.volume_db == game.MUSIC_DB and silent(), "paused L3 restores BGM independently")
	tap(JOY_BUTTON_DPAD_DOWN)
	check(is_equal_approx(game.contact_rumble, 0.8) and game.rumble_strength == 1.0, "D-pad down changes contact separately")
	tap(JOY_BUTTON_DPAD_LEFT)
	check(is_equal_approx(game.rumble_strength, 0.8) and is_equal_approx(game.contact_rumble, 0.8), "master setting leaves contact unchanged")
	game.menu(false)
	pad.contact(4, false, false)
	check(pad.motors.is_equal_approx(heavy * 0.64) and pad.pulse == total, "both gains scale initial strength without stretching duration")
	pad.advance(0.05)
	check(pad.motors.is_equal_approx(after * 0.64), "both gains apply to the tail")
	game.menu(true, true)
	for i in 6: tap(JOY_BUTTON_DPAD_DOWN)
	game.menu(false)
	pad.contact(4, false, true)
	pad.contact(1, false, false)
	check(game.contact_rumble == 0.0 and silent(), "contact gain zero suppresses both heavy and light attacks")
	pad.buzz(0.5, 0.75, 0.09)
	check(pad.motors.is_equal_approx(Vector2(0.4, 0.6)), "non-contact alerts still follow the master gain")
	pad.advance(0.12)
	pad.pursuit_pulse(-1)
	check(not silent(), "target switching stays available with contact gain off")
	game.menu(true, true)
	for i in 6: tap(JOY_BUTTON_DPAD_UP)
	check(game.contact_rumble == 1.0 and is_equal_approx(game.rumble_strength, 0.8), "contact setting clamps to one independently")
	tap(JOY_BUTTON_DPAD_RIGHT)
	game.menu(false)
	check(silent(), "resume has no queued pulse")
	pad.contact(4, false, false)
	check(pad.motors == heavy, "both gains restored")
	game.music.stop()
	pad.advance(0.01)
	check(pad.motors == heavy, "stream stop cannot interrupt an impact")
	pad.advance(0.18)
	check(silent(), "no delayed buzz after stream stop")

func idle_playback():
	game.reset_round(false)
	game.enemies_attack = false
	game.music.play()
	game.stop = 0.16
	var quiet := true
	for i in 120:
		await physics_frame
		if not silent(): quiet = false
	check(quiet and game.stop == 0.0 and game.music.playing, "live physics and hit-stop recovery produce no background vibration")
	game.music.stop()

func edge(button: JoyButton, pressed: bool):
	var event := InputEventJoypadButton.new()
	event.device = 0
	event.button_index = button
	event.pressed = pressed
	game.pad.dispatch(event)

func defense_feedback():
	game.reset_round(false)
	for i in 8: await physics_frame
	game.command("lock")
	var foe = game.locked
	game.player.position = foe.position + Vector3.BACK * 1.4
	foe.face_hero()
	var pad = game.pad
	edge(JOY_BUTTON_LEFT_SHOULDER, true)
	var ready: Vector2 = pad.motors
	check(game.guarding and game.dash == 0 and not silent(), "L1 guard gives a short acknowledgement")
	game.enemies_attack = true
	game.incoming(foe)
	game.enemies_attack = false
	check(game.life == game.MAX_LIFE and game.defense_t > 0. and pad.motors.y > ready.y and pad.motors.y > pad.motors.x, "successful L1 block gives a heavier impact")
	check(foe.attack == 0. and is_equal_approx(foe.dazed, 1.4) and foe.stagger == foe.dazed, "the blocked attacker is staggered")
	edge(JOY_BUTTON_LEFT_SHOULDER, false)
	for i in 10: await physics_frame
	check(not game.guarding and silent(), "release returns to normal without a lingering guard vibration")
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(game.dash > 0 and not game.guarding and game.dodge_buff == game.DODGE_TIME, "R1 starts a dodge and attack buff")
	game.menu(true, true)
	check(silent(), "pause clears active defensive feedback")
	game.menu(false)

func special_feedback(launch: bool):
	game.reset_round(false)
	for i in 8: await physics_frame
	game.command("lock")
	var foe = game.locked
	foe.take(foe.hp, 1, "Jab", Vector3.FORWARD)
	check(foe.break_key == "CORE", "depleting HP exposes a core")
	var first := JOY_BUTTON_X if launch else JOY_BUTTON_Y
	var second := JOY_BUTTON_A if launch else JOY_BUTTON_B
	var label := "launch" if launch else "shoulder throw"
	edge(first, true)
	await physics_frame
	edge(second, true)
	edge(first, false)
	edge(second, false)
	var q = game.special
	check(q.qte and q.index == 0 and game.contacts == 0 and not silent(), label + " opening chord acknowledges input immediately")
	var first_key: String = q.key
	for i in 2:
		for frame in 9: await physics_frame
		check(q.qte and q.index == i and silent(), label + " waiting for step %d has no idle rumble" % (i+1))
		if not q.qte: return
		tap(q.FACES.find_key(q.key))
		check(q.flash > 0. and not silent() and game.contacts == 0, label + " confirm key %d pulses before contact" % (i+1))
		if i == 0: check(q.key != first_key and q.left == q.WINDOW, label + " next cue is distinct and timer refills")
	var active: bool = game.shock.active if launch else (game.tech_kind == 2)
	check(active and game.contacts == 0, label + " chord starts before impact")
	if not active: return
	for i in 150:
		await physics_frame
		if game.contacts: break
	var pad = game.pad
	check(game.contacts == 1 and foe.down and foe.finishes == foe.SEALS and game.kills == 1 and foe.break_key.is_empty() and pad.motors.y > .85 and pad.pulse > .1 and pad.pulse < .14001, label + " impact produces one bounded heavy rumble")
	game.menu(true, true)
	game.menu(false)
	check(silent(), label + " pause cancels the feedback tail")

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	intro_haptics()
	game.skip_intro()
	game.enemies_attack = false
	for i in 8:
		await physics_frame
	var pad = game.pad
	pad.connection(0, true)
	check(not pad.hardware_enabled and not pad._can_send(), "verification hardware lockout")
	game.rumble_strength = 1.0
	game.contact_rumble = 1.0
	pad.pursuit_pulse(-1)
	pad.contact(1, false, false)
	check(pad.priority > 0 and pad.motors.x > .8, "contact overrides target-selection feedback")
	pad.advance(.072)
	pad.pursuit_pulse(-1)
	var left:Vector2=pad.motors
	var duration:float=pad.pulse
	pad.advance(.1)
	pad.pursuit_pulse(1)
	check(left.y>left.x*2. and pad.motors.x>pad.motors.y*2. and pad.pulse<duration,"left and right pursuit cues have distinct bass, treble and length")
	pad.advance(.1)
	check(silent(),"no lingering target-selection pulse")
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
	pad.pursuit_pulse(-1)
	check(pad.priority==3 and pad.motors==bass,"target switching preserves a heavy hit through its last tail")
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
	var impact: Vector2 = pad.motors
	desktop_noise()
	check(pad.device == 0 and pad.active and not silent() and pad.motors == impact, "non-controller events sent directly to pad.dispatch leave the contact intact")
	pad.stop_rumble()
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
	await defense_feedback()
	for launch in [true, false]: await special_feedback(launch)
	impact_controls()
	await idle_playback()
	pad.contact(4, false, false)
	pad.shutdown()
	check(silent(), "shutdown")
	# Fixed-FPS simulation can outrun the dummy audio driver. Allow the
	# driver to release its Ogg voices before checking for resource leaks.
	for i in 12:
		OS.delay_msec(10)
		await process_frame
	print("HAPTIC_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	quit(1 if failed else 0)
