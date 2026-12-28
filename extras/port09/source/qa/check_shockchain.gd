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

func keyboard_tap(code:Key):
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
# Route physical DualSense positions to the icon and internal key of each note.
const FACE:={"G":"□","J":"△","jump":"×","shift":"○"}
const PAD:={"G":JOY_BUTTON_X,"J":JOY_BUTTON_Y,"jump":JOY_BUTTON_A,"shift":JOY_BUTTON_B}
const DIGIT:={"G":"1","J":"2","jump":"3","shift":"4"}
const ORDERS:=[["1111","2222","3333","4444"],["1112","1122","1122","1222"],["1234","3242","4242","3212"]]
var patterns:=[{}, {}, {}, {}]
var accented:=[false,false,false,false]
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

# Try every invalid face through the controller router. Advancing the clock
# here would mask an input that stole the note or silently chose a target.
func reject_mismatches(primary:bool)->bool:
	var q=g.shock
	var index:int=q.beat
	var actor=q.target
	var before:int=g.tally
	var expiry:float=q.due
	var queued:bool=q.queued_tap
	var route:String=q.queued_route
	var branch_id:int=q.branch
	var seals:int=actor.finishes
	var next_round:int=q.round_no
	var streak:int=q.streak
	var points:float=g.style.meter
	var expected:String=g.cue_key
	var label:String
	var invalid:=FACE.keys()
	if not check(not q.free_note(),"a strict prompt never accepts free input"):return false
	if index==q.RELAY:
		label="KO relay" if actor.down else "stunned choice"
		if actor.down:invalid.append_array(["B","K"])
		if q.round_no==3:
			var finishing:bool=q.finishing
			if not check(not actor.down and not q.left_target and not q.right_target and (nearest_side(true)!=null or nearest_side(false)!=null),"final group hides both relay targets despite another living enemy"):return false
			for left in [true,false]:
				transfer(left,primary)
				var same:bool=q.active and q.round_no==3 and q.beat==index and q.target==actor and actor.finishes==seals
				var blocked:bool=not q.left_target and not q.right_target and not q.chasing and q.finishing==finishing
				if not check(same and blocked and not g.guarding and not g.evade_time and g.tally==before,"final choice rejects %s after %d finishers"%["L1" if left else "R1",seals]):return false
	elif index==q.CHOICE:
		label="trigger fork"
	else:
		if not check(q.KEYS[index]==expected and q.PAD[index]==FACE[expected],"visible note matches "+FACE[expected]):return false
		invalid.erase(expected)
		label=FACE[expected]+" note"
	for key in invalid:
		hit(key,primary)
		var intact:bool=q.active and q.beat==index and q.target==actor and actor.finishes==seals and q.round_no==next_round and q.branch==branch_id
		var unchanged:bool=q.due==expiry and g.cue_key==expected and q.queued_tap==queued and q.queued_route==route and g.tally==before and q.streak==streak and g.style.meter==points
		if not intact or not unchanged or not is_equal_approx(q.wrong,.16) or g.riposte_time:
			return check(false,"%s changed or lacked feedback on mismatched %s"%[label,key])
	return check(true,"%s rejects %d alternatives without spending a note or changing the selection"%[label,invalid.size()])

func record_passage(group:int,order:PackedStringArray):
	var label:=""
	for key in order:label+=DIGIT[key]
	if not check(order.size()==4,"four authored attacks "+label):return
	patterns[group-1][label]=true
	if group!=4:check(label in ORDERS[group-1],"group %d has a legal four-button sequence %s"%[group,label])

func check_group(group:int)->bool:
	var q=g.shock
	var shown:String="□△×○" if group==4 else q.PAD[q.beat]
	return check(q.group_number()==group and q.free_note()==(group==4) and g.pad.prompt()==shown,"group %d shows %s with the correct input rule"%[group,shown])

func free_press(index:int,primary:bool):
	var q=g.shock
	var before:int=g.tally
	var key:String=q.KEYS[index]
	if primary:
		# The other controller plays this phrase with shoulders and triggers.
		var pressed:String=FACE.keys()[4-index]
		hit(pressed,primary)
		check(q.tap_icon==FACE[pressed],"free input %s acknowledged over %s"%[FACE[pressed],FACE[key]])
	else:
		if index<=2:transfer(index==1,primary)
		else:trigger(index==3,primary)
	check(q.KEYS[index]==key and q.beat==0 and not q.wrong and g.tally==before+1 and not g.guarding and not g.evade_time,"free tap confirms exactly one generated attack, without a guard, evade or relay")

