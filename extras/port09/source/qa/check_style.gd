extends SceneTree

# Rank rules are tested separately from the real combat event wiring.
const LETTERS := ["", "D", "C", "B", "A", "S", "SS", "SSS"]
var game
var style
var checks := 0
var failed := 0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name() != "headless":
		push_error("Run check_style.gd with --headless and -- --verify")
		quit(2)
		return
	run.call_deferred()

func step(n := 1):
	for i in n:
		await physics_frame

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failed += 1
	print("STYLE_TEST ", "OK   " if ok else "FAIL ", label)

func notes(perfect:bool,n:int):
	for i in n:style.hit(perfect,style.NOTE,1)

func rules():
	style.reset()
	check(style.tier==0 and style.peak==0 and game.run_score==0.,"fresh start")
	var boundaries:=[0.,.5,3.,7.,12.,19.,27.,36.]
	var grades:=[0,0,400,550,680,800,900,970]
	for i in range(1,boundaries.size()):
		var floor_score:float=boundaries[i]
		check(style.rank_for(floor_score-.5)==i-1 and style.rank_for(floor_score)==i,"live boundary for "+LETTERS[i])
		check(style.result(grades[i])==LETTERS[i] and (i==1 or style.result(grades[i]-1)==LETTERS[i-1]),"record boundary for "+LETTERS[i])
	for i in 32:style.hit(false,style.NORMAL,1)
	check(style.meter==1.5 and style.tier==1,"one move cannot grind style")
	for i in 80:style.hit(false,style.NORMAL,1+i%3)
	check(style.meter==18. and style.tier==4 and not style.perfect_notes,"varied off-beat attacks stop at A")
	style.reset()
	notes(true,17)
	check(style.meter==34. and style.damage_scale()==1.,"perfect repeated prompts have no repeat tax")
	notes(true,1)
	check(style.meter==36. and style.label()=="SSS" and style.damage_scale()==1.5,"eighteenth perfect crosses into SSS")
	notes(true,12)
	check(style.meter==40. and style.fill()==1. and style.damage_scale()==1.5,"live style is capped")
	notes(false,5)
	check(style.meter==35. and style.tier==6 and style.damage_scale()==1.,"loose timing falls out of SSS")
	style.broken(false,3)
	check(style.meter==27. and style.breaks==1 and style.peak==7,"timeout removes eight and keeps peak")
	style.step(1.)
	check(style.meter==25. and style.breaks==1,"post-timeout drain does not count more breaks")
	style.miss()
	style.broken(true,0,true)
	check(style.meter==9. and style.missed==1 and style.hurts==1,"a missed reply with damage costs sixteen in total")
	style.broken(true)
	check(style.meter==0. and style.hurts==2 and style.tier==0,"even a hit without a chain affects defense")
	style.reset()
	game.route=1
	game.kills=10
	notes(true,12)
	check(game.run_score==1000 and style.timing_points()==600 and style.flow_points()==250 and style.guard_points()==150,"perfect port")
	for i in 100:style.hit(false,style.BURST)
	check(game.run_score==1000 and style.perfect_notes==12,"burst attacks do not inflate timing or total")
	style.broken(true,1)
	check(game.run_score==960 and style.result(game.run_score)=="SS","one unblocked hit loses the flawless grade")
	style.broken(false,2)
	check(game.run_score==935 and style.flow_points()==225,"one abandoned string costs 25 flow")
	style.reset()
	notes(false,18)
	check(game.run_score==700 and style.result(game.run_score)=="A" and style.tier<=5,"all early presses stay below S")
	style.reset()
	for i in 12:style.hit(true,style.NOTE,2,true)
	check(style.good_notes==12 and not style.perfect_notes and style.timing_points()==300,"mashing wrong keys before the correct cue cannot farm accuracy")
	style.reset()
	notes(true,6)
	style.miss()
	notes(false,3)
	check(style.timing_points()==450 and style.best_phrase==6 and style.flow_points()==125,"miss counts once and splits the streak")
	game.kills=5
	check(game.run_score==363,"partial runs only receive cleared progress")
	game.route=0
	game.kills=0
	style.reset()

func combat():
	game.reset_round(false)
	await step(8)
	check(style.peak==0 and style.tier==0,"new round clears style")
	game.forced_input=Vector2.DOWN
	await step(42)
	game.forced_input=Vector2.ZERO
	await step(6)
	game.direct("G")
	await step(36)
	check(game.history.has("Press") and game.contacts==0 and style.meter==0,"air swing earns no credit")
	game.reset_round(false)
	game.foes[0].hp=4.*game.normal_damage_scale
	await step(8)
	game.command("lock")
	game.direct("J")
	await step(35)
	check(game.contacts==1 and not game.cue and style.meter==1.,"real hammer awards one point on contact")
	game.direct("N")
	check(game.tally==0 and game.queued==13 and style.meter==1.,"queued follow-up earns nothing")
	await step(39)
	game.direct("M")
	await step(63)
	check(game.history.has("Finish") and game.contacts>=2 and game.kills==0 and style.meter==game.contacts-.5 and not game.foes[0].down and game.foes[0].hp>0. and game.foes[0].finishes==0,"second hit of a single spin has reduced value without spending a finish")
	game.reset_round(false)
	await step(8)
	game.command("lock")
	var foe=game.locked
	game.player.position=foe.position+Vector3.BACK*1.1
	await step(3)
	foe.face_hero()
	game.command("shift")
	game.incoming(foe)
	check(not game.perfect_dodge and not game.counter and not style.meter and not game.energy,"passive contact cannot farm dodge style or burst")
	game.enemies_attack=true
	game.incoming(foe)
	game.enemies_attack=false
	check(game.perfect_dodge and game.life==game.MAX_LIFE and game.energy>0 and style.meter==0. and not game.tally,"live perfect dodge grants energy without points")
	game.reset_round(false)
	await step(8)
	game.command("lock")
	foe=game.locked
	for index in range(1,9):
		foe.hp=foe.max_hp
		game.direct("G")
		for frame in 48:
			await step()
			if not game.move and game.stop<=0.:break
		check(game.contacts==index and game.chain==index and style.meter<=1.5,"live repeated jab %d cannot farm rank"%index)
	style.reset()
	notes(true,18)
	foe.face_hero()
	game.incoming(foe)
	check(game.life==game.MAX_LIFE and style.meter==36. and style.tier==7,"passive contact preserves SSS and health")
	game.enemies_attack=true
	game.incoming(foe)
	game.enemies_attack=false
	check(game.life<game.MAX_LIFE and not game.chain and style.meter==20. and style.peak==7 and style.hurts==1,"a real interruption removes SSS")
	await step(38)
	foe.face_hero()
	var hp:float=game.life
	game.enemies_attack=true
	game.incoming(foe)
	game.enemies_attack=false
	check(game.life<hp and style.hurts==2 and style.breaks==0,"a second real hit costs defense, no fabricated timeout")

