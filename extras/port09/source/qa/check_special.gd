extends SceneTree
var g
var count:=0
var fails:=0

func _initialize():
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

func run():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	g.skip_intro()
	# Isolate manual attacks and command routes. Direct finisher controls are exercised by check_shockchain.
	await restart()
	check(g.stage.get_node("Backdrop/Sluice").mesh!=null,"Port 09 sluice")
	check(g.stage.get_node("CanalRow").get_script().resource_path=="res://stages/backstreet.gd","port street loaded")
	check(g.stage.get_node("Backdrop/Quay_Hangar").mesh!=null and g.stage.get_node("Backdrop/Quay_Sheds").mesh!=null,"hangar and sheds")
	check(g.sfx.enabled and not g.sfx.legacy_cues,"combat samples on, old score sounds off")
	for group in g.sfx.CLIPS:
		for i in g.sfx.CLIPS[group]:
			var tag=group+"_"+str(i)
			var wave=g.sfx.bank[tag]
			check(wave is AudioStreamWAV and wave.get_length()>.10 and wave.get_length()<1.,"combat clip "+tag)
	check(not g.sfx.bank.keys().any(func(tag):return tag.begins_with("ST_") or tag.begins_with("Foe_")),"no character voice loaded")
	g.sfx.impact(4,false)
	check(g.sfx.slot==1 and g.sfx.cooldown.keys()==["Hit"],"heavy attack plays impact only")
	g.sfx.impact(4,false)
	check(g.sfx.slot==1,"one crowd impact cannot stack sounds")
	g.sfx.split_shell()
	check(g.sfx.slot==2 and g.sfx.cooldown.has("Shell"),"delayed fracture has its own channel")
	g.sfx.advance(.25)
	g.sfx.block()
	check(g.sfx.slot==3 and g.sfx.voices[2].stream.resource_path.contains("/Hit_"),"block uses a non-vocal impact")
	g.sfx.advance(.25)
	g.sfx.impact(6,true)
	check(g.sfx.slot==4 and g.sfx.voices[3].stream==g.sfx.bank["Hit_4"],"finisher plays only its impact")
	g.sfx.reset_combat()
	g.sfx.enabled=false
	g.sfx.cue("jab")
	g.sfx.cue("charge")
	g.sfx.rank_up(7)
	check(not g.sfx.enabled and g.sfx.slot==4 and not g.sfx.rank_voice.playing,"mute strikes, rank and cues")
	check(not g.special_input(4) and not g.special_input(5),"healthy targets cannot be executed")
	check(not g.special_input(1),"old shock skill is unavailable")
	var protected=g.foes[0]
	var hp:float=protected.hp
	g.deal(protected,200.,4,"Crush",Vector3.FORWARD,protected.aim(),true)
	check(protected.hp==hp and not protected.finishes,"no seal loss outside a direct finisher")
	await restart()
	g.foes[0].hp=g.foes[0].max_hp*.36
	g.direct("J")
	await step(41)
	var victim=g.foes[0]
	check(victim.stagger>0 and victim.hp<=victim.max_hp*.4,"heavy reaches the old threshold")
	check(not g.special_input(4) and not g.special_input(5) and not g.shock.active,"even low HP and stagger together no longer enable execution")
	victim.take(victim.hp,1,"Jab",Vector3.FORWARD)
	var key:String=victim.break_key
	var request:int=g.special.KICK
	g.locked=g.foes[1]
	check(not g.special_input(request),"locked monster cannot borrow a different victim's key")
	g.locked=victim
	victim.position=g.player.position+Vector3.FORWARD*4.4
	check(not g.special_input(request) and victim.break_key==key,"out of reach preserves the same break")
	victim.position=g.player.position+Vector3.FORWARD*1.26
	check(g.special_input(request) and victim.break_key==key and not victim.finishes,"a valid break reserves its key until contact")
	await restart()
	victim=g.foes[0]
	victim.promote()
	for i in 8:victim.take(1.,1,"Jab",Vector3.FORWARD)
	check(victim.hp==victim.max_hp-8. and victim.break_key.is_empty() and not g.special_input(4),"elite ignores old eight-hit trigger")
	victim.take(victim.hp-.001,1,"Jab",Vector3.FORWARD)
	check(victim.hp>0. and victim.break_key.is_empty(),"a sliver of HP still needs a hit")
	victim.take(2.,1,"Jab",Vector3.FORWARD)
	key=victim.break_key
	check(not victim.down and victim.finishes==0 and victim.hp==0. and key=="CORE","ordinary overkill draws a key but retains both pips")
	victim.take(1.,1,"Jab",Vector3.FORWARD)
	check(victim.break_key==key and not victim.finishes,"ordinary hits cannot reroll or skip")
	victim.take(0.,4,"Crush",Vector3.FORWARD,true)
	check(not victim.down and victim.finishes==1 and victim.hp==victim.max_hp and victim.display_hp==victim.max_hp and victim.break_key.is_empty(),"first finisher restores health")
	victim.take(100.,4,"Crush",Vector3.FORWARD,true)
	check(victim.hp==victim.max_hp and victim.finishes==1,"repeated finisher is rejected")
	victim.hp=.1
	g.slam.start(victim)
	await step(100)
	check(g.slam.impacted and not victim.down and victim.finishes==1 and victim.hp==0. and g.kills==0 and not victim.break_key.is_empty(),"arena slam cannot defeat a wounded elite")
	victim.take(0.,4,"Crush",Vector3.FORWARD,true)
	check(victim.down and victim.hp==0. and victim.finishes==2 and victim.break_key.is_empty(),"second break clears health and pips")
	victim.take(victim.max_hp,4,"Crush",Vector3.FORWARD,true)
	check(victim.finishes==2,"a defeated victim ignores repeat finishers")
	await step(197)
	check(not victim.down and victim.hp==victim.max_hp and victim.finishes==0 and victim.break_key.is_empty(),"recovered enemy resets without stale keys")
	await restart()
	g.command("jump")
	check(not g.special_input(1),"reject airborne shock")
	await restart()
	print("SPECIAL_TEST SUMMARY ",count," cases, ",fails," failed")
	quit(1 if fails else 0)