# Read actual HP on the contact frame, including a tier change on that hit.
# A nearly-empty first bar clamps at .05 and may conceal the accent.
func verify_damage(index:int,group:int,hp:float,combo:int):
	var q=g.shock
	var victim=q.target
	for tick in 70:
		if g.chain!=combo or not q.active:break
		await step()
	if not check(q.active and g.chain==combo+1 and q.target==victim and not victim.down,"beat %d registers a single non-lethal contact"%index):return
	# Damage follows the original prompt even when the playing clip belongs
	# to a different strike family (e.g. the light kick's fourth slot is K3).
	var base:=1.44 if q.PAD[index] in ["△","○"] else .70
	var normal:float=base*g.style.damage_scale()
	var lost:float=hp-victim.hp
	if hp<=normal+.05:
		check(is_equal_approx(victim.hp,.05),"low-health strike respects the finisher floor")
	elif index in [4,9]:
		var expected:=minf(normal*1.5,hp-.05)
		if check(is_equal_approx(lost,expected),"group %d fourth strike %.3f equals 150%% of rank-scaled %.3f subject to the HP floor"%[group,lost,normal]):accented[group-1]=true
	else:
		check(is_equal_approx(lost,normal),"unaccented beat %d retains base damage including rank scaling"%index)
	var clip:String=q.track[index][1]
	if clip in ["A3","Finish"]:
		var follow:=roundi((20. if clip=="A3" else 26.)/q.clip_rate)
		var health:float=victim.hp
		var score:float=g.style.meter
		var taps:int=g.tally
		var contacts:int=g.contacts
		for tick in 48:
			if not q.active or q.clock>=follow or q.beat:break
			await step()
		var reaction:="Hook" if clip=="A3" else "Return"
		check(q.active and q.clock==follow and victim.current==reaction,"secondary %s impact visibly triggers %s"%[clip,reaction])
		check(victim.hp==health and g.style.meter==score and g.tally==taps and g.contacts==contacts and g.chain==combo+1,clip+" follow-through cannot charge another hit or damage")

const OPENING_CLIPS:={
	"□":["Press","Shear","A3","R"],
	"△":["Reap","HookFromLow","Rise","Hammer"],
	"×":["K1","K2","Rush","K3"],
	"○":["K3","Rush","K2","Finish"]}
const AIR_CLIPS:={"□":["Aerial","Chase","Shear"],"△":["Reap","Hammer","Rise"]}
const GROUND_CLIPS:={"□":["Press","Shear","A3"],"△":["HookFromLow","Reap","Hammer"]}
const RELAY_CLIPS:={"□":"Aerial","△":"Reap","×":"K2","○":"K3"}

func matching_clip(i:int)->bool:
	var q=g.shock
	var symbol:String=q.PAD[i]
	var player:AnimationPlayer=g.hero.player
	# The cue, event track and command log may all agree even when a missing
	# clip leaves the actor in its previous pose. Check playback as well.
	if g.anim!=q.track[i][1] or g.history.back()!=g.anim or g.hero.move_name!=g.anim:return false
	if not player.is_playing() or player.current_animation!=g.anim:return false
	if q.round_no>1:return g.anim==RELAY_CLIPS[symbol]
	if i<q.CHOICE:return g.anim==OPENING_CLIPS[symbol][i-1]
	if i==q.CHOICE:return g.anim in ["Rise","Chase"] if q.branch==SKY else g.anim=="Dive"
	var clips:Array=AIR_CLIPS[symbol] if q.branch==SKY else GROUND_CLIPS[symbol]
	# Slot 6 starts this phrase. Adjacent repeats rotate through three clips.
	return g.anim==clips[(i-6)%3]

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

func music_chord(kind:int,reverse:=false):
	var keys:=[JOY_BUTTON_Y,JOY_BUTTON_B] if kind==SKY else [JOY_BUTTON_X,JOY_BUTTON_A]
	if reverse:keys.reverse()
	press(keys[0],true,true)
	tap(keys[1])
	press(keys[0],true,false)

