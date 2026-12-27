extends SceneTree

# Run without touching the player's record. Dispatch physical keys through the same input path as the player.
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

func tap(code:int):
	game.testing=false
	for state in [true,false]:
		var key:=InputEventKey.new()
		key.physical_keycode=code
		key.keycode=code
		key.pressed=state
		Input.parse_input_event(key)
		Input.flush_buffered_events()
	game.testing=true

func setup():
	game.reset_round(false)
	await step(8)

func link(source:int,key:int,next:int,marker:=0):
	for i in 64:
		if game.move==source and game.confirmed and game.frame>=marker:break
		await step()
	check(game.move==source and game.confirmed and game.frame>=marker and not game.cue and not game.shock.active and game.tempo==1., "move %d confirmed without interruption at frame %d"%[source,game.frame])
	tap(key)
	check(game.queued==next and game.tally==0,"%s queued %d after %s without QTE credit"%[OS.get_keycode_string(key),next,game.history])

func run():
	game=load("res://Fight.tscn").instantiate()
	root.add_child(game)
	game.enemies_attack=false # Isolate input timing from enemy AI. Route and boss suites test live attacks.
	game.skip_intro()
	# Isolate manual attacks and command routes. Automatic entry is exercised by check_shockchain.
	game.auto_music=false
	await step(12)
	tap(KEY_TAB)
	var first=game.locked
	check(first!=null,"Tab acquires")
	tap(KEY_TAB)
	var second=game.locked
	check(second!=null and second!=first,"Tab cycles")
	second.down=true
	game.locked=first
	tap(KEY_TAB)
	check(game.locked!=null and game.locked!=first and game.locked!=second,"skip defeated")
	tap(KEY_Q)
	check(game.locked==null,"release")
	tap(KEY_F4)
	check(not game.get_node("Post").visible,"disable post")
	tap(KEY_F4)
	check(game.get_node("Post").visible,"enable post")
	game.menu(true)
	tap(KEY_I)
	check(game.paused and game.enemies_attack,"I enables enemy attacks in the pause menu")
	tap(KEY_I)
	check(game.paused and not game.enemies_attack,"I restores passive mode")
	game.menu(false)
	check(game.music_on and game.music.stream is AudioStreamOggVorbis and game.music.stream.get_length()>30.,"music loaded on entry")
	check(game.music.stream.loop and is_equal_approx(game.music.stream.bpm,126.),"battle track loops on a 126 BPM grid")
	var default_db:float=game.music.volume_db
	var previous_music:bool=game.music_on
	tap(KEY_F6)
	check(game.music_on!=previous_music and game.music.volume_db<=-70. and not game.move,"F6 toggles music playback without attacking")
	tap(KEY_F6)
	check(game.music_on==previous_music and is_equal_approx(game.music.volume_db,default_db),"F6 restores music playback")
	var expected:=[1,2,4,11,12,15,6,13,14]
	for i in expected.size():
		await setup()
		var key:String="GHJKLVBNM"[i]
		tap(key.unicode_at(0))
		check(game.move==expected[i],key+" distinct move "+str(game.move))
		var smooth:=true
		for tick in 70:
			await step()
			if game.cue or game.tempo!=1. or game.shock.active or game.tally:smooth=false
		check(game.contacts>0,key+" connects from spawn "+str(game.history))
		check(smooth and not game.move,key+" returns control at full tempo with no QTE")
	await setup()
	tap(KEY_TAB)
	var origin=game.locked
	tap(KEY_G)
	tap(KEY_TAB)
	check(game.redirect==game.locked and game.locked!=origin,"changing lock during a strike updates the next target")
	for i in game.foes.size()-1:tap(KEY_TAB)
	check(game.locked==origin and game.redirect==null,"cycling back clears the pending redirect")
	tap(KEY_TAB)
	tap(KEY_Q)
	check(game.locked==null and game.redirect==null,"unlock clears queued aim")
	await setup()
	game.foes[0].hp=4.*game.normal_damage_scale # Wounded-target KO fixture
	tap(KEY_TAB)
	tap(KEY_J)
	await link(4,KEY_N,13)
	await step(25)
	check(game.panels.visible and game.ability,"enhanced drive has live panel")
	await link(13,KEY_M,14)
	await step(65)
	check(game.kills>0 and game.history.has("Finish"),"J N M finisher "+str(game.history))
	await setup()
	game.foes[0].hp=4.*game.normal_damage_scale # Wounded-target KO fixture
	tap(KEY_M)
	await link(14,KEY_J,4,26)
	await step(61)
	check(game.history.has("Hammer") and game.kills>0,"M J ground slam "+str(game.history))
	await setup()
	game.foes[0].hp=4.*game.normal_damage_scale # Wounded-target KO fixture
	tap(KEY_B)
	await link(6,KEY_B,9)
	await link(9,KEY_G,7)
	await link(7,KEY_M,8,16)
	await step(79)
	check(game.history.has("Dive") and game.contacts==5 and game.kills>0,"B B G M "+str([game.contacts,game.history]))
	await setup()
	game.foes[0].hp=4.*game.normal_damage_scale # Wounded-target KO fixture
	tap(KEY_G)
	await link(1,KEY_H,2)
	await link(2,KEY_C,3)
	check(game.target and game.target.execution==1. and not game.shock.active,"filling a meter mid-string never starts an execution")
	await step(70)
	check(game.contacts==4 and game.kills==1 and game.tally==0 and not game.shock.active,"G H C completes four impacts with a normal KO")
	await setup()
	game.foes[0].execution=1.
	for obsolete in [KEY_I, KEY_O]:
		tap(obsolete)
		await step(6)
		check(not game.special.kind and not game.shock.active and not game.cue and not game.tally,"legacy single key cannot execute "+OS.get_keycode_string(obsolete))
	tap(KEY_U)
	await step(84)
	check(game.special.victims>0 and not game.special.kind and not game.shock.active and not game.cue and game.tally==0, "U detonates without forcing an execution on a full target")
	await setup()
	tap(KEY_J)
	await step(75)
	check(game.cue=="" and game.tempo==1.,"heavy strike stays at normal speed")
	await step(12)
	check(game.cue=="" and game.tally==0 and not game.panels.visible and not game.move,"no phantom prompt after recovery")
	game.energy=100
	tap(KEY_X)
	await step(9)
	check(game.panels.visible and game.burst_time>0 and game.panels.view.render_target_update_mode!=SubViewport.UPDATE_DISABLED,"burst cut-in")
	await step(65)
	check(not game.panels.visible and game.panels.view.render_target_update_mode==SubViewport.UPDATE_DISABLED,"camera sleeps after the panel exits")
	print("KEY_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	await preload("res://qa/release_fight.gd").finish(game)
	quit(1 if failed else 0)
