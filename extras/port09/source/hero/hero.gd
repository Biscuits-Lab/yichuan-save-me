extends Node3D

## Matches the 60 Hz combat timeline. Translation and turning belong to the pawn.
const INK := preload("res://hero/ink.gdshader")
const CONTOUR := preload("res://hero/contour.gdshader")
const LOOPS := ["Guard", "Run", "Walk", "WalkBack"]
# Travel per support phase, in metres. A full gait cycle contains two steps.
const FORWARD_STEP := .625
const BACK_STEP := .48
const SIDE_STEP := .34
const GAITS := ["Walk", "WalkBack", "Run"]
const RUN_STEP := 1.36
const RUN_BACK_STEP := .84
const RUN_SIDE_STEP := .89
@onready var player: AnimationPlayer = $Model/AnimationPlayer
@onready var skeleton: Skeleton3D = $Model/Skeleton3D
@onready var body: MeshInstance3D = $Model/Skeleton3D/FistMesh
var move_name: String = ""
var _frozen: bool = false
var _rate: float = 1.0
var pace:float=1.0
var _paints: Array[ShaderMaterial] = []
var _flash: float = 0.0

func _ready() -> void:
    _music_pose.active = false
    skeleton.add_child(_music_pose)
    _style_walk()
    _stride_pose.active = false
    _stride_pose.rig = self
    skeleton.add_child(_stride_pose)
    _block.rig=self
    _block.active=false
    skeleton.add_child(_block)
    for name_id in LOOPS:
        player.get_animation(name_id).loop_mode = Animation.LOOP_LINEAR
    var contour := ShaderMaterial.new()
    contour.shader = CONTOUR
    for i in range(body.mesh.get_surface_count()):
        var paint := ShaderMaterial.new()
        paint.shader = INK
        paint.set_shader_parameter("slot", i)
        paint.set_shader_parameter("sheet",body.mesh.surface_get_material(i).albedo_texture)
        if i != 6:
            paint.next_pass = contour
        _paints.append(paint)
        body.set_surface_override_material(i, paint)
    # Extend beyond the reference mesh for dive kicks and lunges.
    body.extra_cull_margin = 1.35
    play_move("Guard", 0.0)
    player.advance(0.0)
    for index in skeleton.get_bone_count():
        _slam_home.append(skeleton.get_bone_pose(index))
    for foot in ["foot_r","foot_l"]:
        _slam_shoes.append(skeleton.get_bone_global_pose(skeleton.find_bone(foot)).basis)
    _slam_pose.active = false
    _slam_pose.rig = self
    skeleton.add_child(_slam_pose)
    set_process(false)

func play_move(move: String, blend: float = 0.05, speed: float = 1.0) -> void:
    if not player.has_animation(move):
        push_warning("Unknown 毅川揍我 move " + move)
        return
    _rate = speed
    player.speed_scale = 0.0 if _frozen else _rate*pace
    if move_name == move and move in LOOPS and player.is_playing():
        return
    if move_name == move and player.is_playing():
        player.seek(0.0, true)
    # Preserve the support phase when changing cadence, including transitions
    # back to a walk after a run. The current clips need not have equal lengths.
    var change_gait := move in GAITS and move_name in GAITS
    var phase := player.current_animation_position/maxf(.001,player.current_animation_length) if change_gait else 0.
    _support.clear()
    _stride_pose.active = false
    move_name = move
    player.play(move, maxf(0.0, blend))
    if change_gait:
        player.seek(phase*player.current_animation_length,true)
    if move == "Hit":
        _flash = 0.46
        set_process(true)

func set_frozen(value: bool) -> void:
    _frozen = value
    player.speed_scale = 0.0 if value else _rate*pace

func set_pace(rate:float) -> void:
    pace=rate
    player.speed_scale=0. if _frozen else _rate*pace

func seek_frame(frame: float) -> void:
    if player.current_animation != &"":
        player.seek(clampf(frame / 60.0, 0.0, player.current_animation_length), true)

func point(bone: String) -> Vector3:
    var idx := skeleton.find_bone(bone)
    if idx < 0:
        return global_position + Vector3.UP
    return skeleton.global_transform * skeleton.get_bone_global_pose(idx).origin

