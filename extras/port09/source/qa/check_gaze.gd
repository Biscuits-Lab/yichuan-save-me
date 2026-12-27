extends SceneTree
# godot --headless --path . --fixed-fps 60 --script res://qa/check_gaze.gd -- --verify
var game
var boss
var sk:Skeleton3D
var eyes:Array[int] = []
var checks := 0
var failed := 0
var finished := false
var peak_deg := 0.0
var safe := true

func _initialize():
	if DisplayServer.get_name() != "headless" or not OS.get_cmdline_user_args().has("--verify"):
		push_error("Use --headless and -- --verify for check_gaze.gd")
		quit(2)
		return
	watchdog.call_deferred()
	run.call_deferred()

func watchdog():
	for i in 900:
		await process_frame
		if finished:return
	push_error("GAZE_TEST timed out")
	quit(2)

func check(ok:bool, label:String) -> bool:
	checks += 1
	if not ok:failed += 1
	print("GAZE_TEST ", "OK " if ok else "FAIL ", label)
	return ok

func inspect_limits():
	for idx in eyes:
		var q := sk.get_bone_pose_rotation(idx)
		if not q.is_finite() or not q.is_normalized():
			safe = false
			continue
		var degrees := rad_to_deg(q.angle_to(sk.get_bone_rest(idx).basis.get_rotation_quaternion()))
		peak_deg = maxf(peak_deg,degrees)
		if degrees >= 50.0:safe = false

func step(n := 1):
	for i in n:
		await physics_frame
		inspect_limits()

func center(idx:int) -> Vector3:
	return sk.global_transform * sk.get_bone_global_pose(idx).origin

# Map the authored neutral optical axis from model space into the bind
# frame of each pupil. Remove blink scale before applying its rotation.
func axis(idx:int, neutral:=false) -> Vector3:
	var sign_x := 1.0 if sk.get_bone_name(idx) == "pupilR" else -1.0
	var mount := Vector3(sign_x * .31,.12,-.94).normalized()
	var bind := sk.get_bone_global_rest(idx).basis.orthonormalized()
	var parent := sk.get_bone_global_pose(sk.get_bone_parent(idx)).basis.orthonormalized()
	var local := sk.get_bone_rest(idx).basis.orthonormalized() if neutral else Basis(sk.get_bone_pose_rotation(idx))
	return (sk.global_basis.orthonormalized() * parent * local * bind.inverse() * mount).normalized()

func check_focus(label:String, target:Vector3, tolerance:float):
	var worst := 0.0
	var neutral := 0.0
	var actual := 0.0
	for idx in eyes:
		var ray := center(idx).direction_to(target)
		var error := rad_to_deg(axis(idx).angle_to(ray))
		worst = maxf(worst,error)
		actual += error
		neutral += rad_to_deg(axis(idx,true).angle_to(ray))
	check(worst <= tolerance and actual < neutral * .82, "%s, worst eye %.1f deg, mean %.1f vs neutral %.1f" % [label,worst,actual*.5,neutral*.5])

func hero_target() -> Vector3:
	return game.hero.point("head")

