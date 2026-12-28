extends SceneTree
## Joypad and physics checks for the directional shoulder throw and ankle-grab burst.
var g
var f
var checks:=0
var failed:=0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name()!="headless":
		push_error("Run check_flight.gd with --headless and -- --verify")
		quit(2)
		return
	run.call_deferred()

func step(n:=1):
	for i in n:await physics_frame

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failed+=1
	print("FLIGHT_TEST ","OK   " if ok else "FAIL ",label)
	return ok

func send(event:InputEvent):
	event.device=0
	g.testing=false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	g.testing=true

func button(code:int,down:bool):
	var event:=InputEventJoypadButton.new()
	event.button_index=code
	event.pressed=down
	event.pressure=1. if down else 0.
	send(event)

func tap(code:int):
	button(code,true)
	button(code,false)

func trigger(axis:int):
	for value in [.88,.72,.65,0.]:
		var event:=InputEventJoypadMotion.new()
		event.axis=axis
		event.axis_value=value
		send(event)

func opener():
	tap(JOY_BUTTON_X)
	await step(15)
	tap(JOY_BUTTON_X)
	await step(23)
	tap(JOY_BUTTON_Y)
	for i in 60:
		if g.contacts>=3:break
		await step()
	check(not g.shock.active and g.contacts==3,"normal hits do not start music")
	button(JOY_BUTTON_X,true)
	tap(JOY_BUTTON_A)
	button(JOY_BUTTON_X,false)
	for tick in 180:
		if g.shock.active and g.shock.beat==1:break
		await step()
	return check(g.shock.active and g.shock.beat==1 and not f.active,"Square + Cross starts rhythm after the three ordinary hits")

func stale_button():
	for shoulder in [JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_LEFT_SHOULDER]:
		g.route=0
		g.reset_round(false)
		await step(8)
		if not await opener():return
		var before:float=g.life
		button(shoulder,true)
		for tick in 248:
			await step()
			if g.life<before or f.active or g.shock.beat==10:break
		button(shoulder,false)
		check(g.life==before-14. and not f.active and not g.shock.active and g.needs_break,"a shoulder held before the missed note cannot block or catch the reply")

func stick(x:float):
	var event:=InputEventJoypadMotion.new()
	event.axis=JOY_AXIS_LEFT_X
	event.axis_value=x
	send(event)

func wait_for_throw()->bool:
	for frame in 155:
		if not g.tech_kind:break
		await step()
	return check(not g.tech_kind and not g.tech_target and g.hero.player.active and not g.guarding and not g.move,"paired motion cleanly restores locomotion")

func single_opponent():
	g.route=0
	g.reset_round(false)
	await step(8)
	var victim=g.foes[0]
	for bot in g.foes:
		if bot!=victim:bot.down=true
	var hp:float=victim.hp
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	if not check(g.tech_kind==2 and g.tech_target==victim and not g.throw_target and victim.bound and not g.throw_counter,"last standing opponent can be thrown without a second target"):return
	var motion=g.shoulder_throw
	var start:Vector3=g.player.position
	for tick in 135:
		if g.throw_landed or not g.tech_kind:break
		await step()
	check(g.throw_landed and g.throw_victims==1 and is_equal_approx(hp-victim.hp,.36) and g.contacts==1 and not victim.down and not victim.finishes,"one-on-one shoulder throw applies a single local impact without a finish")
	check(g.flat(victim.position-start).length()<3.5 and motion.frame==motion.land_frame,"solo throw stays close and lands on its authored marker")
	if not await wait_for_throw():return
	check(not victim.bound and victim.rig.player.active and g.kills==0 and not g.burst_time,"solo recovery leaves both rigs responsive and gives no free burst")

func prepare_group():
	g.route=0
	g.reset_round(false)
	await step(8)
	var base:Vector3=g.player.position
	g.foes[0].position=base+Vector3.FORWARD*1.52
	g.foes[1].position=base+Vector3.LEFT*3.4
	g.foes[2].position=base+Vector3.RIGHT*5.65
	for i in range(3,g.foes.size()):
		g.foes[i].position=base+Vector3(1.7*(i-5),0.,-10.)
	# Keep an existing seal on the victim and on a bystander. Neither can
	# be removed or spent by a throw, even if they have almost no HP.
	g.foes[0].finishes=1
	g.foes[3].finishes=1
	g.foes[3].hp=.08
	g.foes[3].display_hp=.08

