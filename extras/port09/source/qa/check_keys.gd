extends SceneTree

# Controller plus F2 assist regression and internal move graph coverage. No physical devices or record writes.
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
		if pair[0]==KEY_U:check(game.drop_active,"U selects ground slam")
		if pair[0]==KEY_V:check(game.locked!=null,"V acquires the rush target")
	await setup()
	key_event(KEY_F,true)
	check(game.guarding and not game.move,"F guards")
	await step(14)
	key_event(KEY_F,false)
	check(not game.guarding and not game.tech_kind,"releasing held F lowers guard without throwing")
	game.energy=100.
	desktop(KEY_X)
	check(game.flight.active and game.energy==0.,"X spends a full charge")
	desktop(KEY_K)
	check(game.flight.taps==1 and not game.move,"K extends burst without a normal kick")
	await setup()

func wait_beat(index:int)->bool:
	for frame in 220:
		if game.shock.beat==index and game.shock.active:return true
		if game.end or game.shock.retry_beat:break
		await step()
	return check(false,"waiting for note %d, got %d after %d inputs"%[index,game.shock.beat,game.tally])

func wait_landed(before:int)->bool:
	for frame in 190:
		if game.contacts>before:return true
		if game.end or game.shock.retry_beat:break
		await step()
	return check(false,"no landing after %d contacts"%before)

func music_pair():
	var key:=InputEventJoypadButton.new()
	key.button_index=JOY_BUTTON_X
	key.pressed=true
	send(key)
	tap(JOY_BUTTON_A)
	key=key.duplicate()
	key.pressed=false
	send(key)

func assisted_notes():
	await setup()
	check(not game.perfect_mode and not game.assisted,"F2 defaults off")
	for echoed in [true,false]:
		var ignored:=InputEventKey.new()
		ignored.keycode=KEY_F2
		ignored.echo=echoed
		ignored.ctrl_pressed=not echoed
		ignored.pressed=true
		send(ignored)
		ignored=ignored.duplicate()
		ignored.pressed=false
		send(ignored)
		check(not game.perfect_mode and not game.assisted,"echo and modified F2 are inert")
	desktop(KEY_F2)
	check(game.perfect_mode and game.assisted and not game.queued and not game.move and not game.shock.active,"one F2 press flags this run without playing a move")
	desktop(KEY_W)
	await step(3)
	check(not game.contacts and not game.move and not game.tally,"movement does not attack outside a prompt")
	tap(JOY_BUTTON_X)
	await step(15)
	tap(JOY_BUTTON_X)
	await step(23)
	tap(JOY_BUTTON_Y)
	if not await wait_landed(2):return
	check(not game.shock.active and game.energy==6.,"normal hits earn two energy and wait for the chord")
	music_pair()
	if not await wait_beat(1):return
	var q=game.shock
	check(game.contacts==3 and game.style.meter==6. and game.style.in_sync==3 and not game.tally,"three real assisted opener hits earn two points each")
	var first_due:float=q.due
	game.life=game.MAX_LIFE-4.
	desktop(KEY_K)
	check(q.queued_tap and q.assisted_tap and not game.tally and q.beat_left()>.8 and game.style.meter==6.,"assisted keyboard attack is stored without rushing the clock")
	tap(JOY_BUTTON_START)
	desktop(KEY_G)
	await step(25)
	check(game.paused and q.due==first_due and not game.tally and q.assisted_tap,"pause remains available and freezes the assisted note")
	tap(JOY_BUTTON_START)
	desktop(KEY_F2)
	check(not game.perfect_mode and game.assisted and q.assisted_tap and not game.tally,"F2 off leaves the committed tap and record restriction intact")
	if not await wait_landed(3):return
	check(game.tally==1 and q.last_sync and game.style.in_sync==4 and game.style.meter==8. and q.due==first_due,"early assisted keyboard tap earns one PERFECT only at impact")
	check(game.life==game.MAX_LIFE-1.,"a perfect answer heals three life")
	if not await wait_beat(2):return
	desktop(KEY_W)
	tap(JOY_BUTTON_TOUCHPAD)
	check(not q.queued_tap and not q.assisted_tap and game.tally==1,"after F2 off keyboard and touchpad cannot prefill a normal note")
	var note:JoyButton=FACE[q.KEYS[q.beat]]
	tap(JOY_BUTTON_B if note!=JOY_BUTTON_B else JOY_BUTTON_X)
	check(q.beat==2 and q.wrong>0. and not q.queued_tap and game.tally==1,"after F2 off the wrong face cannot answer the displayed note")
	tap(note)
	check(q.queued_tap and not q.assisted_tap and q.wrong==0.,"a corrected early face input fills one unassisted slot")
	if not await wait_landed(4):return
	check(game.tally==2 and not q.last_sync and game.style.meter==9. and game.style.in_sync==4,"early unassisted tap is GOOD and worth one")
	if not await wait_beat(3):return
	desktop(KEY_F2)
	for i in range(3,10):
		if not await wait_beat(i):return
		var before:int=game.contacts
		var score:float=game.style.meter
		match i:
			3:tap(JOY_BUTTON_DPAD_LEFT)
			4:
				trigger(.96)
				trigger(0.)
			5:desktop(KEY_G)
			6:tap(JOY_BUTTON_RIGHT_SHOULDER)
			7:tap(JOY_BUTTON_TOUCHPAD)
			8:tap(JOY_BUTTON_A)
			9:tap(JOY_BUTTON_LEFT_SHOULDER)
		check(q.queued_tap and q.assisted_tap and q.beat_left()>q.beat_window() and game.tally==i-1 and game.style.meter==score,"early assisted button %d keeps original tempo"%i)
		if not await wait_landed(before):return
		check(q.last_sync and game.tally==i and game.contacts==before+1 and game.style.meter==score+2.,"assisted contact %d earns exactly two"%i)
	check(game.life==game.MAX_LIFE and game.life==150.,"perfect notes cannot exceed the 150 life cap")
	if not await wait_beat(q.RELAY):return
	var foe=q.target
	var before:int=game.contacts
	trigger(.95)
	trigger(0.)
	if not await wait_landed(before):return
	check(not foe.down and foe.finishes==1 and foe.hp==foe.max_hp and not game.kills and game.tally==9,"assisted L2 spends one finish and restores a full health bar")
	if not await wait_beat(q.RELAY):return
	for value in [.95,0.]:
		var axis:=InputEventJoypadMotion.new()
		axis.axis=JOY_AXIS_TRIGGER_RIGHT
		axis.axis_value=value
		send(axis)
	if not await wait_landed(before+1):return
	check(foe.down and foe.finishes==2 and game.kills==1 and game.tally==9,"assisted R2 completes second finish without bonus rhythm inputs")
	await setup()
	check(game.perfect_mode and game.assisted and not game.style.meter and not q.queued_tap and not q.assisted_tap,"restart with F2 active stays assisted and clears pending taps")
	desktop(KEY_F2)
	await setup()
	check(not game.perfect_mode and not game.assisted and not game.style.meter,"next fresh run after F2 off is eligible again")

