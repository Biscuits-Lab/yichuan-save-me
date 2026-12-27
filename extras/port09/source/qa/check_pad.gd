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

func damaged_target()->bool:
	var bot=game.foes[0]
	return game.kills==0 and not bot.down and bot.finishes==0 and bot.hp<bot.max_hp and bot.hp>0.

func drain(bot):
	bot.take(bot.hp,1,"Jab",Vector3.FORWARD)

# Test the real animation and world-space ankle, not just controller axes.
func retreat_walk():
	await setup()
	game.yaw=.72
	game.player.rotation.y=game.yaw
	var forward:Vector3=game.forward()
	var start:Vector3=game.player.position
	axis(JOY_AXIS_LEFT_Y,.74)
	await step(22)
	check(game.anim=="WalkBack" and game.player.basis.z.dot(forward)<-.999 and
		(game.player.position-start).dot(forward)<-.29,"pulling back retreats without turning to camera")
	var hero=game.hero
	var slip:=0.
	var anchors:={}
	var samples:=0
	for i in 80:
		await step()
		var phase:float=hero.player.current_animation_position/hero.player.current_animation_length
		var foot:="foot_l" if phase<.5 else "foot_r"
		if fmod(phase,.5)<.04 or fmod(phase,.5)>.46:
			anchors.clear()
			continue
		var point:Vector3=hero.point(foot)
		if not anchors.has(foot):anchors[foot]=point
		slip=maxf(slip,point.distance_to(anchors[foot]))
		samples+=1
	check(samples>=55 and slip<.012,"planted retreat foot stays fixed (%.2f mm peak in %d samples)"%[slip*1000.,samples])
	check(absf(game.flat(game.player.velocity).length()-.96)<.01 and absf(hero.pace-.6)<.004,
		"back step covers 48 cm at 0.96 m/s")
	axis(JOY_AXIS_LEFT_Y,.61)
	await step(10)
	var fraction:float=game.pad.move_axis().length()
	check(fraction<.8 and game.anim=="WalkBack" and absf(hero.pace-.6*fraction/game.WALK_LIMIT)<.004,
		"partial stick slows footwork with travel")
	axis(JOY_AXIS_LEFT_Y,0.)
	await step(12)
	check(game.anim=="Guard" and is_equal_approx(hero.pace,1.),"neutral stick restores guard and pace")
	await setup()
	tap(JOY_BUTTON_RIGHT_STICK)
	await step(24)
	var target=game.locked
	var initial:float=game.gap(target)
	axis(JOY_AXIS_LEFT_Y,.74)
	await step(32)
	var to_enemy:Vector3=game.flat(target.position-game.player.position).normalized()
	check(game.anim=="WalkBack" and game.locked==target and game.gap(target)>initial+.4 and
		game.player.basis.z.dot(to_enemy)<-.999,"locked back steps keep the opponent in front")
	axis(JOY_AXIS_LEFT_Y,.63)
	axis(JOY_AXIS_LEFT_X,.37)
	await step(24)
	check(game.anim=="WalkBack" and hero._stride_pose.active and hero.pace>.60,
		"locked diagonal retreat adapts the support-foot path")
	axis(JOY_AXIS_LEFT_X,0.)
	axis(JOY_AXIS_LEFT_Y,-.74)
	await step(16)
	check(game.anim=="Walk" and not hero._stride_pose.active,"reversing stick resumes normal gait")
	axis(JOY_AXIS_LEFT_Y,0.)
	await setup()
	game.player.position.z=27.4
	axis(JOY_AXIS_LEFT_Y,.74)
	await step(12)
	check(game.anim=="Guard","no walking in place at arena limits")
	axis(JOY_AXIS_LEFT_Y,0.)
	await setup()

func launch():
	axis(L2,.92)
	axis(L2,.0)

func independent_inputs():
	# Without an empty health bar, neither chord can interrupt an ordinary attack.
	for pair in [[BOX,CROSS,1],[CROSS,BOX,11],[TRI,CIRCLE,4],[CIRCLE,TRI,14]]:
		await setup()
		button_event(pair[0],true)
		check(game.move==pair[2],"face attack starts on press %s"%str(pair))
		tap(pair[1])
		button_event(pair[0],false)
		check(not game.shock.active and not game.tech_kind and game.move==pair[2],"overlapping face buttons cannot start a finisher or throw "+str(pair))
	for first in [true,false]:
		await setup()
		if first:button_event(L1,true)
		axis(L2,.95)
		if not first:button_event(L1,true)
		axis(L2,0.)
		button_event(L1,false)
		check(not game.shock.active,"L1 + L2 in either order cannot start the removed shockwave")
		await step(40)
		check(not game.history.has("震潮"),"no delayed shockwave after release")

