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
var title:=""
var color:=RED
var close:=false
var physical:=false
var serif:Font=SystemFont.new()
var execution:=false
var plate:=preload("res://code/comic_frame.gd").new()
var screen:=ShaderMaterial.new()

var head_id:=-1

func setup(context):
	game=context
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(serif as SystemFont).font_names=["Microsoft YaHei","SimHei","Noto Sans CJK SC"]
	(serif as SystemFont).font_weight=900
	if OS.has_feature("web"):serif=preload("res://fonts/Port09UI.ttf")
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
	screen.shader=preload("res://code/reaction.gdshader")
	plate.material=screen
	plate.texture=view.get_texture()
	plate.show_behind_parent=true
	add_child(plate)
	var skull:Skeleton3D=game.hero.skeleton
	head_id=skull.find_bone("head")
	clear()

func clear():
	execution=false
	plate.hide()
	hide()
	if view:view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	timer=0

func cut(word:String,_line:String,kind:int=0):
	if not game.show_panels:return
	execution=false
	plate.hide()
	title=word
	close=kind!=0
	physical=kind==2
	color=GOLD if physical else (JADE if close else RED)
	timer=0.
	span=.625 if physical else (.65 if close else .66)
	show()
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	align_camera(0.)
	queue_redraw()

# During an execution the left panel tracks the live mask as the torso
# twists. The opposite camera picks up the opponent later in the movement.
func portrait(toss:bool):
	if not game.show_panels:return
	execution=true
	title=""
	close=false
	physical=false
	timer=0.
	span=1.04 if toss else .63
	screen.set_shader_parameter("stock",Color("ff4956"))
	screen.set_shader_parameter("direction",-1.)
	screen.set_shader_parameter("stress",1.)
	plate.show()
	show()
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	align_camera(0.)
	queue_redraw()

func align_portrait(t:float):
	var sk:Skeleton3D=game.hero.skeleton
	# Aim at the mask itself. Pan across it from above the raised glove.
	var skull:=sk.global_transform*sk.get_bone_global_pose(head_id)
	var focus:=skull*Vector3(-.093,0.,-.087)
	var axes:=skull.basis.orthonormalized()
	var pan:=smoothstep(.0,.88,t)
	lens.global_position=focus+axes*Vector3(-.34+.26*pan,.42-.65*pan,-.91+.19*pan)
	lens.look_at(focus+axes.y*.034,-axes.x)
	lens.rotate_object_local(Vector3.FORWARD,.155-.25*pan)
	lens.fov=26.-4.*pan
	var slide:=smoothstep(.0,.10,t)*(1.-smoothstep(.78,1.,t))
	var w:=minf(size.x*.336,size.y*.60)
	var h:=w*.426
	var pts:=PackedVector2Array([Vector2(-.1*w,.14*h),Vector2(w,0.),Vector2(.83*w,h*.82),Vector2(-.1*w,h)])
	var uv:=PackedVector2Array()
	for v in pts:uv.append(Vector2((.11+v.x/w)*.88*view.size.x,(.04+v.y/h*.92)*view.size.y))
	plate.polygon=pts
	plate.uv=uv
	plate.position=Vector2(-(1.-slide)*1.07*w,size.y*.195+13.*(1.-pan))
	screen.set_shader_parameter("progress",t)

func align_camera(p:float):
	if execution:
		align_portrait(p)
		return
	var head:Vector3=game.hero.point("head")
	var forward:Vector3=-game.player.global_basis.z
	var side:Vector3=game.player.global_basis.x
	var aim:=head+Vector3.UP*.059+forward*.062
	var to:=aim+forward*(.99-.18*p)+side*(.42-.42*p)+Vector3.UP*(.046+.044*p)
	lens.fov=27.
	if close:
		to=aim+forward*(1.08-.20*p)-side*(.75-.44*p)+Vector3.UP*.05
		lens.fov=33.
	if physical:
		var hands:Vector3=(game.hero.point("hand_l")+game.hero.point("hand_r"))*.5
		aim=aim.lerp(hands,.38)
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
	if execution:
		draw_set_transform(plate.position)
		var corners:=plate.polygon
		for i in 4:
			var a:=corners[i]
			var b:=corners[(i+1)%4]
			draw_line(a,b,BLACK,14.,true)
			draw_line(a,b,WHITE,4.,true)
		var at:=corners[1]
		chip(at+Vector2(-48,-4),at+Vector2(22,-12),at+Vector2(-29,59),BLACK)
		chip(at+Vector2(-41,-5),at+Vector2(16,-9),at+Vector2(-20,21),RED)
		for i in 3:
			var end:=corners[2]+Vector2(-i*12.,14.+i*4.)
			draw_line(end,end-Vector2(105.-i*15.,-9.),RED if not i else BLACK,4.-i,true)
		draw_set_transform(Vector2.ZERO)
		return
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
	# Keep the single ink glyph on the outside edge, away from the live face.
	var center:=Vector2(w*(.784 if close else .216),h*.55)
	draw_set_transform(at+center.rotated(skew),-.13,Vector2.ONE*(w/475.))
	for layer in [true,false]:
		var base:=Vector2(-43,43) if layer else Vector2(-49,36)
		draw_string_outline(serif,base,title,HORIZONTAL_ALIGNMENT_LEFT,-1,97,13,BLACK)
		draw_string(serif,base,title,HORIZONTAL_ALIGNMENT_LEFT,-1,97,color if layer else WHITE)
	draw_set_transform(Vector2.ZERO)
