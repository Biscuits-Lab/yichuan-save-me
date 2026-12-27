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

func send(event: InputEvent):
	event.device = 0
	g.testing = false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	g.testing = true

func press(code:int, pad:bool, state:bool):
	if pad:
		var e:=InputEventJoypadButton.new()
		e.button_index=code
		e.pressed=state
		e.pressure=1. if state else 0.
		send(e)
	else:
		var e:=InputEventKey.new()
		e.keycode=code
		e.physical_keycode=code
		e.pressed=state
		send(e)

func tap(code:int,pad:=true):
	press(code,pad,true)
	press(code,pad,false)

const SKY:=2
const DROP:=3
# Inputs one through nine are fixed, with a free shoulder choice at five.
const INTRO:=["","J","G","jump","shift","B/K","J","shift","jump","G"]
const FACE:={"G":"□","J":"△","jump":"×","shift":"○"}
const PAD:={"G":JOY_BUTTON_X,"J":JOY_BUTTON_Y,"jump":JOY_BUTTON_A,"shift":JOY_BUTTON_B,
	"B":JOY_BUTTON_LEFT_SHOULDER,"K":JOY_BUTTON_RIGHT_SHOULDER}
const KB:={"G":KEY_G,"J":KEY_J,"jump":KEY_SPACE,"shift":KEY_SHIFT,"B":KEY_B,"K":KEY_K}
var orders:={}
var previous_due:=0.

func hit(key:String,pad:bool):
	tap(PAD[key] if pad else KB[key],pad)

func transfer(left:bool,pad:bool):
	if not pad:
		tap(KEY_Q if left else KEY_E,false)
		return
	for value in [.95,0.]:
		var event:=InputEventJoypadMotion.new()
		event.axis=JOY_AXIS_TRIGGER_LEFT if left else JOY_AXIS_TRIGGER_RIGHT
		event.axis_value=value
		send(event)

func expected_clip(choice:int,index:int,key:String)->String:
	var power:=key in ["J","shift"]
	if choice==SKY:
		if index==9:return "Reap" if power else "Rise"
		return {"G":"Aerial","J":"K3","jump":"Chase","shift":"K2"}[key]
	if index==6:return "K1" if power else "Dive"
	if index==9:return "Dive" if power else "Hammer"
	return {"G":"A3","J":"Hammer","jump":"Rush","shift":"Shear"}[key]

func prime(trial:=false):
	g.reset_round(trial)
	await step(7)
	tap(JOY_BUTTON_X)
	await step(15)
	tap(JOY_BUTTON_X)
	await step(23)
	check(g.foes[0].execution==1. and not g.shock.active and g.tally==0 and g.tempo==1.,"two clean punches fill only the first gauge without slowing")
	check(g.foes[1].execution==0. and g.foes[2].execution==0.,"nearby enemies keep their own gauges")

func enter(kind:int,pad:=true,reverse:=false):
	var pair:Array
	if pad:pair=[JOY_BUTTON_X,JOY_BUTTON_A] if kind==3 else [JOY_BUTTON_Y,JOY_BUTTON_B]
	else:pair=[KEY_G,KEY_SPACE] if kind==3 else [KEY_J,KEY_SHIFT]
	if reverse:pair.reverse()
	press(pair[0],pad,true)
	await step(4)
	tap(pair[1],pad)
	press(pair[0],pad,false)
	check(g.shock.active and g.shock.kind==kind and g.shock.target==g.foes[0],"valid chord in either order starts opener %d (pad %s)"%[kind,pad])
	check(not g.dash and not g.jumps and not g.move and g.foes[0].execution==0.,"chord spends one bar, leaking no normal action")

func wait_prompt(i:int,round_no:=1)->bool:
	var q=g.shock
	var prior:int=i-1 if round_no==1 else 9+(round_no-2)*4+i-1
	for k in 240:
		if not q.active or q.round_no!=round_no or q.target.down:
			return check(false,"lost live target in round %d beat %d, %s"%[round_no,i,g.history])
		if q.beat==i and q.beat_left()<=.04:
			var left:float=q.beat_left()
			var phase:float=q.rhythm_phase()
			check(q.beat_window()>0. and absf(left)<q.beat_window() and phase>=0. and phase<=1., "inside beat window, seconds %.3f phase %.3f"%[left,phase])
			if i>1 and q.streak==prior:
				var interval:float=(q.due-previous_due)/g.BEAT_SEC
				check(absf(interval-float(q.beat_gap()))<.02,"input cadence %.2f beats"%interval)
			previous_due=q.due
			return check(g.tally==prior and g.pursuing() and g.tempo<1., "slow motion in round %d beat %d"%[round_no,i])
		await step()
	return check(false,"expected round %d beat %d in %s"%[round_no,i,g.history])

func wait_transfer()->bool:
	var q=g.shock
	for k in 210:
		if q.beat==10 or not q.active:break
		await step()
	return check(q.active and q.beat==10 and (q.left_target!=null or q.right_target!=null),"KO opens a directional choice when a living enemy remains")

