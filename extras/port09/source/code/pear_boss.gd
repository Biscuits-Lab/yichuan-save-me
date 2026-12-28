extends "res://code/foe.gd"
## Third-wave boss only. Health, hit-stop, air followups and knockouts share the common foe code.
const Pear=preload("res://code/pear_moves.gd")
var pattern:=0
var rushed:=false
var beat:=0
var attack_rate:=1.
var attack_start:=Vector3.ZERO
var stride:=0.

func body_radius()->float:
	return .51

# Sample after character movement and the skeleton animations on each physics tick.
func _physics_process(dt:float):
	if down or brace_time>0. or not is_instance_valid(rig):return
	rig.track_eyes(game.hero.point("head"),dt)

func promote():
	process_physics_priority=5
	super.promote()

func reset():
	pattern=0
	rushed=false
	beat=0
	super.reset()

func enter_redline():
	pattern=0
	super.enter_redline()

func fight(dt:float,gap:float,delta:Vector3,aggressive:bool)->Vector3:
	# Only the timed reply shares the regular four-distance windup.
	if game.riposte_target==self:return super.fight(dt,gap,delta,false)
	if attack>0:return advance_attack(dt,gap)
	face_hero()
	var clip:=choose_move(gap)
	if aggressive and game.stun<=0. and clip!="" and wait<=0 and game.attack_gate<=0 and game.can_see(self):
		begin_attack(clip)
		return Vector3.ZERO
	return approach(dt,gap,delta)

func choose_move(gap:float)->String:
	if gap>Pear.FAR:return ""
	if gap>Pear.NEAR:return "" if rushed else "Belly"
	if enraged():return "DoublePalm" if pattern%2==0 else "Quake"
	return Pear.PATTERN[pattern%Pear.PATTERN.size()]

func begin_attack(clip:String):
	if down or bound or air>0. or stagger>0 or dazed>0. or not Pear.TABLE.has(clip):return
	var spec:Dictionary=Pear.TABLE[clip]
	charging=false
	charge_speed=0.
	game.pad.buzz(.15,.12,.038)
	rushed=clip=="Belly"
	if not rushed:pattern+=1
	beat=0
	attack=.0001
	game.attack_gate=maxf(game.attack_gate,float(spec.duration)/attack_rate+.055)
	face_hero()
	attack_start=global_position
	stride=clampf(game.gap(self)-1.10,0.,spec.stride)
	animate(clip,.052,attack_rate,true)
	if rushed:game.sfx.cue("prime",.34,.80)
	elif clip=="Quake":game.sfx.cue("step",.44,.65)

func warning_progress()->float:
	if game.riposte_target==self:return super.warning_progress()
	if not attack or not Pear.TABLE.has(current):return 0.
	var beats:Array=Pear.TABLE[current].beats
	if beat>=beats.size():return 0.
	var start:float=0. if beat==0 else beats[beat-1]
	return clampf(inverse_lerp(start,beats[beat],attack),0.,1.)

func destination()->Vector3:
	return attack_start-basis.z*stride

func advance_attack(dt:float,gap:float)->Vector3:
	var spec:Dictionary=Pear.TABLE[current]
	var old:=attack
	attack+=dt*attack_rate
	if attack<spec.lock:
		face_hero()
		stride=clampf(gap-1.10,0.,spec.stride)
	# Integrate only the part of the forward step covered by this physics
	# interval. A wall may shorten a charge; it never creates a catch-up jump.
	var distance:=stride*(smoothstep(spec.drive_in,spec.drive_out,attack)-smoothstep(spec.drive_in,spec.drive_out,old))
	if current=="Belly":
		if old<spec.drive_in and attack>=spec.drive_in:
			game.fx.scuff(position,-basis.z,.95)
			game.sfx.cue("knee",.47,.78)
		var offset:Vector3=game.flat(game.player.position-position)
		if absf(offset.dot(basis.x))<Pear.LANE_HALF_WIDTH and offset.dot(-basis.z)>0.:
			distance=minf(distance,maxf(0.,offset.dot(-basis.z)-.94))
	elif current=="Quake":
		if old<spec.drive_in and attack>=spec.drive_in:
			game.fx.scuff(position,-basis.z,.67)
			game.sfx.cue("up",.38,.76)
		if old<spec.beats[0] and attack>=spec.beats[0]:
			game.fx.scuff(position,-basis.z,1.28)
			game.fx.scuff(position,basis.z,1.12)
			game.sfx.cue("land",.82,.72)
	elif beat<spec.beats.size():
		var whoosh:float=spec.beats[beat]-.105
		if old<whoosh and attack>=whoosh:
			game.sfx.cue("whip" if current=="DoublePalm" else "throw",.38,1.02 if beat else .84)
	if beat<spec.beats.size() and attack>=spec.beats[beat]:
		if current!="Belly":
			game.boss_contact(self,current,beat)
			beat+=1
		elif attack>spec.close or game.boss_contact(self,current,beat):
			beat+=1
		if attack<=0.:return Vector3.ZERO # A parry cancels the remaining drive and beats.
	if attack>=spec.duration:
		attack=0
		wait=.30 if enraged() else .54
		animate("Idle",.10)
	return -basis.z*(distance/dt)
