extends SceneTree
## Headless regression and a reusable pad pilot for real-time captures.
## var pilot = preload("res://qa/playthrough.gd").Pilot.new(game, true)
## Call pilot.decide() once per physics_frame, starting in the arcade arena.

class Pilot:
	const PAD := {"left":JOY_BUTTON_DPAD_LEFT, "right":JOY_BUTTON_DPAD_RIGHT,
		"up":JOY_BUTTON_DPAD_UP, "down":JOY_BUTTON_DPAD_DOWN}
	const RESPONSE := {"□":JOY_BUTTON_X,"△":JOY_BUTTON_Y,"×":JOY_BUTTON_A,"○":JOY_BUTTON_B}
	const FACES := [JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_A, JOY_BUTTON_B]
	var g
	var burst_mode:bool
	var audit:bool
	var f:=0
	var last_hit:=-1
	var last_contact:=0
	var regroup:=0
	var failure:=""
	var waves:={}
	var guarded:=false
	var dodges:=0
	var holding:=false
	var face_inputs:={}
	const SHOWCASE:=["△××□○△○□","□□□××□○△","○□△×○△□×"]
	var mixed_step:=0
	var victim
	var prior_seals:=0
	var chosen_key:=""
	var used:={"△+○":0,"□+×":0}
	var successes:=0
	var misses:=0
	var wrong:=false
	var answers:=0
	var answer_frame:=-1
	var seen_frame:=-1
	var boosted:=false
	var assigned:=0
	var hold_relay:=false
	var sprint_start:=-1
	var run_speed:=0.
	var stick:=Vector2.ZERO
	var previous:={}
	var prior_contacts:=0
	var contact_frame:=-1
	var trigger_frame:=-1
	var slowed:=false
	var slow_hits:=0
	var relay_frame:=-1
	var executions:=0
	var launches:=0
	var throws:=0
	var drops:=0
	var rises:=0
	var timeouts:=0
	var relays:=0
	var transfers:={}
	var burst_start:=-1
	var burst_hits:=0
	var burst_score:=0.
	var empty_chord_checked:=false
	var burst_damage:=false
	var resumed:=false
	var stopped:={}

	func _init(game, use_burst:=false, verify_route:=false):
		g=game
		burst_mode=use_burst
		audit=verify_route

	# The verify flag silences external input. Open it only for each synthetic
	# joypad event, and restore it before any simulation or drawing happens.
	func send(event:InputEvent):
		var prior:bool=g.testing
		g.testing=false
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		g.testing=prior

	func button(code:int, held:bool):
		var event:=InputEventJoypadButton.new()
		event.button_index=code
		event.pressed=held
		event.pressure=1. if held else 0.
		send(event)

	func tap(code:int):
		button(code,true)
		button(code,false)

	func drive(axis:Vector2):
		if axis==stick:return
		stick=axis
		for channel in [JOY_AXIS_LEFT_X,JOY_AXIS_LEFT_Y]:
			var event:=InputEventJoypadMotion.new()
			event.axis=channel
			event.axis_value=axis.x if channel==JOY_AXIS_LEFT_X else axis.y
			send(event)

	func trigger(left:bool):
		for amount in [.92,0.]:
			var event:=InputEventJoypadMotion.new()
			event.axis=JOY_AXIS_TRIGGER_LEFT if left else JOY_AXIS_TRIGGER_RIGHT
			event.axis_value=amount
			send(event)

	func chord(first:int, second:int):
		button(first,true)
		button(second,true)
		button(second,false)
		button(first,false)

	func guard(pressed:bool):
		if pressed==holding:return
		button(JOY_BUTTON_LEFT_SHOULDER,pressed)
		holding=pressed

	func check(ok:bool, reason:String):
		if ok or not failure.is_empty():return
		failure=reason
		printerr("PILOT ",reason," ",[f,g.wave,g.kills,g.life,g.move,g.frame,g.contacts,executions,relays])

	func health():
		# Track the core separately for each opponent, including splash victims.
		for bot in g.foes:
			var key:String=bot.break_key
			var prior:Array=previous.get(bot,[bot.max_hp,0,""])
			if not previous.has(bot):
				check(bot.max_hp==(48. if bot.champion else 18.),"unexpected max HP")
			if bot.finishes==prior[1]:
				check(bot.hp<=prior[0],"HP refilled before spending a seal")
				if not prior[2].is_empty():check(key==prior[2],"open core changed before contact")
			else:
				check(bot==victim and prior[2]=="CORE","unearned seal loss")
				check(bot.finishes==(prior[1]+1 if wrong else 2),"unexpected QTE payout")
				check(bot.hp==(0. if bot.finishes==2 else bot.max_hp),"incorrect phase HP")
			if not bot.emerging:check(bot.down==(bot.finishes==2),"KO before second seal or missed KO")
			if bot.hp==0. and not bot.down:
				check(key=="CORE","empty bar missing its core")
				if prior[2]=="":assigned+=1
			else:check(key=="","core visible outside a live break")
			previous[bot]=[bot.hp,bot.finishes,key]

	func commit(bot):
		guard(false)
		drive(Vector2.ZERO)
		victim=bot
		prior_seals=bot.finishes
		prior_contacts=g.contacts
		contact_frame=-1
		relay_frame=-1
		trigger_frame=f
		slowed=false
		seen_frame=-1
		answer_frame=f
		hold_relay=false
		answers=0
		mixed_step=0
		chosen_key="△+○" if executions%2==0 else "□+×"
		# A failed first QTE in audit mode must consume only one seal.
		wrong=audit and executions==0
		check(bot.hp==0. and not bot.down and bot.break_key=="CORE","invalid break candidate")
		var count:int=used[chosen_key]
		if chosen_key=="△+○":
			if count%2==0:chord(JOY_BUTTON_Y,JOY_BUTTON_B)
			else:chord(JOY_BUTTON_B,JOY_BUTTON_Y)
			throws+=1
		else:
			if count%2==0:chord(JOY_BUTTON_X,JOY_BUTTON_A)
			else:chord(JOY_BUTTON_A,JOY_BUTTON_X)
			launches+=1
		used[chosen_key]+=1
		check(bot.hp==0. and bot.finishes==prior_seals,"seal spent before contact")
		check(g.special.qte and g.special.index==0 and g.special.target==victim,"chord failed to open QTE")
		if not audit:print("CHORD ",f," ",chosen_key)

	func confirm():
		var q=g.special
		check(victim!=null and q.target==victim and q.index==answers and RESPONSE.has(q.key),"invalid QTE prompt")
		if f-answer_frame<(7 if audit else 25):return
		var code:int=RESPONSE.get(q.key,JOY_BUTTON_X)
		if wrong and answers==1:code=JOY_BUTTON_X if code!=JOY_BUTTON_X else JOY_BUTTON_Y
		if not audit:print("QTE ",f," ",q.key)
		tap(code)
		answers+=1
		answer_frame=f
		if answers==1:
			check(q.qte and q.index==1,"first QTE key failed")
			return
		check(not q.qte and q.lethal!=wrong,"QTE verdict incorrect")
		check(g.contacts==prior_contacts and victim.finishes==prior_seals,"premature QTE impact")
		if chosen_key=="△+○":
			check(g.tech_kind==2 and g.tech_target==victim and not g.shock.active,"Triangle + Circle did not throw")
		else:
			check(g.shock.active and g.shock.target==victim and g.shock.branch==5,"Square + Cross did not kick")

	func switch_target():
		var q=g.shock
		check(contact_frame>=0,"D-pad prompt before contact")
		var options:Dictionary=q.options()
		if relay_frame<0:
			relay_frame=f
			hold_relay=audit and not timeouts and not victim.down
		# Let one live lock time out in regression mode. In captures leave a
		# short window to read the D-pad prompt before choosing a direction.
		if hold_relay:return
		if f-relay_frame<8:return
		var chosen:=""
		for direction in PAD:
			var bot=options.get(direction)
			if not is_instance_valid(bot):continue
			check(bot!=victim and not bot.down,"invalid D-pad target")
			if chosen.is_empty() or transfers.get(direction,0)<transfers.get(chosen,0):
				chosen=direction
		check(not chosen.is_empty(),"relay offered without a target")
		if chosen.is_empty():return
		var destination=options[chosen]
		tap(PAD[chosen])
		check(not q.active and g.locked==destination,"D-pad did not switch to displayed target")
		transfers[chosen]=transfers.get(chosen,0)+1
		relays+=1

	func monitor_finish():
		var q=g.shock
		if victim==null:
			check(not q.active and not g.tech_kind and not g.special.qte,"special without a broken target and a chord")
			return
		if g.special.qte:
			check(victim.finishes==prior_seals and g.contacts==prior_contacts,"early QTE impact")
			return
		if contact_frame<0 and g.tempo<.65:slowed=true
		if victim.finishes!=prior_seals:
			if contact_frame<0:
				contact_frame=f
				check(slowed!=wrong,"the execution speed does not match the QTE verdict")
				if slowed:slow_hits+=1
				if not audit:print("IMPACT ",f," ",chosen_key," after ",f-answer_frame," ticks")
				check(g.contacts==prior_contacts+1,"expected one contact per combo")
			check(victim.finishes==(prior_seals+1 if wrong else 2) and victim.break_key=="","combo did not settle the core")
		if q.active or g.tech_kind:
			if chosen_key=="△+○":check(g.tech_kind==2 and g.tech_target==victim,"throw changed target")
			else:check(q.active and q.target==victim and q.beat in [0,q.RELAY],"unexpected prompt or launch target")
			check(f-trigger_frame<350,"stuck in a combo or transfer")
			return
		check(contact_frame>trigger_frame and not victim.bound,"combo did not land or release its target")
		if hold_relay:
			check(relay_frame>0 and f-relay_frame>=40 and g.locked==victim,"timeout did not retain first target")
			timeouts+=1
		if wrong:misses+=1
		else:successes+=1
		executions+=1
		victim=null

	func burst():
		guard(false)
		drive(Vector2.ZERO)
		chord(JOY_BUTTON_LEFT_STICK,JOY_BUTTON_RIGHT_STICK)
		check(g.flight.active and g.energy==0.,"full-energy L3 + R3")
		burst_start=f
		burst_score=g.run_score
		for bot in g.foes:
			if not bot.down:stopped[bot]=[bot.finishes,bot.hp,bot.attack]

	func flurry():
		var elapsed:=f-burst_start
		if g.flight.active:
			check(burst_start>=0 and not g.shock.active,"unexpected time stop")
			var damaged:=0
			for bot in stopped:
				var before:Array=stopped[bot]
				check(bot.finishes==before[0] and not bot.down,"time stop spent a seal")
				check(bot.attack<=before[2],"enemy advanced an attack during time stop")
				if bot.hp<before[1]:
					burst_damage=true
					damaged+=1
					before[1]=bot.hp
			check(g.run_score-burst_score<=damaged,"burst scored against empty HP")
			check(g.flight.combo==burst_hits or damaged>0,"burst counted a hit without damaging HP")
			burst_score=g.run_score
			# Raw button mashing, independent of audio, prompts and animation timing.
			if elapsed%7==1:tap(FACES[floori(elapsed/7.)%FACES.size()])
			burst_hits=maxi(burst_hits,g.flight.combo)
		elif burst_start>=0 and not resumed:
			resumed=true
			var links:=[g.flight.throw_count,g.flight.launch_count,g.flight.chase_count]
			var exhausted:bool=g.foes.all(func(e):return e.hp==0. or e.down)
			check(elapsed<=362 and (exhausted or elapsed>=358) and burst_hits>0,"unexpected time stop duration or no hits")
			if audit:print("TIME STOP frames=",elapsed," hits=",burst_hits," links=",links)

	# The King can hit before or after an ordinary guard's 0.47 s marker.
	# Continue defending through both palms and the active belly-rush window.
	func incoming_progress(foe)->float:
		if foe.down or foe.attack<=0.:return 0.
		if foe==g.elite:return foe.warning_progress()
		return foe.attack/.47 if foe.attack<.47 else 0.

	func prioritize_guard()->bool:
		# Clear a nearby exposed core first. Otherwise thin the escort before
		# committing to the much longer boss duel. Switch via the D-pad only.
		if g.wave!=3 or g.move or g.stop or g.dash or not g.floor_time:return false
		var preferred=g.locked
		var cost:=INF
		for foe in g.foes:
			if foe.down or foe.bound or not g.can_see(foe):continue
			var gap:float=g.gap(foe)
			if gap>8.75:continue
			var score:float=gap + (4. if foe==g.elite else 0.) - (1.5 if foe==g.locked else 0.)
			if g.special.ready(foe):score-=20.
			if score<cost:
				preferred=foe
				cost=score
		if preferred==g.locked:return false
		tap(JOY_BUTTON_DPAD_LEFT)
		return true

	func attack():
		var bot=g.locked
		if not is_instance_valid(bot) or bot.down:
			tap(JOY_BUTTON_RIGHT_STICK)
			return
		if g.stop or g.dash or g.queued or not g.floor_time or bot.air>1.15:return
		if not bot.break_key.is_empty() and g.gap(bot)<=3.15 and g.can_see(bot):return
		var solo:bool=g.kills+1==g.foes.size()
		var style:=executions%4 if solo else executions%2
		if g.wave==3 and not solo:style=0
		var key:int
		# Exercise real mixed transitions in the opening wave of a capture.
		# Send each follow-up while its predecessor is still animating.
		var showcase:bool=not audit and g.wave==1 and rises>0 and drops>0
		if showcase and (g.move or g.gap(bot)<=2.45):
			if g.move and (g.frame<7 or g.move not in [1,2,3,4,11,12,13,14,15] or g.drop_active or g.air_form):return
			var line:String=SHOWCASE[executions%SHOWCASE.size()]
			key=RESPONSE[line[mixed_step%line.length()]]
			mixed_step+=1
		elif g.move:
			if g.wave==3 and not solo:return # Recover in time for the next swing.
			if not solo and (g.frame<g.move_data()[4]-1 or g.move not in [1,11,15]):return
			if not g.confirmed or not is_instance_valid(g.target) or g.target.down:return
			match g.move:
				1,11,15:key=JOY_BUTTON_X if style<2 else JOY_BUTTON_A
				2:key=JOY_BUTTON_X if style==0 else JOY_BUTTON_A
				12:key=JOY_BUTTON_Y
				13:key=JOY_BUTTON_B
				4:key=JOY_BUTTON_B if not face_inputs.has(JOY_BUTTON_B) else JOY_BUTTON_X
				14,3:key=JOY_BUTTON_X
				_:return
		else:
			if g.gap(bot)>2.45:
				if g.rush_available() and not g.dash and not g.dash_cd:tap(JOY_BUTTON_DPAD_RIGHT)
				elif not g.can_see(bot):tap(JOY_BUTTON_DPAD_LEFT)
				elif g.gap(bot)>3.15:
					var local:Vector3=g.flat(bot.position-g.player.position).rotated(Vector3.UP,-g.yaw).normalized()
					drive(Vector2(local.x,local.z))
				return
			key=int(FACES[style]) if solo else (JOY_BUTTON_X if style==0 else JOY_BUTTON_A)
			if not face_inputs.has(JOY_BUTTON_Y):key=JOY_BUTTON_Y
			elif not face_inputs.has(JOY_BUTTON_B):key=JOY_BUTTON_B
		face_inputs[key]=face_inputs.get(key,0)+1
		tap(key)

	func decide():
		f+=1
		if g.paused:return
		if g.intro_left>0.:
			holding=false
			stick=Vector2.ZERO
			return
		if g.route:health()
		monitor_finish()
		if g.special.qte:
			confirm()
			return
		if g.end or g.stun>0. or g.tech_kind:return
		if g.flight.active or (burst_start>=0 and not resumed):
			flurry()
			if g.flight.active:return
		if g.shock.active:
			if g.shock.beat==g.shock.RELAY:switch_target()
			return
		if g.circuit.arriving or g.circuit.wave_delay>0.:return
		if not waves.has(g.wave):
			waves[g.wave]=g.foes.filter(func(e):return not e.down).size()
			check(g.wave in [1,2,3] and waves[g.wave]==[0,3,5,7][g.wave],"wrong wave population")
			if g.wave==3:
				check(g.elite==g.foes.back() and g.elite.rig.scene_file_path=="res://monster/goldpear.tscn","missing Milk Frog King")
			else:check(g.elite==null,"boss before third wave")
		# Hold the stick forward on entry to exercise actual ground travel.
		if sprint_start<0:sprint_start=f
		if f-sprint_start<20:
			if g.anim=="Run":run_speed=maxf(run_speed,g.flat(g.player.velocity).length())
			drive(Vector2.UP)
			return
		drive(Vector2.ZERO)
		if holding and g.guarding and g.defense_t>0.:guarded=true
		if g.dodge_buff>0. and g.contacts>last_contact:boosted=true
		var windup:=0.
		for foe in g.foes:
			windup=maxf(windup,incoming_progress(foe))
		if g.contacts!=last_contact or last_hit<0:
			last_hit=f
			last_contact=g.contacts
		# A throw can land behind scenery. If the squad blocks an approach
		# for four seconds, turn to another target and move into an open lane.
		if f-last_hit>240 and not g.move:
			last_hit=f
			regroup=24
			tap(JOY_BUTTON_DPAD_LEFT)
			if audit:print("REPOSITION ",[f,g.wave,g.kills,g.player.position,g.locked,windup])
		if regroup>0:
			regroup-=1
			guard(true)
			var inward:Vector3=g.flat(-g.player.position).rotated(Vector3.UP,-g.yaw).normalized()
			drive(Vector2(inward.x,inward.z))
			return
		guard(not guarded or (windup>0. and not g.move and not g.dash))
		if not guarded:return
		if g.energy>=100. and not g.move and not g.circuit.intermission():
			var available:bool=g.foes.any(func(e):return e.hp>0. and not e.down and not e.bound)
			if not available and audit and not empty_chord_checked:
				chord(JOY_BUTTON_LEFT_STICK,JOY_BUTTON_RIGHT_STICK)
				check(not g.flight.active and g.energy==100.,"burst started without live HP")
				empty_chord_checked=true
			elif available and burst_mode and burst_start<0 and g.wave>=2:
				burst()
				return
		if prioritize_guard():return
		var bot=g.special.candidate()
		if bot!=null and not g.stop and not g.dash:
			if not audit:
				if seen_frame<0:seen_frame=f
				if f-seen_frame<26:return
			commit(bot)
			return
		seen_frame=-1
		if windup>0.:
			# A held L1 only protects a neutral stance. If a second opponent
			# attacks during recovery, dodge at the first safe cancel point.
			if windup>(.82 if g.wave==3 else .435/.47) and g.move and not g.dash_cd and g.frame>=g.move_data()[4]:
				tap(JOY_BUTTON_RIGHT_SHOULDER)
				if g.dash:dodges+=1
			return
		# Use the two cooldowns on separate neutral entries. The audit
		# path and the capture path both send ordinary analog trigger edges.
		if not g.dash and not g.move and not g.stop and g.floor_time>0. and not g.guarding:
			if not g.locked:tap(JOY_BUTTON_RIGHT_STICK)
			if g.locked and g.gap(g.locked)<1.72 and g.locked.hp>0. and g.locked.air<.1:
				if drops==0:
					trigger(false)
					if g.special.cooldowns[3]>0.:
						drops+=1
						return
				elif not dodges and g.dash_cd<=0.:
					drive(Vector2.RIGHT)
					tap(JOY_BUTTON_RIGHT_SHOULDER)
					if g.dash:
						dodges+=1
						return
				elif rises==0:
					trigger(true)
					if g.special.cooldowns[2]>0.:
						rises+=1
						return
		attack()

	func validate():
		var total:int=g.circuit.TOTAL
		check(g.end>0 and g.grade=="SSS" and g.life>0. and guarded,"route result, grade or guard failed")
		check(run_speed>4.0 and dodges>0,"running or dodge coverage")
		check(not g.assisted and not g.perfect_mode,"assists enabled")
		check(waves.size()==3 and g.wave==3 and g.kills==total and g.foes.size()==total,"missing wave or enemy")
		check(executions==total+int(audit) and assigned==executions and successes==total and slow_hits==successes and misses==int(audit),"missing core or wrong QTE result")
		check(throws+launches==executions and throws>0 and launches>0,"missing a finisher choice")
		check(rises>0 and drops>0 and boosted,"missing trigger or dodge attack")
		check(g.elite==g.foes.back() and g.foes.all(func(e):return e.down and e.finishes==2),"enemy survived or health depleted incorrectly")
		check(face_inputs.size()==4 and relays>0 and transfers.size()>=2,"attack or D-pad coverage")
		if burst_mode:check(resumed and burst_damage and burst_hits>0,"incomplete burst")
		else:check(burst_start<0,"unexpected burst")
		print("RESULT frames=",f," waves=",waves," kills=",g.kills," grade=",g.grade," life=",g.life,
			" sprint=",run_speed," dodges=",dodges," empty_rejected=",empty_chord_checked," CD=",[rises,drops]," boost=",boosted," slow=",slow_hits," QTE=",[successes,misses]," breaks=",used," transfers=",transfers," attacks=",face_inputs)

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	play.call_deferred()

