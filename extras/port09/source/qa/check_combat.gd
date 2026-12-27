extends SceneTree

var game
var checks:=0
var failed:=0
func _initialize():
	if not OS.get_cmdline_user_args().has("--verify"):
		push_error("Pass -- --verify to run the combat suite.")
		quit(2)
		return
	run.call_deferred()

func step(n:=1):
	for i in n:
		await physics_frame

func test(ok:bool,msg:String):
	checks+=1
	if not ok:failed+=1
	print("TEST_RESULT ","OK   " if ok else "FAIL ",msg)

func damaged(bot)->bool:
	return not bot.down and bot.finishes==0 and bot.hp<bot.max_hp

func attempt(path:String,goal:int):
	game.reset_round(false)
	await step(6)
	tap(JOY_BUTTON_RIGHT_STICK)
	var bot=game.locked
	var prev=0
	var sent=0
	var anchor=Vector3.ZERO
	var drift=0.
	var hits=0
	var normal:=true
	if path.begins_with("V"):
		forward_axis(1.)
		await step(25)
		forward_axis(0.)
		await step(8)
	for i in 269:
		if sent<path.length():
			if path[sent]=="R" and game.contacts==goal-1 and game.relay_t<=0.:
				# Feed a real relay window explicitly: normal hits now preserve the foe.
				test(damaged(bot) and game.kills==0,"combo cannot open a KO relay on a living target")
				game.offer_relay()
			var ready:bool=game.relay_t>0 if path[sent]=="R" else game.confirmed and game.move!=prev
			if i==7 or (sent>0 and ready):
				prev=game.move
				game.command(path[sent])
				sent+=1
		await step()
		if game.shock.active or game.tempo!=1.:normal=false
		if hits<game.contacts:
			hits=game.contacts
			if hits==1:anchor=game.player.position
			if hits<=3:drift=maxf(drift,anchor.distance_to(game.player.position))
		if game.move==0 and i>9 and not game.relay_queued:break
	test(hits==goal and damaged(bot) and game.kills==0 and not game.move and sent==path.length(),"%s hits %s keys %s history %s drift %.3f"%[path,hits,sent,game.history,drift])
	test(normal,path+" stays outside QTE on every tick")
	await step(13)

func send(event:InputEvent):
	event.device=0
	game.testing=false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	game.testing=true

func tap(button:JoyButton):
	for state in [true,false]:
		var key:=InputEventJoypadButton.new()
		key.button_index=button
		key.pressed=state
		key.pressure=1. if state else 0.
		send(key)

func forward_axis(value:float):
	var motion:=InputEventJoypadMotion.new()
	motion.axis=JOY_AXIS_LEFT_Y
	motion.axis_value=value
	send(motion)

func passive_round(challenge:bool):
	game.reset_round(challenge)
	await step(8)
	var mode:="challenge" if challenge else "practice"
	test(not game.enemies_attack and game.trial==challenge and not game.route,mode+" supports passive enemies")
	tap(JOY_BUTTON_RIGHT_STICK)
	var foe=game.locked
	if challenge:
		foe.position=game.player.position+Vector3.FORWARD*3.4
		var before:float=game.gap(foe)
		await step(33)
		test(game.gap(foe)<before-.5,"challenge enemies still approach the player")
	game.player.position=foe.position+Vector3.BACK*1.1
	game.player.velocity=Vector3.ZERO
	foe.wait=0.
	game.attack_gate=0.
	foe.face_hero()
	test(game.can_see(foe) and game.gap(foe)<1.73,mode+" has a close unobstructed target")
	game.incoming(foe)
	test(game.life==game.MAX_LIFE and not game.stun and game.sparks.is_empty(),mode+" ignores direct enemy contact")
	var quiet:=true
	for i in 105:
		await step()
		for enemy in game.foes:
			if enemy.attack>0. or enemy.current.begins_with("Attack"):quiet=false
	test(quiet and game.life==game.MAX_LIFE and not game.stun and not game.end,mode+" enemies never wind up or deal damage at point blank")