func branch(kind:int,choice:int,pad:bool):
	await prime()
	var bot=g.foes[0]
	var q=g.shock
	await enter(kind,pad,not pad)
	await step(12)
	check(q.round_no==1 and g.eyes.mode==kind and g.eyes.execution.actor==bot and g.eyes.execution.views[1].render_target_update_mode==SubViewport.UPDATE_ALWAYS,"live target in opening panel")
	check(not g.special_input(1) and not g.special_input(3),"no repeated activation")
	for i in range(1,10):
		if not await wait_prompt(i):return
		if not check(q.target==bot and q.kind==kind and bot.execution==0. and g.kills==0 and bot.hp>0. and q.final_ink==0., "same living victim through beat %d with no gauge farming"%i):return
		if i==1:check(not g.eyes.visible and not (bot.rig.body.layers&8),"intro releases render layers")
		var key:String=INTRO[i]
		if i==5:
			check(g.cue_key=="B/K" and not q.branch,"no preselected shoulder")
			key="B" if choice==SKY else "K"
		else:
			check(g.cue_key==key and q.KEYS[i]==key and q.PAD[i]==FACE[key],"prescribed face prompt %d is %s"%[i,key])
		if i==6:
			check(q.branch==choice and not bot.down and not q.landed and not g.relay_t,"shoulder %d starts pursuit instead of scoring a KO"%choice)
			if choice==SKY:check(bot.air>.2 and g.player.position.y>bot.position.y+.2,"L1 lifts both fighters before pursuit")
			else:check(bot.air==0. and bot.landed>0 and not q.landed,"R1 grounds the victim without triggering the final landing")
		hit(key,pad)
		await step(2)
		check(g.tally==i and q.beat==0 and q.last_sync and q.streak==i,"on-beat input advances streak to %d"%i)
		if i>=6:check(g.anim==expected_clip(choice,i,key),"real pursuit clip for "+key+" is "+g.anim)
	for k in 110:
		if q.final_ink!=0. or not q.active:break
		await step()
	check(q.final_ink>0. if choice==SKY else q.final_ink<0.,"ninth-hit ink follows the chosen shoulder")
	check(bot.down and g.kills==1 and g.tally==9 and q.streak==9,"nine accurate presses, one KO")
	var start:Vector3=bot.position
	var before_landing:int=bot.landed
	if not await wait_transfer():return
	for k in 180:
		if bot.air==0.:break
		await step()
	check(bot.landed>before_landing and bot.air==0.,"victim lands before next pursuit")
	if choice==SKY:check(not q.landed and bot.position.distance_to(start)>2.5,"uppercut sends the victim beyond close range")
	else:check(q.landed and bot.landed==before_landing+1,"diving finisher slams down once")
	if kind==choice:
		await continue_chain(choice==SKY,pad)
	else:
		tap(JOY_BUTTON_DPAD_DOWN if pad else KEY_ESCAPE,pad)
		await step(4)
		check(not q.active and not g.paused and not g.trial and not g.cue and g.tempo==1. and g.tally==9,"direction choice can be declined without a phantom follow-up")

func continue_chain(to_end:bool,pad:bool):
	var q=g.shock
	var first_window:float=q.beat_window()
	var first_side:=pad
	var previous_window:float=first_window
	# Practice targets respawn. Continue past the original seven to catch
	# accidental caps, then explicitly decline another pursuit.
	var seen:={g.foes[0]:true}
	for round_no in range(2,9):
		if round_no>2 and not await wait_transfer():return
		var before:int=g.tally
		var left=q.left_target
		var right=q.right_target
		if round_no==2:
			await step(180)
			check(q.active and q.beat==10 and q.left_target==left and q.right_target==right and g.tally==before,"direction choice does not time out or change sides")
		if not left or not right:
			transfer(not left,pad)
			await step(2)
			check(q.beat==10 and q.round_no==round_no-1 and g.tally==before,"an unavailable side cannot select another target")
		var choose_left:bool=left!=null and (not right or (round_no%2==0)==first_side)
		var victim=left if choose_left else right
		if not check(victim!=null and not victim.down,"selected direction has a live target"):return
		seen[victim]=true
		transfer(choose_left,pad)
		await step(2)
		if not check(q.active and q.round_no==round_no and q.target==victim and g.tally==before,"direction trigger advances one foe without adding an input"):return
		if not to_end:
			for tick in 320:
				if not q.active:break
				await step()
			check(not q.active and not g.cue and not victim.down and g.tally==before,"missing a timed pursuit ends it before KO")
			return
		var order:PackedStringArray=[]
		for i in range(1,5):
			if not await wait_prompt(i,round_no):return
			if not check(q.target==victim and not victim.down and q.KEYS[i] in FACE and q.PAD[i]==FACE[q.KEYS[i]],"new follow-up face prompt matches its input"):return
			var key:String=q.KEYS[i]
			order.append(key)
			if i==1:
				check(q.beat_window()<=previous_window and q.beat_gap()==(2 if round_no<4 else 1),"difficulty advances in round %d"%round_no)
				previous_window=q.beat_window()
			hit(key,pad)
			await step(2)
			check(q.last_sync and g.tally==before+i and q.streak==before+i,"transfer preserves the rhythm streak on input %d"%g.tally)
			check(g.anim==expected_clip(SKY,i+5,key),"real pursuit clip "+g.anim+" for "+key)
		orders[",".join(order)]=true
		for tick in 100:
			if victim.down:break
			await step()
		check(victim.down and g.kills==round_no,"four successful prompts defeat enemy %d"%round_no)
		pad=not pad
	if not await wait_transfer():return
	check(seen.size()<g.kills and q.round_no==8,"respawned fighters can be selected beyond seven KOs")
	check(previous_window<first_window,"later targets demand tighter timing")
	tap(JOY_BUTTON_DPAD_DOWN if pad else KEY_ESCAPE,pad)
	await step(4)
	check(not q.active and not g.cue and g.tally==37 and g.kills==8,"manual release after seven transfers, no extra QTE")

