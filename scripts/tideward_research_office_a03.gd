extends RefCounted
## A03 presentation in native 768 x 512 map coordinates; never changes collision.
## Region footprints and doors are registered to the active A03 wall and sill anchors.
## The leading character's foot, not the camera, party tail or saved UI state, selects the room.

const CAMERA_WIDTH := 496.0
const MAP := Rect2(0,0,768,512)
const HALL := &"hall"
# Base already contains the window/counter/cabinet light bake. A small, smoothly
# feathered room exposure cue preserves those authored gradients and contact shadows.
const IDLE_DIM := 0.085
const DIM_INK := Color(0.09,0.14,0.18,1.0)
const FEATHER := 8.0
const EXIT_EAST := Vector2(768,217)
# Short east vestibule is on the outward side of the machine room's return wall.
const EAST_VESTIBULE := Rect2(689,202,79,28)
# North doors y224: planning/discussion/machine; south doors y316: tea/QA/support/reception.
# box = useable interior envelope; opening = surveyed clear width, not a new collider.
const REGIONS := [
	{"id":&"work","box":Rect2(33,115,300,109),"door":Rect2(172,220,32,8),"light":Rect2(35,110,291,108)},
	{"id":&"meeting","box":Rect2(335,115,135,109),"door":Rect2(387,220,33,8),"light":Rect2(340,110,126,108)},
	{"id":&"render","box":Rect2(477,115,267,109),"door":Rect2(558,220,38,8),"light":Rect2(479,110,263,108)},
	{"id":&"tea","box":Rect2(33,316,132,133),"door":Rect2(103,312,32,8),"light":Rect2(35,319,125,116)},
	{"id":&"qa","box":Rect2(168,316,240,133),"door":Rect2(336,312,32,8),"light":Rect2(173,319,233,116)},
	{"id":&"support","box":Rect2(412,316,97,104),"door":Rect2(439,312,38,8),"light":Rect2(418,319,88,94)},
	{"id":&"reception","box":Rect2(515,316,227,134),"door":Rect2(536,312,36,8),"light":Rect2(518,319,222,116)}
]
# Actual main hall and east doorway pocket: no fictitious doorway across the
# short east partition or support's south wall. Rooms and their seven cutouts are painted separately.
const HALL_FLOOR := [Rect2(33,224,654,92),Rect2(687,309,55,7),Rect2(689,202,57,27),Rect2(746,210,22,15)]
var active:StringName=HALL
var _present:=false
var _dim:Dictionary={}

static func applies(location:String,room:String)->bool:
	return location=="office" and room.is_empty()
static func region_at(feet:Vector2)->StringName:
	if EAST_VESTIBULE.has_point(feet): return HALL
	for spec:Dictionary in REGIONS:
		if spec.box.has_point(feet): return spec.id
	return HALL
func track(location:String,room:String,leader:Vector2,delta:float)->void:
	if not applies(location,room):
		_present=false
		active=HALL
		return
	active=region_at(leader)
	for spec:Dictionary in REGIONS:
		var id:StringName=spec.id
		var target:=0.0 if active==id else IDLE_DIM
		_dim[id]=move_toward(float(_dim.get(id,target)),target,clampf(delta,0.0,0.05)*0.35) if _present else target
	_present=true
static func map_point(point:Vector2,world_rect:Rect2,rectangle:Rect2)->Vector2:
	return rectangle.position+(point-world_rect.position)*rectangle.size/world_rect.size
static func map_rect(rect:Rect2,world_rect:Rect2,rectangle:Rect2)->Rect2:
	return Rect2(map_point(rect.position,world_rect,rectangle),rect.size*rectangle.size/world_rect.size)
static func outline(rect:Rect2,id:StringName,lighting:bool)->PackedVector2Array:
	var start:=rect.position
	var end:=rect.end
	if id==&"render":
		# One continuous concave surface: no fake light seam where the real entry vestibule cuts in.
		var sx:=685.0 if lighting else EAST_VESTIBULE.position.x
		var sy:=198.0 if lighting else EAST_VESTIBULE.position.y
		return PackedVector2Array([start,Vector2(end.x,start.y),Vector2(end.x,sy),Vector2(sx,sy),Vector2(sx,end.y),Vector2(start.x,end.y)])
	return PackedVector2Array([start,Vector2(end.x,start.y),end,Vector2(start.x,end.y)])