func check_tuning():
	var exposed:=[]
	for field in game.get_property_list():
		if field.name in ["hit_stop_scale","camera_impact_scale","jump_cancel_window","rush_cooldown"] and field.hint==PROPERTY_HINT_RANGE and field.usage & PROPERTY_USAGE_EDITOR:
			exposed.append(field.name)
	test(exposed.size()==4,"four combat sliders visible to the Godot inspector")
	var settings=[game.hit_stop_scale,game.camera_impact_scale,game.jump_cancel_window,game.rush_cooldown]
	game.reset_round(false)
	await step(9)
	game.camera_impact_scale=0.0
	game.impulse=1.0
	game.camera_step(0.0)
	var still=game.cam.transform
	var base_fov=game.cam.fov
	game.impulse=0
	game.camera_step(0.0)
	var static_ok=game.cam.transform.is_equal_approx(still) and is_equal_approx(base_fov,game.cam.fov)
	game.camera_impact_scale=1.0
	game.impulse=1
	game.camera_step(0.0)
	test(static_ok and game.cam.fov<base_fov and not game.cam.transform.is_equal_approx(still),"camera impulse disabled and restored")
	game.hit_stop_scale=1.25
	game.jump_cancel_window=.21
	game.rush_cooldown=1.1
	tap(JOY_BUTTON_RIGHT_STICK)
	game.command("V")
	test(is_equal_approx(game.rush_cd,1.1),"custom rush cooldown")
	for i in 35:
		await step()
		if game.contacts>0:break
	test(game.contacts==1 and is_equal_approx(game.stop,game.Moves.TABLE[15][6]*1.25),"custom hit stop")
	test(is_equal_approx(game.jump_t,.21),"custom jump cancel window")
	game.hit_stop_scale=settings[0]
	game.camera_impact_scale=settings[1]
	game.jump_cancel_window=settings[2]
	game.rush_cooldown=settings[3]
	game.reset_round(false)
	await step(6)

