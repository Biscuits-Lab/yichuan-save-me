extends Control
## The reaction angle is a live render of just the primary opponent. The hero
## and the hit can share a beat without cropping the action in the main view.
const GRAPHIC:=preload("res://code/reaction.gdshader")
const INK:=Color("0a1323")
const PAPER:=Color("fff3d8")
const FLAME:=Color("fc593b")
const REEF:=Color("4ad8ce")
const PINK:=Color("fa435d")
const GOLD:=Color("ffb533")
const PLATE:=Vector2i(720,448)
const BODY_MASK:=4
var game
var actor
var prior_layers:=1
var eyes:=Vector2i(-1,-1)
var view:=SubViewport.new()
var eye:=Camera3D.new()
var frame:=preload("res://code/comic_frame.gd").new()
var screen:=ShaderMaterial.new()
var spark:=PackedVector2Array([
	Vector2(-44,0),Vector2(-7,-5),Vector2(1,-24),Vector2(8,-6),
	Vector2(55,0),Vector2(8,5),Vector2(0,27),Vector2(-8,6)])
var elapsed:=0.
var life:=0.
var cooldown:=0.
var side:=1.
var lift:=false
var slam:=false
var last:=false
var pair_hit:=false
var kick:=false
var paint:=FLAME
var follow:=Vector3.ZERO
var head_id:=-1
var head_forward:=Vector3.FORWARD
var orientation:=Vector3.ZERO
var spine_id:=-1
var corners:=PackedVector2Array()
var origin:=Vector2.ZERO
var extent:=Vector2.ZERO
var tilt:=0.
var right_edge:=false
var next_right:=false
var beat_active:=false
var on_time:=false
var execution:=false

func setup(context):
	game=context
	process_priority=90
	mouse_filter=MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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
		game.shatter.release_panel()
	actor=null
	execution=false
	beat_active=false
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

# Every resolved rhythm strike gets a fresh shot, including repeated jabs.
# Keep the L/R sequence through the route and target-change clears.
func beat_hit(bot,move:int,perfect:bool):
	react(bot,move,false,perfect,true,true)

func react(bot,move:int,second:bool,accent:=false,duet:=false,rhythm:=false):
	if not game.show_panels or not game.show_reactions or not is_instance_valid(bot):return
	var final_blow:bool=bot.down and (game.end==1 or bot.champion or duet)
	if not duet and not final_blow:
		# Hold the current drawing through a rapid flurry instead of flickering targets.
		if (cooldown>0. or (visible and elapsed<.265)) and not (accent and move==11):return
		if move==14 and not second and not bot.down:return
		if not (bot.down or move in [4,5,6,8,14] or (accent and move in [9,11,13]) or (move in [2,12,15] and bot.champion)):return
	finish()
	actor=bot
	prior_layers=bot.rig.body.layers
	bot.rig.body.layers=prior_layers|BODY_MASK
	bot.rig.silhouette(false)
	var sk:Skeleton3D=bot.rig.skeleton
	eyes=Vector2i(sk.find_bone("eyeL"),sk.find_bone("eyeR"))
	head_id=sk.find_bone("head")
	spine_id=sk.find_bone("spine_03")
	head_forward=bot.get_meta("local_face",Vector3.FORWARD)
	lift=move in [6,9]
	slam=move==8
	kick=move>=11 or slam or (duet and second)
	last=final_blow
	pair_hit=duet
	side=-1. if kick or lift else 1.
	right_edge=game.panels.visible and not game.panels.close
	paint=PINK if last else (REEF if lift or slam else FLAME)
	elapsed=0.
	life=.68 if last else (.49 if bot.down or slam else (.33 if duet else .405))
	cooldown=.38 if duet else (.54 if lift or move==4 else .67)
	if rhythm:
		beat_active=true
		on_time=accent
		right_edge=next_right
		next_right=not next_right
		side=-1. if right_edge else 1.
		life=.805 if on_time else .755
		cooldown=life
		paint=GOLD if on_time else REEF
		# Finish a same-edge wind-up on impact, leaving the opposite side alone.
		if game.panels.visible and game.panels.close==right_edge:game.panels.clear()
	screen.set_shader_parameter("stock",paint)
	screen.set_shader_parameter("direction",side)
	screen.set_shader_parameter("stress",1. if bot.champion or (rhythm and on_time) else 0.)
	view.render_target_update_mode=SubViewport.UPDATE_ALWAYS
	show()
	compose(0.,0.)

