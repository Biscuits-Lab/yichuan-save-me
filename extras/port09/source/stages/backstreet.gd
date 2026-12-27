extends Node3D
## Port 09 painted row houses, facing inwards around the quay. All dimensions in metres.
const PAPER = Color("ffedc9")
const SAND = Color("dfc994")
const INK = Color("29283a")
const STEEL = Color("506173")
const RED = Color("eb536e")
const ROSE = Color("ef8191")
const SEA = Color("62b9bc")
const YOLK = Color("ffae26")
const RUST = Color("dc6840")
const SKY = Color("328894")
const MAT = preload("res://stages/backstreet.gdshader")
const X = Vector3.RIGHT
const Y = Vector3.UP
const Z = Vector3.BACK

var st:=SurfaceTool.new()
var rng:=RandomNumberGenerator.new()
static var baked: ArrayMesh

# Local +Z is the street front. Offsets and floor heights follow the existing
# warehouse roofs and the lowered sections either side of the loading gates.
# Centre along row, facade setback, width, floors, plinth, plaster, door, balcony level.
const BRICK=Color("cf6955")
const LAGOON=Color("4998a6")
const APRICOT=Color("ffc069")
const MINT=Color("a2d8bf")
const WEST:=[
	[-24.1,-.65,5.5,3,4.45,SAND,SKY,1],
	[-18.59,.04,5.35,2,4.45,LAGOON,YOLK,0],
	[-13.36,-.37,5.02,3,4.45,ROSE,STEEL,1],
	[-7.40,-1.12,5.84,2,4.22,SAND,RUST,0],
	[-2.54,-.15,4.69,3,4.22,SEA,RED,1],
	[2.57,.02,5.20,3,2.45,PAPER,SKY,2],
	[7.92,-.28,5.38,3,2.45,RED,YOLK,0],
	[13.36,-.90,5.36,2,4.45,MINT,BRICK,1],
	[18.80,-.38,5.38,3,4.45,APRICOT,SEA,0],
	[24.12,.24,5.17,2,4.45,LAGOON,ROSE,1]]
const EAST:=[
	[-24.12,-.41,5.45,2,4.45,ROSE,STEEL,0],
	[-18.33,.08,5.98,3,4.45,PAPER,SKY,1],
	[-12.48,-1.26,5.32,2,4.46,SEA,RUST,0],
	[-7.35,-.13,4.78,3,4.23,BRICK,PAPER,1],
	[-2.42,-.95,4.98,3,.93,SAND,RED,2],
	[2.83,.05,5.30,2,.93,LAGOON,APRICOT,1],
	[8.24,-.50,5.32,4,.93,PAPER,RUST,2],
	[13.74,-.18,5.28,3,4.45,RED,YOLK,0],
	[19.28,.25,5.60,2,4.45,SEA,RUST,1],
	[24.51,-.94,4.80,3,4.45,SAND,SKY,0]]
const REAR:=[
	[-17.60,-.46,5.60,2,4.45,SEA,YOLK,0],
	[-11.63,.04,5.98,3,4.45,SAND,STEEL,1],
	[-3.58,-.67,4.18,3,1.04,RED,YOLK,0],
	[.72,-.14,4.22,4,1.04,MINT,BRICK,2],
	[5.44,-.09,5.04,2,4.25,PAPER,SEA,1],
	[10.62,-.78,5.32,3,4.45,APRICOT,RUST,0],
	[16.38,.08,5.95,3,4.45,LAGOON,PAPER,2]]

static var streets:Dictionary={}

func _ready() -> void:
	var mat:=ShaderMaterial.new()
	mat.shader=MAT
	if baked==null:
		_build_strip()
		baked=st.commit()
		st.clear()
	_place("CanalWalk",baked,mat,Vector3.ZERO,0.)
	_row("West",WEST,Vector3(-24.15,0,0),PI*.5,7903,mat)
	_row("East",EAST,Vector3(24.15,0,0),-PI*.5,8989,mat)
	_row("Rear",REAR,Vector3(0,0,31.05),PI,9631,mat)
	if not streets.has("Intake"):
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		_service_wall()
		st.index()
		streets["Intake"]=st.commit()
		st.clear()
	_place("Intake",streets["Intake"],mat,Vector3(-13.095,0,0),PI*.5)

func _place(label:String,mesh:ArrayMesh,mat:ShaderMaterial,at:Vector3,angle:float):
	var building:=MeshInstance3D.new()
	building.name=label
	building.mesh=mesh
	building.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	building.material_override=mat
	building.position=at
	building.rotation.y=angle
	add_child(building)

