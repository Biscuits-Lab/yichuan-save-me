extends Node3D
const Pear=preload("res://code/pear_moves.gd")
## World-space accents. One transparent batch plus two reusable pose echoes.
const MINT := Color("66dfca")
const IVORY := Color("fff1cc")
const VERMILION := Color("ff532f")
const AMBER := Color("ffad5a")
const INK := Color("112635")
const BONES := ["hand_r", "hand_l", "ball_r", "ball_l"]
const CHIP_ANGLES := [-0.65,0.17,0.86,2.54]
const TRACE_LIFE := 0.098

var game
var _mesh := ImmediateMesh.new()
var _mat := StandardMaterial3D.new()
var _batch := false
var _clock := 0.0
var _burst_origin := Vector3.ZERO
var wave_age:=1.
var wave_center:=Vector3.ZERO
var wave_radius:=0.
func shock(center:Vector3,radius:float):
	wave_age=0.
	wave_radius=radius
	wave_center=center+Vector3.UP*.078

func wave(t:float):
	var r:=lerpf(.48,wave_radius,1.-pow(1.-t,3.))
	var alpha:=1.-smoothstep(.35,1.,t)
	for i in 11:
		var a:=i*TAU/11.+t*.29
		var arc:=.42+.13*cos(i*17.2)
		var pos:=wave_center+Vector3.UP*.045*sin(3.*t+i)
		_band(pos,Vector3.RIGHT,Vector3.BACK,r,.42*(1.-t),a,arc,Color(INK,.93*alpha))
		_band(pos+Vector3.UP*.02,Vector3.RIGHT,Vector3.BACK,r-.04,.26*(1.-t),a,arc,Color(IVORY,alpha))
		_band(pos,Vector3.RIGHT,Vector3.BACK,r*.78,.19*(1.-t),a+.08,arc*.65,Color(VERMILION,alpha))
		var d:=Vector3(cos(a),0,sin(a))
		var p:=pos+d*r
		_tri(p-d*.99,p+Vector3.UP*(1.4-t)+d*.3,p+Vector3.UP*.13,Color(AMBER,alpha*.78))

var _burst_age := 1.0
var _impacts: Array[Dictionary] = []
var _tracks := [[], [], [], []]
var _dust: Array[Dictionary] = []
var _prev_root := Vector3.ZERO
var _speed := [0.0, 0.0, 0.0, 0.0]

func setup(context) -> void:
	_slam_paint.shader = SKY_INK
	game = context
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	var canvas := MeshInstance3D.new()
	canvas.name = "Ink"
	canvas.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	canvas.mesh = _mesh
	add_child(canvas)
	canvas.top_level = true
	canvas.global_transform = Transform3D.IDENTITY
	clear()

func clear() -> void:
	_release_slam()
	_flight.clear()
	_ring_age = RING_TIME
	_clock = 0.0
	for echo in _echoes:echo.hide()
	_next_print=0.
	wave_age=1.
	_burst_age = 1.0
	_impacts.clear()
	_dust.clear()
	_speed.fill(0.0)
	for track in _tracks:
		track.clear()
	_mesh.clear_surfaces()

# Strike and step impulses use the actual contact plane, including the ramps.
func scuff(feet:Vector3, direction:Vector3, power:float) -> void:
	if power <= 0.0 or not is_inside_tree() or game.paused:
		return
	var query := PhysicsRayQueryParameters3D.create(feet+Vector3.UP*0.22,feet-Vector3.UP*0.34,1)
	var ground := get_world_3d().direct_space_state.intersect_ray(query)
	if ground.is_empty():
		return
	var n:Vector3 = ground.normal
	if n.y < 0.55:
		return
	var d := direction.slide(n).normalized()
	if d.is_zero_approx():
		d = (-game.player.global_basis.z).slide(n).normalized()
	if _dust.size() >= 5:
		_dust.pop_front()
	_dust.append({"p":ground.position+n*0.017,"n":n,"d":d,"age":0.0,
		"k":clampf(power,0.22,1.3),"seed":sin(_clock*31.0)})

