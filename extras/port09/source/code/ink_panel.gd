extends Control
## A second camera observes the same live Skeleton3D. Never copy the previous frame.
const BLACK=Color("0c1825")
const WHITE=Color("fff1ce")
const JADE=Color("53dcca")
const RED=Color("f64c51")
const GOLD=Color("ffb332")
var game
var view:SubViewport
var lens:Camera3D
var timer:=0.0
var span:=0.0
var caption:=""
var title:=""
var color:=RED
var close:=false
var physical:=false
var font:Font=SystemFont.new()
var serif:Font=SystemFont.new()

func setup(context):
	game=context
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(font as SystemFont).font_names=["Bahnschrift","Segoe UI"]
	(font as SystemFont).font_weight=900
	(serif as SystemFont).font_names=["Microsoft YaHei","SimHei"]
	(serif as SystemFont).font_weight=900
	if OS.has_feature("web"):
		font=preload("res://fonts/Port09UI.ttf")
		serif=preload("res://fonts/Port09UI.ttf")
	view=SubViewport.new()
	view.size=Vector2i(720,322)
	view.transparent_bg=true
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	view.msaa_3d=Viewport.MSAA_2X
	add_child(view)
	lens=Camera3D.new()
	lens.cull_mask=2
	lens.near=.035
	lens.far=5.
	view.add_child(lens)
	lens.current=true
	game.hero.body.layers=3
	clear()

func clear():
	hide()
	if view:view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	timer=0

func cut(word:String,line:String,kind:int=0):
	if not game.show_panels:return
	title=word
	caption=line
	close=kind!=0
	physical=kind==2
	color=GOLD if physical else (JADE if close else RED)
	timer=0.
	span=.625 if physical else (.65 if close else .66)
	show()
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	align_camera(0.)
	queue_redraw()

func align_camera(p:float):
	var head:Vector3=game.hero.point("head")
	var forward:Vector3=-game.player.global_basis.z
	var side:Vector3=game.player.global_basis.x
	var aim:=head+Vector3.UP*.059+forward*.062
	var to:=aim+forward*(.99-.18*p)+side*(.42-.42*p)+Vector3.UP*(.046+.044*p)
	lens.fov=30.
	if close:
		to=aim+forward*(1.08-.20*p)-side*(.75-.44*p)+Vector3.UP*.05
		lens.fov=33.
	if physical:
		var hands:Vector3=(game.hero.point("hand_l")+game.hero.point("hand_r"))*.5
		aim=aim.lerp(hands,.26)
		to=aim+forward*1.28+side*(.94-.85*p)+Vector3.UP*(.11-.16*p)
		lens.fov=32.
	lens.global_position=to
	lens.look_at(aim)
	lens.rotate_object_local(Vector3.FORWARD,(-.12 if close else .08)+p*.065)

func _process(dt):
	if not visible or not game or game.paused:return
	timer+=dt
	if timer>=span:
		clear()
		return
	align_camera(timer/span)
	queue_redraw()

func chip(a:Vector2,b:Vector2,c:Vector2,paint:Color):
	draw_colored_polygon(PackedVector2Array([a,b,c]),paint)

func _draw():
	if not visible or not game:return
	var t:=timer/span
	var open:=smoothstep(0.,.13,t)*(1.-smoothstep(.78,1.,t))
	var w:=size.x*.355
	w=minf(w,size.y*.656)
	var h:=w*.42
	var at:=Vector2(-w*(1.-open)-13.,size.y*.202+(1.-t)*19)
	if close:at.x=size.x-w*open+13.
	var skew:=-.063 if not close else .057
	draw_set_transform(at,skew)
	var dx:=70.0
	var frame:=PackedVector2Array([Vector2(0,0),Vector2(w,0),Vector2(w-dx,h),Vector2(-dx,h)])
	if close:frame=PackedVector2Array([Vector2(dx,0),Vector2(w+dx,0),Vector2(w,h),Vector2(0,h)])
	var strip:=PackedVector2Array()
	for vertex in frame:strip.append(vertex+Vector2(0.,8.))
	draw_colored_polygon(strip,BLACK)
	draw_colored_polygon(frame,color)
	for i in 34:
		var k:float=fmod(i*.618+t*.11,1.)
		var s:float=i*1.97
		var start:=frame[0].lerp(frame[3],k)
		if i%2==0:start=frame[1].lerp(frame[2],k)
		var dir:=1 if i%2==1 else -1
		chip(start,start+Vector2(0,2.8+1.8*cos(s)),start+Vector2(dir*w*(.25+.19*sin(s+t*3.)),(.5-k)*h*.32),Color(BLACK,.72 if i%3 else .24))
	var uv:=PackedVector2Array()
	for vertex in frame:uv.append(Vector2((vertex.x+dx)/(w+dx*2.),vertex.y/h))
	draw_polygon(frame,PackedColorArray([Color.WHITE]),uv,view.get_texture())
	for i in 4:
		draw_line(frame[i],frame[(i+1)%4],BLACK,10.,true)
		draw_line(frame[i],frame[(i+1)%4],WHITE,3.,true)
	var tx:=w-182. if close else 46.
	draw_set_transform(at+Vector2(tx,h*.18),-.13)
	for layer in [true,false]:
		var base:=Vector2(0,119) if layer else Vector2(-6,112)
		draw_string_outline(serif,base,title,HORIZONTAL_ALIGNMENT_LEFT,-1,97,13,BLACK)
		draw_string(serif,base,title,HORIZONTAL_ALIGNMENT_LEFT,-1,97,color if layer else WHITE)
	draw_rect(Rect2(-6,127,172,35),BLACK)
	draw_string(font,Vector2(6,152),caption,HORIZONTAL_ALIGNMENT_LEFT,-1,22,WHITE)
	draw_set_transform(Vector2.ZERO)
