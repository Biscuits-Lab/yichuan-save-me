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
	func free_note()->bool:return false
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
	# Put the first bar in range of an ordinary combo, with both finishes intact.
	game.foes[0].hp=4.*game.normal_damage_scale
	game.foes[0].display_hp=game.foes[0].hp

func depleted_target()->bool:
	var bot=game.foes[0]
	return game.kills==0 and not bot.down and bot.finishes==0 and is_equal_approx(bot.hp,.05) and bot.execution==1.

# Test the real animation and world-space ankle, not just controller axes.
func retreat_walk():
	await setup()
	game.yaw=.72
	game.player.rotation.y=game.yaw
	var forward:Vector3=game.forward()
	var start:Vector3=game.player.position
	axis(JOY_AXIS_LEFT_Y,1.)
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
	check(fraction<.8 and game.anim=="WalkBack" and absf(hero.pace-.6*fraction)<.004,
		"partial stick slows footwork with travel")
	axis(JOY_AXIS_LEFT_Y,0.)
	await step(12)
	check(game.anim=="Guard" and is_equal_approx(hero.pace,1.),"neutral stick restores guard and pace")
	await setup()
	tap(JOY_BUTTON_RIGHT_STICK)
	await step(24)
	var target=game.locked
	var initial:float=game.gap(target)
	axis(JOY_AXIS_LEFT_Y,1.)
	await step(32)
	var to_enemy:Vector3=game.flat(target.position-game.player.position).normalized()
	check(game.anim=="WalkBack" and game.locked==target and game.gap(target)>initial+.4 and
		game.player.basis.z.dot(to_enemy)<-.999,"locked back steps keep the opponent in front")
	axis(JOY_AXIS_LEFT_X,.65)
	await step(24)
	check(game.anim=="WalkBack" and hero._stride_pose.active and hero.pace>.60,
		"locked diagonal retreat adapts the support-foot path")
	axis(JOY_AXIS_LEFT_X,0.)
	axis(JOY_AXIS_LEFT_Y,-1.)
	await step(16)
	check(game.anim=="Walk" and not hero._stride_pose.active,"reversing stick resumes normal gait")
	axis(JOY_AXIS_LEFT_Y,0.)
	await setup()
	game.player.position.z=27.4
	axis(JOY_AXIS_LEFT_Y,1.)
	await step(12)
	check(game.anim=="Guard","no walking in place at arena limits")
	axis(JOY_AXIS_LEFT_Y,0.)
	await setup()

func launch():
	axis(L2,.92)
	axis(L2,.0)

func chord(first: int, second: int, kind: int):
	await setup()
	game.foes[0].hp=game.foes[0].max_hp
	check(not game.kills and game.foes[0].execution==0.,"music chord starts against an untouched opponent")
	button_event(first, true)
	await step(3)
	check(not game.move and not game.jumps and not game.dash and not game.tech_kind and not game.shock.active, "first key waits for partner %d/%d" % [first, second])
	button_event(second, true)
	var entered:bool=game.shock.active and game.shock.kind==kind and game.shock.target==game.foes[0]
	check(entered and not game.tech_kind and not game.guarding and not game.jumps and not game.dash and not game.move, "chord %d/%d -> %d" % [first, second, kind])
	button_event(first, true)
	button_event(second, true)
	button_event(second, false)
	button_event(second, true)
	check(game.pad.latched.has(kind) and game.pad.waiting.is_empty(), "held chord cannot repeat or leak a single")
	button_event(second, false)
	button_event(first, false)
	check(game.pad.latched.is_empty() and game.pad.waiting.is_empty() and not game.pad.pending, "releasing chord rearms cleanly")
	var q=game.shock
	for frame in 90:
		if q.beat==1 or not q.active:break
		await step()
	check(q.active and q.kind==kind and q.target==game.foes[0] and q.beat==1 and not q.queued_tap and not q.wrong and not game.tally and not game.contacts and not game.tech_kind,"music chord reaches the first note without a throw, sweep or buffered tap")

func independent_shoulders():
	# Both orders must leave the launcher intact, even for same-frame inputs.
	for guard_first in [false,true]:
		await setup()
		if guard_first:button_event(R1,true)
		axis(L2,.94)
		if not guard_first:button_event(R1,true)
		check(game.move==6 and game.pad.waiting.is_empty() and game.pad.latched.is_empty(),"L2 + R1 has no chord window in either order")
		button_event(R1,false)
		axis(L2,0.)
		await step(25)
		check(game.contacts==1 and game.history==["Rise"] and not game.shock.active and not game.tech_kind and not game.guarding,"overlapping L2 and R1 only launch the target once")