func burst() -> void:
	_burst_age = 0.0
	var feet:Vector3 = game.player.global_position
	var query := PhysicsRayQueryParameters3D.create(feet+Vector3.UP*0.1,feet+Vector3.DOWN*8.0,1)
	var ground:Dictionary = get_world_3d().direct_space_state.intersect_ray(query)
	_burst_origin = ground.get("position",feet) + Vector3.UP*0.035

func contact(pos:Vector3, strong:bool, side:float) -> void:
	if _impacts.size() >= 6:
		_impacts.pop_front()
	_impacts.append({"p":pos, "hard":strong, "side":side, "age":0.0,
		"forward":-game.player.global_basis.z, "hot":game.burst_time > 0.0})

func _process(dt:float) -> void:
	if not is_instance_valid(game) or game.paused:
		return
	_clock += dt
	if is_instance_valid(game.hero):_draw_echoes()
	if _mesh.get_surface_count() > 0:
		_mesh.clear_surfaces()
	_batch = false
	var boss = game.elite
	if is_instance_valid(boss) and not boss.down and not game.end:
		_draw_seal(boss)
		if not game.shock.active and boss.attack>0. and Pear.TABLE.has(boss.current):_draw_telegraph(boss)
	if _slam_time < 1.:
		_draw_slam(_slam_time)
		_slam_time += dt
		if _slam_time >= 1.:_release_slam()
	if not _flight.is_empty():_draw_flight()
	if _ring_age<RING_TIME:
		_draw_detonation(_ring_age/RING_TIME)
		_ring_age+=dt
	if wave_age<.45:
		wave(wave_age/.45)
		wave_age+=dt
	if _burst_age < 0.42:
		_draw_pulse(_burst_age / 0.42)
		_burst_age += dt
	for i in range(_dust.size()-1,-1,-1):
		var puff := _dust[i]
		puff.age += dt
		var fraction:float = puff.age / (0.23+0.12*puff.k)
		if fraction >= 1.0:
			_dust.remove_at(i)
		else:
			_draw_scuff(puff,fraction)
	for i in range(_impacts.size()-1, -1, -1):
		var hit := _impacts[i]
		hit.age += dt
		var t:float = hit.age / (0.20 if hit.hard else 0.14)
		if t >= 1.0:
			_impacts.remove_at(i)
		else:
			_draw_contact(hit,t)
	if (game.burst_time > 0.0 or game.move or game.dash or (game.shock.active and game.shock.successes)) and not game.end and is_instance_valid(game.hero):
		_draw_tracks(dt)
	else:
		_speed.fill(0.0)
		for track in _tracks:
			track.clear()
	_prev_root = game.player.global_position
	if _batch:
		_mesh.surface_end()

func _tri(a:Vector3, b:Vector3, c:Vector3, paint:Color) -> void:
	if not _batch:
		_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES, _mat)
		_batch = true
	_mesh.surface_set_color(paint)
	_mesh.surface_add_vertex(a)
	_mesh.surface_add_vertex(b)
	_mesh.surface_add_vertex(c)

func _band(p:Vector3, u:Vector3, v:Vector3, radius:float, thickness:float,
		start:float, sweep:float, paint:Color) -> void:
	var steps := maxi(3, ceili(absf(sweep)*6.0))
	var previous := u*cos(start) + v*sin(start)
	var inner := p + previous*(radius-thickness)
	var outer := p + previous*radius
	for i in range(1,steps+1):
		var f := float(i)/steps
		var angle := start + sweep*f
		var radial := u*cos(angle) + v*sin(angle)
		var a := p + radial*(radius-thickness*(1.0-0.86*f*f))
		var b := p + radial*radius
		_tri(inner,outer,a,paint)
		_tri(outer,b,a,paint)
		inner = a
		outer = b

func _draw_pulse(t:float) -> void:
	var r := 0.34 + 1.86*(1.0-pow(1.0-t,3.0))
	var fade := 1.0-t*t
	for i in 3:
		var a := TAU*i/3.0 + t*0.63
		_band(_burst_origin,Vector3.RIGHT,Vector3.BACK,r,0.095*fade,a,1.76,Color(MINT,0.92*fade))
		_band(_burst_origin,Vector3.RIGHT,Vector3.BACK,r*0.80,0.035*fade,a-1.2*t,1.19,Color(IVORY,fade))

