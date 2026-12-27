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
	for i in 270:
		if (not game.circuit.arriving and not game.intro_left and live().size()==size) or game.end:
			break
		await step()
	await step(5)
	return check(not game.circuit.arriving and not game.intro_left and live().size() == size and not game.end, "stage %s at %s KOs expects %s live, got %s" % [game.route, game.kills, size, live().size()])

func press(code:JoyButton):
	button(code,true)
	button(code,false)

const KEYS:=["△+○","□+×"]
const ANSWERS:={"□":JOY_BUTTON_X,"△":JOY_BUTTON_Y,"×":JOY_BUTTON_A,"○":JOY_BUTTON_B}
var used_keys:=[]

func break_input(key:String):
	var first:=JOY_BUTTON_Y if key=="△+○" else JOY_BUTTON_X
	var second:=JOY_BUTTON_B if key=="△+○" else JOY_BUTTON_A
	button(first,true)
	press(second)
	button(first,false)

func break_and_finish(target,seal:int)->bool:
	# Keep bystanders out of the throw lane so the damage and break history
	# below belong to the same opponent. The full route still uses the pad.
	for e in live():
		e.wait=30.
		e.stagger=30.
		e.attack=0.
		e.charging=false
		e.advect=Vector3.ZERO
		var x:float=float(e.serial%7)-3.
		e.position=Vector3(0.,game.player.position.y,12.) if e==target else Vector3(x,game.player.position.y,-12.)
	game.player.position=target.position+Vector3.BACK*1.02
	game.player.velocity=Vector3.ZERO
	game.locked=target
	await step(3)
	if not check(target.hp>0. and not target.down and target.finishes==seal and target.break_key.is_empty() and not game.special.candidate(),"a positive HP bar cannot be executed"):return false
	# Play both full bars on the first enemy. Later rounds sample the last
	# physical strike on a low bar to keep this three-wave check short.
	if game.kills>0:
		target.hp=.40
		target.display_hp=target.hp
	var before:int=game.contacts
	var hits:=0
	for hit in 56:
		if target.hp<=0.:break
		press(JOY_BUTTON_X)
		hits+=1
		for frame in 60:
			await step()
			if not game.move and not game.stop:break
		if target.hp>0. and (not target.break_key.is_empty() or game.special.candidate()!=null):
			return check(false,"a break prompt appeared before zero HP")
	var key:String=KEYS[(game.kills+seal)%2]
	if not check(target.hp==0. and target.break_key=="CORE" and target.finishes==seal and not target.down and game.contacts==before+hits and game.special.candidate()==target,
		"%s bar %d exhausted by %d ordinary hits, core exposed"%[target.name,seal+1,hits]):return false
	used_keys.append(key)
	# Keep a two-phase exercise in addition to the single-hit playthrough.
	# The first QTE misses deliberately; its contact can only spend one pip.
	if used_keys.size()<=4:
		press(JOY_BUTTON_X)
		await step(45)
		if not check(target.break_key=="CORE" and not target.down and target.hp==0. and target.finishes==seal and game.contacts==before+hits and not game.special.qte,"further punches cannot spend a pip"):return false
	before=game.contacts
	break_input(key)
	var q=game.special
	for index in 2:
		if not check(q.qte and q.target==target and q.index==index and ANSWERS.has(q.key) and target.finishes==seal and game.contacts==before,"valid face input requested for "+key+" at step "+str(index)):return false
		await step(5)
		var answer:int=ANSWERS[q.key]
		if index==1 and seal==0:answer=JOY_BUTTON_X if answer!=JOY_BUTTON_X else JOY_BUTTON_Y
		press(answer)
	if not check(not q.qte and q.lethal==(seal==1),"QTE verdict matches the entered sequence"):return false
	var started:bool=(game.tech_kind==2 and game.tech_target==target and target.bound) if key=="△+○" else (game.shock.active and game.shock.target==target and not game.shock.spent)
	if not check(started and target.hp==0. and target.finishes==seal and not target.down and game.contacts==before,"matching "+key+" starts the windup without spending a seal"):return false
	var min_speed:=1.
	for frame in 285:
		min_speed=minf(min_speed,game.tempo)
		if game.contacts!=before or game.end:break
		if target.finishes!=seal or target.down or target.hp>0.:return check(false,"seal or health changed before contact")
		await step()
	if not check((min_speed<.65)==(seal==1),"only a fully correct sequence slows the execution"):return false
	if not check(game.contacts==before+1 and target.finishes==seal+1 and target.break_key.is_empty(),"one contact clears the prompt and spends one seal"):return false
	if seal==0:
		if not check(not target.down and target.hp==target.max_hp,"first confirmed break fully restores the next bar"):return false
	elif not check(target.down and target.credited and target.hp==0.,"second confirmed break gives exactly one knockout"):return false
	for frame in 180:
		if game.end or (not game.tech_kind and not game.shock.active and not game.stop and game.tempo==1. and (target.down or target.air<=.01)):break
		await step()
	return check(target.finishes==seal+1 and game.contacts==before+1,"no repeated seal loss during recovery")

