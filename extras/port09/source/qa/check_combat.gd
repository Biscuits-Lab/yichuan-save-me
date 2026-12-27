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

func attempt(path:String,goal:int):
	game.reset_round(false)
	await step(6)
	game.command("lock")
	var bot=game.locked
	var prev=0
	var sent=0
	var anchor=Vector3.ZERO
	var drift=0.
	var hits=0
	if path.begins_with("V"):
		game.forced_input=Vector2.DOWN
		await step(25)
		game.forced_input=Vector2.ZERO
		await step(8)
	for i in 269:
		if sent<path.length():
			if i==7 or (sent>0 and game.cue!="" and game.cue_age>=game.cue_span*.43 and game.move!=prev):
				prev=game.move
				game.command(path[sent])
				sent+=1
		await step()
		if hits<game.contacts:
			hits=game.contacts
			if hits==1:anchor=game.player.position
			if hits<=3:drift=maxf(drift,anchor.distance_to(game.player.position))
		if game.move==0 and i>9:break
	test(hits==goal and bot.down and not game.move and sent==path.length(),"%s hits %s keys %s history %s drift %.3f"%[path,hits,sent,game.history,drift])
	await step(13)

func tap(button:int,mouse:=false):
	for state in [true,false]:
		var ev
		if mouse:
			ev=InputEventMouseButton.new()
			ev.button_index=button
		else:
			ev=InputEventKey.new()
			ev.keycode=button
			ev.physical_keycode=button
		ev.pressed=state
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await step()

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
	game.command("lock")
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
	await step(12)
	test(game.foes.size()==7 and game.player.is_on_floor(),"duel spawn "+str(game.player.position))
	for word in ["KPKCR","PKP","VPKC","PPKC","PKKC","KKP","KKKC","VKKC"]:
		await attempt(word,6 if word=="KPKCR" else (3 if word in ["PKP","KKP"] else 5))
	game.reset_round(false)
	await step(7)
	game.command("V")
	test(game.move==0,"internal rush command requires a target")
	game.command("lock")
	game.command("K")
	await step(7)
	game.command("P")
	await step(4)
	var origin=game.player.position
	game.forced_input=Vector2.UP
	await step(22)
	game.command("K")
	await step(46)
	test(game.contacts==3 and game.player.position.distance_to(origin)<.012,"prebuffer & hold W "+str(game.history)+" "+str(game.player.position.distance_to(origin)))
	game.forced_input=Vector2.ZERO
	await step(48)
	game.command("C")
	test(game.move==0,"late follow-up rejected")
	game.reset_round(false)
	await step(8)
	game.command("lock")
	game.command("P")
	await step(15)
	game.command("P")
	await step(20)
	game.command("C")
	await step(26)
	game.command("P")
	await step(26)
	game.command("K")
	await step(65)
	test(game.pair_score==2 and game.contacts==4 and game.kills==1,"paired QTE %s hits %s %s"%[game.pair_score,game.contacts,game.history])
	game.reset_round(false)
	await step(8)
	game.command("lock")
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
	game.command("jump")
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
	test(game.contacts==6 and bot.down and bot.landed==1 and game.history.has("Dive") and spiked,"air cancel & slam %s history %s landing %s"%[game.contacts,game.history,bot.landed])
	game.reset_round(false)
	await step(10)
	game.command("lock")
	bot=game.locked
	game.player.position=bot.position+Vector3.BACK*1.1
	bot.wait=.015
	await step(27)
	game.command("shift")
	await step(4)
	game.command("P")
	await step(54)
	test(game.life==100 and game.history.has("R"),"dodge counter %s hp %s"%[game.history,game.life])
	game.reset_round(true)
	await step(26)
	test(game.time_left<45.0 and game.time_left>44.2,"training timer")
	game.command("lock")
	game.command("F")
	game.time_left=.03
	await step(4)
	test(game.end==-1 and not game.move,"challenge timeout interrupts attacks")
	game.reset_round(false)
	await step(12)
	game.command("lock")
	bot=game.locked
	game.player.position=bot.position+Vector3.BACK*1.1
	await step(5)
	game.offer_relay()
	game.command("R")
	test(game.relay_queued,"R primed")
	game.incoming(bot)
	await step(23)
	test(game.life==86 and not game.history.has("Reap") and not game.relay_queued and not game.relay_t,"hit interrupts pending relay "+str([game.life,game.history,game.relay_queued,game.relay_t]))
	game.reset_round(false)
	await step(8)
	game.command("lock")
	game.command("P")
	await step(15)
	game.command("P")
	await step(20)
	game.command("C")
	await step(26)
	test(game.pair!=null,"execution start")
	game.trial=true
	game.kills=6
	game.time_left=.2
	await step(70)
	test(game.end==-1 and not game.pair and game.kills==6,"expired timer cannot become clear")
	game.reset_round(false)
	await step(6)
	game.trial=true
	game.kills=6
	game.command("lock")
	game.command("P")
	await step(15)
	game.command("K")
	await step(28)
	game.command("P")
	await step(52)
	test(game.end==1 and game.kills==7,"seventh KO clears trial")
	game.reset_round(false)
	await step(10)
	test(game.life==100 and game.foes.size()==7,"practice reset")
	game.menu(true,true)
	game.menu(false)

	await check_tuning()
	game.testing=false
	await tap(KEY_Q)
	test(game.locked!=null,"key Q locks")
	await tap(MOUSE_BUTTON_LEFT,true)
	await step(12)
	await tap(MOUSE_BUTTON_RIGHT,true)
	await step(36)
	test(game.history==["Press","K2FromJab"] and game.contacts==2,"mouse L + R actual input "+str(game.history))
	await tap(KEY_F1)
	test(game.paused and game.help,"F1 overlay")
	await tap(KEY_F2)
	await step(5)
	test(not game.paused and not game.route and not game.trial and game.player.is_on_floor(),"F2 from pause")
	await preload("res://qa/release_fight.gd").finish(game)
	print("TEST_RESULT SUMMARY ",checks," cases, ",failed," failed")
	quit(failed)
