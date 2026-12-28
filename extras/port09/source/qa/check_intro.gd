extends SceneTree
# godot --headless --path . --fixed-fps 60 --script res://qa/check_intro.gd -- --verify
# Exercise the real third-wave spawn, rig and combat loop without writing scores.
var game
var checks := 0
var failed := 0
var finished := false

func _initialize():
	if DisplayServer.get_name() != "headless" or not OS.get_cmdline_user_args().has("--verify"):
		push_error("Use --headless and -- --verify for check_intro.gd")
		quit(2)
		return
	watchdog.call_deferred()
	run.call_deferred()

func watchdog():
	for i in 1200:
		await process_frame
		if finished:return
	push_error("INTRO_TEST timed out")
	quit(2)

func step(n := 1):
	for i in n:await physics_frame

func check(ok:bool, label:String) -> bool:
	checks += 1
	if not ok:failed += 1
	print("INTRO_TEST ", "OK " if ok else "FAIL ", label)
	return ok

func begin_wave() -> bool:
	game.route = 1
	game.reset_round(false)
	check(game.wave == 1 and game.elite == null and game.intro_left == 0, "wave one has no intro")
	game.circuit.spawn_wave()
	check(game.wave == 2 and game.elite == null and game.intro_left == 0, "wave two has no intro")
	# Bypass the previous kills, never the actual boss spawn or transition.
	for other in game.foes:
		other.down = true
		other.rig.visible = false
	game.circuit.spawn_wave()
	check(game.circuit.arriving and game.intro_left==0. and game.elite!=null and game.elite.emerging,"boss must surface before its pose")
	if not check(await preload("res://qa/release_fight.gd").await_entrance(game),"entrance follows third-wave surfacing"):return false
	return check(game.wave == 3 and game.elite != null and game.locked == game.elite and game.intro_left > 0 and game.elite.current == "Entrance", "only the third wave locks on and starts Entrance")

func verify_pose(sk:Skeleton3D):
	# Measure joint centres in rig space so facing and the boss scale do not matter.
	var pose := {}
	for joint in ["hips", "handR", "handL", "footR", "footL"]:
		var idx := sk.find_bone(joint)
		if idx >= 0:pose[joint] = sk.get_bone_global_pose(idx).origin
	if not check(pose.size() == 5, "hips, both hands and both feet are bound"):return
	var hips:Vector3 = pose.hips
	var high:Vector3 = pose.handR
	var guard:Vector3 = pose.handL
	var rest:Vector3 = sk.get_bone_global_rest(sk.find_bone("hips")).origin
	print("INTRO_TEST frame 30 hips=", hips, " handR=", high, " handL=", guard, " feet=", pose.footR, " ", pose.footL)
	check(hips.y > .41 and hips.y < .58 and rest.y - hips.y > .09, "hips sink into the horse stance")
	check(absf(pose.footR.x - pose.footL.x) > .90 and absf(pose.footR.y - pose.footL.y) < .05, "feet stay wide and level")
	check(high.y > hips.y + .6 and high.y > guard.y + .19 and high.z < hips.z - .20, "right palm extends forward above the guard")
	check(guard.y > hips.y + .16 and guard.y < hips.y + .65 and absf(guard.x - hips.x) < .46 and guard.z < hips.z - .31, "left hand draws in to guard the belly")

func verify_timing():
	if not await begin_wave():return
	var boss = game.elite
	var ap:AnimationPlayer = boss.rig.player
	if not check(ap.current_animation == "Entrance" and ap.is_playing(), "the rig plays the entrance clip"):return
	var start:Vector3 = boss.position
	var hero:Vector3 = game.player.position
	var duration:float = game.intro_left
	var still := true
	var frames := 0
	game.forced_input = Vector2.UP
	game.command("P")
	game.command("shift")
	while game.intro_left > 0 and frames < 150:
		still = still and boss.current == "Entrance" and not boss.attack and not game.move and not game.dash
		still = still and game.flat(boss.position-start).length() < .02 and game.flat(game.player.position-hero).length() < .02
		if frames == 30:
			verify_pose(boss.rig.skeleton)
			var remaining:float = game.intro_left
			var cursor := ap.current_animation_position
			check(cursor > .35 and cursor < .65, "pose is animated in real time")
			game.menu(true)
			await step(24)
			check(is_equal_approx(remaining,game.intro_left) and is_equal_approx(cursor,ap.current_animation_position), "pause holds both countdown and animation")
			game.menu(false)
		if frames == 42:
			check(game.intro_left < duration - .60 and ap.current_animation_position > .60, "both clocks resume")
		await step()
		frames += 1
	game.forced_input = Vector2.ZERO
	check(still and game.life == game.MAX_LIFE and boss.hp == boss.max_hp, "movement, attacks and damage stay off during the entrance")
	check(is_equal_approx(duration,1.6) and frames == 96 and absf(frames / 60.0 - duration) < .035 and game.intro_left == 0, "intro ends once after %d unpaused ticks" % frames)
	check(not game.move and not game.dash and not game.queued, "ignored inputs do not fire on release")
	# Give the AI a point-blank target without forcing a move or clearing its attack gate.
	game.player.position = boss.position + Vector3.BACK * 1.20
	game.player.velocity = Vector3.ZERO
	for i in 120:
		await step()
		if boss.attack > 0:break
	check(boss.attack > 0 and boss.current == "Palm" and ap.current_animation == "Palm", "normal opener plays after the entrance")
	await step(28)
	check(game.life == game.MAX_LIFE - 21, "the first palm can actually hit")

func verify_cleanup():
	if not await begin_wave():return
	await step(20)
	# Simulate one late physics update crossing the last animation tick.
	game._physics_process(game.intro_left + .04)
	await step(2)
	check(game.intro_left == 0 and game.elite.current != "Entrance" and not game.elite.bound, "a late frame releases the boss")
	if not await begin_wave():return
	await step(16)
	game.menu(true)
	game.route = 0
	game.reset_round(false)
	check(not paused and not game.paused and game.intro_left == 0 and game.elite == null, "restarting from pause clears the intro")
	await step(112)
	check(game.wave == 1 and game.elite == null and game.intro_left == 0, "no delayed boss state leaks into practice")
	game.reset_round(true)
	check(game.trial and game.intro_left == 0 and game.elite == null, "timed challenge has no entrance")
	await step(5)
	game.command("P")
	check(game.move != 0, "player can attack after a reset")

func run():
	game = load("res://Fight.tscn").instantiate()
	game.enemies_attack=true
	root.add_child(game)
	await step(10)
	await verify_timing()
	await verify_cleanup()
	finished = true
	await preload("res://qa/release_fight.gd").finish(game)
	print("INTRO_TEST SUMMARY ",checks," cases, ",failed," failed")
	quit(1 if failed else 0)
