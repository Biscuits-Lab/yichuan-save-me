extends SceneTree

# End-to-end playthrough. Only apply movement and commands, no health/position overrides.
var g
var f:=0
var burst:=0
var executions:=0
var relays:=0
var mistakes:=0
var source_wave:=0
var empty_sides:=0
var finishes:=0
var boss_break:=false
var seen_wave:=0
var contacts_at_spawn:=0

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
		g.pad.dispatch(motion)

func shoulder(left:bool):
	for state in [true,false]:
		var button:=InputEventJoypadButton.new()
		button.button_index=JOY_BUTTON_LEFT_SHOULDER if left else JOY_BUTTON_RIGHT_SHOULDER
		button.pressed=state
		g.pad.dispatch(button)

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
		if q.beat!=10 or q.round_no!=round_no or g.tally!=before:mistakes+=1
		empty_sides+=1
	shoulder(left)
	if q.target==destination and q.branch==2:relays+=1
	else:mistakes+=1

func decide():
	if g.end or g.stun>0 or g.intro_left>0.:return
	var q=g.shock
	if seen_wave!=g.wave:
		seen_wave=g.wave
		contacts_at_spawn=g.contacts
		for foe in g.foes:
			if not foe.down and foe.max_hp!=(48. if foe.champion else 18.):mistakes+=1
	if g.wave==3 and finishes==7 and not boss_break and not q.active:
		boss_break=true
		if not g.elite or g.elite.down or g.elite.hp!=24. or g.elite.rig.rank!=2 or g.kills!=6 or g.rhythm_hits:
			mistakes+=1
		source_wave=0
		contacts_at_spawn=g.contacts
	if q.active:
		# No manual execution input. Only the third confirmed strike in each
		# wave or boss phase can start the music sequence. Transfers do not count as starts.
		if source_wave!=g.wave and q.round_no==1 and q.beat!=10:
			source_wave=g.wave
			executions+=1
			if g.contacts-contacts_at_spawn!=3:mistakes+=1
			print("AUTO ",f," wave ",source_wave," contacts ",g.contacts," target ",q.target.name)
		if q.beat==10:
			if g.wave!=source_wave:
				mistakes+=1
				return
			if q.target.down:
				transfer()
			else:
				var prior:int=g.tally
				trigger(finishes%2==0)
				if q.beat==0 and g.tally==prior:finishes+=1
				else:mistakes+=1
		elif q.beat>0 and q.beat_left()<=.04:
			if q.beat==5:trigger(source_wave!=1)
			else:g.command(q.KEYS[q.beat])
			if not q.last_sync:mistakes+=1
		return
	if g.energy>=100 and not g.burst_time and g.locked and g.gap(g.locked)<5:
		g.command("X")
		burst+=1
		print("ACTIVATE ",f," ",g.energy)
	if g.move:
		if not g.confirmed or not g.target or g.target.down or g.stop>0:return
		if not g.queued and g.move in [1,15]:
			g.command("P")
		elif not g.queued and g.move==2:
			# A third heavy strike starts the rhythm section on normal and elite foes.
			g.direct("J")
		return
	var e=g.locked
	if not e or e.down:
		g.command("lock")
		return
	if f<64 or not g.floor_time:return
	if g.gap(e)>2.65:
		if g.rush_available():g.command("V")
	else:g.command("P")

func play():
	g=load("res://Fight.tscn").instantiate()
	g.enemies_attack=true
	root.add_child(g)
	g.skip_intro()
	await step(12)
	g.circuit.enter()
	await step(20)
	for i in 7200:
		decide()
		await step()
		if f%210==0:print("PILOT ",[f,g.route,g.kills,g.life,g.player.position,g.move,g.chain,g.run_score])
		if g.end and not g.shock.active:
			await step(12)
			await step(88)
			print("RESULT f=",f," route=",g.route," kills=",g.kills," grade=",g.grade," life=",g.life," executions=",executions," finishes=",finishes," relays=",relays," qte=",g.tally," history=",g.history)
			if g.end<0 or g.kills!=7 or g.grade!="SSS" or not boss_break or executions!=4 or finishes!=8 or relays!=4 or empty_sides<2 or g.tally!=52 or mistakes or g.life!=g.MAX_LIFE:
				print("FAIL: route grade, chain counts or timing ",[g.grade,executions,finishes,relays,g.tally,empty_sides,mistakes])
				quit(1)
				return
			await step(68)
			print("PLAYTHROUGH CLEAR ",f," frames ",burst," burst uses, ",g.run_score," points")
			await preload("res://qa/release_fight.gd").finish(g)
			quit(0)
			return
	print("FAIL: run did not finish")
	quit(1)