func interruptions():
	await prime()
	tap(KEY_I,false)
	tap(KEY_O,false)
	check(not g.shock.active and g.foes[0].execution==1.,"legacy single-key bypasses disabled")
	await enter(3,true,true)
	if not await wait_prompt(1):return
	tap(JOY_BUTTON_START)
	var age:float=g.cue_age
	var beat_before:float=g.shock.beat_left()
	await step(38)
	check(g.paused and g.cue_age==age and is_equal_approx(g.shock.beat_left(),beat_before),"pause freezes action and rhythm timing")
	tap(JOY_BUTTON_START)
	var phase:float=g.shock.rhythm_phase()
	var cycles:=0
	for tick in 260:
		await step()
		var now:float=g.shock.rhythm_phase()
		if now<phase-.5:cycles+=1
		phase=now
	check(cycles>=2 and g.shock.beat==1,"rhythm continues during a held slow-motion prompt")
	tap(JOY_BUTTON_A)
	tap(JOY_BUTTON_X)
	await step(4)
	check(g.shock.beat==1 and g.tempo<1. and not g.jumps and g.shock.wrong>0. and g.tally==0,"late and wrong buttons cannot release hold")
	press(JOY_BUTTON_Y,true,true)
	if not await wait_prompt(2):return
	await step(105)
	check(g.shock.successes==1 and g.tally==1 and g.shock.streak==0,"held input cannot repeat, late loses timing bonus only")
	press(JOY_BUTTON_Y,true,false)
	tap(JOY_BUTTON_DPAD_DOWN)
	await step(5)
	check(not g.shock.active and not g.trial and not g.cue and g.tempo==1.,"D-pad exit restores control without starting trial")
	tap(JOY_BUTTON_X)
	check(g.move==1,"punch immediately available after exit")
	await prime()
	await enter(2,false)
	await step(9)
	tap(KEY_ESCAPE,false)
	check(not g.shock.active and not g.paused and not g.eyes.visible and not (g.foes[0].rig.body.layers&8),"cancel during intro restores target layers")
	await prime(true)
	await enter(3)
	if not await wait_prompt(1):return
	var remaining:float=g.time_left
	await step(120)
	check(absf(remaining-g.time_left-2.)<.035,"time trial stays on wall time")
	g.time_left=.03
	await step(6)
	check(g.end==-1 and not g.shock.active and g.tempo==1.,"trial expiry interrupts execution")
	await prime()
	await enter(2)
	await step(19)
	g.reset_round(false)
	await step(2)
	check(not g.shock.active and not g.eyes.visible and not g.cue and not g.tally,"reset cleans up live panel and prompts")
	await prime()
	await enter(SKY)
	for i in range(1,5):
		if not await wait_prompt(i):return
		hit(INTRO[i],true)
	if not await wait_prompt(5):return
	await step(175)
	for face in FACE:hit(face,true)
	check(g.shock.beat==5 and not g.shock.branch and g.tally==4 and g.tempo<1. and g.shock.wrong>0.,"waiting or pressing face buttons at the fork never chooses a default")
	hit("K",true)
	if not await wait_prompt(6):return
	check(g.shock.branch==DROP and not g.foes[0].down and g.shock.streak==0,"late R1 still branches from launch to ground pursuit")
	await step(150)
	hit("G",true)
	hit("B",true)
	check(g.shock.beat==6 and g.shock.branch==DROP and g.shock.wrong>0. and g.tally==5,"second section waits through wrong inputs")
	tap(JOY_BUTTON_DPAD_DOWN)
	await step(6)
	check(not g.shock.active and not g.trial and not g.cue and g.tempo==1. and g.tally==5 and not g.kills,"cancelling after the fork gives no KO")

func run():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	g.enemies_attack=false # Isolate input timing from enemy AI. Route and boss suites test live attacks.
	await step(10)
	for kind in [SKY,DROP]:
		for choice in [SKY,DROP]:
			for pad in [true,false]:
				await branch(kind,choice,pad)
	check(orders.size()>1,"follow-ups vary across targets without requiring a permutation")
	await interruptions()
	print("SHOCK_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	await preload("res://qa/release_fight.gd").finish(g)
	quit(1 if failed else 0)
