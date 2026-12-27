extends SceneTree
## Exercise the same input router as a player, with real training health and damage.
var g
var checks := 0
var failed := 0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name() != "headless":
		push_error("Run check_shockchain.gd with --headless and -- --verify")
		quit(2)
		return
	run.call_deferred()

func step(n := 1):
	for i in n:
		await physics_frame

func check(ok: bool, label: String) -> bool:
	checks += 1
	if not ok:
		failed += 1
	print("SHOCK_TEST ", "OK   " if ok else "FAIL ", label)
	return ok

func send(event: InputEvent, primary:=true):
	event.device = 0 if primary else 1
	g.testing = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	g.testing = true

func press(code:int, primary:bool, state:bool):
	var e:=InputEventJoypadButton.new()
	e.button_index=code
	e.pressed=state
	e.pressure=1. if state else 0.
	send(e,primary)

func tap(code:int,primary:=true):
	press(code,primary,true)
	press(code,primary,false)

const DIRECTION:={"left":JOY_BUTTON_DPAD_LEFT,"right":JOY_BUTTON_DPAD_RIGHT,"up":JOY_BUTTON_DPAD_UP,"down":JOY_BUTTON_DPAD_DOWN}
func trigger(left:bool,primary:=true):
	for value in [.95,0.]:
		var event:=InputEventJoypadMotion.new()
		event.axis=JOY_AXIS_TRIGGER_LEFT if left else JOY_AXIS_TRIGGER_RIGHT
		event.axis_value=value
		send(event,primary)

func reset():
	g.reset_round(false)
	g.enemies_attack=false
	await step(8)
	g.locked=g.foes[0]
	g.player.position=g.locked.position+Vector3.BACK*1.09
	g.face(g.locked.position)
	await step(2)

const ANSWERS:={"□":JOY_BUTTON_X,"△":JOY_BUTTON_Y,"×":JOY_BUTTON_A,"○":JOY_BUTTON_B}

func play_key(key:String,reverse:=false):
	var a:=[JOY_BUTTON_X,JOY_BUTTON_A] if key=="□+×" else [JOY_BUTTON_Y,JOY_BUTTON_B]
	if reverse:a.reverse()
	press(a[0],true,true)
	tap(a[1])
	press(a[0],true,false)

func drain(foe):
	foe.take(foe.hp,1,"Jab",Vector3.FORWARD)

