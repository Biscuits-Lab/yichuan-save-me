extends SceneTree

# End-to-end playthrough. Only apply movement and commands, no health/position overrides.
const FACE:={"G":JOY_BUTTON_X,"J":JOY_BUTTON_Y,"jump":JOY_BUTTON_A,"shift":JOY_BUTTON_B}
const ICON:={"G":"□","J":"△","jump":"×","shift":"○"}
var g
var f:=0
var executions:=0
var relays:=0
var mistakes:=0
var source_wave:=0
var empty_sides:=0
var finishes:=0
var matched:=0
var seen_wave:=0
var contacts_at_spawn:=0
var guarding:=false
var blocked:=false
var was_active:=false
var final_target
var final_choices:=0
var final_kos:=0
var locked_out:=0
var free_hits:=0
var chords:=0
# Optional second route spends naturally earned meter during the first relay.
var burst_mode:=OS.get_cmdline_user_args().has("--burst")
var activated:=false
var resumed:=false
var cross_wave:=false
var burst_hits:=0
var burst_taps:=0
var responses:=0
var landed:=0
var counted_throw:=false

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	play.call_deferred()

func step(n:=1):
	for i in n:
		await physics_frame
		f+=1

func trigger(left:bool):
	for value in [.92,0.]:
		var motion:=InputEventJoypadMotion.new()
		motion.axis=JOY_AXIS_TRIGGER_LEFT if left else JOY_AXIS_TRIGGER_RIGHT
		motion.axis_value=value
		g.testing=false
		Input.parse_input_event(motion)
		Input.flush_buffered_events()
		g.testing=true

func button(code:int,state:bool):
	var event:=InputEventJoypadButton.new()
	event.button_index=code
	event.pressed=state
	event.pressure=1. if state else 0.
	g.testing=false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	g.testing=true

func tap(code:int):
	button(code,true)
	button(code,false)

func enter_music():
	var pair: Array=[JOY_BUTTON_X,JOY_BUTTON_A] if chords%2==0 else [JOY_BUTTON_Y,JOY_BUTTON_B]
	button(pair[0],true)
	button(pair[1],true)
	button(pair[0],false)
	button(pair[1],false)
	chords+=1
	if not g.shock.active or g.gap(g.shock.target)>3.25:mistake(16)

func burst():
	button(JOY_BUTTON_LEFT_STICK,true)
	button(JOY_BUTTON_RIGHT_STICK,true)
	button(JOY_BUTTON_LEFT_STICK,false)
	button(JOY_BUTTON_RIGHT_STICK,false)
	activated=g.flight.active
	if not activated or g.energy!=0.:mistake(0)

func shoulder(left:bool):
	tap(JOY_BUTTON_LEFT_SHOULDER if left else JOY_BUTTON_RIGHT_SHOULDER)

func transfer():
	var q=g.shock
	var left:bool=q.left_target!=null and (q.right_target==null or relays%2==0)
	var destination=q.left_target if left else q.right_target
	if not destination:return
	# On the final target of each group exactly one direction is available.
	if not q.left_target or not q.right_target:
		var before:int=g.tally
		var round_no:int=q.round_no
		shoulder(not left)
		if q.beat!=10 or q.round_no!=round_no or g.tally!=before:mistake(1)
		empty_sides+=1
	shoulder(left)
	if q.target==destination and q.branch==2:relays+=1
	else:mistake(2)

func mistake(index:int):
	mistakes+=1
	print("MISTAKE ",[index, f, g.wave, g.energy, g.tally, g.kills, g.contacts-contacts_at_spawn])

func answer_note():
	var q=g.shock
	var index:int=q.beat
	var key:String=q.KEYS[index]
	var prior:int=g.tally
	if index==q.CHOICE:
		if key!="B/K" or g.pad.prompt()!="L2/R2":mistake(7)
		trigger(source_wave!=1)
	else:
		if not FACE.has(key) or q.PAD[index]!=ICON[key] or (not q.free_note() and g.pad.prompt()!=ICON[key]) or g.cue_key!=key:
			mistake(8)
			return
		if q.free_note():
			# Deliberately use a different key from the underlying attack.
			tap(JOY_BUTTON_B if FACE[key]==JOY_BUTTON_X else JOY_BUTTON_X)
			free_hits+=1
		else:tap(FACE[key])
	if not q.last_sync or q.beat or g.tally!=prior+1 or q.successes!=index:mistake(6)
	else:matched+=1

