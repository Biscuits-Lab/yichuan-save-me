extends RefCounted
## Real-time 4 x 8 counts. Movement is authored as velocity; the player body's
## normal floor, slope and boundary collisions still resolve every physics tick.
const RADIUS := 4.8
const GRACE := .14
var game
var active := false
var finale := false
var section := 1
var beat_in_section := 0.
var taps := 0
var target
var phase := 0.
var combo := 0
var grace_left := 0.
var origin := Vector3.ZERO

var _start_time := 0.
var _last_tap := 0.
var _pending := false
var _first := false
var _busy := false
var _time := 0.
var _contact := 0.
var _struck := false
var _dive := false
var _start_yaw := 0.
var _direction := Vector3.FORWARD
var _side := 1.
var _foot := Vector3.ZERO
var _tick := 0
var _recent := []
var _end_point := Vector3.ZERO
var _granted_boost := false

func reset():
	if active:_finish()
	section=1
	beat_in_section=0.
	taps=0
	combo=0
	phase=0.
	grace_left=0.
	origin=Vector3.ZERO
	target=null
	_recent.clear()

func start(bot):
	reset()
	if game.end or game.life<=0. or not _available(bot):return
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
	target=bot
	target.release_brace()
	target.stagger=.48
	target.attack=0.
	target.advect=Vector3.ZERO
	origin=game.player.position
	_start_time=game.music_time
	_last_tap=_start_time
	grace_left=2.*game.BEAT_SEC+GRACE
	active=true
	finale=false
	_granted_boost=false
	_first=true
	_busy=false
	_pending=false
	_tick=0

func tap():
	if not active or game.paused or game.end:return
	if not finale and game.music_time-_last_tap>2.*game.BEAT_SEC+GRACE:return
	taps+=1
	_last_tap=game.music_time
	# One buffered strike, regardless of button mashing during the flight.
	_pending=true

func update(_dt:float):
	if not active or game.paused:return
	var now:float=game.music_time
	var beats:float=maxf(0.,(now-_start_time)/game.BEAT_SEC)
	if game.end or game.life<=0. or game.stun>0. or beats>=32.:
		if beats>=32.:beat_in_section=8.
		_finish()
		return
	grace_left=maxf(0.,2.*game.BEAT_SEC+GRACE-(now-_last_tap))
	if not finale and grace_left<=0.:
		_finish()
		return
	section=mini(4,1+floori(beats/8.))
	beat_in_section=beats-(section-1)*8.
	if section==4 and not finale:
		finale=true
		game.fx.burst()
		game.pad.buzz(.96,1.,.14)
		game.impulse=.93
		game.flash=.67
		_granted_boost=game.burst_time<=0.
		game.burst_time=maxf(game.burst_time,8.*game.BEAT_SEC)
	if finale:grace_left=(32.-beats)*game.BEAT_SEC
	game.attack_gate=maxf(game.attack_gate,.15)
	for bot in game.foes:
		if _available(bot):bot.attack=0.

func _available(bot)->bool:
	return is_instance_valid(bot) and not bot.down and not bot.bound

func _next_target():
	var best
	var score:=INF
	for bot in game.foes:
		if not _available(bot):continue
		# Vary the length of the crossing on each eight, without teleporting.
		var spacing:float=[4.6,8.25,6.2,5.2][section-1]
		var cost:float=absf(game.gap(bot)-spacing)
		if bot==target:cost+=18.
		elif bot in _recent:cost+=9.
		if not game.can_see(bot):cost+=30.
		if cost<score:
			score=cost
			best=bot
	return best

func _launch(bot):
	var rebound:bool=combo>0 and target==bot
	target=bot
	game.locked=bot
	_recent.append(bot)
	if _recent.size()>3:_recent.pop_front()
	origin=game.player.position
	var delta:Vector3=game.flat(bot.position-origin)
	var distance:=delta.length()
	_direction=delta.normalized() if distance>.01 else -game.player.basis.z
	# One opponent left: spring off the last contact and attack the flank,
	# instead of repeatedly kicking from an identical point in space.
	if rebound:
		for angle in [.88,-.88]:
			var next:=_direction.rotated(Vector3.UP,angle)
			var at:Vector3=bot.position-next*1.6
			if absf(at.x)<20.20 and absf(at.z)<27.1:
				_direction=next
				break
	_start_yaw=game.player.rotation.y
	_side=1. if combo%2==0 else -1.
	_dive=(combo+section)%2==0
	_tick=0
	_time=0.
	_contact=maxf(.155 if finale else .192,(distance-1.24)/34.)
	_struck=false
	phase=0.
	_busy=true
	bot.stagger=maxf(bot.stagger,_contact+.15)
	bot.advect=Vector3.ZERO
	var clip:="Dive" if _dive else "K3"
	var key:=14. if _dive else 19.
	game.pose(clip,.036,key/(60.*_contact),true)
	_foot=game.hero.point("ball_r")
	game.history.append(clip)
	if game.history.size()>64:game.history.pop_front()