# Two tapered skid marks and a small fan of ballistic chips, all in world space.
func _draw_scuff(puff:Dictionary,t:float) -> void:
	var k:float = puff.k
	var p:Vector3 = puff.p
	var n:Vector3 = puff.n
	var tail:Vector3 = -puff.d
	var side := n.cross(tail)
	var travel := 1.0-(1.0-t)*(1.0-t)
	var fade := 1.0-t*t
	for j in 2:
		var sign_x := float(j*2-1)
		var start := p+side*sign_x*0.087+tail*travel*0.15
		var tip := start+(tail+side*0.20*sign_x)*(0.10+travel*0.73)*k
		var rim := side*0.045*fade*k
		_tri(start-rim,start+rim,tip,Color(INK,0.62*fade))
		var hi := n*0.004+rim*sign_x
		_tri(start+hi-rim*0.48,start+hi+rim*0.48,tip+hi,Color(IVORY,0.89*fade))
	var view_right:Vector3 = game.cam.global_basis.x
	for j in (7 if k>0.65 else 4):
		var seed:float = float(j)*2.4+puff.seed
		var axis := tail.rotated(n,sin(seed)*1.20)
		var q := minf(t*(1.12+0.21*cos(seed)),1.0)
		if q>=1.0:continue
		var base := p+axis*(0.04+q*k*(0.63+0.34*cos(seed*1.72)))
		var lift := n*(4.0*q*(1.0-q)*(0.12+0.085*sin(seed*2.3))*k)
		var width := view_right*(0.02+0.044*k)*(1.0-q)
		var tint := IVORY if j%3 else INK
		_tri(base-width,base+width,base+axis*0.13,Color(INK,0.26*fade))
		var chip := base+lift
		_tri(chip-width,chip+width*0.52,chip+n*width.length()*1.28,Color(tint,0.88*fade))
		_tri(chip-width,chip+width*0.52,chip-axis*0.11*(1.0-q),Color(tint,0.45*fade))

func _draw_telegraph(bot) -> void:
	if bot.current=="Quake":
		var impact:float=Pear.TABLE.Quake.beats[0]
		var elapsed:float=bot.attack-impact
		if elapsed>.16:return
		var radius:=Pear.reach("Quake")
		var p:Vector3=bot.destination() if bot.attack<Pear.TABLE.Quake.drive_out else bot.global_position
		p.y=bot.global_position.y+.032
		var progress:=clampf(bot.attack/impact,0.,1.)
		var fade:=1.-smoothstep(0.,.16,elapsed)
		var tone:=AMBER.lerp(VERMILION,progress)
		if elapsed>=0:tone=IVORY
		for i in 4:
			var start:=PI*.5*i+.027
			_band(p,Vector3.RIGHT,Vector3.BACK,radius+.012,.075,start,1.51,Color(INK,.77*fade))
			_band(p,Vector3.RIGHT,Vector3.BACK,radius,.046,start,1.5,Color(tone,fade))
			if elapsed<0:
				_band(p,Vector3.RIGHT,Vector3.BACK,radius*.96,.041,start,1.5*progress,Color(IVORY,.85))
	elif bot.current=="Belly" and bot.warning_progress()>0.:
		var nose:Vector3=-bot.global_basis.z
		var across:Vector3=bot.global_basis.x
		var finish:Vector3=bot.destination()+nose*Pear.reach("Belly")
		var top:Vector3=bot.global_position+Vector3.UP*.032
		var base:=top+nose*.38
		var tip:=top+nose*maxf(.4,(finish-top).dot(nose))
		var amount:float=bot.warning_progress()
		for sign_x in [-1.,1.]:
			var side:=across*float(sign_x)
			var outer:=side*Pear.LANE_HALF_WIDTH
			var corner:=tip+outer
			_tri(base+outer,corner,corner-side*.075,Color(INK,.86))
			_tri(base+outer,corner,corner-side*.046,VERMILION)
			var point:=base.lerp(tip,.14+.86*amount)
			_tri(point,point-nose*.23+side*.36,point-nose*.095,AMBER)