func draw_light(view:CanvasItem,camera:Rect2,surface:Rect2)->void:
	if not _present:return
	for spec:Dictionary in REGIONS:
		var amount:=float(_dim.get(spec.id,0.0))
		var patch:Rect2=spec.light
		if amount<0.003 or not camera.intersects(patch):continue
		var raw:=outline(patch,spec.id,true)
		var outer:=PackedVector2Array()
		var inner:=PackedVector2Array()
		var total:=raw.size()
		for i in total:
			var before:Vector2=(raw[i]-raw[(i+total-1)%total]).normalized()
			var after:Vector2=(raw[(i+1)%total]-raw[i]).normalized()
			var inward:=Vector2(-before.y,before.x)+Vector2(-after.y,after.x)
			outer.append(map_point(raw[i],camera,surface))
			inner.append(map_point(raw[i]+inward*FEATHER,camera,surface))
		view.draw_colored_polygon(inner,Color(DIM_INK,amount))
		var colors:=PackedColorArray([Color(DIM_INK,0),Color(DIM_INK,0),Color(DIM_INK,amount),Color(DIM_INK,amount)])
		for j in total:
			var nxt:=(j+1)%total
			view.draw_primitive(PackedVector2Array([outer[j],outer[nxt],inner[nxt],inner[j]]),colors,PackedVector2Array())
func entity_tint(feet:Vector2)->Color:
	if not _present:return Color.WHITE
	var amount:=float(_dim.get(region_at(feet),0.0))
	return Color(1.0-amount*0.81,1.0-amount*0.65,1.0-amount*0.51)
func draw_plan(view:CanvasItem,slot:Rect2,leader:Vector2)->void:
	var zoom:=minf(slot.size.x/MAP.size.x,slot.size.y/MAP.size.y)
	var size:=(MAP.size*zoom).floor()
	var canvas:=Rect2((slot.get_center()-size*0.5).round(),size)
	view.draw_rect(canvas,Color("242526"))
	for hall:Rect2 in HALL_FLOOR:
		var r:=map_rect(hall,MAP,canvas);view.draw_rect(Rect2(r.position.round(),r.size.ceil()),Color("897462"))
	for spec:Dictionary in REGIONS:
		var poly:=PackedVector2Array()
		for p:Vector2 in outline(spec.box,spec.id,false):poly.append(map_point(p,MAP,canvas).round())
		var selected:bool=spec.id==active
		view.draw_colored_polygon(poly,Color("c1a17c") if selected else Color("756e63"))
		poly.append(poly[0])
		view.draw_polyline(poly,Color("e3c5a0") if selected else Color("978771"),1.0)
	for spec:Dictionary in REGIONS:
		var doorway:=map_rect(spec.door,MAP,canvas)
		view.draw_rect(Rect2(doorway.position.round(),Vector2(maxf(2,roundf(doorway.size.x)),maxf(2,roundf(doorway.size.y)))),Color("b39c7e"))
	var exit_point:=map_point(EXIT_EAST,MAP,canvas).round()
	view.draw_rect(Rect2(exit_point+Vector2(1,-4),Vector2(6,9)),Color("181c19"))
	view.draw_rect(Rect2(exit_point+Vector2(2,-3),Vector2(5,7)),Color("b7cfa2"))
	view.draw_rect(Rect2(exit_point+Vector2(3,-2),Vector2(4,5)),Color("33463b"))
	var player:=map_point(leader,MAP,canvas).round().clamp(canvas.position+Vector2(3,3),canvas.end-Vector2(3,3))
	view.draw_rect(Rect2(player-Vector2(3,3),Vector2(7,7)),Color("fff2d8"))
	view.draw_rect(Rect2(player-Vector2(2,2),Vector2(4,4)),Color("b5412b"))