func route_input():
	if game.circuit.arriving or game.circuit.wave_delay>0. or game.stun>0. or game.intro_left>0.:return
	var q=game.shock
	if q.active:
		if q.challenge and game.riposte_target and not game.counter_source:
			tap(JOY_BUTTON_X if game.perfect_mode else JOY_BUTTON_RIGHT_SHOULDER)
			return
		if not q.beat or q.queued_tap:return
		if game.perfect_mode:
			# Keep the one-button path through assisted notes, forks and relays.
			tap(JOY_BUTTON_X)
		elif q.beat==q.RELAY and q.target.down:
			tap(JOY_BUTTON_LEFT_SHOULDER if q.left_target else JOY_BUTTON_RIGHT_SHOULDER)
		elif q.beat in [q.CHOICE,q.RELAY]:
			trigger(.95)
			trigger(0.)
		else:tap(FACE[q.KEYS[q.beat]])
		return
	if game.music_candidate() and not game.dash:
		music_pair()
		return
	if game.move:
		if game.confirmed and game.target and not game.target.down and not game.queued and game.stop<=0.:
			if game.move in [1,15]:tap(JOY_BUTTON_X)
			elif game.move==2:tap(JOY_BUTTON_Y)
		return
	if not game.locked or game.locked.down:
		tap(JOY_BUTTON_RIGHT_STICK)
	elif game.floor_time>0.:
		if game.gap(game.locked)<=2.65:tap(JOY_BUTTON_X)
		elif game.rush_available():tap(JOY_BUTTON_DPAD_RIGHT)

func assisted_record():
	if game.perfect_mode:desktop(KEY_F2)
	game.route=0
	await setup()
	if not check(game.circuit.verify,"record checks require no-write verification mode"):return
	var path:String=game.circuit.FILE
	var exists:=FileAccess.file_exists(path)
	var original:=FileAccess.get_file_as_bytes(path) if exists else PackedByteArray()
	var prior:float=game.high_score
	tap(JOY_BUTTON_DPAD_UP)
	desktop(KEY_F2)
	if not check(game.route==1 and game.assisted and game.perfect_mode,"real assisted arcade begins from D-pad up"):return
	# Fight all three waves at full health. Switch F2 off during the final
	# encounter to ensure eligibility is based on the whole session.
	for tick in 13000:
		if game.end:break
		if game.kills==9 and game.perfect_mode:desktop(KEY_F2)
		route_input()
		await step()
	var twice:bool=game.foes.size()==10
	for foe in game.foes:twice=twice and foe.down and foe.finishes==2
	check(game.end==1 and game.wave==3 and game.kills==10 and twice,"assisted face taps finish ten targets twice, kills %d tally %d"%[game.kills,game.tally])
	check(not game.perfect_mode and game.assisted and game.run_score>prior and game.grade==game.style.result(game.run_score) and not game.new_record and game.high_score==prior,"F2 off before clear cannot convert an assisted score into a record")
	check(FileAccess.file_exists(path)==exists and (not exists or FileAccess.get_file_as_bytes(path)==original),"assisted clear leaves the record file untouched")
	if game.perfect_mode:desktop(KEY_F2)
	game.route=0
	await setup()
	tap(JOY_BUTTON_X)
	await step(20)
	# Same record path, legitimate contact. --verify skips only disk I/O.
	game.circuit.finish()
	check(not game.assisted and game.style.meter==1. and not game.run_score and not game.new_record and game.high_score==prior,"practice hits never become a port record")

