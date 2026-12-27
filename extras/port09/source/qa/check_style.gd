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

func rules():
	style.reset()
	check(style.tier==0 and style.peak==0 and style.meter==0. and game.run_score==0.,"fresh start")
	style.hit(false,0)
	style.broken()
	check(style.meter==0. and style.in_sync==0,"zero contacts and an idle chain award nothing")
	var boundaries:=[0.,.5,3.,6.,10.,15.,20.,26.]
	for i in range(1,boundaries.size()):
		var floor_score:float=boundaries[i]
		check(style.rank_for(floor_score-.5)==i-1 and style.rank_for(floor_score)==i and style.result(floor_score)==LETTERS[i],"exact half-point boundary for "+LETTERS[i])
	for i in range(1,27):
		style.hit(false)
		check(style.meter==i and game.run_score==i and style.in_sync==0 and style.damage_scale()==(1.5 if i==26 else 1.),"ordinary hit %d adds one point with no score multiplier"%i)
	check(style.label()=="SSS" and style.peak==7 and style.fill()==1.,"26 repeated contacts reach SSS")
	style.broken()
	check(style.meter==25.5 and style.label()=="SS" and style.peak==7 and style.damage_scale()==1.,"breaking the chain removes the bonus below 26 but preserves peak")
	style.hit(true)
	check(style.meter==27.5 and style.in_sync==1 and style.last_perfect and style.damage_scale()==1.5,"perfect hit adds two including on re-entry to SSS")
	style.hit(false,3)
	check(style.meter==30.5 and not style.last_perfect and style.in_sync==1,"three ordinary targets add exactly three")
	style.hit(true,3)
	check(style.meter==36.5 and style.in_sync==4,"three perfect targets add exactly six")
	style.step(60.)
	check(style.meter==36.5 and style.sss_time==60.,"one minute in SSS adds time without passive score decay")
	style.reset()
	style.hit(false)
	for i in 4:style.broken()
	check(style.meter==0. and style.tier==0 and style.peak==1,"negative scores are clamped at zero")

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
	await step(8)
	game.command("lock")
	game.direct("J")
	await step(35)
	check(game.contacts==1 and not game.shock.active and game.run_score==1.,"real hammer awards one point on contact")
	game.direct("N")
	check(game.contacts==1 and game.queued==13 and game.run_score==1.,"queued follow-up earns nothing")
	await step(39)
	game.direct("M")
	await step(63)
	check(game.history.has("Finish") and game.contacts>=2 and game.kills==0 and game.run_score==game.contacts and not game.foes[0].down and game.foes[0].hp>0. and game.foes[0].finishes==0,"free combo scores contacts without spending a life pip")
	game.reset_round(false)
	await step(8)
	game.command("lock")
	var foe=game.locked
	game.player.position=foe.position+Vector3.BACK*1.1
	await step(3)
	foe.face_hero()
	button(JOY_BUTTON_RIGHT_SHOULDER,true)
	button(JOY_BUTTON_RIGHT_SHOULDER,false)
	check(game.dash>0 and not game.guarding,"R1 starts an evasion without putting the hero on guard")
	game.incoming(foe)
	check(not game.perfect_dodge and not game.counter and not style.meter and not game.energy,"passive contact cannot farm dodge style or burst")
	game.enemies_attack=true
	game.incoming(foe)
	game.enemies_attack=false
	check(game.perfect_dodge and game.life==game.MAX_LIFE and game.energy>0 and style.meter==0. and not game.contacts,"live perfect dodge grants energy without points")
	var before_counter:float=foe.hp
	button(JOY_BUTTON_X,true)
	button(JOY_BUTTON_X,false)
	check(game.counter and not game.contacts and not game.run_score,"Square confirms a counter and grants no points during windup")
	await step(38)
	check(game.contacts==1 and game.run_score==1. and game.history.has("R"),"a landed dodge counter awards a single point")
	check(game.dodge_buff>0. and is_equal_approx(before_counter-foe.hp,game.Moves.TABLE[5][3]*game.normal_damage_scale*1.35),"dodge counter gains 35 percent damage without extra score")
	await step(90)
	check(game.dodge_buff==0.,"dodge boost expires")
	game.reset_round(false)
	await step(8)
	game.command("lock")
	foe=game.locked
	# Land each jab through the move graph. The 26th hit itself must benefit
	# from crossing the threshold, without a second style or damage event.
	for index in range(1,27):
		foe.hp=foe.max_hp
		var hp:float=foe.hp
		game.direct("G")
		for frame in 48:
			await step()
			if not game.move and game.stop<=0.:break
		var damage:float=hp-foe.hp
		check(game.contacts==index and game.chain==index and style.meter==index and absf(damage-(.975 if index==26 else .65))<.0001,"live punch %d damage %.3f"%[index,damage])
	check(style.tier==7 and style.peak==7 and not foe.down,"repeated live punches reach SSS on a living opponent")
	foe.face_hero()
	game.incoming(foe)
	check(game.life==game.MAX_LIFE and game.run_score==26. and style.tier==7,"passive contact preserves SSS and health")
	game.enemies_attack=true
	game.incoming(foe)
	game.enemies_attack=false
	check(game.life<game.MAX_LIFE and not game.chain and game.run_score==25.5 and style.tier==6 and style.peak==7,"real interruption charges one half-point and removes SSS")
	await step(38)
	foe.face_hero()
	var hp:float=game.life
	game.enemies_attack=true
	game.incoming(foe)
	game.enemies_attack=false
	check(game.life<hp and style.meter==25.5,"no further penalty without a live chain")

