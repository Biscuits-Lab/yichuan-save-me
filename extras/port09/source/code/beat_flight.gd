extends RefCounted
## Four attack presses, one opponent, one ground contact per press.
const MAX_TAPS:=4
const DURATION:=6.
const RADIUS:=4.8
const FAST_CYCLE:=20./60.
const SLOW_CYCLE:=40./60.
const FINAL_EXTRA:=2./60.
const LAND_PHASE:=.75
const Pose=preload("res://code/grapple_pose.gd")
var game
var target
var active:=false
var elapsed:=0.
var taps:=0
var combo:=0
var tap_flash:=0.
var finale:=false
var beat_in_section:=0.
var sealed:={}
var phase:=0.
var origin:=Vector3.ZERO
var _pair
var _approach:=Vector3.FORWARD
var _plant:=Vector3.ZERO
var _approach_time:=0.
var _turn:=0.
var _side:=1.
var _swing:=false
var _landed:=false
var _press_gap:=0.
var _periods:Array[float]=[]
var _cycle:=SLOW_CYCLE
var _progress:=0.
var _hold_time:=0.
var _last_trace:=Vector3.ZERO
var _cam_side:=1.

func reset():
	if active:_finish()
	taps=0
	combo=0
	elapsed=0.
	tap_flash=0.
	phase=0.
	beat_in_section=0.
	_press_gap=0.
	_periods.clear()
	_progress=0.
	_hold_time=0.
	sealed.clear()
	target=null

func can_catch(bot)->bool:
	return is_instance_valid(bot) and is_instance_valid(bot.rig) and not (bot.down or bot.emerging or bot.bound) and game.can_see(bot)

func _choose_lane():
	# Leave a body length free on each side of the planted feet, even at the rail.
	var offset:Vector3=game.flat(target.position-origin)
	var toward:Vector3=offset.normalized() if offset.length()>.01 else -game.player.basis.z
	var best:float=-INF
	for degrees in [0.,25.,-25.,50.,-50.,75.,-75.,90.,-90.,135.,-135.,180.]:
		var axis:=toward.rotated(Vector3.UP,deg_to_rad(degrees))
		var root:Vector3=target.position-axis*.78
		var clearance:=INF
		for side in [-1.,1.]:
			var end:Vector3=root+axis*.63+axis.cross(Vector3.UP)*side*3.1
			clearance=minf(clearance,minf(20.24-absf(end.x),27.1-absf(end.z)))
		var score:float=minf(0.,clearance)-absf(degrees)*.003
		if score>best:
			best=score
			_approach=axis
			_plant=root
		if clearance>=0.:break
	_plant.x=clampf(_plant.x,-19.5,19.5)
	_plant.z=clampf(_plant.z,-26.35,26.35)
	_turn=atan2(-_approach.x,-_approach.z)
	_cam_side=1. if game.flight_axis.dot(-_approach)>=0. else -1.

func start(bot):
	reset()
	if game.end or game.life<=0. or not can_catch(bot):return
	game.cancel_attack()
	game.clear_meter()
	game.clear_riposte()
	game.pad.discard()
	game.dash=0
	game.relay_queued=false
	game.relay_t=0.
	game.action_fraction=0.
	game.player.velocity=Vector3.ZERO
	game.locked=bot
	game.hero.set_music_motion("",2.,0.,0,false)
	target=bot
	target.release_brace()
	target.attack=0.
	target.dazed=0.
	target.charging=false
	target.advect=Vector3.ZERO
	target.fly_out=Vector3.ZERO
	target.velocity=Vector3.ZERO
	target.vy=0.
	target.slam=false
	target.bound=true
	target.animate("Idle",.08,1.,true)
	origin=game.player.position
	_choose_lane()
	active=true
	finale=false
	_swing=false
	_landed=false
	_approach_time=0.
	_side=1.
	game.pose("Guard",.075)
	game.pad.buzz(.83,.94,.115)