func directional_throw():
	await prepare_group()
	var victim=g.foes[0]
	var near=g.foes[1]
	var selected=g.foes[2]
	var inside=g.foes[3]
	var outside=g.foes[4]
	tap(JOY_BUTTON_RIGHT_STICK)
	stick(1.)
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	if not check(g.tech_kind==2 and g.tech_target==victim and g.throw_target==selected and g.gap(near)<g.gap(selected),"left stick rightward tilt selects a farther receiver on the right"):return
	var motion=g.shoulder_throw
	var marker:float=g.style.meter
	var health:float=g.life
	var hp:=[]
	for bot in g.foes:hp.append(bot.hp)
	for frame in 56:
		if motion.frame>=motion.launch_frame:break
		await step()
	if not check(motion.frame==motion.launch_frame and motion.directed and victim.bound and not g.throw_landed and not g.contacts and not g.throw_cd,"before release neither damage nor cooldown can start"):return
	var dest:Vector3=motion.destination
	var land_frame:int=motion.land_frame
	check(g.flat(dest-selected.position).length()<.8 and land_frame>motion.launch_frame,"released trajectory targets the intended enemy")
	# Isolate radius from target selection by placing bystanders only after release.
	inside.position=dest+Vector3.FORWARD*2.70
	outside.position=dest+Vector3.BACK*2.80
	stick(-1.)
	await step(5)
	stick(0.)
	var saved:Vector3=victim.position
	var pose_frame:int=motion.frame
	tap(JOY_BUTTON_START)
	await step(32)
	check(g.paused and motion.frame==pose_frame and victim.position==saved and not g.contacts and not g.throw_cd,"pause freezes the airborne opponent and contact time")
	tap(JOY_BUTTON_A)
	var premature:=false
	var peak:=0.
	for frame in 96:
		if motion.frame>=land_frame or not g.tech_kind:break
		if g.contacts or g.style.meter!=marker or g.throw_landed or g.throw_cd:premature=true
		peak=maxf(peak,victim.position.y-dest.y)
		await step()
	check(not premature and motion.frame==land_frame and g.throw_landed and peak>.78,"one airborne arc with all damage deferred to the landing")
	check(dest.is_equal_approx(motion.destination) and g.flat(dest-victim.position).length()<.16,"stick reversal after release does not steer the projectile")
	check(victim.hp<hp[0] and selected.hp<hp[2] and inside.hp<hp[3] and inside.hp>0. and not inside.down,"victim, receiver and 2.70 m bystander take damage, including low HP")
	check(near.hp==hp[1] and outside.hp==hp[4] and g.foes.back().hp==hp.back(),"2.80 m bystander, nearer unselected enemy and distant foe stay untouched")
	check(g.throw_victims==3 and g.style.meter>marker and g.life==health and not g.kills and victim.finishes==1 and inside.finishes==1 and not selected.finishes,"impact counts exactly three and never spends a finish")
	check(g.throw_cd>1.54 and g.throw_cd<=1.61,"1.6 s cooldown starts on landing")
	var count:int=g.contacts
	var score:float=g.style.meter
	if not await wait_for_throw():return
	check(g.contacts==count and g.style.meter==score and not victim.bound and victim.rig.player.active,"release and recovery cannot repeat splash damage")
	near.position=g.player.position+Vector3.FORWARD*1.2
	g.locked=near
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(not g.tech_kind and g.throw_cd>0. and not g.guarding,"cooldown rejects an otherwise valid grab")
	var saw_recovery:=false
	for i in 118:
		if not g.throw_cd:break
		if victim.current=="GetUp" and victim.stagger>0.:saw_recovery=true
		await step()
	check(saw_recovery and not victim.down and victim.current!="AirKO","surviving a throw plays the floor recovery before control returns")
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(g.tech_kind==2 and g.tech_target==near and not g.throw_counter,"fresh R1 works again after cooldown")
	await step(49)
	g.reset_round(false)
	check(not g.tech_kind and not g.throw_target and not g.throw_cd and not g.throw_landed and g.hero.player.active,"reset during flight releases held actors and clears throw state")
	await step(92)
	check(not g.contacts and not g.style.meter and g.foes.all(func(bot):return not bot.bound and not bot.finishes and bot.rig.player.active),"no delayed landing or finish leaks across a reset")

