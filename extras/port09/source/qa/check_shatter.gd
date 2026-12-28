extends SceneTree
## Exercise the real credit, fracture and recovery code. Damage is injected so
## these assertions don't depend on random prompts or player timing.
const BONES := [&"pelvis", &"spine_01", &"spine_03", &"head",
	&"upperarm_l", &"lowerarm_l", &"hand_l", &"upperarm_r", &"lowerarm_r", &"hand_r",
	&"thigh_l", &"calf_l", &"foot_l", &"thigh_r", &"calf_r", &"foot_r"]
var g
var effect
var checks:=0
var failed:=0

func _initialize():
	if DisplayServer.get_name()!="headless" or not OS.get_cmdline_user_args().has("--verify"):
		push_error("Run check_shatter.gd with --headless --fixed-fps 60 and -- --verify")
		quit(2)
		return
	run.call_deferred()

func step(n:=1):
	for i in n:await physics_frame

func check(ok:bool,label:String)->bool:
	checks+=1
	if not ok:failed+=1
	print("SHATTER_TEST ","OK   " if ok else "FAIL ",label)
	return ok

func empty()->bool:
	return effect.pending.is_empty() and effect.debris.is_empty() and effect.get_child_count()==0

func hit(bot,finisher:bool,rising:=false):
	var direction:Vector3=(bot.position-g.player.position).normalized()
	bot.take(bot.max_hp*20.,6 if rising else 4,"Crush",direction,finisher)
	if rising and bot.down:bot.launch_ko(direction)
	g.credit(bot)

func check_parts(bot):
	var parts:={}
	var totals:=[0,0,0]
	var cap_count:=0
	var all_visible:=true
	var all_aligned:=true
	var scale:float=1.16 if bot.champion else 1.
	for piece in effect.debris:
		var view:MeshInstance3D=piece.view
		var mesh:=view.mesh as ArrayMesh
		var bone:=StringName(mesh.resource_name)
		check(bone in BONES and bone not in parts and mesh==effect.PARTS.get(bone),"unique rig part "+bone)
		parts[bone]=view
		all_visible=all_visible and view.is_visible_in_tree() and view.get_parent()==effect
		all_aligned=all_aligned and view.global_transform.is_finite() and absf(view.global_basis.get_scale().x-scale)<.001
		all_aligned=all_aligned and (view.global_transform*piece.pivot).distance_to(piece.center)<.001
		var names:=[]
		for slot in mesh.get_surface_count():
			var channel:=mesh.surface_get_name(slot)
			names.append(channel)
			var mat:=view.get_active_material(slot)
			if channel=="cut":
				var cap:=mat as StandardMaterial3D
				check(cap!=null and cap.cull_mode==BaseMaterial3D.CULL_DISABLED and cap.vertex_color_use_as_albedo,"inset shell "+bone)
				cap_count+=1
			else:
				var i:=int(channel)
				check(mat!=null and mat==bot.rig.body.get_surface_override_material(i),"surface retains live pigment "+bone+"/"+channel)
				totals[i]+=int(mesh.surface_get_array_index_len(slot)/3.)
		check(names==(["0","1","2","cut"] if bone==&"head" else ["0","cut"]),"named slots "+bone)
	check(all_visible and all_aligned and parts.size()==16,"every piece uses a finite world transform, proper pivot and character scale")
	check(cap_count==16 and totals==[93598,43886,3568],"all body, mask and eye triangles survive the split")

