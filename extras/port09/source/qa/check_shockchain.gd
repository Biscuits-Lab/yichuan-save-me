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

func keyboard(code:Key):
	for down in [true,false]:
		var key:=InputEventKey.new()
		key.keycode=code
		key.physical_keycode=code
		key.pressed=down
		send(key)

func tap(code:int,primary:=true):
	press(code,primary,true)
	press(code,primary,false)

const SKY:=2
const DROP:=3
# Each passage introduces a pattern before the fully random rounds.
const FACE:={"G":"□","J":"△","jump":"×","shift":"○"}
const PAD:={"G":JOY_BUTTON_X,"J":JOY_BUTTON_Y,"jump":JOY_BUTTON_A,"shift":JOY_BUTTON_B}
var patterns:=[{}, {}, {}, {}, {}]
var repeats:=[false,false,false,false,false]
var previous_due:=0.

func hit(key:String,primary:bool):
	if key in ["B","K"]:
		trigger(key=="B",primary)
		return
	tap(PAD[key],primary)

func transfer(left:bool,primary:bool):
	tap(JOY_BUTTON_LEFT_SHOULDER if left else JOY_BUTTON_RIGHT_SHOULDER,primary)

func trigger(left:bool,primary:=true):
	for value in [.95,0.]:
		var event:=InputEventJoypadMotion.new()
		event.axis=JOY_AXIS_TRIGGER_LEFT if left else JOY_AXIS_TRIGGER_RIGHT
		event.axis_value=value
		send(event,primary)

func record_passage(index:int,order:PackedStringArray):
	var label:=",".join(order)
	patterns[index][label]=true
	for i in range(1,order.size()):
		if order[i]==order[i-1]:repeats[index]=true
	if not check(order.size()==4,"four face inputs "+label):return
	var distinct:={}
	for key in order:distinct[key]=true
	match index:
		0:check(label=="J,J,J,J","opening always teaches four triangle punches")
		1:check(distinct.size()==2 and order[0]==order[1] and order[2]==order[3],"second passage uses two distinct pairs, AABB")
		2:check(distinct.size()==2 and order[0]==order[2] and order[1]==order[3],"first relay alternates two keys, ABAB")
		3:check(distinct.size()==3 and order[0]==order[3],"second relay returns to the first of three keys, ABCA")

func matching_clip(i:int)->bool:
	var families:={"□":["Press","A3","Aerial"],"△":["Hammer","Reap"],"×":["K1","K2"],"○":["K3"]}
	var symbol:String=g.shock.PAD[i]
	if families.has(symbol) and g.anim not in families[symbol]:return false
	return g.anim==g.shock.track[i][1] and not g.anim.is_empty() and g.anim!="Guard" and g.history.back()==g.anim

func fullscreen_off(victim)->bool:
	if g.eyes.visible or g.eyes.mode or (victim.rig.body.layers&8):return false
	for view in g.eyes.execution.views:
		if view.render_target_update_mode!=SubViewport.UPDATE_DISABLED:return false
	return true

func prime(trial:=false):
	g.reset_round(trial)
	await step(7)
	tap(JOY_BUTTON_X)
	await step(15)
	tap(JOY_BUTTON_X)
	await step(23)
	check(g.foes[0].execution==1. and not g.shock.active and g.tally==0 and g.tempo==1.,"two clean punches fill only the first gauge without slowing")
	check(g.foes[1].execution==0. and g.foes[2].execution==0.,"nearby enemies keep their own gauges")

# Branch tests isolate the internal opener. Actual face-button entry is
# checked by automatic() and the end-to-end route, with no manual chords.
func enter(kind:int):
	var entered:bool=g.special_input(kind)
	check(entered and g.shock.active and g.shock.kind==kind and g.shock.target==g.foes[0],"internal opener %d keeps the intended target"%kind)
	check(not g.dash and not g.jumps and not g.move and g.foes[0].execution==0.,"opener spends one bar without leaking a normal action")
	await step()