func moving_receiver():
	await prepare_group()
	var victim=g.foes[0]
	var receiver=g.foes[1]
	receiver.position=g.player.position+Vector3.LEFT*6.
	g.foes[2].position=g.player.position+Vector3.RIGHT*3.3
	var hp:float=receiver.hp
	stick(-1.)
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	stick(0.)
	if not check(g.tech_kind==2 and g.tech_target==victim and g.throw_target==receiver,"leftward tilt selects the farther receiver on the left"):return
	var motion=g.shoulder_throw
	var first:Vector3=motion.destination
	await step(20)
	receiver.position+=Vector3.FORWARD*2.
	for frame in 45:
		if motion.frame>=motion.launch_frame:break
		await step()
	var released:Vector3=motion.destination
	check(first.distance_to(released)>1.5 and g.flat(released-receiver.position).length()<.8,"the catch tracks a moving receiver until release")
	receiver.position+=Vector3.FORWARD*4.
	for frame in 96:
		if g.throw_landed or not g.tech_kind:break
		await step()
	check(g.throw_landed and motion.destination.is_equal_approx(released) and g.flat(victim.position-released).length()<.16,"released opponent lands at the committed point without homing")
	check(receiver.hp==hp and g.throw_victims==1 and not g.kills,"a receiver that moves outside the splash before landing escapes unharmed")
	await wait_for_throw()

func counter_throw(perfect:bool)->float:
	g.route=0
	g.reset_round(false)
	await step(8)
	if not await opener():return -1.
	var victim=g.shock.target
	var health:float=g.life
	var prior:float=g.style.meter
	var before:int=g.contacts
	var lead:=.02 if perfect else .24
	for tick in 245:
		if g.riposte_target and g.riposte_due-g.music_time<=lead:break
		await step()
	if not check(g.shock.retry_beat==1 and g.riposte_target==victim and (absf(g.riposte_due-g.music_time)<=g.PARRY_WINDOW)==perfect,"real missed beat exposes the intended counter timing, perfect=%s"%perfect):return -1.
	# Cluster only the intended receiver near the attacker.
	var other=g.foes[1]
	other.position=g.player.position+Vector3.LEFT*3.
	for i in range(2,g.foes.size()):g.foes[i].position=g.player.position+Vector3(2.*(i-4),0.,-10.)
	var far_hp:float=g.foes.back().hp
	var hp:float=other.hp
	var victim_hp:float=victim.hp
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	if not check(g.tech_kind==2 and g.throw_counter and g.tech_target==victim and g.throw_target==other and not g.shock.active and not g.riposte_target and not g.riposte_time and not f.active,"R1 grabs the attacker and picks the nearest other foe with a neutral stick"):return -1.
	check(g.life==health and g.style.meter==maxf(0.,prior-4.) and g.style.missed==1 and g.contacts==before and not g.needs_break,"miss costs four momentum, counter input charges nothing until landing")
	for frame in 155:
		if g.throw_landed or not g.tech_kind:break
		await step()
	check(g.throw_landed and g.throw_victims==2 and victim.hp<victim_hp and other.hp<hp and g.foes.back().hp==far_hp and not victim.finishes and not other.finishes,"paired counter damages only the attacker and receiver")
	check(g.throw_cd>1.54 and g.throw_cd<=1.61 and g.throw_perfect==perfect,"counter throws share the landing cooldown and preserve the original input timing")
	var points:float=g.style.meter-maxf(0.,prior-4.)
	check(g.life==health and not g.shock.active and not g.tally and not g.kills and g.contacts>before,"counter landing keeps the original health and exits the rhythm phrase")
	await wait_for_throw()
	check(g.life==health and not g.riposte_target and not g.throw_counter and not g.burst_time and not g.flight.active and not g.shock.active,"counter recovery clears the old retaliation")
	return points

const FACES:=[JOY_BUTTON_X,JOY_BUTTON_Y,JOY_BUTTON_A,JOY_BUTTON_B]
const OTHER_BUTTONS:=[
	JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_LEFT_STICK,JOY_BUTTON_RIGHT_STICK,
	JOY_BUTTON_DPAD_UP,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_DPAD_LEFT,JOY_BUTTON_DPAD_RIGHT,
	JOY_BUTTON_TOUCHPAD,JOY_BUTTON_BACK]

