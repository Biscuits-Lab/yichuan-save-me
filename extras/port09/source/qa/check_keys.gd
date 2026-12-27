extends SceneTree

# Desktop, controller, F2 assist and internal move graph coverage. No physical devices or record writes.
const FACE:={"G":JOY_BUTTON_X,"J":JOY_BUTTON_Y,"jump":JOY_BUTTON_A,"shift":JOY_BUTTON_B}
var game
var checks := 0
var failed := 0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name() != "headless":
		push_error("Run check_keys.gd with --headless and -- --verify")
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
	print("KEY_TEST ", "OK   " if ok else "FAIL ", label)
	return ok

func send(event:InputEvent):
	event.device=0
	game.testing=false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	game.testing=true

func button(code:JoyButton,state:bool):
	var key:=InputEventJoypadButton.new()
	key.button_index=code
	key.pressed=state
	key.pressure=1. if state else 0.
	send(key)

func tap(code:JoyButton):
	button(code,true)
	button(code,false)

func trigger(pressure:float):
	var axis:=InputEventJoypadMotion.new()
	axis.axis=JOY_AXIS_TRIGGER_LEFT
	axis.axis_value=pressure
	send(axis)

func key_event(code:Key,state:bool):
	var key:=InputEventKey.new()
	key.physical_keycode=code
	key.keycode=code
	key.pressed=state
	send(key)

func desktop(code:Key):
	key_event(code,true)
	key_event(code,false)

func click(code:MouseButton):
	for state in [true,false]:
		var event:=InputEventMouseButton.new()
		event.pressed=state
		event.button_index=code
		send(event)

func test_desktop():
	var initial_music:bool=game.music_on
	desktop(KEY_F6)
	check(game.music_on!=initial_music and game.music.volume_db<=-79.,"F6 mutes the background track")
	desktop(KEY_F6)
	check(game.music_on==initial_music and game.music.volume_db==game.MUSIC_DB,"F6 restores the original music level")
	var table:bool=game.show_table
	desktop(KEY_F3)
	check(game.show_table!=table,"F3 toggles the practice table")
	desktop(KEY_F3)
	desktop(KEY_F1)
	check(game.paused and game.help,"F1 opens the help pause")
	var aggression:bool=game.enemies_attack
	desktop(KEY_I)
	check(game.enemies_attack!=aggression and game.paused,"I toggles aggression on pause")
	desktop(KEY_I)
	desktop(KEY_F1)
	check(not game.paused and not game.help and game.enemies_attack==aggression,"F1 resumes with restored aggression")
	desktop(KEY_ESCAPE)
	check(game.paused and not game.help,"Esc pauses without opening help")
	desktop(KEY_ESCAPE)
	desktop(KEY_T)
	check(game.trial and not game.route,"T starts timed challenge")
	game.life=1.
	desktop(KEY_F5)
	check(game.trial and game.life==game.MAX_LIFE and not game.move,"F5 restarts current mode")
	await setup()
	for code in [KEY_W,KEY_A,KEY_S,KEY_D]:
		key_event(code,true)
		var action:String="st_"+OS.get_keycode_string(code)
		check(Input.is_action_pressed(action),"physical movement binding "+action)
		key_event(code,false)
		check(not Input.is_action_pressed(action),"movement stops on release "+action)
	var initial_yaw:float=game.yaw
	var initial_pitch:float=game.pitch
	var mouse:=InputEventMouseMotion.new()
	mouse.relative=Vector2(116.,-57.)
	send(mouse)
	check(game.yaw<initial_yaw and game.pitch<initial_pitch,"mouse steers the unlocked camera")
	await setup()
	desktop(KEY_Q)
	var first=game.locked
	desktop(KEY_TAB)
	check(first!=null and game.locked!=null and game.locked!=first,"Q locks and Tab cycles")
	click(MOUSE_BUTTON_MIDDLE)
	check(not game.locked,"middle mouse releases lock")
	click(MOUSE_BUTTON_WHEEL_UP)
	check(game.locked!=null,"wheel cycles targets")
	for pair in [[MOUSE_BUTTON_LEFT,1],[MOUSE_BUTTON_RIGHT,11]]:
		await setup()
		click(pair[0])
		check(game.move==pair[1] and not game.pad.active,"mouse punch or kick "+str(pair))
	for pair in [[KEY_G,1],[KEY_J,4],[KEY_K,11],[KEY_M,14],[KEY_B,6],[KEY_U,4],[KEY_V,15]]:
		await setup()
		desktop(pair[0])
		check(game.move==pair[1],OS.get_keycode_string(pair[0])+" starts "+str(pair[1]))
		if pair[0]==KEY_U:check(game.anim=="GroundBreak","U selects ground slam")
		if pair[0]==KEY_V:check(game.locked!=null,"V acquires the rush target")
	await setup()
	key_event(KEY_F,true)
	check(game.guarding and not game.move,"F guards")
	key_event(KEY_F,false)
	check(not game.guarding,"F releases guard")
	game.energy=100.
	desktop(KEY_X)
	check(game.flight.active and game.energy==0.,"X spends a full charge")
	desktop(KEY_K)
	check(game.flight.taps==1 and not game.move,"K extends burst without a normal kick")
	await setup()

