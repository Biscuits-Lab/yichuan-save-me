extends SceneTree

# Run without touching the player's record. Route transitions use the real controller inputs.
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

func send(event:InputEvent):
	event.device=0
	game.testing=false
	Input.parse_input_event(event)
	Input.flush_buffered_events()
	game.testing=true

func button(code:JoyButton,pressed:bool):
	var event:=InputEventJoypadButton.new()
	event.button_index=code
	event.pressed=pressed
	event.pressure=1. if pressed else 0.
	send(event)

func tap(code: JoyButton):
	for pressed in [true, false]:
		button(code,pressed)
		await step()
	await step(6)

func sticks():
	for pair in [[JOY_BUTTON_LEFT_STICK,true],[JOY_BUTTON_RIGHT_STICK,true],[JOY_BUTTON_LEFT_STICK,false],[JOY_BUTTON_RIGHT_STICK,false]]:
		button(pair[0],pair[1])
	await step(3)

func live() -> Array:
	return game.foes.filter(func(e): return not e.down)

func wait_wave(size: int) -> bool:
	for i in 125:
		if (not game.circuit.arriving and live().size()==size) or game.end:
			break
		await step()
	await step(5)
	return check(live().size() == size and not game.end, "stage %s at %s KOs expects %s live, got %s" % [game.route, game.kills, size, live().size()])

func knock_out() -> bool:
	# Feed a stunned choice, then use both trigger edges through the live controller.
	if live().is_empty():
		return check(false, "expected a standing target")
	for e in live():
		e.wait = 5.0
		e.attack = 0.0
		e.stagger = 2.0
	var target = live()[0]
	var old_kills: int = game.kills
	game.player.position = target.position + Vector3.BACK * 0.99
	game.player.velocity = Vector3.ZERO
	game.locked = target
	await step(3)
	game.shock.begin(2,target)
	game.shock.parry()
	for hit in 2:
		for value in [.96,0.]:
			var event:=InputEventJoypadMotion.new()
			event.axis=JOY_AXIS_TRIGGER_LEFT if hit==0 else JOY_AXIS_TRIGGER_RIGHT
			event.axis_value=value
			send(event)
		await step(55)
		if hit==0 and not check(target.finishes==1 and not target.down and target.hp==target.max_hp and game.kills==old_kills,"first trigger spends a seal without a KO"):return false
	if not game.end:game.shock.finish()
	return check(target.finishes==2 and target.down and game.kills==old_kills+1,"two triggers for KO %d"%(old_kills+1))