func wait_prompt(i:int,round_no:=1)->bool:
	var q=g.shock
	var prior:int=i-1 if round_no==1 else 9+(round_no-2)*4+i-1
	for k in 240:
		if not q.active or q.round_no!=round_no or not q.target or q.target.down:
			return check(false,"lost live target in round %d beat %d, %s"%[round_no,i,g.history])
		if q.beat==i and q.beat_left()<=.04:
			var left:float=q.beat_left()
			var phase:float=q.rhythm_phase()
			check(q.beat_window()>0. and absf(left)<q.beat_window() and phase>=0. and phase<=1., "inside beat window, seconds %.3f phase %.3f"%[left,phase])
			if i>1 and q.streak==prior:
				var interval:float=(q.due-previous_due)/g.BEAT_SEC
				check(absf(interval-float(q.beat_gap()))<.02,"input cadence %.2f music beats"%interval)
			previous_due=q.due
			return check(g.tally==prior and g.pursuing() and g.tempo<1., "slow motion in round %d beat %d"%[round_no,i])
		await step()
	return check(false,"expected round %d beat %d in %s"%[round_no,i,g.history])

func wait_transfer()->bool:
	var q=g.shock
	for k in 210:
		if q.beat==10 or not q.active:break
		await step()
	return check(q.active and q.beat==10 and q.target.down and (q.left_target!=null or q.right_target!=null),"KO opens a directional choice when a living enemy remains")

func wait_stun(victim)->bool:
	var q=g.shock
	var before:int=g.kills
	for tick in 150:
		if q.beat==10 or not q.active or victim.down or q.final_ink!=0.:break
		await step()
	return check(q.active and q.beat==10 and q.target==victim and victim.dazed>0. and not victim.down and victim.hp>0. and g.kills==before and q.final_ink==0.,"last timed strike stuns without a KO or final ink")

func finish_stunned(victim,launch:bool,primary:bool)->bool:
	var q=g.shock
	var before:int=g.tally
	var kills:int=g.kills
	trigger(launch,primary)
	if not check(q.active and q.beat==0 and g.tally==before,"finisher commits without adding a rhythm input"):return false
	for tick in 100:
		if q.final_ink!=0. or not q.active:break
		await step()
	check(q.final_ink>0. if launch else q.final_ink<0.,"ink follows the final trigger independently of beat five")
	return check(victim.down and g.kills==kills+1 and g.tally==before,"one deliberate KO on finisher contact")

func switch_while_stunned(victim,primary:bool):
	var q=g.shock
	var left:bool=q.left_target!=null
	var next=q.left_target if left else q.right_target
	if not check(next!=null and next!=victim and victim.dazed>0.,"stunned target can be left alive"):return
	transfer(left,primary)
	await step(2)
	check(q.active and q.round_no==2 and q.target==next and g.tally==9 and not g.kills,"direct transfer starts the next pursuit without a finisher")
	check(not victim.down and victim.dazed>0. and victim.hp>0.,"old target remains alive and stunned during transfer")
	if not await wait_prompt(1,2):return
	check(next.air>.1 and q.branch==SKY,"the new target is launched on transfer")
	tap(JOY_BUTTON_DPAD_DOWN,primary)
	for tick in 420:
		if victim.dazed<=0.:break
		await step()
	check(not q.active and not victim.down and victim.hp>0. and not victim.dazed and not g.kills and not g.riposte_time,"abandoned target recovers without a KO or counter")

func nearest_side(left:bool):
	var nearest
	for foe in g.foes:
		if foe.down or foe.bound or foe==g.shock.target:continue
		var offset:Vector3=foe.position-g.player.position
		if (offset.dot(g.player.basis.x)<0.)!=left:continue
		if not nearest or offset.length_squared()<nearest.position.distance_squared_to(g.player.position):
			nearest=foe
	return nearest