func clocks():
	game.reset_round(false)
	await step(8)
	style.hit(true,13)
	var before:float=style.sss_time
	game.menu(true)
	await step(12)
	check(style.sss_time==before and game.run_score==26.,"pause freezes the SSS clock")
	game.menu(false)
	game.stop=.2
	await step(5)
	check(style.sss_time>before and game.run_score==26.,"hit stop counts wall time without altering score")
	await step(240)
	check(game.run_score==26. and style.sss_time>4.,"idle time does not decay points")
	game.reset_round(true)
	await step(8)
	style.hit(true,13)
	game.time_left=.02
	await step(4)
	var at_end:float=style.sss_time
	style.hit(true)
	style.broken()
	await step(190)
	check(game.end==-1 and game.run_score==26. and style.sss_time==at_end and style.peak==7,"trial result freezes score, peak and time")

func toggle_assist():
	var key:=InputEventKey.new()
	key.keycode=KEY_F2
	key.physical_keycode=KEY_F2
	key.pressed=true
	game.testing=false
	game._input(key)
	game.testing=true

func button(code:JoyButton,pressed:bool):
	var key:=InputEventJoypadButton.new()
	key.device=0
	key.button_index=code
	key.pressed=pressed
	game.pad.dispatch(key)

func life_thresholds():
	game.reset_round(true)
	await step(8)
	game.command("lock")
	var foe=game.locked
	var hp:float=foe.max_hp
	for i in 2:
		game.deal(foe,hp*.25,1,"Jab",Vector3.FORWARD,foe.aim())
		check(is_equal_approx(foe.hp,hp*(.75-.25*i)) and not foe.finishes and not foe.down and foe.break_key.is_empty(),"damage alone keeps both pips at and above half health, hit "+str(i+1))
	game.deal(foe,foe.hp-.3,1,"Jab",Vector3.FORWARD,foe.aim())
	check(not foe.down and not foe.finishes and not game.kills and foe.break_key.is_empty(),"both pips stay lit up to the last fraction of health")
	game.direct("G")
	await step(19)
	check(foe.hp==0. and not foe.down and not foe.finishes and game.kills==0 and game.run_score==1. and foe.break_key=="CORE","a normal punch empties the bar and exposes a core without spending a pip")
	# Isolate this marker from the camera solver and verify actual physics
	# occlusion. Restore the gameplay camera before the next simulation tick.
	var camera:Transform3D=game.cam.global_transform
	var chest:Vector3=foe.rig.point("spine_03")
	game.cam.global_position=chest+Vector3(1.2,.52,.85)
	game.cam.look_at(chest,Vector3.UP)
	game.hud._physics_process(0.)
	check(game.hud._cores.has(foe) and chest.distance_to(game.hud._cores[foe])<.34,"visible red core follows the animated sternum")
	game.cam.global_position=game.player.position+Vector3.UP*.85+(game.player.position-foe.position)*.9
	game.cam.look_at(chest,Vector3.UP)
	game.hud._physics_process(0.)
	check(not game.hud._cores.has(foe),"ST between chest and camera hides the projected red core")
	game.cam.global_transform=camera
	var required:String=foe.break_key
	await step(25)
	game.direct("G")
	await step(41)
	check(game.run_score==1. and game.contacts==1 and foe.hp==0. and not foe.down and not foe.finishes and foe.break_key==required,"ordinary jabs cannot farm points or affect an empty target")

