extends RefCounted
## Both rigs share one grip point. The player drives the wrist trajectory,
## then the opponent's pose is translated so the ankle stays between the palms.
var hero
var enemy
var sk:Skeleton3D
var victim:Skeleton3D
var guard:Array[Transform3D]=[]
var fallen:Array[Transform3D]=[]
var initial:Array[Transform3D]=[]
var soles:Array[Transform3D]=[]
var original:Transform3D
var start_foot:Vector3
var start_rotation:Basis
var start_line:Vector3
var letting_go:=false
var release_pose:Transform3D
var size:float
var facing:Basis
var grip:Vector3
var floor_y:float
var contact:Vector3
var attached:=false
var fall_time:=.21

func capture(g,bot):
	hero=g.hero
	enemy=bot
	hero.set_music_motion("",2.,0.,0,false)
	g.pose("Guard",0.,1.,true)
	hero.player.seek(0.,true)
	hero.player.active=false
	sk=hero.skeleton
	for i in sk.get_bone_count():guard.append(sk.get_bone_pose(i))
	for name in ["foot_l","foot_r"]:
		soles.append(sk.get_bone_global_pose(sk.find_bone(name)))
	var rig=enemy.rig
	victim=rig.skeleton
	# The frog is still upright at the humanoid landing key. Sample its
	# settled pose after the belly bounce while the ankle is constrained.
	fall_time=.65 if rig is PearRig else .21
	original=rig.transform
	original.origin.y=0.
	size=original.basis.get_scale().x
	start_foot=rig.point("foot_r")
	start_line=start_foot.direction_to(rig.point("head"))
	start_rotation=rig.global_basis.orthonormalized()
	floor_y=g.player.global_position.y
	for i in victim.get_bone_count():initial.append(victim.get_bone_pose(i))
	enemy.animate("AirKO",0.,1.,true)
	rig.player.seek(fall_time,true)
	rig.player.active=false
	for i in victim.get_bone_count():
		fallen.append(victim.get_bone_pose(i))
		victim.set_bone_pose(i,initial[i])
	attached=true

const PearRig=preload("res://monster/goldpear.gd")

func _joint(bone:StringName)->int:
	if enemy.rig is PearRig:bone=PearRig.ANCHORS.get(bone,bone)
	return victim.find_bone(bone)

func _turn(s:Skeleton3D,bone:StringName,rotation:Basis):
	var id:=_joint(bone) if s==victim else s.find_bone(bone)
	var pose:=s.get_bone_global_pose(id)
	pose.basis=rotation*pose.basis
	s.set_bone_global_pose(id,pose)

func _foot(side:float):
	var suffix:="_r" if side>0. else "_l"
	var thigh:=sk.find_bone("thigh"+suffix)
	var calf:=sk.find_bone("calf"+suffix)
	var foot:=sk.find_bone("foot"+suffix)
	var sole:=soles[int(side>0.)]
	sole.origin.x+=side*.075
	var hip:=sk.get_bone_global_pose(thigh).origin
	var pole:=Vector3(side*.53,0.,-1.)
	var knee:Vector3=hero._bend_joint(hip,sole.origin,pole,.4575,.417)
	hero._limb(thigh,calf,foot,knee,sole.origin,Vector3.LEFT)
	sk.set_bone_global_pose(foot,sole)

func _hand(side:float,anchor:Vector3,lift:float):
	var suffix:="_r" if side>0. else "_l"
	var arm:=sk.find_bone("upperarm"+suffix)
	var elbow:=sk.find_bone("lowerarm"+suffix)
	var wrist:=sk.find_bone("hand"+suffix)
	var shoulder:=sk.get_bone_global_pose(arm).origin
	var goal:=anchor+Vector3(side*.082,side*.025,.015)
	var to:=shoulder+(goal-shoulder).limit_length(.527)
	var pole:=Vector3(side,-.65,.12+lift*.37)
	var mid:Vector3=hero._bend_joint(shoulder,to,pole,.271,.261)
	hero._limb(arm,elbow,wrist,mid,to,Vector3(.81,.58*side,.09*side).normalized())

func _body(lean:float,lift:float,weight:float,shock:float):
	for i in guard.size():sk.set_bone_pose(i,guard[i])
	var hip:=sk.find_bone("pelvis")
	var root:=sk.get_bone_pose_position(hip)
	root+=Vector3(.118*lean,-.285+.293*lift-.056*shock,-.04+.076*lift)
	sk.set_bone_pose_position(hip,root)
	_turn(sk,"pelvis",Basis(Vector3.UP,-.32*lean))
	var bend:=Basis(Vector3.BACK,-.51*lean)*Basis(Vector3.RIGHT,-.79+.88*lift-.16*shock)
	_turn(sk,"spine_01",bend)
	_turn(sk,"spine_03",Basis(Vector3.UP,-.46*lean))
	_turn(sk,"head",Basis(Vector3.RIGHT,.28-.42*lift)*Basis(Vector3.BACK,.18*lean))
	for side in [-1.,1.]:_foot(side)
	var shoulders:=sk.get_bone_global_pose(sk.find_bone("upperarm_l")).origin.lerp(sk.get_bone_global_pose(sk.find_bone("upperarm_r")).origin,.5)
	var hands:=shoulders+Vector3(.192*lean,-.335+.749*lift,-.232-.046*lift)
	for side in [-1.,1.]:_hand(side,hands,lift)
	if weight<1.:
		for i in guard.size():
			sk.set_bone_pose(i,guard[i].interpolate_with(sk.get_bone_pose(i),weight))
	grip=hero.point("hand_r").lerp(hero.point("hand_l"),.5)