func training_case(rising:bool):
	g.route=0
	g.reset_round(false)
	await step(5)
	var bot=g.foes[0]
	if rising:bot.promote()
	var label:="promoted launch" if rising else "ground"
	hit(bot,false)
	check(not bot.down and not bot.credited and bot.finishes==0 and is_equal_approx(bot.hp,.05) and empty(),"ordinary overkill cannot detach a limb")
	hit(bot,true)
	await step(22)
	check(not bot.down and bot.hp==bot.max_hp and bot.finishes==1 and not bot.credited,"first seal restores health "+label)
	check(empty() and bot.rig.body.visible and g.kills==0,"first seal keeps the whole body "+label)
	hit(bot,false)
	check(empty() and not bot.down and not bot.credited and bot.finishes==1,"ordinary damage cannot bypass the second seal")
	hit(bot,true,rising)
	g.credit(bot)
	g.credit(bot)
	if not check(bot.down and bot.credited and bot.finishes==2 and g.kills==1 and effect.pending.size()==1,"one lethal event despite duplicate credit "+label):return
	check(effect.pending[0].rising==rising and bot.rig.body.visible and effect.debris.is_empty(),"impact pose remains visible during delay")
	var delay:float=effect.pending[0].delay
	g.menu(true)
	await step(31)
	check(effect.pending.size()==1 and effect.pending[0].delay==delay and effect.debris.is_empty(),"pause freezes scheduled fracture")
	g.menu(false)
	await step(10)
	check(effect.debris.is_empty() and bot.rig.body.visible,"original rig stays until impact delay")
	for frame in 14:
		if not effect.debris.is_empty():break
		await step()
	if not check(effect.debris.size()==16 and effect.get_child_count()==16 and effect.pending.is_empty() and not bot.rig.body.visible,label+" body replaced by 16 fragments"):return
	check_parts(bot)
	var first=effect.debris[0]
	var saved:Transform3D=first.view.global_transform
	var age:float=first.age
	g.menu(true)
	await step(40)
	check(first.age==age and first.view.global_transform==saved,"pause freezes detached bodies")
	g.menu(false)
	g.credit(bot)
	await step(22)
	check(g.kills==1 and effect.pending.is_empty() and effect.debris.size()==16 and first.age>age and first.view.global_transform!=saved,"motion resumes without a second split")
	await step(78)
	check(empty() and bot.down and not bot.rig.body.visible,"all fragment nodes expire before respawn")
	await step(160)
	check(not bot.down and bot.finishes==0 and not bot.credited and bot.hp==bot.max_hp and bot.rig.body.is_visible_in_tree(),"training recovery restores a living mesh and seal state")
	hit(bot,false)
	hit(bot,true)
	hit(bot,false)
	hit(bot,true)
	check(g.kills==2 and effect.pending.size()==1,"a revived enemy can fracture once more")
	if rising:await step(19)
	check(effect.debris.size()==(16 if rising else 0),"reset fixture covers queued and active debris")
	g.reset_round(false)
	await step(26)
	check(g.kills==0 and empty() and g.foes.all(func(f):return f.rig.body.visible and not f.credited),"restart discards every pending event and visible fragment")

func frog_case():
	g.route=1
	g.reset_round(false)
	g.circuit.spawn_wave()
	g.circuit.spawn_wave()
	if not check(await preload("res://qa/release_fight.gd").await_entrance(g),"third-wave boss completes emergence"):return
	while g.intro_left>0.:await step()
	var bot=g.elite
	if not check(bot==g.foes[9] and bot.rig.scene_file_path=="res://monster/goldpear.tscn" and bot.hp==48.,"real Milk Frog King rig"):return
	hit(bot,false)
	hit(bot,true)
	check(bot.hp==48. and bot.finishes==1 and not bot.down and empty(),"first boss bar restores without human fragments")
	hit(bot,false)
	hit(bot,true,true)
	g.credit(bot)
	check(bot.down and bot.credited and bot.finishes==2 and g.kills==1 and empty(),"duplicate boss credit produces one KO and no fracture")
	await step(31)
	check(empty() and bot.rig.body.is_visible_in_tree() and bot.rig.global_transform.is_finite(),"airborne boss keeps its own mesh through the normal fracture delay")
	await step(170)
	check(empty() and not bot.rig.visible,"ordinary KO fade hides the intact boss")

func run():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	effect=g.shatter
	await training_case(false)
	await training_case(true)
	await frog_case()
	# Victory stops regular foe simulation. The final kill must still finish.
	g.reset_round(true)
	await step(5)
	g.kills=6
	var last=g.foes[0]
	hit(last,false)
	hit(last,true)
	hit(last,false)
	hit(last,true)
	check(g.end==1 and g.kills==7,"last opponent ends the challenge")
	await step(20)
	check(effect.debris.size()==16 and not last.rig.body.visible,"victory does not cancel the last fracture")
	await step(95)
	check(empty(),"victory cleans up all fragment nodes")
	print("SHATTER_TEST SUMMARY ",checks," cases, ",failed," failed")
	quit(1 if failed else 0)