func _draw_seal(boss) -> void:
	# Keep the broken halo behind the shoulders, clear of the health bar.
	var aim:Vector3 = boss.aim(1.69*boss.rig.scale.y)
	var basis3:Basis = boss.global_basis
	var p := aim + basis3.z*0.36
	var u := basis3.x.rotated(basis3.z,-0.37)
	var v := basis3.y.rotated(basis3.z,-0.37)*0.79
	var charge:float = boss.warning_progress()
	var r := 0.77 + charge*0.13 + sin(_clock*3.4)*0.012
	var paint := VERMILION.lerp(IVORY,charge*charge)
	for i in 3:
		var a := TAU*i/3.0 + _clock*0.55 + charge*0.53
		_band(p,u,v,r+0.016,0.086,a-0.02,1.65,INK)
		_band(p,u,v,r,0.053,a,1.60,paint)
		_band(p,u,v,r,0.041,a+1.71,0.22,AMBER)
	if charge > 0.0 and boss.current not in ["Quake","Belly"]:
		var floor_pos:Vector3 = boss.global_position + Vector3.UP*0.037
		for i in 2:
			_band(floor_pos,Vector3.RIGHT,Vector3.BACK,1.32-0.51*charge,0.052,PI*i+charge,2.89,paint)

func _draw_contact(hit:Dictionary,t:float) -> void:
	var forward:Vector3 = hit.forward
	var lateral := forward.cross(Vector3.UP)*float(hit.side)
	var force := 1.0 if hit.hard else 0.69
	var distance_ratio := 1.0-(1.0-t)*(1.0-t)
	var origin:Vector3 = hit.p + forward*0.13*distance_ratio
	var paint := GOLD if hit.hot else AMBER
	var fade := 1.0-t*t
	var radius := force*(0.12+0.39*distance_ratio)*(1.46 if hit.hot else 1.)
	var slant := (lateral - forward*0.55).normalized()
	if hit.hard:
		# Broken so that the point of contact stays visible in a close-up.
		var across:Vector3 = game.cam.global_basis.x*float(hit.side)
		var high:Vector3 = game.cam.global_basis.y
		var rr := radius*(0.75+0.51*t)
		var core := origin-forward*0.14
		for k in 2:
			var start := PI*k-0.83+t*.39
			_band(core,across,high,rr+0.01,0.047*fade,start,1.24,Color(INK,0.88*fade))
			_band(core,across,high,rr,0.025*fade,start,1.17,Color(IVORY,fade))
	_band(origin,slant,Vector3.UP,radius,0.054*fade,-0.52+0.3*t,1.64,Color(paint,fade))
	for i in CHIP_ANGLES.size():
		var theta:float = CHIP_ANGLES[i]
		var ray := (slant*cos(theta)+Vector3.UP*sin(theta)+forward*0.31).normalized()
		var point := origin + ray*radius*(1.32+0.16*(i%2))
		var width := (Vector3.UP*cos(theta)-slant*sin(theta))*force*0.029*fade
		var tip := point+ray*(force*(0.16+0.08*(i%2))*fade)
		_tri(point-width,point+width,tip,Color(INK if i%2 == 0 else IVORY,fade))

