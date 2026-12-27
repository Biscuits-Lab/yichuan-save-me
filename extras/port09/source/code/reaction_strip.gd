extends Control
## The reaction angle is a live render of just the primary opponent. The hero
## and the hit can share a beat without cropping the action in the main view.
const GRAPHIC:=preload("res://code/reaction.gdshader")
const INK:=Color("0a1323")
const PAPER:=Color("fff3d8")
const FLAME:=Color("fc593b")
const REEF:=Color("4ad8ce")
const PINK:=Color("fa435d")
const PLATE:=Vector2i(720,448)
const BODY_MASK:=4
var game
var actor
var prior_layers:=1
var view:=SubViewport.new()
var eye:=Camera3D.new()
var frame:=Polygon2D.new()
var screen:=ShaderMaterial.new()
var headline:Font=SystemFont.new()
var elapsed:=0.
var life:=0.
var cooldown:=0.
var side:=1.
var lift:=false
var slam:=false
var last:=false
var pair_hit:=false
var kick:=false
var mark:="砰"
var paint:=FLAME
var follow:=Vector3.ZERO
var head_id:=-1
var head_forward:=Vector3.FORWARD
var orientation:=Vector3.ZERO
var spine_id:=-1
var eyes:=Vector2i(-1,-1)
var corners:=PackedVector2Array()
var origin:=Vector2.ZERO
var extent:=Vector2.ZERO
var tilt:=0.
var right_edge:=false

func setup(context):
	game=context
	process_priority=90
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(headline as SystemFont).font_names=["Microsoft YaHei","SimHei","Noto Sans CJK SC"]
	(headline as SystemFont).font_weight=900
	if OS.has_feature("web"):
		headline=preload("res://fonts/Port09UI.ttf")
	view.size=PLATE
	view.transparent_bg=true
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	view.msaa_3d=Viewport.MSAA_2X
	add_child(view)
	eye.cull_mask=BODY_MASK
	eye.near=.04
	eye.far=5.
	view.add_child(eye)
	eye.current=true
	screen.shader=GRAPHIC
	frame.material=screen
	frame.texture=view.get_texture()
	frame.show_behind_parent=true
	add_child(frame)
	clear()

func finish():
	if is_instance_valid(actor) and is_instance_valid(actor.rig):
		actor.rig.body.layers=prior_layers
	actor=null
	view.render_target_update_mode=SubViewport.UPDATE_DISABLED
	hide()

func clear():
	finish()
	cooldown=0.

func watch(bot):
	# Cache an anatomical forward vector from the neutral pose, not the hit frame.
	var sk:Skeleton3D=bot.rig.skeleton
	var bone:=sk.find_bone("head")
	if bone<0:return
	var base:Basis=(sk.global_basis*sk.get_bone_global_pose(bone).basis).orthonormalized()
	bot.set_meta("local_face",base.inverse()*-bot.global_basis.z)

func react(bot,move:int,second:bool,accent:=false,duet:=false):
	if not game.show_panels or not game.show_reactions or not is_instance_valid(bot):return
	var final_blow:bool=bot.down and (game.end==1 or bot.champion or duet)
	if not duet and not final_blow:
		# Hold the current drawing through a rapid flurry instead of flickering targets.
		if cooldown>0. or (visible and elapsed<.265):return
		if move==14 and not second and not bot.down:return
		if not (bot.down or move in [4,5,6,8,14] or (accent and move in [9,13]) or (move in [2,12,15] and bot.champion)):return
	finish()
	actor=bot
	prior_layers=bot.rig.body.layers
	bot.rig.body.layers=prior_layers|BODY_MASK
	bot.rig.silhouette(false)
	var sk:Skeleton3D=bot.rig.skeleton
	head_id=sk.find_bone("head")
	spine_id=sk.find_bone("spine_03")
	eyes=Vector2i(sk.find_bone("eyeL"),sk.find_bone("eyeR"))
	head_forward=bot.get_meta("local_face",Vector3.FORWARD)
	lift=move in [6,9]
	slam=move==8
	kick=move>=11 or slam or (duet and second)
	last=final_blow
	pair_hit=duet
	side=-1. if kick or lift else 1.
	right_edge=game.panels.visible and not game.panels.close
	mark="轰" if last or move in [4,8] else ("嘭" if kick else "砰")
	paint=PINK if last else (REEF if lift or slam else FLAME)
	elapsed=0.
	life=.68 if last else (.49 if bot.down or slam else (.33 if duet else .405))
	cooldown=.38 if duet else (.54 if lift or move==4 else .67)
	screen.set_shader_parameter("stock",paint)
	screen.set_shader_parameter("direction",side)
	screen.set_shader_parameter("stress",1. if bot.champion else 0.)
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	show()
	compose(0.,0.)

func anchor(index:int,h:float)->Vector3:
	if index<0:return actor.aim(h)
	var sk:Skeleton3D=actor.rig.skeleton
	return sk.global_transform*sk.get_bone_global_pose(index).origin

