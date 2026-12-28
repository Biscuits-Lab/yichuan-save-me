extends SceneTree
# godot --headless --path . --fixed-fps 60 --script res://qa/check_pear.gd -- --verify
# Use the actual AI, AnimationPlayer and damage loop. Only isolate the sparring partners.
var game
var bot
var checks := 0
var failed := 0
var finished := false

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name() != "headless":
		push_error("Run check_pear.gd with --headless and -- --verify")
		quit(2)
		return
	watchdog.call_deferred()
	run.call_deferred()

func watchdog():
	for i in 1900:
		await process_frame
		if finished:return
	push_error("PEAR_TEST timed out")
	quit(2)

func step(n := 1):
	for i in n:await physics_frame

func check(ok:bool, label:String) -> bool:
	checks += 1
	if not ok:failed += 1
	print("PEAR_TEST ", "OK " if ok else "FAIL ", label)
	return ok

const REGULAR := "res://monster/monster.tscn"
const BOSS := "res://monster/goldpear.tscn"

func all_regular(count:int) -> bool:
	if game.foes.size() != count or game.elite != null:return false
	for foe in game.foes:
		if foe.champion or foe.rig.scene_file_path != REGULAR:return false
	return true

func verify_lineup():
	game.route = 0
	game.reset_round(false)
	check(not game.trial and all_regular(7), "practice only spawns the original monster")
	game.reset_round(true)
	check(game.trial and all_regular(7), "timed challenge only spawns the original monster")
	game.route = 1
	game.reset_round(false)
	check(game.wave == 1 and all_regular(3), "first wave has three original monsters")
	# Exercise the actual spawn code independently of the combat progression test.
	game.circuit.spawn_wave()
	check(game.wave == 2 and all_regular(7), "second wave adds four more original monsters")
	game.circuit.spawn_wave()
	if not check(game.wave == 3 and game.foes.size() == 10 and game.elite == game.foes[9], "third wave adds two guards and one boss"):return
	var originals := 0
	for foe in game.foes:
		if not foe.champion and foe.rig.scene_file_path == REGULAR:originals += 1
	check(originals == 9 and game.elite.champion and game.elite.rig.scene_file_path == BOSS, "only the third-wave boss uses Goldpear")
	check(game.foes.all(func(foe):return foe.hp==foe.max_hp and foe.display_hp==foe.max_hp and foe.max_hp==(48. if foe.champion else 18.)),"nine ordinary foes at 18 HP and the Milk Frog King at 48 HP")
	check(game.foes.all(func(foe):return foe.finishes==0 and foe.SEALS==2),"all enemies spawn with two seals")

func place(pattern:int, distance:float):
	game.route = 1
	game.reset_round(false)
	for other in game.foes:
		other.emerging = false
		other.down = true
		other.bound = true
		other.wait = 20.0
		other.position = game.stage.enemy_spawns[other.serial+3]
	game.attack_gate=0.
	game.spawn_enemy(game.stage.enemy_spawns[0],true)
	bot = game.elite
	bot.bound = true
	bot.pattern = pattern
	game.player.position = bot.position + Vector3.BACK * distance
	game.player.velocity = Vector3.ZERO
	game.locked = bot
	await step(5)
	bot.bound = false
	bot.face_hero()

func ready_move(clip:String) -> bool:
	bot.wait = 0.1
	for i in 12:
		await step()
		if bot.attack > 0.0:break
	if not check(bot.attack > 0.0 and bot.current == clip, "AI chose %s (got %s)" % [clip,bot.current]):return false
	return check(bot.rig.player.current_animation == clip and bot.rig.player.is_playing(), clip + " is playing on the rig")

func advance_to(at:float) -> bool:
	for i in 90:
		if bot.attack <= 0.0 or bot.attack >= at:break
		await step()
	return check(bot.attack >= at, "%s reached %.2fs" % [bot.current,at])

# Sample the rendered skeleton in rig space, independent of AI root motion.
func joints() -> Dictionary:
	var sk:Skeleton3D = bot.rig.skeleton
	var points := {}
	for joint in ["handL","handR","hips","head","footL","footR"]:
		var idx := sk.find_bone(joint)
		if idx >= 0:points[joint] = sk.get_bone_global_pose(idx).origin
	return points