func verify_live():
	# No direct calls to track_eyes during these checks.
	await step(30)
	check(game.intro_left > 0 and boss.current == "Entrance", "live entrance at frame 30")
	check_focus("entrance looks at player",hero_target(),15.0)
	var held := [sk.get_bone_pose_rotation(eyes[0]),sk.get_bone_pose_rotation(eyes[1])]
	var start:Vector3 = game.player.position
	game.menu(true)
	game.player.position += Vector3.RIGHT * 2.0
	await step(12)
	for i in eyes.size():
		check(sk.get_bone_pose_rotation(eyes[i]).is_equal_approx(held[i]), "paused pupil %s stays still" % sk.get_bone_name(eyes[i]))
	game.menu(false)
	await step(18)
	check_focus("resumed entrance follows displaced player",hero_target(),17.0)
	game.player.position = start
	for i in 120:
		if game.intro_left <= 0:break
		await step()
	if not check(game.intro_left == 0, "reached combat"):return
	# Suppress attack selection only. The boss can turn and chase as usual.
	boss.wait = 8.0
	game.attack_gate = 8.0
	var dir:Vector3 = game.flat(game.player.position - boss.position).normalized()
	game.player.position = boss.position + dir * 3.7
	game.player.velocity = Vector3.ZERO
	await step(8)
	start = game.player.position
	game.forced_input = Vector2.RIGHT
	await step(13)
	game.forced_input = Vector2.ZERO
	await step(6)
	check(game.flat(game.player.position-start).length() > .25, "player moved across the arena")
	check_focus("live pursuit tracks sidestep",hero_target(),17.0)
	var ground_y:float = game.player.position.y
	var low := (axis(eyes[0]).y + axis(eyes[1]).y) * .5
	game.command("jump")
	await step(16)
	var high := (axis(eyes[0]).y + axis(eyes[1]).y) * .5
	check(game.player.position.y > ground_y + .40 and high > low + .075, "pupils rise with an actual jump")
	check_focus("airborne player",hero_target(),18.0)
	await step(44)
	check((axis(eyes[0]).y + axis(eyes[1]).y) * .5 < high - .05, "eyes come down after landing")

func aim(target:Vector3) -> Array[Vector3]:
	# Same head pose throughout. Sweep the target without turning the actor.
	for i in 32:
		boss.rig.track_eyes(target,1.0/60.0)
		inspect_limits()
	return [axis(eyes[0]),axis(eyes[1])]

func verify_extremes():
	var mid := (center(eyes[0]) + center(eyes[1])) * .5
	var forward := (axis(eyes[0],true) + axis(eyes[1],true)).normalized()
	var right := forward.cross(Vector3.UP).normalized()
	var up := right.cross(forward).normalized()
	var target := mid + forward * 4.0
	var leftward := aim(target - right)
	var rightward := aim(target + right)
	var below := aim(target - up)
	var above := aim(target + up)
	for i in eyes.size():
		check((rightward[i]-leftward[i]).dot(right) > .16 and (above[i]-below[i]).dot(up) > .16, "%s tracks both axes independently of head motion" % sk.get_bone_name(eyes[i]))
	for extreme in [mid,center(eyes[0]),center(eyes[1]),mid+up*6,mid-up*6,mid+right*6,mid-right*6,mid-forward*6]:
		var rays:=aim(extreme)
		var span:=center(eyes[0])-center(eyes[1])
		check((rays[0]-rays[1]).dot(span.normalized())<.025, "pupils stay converged for extreme target "+str(extreme))
	check(safe, "local pupil rotations finite and below 50 deg, peak %.2f" % peak_deg)
	aim(target)
	check_focus("recenters after near and rear targets",target,14.0)

func verify_boss():
	game.route = 1
	game.reset_round(false)
	game.circuit.spawn_wave()
	for other in game.foes:
		other.down = true
		other.rig.visible = false
	game.circuit.spawn_wave()
	if not check(await preload("res://qa/release_fight.gd").await_entrance(game),"entrance follows the breach"):return
	boss = game.elite
	if not check(boss != null and boss.rig.has_method("track_eyes"), "wave three has gaze controls"):return
	sk = boss.rig.skeleton
	for side in ["R","L"]:
		var idx := sk.find_bone("pupil" + side)
		var parent := sk.find_bone("eye" + side)
		if not check(idx >= 0 and parent >= 0 and sk.get_bone_parent(idx) == parent, "pupil under eye " + side):return
		eyes.append(idx)
	await verify_live()
	verify_extremes()

func run():
	game = load("res://Fight.tscn").instantiate()
	game.enemies_attack=true
	root.add_child(game)
	await step(10)
	await verify_boss()
	finished = true
	await preload("res://qa/release_fight.gd").finish(game)
	print("GAZE_TEST SUMMARY ",checks," cases, ",failed," failed")
	quit(1 if failed else 0)