func chord(left_first:bool):
	var a:=JOY_BUTTON_LEFT_STICK if left_first else JOY_BUTTON_RIGHT_STICK
	var b:=JOY_BUTTON_RIGHT_STICK if left_first else JOY_BUTTON_LEFT_STICK
	button(a,true)
	await step(2)
	button(b,true)
	button(a,false)
	button(b,false)

func fresh_burst():
	g.route=0
	g.reset_round(false)
	await step(8)
	g.energy=100.
	await chord(true)
	return f.target

func burst_released(victim)->bool:
	return (not f.active and not f.target and not f.finale and not g.eyes.mode and not g.burst_time
		and g.hero.player.active and is_instance_valid(victim) and not victim.bound and victim.rig.player.active)

func rapid_burst():
	g.reset_round(false)
	await step(8)
	g.energy=99.
	await chord(false)
	check(not f.active and not g.locked and g.energy==99.,"no lock leakage with insufficient meter")
	g.energy=100.
	tap(JOY_BUTTON_LEFT_STICK)
	check(not f.active and not g.burst_time,"no L3-only burst")
	await chord(false)
	if not check(f.active and f.target and g.energy==0. and not f.taps and not f.combo,"R3 first activation picks a target without attacking"):return
	var victim=f.target
	for code in OTHER_BUTTONS:tap(code)
	trigger(JOY_AXIS_TRIGGER_LEFT)
	trigger(JOY_AXIS_TRIGGER_RIGHT)
	await step(6)
	if not check(f.active and f.target==victim and not f.taps and not f.combo and not g.contacts,"sticks, shoulders, triggers, touchpad and D-pad never queue slams"):return
	check(not g.dash and not g.guarding and not g.trial and not g.route and not g.tech_kind and not g.move,"unrelated actions do not leak through the burst")
	for i in 3:tap(FACES[i])
	check(f.taps==3 and not f.combo and not f.finale and not g.eyes.mode,"Square, Triangle and Cross queue during approach without instant damage")
	await step(8) # Pause before contact even at the fastest cadence.
	var frozen:float=f.elapsed
	var wrist:Vector3=g.hero.point("hand_r")
	var ankle:Vector3=victim.rig.point("foot_r")
	tap(JOY_BUTTON_START)
	await step(48)
	check(g.paused and is_equal_approx(frozen,f.elapsed) and f.taps==3 and not f.combo,"pause freezes pending attacks")
	check(wrist.is_equal_approx(g.hero.point("hand_r")) and ankle.is_equal_approx(victim.rig.point("foot_r")),"pause freezes both skeletons")
	tap(JOY_BUTTON_B)
	check(not g.paused and f.taps==3,"resume edge is not the fourth attack")
	tap(JOY_BUTTON_B)
	check(f.taps==4 and not f.finale,"a fresh Circle press queues the fourth slam")
	tap(JOY_BUTTON_X)
	check(f.taps==4 and not f.finale,"the fifth face press is rejected")
	var manga:=false
	var premature:=false
	var matched:=true
	var same_target:=true
	var previous:=0
	for frame in 285:
		if not f.active:break
		if frame%9==0:tap(FACES[frame%4])
		if (f.combo<4 and f.target!=victim) or (f.combo in [1,2,3] and not victim.bound):same_target=false
		if f.taps!=4 or f.combo<previous or f.combo>previous+1 or f.combo>4:matched=false
		if g.contacts!=f.combo or g.history.count("BurstSlam")!=f.combo:matched=false
		if f.combo<4 and (victim.finishes or not f.sealed.is_empty()):premature=true
		if f.finale and f.combo<3:premature=true
		if g.eyes.mode:
			manga=true
			if not f.finale:premature=true
		previous=f.combo
		await step()
	check(matched and f.combo==4 and f.taps==4 and g.contacts==4 and g.history.count("BurstSlam")==4,"four accepted presses resolve as four distinct impacts with matching history")
	check(same_target,"one monster stays in the grip across all four slams")
	check(not premature and manga and not g.eyes.mode,"only the fourth slam gets a manga cut and can spend a seal")
	check(not f.sealed.is_empty() and victim.finishes==1 and g.foes.all(func(e):return e.finishes<=1),"the finale consumes at most one seal per enemy")
	check(burst_released(victim) and f.elapsed<f.DURATION,"fourth landing releases the grip and restores both rigs before timeout")
	await step(46)
	check(g.contacts==4 and not g.move and g.player.is_on_floor(),"excess presses cannot spill into normal combat")