func enter(kind:int):
	music_chord(kind)
	check(g.shock.active and g.shock.kind==kind and g.shock.target==g.foes[0],"manual opener %d keeps the intended target"%kind)
	check(not g.dash and not g.jumps and not g.move and not g.tech_kind and g.foes[0].execution==0.,"opener clears posture without leaking any normal action")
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
				check(absf(interval-2.)<.001 and absf(q.due-previous_due-120./140.)<.001,"input cadence %.2f music beats"%interval)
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
	var round_no:int=q.round_no
	var hp:float=victim.hp
	var combo:int=g.chain
	if not check(q.beat==10 and victim.finishes==0 and hp>0. and not victim.down,"the phrase alone cannot spend a finisher"):return false
	if not reject_mismatches(primary):return false
	# Alternate the first branch on the second pad to cover both mixed and
	# repeated triggers. Only the second strike determines the KO trajectory.
	trigger(launch if primary else not launch,primary)
	if not check(q.active and q.beat==0 and q.finishing and g.tally==before,"first trigger commits without adding a rhythm input"):return false
	if primary:
		tap(JOY_BUTTON_DPAD_DOWN,primary)
		check(q.active and q.finishing and q.target==victim,"a committed first finisher cannot be cancelled mid-strike")
	for tick in 100:
		if not q.active or victim.finishes>0 or victim.down:break
		await step()
	if not check(q.active and q.target==victim and victim.finishes==1 and not victim.down and victim.hp==victim.max_hp and victim.dazed>0. and g.kills==kills and g.tally==before,"first finisher leaves the target alive and awards no KO"):return false
	check(g.chain==combo+1 and q.final_ink*(1. if launch==primary else -1.)>0.,"first finisher adds exactly one contact and its own ink direction")
	for tick in 95:
		if q.beat or not q.active:break
		await step()
	if not check(q.active and q.target==victim and q.round_no==round_no and q.beat==10 and not victim.down and victim.finishes==1 and g.tally==before,"same stunned target offers a second finisher without another four taps"):return false
	if not reject_mismatches(primary):return false
	trigger(launch,primary)
	if not check(q.active and q.beat==0 and q.finishing and g.tally==before,"second trigger starts immediately with no extra prompt"):return false
	for tick in 100:
		if victim.down or not q.active:break
		await step()
	check(q.final_ink>0. if launch else q.final_ink<0.,"ink follows the second trigger independently of beat five")
	return check(victim.down and victim.finishes==2 and g.kills==kills+1 and g.tally==before and g.chain==combo+2,"second finisher awards exactly one KO and preserves the rhythm tally")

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
	# Sample each legal opening once before exercising the remaining draws.
	# Restore the generator before entering so the combat code rolls the note.
	if patterns[0].size()<4:
		for attempt in 96:
			var saved:int=q.rng.state
			var option:String=q.PATTERNS[0][q.rng.randi_range(0,3)]
			if not patterns[0].has(option):
				q.rng.state=saved
				break
	await enter(kind)
	await step(12)
	check(q.round_no==1 and q.target==bot and fullscreen_off(bot),"regular rhythm opener keeps gameplay visible without portrait cameras")
	check(not g.combo_special(1) and not g.combo_special(3),"no repeated activation")
	var initial_contacts:int=g.contacts
	var initial_chain:int=g.chain
	var initial_style:float=g.style.meter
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
			if not check_group(1 if i<5 else 2):return
			order.append(key)
			if i==4 or i==9:
				record_passage(1 if i==4 else 2,order)
				order.clear()
		if i==6:
			check(q.branch==choice and not bot.down and not q.landed and not g.relay_t,"trigger %d starts pursuit instead of scoring a KO"%choice)
			if choice==SKY:check(bot.air>.2 and g.player.position.y>bot.position.y+.2,"L2 lifts both fighters before pursuit")
			else:check(bot.air==0. and bot.landed>0 and not q.landed,"R2 grounds the victim without triggering the final landing")
		if not reject_mismatches(primary):return
		if i==q.CHOICE and not primary:
			for tick in 12:
				if q.beat_left()<=-.128:break
				await step()
			check(q.beat_left()<=-.128 and q.beat_left()>=-q.beat_window(),"late trigger remains inside PERFECT before the next two-beat cue")
		var hp:float=bot.hp
		var combo:int=g.chain
		hit(key,primary)
		check(g.pad.device==(0 if primary else 1),"active gamepad owns the prompt")
		await step(2)
		check(g.tally==i and q.beat==0 and q.last_sync and q.streak==i,"on-beat input advances streak to %d"%i)
		check(matching_clip(i),"real strike clip for "+key+" is "+g.anim)
		await verify_damage(i,1 if i<5 else 2,hp,combo)
	if not await wait_stun(bot):return
	check(g.contacts==initial_contacts+9 and g.chain==initial_chain+9 and g.style.meter==initial_style+9. and g.style.good_notes==9,"nine corrected inputs are scored once each, with no accuracy bonus")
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
	if not reject_mismatches(primary):return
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
	# The opener has two groups. The two shoulder transfers add one each.
	for round_no in [2,3]:
		if round_no>2:
			if not await wait_transfer():return
			if not reject_mismatches(primary):return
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
		transfer(choose_left,primary)
		await step(2)
		if not check(q.active and q.round_no==round_no and q.target==victim and g.tally==before,"direction shoulder advances one foe without adding an input"):return
		check(q.branch==SKY,"both transfers start with a launcher")
		if not to_end:
			if not await wait_prompt(1,round_no):return
			await missed_beat(victim,"L1" if primary else "",primary)
			if primary:
				check(not q.active and not victim.down and g.tally==before and g.throw_landed and not g.needs_break,"a missed pursuit can be counter-thrown without a free note")
			else:
				check(not q.active and g.needs_break and not victim.down and g.tally==before and not g.chain,"a damaging counter ends pursuit without a phantom retry")
			return
		var order:PackedStringArray=[]
		var group:int=round_no+1
		for i in range(1,5):
			if not await wait_prompt(i,round_no):return
			if not check(q.target==victim and not victim.down and q.KEYS[i] in FACE and q.PAD[i]==FACE[q.KEYS[i]],"new follow-up face prompt matches its input"):return
			var key:String=q.KEYS[i]
			order.append(key)
			if i==1:
				check(q.beat_window()<previous_window and q.beat_gap()==2,"difficulty advances in round %d"%round_no)
				previous_window=q.beat_window()
				check(victim.air>.15,"transferred target is airborne at the first prompt")
			if not check_group(group):return
			var hp:float=victim.hp
			var combo:int=g.chain
			if group==4:free_press(i,primary)
			else:
				if not reject_mismatches(primary):return
				hit(key,primary)
			await step(2)
			check(q.last_sync and g.tally==before+i and q.streak==before+i,"transfer preserves the rhythm streak on input %d"%g.tally)
			check(matching_clip(i),"real pursuit clip "+g.anim+" for "+key)
			await verify_damage(i,group,hp,combo)
		record_passage(group,order)
		if not await wait_stun(victim):return
		if group==4:
			await step(65)
			if not check(q.active and q.target==victim and q.beat==q.RELAY and not q.left_target and not q.right_target and not victim.finishes and g.tally==17,"waiting on the final choice neither restores transfer targets nor auto-finishes"):return
		if not await finish_stunned(victim,round_no==2 or primary,primary):return
		check(g.kills==round_no,"four prompts then two finishers defeat target %d"%round_no)
		primary=not primary
	check(previous_window<first_window,"later targets demand tighter timing")
	for tick in 130:
		if not q.active:break
		if q.beat or q.chasing or q.left_target or q.right_target or q.round_no!=3:
			check(false,"no transfer or extra prompt may open after the final KO")
			return
		await step()
	await step(4)
	check(not q.active and not g.cue and not q.left_target and not q.right_target and not g.riposte_time and g.tempo==1. and g.tally==17 and g.kills==3,"last KO ends after four groups and two transfers without manual cancellation")