func _process(delta: float) -> void:
    _flash = maxf(0.0, _flash - 5.8 * delta)
    for mat in _paints:
        mat.set_shader_parameter("hit_tint", _flash)
    if _flash <= 0.0:
        set_process(false)


# Intro choreography uses the live skeleton and the same Guard keys as combat.
var _intro_guard: Array[Transform3D] = []
var _intro_feet: Array[Transform3D] = []

func _bend_joint(a: Vector3, b: Vector3, pole: Vector3, upper: float, lower: float) -> Vector3:
    var distance := clampf(a.distance_to(b), absf(upper-lower)+.001, upper+lower-.001)
    var axis := (b-a).normalized()
    var projection := (upper*upper-lower*lower+distance*distance)/(2.0*distance)
    var height := sqrt(maxf(0.,upper*upper-projection*projection))
    return a+axis*projection+pole.slide(axis).normalized()*height

func _limb(a: int, b: int, c: int, joint: Vector3, tip: Vector3, rest_normal: Vector3) -> void:
    var origin := skeleton.get_bone_global_pose(a).origin
    var normal := (joint-origin).cross(tip-joint).normalized()
    var twist := Basis(Quaternion(rest_normal,normal))
    for seg in [[a,b,origin,joint],[b,c,joint,tip]]:
        var rest := skeleton.get_bone_global_rest(seg[0])
        var base := (skeleton.get_bone_global_rest(seg[1]).origin-rest.origin).normalized()
        var end: Vector3 = (seg[3]-seg[2]).normalized()
        var rotation := Basis(Quaternion((twist*base).normalized(),end))*twist
        skeleton.set_bone_global_pose(seg[0], Transform3D(rotation*rest.basis,seg[2]))

func _fold_leg(side: int, rise: float) -> void:
    var right := side>0
    var thigh := skeleton.find_bone("thigh_r" if right else "thigh_l")
    var calf := skeleton.find_bone("calf_r" if right else "calf_l")
    var foot := skeleton.find_bone("foot_r" if right else "foot_l")
    var hip := skeleton.get_bone_global_pose(thigh).origin
    var planted := _intro_feet[0 if right else 1]
    var uncross := smoothstep(.05 if right else .14,.53 if right else .49,rise)
    var forward := smoothstep(.25,.71,rise)
    var ankle := Vector3(.027,.096,-.375) if right else Vector3(-.042,.098,-.552)
    ankle = ankle.lerp(planted.origin, uncross)
    ankle.y += (.045 if right else .032)*sin(PI*uncross)
    ankle.x += side*.036*sin(PI*uncross)
    var outward := Vector3(side,.225 if right else .31,-.1)
    var pole := outward.lerp(Vector3(.34*side,0.,-1.),forward)
    var knee := _bend_joint(hip,ankle,pole,.4575,.417)
    _limb(thigh,calf,foot,knee,ankle,Vector3.LEFT)
    var roll := Basis(Vector3.FORWARD,-side*.87)
    var shoe := Basis(Vector3.UP,side*1.63)*roll*skeleton.get_bone_global_rest(foot).basis
    skeleton.set_bone_global_pose(foot,Transform3D(shoe.slerp(planted.basis,uncross),ankle))

func _rest_fist(side: int, rise: float) -> void:
    var right := side>0
    var arm := skeleton.find_bone("upperarm_r" if right else "upperarm_l")
    var forearm := skeleton.find_bone("lowerarm_r" if right else "lowerarm_l")
    var hand := skeleton.find_bone("hand_r" if right else "hand_l")
    var shoulder := skeleton.get_bone_global_pose(arm).origin
    var pull := smoothstep(.1,.65,rise)
    var home := Vector3(side*.307,.39 if right else .421,-.347)
    var wrist := home.lerp(shoulder+Vector3(.061*side,-.246,-.296),pull)
    var elbow := _bend_joint(shoulder,wrist,Vector3(side,-.4,.7),.271,.261)
    var axis := Vector3(.81,.58*side,.09*side).normalized()
    _limb(arm,forearm,hand,elbow,wrist,axis)

