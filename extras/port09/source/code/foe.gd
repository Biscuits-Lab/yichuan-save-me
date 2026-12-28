extends CharacterBody3D

var game
var rig
var spawn:Vector3
var serial:int
var max_hp:=18.0
var champion:=false
var lunge:=false
var combo:=false
var hp:=18.0
var display_hp:=18.0
# Independent posture. Sustain pressure with two clean punches, or six on an elite.
var execution:=0.
const SEALS:=2
var finishes:=0
var credited:=false
const PRESSURE:={1:.50,2:.55,3:.38,4:.78,5:.80,6:.60,7:.32,8:.70,9:.44,10:.66,11:.46,12:.55,13:.61,14:.48,15:.52}
var dazed:=0.
var down:=false
var down_timer:=0.0
var stagger:=0.0
var brace_time:=0.0
var air:=0.0
var vy:=0.0
var slam:=false
var bound:=false
var attack:=0.0
var wait:=1.2
var advect:=Vector3.ZERO
var bar:=0.0
var emerging:=false
var rise_clock:=0.
var rise_duration:=.84
var charging:=false
var charge_speed:=0.
var charge_left:=0.
# The 34-frame Blender gait was baked against a 4.6 m/s belt.
const RUN_MPS:=4.60
var run_rate:=1.
var current:=""
var landed:=0
var impact_time:=0.0
var reaction:=""
var last_hit:=-1.0

func body_radius()->float:
	return .35

func setup(context,model,at:Vector3,id:int):
	game=context
	serial=id
	name="E%02d"%(id+1)
	collision_layer=4
	collision_mask=1
	spawn=at
	position=at+Vector3.UP*.02
	floor_snap_length=.32
	floor_max_angle=.92
	var capsule:=CapsuleShape3D.new()
	capsule.radius=body_radius()
	capsule.height=2.01
	var shape:=CollisionShape3D.new()
	shape.shape=capsule
	shape.position.y=1.005
	add_child(shape)
	rig=model.instantiate()
	add_child(rig)
	wait=1.3+float(id%4)*.33
	face_hero()
	animate("Idle")

# While the floor opens keep the body on the collision plane. The visual
# descends below it, and all normal selectors ignore the dormant opponent.
func surface_after(delay:float):
	emerging=true
	down=true
	rise_clock=-delay
	rise_duration=1.04 if champion else .84
	rig.position.y=-2.5
	rig.visible=false
	var clip:Animation=rig.player.get_animation("GetUp")
	animate("GetUp",.01,clip.length/(rise_duration+delay),true)

func rise(dt:float):
	rise_clock+=dt
	if rise_clock<.18:return
	var t:=smoothstep(.18,rise_duration-.09,rise_clock)
	rig.visible=true
	rig.position.y=lerpf(-2.5 if champion else -2.12,0.,t)
	face_hero()
	if rise_clock<rise_duration:return
	emerging=false
	down=false
	rig.position.y=0.
	charging=true
	wait=0.
	charge_left=3.35
	charge_speed=0.
	animate("Run",.10)
	if champion:game.pad.buzz(.33,.46,.073)

func promote():
	champion=true
	execution=0.
	max_hp=48.0
	display_hp=max_hp
	hp=max_hp
	rig.scale=Vector3.ONE*1.16
	rig.redline(false)
	wait=1.0
	bar=99

func enraged()->bool:
	return finishes>0 or hp<=max_hp*.5

func enter_redline():
	rig.redline(true)
	game.sfx.cue("prime",.45,.74)

func aim(height:=1.17)->Vector3:
	return global_position+Vector3.UP*(air+height)

func animate(key:String,blend:=.055,rate:=1.0,force:=false):
	if force or key!=current:
		current=key
		rig.play_move(key,blend,rate*.82 if key=="Idle" and champion else rate)
		if key=="Run":
			run_rate=0.
			# Split the crowd between left and right contact poses.
			if serial%2:rig.player.seek(rig.player.current_animation_length*.5,true)