func grab_reply(victim,primary:bool,defense:String):
	var q=g.shock
	var life:float=g.life
	var kills:int=g.kills
	var tally:int=g.tally
	var hp:float=victim.hp
	var seals:int=victim.finishes
	var clock:float=g.music_time
	var playing:bool=g.music.playing
	var track=g.music.stream
	var airborne:bool=q.branch==SKY and (q.retry_beat==7 or q.round_no>1)
	if airborne:
		check(victim.air>.1 or not g.player.is_on_floor(),"air pursuit is still off the ground when the warning opens")
	elif not primary:
		# The other gamepad intercepts a swing in progress. A perfect-timing
		# input is not necessary to take hold of the counterattacker.
		for tick in 95:
			if g.riposte_due-g.music_time<=.215 or not q.active:break
			await step()
		check(victim.attack>0. and g.riposte_due-g.music_time>=.19,"a shoulder can intercept an active swing about 200 ms early")
	else:
		check(g.riposte_due-g.music_time>.4 and not victim.attack,"either shoulder is accepted as soon as the counter warning appears")
	tap(JOY_BUTTON_LEFT_SHOULDER if defense=="L1" else JOY_BUTTON_RIGHT_SHOULDER,primary)
	if airborne:
		check(g.throw_requested and not g.tech_kind and not g.evade_time and g.life==life,"airborne counter waits for landing instead of throwing in mid-air")
	for tick in 95:
		if g.tech_kind or g.life!=life:break
		await step()
	if not check(g.tech_kind==2 and g.tech_target==victim and g.throw_counter and not g.throw_requested and victim.bound,"one tap captures exactly the retaliating opponent"):return
	check(not q.active and not q.retry_beat and not g.cue and not g.riposte_target and not g.riposte_time,"the throw exits the rhythm phrase and removes its counter")
	check(not g.dash and not g.evade_time and not g.flight.active and not g.slam.active and not g.move and not g.guarding,"no dodge, guard or burst leaks from the grab")
	if airborne:check(victim.air<=.01 and g.player.position.y<.12,"the queued throw begins on the ground")
	check(g.defense_text==("闪避成功" if defense=="L1" else "格挡成功"),"shoulders use their distinct defense feedback")
	var move=g.shoulder_throw
	if not check(is_instance_valid(move) and move.active and move.bot==victim,"the paired throw animation controls both fighters"):return
	# Hold one bystander just inside the landing zone and one well beyond
	# it. They use normal health and take damage only from the real impact.
	var near=g.foes[1]
	var far=g.foes[2]
	var near_hp:float=near.hp
	var far_hp:float=far.hp
	var center:Vector3=move.plant+move.landing_axes*Vector3(.46,0.,-2.27)
	near.position=center+move.landing_axes.x*1.1
	far.position=center-move.landing_axes.x*8.
	var hit_frame:=0
	var frames:=0
	var leaks:=false
	var damage_events:=0
	var last_hp:=hp
	for tick in 135:
		if not g.tech_kind:break
		await step()
		frames+=1
		if victim.hp<last_hp:
			damage_events+=1
			hit_frame=frames
			last_hp=victim.hp
		if q.active or g.cue or g.life!=life or victim.attack or g.evade_time or g.flight.active or g.slam.active:leaks=true
		if playing and (not g.music.playing or g.music.stream_paused):leaks=true
	check(not leaks and g.life==life and not g.stun and not g.needs_break,"defense prevents the counter blow without reopening the missed prompt")
	check(frames>=68 and frames<=106 and not g.tech_kind and not g.throw_counter and not g.tech_target and not victim.bound,"the throw completes in about 80 frames and releases its target")
	check(g.throw_landed and damage_events==1 and hit_frame>=48 and hit_frame<=75 and victim.hp<hp,"the captured foe takes one hit on landing")
	check(g.throw_victims>=2 and near.hp<near_hp and far.hp==far_hp and not near.down and not near.finishes,"the throw hits a nearby bystander and spares an out-of-range one")
	check(not victim.down and victim.finishes==seals and g.kills==kills and g.tally==tally,"counter throws consume no finisher seals or rhythm inputs")
	check(g.hero.player.active and victim.rig.player.active and not move.active,"both rigs return to ordinary animation")
	await step(110)
	check(not q.active and not q.retry_beat and not g.cue and not g.riposte_time and not g.tech_kind and g.tally==tally and g.life==life,"the old prompt never resumes or attacks again after the throw")
	check(g.music_time>clock+2.5 and g.music.stream==track and g.music_on and not g.music.stream_paused and (not playing or g.music.playing),"the music clock and selected track continue throughout the counter throw")