func slam_timings(label:String,presses:Array)->Array[int]:
	var landed:Array[int]=[]
	var victim=await fresh_burst()
	# Let the approach finish before starting the stopwatch. All times below
	# are 60 Hz physics frames relative to the first press, including rests.
	await step(45)
	if not check(f.active and is_instance_valid(victim) and f.target==victim and not f.taps and not f.combo and not g.contacts,label+" waits for the first press after closing in"):return landed
	var sent:=0
	var matched:=true
	var held:=true
	for frame in 300:
		if not f.active:break
		if sent<presses.size() and frame==presses[sent]:
			if sent>0 and frame-presses[sent-1]>=60:
				if f.combo!=sent or f.target!=victim or not victim.bound:held=false
			tap(FACES[sent])
			sent+=1
			if f.taps!=sent or f.combo!=landed.size():matched=false
		await step()
		if g.contacts!=landed.size():
			if g.contacts!=landed.size()+1:matched=false
			landed.append(frame+1)
		if f.taps!=sent or f.combo>sent or f.combo!=g.contacts or g.history.count("BurstSlam")!=g.contacts:matched=false
		if f.combo<4 and (f.target!=victim or not victim.bound):held=false
	check(held and matched and sent==4 and landed.size()==4 and g.contacts==4 and burst_released(victim),label+" delivers four separate slams, holds through rests and never hits ahead of input")
	if landed.size()==4:
		print("FLIGHT_TIMING ",label," presses=",presses," impacts=",landed," last=%.3f s"%(landed[3]/60.))
	return landed

func variable_cadence():
	var slow_inputs:=[0,60,120,180]
	var fast_inputs:=[0,4,8,12]
	var mixed_inputs:=[0,4,90,150]
	var slow:=await slam_timings("slow",slow_inputs)
	var fast:=await slam_timings("fast",fast_inputs)
	var mixed:=await slam_timings("fast then slow",mixed_inputs)
	if slow.size()!=4 or fast.size()!=4 or mixed.size()!=4:return
	check(fast[3]<slow[3]*.70 and fast[3]<mixed[3] and mixed[3]<slow[3],"four rapid inputs land substantially sooner than spaced inputs")
	# A fixed-speed queue can also finish earlier when it has less idle time.
	# Compare the third swing itself, excluding the rest before a slow press.
	var rapid_gap:int=fast[2]-fast[1]
	var slow_swing:int=slow[2]-slow_inputs[2]
	var resumed_swing:int=mixed[2]-mixed_inputs[2]
	check(rapid_gap+5<=slow_swing,"queued slams accelerate even including recovery (%d vs %d frames)"%[rapid_gap,slow_swing])
	check(mixed[1]-mixed[0]<resumed_swing and resumed_swing>=rapid_gap+5 and absi(resumed_swing-slow_swing)<=7,"a long pause returns the next swing to normal speed (%d frames)"%resumed_swing)

func held_burst():
	g.reset_round(false)
	await step(8)
	if not await opener():return
	var before:int=g.contacts
	g.energy=100.
	await chord(true)
	if not check(f.active and f.target and not g.shock.active and not g.riposte_target and g.energy==0.,"L3 first activation cancels music and consumes meter"):return
	var victim=f.target
	button(JOY_BUTTON_Y,true)
	await step(110)
	button(JOY_BUTTON_Y,true)
	await step(36)
	check(f.active and f.taps==1 and f.combo==1 and g.contacts==before+1 and g.history.count("BurstSlam")==1,"a held button and repeated down events produce a single slam")
	var ankle:Vector3=victim.rig.point("foot_r")
	var gap:=minf(ankle.distance_to(g.hero.point("hand_l")),ankle.distance_to(g.hero.point("hand_r")))
	check(f.target==victim and victim.bound and gap<=.20,"the resting grip stays on the same right ankle (%.3f m)"%gap)
	button(JOY_BUTTON_Y,false)
	await step(220)
	check(burst_released(victim) and f.combo==1 and f.taps==1 and f.sealed.is_empty() and g.contacts==before+1,"timeout after one press restores both rigs without awarding extra hits")

