extends SceneTree
## End-to-end joypad and physics checks for two-stage breaks, shoulder throws and time stop.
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

func deplete(victim):
	victim.take(victim.hp,1,"Jab",Vector3.FORWARD)

func build_break()->bool:
	var bot=g.foes[0]
	bot.hp=3.75*g.normal_damage_scale
	for i in 4:
		tap(JOY_BUTTON_X)
		for tick in 65:
			await step()
			if not g.move and g.contacts>i:break
		if not check(g.contacts==i+1 and not g.shock.active and bot.finishes==0 and not bot.down and (bot.hp==0.)==(i==3),"jab %d drains health without spending pips"%(i+1)):return false
	if not check(bot.break_key=="CORE","a real hit to zero assigns a break"):return false
	return true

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

func block_attack(victim)->bool:
	var hp:float=g.life
	victim.wait=0.
	g.attack_gate=0.
	g.enemies_attack=true
	button(JOY_BUTTON_LEFT_SHOULDER,true)
	for frame in 78:
		if g.defense_t>0. or g.life<hp or g.tech_kind:break
		await step()
	button(JOY_BUTTON_LEFT_SHOULDER,false)
	g.enemies_attack=false
	return check(g.defense_t>0. and g.life==hp and not g.tech_kind and not victim.bound and not g.contacts,"L1 blocks a live attack without starting a throw")

func launch_chord():
	button(JOY_BUTTON_X,true)
	tap(JOY_BUTTON_A)
	button(JOY_BUTTON_X,false)

func throw_chord(reverse:=false):
	var a:=JOY_BUTTON_B if reverse else JOY_BUTTON_Y
	var b:=JOY_BUTTON_Y if reverse else JOY_BUTTON_B
	button(a,true)
	tap(b)
	button(a,false)

func miss_prompt():
	check(g.special.qte and not g.tech_kind and not g.shock.active,"chord opens two-step execution")
	tap(JOY_BUTTON_Y if g.special.key=="□" else JOY_BUTTON_X)
	check(not g.special.lethal and not g.special.qte,"wrong face button settles a single pip")

func catch_attack(victim,axis:=0.,delay:=6)->bool:
	deplete(victim)
	await step(delay)
	if not check(g.special.candidate()==victim and not g.tech_kind and not victim.bound and not g.contacts,"empty health bar remains eligible until the matching move connects"):return false
	stick(axis)
	throw_chord(axis<0.)
	miss_prompt()
	stick(0.)
	check(g.anim=="GuardThrow" and victim.current=="ThrowCatch" and g.hero.player.current_animation==&"GuardThrow" and victim.rig.player.current_animation==&"ThrowCatch","chosen shoulder throw plays both imported motion clips")
	return check(g.tech_kind==2 and g.tech_target==victim and victim.bound and not g.shock.active and not g.throw_landed,"Triangle + Circle pairs the selected opponent and hero")

func block_without_break():
	g.reset_round(false)
	await step(8)
	var victim=g.foes[0]
	victim.position=g.player.position+Vector3.FORWARD*1.4
	if not await block_attack(victim):return
	throw_chord()
	await step(3)
	check(victim.break_key.is_empty() and not g.tech_kind and not victim.bound and not g.shock.active,"a successful guard alone cannot unlock a shoulder throw")