func branch(kind:int,choice:int,primary:bool):
	await prime()
	var bot=g.foes[0]
	var q=g.shock
	var order:PackedStringArray=[]
	await enter(kind)
	await step(12)
	check(q.round_no==1 and q.target==bot and fullscreen_off(bot),"regular rhythm opener keeps gameplay visible without portrait cameras")
	check(not g.special_input(1) and not g.special_input(3),"no repeated activation")
	for i in range(1,10):
		if not await wait_prompt(i):return
		if not check(q.target==bot and q.kind==kind and bot.execution==0. and g.kills==0 and bot.hp>0. and q.final_ink==0., "same living victim through beat %d with no gauge farming"%i):return
		if i==1:check(fullscreen_off(bot),"first prompt neither renders full-screen panels nor changes target layers")
		var key:String=g.cue_key
		if i==5:
			check(g.cue_key=="B/K" and not q.branch and q.PAD[i]=="L2/R2","no preselected trigger")
			var guard:int=JOY_BUTTON_RIGHT_SHOULDER
			press(guard,primary,true)
			check(g.guarding and q.beat==5 and not q.branch and g.tally==4,"guard at the fork cannot commit a trigger")
			press(guard,primary,false)
			tap(JOY_BUTTON_LEFT_SHOULDER,primary)
			check(g.evade_time>0 and not g.guarding and q.beat==5 and not q.branch and g.tally==4,"evade at the fork cannot commit a trigger")
			key="B" if choice==SKY else "K"
		else:
			if not check(key in FACE and q.KEYS[i]==key and q.PAD[i]==FACE[key],"live face prompt %d is %s"%[i,key]):return
			order.append(key)
			if i==4 or i==9:
				record_passage(0 if i==4 else 1,order)
				order.clear()
		if i==6:
			check(q.branch==choice and not bot.down and not q.landed and not g.relay_t,"trigger %d starts pursuit instead of scoring a KO"%choice)
			if choice==SKY:check(bot.air>.2 and g.player.position.y>bot.position.y+.2,"L2 lifts both fighters before pursuit")
			else:check(bot.air==0. and bot.landed>0 and not q.landed,"R2 grounds the victim without triggering the final landing")
		hit(key,primary)
		check(g.pad.device==(0 if primary else 1),"active gamepad owns the prompt")
		await step(2)
		check(g.tally==i and q.beat==0 and q.last_sync and q.streak==i,"on-beat input advances streak to %d"%i)
		check(matching_clip(i),"real strike clip for "+key+" is "+g.anim)
	if not await wait_stun(bot):return
	check(g.tally==9 and q.streak==9 and not g.kills,"nine accurate presses award a finisher choice")
	if kind==DROP and choice==SKY:
		await switch_while_stunned(bot,primary)
		return
	await step(90)
	check(q.beat==10 and bot.dazed>0. and not bot.down and not g.riposte_time,"stunned choice waits without automatic punishment")
	var launch:bool=(choice==SKY)==primary
	if not await finish_stunned(bot,launch,primary):return
	var start:Vector3=bot.position
	var before_landing:int=bot.landed
	if not await wait_transfer():return
	for k in 180:
		if bot.air==0.:break
		await step()
	check(bot.landed>before_landing and bot.air==0.,"victim lands before next pursuit")
	if launch:check(not q.landed and bot.position.distance_to(start)>2.5,"uppercut sends the victim beyond close range")
	else:check(q.landed and bot.landed==before_landing+1,"diving finisher slams down once")
	if kind==choice:
		await continue_chain(choice==SKY,primary)
	else:
		tap(JOY_BUTTON_DPAD_DOWN,primary)
		await step(4)
		check(not q.active and not g.paused and not g.trial and not g.cue and g.tempo==1. and g.tally==9,"direction choice can be declined without a phantom follow-up")