func sync_playback(tempo:float):
	if brace_time>0.:return
	# A held relay should not interrupt the flight of a finished target.
	if down and air>0. and game.shock.active and game.shock.beat==game.shock.RELAY:
		rig.player.speed_scale=1.
	elif current=="Run":
		rig.player.speed_scale=tempo*run_rate
	else:
		rig.player.speed_scale=tempo

func face_hero():
	var offset:Vector3=game.player.global_position-global_position
	if offset.x*offset.x+offset.z*offset.z>.0001:
		rotation.y=atan2(-offset.x,-offset.z)

func pressure(move:int)->float:
	var amount:float=PRESSURE.get(move,.4)
	return amount/(2.85 if champion else 1.)

func take(damage:float,move:int,anim:String,dir:Vector3,finisher:=false):
	if down: return
	charging=false
	dazed=0.
	if game.riposte_target==self:game.clear_riposte()
	release_brace()
	face_hero()
	var prior:=hp
	# Two independent life bars per opponent. Ordinary attacks can break
	# posture, but only a committed finisher consumes the current seal.
	if finisher:
		finishes+=1
		execution=0.
		hp=0. if finishes>=SEALS else max_hp
		if hp>0.:display_hp=hp
	else:hp=maxf(minf(prior,.05),hp-damage)
	if champion and hp>0 and (finisher or (hp<=max_hp*.5 and prior>max_hp*.5)):
		enter_redline()
	if hp<.0001:
		hp=0.0
		execution=0.
	elif not finisher and damage>0. and game.shock.target!=self:
		execution=minf(1.,execution+pressure(move))
	bar=3.0
	wait=.68
	attack=0
	impact_time=.1
	last_hit=game.clock
	reaction=anim
	stagger=.46 if champion else .57
	advect=Vector3.ZERO
	if hp<=0.0:
		down=true
		down_timer=0
		if air>0:
			slam=true
			vy=-7.60
			anim="AirSpike"
		else:
			anim="KickKO" if move in [13,14,15] else "KO"
			advect=dir*2.35
	elif move==6 and air<=.01:
		air=.005
		vy=7.80
		slam=false
		anim="AirLift"
	elif move==8 and air>0:
		vy=-7.60
		slam=true
		anim="AirSpike"
	elif air>0:
		vy=clampf(2.40+1.45*(1.7-air),1.18,3.75)
		anim="AirReverse" if move==7 and anim=="AirReverse" else "AirCombo"
	elif move in [4,13,14,15]:
		advect=dir*((2.25 if move==4 else 1.15) if not champion else .78)
	if not bound:
		animate(anim,.028,1.0,true)

# The launch finisher carries horizontal travel through the aerial KO.
var fly_out:=Vector3.ZERO
func launch_ko(dir:Vector3):
	air=maxf(.012,air)
	slam=false
	vy=7.72
	advect=Vector3.ZERO
	fly_out=dir*6.9
	animate("AirLift",.028,1.,true)

func release_brace():
	if brace_time>0:rig.set_frozen(false)
	brace_time=0

func brace(length:float):
	# Load the initial recoil pose, hold the collision, then follow through.
	rig.player.advance(minf(.033,length*.55))
	brace_time=minf(.082,length*.74)
	rig.set_frozen(true)

func knock_flat():
	attack=0.
	advect=Vector3.ZERO
	if air>0.:
		vy=-11.
		slam=true
	else:
		animate("AirKO",.032,1.,true)
	if not down:stagger=.88

func daze():
	dazed=2.4
	attack=0.
	stagger=dazed
	advect=Vector3.ZERO
	vy=-9.
	slam=false
	animate("Crush",.06,.35,true)