func chord_range():
	# Position one visible enemy across the range boundary. A full posture
	# bar and the legacy technique unlock must not bypass range or sight.
	for pair in [[BOX,CROSS,3],[CIRCLE,TRI,2]]:
		await setup()
		var victim=game.foes[0]
		victim.execution=1.
		victim.position=game.player.position+Vector3.FORWARD*3.26
		check(game.can_see(victim) and game.gap(victim)>3.25,"visible test target just outside music reach")
		button_event(pair[0],true)
		tap(pair[1])
		button_event(pair[0],false)
		check(not game.shock.active and not game.tech_kind and not game.move and victim.execution==1.,"neither chord reaches 3.26 m or spends posture")
		var wall:=StaticBody3D.new()
		var collision:=CollisionShape3D.new()
		collision.shape=BoxShape3D.new()
		collision.shape.size=Vector3(1.5,2.5,.15)
		wall.add_child(collision)
		wall.position=game.player.position+Vector3(0,1.1,-1.45)
		game.add_child(wall)
		await step(2)
		victim.position=game.player.position+Vector3.FORWARD*2.8
		check(not game.can_see(victim),"temporary wall blocks line of sight")
		button_event(pair[0],true)
		tap(pair[1])
		button_event(pair[0],false)
		check(not game.shock.active and not game.tech_kind and not game.move and victim.execution==1.,"occluded target cannot be selected by a chord")
		wall.queue_free()
		await step(2)
		victim.execution=0.
		victim.position=game.player.position+Vector3.FORWARD*3.25
		button_event(pair[0],true)
		tap(pair[1])
		button_event(pair[0],false)
		check(game.shock.active and game.shock.kind==pair[2] and game.shock.target==victim and not game.tech_kind,"the same chord enters at 3.25 m with a clear sightline and no posture")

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

func paired_finishers():
	await setup()
	var victim=game.foes[0]
	game.shock.begin(2,victim)
	game.shock.parry()
	for key in [BOX,TRI,CROSS,CIRCLE]:tap(key)
	check(game.shock.beat==game.shock.RELAY and game.shock.target==victim and not victim.finishes and not game.shock.finishing and not game.tally,"a face button cannot select a finisher or transfer after a parry")
	axis(R2,.88)
	for i in 120:
		await step()
		if game.shock.beat==game.shock.RELAY:break
	check(game.shock.beat==game.shock.RELAY and game.shock.target==victim and victim.finishes==1 and
		not victim.down and victim.hp==victim.max_hp and game.kills==0,"first R2 finisher refreshes the enemy and keeps the choice open")
	axis(R2,.97)
	await step(6)
	check(game.shock.beat==game.shock.RELAY and victim.finishes==1,"held trigger cannot auto-spend the second finisher")
	axis(R2,0.)
	axis(L2,.86)
	axis(L2,0.)
	await step(35)
	check(victim.down and victim.finishes==2 and game.kills==1,
		"fresh L2 lands the second finisher for exactly one KO")
	for frame in 110:
		if game.shock.beat==game.shock.RELAY:break
		await step()
	var q=game.shock
	for face in [BOX,TRI,CROSS,CIRCLE]:tap(face)
	for trigger in [L2,R2]:
		axis(trigger,.94)
		axis(trigger,0.)
	check(q.beat==q.RELAY and q.round_no==1 and q.target==victim and game.kills==1 and not game.tally,"after a KO neither faces nor triggers can auto-transfer")
	var next=q.left_target if q.left_target else q.right_target
	tap(L1 if q.left_target else R1)
	check(next!=null and q.target==next and q.round_no==2 and q.chasing and not game.tech_kind and not game.guarding,"the indicated shoulder transfers without a throw or guard")

