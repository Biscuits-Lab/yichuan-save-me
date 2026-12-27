extends RefCounted
## R3 + L3 spends a full meter. Every new physical press can queue one
## follow-up, regardless of the normal face, shoulder or trigger bindings.
const DURATION:=6.
const BUILD_AT:=2.2
const FINALE_AT:=4.4
const RADIUS:=4.8
const MOVES:=[
	[13,"K3",19,"Drive",1.5,.23,"ball_r"],
	[10,"Reap",21,"AirReverse",1.12,.17,"hand_r"],
	[12,"K2",15,"Whip",1.29,.16,"ball_l"],
	[6,"Rise",11,"AirLift",1.03,.02,"hand_r"],
	[7,"Aerial",8,"AirCombo",1.12,.24,"hand_r"],
	[8,"Dive",14,"Crush",1.32,.67,"ball_r"]]
var elapsed:=0.
var _move:Array
var _fresh:=true
var tap_flash:=0.
var game
var active := false
var finale := false
var section := 1
var taps := 0
var target
var phase := 0.
var combo := 0
var origin := Vector3.ZERO
var throw_count:=0
var launch_count:=0
var chase_count:=0

# The first deliberate input links a grounded hit, a two-body throw and an
# airborne pursuit. Subsequently each new edge supplies one more strike.
enum Link { NONE, CATCH, LIFT, CHASE }
var _next_link:=Link.NONE
var _pair=preload("res://code/throw_move.gd").new()
var _throw_landed:=false
var _flurry:=0

var _pending:=false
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

func reset():
	if active:_finish()
	section=1
	elapsed=0.
	tap_flash=0.
	taps=0
	combo=0
	throw_count=0
	launch_count=0
	chase_count=0
	_flurry=0
	_next_link=Link.NONE
	_throw_landed=false
	phase=0.
	origin=Vector3.ZERO
	target=null
	_recent.clear()

func start(bot):
	reset()
	if game.end or game.life<=0. or not _available(bot):return
	game.cancel_attack()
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
	active=true
	game.burst_time=DURATION
	finale=false
	_fresh=true
	_busy=false
	_pending=false
	_tick=0
	game.pose("Guard",.075)
	game.pad.buzz(.83,.94,.115)

func tap():
	if not active or game.paused or game.end:return
	taps+=1
	tap_flash=1.
	_pending=true

func drives(bot)->bool:
	# The bound victim is posed directly by the paired animation. All other
	# actors keep their exact pose until they take part in a contact.
	if not active or _fresh or bot!=target or not is_instance_valid(bot) or bot.bound:return false
	# Once a reaction settles, even the focus cannot walk or pursue on AI time.
	return _busy or _pair.active or _next_link!=Link.NONE or bot.air>0. or bot.stagger>0. or bot.brace_time>0.

func update(dt:float):
	if not active or game.paused:return
	tap_flash=maxf(0.,tap_flash-dt*6.)
	# Wall delta is supplied before any local combat slowdown.
	elapsed=minf(DURATION,elapsed+dt)
	game.burst_time=maxf(0.,DURATION-elapsed)
	if game.end or game.life<=0. or game.stun>0. or elapsed>=DURATION-.0001:
		_finish()
		return
	section=1 if elapsed<BUILD_AT else (2 if elapsed<FINALE_AT else 3)
	if section==3 and not finale:
		finale=true
		game.fx.burst()
		game.pad.buzz(.96,1.,.14)
		game.impulse=.93
		game.flash=.67
	game.attack_gate=maxf(game.attack_gate,.15)

func _available(bot)->bool:
	return is_instance_valid(bot) and not bot.down and not bot.bound and not bot.emerging and bot.hp>0.

func first_target(preferred):
	return preferred if _available(preferred) else _next_target()

func _next_target():
	var best
	var score:=INF
	for bot in game.foes:
		if not _available(bot):continue
		var cost:float=game.gap(bot)
		if bot==target:cost+=12.
		elif bot in _recent:cost+=5.
		if not game.can_see(bot):cost+=30.
		if cost<score:
			score=cost
			best=bot
	return best

