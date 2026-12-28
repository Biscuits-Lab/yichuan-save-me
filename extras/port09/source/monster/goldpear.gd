extends Node3D
## 奶蛙王 — the mesh owns the squash, blink and recoil. The enemy controller owns travel.
const SKIN:=preload("res://monster/pear_skin.gdshader")
const EDGE:=preload("res://monster/edge.gdshader")
const ECHO:=preload("res://monster/occlusion.gdshader")
const RECOIL:=[&"Jab",&"Hook",&"Crush",&"Sweep",&"Drive",&"Wheel",&"Return",&"Whip",&"AirLift",&"AirReverse",&"AirCombo",&"AirSpike",&"Slam",&"KO",&"KickKO",&"AirKO"]
@onready var skeleton:Skeleton3D=$Rig/PearRig/Skeleton3D
@onready var body:MeshInstance3D=$Rig/PearRig/Skeleton3D/Body
@onready var player:AnimationPlayer=$Rig/AnimationPlayer
var ghosted:=false
var rank:=0
var paint:=ShaderMaterial.new()
var ghost:=ShaderMaterial.new()
var tint:=0.
const GAZE_LIMIT:=deg_to_rad(43.)
@onready var pupils:Array[int]=[skeleton.find_bone("pupilR"),skeleton.find_bone("pupilL")]
@onready var head_index:=skeleton.find_bone("head")

func _ready():
	var outline:=ShaderMaterial.new()
	outline.shader=EDGE
	paint.shader=SKIN
	paint.next_pass=outline
	ghost.shader=ECHO
	body.set_surface_override_material(0,paint)
	body.extra_cull_margin=1.65
	player.callback_mode_process=AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
	for key in [&"Idle",&"Run"]:
		player.get_animation(key).loop_mode=Animation.LOOP_LINEAR
	play_move("Idle",0.)
	set_process(false)

# Expose the same anchors for joint locks and the throw camera as Monster A.
const ANCHORS:={
	&"pelvis":&"hips", &"spine_01":&"belly", &"neck_01":&"head",
	&"thigh_l":&"thighL", &"thigh_r":&"thighR",
	&"calf_l":&"shinL", &"calf_r":&"shinR",
	&"foot_l":&"footL", &"foot_r":&"footR",
	&"lowerarm_l":&"foreL", &"lowerarm_r":&"foreR",
	&"hand_l":&"handL", &"hand_r":&"handR",
	&"upperarm_l":&"armL", &"upperarm_r":&"armR",
}

func point(bone:StringName)->Vector3:
	var idx:=skeleton.find_bone(ANCHORS.get(bone,bone))
	if idx<0:return global_position
	return skeleton.global_transform*skeleton.get_bone_global_pose(idx).origin

func play_move(move:String,blend:=.05,speed:=1.0):
	# The frog has a squash landing rather than the humanoid bounce clip.
	var clip:=&"AirKO" if move=="FloorBounce" else StringName(move)
	if move in ["AttackInside","AttackClose","AttackMid","AttackStep"]:clip=&"Palm"
	if not player.has_animation(clip):
		push_error("Missing 奶蛙王 animation "+move)
		return
	if player.current_animation==clip and player.is_playing():
		if clip in [&"Idle",&"Run"]:return
		player.seek(0.,true)
	player.play(clip,maxf(blend,0.),speed)
	player.advance(0.)
	if clip in RECOIL:
		tint=1.
		paint.set_shader_parameter("hit",tint)
		set_process(true)

func _process(dt:float):
	tint=maxf(0.,tint-12.*dt)
	paint.set_shader_parameter("hit",tint)
	if not tint:set_process(false)

func set_frozen(value:bool):
	player.speed_scale=0. if value else 1.

func redline(frenzy:bool):
	rank=2 if frenzy else 1
	paint.set_shader_parameter("rank",rank)

func silhouette(enable:bool):
	if ghosted==enable:return
	ghosted=enable
	body.set_surface_override_material(0,ghost if ghosted else paint)

# The pupil bones pivot in the whites. Their local +Y axes are the optical axes.
# Use the animated parent frame, without the eye's vertical blink scale.
func track_eyes(target:Vector3,dt:float):
	# Clamp one shared fixation point in head space before solving the two
	# pupils. This keeps the eyes aligned on close passes and rear crossings.
	var mid:=(skeleton.get_bone_global_pose(pupils[0]).origin+skeleton.get_bone_global_pose(pupils[1]).origin)*.5
	var head:=skeleton.get_bone_global_pose(head_index).basis.orthonormalized()
	var local:=head.transposed()*(skeleton.to_local(target)-mid)
	var distance:=local.length()
	var dir:=local.normalized()
	var sight:=smoothstep(-.65,-.04,-dir.z)*smoothstep(.05,.36,distance)
	var limits:=Vector2(.35,.57)
	var slope:=Vector2(dir.x,dir.y)/maxf(.04,-dir.z)
	slope=(slope/limits).limit_length(1.)*limits*sight
	var focus:=Vector3(slope.x,slope.y,-1.).normalized()
	var point_of_gaze:=mid+head*focus*lerpf(3.,maxf(distance,1.05),sight)
	var amount:=1.-exp(-dt*25.)
	for idx in pupils:
		var socket:=skeleton.get_bone_global_pose(skeleton.get_bone_parent(idx))
		var rest:=skeleton.get_bone_rest(idx)
		var direction:=(socket*rest.origin).direction_to(point_of_gaze)
		var aim:=socket.basis.orthonormalized().transposed()*direction
		var shift:=Quaternion(rest.basis.y.normalized(),aim.normalized())
		var fraction:=minf(1.,GAZE_LIMIT/maxf(shift.get_angle(),.00001))
		var goal:=Quaternion.IDENTITY.slerp(shift,fraction)*rest.basis.get_rotation_quaternion()
		var current:=skeleton.get_bone_pose_rotation(idx)
		skeleton.set_bone_pose_rotation(idx,current.slerp(goal,amount).normalized())
