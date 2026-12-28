extends RefCounted
## One counter, one physical landing, one damage event per living opponent.
const FALL_TIME:=.86
const HEIGHT:=5.25
var game
var active:=false
var phase:=0.
var impacted:=false
var victims:=0
var axis:=Vector3.BACK
var origin:=Vector3.ZERO
var ground:=Vector3.ZERO
var high:=0.
var side:=1.
var _clip_switched:=false
var _boosted:=false

func reset():
	if active:
		game.hero.set_slam_motion(2.)
		game.hero.set_music_motion("",2.,0.,0,false)
		game.player.velocity=Vector3.ZERO
	active=false
	impacted=false
	phase=0.
	victims=0

func start(source):
	reset()
	active=true
	game.clear_meter()
	game.cancel_attack()
	game.relay_queued=false
	game.relay_t=0.
	game.action_fraction=0.
	game.dash=0
	game.locked=source
	game.face(source.position)
	source.release_brace()
	source.attack=0.
	source.advect=Vector3.ZERO
	origin=game.player.position
	axis=game.flat(game.cam.position-origin).normalized()
	if axis.length_squared()<.01:axis=game.player.basis.z
	side=-1. if game.player.basis.x.dot(axis)<0. else 1.
	var offset:Vector3=-game.player.basis.z*clampf(game.gap(source)-1.08,0.,.88)
	ground=origin+offset
	var q:=PhysicsRayQueryParameters3D.create(ground+Vector3.UP*.54,ground-Vector3.UP*10.,1)
	var surface:Dictionary=game.get_world_3d().direct_space_state.intersect_ray(q)
	if surface.is_empty() or surface.normal.y<.7:ground=origin
	else:ground=surface.position
	high=maxf(ground.y,origin.y)+HEIGHT
	_clip_switched=false
	_boosted=false
	game.player.velocity=Vector3.ZERO
	game.hero.set_music_motion("",2.,0.,0,false)
	game.pose("Rise",.035,.85,true)
	game.fx.scuff(origin,-game.player.basis.z,1.3)
	game.fx.shock(origin,2.15)
	game.history.append("SkySlam")
	if game.history.size()>64:game.history.pop_front()

func advance(dt:float):
	if not active:return
	if game.end or game.life<=0.:
		reset()
		return
	phase+=dt/FALL_TIME
	var body=game.player
	game.attack_gate=maxf(.2,game.attack_gate)
	if not impacted:
		for bot in game.foes:
			if bot.down or bot.bound:continue
			bot.stagger=maxf(bot.stagger,.12)
			bot.attack=0.
	var p:=minf(phase,1.)
	if p>=.54 and not _clip_switched:
		_clip_switched=true
		game.pose("Dive",.04,.46,true)
		game.pad.buzz(.32,.27,.115)
	if p>=.78 and not _boosted:
		_boosted=true
		game.pose("Dive",.02,1.09,true)
		game.hero.seek_frame(2.)
	if not impacted:
		var dest:=origin.lerp(ground,smoothstep(.04,.85,p))
		var ascent:=1.-pow(1.-minf(p/.54,1.),2.1)
		dest.y=lerpf(origin.y,high,ascent)
		if p>.54:
			var drop:=clampf((p-.78)/.22,0.,1.)
			dest.y=lerpf(high,ground.y,drop*drop)-.13*sin(PI*clampf((p-.54)/.24,0.,1.))
		# _physics_process applies gravity and caps downward velocity at 28 m/s.
		# Wait for move_and_slide to find the real floor before dealing damage.
		body.velocity=(dest-body.position)/dt+Vector3.UP*19.*dt
		if p>=1.:
			if body.is_on_floor() or body.position.y<=ground.y+.045:
				impacted=true
				phase=1.
				body.velocity=Vector3.ZERO
				game.hero.seek_frame(14.)
				_impact()
			else:
				body.velocity=Vector3.DOWN*28.
				phase=.999
	else:body.velocity=Vector3.DOWN*.5
	game.hero.set_slam_motion(phase)
	if phase>=1.4:
		active=false
		game.hero.set_slam_motion(2.)
		game.player.velocity=Vector3.ZERO
		game.pose("Guard",.1)
		if not game.end:game.locked=game.pick(11.)

func _impact():
	var center:Vector3=game.player.position-game.player.basis.z*.65
	game.fx.sky_slam(center)
	game.pad.buzz(1.,1.,.20)
	game.impulse=1.25
	game.impulse_recoil=1.25
	game.flash=.91
	game.impact_side=side
	game.contact_world=center+Vector3.UP*.21
	for bot in game.foes:
		if bot.down or bot.bound:continue
		var direction:Vector3=game.flat(bot.position-center).normalized()
		if direction.is_zero_approx():direction=-game.player.basis.z
		# Deliberately arena-wide. No distance, facing, or visibility test.
		if victims==0:
			game.register_hit(false,game.Style.BURST)
			game.contacts+=1
		game.deal(bot,9. if not bot.champion else 12.,8,"Crush",direction,bot.aim(.96))
		victims+=1
		game.fx.contact(bot.aim(.96),true,side)
		if not bot.down:
			bot.brace(.055)
			bot.air=maxf(.015,bot.air)
			bot.vy=5.6 if not bot.champion else 4.4
			bot.slam=false
			bot.advect=direction*2.7
			bot.animate("AirLift",.036,1.,true)
		if bot.down:game.credit(bot)

func accent()->float:
	return .85*smoothstep(.60,.93,phase)*(1.-smoothstep(1.04,1.38,phase))

func camera(pivot:Vector3)->Array:
	var rise:=smoothstep(.04,.72,phase)
	var fall:=smoothstep(.80,1.11,phase)
	var orbit:=axis.rotated(Vector3.UP,side*(.73*rise-.23*fall))
	var eye:=pivot+orbit*(4.25+1.95*rise+1.4*fall)
	eye.y+=1.2+2.65*rise+.64*fall
	var focus:=pivot-Vector3.UP*(.35+1.17*rise*(1.-fall))
	return [eye,focus,lerpf(53.,69.,rise)-4.*fall]