func _launch(bot,move_index:int):
	var rebound:bool=combo>0 and target==bot
	target=bot
	game.locked=bot
	if _recent.is_empty() or _recent.back()!=bot:
		_recent.append(bot)
		if _recent.size()>3:_recent.pop_front()
	origin=game.player.position
	var delta:Vector3=game.flat(bot.position-origin)
	var distance:=delta.length()
	_direction=delta.normalized() if distance>.01 else -game.player.basis.z
	# Alternate the approach on consecutive hits without circling the victim.
	if rebound:
		var sweep:=.45 if combo%2 else -.45
		for angle in [sweep,-sweep]:
			var next:=_direction.rotated(Vector3.UP,angle)
			var at:Vector3=bot.position-next*1.6
			if absf(at.x)<20.20 and absf(at.z)<27.1:
				_direction=next
				break
	_start_yaw=game.player.rotation.y
	_side=1. if combo%2==0 else -1.
	_move=MOVES[move_index]
	_dive=_move[0]==8
	_tick=0
	_time=0.
	_contact=maxf(.155 if finale else .182,(distance-1.24)/34.)
	_struck=false
	phase=0.
	_busy=true
	bot.attack=0.
	bot.stagger=maxf(bot.stagger,_contact+.15)
	bot.advect=Vector3.ZERO
	var clip:String=_move[1]
	var key:float=_move[2]
	game.pose(clip,.036,key/(60.*_contact),true)
	_foot=game.hero.point(_move[6])
	game.history.append(clip)
	if game.history.size()>64:game.history.pop_front()

func _catch():
	var body=game.player
	target.air=0.
	target.vy=0.
	target.slam=false
	target.rig.position.y=0.
	target.bound=true
	target.release_brace()
	body.velocity=Vector3.ZERO
	origin=body.position
	game.face(target.position)
	_pair.start(game,target)
	_throw_landed=false
	if not _pair.active:
		target.bound=false
		return
	game.history.append("ShoulderThrow")
	if game.history.size()>64:game.history.pop_front()

func throw_impact(bot):
	if not active or not _pair.active or bot!=target or _throw_landed:return
	_throw_landed=true
	bot.bound=false
	throw_count+=1
	_move=[4,"ShoulderThrow",60,"AirKO",0.,0.,"hand_r"]
	_direction=-game.player.basis.z
	_impact()
	game.fx.scuff(bot.position,_direction,1.18)
	if not bot.down:
		bot.release_brace()
		bot.knock_flat()
		_next_link=Link.LIFT