func single_opponent():
	g.reset_round(false)
	await step(8)
	var victim=g.foes[0]
	victim.position=g.player.position+Vector3.FORWARD*1.42
	# Keep the other practice dummies outside the receiving lane.
	for i in range(1,g.foes.size()):
		g.foes[i].position=g.player.position+Vector3(i-3,0.,-23.)
	var before:int=g.contacts
	if not await catch_attack(victim,1.,40):return
	var motion=g.shoulder_throw
	check(not g.throw_target and not motion.directed,"without receivers in range, the same throw lands locally")
	var start:Vector3=g.player.position
	var wrist:Vector3=g.hero.point("hand_r")
	var head:Vector3=victim.rig.point("head")
	await step(18)
	var t:float=motion.frame/60.
	check(is_equal_approx(g.hero.player.current_animation_position,t) and is_equal_approx(victim.rig.player.current_animation_position,t),"GuardThrow and ThrowCatch advance in lockstep at 60 Hz")
	check(wrist.distance_to(g.hero.point("hand_r"))>.08 and head.distance_to(victim.rig.point("head"))>.08,"both skeletons move during the paired catch")
	check(victim.bound and not g.hero.player.active and not victim.rig.player.active and victim.hp==0. and not victim.finishes and g.contacts==before,"catch owns both rigs until the landing marker")
	for tick in 135:
		if motion.frame in [18,24,30,36,40]:
			var weight:=.8*smoothstep(16.,30.,motion.frame)
			var grip:Vector3=g.hero.point("hand_r").lerp(g.hero.point("hand_l"),weight)
			check(grip.distance_to(victim.rig.point("hand_l"))<.02,"victim wrist remains within two centimetres of the moving handhold at frame %d"%motion.frame)
		if g.throw_landed or not g.tech_kind:break
		await step()
	check(g.throw_landed and victim.hp==victim.max_hp and g.contacts==before+1 and not victim.down and victim.finishes==1 and victim.break_key.is_empty(),"matching throw consumes one pip and restores a full life bar")
	check(g.flat(victim.position-start).length()<3.5 and motion.frame==motion.land_frame,"solo throw stays close and lands on its authored marker")
	if not await wait_for_throw():return
	check(not g.shock.active and not victim.bound and victim.rig.player.active and not g.kills and not g.burst_time,"solo recovery releases both rigs and returns to direct control")

func prepare_group(axis:float)->bool:
	g.reset_round(false)
	await step(8)
	var base:Vector3=g.player.position
	g.foes[0].position=base+Vector3.FORWARD*3.4
	g.foes[1].position=base+Vector3.FORWARD*1.52
	g.foes[2].position=base+Vector3.RIGHT*(5.65 if axis>=0. else -6.)
	for i in range(3,g.foes.size()):
		g.foes[i].position=base+Vector3(1.7*(i-5),0.,-10.)
	g.foes[3].hp=.08
	g.foes[3].display_hp=.08
	return await catch_attack(g.foes[1],axis)

func directional_throw():
	if not await prepare_group(1.):return
	var victim=g.foes[1]
	var near=g.foes[0]
	var selected=g.foes[2]
	var inside=g.foes[3]
	var outside=g.foes[4]
	var before:int=g.contacts
	if not check(g.tech_kind==2 and g.tech_target==victim and g.throw_target==selected and g.gap(near)<g.gap(selected),"left stick rightward tilt selects a farther receiver on the right"):return
	var motion=g.shoulder_throw
	var marker:float=g.run_score
	var health:float=g.life
	var hp:=[]
	for bot in g.foes:hp.append(bot.hp)
	for frame in 56:
		if motion.frame>=motion.launch_frame:break
		await step()
	if not check(motion.frame==motion.launch_frame and motion.directed and victim.bound and not g.throw_landed and g.contacts==before and not victim.finishes,"release cannot apply early damage or life pip loss"):return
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
	check(g.paused and motion.frame==pose_frame and victim.position==saved and g.contacts==before and not victim.finishes,"pause freezes the airborne opponent and contact time")
	tap(JOY_BUTTON_A)
	var premature:=false
	var peak:=0.
	for frame in 96:
		if motion.frame>=land_frame or not g.tech_kind:break
		if g.contacts!=before or g.run_score!=marker or g.throw_landed or victim.finishes:premature=true
		peak=maxf(peak,victim.position.y-dest.y)
		await step()
	check(not premature and motion.frame==land_frame and g.throw_landed and peak>.78,"one airborne arc with all damage deferred to the landing")
	check(dest.is_equal_approx(motion.destination) and g.flat(dest-victim.position).length()<.16,"stick reversal after release does not steer the projectile")
	check(victim.hp==victim.max_hp and selected.hp<hp[2] and inside.hp==0. and not inside.down,"throw hits the receiver and drains a bystander at 2.70 m without killing them")
	check(victim.break_key.is_empty() and selected.break_key.is_empty() and not inside.break_key.is_empty() and near.break_key.is_empty(),"throw consumes the assigned break while splash assigns another")
	check(near.hp==hp[0] and outside.hp==hp[4] and g.foes.back().hp==hp.back(),"2.80 m bystander, nearer unselected enemy and distant foe stay untouched")
	check(g.throw_victims==3 and g.run_score>marker and g.life==health and not g.kills and victim.finishes==1 and not inside.finishes and not selected.finishes,"three impacts and exactly one pip spent on the primary opponent")
	var count:int=g.contacts
	var score:float=g.run_score
	if not await wait_for_throw():return
	check(g.contacts==count and g.run_score==score and not victim.bound and victim.rig.player.active,"release and recovery cannot repeat splash damage")
	throw_chord()
	check(not g.tech_kind and not g.shock.active and not victim.bound,"one assigned break cannot be spent twice")

