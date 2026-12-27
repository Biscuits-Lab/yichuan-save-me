extends RefCounted
## Paired shoulder throw. Both actors share the pivot and the ground plane.
const LAND := 60
const END := 76
var active := false
var frame := 0
var g
var bot
var start_at: Vector3
var victim_at: Vector3
var plant: Vector3
var turn_yaw: float
var initial_yaw: float
var landing_axes: Basis
var original_rig: Transform3D
var grab_gap: float
var guard: Array[Transform3D] = []
var foot_poses: Array[Transform3D] = []

func start(game, victim):
    reset()
    g = game
    bot = victim
    active = true
    frame = 0
    var p = g.player
    var hero = g.hero
    start_at = p.position
    victim_at = bot.position
    initial_yaw = p.rotation.y
    original_rig = bot.rig.transform
    # The frog's wider belly needs extra room before the shoulder turn.
    grab_gap = .82 if bot.champion else .65
    plant = start_at - p.basis.z * (g.gap(bot) - grab_gap)
    # Pick a clear receiving lane, including for entries along the outer walls.
    for degrees in [0.,45.,-45.,90.,-90.,135.,-135.]:
        turn_yaw = PI + deg_to_rad(degrees)
        landing_axes = Basis(Vector3.UP, initial_yaw + turn_yaw)
        var point := plant + landing_axes * Vector3(.34,0.,-2.28)
        if absf(point.x) < 20.35 and absf(point.z) < 27.3:break
    g.pose("Guard",0.,1.,true)
    hero.player.seek(0.,true)
    hero.player.active = false
    var s: Skeleton3D = hero.skeleton
    for i in s.get_bone_count():
        guard.append(s.get_bone_pose(i))
    for foot in ["foot_r","foot_l"]:
        foot_poses.append(s.get_bone_global_pose(s.find_bone(foot)))
    bot.release_brace()
    bot.animate("AirLift",.0,1.,true)
    bot.rig.player.active = false

func _blend(a: float,b: float) -> float:
    return smoothstep(a,b,float(frame))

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
    var weight := _blend(5.,14.)*(1.-_blend(45.,54.))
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
    var fall := clampf((frame-44.)/16.,0.,1.)
    var drop := _blend(49.,60.)
    var root := Vector3(.46*load,0.,lerpf(grab_gap,.44,load)-.43*lift-1.66*flight-.62*drop)
    if bot.champion:root.x+=.14*load*(1.-flight)
    var dest: Vector3 = g.player.position + landing_axes*root
    bot.position = victim_at.lerp(dest,turn)
    bot.rotation.y = initial_yaw + PI + (turn_yaw-PI)*turn
    rig.transform = original_rig
    rig.player.active = true
    if frame==49:bot.animate("AirKO",0.,1.,true)
    rig.player.seek(.21*drop if frame>=49 else .38*_blend(19.,48.),true)
    rig.player.active = false
    # The spine rolls over the shoulder while the legs lag behind. Match the
    # actual AirKO head axis at contact, so releasing the pose produces no pop.
    var pelvis: Vector3 = rig.point(&"hips" if bot.champion else &"pelvis")
    var hip: Vector3 = pelvis - rig.global_position
    var axis: Vector3 = bot.basis.inverse()*(rig.point("head")-pelvis)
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

func advance(_dt: float):
    if not active:return
    if not is_instance_valid(bot):
        reset()
        return
    frame += 1
    g.player.position = start_at.lerp(plant,_blend(0.,14.))
    g.player.rotation.y = initial_yaw+turn_yaw*_blend(10.,31.)
    _pose_hero()
    if frame<LAND:
        _carry()
    elif frame==LAND:
        _carry()
        bot.rig.transform = original_rig
        bot.rig.player.active = true
        g.tech_impact(bot,2)
        if is_instance_valid(bot):
            bot.rotation.y = initial_yaw+turn_yaw
            if bot.rig.player.current_animation==&"AirKO":bot.rig.player.seek(.21,true)
    if frame>=END:reset()

func reset():
    if active:
        if is_instance_valid(bot) and frame<LAND:
            bot.rig.transform = original_rig
            bot.rig.player.active = true
            bot.animate("Idle",.10,1.,true)
        if is_instance_valid(g) and is_instance_valid(g.hero):
            g.hero.player.active = true
            g.hero.player.seek(0.,true)
    guard.clear()
    foot_poses.clear()
    active = false
    bot = null
    g = null