func missed_beat(victim,defense:="",primary:=true,lethal:=false):
	var q=g.shock
	var before:int=g.tally
	var prior_hp:float=g.life
	var grace:float=q.grace()
	var index:int=q.beat
	var chain:int=g.chain
	var meter:float=g.style.meter
	var prior_key:String=g.cue_key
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
	if defense:
		await grab_reply(victim,primary,defense)
		return
	var attackers:={}
	var damage_events:=0
	var current:float=g.life
	for tick in 240:
		await step()
		for foe in g.foes:
			if foe.attack>0.:attackers[foe]=true
		if g.life<current:
			damage_events+=1
			current=g.life
		if g.end or not q.active or q.beat:break
	check(attackers.size()==1 and attackers.has(victim),"only the missed target attacks")
	if lethal:
		await step(12)
		check(damage_events==1 and g.life==0. and g.end==-1 and not q.active and not g.cue and not g.riposte_time,"lethal retaliation ends combat and never reopens the prompt")
		return
	check(damage_events==1 and is_equal_approx(g.life,prior_hp-14.) and g.life>0.,"one retaliatory blow, life %.1f -> %.1f"%[prior_hp,g.life])
	check(not g.enemies_attack and g.riposte_time==0. and not victim.attack and not g.riposte_target,"target returns to passive mode")
	check(not q.active and not q.retry_beat and not g.cue and not g.chain and not g.rhythm_hits and g.needs_break,"a damaging counter cancels the phrase and locks chord reentry")
	check(g.style.meter==maxf(0.,meter-16.) and g.tally==before,"only one debit for the broken chain")
	for foe in g.foes:check(foe.execution==0.,"no old posture can unlock a new phrase")
	await step(125)
	check(not q.active and not g.cue and g.life==current and g.needs_break,"there is no automatic retry after taking damage")

func perfect_counter(late:bool):
	await prime()
	await enter(SKY)
	var q=g.shock
	var victim=g.foes[0]
	var primary:=not late
	if not await wait_prompt(1):return
	if late:
		hit(g.cue_key,primary)
		if not await wait_prompt(2):return
	var before:int=g.tally
	var life:float=g.life
	for frame in 100:
		if q.retry_beat or not q.active:break
		await step()
	if not check(q.active and q.retry_beat==before+1 and g.riposte_target==victim,"missed note exposes a timed L1 counter"):return
	# Cover both sides of the timing window with a tap rather than a held guard.
	var lead:float=-.09 if late else .10
	for frame in 160:
		if not q.active or g.riposte_due-g.music_time<=lead:break
		await step()
	if not check(q.active and victim.attack>0. and absf(g.riposte_due-g.music_time)<.14,"L1 tap is inside the counter window"):return
	tap(JOY_BUTTON_LEFT_SHOULDER,primary)
	if not check(g.tech_kind==2 and g.throw_perfect and g.throw_counter and g.tech_target==victim and not q.active,"timed L1 automatically throws the attacker"):return
	var at_start:float=victim.hp
	for frame in 145:
		await step()
		if not g.tech_kind:break
	check(g.throw_landed and victim.hp<=at_start-5. and not victim.bound and not victim.down,"perfect evade deals counter damage and releases the enemy")
	check(g.tally==before and g.life==life and not g.kills and not g.riposte_time and not victim.attack and not g.evade_time and not g.guarding,"perfect throw grants no phantom input or delayed counter")

# Let a real enemy answer the missed note. Repeated, unlinked light punches
# then build exactly half a normal bar at a time without a second-hit shortcut.
func rebuild_posture(elite:bool):
	g.reset_round(false)
	await step(8)
	var enemy=g.foes[0]
	if elite:
		enemy.promote()
		g.elite=enemy
	var label:="elite" if elite else "normal"
	var entry:=SKY if elite else DROP
	music_chord(entry)
	for tick in 110:
		if g.shock.beat==1:break
		await step()
	if not check(g.shock.active and g.shock.kind==entry and g.shock.target==enemy and not g.contacts and not g.needs_break and not enemy.execution and not g.kills,label+" permits a manual chord before any attack or posture gain"):return
	for tick in 210:
		if g.riposte_target==enemy:break
		await step()
	if not check(g.shock.retry_beat==1 and g.riposte_target==enemy,label+" answers an unplayed note"):return
	for tick in 160:
		if g.needs_break and not g.stun:break
		await step()
	if not check(g.needs_break and not g.shock.active and g.life==(g.MAX_LIFE-(21. if elite else 14.)) and enemy.execution==0. and not g.chain,label+" counter forces a fresh posture break"):return
	if not check(g.gap(enemy)<=3.25 and g.can_see(enemy),label+" counter leaves the attacker in chord range"):return
	for kind in [SKY,DROP]:
		music_chord(kind)
		if not check(g.needs_break and not g.shock.active and not g.move and not g.tech_kind and not g.music_target and not g.tally,label+" empty posture blocks chord %d without a fallback attack"%kind):return
	var required:=6 if elite else 2
	var before:int=g.contacts
	for i in range(1,required+1):
		tap(JOY_BUTTON_X)
		for tick in 42:
			if g.contacts==before+i:break
			await step()
		if not check(g.contacts==before+i and g.target==enemy,label+" confirmed recovery punch %d"%i):return
		if i<required:
			var expected:=.5*i/(2.85 if elite else 1.)
			check(is_equal_approx(enemy.execution,expected) and not g.music_target,label+" partial gauge %.3f cannot schedule music"%enemy.execution)
			await step(32)
			music_chord(entry,true)
			check(g.needs_break and not g.shock.active and not g.rhythm_hits and not g.music_target,label+" still locked after %d consecutive hits"%i)
			if elite and i==3:
				check(g.chain==3 and enemy.execution<1. and not g.cue,"three actual contacts cannot bypass the elite's remaining posture")
		else:
			check(enemy.execution==1. and not g.music_target and not g.shock.active,label+" full posture cannot schedule an automatic entry")
			await step(42)
			check(not g.shock.active and enemy.execution==1. and not g.music_target and not g.tally,label+" full posture waits for a fresh chord after recovery")
			var retry:=DROP if elite else SKY
			music_chord(retry,true)
			check(g.shock.active and g.shock.kind==retry and g.shock.target==enemy and not g.needs_break and enemy.execution==0. and not g.rhythm_hits and not g.tally,label+" manual retry consumes the rebuilt bar after %d hits"%i)

