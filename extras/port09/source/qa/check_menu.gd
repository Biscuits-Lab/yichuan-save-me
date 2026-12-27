extends SceneTree
# External smoke test. Launch under --headless --fixed-fps 60 --script <this file> -- --verify.
const TITLE := "res://Start.tscn"
const ARENA := "res://Fight.tscn"
const MODES := ["arcade","practice","timed"]
var checks := 0
var failed := 0
var done := false

func _initialize():
	if DisplayServer.get_name() != "headless" or not OS.get_cmdline_user_args().has("--verify"):
		push_error("Use --headless --fixed-fps 60 --script menu_test.gd -- --verify")
		quit(2)
		return
	watchdog.call_deferred()
	run.call_deferred()

func watchdog():
	for i in 620:
		await process_frame
		if done:return
	push_error("YICHUAN MENU FAIL: timed out")
	quit(2)

func check(ok:bool,desc:String)->bool:
	checks+=1
	if not ok:failed+=1
	print("YICHUAN MENU ", "OK " if ok else "FAIL ", desc)
	return ok

func wait_for_scene(path:String)->bool:
	for i in 90:
		await process_frame
		if is_instance_valid(current_scene) and current_scene.scene_file_path==path and current_scene.is_node_ready():
			return check(true,"loaded "+path)
	return check(false,"timed out waiting for "+path)

func dispatch(event:InputEvent):
	# Keep the verification flag on during startup and all game ticks.
	# Only open the input gate for this explicit virtual device event.
	var active=current_scene
	var in_fight:bool=is_instance_valid(active) and active.scene_file_path==ARENA
	if in_fight:active.testing=false
	event.device=0
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	if in_fight and is_instance_valid(active):active.testing=true

func tap(button:JoyButton):
	for down in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.button_index=button
		event.pressed=down
		event.pressure=1.0 if down else 0.0
		dispatch(event)

func stick(y:float):
	var event:=InputEventJoypadMotion.new()
	event.axis=JOY_AXIS_LEFT_Y
	event.axis_value=y
	dispatch(event)

func exercise(index:int)->bool:
	var mode:String=MODES[index]
	var title=current_scene
	if not check(title.current==0 and not title.leaving and not paused,mode+" fresh menu"):return false
	if index==0:
		tap(JOY_BUTTON_DPAD_UP)
		check(title.current==3,"D-pad wraps up to Exit")
		tap(JOY_BUTTON_B)
		check(title.current==0,"Circle cancels Exit")
	elif index==1:
		tap(JOY_BUTTON_DPAD_DOWN)
	else:
		stick(.15)
		check(title.current==0,"stick dead zone")
		stick(.9)
		stick(.85)
		check(title.current==1,"one selection while stick held")
		stick(0.)
		stick(.86)
		stick(0.)
	if not check(title.current==index and title.pad,mode+" selected on controller"):return false
	tap(JOY_BUTTON_START if index==1 else JOY_BUTTON_A)
	check(title.leaving,mode+" transition started")
	tap(JOY_BUTTON_DPAD_DOWN)
	check(title.current==index,mode+" selection locked during transition")
	if not await wait_for_scene(ARENA):return false
	for i in 6:await physics_frame
	var game=current_scene
	check(game.testing and game.pad.active,mode+" controller HUD and test mode")
	check(not has_meta("selected_mode") and not has_meta("menu_pad"),mode+" launch data consumed")
	check(game.route==int(index==0) and game.trial==(index==2) and game.end==0,mode+" route and timer flags")
	check(game.foes.size()==(3 if index==0 else 7) and game.life == game.MAX_LIFE,mode+" spawn state")
	check(game.MAX_LIFE==150. and game.life_lag==game.MAX_LIFE,mode+" full health and trailing HUD bar at spawn")
	check(game.foes.all(func(foe):return foe.max_hp==18. and foe.hp==18. and foe.display_hp==18.),mode+" all ordinary enemies start at 18 with full bars")
	if index==2:check(game.time_left<45.0 and game.time_left>44.0,"challenge clock advances")
	tap(JOY_BUTTON_START)
	if not check(paused and game.paused and game.help,mode+" Options pauses"):return false
	var exit_key:String=["touchpad","Back","Backspace"][index]
	if index==2:
		for down in [true,false]:
			var key:=InputEventKey.new()
			key.pressed=down
			key.keycode=KEY_BACKSPACE
			key.physical_keycode=KEY_BACKSPACE
			dispatch(key)
	else:
		tap(JOY_BUTTON_TOUCHPAD if index==0 else JOY_BUTTON_BACK)
	if not await wait_for_scene(TITLE):return false
	return check(not paused and current_scene.current==0 and not current_scene.leaving,mode+" "+exit_key+" returns to title")

func run():
	if check(ProjectSettings.get_setting("application/run/main_scene")==TITLE,"project launches title") and check(change_scene_to_file(TITLE)==OK,"start title"):
		if await wait_for_scene(TITLE):
			for i in MODES.size():
				if not await exercise(i):break
	done=true
	paused=false
	print("YICHUAN MENU SUMMARY ",checks," cases, ",failed," failed")
	quit(1 if failed else 0)