func reset_midair():
	if not await prepare_group(0.):return
	await step(49)
	if not check(g.tech_kind==2 and g.shoulder_throw.directed and g.tech_target.bound and not g.throw_landed,"reset fixture reaches the airborne stage"):return
	g.reset_round(false)
	check(not g.tech_kind and not g.throw_target and not g.throw_landed and g.hero.player.active and not g.shock.active,"reset during flight releases held actors and clears throw state")
	await step(92)
	check(not g.contacts and not g.run_score and g.foes.all(func(bot):return not bot.bound and not bot.finishes and bot.rig.player.active),"no delayed landing or pip loss leaks across a reset")

func moving_receiver():
	if not await prepare_group(-1.):return
	var victim=g.foes[1]
	var receiver=g.foes[2]
	var hp:float=receiver.hp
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

func uppercut():
	g.reset_round(false)
	await step(8)
	if not await build_break():return
	var victim=g.foes[0]
	launch_chord()
	miss_prompt()
	if not check(g.shock.active and g.shock.branch==5,"Square + Cross confirms its own assigned launcher"):return
	var marker:int=g.shock.marker
	await step(marker-1)
	check(g.shock.clock==marker-1 and not victim.finishes and victim.break_key=="CORE" and victim.hp==0.,"launcher windup preserves the matching key and both pips")
	await step()
	check(g.shock.clock==marker and victim.finishes==1 and victim.vy>0. and victim.break_key.is_empty() and not victim.down and victim.hp==victim.max_hp,"matching launcher restores the second life bar on its authored hit frame")
	await step(22)
	check(victim.air>.45 and not g.tech_kind,"launcher lifts the surviving opponent")
	for i in 56:
		if g.shock.beat==g.shock.RELAY:break
		await step()
	check(g.shock.active and g.shock.beat==g.shock.RELAY and g.hero.player.active,"launcher offers the optional D-pad handoff")
	await step(ceili(g.shock.RELAY_TIME*60.)+1)
	check(not g.shock.active and not g.tech_kind and not g.guarding,"handoff timeout returns to free combat")

func trigger_breaks():
	for axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]:
		g.reset_round(false)
		await step(8)
		if not await build_break():return
		var victim=g.foes[0]
		var before:int=g.contacts
		trigger(axis)
		check(not g.tech_kind and not g.shock.active and not g.special.qte and g.move in [4,6],"a trigger starts a skill, never execution")
		await step(80)
		check(victim.hp==0. and not victim.down and not victim.finishes and victim.break_key=="CORE" and before==g.contacts,"trigger cannot consume a red core")