func meditate(elapsed: float, rise: float) -> void:
    if rise>=1.:
        if not _intro_guard.is_empty():
            _intro_guard.clear()
            _intro_feet.clear()
            player.active=true
            play_move("Guard",0.,1.)
            player.seek(0.,true)
        return
    if _intro_guard.is_empty():
        player.seek(0.,true)
        player.active=false
        for i in skeleton.get_bone_count():
            _intro_guard.append(skeleton.get_bone_pose(i))
        for key in ["foot_r","foot_l"]:
            _intro_feet.append(skeleton.get_bone_global_pose(skeleton.find_bone(key)))
    skeleton.reset_bone_poses()
    var breath := sin(elapsed*2.25)
    var lean := smoothstep(.04,.4,rise)*(1.-smoothstep(.46,.83,rise))
    var lift := smoothstep(.205,.91,rise)
    var pelvis := skeleton.find_bone("pelvis")
    skeleton.set_bone_pose_position(pelvis,Vector3(0.,.209+lift*.631+lean*.049,-.0228-.033*lean))
    var incline := -.126-.48*lean+.013*breath
    var spine := skeleton.find_bone("spine_03")
    skeleton.set_bone_pose_rotation(spine,skeleton.get_bone_pose_rotation(spine)*Quaternion(Vector3.UP,incline))
    var head := skeleton.find_bone("head")
    var nod := lerpf(-.15+.018*breath,.08,smoothstep(.0,.28,rise))
    skeleton.set_bone_pose_rotation(head,skeleton.get_bone_pose_rotation(head)*Quaternion(Vector3.UP,nod))
    for side in [-1,1]:
        _fold_leg(side,rise)
        _rest_fist(side,rise)
    var blend := smoothstep(.53,1.,rise)
    if blend>0.:
        for i in skeleton.get_bone_count():
            skeleton.set_bone_pose(i,skeleton.get_bone_pose(i).interpolate_with(_intro_guard[i],blend))