func continue_chain(to_end:bool,primary:bool):
	var q=g.shock
	var first_window:float=q.beat_window()
	var first_side:=primary
	var previous_window:float=first_window
	# Practice targets respawn. Continue past the original seven to catch
	# accidental caps, then explicitly decline another pursuit.
	var seen:={g.foes[0]:true}
	for round_no in range(2,9):
		if round_no>2 and not await wait_transfer():return
		var before:int=g.tally
		var left=q.left_target
		var right=q.right_target
		check(left==nearest_side(true) and right==nearest_side(false),"both shoulders select the closest living enemy on that side")
		if round_no==2:
			await step(180)
			check(q.active and q.beat==10 and q.left_target==left and q.right_target==right and g.tally==before and g.riposte_time==0.,"direction choice does not time out or change sides")
		if not left or not right:
			transfer(not left,primary)
			await step(2)
			check(q.beat==10 and q.round_no==round_no-1 and g.tally==before,"an unavailable side cannot select another target")
		var choose_left:bool=left!=null and (not right or (round_no%2==0)==first_side)
		var victim=left if choose_left else right
		if not check(victim!=null and not victim.down,"selected direction has a live target"):return
		seen[victim]=true
		transfer(choose_left,primary)
		await step(2)
		if not check(q.active and q.round_no==round_no and q.target==victim and g.tally==before,"direction shoulder advances one foe without adding an input"):return
		check(q.branch==SKY,"both transfers start with a launcher")
		if not to_end:
			if not await wait_prompt(1,round_no):return
			await missed_beat(victim,"",primary)
			check(q.active and q.target==victim and not victim.down and g.tally==before+1 and q.round_no==round_no,"pursuit resumes on the same foe and registers the retried tap once")
			return
		var order:PackedStringArray=[]
		for i in range(1,5):
			if not await wait_prompt(i,round_no):return
			if not check(q.target==victim and not victim.down and q.KEYS[i] in FACE and q.PAD[i]==FACE[q.KEYS[i]],"new follow-up face prompt matches its input"):return
			var key:String=q.KEYS[i]
			order.append(key)
			if i==1:
				check(q.beat_window()<=previous_window and q.beat_gap()==(2 if round_no<6 else 1),"difficulty advances in round %d"%round_no)
				previous_window=q.beat_window()
				check(victim.air>.15,"transferred target is airborne at the first prompt")
			hit(key,primary)
			await step(2)
			check(q.last_sync and g.tally==before+i and q.streak==before+i,"transfer preserves the rhythm streak on input %d"%g.tally)
			check(matching_clip(i),"real pursuit clip "+g.anim+" for "+key)
		record_passage(mini(4,round_no),order)
		if not await wait_stun(victim):return
		if not await finish_stunned(victim,round_no%2==0,primary):return
		check(g.kills==round_no,"four prompts then a trigger finish target %d"%round_no)
		primary=not primary
	if not await wait_transfer():return
	check(seen.size()<g.kills and q.round_no==8,"respawned fighters can be selected beyond seven KOs")
	check(previous_window<first_window,"later targets demand tighter timing")
	tap(JOY_BUTTON_DPAD_DOWN,primary)
	await step(4)
	check(not q.active and not g.cue and g.tally==37 and g.kills==8,"manual release after seven transfers, no extra QTE")

