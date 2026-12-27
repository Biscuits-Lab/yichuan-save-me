extends MeshInstance3D
## A single triangle batch per wave. Etched fracture lines open into a hot
## seam, throw up chips of the deck, then seal as the runners break away.
const INK:=Color("102031")
const SLATE:=Color("446476")
const PALE:=Color("fff0ba")
const AMBER:=Color("ff822a")
const RED:=Color("ff3847")
const MINT:=Color("43e3cd")
const LIFETIME:=1.42
var _vents:Array[Dictionary]=[]
var _surface:=ImmediateMesh.new()
var _paint:=StandardMaterial3D.new()
var _drawing:=false

func _ready():
	name="Breach"
	cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh=_surface
	_paint.vertex_color_use_as_albedo=true
	_paint.vertex_color_is_srgb=true
	_paint.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	_paint.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	_paint.cull_mode=BaseMaterial3D.CULL_DISABLED

func clear():
	_vents.clear()
	_surface.clear_surfaces()

func open(at:Vector3,delay:float,elite:bool,seed_index:int):
	_vents.append({"center":at+Vector3.UP*.028,"time":-delay,"elite":elite,"seed":seed_index*2.421})

func advance(dt:float):
	if _vents.is_empty():return
	_surface.clear_surfaces()
	_drawing=false
	for i in range(_vents.size()-1,-1,-1):
		var vent:=_vents[i]
		vent.time+=dt
		var t:float=vent.time/(1.16 if vent.elite else 1.)
		if t>=LIFETIME:
			_vents.remove_at(i)
		elif t>0.:
			_draw_vent(vent.center,t,vent.seed,vent.elite)
	if _drawing:_surface.surface_end()

func _triangle(a:Vector3,b:Vector3,c:Vector3,color:Color):
	if not _drawing:
		_surface.surface_begin(Mesh.PRIMITIVE_TRIANGLES,_paint)
		_drawing=true
	_surface.surface_set_color(color)
	_surface.surface_add_vertex(a)
	_surface.surface_add_vertex(b)
	_surface.surface_add_vertex(c)

func _ribbon(a:Vector3,b:Vector3,w:Vector3,width:float,color:Color):
	_triangle(a+w,a-w,b-w*width,color)
	_triangle(b-w*width,b+w*width,a+w,color)

func _draw_vent(p:Vector3,t:float,seed_angle:float,elite:bool):
	var size:=1.35 if elite else 1.
	var spark:=RED if elite else AMBER
	var fade:=1.-smoothstep(.73,LIFETIME,t)
	var open_amt:=smoothstep(.05,.34,t)*fade
	var radius:=size*(.2+.64*open_amt)
	var pulse:=1.-smoothstep(.26,.81,t)
	var count:=24
	for i in count:
		var a:=TAU*i/count+seed_angle
		var b:=a+TAU/count
		var u:=Vector3(cos(a),0,sin(a))
		var v:=Vector3(cos(b),0,sin(b))
		var ua:=p+u*radius*(1.+.11*sin(7.*a))
		var vb:=p+v*radius*(1.+.11*sin(7.*b))
		var trim:=.06+.15*open_amt
		_triangle(p,ua,vb,Color(INK,.97*fade))
		_triangle(ua,vb,ua+u*trim,Color(spark,fade))
		_triangle(ua+u*trim,vb,vb+v*trim,Color(PALE,fade))
		if i%3:continue
		var side:=u.cross(Vector3.UP)
		var span:=smoothstep(0.,.18,t)*size*(1.35+.49*sin(a*3.+.12)+pulse*.25)
		var joint:=p+u*(span*.69)+side*.19
		var tip:=p+u*span
		var vein:=side*(.018+.042*pulse)
		_ribbon(p,joint,vein*2.2,.64,Color(INK,fade))
		_ribbon(joint,tip,vein*1.5,.02,Color(INK,fade))
		_ribbon(p,joint,vein,.53,Color(spark,fade))
		_triangle(joint-vein*.43,joint+vein*.43,tip,Color(PALE,fade))
		var age:=t-.17-.10*(.5+.5*cos(4.*a))
		if age<=0.:continue
		var travel:=age*(1.4+.75*sin(7.*a))
		var height:=age*(3.8+1.18*cos(5.*a))-5.4*age*age
		if height>0.:
			# A rotating facet with a sunlit edge and dark underside.
			var block:=p+size*(u*(.58+travel)+Vector3.UP*height)
			var scale_k:float=size*minf(.15,height*.65)*(.70+.26*cos(3.*a))
			var turn:=age*9.+a
			var edge:=(side*cos(turn)+Vector3.UP*sin(turn))*scale_k
			var normal:=(Vector3.UP*cos(turn)-side*sin(turn))*scale_k
			_triangle(block-edge,block+normal,block+edge,SLATE)
			_triangle(block+edge,block-normal,block-edge,INK)
			_triangle(block+normal,block+edge,block+edge+normal*.38,PALE)
		var lift:=clampf(age/.57,0.,1.)
		if lift>=1.:continue
		var base:=p+u*size*(.61+lift*.49)
		var tail:=base+Vector3.UP*lift*lift*2.2*size
		var head:=base+Vector3.UP*sqrt(lift)*size*(2.64+.54*sin(3.*a))
		var streak:=side*(.15*(1.-lift))
		_triangle(tail-streak,tail+streak,head,Color(spark if i%2 else MINT,.66*(1.-lift)))
		_triangle(tail-streak*.37,tail+streak*.37,head,Color(PALE,.96*(1.-lift)))