func strict_notes():
	await setup()
	game.shock.begin(2,game.foes[0])
	var q=game.shock
	var face:={"G":BOX,"J":TRI,"jump":CROSS,"shift":CIRCLE}
	var icons:={BOX:"□",TRI:"△",CROSS:"×",CIRCLE:"○"}
	var first:String=""
	for i in range(1,6):
		for frame in 210:
			if q.beat==i or not q.active:break
			await step()
		var opened:bool=q.active and q.beat==i and q.beat_left()>q.beat_window()
		check(opened,"prompt %d opens before the PERFECT window"%i)
		if not opened:return
		var due:float=q.due
		if i==q.CHOICE:
			for button in [BOX,TRI,CROSS,CIRCLE]:tap(button)
			check(game.pad.prompt()=="L2/R2" and q.wrong>0. and q.beat==i and not q.queued_tap and not q.queued_route and not q.branch and game.tally==4,"the fifth beat never chooses a route from a face press")
			launch()
		else:
			var correct:JoyButton=face[q.KEYS[i]]
			if not first:first=q.KEYS[i]
			check(q.KEYS[i]==first and game.pad.prompt()==icons[correct],"first group repeats the current displayed symbol "+icons[correct])
			for button in [BOX,TRI,CROSS,CIRCLE]:
				if button!=correct:tap(button)
			check(q.wrong>0. and q.beat==i and not q.queued_tap and game.tally==i-1 and not game.riposte_target,"other faces can be corrected without skipping prompt %d"%i)
			tap(correct)
			tap(correct)
		check(q.queued_tap and q.wrong==0. and q.due==due and game.tally==i-1,"a correct early retry stores one press without changing the beat")
		for frame in 100:
			if q.beat_left()<=.03:break
			await step()
		if i==q.CHOICE:
			tap(BOX)
			check(q.queued_tap and q.queued_route=="B" and q.beat==i and game.tally==4,"a face press cannot claim or reroute a buffered L2 at the deadline")
			launch()
		else:
			tap(BOX if face[q.KEYS[i]]!=BOX else CROSS)
			check(q.queued_tap and q.wrong>0. and game.tally==i-1 and q.beat==i,"a different face cannot upgrade the buffered press")
			tap(face[q.KEYS[i]])
		check(q.last_sync and q.beat==0 and not q.queued_tap and q.streak==i and game.tally==i,"accurate retry upgrades one note to PERFECT")
	check(q.branch==q.LAUNCH and q.successes==5,"explicit L2 selects the air route on beat five")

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
	check(probe.keys==["B"],"held L2 cannot trigger a fresh launch on resume")
	axis(L2,.0)
	axis(R2,.0)
	axis(R2,.77)
	desktop_event(KEY_G,true)
	desktop_event(KEY_G,false)
	axis(R2,.84)
	check(not game.pad.active and probe.keys==["B","K","G"],"keyboard answers once without rearming the held trigger")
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
	check(not game.move and not game.dash and game.pad.waiting.is_empty() and not game.pad.pending,"held pursuit triggers do not leak into ordinary attacks")
	axis(L2,.0)
	axis(R2,.0)

func shoulder_taps():
	await setup()
	var grabbed=game.foes[0]
	tap(JOY_BUTTON_RIGHT_STICK)
	game.foes[1].position=game.player.position+Vector3.LEFT*1.12
	grabbed.position=game.player.position+Vector3.FORWARD*2.44
	check(game.locked==grabbed and game.gap(game.foes[1])<game.gap(grabbed),"locked target is in reach but not closest")
	button_event(R1,true)
	await step(9)
	check(not game.tech_kind and game.guarding and game.pad.waiting.is_empty(),"R1 guards immediately and can still throw on release")
	button_event(R1,false)
	check(game.tech_kind==2 and game.tech_target==grabbed and grabbed.bound and not game.throw_counter and not game.guarding,"150 ms R1 grabs the lock without requiring a prior KO")
	await step(8)
	check(not game.hero.player.active and not grabbed.rig.player.active and not game.throw_landed,"paired throw owns both rigs before release")
	game.reset_round(false)
	check(not game.tech_kind and not game.tech_target and not game.throw_target and not game.throw_counter and not game.throw_cd and game.hero.player.active,"reset cancels the throw and restores the player")
	await step(95)
	check(not game.contacts and not game.guarding and game.foes.all(func(enemy):return not enemy.bound and enemy.rig.player.active),"restart leaves no stale grip or late damage marker")
	await setup()
	grabbed=game.foes[0]
	grabbed.position=game.player.position+Vector3.FORWARD*2.46
	tap(R1)
	await step(4)
	check(not game.tech_kind and not game.throw_cd and not game.contacts and not game.guarding,"tap beyond 2.45 metres neither grabs nor spends cooldown")
	var nearby=game.foes[1]
	nearby.position=game.player.position+Vector3.RIGHT*1.3
	game.locked=grabbed
	tap(R1)
	check(game.tech_kind==2 and game.tech_target==nearby and not grabbed.bound,"out-of-reach lock falls back to the nearby opponent")
	for action in ["pause","disconnect","reset"]:
		await setup()
		button_event(R1,true)
		await step(2)
		match action:
			"pause":tap(OPTIONS)
			"disconnect":game.pad.connection(0,false)
			"reset":game.reset_round(false)
		button_event(R1,false)
		if action=="disconnect":game.pad.connection(0,true)
		if game.paused:tap(CROSS)
		await step(12)
		check(not game.tech_kind and not game.guarding and not game.throw_cd and not game.contacts and not game.pad.held.has(R1),"short R1 cancelled by "+action+" cannot fire on release")