func missed_beat(victim,defense:="",primary:=true,lethal:=false):
	var q=g.shock
	var before:int=g.tally
	var prior_hp:float=g.life
	var grace:float=q.grace()
	var index:int=q.beat
	var round_no:int=q.round_no
	var streak:int=q.streak
	var chain:int=g.chain
	var meter:float=g.style.meter
	var branch_before:int=q.branch
	var foe_hp:float=victim.hp
	var prior_due:float=q.due
	var prior_key:String=g.cue_key
	var prior_icon:String=q.PAD[index]
	var prior_track:Array=q.KEYS.duplicate()
	for tick in 50:
		if not q.active or q.beat_left()<=-grace+.04:break
		await step()
	if not check(q.active and q.target==victim and g.tally==before and g.riposte_time==0. and g.life==prior_hp,"no punishment before the timing window closes"):return
	for tick in 8:
		if not q.active or g.riposte_time>0.:break
		await step()
	if not check(q.active and q.beat==0 and q.retry_beat==index and g.riposte_time>0. and g.riposte_target==victim and not victim.down and not g.cue and g.tally==before,"timeout schedules a counter and saves only the missed beat"):return
	var retry_key:String="B" if prior_key=="B/K" else prior_key
	hit(retry_key,primary)
	check(not q.beat and q.retry_beat==index and not g.cue and g.tally==before and not g.move,"input during retaliation cannot prefill the retry")
	if index==5:
		var time_left:float=g.riposte_time
		tap(JOY_BUTTON_START)
		await step(24)
		check(g.paused and is_equal_approx(g.riposte_time,time_left) and q.retry_beat==index and not q.branch,"pausing during a missed fork keeps both choices open")
		tap(JOY_BUTTON_START)
	var attackers:={}
	var damage_events:=0
	var current:float=g.life
	var defended:=false
	var attempted:=false
	var guard:int=JOY_BUTTON_RIGHT_SHOULDER if defense=="R1" else JOY_BUTTON_LEFT_SHOULDER
	var feedback:="闪避成功" if defense=="R1" else "格挡成功"
	if defense=="L1":
		check(g.riposte_due-g.music_time>.14,"early left guard starts outside the perfect counter window")
		press(guard,primary,true)
		attempted=true
		check(g.reply_guard>0. and g.pad.held.has(guard) and q.retry_beat==index and not g.evade_time and not g.dash,"early L1 guards instead of dodging or instantly stunning")
	for tick in 240:
		await step()
		for foe in g.foes:
			if foe.attack>0.:attackers[foe]=true
		if defense=="R1" and not attempted and g.riposte_due-g.music_time<=.215:
			attempted=true
			check(g.riposte_due-g.music_time>=.19,"ordinary R1 is tapped about 200 ms early")
			tap(guard,primary)
			check(g.evade_time>0. and not g.guarding and not g.move and not victim.dazed and q.retry_beat==index,"early R1 evades without committing a counterattack")
		if defense and not defended and g.defense_t>0. and g.defense_text==feedback:
			defended=true
			if defense=="L1":press(guard,primary,false)
		if g.life<current:
			damage_events+=1
			current=g.life
		if g.end or not q.active or q.beat:break
	if defense=="L1" and not defended:press(guard,primary,false)
	check(attackers.size()==1 and attackers.has(victim),"only the missed target attacks")
	if lethal:
		await step(12)
		check(damage_events==1 and g.life==0. and g.end==-1 and not q.active and not g.cue and not g.riposte_time,"lethal retaliation ends combat and never reopens the prompt")
		return
	if defense:
		check(attempted and defended and not damage_events and g.life==prior_hp,"%s prevents all damage, primary=%s"%[defense,primary])
	else:
		check(damage_events==1 and is_equal_approx(g.life,prior_hp-(21. if victim.champion else 14.)) and g.life>0.,"one retaliatory blow, life %.1f -> %.1f"%[prior_hp,g.life])
	check(not g.enemies_attack and g.riposte_time==0. and not victim.attack and not g.riposte_target,"target returns to passive mode")
	if not check(q.active and q.beat==index and not q.retry_beat and q.target==victim and q.round_no==round_no and q.branch==branch_before,"same round, branch, target and note return after retaliation"):return
	check(g.cue and g.cue_key==prior_key and q.PAD[index]==prior_icon and q.KEYS==prior_track and q.due>prior_due and q.beat_left()>0.,"retry is rescheduled with the identical prompt and remaining inputs")
	check(g.tally==before and q.streak==streak and g.chain==chain and victim.hp==foe_hp and not victim.down,"counter preserves input count, streak, hit chain and target health")
	check(g.style.meter>=meter if defense else is_equal_approx(g.style.meter,meter),"counter does not reduce style")
	# A retry starts a new bar, so only subsequent prompts use the old cadence check.
	for tick in 120:
		if not q.active or q.beat!=index or q.beat_left()<=.03:break
		await step()
	if not check(q.active and q.beat==index and absf(q.beat_left())<q.beat_window() and g.pursuing() and g.tempo<1.,"retry reaches a playable slow-motion beat"):return
	if defense:check(not g.guarding and not g.reply_guard and not g.pad.held.has(guard) and not g.evade_time and not g.move and not g.dash,"defensive state clears without leaking a move")
	previous_due=q.due
	hit(retry_key,primary)
	await step(2)
	if not check(q.active and q.successes==index and not q.beat and g.tally==before+1 and q.streak==streak+1 and q.last_sync,"retried input advances exactly once and continues PERFECT"):return
	check(matching_clip(index),"retried input plays its original attack")
	if index==q.last_index():
		await wait_stun(victim)
	else:
		if not await wait_prompt(index+1,round_no):return
		check(g.chain==chain+1 and not g.riposte_time and g.life==minf(g.MAX_LIFE,current+3.),"next prompt follows one hit and a single PERFECT heal, without a second counter")