func _draw_tracks(dt:float) -> void:
	var cam_axis:Vector3 = game.cam.global_basis.z
	var hot:bool = game.burst_time > 0.0
	var gain:float = minf(1.0,game.burst_time*3.0) if hot else 0.74
	var root_delta:Vector3 = game.player.global_position-_prev_root
	var life := TRACE_LIFE if hot else 0.079
	for i in BONES.size():
		var track:Array = _tracks[i]
		var pos:Vector3 = game.hero.point(BONES[i])
		while not track.is_empty() and _clock-track.front().w > life:
			track.pop_front()
		_speed[i] = move_toward(_speed[i],0.0,dt*9.0)
		var now := Vector4(pos.x,pos.y,pos.z,_clock)
		if not track.is_empty():
			var last:Vector4 = track.back()
			var motion := pos-Vector3(last.x,last.y,last.z)
			var dist := motion.length()
			if dist > 1.5:
				track.clear()
				_speed[i] = 0.0
			else:
				# Ignore the pawn's lunge and draw only fast limb extension.
				var speed := (motion-root_delta).length()/maxf(dt,0.001)
				var strength := smoothstep(2.75,6.5,speed)
				if game.dash:
					strength = smoothstep(3.0,9.5,root_delta.length()/maxf(dt,0.001))*0.86
				_speed[i] = maxf(_speed[i],strength)
		if track.is_empty() or now.w != track.back().w:
			track.append(now)
			if track.size()>20:
				track.pop_front()
		# Taper each stroke along the real trajectory, never across a teleport.
		var a := pos
		var previous_edge := Vector3.ZERO
		var remaining := 0.89 if hot else (0.44 if i<2 else 0.59)
		var emphasis:float = 1.0 if hot else _speed[i]
		if emphasis < 0.06:continue
		for j in range(track.size()-2,-1,-1):
			var sample:Vector4 = track[j]
			var b := Vector3(sample.x,sample.y,sample.z)
			var span := a.distance_to(b)
			if span < 0.008:
				continue
			if span > remaining:
				b = a.lerp(b,remaining/span)
			var f := maxf(0.0,1.0-(_clock-sample.w)/life)
			var edge := (b-a).cross(cam_axis).normalized()*(0.031 if hot else 0.018)
			var h := edge if previous_edge.is_zero_approx() else previous_edge
			var tail := edge*f
			var color := MINT.lerp(IVORY,f*f*0.72) if hot else IVORY
			var alpha := gain*f*emphasis
			_tri(a-h,a+h,b-tail,Color(color,alpha))
			_tri(b-tail,b+tail,a+h,Color(color,alpha))
			if hot and game.move and i < 2:
				_tri(a+h*1.8,a+h*2.15,b+tail*1.8,Color(AMBER,alpha*0.78))
			elif not hot:
				_tri(a+h,a+h*1.66,b+tail,Color(INK,alpha))
			remaining -= span
			if remaining <= 0.0:
				break
			previous_edge = tail
			a = b

# The foot samples share the live world-space batch. No follow camera,
# billboards, particle nodes or post-process overlays are needed.
const FLIGHT_TIME := .145
const RING_TIME := .315
const GOLD := Color("ffd04c")
var _flight: Array[Vector4] = []
var _finisher := false
var _ring_age := RING_TIME
var _ring_radius := 0.
var _ring_origin := Vector3.ZERO
var _ring_normal := Vector3.UP

func _notification(what:int) -> void:
	if what == NOTIFICATION_PAUSED:
		clear()

func flight(from:Vector3, to:Vector3, finale:bool) -> void:
	if game.paused or not from.is_finite() or not to.is_finite():return
	var travel := from.distance_to(to)
	if travel < .01:return
	if travel > 3.30:
		_flight.clear()
		return
	if not _flight.is_empty():
		var end:Vector4 = _flight.back()
		var prior := Vector3(end.x,end.y,end.z)
		if _finisher != finale or _clock-end.w > .085 or prior.distance_to(from) > .65:
			_flight.clear()
	_finisher = finale
	if _flight.is_empty():
		_flight.append(Vector4(from.x,from.y,from.z,_clock-1./30.))
	if _flight.size() >= 7:_flight.pop_front()
	_flight.append(Vector4(to.x,to.y,to.z,_clock))

func detonate(center:Vector3, radius:float) -> void:
	if game.paused or radius <= 0. or not center.is_finite():return
	_ring_age = 0.
	_ring_radius = radius
	_ring_normal = Vector3.UP
	var ray := PhysicsRayQueryParameters3D.create(center+Vector3.UP*.30,center-Vector3.UP*.38,1)
	var ground := get_world_3d().direct_space_state.intersect_ray(ray)
	if not ground.is_empty() and ground.normal.y > .65:
		center = ground.position
		_ring_normal = ground.normal
	_ring_origin = center+_ring_normal*.056
	# Replace the standard round blast when both are requested on this frame.
	if wave_age < .03:wave_age = 1.
	if _burst_age < .03:_burst_age = 1.