func _row(label:String,plans:Array,at:Vector3,angle:float,seed_id:int,mat:ShaderMaterial):
	# Cull in short blocks. Geometry is generated once, never per round or per frame.
	for start in range(0,plans.size(),4):
		var key:=label+str(start/4)
		if not streets.has(key):
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			for i in range(start,mini(plans.size(),start+4)):
				rng.seed=seed_id+293*i
				_build_home(plans[i],seed_id+i)
			if start==0:
				if label=="Rear":_stairs(-7.16,.82)
				_feeders(plans)
			st.index()
			streets[key]=st.commit()
			st.clear()
		_place(key,streets[key],mat,at,angle)

func _build_home(plan:Array,index:int):
	var x:float=plan[0]
	var z:float=plan[1]
	var w:float=plan[2]
	var levels:int=plan[3]
	var floor_y:float=plan[4]
	var wall:Color=plan[5]
	var balcony:int=plan[7]
	var p:=Vector3(x,floor_y,z)
	var top:=p+Y*(1.03+levels*2.92)
	_house(x,z,w,levels,wall,plan[6],floor_y)
	if index%4==0:
		# A few ground-floor shops break up the rows of residential doorways.
		var bay:=p+Vector3(0,2.18,.32)
		_box(bay,Vector3(3.19,2.98,.08),INK)
		var shutter:=wall.lerp(STEEL,.62)
		for j in 14:
			_face(bay+Y*(1.26-j*.195)+Z*.062,X*2.98,Y*.194,shutter.lightened(.04*(j%2)))
		var glass:=bay+Y*.52+Z*.10
		_box(glass,Vector3(2.56,.46,.04),INK)
		for j in 4:_face(glass+X*(j-1.5)*.618+Z*.034,X*.543,Y*.348,SKY)
		for j in 3:
			_face(bay+Vector3(.65+j*.207,-.72,.11),X*.108,X*.24+Y*.285,APRICOT)
	# A concrete foundation and access walk bridge the varying warehouse depths.
	var depth:=1.84-z
	_box(Vector3(x,(floor_y-1.)*.5,z-2.4),Vector3(w-.03,floor_y+1.,4.78),STEEL)
	_box(p+Z*depth*.45+Y*.25,Vector3(w+.018,.36,depth*1.08),STEEL)
	_box(p+Z*depth*.45+Y*.44,Vector3(w+.024,.09,depth*1.09),SAND)
	if balcony:
		_escape(p+Y*(3.7+(balcony-1)*2.92),w-.11)
	else:
		_canopy(p+Y*3.81,plan[6])
	if index%3!=0:
		_vine(top+X*(w*.5-.5)+Z*.42,rng.randf_range(1.38,2.6))
	if index%4==1:_bike(p+Vector3(w*.5-.84,.48,.62))
	if index%4==2:_cistern(top-X*.86-Z*1.44)
	if index%3==0:
		var sign_at:=p+Vector3(w*.5-.34,4.94,.58)
		_box(sign_at,Vector3(.18,2.06,.73),INK)
		_box(sign_at,Vector3(.206,1.91,.61),APRICOT)
		for j in 4:
			var center:=sign_at+Y*(.62-.4*j)
			_face(center+Z*.381,X*.124,Y*.236,PAPER)
			_box(center,Vector3(.215,.105,.29),BRICK)

func _canopy(p:Vector3,tone:Color):
	var edge:=p+Vector3(0,-.43,1.11)
	for i in 11:
		var start:=p+X*((i-5)*.26)
		var end:=edge+X*((i-5)*.26)
		var c:=PAPER if i%2==1 else tone.darkened(.13)
		_face((start+end)*.5,X*.26,end-start,c)
		_face(end-Y*.096,X*.26,Y*.192,c.darkened(.23))
	for side in [-1,1]:
		var brace:Vector3=X*side*1.33
		_line(p+brace-Y*.91,edge+brace,.039,INK)

func _cistern(p:Vector3):
	for side in [-1,1]:
		_box(p+X*side*.52+Y*.29,Vector3(.09,.60,.09),STEEL)
	_box(p+Y*.58,Vector3(1.65,.12,1.63),INK)
	for i in 14:
		var a:=X.rotated(Y,i*TAU/14.)
		var b:=X.rotated(Y,(i+1)*TAU/14.)
		var c:=SAND.lerp(STEEL,.28+.26*a.x)
		_face(p+(a+b)*.36+Y*1.34,(b-a)*.72,Y*1.42,c)
		for h in [.68,1.44,2.02]:
			_line(p+a*.734+Y*h,p+b*.734+Y*h,.063,INK)
	_box(p+Y*2.085,Vector3(1.52,.11,1.52),STEEL)
	_line(p+Y*2.15,p+Y*2.53,.11,INK)