func perfect_counter(transfer_away:bool):
	await prime()
	await enter(SKY)
	var q=g.shock
	var victim=g.foes[0]
	var primary:=not transfer_away
	if not await wait_prompt(1):return
	if transfer_away:
		hit(g.cue_key,primary)
		if not await wait_prompt(2):return
	var before:int=g.tally
	var life:float=g.life
	for frame in 100:
		if q.retry_beat or not q.active:break
		await step()
	if not check(q.active and q.retry_beat==before+1 and g.riposte_target==victim,"missed note exposes a timed L1 counter"):return
	# Cover both sides of the timing window with a tap rather than a held guard.
	var lead:float=-.09 if transfer_away else .10
	for frame in 160:
		if not q.active or g.riposte_due-g.music_time<=lead:break
		await step()
	if not check(q.active and victim.attack>0. and absf(g.riposte_due-g.music_time)<.14,"L1 tap is inside the counter window"):return
	tap(JOY_BUTTON_LEFT_SHOULDER,primary)
	if not check(q.active and q.beat==10 and not q.retry_beat and victim.dazed>0. and not victim.down and q.target==victim,"perfect L1 instantly stuns the attacker and opens a choice"):return
	await step(45)
	check(g.tally==before and g.life==life and not g.kills and not g.riposte_time and not victim.attack and not g.evade_time and not g.guarding,"perfect guard grants no phantom input or delayed counter")
	if transfer_away:
		var left:bool=q.left_target!=null
		var next=q.left_target if left else q.right_target
		if not check(next!=null,"perfect guard offers a visible relay"):return
		transfer(left,primary)
		await step(2)
		check(q.active and q.round_no==2 and q.target==next and not victim.down and g.tally==before and not g.kills,"perfect guard permits a transfer without killing the attacker")
	else:
		if not await finish_stunned(victim,true,primary):return
		check(before==0 and g.tally==0 and g.kills==1,"even the first missed note can turn into a finisher")

func automatic():
	check(g.auto_music and not g.intro_active,"intro skipped, automatic music enabled by default")
	check(is_equal_approx(g.normal_damage_scale,.20),"normal hits default to one fifth damage")
	for third in [JOY_BUTTON_X,JOY_BUTTON_Y]:
		await prime()
		var foe=g.foes[0]
		check(g.contacts==2 and g.chain==2 and not g.shock.active,"two hits leave an optional manual execution")
		tap(third)
		for tick in 88:
			if g.shock.active:break
			await step()
		if not check(g.shock.active and g.shock.target==foe and g.contacts==3 and g.tally==0,"third confirmed hit automatically triggers rhythm"):return
		check(fullscreen_off(foe),"automatic entry does not open a full-screen cut-in")
		if third==JOY_BUTTON_Y:
			check(foe.max_hp==18. and is_equal_approx(foe.hp,17.1) and not foe.down and not g.kills,"two light punches plus one heavy deal 0.9 damage before automatic music")
		else:
			check(foe.hp>.15 and not foe.down,"the third light strike interrupts the remaining two-hit animation")
		if not await wait_prompt(1):return
		hit(g.cue_key,true)
		if not await wait_prompt(2):return
		check(g.tally==1 and g.shock.streak==1 and g.contacts==4,"auto opener accepts the live face prompt once")
		tap(JOY_BUTTON_DPAD_DOWN)
		await step(4)
		check(not g.shock.active and not g.trial and g.riposte_time==0. and not g.kills,"manual cancel cannot schedule a riposte or KO")
	# Pre-wound the foe, then let the combo window expire between heavy punches.
	g.reset_round(false)
	await step(8)
	var worn=g.foes[0]
	worn.hp=12.*g.normal_damage_scale # 2.4 HP before four scaled heavy punches
	for i in 4:
		tap(JOY_BUTTON_Y)
		await step(ceili(g.combo_grace*60.)+55)
	check(not g.shock.active and g.chain==0 and is_equal_approx(worn.hp,.48),"four isolated heavy punches leave a living weakened target")
	for button in [JOY_BUTTON_X,JOY_BUTTON_X,JOY_BUTTON_Y]:
		tap(button)
		await step(19)
	for tick in 65:
		if g.shock.active:break
		await step()
	check(g.shock.active and g.shock.target==worn and worn.hp>0. and worn.hp<=.061 and not worn.down and not g.kills,"lethal third hit still preserves a sliver for the music chain")
	await prime()
	await step(ceili(g.combo_grace*60.)+35)
	check(not g.chain and g.life==g.MAX_LIFE and not g.foes[0].attack,"idle time clears the string and enemies remain passive")
	tap(JOY_BUTTON_X)
	await step(30)
	check(g.contacts==3 and g.chain==1 and not g.shock.active,"third lifetime contact outside the combo never auto-starts")