func assisted_record():
	await setup()
	var high:float=game.high_score
	var original:=FileAccess.get_file_as_bytes(game.circuit.FILE) if FileAccess.file_exists(game.circuit.FILE) else PackedByteArray()
	desktop(KEY_F2)
	check(game.perfect_mode and game.assisted,"F2 marks the session assisted")
	tap(JOY_BUTTON_X)
	await step(40)
	check(game.contacts==1 and game.run_score==2. and not game.shock.active,"F2 gives one perfect score per connected hit only")
	desktop(KEY_F2)
	game.circuit.finish()
	check(not game.perfect_mode and game.assisted and not game.new_record and game.high_score==high,"F2 off cannot restore record eligibility")
	check(not FileAccess.file_exists(game.circuit.FILE) or original==FileAccess.get_file_as_bytes(game.circuit.FILE),"verification leaves player record intact")
	await setup()
	tap(JOY_BUTTON_X)
	await step(20)
	game.circuit.finish()
	check(not game.assisted and game.run_score==1. and game.new_record and game.high_score==1.,"unassisted hit updates the in-memory best under --verify")

func strike(key:String):
	# Internal move names are not keyboard bindings.
	if key=="C":game.command(key)
	else:game.direct(key)

func ordinary_survival()->bool:
	var foe=game.foes[0]
	return game.contacts>0 and game.kills==0 and not foe.down and foe.hp>0. and foe.hp<foe.max_hp and foe.finishes==0

func setup():
	game.reset_round(false)
	await step(8)

func link(source:int,key:String,next:int,marker:=0):
	for i in 64:
		if game.move==source and game.confirmed and game.frame>=marker:break
		await step()
	check(game.move==source and game.confirmed and game.frame>=marker and not game.shock.active and game.tempo==1., "move %d confirmed without interruption at frame %d"%[source,game.frame])
	strike(key)
	check(game.queued==next,"%s queued %d after %s without QTE credit"%[key,next,game.history])