func manual_entry():
	check(not g.auto_music and not g.intro_active,"intro skipped, manual regression mode")
	check(is_equal_approx(g.normal_damage_scale,.10),"normal hits default to one tenth damage")
	for third in [JOY_BUTTON_X,JOY_BUTTON_Y]:
		await prime()
		var foe=g.foes[0]
		check(g.contacts==2 and g.chain==2 and not g.shock.active,"two hits leave an optional manual execution")
		tap(third)
		await step(88)
		var landed:int=g.contacts
		if not check(not g.shock.active and not g.tally and not g.music_target and not g.rhythm_hits and foe.execution==1. and not g.tech_kind,"ordinary combos cannot start music even with full posture"):return
		if third==JOY_BUTTON_Y:
			check(landed==3 and foe.max_hp==18. and is_equal_approx(foe.hp,17.55) and not foe.down and not g.kills,"two light punches plus one heavy deal 0.45 damage and remain in regular combat")
		else:
			check(landed==4 and foe.hp>.15 and not foe.down,"the third light strike completes both contacts uninterrupted")
		var kind:=SKY if third==JOY_BUTTON_Y else DROP
		music_chord(kind,true)
		if not check(g.shock.active and g.shock.target==foe and g.shock.kind==kind and not g.tech_kind and not g.tally and fullscreen_off(foe),"reverse-order face chord enters without throw, sweep or full-screen cut-in"):return
		if not await wait_prompt(1):return
		hit(g.cue_key,true)
		if not await wait_prompt(2):return
		check(g.tally==1 and g.shock.streak==1 and g.contacts==landed+1,"manual opener accepts the live face prompt once")
		tap(JOY_BUTTON_DPAD_DOWN)
		await step(4)
		check(not g.shock.active and not g.trial and g.riposte_time==0. and not g.kills,"manual cancel cannot schedule a riposte or KO")
	# Pre-wound the foe, then let the combo window expire between heavy punches.
	g.reset_round(false)
	await step(8)
	var worn=g.foes[0]
	# Leave five heavy punches of life regardless of the skin's full HP.
	worn.hp=5.*2.4*g.normal_damage_scale
	for i in 4:
		tap(JOY_BUTTON_Y)
		await step(ceili(g.combo_grace*60.)+55)
	check(not g.shock.active and g.chain==0 and is_equal_approx(worn.hp,.24),"four isolated heavy punches leave a living weakened target")
	for button in [JOY_BUTTON_X,JOY_BUTTON_X,JOY_BUTTON_Y]:
		tap(button)
		await step(19)
	await step(65)
	check(not g.shock.active and is_equal_approx(worn.hp,.05) and not worn.down and not g.kills,"lethal normal hits preserve the last sliver without forcing music")
	music_chord(SKY)
	check(g.shock.active and g.shock.target==worn and not worn.down and not g.kills,"manual chord still works at minimum HP")
	await prime()
	await step(ceili(g.combo_grace*60.)+35)
	check(not g.chain and g.life==g.MAX_LIFE and not g.foes[0].attack,"idle time clears the string and enemies remain passive")
	tap(JOY_BUTTON_X)
	await step(30)
	check(g.contacts==3 and g.chain==1 and not g.shock.active,"third lifetime contact outside the combo never auto-starts")

func wait_open(index:int)->bool:
	for tick in 180:
		if g.shock.beat==index or not g.shock.active:break
		await step()
	return check(g.shock.active and g.shock.beat==index and g.shock.beat_left()>g.shock.beat_window(),"note %d opens in time for early taps"%index)

