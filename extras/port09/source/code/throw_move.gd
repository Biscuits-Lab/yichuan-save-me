extends RefCounted
## Paired shoulder throw. Both actors share the pivot and the ground plane.
const LAND := 60
const END := 76
var active := false
var frame := 0
var sample := 0.0
var launch_frame := 44
var land_frame := LAND
var destination := Vector3.ZERO
var release_progress := 0.
var directed := false
const WIND := PI
var _arc := 0.
var _release_at: Vector3
var _takeoff_hip: Vector3
var _landing_hip: Vector3
var _start_angle := 0.
var _end_angle := 0.
var _release_pose: Array[Transform3D] = []
var g
var bot
var start_at: Vector3
var victim_at: Vector3
var plant: Vector3
var grab_gap: float
var turn_yaw: float
var initial_yaw: float
var landing_axes: Basis
var original_rig: Transform3D
var guard: Array[Transform3D] = []
var foot_poses: Array[Transform3D] = []

func start(game, victim, aim_point = null):
    reset()
    if not is_instance_valid(victim) or victim.down or not is_instance_valid(victim.rig):return
    g = game
    bot = victim
    active = true
    frame = 0
    sample = 0.
    launch_frame = 44
    land_frame = LAND
    release_progress = 0.
    directed = aim_point is Vector3 and aim_point.is_finite()
    var p = g.player
    var hero = g.hero
    start_at = p.position
    victim_at = bot.position
    initial_yaw = p.rotation.y
    original_rig = bot.rig.transform
    grab_gap = .82 if bot.champion else .65
    plant = start_at - p.basis.z * (g.gap(bot) - grab_gap)
    # Pick a clear receiving lane, including for entries along the outer walls.
    for degrees in [0.,45.,-45.,90.,-90.,135.,-135.]:
        turn_yaw = PI + deg_to_rad(degrees)
        landing_axes = Basis(Vector3.UP, initial_yaw + turn_yaw)
        var point := plant + landing_axes * Vector3(.34,0.,-2.28)
        if absf(point.x) < 20.35 and absf(point.z) < 27.3:break
    if directed:
        # Enter on the same shoulder used by the two-hand grip. Unwrap
        # steering from this angle even if a target crosses the centreline.
        turn_yaw = WIND
        retarget(aim_point)
    else:
        destination = plant + landing_axes * Vector3(.46,0.,-2.27)
    g.pose("GuardThrow" if hero.player.has_animation("GuardThrow") else "Guard",0.,1.,true)
    hero.player.seek(0.,true)
    hero.player.active = false
    var s: Skeleton3D = hero.skeleton
    for i in s.get_bone_count():
        guard.append(s.get_bone_pose(i))
    for foot in ["foot_r","foot_l"]:
        foot_poses.append(s.get_bone_global_pose(s.find_bone(foot)))
    bot.release_brace()
    bot.animate("ThrowCatch" if bot.rig.player.has_animation("ThrowCatch") else "AirLift",.0,1.,true)
    bot.rig.player.active = false

# Destination is a world-space ground point. Update only during the catch;
# once released no homing, late target movement or camera yaw can bend flight.
func retarget(point: Vector3):
    if not active or not directed or frame>=launch_frame or not point.is_finite():return
    destination = point
    var forward: Vector3 = point-plant
    forward.y = 0.
    if forward.length_squared()>.01:
        var delta := angle_difference(initial_yaw,atan2(-forward.x,-forward.z))
        var yaw_change := angle_difference(turn_yaw,delta)
        # A receiver running past the planted foot can change bearing by
        # 180 degrees in one tick. Track its point without snapping either rig.
        turn_yaw += yaw_change if frame<26 else clampf(yaw_change,-.13,.13)
    _duration(forward.length())

func _duration(metres: float):
    var range_m := clampf(metres,1.,20.)
    land_frame = launch_frame + roundi(22.+2.36*range_m)
    _arc = .93+.12*range_m

func _blend(a: float,b: float) -> float:
    return smoothstep(a,b,sample)

