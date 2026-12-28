extends RefCounted
## A facing pair of close-ups, sampled from the live, shared combat world.
const PAPER:=preload("res://code/execution_panel.gdshader")
const TARGET_LAYER:=8
const LENGTH:=30.
const WIDTH:=.86
var game
var host:Control
var actor
var views:Array[SubViewport]=[]
var lenses:Array[Camera3D]=[]
var pages:Array[TextureRect]=[]
var head_id:int
var neutral:Basis
var foe_head:int
var frog:bool
var local_face:Vector3
var rise:=1.
var old_mask:int

func setup(context,canvas:Control):
	game=context
	host=canvas
	var sk:Skeleton3D=game.hero.skeleton
	head_id=sk.find_bone("head")
	neutral=sk.get_bone_global_rest(head_id).basis.orthonormalized().inverse()
	for i in 2:
		var view:=SubViewport.new()
		view.name="FighterPortrait" if i==0 else "MarkedPortrait"
		view.transparent_bg=true
		if not OS.has_feature("web"):view.msaa_3d=Viewport.MSAA_2X
		view.render_target_update_mode=SubViewport.UPDATE_DISABLED
		host.add_child(view)
		views.append(view)
		var lens:=Camera3D.new()
		lens.cull_mask=2 if i==0 else TARGET_LAYER
		lens.near=.022
		lens.far=4.
		view.add_child(lens)
		lens.current=true
		lenses.append(lens)
		var page:=TextureRect.new()
		page.mouse_filter=Control.MOUSE_FILTER_IGNORE
		page.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		page.texture=view.get_texture()
		var paper:=ShaderMaterial.new()
		paper.shader=PAPER
		paper.set_shader_parameter("defender",i==1)
		page.material=paper
		page.hide()
		host.add_child(page)
		pages.append(page)

func open(kind:int)->bool:
	var q=game.flight
	if not q.finale or not is_instance_valid(q.target):return false
	actor=q.target
	old_mask=actor.rig.body.layers
	actor.rig.body.layers=old_mask|TARGET_LAYER
	actor.rig.silhouette(false)
	foe_head=actor.rig.skeleton.find_bone("head")
	frog=actor.champion and actor.rig.skeleton.find_bone("eyeL")>=0 and actor.rig.skeleton.find_bone("eyeR")>=0
	local_face=actor.get_meta("local_face",Vector3.FORWARD)
	rise=1. if kind==2 else -1.
	for i in 2:
		pages[i].material.set_shader_parameter("rise",rise)
		pages[i].show()
		views[i].render_target_update_mode=SubViewport.UPDATE_ALWAYS
	compose(0.)
	return true

func close():
	if is_instance_valid(actor) and is_instance_valid(actor.rig):
		actor.rig.body.layers=old_mask
	actor=null
	for i in 2:
		pages[i].hide()
		views[i].render_target_update_mode=SubViewport.UPDATE_DISABLED

func update()->bool:
	var flight=game.flight
	if not flight.active or not flight.finale or not is_instance_valid(actor) or flight.beat_in_section>=.86:return false
	compose(clampf(flight.beat_in_section/.86,0.,1.))
	return true

func shot(i:int,aim:Vector3,offset:Vector3,angle:float,roll:float):
	var cam:=lenses[i]
	cam.fov=angle
	cam.global_position=aim+offset
	cam.look_at(aim)
	cam.rotate_object_local(Vector3.FORWARD,roll)

func compose(t:float):
	var size:=host.size
	var dims:=Vector2(size.x*WIDTH,size.y)
	var raster:=Vector2i(clampi(roundi(dims.x),592,960 if OS.has_feature("web") else 1440),0)
	raster.y=clampi(roundi(raster.x*dims.y/maxf(dims.x,1.)),384,1240)
	for i in 2:
		if views[i].size!=raster:views[i].size=raster
		var page:=pages[i]
		page.size=dims
		page.position.x=size.x*(-.14 if i==0 else .28)
		page.material.set_shader_parameter("phase",t)
	# Keep the two faces on opposite sides of the tear while the actual
	# actors lean in. The shoulder motion remains independent of the framing.
	var sweep:=smoothstep(.04,.89,t)
	var snap:=smoothstep(.21,.31,t)*(1.-smoothstep(.31,.57,t))
	var sk:Skeleton3D=game.hero.skeleton
	var basis:=sk.global_basis.orthonormalized()
	var delta:=basis*sk.get_bone_global_pose(head_id).basis.orthonormalized()*neutral*basis.inverse()
	var fwd:Vector3=-game.player.global_basis.z
	var side:Vector3=game.player.global_basis.x
	var eye:Vector3=game.hero.point("head")+delta*(Vector3.UP*.059+fwd*.062)
	var orbit:=fwd*(.85-.29*sweep)+side*(.29+.11*sweep)+Vector3.UP*rise*(.13-.23*sweep)
	shot(0,eye,delta*orbit,40.-5.*sweep-1.4*snap,rise*(.17-.19*sweep))

	var rig=actor.rig
	var skull:Skeleton3D=rig.skeleton
	var front:Vector3=-actor.global_basis.z
	var right:Vector3=actor.global_basis.x
	var normal:=front
	if foe_head>=0:normal=(skull.global_basis*skull.get_bone_global_pose(foe_head).basis*local_face).normalized()
	var scale:float=rig.scale.x
	var face:Vector3=rig.point("head").lerp(rig.point("spine_03"),.10)+normal*.075*scale
	# The frog head pivots at the base of its neck.
	if frog:
		var eyes:Vector3=(rig.point("eyeL")+rig.point("eyeR"))*.5
		face=rig.point("head").lerp(eyes,.82)-Vector3.UP*.021*scale
	var approach:=front*.53+normal*.62-right*(.28+.38*sweep)+Vector3.UP*rise*(-.12+.30*sweep)
	shot(1,face,approach.normalized()*scale*(1.25-.29*sweep), (49. if frog else 42.)-8.*sweep-1.6*snap,rise*(-.16+.23*sweep))
