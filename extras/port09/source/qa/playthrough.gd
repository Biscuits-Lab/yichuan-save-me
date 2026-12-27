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

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	play.call_deferred()

func step(n:=1):
	for i in n:
		await physics_frame
		f+=1

func start_chain():
	var chord:=[JOY_BUTTON_X,JOY_BUTTON_A] if g.wave%2 else [JOY_BUTTON_Y,JOY_BUTTON_B]
	for index in 4:
		var button:=InputEventJoypadButton.new()
		button.button_index=chord[mini(index,3-index)]
		button.pressed=index<2
		g.pad.dispatch(button)
	if g.shock.active:
		executions+=1
		source_wave=g.wave

func trigger(left:bool):
	for value in [.92,0.]:
		var motion:=InputEventJoypadMotion.new()
		motion.axis=JOY_AXIS_TRIGGER_LEFT if left else JOY_AXIS_TRIGGER_RIGHT
		motion.axis_value=value
		g.pad.dispatch(motion)

func transfer():
	var q=g.shock
	var left:bool=q.left_target!=null and (q.right_target==null or relays%2==0)
	var destination=q.left_target if left else q.right_target
	if not destination:return
	# On the final target of each group exactly one direction is available.
	if not q.left_target or not q.right_target:
		var before:int=g.tally
		var round_no:int=q.round_no
		trigger(not left)
		if q.beat!=10 or q.round_no!=round_no or g.tally!=before:mistakes+=1
		empty_sides+=1
	trigger(left)
	if q.target==destination:relays+=1
	else:mistakes+=1

func decide():
	if g.end or g.stun>0 or g.intro_left>0.:return
	var q=g.shock
	if q.active:
		if q.beat==10:
			if g.wave!=source_wave:
				mistakes+=1
				return
			transfer()
		elif q.beat>0 and q.beat_left()<=.04:
			var shoulder:="K" if source_wave==1 else "B"
			g.command(shoulder if q.beat==5 else q.KEYS[q.beat])
			if not q.last_sync:mistakes+=1
		return
	if g.energy>=100 and not g.burst_time and g.locked and g.gap(g.locked)<5:
		g.command("X")
		burst+=1
		print("ACTIVATE ",f," ",g.energy)
	if g.move:
		if not g.confirmed or not g.target or g.target.down or g.stop>0:return
		if g.floor_time>0 and g.special.eligible(g.target):
			start_chain()
		elif not g.queued and g.move in [1,2,15]:
			g.command("P")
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
			print("RESULT f=",f," route=",g.route," kills=",g.kills," grade=",g.grade," life=",g.life," executions=",executions," relays=",relays," qte=",g.tally," history=",g.history)
			if g.end<0 or g.kills!=7 or g.grade!="SSS" or executions!=3 or relays!=4 or empty_sides<2 or g.tally!=43 or mistakes:
				print("FAIL: route grade, chain counts or timing ",[g.grade,executions,relays,g.tally,empty_sides,mistakes])
				quit(1)
				return
			await step(68)
			print("PLAYTHROUGH CLEAR ",f," frames ",burst," burst uses, ",g.run_score," points")
			await preload("res://qa/release_fight.gd").finish(g)
			quit(0)
			return
	print("FAIL: run did not finish")
	quit(1)
