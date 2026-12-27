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

func beat(tag:String,key:int,limit:=44):
	for i in limit:
		if game.cue==tag:
			if game.cue_age>=.35*game.cue_span:break
		await step()
	var old:int=game.tally
	check(game.cue==tag and game.hint_key()==OS.get_keycode_string(key),"%s prompt %s at %s"%[tag,game.hint_key(),game.frame])
	tap(key)
	check(game.tally==old+1,"%s input accepted, %s"%[tag,game.history])

func run():
	game=load("res://Fight.tscn").instantiate()
	root.add_child(game)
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
	var expected:=[1,2,4,11,12,15,6,13,14]
	for i in expected.size():
		await setup()
		var key:String="GHJKLVBNM"[i]
		tap(key.unicode_at(0))
		check(game.move==expected[i],key+" distinct move "+str(game.move))
		await step(36)
		check(game.contacts>0,key+" connects from spawn "+str(game.history))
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
	tap(KEY_TAB)
	tap(KEY_J)
	await beat("BREAK",KEY_N)
	await step(19)
	check(game.panels.visible and game.ability,"enhanced drive has live panel")
	await beat("CYCLONE",KEY_M)
	await step(65)
	check(game.kills>0 and game.history.has("Finish"),"J N M finisher "+str(game.history))
	await setup()
	tap(KEY_M)
	await beat("CRATER",KEY_J,60)
	await step(61)
	check(game.history.has("Hammer") and game.kills>0,"M J ground slam "+str(game.history))
	await setup()
	tap(KEY_B)
	await beat("CHASE",KEY_B)
	await beat("AIR RUSH",KEY_G)
	await beat("SPIKE",KEY_M)
	await step(79)
	check(game.history.has("Dive") and game.contacts==5 and game.kills>0,"B B G M "+str([game.contacts,game.history]))
	await setup()
	tap(KEY_G)
	await step(17)
	tap(KEY_H)
	await beat("RUSH",KEY_C)
	await beat("BODY  1/2",KEY_G)
	await beat("CRUSH  2/2",KEY_K)
	await step(70)
	check(game.pair_score==2 and game.kills==1,"paired finish G H C G K")
	await setup()
	tap(KEY_J)
	await step(75)
	check(game.cue=="" and game.tally==0 and not game.panels.visible and not game.move,"ignored prompt releases controls")
	game.energy=100
	tap(KEY_X)
	await step(9)
	check(game.panels.visible and game.burst_time>0 and game.panels.view.render_target_update_mode!=SubViewport.UPDATE_DISABLED,"burst cut-in")
	await step(65)
	check(not game.panels.visible and game.panels.view.render_target_update_mode==SubViewport.UPDATE_DISABLED,"camera sleeps after the panel exits")
	await preload("res://qa/release_fight.gd").finish(game)
	print("KEY_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	quit(1 if failed else 0)