func defensive_inputs():
	await setup()
	game.shock.begin(2,game.foes[0])
	check(game.shock.active and not game.move,"music starts a defensive QTE")
	button_event(R1,true)
	check(game.guarding and not game.pad.waiting.has(R1),"QTE guard starts immediately")
	axis(L2,.90)
	await step(6)
	check(game.guarding and not game.move and not game.pad.pending,"holding guard plus trigger cannot start AOE")
	axis(L2,0.)
	button_event(R1,false)
	check(not game.guarding and not game.move and not game.tech_kind,"QTE release ends guard without a throw")
	tap(L1)
	check(game.evade_time>0. and not game.move and not game.pad.pending,"QTE L1 evades without a launcher")
	await setup()
	# Let the note expire so the real counter target and attack clock exist.
	game.shock.begin(2,game.foes[0])
	for frame in 220:
		if game.shock.retry_beat:break
		await step()
	check(game.shock.retry_beat==1 and game.riposte_target==game.foes[0] and game.riposte_due-game.music_time>game.PARRY_WINDOW,"first note times out before the perfect-response window")
	button_event(L1,true)
	check(game.tech_kind==2 and game.throw_counter and game.pad.held.has(L1) and not game.move and not game.pad.pending and game.defense_text=="闪避成功","a fresh L1 evades and catches the attacker")
	button_event(L1,false)
	check(not game.pad.held.has(L1) and game.tech_kind==2 and not game.guarding,"releasing L1 does not cancel or duplicate the automatic throw")
	await setup()
	game.shock.begin(2,game.foes[0])
	for frame in 220:
		if game.shock.retry_beat:break
		await step()
	var attacker=game.riposte_target
	var health:float=game.life
	button_event(R1,true)
	check(attacker!=null and game.tech_kind==2 and game.tech_target==attacker and game.throw_counter and not game.riposte_target and not game.shock.active,"early counter R1 captures the attacker on the press edge")
	await step(13)
	button_event(R1,false)
	check(game.tech_kind==2 and not game.evade_time and not game.flight.active and not game.guarding and not game.move and game.pad.waiting.is_empty() and game.life==health,"holding the counter press never converts it into guard or dodge")
	for action in ["pause","keyboard","disconnect"]:
		await setup()
		# Outside the counter R1 remains the ordinary held guard.
		game.shock.begin(2,game.foes[0])
		button_event(R1,true)
		check(game.guarding and game.pad.guard_held,"guard active before "+action)
		match action:
			"pause":tap(OPTIONS)
			"keyboard":
				desktop_event(KEY_F,true)
				check(not game.pad.active and game.guarding and game.pad.guard_held,"keyboard takes over the held guard")
				desktop_event(KEY_F,false)
				check(not game.guarding and not game.pad.guard_held,"keyboard release clears the shared guard")
				button_event(R1,false)
			"disconnect":game.pad.connection(0,false)
		check(not game.guarding and not game.pad.guard_held,"guard released on "+("R1 release" if action=="keyboard" else action))
		button_event(R1,false)
		if action=="disconnect":game.pad.connection(0,true)
		if game.paused:tap(CROSS)
		check(not game.move and not game.pad.pending,"no deferred kick after "+action)