func _leg(side: int, crouch: float):
    var h = g.hero
    var s: Skeleton3D = h.skeleton
    var thigh := s.find_bone("thigh_r" if side>0 else "thigh_l")
    var calf := s.find_bone("calf_r" if side>0 else "calf_l")
    var foot := s.find_bone("foot_r" if side>0 else "foot_l")
    var hip := s.get_bone_global_pose(thigh).origin
    var sole := foot_poses[0 if side>0 else 1]
    var step := _blend(6.,23.) if side>0 else _blend(17.,34.)
    sole.origin.x += side*.072*crouch
    sole.origin.z *= 1.-.55*crouch
    sole.origin.y += .122*sin(PI*step)
    var knee: Vector3 = h._bend_joint(hip,sole.origin,Vector3(side*.49,0.,-1.),.4575,.417)
    h._limb(thigh,calf,foot,knee,sole.origin,Vector3.LEFT)
    s.set_bone_global_pose(foot,sole)

func _grip(side: int, load: float, drive: float):
    var h = g.hero
    var s: Skeleton3D = h.skeleton
    var arm := s.find_bone("upperarm_r" if side>0 else "upperarm_l")
    var elbow := s.find_bone("lowerarm_r" if side>0 else "lowerarm_l")
    var hand := s.find_bone("hand_r" if side>0 else "hand_l")
    var shoulder := s.get_bone_global_pose(arm).origin
    var hook := Vector3(.14 if side>0 else .37,.09,-.19 if side>0 else -.26)
    var offset := Vector3(.02*side,-.09,-.48).lerp(hook,load).lerp(Vector3(-.025,-.40,-.28),drive)
    var wrist := shoulder+offset
    var bend: Vector3 = h._bend_joint(shoulder,wrist,Vector3(side,-.95,.42),.271,.261)
    h._limb(arm,elbow,hand,bend,wrist,Vector3(.81,.58*side,.09*side).normalized())

func _pose_hero():
    var player:AnimationPlayer=g.hero.player
    if player.has_animation("GuardThrow"):
        player.active=true
        player.seek(minf(sample/60.,80./60.),true)
        player.active=false
        return
    var s: Skeleton3D = g.hero.skeleton
    for i in s.get_bone_count():s.set_bone_pose(i,guard[i])
    var load := _blend(8.,29.)
    var drive := _blend(38.,57.)
    var release := _blend(61.,76.)
    var dip := load*(1.-_blend(31.,43.))+.84*_blend(45.,59.)
    var pelvis := s.find_bone("pelvis")
    var root := s.get_bone_pose_position(pelvis)
    root.y += -.246*dip+.032*_blend(30.,42.)
    root.z += .083*drive
    s.set_bone_pose_position(pelvis,root)
    var spine := s.find_bone("spine_02")
    var bow := -.23*load-.93*_blend(31.,54.)
    s.set_bone_pose_rotation(spine,s.get_bone_pose_rotation(spine)*Quaternion(Vector3.UP,bow))
    for side in [-1,1]:
        _leg(side,dip)
        _grip(side,load,drive)
    var weight := _blend(0.,11.)*(1.-release)
    for i in s.get_bone_count():s.set_bone_pose(i,guard[i].interpolate_with(s.get_bone_pose(i),weight))