func finish_choice():
	var q=g.shock
	var prior:int=g.tally
	if q.group_number()==4:
		if final_target==null:
			final_target=q.target
			final_choices=0
		if q.target!=final_target or q.target.finishes!=final_choices or q.target.down:
			mistake(9)
			return
		# Check both shoulders even with another live enemy in the second wave.
		for left in [true,false]:
			shoulder(left)
			if q.target!=final_target or q.beat!=q.RELAY or g.tally!=prior or q.chasing:
				mistake(10)
				return
		if g.foes.any(func(e):return not e.down and e!=final_target):locked_out+=1
		final_choices+=1
	trigger(finishes%2==0)
	if q.beat==0 and g.tally==prior:finishes+=1
	else:mistake(5)

func monitor():
	var q=g.shock
	if q.active or g.flight.active:
		if g.life!=g.MAX_LIFE or g.stun or g.foes.any(func(e):return not e.down and e.attack>0. and e!=g.riposte_target):
			mistake(11)
	if g.tech_kind==2 and g.throw_counter and g.throw_landed and not counted_throw:
		counted_throw=true
		landed+=1
		if g.tech_target!=q.target or not q.challenge:mistake(19)
	if not g.tech_kind:counted_throw=false
	if was_active and not q.active:
		contacts_at_spawn=g.contacts
		if final_target!=null:
			if final_choices!=2 or not final_target.down or final_target.finishes!=2:mistake(12)
			final_target=null
			final_kos+=1
	elif q.active and not was_active:
		source_wave=g.wave
		executions+=1
		if q.round_no!=1 or chords!=executions:mistake(4)
		if executions==1 and (g.contacts>0 or g.kills>0 or q.target.execution>=1.):mistake(17)
		print("CHORD ",f," wave ",source_wave," contacts ",g.contacts," target ",q.target.name)
	was_active=q.active

func decide():
	if g.end or g.stun>0. or g.intro_left>0.:return
	var q=g.shock
	if seen_wave!=g.wave:
		seen_wave=g.wave
		contacts_at_spawn=g.contacts
		for foe in g.foes:
			if (not foe.down or foe.emerging) and foe.max_hp!=(48. if foe.champion else 18.):mistake(3)
	if burst_mode and not activated and g.kills==2 and g.energy>=100. and q.beat==10 and q.target.down:
		burst()
	if g.flight.active:
		if f%9==0 and g.flight.taps<4:tap(JOY_BUTTON_X)
		if g.wave>1 and not g.circuit.arriving and g.flight.combo>burst_hits:cross_wave=true
		burst_hits=g.flight.combo
		# The king's entrance resets the live burst object in wave three.
		# Count input edges while the first-wave grapple is still active.
		burst_taps=g.flight.taps
		return
	if activated and not resumed:
		resumed=true
		contacts_at_spawn=g.contacts
		print("BURST hits=",burst_hits," taps=",burst_taps," crossed=",cross_wave," wave=",g.wave)
	if q.active:
		if q.challenge:
			if g.riposte_target and not g.counter_source and g.riposte_due-g.music_time<=.085:
				var left:bool=responses%2==0
				shoulder(left)
				if g.counter_source!=q.target or g.counter_evade!=left:mistake(18)
				responses+=1
				print("COUNTER ",f," left=",left," wave=",g.wave)
			return
		if q.beat==10:
			if g.wave!=source_wave:
				mistake(15)
				return
			if q.target.down:
				if final_target!=null:
					mistake(13)
					return
				transfer()
			else:
				finish_choice()
		elif q.beat>0 and q.beat_left()<=.04:
			answer_note()
		return
	if g.circuit.arriving or g.circuit.wave_delay>0.:return
	if not blocked:
		if not guarding:
			button(JOY_BUTTON_RIGHT_SHOULDER,true)
			guarding=true
		if g.defense_text=="格挡成功" and g.defense_t>0. and g.guarding:
			blocked=true
			button(JOY_BUTTON_RIGHT_SHOULDER,false)
			if g.life!=g.MAX_LIFE or g.tech_kind or g.guarding:mistake(14)
		return
	# Enter directly on an untouched enemy. In wave two, also verify that
	# three attack confirms never replace the required controller chord.
	if not (g.wave==2 and g.kills==3 and g.contacts-contacts_at_spawn<3):
		if g.foes.any(func(bot):return not bot.down and not bot.emerging and not bot.bound and g.gap(bot)<=3.25 and absf(g.player.position.y-bot.position.y-bot.air)<1.6 and g.can_see(bot)):
			enter_music()
		return
	if g.move:
		if not g.confirmed or not g.target or g.target.down or g.stop>0:return
		if not g.queued and g.move in [1,15]:
			tap(JOY_BUTTON_X)
		elif not g.queued and g.move==2:
			tap(JOY_BUTTON_Y)
		return
	var e=g.locked
	if not e or e.down:
		tap(JOY_BUTTON_RIGHT_STICK)
		return
	if not g.floor_time:return
	if g.gap(e)>2.65:
		if g.rush_available():tap(JOY_BUTTON_DPAD_RIGHT)
	else:tap(JOY_BUTTON_X)

