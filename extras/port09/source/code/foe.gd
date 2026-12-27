extends CharacterBody3D

var game
var rig
var spawn:Vector3
var serial:int
var max_hp:=18.0
var champion:=false
var lunge:=false
var combo:=false
var hp:=max_hp
var display_hp:=max_hp
# Pressure is earned per opponent. Execution and relay strikes do not refill it.
var execution:=0.
const PRESSURE:={1:.50,2:.55,3:.38,4:.78,5:.80,6:.60,7:.32,8:.70,9:.44,10:.66,11:.46,12:.55,13:.61,14:.48,15:.52}
var fly_out:=Vector3.ZERO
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
var current:=""
var landed:=0
var impact_time:=0.0
var reaction:=""
var last_hit:=-1.0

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

func body_radius()->float:
	return .35

func aim(height:=1.17)->Vector3:
	return global_position+Vector3.UP*(air+height)

func animate(key:String,blend:=.055,rate:=1.0,force:=false):
	if force or key!=current:
		current=key
		rig.play_move(key,blend,rate)

func face_hero():
	var offset:Vector3=game.player.global_position-global_position
	if offset.x*offset.x+offset.z*offset.z>.0001:
		rotation.y=atan2(-offset.x,-offset.z)

func take(damage:float,move:int,anim:String,dir:Vector3):
	if down: return
	dazed=0.
	if game.riposte_target==self:game.clear_riposte()
	release_brace()
	face_hero()
	hp=maxf(0.0,hp-damage)
	if hp<.0001:
		hp=0.0
		execution=0.
	elif damage>0. and game.shock.target!=self:
		var amount:float=.55 if game.special.kind==1 else PRESSURE.get(move,.4)
		execution=minf(1.,execution+amount/(2.85 if champion else 1.))
	bar=3.0
	wait=1.10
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
	lunge=false
	combo=false
	dazed=0.
	down=false
	execution=0.
	release_brace()
	fly_out=Vector3.ZERO
	slam=false
	vy=0.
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
	# Let a finished opponent complete its own arc during a held relay prompt.
	var speed:float=game.tempo
	if down and air>0. and game.shock.active and game.shock.beat==10:
		dt/=speed
		speed=1.
	bar=maxf(bar-dt,0)
	wait=maxf(wait-dt,0)
	stagger=maxf(stagger-dt,0)
	impact_time=maxf(impact_time-dt,0)
	display_hp=move_toward(display_hp,hp,dt*maxf(3.4,max_hp*.62))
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
		if game.shock.active and game.shock.target==self and game.shock.branch==game.shock.LAUNCH and not game.shock.retry_beat and not dazed and not down and vy<0. and air<.95:
			# Hold the target above the floor during an aerial timing prompt.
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
	var drift:=advect
	advect=advect.move_toward(Vector3.ZERO,dt*10)
	var delta:Vector3=game.player.global_position-global_position
	delta.y=0
	var gap:=delta.length()
	if down:
		# Keep practice targets available for the final aerial sequence.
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
		if game.riposte_target==self:
			drift+=reply_step(dt,gap)
		else:
			if not game.enemies_attack:attack=0.
			drift+=fight(dt,gap,delta)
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
	velocity*=game.tempo
	move_and_slide()
	velocity/=game.tempo
	if position.y < -4:
		position=spawn
		velocity=Vector3.ZERO

func swing_clip(gap:float)->String:
	return "AttackInside" if gap<.94 else ("AttackClose" if gap<1.15 else ("AttackMid" if gap<1.38 else "AttackStep"))

func animate_reply(gap:float):
	animate(swing_clip(gap),.045,1.,true)

# All rigs share one counter clock, so the perfect-defense window, damage
# and resumed note remain aligned even on the frog's different animations.
func reply_step(dt:float,gap:float)->Vector3:
	if not attack:
		face_hero()
		if game.music_time<game.riposte_due-.32:return Vector3.ZERO
		lunge=gap>1.48
		combo=false
		attack=.001
		animate_reply(gap)
	var old:=attack
	attack+=dt
	if attack<.27:face_hero()
	if old<.35 and attack>=.35 and gap<2.4:game.sfx.cue("throw",.24,.90)
	if old<.47 and attack>=.47:game.incoming(self)
	if attack>=1.18:
		game.clear_riposte()
		wait=.9+.15*(serial%3)
		animate("Idle")
	if lunge and attack>=.26 and attack<.46 and gap>1.25:
		return -basis.z*minf(16.,(gap-1.10)*17.)
	return Vector3.ZERO

func fight(dt:float,gap:float,delta:Vector3)->Vector3:
	if attack>0:
		var old:=attack
		attack+=dt
		if attack<.27:face_hero()
		if old<.35 and attack>=.35 and gap<2.4:game.sfx.cue("throw",.24,.90)
		if old<.47 and attack>=.47:game.incoming(self)
		if attack>=1.18:
			attack=0
			wait=.9+.15*(serial%3)
			animate("Idle")
		return Vector3.ZERO
	face_hero()
	if game.enemies_attack and gap<1.73 and wait<=0 and game.attack_gate<=0 and not game.shock.active and game.can_see(self):
		game.attack_gate=.72
		attack=.001
		animate(swing_clip(gap),.065,.92)
	elif game.pursuit(self,gap) and gap>1.40:
		animate("Run",.14)
		return delta.normalized()*minf(2.55,(gap-1.35)*4)
	else:
		animate("Idle",.18)
	return Vector3.ZERO
