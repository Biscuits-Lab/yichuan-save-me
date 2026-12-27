extends SceneTree
var g
var count:=0
var fails:=0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	run.call_deferred()

func step(n:int):
	for i in n:await physics_frame

func check(ok:bool,msg:String):
	count+=1
	if not ok:
		fails+=1
		push_error("SPECIAL_TEST FAIL "+msg)
	else:print("SPECIAL_TEST OK   "+msg)

func restart():
	g.route=0
	g.reset_round(false)
	await step(4)
	g.attack_gate=100.

func boss_combo():
	# Skip only the opening waves. Exercise the actual spawn, animation, damage,
	# input timings and victory condition with the Goldpear rig.
	g.route=1
	g.reset_round(false)
	g.circuit.spawn_wave()
	for other in g.foes:
		other.down=true
		other.rig.visible=false
	g.kills=6
	g.circuit.spawn_wave()
	var bot=g.elite
	check(bot!=null and g.intro_left>0. and g.locked==bot,"boss entrance before the final duel")
	if not bot:return
	for i in 150:
		if g.intro_left<=0.:break
		await step(1)
	await step(5)
	g.enemies_attack=true
	check(g.gap(bot)<8.5 and g.special_input(1),"shock reaches the boss from the spawn gap")
	await step(84)
	check(g.special.victims==1 and is_equal_approx(bot.hp,bot.max_hp-2.6*g.normal_damage_scale),"shock hits the boss once")
	check(is_equal_approx(bot.execution,.55/2.85) and not g.shock.active,"shock contributes boss posture without executing")
	g.player.position=bot.position+Vector3.BACK*1.2
	g.player.velocity=Vector3.ZERO
	await step(3)
	for i in 5:bot.take(1.,1,"Jab",Vector3.FORWARD)
	check(bot.hp>24. and bot.execution==1.,"shock plus five jabs fills the first-phase boss gauge")
	for phase in 2:
		if phase==1:
			g.player.position=bot.position+Vector3.BACK*1.2
			g.player.velocity=Vector3.ZERO
			g.locked=bot
			await step(3)
			for i in 6:bot.take(1.,1,"Jab",Vector3.FORWARD)
			check(bot.rig.rank==2 and bot.hp==18. and bot.execution==1.,"second gauge is earned independently")
		if not g.special_input(3):
			check(false,"phase %d entry blocked: floor=%s stun=%s air=%s hint=%s"%[phase+1,g.floor_time,g.stun,bot.air,g.special.hint])
			return
		await step(10)
		check(not g.eyes.mode and not g.eyes.visible and g.shock.target==bot and bot.execution==0.,"boss opener spends its own gauge without a portrait")
		for index in range(1,10):
			for tick in 240:
				if not g.shock.active or (g.shock.beat==index and g.shock.beat_left()<=.04):break
				await step(1)
			if not g.shock.active or g.shock.beat!=index or bot.down:
				check(false,"boss alive through prompt %d"%index)
				return
			g.command("B" if index==5 else g.shock.KEYS[index])
			check(g.shock.last_sync and g.tally==phase*9+index and g.kills==6,"boss execution timing %d"%index)
		for tick in 150:
			if g.shock.beat==10 or not g.shock.active:break
			await step(1)
		check(g.shock.beat==10 and not bot.down and bot.dazed>0. and g.kills==6,"nine beats stun rather than auto-KO")
		g.command("K" if phase==0 else "B")
		for tick in 140:
			await step(1)
			if not g.shock.active and not g.stun and g.floor_time>0. and bot.air<=.01:break
		if phase==0:
			check(not bot.down and bot.hp==24. and bot.rig.rank==2 and g.kills==6 and not g.end,"first finisher stops at half HP and starts redline")
			check(not g.shock.active and not g.rhythm_hits and not g.eyes.visible,"phase change clears rhythm and releases camera")
	check(bot.down and g.end==1 and g.kills==7,"second deliberate finisher ends the third wave")
	check(not g.shock.active and not g.eyes.visible and not g.cue,"no phantom pursuit or camera after victory")

