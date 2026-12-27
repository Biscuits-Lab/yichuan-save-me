extends Node3D
const Pear=preload("res://code/pear_moves.gd")
## World-space accents. One transparent batch for the whole encounter.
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
var _burst_age := 1.0
var _impacts: Array[Dictionary] = []
var _tracks := [[], [], [], []]
var _dust: Array[Dictionary] = []
var _prev_root := Vector3.ZERO
var _speed := [0.0, 0.0, 0.0, 0.0]

func setup(context) -> void:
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

func clear() -> void:
	_clock = 0.0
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
	if _mesh.get_surface_count() > 0:
		_mesh.clear_surfaces()
	_batch = false
	var boss = game.elite
	if is_instance_valid(boss) and not boss.down and not game.end:
		_draw_seal(boss)
		if not game.shock.active and boss.attack>0.:_draw_telegraph(boss)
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

# The landing ring and the two charge rails use exactly the same radii
# and heading as game.boss_contact(). Both disappear on an interrupt.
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
	var paint := MINT if hit.hot else AMBER
	var fade := 1.0-t*t
	var radius := force*(0.12+0.39*distance_ratio)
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