func reset():
	charging=false
	charge_speed=0.
	lunge=false
	combo=false
	if champion:rig.redline(false)
	credited=false
	rig.body.visible=true
	rig.visible=true
	finishes=0
	dazed=0.
	down=false
	execution=0.
	release_brace()
	fly_out=Vector3.ZERO
	down_timer=0.0
	hp=max_hp
	display_hp=max_hp
	stagger=0
	bar=0
	air=0
	attack=0
	wait=1.35
	bound=false
	advect=Vector3.ZERO
	velocity=Vector3.ZERO
	rig.position.y=0
	face_hero()
	animate("Idle")

func step(dt:float):
	if emerging:return
	# Let a finished opponent complete its own arc during a held relay prompt.
	var speed:float=game.tempo
	if down and air>0. and game.shock.active and game.shock.beat==10:
		dt/=speed
		speed=1.
	bar=maxf(bar-dt,0)
	wait=maxf(wait-dt,0)
	stagger=maxf(stagger-dt,0)
	impact_time=maxf(impact_time-dt,0)
	display_hp=move_toward(display_hp,hp,dt*3.4)
	if bound: return
	if dazed>0.:
		if not (game.shock.active and game.shock.target==self and game.shock.beat==10):
			dazed=maxf(0.,dazed-dt)
		stagger=maxf(stagger,dazed)
		if air<=0. and dazed>0.:animate("Crush",.075,.35)
	if brace_time>0:
		brace_time=maxf(0.,brace_time-dt)
		if not brace_time:rig.set_frozen(false)
		return
	if air>0:
		if not fly_out.is_zero_approx():
			velocity=fly_out*speed
			move_and_slide()
			fly_out=fly_out.move_toward(Vector3.ZERO,dt*6.2)
			if vy<.2 and current=="AirLift":animate("AirReverse",.09)
		var grav:=43.0 if slam else 17.2
		air+=dt*(vy-.5*grav*dt)
		vy-=grav*dt
		if air>=2.24:
			air=2.24
			vy=minf(vy,0)
		if game.shock.active and self==game.shock.target and game.shock.branch==2 and not game.shock.retry_beat and not dazed and not down and vy<0. and air<.95:
			# Preserve the juggle while late inputs hold the shot.
			air=.95
			vy=0.
		if air<=0:
			air=0
			landed+=1
			fly_out=Vector3.ZERO
			stagger=.06 if game.riposte_target==self else (.62 if slam else .45)
			animate("AirKO" if down else ("Slam" if slam else "Land"),.024)
			game.land_hit(self,slam)
			slam=false
		rig.position.y=air
		return
	# AirKO ends flat on the ground. A living foe rolls up during the
	# remaining stun instead of snapping straight from the floor to Idle.
	if current=="AirKO" and not down and not dazed and stagger>0. and stagger<=.54:
		var lift:Animation=rig.player.get_animation("GetUp")
		animate("GetUp",.082,lift.length*.81/maxf(.38,stagger))
	var drift:=advect
	advect=advect.move_toward(Vector3.ZERO,dt*10)
	var delta:Vector3=game.player.global_position-global_position
	delta.y=0
	var gap:=delta.length()
	if down:
		# Training dummies recover faster during the final bar, so a team
		# knockout doesn't leave the rest of the burst without a target.
		var recover:=2.25 if game.flight.finale and not game.route and not game.trial else 1.
		down_timer+=dt*recover
		if game.route and down_timer>2.0:rig.visible=false
		if not game.route:
			if down_timer>=1.75: animate("GetUp",.11,recover)
			if down_timer>=3.08:
				reset()
				return
	elif game.life<=0 or game.end!=0:
		attack=0
		if stagger<=0: animate("Idle",.15)
	elif stagger<=0:
		var answering:bool=game.riposte_target==self
		var aggressive:bool=game.enemies_attack and not (game.shock.active or game.slam.active or game.flight.active or game.tech_kind)
		if not aggressive and not answering:attack=0.
		drift+=fight(dt,gap,delta,aggressive)
	var spacing:=.96 if champion else .73
	if not down and (not champion or not attack) and gap<spacing and gap>.01:
		drift-=delta.normalized()*minf(2.1,(spacing-gap)*12)
	if not down and (game.trial or game.route):
		for other in game.foes:
			if other==self or other.down: continue
			var away:Vector3=position-other.position
			away.y=0
			if away.length_squared()<1.1:
				drift+=away.normalized()*(1.08-away.length())*3.5
	velocity.x=drift.x
	velocity.z=drift.z
	velocity.y=-1.0 if is_on_floor() else maxf(velocity.y-22*dt,-28)
	var previous:=position
	velocity*=game.tempo
	move_and_slide()
	velocity/=game.tempo
	if current=="Run":
		# Use the distance after collision and braking. The simulation delta
		# already contains slow motion, restored once in sync_playback().
		var stride:=Vector2(position.x-previous.x,position.z-previous.z).length()
		run_rate=clampf(stride/maxf(.000001,dt*RUN_MPS*rig.scale.x),0.,1.55)
	if position.y < -4:
		position=spawn
		velocity=Vector3.ZERO