# This layer runs after the AnimationPlayer and is restored by Skeleton3D after
# skinning. Never edit the animation data or the root that drives foot contacts.
class MusicPose:
    extends SkeletonModifier3D

    var clip: String
    var phase: float
    var accent: float
    var variation: int
    var airborne: bool
    var bones := {}

    func _turn(s: Skeleton3D, joint: String, pitch: float, yaw: float, roll: float) -> void:
        if not bones.has(joint):
            bones[joint] = s.find_bone(joint)
        var index: int = bones[joint]
        if index < 0:
            return
        var pose := s.get_bone_global_pose(index)
        pose.basis = Basis.from_euler(Vector3(pitch, yaw, roll)) * pose.basis
        s.set_bone_global_pose(index, pose)

    func _process_modification() -> void:
        var s := get_skeleton()
        if s == null or phase <= 0. or phase >= 2. or clip.is_empty():
            return
        var kick := clip in ["K1", "K2", "K3", "Dive", "Finish"]
        var heavy := clip in ["Hammer", "Reap", "K3", "Dive"]
        var left_lead := clip in ["R", "Shear", "HookFromLow"]
        var side := -1. if left_lead or clip in ["K2","Finish"] else 1.
        var variant := 1. if variation % 2 == 0 else -1.
        var power := (.77 + .23 * accent) * (1. if heavy else .86)
        # Reverse the torso before the strike and carry the momentum past it.
        # All contact-side arm changes cross zero exactly at the strike key.
        var gather := smoothstep(.0, .48, phase) * (1. - smoothstep(.51, 1., phase))
        var carry := smoothstep(1., 1.34, phase) * (1. - smoothstep(1.34, 1.95, phase))
        var strike := smoothstep(.48, .98, phase) * (1. - smoothstep(1.05, 1.7, phase))
        var twist := side * (-.245 * gather + .146 * carry)
        var bend := -.135 * gather - .090 * carry
        var bank := (.086 + .065 * variant) * (gather - .73 * carry)
        if kick:
            # The back and free arm counter the extended leg. Keep the planted
            # foot and all keys of the striking leg completely unmodified.
            var slash := clip == "Dive"
            bend = (.100 if slash else -.115) * gather + (-.085 if slash else .118) * strike
            bank = side * (.12 + .05 * variant) * strike - side * .098 * gather
            twist += side * .136 * strike
        elif clip == "Rise":
            bend = -.21 * gather + .116 * carry
        elif clip == "Hammer":
            bend = .105 * gather - .084 * carry
            twist *= .57
        elif clip in ["Reap", "Aerial", "A3"]:
            twist *= .70 # These clips already travel through a long shoulder arc.
        elif clip == "Rush":
            bend = -.198 * gather + .04 * carry
        var angles := Vector3(bend, twist, bank) * power
        _turn(s, "spine_01", angles.x*.42, angles.y*.42, angles.z*.42)
        _turn(s, "spine_04", angles.x*.58, angles.y*.58, angles.z*.58)
        # Resist excess neck rotation to keep the mask trained on the enemy.
        _turn(s, "neck_01", -angles.x*.64, -angles.y*.78, -angles.z*.60)
        if kick:
            var swing := side * (strike*.40 - .18*gather) * power
            _turn(s, "upperarm_r", -.13*gather, swing, .18*strike*power)
            _turn(s, "upperarm_l", -.13*gather, swing, -.18*strike*power)
        elif left_lead:
            # Mirror the counterbalance for a striking left hand. The fist
            # returns to the exact contact key while the right covers the jaw.
            _turn(s, "upperarm_l", -.24*gather*power, .12*gather*power, -.142*gather)
            _turn(s, "upperarm_r", .106*strike, -.18*strike*power, .17*strike)
        elif clip not in ["Hammer", "Rush"]:
            # Pull the rear elbow behind the ribs on the wind-up, then flare
            # the counterbalancing guard as the leading fist extends.
            _turn(s, "upperarm_r", -.24*gather*power, -.12*gather*power, .142*gather)
            _turn(s, "upperarm_l", .106*strike, .18*strike*power, -.17*strike)
        if airborne and clip in ["Aerial", "Reap", "K2", "K3"]:
            # Fold the trailing leg behind the knee in the aerial exchange.
            # Use the natural flexion plane, not a world-space hinge.
            var rear := "_r" if clip in ["K2", "Aerial"] else "_l"
            var tuck := (.54*gather + .45*strike + .12*carry) * power
            _turn(s, "thigh"+rear, tuck*.77, 0., side*.09*tuck)
            var knee_index := s.find_bone("calf"+rear)
            var knee := s.get_bone_global_pose(knee_index)
            var upper := knee.origin - s.get_bone_global_pose(bones["thigh"+rear]).origin
            var lower := s.get_bone_global_pose(s.find_bone("foot"+rear)).origin - knee.origin
            var hinge := upper.cross(lower)
            if hinge.length_squared() > .00001:
                var flex := clampf(2.30 - upper.angle_to(lower), 0., 1.) * minf(1., tuck*1.56)
                knee.basis = Basis(hinge.normalized(), flex) * knee.basis
                s.set_bone_global_pose(knee_index, knee)

var _music_pose := MusicPose.new()

func set_music_motion(clip: String, phase: float, accent: float, variation: int, airborne: bool) -> void:
    _music_pose.active = not clip.is_empty() and phase > 0. and phase < 2. and player.active
    _music_pose.clip = clip
    _music_pose.phase = phase
    _music_pose.accent = clampf(accent, 0., 1.)
    _music_pose.variation = variation
    _music_pose.airborne = airborne

