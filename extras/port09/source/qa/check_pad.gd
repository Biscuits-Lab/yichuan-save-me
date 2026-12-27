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

# Capture the exact edges delivered by Godot before the combat state consumes them.
# The live games and their moving targets are covered in check_shockchain.gd.
class BeatProbe:
	var beat:=10
	var active:=true
	var keys:Array=[]
	func handle(key:String)->bool:
		keys.append(key)
		return true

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

func button_event(button: JoyButton, state: bool):
	var key := InputEventJoypadButton.new()
	key.button_index = button
	key.pressed = state
	key.pressure = 1.0 if state else 0.0
	send(key)

func tap(button: JoyButton):
	button_event(button, true)
	button_event(button, false)

func axis(index: JoyAxis, value: float):
	var motion := InputEventJoypadMotion.new()
	motion.axis = index
	motion.axis_value = value
	send(motion)

func setup():
	game.reset_round(false)
	await step(8)

func chord_event(code: int, down: bool):
	if code == -2:
		axis(L2, 0.94 if down else 0.0)
	else:
		button_event(code, down)

func chord(first: int, second: int, kind: int):
	await setup()
	if kind > 1:
		game.foes[0].execution = 1.0
	chord_event(first, true)
	await step(1)
	check(not game.move and not game.jumps and not game.dash and not game.special.kind and not game.shock.active, "first key waits for partner %d/%d" % [first, second])
	chord_event(second, true)
	var entered: bool = game.special.kind == 1 and not game.shock.active if kind == 1 else game.shock.active and game.shock.kind == kind
	check(entered and not game.jumps and not game.dash and not game.pad.sprint, "chord %d/%d -> %d" % [first, second, kind])
	if kind > 1:
		check(game.shock.target == game.foes[0], "finisher acquired the full-meter target at full health")
	chord_event(first, true)
	chord_event(second, true)
	chord_event(second, false)
	chord_event(second, true)
	check(game.pad.latched.has(kind) and game.pad.waiting.is_empty(), "held chord cannot repeat or leak a single")
	chord_event(second, false)
	chord_event(first, false)
	check(game.pad.latched.is_empty() and game.pad.waiting.is_empty() and not game.pad.pending, "releasing chord rearms cleanly")

func link(source: int, button: JoyButton, next: int, second_hit := false):
	# React to the actual hit, never to a prompt. Multi-contact attacks can
	# queue the next move during the second hit stop.
	var marker: int = game.Moves.TABLE[source][2]
	if second_hit: marker = 16 if source == 7 else 26
	for i in 64:
		if game.move == source and game.confirmed and game.frame >= marker:
			break
		await step()
	check(game.move == source and game.confirmed and game.frame >= marker and game.cue.is_empty() and not game.shock.active and game.tempo == 1., "move %d confirmed at normal speed, frame %d" % [source, game.frame])
	tap(button)
	check(game.queued == next and game.tally == 0, "move %d queued without QTE credit after %s" % [next, game.history])