func _draw_flight() -> void:
	while not _flight.is_empty() and _clock-_flight.front().w >= FLIGHT_TIME:
		_flight.pop_front()
	if _flight.size() < 2:return
	var head:Vector4 = _flight.back()
	var axis:Vector3 = game.cam.global_basis.z
	var tint := VERMILION if _finisher else MINT
	var core := GOLD if _finisher else IVORY
	var reach := 4.15 if _finisher else 2.75
	var fade := 1.-smoothstep(.015,FLIGHT_TIME,_clock-head.w)
	var a := Vector3(head.x,head.y,head.z)
	var prev := Vector3.ZERO
	var strength := 1.
	var remaining := reach
	for i in range(_flight.size()-2,-1,-1):
		var sample := _flight[i]
		var b := Vector3(sample.x,sample.y,sample.z)
		var length := a.distance_to(b)
		if length < .009:continue
		if length > remaining:b = a.lerp(b,remaining/length)
		remaining -= minf(length,remaining)
		var weight := minf(remaining/reach,1.-(_clock-sample.w)/FLIGHT_TIME)
		var side := (b-a).cross(axis).normalized()
		if side.dot(prev)<0.:side = -side
		var width := (.143 if _finisher else .081)*fade
		var edge := side*width*strength if prev.is_zero_approx() else prev
		var tip := side*width*weight
		var alpha := strength*fade
		# Ink keyline, coloured underside and one bright, tapered core.
		_tri(a-edge*1.28,a-edge*.72,b-tip*1.28,Color(INK,.82*alpha))
		_tri(a-edge*.72,b-tip*.72,b-tip*1.28,Color(INK,.82*alpha))
		_tri(a-edge*.72,a+edge*.05,b-tip*.72,Color(tint,.96*alpha))
		_tri(a+edge*.05,b+tip*.05,b-tip*.72,Color(tint,.96*alpha))
		_tri(a+edge*.05,a+edge*.77,b+tip*.05,Color(core,alpha))
		_tri(a+edge*.77,b+tip*.77,b+tip*.05,Color(core,alpha))
		if i < _flight.size()-2:
			_tri(a+edge*1.58,a+edge*1.94,b+tip*1.53,Color(core,.82*alpha))
		if remaining <= 0.:break
		prev = tip
		strength = weight
		a = b

func _draw_detonation(t:float) -> void:
	var normal := _ring_normal
	var u := Vector3.RIGHT.slide(normal).normalized()
	var v := u.cross(normal)
	var r := lerpf(.43,_ring_radius,1.-pow(1.-t,2.65))
	var fade := 1.-smoothstep(.26,1.,t)
	# A fast broken ground ring with a clear centre keeps both torsos readable.
	for i in 7:
		var angle := TAU*i/7.+.12*t
		var arc := .65+.12*sin(i*9.57)
		var width := (.19+.067*cos(i*3.8))*fade
		_band(_ring_origin,u,v,r,width,angle,arc,Color(GOLD,.96*fade))
		_band(_ring_origin,u,v,r-width,.56*width,angle,.80*arc,Color(INK,.85*fade))
		_band(_ring_origin,u,v,r*.81,.65*width,angle-.24,.74*arc,Color(VERMILION,.94*fade))
		var dir := u*cos(angle)+v*sin(angle)
		var p := _ring_origin+dir*(r-width)
		var tip := p+dir*.28*fade+normal*(.18+.12*sin(i*1.95))*fade
		_tri(p-dir*.39*fade,p-normal*.02,tip,Color(VERMILION,.88*fade))
		_tri(p,p+normal*.065*fade,tip,Color(IVORY,.95*fade))

# Pose snapshots share the fighter mesh but have separate skeletons. Record
# spatially distinct positions, never more than two, and never cast shadows.
const PRINT:=preload("res://code/flight_echo.gdshader")
var _echoes:Array[Skeleton3D]=[]
var _next_print:=0.
var _last_print:=Vector3.ZERO
var _cursor:=0

func _make_echoes(source:Skeleton3D):
	for i in 2:
		var echo:=Skeleton3D.new()
		echo.hide()
		add_child(echo)
		for bone in source.get_bone_count():
			echo.add_bone(source.get_bone_name(bone))
			echo.set_bone_parent(bone,source.get_bone_parent(bone))
			echo.set_bone_rest(bone,source.get_bone_rest(bone))
		var stamp:=MeshInstance3D.new()
		stamp.mesh=game.hero.body.mesh
		stamp.skin=game.hero.body.skin
		stamp.skeleton=NodePath("..")
		stamp.transform=game.hero.body.transform
		stamp.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		stamp.extra_cull_margin=2.
		var paint:=ShaderMaterial.new()
		paint.shader=PRINT
		stamp.material_override=paint
		echo.add_child(stamp)
		_echoes.append(echo)