func _feeders(plans:Array):
	var last:=Vector3.ZERO
	for i in plans.size():
		var plan:Array=plans[i]
		var at:=Vector3(plan[0]-plan[2]*.5+.32,plan[4]+3.2+plan[3]*.97,plan[1]+.96)
		_line(at-Z*.96,at,.072,INK)
		_box(at,Vector3(.114,.39,.15),PAPER)
		if i>0:
			_wire(last,at,.53,.034)
			_wire(last-Y*.12,at-Y*.12,.72,.022)
		last=at

func _build_strip() -> void:
	rng.seed=31997
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_house(-12.9,-30.4,5.8,3,SEA,ROSE)
	_house(-7.8,-29.59,4.3,3,RED,YOLK)
	_stairs(-4.3,-29.28)
	_house(-.35,-30.42,5.1,4,PAPER,SEA)
	_house(4.64,-29.8,4.52,2,SEA,RUST)
	_house(9.27,-32.3,4.5,3,SAND,RED)
	_bike(Vector3(-9.35,.84,-28.68))
	_bike(Vector3(-6.20,.84,-28.68))
	_vine(Vector3(-6.04,10.01,-29.21),2.1)
	_vine(Vector3(-9.69,9.98,-29.12),1.3)
	_vine(Vector3(1.35,12.85,-30.12),2.64)
	_vine(Vector3(5.79,7.02,-29.51),1.6)
	_escape(Vector3(-12.9,3.7,-30.4),5.8)
	_escape(Vector3(-.35,6.75,-30.42),5.1)
	_escape(Vector3(9.27,3.7,-32.3),4.5)
	# Transverse droppers run between service poles, above the playable space.
	var poles:=[Vector3(-15.6,8.8,-28.55),Vector3(-5.91,8.42,-28.51),
		Vector3(1.7,9.71,-28.48),Vector3(7.,7.48,-28.63),Vector3(14.,9.65,-29.6)]
	for i in poles.size():
		var p:Vector3=poles[i]
		_box(p-Y*p.y*.5,Vector3(.126,p.y,.12),STEEL)
		_box(p-Y*.17,Vector3(.55,.093,.12),INK)
		_box(p-Y*1.32,Vector3(.31,.46,.32),SAND)
		for j in 3:
			var pin:=p+X*(j-1)*.208-Y*j*.22
			_box(pin,Vector3(.085,.173,.096),INK)
			if i>0:
				var end:Vector3=poles[i-1]+X*(j-1)*.208-Y*j*.22
				_wire(pin,end,.74+.26*j,.03 if j else .047)

func _point(p:Vector3,uv:Vector2) -> void:
	st.set_uv(uv)
	st.add_vertex(p)

func _face(center:Vector3,u:Vector3,v:Vector3,tone:Color) -> void:
	var w:=u.length()
	var h:=v.length()
	var a:=center-(u+v)*.5
	st.set_color(tone)
	st.set_uv2(Vector2(w,h))
	_point(a,Vector2.ZERO)
	_point(a+v,Vector2(0,h))
	_point(a+u+v,Vector2(w,h))
	_point(a,Vector2.ZERO)
	_point(a+u+v,Vector2(w,h))
	_point(a+u,Vector2(w,0))

func _box(p:Vector3,size:Vector3,tone:Color) -> void:
	var u:=X*size.x
	var v:=Y*size.y
	var d:=Z*size.z
	_face(p+d*.5,u,v,tone)
	_face(p-d*.5,u,v,tone.darkened(.41))
	_face(p+v*.5,u,d,tone.lightened(.14))
	_face(p-v*.5,u,d,tone.darkened(.57))
	_face(p+u*.5,d,v,tone.lerp(STEEL,.34).darkened(.20))
	_face(p-u*.5,d,v,tone.lightened(.04))

func _line(a:Vector3,b:Vector3,w:float,c:Color=INK) -> void:
	var axis:=b-a
	if axis.length_squared()<.000001:return
	var offset:=axis.cross(Z)
	if offset.length_squared()<.000001:offset=X
	var side:=offset.normalized()*w
	_face((a+b)*.5,axis,side,c)
	_face((a+b)*.5,axis,side.cross(axis).normalized()*w,c.darkened(.21))