func run():
	game=load("res://Fight.tscn").instantiate()
	root.add_child(game)
	game.skip_intro()
	# Isolate manual attacks and command routes. Direct finishers are exercised by check_shockchain.
	await step(12)
	test(game.foes.size()==7 and game.player.is_on_floor(),"duel spawn "+str(game.player.position))
	test(game.enemies_attack,"aggression on by default")
	game.enemies_attack=false
	await passive_round(false)
	await passive_round(true)
	for word in ["KPKCR","PKP","VPKC","PPKC","PKKC","KKP","KKKC","VKKC"]:
		await attempt(word,6 if word=="KPKCR" else (3 if word in ["PKP","KKP"] else 5))
	game.reset_round(false)
	await step(7)
	game.command("V")
	test(game.move==0,"internal rush command requires a target")
	tap(JOY_BUTTON_RIGHT_STICK)
	game.command("K")
	await step(7)
	game.command("P")
	await step(4)
	var origin=game.player.position
	forward_axis(-1.)
	await step(22)
	game.command("K")
	await step(46)
	test(game.contacts==3 and game.player.position.distance_to(origin)<.012,"prebuffer & hold left stick "+str(game.history)+" "+str(game.player.position.distance_to(origin)))
	forward_axis(0.)
	await step(48)
	game.command("C")
	test(game.move==0,"late follow-up rejected")
	game.reset_round(false)
	await step(8)
	tap(JOY_BUTTON_RIGHT_STICK)
	game.command("P")
	await step(15)
	game.command("P")
	await step(20)
	game.command("C")
	await step(72)
	test(game.contacts==4 and damaged(game.foes[0]) and game.kills==0 and not game.shock.active,"plain triple punch records both last impacts %s"%[game.history])
	game.reset_round(false)
	await step(8)
	tap(JOY_BUTTON_RIGHT_STICK)
	var bot=game.locked
	game.command("F")
	await step(18)
	game.command("F")
	await step(29)
	game.command("P")
	for i in 55:
		if game.move==7 and game.confirmed:break
		await step()
	test(game.move==7 and game.confirmed and game.frame<16,"air link before jump "+str(game.frame))
	tap(JOY_BUTTON_TOUCHPAD)
	test(game.cancelled and not game.move,"reset air chain")
	await step(4)
	game.command("P")
	await step(21)
	game.command("K")
	var spiked=false
	for i in 75:
		await step()
		if game.move==8 and bot.slam and bot.air>0:
			if not spiked:test(abs(game.player.position.y-bot.aim(0).y)<.55,"spike gap "+str(game.player.position.y-bot.aim(0).y))
			spiked=true
	test(game.contacts==6 and damaged(bot) and game.kills==0 and bot.landed==1 and game.history.has("Dive") and spiked,"air cancel & slam %s history %s landing %s"%[game.contacts,game.history,bot.landed])
	game.reset_round(false)
	await step(10)
	tap(JOY_BUTTON_RIGHT_STICK)
	bot=game.locked
	game.player.position=bot.position+Vector3.BACK*1.1
	game.enemies_attack=true
	bot.wait=.015
	await step(27)
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	await step(4)
	game.command("P")
	await step(54)
	test(game.life==game.MAX_LIFE and game.history.has("R"),"dodge counter %s hp %s"%[game.history,game.life])
	test(not game.shock.active,"counter has no QTE bonus")
	game.enemies_attack=false
	game.reset_round(true)
	await step(26)
	test(game.time_left<45.0 and game.time_left>44.2,"training timer")
	tap(JOY_BUTTON_RIGHT_STICK)
	game.command("F")
	game.time_left=.03
	await step(4)
	test(game.end==-1 and not game.move,"challenge timeout interrupts attacks")
	game.reset_round(false)
	await step(12)
	tap(JOY_BUTTON_RIGHT_STICK)
	bot=game.locked
	game.player.position=bot.position+Vector3.BACK*1.1
	await step(5)
	game.offer_relay()
	game.command("R")
	test(game.relay_queued,"R primed")
	game.incoming(bot)
	test(game.life==game.MAX_LIFE and game.relay_queued and not game.stun,"passive contact leaves queued relay intact")
	game.enemies_attack=true
	game.incoming(bot)
	await step(23)
	test(game.life==game.MAX_LIFE-14. and not game.history.has("Reap") and not game.relay_queued and not game.relay_t,"hit interrupts pending relay "+str([game.life,game.history,game.relay_queued,game.relay_t]))
	game.enemies_attack=false
	game.reset_round(false)
	await step(8)
	tap(JOY_BUTTON_RIGHT_STICK)
	game.command("P")
	await step(15)
	game.command("P")
	await step(20)
	test(game.locked.hp>0. and game.locked.hp<game.locked.max_hp and not game.shock.active,"two blows deal damage without locking movement")
	game.command("C")
	await step(60)
	test(game.locked.hp>0. and not game.special_input(4),"four hits alone cannot unlock a break")
	game.locked.take(game.locked.hp,1,"Jab",Vector3.FORWARD)
	test(game.special_input(5) and game.special.qte,"explicit QTE start")
	game.trial=true
	game.kills=6
	game.time_left=.2
	await step(70)
	test(game.end==-1 and not game.shock.active and not game.special.qte and game.kills==6,"expired timer cannot become clear")
	game.reset_round(false)
	await step(6)
	game.trial=true
	game.kills=6
	tap(JOY_BUTTON_RIGHT_STICK)
	game.command("P")
	await step(15)
	game.command("K")
	await step(28)
	game.command("P")
	await step(52)
	bot=game.foes[0]
	test(not game.end and game.kills==6 and damaged(bot),"ordinary combo cannot award the seventh KO")
	bot.take(bot.hp,1,"Jab",Vector3.FORWARD)
	var started:bool=game.special_input(5)
	test(started and game.special.target==bot,"empty HP permits a finishing sequence")
	if started:
		for attempt_index in 2:
			if attempt_index==1:
				bot.take(bot.hp,1,"Jab",Vector3.FORWARD)
				bot.position=game.player.position+Vector3.FORWARD*1.1
				test(game.special_input(5),"second empty bar reopens the next finisher")
			for frame in 220:
				await step()
				if game.end or (game.shock.beat==game.shock.RELAY and game.shock.spent):break
			if not attempt_index:
				test(not game.end and game.kills==6 and bot.finishes==1 and not bot.down and bot.hp==bot.max_hp and game.shock.beat==game.shock.RELAY,"first finisher refreshes the bar and keeps the target available")
				game.shock.handle("B")
				await step(75)
				test(not game.shock.active and bot.finishes==1,"repeated trigger does not spend another seal")
	test(game.end==1 and game.kills==7 and bot.down and bot.finishes==2,"second finisher awards the seventh KO and clears trial")
	game.reset_round(false)
	await step(10)
	test(game.life==game.MAX_LIFE and game.foes.size()==7,"practice reset")
	game.menu(true,true)
	game.menu(false)

	await check_tuning()
	tap(JOY_BUTTON_RIGHT_STICK)
	test(game.locked!=null,"R3 locks")
	tap(JOY_BUTTON_X)
	await step(14)
	tap(JOY_BUTTON_A)
	await step(38)
	test(game.history==["Press","K2FromJab"] and game.contacts==2,"Square + Cross sequential pad inputs "+str(game.history))
	tap(JOY_BUTTON_START)
	test(game.paused and game.help,"Options overlay")
	tap(JOY_BUTTON_Y)
	await step(5)
	test(not game.paused and not game.route and not game.trial and game.player.is_on_floor(),"Triangle returns to practice from pause")
	print("TEST_RESULT SUMMARY ",checks," cases, ",failed," failed")
	quit(failed)