func play():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	# Keep the optional manual route covered separately from auto_run.gd.
	g.auto_music=false
	g.auto_burst=false
	await step(12)
	tap(JOY_BUTTON_DPAD_UP)
	await step(6)
	if g.intro_active or g.route!=1 or not g.circuit.arriving or not g.enemies_attack or g.auto_music or not is_equal_approx(g.normal_damage_scale,.10):
		print("FAIL: D-pad up did not start the first breach")
		quit(1)
		return
	for i in 10800:
		decide()
		await step()
		monitor()
		if mistakes or g.life<g.MAX_LIFE:
			print("FAIL: pilot ",[f,g.wave,g.kills,g.life,g.move,g.shock.round_no,g.shock.beat,g.defense_text])
			quit(1)
			return
		if f%210==0:print("PILOT ",[f,g.route,g.kills,g.life,g.player.position,g.move,g.chain,g.run_score])
		if g.end and not g.shock.active:
			await step(12)
			await step(88)
			print("RESULT f=",f," route=",g.route," kills=",g.kills," grade=",g.grade," life=",g.life," executions=",executions," finishes=",finishes," relays=",relays," qte=",g.tally," history=",g.history)
			print("FOURTH ",[final_kos,locked_out,free_hits]," guarded=",blocked)
			var valid:bool=executions==4 and finishes==20 and relays==6 and empty_sides>=2 and g.tally==60 and final_kos==3
			if burst_mode:
				valid=activated and resumed and burst_hits==4 and burst_taps==4 and finishes==19 and final_kos==2
				valid=valid and executions==5 and relays==5 and empty_sides>=1 and g.tally==65
			valid=valid and responses==executions and landed==responses
			valid=valid and blocked and g.wave==3 and locked_out==2 and free_hits==4*final_kos
			valid=valid and matched==g.tally and matched>0 and not g.assisted and not g.perfect_mode
			valid=valid and g.foes.size()==10 and g.foes.all(func(e):return e.down and e.finishes==2)
			if g.end<0 or g.kills!=10 or g.grade!="SSS" or not valid or mistakes or g.life!=g.MAX_LIFE:
				print("FAIL: route grade, chain counts or timing ",[g.grade,executions,finishes,relays,g.tally,empty_sides,mistakes])
				quit(1)
				return
			await step(68)
			print("PLAYTHROUGH CLEAR ",f," frames, ",g.run_score," points")
			quit(0)
			return
	print("FAIL: run did not finish")
	quit(1)