func special_scoring(launch:bool,boosted:bool,success:bool):
	game.reset_round(true)
	await step(8)
	game.command("lock")
	var foe=game.locked
	foe.take(foe.hp,1,"Jab",Vector3.FORWARD)
	var start:=25. if boosted else 0.
	if boosted:style.hit(false,25)
	await step(36)
	var label:="launch" if launch else "throw"
	if boosted:label+=" SSS"
	label+=" success" if success else " fallback"
	check(game.special.candidate()==foe and not game.shock.active and not game.tech_kind and game.run_score==start and foe.break_key=="CORE" and game.pad.prompt()=="△+○ / □+×","a broken foe offers both routes and gives no free points, "+label)
	var first:=JOY_BUTTON_X if launch else JOY_BUTTON_Y
	var second:=JOY_BUTTON_A if launch else JOY_BUTTON_B
	button(first,true)
	await step(2)
	button(second,true)
	button(first,false)
	button(second,false)
	var prompt=game.special
	check(prompt.qte and prompt.target==foe and prompt.index==0 and game.run_score==start,"execution starts without credit, "+label)
	if not prompt.qte:return
	for i in 2:
		await step(9)
		var symbol:String=prompt.key
		if i==1 and not success:symbol="○" if symbol=="□" else "□"
		var key:JoyButton=prompt.FACES.find_key(symbol)
		button(key,true)
		button(key,false)
		check(game.run_score==start and not game.contacts and not game.kills,"QTE input %d cannot grant points before contact, "%(i+1)+label)
	check(not prompt.qte and prompt.lethal==success and foe.hp==0. and not foe.finishes,"QTE result is reserved until contact, "+label)
	var q=game.shock
	var started:bool=(q.active and q.target==foe) if launch else (game.tech_kind==2 and game.tech_target==foe)
	check(started and game.contacts==0 and game.run_score==start,"special chord earns nothing until impact, "+label)
	if not started:return
	await step(4)
	game.menu(true,true)
	var remaining:float=game.time_left
	var hp:float=foe.hp
	await step(9)
	check(foe.hp==hp and game.time_left==remaining and game.run_score==start,"pause freezes the action and trial clock, "+label)
	game.menu(false)
	var steady:=true
	var slowest:=1.
	var elapsed:=0
	for i in 155:
		await step()
		elapsed+=1
		slowest=minf(slowest,game.tempo)
		if Engine.time_scale!=1. or game.tempo<.27 or game.tempo>1.:steady=false
		if game.contacts:break
	check(slowest<.36 if success else slowest==1.,"local slow motion on confirmed finish only, "+label)
	var score:=start+(2. if success else 1.)
	check(steady and game.contacts==1 and game.run_score==score and style.last_perfect==success,"one special contact scores once, "+label)
	if success:
		check(foe.hp==0. and foe.finishes==foe.SEALS and foe.break_key.is_empty() and foe.down and game.kills==1,"success removes both pips and grants one kill, "+label)
	else:
		check(foe.hp==foe.max_hp and foe.finishes==1 and foe.break_key.is_empty() and not foe.down and game.kills==0,"failed QTE removes only one pip even when crossing into SSS, "+label)
	check(absf(remaining-game.time_left-elapsed/60.)<.022,"trial uses wall time during "+label)
	await step(55)
	check(game.tempo==1. and game.run_score==score and game.contacts==1,"recovery and target selection award no extra points, "+label)