func tap():
	if not active or game.paused or game.end or taps>=MAX_TAPS or elapsed>=DURATION:return
	# Each edge owns its next swing. A faster edge also speeds up the
	# current motion, including the first lift if still closing the gap.
	var period:=SLOW_CYCLE if not taps else lerpf(FAST_CYCLE,SLOW_CYCLE,smoothstep(.15,.64,_press_gap))
	_press_gap=0.
	if _swing:_cycle=minf(_cycle,period)
	elif taps>combo:_periods[combo]=minf(_periods[combo],period)
	_periods.append(period)
	taps+=1
	tap_flash=1.

func update(dt:float):
	if not active or game.paused:return
	_press_gap+=dt
	tap_flash=maxf(0.,tap_flash-dt*6.)
	if not game.circuit.intermission():elapsed=minf(DURATION,elapsed+dt)
	game.burst_time=maxf(.001,DURATION-elapsed)
	if game.end or game.life<=0. or game.stun>0. or not is_instance_valid(target) or (target.down and not (finale and _landed)):
		_finish()
		return
	if elapsed>=DURATION-.0001 and not _swing and taps==combo:
		_finish()
		return
	game.attack_gate=maxf(game.attack_gate,.15)
	for bot in game.foes:
		if not bot.down:bot.attack=0.

func _close_in(dt:float)->bool:
	var body=game.player
	_approach_time+=dt
	var drift:Vector3=game.flat(_plant-body.position)
	body.rotation.y=lerp_angle(body.rotation.y,_turn,1.-exp(-dt*23.))
	target.air=move_toward(target.air,0.,dt*9.)
	target.rig.position.y=target.air
	target.face_hero()
	body.velocity=(drift/dt).limit_length(20.)
	body.velocity.y=-10.
	if drift.length()>.065 or not body.is_on_floor() or target.air>.01:
		if _approach_time>maxf(2.,origin.distance_to(_plant)/20.+.75):
			_finish()
		elif drift.length()>.3:
			game.pose("DF",.055)
		return false
	if not taps:
		game.pose("Guard",.10)
		return false
	body.rotation.y=_turn
	body.velocity=Vector3.ZERO
	_pair=Pose.new()
	_pair.facing=body.global_basis.orthonormalized()
	_pair.capture(game,target)
	return true

func _start_swing():
	_swing=true
	_landed=false
	_progress=0.
	_hold_time=0.
	_side=1. if combo%2==0 else -1.
	finale=combo==MAX_TAPS-1
	_cycle=_periods[combo]+(FINAL_EXTRA if finale else 0.)
	_last_trace=target.rig.point("spine_03")
	if finale:
		beat_in_section=0.
		game.fx.burst()
		game.pad.buzz(.88,.91,.09)
		if game.show_panels:
			game.reactions.clear()
			game.panels.clear()
			game.eyes.play(2)

func advance(dt:float):
	if not active or game.paused:return
	if not _pair and not _close_in(dt):return
	game.player.velocity=Vector3.ZERO
	if not _swing:
		if taps<=combo:
			# Hold the ankle between presses, with a small breathing motion.
			if combo:_pair.pose(_side,1.,false,1.,.052*(1.-cos(_hold_time*5.)),0.)
			_hold_time+=dt
			return
		_start_swing()
	# Integrating the rate keeps the grip and the current pose continuous
	# when a faster tap arrives partway through the arc or the rebound.
	_progress+=dt/_cycle
	# Snap exact frame boundaries to avoid a one-tick delay from roundoff.
	if is_equal_approx(_progress,LAND_PHASE):_progress=LAND_PHASE
	if _progress>=1.-.000001:_progress=1.
	phase=minf(1.,_progress/LAND_PHASE)
	# Both cut-ins end at 1.76. Show the last 30% of the descent in world view.
	if finale:beat_in_section=phase*2.5
	# Cock the shoulders, let the hips lead the arc, then accelerate into the deck.
	var first:bool=combo==0
	var pull:=.23 if first else .0
	var u:=clampf((phase-pull)/(1.-pull),0.,1.)
	var sweep:=.8*smoothstep(.0,1.,u)+.2*pow(u,6.)
	var settle:=clampf((_progress-LAND_PHASE)/(1.-LAND_PHASE),0.,1.)
	var bounce:=sin(PI*settle)*pow(1.-settle,2.)
	var reach:=smoothstep(0.,pull,phase) if first else 1.
	if not _landed:
		_pair.pose(_side,sweep,first,reach,0.,0.)
		var trace:Vector3=target.rig.point("spine_03")
		if phase>.35 and phase<.99:game.fx.flight(_last_trace,trace,finale)
		_last_trace=trace
		if phase>=1.:
			_landed=true
			_impact()
			if game.end or (target.down and not finale):
				_finish()
				return
	else:
		_pair.pose(_side,1.-bounce*.078,false,1.,bounce, smoothstep(.24,1.,settle) if finale else 0.)
	if settle>=1.:
		_swing=false
		if finale:_finish()

