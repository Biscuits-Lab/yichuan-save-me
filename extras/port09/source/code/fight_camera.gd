extends RefCounted
## Keep the lens out of geometry. Smooth angles and radius independently
## around the player so a reversal never cuts through the player's body.
var sweep:=PhysicsShapeQueryParameters3D.new()
var arm:=Vector3.ZERO
var aim:=Vector3.ZERO
var aperture:=51.
var bank:=0.
var lift:=0.
var reach:=0.
var follow:=0.
var passes:Array[ShaderMaterial]=[]

func setup(stage:Node):
	var ball:=SphereShape3D.new()
	ball.radius=.235
	sweep.shape=ball
	sweep.margin=.018
	sweep.collision_mask=1
	# The harbour is batched. Change only the portions on the two sightlines.
	var copies:={}
	for group in [stage.get_node("Backdrop"),stage.get_node("CanalRow")]:
		for obj in group.get_children():
			if not obj is MeshInstance3D or obj.name in ["Dial","Canal"]:continue
			var mat:ShaderMaterial=obj.material_override
			if not mat:continue
			if not copies.has(mat):
				var local:ShaderMaterial=mat.duplicate()
				local.set_shader_parameter("clear_view",true)
				passes.append(local)
				copies[mat]=local
			obj.material_override=copies[mat]

func _cast(space:PhysicsDirectSpaceState3D,point:Vector3,offset:Vector3)->float:
	sweep.transform=Transform3D(Basis.IDENTITY,point)
	sweep.motion=offset
	var fraction:=space.cast_motion(sweep)[0]
	return fraction if fraction>=1. else maxf(.0,fraction-.025/maxf(.1,offset.length()))

func _clearance(space:PhysicsDirectSpaceState3D,pivot:Vector3,want:Vector3,dt:float,cut:bool)->Vector3:
	var limit:=_cast(space,pivot,want)
	var raise:=0.
	var length:=want.length()
	var horizontal:=Vector3(want.x,0.,want.z)
	if limit<.89 and horizontal.length()>.04:
		# At walls, tilt up before shortening. Preserve left/right orientation.
		var angle:=atan2(want.y,horizontal.length())
		var direction:=horizontal.normalized()
		var best:=limit
		for extra in [.35,.68,.98,1.26,1.47]:
			var angle2:=minf(1.49,angle+extra)
			var v:Vector3=(direction*cos(angle2)+Vector3.UP*sin(angle2))*length
			var distance:=_cast(space,pivot,v)
			if distance>best+.04:
				raise=angle2-angle
				best=distance
			if best>.94:break
	lift=raise if cut else move_toward(lift,raise,dt*(7.8 if raise>lift else 2.4))
	if lift>.001 and horizontal.length()>.04:
		var elevation:=minf(1.49,atan2(want.y,horizontal.length())+lift)
		want=length*(horizontal.normalized()*cos(elevation)+Vector3.UP*sin(elevation))
		limit=_cast(space,pivot,want)
	var available:=maxf(.13,limit*length)
	reach=available if cut or available<reach else move_toward(reach,available,dt*10.5)
	return want.normalized()*reach

func frame(g,pivot:Vector3,to:Vector3,sight:Vector3,wide:float,roll:float,dt:float,cut:bool,flight:bool):
	var offset:=to-pivot
	var look:=sight-pivot
	var directed:bool=g.shock.active or g.tech_kind or flight
	if directed:follow=.34
	else:follow=maxf(0.,follow-dt)
	if cut or arm.length()<.05 or follow<=0.:
		arm=offset
		aim=look
		bank=roll
		aperture=wide
	else:
		var chase:bool=g.shock.chasing or g.shock.beat==10 or g.shock.retry_beat>0
		var gain:=1.-exp(-dt*(14. if chase else 21.))
		var angle:=atan2(arm.x,arm.z)
		var desired:=atan2(offset.x,offset.z)
		var spin:=angle_difference(angle,desired)
		var speed:=4.5 if flight else (6.9 if chase else 8.3)
		angle+=clampf(spin*gain,-dt*speed,dt*speed)
		var elev:=lerpf(asin(clampf(arm.normalized().y,-1.,1.)),asin(clampf(offset.normalized().y,-1.,1.)),gain)
		arm=Vector3(sin(angle)*cos(elev),sin(elev),cos(angle)*cos(elev))*lerpf(arm.length(),offset.length(),gain)
		aim=aim.lerp(look,gain)
		aperture=lerpf(aperture,wide,gain)
		bank=lerpf(bank,roll,gain)
	var clear:=_clearance(g.get_world_3d().direct_space_state,pivot,arm,dt,cut)
	var safe_mix:=smoothstep(.46,1.35,lift)
	var at:=pivot+aim.lerp(Vector3.ZERO,safe_mix*.72)
	var lens:=pivot+clear
	var camera:Camera3D=g.cam
	camera.global_position=lens
	if lens.distance_squared_to(at)>.002:
		camera.look_at(at,Vector3.UP)
	camera.rotate_object_local(Vector3.FORWARD,bank)
	camera.fov=clampf(aperture+maxf(0.,arm.length()-reach)*5.+3.8*safe_mix,40.,78.)
	return lens

func show_fighters(g,lens:Vector3,hero:Vector3,other):
	var foe:Vector3=hero
	if is_instance_valid(other) and g.gap(other)<10.0:
		foe=other.aim(1.04)
	for mat in passes:
		mat.set_shader_parameter("fighter",hero)
		mat.set_shader_parameter("rival",foe)
	for bot in g.foes:
		if bot==other or bot==g.reactions.actor:
			bot.rig.silhouette(false)
			continue
		var chest:Vector3=bot.rig.point(&"belly") if bot.down and bot.champion else bot.aim(.54 if bot.down else 1.06)
		var w:=(.87 if bot.rig.ghosted else .73)*(1.33 if bot.champion else 1.)
		bot.rig.silhouette(_crosses(lens,hero,chest,w) or _crosses(lens,foe,chest,w))

func _crosses(lens:Vector3,at:Vector3,chest:Vector3,width:float)->bool:
	var ray:=at-lens
	var t:=ray.dot(chest-lens)/maxf(.01,ray.length_squared())
	if t<-.04 or t>.91:return false
	var delta:=lens+t*ray-chest
	return absf(delta.y)<1.26 and delta.x*delta.x+delta.z*delta.z<width*width