func portrait(bot,toss:bool):
	if not game.show_panels or not game.show_reactions:return
	react(bot,4 if toss else 13,false,true,true)
	if not visible:return
	execution=true
	right_edge=true
	side=1.
	life=.87 if toss else .56
	paint=Color("ebbb74")
	screen.set_shader_parameter("stock",paint)
	screen.set_shader_parameter("direction",side)
	screen.set_shader_parameter("stress",1.)
	compose(0.,0.)

func anchor(index:int,h:float)->Vector3:
	if index<0:return actor.aim(h)
	var sk:Skeleton3D=actor.rig.skeleton
	return sk.global_transform*sk.get_bone_global_pose(index).origin

func compose(t:float,dt:float):
	var head:=anchor(head_id,1.86)
	var chest:=anchor(spine_id,1.51)
	var front:Vector3=-actor.global_basis.z
	var across:Vector3=actor.global_basis.x
	var scale_factor:float=actor.rig.scale.x
	var punch_t:=1.-pow(1.-t,3.)
	var normal:=front
	if head_id>=0:
		var sk:Skeleton3D=actor.rig.skeleton
		normal=(sk.global_basis*sk.get_bone_global_pose(head_id).basis*head_forward).normalized()
	var look:=head.lerp(chest,.13 if lift or slam or pair_hit else .19)+normal*.067*scale_factor
	if pair_hit and not kick:look+=Vector3.UP*.058*scale_factor
	if beat_active:
		# Track the animated skull, even when a launcher whips the body away.
		look=head.lerp(chest,.093)+normal*.069*scale_factor
	if last and not actor.rig.body.visible:
		# The normal skeleton stays on the floor after the shell has separated.
		# Track the real piece in this viewport until the comic strip slips out.
		for part in game.shatter.debris:
			if part.owner_id==actor.get_instance_id() and part.anchor==&"head":
				look=part.center
				break
	if actor.champion and eyes.x>=0 and eyes.y>=0:
		look=head.lerp(.5*(anchor(eyes.x,1.88)+anchor(eyes.y,1.88)),.82)-Vector3.UP*.021*scale_factor
	follow=look
	var axis:=front*(1.02+.13*t)+across*side*(.77-.45*punch_t)
	var rise:float=(.51+.20*t if lift or last else (-.14 if not kick else .12))
	var dist:=1.02-.12*sin(PI*punch_t)+(.24*t if last else 0.)
	var track:=axis*.53+normal*.65+Vector3.UP*rise*.57
	if beat_active:
		# Snap in on the accent and ease back along a shallow orbit.
		var snap:=smoothstep(0.,.14,t)*(1.-smoothstep(.14,.89,t))
		var orbit:=.61-.73*punch_t if kick else .48-.59*punch_t
		var angle:=.37 if lift or slam else (-.21 if kick else .09)
		track=normal*.72+front*.40+across*side*orbit+Vector3.UP*(angle-.15*punch_t)
		dist=.91-(.17 if on_time else .126)*snap+.048*t
	if execution and head_id>=0 and not actor.champion:
		# The head pivot is at the neck. Follow the face plate in bone space
		# so the crop stays on the eyes even when the skull is upside down.
		var bones:Skeleton3D=actor.rig.skeleton
		var skull:=bones.global_transform*bones.get_bone_global_pose(head_id)
		follow=skull*Vector3(.01,-.092,-.148)
		var basis:=skull.basis.orthonormalized()
		track=basis*Vector3(.60-.85*punch_t,-.98,.065)
		dist=.86-.10*punch_t
	track.y=clampf(track.y,-.78,.96)
	if track.length_squared()<.45:track=axis
	orientation=orientation.lerp(track.normalized(),1. if dt==0 else 1.-exp(-dt*17.))
	eye.global_position=follow+orientation.normalized()*dist*1.28*scale_factor
	eye.fov=(43. if lift or slam or not kick else 38.)+(6. if last else 2.)*t
	if execution:eye.fov=33.-t*3.5
	if beat_active:eye.fov=(32. if on_time else 34.)+3.*t
	eye.look_at(follow+across*(-.023 if right_edge else .023)*scale_factor)
	eye.rotate_object_local(Vector3.FORWARD,side*(.22-.29*punch_t+.04*sin(PI*t)))
	screen.set_shader_parameter("progress",t)
	var enter:=smoothstep(0.,.081,t)*(1.-smoothstep(.78,1.,t))
	if beat_active:enter=smoothstep(0.,.084,t)*(1.-smoothstep(.855,1.,t))
	var w:=minf(size.x*.348,size.y*.63)*(1. if last else (.91 if lift or kick else .94))
	# Leave the launched body visible as it travels into the left of frame.
	if pair_hit and lift and last:w*=.73
	var h:=w*(.675 if lift or slam else (.495 if not kick and not last else .582))
	var skew:=w*(.19 if not slam else .10)
	var slope:=h*(.16 if lift else (-.135 if kick else .085))
	extent=Vector2(w,h)
	origin=Vector2(-w*(1.-enter)-5.,size.y*(.225 if not pair_hit else .278)+h*(.105-.085*punch_t))
	if pair_hit and lift and last:
		origin.y=size.y*(.12+.085*t)
	tilt=-.028 if kick else .048
	if beat_active:
		# At 720p the left cut starts below vitals, the right ends above SSS.
		# Keep a full central lane for the fighter silhouette and the beat rail.
		var bounds:=beat_bounds()
		w=bounds.size.x-16.
		h=w*.493
		skew=w*(.16 if kick else .116)
		slope=h*(-.078 if kick or slam else .078)
		tilt=.026 if kick or slam else -.021
		extent=Vector2(w,h)
		origin=Vector2(-w*(1.-enter)-5.,bounds.position.y+27.+(1.-punch_t)*3.)
	if execution:
		w=minf(size.x*.314,size.y*.565)
		h=w*.43
		extent=Vector2(w,h)
		origin.y=size.y*.151+12.*punch_t
		skew=w*.16
		slope=h*.18
		tilt=-.048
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