func link(source: int, button: int, next: int, second_hit := false):
	# React to the actual hit, never to a prompt. Multi-contact attacks can
	# queue the next move during the second hit stop.
	var marker: int = game.Moves.TABLE[source][2]
	if second_hit: marker = 16 if source == 7 else 26
	for i in 64:
		if game.move == source and game.confirmed and game.frame >= marker:
			break
		await step()
	check(game.move == source and game.confirmed and game.frame >= marker and not game.tech_kind and not game.shock.active and game.tempo == 1., "move %d confirmed at normal speed, frame %d" % [source, game.frame])
	if button==LAUNCH:launch()
	else:tap(button)
	check(game.queued == next and not game.shock.active, "move %d queued for direct follow-up after %s" % [next, game.history])

func deplete_hp(button:JoyButton,elite:bool):
	await setup()
	var victim=game.foes[0]
	if elite:
		victim.promote()
		game.elite=victim
	game.locked=victim
	victim.hp=1.8
	var damage:float=game.Moves.TABLE[1 if button==BOX else 4][3]*game.normal_damage_scale
	var hits:=ceili(victim.hp/damage)
	for i in hits:
		tap(button)
		for tick in 80:
			await step()
			if not game.move and game.contacts>i:break
		check(game.contacts==i+1 and not game.shock.active and not victim.finishes and is_equal_approx(victim.hp,maxf(0.,1.8-damage*(i+1))),"health gates the break %d/%d"%[i+1,hits])
		check((game.special.candidate()==victim)==(i+1==hits),"finisher available only at empty HP")
	check(victim.break_key=="CORE" and game.pad.prompt()=="△+○ / □+×" and game.foes[1].break_key.is_empty(),"individual break prompt")
	game.locked=game.foes[1]
	launch()
	check(not game.shock.active and victim.hp==0. and not victim.finishes,"a different lock cannot use this prompt")

func duet(reverse:=false,frames:=0):
	var first:=CIRCLE if reverse else TRI
	var second:=TRI if reverse else CIRCLE
	button_event(first,true)
	if frames:await step(frames)
	tap(second)
	button_event(first,false)

func missed_kick():
	button_event(BOX,true)
	tap(CROSS)
	button_event(BOX,false)
	check(game.special.qte and game.special.branch==game.special.KICK,"kick chord opens QTE")
	tap(BOX if game.special.key!="□" else TRI)

func break_round(direction:JoyButton):
	await setup()
	var victim=game.foes[0]
	var q=game.shock
	drain(victim)
	game.locked=victim
	tap(OPTIONS)
	axis(R2,.95)
	tap(CROSS)
	axis(R2,.91)
	check(not q.active and not game.move and not victim.finishes and victim.hp==0.,"held trigger cannot cross the pause boundary")
	axis(R2,0.)
	missed_kick()
	var before:int=game.contacts
	await step(18)
	check(q.active and q.clock==18 and q.target==victim and not q.spent and not victim.finishes and game.contacts==before,"kick cannot spend a pip before frame 19")
	await step()
	check(q.spent and victim.finishes==1 and game.contacts==before+1,"missed QTE spends one pip on impact")
	for i in 180:
		if q.beat==q.RELAY or not q.active:break
		await step()
	check(q.active and q.beat==q.RELAY and q.finishing and q.target==victim and victim.finishes==1 and not victim.down and game.kills==0,"kick opens D-pad transfer")
	for v in [.95,.30,.92,.0,.87,.0]:axis(R2,v)
	launch()
	check(q.active and q.beat==q.RELAY and q.finishing and victim.finishes==1 and not victim.down and game.contacts==before+1,"trigger edges cannot remove a second pip")
	var next={JOY_BUTTON_DPAD_LEFT:q.left_target,JOY_BUTTON_DPAD_RIGHT:q.right_target,JOY_BUTTON_DPAD_UP:q.up_target,JOY_BUTTON_DPAD_DOWN:q.down_target}[direction]
	if not is_instance_valid(next):
		check(false,"missing directional target %d"%direction)
		return
	var saved:float=next.hp
	tap(direction)
	check(not q.active and game.locked==next and is_equal_approx(next.hp,saved) and not game.tech_kind and not game.guarding,"D-pad %d commits the indicated lock without a guard, throw or damage"%direction)
	check(not game.trial and not game.route and not game.move and not game.pad.pending and not game.relay_queued,"transfer input cannot also start a trial, arcade, rush or automatic relay")