func play():
	var args:=OS.get_cmdline_user_args()
	var pattern_seed:=33
	for arg in args:
		if arg.begins_with("--seed="):pattern_seed=arg.trim_prefix("--seed=").to_int()
	seed(pattern_seed)
	print("PILOT seed=",pattern_seed)
	var g=load("res://Fight.tscn").instantiate()
	set_meta("selected_mode","arcade")
	set_meta("menu_pad",true)
	root.add_child(g)
	var pilot:=Pilot.new(g,args.has("--burst"),not args.has("--capture-route"))
	for frame in 36000:
		await physics_frame
		pilot.decide()
		if frame==1:
			pilot.check(not g.intro_active and g.route==1 and g.circuit.arriving and g.enemies_attack,"arcade did not start wave one")
			pilot.check(g.MAX_LIFE==150. and g.life==g.MAX_LIFE,"unexpected player HP")
			pilot.check(is_equal_approx(g.normal_damage_scale,.65),"unexpected regular damage scale")
		if not pilot.failure.is_empty():
			quit(1)
			return
		if frame%600==0:print("PILOT ",[pilot.f,g.wave,g.kills,g.life,g.move,g.chain,g.run_score])
		if g.end and not g.shock.active and not g.tech_kind:
			pilot.validate()
			if not pilot.failure.is_empty():
				quit(1)
				return
			for i in 168:await physics_frame
			print("PLAYTHROUGH CLEAR ",pilot.f," frames, ",g.run_score," points")
			quit(0)
			return
	printerr("FAIL: run did not finish")
	quit(1)
