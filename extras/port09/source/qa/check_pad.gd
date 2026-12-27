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
const TOUCH := JOY_BUTTON_TOUCHPAD
const LAUNCH := -2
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

func desktop_event(button:Key,state:bool):
	var key:=InputEventKey.new()
	key.keycode=button
	key.physical_keycode=button
	key.pressed=state
	send(key)

func axis(index: JoyAxis, value: float):
	var motion := InputEventJoypadMotion.new()
	motion.axis = index
	motion.axis_value = value
	send(motion)

func setup():
	game.reset_round(false)
	await step(8)
	# Existing short combo KO checks use a wounded practice target.
	game.foes[0].hp=4.*game.normal_damage_scale
	game.foes[0].display_hp=game.foes[0].hp

func launch():
	axis(L2,.92)
	axis(L2,.0)

func chord_event(code: int, down: bool):
	if code == -2:
		axis(L2, 0.94 if down else 0.0)
	else:
		button_event(code, down)

func chord(first: int, second: int, kind: int):
	await setup()
	if kind > 1:
		game.foes[0].hp=game.foes[0].max_hp
		game.tech_unlocked=true
	chord_event(first, true)
	await step(1 if kind==1 else 3)
	check(not game.move and not game.jumps and not game.dash and not game.special.kind and not game.shock.active, "first key waits for partner %d/%d" % [first, second])
	chord_event(second, true)
	var entered: bool = game.special.kind==1 if kind==1 else game.tech_kind==kind
	check(entered and not game.shock.active and not game.guarding and not game.jumps and not game.dash, "chord %d/%d -> %d" % [first, second, kind])
	chord_event(first, true)
	chord_event(second, true)
	chord_event(second, false)
	chord_event(second, true)
	check(game.pad.latched.has(kind) and game.pad.waiting.is_empty(), "held chord cannot repeat or leak a single")
	chord_event(second, false)
	chord_event(first, false)
	check(game.pad.latched.is_empty() and game.pad.waiting.is_empty() and not game.pad.pending, "releasing chord rearms cleanly")
	if kind>1:
		var victim=game.tech_target
		for frame in 106:
			if not game.tech_kind:break
			await step()
		check(is_instance_valid(victim) and not game.tech_kind and not victim.bound and victim.hp<victim.max_hp and game.hero.player.active and victim.rig.player.active,"technique lands and releases both rigs")

func link(source: int, button: int, next: int, second_hit := false):
	# React to the actual hit, never to a prompt. Multi-contact attacks can
	# queue the next move during the second hit stop.
	var marker: int = game.Moves.TABLE[source][2]
	if second_hit: marker = 16 if source == 7 else 26
	for i in 64:
		if game.move == source and game.confirmed and game.frame >= marker:
			break
		await step()
	check(game.move == source and game.confirmed and game.frame >= marker and game.cue.is_empty() and not game.shock.active and game.tempo == 1., "move %d confirmed at normal speed, frame %d" % [source, game.frame])
	if button==LAUNCH:launch()
	else:tap(button)
	check(game.queued == next and game.tally == 0, "move %d queued without QTE credit after %s" % [next, game.history])

func rhythm_inputs():
	var real=game.shock
	var probe:=BeatProbe.new()
	game.shock=probe
	check(game.pad.prompt()=="L1/R1","relay prompt is independent of the face-button array")
	tap(L1)
	button_event(R1,true)
	button_event(R1,true)
	button_event(R1,false)
	check(probe.keys==["left","right"] and not game.guarding and game.evade_time<=0.,"only fresh shoulder presses choose relay targets")
	probe.keys.clear()
	for key in [TRI,BOX,CROSS,CIRCLE,TRI,CIRCLE,CROSS,BOX]:
		tap(key)
	check(probe.keys==["J","G","jump","shift","J","shift","jump","G"],"all face notes use raw layout")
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
	check(probe.keys==["B","B","K","K"],"one finisher per trigger pull despite analog jitter")
	probe.beat=5
	probe.keys.clear()
	axis(L2,.88)
	tap(OPTIONS)
	axis(R2,.89)
	tap(CROSS)
	axis(L2,.91)
	axis(R2,.93)
	check(probe.keys==["B"] and not game.special.kind,"held L2 cannot produce shockwave or a fresh launch on resume")
	axis(L2,.0)
	axis(R2,.0)
	axis(R2,.77)
	game.pad.use_keyboard()
	axis(R2,.84)
	check(not game.pad.active and probe.keys==["B","K"],"keyboard takeover blocks residual trigger movement")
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
	check(probe.keys==["B"],"reconnect with a depressed trigger waits for neutral")
	axis(L2,.0)
	axis(L2,.86)
	axis(R2,.97)
	check(probe.keys==["B","B","K"],"independent triggers rearm on release")
	game.shock=real
	axis(L2,.89)
	axis(R2,.91)
	check(not game.move and not game.dash and not game.pad.held.has(-2) and not game.pad.pending and not game.special.kind,"held pursuit triggers do not leak into ordinary attacks")
	axis(L2,.0)
	axis(R2,.0)