func skip_relay():
	for input in [BOX,R1,L1]:
		await setup()
		var victim=game.foes[0]
		drain(victim)
		game.locked=victim
		missed_kick()
		for tick in 80:
			if game.shock.beat==game.shock.RELAY:break
			await step()
		check(game.shock.active and game.shock.spent and victim.finishes==1,"launcher offers an optional transfer")
		button_event(input,true)
		var success:bool=(game.move==1 if input==BOX else (game.dash>0 if input==R1 else game.guarding))
		check(success and not game.shock.active and game.locked==victim and not game.tech_kind,"button %d resumes combat directly without changing lock"%input)
		button_event(input,false)

func shoulder_taps():
	# Guard has a single meaning in normal mode. Verify the entire old
	# tap/grab interval, including a short release right next to a live foe.
	for hold_frames in [0,2,9,11,13,24]:
		await setup()
		var victim=game.foes[0]
		tap(JOY_BUTTON_RIGHT_STICK)
		game.foes[1].position=game.player.position+Vector3.LEFT*1.12
		victim.position=game.player.position+Vector3.FORWARD*1.61
		button_event(L1,true)
		await step(hold_frames)
		check(game.guarding and game.pad.guard_held and not game.tech_kind and game.locked==victim,"L1 raises guard for %d frames without grabbing"%hold_frames)
		button_event(L1,false)
		check(not game.guarding and not game.pad.guard_held and not game.tech_kind and not victim.bound,"L1 release drops guard immediately at frame %d"%hold_frames)
		await step(86)
		check(not game.contacts and not game.history.has("ShoulderThrow") and not game.tech_kind and game.hero.player.active and game.foes.all(func(e):return e.rig.player.active and not e.bound and not e.finishes and e.break_key.is_empty()),"no delayed throw on primary or nearer bystander after %d frames"%hold_frames)
	await setup()
	game.locked=game.foes[0]
	game.locked.position=game.player.position+Vector3.FORWARD*2.46
	game.foes[1].position=game.player.position+Vector3.RIGHT*1.3
	tap(L1)
	await step(8)
	check(not game.tech_kind and not game.guarding and not game.contacts and not game.foes[1].bound,"out-of-range lock cannot start a fallback throw on a nearer foe")
	for action in ["pause","disconnect","reset"]:
		await setup()
		button_event(L1,true)
		await step(2)
		match action:
			"pause":tap(OPTIONS)
			"disconnect":game.pad.connection(0,false)
			"reset":game.reset_round(false)
		button_event(L1,false)
		if action=="disconnect":game.pad.connection(0,true)
		if game.paused:tap(CROSS)
		await step(12)
		check(not game.tech_kind and not game.guarding and not game.contacts and not game.pad.held.has(L1),"short L1 cancelled by "+action+" cannot fire on release")