func ground_break_knockout():
	g.reset_round(false)
	await step(8)
	var victim=g.foes[0]
	g.locked=victim
	victim.position=g.player.position+Vector3.FORWARD*.86
	victim.finishes=1
	victim.hp=.25
	trigger(JOY_AXIS_TRIGGER_RIGHT)
	await step(23)
	var at:Vector3=g.player.position-g.player.basis.z*.70
	var inside=g.foes[1]
	var outside=g.foes[2]
	var waiting=g.foes[3]
	inside.position=at+Vector3.RIGHT*2.53
	inside.hp=.25
	outside.position=at+Vector3.RIGHT*2.6
	waiting.position=at+Vector3.LEFT
	deplete(waiting)
	check(victim.hp==.25 and not victim.down and victim.finishes==1 and not g.kills,"R2 waits until frame 24")
	await step()
	check(victim.hp==0. and not victim.down and victim.finishes==1 and not victim.credited and not g.kills and g.contacts==1,"even the last pip requires a face chord")
	check(inside.hp==0. and not inside.down and not inside.finishes and inside.break_key=="CORE" and outside.hp==outside.max_hp,"2.55 m shock empties only the nearer bar")
	check(waiting.hp==0. and waiting.break_key=="CORE" and not waiting.finishes and not waiting.down,"splash preserves a waiting heart")

const BUTTONS:=[JOY_BUTTON_X,JOY_BUTTON_Y,JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_LEFT_STICK,JOY_BUTTON_RIGHT_STICK,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_TOUCHPAD]
func next_input(index:int):
	var i:=index%(BUTTONS.size()+2)
	if i<BUTTONS.size():
		button(BUTTONS[i],true)
		button(BUTTONS[i],true)
		button(BUTTONS[i],false)
	else:
		trigger(JOY_AXIS_TRIGGER_LEFT if i==BUTTONS.size() else JOY_AXIS_TRIGGER_RIGHT)

func chord(left_first:bool):
	var a:=JOY_BUTTON_LEFT_STICK if left_first else JOY_BUTTON_RIGHT_STICK
	var b:=JOY_BUTTON_RIGHT_STICK if left_first else JOY_BUTTON_LEFT_STICK
	button(a,true)
	await step(2)
	button(b,true)
	button(a,false)
	button(b,false)