# Bake only the upper body of a private Walk clip. The authored 0.62 m
# foot plants stay intact; AnimationPlayer can blend the arms into any strike.
func _style_walk() -> void:
    var source := player.get_animation_library(&"")
    var walk: Animation = source.get_animation(&"Walk").duplicate()
    var joints := ["spine_02", "neck_01", "upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r"]
    var keys := {}
    for joint in joints:
        var track := walk.find_track(NodePath("Skeleton3D:"+joint),Animation.TYPE_ROTATION_3D)
        if track < 0:
            return
        keys[skeleton.find_bone(joint)] = track
    player.play(&"Walk",0.)
    var count := walk.track_get_key_count(keys[skeleton.find_bone("spine_02")])
    for i in count:
        var phase := TAU*float(i)/float(count-1)
        player.seek(walk.length*float(i)/float(count-1),true)
        var span := skeleton.get_bone_global_pose(skeleton.find_bone("upperarm_r")).origin - skeleton.get_bone_global_pose(skeleton.find_bone("upperarm_l")).origin
        var yaw := -.17*cos(phase+.13) - atan2(-span.z,span.x)
        var roll := -.061*cos(phase-.55) - atan2(span.y,Vector2(span.x,span.z).length())
        var chest := Basis.from_euler(Vector3(-.012+.018*sin(phase*2.),yaw,roll))
        var back := skeleton.find_bone("spine_02")
        var spine := skeleton.get_bone_global_pose(back)
        spine.basis = chest*spine.basis
        skeleton.set_bone_global_pose(back,spine)
        var neck := skeleton.find_bone("neck_01")
        var mask := skeleton.get_bone_global_pose(neck)
        mask.basis = Basis(Vector3.RIGHT,-.107)*chest.inverse()*mask.basis
        skeleton.set_bone_global_pose(neck,mask)
        _loose_arm(1,phase)
        _loose_arm(-1,phase)
        for bone in keys:
            walk.track_set_key_value(keys[bone],i,skeleton.get_bone_pose_rotation(bone))
    # The rear foot takes weight first on a retreat. Bake this separately
    # so the AnimationPlayer can blend to a planted stance or a strike.
    var retreat: Animation = walk.duplicate()
    var legs := {}
    for side in ["_r","_l"]:
        for link in ["thigh","calf","foot"]:
            var bone := skeleton.find_bone(link+side)
            legs[bone] = retreat.find_track(NodePath("Skeleton3D:"+link+side),Animation.TYPE_ROTATION_3D)
        player.seek(walk.length*(.25 if side=="_r" else .75),true)
        _soles.append(skeleton.get_bone_global_pose(skeleton.find_bone("foot"+side)).basis)
    var pelvis := skeleton.find_bone("pelvis")
    var pelvis_track := retreat.find_track(NodePath("Skeleton3D:pelvis"),Animation.TYPE_POSITION_3D)
    for i in count:
        var cycle := float(i)/float(count-1)
        player.seek(walk.length*cycle,true)
        var hip := skeleton.get_bone_pose_position(pelvis)
        hip.y = .815 + (hip.y-.815)*.48
        skeleton.set_bone_pose_position(pelvis,hip)
        retreat.track_set_key_value(pelvis_track,i,hip)
        _place_steps(cycle,Vector3.BACK,BACK_STEP,true)
        for bone in legs:
            retreat.track_set_key_value(legs[bone],i,skeleton.get_bone_pose_rotation(bone))
    player.stop()
    var library := AnimationLibrary.new()
    library.add_animation(&"WalkBack",retreat)
    for clip in source.get_animation_list():
        library.add_animation(clip,walk if clip==&"Walk" else source.get_animation(clip))
    player.remove_animation_library(&"")
    player.add_animation_library(&"",library)

# For locked strafes, move the planted sole along the actual local travel
# line instead of rotating the chest away from the opponent.
class StridePose:
    extends SkeletonModifier3D
    var rig
    var line: Vector3
    var stride: float
    func _process_modification() -> void:
        var player: AnimationPlayer = rig.player
        if active and player.current_animation_length > 0.:
            var phase := player.current_animation_position/player.current_animation_length
            if rig.move_name=="Run":
                rig._run_steps(phase,line,stride)
            else:
                rig._place_steps(phase,line,stride,rig.move_name=="WalkBack")

var _stride_pose := StridePose.new()
var _soles: Array[Basis] = []

func step_length(line: Vector3) -> float:
    var stride := lerpf(BACK_STEP if move_name=="WalkBack" else FORWARD_STEP,SIDE_STEP,line.x*line.x)
    _stride_pose.line = line
    if move_name=="Run":
        stride=lerpf(RUN_BACK_STEP if line.z>0. else RUN_STEP,RUN_SIDE_STEP,line.x*line.x)
        _stride_pose.stride=stride
        _stride_pose.influence=1.
        _stride_pose.active=true
        return stride
    _stride_pose.stride = stride
    # Ignore sub-degree lock tracking error and ease away from authored
    # foot lifts near a straight path. Retreat uses the same foot solver.
    _stride_pose.influence = smoothstep(.01,.13 if move_name=="WalkBack" else .24,absf(line.x))
    _stride_pose.active = _stride_pose.influence > 0.
    return stride