func knock_out() -> bool:
	if live().is_empty():return check(false,"expected a standing target")
	var target=live()[0]
	var old_kills:int=game.kills
	for seal in 2:
		if not await break_and_finish(target,seal):return false
		if not check(game.kills==old_kills+seal,"KO credited once on the second break"):return false
	return true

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
	check(game.route == 0 and game.MAX_LIFE==150. and game.life==150., "starts in practice at full health")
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
	var staggered:=false
	button(JOY_BUTTON_LEFT_SHOULDER,true)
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
		if game.defense_t>0. and game.guarding:
			blocked=true
			if cohort.any(func(e):return e.stagger>1. and not e.attack):staggered=true
		if frame>=142 and blocked:break
	check(stride_samples>60 and stride_error<.001,"charge gait matches travel during acceleration and braking")
	check(advancing.size()==3 and peak_speed<6. and cohort.all(func(bot):return game.gap(bot)<2.4 and (not bot.charging or bot.attack>0.)),"all three rush and brake within melee range")
	check(swung and blocked and staggered and game.life==game.MAX_LIFE and not game.stun and game.energy>=12.,"held L1 stops a real charge, staggers the attacker and earns energy")
	button(JOY_BUTTON_LEFT_SHOULDER,false)
	check(not game.guarding and not game.tech_kind and not game.circuit.breach.mesh.get_surface_count(),"guard release does not throw and the entrance effect clears")
	var contacts_before:int=game.contacts
	press(JOY_BUTTON_LEFT_SHOULDER)
	await step(2)
	check(not game.guarding and not game.tech_kind and not game.move and game.contacts==contacts_before and live().all(func(enemy):return not enemy.bound),"tapping L1 near the opening mob cannot grab or throw")
	game.energy = 99
	await sticks()
	check(game.burst_time == 0, "partial charge cannot activate time stop")
	game.energy = 100
	await sticks()
	check(game.flight.active and game.burst_time>5.8 and game.burst_time<6.0 and game.energy == 0, "full charge consumed for six seconds")
	await step(12)
	await tap(JOY_BUTTON_START)
	var clock_before: float = game.run_time
	var burst_before: float = game.burst_time
	await step(18)
	check(game.paused and game.run_time == clock_before and game.burst_time == burst_before, "pause freezes route and time-stop clocks")
	await tap(JOY_BUTTON_A)
	await step(6)
	check(game.run_time > clock_before and game.burst_time < burst_before, "resume restarts both clocks")
	var prompts:={}
	var windups:={}
	for foe in live():
		prompts[foe]=foe.break_key
		windups[foe]=foe.attack
	await tap(JOY_BUTTON_X)
	await step(22)
	check(game.flight.combo>0 and game.run_score>0,"a Square time-stop hit earns points")
	check(game.life==game.MAX_LIFE and not game.stun and live().all(func(bot):return bot.attack<=windups[bot]),"time stop freezes or cancels enemy wind-ups")
	check(live().size()==3 and live().any(func(bot):return bot.hp<bot.max_hp) and live().all(func(bot):return bot.break_key==prompts[bot] and bot.finishes==0),"time stop deals ordinary damage without triggering an early break or spending a seal")
	await tap(JOY_BUTTON_START)
	await tap(JOY_BUTTON_X)
	check(game.route == 1 and game.run_score == 0 and game.kills == 0 and game.burst_time == 0, "Options + Square drops unbanked port score and time stop")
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
	for size in [3,5]:
		if not await clear_wave(size):return
	if not await wait_wave(7):return
	check(game.elite==live()[6] and game.elite.rig.scene_file_path=="res://monster/goldpear.tscn" and game.elite.max_hp==48. and game.kills==8 and game.wave==3,"third wave has six guards and a final elite")
	check(game.enemies_attack and game.elite.hp==game.elite.max_hp,"live elite enters combat at full health")
	for i in 6:
		if not await knock_out():return
	check(game.elite==live()[0] and game.kills==14 and not game.end,"the elite is still in the arena at fourteen KOs")
	var boss=game.elite
	check(not boss.finishes and boss.hp>0. and not boss.down,"the isolated elite enters the duel with both seals")
	check(boss.rig.rank==(2 if boss.hp<=boss.max_hp*.5 else 1),"the elite's phase follows HP after six guards were defeated, %.2f remaining"%boss.hp)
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
	check(game.route == 1 and game.end == 1 and game.kills == 15 and game.wave==3 and game.run_score > bank, "elite KO clears the route")
	check(game.foes.size()==15 and game.foes.all(func(e):return e.down and e.finishes==2),"every foe required two confirmed breaks across three waves")
	check(used_keys.size()==30 and KEYS.all(func(key):return used_keys.has(key)),"both finisher chords used over thirty seals with deliberate misses")
	var final_score: float = game.run_score
	await step(18)
	check(game.run_score == final_score, "no repeated victory payouts")
	await tap(JOY_BUTTON_A)
	check(game.route == 1 and not game.end and game.run_score == 0 and game.kills == 0 and game.elite == null, "Cross replays from port")
	await tap(JOY_BUTTON_START)
	await tap(JOY_BUTTON_Y)
	check(game.route == 0 and not game.trial and live().size() == 7 and not game.circuit.arriving and not game.circuit.breach.mesh.get_surface_count(), "Options + Triangle returns to free practice")

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	game.skip_intro()
	check(is_equal_approx(game.normal_damage_scale,.65),"free combo damage scale")
	await step(12)
	await exercise()
	print("ROUTE_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	quit(1 if failed else 0)
