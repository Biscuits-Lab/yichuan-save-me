extends Node3D
## SSS contact print. World points, one camera-facing batch, no light or bloom.
const INK := Color("151d2e")
const GOLD := Color("ffbf39")
const PAPER := Color("fff3c7")
const LIMIT := 6
const LIFE := .21
const PERFECT_LIFE := .27

class Impact:
	var at:Vector3
	var dir:Vector3
	var perfect:bool
	var age:=0.
	var slope:=0.

var _hits:Array[Impact]=[]
var _mesh:=ImmediateMesh.new()
var _paint:=StandardMaterial3D.new()

func _ready()->void:
	_paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.cull_mode=BaseMaterial3D.CULL_DISABLED
	_paint.vertex_color_use_as_albedo=true
	_paint.vertex_color_is_srgb=true
	_paint.render_priority=2
	var ink:=MeshInstance3D.new()
	ink.name="GoldInk"
	ink.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ink.mesh=_mesh
	add_child(ink)
	ink.top_level=true
	ink.global_transform=Transform3D.IDENTITY

func clear()->void:
	_hits.clear()
	_mesh.clear_surfaces()

func flash(at:Vector3,dir:Vector3,perfect:bool)->void:
	# Coalesce duplicate contact callbacks from one blow. Separate targets
	# still get separate accents, including during a simultaneous slam.
	for hit in _hits:
		if hit.age<.035 and hit.at.distance_squared_to(at)<.04:
			hit.perfect=hit.perfect or perfect
			return
	if _hits.size()>=LIMIT:
		_hits.pop_front()
	var hit:=Impact.new()
	hit.at=at
	hit.dir=dir.normalized()
	hit.perfect=perfect
	_hits.append(hit)

func advance(dt:float)->void:
	if _mesh.get_surface_count():_mesh.clear_surfaces()
	if _hits.is_empty():return
	var cam:=get_viewport().get_camera_3d() if is_inside_tree() else null
	var axes:=cam.global_basis.orthonormalized() if cam else Basis.IDENTITY
	var drawing:=false
	for i in range(_hits.size()-1,-1,-1):
		var hit:=_hits[i]
		hit.age+=maxf(0.,dt)
		var t:=hit.age/(PERFECT_LIFE if hit.perfect else LIFE)
		if t>=1.:
			_hits.remove_at(i)
			continue
		var size:=1.
		if cam:
			var depth:float=(cam.global_position-hit.at).dot(axes.z)
			if depth<=cam.near+.18:continue
			# Limit the footprint in close shots. Preserve scene depth so
			# a fist, a foreground shoulder or a wall can occlude the print.
			size=minf(1.,depth*tan(deg_to_rad(cam.fov)*.5)*.32)
		if not drawing:
			_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_paint)
			drawing=true
		_draw_hit(hit,axes,t,size)
	if drawing:_mesh.surface_end()

func _tri(a:Vector3,b:Vector3,c:Vector3,tint:Color)->void:
	_mesh.surface_set_color(tint)
	_mesh.surface_add_vertex(a)
	_mesh.surface_add_vertex(b)
	_mesh.surface_add_vertex(c)

# Two unequal nibs sharing a waist produce a fine tapered brush stroke.
func _nib(p:Vector3,axis:Vector3,rim:Vector3,tail:float,tip:float,tint:Color)->void:
	_tri(p-rim,p+rim,p+axis*tip,tint)
	_tri(p+rim,p-rim,p-axis*tail,tint)

func _draw_hit(hit:Impact,axes:Basis,t:float,size:float)->void:
	# Decide handedness once. A moving pursuit camera must never flip a
	# half-finished slash when it crosses the line of attack.
	if hit.slope==0.:
		var side:= -1. if hit.dir.dot(axes.x)<-.08 else 1.
		hit.slope=side*clampf(.48+hit.dir.dot(axes.y)*.23,.32,.63)
	var u:Vector3=(axes.x+axes.y*hit.slope).normalized()
	var v:=axes.z.cross(u)
	var open:=1.-pow(1.-t,4.)
	var fade:=1.-smoothstep(.36,1.,t)
	var stroke:=1.-smoothstep(.16,.88,t)
	var p:=hit.at+axes.z*(.13*size)+hit.dir*(.081*open)
	var ink:=Color(INK,.96*fade)
	var gold:=Color(GOLD,fade)
	var paper:=Color(PAPER,fade)
	var reach:=size*(1. if hit.perfect else .83)
	var span:=reach*(.38+.56*open)

	# Three parallel cuts echo the slanted SSS rank. The two outer strokes
	# break away from the contact instead of filling the character silhouette.
	for i in [-1,1]:
		var side:float=i
		var point:=p+v*side*reach*(.056+.093*open)
		var tip:=point+u*side*span*(.84 if i>0 else .69)
		var tail:=point+u*side*span*(.12+.6*t)
		var width:=v*reach*(.013+.013*stroke)*fade
		_tri(tail-width,tail+width,tip,ink)
		_tri(tail-width*.5,tail+width*.64,tip-u*side*.035*reach,gold)

	if stroke>.0:
		var thin:=reach*stroke
		var length:=span*(1.-.56*smoothstep(.38,.88,t))
		_nib(p,u,v*.061*thin,length*.86,length,ink)
		_nib(p,v,u*.057*thin,length*.43,length*.51,ink)
		_nib(p,u,v*.042*thin,length*.81,length*.95,gold)
		_nib(p,v,u*.035*thin,length*.37,length*.46,gold)
		_nib(p,u,v*.023*thin,length*.49,length*.68,paper)
		_nib(p,v,u*.019*thin,length*.26,length*.31,paper)

	# Thin chips drift out and drop as the ink contracts. Keep the top
	# edge below the head bar, even during a large group hit.
	for i in 3:
		var ray:=u.rotated(axes.z,[-.56,2.29,3.87][i])
		var center:=p+ray*reach*(.22+open*(.42+i*.054))-axes.y*(.14*t*t*reach)
		var shard:=reach*fade
		var rim:=axes.z.cross(ray)*.027*shard
		_nib(center,ray,rim,.085*shard,.068*shard,ink)
		_tri(center-rim*.25,center+rim*.65,center+ray*.063*shard,gold)

	if hit.perfect:
		var spark:=p+u*span*.87-v*.087*reach
		var glint:=reach*(.065+.095*smoothstep(.08,.45,t))*fade
		var r:=axes.x.rotated(axes.z,.24)
		var s:=axes.z.cross(r)
		_nib(spark,r,s*.27*glint,glint,glint,gold)
		_nib(spark,s,r*.23*glint,glint*1.18,glint*1.18,gold)
		_nib(spark,r,s*.15*glint,glint*.74,glint*.74,paper)
		_nib(spark,s,r*.13*glint,glint*.94,glint*.94,paper)
