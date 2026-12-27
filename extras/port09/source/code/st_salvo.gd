extends RefCounted
## Three synchronous views of the animated fighter. Only the existing
## character camera layer is visible. No game-world copies or frame capture.
const PRINT:=preload("res://code/st_salvo.gdshader")
var game
var canvas:Control
var views:Array[SubViewport]=[]
var lenses:Array[Camera3D]=[]
var strips:Array[TextureRect]=[]
var head_id:int
var neutral:Basis

func setup(context,host:Control):
	game=context
	canvas=host
	var sk:Skeleton3D=game.hero.skeleton
	head_id=sk.find_bone("head")
	neutral=sk.get_bone_global_rest(head_id).basis.orthonormalized().inverse()
	for i in 3:
		var view:=SubViewport.new()
		view.name=["Eyes","Knuckles","Windup"][i]
		view.size=Vector2i(960,260) if OS.has_feature("web") else Vector2i(1344,360)
		view.transparent_bg=true
		if not OS.has_feature("web"):view.msaa_3d=Viewport.MSAA_2X
		view.render_target_update_mode=SubViewport.UPDATE_DISABLED
		canvas.add_child(view)
		views.append(view)
		var lens:=Camera3D.new()
		lens.cull_mask=2
		lens.near=.022
		lens.far=5.
		view.add_child(lens)
		lens.current=true
		lenses.append(lens)
		var page:=TextureRect.new()
		page.mouse_filter=Control.MOUSE_FILTER_IGNORE
		page.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		page.texture=view.get_texture()
		var surface:=ShaderMaterial.new()
		surface.shader=PRINT
		surface.set_shader_parameter("panel",i)
		page.material=surface
		page.hide()
		canvas.add_child(page)
		strips.append(page)

func open():
	for i in 3:
		views[i].render_target_update_mode=SubViewport.UPDATE_ALWAYS
		strips[i].show()
	frame(0.)

func close():
	for i in 3:
		views[i].render_target_update_mode=SubViewport.UPDATE_DISABLED
		strips[i].hide()

func shot(i:int,aim:Vector3,offset:Vector3,angle:float,roll:float):
	var cam:=lenses[i]
	cam.fov=angle
	cam.global_position=aim+offset
	cam.look_at(aim)
	cam.rotate_object_local(Vector3.FORWARD,roll)

func frame(t:float):
	var screen:=canvas.size
	var sk:Skeleton3D=game.hero.skeleton
	var fwd:Vector3=-game.player.global_basis.z
	var side:Vector3=game.player.global_basis.x
	var head:Vector3=game.hero.point("head")
	var fist:Vector3=game.hero.point("hand_r")
	var delta:=sk.global_basis.orthonormalized()*sk.get_bone_global_pose(head_id).basis.orthonormalized()*neutral*sk.global_basis.orthonormalized().inverse()
	var eye:=head+delta*(Vector3.UP*.059+fwd*.062)
	var pan:=smoothstep(.04,.92,t)
	shot(0,eye+side*(.114-.073*pan),delta*(fwd*.60-side*(.24-.25*pan)+Vector3.UP*.043),33.-pan*4.,-.06)
	shot(1,fist.lerp(head,.028)-side*.125-Vector3.UP*.032,fwd*.76+side*.63+Vector3.UP*.15,23.-pan*3.,.17)
	shot(2,head.lerp(fist,.12)-side*.26+Vector3.UP*.138,fwd*1.20+side*(1.01-.67*pan)+Vector3.UP*(-.46+.48*t),34.-t*4.,-.19+.24*t)
	for i in 3:
		var page:=strips[i]
		var dims:=Vector2(screen.x,screen.y*.48)
		page.size=dims
		page.position=Vector2(0.,screen.y*((i+.5)/3.-.24))
		var raster:=Vector2i(clampi(roundi(screen.x*.84),720,1024 if OS.has_feature("web") else 1632),0)
		raster.y=clampi(roundi(raster.x*dims.y/maxf(1.,dims.x)),196,712)
		if views[i].size!=raster:views[i].size=raster
		page.material.set_shader_parameter("phase",t)