# The imported sprint has one nine-frame support per eighteen-frame step.
# The upper body still plays the original clip. Shorter lateral and retreat
# steps keep both knees bent and let the chest stay oriented to the lock.
var _support:Dictionary={}

func _run_steps(phase:float,line:Vector3,stride:float) -> void:
    var lateral:=line.x*line.x
    var backing:=maxf(0.,line.z)
    var compact:=clampf(lateral+backing,0.,1.)
    var torso:=skeleton.find_bone("spine_01")
    var pose:=skeleton.get_bone_global_pose(torso)
    var bank:=Basis.from_euler(Vector3(.11*lateral+.245*backing,-.13*line.x,-.145*line.x))
    pose.basis=bank*pose.basis
    skeleton.set_bone_global_pose(torso,pose)
    var neck:=skeleton.find_bone("neck_01")
    var mask:=skeleton.get_bone_global_pose(neck)
    mask.basis=bank.inverse().slerp(Basis.IDENTITY,.26)*mask.basis
    skeleton.set_bone_global_pose(neck,mask)
    for side in [1,-1]:
        var suffix:="_r" if side>0 else "_l"
        if compact>.01 and _slam_home.size()>0:
            for part in ["upperarm","lowerarm","hand"]:
                var arm:=skeleton.find_bone(part+suffix)
                var value:=skeleton.get_bone_pose(arm)
                skeleton.set_bone_pose(arm,value.interpolate_with(_slam_home[arm],compact*.53))
        var thigh:=skeleton.find_bone("thigh"+suffix)
        var calf:=skeleton.find_bone("calf"+suffix)
        var foot:=skeleton.find_bone("foot"+suffix)
        var hip:=skeleton.get_bone_global_pose(thigh).origin
        var q:=fposmod(phase*2.+(0. if side>0 else 1.),2.)
        var t:=clampf((q-.5)/1.5,0.,1.)
        # Constant-speed stance. Heel recovery trails behind the hip,
        # followed by the knee driving through and a short braking swing.
        var offset:=.25-minf(q,.5)
        offset+=.5*smoothstep(0.,1.,t)-lerpf(1.6,.4,compact)*t*(1.-t)*(1.-2.*t)
        var lift:=sin(PI*t)
        var ankle:=Vector3(side*(.13+.101*lateral),.089,side*.115*lateral)
        ankle+=line*(stride*offset)
        ankle.y+=lift*lift*lerpf(.37-.11*(t-.5),.19,compact)
        var sole:=_soles[0 if side>0 else 1]
        var roll:=-.76*lift*lift*(1.-.64*compact)*(1.-t)
        var shoe:=Basis(Vector3.UP,-line.x*.28)*Basis(Vector3.RIGHT,roll)*sole
        var world:=skeleton.global_transform
        if q<=.5:
            # Pin on first contact so lock-on yaw does not rotate the sole
            # across the floor. Reset after teleport or a sharp reversal.
            if _support.has(side):
                var planted:Transform3D=world.affine_inverse()*_support[side]
                if planted.origin.distance_to(ankle)<.18 and planted.origin.distance_to(hip)<.855:
                    ankle=planted.origin
                    shoe=planted.basis.orthonormalized()
            _support[side]=world*Transform3D(shoe,ankle)
        elif t<.24 and _support.has(side):
            var departing:Transform3D=world.affine_inverse()*_support[side]
            shoe=departing.basis.orthonormalized().slerp(shoe,smoothstep(0.,.24,t))
        else:
            _support.erase(side)
        ankle=hip+(ankle-hip).limit_length(.855)
        var pole:=Vector3(side*.27+.27*line.x,.02,-1.)
        var knee:=_bend_joint(hip,ankle,pole,.433413,.422179)
        _limb(thigh,calf,foot,knee,ankle,Vector3.LEFT)
        skeleton.set_bone_global_pose(foot,Transform3D(shoe,ankle))

