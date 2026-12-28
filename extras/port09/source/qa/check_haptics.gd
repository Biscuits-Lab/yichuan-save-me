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

# Exercise the entire MP3 envelope at render-independent 60 Hz, without a
# real-time sleep. Only the audio clock and the controller need advancing.
func whole_track():
	var pad = game.pad
	var levels: Array = pad.music_levels
	check(levels.size() == 777 and is_equal_approx(game.music.stream.bpm, 60.0 / game.BEAT_SEC), "MP3 tempo and 777 half-beat samples match")
	if levels.size() != 777: return
	var expected: Array[int] = []
	for slot in levels.size():
		var sample: Array = levels[slot]
		if maxi(sample[0], sample[1]) >= (16 if slot % 2 == 0 else 144):
			expected.append(slot)
	var observed: Array[int] = []
	var max_lag := 0.0
	var valid := true
	var span: float = game.music.stream.get_length()
	check(ceili((span - game.DOWNBEAT) * 2.0 / game.BEAT_SEC) == levels.size(), "playback duration stays aligned with the beat map")
	game.loop_base += span
	game.music_time = game.loop_base
	for i in floori(span * 60.0):
		var idle := silent()
		game.advance_music(1.0 / 60.0)
		pad.advance(1.0 / 60.0)
		if idle and not silent():
			var age: float = game.music_time - game.loop_base - game.DOWNBEAT
			var slot: int = roundi(2.0 * age / game.BEAT_SEC)
			observed.append(slot)
			max_lag = maxf(max_lag, absf(age - slot * 0.5 * game.BEAT_SEC))
			valid = valid and pad.priority == pad.MUSIC_PRIORITY and pad.pulse <= 0.10
			valid = valid and pad.motors.x > 0.0 and pad.motors.y > 0.0 and pad.motors.x <= 1.0 and pad.motors.y <= 1.0
	check(observed == expected and observed.size() == 493, "all 373 beats and 120 selected upbeats fire exactly once")
	check(max_lag <= 1.0 / 60.0 + 0.00001 and valid, "bounded pulses with at most one tick of lag (%.2f ms)" % (1000.0 * max_lag))
	check(silent(), "track ends in silence without a double accent")
	game.loop_base += span
	game.music_time = game.loop_base + game.DOWNBEAT + 0.001
	pad.advance(1.0 / 60.0)
	check(pad.music_slot == 0 and not silent(), "loop reanchors to the first beat")
	pad.advance(0.12)
	check(silent(), "unchanged playback cursor cannot repeat an accent")

func place_beat(slot: int, late := 0.001, elapsed := -1.0):
	game.music_time = game.loop_base + game.DOWNBEAT + slot * game.BEAT_SEC * 0.5 + late
	game.pad.advance(game.BEAT_SEC * 0.5 if elapsed < 0.0 else elapsed)