func clear_wave(size: int) -> bool:
	if not await wait_wave(size):
		return false
	check(game.circuit.wave_delay<=0. and live().all(func(e):return e.rig.visible and not e.emerging and e.charging),"wave %d breaks through the floor and starts to charge"%game.wave)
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
	check(game.enemies_attack,"enemy attacks enabled by default")
	await tap(JOY_BUTTON_DPAD_UP)
	if not check(game.route == 1 and not game.trial, "D-pad up starts port route"):
		return
	check(game.circuit.arriving and game.circuit.wave_delay>0. and game.foes.size()==3 and live().is_empty() and not game.pick(),"opening fissures have no targetable enemies")
	await step(21)
	check(game.circuit.breach.mesh.get_surface_count()==1 and game.foes[0].rig.visible and game.foes[0].rig.position.y<-.1,"a glowing fissure and partially submerged mesh appear together")
	var y:float=game.foes[0].rig.position.y
	await tap(JOY_BUTTON_START)
	await step(20)
	check(game.paused and game.foes[0].rig.position.y==y,"pause freezes the breach")
	await tap(JOY_BUTTON_A)
	if not await wait_wave(3):return
	var cohort:=live()
	check(cohort.all(func(bot):return bot.charging and bot.current=="Run" and game.gap(bot)>5.),"lead group emerges several metres away")
	var peak_speed:=0.
	var stride_samples:=0
	var stride_error:=0.
	var advancing:={}
	var swung:=false
	var blocked:=false
	button(JOY_BUTTON_RIGHT_SHOULDER,true)
	for frame in 220:
		var start:={}
		for bot in cohort:start[bot]=bot.position
		await step()
		for bot in cohort:
			if bot.attack>0. and game.gap(bot)<=1.8:swung=true
			var speed:float=game.flat(bot.velocity).length()
			if speed>4.:advancing[bot.serial]=true
			peak_speed=maxf(peak_speed,speed)
			if bot.current=="Run" and speed>.1:
				var actual:float=game.flat(bot.position-start[bot]).length()
				var played:float=bot.rig.player.get_playing_speed()*4.6*bot.rig.scale.x/60.
				stride_error=maxf(stride_error,absf(actual-played))
				stride_samples+=1
		if game.defense_t>0. and game.defense_text=="格挡成功" and game.guarding:blocked=true
		if frame>=142 and blocked:break
	check(stride_samples>60 and stride_error<.001,"charge gait matches travel during acceleration and braking")
	check(advancing.size()==3 and peak_speed<6. and cohort.all(func(bot):return game.gap(bot)<2.4 and (not bot.charging or bot.attack>0.)),"all three rush and brake within melee range")
	check(swung and blocked and game.life==game.MAX_LIFE and not game.stun and game.energy>=12.,"held R1 blocks an actual opening attack and earns charge")
	button(JOY_BUTTON_RIGHT_SHOULDER,false)
	check(not game.guarding and not game.tech_kind and not game.circuit.breach.mesh.get_surface_count(),"guard release does not throw and the entrance effect clears")
	game.energy = 99
	await sticks()
	check(game.burst_time == 0, "partial charge cannot activate")
	game.energy = 100
	await sticks()
	check(game.flight.active and game.burst_time>5.8 and game.burst_time<6.0 and game.energy == 0, "full charge consumed for six seconds")
	await step(12)
	await tap(JOY_BUTTON_START)
	var clock_before: float = game.run_time
	var burst_before: float = game.burst_time
	await step(18)
	check(game.paused and game.run_time == clock_before and game.burst_time == burst_before, "pause freezes route and burst clocks")
	await tap(JOY_BUTTON_A)
	await step(6)
	check(game.run_time > clock_before and game.burst_time < burst_before, "resume restarts both clocks")
	await tap(JOY_BUTTON_X)
	for frame in 100:
		if game.flight.combo>0:break
		await step()
	check(game.flight.combo==1 and game.style.meter>0,"a Square slam earns points on contact")
	check(game.life==game.MAX_LIFE and not game.stun and live().all(func(bot):return not bot.attack),"burst prevents new enemy attacks")
	await tap(JOY_BUTTON_START)
	await tap(JOY_BUTTON_X)
	check(game.route == 1 and game.run_score == 0 and game.kills == 0 and game.burst_time == 0, "Options + Square drops unbanked port score and burst")
	var bank:=0
	if not await wait_wave(3):return
	var warning:=false
	for frame in 220:
		await step()
		if live().any(func(e):return e.attack>0. and e.attack<.47 and game.gap(e)<=1.8):warning=true
		if game.life<game.MAX_LIFE:break
	check(warning and game.life==game.MAX_LIFE-14. and game.stun>0. and not game.guarding,"unblocked charge telegraphs a melee swing then deals 14 damage")
	game.life = 1
	for frame in 220:
		await step()
		if game.end:break
	if not check(game.end == -1 and game.life <= 0, "lethal hit fails Port 09"):
		return
	await tap(JOY_BUTTON_A)
	check(game.route == 1 and not game.end and game.life > 0 and game.run_score == bank, "Cross retries only the failed stage")
	for size in [3,4]:
		if not await clear_wave(size):return
	if not await wait_wave(3):return
	check(game.elite==live()[2] and game.elite.max_hp==48. and game.elite.rig.scene_file_path=="res://monster/goldpear.tscn" and game.kills==7 and game.wave==3,"third wave includes two guards around the elite")
	if not check(game.intro_left>0. and game.elite.current=="Entrance","third wave pauses for the Milk Frog entrance"):return
	for tick in 100:
		if game.intro_left<=0.:break
		await step()
	if not check(game.intro_left==0.,"entrance releases the guards and boss"):return
	for i in 2:
		if not await knock_out():return
	check(game.elite==live()[0] and game.kills==9 and not game.end,"the elite is still in the arena at nine KOs")
	var boss=game.elite
	check(game.enemies_attack and boss.hp==boss.max_hp,"live elite enters combat at full health")
	game.player.position=boss.position+Vector3.BACK*3.5
	game.player.velocity=Vector3.ZERO
	boss.stagger=0.
	boss.rushed=false
	boss.wait=.02
	game.attack_gate=.01
	await step(43)
	check(game.life==game.MAX_LIFE-21. and game.gap(boss)<1.9,"elite closes distance and hits for 21")
	boss.take(boss.hp-boss.max_hp*.5+.1,1,"Jab",Vector3.FORWARD)
	boss.pattern=0
	check(boss.rig.rank==2 and boss.hp<boss.max_hp*.5,"half-health phase changes elite material")
	var first_hit:=-1
	var second_hit:=-1
	for frame in 155:
		await step()
		if game.life==game.MAX_LIFE-42. and first_hit<0:first_hit=frame
		if game.life==game.MAX_LIFE-63.:
			second_hit=frame
			break
	check(first_hit>0 and second_hit-first_hit in range(22,26),"enraged frog lands two 21-damage palms .39 seconds apart (%d, %d)"%[first_hit,second_hit])
	for i in 25:
		if not game.stun:break
		await step()
	check(game.stun<=0,"can retaliate after hit stun")
	game.enemies_attack=false
	await step(75)
	check(boss.hp<=boss.max_hp*.5 and boss.rig.rank==2, "passive elite stays in its enraged phase")
	await check_passive(boss, "half-health elite")
	game.enemies_attack=true
	if not await knock_out():
		return
	check(game.grade in ["D","C","B","A","S","SS","SSS"] and game.grade==game.style.result(game.run_score) and game.high_score==game.run_score and game.new_record,"full-run grade and record")
	check(game.route == 1 and game.end == 1 and game.kills == 10 and game.wave==3 and game.run_score > bank, "elite KO clears the route")
	check(game.foes.size()==10 and game.foes.all(func(e):return e.down and e.finishes==2),"every foe required two finishes across three waves")
	var final_score: float = game.run_score
	await step(18)
	check(game.run_score == final_score, "no repeated victory payouts")
	await tap(JOY_BUTTON_A)
	check(game.route == 1 and not game.end and game.run_score == 0 and game.kills == 0 and game.elite == null, "Cross replays from port")
	await tap(JOY_BUTTON_START)
	await tap(JOY_BUTTON_Y)
	check(game.route == 0 and not game.trial and live().size() == 7 and not game.circuit.arriving and not game.circuit.breach.mesh.get_surface_count(), "Options + Triangle returns to free practice")