func _draw_echoes():
	var air=game.flight
	if air.active and _clock>=_next_print and game.player.velocity.length_squared()>57. and not game.eyes.mode:
		var source:Skeleton3D=game.hero.skeleton
		if _echoes.is_empty():_make_echoes(source)
		if source.global_position.distance_squared_to(_last_print)>.30:
			var mirror:=_echoes[_cursor]
			_cursor=1-_cursor
			mirror.global_transform=source.global_transform
			for bone in source.get_bone_count():
				mirror.set_bone_pose(bone,source.get_bone_pose(bone))
			_last_print=source.global_position
			_next_print=_clock+(.052 if air.finale else .072)
			mirror.set_meta("stamp",_clock)
			mirror.get_child(0).material_override.set_shader_parameter("finale",air.finale)
			mirror.show()
	for echo in _echoes:
		if not echo.visible:continue
		var age:float=_clock-float(echo.get_meta("stamp"))
		if age>=.155 or not air.active or game.eyes.mode:
			echo.hide()
			continue
		var strength:=smoothstep(.0,.035,age)*(1.-smoothstep(.05,.155,age))
		echo.get_child(0).material_override.set_shader_parameter("strength",strength)

# The deck and both ramps share a single animated overlay; the existing ink
# batch only draws airborne fragments, never a giant plane through characters.
const SKY_INK := preload("res://code/sky_impact.gdshader")
var _slam_paint := ShaderMaterial.new()
var _slam_surfaces: Array[MeshInstance3D] = []
var _slam_center := Vector3.ZERO
var _slam_time := 1.

func sky_slam(center:Vector3) -> void:
	if game.paused or not center.is_finite():return
	_release_slam()
	_slam_center = center
	_slam_time = 0.
	wave_age = 1.
	_ring_age = RING_TIME
	_burst_age = 1.
	_slam_paint.set_shader_parameter("epicentre",Vector2(center.x,center.z))
	_slam_paint.set_shader_parameter("elapsed",0.)
	var basin:Node = game.stage.get_node_or_null("Basin")
	if not basin:return
	for node in basin.get_children():
		if node is MeshInstance3D and node.material_overlay == null:
			node.material_overlay = _slam_paint
			_slam_surfaces.append(node)

func _release_slam() -> void:
	for part in _slam_surfaces:
		if is_instance_valid(part) and part.material_overlay == _slam_paint:
			part.material_overlay = null
	_slam_surfaces.clear()
	_slam_time = 1.

func _draw_slam(t:float) -> void:
	_slam_paint.set_shader_parameter("elapsed",t)
	if t >= .55:return
	var progress := clampf(t/.55,0.,1.)
	var fade := 1.-smoothstep(.52,1.,progress)
	var crown := 1.-smoothstep(.13,.31,t)
	var high := Vector3.UP
	for i in 19:
		var seed := .5+.5*sin(i*132.72)
		var angle := TAU*(float(i)+seed*.52)/19.
		var axis := Vector3(cos(angle),0.,sin(angle))
		var lateral := axis.cross(high)
		var kick := .67+seed*.8
		var origin := _slam_center+high*.083+axis*(.39+seed*.27)
		if crown>0. and i%3!=0:
			var at := origin+axis*t*(2.1+seed)
			var tip := at+(axis*(1.14+seed)+high*(.30+seed*.61))*crown
			var wing := lateral*crown*.113
			_tri(at-wing,at+wing,tip,Color(INK,.86*crown))
			_tri(at,at+wing,tip-.055*axis,Color(GOLD,.95*crown))
			_tri(at+wing,at+high*.12*crown,tip-.13*axis,Color(IVORY,.91*crown))
		# Ballistic flecks, all below the head line. One batch for the burst.
		var arc := progress*(1.-progress)
		var p := origin+axis*kick*(progress*3.4)+high*(arc*(2.0+3.6*seed))
		var tangent := (axis*kick+high*((1.-2.*progress)*1.7)).normalized()
		var extent := (.056+.088*seed)*fade
		var wing := lateral*extent*.48
		var tip := p+tangent*extent
		_tri(p-wing,p+wing,tip,Color(INK,fade))
		_tri(p-wing,p-tangent*extent*1.48,p+wing,Color(VERMILION if i%2 else GOLD,fade))
