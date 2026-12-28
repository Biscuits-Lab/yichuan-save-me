extends Node3D
## Only the second seal breaks the shell. Sample the actual impact pose, then
## simulate independent, non-colliding parts on wall time, including victory.
const PARTS:={
	&"calf_l":preload("res://monster/shards/calf_l.res"),
	&"calf_r":preload("res://monster/shards/calf_r.res"),
	&"foot_l":preload("res://monster/shards/foot_l.res"),
	&"foot_r":preload("res://monster/shards/foot_r.res"),
	&"hand_l":preload("res://monster/shards/hand_l.res"),
	&"hand_r":preload("res://monster/shards/hand_r.res"),
	&"head":preload("res://monster/shards/head.res"),
	&"lowerarm_l":preload("res://monster/shards/lowerarm_l.res"),
	&"lowerarm_r":preload("res://monster/shards/lowerarm_r.res"),
	&"pelvis":preload("res://monster/shards/pelvis.res"),
	&"spine_01":preload("res://monster/shards/spine_01.res"),
	&"spine_03":preload("res://monster/shards/spine_03.res"),
	&"thigh_l":preload("res://monster/shards/thigh_l.res"),
	&"thigh_r":preload("res://monster/shards/thigh_r.res"),
	&"upperarm_l":preload("res://monster/shards/upperarm_l.res"),
	&"upperarm_r":preload("res://monster/shards/upperarm_r.res"),
}
class Piece:
	var view:=MeshInstance3D.new()
	var owner_id:int
	var anchor:StringName
	var center:Vector3
	var pivot:Vector3
	var origin_basis:Basis
	var radius:float
	var ground:float
	var velocity:Vector3
	var spin:Vector3
	var age:=0.
	var ttl:float
	var bounced:=false

var pending:Array[Dictionary]=[]
var debris:Array[Piece]=[]

func clear():
	pending.clear()
	for piece in debris:piece.view.queue_free()
	debris.clear()

const PearRig=preload("res://monster/goldpear.gd")

func queue_ko(bot,away:Vector3):
	# The fragments are cut and skinned for Monster A. The frog keeps its KO pose.
	if bot.rig is PearRig:return
	var rising:bool=bot.vy>0. and not bot.slam
	pending.append({"bot":bot,"delay":.29 if rising else .19,"away":away,"rising":rising})

func fracture(bot,away:Vector3,rising:bool):
	var rig=bot.rig
	var skeleton:Skeleton3D=rig.skeleton
	var rng:=RandomNumberGenerator.new()
	rng.seed=bot.serial*157+bot.game.kills*37+int(rising)
	var core:Vector3=rig.point("spine_01")
	var side:=away.cross(Vector3.UP)
	rig.silhouette(false)
	for bone:StringName in PARTS:
		var id:=skeleton.find_bone(bone)
		var pose:=skeleton.global_transform*skeleton.get_bone_global_pose(id)
		var part:=Piece.new()
		part.owner_id=bot.get_instance_id()
		var node:=part.view
		node.layers=rig.body.layers
		part.anchor=bone
		node.mesh=PARTS[bone]
		for slot in node.mesh.get_surface_count():
			var channel:String=node.mesh.surface_get_name(slot)
			if channel!="cut":node.set_surface_override_material(slot,rig.body.get_surface_override_material(int(channel)))
		node.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
		node.global_transform=pose
		part.pivot=node.mesh.get_aabb().get_center()
		part.origin_basis=pose.basis
		part.center=pose*part.pivot
		part.radius=clampf(node.mesh.get_aabb().size.length()*.19,.045,.17)*rig.scale.x
		part.ground=bot.position.y
		var offset:=part.center-core
		var radial:=Vector3(offset.x,.0,offset.z).limit_length(.70)
		var wing:=1. if bone.ends_with("_r") else (-1. if bone.ends_with("_l") else rng.randf_range(-.55,.55))
		var toss:=rng.randf_range(1.85,4.15)+offset.y*1.1
		part.velocity=away*rng.randf_range(.6,3.1)+radial*3.15+side*wing*rng.randf_range(.55,2.15)
		part.velocity.y=toss if not rising else toss*.62+1.45
		if rising:part.velocity+=away*1.85
		part.spin=Vector3(rng.randf_range(-6.,6.),rng.randf_range(-5.,5.),rng.randf_range(-8.,8.))
		part.ttl=rng.randf_range(1.18,1.50)
		debris.append(part)
	rig.body.visible=false
	bot.game.sfx.split_shell()
	bot.game.fx.contact(core,true,1.)
	bot.game.sss_fx.flash(core,away,true)

func release_panel():
	for part in debris:
		part.view.layers=1

func advance(dt:float):
	for i in range(pending.size()-1,-1,-1):
		var event:=pending[i]
		event.delay-=dt
		var bot=event.bot
		if is_instance_valid(bot) and bot.down and bot.finishes==bot.SEALS:
			if event.delay>0.:continue
			fracture(bot,event.away,event.rising)
		pending.remove_at(i)
	for i in range(debris.size()-1,-1,-1):
		var part:=debris[i]
		part.age+=dt
		if part.age>=part.ttl:
			part.view.queue_free()
			debris.remove_at(i)
			continue
		part.velocity.y-=19.*dt
		part.center+=part.velocity*dt
		if part.center.y<=part.ground+part.radius and part.velocity.y<=0.:
			part.center.y=part.ground+part.radius
			part.velocity.y=0. if part.bounced else -part.velocity.y*.29
			part.velocity*=.73
			part.spin*=.58
			part.bounced=true
		var shrink:=maxf(.001,1.-smoothstep(part.ttl-.39,part.ttl,part.age))
		part.origin_basis=Basis.from_euler(part.spin*dt)*part.origin_basis
		var axes:=part.origin_basis.scaled(Vector3.ONE*shrink)
		part.view.global_transform=Transform3D(axes,part.center-axes*part.pivot)