func interruptions():
	await prime()
	for code in [KEY_I,KEY_O]:keyboard(code)
	check(not g.shock.active and g.foes[0].execution==1.,"legacy single-key bypasses disabled")
	await enter(DROP)
	for tick in 100:
		if g.shock.beat==1:break
		await step()
	if not check(g.shock.beat==1 and g.shock.beat_left()>g.shock.early_limit() and is_equal_approx(g.shock.grace(),.46),"first prompt opens ahead of the input window and allows 460 ms after the beat"):return
	check(is_equal_approx(g.shock.early_limit(),.30) and is_equal_approx(g.shock.beat_window(),.145),"opening allows 300 ms early and a 145 ms PERFECT radius")
	var expected:String=g.cue_key
	keyboard(KEY_J)
	check(g.shock.active and g.shock.beat==1 and not g.tally and not g.paused,"early keyboard input cannot prefill a music prompt")
	hit(expected,true)
	check(g.shock.beat==1 and not g.tally and not g.riposte_time,"an early correct input cannot prefill the beat")
	if not await wait_prompt(1):return
	tap(JOY_BUTTON_START)
	var age:float=g.cue_age
	var beat_before:float=g.shock.beat_left()
	await step(38)
	check(g.paused and g.cue_age==age and is_equal_approx(g.shock.beat_left(),beat_before),"pause freezes action and rhythm timing")
	tap(JOY_BUTTON_START)
	hit("G" if expected!="G" else "J",true)
	await step(2)
	check(g.shock.beat==1 and g.shock.wrong>0. and not g.tally and g.riposte_time==0.,"wrong button neither advances nor triggers an early attack")
	await missed_beat(g.foes[0])
	await prime()
	await enter(SKY)
	if not await wait_prompt(1):return
	hit("J" if g.cue_key=="G" else "G",false)
	check(g.shock.beat==1 and g.shock.wrong>0. and not g.riposte_time,"wrong key leaves time to correct")
	await step(ceili((g.shock.beat_left()+g.shock.beat_window()+.05)*60.))
	check(g.shock.beat_left() < -g.shock.beat_window() and g.shock.beat_left()>-g.shock.grace(),"late but still recoverable")
	var held:int=PAD[g.cue_key]
	press(held,false,true)
	if not await wait_prompt(2):return
	check(g.shock.successes==1 and g.tally==1 and g.shock.streak==0 and g.riposte_time==0.,"a late key advances once, without perfect credit or punishment")
	press(held,false,false)
	tap(JOY_BUTTON_DPAD_DOWN,false)
	await step(5)
	check(not g.shock.active and not g.paused and not g.cue and g.tempo==1. and not g.riposte_time,"D-pad down restores control without a penalty")
	tap(JOY_BUTTON_X)
	check(g.move==1,"punch immediately available after exit")
	await prime()
	await enter(SKY)
	await step(9)
	keyboard(KEY_ESCAPE)
	check(not g.shock.active and not g.paused and fullscreen_off(g.foes[0]),"Escape cancels rhythm without opening a second menu")
	await prime(true)
	await enter(DROP)
	if not await wait_prompt(1):return
	var remaining:float=g.time_left
	await step(11)
	check(absf(remaining-g.time_left-11./60.)<.02 and g.shock.active,"time trial stays on wall time")
	g.time_left=.03
	await step(6)
	check(g.end==-1 and not g.shock.active and g.tempo==1. and not g.riposte_time,"trial expiry interrupts execution without attacking")
	await prime()
	await enter(SKY)
	await step(19)
	g.reset_round(false)
	await step(2)
	check(not g.shock.active and fullscreen_off(g.foes[0]) and not g.cue and not g.tally,"reset leaves no full-screen panel or prompt")
	for miss in [5,6,7,9]:
		await prime()
		await enter(SKY)
		for i in range(1,miss):
			if not await wait_prompt(i):return
			var fork:="B" if miss==7 else "K"
			hit(fork if i==5 else g.cue_key,true)
		if not await wait_prompt(miss):return
		if miss==5:
			for face in FACE:hit(face,true)
			check(g.shock.beat==5 and not g.shock.branch and g.tally==4 and not g.riposte_time and g.shock.wrong>0.,"face buttons cannot select a trigger or force an attack")
		elif miss==6:
			hit("B",true)
			check(g.shock.beat==6 and g.shock.branch==DROP and g.shock.wrong>0. and g.tally==5 and not g.riposte_time,"wrong trigger cannot reroute a continuation")
		elif miss==7:
			check(g.shock.branch==SKY and g.foes[0].air>.2 and g.player.position.y>g.foes[0].position.y+.2,"both fighters airborne before dropping beat seven")
		await missed_beat(g.foes[0])
	for primary in [true,false]:
		for defense in ["R1","L1"]:
			await prime()
			await enter(DROP)
			if not await wait_prompt(1):return
			await missed_beat(g.foes[0],defense,primary)
	await perfect_counter(false)
	await perfect_counter(true)
	await prime()
	await enter(SKY)
	if not await wait_prompt(1):return
	g.life=1.
	await missed_beat(g.foes[0],"",true,true)