# Keep the defender's left wrist caught in the two-handed grip through the turn.
func _catch_arm():
    var weight := _blend(5.,14.)*(1.-(_blend(40.,44.) if directed else _blend(45.,54.)))
    if weight<.001:return
    var s: Skeleton3D = bot.rig.skeleton
    var shoulder := s.find_bone("armL" if bot.champion else "upperarm_l")
    var elbow := s.find_bone("foreL" if bot.champion else "lowerarm_l")
    var hand := s.find_bone("handL" if bot.champion else "hand_l")
    var a := s.get_bone_global_pose(shoulder)
    var b := s.get_bone_global_pose(elbow)
    var c := s.get_bone_global_pose(hand)
    var grip: Vector3 = g.hero.point("hand_r").lerp(g.hero.point("hand_l"),.8*_blend(16.,30.))
    var offset := s.to_local(grip)-a.origin
    var one := a.origin.distance_to(b.origin)
    var two := b.origin.distance_to(c.origin)
    var wrist := a.origin+offset.limit_length(one+two-.002)
    var bend: Vector3 = g.hero._bend_joint(a.origin,wrist,Vector3(-1.,-.32,-.5),one,two)
    for row in [[shoulder,a,b.origin,bend-a.origin],[elbow,b,c.origin,wrist-bend]]:
        var rest: Transform3D = row[1]
        var from: Vector3 = row[2]-rest.origin
        var toward: Vector3 = row[3]
        var corrected := Basis(Quaternion(from.normalized(),toward.normalized()))*rest.basis
        var posed := s.get_bone_global_pose(row[0])
        # Keep the frog's animated squash and stretch outside rotation interpolation.
        var delta := corrected.orthonormalized()*posed.basis.orthonormalized().transposed()
        var turn := Quaternion.IDENTITY.slerp(delta.get_rotation_quaternion(),weight)
        posed.basis = Basis(turn)*posed.basis
        s.set_bone_global_pose(row[0],posed)

func _carry():
    var rig = bot.rig
    var load := _blend(14.,32.)
    var turn := _blend(10.,30.)
    var lift := _blend(29.,45.)
    var flight := _blend(37.,60.)
    var fall := clampf((sample-44.)/16.,0.,1.)
    var drop := _blend(49.,60.)
    var root := Vector3(.46*load,0.,lerpf(grab_gap,.44,load)-.43*lift-1.66*flight-.62*drop)
    if bot.champion:root.x+=.14*load*(1.-flight)
    var dest: Vector3 = g.player.position + landing_axes*root
    bot.position = victim_at.lerp(dest,turn)
    bot.rotation.y = initial_yaw + PI + (turn_yaw-PI)*turn
    if directed:bot.rotation.y = initial_yaw + WIND + (turn_yaw-WIND)*_blend(27.,44.)
    rig.transform = original_rig
    rig.player.active = true
    if frame==49:bot.animate("AirKO",0.,1.,true)
    rig.player.seek(.21*drop if frame>=49 else (sample/60. if rig.player.has_animation("ThrowCatch") else .38*_blend(19.,48.)),true)
    rig.player.active = false
    # The spine rolls over the shoulder while the legs lag behind. Match the
    # actual AirKO head axis at contact, so releasing the pose produces no pop.
    var hip: Vector3 = rig.point("pelvis") - rig.global_position
    var axis: Vector3 = bot.basis.inverse()*(rig.point("head")-rig.point("pelvis"))
    var bend := atan2(axis.z,axis.y)
    var target := -.68*load-1.02*lift-2.98*flight
    var rotation := (target-bend)*_blend(12.,22.)
    rotation = lerpf(rotation,-TAU,_blend(56.,60.))
    var pitch := Basis(Vector3.RIGHT,rotation)
    var mass := Vector3(.0,1.05-.12*load+.98*lift-1.70*fall*fall,.62*drop)
    if bot.champion:
        # Start on the frog's lower hip, then clear its belly over the fighter.
        mass.y+=lerpf(-.28,.16,lift)*(1.-drop)
    var pivot: Vector3 = (bot.basis.inverse()*hip).lerp(mass,_blend(12.,27.))
    rig.basis = pitch*original_rig.basis
    rig.position = (pivot-pitch*(bot.basis.inverse()*hip))*(1.-_blend(57.,60.))
    _catch_arm()

func _axis_angle() -> float:
    var axis: Vector3 = bot.global_basis.inverse()*(bot.rig.point("head")-bot.rig.point("pelvis"))
    return atan2(axis.z,axis.y)

func _release():
    var rig = bot.rig
    var sk: Skeleton3D = rig.skeleton
    _release_at = bot.global_position
    _takeoff_hip = rig.point("pelvis")-_release_at
    _start_angle = _axis_angle()
    for i in sk.get_bone_count():_release_pose.append(sk.get_bone_pose(i))
    # Measure the actual landing pose, including the elite's larger scale.
    rig.transform = original_rig
    rig.player.active = true
    bot.animate("AirKO",0.,1.,true)
    rig.player.seek(.21,true)
    rig.player.active = false
    _landing_hip = rig.point("pelvis")-bot.global_position
    _end_angle = _axis_angle()-TAU
    _duration((_release_at-destination).length())