func rhythm_inputs():
	var real=game.shock
	var probe:=BeatProbe.new()
	game.shock=probe
	check(game.pad.prompt()=="L2/R2","relay prompt is independent of the face-button array")
	for key in [TRI,BOX,CROSS,CIRCLE,L1,TRI,CIRCLE,CROSS,BOX,R1]:
		tap(key)
	check(probe.keys==["J","G","jump","shift","B","J","shift","jump","G","K"],"both rolls and both shoulders use raw layout")
	probe.keys.clear()
	button_event(BOX,true)
	button_event(BOX,true)
	button_event(CROSS,true)
	button_event(CROSS,false)
	button_event(BOX,false)
	for i in 3:tap(BOX)
	check(probe.keys==["G","jump","G","G","G"] and not game.pad.pending and game.pad.waiting.is_empty(),"overlapping presses and repeated notes need distinct edges")
	probe.keys.clear()
	for trigger in [L2,R2]:
		for pressure in [.15,.31,.37,.66,.99,.29,.83,.20,.49,.12,.49,.0]:
			axis(trigger,pressure)
	check(probe.keys==["left","left","right","right"],"one pursuit per trigger pull despite analog jitter")
	probe.keys.clear()
	axis(L2,.88)
	tap(R1)
	tap(OPTIONS)
	axis(R2,.89)
	tap(CROSS)
	axis(L2,.91)
	axis(R2,.93)
	check(probe.keys==["left","K"] and not game.special.kind,"held L2 cannot produce shockwave or a fresh pursuit on resume")
	axis(L2,.0)
	axis(R2,.0)
	axis(R2,.77)
	game.pad.use_keyboard()
	axis(R2,.84)
	check(not game.pad.active and probe.keys==["left","K","right"],"keyboard takeover blocks residual trigger movement")
	axis(R2,.0)
	tap(BOX)
	probe.keys.clear()
	axis(L2,.66)
	game.pad.connection(0,false)
	check(game.paused and not game.pad.active and game.pad.trigger_locks.is_empty(),"unplug releases both trigger edges")
	game.pad.connection(0,true)
	axis(L2,.76)
	tap(CROSS)
	axis(L2,.91)
	check(probe.keys==["left"],"reconnect with a depressed trigger waits for neutral")
	axis(L2,.0)
	axis(L2,.86)
	axis(R2,.97)
	check(probe.keys==["left","left","right"],"independent triggers rearm on release")
	game.shock=real
	axis(L2,.89)
	axis(R2,.91)
	check(not game.move and not game.dash and not game.pad.sprint and not game.pad.held.has(-2) and not game.pad.pending and not game.special.kind,"held pursuit triggers do not leak into ordinary attacks")
	axis(L2,.0)
	axis(R2,.0)

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	game.enemies_attack=false # Isolate input timing from enemy AI. Route and boss suites test live attacks.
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
	rhythm_inputs()

	await setup()
	tap(BOX)
	await step(1)
	tap(BOX)
	await step(28)
	check(game.history == ["Press", "Shear"], "early square retained until link opens")
	await setup()
	tap(BOX)
	await step(10)
	tap(R1)
	await step(37)
	check(game.contacts == 2 and game.history.has("K2FromJab"), "kick during punch impact links")
	await setup()
	tap(BOX)
	await link(1, BOX, 2)
	await link(2, BOX, 3)
	await step(76)
	check(game.tally == 0 and game.kills == 1 and game.contacts == 4 and game.history == ["Press","Shear","A3"], "three squares complete four impacts without an execution " + str(game.history))
	await setup()
	tap(TRI)
	await link(4, BOX, 1)
	await link(1, TRI, 4)
	await step(72)
	check(game.kills==1 and game.tally==0 and game.history==["Hammer","Press","Hammer"],"face-only heavy-light-heavy confirm through full meter")
	await setup()
	tap(TRI)
	await link(4, TRI, 6)
	await link(6, BOX, 7)
	await step(68)
	check(game.kills==1 and not game.tally and game.history==["Hammer","Rise","Aerial"], "double heavy launches into aerial punches "+str(game.history))
	await setup()
	tap(R1)
	await link(11, R1, 12)
	await link(12, BOX, 6)
	await link(6, TRI, 8)
	await step(64)
	check(game.kills==1 and not game.tally and game.history==["K1","K2","Rise","Dive"], "high kick into uppercut and dive "+str(game.history))
	await setup()
	tap(R1)
	await link(11, R1, 12)
	await link(12, R1, 13)
	await link(13, R1, 14)
	await step(74)
	check(game.kills > 0 and game.history == ["K1","K2","K3","Finish"], "R1 chain " + str(game.history))
	await setup()
	tap(TRI)
	await link(4, R1, 13)
	await link(13, R1, 14)
	await step(62)
	check(game.kills > 0 and game.history == ["Hammer","K3","Finish"], "triangle into double kick " + str(game.history))
	await setup()
	tap(L1)
	await link(6, L1, 9)
	await link(9, BOX, 7)
	await link(7, R1, 8, true)
	await step(78)
	check(game.kills > 0 and game.contacts == 5 and game.history.has("Dive"), "air chain " + str(game.history))
	await setup()
	tap(L1)
	await link(6, BOX, 7)
	await link(7, TRI, 8, true)
	await step(68)
	check(game.contacts == 4 and game.kills == 1 and not game.tally and game.history == ["Rise", "Aerial", "Dive"], "square juggle and triangle dive stay in regular combat")
	await setup()
	tap(BOX)
	await link(1, BOX, 2)
	for tick in 42:
		if game.move == 2 and game.confirmed: break
		await step()
	var charged = game.target
	check(charged and charged.execution == 1.0 and game.special.find_victim() == charged, "two normal punches make the target eligible")
	tap(CROSS)
	check(game.cancelled and not game.shock.active and charged.execution == 1.0 and not game.tally, "a released square followed by cross jump-cancels even at full meter")
	for item in [[BOX, 1], [TRI, 4], [L1, 6]]:
		await setup()
		axis(L2, 0.96)
		tap(item[0])
		check(game.move == item[1], "L2 alone does not remap %d, got %d" % [item[1], game.move])
		axis(L2, 0.0)
	for item in [[-2, R1, 1], [TRI, CIRCLE, 2], [BOX, CROSS, 3]]:
		await chord(item[0], item[1], item[2])
		await chord(item[1], item[0], item[2])
	for item in [[TRI,CIRCLE], [CIRCLE,TRI], [BOX,CROSS], [CROSS,BOX]]:
		await setup()
		game.foes[0].hp = .1
		game.foes[0].stagger = .6
		game.foes[0].execution = .99
		button_event(item[0], true)
		tap(item[1])
		button_event(item[0], false)
		await step(5)
		check(not game.shock.active and not game.special.kind and not game.dash and not game.jumps and not game.move and game.special.hint_time > 0, "ineligible chord suppressed at 99% despite stagger and low HP " + str(item))
	await setup()
	game.foes[0].hp = game.foes[0].max_hp * 3.0
	game.direct("M")
	await link(14, TRI, 4, true)
	await step(53)
	check(game.contacts == 3 and game.history == ["Finish","Hammer"], "triangle links from the wheel kick directly")
	await setup()
	axis(L2, 0.14)
	button_event(R1, true)
	await step(4)
	check(game.move == 11 and not game.special.kind, "held R1 resolves and ignores resting L2")
	axis(L2, 0.94)
	check(not game.special.kind, "late L2 cannot steal committed R1")
	axis(L2, 0.0)
	button_event(R1, false)
	for button in [CROSS, CIRCLE]:
		await setup()
		button_event(button, true)
		await step(3)
		check(game.jumps == 1 if button == CROSS else game.dash > 0, "held jump/dodge within two ticks")
		button_event(button, false)
		check(not game.pad.sprint, "circle release clears sprint")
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
	check(game.relay_t > 0 and not game.cue and not game.shock.active, "relay becomes available without a QTE")
	axis(R2, 0.9)
	axis(R2, 0.0)
	check(game.relay_queued, "R2 queues relay")
	await step(24)
	check(game.history.has("Reap") and game.tally == 0, "relay fires without QTE credit")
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
	tap(JOY_BUTTON_RIGHT_STICK)
	check(game.paused and game.enemies_attack,"paused R3 enables enemy attacks")
	tap(JOY_BUTTON_RIGHT_STICK)
	check(game.paused and not game.enemies_attack,"paused R3 restores passive mode")
	var previous_beat_audio:bool=game.beat_audio
	tap(JOY_BUTTON_LEFT_STICK)
	check(game.paused and game.beat_audio!=previous_beat_audio and game.burst_time==0.,"pause L3 toggles only the beat cue")
	tap(JOY_BUTTON_LEFT_STICK)
	check(game.beat_audio==previous_beat_audio,"pause L3 restores the previous beat cue state")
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
	await step(55)
	check(not game.shock.active and game.tally == 0 and game.contacts == 4 and game.kills == 1, "pre-buffered third square resolves both strikes without an execution")
	await setup()
	tap(TRI)
	await step(34)
	var actor=game.reactions.actor
	check(game.reactions.visible and actor!=null and (actor.rig.body.layers&4)==4 and game.reactions.view.render_target_update_mode==SubViewport.UPDATE_ALWAYS,"isolate struck opponent in live view")
	var previous_eye:Transform3D=game.reactions.eye.transform
	await step(4)
	check(not game.reactions.eye.transform.is_equal_approx(previous_eye),"reaction camera follows the hit")
	tap(R1)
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
	button_event(BOX,true)
	tap(OPTIONS)
	button_event(BOX,false)
	tap(CROSS)
	await step(6)
	check(not game.move and game.pad.waiting.is_empty(),"pause cancels unresolved chord")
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
	print("PAD_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	await preload("res://qa/release_fight.gd").finish(game)
	quit(1 if failed else 0)