func exercise(key:String,reverse:bool,verdict:String):
	await reset()
	var foe=g.locked
	foe.hp=2.52
	for i in 4:
		tap(JOY_BUTTON_X)
		await step(37)
		check(not g.shock.active and not g.special.qte and not foe.finishes and foe.break_key.is_empty()==(i<3),"health gate at contact %d"%[i+1])
	var before:int=g.contacts
	await step(91)
	check(foe.break_key=="CORE" and g.special.candidate()==foe and g.tempo==1. and g.contacts==before and not foe.attack,"persistent open core")
	play_key(key,reverse)
	var q=g.special
	var lethal:=verdict=="hit"
	if not check(q.qte and q.target==foe and q.index==0 and ANSWERS.has(q.key),"both input orders open QTE "+key):return
	var initial:String=q.key
	tap(JOY_BUTTON_DPAD_LEFT)
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	press(JOY_BUTTON_LEFT_STICK,true,true)
	tap(JOY_BUTTON_RIGHT_STICK)
	press(JOY_BUTTON_LEFT_STICK,true,false)
	trigger(true)
	trigger(false)
	check(q.qte and q.target==foe and g.locked==foe and not g.dash and not g.flight.active and q.cooldowns[2]==0. and q.cooldowns[3]==0.,"QTE owns the controller without spending trigger cooldowns")
	await step(6)
	check(q.key==initial and q.index==0 and q.left>0. and q.left<q.WINDOW,"chord release cannot confirm a cue")
	tap(JOY_BUTTON_START)
	var saved:float=q.left
	await step(63)
	check(g.paused and q.qte and q.left==saved and q.index==0,"pause freezes QTE")
	tap(JOY_BUTTON_A)
	check(not g.paused and q.index==0 and q.qte,"resume button does not answer cue")
	for index in 2:
		if not check(q.qte and q.index==index and q.target==foe and ANSWERS.has(q.key) and g.contacts==before and not foe.finishes,"step %d is a fresh face cue"%index):return
		if index==1 and verdict=="timeout":
			await step(ceili(q.left*60.)+1)
			break
		await step(9)
		var answer:int=ANSWERS[q.key]
		if index==1 and verdict=="miss":answer=JOY_BUTTON_X if answer!=JOY_BUTTON_X else JOY_BUTTON_B
		tap(answer)
		if index==0:check(q.qte and q.index==1 and q.left>=q.WINDOW-.04 and q.flash>0.,"first input gives feedback and a new full window")
	if not check(not q.qte and q.lethal==lethal and not foe.finishes and foe.break_key=="CORE","QTE verdict "+verdict+" reserves both pips until contact"):return
	var throwing:=key=="△+○"
	if throwing:
		if not check(g.tech_kind==2 and g.tech_target==foe and foe.bound and not g.shock.active,"throw owns target until landing"):return
	elif not check(g.shock.active and g.shock.target==foe and g.shock.branch==5 and not g.tech_kind,"kick launches only the selected foe"):return
	# The shoulder throw can be retargeted until release. Compare its actual
	# landing frame with the authored timeline, not the wall-clock frame.
	var slowest:=1.
	var ticks:=0
	var marker:=0
	for i in 255:
		var current:int=g.shoulder_throw.frame if throwing else g.shock.clock
		marker=g.shoulder_throw.land_frame if throwing else g.shock.marker
		slowest=minf(slowest,g.tempo)
		if current>=marker-1 or g.contacts!=before:break
		ticks+=1
		await step()
	if not check(ticks<255 and not foe.finishes and foe.break_key=="CORE" and g.contacts==before,"no early pip, including slow-motion frames"):return
	tap(JOY_BUTTON_START)
	await step(10)
	var frozen:int=g.shoulder_throw.frame if throwing else g.shock.clock
	check(g.paused and not foe.finishes and frozen==marker-1,"pause holds the last pose before contact")
	tap(JOY_BUTTON_A)
	for i in 15:
		await step()
		ticks+=1
		slowest=minf(slowest,g.tempo)
		if g.contacts!=before:break
	var actual:int=g.shoulder_throw.frame if throwing else g.shock.clock
	check(actual==marker,"one impact on authored animation frame %d"%marker)
	if lethal:
		check(slowest<.65 and ticks>marker,"successful QTE slows the final move: %d ticks for %d frames, low %.2f"%[ticks,marker,slowest])
	else:
		check(slowest==1. and ticks<=marker,"failed QTE keeps normal action speed")
	var pips:=2 if lethal else 1
	check(foe.finishes==pips and foe.break_key.is_empty() and foe.hp==(0. if lethal else foe.max_hp) and foe.down==lethal and g.kills==int(lethal) and g.contacts==before+1,"contact resolves "+verdict+" once via "+key)
	play_key(key,reverse)
	if not throwing:
		for n in 135:
			if g.shock.beat==g.shock.RELAY:break
			await step()
		check(g.shock.active and g.shock.beat==g.shock.RELAY and foe.finishes==pips,"no duplicate from repeated input")
		var side:="right" if g.shock.right_target!=null else "left"
		var recipient=g.shock.options()[side]
		tap(DIRECTION[side])
		check(g.locked==recipient and is_instance_valid(recipient) and not g.shock.active,"D-pad hands off to another target")
	else:
		await step(90)
		check(not g.tech_kind and not foe.bound and foe.finishes==pips and g.throw_landed,"throw releases normally")

	await step(18)
	check(is_equal_approx(g.tempo,1.),"combat tempo restored after a finisher")

func interruption(key:String):
	for before_impact in [false,true]:
		await reset()
		var foe=g.locked
		drain(foe)
		play_key(key)
		if before_impact:
			for index in 2:
				await step(6)
				tap(ANSWERS.get(g.special.key,JOY_BUTTON_X))
		await step(5)
		g.interrupt()
		await step(99)
		check(g.tempo==1. and not foe.finishes and foe.break_key=="CORE" and not foe.bound and g.contacts==0 and not g.special.qte and not g.tech_kind and not g.shock.active,"interrupt preserves the exposed core "+key)
		play_key(key)
		await step(ceili(g.special.WINDOW*60.)+115)
		check(foe.finishes==1 and foe.hp==foe.max_hp and not foe.down,"timeout cannot inherit lethal state after interruption")