func keyboard_techniques():
	for key in [KEY_SHIFT,KEY_Z,KEY_SPACE]:
		await setup()
		desktop_event(key,true)
		desktop_event(key,false)
		check((game.jumps==1 if key==KEY_SPACE else game.dash>0) and not game.move and not game.pad.active,"keyboard dodge or jump "+OS.get_keycode_string(key))
	for pair in [[KEY_J,KEY_M,2],[KEY_M,KEY_J,2],[KEY_G,KEY_K,3],[KEY_K,KEY_G,3]]:
		await setup()
		var foe=game.foes[0]
		desktop_event(pair[0],true)
		await step(3)
		desktop_event(pair[1],true)
		desktop_event(pair[0],false)
		desktop_event(pair[1],false)
		var q=game.shock
		check(q.active and q.kind==pair[2] and q.target==foe and not game.move and not game.contacts,"keyboard chord starts music without a normal strike "+str(pair))
	await setup()
	tap(BOX)
	check(game.pad.active and game.move==1 and not game.shock.active,"pad resumes without replaying a desktop chord")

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
	# Keep controller timing independent of passive movement and enemy AI.
	game.enemies_attack=false
	root.add_child(game)
	check(game.auto_music and game.auto_burst and is_equal_approx(game.normal_damage_scale,.10),"automatic entry, burst and ten-percent regular damage are the defaults")
	# Exercise the optional manual chords and the full ordinary move graph.
	game.auto_music=false
	game.auto_burst=false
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
	await strict_notes()
	await paired_finishers()
	await shoulder_taps()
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
	check(game.tally == 0 and depleted_target() and game.contacts == 4 and game.history == ["Press","Shear","A3"], "three squares complete four impacts without an execution " + str(game.history))
	await setup()
	tap(TRI)
	await link(4, BOX, 1)
	await link(1, TRI, 4)
	await step(72)
	check(depleted_target() and game.tally==0 and game.history==["Hammer","Press","Hammer"],"face-only heavy-light-heavy confirm through full meter")
	await setup()
	tap(TRI)
	await link(4, LAUNCH, 6)
	await link(6, BOX, 7)
	await step(68)
	check(depleted_target() and not game.tally and game.history==["Hammer","Rise","Aerial"], "heavy launches with L2 into aerial punches "+str(game.history))
	await setup()
	tap(CROSS)
	await link(11, CROSS, 12)
	await link(12, LAUNCH, 6)
	await link(6, TRI, 4)
	await step(64)
	check(depleted_target() and not game.tally and game.history==["K1","K2","Rise","Reap"], "high kick into uppercut and heavy air punch "+str(game.history))
	await setup()
	tap(CROSS)
	await link(11, CROSS, 12)
	await link(12, BOX, 1)
	await link(1, CIRCLE, 14)
	await step(74)
	check(depleted_target() and game.history == ["K1","K2","Press","Finish"], "two light kicks into jab and heavy kick " + str(game.history))
	await setup()
	tap(TRI)
	await link(4, CROSS, 13)
	await link(13, CROSS, 11)
	await step(62)
	check(depleted_target() and game.history == ["Hammer","K3","K1"], "triangle into two light kick inputs " + str(game.history))
	await setup()
	launch()
	await link(6, LAUNCH, 9)
	await link(9, BOX, 7)
	await link(7, CROSS, 12, true)
	await step(78)
	check(depleted_target() and game.contacts == 5 and game.history.has("K2"), "air chain " + str(game.history))
	await setup()
	launch()
	await link(6, BOX, 7)
	await link(7, TRI, 4, true)
	await step(68)
	check(game.contacts == 4 and depleted_target() and not game.tally and game.history == ["Rise", "Aerial", "Reap"], "square juggle and triangle air punch stay in regular combat")
	await setup()
	tap(BOX)
	await link(1, BOX, 2)
	for tick in 42:
		if game.move == 2 and game.confirmed: break
		await step()
	var charged = game.target
	check(charged and charged.execution == 1.0 and not game.shock.active and game.music_candidate() == charged, "two normal punches fill posture without music")
	tap(TOUCH)
	check(game.cancelled and not game.shock.active and charged.execution == 1.0 and not game.tally, "a released square followed by touchpad jump-cancels even at full meter")
	await setup()
	axis(L2,.96)
	check(game.move==6 and game.pad.waiting.is_empty(),"L2 launches on the trigger threshold")
	axis(L2,0.)
	check(game.move==6 and not game.queued and not game.pad.pending,"L2 release does not start a second launch")
	await step(18)
	check(game.foes[0].air>0.,"L2 connects and lifts a live target")
	axis(R2,.9)
	axis(R2,0.)
	check(game.queued==8 or game.move==8,"airborne R2 delivers a dive")
	await setup()
	axis(L2,.96)
	await step(4)
	check(game.move==6,"held L2 leaves the launcher active")
	tap(R1)
	axis(L2,.0)
	check(game.move==6 and not game.tech_kind and not game.guarding,"late R1 cannot steal a committed L2")
	await independent_shoulders()
	for item in [[TRI, CIRCLE, 2], [BOX, CROSS, 3]]:
		await chord(item[0], item[1], item[2])
		await chord(item[1], item[0], item[2])
	await keyboard_techniques()
	await chord_range()
	for item in [[TRI,CIRCLE,2], [CIRCLE,TRI,2], [BOX,CROSS,3], [CROSS,BOX,3]]:
		await setup()
		game.foes[0].hp = .1
		game.foes[0].stagger = .6
		game.foes[0].execution = 1.
		button_event(item[0], true)
		tap(item[1])
		button_event(item[0], false)
		await step(5)
		check(game.shock.active and game.shock.kind==item[2] and game.shock.target==game.foes[0] and not game.dash and not game.jumps and not game.move and not game.tech_kind and not game.foes[0].execution, "full meter still routes the chord to music " + str(item))
	await setup()
	game.foes[0].hp = game.foes[0].max_hp * 3.0
	game.direct("M")
	await link(14, TRI, 4, true)
	await step(53)
	check(game.contacts == 3 and game.history == ["Finish","Hammer"], "triangle links from the wheel kick directly")
	await setup()
	axis(L2, 0.14)
	button_event(R1, true)
	await step(12)
	check(game.guarding and not game.tech_kind and not game.move, "R1 held over 180 ms guards and ignores resting L2")
	button_event(R1, false)
	await step(4)
	check(not game.guarding and not game.move and not game.tech_kind and not game.throw_cd,"ordinary guard releases without a throw")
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
	check(game.move==4, "R2 drops from neutral")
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
	check(game.anim=="Walk" and walking>=1.2 and walking<=1.32, "full stick strolls at about 1.26 m/s (%s, %.2f)"%[game.anim,walking])
	button_event(JOY_BUTTON_LEFT_STICK,true)
	await step(18)
	check(game.anim=="Walk" and not game.burst_time and is_equal_approx(game.flat(game.player.velocity).length(),walking),"holding L3 on an empty meter cannot sprint")
	button_event(JOY_BUTTON_LEFT_STICK,false)
	await step(6)
	check(game.anim=="Walk" and is_equal_approx(game.flat(game.player.velocity).length(),walking),"releasing L3 preserves walk speed")
	axis(JOY_AXIS_LEFT_X,0.)
	await step(12)
	check(game.flat(game.player.velocity).length()<.01,"neutral stick stops walking")
	await retreat_walk()
	game.energy = 100
	tap(JOY_BUTTON_LEFT_STICK)
	check(game.burst_time == 0 and game.energy == 100, "L3 alone does not activate burst")
	button_event(JOY_BUTTON_LEFT_STICK,true)
	tap(JOY_BUTTON_RIGHT_STICK)
	button_event(JOY_BUTTON_LEFT_STICK,false)
	check(game.burst_time > 0 and game.energy == 0 and game.flight.active, "L3 + R3 activates burst")
	tap(JOY_BUTTON_DPAD_UP)
	check(not game.route and game.flight.taps==0, "D-pad is inert during the grab")
	tap(JOY_BUTTON_X)
	check(game.flight.taps==1, "Square requests a slam")
	game.reset_round(false)
	tap(JOY_BUTTON_DPAD_UP)
	check(game.route == 1 and not game.trial, "D-pad up starts arcade")
	tap(OPTIONS)
	check(game.paused and game.help, "Options opens pad help")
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
	check(not game.paused and game.route == 1 and game.life==game.MAX_LIFE and not game.move, "square restarts current mode")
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
	check(not game.shock.active and game.tally == 0 and game.contacts == 4 and depleted_target(), "pre-buffered third square resolves both strikes without an execution")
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
	quit(1 if failed else 0)