func _flight():
    var rig = bot.rig
    var sk: Skeleton3D = rig.skeleton
    var t := release_progress
    # The hips are the pivot. Blend the limbs separately from the angular
    # motion so the change to AirKO cannot jump or briefly reverse the roll.
    rig.transform = original_rig
    rig.player.active = true
    rig.player.seek(.21*smoothstep(.0,.95,t),true)
    rig.player.active = false
    var tuck := smoothstep(.0,.71,t)
    if tuck<1.:
        for i in sk.get_bone_count():
            sk.set_bone_pose(i,_release_pose[i].interpolate_with(sk.get_bone_pose(i),tuck))
    bot.global_position = _release_at.lerp(destination,t)+Vector3.UP*(4.*_arc*t*(1.-t))
    if t>=1.:
        bot.global_position = destination
        return
    var target := lerpf(_start_angle,_end_angle,t)
    if land_frame-launch_frame>=42:target-=TAU*smoothstep(.04,.86,t)
    var pitch := Basis(Vector3.RIGHT,target-_axis_angle())
    var hip: Vector3 = bot.global_basis.inverse()*(rig.point("pelvis")-rig.global_position)
    var mass: Vector3 = bot.global_basis.inverse()*_takeoff_hip.lerp(_landing_hip,t)
    rig.basis = pitch*original_rig.basis
    rig.position = mass-pitch*hip

func advance(_dt: float, rate:=1.):
    if not active:return
    if not is_instance_valid(bot) or not is_instance_valid(bot.rig) or bot.down:
        reset()
        return
    # Sample the rig continuously. Each contact marker may fire only once.
    var prev := frame
    sample += rate
    if prev < launch_frame and sample >= launch_frame:sample = float(launch_frame)
    if prev < land_frame and sample >= land_frame:sample = float(land_frame)
    frame = floori(sample)
    g.player.position = start_at.lerp(plant,_blend(0.,14.))
    if directed:
        # The defender stays across the loaded shoulder during the second
        # pivot. Even straight-ahead throws retain the full back entry.
        var unwind := (turn_yaw-WIND)*_blend(27.,44.)
        var enter := lerpf(_blend(10.,31.),1.,_blend(23.,28.))
        g.player.rotation.y = initial_yaw+WIND*enter+unwind
        landing_axes = Basis(Vector3.UP,initial_yaw+WIND+unwind)
    else:
        g.player.rotation.y = initial_yaw+turn_yaw*_blend(10.,31.)
    _pose_hero()
    release_progress = clampf((sample-launch_frame)/float(land_frame-launch_frame),0.,1.)
    if directed and frame<=land_frame:
        if frame<=launch_frame:_carry()
        if prev<launch_frame and frame==launch_frame:_release()
        if frame>=launch_frame:_flight()
    elif frame<=land_frame:
        _carry()
    if prev<land_frame and frame==land_frame:
        bot.rig.transform = original_rig
        bot.rig.player.active = true
        if directed:
            bot.air = 0.
            bot.vy = 0.
            bot.slam = false
        g.tech_impact(bot,2)
        if is_instance_valid(bot):
            bot.rotation.y = initial_yaw+turn_yaw
            if bot.rig.player.current_animation==&"AirKO":bot.rig.player.seek(.21,true)
    if frame>=land_frame+(END-LAND):reset()

func reset():
    if active:
        if is_instance_valid(bot) and frame<land_frame and is_instance_valid(bot.rig):
            if directed and frame>=launch_frame:
                bot.global_position = _release_at.lerp(destination,release_progress)
            bot.bound = false
            bot.rig.transform = original_rig
            bot.rig.player.active = true
            if not bot.down:bot.animate("Idle",.10,1.,true)
        if is_instance_valid(g) and is_instance_valid(g.hero):
            g.hero.player.active = true
            g.hero.player.seek(0.,true)
    _release_pose.clear()
    guard.clear()
    foot_poses.clear()
    active = false
    bot = null
    g = null