func warning_progress()->float:
	return attack/.47 if attack>0. and attack<=.47 else 0.

func fight(dt:float,gap:float,delta:Vector3,aggressive:bool)->Vector3:
	var drift:=Vector3.ZERO
	var answering:bool=game.riposte_target==self
	if answering and not attack and game.music_time>=game.riposte_due-.32:
		face_hero()
		lunge=gap>1.48
		combo=false
		attack=.001
		var reply:="AttackInside" if gap<.94 else ("AttackClose" if gap<1.15 else ("AttackMid" if gap<1.38 else "AttackStep"))
		animate(reply,.045,1.,true)
	if attack>0:
		var old:=attack
		attack+=dt
		if attack<.27:face_hero()
		if lunge and attack>=.26 and attack<.46 and gap>1.25:
			drift-=basis.z*minf(16.0,(gap-1.10)*17.)
		if old<.47 and attack>=.47:
			game.incoming(self)
		if attack>=.72 and combo and not game.end and game.life>0 and not game.shock.active and gap<2.4:
			attack=.001
			lunge=false
			combo=false
			face_hero()
			animate("AttackInside",.05,1,true)
		if attack>=1.18:
			if answering:game.clear_riposte()
			attack=0
			wait=(.22 if hp<=max_hp*.5 else .41) if champion else .42+.09*(serial%3)
			animate("Idle")
	else:
		face_hero()
		if aggressive and game.stun<=0. and gap<(4.5 if champion else 1.73) and wait<=0 and game.attack_gate<=0 and game.can_see(self):
			game.attack_gate=.80
			charging=false
			charge_speed=0.
			game.pad.buzz(.15,.12,.038)
			lunge=champion and gap>=1.9
			combo=champion and (finishes>0 or hp<=max_hp*.5)
			attack=.001
			var clip:="AttackInside" if gap<.94 else ("AttackClose" if gap<1.15 else ("AttackMid" if gap<1.38 else "AttackStep"))
			animate(clip,.065,1.,true)
		else:
			return approach(dt,gap,delta)
	return drift

func approach(dt:float,gap:float,delta:Vector3)->Vector3:
	var drift:=Vector3.ZERO
	if charging and not game.shock.active and not game.slam.active:
		# Brake at reach while another attacker owns the opening.
		charge_left-=dt
		if gap<=1.66 or charge_left<=0.:
			charging=false
			animate("Idle",.11)
		else:
			var top:=6.45 if champion else 5.7
			charge_speed=move_toward(charge_speed,top,dt*20.)
			var stop_speed:=sqrt(2.*18.*maxf(0.,gap-1.43))
			drift+=delta.normalized()*minf(charge_speed,stop_speed)
			animate("Run",.10)
	elif game.pursuit(self,gap) and gap>1.40:
		drift+=delta.normalized()*minf(4.2 if champion else 3.52,(gap-1.35)*4)
		animate("Run",.14)
	else:
		animate("Idle",.18)
	return drift