func boss_counter():
	for defense in ["","L1"]:
		g.route=1
		g.reset_round(false)
		g.spawn_enemy(g.player.position+Vector3.FORWARD*1.2,true)
		var victim=g.elite
		g.locked=victim
		await step(8)
		g.shock.begin(SKY,victim)
		if not await wait_prompt(1):return
		var life:float=g.life
		await missed_beat(victim,defense)
		check(g.life==life-(18. if defense.is_empty() else 0.),"boss uses 21-point palm, then the perfect retry heals 3")

const KB:={"G":KEY_G,"J":KEY_J,"jump":KEY_SPACE,"shift":KEY_SHIFT,"B":KEY_B,"K":KEY_K}
func keyboard_defenses():
	for key in [KEY_F,KEY_Z]:
		g.route=0
		await prime()
		await enter(SKY)
		if not await wait_prompt(1):return
		var victim=g.shock.target
		var hp:float=g.life
		for tick in 180:
			if g.riposte_target and g.riposte_due-g.music_time<.025:break
			await step()
		if not check(g.shock.retry_beat==1 and g.riposte_target==victim and absf(g.riposte_due-g.music_time)<g.PARRY_WINDOW,"keyboard counter enters the same live window"):return
		keyboard(key)
		if key==KEY_F:
			check(g.shock.active and g.shock.beat==10 and victim.dazed>0. and not g.flight.active,"F perfectly guards and stuns")
		else:
			check(g.flight.active and g.flight.target==victim and not g.flight.taps and not g.shock.active,"Z starts flight without a phantom tap")
		check(g.life==hp and not g.riposte_target and not g.tally,"keyboard response takes no damage or extra rhythm credit")
		if key==KEY_Z:
			await step(24)
			keyboard(KEY_G)
			check(g.flight.active and g.flight.taps==1 and not g.move,"G continues flight without starting an ordinary strike")

func keyboard_chain():
	g.route=0
	await prime()
	await enter(SKY)
	var victim=g.foes[0]
	for index in range(1,10):
		if not await wait_prompt(index):return
		keyboard(KEY_B if index==5 else KB[g.cue_key])
		check(not g.pad.active and g.tally==index and g.shock.last_sync,"keyboard note %d"%index)
	if not await wait_stun(victim):return
	keyboard(KEY_K)
	if not await wait_transfer():return
	var left:bool=g.shock.left_target!=null
	var next=g.shock.left_target if left else g.shock.right_target
	keyboard(KEY_Q if left else KEY_E)
	await step(2)
	check(g.shock.active and g.shock.target==next and g.shock.round_no==2 and g.kills==1,"keyboard selects a live follow-up")
	keyboard(KEY_ESCAPE)
	await step(3)
	check(not g.shock.active and not g.paused,"keyboard leaves follow-up")

func run():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	g.skip_intro()
	await step(10)
	# Fix only the test RNG so repeated-button coverage is deterministic.
	g.shock.rng.seed=47021
	await automatic()
	g.auto_music=false
	for kind in [SKY,DROP]:
		for choice in [SKY,DROP]:
			for primary in [true,false]:
				await branch(kind,choice,primary)
	check(patterns[0].size()==1 and patterns[0].has("J,J,J,J"),"all starters and both gamepads share the same first lesson")
	check(patterns[1].size()>1 and repeats[1],"second passage draws different pairs across activations")
	check(not patterns[2].is_empty() and not patterns[3].is_empty(),"both guided relay stages played")
	check(patterns[4].size()>1 and repeats[4],"round four onward permits arbitrary repeats")
	await interruptions()
	await keyboard_defenses()
	await keyboard_chain()
	await boss_counter()
	print("SHOCK_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	await preload("res://qa/release_fight.gd").finish(g)
	quit(1 if failed else 0)