func burst():
	g.reset_round(false)
	await step(8)
	g.energy=99.
	await chord(false)
	check(not f.active and not g.locked and g.energy==99.,"no lock leakage with insufficient meter")
	g.energy=100.
	tap(JOY_BUTTON_LEFT_STICK)
	check(not f.active and not g.burst_time,"no L3-only burst")
	await chord(false)
	check(f.active and g.energy==0. and f.taps==0 and not f.combo,"R3 first activation, no phantom press")
	var focus=f.target
	var bystander=g.foes.back() if g.foes.back()!=focus else g.foes[1]
	var pose:Transform3D=bystander.transform
	var clip_time:float=bystander.rig.player.current_animation_position
	focus.finishes=1
	var health:float=focus.hp
	var damaged:=false
	await step(12)
	check(not f.combo,"burst waits for user input")
	var portraits:=false
	var strips:=false
	var stained:=false
	var echo_count:=0
	var seen:={}
	var count:=0
	var steps:=0
	for frame in 403:
		if not f.active:break
		if frame%13==2:
			next_input(count)
			count+=1
		if frame==48:
			var t:float=f.elapsed
			check(focus.bound and not g.hero.player.active and not focus.rig.player.active and not g.tech_kind,"time stop owns its paired shoulder throw")
			check(bystander.transform.is_equal_approx(pose) and is_equal_approx(bystander.rig.player.current_animation_position,clip_time),"off-target foe retains position and animation while time is stopped")
			var mid:Vector3=focus.rig.point("head")
			tap(JOY_BUTTON_START)
			await step(48)
			check(g.paused and is_equal_approx(t,f.elapsed) and mid.is_equal_approx(focus.rig.point("head")),"Options suspends burst timer and paired motion")
			tap(JOY_BUTTON_B)
			check(not g.paused and count==f.taps,"resume input is consumed")
		if g.eyes.mode:
			if g.eyes.mode==2:portraits=true
			if g.eyes.mode==1:strips=true
			if not f.finale or f.elapsed<4.4 or f.elapsed>5.2:stained=true
		if f.target:seen[f.target.serial]=true
		if focus.hp<health and not focus.down and not damaged:
			damaged=true
			check(focus.finishes==1,"burst damage preserves an existing broken pip")
		for echo in g.fx._echoes:
			if echo.visible:echo_count+=1
		await step()
		steps+=1
	check(steps+12==360 and not f.active and not g.burst_time,"time stop lasts six active seconds excluding pause")
	check(count==f.taps and count>=24 and not g.guarding and not g.trial and not g.dash,"every digital and analog edge counted exactly once")
	check(not stained and portraits and strips and not g.eyes.mode,"manga appears only in the last 1.6 seconds")
	check(f.throw_count==1 and f.launch_count>=1 and f.chase_count>=1 and not g.throw_landed,"time stop chains the throw, launcher and aerial pursuit independently of normal combat")
	check(damaged and focus.finishes==1 and not g.kills,"time stop can drain health without spending pips")
	check(g.foes.all(func(bot):return not bot.bound and not bot.down and bot.rig.player.active and bot.finishes==(1 if bot==focus else 0) and (bot.hp==0.)==(not bot.break_key.is_empty())),"burst leaves no bound actors and only zero-health opponents have a break key")
	check(f.combo>=10 and seen.size()>=4 and g.history.has("K3") and g.history.has("Reap") and g.history.has("Dive"),"burst alternates punches and kicks across living targets")
	check(echo_count>0 and g.fx._echoes.size()==2,"pooled pose echoes")
	await step(46)
	check(g.fx._echoes.all(func(e):return not e.visible) and g.player.is_on_floor(),"trails clear and fighter lands")
	g.reset_round(false)
	await step(8)
	if not await build_break():return
	g.energy=100.
	await chord(true)
	check(f.active and not g.shock.active and f.target!=g.foes[0] and f.target.hp>0 and g.foes[0].break_key=="CORE" and not g.foes[0].finishes and g.energy==0.,"L3 first activation skips the empty target and preserves its assigned key")
	button(JOY_BUTTON_Y,true)
	await step(56)
	check(f.taps==1 and f.combo==1 and f.target.bound,"one held button starts the linked opener without repeating")
	button(JOY_BUTTON_Y,false)
	g.reset_round(false)
	check(not f.active and not g.eyes.mode and g.burst_time==0. and g.hero.player.active and g.foes.all(func(bot):return not bot.bound and bot.rig.player.active),"reset mid-throw clears burst and restores both actors")
	await step(8)
	g.energy=100.
	await chord(false)
	var victim=f.target
	victim.hp=.08
	button(JOY_BUTTON_Y,true)
	await step(196)
	button(JOY_BUTTON_Y,false)
	check(f.taps==1 and f.combo==1 and not f.throw_count and not f.launch_count and not f.chase_count and g.run_score==1.,"a burst opener stops linking when the initial strike empties the bar")
	check(victim.hp==0. and not victim.down and not victim.finishes and not victim.break_key.is_empty() and not g.kills,"a burst opener stops at zero HP and assigns a key without spending a pip")
	g.reset_round(false)

func burst_target_rules():
	g.reset_round(false)
	await step(8)
	g.enemies_attack=false
	var last=g.foes[0]
	for foe in g.foes:
		if foe!=last:deplete(foe)
	last.hp=.08
	g.energy=100.
	g.locked=g.foes[1]
	await chord(true)
	if not check(f.active and f.target==last,"burst skips the locked zero-health opponent in favor of the last eligible target"):return
	tap(JOY_BUTTON_X)
	for i in 45:
		if last.hp==0.:break
		await step()
	if not check(last.hp==0. and g.run_score==1. and not last.break_key.is_empty(),"the last eligible contact scores once and leaves a break"):return
	var key:String=last.break_key
	for i in 72:
		if not f.active:break
		if i%6==0:tap(JOY_BUTTON_Y)
		await step()
	check(not f.active and not g.burst_time and f.elapsed<6. and not g.eyes.mode,"remaining inputs end time stop early once all health bars are empty")
	check(g.contacts==1 and g.run_score==1. and not g.kills and last.break_key==key,"zero-health opponents cannot farm points, spend a pip or reroll a key")
	g.energy=100.
	await chord(false)
	check(not f.active and not g.burst_time and g.energy==100.,"all empty bars prevent a new activation without consuming energy")
	g.reset_round(false)
	await step(8)
	g.energy=100.
	await chord(false)
	var victim=f.target
	tap(JOY_BUTTON_X)
	await step(196)
	check(f.taps==1 and f.combo==4 and f.throw_count==1 and f.launch_count==1 and f.chase_count==1 and victim.hp>0.,"one input against a healthy target still plays the full linked aerial opener")
	g.reset_round(false)
	g.enemies_attack=true