func action_timing():
	# Check actual combat time through every frame of hit stop and recovery.
	for attack in ["J","G","B","V","M"]:
		game.reset_round(false)
		await step(6)
		game.direct(attack)
		var steady:=true
		var contact:=false
		for tick in 82:
			await step()
			if game.stop>0:contact=true
			if game.tempo!=1. or game.hero.pace!=1. or Engine.time_scale!=1. or game.shock.active:steady=false
		check(contact and game.contacts>0,attack+" keeps authored hit stop")
		check(steady and not game.move,attack+" keeps free movement timing through recovery")
	game.reset_round(false)
	await step(7)
	game.direct("J")
	await step(57)
	check(game.move==4 and game.confirmed and not game.shock.active,"late input still inside native cancel frames")
	game.direct("N")
	await step(2)
	check(not game.shock.active and game.tempo==1. and game.move==13,"late link keeps normal speed")
	await step(28)
	check(game.history.has("K3") and game.contacts==2,"late follow-up reaches target")
	game.reset_round(false)
	await step(7)
	game.attack_gate=6.0 # isolate timeout from damage breaking the chain
	game.direct("G")
	await step(17)
	check(not game.shock.active and game.tempo==1. and game.chain==1,"jab builds the regular combo")
	await step(138)
	print("STYLE_TEST combo after 155 frames ",[game.chain,game.chain_t,game.life])
	check(game.chain==1 and game.chain_t>.20,"2.8 second continuity after a jab")
	await step(31)
	check(game.chain==0 and game.run_score==.5,"timeout deducts a single half-point")
	await step(210)
	check(game.chain==0 and game.run_score==.5,"expired chain incurs no second deduction")
	await life_thresholds()
	for launch in [true,false]:
		for boosted in [false,true]:
			for success in [true,false]:await special_scoring(launch,boosted,success)
	game.reset_round(false)
	await step(8)
	check(game.tempo==1. and game.hero.pace==1. and game.style.tier==0,"reset restores pace and rank")
	toggle_assist()
	check(game.perfect_mode and game.assisted and not game.run_score,"F2 marks the run assisted without granting points")
	game.command("lock")
	var bot=game.locked
	var health:float=bot.hp
	game.direct("G")
	await step(5)
	check(game.run_score==0. and bot.hp==health,"assisted windup earns nothing")
	await step(14)
	check(game.contacts==1 and game.run_score==2. and style.last_perfect and is_equal_approx(health-bot.hp,.65) and not bot.finishes and bot.break_key.is_empty(),"F2 doubles contact points only")
	toggle_assist()
	check(not game.perfect_mode and game.assisted,"disabling F2 preserves the record lockout")
	await step(25)
	game.direct("G")
	await step(19)
	check(game.contacts==2 and game.run_score==3. and not style.last_perfect,"regular points resume on the next hit")
	game.high_score=0.
	game.circuit.finish()
	check(game.high_score==0. and not game.new_record,"assisted scores stay out of the record")
	game.circuit.enter()
	await step(4)
	game.circuit.earn(12.)
	check(game.energy==12. and game.run_score==0.,"energy gain cannot inflate the score")
	check(style.result(25.5)=="SS" and style.result(26.)=="SSS","results use current hit points alone")

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	game.skip_intro()
	game.enemies_attack=false
	await step(12)
	style = game.style
	rules()
	await combat()
	await clocks()
	await action_timing()
	print("STYLE_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	quit(1 if failed else 0)
