extends SceneTree
## End-to-end joypad and physics checks for the four eight-count dodge response.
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
	for tick in 180:
		if g.shock.active and g.shock.beat==1:break
		await step()
	return check(g.shock.active and g.shock.beat==1 and not f.active,"three confirmed hits begin the rhythm prompt")

func stale_button():
	for shoulder in [JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_LEFT_SHOULDER]:
		g.route=0
		g.reset_round(false)
		await step(8)
		if not await opener():return
		var before:float=g.life
		button(shoulder,true)
		for tick in 200:
			await step()
			if g.life<before or f.active or g.shock.beat==10:break
		button(shoulder,false)
		check(g.life==before-14. and not f.active and g.shock.retry_beat==1,"a shoulder held before the missed note cannot block or evade the reply")

func dodge():
	g.route=0
	g.reset_round(false)
	await step(8)
	if not await opener():return false
	var victim=g.shock.target
	var health:float=g.life
	for tick in 150:
		if g.riposte_target and g.riposte_due-g.music_time<.025:break
		await step()
	if not check(g.shock.retry_beat==1 and g.riposte_target==victim and absf(g.riposte_due-g.music_time)<g.PARRY_WINDOW,"missed beat leads to one counter inside the dodge window"):return false
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	return check(f.active and f.target==victim and not f.taps and not g.shock.active and not g.riposte_target and g.life==health,"R1 converts the incoming strike into flight without damage or a phantom tap")

func interrupted():
	if not await dodge():return
	await step(26)
	check(f.active and f.combo==1 and f.grace_left>0. and not g.eyes.mode,"automatic first kick before any follow-up")
	await step(69)
	check(not f.active and not f.grace_left and not g.eyes.mode and g.player.is_on_floor() and not g.burst_time,"missing two counts plus grace lands and releases the camera")
	var bot=g.locked
	if not check(is_instance_valid(bot),"interrupted flight retains a live target"):return
	await opener()

const BUTTONS:=[JOY_BUTTON_X,JOY_BUTTON_Y,JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER,JOY_BUTTON_LEFT_STICK,JOY_BUTTON_RIGHT_STICK,JOY_BUTTON_DPAD_DOWN,JOY_BUTTON_TOUCHPAD]
func next_input(index:int):
	var i:=index%(BUTTONS.size()+2)
	if i<BUTTONS.size():
		button(BUTTONS[i],true)
		button(BUTTONS[i],true)
		button(BUTTONS[i],false)
	else:
		trigger(JOY_AXIS_TRIGGER_LEFT if i==BUTTONS.size() else JOY_AXIS_TRIGGER_RIGHT)

func pause_mid_kick():
	var pos:Vector3=g.player.position
	var clock:float=g.music_time
	var phase:float=f.phase
	var count:int=f.taps
	tap(JOY_BUTTON_START)
	await step(73)
	check(g.paused and f.active and g.player.position==pos and g.music_time==clock and f.phase==phase,"Options suspends movement and the combo deadline for longer than the grace period")
	tap(JOY_BUTTON_A)
	check(not g.paused and f.taps==count and f.active,"resume button does not enqueue a kick")

# Put two training targets either side of the 4.8 m boundary just before impact.
func witnesses():
	var bots:=[]
	var x:float=-1. if f.target.position.x>0. else 1.
	for bot in g.foes:
		if bot==f.target or bot.down:continue
		bot.position=f.target.position+Vector3.RIGHT*x*(4.70 if bots.is_empty() else 4.90)
		bot.hp=bot.max_hp
		bot.air=0.
		bot.vy=0.
		bot.velocity=Vector3.ZERO
		bot.advect=Vector3.ZERO
		bot.stagger=2.
		bots.append(bot)
		if bots.size()==2:break
	return bots