func music_haptics():
	var pad = game.pad
	game.reset_round(false)
	game.rumble_strength = 1.0
	game.music_rumble = 1.0
	game.music.play()
	whole_track()
	place_beat(4)
	var kick: Vector2 = pad.motors
	var duration: float = pad.pulse
	check(kick.y > 0.60 and kick.y > kick.x and duration > 0.08, "kick drives a strong low-frequency pulse")
	pad.advance(0.04)
	check(pad.motors.y > 0 and pad.motors.y < kick.y and pad.motors.x < kick.x, "music attack decays to a lighter tail")
	place_beat(5)
	check(not silent() and pad.motors.y < kick.y and pad.pulse < duration, "syncopation is lighter and shorter")
	place_beat(7)
	check(silent(), "quiet upbeat is left empty")
	place_beat(8)
	check(pad.motors.x > 2.0 * pad.motors.y, "percussion transient favors the fast motor")
	pad.sync_beat(true, 3)
	check(pad.priority == 0 and pad.motors.x > 0.75, "PERFECT immediately overrides the soundtrack")
	pad.contact(4, false, false)
	var heavy: Vector2 = pad.motors
	place_beat(10, 0.001, 0.01)
	check(pad.priority > 0 and pad.motors == heavy, "music cannot interrupt the heavy strike")
	game.toggle_music()
	check(pad.motors == heavy, "muting music preserves the current hit")
	game.toggle_music()
	pad.advance(0.15)
	check(silent(), "skipped music is not replayed after a heavy hit")
	place_beat(12)
	pad.contact(1, false, false)
	check(pad.priority > 0 and pad.motors.x > 0.8, "ordinary jab can also interrupt music")
	place_beat(14, 0.10)
	check(silent(), "a late frame never replays missed vibrations")
	place_beat(18)
	check(not silent(), "fresh beat resumes after a frame gap")
	game.toggle_music()
	check(silent(), "muting immediately clears the music tail")
	place_beat(20)
	game.toggle_music()
	pad.advance(0.01)
	check(silent(), "unmute does not replay a beat consumed while muted")
	place_beat(22)
	game.menu(true, true)
	check(game.paused and silent(), "pause cancels music immediately")
	tap(JOY_BUTTON_DPAD_DOWN)
	check(is_equal_approx(game.music_rumble, 0.8) and game.rumble_strength == 1.0, "D-pad down changes music separately")
	for i in 5: tap(JOY_BUTTON_DPAD_DOWN)
	game.menu(false)
	place_beat(24)
	check(game.music_rumble == 0.0 and silent(), "music-only setting can disable the beat")
	pad.contact(4, false, false)
	check(pad.motors == heavy, "music-only setting does not weaken punches")
	game.menu(true, true)
	for i in 6: tap(JOY_BUTTON_DPAD_UP)
	tap(JOY_BUTTON_DPAD_LEFT)
	check(game.music_rumble == 1.0 and is_equal_approx(game.rumble_strength, 0.8), "music ceiling and master volume are independent")
	game.menu(false)
	pad.advance(0.01)
	check(silent(), "resume has no queued pulse")
	game.music_rumble = 0.5
	game.loop_base += game.music.stream.get_length()
	place_beat(4)
	check(pad.motors.is_equal_approx(kick * 0.4), "soundtrack obeys both music and master gain")
	game.rumble_strength = 0.0
	place_beat(8)
	check(silent(), "master off suppresses soundtrack vibrations")
	game.rumble_strength = 1.0
	game.music_rumble = 1.0
	place_beat(10)
	var before_mouse: Vector2 = pad.motors
	desktop_noise()
	check(not silent() and pad.active and pad.device == 0 and before_mouse == pad.motors, "desktop input cannot cancel the music transient")
	place_beat(12)
	check(not silent() and pad.priority == pad.MUSIC_PRIORITY, "music vibration continues on the same controller")
	tap(JOY_BUTTON_LEFT_STICK)
	place_beat(14)
	pad.connection(0, false)
	check(game.paused and silent(), "disconnect stops both music motors")
	pad.connection(0, true)
	game.menu(false)
	place_beat(16)
	check(not silent(), "music follows the reconnected controller")
	game.end = 1
	place_beat(18)
	check(silent(), "no unattended vibration at results")
	game.end = 0
	place_beat(20)
	game.music.stop()
	pad.advance(0.01)
	check(silent(), "stopped stream cannot drive the controller")

func music_tempo():
	# Use real game ticks to check the order of audio and motor updates.
	game.music.play()
	game.loop_base += game.music.stream.get_length()
	game.music_time = game.loop_base + game.DOWNBEAT + 2.0 * game.BEAT_SEC - 0.04
	game.stop = 0.16
	for i in 3: await physics_frame
	check(game.stop > 0.0 and game.pad.music_slot == 4 and not silent(), "hit stop does not slow the beat")
	game.stop = 0.0
	game.window("G", "test", 2.0)
	var start: float = game.music_time
	var ticks := roundi(game.BEAT_SEC * 60.0)
	for i in ticks: await physics_frame
	check(game.tempo < 1.0 and game.pad.music_slot == 6 and not silent(), "music continues through real slow-motion ticks")
	check(is_equal_approx(game.music_time - start, ticks / 60.0) and game.cue_age < game.BEAT_SEC * 0.8, "judgement and rumble use wall time, animation uses scaled time")
	game.cue = ""
	game.music.stop()
	game.pad.stop_rumble()

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	intro_haptics()
	# Isolate manual attacks and command routes. Automatic entry is exercised by check_shockchain.
	game.auto_music=false
	game.auto_burst=false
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
	check(perfect.x>.74 and perfect.x>2.*good.x and perfect.y>good.y and pad.pulse<.06,"perfect beat has a distinct accent")
	pad.advance(.06)
	pad.sync_beat(true,80)
	var streak:Vector2=pad.motors
	check(streak.x>perfect.x and streak.x<=.96 and streak.y<=.51,"long perfect streak accent is bounded")
	pad.contact(1,false,false)
	check(pad.priority>0 and pad.motors!=streak,"even a light contact can interrupt a beat click")
	pad.advance(.072)
	pad.pursuit_pulse(-1)
	var left:Vector2=pad.motors
	var duration:float=pad.pulse
	pad.advance(.1)
	pad.pursuit_pulse(1)
	check(left.y>left.x*2. and pad.motors.x>pad.motors.y*2. and pad.pulse<duration,"left and right pursuit cues have distinct bass, treble and length")
	pad.advance(.1)
	check(silent(),"no lingering pulse between beat taps")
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
	var impact: Vector2 = pad.motors
	desktop_noise()
	check(pad.device == 0 and pad.active and not silent() and pad.motors == impact, "keyboard and mouse cannot take control or interrupt contact")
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
	music_haptics()
	await music_tempo()
	pad.contact(4, false, false)
	pad.shutdown()
	check(silent(), "shutdown")
	# Fixed-FPS simulation can outrun the dummy audio driver. Allow the
	# driver to release its MP3 voices before checking for resource leaks.
	for i in 12:
		OS.delay_msec(10)
		await process_frame
	print("HAPTIC_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	quit(1 if failed else 0)