func run():
	game=load("res://Fight.tscn").instantiate()
	root.add_child(game)
	check(not game.intro_active and game.route==0 and game.life==150.,"direct arena starts in practice without the seated intro")
	desktop(KEY_ENTER)
	await step(6)
	check(not game.intro_active and not game.move and not game.contacts,"Enter starts without leaking an attack")
	check(game.route==1 and game.wave==1 and game.circuit.arriving,"Enter starts the three-wave encounter")
	game.route=0
	game.reset_round(false)
	await step(12)
	await test_desktop()
	tap(JOY_BUTTON_DPAD_LEFT)
	var first=game.locked
	check(first!=null,"D-pad left acquires")
	tap(JOY_BUTTON_DPAD_LEFT)
	var second=game.locked
	check(second!=null and second!=first,"D-pad left cycles")
	second.down=true
	game.locked=first
	tap(JOY_BUTTON_DPAD_LEFT)
	check(game.locked!=null and game.locked!=first and game.locked!=second,"skip defeated")
	tap(JOY_BUTTON_RIGHT_STICK)
	check(game.locked==null,"release")
	var old_post:bool=game.get_node("Post").visible
	desktop(KEY_F4)
	check(game.get_node("Post").visible!=old_post,"F4 toggles the post effect")
	desktop(KEY_F4)
	check(game.get_node("Post").visible==old_post,"F4 restores the original effect")
	var expected:=[1,2,4,11,12,15,6,13,14]
	for i in expected.size():
		await setup()
		var key:String="GHJKLVBNM"[i]
		strike(key)
		check(game.move==expected[i],key+" distinct move "+str(game.move))
		var smooth:=true
		for tick in 70:
			await step()
			if game.tempo!=1. or game.shock.active:smooth=false
		check(game.contacts>0,key+" connects from spawn "+str(game.history))
		check(smooth and not game.move,key+" returns control at full tempo with no QTE")
	await setup()
	tap(JOY_BUTTON_DPAD_LEFT)
	var origin=game.locked
	tap(JOY_BUTTON_X)
	tap(JOY_BUTTON_DPAD_LEFT)
	check(game.redirect==game.locked and game.locked!=origin,"changing lock during a strike updates the next target")
	for i in game.foes.size()-1:tap(JOY_BUTTON_DPAD_LEFT)
	check(game.locked==origin and game.redirect==null,"cycling back clears the pending redirect")
	tap(JOY_BUTTON_DPAD_LEFT)
	tap(JOY_BUTTON_RIGHT_STICK)
	check(game.locked==null and game.redirect==null,"unlock clears queued aim")
	await setup()
	tap(JOY_BUTTON_DPAD_LEFT)
	tap(JOY_BUTTON_Y)
	await link(4,"N",13)
	await step(25)
	check(game.panels.visible and game.ability,"enhanced drive has live panel")
	await link(13,"M",14)
	await step(65)
	check(ordinary_survival() and game.history.has("Finish"),"J N M finisher "+str(game.history))
	await setup()
	tap(JOY_BUTTON_B)
	await link(14,"J",4,26)
	await step(61)
	check(game.history.has("HammerFromWheel") and ordinary_survival(),"M J ground slam "+str(game.history))
	await setup()
	trigger(.94)
	trigger(0.)
	await link(6,"G",7)
	await link(7,"M",8,16)
	await step(79)
	check(game.history.has("Dive") and game.contacts==4 and ordinary_survival(),"B G M "+str([game.contacts,game.history]))
	await setup()
	tap(JOY_BUTTON_X)
	await link(1,"H",2)
	await link(2,"C",3)
	check(game.target and game.target.hp<game.target.max_hp and game.target.hp>0. and not game.shock.active,"taking damage mid-string never starts an execution")
	await step(70)
	check(game.contacts==4 and ordinary_survival() and not game.shock.active,"G H C completes four impacts without spending a finish")
	await setup()
	game.foes[0].take(100.,1,"Jab",Vector3.FORWARD)
	for obsolete in [KEY_I, KEY_O]:
		desktop(obsolete)
		await step(6)
		check(not game.shock.active,"legacy single key cannot execute "+OS.get_keycode_string(obsolete))
	trigger(.94)
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	trigger(0.)
	await step(84)
	check(game.foes[0].finishes==0 and game.foes[0].break_key=="CORE" and not game.special.qte, "L2 and R1 cannot spend a seal")
	await setup()
	tap(JOY_BUTTON_Y)
	await step(75)
	check(game.tempo==1.,"heavy strike stays at normal speed")
	await step(12)
	check(not game.panels.visible and not game.move,"no phantom prompt after recovery")
	game.energy=100
	var press:=InputEventJoypadButton.new()
	press.button_index=JOY_BUTTON_LEFT_STICK
	press.pressed=true
	send(press)
	tap(JOY_BUTTON_RIGHT_STICK)
	press=press.duplicate()
	press.pressed=false
	send(press)
	await step(9)
	check(game.panels.visible and game.burst_time>0 and game.panels.view.render_target_update_mode!=SubViewport.UPDATE_DISABLED,"burst cut-in")
	await step(65)
	check(not game.panels.visible and game.panels.view.render_target_update_mode==SubViewport.UPDATE_DISABLED,"camera sleeps after the panel exits")
	await assisted_record()
	print("KEY_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	quit(1 if failed else 0)