func instant_burst():
	# All attacks start on the next physics tick, whatever the elapsed time.
	for delay in [1,7,38,89,188,273]:
		g.reset_round(false)
		await step(8)
		g.energy=100.
		await chord(delay%2==1)
		await step(delay)
		if not check(f.active and not f.combo and not g.contacts and not g.run_score and not g.eyes.mode,"no automatic hit or cut-in before input at tick %d"%delay):return
		tap(JOY_BUTTON_X)
		check(f.taps==1 and f.tap_flash==1. and not g.contacts and not g.run_score,"immediate feedback without phantom score")
		await step()
		check(f.phase>0. and not g.contacts and g.history.size()==1,"the first pressure edge starts motion on the next simulation tick")
		for tick in 30:
			if g.contacts:break
			await step()
		check(f.combo==1 and g.contacts==1 and g.run_score==float(g.chain) and f.active,"one point per opponent at contact regardless of input delay")
		if delay==273:check(f.finale and g.chain>1,"the closing strike reaches nearby enemies")
	g.reset_round(false)
	await step(8)
	g.energy=100.
	await chord(true)
	await step(263)
	check(f.active and not f.finale,"normal damage lasts through tick 263")
	await step(2)
	check(f.finale and not g.eyes.mode,"last 1.6 seconds activate independently of player input")
	await step(95)
	check(not f.active and not f.combo and not g.contacts and not g.eyes.mode and not g.burst_time,"an idle time stop expires on schedule without attacks")
	g.reset_round(false)

func edge_burst():
	await step(8)
	g.energy=100.
	var victim=g.foes[0]
	g.locked=victim
	victim.air=1.2
	victim.vy=2.2
	victim.rig.position.y=victim.air
	victim.animate("AirLift",.02,1.,true)
	await chord(true)
	tap(JOY_BUTTON_B)
	await step(192)
	check(f.active and f.combo==4 and f.throw_count==1 and f.launch_count==1 and f.chase_count==1 and g.history.has("Dive"),"airborne entry grounds the opponent before a paired throw and second launch")
	check(not victim.bound and victim.rig.player.active and victim.air==0. and is_zero_approx(victim.rig.position.y) and g.hero.player.active,"aerial pursuit settles back on the ground")
	g.reset_round(false)
	await step(8)
	g.energy=100.
	await chord(false)
	await step(299)
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	await step(62)
	check(not f.active and f.combo==1 and not f.throw_count and not g.tech_kind,"late first press still lands a strike without beginning an incomplete throw")
	# Bystanders struck by the finale still have their normal short hitstop.
	await step(6)
	check(g.hero.player.active and g.foes.all(func(bot):return not bot.bound and bot.rig.player.active and bot.rig.player.speed_scale>0.),"all unbound actors resume animation after the six-second timer")

func run():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	f=g.flight
	check(f.MOVES[2][1]=="K2" and f.MOVES[2][6]=="ball_l" and f.MOVES[4][1]=="Aerial" and f.MOVES[4][6]=="hand_r","burst trails match the left high kick and first right aerial punch")
	g.skip_intro()
	await step(10)
	g.route=0
	g.enemies_attack=false
	await block_without_break()
	await single_opponent()
	await directional_throw()
	await moving_receiver()
	await uppercut()
	await trigger_breaks()
	await ground_break_knockout()
	await reset_midair()
	g.enemies_attack=true
	await burst()
	await burst_target_rules()
	await instant_burst()
	await edge_burst()
	print("FLIGHT_TEST SUMMARY ",checks," cases, ",failed," failed")
	quit(1 if failed else 0)