func advance(dt:float):
	if not active or game.paused:return
	var body=game.player
	if _pair.active:
		body.velocity=Vector3.ZERO
		phase=clampf((_pair.frame+1.)/_pair.END,0.,1.)
		_pair.advance(dt)
		return
	if not _busy:
		if game.circuit.intermission():
			_next_link=Link.NONE
			if game.circuit.arriving:body.rotation.y=lerp_angle(body.rotation.y,game.yaw,1.-exp(-dt*14.))
			target=null
			game.locked=null
			body.velocity=Vector3.DOWN*2.
			game.pose("Guard" if body.is_on_floor() else "Jump",.10)
			return
		if _next_link==Link.CATCH and _available(target) and target.air>.02:
			body.velocity=Vector3.DOWN*6.
			return
		if _next_link!=Link.NONE:
			var link:=_next_link
			_next_link=Link.NONE
			if _available(target):
				if link==Link.CATCH:
					if game.gap(target)<2.2 and game.can_see(target):
						_catch()
						return
				elif link==Link.LIFT:
					_launch(target,3)
					_next_link=Link.CHASE
				else:
					_launch(target,4)
		if not _busy and _pending:
			# Keep related strikes in the same shot and change targets every three hits.
			var stay:=_fresh or _flurry%3!=0
			var next=target if stay and _available(target) else _next_target()
			if next==null:
				_finish()
				return
			_pending=false
			if _fresh and DURATION-elapsed>2.55:
				_next_link=Link.CATCH
				_launch(next,5 if next.air>.02 else 2)
			else:
				_launch(next,_flurry%MOVES.size())
				_flurry+=1
			_fresh=false
		elif not _busy:
			body.velocity=Vector3.DOWN*2.8
			game.pose("Guard" if body.is_on_floor() else "Jump",.09)
			return
	if not is_instance_valid(target) or (target.down and not _struck):
		_busy=false
		_next_link=Link.NONE
		body.velocity=Vector3.ZERO
		return
	_time+=dt
	_tick+=1
	var recover:=.18 if _next_link==Link.CATCH else .118
	var duration:=_contact+recover
	phase=minf(_time/duration,1.)
	var ratio:=clampf(_time/_contact,0.,1.)
	var flank:=_direction.cross(Vector3.UP)*_side
	var goal:Vector3
	if not _struck:
		_end_point=target.position-_direction*float(_move[4])
		_end_point.y+=target.air+float(_move[5])
		var arc:=sin(PI*ratio)
		var drive:=smoothstep(0.,1.,ratio)
		var lift:=.64 if _dive else (.06 if _move[0]==6 or _next_link==Link.CATCH else .35)
		goal=origin.lerp(_end_point,drive)+flank*(.24*arc)+Vector3.UP*arc*lift
		body.rotation.y=lerp_angle(_start_yaw,atan2(-_direction.x,-_direction.z),smoothstep(0.,.72,ratio))
		if _time>_contact and game.gap(target)<1.99 and absf(body.position.y-_end_point.y)<.54 and game.can_see(target):
			_struck=true
			game.hero.seek_frame(_move[2])
			_impact()
			if game.end:
				_finish()
				return
	else:
		var release:=smoothstep(0.,1.,(_time-_contact)/recover)
		goal=_end_point+(-_direction*.28+flank*.18+Vector3.UP*.19)*release
		if _next_link==Link.CATCH:
			goal=_end_point.lerp(target.position-_direction*.92,release)
	# Compensate the gravity applied immediately before the normal move_and_slide.
	body.velocity=((goal-body.position)/maxf(.001,dt)).limit_length(53.)+Vector3.UP*19.*dt
	if _tick%2==0:
		var boot:Vector3=game.hero.point(_move[6])
		game.fx.flight(_foot,boot,finale)
		_foot=boot
	var pose_phase:=ratio+maxf(0.,(_time-_contact)/recover)
	if _time>=duration:
		_busy=false
		if not _struck:_next_link=Link.NONE
		body.velocity.y=minf(body.velocity.y,0.)
		game.hero.set_music_motion("",2.,0.,0,false)
	else:
		game.hero.set_music_motion(_move[1],pose_phase,1. if finale else .84,combo,true)

func _impact():
	combo+=1
	var id:int=_move[0]
	if id==6:launch_count+=1
	if id==7 and target.air>.05:chase_count+=1
	var point:Vector3=target.aim(.28 if _pair.active else 1.19)-_direction*.20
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
		if not finale:damage=2.5 if section==1 else 3.25
		game.register_hit()
		game.deal(bot,damage,id,_move[3] if primary else "Crush",dir,point if primary else bot.aim(1.))
		if not primary:game.fx.contact(bot.aim(1.),false,-_side)
		if not bot.down:
			bot.advect=dir*(2.6 if finale else 1.)
			if id in [6,13] and primary:
				bot.air=maxf(bot.air,.015)
				bot.vy=7.75 if id==6 else (4.2 if finale else 3.15)
				bot.slam=false
				bot.animate("AirLift",.03,1.,true)
			bot.brace(.076 if finale else .045)
		if bot.down:game.credit(bot)
		if game.end:break

func _finish():
	_pair.reset()
	_next_link=Link.NONE
	active=false
	finale=false
	_busy=false
	_pending=false
	game.burst_time=0.
	game.eyes.clear()
	game.pad.discard()
	game.hero.set_music_motion("",2.,0.,0,false)
	game.player.velocity=Vector3.DOWN*3.2
	game.locked=target if _available(target) else null
	target=null
	if not game.end and game.life>0.:
		game.pose("Guard" if game.player.is_on_floor() else "Jump",.09)