func _wire(a:Vector3,b:Vector3,sag:float,w:float) -> void:
	var last:=a
	for j in range(1,13):
		var f:=float(j)/12.
		var p:=a.lerp(b,f)-Y*4.*f*(1.-f)*sag
		_line(last,p,w)
		last=p

func _window(p:Vector3,shutter:bool) -> void:
	# Recess, lintel and painted cast shadow.
	_face(p+Vector3(.075,-.14,.024),X*1.21,Y*1.53,STEEL.darkened(.35))
	_box(p+Z*.06,Vector3(1.14,1.35,.11),SAND)
	_face(p+Z*.126,X*.954,Y*1.19,INK)
	for side in [-1.,1.]:
		var base:=p+Z*.145+X*.236*float(side)
		_face(base,X*.398,Y*1.08,STEEL if shutter else SKY)
		_face(base+Y*.331+Z*.01,X*.398,Y*.31,INK if shutter else STEEL)
		for j in (4 if shutter else 1):
			_face(base+Y*(.37-.252*j)+Z*.018,X*.416,Y*.044,SAND)
	_box(p+Y*.741+Z*.172,Vector3(1.39,.089,.43),STEEL)
	_box(p-Y*.676+Z*.135,Vector3(1.22,.08,.30),PAPER)

func _unit(p:Vector3) -> void:
	_face(p+Vector3(.22,-.285,.031),X*1.26,Y*.87,Color("783e51"))
	_box(p+Z*.235,Vector3(1.19,.79,.42),PAPER)
	for side in [-.44,.44]:
		var brace:=p+X*float(side)-Y*.43
		_box(brace+Z*.26,Vector3(.068,.062,.53),INK)
		_line(brace-Y*.31,brace+Z*.46,.044,STEEL)
	var fan:=p+Vector3(-.105,0.,.459)
	_face(fan,X*.61,Y*.61,STEEL)
	for j in 14:
		var a:=X.rotated(Z,TAU*j/14.)
		var b:=X.rotated(Z,TAU*(j+1)/14.)
		for r in [.16,.235,.306]:
			_line(fan+a*float(r)+Z*.02,fan+b*float(r)+Z*.02,.026,INK)
		if j%2==0:_line(fan+Z*.01,fan+a*.28+Z*.01,.02,SAND)
	_face(fan+Z*.043,X*.145,Y*.145,PAPER)
	_face(fan+X*.54+Y*.186,X*.172,Y*.061,RED)
	for j in 5:_face(fan+X*.55-Y*(j*.05),X*.153,Y*.022,STEEL)
	_wire(p+Vector3(.47,-.3,.22),p+Vector3(.91,.47,.12),.49,.033)