func strike(key:String):
	# Internal move names are not keyboard bindings.
	if key=="C":game.command(key)
	else:game.direct(key)

func ordinary_survival()->bool:
	var foe=game.foes[0]
	return game.contacts>0 and game.kills==0 and not foe.down and foe.hp>0. and foe.hp<4.*game.normal_damage_scale and foe.finishes==0

func setup():
	game.reset_round(false)
	await step(8)

func link(source:int,key:String,next:int,marker:=0):
	for i in 64:
		if game.move==source and game.confirmed and game.frame>=marker:break
		await step()
	check(game.move==source and game.confirmed and game.frame>=marker and not game.cue and not game.shock.active and game.tempo==1., "move %d confirmed without interruption at frame %d"%[source,game.frame])
	strike(key)
	check(game.queued==next and game.tally==0,"%s queued %d after %s without QTE credit"%[key,next,game.history])

func run():
	game=load("res://Fight.tscn").instantiate()
	root.add_child(game)
	check(not game.intro_active and game.route==0 and game.life==150.,"direct arena starts in practice without the seated intro")
	desktop(KEY_ENTER)
	await step(6)
	check(not game.intro_active and not game.move and not game.contacts,"Enter starts without leaking an attack")
	check(game.route==1 and game.wave==1 and game.circuit.arriving,"Enter starts the three-wave encounter")
	# Isolate manual attacks and command routes. Automatic entry is exercised by check_shockchain.
	game.route=0
	game.reset_round(false)
	game.auto_music=false
	game.auto_burst=false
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
			if game.cue or game.tempo!=1. or game.shock.active or game.tally:smooth=false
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
	game.foes[0].hp=4.*game.normal_damage_scale # Wounded-target KO fixture
	tap(JOY_BUTTON_DPAD_LEFT)
	tap(JOY_BUTTON_Y)
	await link(4,"N",13)
	await step(25)
	check(game.panels.visible and game.ability,"enhanced drive has live panel")
	await link(13,"M",14)
	await step(65)
	check(ordinary_survival() and game.history.has("Finish"),"J N M finisher "+str(game.history))
	await setup()
	game.foes[0].hp=4.*game.normal_damage_scale # Wounded-target KO fixture
	tap(JOY_BUTTON_B)
	await link(14,"J",4,26)
	await step(61)
	check(game.history.has("Hammer") and ordinary_survival(),"M J ground slam "+str(game.history))
	await setup()
	game.foes[0].hp=4.*game.normal_damage_scale # Wounded-target KO fixture
	trigger(.94)
	trigger(0.)
	await link(6,"B",9)
	await link(9,"G",7)
	await link(7,"M",8,16)
	await step(79)
	check(game.history.has("Dive") and game.contacts==5 and ordinary_survival(),"B B G M "+str([game.contacts,game.history]))
	await setup()
	game.foes[0].hp=4.*game.normal_damage_scale # Wounded-target KO fixture
	tap(JOY_BUTTON_X)
	await link(1,"H",2)
	await link(2,"C",3)
	check(game.target and game.target.execution==1. and not game.shock.active,"filling a meter mid-string never starts an execution")
	await step(70)
	check(game.contacts==4 and ordinary_survival() and game.tally==0 and not game.shock.active,"G H C completes four impacts without spending a finish")
	await setup()
	game.foes[0].execution=1.
	for obsolete in [KEY_I, KEY_O]:
		desktop(obsolete)
		await step(6)
		check(not game.shock.active and not game.cue and not game.tally,"legacy single key cannot execute "+OS.get_keycode_string(obsolete))
	trigger(.94)
	tap(JOY_BUTTON_RIGHT_SHOULDER)
	trigger(0.)
	await step(84)
	check(not game.shock.active and not game.cue and game.tally==0 and game.foes[1].hp==game.foes[1].max_hp,"old trigger chord cannot hit distant enemies")
	await setup()
	tap(JOY_BUTTON_Y)
	await step(75)
	check(game.cue=="" and game.tempo==1.,"heavy strike stays at normal speed")
	await step(12)
	check(game.cue=="" and game.tally==0 and not game.panels.visible and not game.move,"no phantom prompt after recovery")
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
	await assisted_notes()
	await assisted_record()
	print("KEY_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	quit(1 if failed else 0)