func _place_steps(cycle: float, line: Vector3, stride: float, retreat: bool) -> void:
    for side in [1,-1]:
        var suffix := "_r" if side>0 else "_l"
        var thigh := skeleton.find_bone("thigh"+suffix)
        var calf := skeleton.find_bone("calf"+suffix)
        var foot := skeleton.find_bone("foot"+suffix)
        var hip := skeleton.get_bone_global_pose(thigh).origin
        var q := fposmod(cycle*2.+(1. if (side>0)==retreat else 0.),2.)
        var swing := maxf(0.,q-1.)
        var lift := sin(PI*swing)
        var side_weight := line.x*line.x
        var ankle := Vector3(side*(.13+.065*side_weight),.088,side*.082*side_weight)
        # Constant-speed support. During swing the toe lifts, passes under
        # the hip, then decelerates into the next short placement.
        ankle += line*stride*(.5-q if q<=1. else smoothstep(0.,1.,swing)-.5)
        ankle.y += .094*lift*lift
        var knee := _bend_joint(hip,ankle,Vector3(.3*side,0.,-1.),.433413,.422179)
        _limb(thigh,calf,foot,knee,ankle,Vector3.LEFT)
        var shoe := Basis(Vector3.RIGHT,-.212*lift*lift)*_soles[0 if side>0 else 1]
        skeleton.set_bone_global_pose(foot,Transform3D(shoe,ankle))

func _loose_arm(side: int, phase: float) -> void:
    var suffix := "_r" if side>0 else "_l"
    var arm := skeleton.find_bone("upperarm"+suffix)
    var elbow := skeleton.find_bone("lowerarm"+suffix)
    var hand := skeleton.find_bone("hand"+suffix)
    # The heavy glove follows the elbow with a slight pendulum lag. The
    # elbow stays outside the jacket so that the fist clears the loose pants.
    var swing := side*cos(phase-.07)
    var lag := side*cos(phase-.28)
    var directions := [Vector3(.56*side,-1.,.23+.44*swing),Vector3(.060*side,-1.,-.33+.42*lag)]
    var links := [arm,elbow,hand]
    var turn := Basis.IDENTITY
    for i in 2:
        var rest := skeleton.get_bone_global_rest(links[i])
        var line := skeleton.get_bone_global_rest(links[i+1]).origin-rest.origin
        turn = Basis(Quaternion(line.normalized(),directions[i].normalized()))
        var pose := skeleton.get_bone_global_pose(links[i])
        pose.basis = turn*rest.basis
        skeleton.set_bone_global_pose(links[i],pose)
    var fist := skeleton.get_bone_global_pose(hand)
    fist.basis = Basis(Vector3.RIGHT,-.1 + .066*side*sin(phase-.28))*turn*skeleton.get_bone_global_rest(hand).basis
    skeleton.set_bone_global_pose(hand,fist)

# Full-body finisher. The animation player owns ascent and recovery. Once
# airborne, the slam replaces the base poses with one continuous spine arc
# and limb targets so the Rise / Dive clip change is invisible at the apex.
class SlamPose:
    extends SkeletonModifier3D
    var rig
    var t := 0.

    func _process_modification() -> void:
        if active and t > 0. and t < 1.4:
            rig._shape_slam(t)

var _slam_pose := SlamPose.new()
var _slam_home: Array[Transform3D] = []
var _slam_shoes: Array[Basis] = []

func set_slam_motion(t: float) -> void:
    _slam_pose.t = t
    _slam_pose.active = t > 0. and t < 1.4 and player.active
    if _slam_pose.active:
        _music_pose.active = false
        _slam_pose.influence = smoothstep(.09,.35,t)*(1.-smoothstep(1.15,1.40,t))