func measure(clip:String, index:int, distance:float, duration:float, times:Array, damage:Array):
	await place(index,distance)
	if not await ready_move(clip):return
	var start:Vector3 = bot.position
	var initial_hp:float = game.life
	var reference := joints()
	if not check(reference.size() == 6, clip + " head, hands, hips and feet bound"):return
	var motion := {}
	for joint in reference:motion[joint] = 0.0
	var foot_rise := 0.0
	var hits := []
	var warning := 0.0
	var before := 0.0
	for i in 120:
		before = bot.attack
		var life:float = game.life
		warning = maxf(warning,bot.warning_progress())
		await step()
		var points := joints()
		for joint in reference:
			motion[joint] = maxf(motion[joint],points[joint].distance_to(reference[joint]))
		foot_rise = maxf(foot_rise,minf(points.footL.y-reference.footL.y,points.footR.y-reference.footR.y))
		if game.life < life:
			var idx := hits.size()
			hits.append(life-game.life)
			if idx < times.size():
				var beat:float = times[idx]
				var latest := 0.68 if clip == "Belly" else beat + 0.022
				check(bot.attack >= beat-0.001 and bot.attack <= latest, "%s hit %d at %.3fs" % [clip,idx+1,bot.attack])
			check(game.stun > 0 and game.anim == "Hit" and game.impulse > 0 and not game.sparks.is_empty(), clip + " damage, recoil, camera and contact feedback")
		if bot.attack <= 0:break
	check(warning > 0.5 and warning <= 1.0, clip + " telegraph advances")
	check(hits == damage, "%s damage per contact %s (expected %s)" % [clip,hits,damage])
	check(bot.attack == 0 and absf(before-duration) < 0.035 and bot.wait > 0, clip + " returns to cooldown on time")
	check(game.life < initial_hp and game.stun <= 0 and not game.end, clip + " leaves a punish window")
	match clip:
		"Palm":check(maxf(motion.handL,motion.handR) > .23, "slap sweeps an arm")
		"DoublePalm":check(minf(motion.handL,motion.handR) > .23, "both arms move on the combo")
		"Quake":check(foot_rise > .35, "both feet lift off before the slam")
		"Belly":check(maxf(motion.head,motion.hips) > .065, "body leans into the rush independently of world travel")
	if clip == "Belly":
		var travel:float = game.flat(bot.position-start).length()
		check(travel > 1.65 and travel <= 3.39, "belly rush closed %.2fm" % travel)

func interrupt_windup():
	await place(0,1.1)
	if not await ready_move("Palm"):return
	await step(5)
	game.command("P")
	await step(13)
	check(game.contacts == 1 and bot.stagger > 0 and bot.attack == 0 and bot.current == "Jab", "player jab interrupts the windup")
	await step(32)
	check(game.life == game.MAX_LIFE and bot.attack == 0, "no damage at the cancelled strike time")
	await place(1,1.1)
	if not await ready_move("DoublePalm"):return
	if not await advance_to(.45):return
	bot.take(1.0,1,"Jab",Vector3.FORWARD)
	await step(28)
	check(game.life == game.MAX_LIFE - 21 and bot.attack == 0, "interrupting between palms cancels the second contact")

func counterplay():
	await place(0,1.1)
	if not await ready_move("Palm"):return
	if not await advance_to(.38):return
	game.command("shift")
	await step(3)
	check(game.life == game.MAX_LIFE and game.perfect_dodge and not game.shock.active and not game.tech_kind and game.style.meter == 0. and game.energy==23., "perfect dodge earns energy without a QTE or a free point")
	game.command("P")
	await step(28)
	check(game.history.has("R") and bot.hp < bot.max_hp and game.life == game.MAX_LIFE, "counter reaches the attacker")
	await place(2,1.42)
	if not await ready_move("Quake"):return
	if not await advance_to(.55):return
	game.command("jump")
	await step(17)
	check(game.player.position.y-bot.position.y > .35 and game.life == game.MAX_LIFE, "jump clears the landing wave")
	await step(42)
	check(game.life == game.MAX_LIFE and not bot.attack, "landing does not retrigger a spent shockwave")
	await place(0,3.5)
	if not await ready_move("Belly"):return
	if not await advance_to(.30):return
	var line:Vector3 = -bot.basis.z
	game.locked = null
	game.forced_input = Vector2.RIGHT
	# Sidestep
	# after the charge locks on and check the actual lane before contact.
	game.command("shift")
	await step(13)
	var lateral:float=absf((game.player.position-bot.position).dot(bot.basis.x))
	check(lateral>game.Pear.LANE_HALF_WIDTH, "sidestep clears charge lane before its first hit %.2f m"%lateral)
	await step(13)
	game.forced_input = Vector2.ZERO
	check(line.dot(-bot.basis.z) > .99 and game.life == game.MAX_LIFE and not game.perfect_dodge, "rush stays on its committed line and can miss")

	# Dash into the active frames. A missed one-shot latch here would grant
	# multiple perfect-dodge rewards even though the player takes no damage.
	await place(0,3.5)
	if not await ready_move("Belly"):return
	if not await advance_to(.51):return
	game.forced_input = Vector2.UP
	game.command("shift")
	game.forced_input = Vector2.ZERO
	await step(13)
	check(game.perfect_dodge and game.life == game.MAX_LIFE and game.energy == 23 and game.run_score == 0, "continuous rush contact can award only one perfect dodge")