func counter_inputs():
	await setup()
	var bot=game.foes[0]
	bot.position=game.player.position+Vector3.FORWARD*1.5
	bot.wait=0.
	game.enemies_attack=true
	button_event(L1,true)
	for i in 70:
		if game.defense_t>0. or game.life<game.MAX_LIFE:break
		await step()
	game.enemies_attack=false
	button_event(L1,false)
	check(game.defense_t>0. and not game.guarding and game.life==game.MAX_LIFE and not game.tech_kind,"L1 stops an incoming attack")
	await duet()
	check(not game.tech_kind and game.pad.prompt().is_empty(),"blocking alone does not authorize a shoulder throw")
	for reverse in [false,true]:
		await setup()
		var target=game.foes[0]
		drain(target)
		await duet(reverse,8)
		check(game.special.qte and game.special.branch==game.special.THROW,"rolling throw starts QTE")
		tap(BOX if game.special.key!="□" else TRI)
		check(game.tech_kind==2 and game.tech_target==target and target.bound and not game.move and not game.pad.pending,"rolling Triangle + Circle catches the opponent, reverse=%s"%reverse)
		for key in [BOX,TRI,CROSS,CIRCLE,L1,R1,TOUCH,JOY_BUTTON_DPAD_UP]:tap(key)
		launch()
		check(not game.shock.active and not game.route and not game.guarding and not game.dash and not game.move and not game.jumps,"throw owns the controls until landing")
		await step(136)
		check(not game.tech_kind and not target.bound and game.throw_landed and game.contacts==1 and target.hp==target.max_hp and target.finishes==1 and not game.pad.pending,"throw releases controls after consuming one seal")
	for state in ["expired","released","paused","disconnect","wrong_pair"]:
		await setup()
		drain(game.foes[0])
		var first:=BOX if state=="wrong_pair" else TRI
		button_event(first,true)
		match state:
			"expired":await step(11)
			"released":button_event(TRI,false)
			"paused":
				tap(OPTIONS)
				tap(CROSS)
			"disconnect":
				game.pad.connection(0,false)
				game.pad.connection(0,true)
				if game.paused:tap(CROSS)
		tap(TRI if state=="wrong_pair" else CIRCLE)
		button_event(first,false)
		check(not game.special.qte and not game.tech_kind and not game.throw_landed and not game.foes[0].bound,"a stale or incorrect chord cannot throw: "+state)

func defensive_inputs():
	await counter_inputs()
	for action in ["pause","keyboard","disconnect"]:
		await setup()
		button_event(L1,true)
		check(game.guarding and game.pad.guard_held,"guard active before "+action)
		match action:
			"pause":tap(OPTIONS)
			"keyboard":
				desktop_event(KEY_F,true)
				check(not game.pad.active and game.guarding and game.pad.guard_held,"keyboard takes over the held guard")
				desktop_event(KEY_F,false)
				check(not game.guarding and not game.pad.guard_held,"switching devices never leaves a stale guard")
				button_event(L1,false)
			"disconnect":game.pad.connection(0,false)
		check(not game.guarding and not game.pad.guard_held,"guard released on "+action)
		button_event(L1,false)
		if action=="disconnect":game.pad.connection(0,true)
		if game.paused:tap(CROSS)
		check(not game.move and not game.pad.pending,"no deferred kick after "+action)

func keyboard_techniques():
	for key in [KEY_SHIFT,KEY_Z,KEY_SPACE]:
		await setup()
		desktop_event(key,true)
		desktop_event(key,false)
		check((game.jumps==1 if key==KEY_SPACE else game.dash>0) and not game.move and not game.pad.active,"keyboard dodge or jump "+OS.get_keycode_string(key))
	# Only zero-HP targets expose the physical face-pair QTE, in either order.
	const ANSWER:={"□":KEY_G,"△":KEY_J,"×":KEY_K,"○":KEY_M}
	for pair in [[KEY_J,KEY_M,4],[KEY_M,KEY_J,4],[KEY_G,KEY_K,5],[KEY_K,KEY_G,5]]:
		await setup()
		var foe=game.foes[0]
		game.locked=foe
		drain(foe)
		desktop_event(pair[0],true)
		await step(3)
		desktop_event(pair[1],true)
		desktop_event(pair[0],false)
		desktop_event(pair[1],false)
		var q=game.special
		check(q.qte and q.branch==pair[2] and q.target==foe and q.index==0 and not game.move,"keyboard chord starts a fresh QTE "+str(pair))
		for i in 2:
			if not q.qte or not ANSWER.has(q.key):break
			var next:Key=ANSWER[q.key]
			desktop_event(next,true)
			desktop_event(next,false)
			if i==0:check(q.qte and q.index==1,"first keyboard answer advances one cue")
		check(not q.qte and q.lethal and (game.tech_kind==2 if pair[2]==4 else game.shock.active) and not foe.finishes,"two desktop answers commit a finisher before impact")
	await setup()
	tap(BOX)
	check(game.pad.active and game.move==1 and not game.special.qte and not game.shock.active,"pad resumes without replaying a desktop chord")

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

	var clips:Dictionary={
		BOX:["Press","Shear","FistBurst"],TRI:["Hammer","SteelHook","PileDriver"],
		CROSS:["K1","K2","BreakThrust"],CIRCLE:["Finish","TwistHeel","TwinWheel"]}
	check(game.history.slice(0,3)==clips[button],"imported Blender three-hit route "+str(game.history))