# Stable at full width while entering/exiting so enemy health labels do not
# chase the animation. Normal combat panels retain their independent layout.
func beat_bounds()->Rect2:
	if not beat_active or not visible:return Rect2()
	var width:=minf(size.x*.268,size.y*.478)+16.
	var height:=(width-16.)*.493+56.
	var y:=size.y*.218
	if right_edge:return Rect2(size.x-width,size.y*.435-height,width,height)
	return Rect2(0.,y,width,height)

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
		if beat_active:
			p.y+=19.
			v*=.46
		var end:=p+v*(27.+42.*absf(cos(j*3.71))+t*18.)
		draw_colored_polygon(PackedVector2Array([p,end,p+Vector2(0,7)]),INK)
	if beat_active and on_time:
		# A second, offset gold print follows the leading diagonal on perfects.
		var a:=corners[0 if right_edge else 1]
		var b:=corners[3 if right_edge else 2]
		var offset:=Vector2(-dir*(8.+6.*(1.-smoothstep(0.,.21,t))),0.)
		draw_line(a.lerp(b,.07)+offset,a.lerp(b,.84)+offset,INK,7.,true)
		draw_line(a.lerp(b,.07)+offset,a.lerp(b,.84)+offset,GOLD,3.4,true)
	# The reaction panel carries no second caption. A small directional
	# flash kicks out of the lower corner, then leaves the face unobstructed.
	var k:=extent.x/520.*(.68+.53*sin(PI*smoothstep(0.,.49,t)))*(1.-smoothstep(.42,.81,t))
	if k>.02:
		var place:=Vector2(extent.x*(.82 if right_edge else .18),extent.y*.71)
		var center:=origin+place.rotated(tilt)
		var angle:=dir*(.66 if slam else (-.69 if lift else (-.32 if kick else -.14)))
		draw_set_transform(center,angle,Vector2.ONE*k)
		draw_colored_polygon(spark,INK)
		draw_set_transform(center,angle,Vector2.ONE*k*.77)
		draw_colored_polygon(spark,paint)
		draw_set_transform(center,angle,Vector2.ONE*k*.54)
		draw_colored_polygon(spark,PAPER)
	draw_set_transform(Vector2.ZERO)