func tap_timing():
	await prime()
	await enter(SKY)
	var q=g.shock
	if not await wait_open(1):return
	var before:float=q.due
	if not reject_mismatches(true):return
	var first:String=q.KEYS[1]
	for i in 3:
		hit(first,true)
		check(q.tap_icon==FACE[first] and q.tap_flash==1. and not q.wrong and q.queued_tap,"immediate acknowledgement of a correct early "+FACE[first])
		await step(2)
	if not reject_mismatches(true):return
	check(q.due==before and not g.tally and q.beat==1 and not g.riposte_time,"mashing cannot move the deadline or consume a second note")
	tap(JOY_BUTTON_START)
	var until:float=q.beat_left()
	await step(120)
	check(g.paused and q.queued_tap and q.beat_left()==until and not g.tally,"pause preserves one early tap without scoring")
	tap(JOY_BUTTON_START)
	if not await wait_prompt(1):return
	if not reject_mismatches(true):return
	check(q.queued_tap and not g.tally and not q.last_sync,"wrong on-beat face cannot spend or upgrade the queued GOOD")
	var low:float=g.energy
	for tick in 130:
		if g.tally:break
		await step()
	var good_energy:float=g.energy-low
	if not check(g.tally==1 and q.successes==1 and not q.queued_tap and not q.last_sync and g.verdict=="GOOD" and absf(q.beat_left())<.025 and good_energy>0.,"queued taps land once on time and do not manufacture a PERFECT"):return
	for key in FACE:hit(key,true)
	check(g.tally==1 and not q.queued_tap and not q.wrong and q.tap_flash==1.,"button edges during the strike get feedback without paying for another note")
	if not await wait_open(2):return
	hit(q.KEYS[2],false)
	check(q.queued_tap and g.tally==1,"fresh press on next note arms a single slot")
	if not await wait_prompt(2):return
	if not reject_mismatches(false):return
	low=g.energy
	hit(q.KEYS[2],false)
	check(g.tally==2 and q.last_sync and q.streak==1 and not q.queued_tap and g.energy-low>good_energy and g.verdict=="PERFECT","a tap in time upgrades an early press with more credit")
	if not await wait_open(3):return
	hit(q.KEYS[3],true)
	tap(JOY_BUTTON_DPAD_DOWN)
	await step(120)
	check(not q.active and not q.queued_tap and not q.tap_flash and g.tally==2 and not g.riposte_time,"cancel clears stale early inputs")
	await prime()
	await enter(DROP)
	if not await wait_open(1):return
	var held:int=PAD[q.KEYS[1]]
	press(held,true,true)
	for tick in 280:
		if q.retry_beat or not q.active:break
		if tick%7==0:press(held,true,true)
		await step()
	check(q.active and q.retry_beat==2 and g.tally==1 and g.riposte_target==q.target and not q.queued_tap,"holding one face button, including duplicate down events, misses the next pulse")
	press(held,true,false)
	tap(JOY_BUTTON_DPAD_DOWN)
	await prime()
	await enter(DROP)
	for i in range(1,5):
		if not await wait_prompt(i):return
		hit(q.KEYS[i],true)
	if not await wait_open(5):return
	if not reject_mismatches(true):return
	trigger(true)
	check(q.queued_tap and q.queued_route=="B" and not q.branch and g.tally==4,"only an early trigger can arm the launcher route")
	if not await wait_prompt(5):return
	if not reject_mismatches(true):return
	trigger(true)
	check(q.branch==SKY and q.last_sync and not q.queued_tap and not q.queued_route and g.tally==5,"a timed trigger confirms the chosen route after rejected face presses")
	tap(JOY_BUTTON_DPAD_DOWN)

func assisted_button(key:String,route:int):
	await prime()
	await enter(route)
	var q=g.shock
	var first=q.target
	var nearest
	var before:int=g.tally
	var armed:=false
	var manual_count:=0
	var saw_chase:=false
	var saw_branch:=false
	var invalid:=false
	# With F2 enabled, no prompts are read by the player here. Only tap the same button at
	# 6 Hz, including while the target is being launched and on transfers.
	for tick in 2000:
		if not q.active or q.retry_beat or g.riposte_time>0.:
			invalid=true
			break
		if q.round_no==1 and q.branch:saw_branch=q.branch==route
		if q.round_no==2:
			# The first foe may already have respawned by the second KO.
			if q.chasing and not saw_chase:
				saw_chase=nearest!=null and q.target==nearest and first.down and q.branch==SKY
			if q.beat==10 and q.target.down:break
		if tick%10==0:
			if q.beat==10 and first.down and q.round_no==1:
				var a=nearest_side(true)
				var b=nearest_side(false)
				var at:Vector3=g.player.position
				nearest=a if a and (not b or at.distance_squared_to(a.position)<=at.distance_squared_to(b.position)) else b
			armed=armed or (q.beat>0 and q.beat<10)
			hit(key,true)
			manual_count+=1
			if q.wrong or q.tap_flash!=1. or q.tap_icon!=FACE[key]:invalid=true
		if g.tally!=before:
			if not armed or g.tally!=before+1:invalid=true
			armed=false
			before=g.tally
		await step()
	check(not invalid and manual_count>13 and saw_branch and saw_chase,"%s alone handles choice, KO and closest transfer with no incorrect inputs"%FACE[key])
	check(g.tally==13 and g.kills==2 and q.round_no==2 and not g.riposte_time and g.life==g.MAX_LIFE,"two enemies defeated with exactly 9 + 4 notes via "+FACE[key])
	tap(JOY_BUTTON_DPAD_DOWN)