func cooldowns():
	for kind in [2,3]:
		await reset()
		var q=g.special
		var other:int=5-kind
		var left:bool=kind==2
		check(q.cooldowns[kind]==0. and q.cooldowns[other]==0.,"fresh cooldowns")
		trigger(left)
		await step(1)
		check(q.cooldowns[kind]>q.DURATION[kind]-.05 and q.cooldowns[other]==0.,"trigger starts one independent cooldown")
		tap(JOY_BUTTON_START)
		var saved:float=q.cooldowns[kind]
		await step(22)
		check(q.cooldowns[kind]==saved,"pause holds the cooldown")
		tap(JOY_BUTTON_A)
		await step(75)
		var prior:float=q.cooldowns[kind]
		trigger(left)
		await step(1)
		check(not g.move and q.cooldowns[kind]>0. and q.cooldowns[kind]<prior,"repeated trigger cannot fire or restart its active cooldown")
		trigger(not left)
		await step(1)
		check(q.cooldowns[kind]>0. and q.cooldowns[other]>0.,"other trigger available during cooldown")
		await step(ceili(q.cooldowns[kind]*60.)+8)
		check(q.cooldowns[kind]==0. and not g.move,"ready again after countdown")
		trigger(left)
		check(q.cooldowns[kind]>0.,"new trigger after cooldown")
		await reset()
		var foe=g.locked
		drain(foe)
		trigger(left)
		await step(91)
		check(not g.tech_kind and not g.shock.active and not q.qte and not foe.finishes and foe.break_key=="CORE" and not foe.down,"triggers cannot spend any seal")

func queued_skills():
	for left in [true,false]:
		var kind:=2 if left else 3
		for cancel in [true,false]:
			await reset()
			tap(JOY_BUTTON_X)
			await step(10)
			trigger(left)
			check(g.confirmed and g.queued==(6 if left else 4) and g.special.cooldowns[kind]==0.,"no skill cost during input buffering")
			if cancel:
				tap(JOY_BUTTON_TOUCHPAD)
				await step(20)
				check(not g.queued and not g.move and g.special.cooldowns[kind]==0.,"jump cancel returns unused skill")
			else:
				await step(14)
				check(g.move==(6 if left else 4) and g.special.cooldowns[kind]>0.,"skill consumes cooldown only after the linked move begins")

func directional_guard():
	for offset in [Vector3.LEFT,Vector3.RIGHT,Vector3.BACK]:
		await reset()
		var bot=g.locked
		g.enemies_attack=true
		bot.position=g.player.position+offset*1.35
		bot.face_hero()
		press(JOY_BUTTON_LEFT_SHOULDER,true,true)
		g.incoming(bot)
		press(JOY_BUTTON_LEFT_SHOULDER,true,false)
		check(g.life==g.MAX_LIFE and is_equal_approx(bot.dazed,1.4) and not g.tech_kind,"same L1 guard staggers attacker from "+str(offset))

func run():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	g.skip_intro()
	await cooldowns()
	await queued_skills()
	await directional_guard()
	for key in ["△+○","□+×"]:
		for reverse in [false,true]:
			for verdict in ["hit","miss","timeout"]:
				g.toggle_music()
				await exercise(key,reverse,verdict)
		await interruption(key)
	await reset()
	for foe in g.foes:drain(foe)
	g.energy=100.
	press(JOY_BUTTON_RIGHT_STICK,true,true)
	tap(JOY_BUTTON_LEFT_STICK)
	press(JOY_BUTTON_RIGHT_STICK,true,false)
	check(not g.flight.active and g.energy==100.,"no time-stop charge wasted on empty enemies")
	g.reset_round(false)
	await step(40)
	check(not g.special.qte and not g.shock.active and not g.locked and g.contacts==0 and g.foes[0].finishes==0 and g.foes[0].break_key.is_empty(),"reset clears old prompts")
	print("ACT_TEST SUMMARY ",checks," cases, ",failed," failed")
	quit(1 if failed else 0)
