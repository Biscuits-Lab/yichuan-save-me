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
	# Isolate manual attacks and command routes. Automatic entry is exercised by check_shockchain.
	g.auto_music=false
	g.auto_burst=false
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
	g.needs_break=true
	check(not g.combo_special(2) and not g.combo_special(3),"healthy targets cannot bypass a required break")
	check(not g.combo_special(1) and not g.contacts and g.history.is_empty(),"removed skill cannot be activated")
	var panel=g.eyes.salvo
	check(g.eyes.mode==0 and panel.views.size()==3,"full screen panels reserved for the final eight")
	for i in 3:
		check(panel.lenses[i].cull_mask==2 and panel.views[i].render_target_update_mode==SubViewport.UPDATE_DISABLED and not panel.strips[i].visible,"hero camera %d idle"%i)
	g.sfx.enabled=true
	await restart()
	g.needs_break=true
	g.foes[0].hp=4.*g.normal_damage_scale
	g.direct("J")
	await step(41)
	var victim=g.foes[0]
	check(victim.stagger>0 and victim.hp<=victim.max_hp*.4,"heavy reaches the old threshold")
	check(not g.combo_special(3) and not g.shock.active,"even low HP and stagger together no longer enable execution")
	victim.execution=1.
	g.locked=g.foes[1]
	g.locked.position=g.player.position+Vector3.RIGHT*1.7
	check(not g.combo_special(2),"locked monster cannot borrow a different victim's gauge")
	g.locked=victim
	victim.position=g.player.position+Vector3.FORWARD*4.4
	check(not g.combo_special(3) and victim.execution==1.,"out of reach preserves a full gauge")
	victim.position=g.player.position+Vector3.FORWARD*1.26
	victim.air=1.95
	check(not g.combo_special(3) and victim.execution==1.,"no aerial target theft")
	victim.air=0.
	check(g.combo_special(3) and g.shock.target==victim and victim.execution==0.,"spend only at valid commit")
	await restart()
	victim=g.foes[0]
	victim.promote()
	g.needs_break=true
	for i in 5:victim.take(1.,1,"Jab",Vector3.FORWARD)
	check(victim.execution<1. and not g.combo_special(3),"elite withstands five jabs")
	victim.take(1.,1,"Jab",Vector3.FORWARD)
	check(victim.execution==1. and victim.hp>victim.max_hp*.5 and g.combo_special(2),"elite sixth jab earns an execution independently of HP")
	await restart()
	victim=g.foes[0]
	victim.take(1.,1,"Jab",Vector3.FORWARD)
	victim.take(1.,2,"Hook",Vector3.FORWARD)
	check(victim.execution==1. and not g.shock.active,"full meter never forces execution")
	victim.take(victim.hp,4,"Crush",Vector3.FORWARD)
	check(not victim.down and victim.finishes==0 and is_equal_approx(victim.hp,.05) and victim.execution==1.,"ordinary damage cannot spend a seal")
	victim.take(victim.hp,4,"Crush",Vector3.FORWARD,true)
	check(not victim.down and victim.finishes==1 and victim.hp==victim.max_hp and victim.display_hp==victim.max_hp and victim.execution==0.,"first finisher restores a fresh bar and clears posture")
	victim.take(10.*victim.max_hp,4,"Crush",Vector3.FORWARD)
	check(not victim.down and victim.finishes==1 and is_equal_approx(victim.hp,.05),"excess ordinary damage cannot consume the second bar")
	victim.take(victim.hp,4,"Crush",Vector3.FORWARD,true)
	check(victim.down and victim.hp==0. and victim.finishes==2 and victim.execution==0.,"second finisher clears health and posture")
	victim.take(victim.max_hp,4,"Crush",Vector3.FORWARD,true)
	check(victim.finishes==2,"a defeated victim ignores repeat finishers")
	await step(197)
	check(not victim.down and victim.hp==victim.max_hp and victim.finishes==0 and victim.execution==0.,"recovered enemy resets without stale meter")
	await restart()
	check(not g.special.resume_target and not g.flight.active and not g.eyes.visible,"restart clears all special state")
	victim=g.foes[0]
	victim.promote()
	victim.take(victim.max_hp,8,"Crush",Vector3.FORWARD,true)
	check(victim.finishes==1 and victim.hp==victim.max_hp and not victim.down,"elite also receives a fresh bar after one finisher")
	victim.hp=.1
	g.slam.start(victim)
	await step(100)
	check(g.slam.impacted and not victim.down and victim.finishes==1 and is_equal_approx(victim.hp,.05) and g.kills==0,"legacy slam applies ordinary damage even to a wounded elite")
	victim.take(victim.max_hp,8,"Crush",Vector3.FORWARD,true)
	check(victim.down and victim.finishes==2,"second finisher defeats an elite")
	await restart()
	g.auto_music=true
	g.auto_burst=true
	g.energy=100.
	g.menu(true)
	await step(15)
	check(not g.flight.active and g.energy==100.,"pause prevents automatic spend")
	g.menu(false)
	await step(4)
	check(g.flight.active and g.energy==0. and not g.flight.taps,"full energy automatically arms the four empty slots")
	await restart()
	g.needs_break=true
	g.energy=100.
	await step(10)
	check(not g.flight.active and g.energy==100.,"pending posture break cannot be bypassed by automatic burst")
	g.command("P")
	await step(15)
	g.command("P")
	await step(35)
	check(g.shock.active and not g.needs_break and not g.flight.active,"posture rebuild starts the requested phrase first")
	print("SPECIAL_TEST SUMMARY ",count," cases, ",fails," failed")
	quit(1 if fails else 0)