func pose(side:float,t:float,first:bool,catch_weight:float,shock:float,release:float):
	var lift:=sin(PI*t)
	var tilt:float=lerpf(-side,side,smoothstep(.09,.89,t))
	if first:
		tilt=lerpf(-.23*side,tilt,smoothstep(.04,.51,t))
	_body(tilt,lift,catch_weight*(1.-release),shock)
	var blend:=smoothstep(.0,.67,t) if first else 1.
	for i in fallen.size():
		victim.set_bone_pose(i,initial[i].interpolate_with(fallen[i],blend) if blend<1. else fallen[i])
	# The free leg and forearms trail the hip on the climb, then fold on contact.
	var drag:=sin(TAU*t)
	var swing:=lift*blend
	_turn(victim,"thigh_l",Basis(Vector3.RIGHT,.66*swing-.24*shock))
	_turn(victim,"calf_l",Basis(Vector3.RIGHT,-.86*swing+.28*shock))
	_turn(victim,"spine_01",Basis(Vector3.RIGHT,-.32*drag*blend-.095*shock))
	_turn(victim,"head",Basis(Vector3.RIGHT,.34*drag*blend-.18*shock))
	for suffix in ["_l","_r"]:
		var sign_x:float=1. if suffix=="_r" else -1.
		_turn(victim,"upperarm"+suffix,Basis(Vector3.UP,sign_x*(-.93*swing+.12*shock))*Basis(Vector3.RIGHT,.38*swing))
		_turn(victim,"lowerarm"+suffix,Basis(Vector3.RIGHT,.52*drag*blend+.18*shock))
	var anchor:=start_foot.lerp(grip,smoothstep(.68,1.,catch_weight)) if first else grip
	var drop_angle:=atan2(maxf(0.,anchor.y-floor_y-.075),1.23*size)
	if enemy.rig is PearRig:
		var foot:=victim.get_bone_global_pose(_joint("foot_r")).origin
		drop_angle=atan2(anchor.y-floor_y-foot.y*size,.74*size)
	var roll:=lerpf(-side,side,t)
	var angle:=roll*(PI*.5+drop_angle*(1.-release))
	var axis:=Vector3(sin(angle),cos(angle),-.24*lift).normalized()
	var up:=Vector3(cos(angle),-sin(angle),0.)*(-roll)
	up=(up+Vector3.FORWARD*lift).slide(axis).normalized()
	var basis:=facing*Basis(up.cross(axis).normalized(),up,axis)
	if first and t<.5:
		basis=start_rotation.slerp(basis,smoothstep(0.,.5,t))
	var ankle:=victim.get_bone_global_pose(_joint("foot_r")).origin
	# The pull unbalances the victim before the leg travels overhead.
	if first and t<.63:
		var line:=basis*ankle.direction_to(victim.get_bone_global_pose(victim.find_bone("head")).origin)
		var lean:=facing*Vector3(-side*.82,.21,-.56).normalized()
		var tip:=start_line.slerp(lean,smoothstep(.68,1.35,catch_weight+2.35*t))
		var path:=tip.slerp(line,smoothstep(.19,.63,t))
		basis=Basis(Quaternion(line,path))*basis
	var base:=anchor-basis*(ankle*size)
	var rig=enemy.rig
	if release>0.:
		# The ankle drops independently of ST's hands as he stands up.
		if not letting_go:
			release_pose=rig.global_transform
			letting_go=true
		var flat:=facing*Basis(Vector3.UP,side*PI*.5)
		basis=release_pose.basis.orthonormalized().slerp(flat,release)
		base=release_pose.origin
		base.y=lerpf(base.y,floor_y,release)
	var world:=Transform3D(basis.scaled(Vector3.ONE*size),base)
	# The body node stays on the deck. Only the bound skeleton swings.
	enemy.global_position=Vector3(base.x,floor_y,base.z)
	rig.global_transform=world
	contact=rig.point("spine_03")
	contact.y=floor_y+.12

func restore(grounded:bool):
	if not attached:return
	attached=false
	if is_instance_valid(hero):
		hero.player.active=true
		hero.player.seek(0.,true)
	if is_instance_valid(enemy) and is_instance_valid(enemy.rig):
		var rig=enemy.rig
		if grounded:
			var axis:Vector3=rig.global_basis.z
			enemy.rotation.y=atan2(axis.x,axis.z)
		rig.transform=original
		rig.player.active=true
		enemy.bound=false
		enemy.air=0.
		enemy.slam=false
		enemy.vy=0.
		enemy.advect=Vector3.ZERO
		if grounded:
			enemy.knock_flat()
			rig.player.seek(fall_time,true)
		elif not enemy.down:enemy.animate("Idle",.06,1.,true)
