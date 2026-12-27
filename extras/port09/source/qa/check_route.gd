extends SceneTree

# Run without touching the player's record. Route transitions use the real key bindings.
var game
var checks := 0
var failed := 0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name() != "headless":
		push_error("Run check_route.gd with --headless and -- --verify")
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
	print("ROUTE_TEST ", "OK   " if ok else "FAIL ", label)
	return ok

func tap(code: int):
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = pressed
		game.testing = false
		Input.parse_input_event(event)
		Input.flush_buffered_events()
		game.testing = true
		await step()
	await step(6)

func live() -> Array:
	return game.foes.filter(func(e): return not e.down)

func wait_wave(size: int) -> bool:
	for i in 76:
		if live().size() == size or game.end:
			break
		await step()
	await step(5)
	return check(live().size() == size and not game.end, "stage %s at %s KOs expects %s live, got %s" % [game.route, game.kills, size, live().size()])

func knock_out() -> bool:
	# Isolate the progression test from AI pressure. Damage is applied by the
	# actual jab, never by modifying the game's kill counter or victory state.
	if live().is_empty():
		return check(false, "expected a standing target")
	for e in live():
		e.wait = 5.0
		e.attack = 0.0
		e.stagger = 2.0
	var target = live()[0]
	var old_kills: int = game.kills
	target.hp = 0.5 * game.normal_damage_scale
	game.player.position = target.position + Vector3.BACK * 0.99
	game.player.velocity = Vector3.ZERO
	game.locked = target
	await step(3)
	game.command("P")
	await step(38)
	return check(target.down and game.kills == old_kills + 1, "stage %s jab KO %s" % [game.route, old_kills + 1])

func clear_wave(size: int) -> bool:
	if not await wait_wave(size):
		return false
	for i in size:
		if not await knock_out():
			return false
	return true

func check_passive(foe, label: String):
	check(not game.enemies_attack and game.route == 1 and not game.trial, label + " uses passive route rules")
	# Start beyond melee reach so a disabled AI cannot pass as a passive one.
	game.player.position = foe.position + Vector3.BACK * 3.4
	game.player.velocity = Vector3.ZERO
	foe.wait = 0.
	game.attack_gate = 0.
	var before: float = game.gap(foe)
	var life: float = game.life
	var quiet := true
	for i in 120:
		await step()
		for enemy in live():
			if enemy.attack > 0. or enemy.current.begins_with("Attack"):
				quiet = false
	check(game.gap(foe) < before - .5 and game.gap(foe) < 1.73 and game.can_see(foe), label + " approaches into striking range")
	check(quiet and game.life == life and game.stun == 0., label + " never initiates a swing")
	foe.face_hero()
	game.incoming(foe)
	check(game.life == life and not game.stun and not game.end, label + " direct contact is harmless")

func exercise():
	check(game.route == 0, "starts in practice")
	await tap(KEY_ENTER)
	if not check(game.route == 1 and not game.trial, "Enter starts port route"):
		return
	game.energy = 99
	game.command("X")
	check(game.burst_time == 0, "partial charge cannot activate")
	game.energy = 100
	await tap(KEY_X)
	check(game.burst_time>5.8 and game.burst_time<6.0 and game.energy == 0, "full charge consumed for six seconds")
	await step(12)
	game.menu(true)
	var clock_before: float = game.run_time
	var burst_before: float = game.burst_time
	await step(18)
	check(game.paused and game.run_time == clock_before and game.burst_time == burst_before, "pause freezes route and burst clocks")
	game.menu(false)
	await step(6)
	check(game.run_time > clock_before and game.burst_time < burst_before, "resume restarts both clocks")
	if not await knock_out():
		return
	check(game.run_score > 0, "combat earns points")
	await tap(KEY_F5)
	check(game.route == 1 and game.run_score == 0 and game.kills == 0 and game.burst_time == 0, "F5 drops unbanked port score and burst")
	var bank:=0
	if not await wait_wave(3):return
	var attacker = live()[0]
	check(not game.enemies_attack, "route follows the Lunatic passive default")
	game.enemies_attack=false
	await check_passive(attacker, "ordinary route enemy")
	game.life = 1
	game.player.position = attacker.position + Vector3.BACK * 1.1
	await step(4)
	attacker.face_hero()
	game.enemies_attack = true
	game.incoming(attacker)
	game.enemies_attack = false
	if not check(game.end == -1 and game.life <= 0, "lethal hit fails Port 09"):
		return
	await tap(KEY_ENTER)
	check(game.route == 1 and not game.end and game.life == game.MAX_LIFE and game.life_lag == game.MAX_LIFE and game.run_score == bank, "Enter retries only the failed stage")
	for i in 2:
		if not await clear_wave(3):
			return
	if not await wait_wave(1):
		return
	check(game.elite == live()[0] and game.elite.max_hp == 48.0 and game.elite.hp == 48.0 and game.elite.display_hp == 48.0 and game.kills == 6, "last reinforcement is the elite")
	var boss=game.elite
	for i in 120:
		if game.intro_left<=0.:break
		await step()
	check(game.intro_left<=0. and boss.rig.scene_file_path=="res://monster/goldpear.tscn","milk frog king is ready after the entrance")
	game.enemies_attack=false
	await check_passive(boss, "full-health elite")
	game.enemies_attack=true
	game.player.position=boss.position+Vector3.BACK*3.5
	game.player.velocity=Vector3.ZERO
	boss.wait=.02
	game.attack_gate=.01
	await step(43)
	check(game.life == game.MAX_LIFE - 21 and game.gap(boss)<1.9,"elite closes distance and hits for 21")
	boss.take(boss.max_hp*.5+.1,1,"Jab",Vector3.FORWARD)
	check(boss.rig.rank==2 and boss.hp<boss.max_hp*.5,"half-health phase changes elite material")
	await step(147)
	check(game.life == game.MAX_LIFE - 63,"enraged elite lands a two-hit sequence")
	for i in 25:
		if not game.stun:break
		await step()
	check(game.stun<=0,"can retaliate after hit stun")
	game.enemies_attack=false
	await step(75)
	check(boss.hp<=boss.max_hp*.5 and boss.rig.rank==2, "passive elite stays in its enraged phase")
	await check_passive(boss, "half-health elite")
	if not await knock_out():
		return
	check(game.grade in ["D","C","B","A","S","SS","SSS"] and game.grade==game.style.result(game.run_score) and game.high_score==game.run_score and game.new_record,"full-run grade and record")
	check(game.route == 1 and game.end == 1 and game.kills == 7 and game.run_score > bank, "elite KO clears the route")
	var final_score: int = game.run_score
	await step(18)
	check(game.run_score == final_score, "no repeated victory payouts")
	await tap(KEY_ENTER)
	check(game.route == 1 and not game.end and game.run_score == 0 and game.kills == 0 and game.elite == null, "Enter replays from port")
	await tap(KEY_F2)
	check(game.route == 0 and not game.trial and live().size() == 7, "F2 returns to free practice")

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	game.skip_intro()
	# Isolate manual attacks and command routes. Automatic entry is exercised by check_shockchain.
	game.auto_music=false
	await step(12)
	await exercise()
	print("ROUTE_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	await preload("res://qa/release_fight.gd").finish(game)
	quit(1 if failed else 0)