func counter_opening(key:JoyButton):
	game.route=1
	game.reset_round(false)
	var attacker
	for frame in 300:
		await step()
		for enemy in live():
			if enemy.attack>.17 and enemy.attack<.40:attacker=enemy
		if attacker:break
	if not check(attacker!=null,"wave one reaches a real attack windup"):return
	var life:float=game.life
	button(key,true)
	button(key,false)
	check(game.counter_source==attacker and not game.tech_kind and not game.dash,"fresh shoulder waits for the incoming hit")
	for frame in 45:
		if game.tech_kind:break
		await step()
	check(game.tech_kind==2 and game.tech_target==attacker and game.throw_counter and game.life==life,"defense automatically catches the actual attacker")
	check(game.defense_text==("闪避成功" if key==JOY_BUTTON_LEFT_SHOULDER else "格挡成功"),"correct defensive response on either shoulder")
	for frame in 150:
		await step()
		if not game.tech_kind:break
	check(game.history.count("ShoulderThrow")==1 and not game.tech_kind and not game.counter_source and game.life==life,"one input lands one throw without taking a hit")

func missed_challenge():
	game.route=1
	game.reset_round(false)
	for frame in 300:
		await step()
		if not game.circuit.intermission() and game.music_candidate():break
	button(JOY_BUTTON_X,true)
	button(JOY_BUTTON_A,true)
	button(JOY_BUTTON_X,false)
	button(JOY_BUTTON_A,false)
	var q=game.shock
	for frame in 460:
		await step()
		if q.challenge or not q.active:break
		if q.beat>0 and q.beat<=4 and q.beat_left()<.035:
			var key:JoyButton=[JOY_BUTTON_X,JOY_BUTTON_Y,JOY_BUTTON_A,JOY_BUTTON_B][q.FACE.find(q.KEYS[q.beat])]
			button(key,true)
			button(key,false)
	if not check(q.challenge and q.retry_beat==q.CHOICE and game.tally==4 and game.riposte_target==q.target,"attacker interrupts only between groups"):return
	var attacker=game.riposte_target
	var swung:=false
	for frame in 150:
		await step()
		if attacker.attack>0.:swung=true
		if game.life<game.MAX_LIFE:break
	check(swung and game.life==game.MAX_LIFE-14. and game.needs_break and not q.active and not game.tech_kind,"no shoulder input takes damage and breaks the music chain")

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	check(game.auto_music and game.auto_burst and is_equal_approx(game.normal_damage_scale,.10),"default automatic entry and ten-percent normal damage")
	game.auto_music=false
	game.auto_burst=false
	await step(12)
	await exercise()
	await counter_opening(JOY_BUTTON_LEFT_SHOULDER)
	await counter_opening(JOY_BUTTON_RIGHT_SHOULDER)
	await missed_challenge()
	print("ROUTE_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	quit(1 if failed else 0)