func defensive_inputs():
	await setup()
	game.shock.begin(2,game.foes[0])
	check(game.shock.active and not game.move,"music starts a defensive QTE")
	button_event(R1,true)
	check(game.guarding and not game.pad.waiting.has(R1),"QTE guard starts immediately")
	axis(L2,.90)
	await step(6)
	check(game.guarding and not game.special.kind and not game.move and not game.pad.pending,"holding guard plus trigger cannot start AOE")
	axis(L2,0.)
	button_event(R1,false)
	check(not game.guarding and not game.move,"QTE release ends guard without a kick")
	tap(L1)
	check(game.evade_time>0. and not game.move and not game.pad.pending,"QTE L1 evades without a launcher")
	await setup()
	# A missed note swaps shoulders for the duration of the counter. Drive
	# the actual timeout so the retry context and attack clock both exist.
	game.shock.begin(2,game.foes[0])
	for frame in 220:
		if game.shock.retry_beat:break
		await step()
	check(game.shock.retry_beat==1 and game.riposte_target==game.foes[0] and game.riposte_due-game.music_time>game.PARRY_WINDOW,"first note times out before the perfect-response window")
	button_event(R1,true)
	await step(5)
	check(game.evade_time>0. and not game.flight.active and not game.guarding and not game.move and game.pad.waiting.is_empty(),"early riposte R1 dodges without a kick or perfect flight")
	button_event(R1,false)
	button_event(L1,true)
	check(game.reply_guard>0. and game.pad.held.has(L1) and not game.evade_time and not game.move and not game.pad.pending,"early riposte L1 guards instead of dodging")
	button_event(L1,false)
	check(not game.pad.held.has(L1) and game.reply_guard>0.,"released L1 leaves only the short counter guard")
	for action in ["pause","keyboard","disconnect"]:
		await setup()
		# Outside the counter R1 remains the ordinary held guard.
		game.shock.begin(2,game.foes[0])
		button_event(R1,true)
		check(game.guarding and game.pad.guard_held,"guard active before "+action)
		match action:
			"pause":tap(OPTIONS)
			"keyboard":game.pad.use_keyboard()
			"disconnect":game.pad.connection(0,false)
		check(not game.guarding and not game.pad.guard_held,"guard released on "+action)
		button_event(R1,false)
		if action=="disconnect":game.pad.connection(0,true)
		if game.paused:tap(CROSS)
		check(not game.move and not game.pad.pending,"no deferred kick after "+action)

func keyboard_techniques():
	for key in [KEY_SHIFT,KEY_SPACE]:
		await setup()
		desktop_event(key,true)
		desktop_event(key,false)
		check((game.dash>0 if key==KEY_SHIFT else game.jumps>0) and not game.move,"keyboard keeps dodge and jump")
	for pair in [[KEY_J,KEY_SHIFT,2],[KEY_SHIFT,KEY_J,2],[KEY_G,KEY_SPACE,3],[KEY_SPACE,KEY_G,3]]:
		await setup()
		game.tech_unlocked=true
		desktop_event(pair[0],true)
		await step(3)
		desktop_event(pair[1],true)
		desktop_event(pair[0],false)
		desktop_event(pair[1],false)
		check(game.tech_kind==pair[2] and not game.dash and not game.jumps and not game.shock.active,"keyboard technique "+str(pair))