func sequence():
	if not await dodge():return
	var t0:float=g.music_time
	var initial_hits:int=g.contacts
	var previous:Vector3=g.player.position
	var peak:=0.
	var sections:={}
	var victims:={}
	var observed:=false
	var clean:=true
	var taps:=0
	var pair:=[]
	var radius_checked:=false
	var last_combo:=0
	var echo_count:=0
	for frame in 995:
		if frame==13:await pause_mid_kick()
		if frame%26==19:
			next_input(taps)
			taps+=1
		await step()
		peak=maxf(peak,previous.distance_to(g.player.position))
		previous=g.player.position
		if not f.active:break
		sections[f.section]=true
		for echo in g.fx._echoes:
			if echo.visible:echo_count+=1
		if f.section<4:
			if g.eyes.mode or f.finale or g.kills or g.burst_time>0.:clean=false
		elif f.finale:
			if g.eyes.mode and g.burst_time>0.:observed=true
			if not radius_checked and pair.is_empty() and f.phase>.22 and f.phase<.48:
				pair=witnesses()
		if f.combo>last_combo:
			last_combo=f.combo
			if f.target:victims[f.target.serial]=true
			if pair.size()==2:
				radius_checked=true
				check(pair[0].hp<pair[0].max_hp and pair[1].hp==pair[1].max_hp,"4.70 m target takes splash damage, 4.90 m target does not")
				pair.clear()
	check(radius_checked and f.section==4 and sections.size()==4,"all four sections and an actual radius sample")
	check(clean and observed and not g.eyes.mode,"no early KOs or portraits, cut-in and burst only during section four")
	check(taps==f.taps and not g.guarding and not g.dash and not g.move,"face, stick, D-pad, touchpad, shoulder and analog trigger presses count once each")
	check(f.combo>22 and victims.size()>=4 and g.contacts-initial_hits==f.combo and peak<.94,"real continuous multi-target contacts, max movement %.3f m per tick"%peak)
	check(not f.active and not g.burst_time and absf(g.music_time-t0-32.*g.BEAT_SEC)<.04 and g.kills>0,"32 musical beats end the burst with scored KOs")
	check(echo_count>0 and g.fx._echoes.size()==2,"two pooled skeletons emit visible speed trails during travel")
	await step(45)
	check(g.fx._echoes.all(func(e):return not e.visible),"no live pose echoes after recovery")
	check(g.player.is_on_floor() and not g.eyes.mode and not g.shock.active and not g.paused,"recovery returns to ground with no pending prompt")

func route_test(boss_only:bool):
	g.route=1
	g.reset_round(false)
	await step(8)
	if boss_only:
		g.circuit.spawn_wave()
		g.circuit.spawn_wave()
		for bot in g.foes.slice(0,6):bot.down=true
		g.kills=6
		for tick in 150:
			if g.intro_left<=0.:break
			await step()
		check(not g.intro_left and g.elite.max_hp==48. and g.elite.hp==48.,"allow real boss entrance and start at full HP")
		g.player.position=g.elite.position+Vector3.BACK*1.35
	g.begin_flight(g.elite if boss_only else g.foes[0])
	var before:int=g.kills
	var intact:=true
	# The frog's entrance interrupts and resets the flight object on wave three.
	# Observe what was actually reached before that reset.
	var peak_section:=0
	var peak_combo:=0
	for tick in 980:
		if tick%14==10:tap(JOY_BUTTON_B)
		await step()
		peak_section=maxi(peak_section,f.section)
		peak_combo=maxi(peak_combo,f.combo)
		if peak_section<4 and g.kills>before:intact=false
		if not f.active:break
	check(intact and peak_combo>20 and peak_section==4 and not f.active,"route opponents survive until the finale "+str([g.wave,peak_section,peak_combo,g.kills]))
	if boss_only:
		check(g.kills==7 and g.end==1 and not g.burst_time,"last elite clears the route and ends flight immediately")
	else:
		check(g.kills>=3 and g.wave>=2 and g.run_score>0,"repeated taps bridge the reinforcement delay and earn route score")
		if g.wave==3:check(g.kills==6 and g.intro_left>0. and g.elite.hp==48. and not g.eyes.mode,"boss entrance interrupts flight with no inherited damage or cameras")

func run():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	if not is_instance_valid(g.player) or g.foes.is_empty():
		push_error("Fight failed to initialize")
		quit(2)
		return
	f=g.flight
	g.skip_intro()
	await step(10)
	await stale_button()
	await interrupted()
	await sequence()
	await route_test(false)
	await route_test(true)
	print("FLIGHT_TEST SUMMARY ",checks," cases, ",failed," failed")
	await preload("res://qa/release_fight.gd").finish(g)
	quit(1 if failed else 0)
