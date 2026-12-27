extends SceneTree

# End-to-end playthrough. Only apply movement and commands, no health/position overrides.
var g
var f:=0
var word:=""
var pos:=0
var take:=0
var prev:=0
var burst:=0
var plans:=["PPC","KPKC","VPKC","FFPK","PKP","KKKC","PKP"]
var elite_wait:=0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	play.call_deferred()

func step(n:=1):
	for i in n:
		await physics_frame
		f+=1

func decide():
	g.forced_input=Vector2.ZERO
	if g.end or g.stun>0 or g.intro_left>0:return
	if g.pair:
		if g.cue and g.cue_age>=.39*g.cue_span:g.command(g.cue_key)
		return
	if g.energy>=100 and not g.burst_time and g.locked and g.gap(g.locked)<5 and (g.route==1 or g.elite or g.kills<=2):
		g.command("X")
		burst+=1
		print("ACTIVATE ",f," ",g.energy)
	if g.dash:
		if g.perfect_dodge:g.command("P")
		return
	if g.cue=="RELAY" and g.cue_age>=.32*g.cue_span and not g.elite and g.kills<5:
		g.command("R")
		return
	if g.move:
		if g.move==9 and g.frame>=13 and pos<word.length() and word[pos]=="P":
			g.command("P")
			pos+=1
			return
		if g.move==7 and g.frame>=10 and pos<word.length():
			g.command("K")
			pos+=1
			return
		if pos<word.length() and g.cue!="" and g.cue_age>=.40*g.cue_span and prev!=g.move:
			prev=g.move
			g.command(word[pos])
			pos+=1
		return
	var e=g.locked
	if not e or e.down:
		g.command("lock")
		return
	var d=g.gap(e)
	if e==g.elite and elite_wait<60:
		elite_wait+=1
		if e.attack>.36:
			g.command("shift")
			elite_wait=60
		return
	if f<64:return
	var opening=plans[take%plans.size()]
	if d>2.65 and not g.rush_available():
		g.forced_input=Vector2.UP
		return
	if d>2.65 or opening.begins_with("V"):
		if g.rush_available():opening="VPKC"
		else:opening="PKP"
	word=opening
	take+=1
	pos=1
	prev=0
	g.command(word[0])

func play():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	await step(12)
	g.circuit.enter()
	await step(20)
	for i in 4200:
		decide()
		await step()
		if f%210==0:print("PILOT ",[f,g.route,g.kills,g.life,g.player.position,g.move,g.chain,g.run_score])
		if g.end and not g.pair:
			await step(12)
			await step(88)
			print("RESULT f=",f," route=",g.route," kills=",g.kills," grade=",g.grade," life=",g.life," history=",g.history)
			if g.end<0:quit(1);return
			await step(68)
			print("PLAYTHROUGH CLEAR ",f," frames ",burst," burst uses, ",g.run_score," points")
			await preload("res://qa/release_fight.gd").finish(g)
			quit(0)
			return
	print("FAIL: run did not finish")
	quit(1)