func clocks():
	game.reset_round(false)
	await step(8)
	notes(true,18)
	var before:float=style.sss_time
	game.menu(true)
	await step(12)
	check(style.sss_time==before and style.meter==36.,"pause freezes the SSS clock")
	game.menu(false)
	game.stop=.2
	await step(5)
	check(style.sss_time>before and style.meter==36.,"hit stop counts wall time without altering score")
	game.reset_round(true)
	await step(8)
	notes(true,18)
	game.time_left=.02
	await step(4)
	var at_end:float=style.sss_time
	style.hit(true)
	style.broken()
	await step(190)
	check(game.end==-1 and style.meter==36. and style.sss_time==at_end and style.peak==7,"trial result freezes score, peak and time")

func tempo_suite():
	# A hit stop holds contact poses, but the pursuit clock is reserved for
	# explicit executions. Check every tick through recovery, including air.
	for attack in ["J","G","B","V","M"]:
		game.reset_round(false)
		await step(6)
		game.direct(attack)
		var steady:=true
		var contact:=false
		for tick in 82:
			await step()
			if game.stop>0:contact=true
			if game.tempo!=1. or game.hero.pace!=1. or Engine.time_scale!=1. or game.cue or game.shock.active or game.tally:steady=false
		check(contact and game.contacts>0,attack+" keeps authored hit stop")
		check(steady and not game.move,attack+" has no QTE slowdown through recovery")
	game.reset_round(false)
	await step(7)
	game.direct("J")
	await step(57)
	check(game.move==4 and game.confirmed and not game.cue,"late input still inside native cancel frames")
	game.direct("N")
	await step(2)
	check(game.tally==0 and game.tempo==1. and game.move==13,"late link keeps normal speed")
	await step(28)
	check(game.history.has("K3") and game.contacts==2,"late follow-up reaches target")
	game.reset_round(false)
	await step(7)
	game.attack_gate=6.0 # isolate timeout from damage breaking the chain
	game.direct("G")
	await step(17)
	check(not game.cue and game.tempo==1. and game.chain==1,"jab builds normal chain without focus")
	await step(138)
	print("STYLE_TEST combo after 155 frames ",[game.chain,game.chain_t,game.life])
	check(game.chain==1 and game.chain_t>.20,"2.8 second continuity after a jab")
	await step(31)
	check(game.chain==0 and style.meter==0. and style.breaks==0,"a single jab timing out loses momentum without a flow penalty")
	await step(210)
	check(game.chain==0 and style.meter==0. and style.breaks==0,"expired chain incurs no second deduction")
	game.reset_round(true)
	await step(8)
	game.command("lock")
	game.direct("G")
	await step(11)
	game.direct("H")
	await step(24)
	check(game.combo_special(2) and game.shock.active,"a charged target can begin explicit focus")
	for i in 90:
		await step()
		if game.shock.beat==1 and game.cue and game.tempo<1.:break
	check(game.cue and game.tempo<1. and game.tally==0,"slow motion starts on the first execution input")
	var start_time:float=game.time_left
	await step(32)
	check(game.tempo<1. and absf(start_time-game.time_left-32./60.)<.022,"time attack is still wall-clock during slow motion")
	game.menu(true,true)
	var frozen:float=game.cue_age
	await step(9)
	check(game.cue_age==frozen,"pause freezes QTE despite slow motion")
	game.menu(false)
	for i in 120:
		if game.shock.beat_left()<=.03:break
		await step()
	var struck:float=style.meter
	game.command(game.cue_key)
	await step(1)
	check(game.tally==1 and game.tempo==1. and game.shock.last_sync and style.meter==struck,"a PERFECT answer restores speed without granting points before contact")
	for i in 60:
		await step()
		if game.contacts==3:break
	check(game.contacts==3 and style.meter==struck+2. and style.in_sync==1,"one actual PERFECT contact earns exactly two points")
	game.reset_round(false)
	check(game.tempo==1. and game.hero.pace==1. and game.style.tier==0,"reset during focus restores pace and rank")
	game.circuit.enter()
	await step(4)
	game.circuit.earn(12.)
	check(game.energy==12. and game.run_score==0.,"energy gain cannot inflate the score")
	check(style.result(969)=="SS" and style.result(970)=="SSS","last record boundary")

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	# Isolate manual attacks and command routes. Automatic entry is exercised by check_shockchain.
	game.auto_music=false
	game.auto_burst=false
	game.enemies_attack=false
	await step(12)
	style = game.style
	rules()
	await combat()
	await clocks()
	await tempo_suite()
	print("STYLE_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	quit(1 if failed else 0)