func run():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	g.enemies_attack=false # Isolate input timing from enemy AI. Route and boss suites test live attacks.
	g.skip_intro()
	# Isolate manual attacks and command routes. Automatic entry is exercised by check_shockchain.
	g.auto_music=false
	await restart()
	check(g.stage.get_node("Backdrop/Sluice").mesh!=null,"Port 09 sluice")
	check(g.stage.get_node("CanalRow").get_script().resource_path=="res://stages/backstreet.gd","port street loaded")
	check(g.stage.get_node("Backdrop/Quay_Hangar").mesh!=null and g.stage.get_node("Backdrop/Quay_Sheds").mesh!=null,"hangar and sheds")
	g.sfx.cue("jab")
	g.sfx.cue("charge")
	g.sfx.rank_up(7)
	check(g.sfx.takes.get("jab")==1 and g.sfx.front.has(g.sfx.Lane.CUE),"strike and charge use separate mixer lanes")
	check(not g.special_input(2) and not g.special_input(3),"healthy targets cannot be executed")
	check(g.special_input(1),"ground shock ready immediately")
	check(not g.special_input(1) and not g.special_input(3),"no duplicate or overlapping specials")
	await step(12)
	check(g.contacts==0 and g.life == g.MAX_LIFE,"windup before the blow")
	var panel=g.eyes.salvo
	check(g.eyes.mode==0 and panel.views.size()==3,"full screen panels reserved for the final eight")
	for i in 3:
		check(panel.lenses[i].cull_mask==2 and panel.views[i].render_target_update_mode==SubViewport.UPDATE_DISABLED and not panel.strips[i].visible,"hero camera %d idle"%i)
	var marker:int=g.special.clock
	g.menu(true,true)
	var before:float=g.special.cooldown
	await step(6)
	check(before==g.special.cooldown,"pause freezes cooldown")
	check(g.special.clock==marker and g.eyes.mode==0,"paused at the same windup marker")
	g.menu(false)
	await step(19)
	check(g.contacts==0 and g.special.clock<23,"comic windup tracks pose, no early contact")
	await step(14)
	check(g.eyes.mode==0 and not g.eyes.visible,"full frame clears at shock impact")
	for camera in panel.views:
		check(camera.render_target_update_mode==SubViewport.UPDATE_DISABLED,"release auxiliary view after impact")
	check(g.special.victims==3 and g.chain==3 and g.contacts==1,"one shock, three targets at training spawn")
	check(g.foes[3].hp==18. and g.foes[6].hp==18.,"target outside radius untouched")
	check(g.sfx.voices.all(func(v):return not v.playing or v.volume_db<=linear_to_db(.83)+.001),"shock respects mixer headroom")
	await step(30)
	check(not g.special_input(1) and g.special.cooldown>6.,"cooldown blocks replay")
	var enemy=g.foes[0]
	check(not g.shock.active and g.cue=="" and g.tempo==1., "shock has no automatic follow-through")
	check(enemy.execution>0. and enemy.execution<1. and not g.special_input(2),"AOE fills part of the gauge, never spends it")
	check(g.foes[1].execution==enemy.execution and g.foes[3].execution==0.,"only affected targets gain posture")
	await restart()
	g.foes[0].hp=4.*g.normal_damage_scale
	g.direct("J")
	await step(41)
	var victim=g.foes[0]
	check(victim.stagger>0 and victim.hp<=victim.max_hp*.4,"heavy reaches the old threshold")
	check(not g.special_input(3) and not g.shock.active,"even low HP and stagger together no longer enable execution")
	victim.execution=1.
	g.locked=g.foes[1]
	check(not g.special_input(2),"locked monster cannot borrow a different victim's gauge")
	g.locked=victim
	victim.position=g.player.position+Vector3.FORWARD*4.4
	check(not g.special_input(3) and victim.execution==1.,"out of reach preserves a full gauge")
	victim.position=g.player.position+Vector3.FORWARD*1.26
	victim.air=.45
	check(not g.special_input(3) and victim.execution==1.,"no aerial target theft")
	victim.air=0.
	check(g.special_input(3) and g.shock.target==victim and victim.execution==0.,"spend only at valid commit")
	await restart()
	g.route=1
	g.reset_round(false)
	g.spawn_enemy(g.player.position+Vector3.FORWARD*1.2,true)
	victim=g.elite
	g.locked=victim
	await step(5)
	check(victim.champion and victim.rig.scene_file_path=="res://monster/goldpear.tscn","test real boss gauge")
	for i in 5:victim.take(1.,1,"Jab",Vector3.FORWARD)
	check(victim.execution<1. and not g.special_input(3),"elite withstands five jabs")
	victim.take(1.,1,"Jab",Vector3.FORWARD)
	check(victim.execution==1. and victim.hp>victim.max_hp*.5 and g.special_input(2),"elite sixth jab earns an execution independently of HP")
	await restart()
	victim=g.foes[0]
	victim.take(1.,1,"Jab",Vector3.FORWARD)
	victim.take(1.,2,"Hook",Vector3.FORWARD)
	check(victim.execution==1. and not g.shock.active,"full meter never forces execution")
	victim.take(victim.hp,4,"Crush",Vector3.FORWARD)
	check(victim.down and victim.execution==0.,"ordinary KO clears the bar")
	await step(197)
	check(not victim.down and victim.hp==victim.max_hp and victim.execution==0.,"recovered enemy resets without stale meter")
	await restart()
	check(not g.special.kind and not g.special.cooldown and not g.eyes.visible,"restart clears all special state")
	g.command("jump")
	check(not g.special_input(1),"reject airborne shock")
	await restart()
	g.foes[0].position=g.player.position+Vector3.BACK*3.
	g.foes[1].position=g.player.position+Vector3.LEFT*8.35
	g.foes[2].position=g.player.position+Vector3.RIGHT*8.75
	g.special_input(1)
	await step(45)
	check(g.foes[0].hp<18. and g.foes[1].hp<18. and g.foes[2].hp==18.,"360 degree reach and 8.5 metre boundary")
	await step(442)
	check(g.special_input(1),"shock recharged after eight seconds")
	await boss_combo()
	print("SPECIAL_TEST SUMMARY ",count," cases, ",fails," failed")
	await preload("res://qa/release_fight.gd").finish(g)
	quit(1 if fails else 0)