func defense_window():
	for direction in [Vector3.LEFT,Vector3.RIGHT,Vector3.FORWARD,Vector3.BACK]:
		await setup()
		var bot=game.foes[0]
		bot.position=game.player.position+direction*1.22
		bot.face_hero()
		game.enemies_attack=true
		button_event(L1,true)
		game.incoming(bot)
		button_event(L1,false)
		game.enemies_attack=false
		check(bot.dazed>=1.39 and bot.attack==0. and not bot.combo and game.life==game.MAX_LIFE,"L1 guard from "+str(direction))
		await step(85)
		check(not bot.dazed and not bot.stagger,"guard stun expires")
	await setup()
	var victim=game.foes[0]
	tap(R1)
	check(game.dodge_buff==2.,"dodge grants an immediate damage window")
	await step(26)
	var before:float=victim.hp
	game.deal(victim,1.,1,"Jab",Vector3.FORWARD,victim.aim())
	check(is_equal_approx(before-victim.hp,1.35),"dodge adds 35 percent damage")
	await step(96)
	before=victim.hp
	game.deal(victim,1.,1,"Jab",Vector3.FORWARD,victim.aim())
	check(not game.dodge_buff and is_equal_approx(before-victim.hp,1.),"two second boost expires")

func run():
	game = load("res://Fight.tscn").instantiate()
	# Keep controller timing independent of passive movement and enemy AI.
	game.enemies_attack=false
	root.add_child(game)
	game.skip_intro()
	check(is_equal_approx(game.normal_damage_scale,.65),"regular hits use 65 percent of base damage")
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
	for button in [BOX,TRI]:
		for elite in [false,true]:await deplete_hp(button,elite)
	for direction in [JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN]:await break_round(direction)
	await skip_relay()
	await shoulder_taps()
	await defensive_inputs()
	await defense_window()
	await repeated_attack(BOX,[1,2,3,1])
	await repeated_attack(TRI,[4,4,4,4])
	await repeated_attack(CROSS,[11,12,13,11,12])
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
	check(not game.shock.active and damaged_target() and game.contacts == 4 and game.history == ["Press","Shear","FistBurst"], "three squares complete four impacts without an execution " + str(game.history))
	await setup()
	tap(TRI)
	await link(4, BOX, 1)
	await link(1, TRI, 4)
	await step(72)
	check(damaged_target() and not game.shock.active and game.history==["Hammer","Press","Hammer"],"heavy-light-heavy stays in normal combat")
	await setup()
	tap(TRI)
	await link(4, LAUNCH, 6)
	await link(6, BOX, 7)
	await step(68)
	check(damaged_target() and not game.shock.active and game.history==["Hammer","Rise","Aerial"], "heavy launches with L2 into aerial punches "+str(game.history))
	await setup()
	tap(CROSS)
	await link(11, CROSS, 12)
	await link(12, LAUNCH, 6)
	await link(6, TRI, 4)
	await step(64)
	check(damaged_target() and not game.shock.active and game.history==["K1","K2","Rise","Reap"], "high kick into uppercut and heavy air punch "+str(game.history))
	await setup()
	tap(CROSS)
	await link(11, CROSS, 12)
	await link(12, BOX, 1)
	await link(1, CIRCLE, 14)
	await step(74)
	check(damaged_target() and game.history == ["K1","K2","Press","Finish"], "two light kicks into jab and heavy kick " + str(game.history))
	await setup()
	tap(TRI)
	await link(4, CROSS, 11)
	await link(11, CROSS, 12)
	await step(62)
	check(damaged_target() and game.history == ["Hammer","SweepFromHammer","K2"], "triangle into two light kick inputs " + str(game.history))
	await setup()
	launch()
	await link(6, BOX, 7)
	await link(7, CROSS, 12, true)
	await step(78)
	check(damaged_target() and game.contacts == 4 and game.history.has("K2"), "air chain " + str(game.history))
	await setup()
	launch()
	await link(6, BOX, 7)
	await link(7, TRI, 4, true)
	await step(68)
	check(game.contacts == 4 and damaged_target() and not game.shock.active and game.history == ["Rise", "Aerial", "Reap"], "square juggle and triangle air punch stay in regular combat")
	await setup()
	tap(BOX)
	await link(1, BOX, 2)
	for tick in 42:
		if game.move == 2 and game.confirmed: break
		await step()
	var charged = game.target
	check(charged and charged.hp<charged.max_hp and charged.hp>0. and not game.shock.active, "two normal punches reduce health")
	tap(TOUCH)
	check(game.cancelled and not game.shock.active and charged.hp<charged.max_hp and charged.hp>0., "a released square followed by touchpad jump-cancels during hit stop")
	await setup()
	axis(L2,.96)
	check(game.move==6,"L2 launches immediately on trigger press")
	axis(L2,0.)
	check(game.move==6,"L2 release does not issue a second launch")
	await step(18)
	check(game.foes[0].air>0.,"L2 connects and lifts a live target")
	axis(R2,.9)
	axis(R2,0.)
	check(game.queued==8 or game.move==8,"airborne R2 delivers a dive")
	await setup()
	axis(L2,.96)
	await step(4)
	check(game.move==6,"held L2 sustains a single launch")
	tap(L1)
	axis(L2,.0)
	check(game.move==6 and not game.shock.active,"late L1 cannot steal a committed L2")
	await independent_inputs()
	await keyboard_techniques()
	await setup()
	game.foes[0].hp = game.foes[0].max_hp * 3.0
	game.direct("M")
	await link(14, TRI, 4, true)
	await step(53)
	check(game.contacts == 3 and game.history == ["Finish","HammerFromWheel"], "triangle links from the wheel kick directly")
	await setup()
	axis(L2, 0.14)
	button_event(L1, true)
	await step(12)
	check(game.guarding and not game.tech_kind and not game.move, "L1 held over 180 ms guards and ignores resting L2")
	button_event(L1, false)
	await step(4)
	check(not game.guarding and not game.move and not game.tech_kind,"ordinary guard releases without a throw")
	for pair in [[BOX,1],[TRI,4],[CROSS,11],[CIRCLE,14]]:
		await setup()
		button_event(pair[0],true)
		check(game.move==pair[1],"face input is immediate")
		await step(6)
		check(game.move==pair[1] and not game.dash and not game.jumps, "face attack %d maps to %d"%pair)
		button_event(pair[0],false)
		check(not game.pad.held.has(pair[0]),"face button releases cleanly")
	await setup()
	axis(R2, 0.07)
	check(game.move == 0, "R2 rests below threshold")
	axis(R2, 0.9)
	check(game.move==4 and game.anim=="GroundBreak", "neutral R2 uses the grounded Blender strike")
	axis(R2, 0.0)
	await step(23)
	check(game.contacts==0, "R2 carries weight until the fists touch the floor")
	await step(1)
	check(game.contacts==1 and game.foes[0].current=="FloorBounce" and not game.shock.active and not game.foes[0].finishes, "neutral R2 bounces on frame 24 without a seal")
	await step(16)
	check(game.contacts>0 and not game.foes[0].down, "R2 connects without requiring a KO")
	await setup()
	tap(JOY_BUTTON_DPAD_RIGHT)
	check(game.move == 15 and game.locked != null, "D-pad right rushes from neutral")
	await step(23)
	check(game.contacts > 0, "knee connects")
	await setup()
	game.offer_relay()
	check(game.relay_t > 0 and not game.shock.active, "relay becomes available in ordinary combat")
	axis(R2, 0.9)
	axis(R2, 0.0)
	check(game.relay_queued, "R2 queues relay")
	await step(24)
	check(game.history.has("Reap") and not game.shock.active, "relay fires without starting a finisher")
	await setup()
	for button in [TOUCH,JOY_BUTTON_BACK]:
		await setup()
		tap(button)
		await step(5)
		check(game.player.position.y>.15 and game.jumps==1,"touchpad and Back each jump")
		tap(CROSS if button==TOUCH else CIRCLE)
		check(game.move==(12 if button==TOUCH else 8),"light and heavy kicks stay distinct in the air")
	await setup()
	tap(R1)
	check(game.dash>0,"R1 dodges")
	await setup()
	axis(JOY_AXIS_LEFT_X,.74)
	await step(18)
	var walking:float=game.flat(game.player.velocity).length()
	check(game.anim=="Walk" and is_equal_approx(walking,game.STROLL_SPEED),"partial stick strolls at 1.26 m/s")
	button_event(JOY_BUTTON_LEFT_STICK,true)
	await step(18)
	check(game.anim=="Walk" and not game.burst_time and is_equal_approx(game.flat(game.player.velocity).length(),walking),"holding L3 cannot force a sprint")
	button_event(JOY_BUTTON_LEFT_STICK,false)
	await step(6)
	check(game.anim=="Walk" and is_equal_approx(game.flat(game.player.velocity).length(),walking),"releasing L3 preserves walk speed")
	axis(JOY_AXIS_LEFT_X,1.)
	await step(18)
	check(game.anim=="Run" and is_equal_approx(game.flat(game.player.velocity).length(),game.RUN_SPEED),"full stick runs without pressing L3")
	axis(JOY_AXIS_LEFT_X,.71)
	await step(10)
	check(game.anim=="Run","moderate stick release does not flicker between walk and run")
	axis(JOY_AXIS_LEFT_X,.58)
	await step(10)
	check(game.anim=="Walk","releasing below the lower threshold returns to a stroll")
	axis(JOY_AXIS_LEFT_X,0.)
	await step(12)
	check(game.flat(game.player.velocity).length()<.01,"neutral stick stops walking")
	await retreat_walk()
	game.foes[0].hp=game.foes[0].max_hp
	game.energy = 100
	tap(JOY_BUTTON_LEFT_STICK)
	check(game.burst_time == 0 and game.energy == 100, "L3 alone does not activate burst")
	button_event(JOY_BUTTON_LEFT_STICK,true)
	tap(JOY_BUTTON_RIGHT_STICK)
	button_event(JOY_BUTTON_LEFT_STICK,false)
	check(game.burst_time > 0 and game.energy == 0 and game.flight.active, "L3 + R3 spends the full meter on time stop")
	var spectator=game.foes[1]
	var frozen:Vector3=spectator.position
	tap(JOY_BUTTON_DPAD_UP)
	check(not game.route and game.flight.taps==1, "D-pad up starts a time-stop combo without changing mode")
	for frame in 180:
		if game.flight.chase_count or not game.flight.active:break
		await step()
	check(game.flight.taps==1 and game.flight.throw_count>0 and game.flight.launch_count>0 and game.flight.chase_count>0,"one time-stop input links the automatic throw, launcher and pursuit")
	check(spectator.position.is_equal_approx(frozen) and not game.shock.active,"uninvolved enemy stays frozen while the combo plays")
	for key in [BOX,CIRCLE,R1,L1]:
		tap(key)
		await step(3)
	check(game.flight.taps==5 and not game.guarding and not game.move and not game.tech_kind,"face and shoulder presses extend time stop without leaking their normal moves")
	game.reset_round(false)
	tap(JOY_BUTTON_DPAD_UP)
	check(game.route == 1 and not game.trial, "D-pad up starts arcade")
	tap(OPTIONS)
	check(game.paused and game.help, "Options opens pad help")
	var attacks:bool=game.enemies_attack
	tap(JOY_BUTTON_RIGHT_STICK)
	check(game.paused and game.enemies_attack!=attacks and not game.locked,"pause R3 toggles aggression without locking")
	tap(JOY_BUTTON_RIGHT_STICK)
	check(game.enemies_attack==attacks,"pause R3 restores aggression")
	var music:bool=game.music_on
	tap(JOY_BUTTON_LEFT_STICK)
	check(game.paused and game.music_on!=music and game.burst_time==0.,"pause L3 toggles only music")
	tap(JOY_BUTTON_LEFT_STICK)
	check(game.music_on==music,"pause L3 restores previous music state")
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
	check(not game.pad.active and game.locked != null and game.trial, "Tab takes over the HUD and locks during the timed challenge")
	await setup()
	tap(BOX)
	await step(9)
	tap(BOX)
	await step(10)
	tap(BOX)
	await step(55)
	check(not game.shock.active and game.contacts == 4 and damaged_target(), "pre-buffered third square resolves both strikes without an execution")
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
	check(game.move==1 and not game.queued,"pausing an immediate jab cannot replay its held press")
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
	quit(1 if failed else 0)