func _house(x:float,z:float,w:float,stories:int,wall:Color,door:Color,base_y:=0.) -> void:
	var p:=Vector3(x,base_y,z)
	var h:=1.03+stories*2.92
	var roof:=p+Y*h
	_box(p+Y*(h*.5-1.)-Z*2.45,Vector3(w,h+2.,4.9),wall)
	_box(roof-Y*.257+Z*.018,Vector3(w,.51,.04),wall.lerp(INK,.46))
	_box(roof-Z*2.18,Vector3(w+.43,.215,5.28),SAND)
	_box(roof+Z*.286+Y*.13,Vector3(w+.31,.112,.26),PAPER)
	for j in int(w/.28):
		_box(roof+Vector3(-w*.5+.12+j*.28,.21,.11),Vector3(.21,.071,.32),RUST.darkened(.18))
	# Flaked plaster at the plinth, split across strips with irregular edges.
	for j in 24:
		var extent:=rng.randf_range(1.29,1.96)
		_face(p+Vector3(w*((j+.5)/24.-.5),extent*.5,.016),X*(w/24.),Y*extent,PAPER.darkened(rng.randf_range(.015,.09)))
	for level in range(1,stories):
		var f:=p+Y*(2.62+level*2.92)
		for sign_x in [-1.,1.]:
			_window(f+X*float(sign_x)*w*.208,level%2==1)
		var u:=f+X*(.73 if level%2==0 else -.49)-Y*1.155
		_unit(u)
		var left:=f+X*(w*.5-.205)
		_line(left+Z*.083-Y*1.85,u+Z*.083-Y*.69,.066,INK)
		_line(u+Z*.083-Y*.69,u+Z*.083,.056,SAND)
	# Recessed door and step, canopy and inspection notices.
	var entry:=p+Y*2.21
	_box(entry+Z*.086,Vector3(1.91,3.02,.14),INK)
	_box(entry+Z*.168,Vector3(1.686,2.84,.065),door)
	_face(entry+Z*.217+Y*1.16,X*1.68,Y*.498,door.darkened(.34))
	_box(entry+Z*.237+Y*.55,Vector3(.60,.425,.05),INK)
	_face(entry+Z*.267+Y*.56,X*.43,Y*.295,STEEL)
	_box(entry+Vector3(-.718,-.224,.249),Vector3(.092,.35,.13),PAPER)
	_box(entry+Y*1.59+Z*.38,Vector3(2.47,.16,.83),RUST)
	for j in 3:
		_box(p+Vector3(0.,.735-j*.19,.37+j*.32),Vector3(2.01,.19,.58),SAND)
	for j in 10:
		var s:=p+Vector3(rng.randf_range(1.02,1.52)*(1 if j%2 else -1),rng.randf_range(1.37,3.51),.047+j*.002)
		var a:=X.rotated(Z,rng.randf_range(-.27,.27))
		var b:=a.rotated(Z,PI*.5)
		_face(s,a*.332,b*.452,[PAPER,RED,YOLK,SEA][j%4])
		_face(s+b*.086+Z*.005,a*.235,b*.062,INK)
		_face(s-b*.034+Z*.005,a*.217,b*.035,STEEL)
	var pipe:=p+Vector3(-w*.5+.141,0,.184)
	_box(pipe+Y*h*.5,Vector3(.157,h,.148),PAPER)
	for j in int(h/1.26):
		_box(pipe+Y*(.78+1.26*j),Vector3(.203,.083,.196),STEEL)
	var pole:=roof+Vector3(.69,0.,-.36)
	_line(pole,pole+Y*1.95,.051)
	var arm:=pole+Y*1.62
	_line(arm-X*.71,arm+X*.79,.05)
	for j in 6:
		var rod:=arm+X*(j*.24-.58)
		_line(rod-Y*.133-Z*.24,rod+Y*.133+Z*.24,.028)
	# Hairline cracks, and thin chisel-shaped islands of missing paint.
	for j in 17:
		var a:=p+Vector3(rng.randf_range(-w*.45,w*.45),rng.randf_range(1.96,h-.34),.012)
		for k in 5:
			var b:=a+Vector3(rng.randf_range(-.108,.1),-.118,.0)
			_line(a,b,rng.randf_range(.011,.039),wall.lerp(INK,.62))
			a=b

func _stairs(x:float,z:float) -> void:
	var p:=Vector3(x,0,z)
	_box(p+Y*3.1-Z*6.07,Vector3(2.81,8.5,1.03),SEA.darkened(.22))
	for i in 17:
		var a:=p-Y*.04+Y*.245*i-Z*.31*i
		_box(a,Vector3(2.76,.258,.33),SAND.darkened(.17))
		_box(a+Y*.122+Z*.159,Vector3(2.765,.057,.07),PAPER)
		if i%2==0:
			for s in [-1.,1.]:
				var base:=a+X*(1.185*float(s))
				_line(base,base+Y*1.03,.052)
				if i<16:
					_line(base+Y*1.03,base+Y*1.52-Z*.62,.09,STEEL)
					_line(base+Y*.57,base+Y*1.06-Z*.62,.036)
	_box(p+Vector3(.13,5.23,-5.43),Vector3(1.43,2.42,.16),RUST)
	_box(p+Vector3(.04,6.62,-5.18),Vector3(2.15,.16,1.18),PAPER)

func _escape(p:Vector3,w:float) -> void:
	# A narrow fire escape with a ladder, cantilever braces and striped canvas.
	_box(p+Z*.416,Vector3(w,.125,.868),STEEL)
	_box(p+Z*.858,Vector3(w,.078,.048),SAND)
	var balusters:=int(w/.30)
	for j in range(balusters+1):
		var post:=p+X*(w*(float(j)/balusters-.5))+Z*.838
		_line(post,post+Y*.85,.04,INK)
		if j%4==0:
			_line(post,post-Y*.59-Z*.78,.07,STEEL)
	for h in [.35,.84]:
		var rail:=p+Y*float(h)+Z*.844
		_line(rail-X*w*.5,rail+X*w*.5,.05,INK)
	for i in 9:
		var top:=p+Vector3(.24*(i-4),.07,.89)
		var corner:=top+Z*.725-Y*.385
		var c:=RUST if i%2==0 else PAPER
		_face((top+corner)*.5,X*.241,corner-top,c)
		_face(corner-Y*.086,X*.238,Y*.171,c.darkened(.19))
	var ladder:=p-X*(w*.5-.39)+Z*.526
	for side in [-1.,1.]:
		var a:=ladder+X*float(side)*.255
		_line(a-Y*.17,a+Y*3.1,.062,STEEL)
	for r in 10:
		var a:=ladder+Y*(r*.325)
		_line(a-X*.27,a+X*.27,.044,INK)