func interruptions():
	await prime()
	for code in [KEY_I,KEY_O]:keyboard_tap(code)
	check(not g.paused and not g.queued and not g.dash and not g.jumps and g.contacts==2,"legacy inputs do not add attacks or change modes")
	check(not g.shock.active and g.foes[0].execution==1.,"legacy single-key bypasses disabled")
	await enter(DROP)
	for tick in 100:
		if g.shock.beat==1:break
		await step()
	if not check(g.shock.beat==1 and g.shock.beat_left()>=1. and is_equal_approx(g.shock.grace(),.46),"first prompt gives at least one second to react and 460 ms after the beat"):return
	check(is_equal_approx(g.music.stream.bpm,140.) and is_equal_approx(g.music.pitch_scale,1.) and is_equal_approx(g.BEAT_SEC,60./140.),"original soundtrack at 140 BPM and normal speed")
	check(g.shock.beat_gap()==2 and g.shock.early_limit()>=1. and is_equal_approx(g.shock.beat_window(),.145),"opening moves every second beat with a 145 ms PERFECT radius")
	keyboard_tap(KEY_ESCAPE)
	var due:float=g.shock.due
	keyboard_tap(KEY_J)
	check(g.paused and g.shock.active and g.shock.beat==1 and not g.tally and g.shock.due==due and not g.shock.queued_tap,"Esc pauses the music prompt and rejects keyboard answers")
	keyboard_tap(KEY_ESCAPE)
	check(not g.paused and g.shock.active and g.shock.beat==1 and not g.shock.wrong,"Esc resumes the same prompt")
	hit("K",true)
	check(g.shock.beat==1 and not g.tally and not g.shock.queued_tap and not g.riposte_time,"off-route trigger cannot prefill a tap")
	if not await wait_prompt(1):return
	tap(JOY_BUTTON_START)
	var age:float=g.cue_age
	var beat_before:float=g.shock.beat_left()
	await step(38)
	check(g.paused and g.cue_age==age and is_equal_approx(g.shock.beat_left(),beat_before),"pause freezes action and rhythm timing")
	tap(JOY_BUTTON_START)
	hit("B",true)
	await step(2)
	check(g.shock.beat==1 and g.shock.wrong>0. and not g.tally and g.riposte_time==0.,"a trigger outside a fork neither advances nor triggers an early attack")
	await missed_beat(g.foes[0])
	await prime()
	await enter(SKY)
	if not await wait_prompt(1):return
	hit("K",false)
	check(g.shock.beat==1 and g.shock.wrong>0. and not g.riposte_time,"an unsupported trigger leaves time to tap")
	await step(ceili((g.shock.beat_left()+g.shock.beat_window()+.05)*60.))
	check(g.shock.beat_left() < -g.shock.beat_window() and g.shock.beat_left()>-g.shock.grace(),"late but still recoverable")
	if not reject_mismatches(false):return
	var held:int=PAD[g.shock.KEYS[1]]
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
	tap(JOY_BUTTON_DPAD_DOWN,false)
	check(not g.shock.active and not g.paused and fullscreen_off(g.foes[0]),"D-pad cancellation leaves portrait cameras off")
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
			tap(JOY_BUTTON_TOUCHPAD)
			check(g.shock.beat==5 and not g.shock.branch and g.tally==4 and not g.riposte_time and not g.shock.queued_tap,"touchpad cannot select a route or force an attack")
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
	# Replay the dropped seventh note with a single early R1 press. This
	# complements the untreated aerial retaliation exercised above.
	await prime()
	await enter(SKY)
	for i in range(1,7):
		if not await wait_prompt(i):return
		hit("B" if i==5 else g.cue_key,true)
	if not await wait_prompt(7):return
	await missed_beat(g.foes[0],"R1",true)
	await perfect_counter(false)
	await perfect_counter(true)
	await prime()
	await enter(SKY)
	if not await wait_prompt(1):return
	g.life=1.
	await missed_beat(g.foes[0],"",true,true)

func run():
	g=load("res://Fight.tscn").instantiate()
	# Isolate opener, pause and idle timing from ordinary AI. A missed note
	# still uses the real retaliation path, including damage and posture reset.
	g.enemies_attack=false
	root.add_child(g)
	g.auto_music=false
	g.auto_burst=false
	await step(10)
	# Fix only the test RNG so repeated-button coverage is deterministic.
	g.shock.rng.seed=47021
	await manual_entry()
	await rebuild_posture(false)
	await rebuild_posture(true)
	await tap_timing()
	keyboard_tap(KEY_F2)
	check(g.perfect_mode,"F2 enables the any-button assist")
	for key in FACE:await assisted_button(key,SKY if key in ["G","shift"] else DROP)
	keyboard_tap(KEY_F2)
	check(not g.perfect_mode,"F2 restores strict button matching before the branch tests")
	for kind in [SKY,DROP]:
		for choice in [SKY,DROP]:
			for primary in [true,false]:
				await branch(kind,choice,primary)
	check(g.shock.PATTERNS[1].count("1122")==2 and g.shock.PATTERNS[1].size()==4,"second lesson keeps the double weight for 1122")
	check(patterns[0].size()==4,"all four repeated-button opening animations played through the controller")
	check(patterns[1].size()>1,"group two draws distinct square/triangle patterns")
	check(patterns[2].size()>1,"group three draws distinct guided patterns")
	check(patterns[3].size()>1,"group four accepts arbitrary input over changing attack tracks")
	check(not accented.has(false),"all four groups yielded a measurable final-hit damage bonus")
	await interruptions()
	print("SHOCK_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	quit(1 if failed else 0)