func advance(dt:float):
	if not active or game.paused:return
	var body=game.player
	if not _busy:
		if _first:
			# Give the perfect dodge a visible lateral takeoff before the first kick.
			var takeoff:float=(game.music_time-_start_time)/.135
			if takeoff<1.:
				body.velocity=-body.basis.x*3.5+Vector3.UP*4.1
				return
		if _first or _pending:
			var next=target if _first and _available(target) else _next_target()
			if next==null:
				# A route wave takes 0.67 seconds to replenish. Keep the next
				# press queued for the first living target instead of a corpse.
				target=null
				game.locked=null
				body.velocity=Vector3.DOWN*2.
				# Training targets stand up again. Keep the full eight-count
				# reward and consume the queued tap as soon as one is ready.
				if game.route and game.circuit.wave_delay<=0.:_finish()
				elif body.is_on_floor():game.pose("Guard",.09)
				return
			if not _first:_pending=false
			_first=false
			_launch(next)
		else:
			body.velocity=Vector3.DOWN*2.8
			game.pose("Guard" if body.is_on_floor() else "Jump",.09)
			return
	if not is_instance_valid(target) or (target.down and not _struck):
		_busy=false
		_pending=true
		body.velocity=Vector3.ZERO
		return
	_time+=dt
	_tick+=1
	var duration:=_contact+.118
	phase=minf(_time/duration,1.)
	var ratio:=clampf(_time/_contact,0.,1.)
	var flank:=_direction.cross(Vector3.UP)*_side
	var goal:Vector3
	if not _struck:
		# K3 reaches 1.41 m at frame 19, the diving heel 1.19 m at frame 14.
		_end_point=target.position-_direction*(1.33 if _dive else 1.53)
		_end_point.y+=target.air+(.67 if _dive else .23)
		var arc:=sin(PI*ratio)
		var drive:=smoothstep(0.,1.,ratio)
		goal=origin.lerp(_end_point,drive)+flank*(.34*arc)+Vector3.UP*arc*(.64 if _dive else .44)
		body.rotation.y=lerp_angle(_start_yaw,atan2(-_direction.x,-_direction.z),smoothstep(0.,.72,ratio))
		if _time>_contact and game.gap(target)<1.99 and absf(body.position.y-_end_point.y)<.54 and game.can_see(target):
			_struck=true
			game.hero.seek_frame(14. if _dive else 19.)
			_impact()
			if game.end:
				_finish()
				return
	else:
		var release:=smoothstep(0.,1.,(_time-_contact)/.118)
		goal=_end_point+(-_direction*.28+flank*.18+Vector3.UP*.19)*release
	# Compensate the gravity applied immediately before the normal move_and_slide.
	body.velocity=((goal-body.position)/maxf(.001,dt)).limit_length(53.)+Vector3.UP*19.*dt
	if _tick%2==0:
		var boot:Vector3=game.hero.point("ball_r")
		game.fx.flight(_foot,boot,finale)
		_foot=boot
	var pose_phase:=ratio+maxf(0.,(_time-_contact)/.118)
	if _time>=duration:
		_busy=false
		body.velocity.y=minf(body.velocity.y,0.)
		game.hero.set_music_motion("",2.,0.,0,false)
	else:
		game.hero.set_music_motion("Dive" if _dive else "K3",pose_phase,1. if finale else .84,combo,true)

func _impact():
	combo+=1
	var id:=8 if _dive else 13
	var point:Vector3=target.aim(1.19)-_direction*.20
	var center:Vector3=target.position
	game.contacts+=1
	game.contact_world=point
	game.impulse=1.15 if finale else .83
	game.impulse_recoil=game.impulse
	game.impact_side=_side
	game.flash=.79 if finale else .46
	game.add_ink(point,true,_side)
	game.fx.contact(point,true,_side)
	if finale:
		game.fx.detonate(center,RADIUS)
		game.pad.buzz(.94,1.,.125)
	else:game.pad.contact(id,false,true)
	for bot in game.foes:
		if not _available(bot):continue
		var primary:bool=bot==target
		var away:Vector3=bot.position-center
		if not primary and (not finale or away.length_squared()>RADIUS*RADIUS or not game.can_see(bot)):continue
		var dir:Vector3=game.flat(away).normalized() if not primary else _direction
		var damage:=6.8 if primary else 4.6
		if not finale:damage=minf(1.20+.22*section,maxf(0.,bot.hp-.05))
		bot.take(damage,id,"Crush" if _dive else "Drive",dir)
		if not primary:game.fx.contact(bot.aim(1.),false,-_side)
		if not bot.down:
			bot.advect=dir*(2.6 if finale else 1.)
			if not _dive and primary:
				bot.air=maxf(bot.air,.015)
				bot.vy=4.2 if finale else 3.15
				bot.slam=false
				bot.animate("AirLift",.03,1.,true)
			bot.brace(.076 if finale else .045)
		game.chain+=1
		game.best=maxi(game.best,game.chain)
		game.chain_t=game.combo_grace
		game.style.hit(id,false)
		game.style.gain(10. if finale else 5.,"爆气飞踹" if finale else "连环飞踹")
		game.circuit.hit()
		if bot.down:game.credit(bot)
		if game.end:break

func _finish():
	active=false
	finale=false
	_busy=false
	_pending=false
	_first=false
	grace_left=0.
	if _granted_boost:game.burst_time=0.
	game.clear_meter()
	game.pad.discard()
	game.hero.set_music_motion("",2.,0.,0,false)
	game.player.velocity=Vector3.DOWN*3.2
	game.locked=target if _available(target) else null
	target=null
	if not game.end and game.life>0.:
		game.pose("Guard" if game.player.is_on_floor() else "Jump",.09)