func compose(t:float,dt:float):
	var head:=anchor(head_id,1.86)
	var pear:bool=eyes.x>=0 and eyes.y>=0 and actor.champion
	var front:Vector3=-actor.global_basis.z
	var across:Vector3=actor.global_basis.x
	var scale_factor:float=actor.rig.scale.x
	var punch_t:=1.-pow(1.-t,3.)
	var normal:=front
	if head_id>=0:
		var sk:Skeleton3D=actor.rig.skeleton
		normal=(sk.global_basis*sk.get_bone_global_pose(head_id).basis*head_forward).normalized()
	# GoldPear's head pivot sits low on the neck. Follow the raised eyes even during a backflip.
	if pear:
		var eyes_center:=.5*(anchor(eyes.x,1.88)+anchor(eyes.y,1.88))
		follow=head.lerp(eyes_center,.82)-Vector3.UP*.021*scale_factor
	else:
		follow=head.lerp(anchor(spine_id,1.51),.13 if lift or slam or pair_hit else .19)+normal*.067*scale_factor
		if pair_hit and not kick:follow+=Vector3.UP*.058*scale_factor
	var axis:=front*(1.02+.13*t)+across*side*(.77-.45*punch_t)
	var rise:float=(.51+.20*t if lift or last else (-.14 if not kick else .12))
	var dist:=1.02-.12*sin(PI*punch_t)+(.24*t if last else 0.)
	var track:=(axis*.44+normal*.86 if pear else axis*.53+normal*.65)+Vector3.UP*rise*.57
	track.y=clampf(track.y,-.78,.96)
	if track.length_squared()<.45:track=axis
	orientation=orientation.lerp(track.normalized(),1. if dt==0 else 1.-exp(-dt*17.))
	eye.global_position=follow+orientation.normalized()*dist*(1.21 if pear else 1.28)*scale_factor
	eye.fov=(43. if lift or slam or not kick else 38.)+(6. if last else 2.)*t
	eye.look_at(follow+across*(-.023 if right_edge else .023)*scale_factor)
	eye.rotate_object_local(Vector3.FORWARD,side*(.22-.29*punch_t+.04*sin(PI*t)))
	screen.set_shader_parameter("progress",t)
	var enter:=smoothstep(0.,.081,t)*(1.-smoothstep(.78,1.,t))
	var w:=minf(size.x*.348,size.y*.63)*(1. if last else (.91 if lift or kick else .94))
	if pair_hit and lift and last:w*=.73
	var h:=w*(.675 if lift or slam else (.495 if not kick and not last else .582))
	var skew:=w*(.19 if not slam else .10)
	var slope:=h*(.16 if lift else (-.135 if kick else .085))
	extent=Vector2(w,h)
	origin=Vector2(-w*(1.-enter)-5.,size.y*(.225 if not pair_hit else .278)+h*(.105-.085*punch_t))
	if pair_hit and lift and last:origin.y=size.y*(.12+.085*t)
	tilt=-.028 if kick else .048
	if right_edge:
		origin.x=size.x-w*enter+5.
		tilt=-tilt
		corners=PackedVector2Array([Vector2(skew,0),Vector2(w+skew,slope),Vector2(w,h),Vector2(0,h-slope)])
	else:
		corners=PackedVector2Array([Vector2(-skew,slope),Vector2(w,0),Vector2(w-skew,h-slope),Vector2(0,h)])
	var uv:=PackedVector2Array()
	var ratio:=maxf(1.035*w,(h+absf(slope))*1.61)
	for vert in corners:
		var u:=.5+(vert.x-w*.5)/ratio
		uv.append(Vector2(u*PLATE.x,(.5+(vert.y-h*.5)*1.607/ratio)*PLATE.y))
	frame.polygon=corners
	frame.uv=uv
	frame.position=origin
	frame.rotation=tilt
	queue_redraw()

func _process(dt:float):
	if game==null or game.paused:return
	cooldown=maxf(cooldown-dt,0.)
	if not visible:return
	elapsed+=dt
	if elapsed>=life or not is_instance_valid(actor) or not game.show_panels or not game.show_reactions:
		finish()
		return
	compose(elapsed/life,dt)

func _draw():
	if not visible or corners.is_empty():return
	draw_set_transform(origin,tilt)
	var t:=elapsed/life
	for j in 4:
		var a:=corners[j]
		var b:=corners[(j+1)%4]
		draw_line(a,b,INK,13.,true)
		draw_line(a,b,PAPER,4.,true)
		var line:=(b-a).normalized()
		draw_line(a+line*11.,a.lerp(b,.36),paint,2.,true)
	# Wedges follow the lip of the panel. No full-screen flash.
	var pivot:=corners[0] if right_edge else corners[1]
	var dir:=-1. if right_edge else 1.
	for j in 5:
		var v:=Vector2(dir,-.62+.19*j)
		var p:=pivot-Vector2(dir*25,0)+Vector2(0,j*6.)
		var end:=p+v*(27.+42.*absf(cos(j*3.71))+t*18.)
		draw_colored_polygon(PackedVector2Array([p,end,p+Vector2(0,7)]),INK)
	var place:=Vector2(extent.x*(.64 if right_edge else .115),extent.y*.74)
	var k:=extent.x/518.*(1.0+.16*sin(PI*smoothstep(0.,.4,t)))
	draw_set_transform(origin+place.rotated(tilt),-.20+.105*t,Vector2(k,k))
	var base:=Vector2(-7,21)
	draw_string_outline(headline,base+Vector2(6,9),mark,HORIZONTAL_ALIGNMENT_LEFT,-1,118,18,INK)
	draw_string(headline,base+Vector2(6,9),mark,HORIZONTAL_ALIGNMENT_LEFT,-1,118,paint)
	draw_string_outline(headline,base,mark,HORIZONTAL_ALIGNMENT_LEFT,-1,118,10,INK)
	draw_string(headline,base,mark,HORIZONTAL_ALIGNMENT_LEFT,-1,118,PAPER)
	draw_set_transform(Vector2.ZERO)