func timed_burst():
	var victim=await fresh_burst()
	await step(354)
	check(f.active and not f.taps and not f.combo and not g.contacts and not g.eyes.mode,"an unused burst still waits for input at 5.9 seconds")
	await step(12)
	check(burst_released(victim) and not f.taps and not f.combo and not g.contacts and not g.history.has("BurstSlam"),"six seconds without input expires cleanly")
	victim=await fresh_burst()
	await step(354)
	# Leave one slot free to distinguish rejection at the deadline from the cap.
	for i in 3:tap(JOY_BUTTON_X)
	await step(12)
	tap(JOY_BUTTON_X)
	check(f.active and f.taps==3,"the deadline blocks new attacks while three earlier presses are draining")
	for frame in 285:
		if not f.active:break
		await step()
	check(burst_released(victim) and f.combo==3 and f.taps==3 and f.sealed.is_empty() and g.contacts==3 and g.history.count("BurstSlam")==3,"all three same-button taps land after timeout without a fourth slam")

func champion_swing(frog:=false):
	g.route=0
	g.reset_round(false)
	await step(8)
	var boss=g.foes[0]
	if frog:
		var spawn:Vector3=boss.position
		boss.position+=Vector3.RIGHT*8.
		g.spawn_enemy(spawn,true)
		boss=g.elite
	else:
		boss.promote()
	g.locked=boss
	g.energy=100.
	await chord(true)
	if not check(f.target==boss and boss.bound,"an elite can also be caught"):return
	var highest:=0.
	var worst_gap:=0.
	var lowest:=INF
	var sides:=[]
	for n in 4:tap(JOY_BUTTON_B)
	for tick in 310:
		if not f.active:break
		var head:Vector3=boss.rig.point("head")
		var ankle:Vector3=boss.rig.point("foot_r")
		highest=maxf(highest,head.y-g.player.position.y)
		lowest=minf(lowest,head.y-g.player.position.y)
		if (f.combo or f.phase>.30) and f.combo<4:
			var mid:Vector3=g.hero.point("hand_r").lerp(g.hero.point("hand_l"),.5)
			worst_gap=maxf(worst_gap,mid.distance_to(ankle))
		if f.combo>sides.size():
			if frog:
				var belly_height:float=boss.rig.point("spine_01").y-g.player.position.y
				check(belly_height>.65 and belly_height<.85 and head.y-g.player.position.y<.96,"frog settles against the deck on slam %d"%f.combo)
			sides.append(signf(g.player.to_local(head).x))
		await step()
	check(sides==[1.,-1.,1.,-1.],"the elite lands alternately on both sides of the player")
	check(highest>2.9 and lowest>.02,"elite travels overhead without sinking into the floor (%.3f to %.3f m)"%[lowest,highest])
	check(worst_gap<.04,"ankle stays between both hands through the arc (%.3f m)"%worst_gap)
	check(burst_released(boss) and is_equal_approx(boss.rig.scale.x,1.16) and boss.finishes==1,"release restores the original elite scale and consumes one seal")

func reset_burst():
	var victim=await fresh_burst()
	if not check(is_instance_valid(victim),"a fresh burst can start after timeout"):return
	for code in FACES:tap(code)
	for frame in 110:
		if f.combo:break
		await step()
	check(f.active and victim.bound and f.taps==4 and f.combo==1,"reset starts with a gripped monster and three pending attacks")
	g.reset_round(false)
	# reset_round queues the old foes for deletion at the end of this frame.
	check(burst_released(victim) and not f.taps and not f.combo and f.sealed.is_empty(),"reset releases the original victim and clears queued slams immediately")
	await step(94)
	check(not g.contacts and not g.history.has("BurstSlam") and not g.eyes.mode and g.foes.all(func(e):return not e.bound and e.rig.player.active),"no delayed impacts or disabled rigs survive into the next round")

func run():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	f=g.flight
	check(f.MAX_TAPS==4 and f.DURATION==6.,"burst accepts at most four face presses in six seconds")
	g.auto_music=false
	g.auto_burst=false
	await step(10)
	await stale_button()
	await single_opponent()
	await directional_throw()
	await moving_receiver()
	var early:=await counter_throw(false)
	var perfect:=await counter_throw(true)
	check(early==1. and perfect==2.,"perfect counter earns two points instead of one on the same pair (%.1f vs %.1f)"%[perfect,early])
	await rapid_burst()
	await variable_cadence()
	await held_burst()
	await timed_burst()
	await champion_swing()
	await champion_swing(true)
	await reset_burst()
	print("FLIGHT_TEST SUMMARY ",checks," cases, ",failed," failed")
	quit(1 if failed else 0)