func _vine(p:Vector3,height:float) -> void:
	for j in 4:
		var start:=p+X*(j*.16-.21)+Z*.021*j
		var stride:=height*rng.randf_range(.52,.95)/12.
		for i in 12:
			var end:=start-Y*stride+X*rng.randf_range(-.065,.065)
			_line(start,end,.029,Color("656337"))
			var edge:=X.rotated(Z,rng.randf_range(-.93,.93))
			var perp:=edge.rotated(Z,PI*.5)
			var tone:=Color("45552d").lerp(Color("c6ba48"),rng.randf())
			_face(end+edge*.084,edge*.19,perp*.096,tone)
			_face(end-edge*.068+Z*.007,-edge*.11,perp*.146,tone.darkened(.18))
			start=end

func _bike(p:Vector3) -> void:
	var hub:=p+Y*.35
	var a:=hub-X*.562
	var b:=hub+X*.562
	for ctr in [a,b]:
		var c:Vector3=ctr
		for j in 18:
			var u:=X.rotated(Z,TAU*j/18.)*.342
			var v:=X.rotated(Z,TAU*(j+1)/18.)*.342
			_line(c+u,c+v,.046,INK)
			if j%3==0:_line(c,c+u,.014,STEEL)
	var seat:=hub-X*.193+Y*.47
	var fork:=hub+X*.423+Y*.443
	_line(a,hub,.041,RUST)
	_line(a,seat,.043,RUST)
	_line(seat,fork,.052,RUST)
	_line(hub,seat,.056,INK)
	_line(hub,fork,.064,RUST)
	_line(b,fork+Y*.19,.047,STEEL)
	_line(fork+Y*.19,fork+Y*.19-X*.22,.062,INK)
	_box(seat+Y*.046,Vector3(.29,.07,.174),INK)

func _service_wall() -> void:
	# Low-contrast intake bays. The existing orange datum stays visible below.
	var rim:=STEEL.lerp(SKY,.39)
	var slot:=rim.lerp(INK,.38)
	var enamel:=rim.lerp(SEA,.29)
	var lip:=enamel.lerp(PAPER,.18)
	for side in [-1.,1.]:
		var sill:=Vector3(side*3.43,2.035,.006)
		_face(sill,X*4.39,Y*1.44,slot)
		_face(sill+Z*.006,X*4.31,Y*1.36,rim)
		for bay in [-1.,1.]:
			var center:Vector3=sill+X*(bay*1.058)+Z*.012
			_face(center,X*2.008,Y*1.14,slot)
			for row in 5:
				var vane:=center+Y*(.431-.212*row)+Z*.013
				_face(vane,X*1.93,Y*.145-Z*.022,enamel)
				_face(vane-Y*.064+Z*.012,X*1.93,Y*.017,lip)
		_box(sill+Y*.729+Z*.013,Vector3(4.47,.065,.036),enamel)
		for i in 3:
			var slash:=sill+Vector3(side*(1.65+i*.162),-.841,.010)
			_face(slash,X*.097,Y*.123+X*(side*.071),RUST.lerp(YOLK,.48))
	# Port number, painted as a single stencil with broken corners.
	_face(Vector3(0,2.035,.008),X*1.94,Y*1.44,slot)
	_face(Vector3(0,2.035,.016),X*1.864,Y*1.36,rim)
	var paint:=PAPER.lerp(SEA,.24)
	for digit in 2:
		var p:=Vector3(-.356+.712*digit,2.035,.025)
		for n in [-1.,1.]:
			_face(p+Y*(n*.466),X*.484,Y*.118,paint)
			_face(p+Y*(n*.23)+X*.226,X*.126,Y*.408,paint)
		_face(p+X*-.226+Y*(.23*digit),X*.126,Y*(.888-.48*digit),paint)
		if digit==1:_face(p,X*.434,Y*.114,paint)
		for n in [-1.,1.]:
			_face(p+X*((2.*digit-1.)*.504)+Y*(n*.575),X*.049,Y*.049,lip)