func tactics():
	await place(1,1.1)
	bot.take(bot.max_hp*.5+.1,1,"Jab",Vector3.FORWARD)
	await step(35)
	check(bot.rig.rank == 2 and bot.hp < bot.max_hp*.5 and bot.pattern == 0, "redline resets the boss attack pattern")
	if not await ready_move("DoublePalm"):return
	await step(54)
	check(game.life == game.MAX_LIFE - 42, "enraged elite delivers two 21-point strikes")

func throw_king():
	await place(0,1.25)
	check(bot.hp==48. and bot.execution==0.,"boss starts at full health with unbroken posture")
	for pressed in [true,false]:
		game.pad.button_input(JOY_BUTTON_RIGHT_SHOULDER,pressed)
	if not check(game.tech_kind==2 and game.tech_target==bot and bot.bound,"a quick R1 tap throws the boss at close range"):return
	await step(31)
	check(bot.hp==48. and not bot.finishes and bot.rig.global_transform.is_finite() and not bot.rig.player.active,"boss lift stays finite and spends no seal before impact")
	for tick in 120:
		if not game.tech_kind:break
		await step()
	check(not game.tech_kind and not bot.bound and bot.rig.player.active and game.hero.player.active,"boss throw releases both rigs")
	check(is_equal_approx(bot.hp,48.-3.6*game.normal_damage_scale) and bot.finishes==0 and not bot.down and game.contacts==1,"ordinary throw damages the boss once without spending a seal")
	check(bot.position.is_finite() and absf(bot.position.x)<21. and absf(bot.position.z)<28.,"boss lands inside the arena")

func precision_counters():
	# The normal .47 s contact would miss the second palm and the quake.
	for spec in [["Palm",0,1.1,.40],["Belly",0,3.5,.54],["Quake",2,1.42,.80],["DoublePalm",1,1.1,.77]]:
		await place(spec[1],spec[2])
		if not await ready_move(spec[0]):return
		if not await advance_to(spec[3]-.07):return
		var before:float=game.life
		check(is_equal_approx(game.counter_window(bot),spec[3]),spec[0]+" uses its own contact")
		check(game.prepare_counter(true) and game.counter_clean,spec[0]+" accepts a perfect counter")
		await step(12)
		check(game.life==before and game.tech_kind==2 and game.tech_target==bot and bot.bound,spec[0]+" gives control to the throw without damage")
		await step(85)

func run():
	game = load("res://Fight.tscn").instantiate()
	game.enemies_attack=true
	root.add_child(game)
	await step(10)
	verify_lineup()
	await measure("Palm",0,1.1,.88,[.40],[21.0])
	await measure("DoublePalm",1,1.1,1.22,[.38,.77],[21.0,21.0])
	await measure("Quake",2,1.42,1.45,[.80],[25.0])
	await measure("Belly",0,3.5,1.18,[.54],[21.0])
	await interrupt_windup()
	await counterplay()
	await tactics()
	await throw_king()
	await precision_counters()
	finished = true
	await preload("res://qa/release_fight.gd").finish(game)
	print("PEAR_TEST SUMMARY ",checks," cases, ",failed," failed")
	quit(1 if failed else 0)