func _impact():
	combo+=1
	var point:Vector3=_pair.contact
	var dir:Vector3=game.player.basis.x*_side
	game.history.append("BurstSlam")
	if game.history.size()>64:game.history.pop_front()
	game.contacts+=1
	game.contact_world=point
	game.impulse=1.34 if finale else .86+combo*.065
	game.impulse_recoil=game.impulse
	game.impact_side=_side
	game.flash=.71 if finale else .34
	game.add_ink(point,true,_side)
	game.fx.contact(point,true,_side)
	game.fx.scuff(point,dir,1.3)
	game.fx.shock(point,3.7 if finale else 1.18+.14*combo)
	if finale:
		game.fx.detonate(point,RADIUS)
		game.pad.buzz(.98,1.,.16)
	else:game.pad.contact(8,true,true)
	game.register_hit(false,game.Style.BURST)
	for bot in game.foes:
		var primary:bool=bot==target
		var away:Vector3=game.flat(bot.position-point)
		if not primary and (not finale or bot.down or bot.bound or bot.emerging or away.length_squared()>RADIUS*RADIUS or not game.can_see(bot)):continue
		var damage:=6.8 if primary else 4.6
		if not finale:damage=3.25 if combo==3 else 2.5
		if finale:sealed[bot]=true
		var before:Transform3D=bot.transform
		game.deal(bot,damage,8,"Crush",dir if primary else away.normalized(),point if primary else bot.aim(1.),finale)
		if primary:
			# take() turns the victim to face the hero. Restore the shared pose.
			bot.transform=before
			bot.advect=Vector3.ZERO
		else:
			game.fx.contact(bot.aim(1.),false,-_side)
			if not bot.down:
				bot.knock_flat()
				bot.advect=away.normalized()*2.6
		if bot.down:game.credit(bot)

func camera(pivot:Vector3)->Array:
	var side:Vector3=_approach.cross(Vector3.UP)
	var rise:=sin(phase*PI) if _swing else 0.
	var follow:=0.
	if _pair:
		follow=clampf((target.rig.point("spine_03")-pivot).dot(side)*.21,-.51,.51)
	var gaze:=pivot+_approach*.47+side*follow+Vector3.UP*(rise*.54-.13)
	var lens:=gaze-_approach*_cam_side*(4.25+.42*rise)+Vector3.UP*(1.45+.45*rise)
	lens+=side*(.52*sin(elapsed*1.65)-follow*.52)
	return [lens,gaze,52.+4.*rise]

func _finish():
	active=false
	finale=false
	_swing=false
	game.eyes.clear()
	if _pair:
		_pair.restore(combo>0)
		_pair=null
	elif is_instance_valid(target):
		target.bound=false
		if not target.down:target.animate("Idle",.1,1.,true)
	game.burst_time=0.
	game.clear_meter()
	game.pad.discard()
	game.hero.set_music_motion("",2.,0.,0,false)
	game.player.velocity=Vector3.DOWN*3.2
	game.locked=target if is_instance_valid(target) and not target.down else null
	target=null
	if not game.end and game.life>0.:
		game.pose("Guard" if game.player.is_on_floor() else "Jump",.09)