func repeated_attack(button:JoyButton,moves:Array):
	await setup()
	var foe=game.foes[0]
	foe.hp=foe.max_hp
	foe.display_hp=foe.hp
	for i in moves.size():
		tap(button)
		for j in 90:
			if game.history.size()>i and game.confirmed:break
			await step()
		var expected:int=moves[i]
		var ok:bool=game.history.size()==i+1 and game.move==expected and game.confirmed and game.foes[0]==foe and not game.shock.active
		check(ok,"button %s repeated %d times -> %d, history %s"%[button,i+1,expected,game.history])
		if not ok:break

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	game.enemies_attack=false # Isolate input timing from enemy AI. Route and boss suites test live attacks.
	game.skip_intro()
	# Isolate manual attacks and command routes. Automatic entry is exercised by check_shockchain.
	game.auto_music=false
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
	tap(JOY_BUTTON_DPAD_LEFT)
	check(game.locked != origin and not game.move, "D-pad left cycles targets")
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
	await defensive_inputs()
	await repeated_attack(BOX,[1,2,3,1])
	await repeated_attack(TRI,[4,4,4,4])
	await repeated_attack(CROSS,[11,12,11,12,11])
	await repeated_attack(CIRCLE,[14,14,14,14])

	await setup()
	tap(BOX)
	await step(1)
	tap(BOX)
	await step(28)
	check(game.history == ["Press", "Shear"], "early square retained until link opens")
	await setup()
	tap(BOX)
	await step(10)
	tap(CROSS)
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
	await link(4, LAUNCH, 6)
	await link(6, BOX, 7)
	await step(68)
	check(game.kills==1 and not game.tally and game.history==["Hammer","Rise","Aerial"], "heavy launches with L2 into aerial punches "+str(game.history))
	await setup()
	tap(CROSS)
	await link(11, CROSS, 12)
	await link(12, LAUNCH, 6)
	await link(6, TRI, 4)
	await step(64)
	check(game.kills==1 and not game.tally and game.history==["K1","K2","Rise","Reap"], "high kick into uppercut and heavy air punch "+str(game.history))
	await setup()
	tap(CROSS)
	await link(11, CROSS, 12)
	await link(12, BOX, 1)
	await link(1, CIRCLE, 14)
	await step(74)
	check(game.kills > 0 and game.history == ["K1","K2","Press","Finish"], "two light kicks into jab and heavy kick " + str(game.history))
	await setup()
	tap(TRI)
	await link(4, CROSS, 13)
	await link(13, CROSS, 11)
	await step(62)
	check(game.kills > 0 and game.history == ["Hammer","K3","K1"], "triangle into two light kick inputs " + str(game.history))
	await setup()
	launch()
	await link(6, LAUNCH, 9)
	await link(9, BOX, 7)
	await link(7, CROSS, 12, true)
	await step(78)
	check(game.kills > 0 and game.contacts == 5 and game.history.has("K2"), "air chain " + str(game.history))
	await setup()
	launch()
	await link(6, BOX, 7)
	await link(7, TRI, 4, true)
	await step(68)
	check(game.contacts == 4 and game.kills == 1 and not game.tally and game.history == ["Rise", "Aerial", "Reap"], "square juggle and triangle air punch stay in regular combat")
	await setup()
	tap(BOX)
	await link(1, BOX, 2)
	for tick in 42:
		if game.move == 2 and game.confirmed: break
		await step()
	var charged = game.target
	check(charged and charged.execution == 1.0 and game.special.find_victim() == charged, "two normal punches make the target eligible")
	tap(TOUCH)
	check(game.cancelled and not game.shock.active and charged.execution == 1.0 and not game.tally, "a released square followed by touchpad jump-cancels even at full meter")
	await setup()
	axis(L2,.96)
	check(not game.move,"L2 waits for its chord partner")
	axis(L2,0.)
	check(game.move==6,"tap L2 launches on release")
	await step(18)
	check(game.foes[0].air>0.,"L2 connects and lifts a live target")
	axis(R2,.9)
	axis(R2,0.)
	check(game.queued==8 or game.move==8,"airborne R2 delivers a dive")
	await setup()
	axis(L2,.96)
	await step(4)
	check(game.move==6 and not game.special.kind,"held L2 launches after short wait")
	tap(R1)
	axis(L2,.0)
	check(not game.special.kind,"late R1 cannot steal a committed L2")
	for item in [[LAUNCH, R1, 1], [TRI, CIRCLE, 2], [BOX, CROSS, 3]]:
		await chord(item[0], item[1], item[2])
		await chord(item[1], item[0], item[2])
	await keyboard_techniques()
	for item in [[TRI,CIRCLE], [CIRCLE,TRI], [BOX,CROSS], [CROSS,BOX]]:
		await setup()
		game.foes[0].hp = .1
		game.foes[0].stagger = .6
		game.tech_unlocked=false
		game.foes[0].execution = 1.
		button_event(item[0], true)
		tap(item[1])
		button_event(item[0], false)
		await step(5)
		check(not game.shock.active and not game.special.kind and not game.dash and not game.jumps and not game.move and not game.tech_kind and game.special.hint_time > 0, "locked technique gives hint without leaking a single " + str(item))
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
	check(game.guarding and not game.move and not game.special.kind, "held R1 guards and ignores resting L2")
	button_event(R1, false)
	check(not game.guarding and not game.move,"ordinary guard releases without a kick")
	for pair in [[BOX,1],[TRI,4],[CROSS,11],[CIRCLE,14]]:
		await setup()
		button_event(pair[0],true)
		await step(3)
		check(not game.move,"held face waits during combination window")
		await step(3)
		check(game.move==pair[1] and not game.dash and not game.jumps, "face attack %d maps to %d"%pair)
		button_event(pair[0],false)
		check(not game.pad.held.has(pair[0]),"face button releases cleanly")
	await setup()
	axis(R2, 0.07)
	check(game.move == 0, "R2 rests below threshold")
	axis(R2, 0.9)
	check(game.move==4 and not game.special.kind, "R2 drops from neutral")
	axis(R2, 0.0)
	await step(40)
	check(game.contacts>0 and not game.foes[0].down, "R2 connects without requiring a KO")
	await setup()
	tap(JOY_BUTTON_DPAD_RIGHT)
	check(game.move == 15 and game.locked != null, "D-pad right rushes from neutral")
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
	for button in [TOUCH,JOY_BUTTON_BACK]:
		await setup()
		tap(button)
		await step(5)
		check(game.player.position.y>.15 and game.jumps==1,"touchpad and Back each jump")
		tap(CROSS if button==TOUCH else CIRCLE)
		check(game.move==(12 if button==TOUCH else 8),"light and heavy kicks stay distinct in the air")
	await setup()
	tap(L1)
	check(game.dash>0,"L1 dodges")
	await setup()
	axis(JOY_AXIS_LEFT_X,1.)
	await step(18)
	var walking:float=game.flat(game.player.velocity).length()
	check(game.anim=="Walk" and walking>=1.75 and walking<=2.25, "full stick walks at about 2 m/s (%s, %.2f)"%[game.anim,walking])
	button_event(JOY_BUTTON_LEFT_STICK,true)
	await step(18)
	check(game.anim=="Walk" and not game.burst_time and is_equal_approx(game.flat(game.player.velocity).length(),walking),"holding L3 on an empty meter cannot sprint")
	button_event(JOY_BUTTON_LEFT_STICK,false)
	await step(6)
	check(game.anim=="Walk" and is_equal_approx(game.flat(game.player.velocity).length(),walking),"releasing L3 preserves walk speed")
	axis(JOY_AXIS_LEFT_X,0.)
	await step(12)
	check(game.flat(game.player.velocity).length()<.01,"neutral stick stops walking")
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
	var previous_music:bool=game.music_on
	tap(JOY_BUTTON_LEFT_STICK)
	check(game.paused and game.music_on!=previous_music and game.burst_time==0.,"pause L3 toggles only music")
	tap(JOY_BUTTON_LEFT_STICK)
	check(game.music_on==previous_music,"pause L3 restores the previous music state")
	tap(CROSS)
	check(not game.paused and not game.jumps, "cross resumes without jump")
	tap(OPTIONS)
	tap(CIRCLE)
	check(not game.paused and not game.dash, "circle resumes without dodge")
	game.life = 51
	tap(OPTIONS)
	tap(BOX)
	check(not game.paused and game.route == 1 and game.life == game.MAX_LIFE and not game.move, "square restarts current mode")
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
	tap(CROSS)
	await step(31)
	check(game.reactions.visible and game.panels.visible,"opponent and player panels overlap on follow-up")
	await step(64)
	check(not game.reactions.visible and actor.rig.body.layers==1 and game.reactions.view.render_target_update_mode==SubViewport.UPDATE_DISABLED,"restore enemy layer and stop render")
	await setup()
	launch()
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