func _shape_slam(t: float) -> void:
    for i in _slam_home.size():
        skeleton.set_bone_pose(i,_slam_home[i])
    var load := smoothstep(.25,.73,t)
    var pitch := smoothstep(.74,1.00,t)
    var land := smoothstep(.84,1.,t)
    var recoil := smoothstep(1.0,1.062,t) - smoothstep(1.075,1.22,t)
    var recover := smoothstep(1.10,1.38,t)
    var body := skeleton.find_bone("pelvis")
    var hip := Vector3(.0,.83-.366*land-.044*recoil+.245*recover,-.02-.044*land)
    skeleton.set_bone_pose_position(body,hip)
    var tilt := .035+.17*load-1.51*pitch-.042*recoil+.73*recover
    var yaw := -.68*load+1.21*pitch-.3*recover
    var bank := .26*load-.42*pitch
    for key in ["spine_01","spine_03","neck_01"]:
        var fraction := -.56 if key=="neck_01" else .5
        var index := skeleton.find_bone(key)
        var pose := skeleton.get_bone_global_pose(index)
        pose.basis = Basis.from_euler(Vector3(tilt,yaw,bank)*fraction)*pose.basis
        skeleton.set_bone_global_pose(index,pose)
    for side in [1,-1]:
        var right: bool = side == 1
        var suffix := "_r" if right else "_l"
        var thigh := skeleton.find_bone("thigh"+suffix)
        var calf := skeleton.find_bone("calf"+suffix)
        var foot := skeleton.find_bone("foot"+suffix)
        var air := Vector3(.255,.43,.41) if right else Vector3(-.28,.46,-.16)
        air.y += .115*sin(PI*load)
        var contact := Vector3(.24,.089,.555) if right else Vector3(-.345,.089,-.422)
        var shoe := air.lerp(contact,smoothstep(.716,.99,t))
        var origin := skeleton.get_bone_global_pose(thigh).origin
        var axis := Vector3(side*.65,.04,-1.)
        var knee := _bend_joint(origin,shoe,axis,.4575,.417)
        _limb(thigh,calf,foot,knee,shoe,Vector3.LEFT)
        var sole := Basis(Vector3.RIGHT,-.55*(1.-land))*_slam_shoes[0 if right else 1]
        skeleton.set_bone_global_pose(foot,Transform3D(sole,shoe))
        var arm := skeleton.find_bone("upperarm"+suffix)
        var elbow := skeleton.find_bone("lowerarm"+suffix)
        var hand := skeleton.find_bone("hand"+suffix)
        var shoulder := skeleton.get_bone_global_pose(arm).origin
        var reach := Vector3(.108,.43,-.117).lerp(Vector3(.105,.469,.104),load)
        var fist := Vector3(.09,.102,-.655)
        var swing := smoothstep(.755,.993,t)
        var wrist := (shoulder+reach).lerp(fist,swing)
        wrist += Vector3(.148,.136,-.30)*sin(PI*swing)
        if right:
            wrist = wrist.lerp(shoulder+Vector3(.16,-.18,-.23),recover)
        else:
            var brace := Vector3(-.18,-.25,-.285).lerp(Vector3(-.32,.029,.32),pitch)
            wrist = shoulder + brace.lerp(Vector3(-.15,-.19,-.27),recover)
        wrist = shoulder+(wrist-shoulder).limit_length(.529)
        var pole := Vector3(side,-.40,.38)
        var bend := _bend_joint(shoulder,wrist,pole,.271,.261)
        _limb(arm,elbow,hand,bend,wrist,Vector3(.81,.58*side,.09*side).normalized())

# Secondary pose, layered over the planted stance or moving feet.
class Cover extends SkeletonModifier3D:
    var rig
    func _process_modification() -> void:
        var sk:=get_skeleton()
        if not sk:return
        var head:=sk.get_bone_global_pose(sk.find_bone("head")).origin
        for side in [-1,1]:
            var suffix:="_r" if side>0 else "_l"
            var arm:=sk.find_bone("upperarm"+suffix)
            var forearm:=sk.find_bone("lowerarm"+suffix)
            var hand:=sk.find_bone("hand"+suffix)
            var shoulder:=sk.get_bone_global_pose(arm).origin
            var wrist:=head+Vector3(side*.145,-.016 if side>0 else .035,-.248 if side>0 else -.285)
            var elbow:Vector3=rig._bend_joint(shoulder,wrist,Vector3(side*.27,-1.,-.35),.271,.261)
            rig._limb(arm,forearm,hand,elbow,wrist,Vector3(.81,.58*side,.09*side).normalized())

var _block:=Cover.new()
var _cover_weight:=0.
func cover(held:bool,wall:float) -> void:
    _cover_weight=move_toward(_cover_weight,1. if held else 0.,wall*(11. if held else 18.))
    _block.active=_cover_weight>0.
    _block.influence=smoothstep(0.,1.,_cover_weight)
