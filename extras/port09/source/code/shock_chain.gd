extends RefCounted
## Two thumb circles, a shoulder choice and directional pursuit on the music grid.
const LAUNCH:=2
const DROP:=3
const CHOICE:=5
const FINAL:=9
const INTRO:=30
const SPAN:=[0.,.415,.39,.40,.39,.48,.37,.35,.35,.416]
# index, clip, strike frame, reaction, contact height. Clips use the source rig's 60 Hz keys.
const SKY:=[
	[],[11,"K1",10,"Sweep",.49],[2,"HookFromLow",11,"Hook",1.34],
	[15,"Rush",15,"Drive",1.06],[14,"Finish",26,"Return",1.4]]
const FALL:=[
	[],[1,"Press",9,"Jab",1.28],[12,"K2FromJab",15,"Whip",1.38],
	[4,"HammerFromHigh",26,"Crush",1.07],[6,"Rise",11,"AirLift",1.32]]
# Fixed second circle and random aerial follow-ups share the same strike clips.
const FACE:=["G","J","jump","shift"]
const ICON:=["□","△","×","○"]
const HIGH:=[
	[7,"Aerial",8,"AirCombo",1.26,"凌空刺拳"],
	[13,"K3",19,"AirReverse",1.12,"穿云蹬"],
	[9,"Chase",14,"AirCombo",1.24,"纵身追拳"],
	[12,"K2",15,"AirReverse",1.36,"回身鞭腿"]]
const LOW:=[
	[3,"A3",12,"Crush",1.04,"贴身寸拳"],
	[4,"Hammer",26,"Crush",1.06,"震地重砸"],
	[15,"Rush",15,"Drive",1.3,"疾走冲膝"],
	[2,"Shear",11,"Hook",1.28,"侧身摆拳"]]
var rng:=RandomNumberGenerator.new()
const RELAY:=10
var round_no:=1
var left_target
var right_target
var chasing:=false
var travel:=0
var feedback:=0.
var streak:=0
var due:=0.
var clip_rate:=1.
var side_hint:=0

func rhythm_phase()->float:
	return fposmod(g.music_time-g.loop_base-g.DOWNBEAT,g.BEAT_SEC)/g.BEAT_SEC

func beat_left()->float:
	return due-g.music_time

func beat_window()->float:
	return maxf(.048,.118-.012*(round_no-1))

func beat_gap()->int:
	return 2 if round_no<4 else 1

func grace()->float:
	return maxf(.09,.345-.045*(round_no-2))

func last_index()->int:
	return FINAL if round_no==1 else 4

func schedule(first:bool):
	var now:float=g.music_time
	var step:float=g.BEAT_SEC
	var base:float=g.loop_base+g.DOWNBEAT
	var lead:=.36 if first else (.085 if beat_gap()==1 else .155)
	var start:float=base+ceil((now+lead-base)/step)*step
	if first:
		due=start
	else:
		# Work from the previous *musical* deadline so a late input never drifts.
		var expected:float=due+step*beat_gap()
		due=start if absf(expected-now)>step*beat_gap()+.15 else maxf(expected,start)

var branch:=0
var PAD:Array
var KEYS:Array
var WORDS:Array
var g
var kind:=0
var active:=false
var beat:=0
var successes:=0
var perfect:=0
var target
var clock:=0
var last_sync:=false
var wrong:=0.
var landed:=false
var roll:=0.
var final_ink:=0.
var origin:Vector3
var approach:Vector3
var track:Array

func reset():
	active=false
	round_no=1
	chasing=false
	left_target=null
	right_target=null
	feedback=0.
	streak=0
	due=0.
	clip_rate=1.
	kind=0
	branch=0
	beat=0
	successes=0
	perfect=0
	target=null
	clock=0
	last_sync=false
	wrong=0.
	landed=false
	roll=0.
	final_ink=0.

func begin(request:int,bot):
	reset()
	kind=request
	active=true
	target=bot
	target.execution=0.
	target.release_brace()
	target.advect=Vector3.ZERO
	target.attack=0.
	target.stagger=.86
	target.face_hero()
	target.animate("Hook",.06,.62,true)
	g.locked=target
	g.face(target.position)
	origin=g.player.position
	approach=-g.player.basis.z
	g.reactions.clear()
	g.panels.clear()
	g.pose("DF",.06,.95,true)
	g.fx.scuff(origin,approach,.82)
	g.pad.buzz(.47,.34,.065)
	PAD=["","△","□","×","○","L1/R1"]
	KEYS=["","J","G","jump","shift","B/K"]
	if kind==LAUNCH:
		WORDS=["","扫膝破势","拧身摆拳","腾身冲膝","回旋双踢","选择追击"]
		track=SKY.duplicate()
	else:
		WORDS=["","刺拳开路","侧身鞭腿","沉肩重砸","升空追击","选择追击"]
		track=FALL.duplicate()
	if g.show_panels:g.eyes.play(kind)

func choose(key:String):
	branch=LAUNCH if key=="B" else DROP
	var high:=branch==LAUNCH
	PAD[CHOICE]="L1" if high else "R1"
	KEYS[CHOICE]=key
	WORDS[CHOICE]="升空击飞" if high else "砸地击倒"
	if high:
		track.append([9,"Chase",14,"AirLift",1.24] if target.air>.01 else [6,"Rise",11,"AirLift",1.37])
	else:
		track.append([8,"Dive",14,"AirSpike",.8])
	var order:=[1,3,2,0] # △ ○ × □
	for i in order.size():
		var pos:int=order[i]
		KEYS.append(FACE[pos])
		PAD.append(ICON[pos])
		var step:Array=HIGH[pos] if high else LOW[pos]
		if not high and i==0:
			step=[11,"K1",10,"Sweep",.36,"低扫弹起"]
		if i==3:
			if high:
				step=[6,"Rise",11,"AirLift",1.46,"逆空升龙"]
			else:
				step=[4,"Hammer",26,"Crush",1.,"崩地重拳"]
		track.append(step)
		WORDS.append(step[5])

func prompt(index:int):
	beat=index
	wrong=0.
	schedule(index==1)
	g.window(KEYS[index],WORDS[index],SPAN[index])

func finish():
	if not active:return
	g.cue=""
	g.eyes.clear()
	g.pad.discard()
	g.player.velocity.x=0.
	g.player.velocity.z=0.
	if g.life>0 and not g.end:
		g.pose("Guard" if g.floor_time>0 else "Jump",.10)
	active=false
	chasing=false
	left_target=null
	right_target=null
	beat=0
	roll=0.
	wrong=0.
	target=null

func abort():
	# The final follow-up commits the KO. Earlier prompts can be declined.
	if active and (beat==RELAY or successes<last_index()):
		finish()
		g.verdict_t=0.

func valid()->bool:
	return is_instance_valid(target) and not target.down and g.gap(target)<3.75 and g.can_see(target)

func handle(key:String)->bool:
	if not active:return false
	if not beat or g.paused or g.end:return true
	if beat==RELAY:
		var next=left_target if key=="left" else (right_target if key=="right" else null)
		if not is_instance_valid(next) or next.down:
			wrong=.16
			return true
		start_chase(next,-1 if key=="left" else 1)
		return true
	var split:=beat==CHOICE
	if (split and key not in ["B","K"]) or (not split and key!=KEYS[beat]):
		wrong=.16
		return true
	if not valid():
		finish()
		return true
	if not g.answer(KEYS[beat]):return true
	if split:choose(key)
	last_sync=g.verdict=="PERFECT"
	if last_sync:perfect+=1
	streak=streak+1 if last_sync else 0
	feedback=1.
	g.pad.sync_beat(last_sync,streak)
	if last_sync and streak>1:g.circuit.earn(1.,mini(streak,12)*15)
	successes=beat
	beat=0
	clock=0
	wrong=0.
	g.action_fraction=0.
	g.face(target.position)
	var clip:String=track[successes][1]
	var original:int=track[successes][2]
	var marker:=mini(11,original) if beat_gap()==1 else original
	clip_rate=float(original)/marker
	g.pose(clip,.035,clip_rate,true)
	g.history.append(clip)
	if g.history.size()>64:g.history.pop_front()
	if round_no==1 and successes==3:
		g.fx.scuff(g.player.position,approach,1.)
		if kind==LAUNCH:g.player.velocity.y=2.32
	if split:
		g.panels.cut("挑" if branch==LAUNCH else "压","AIR ROUTE" if branch==LAUNCH else "GROUND ROUTE",1)
	if successes==last_index():
		g.reactions.clear()
		g.panels.cut("升" if branch==LAUNCH else "坠","SKY BREAK" if branch==LAUNCH else "FAULT LINE",2)
	return true

func update(dt:float):
	var wall:=dt/maxf(.00001,g.tempo)
	wrong=maxf(0.,wrong-wall)
	final_ink=move_toward(final_ink,0.,wall*4.85)
	feedback=move_toward(feedback,0.,wall*3.65)
	if not active:return
	if beat==RELAY:
		if beat_left()<-.16:due+=g.BEAT_SEC
		if g.end or not g.cue or not find_sides():finish()
		return
	if beat>0 and round_no>1 and beat_left()< -grace():
		finish()
		g.verdict="断拍"
		g.verdict_t=.57
		streak=0
		return
	if not is_instance_valid(target) or (beat>0 and not g.cue) or ((g.end or target.down) and successes<last_index()):
		finish()
	elif not target.down:
		target.stagger=maxf(.34,target.stagger)

func find_sides()->bool:
	left_target=null
	right_target=null
	var right:Vector3=g.player.basis.x
	for bot in g.foes:
		if bot.down or bot.bound or bot==target:continue
		var delta:Vector3=bot.position-g.player.position
		# Freeze the reference frame to the hero's facing, independent of the cut-in.
		if right.dot(delta)<0.:
			if left_target==null or delta.length_squared()<g.player.position.distance_squared_to(left_target.position):
				left_target=bot
		elif right_target==null or delta.length_squared()<g.player.position.distance_squared_to(right_target.position):
			right_target=bot
	return left_target!=null or right_target!=null

func start_chase(bot,side:int):
	g.cue=""
	g.pad.discard()
	g.pad.pursuit_pulse(side)
	g.panels.clear()
	g.reactions.clear()
	target=bot
	target.execution=0.
	target.release_brace()
	target.stagger=.86
	target.attack=0.
	target.advect=Vector3.ZERO
	left_target=null
	right_target=null
	g.locked=bot
	g.face(bot.position)
	origin=g.player.position
	approach=-g.player.basis.z
	g.player.velocity=Vector3.ZERO
	clock=0
	beat=0
	successes=0
	perfect=0
	wrong=0.
	landed=false
	round_no+=1
	branch=LAUNCH
	kind=LAUNCH
	side_hint=side
	chasing=true
	clip_rate=1.
	g.action_fraction=0.
	travel=clampi(ceili(g.gap(bot)*2.05),11,112)
	g.pose("Rush",.045,14./travel,true)
	g.fx.scuff(origin,approach,1.18)
	g.panels.cut("追","LEFT SHIFT" if side<0 else "RIGHT SHIFT",1)
	PAD=[""]
	KEYS=[""]
	WORDS=[""]
	track=[[]]
	# Independent draws with replacement. Consecutive identical buttons are valid.
	for i in 4:
		var pos:=rng.randi_range(0,3)
		KEYS.append(FACE[pos])
		PAD.append(ICON[pos])
		var step:Array=HIGH[pos]
		if i==3:
			step=[6,"Rise",11,"AirLift",1.46,"逆空升龙"] if pos%2==0 else [10,"Reap",21,"AirLift",1.18,"贯空轰拳"]
		track.append(step)
		WORDS.append(step[5])

func advance_chase(dt:float):
	var p=g.player
	var hit:=travel+10
	if clock<=travel:
		var t:=float(clock)/travel
		var dest:Vector3=target.position-approach*1.12
		var at:Vector3=origin.lerp(dest,smoothstep(0.,1.,t))
		var hump:=clampf(.12+absf(dest.y-origin.y),.12,3.8)
		at.y+=hump*sin(t*PI)
		p.velocity=((at-p.position)/maxf(.001,dt)).limit_length(56.)
		if clock==travel:
			g.face(target.position)
			g.pose("Rise",.042,1.,true)
	elif clock<=hit:
		p.velocity.x=0.
		p.velocity.z=0.
	if clock==hit:
		if not valid() or g.gap(target)>2.02:
			finish()
			return
		var point:Vector3=target.aim(1.32)
		target.take(minf(.35,maxf(0.,target.hp-.05)),6,"AirLift",approach)
		target.air=maxf(.015,target.air)
		target.vy=7.84
		target.slam=false
		target.animate("AirLift",.035,1.,true)
		p.velocity.y=7.84
		g.floor_time=0.
		g.jumps=1
		g.air_used=true
		g.impulse=.82
		g.impulse_recoil=.82
		g.contacts+=1
		g.chain+=1
		g.chain_t=g.combo_grace
		g.best=maxi(g.best,g.chain)
		g.style.hit(6,false)
		g.circuit.hit()
		g.fx.contact(point,true,float(side_hint))
		g.add_ink(point,true,float(side_hint))
		g.pad.contact(6,false,true)
		g.stop=.055*g.hit_stop_scale
		g.hero.set_frozen(true)
		target.brace(g.stop)
	if clock==hit+8:
		chasing=false
		prompt(1)

func advance(dt:float):
	if beat>0:return
	clock+=1
	var p=g.player
	if chasing:
		advance_chase(dt)
		return
	if not successes:
		if clock<=INTRO:
			# The split opens as ST plants his lead foot within reach.
			var plant:Vector3=target.position-approach*1.06
			var wish:=origin.lerp(plant,smoothstep(2.,24.,clock))
			var velocity:Vector3=(g.flat(wish-p.position)/dt).limit_length(13.)
			p.velocity.x=velocity.x
			p.velocity.z=velocity.z
			if clock==21:g.pose("Guard",.13)
			if clock==INTRO:
				g.eyes.clear()
				if valid() and g.gap(target)<1.85:prompt(1)
				else:finish()
		if clock>=INTRO:
			p.velocity.x=0.
			p.velocity.z=0.
		return
	var marker:=roundi(float(track[successes][2])/clip_rate)
	var last:=successes==last_index()
	p.velocity.x=0.
	p.velocity.z=0.
	if clock<marker:
		var dir:Vector3=g.flat(target.position-p.position)
		var offset:=1.13 if track[successes][0]>=11 else .97
		var drive:=dir.normalized()*clampf((dir.length()-offset)/maxf(dt*(marker-clock),dt),-2.8,13.)
		p.velocity.x=drive.x
		p.velocity.z=drive.z
		g.face(target.position)
		var elevated:bool=branch==LAUNCH or (branch==DROP and successes==CHOICE)
		if elevated and target.air>.025:
			var arc:=.19*sin(PI*clock/float(marker))
			var lift:float=target.position.y+target.air+arc-p.position.y
			p.velocity.y=clampf(lift*17.,-10.,11.)
		elif branch==DROP and track[successes][0]==8:
			# Follow a short heel-first arc into the floor.
			var hop:float=.28*sin(PI*clock/float(marker))
			p.velocity.y=clampf((target.position.y+hop-p.position.y)*22.,-9.,8.)
	if round_no==1 and kind==LAUNCH and successes==4 and clock==13:
		impact(true)
	if clock==marker:impact()
	if not active:return
	if not last:
		# Show the actual floor bounce or rise before opening the follow-up.
		var settle:=3
		if successes==CHOICE:settle=16 if branch==DROP else 9
		if successes==CHOICE and branch==DROP and clock>=marker:p.velocity.y=-12.
		if clock==marker+settle:prompt(successes+1)
		return
	if branch==DROP and clock>=marker:p.velocity.y=-13.
	if clock>=marker+30:
		if not g.end and find_sides():
			g.pose("Guard",.12)
			g.locked=null
			beat=RELAY
			wrong=0.
			schedule(true)
			g.window("left/right","扳机追击",.42)
		else:
			finish()

func impact(extra:=false):
	if not valid() or g.gap(target)>2.05:
		finish()
		return
	var event:Array=track[successes]
	var id:int=event[0]
	var dir:Vector3=-g.player.basis.z
	var last:=successes==last_index()
	var point:Vector3=target.aim(event[4])-dir*.26
	# Only the last post-branch hit can take the final sliver of health.
	var damage:float=target.hp if last else minf(.18,maxf(0.,target.hp-.05))
	target.take(damage,id,"Wheel" if extra else event[3],dir)
	target.advect=Vector3.ZERO
	if successes>=CHOICE or round_no>1:
		if branch==LAUNCH:
			if last:
				target.launch_ko(dir)
			else:
				target.air=maxf(.015,target.air)
				target.slam=false
				target.vy=clampf(4.+(1.6-target.air)*2.6,2.45,7.84)
				target.animate("AirLift" if successes==CHOICE else event[3],.032,1.,true)
				g.player.velocity.y=target.vy
				g.floor_time=0.
				g.jumps=1
				g.air_used=true
		elif successes==CHOICE or last:
			# Keep the knocked-down opponent available for the next four taps.
			target.air=maxf(.04,target.air)
			target.vy=-11.4
			target.slam=true
			if not last:target.animate("AirSpike",.03,1.,true)
			g.player.velocity.y=-11.4
		else:
			target.air=.04
			target.vy=4.12 if successes==6 else 3.55
			target.slam=false
			target.animate("AirReverse" if successes==6 else event[3],.053,1.,true)
	g.stop=(.043 if extra else (.139 if last else float([0.,.055,.064,.080,.085,.099,.054,.057,.062][successes])))*g.hit_stop_scale
	g.sfx.cue("ko" if last else g.Moves.TABLE[id][7],.86 if last else .73)
	g.hero.seek_frame(clock*clip_rate)
	g.hero.set_frozen(true)
	target.brace(g.stop)
	g.contacts+=1
	g.chain+=1
	g.best=maxi(g.best,g.chain)
	g.chain_t=g.combo_grace
	g.style.hit(id,id==14 and not extra)
	g.circuit.hit()
	g.contact_world=point
	g.impact_side=-1. if successes==2 or extra else 1.
	g.impulse=1.17 if last else .6+.083*(successes if successes<=CHOICE else successes-4)
	g.impulse_recoil=g.impulse
	g.flash=.94 if last else .46
	g.fx.contact(point,not extra,g.impact_side)
	g.add_ink(point,not extra,g.impact_side)
	if last:
		g.pad.buzz(.96,1.,.14)
		final_ink=1. if branch==LAUNCH else -1.
		g.style.unique[15+kind]=true
		g.style.gain(18.+perfect*2.5,"升龙" if branch==LAUNCH else "断坠")
		g.verdict="PERFECT   ×%d"%last_index() if perfect==last_index() else ("升龙击飞" if branch==LAUNCH else "断坠击倒")
		g.verdict_t=.91
		g.credit(target)
	else:g.pad.contact(id,id==14 and not extra,true)
	if successes in [2,7] or last:
		if last:g.panels.clear()
		g.reactions.react(target,id,false,true,true)
	if successes==CHOICE:
		g.pad.buzz(.72,.95,.09)
		if branch==LAUNCH:g.fx.scuff(g.player.position,dir,1.21)
	if last and branch==LAUNCH:
		g.fx.shock(target.position,2.35)
	elif successes==4 and id==6:
		g.player.velocity.y=7.74
		g.jumps=1
		g.floor_time=0.
		g.air_used=true

func ground(bot):
	if not active or branch!=DROP or bot!=target or landed:return
	if successes==CHOICE:
		bot.animate("AirKO",.025,1.,true)
		g.fx.shock(bot.position,1.91)
		return
	if successes!=FINAL or not bot.down:return
	landed=true
	g.fx.shock(bot.position,3.65)
	g.impulse=1.1
	g.impulse_recoil=g.impulse
	for enemy in g.foes:
		if enemy==bot or enemy.down or enemy.bound or absf(enemy.position.y+enemy.air-bot.position.y)>1.6:continue
		var away:Vector3=g.flat(enemy.position-bot.position)
		if away.length()>3.65 or not g.can_see(enemy):continue
		enemy.take(minf(1.55,maxf(0.,enemy.hp-.05)),4,"Crush",away.normalized())
		g.fx.contact(enemy.aim(),true,-1.)
		if enemy.down:g.credit(enemy)

func camera(to:Vector3,sight:Vector3,wide:float)->Array:
	# Track both live rigs. Vary the camera height and orbit across the line of action.
	var dir:Vector3=-g.player.basis.z
	var side:=dir.cross(Vector3.UP)
	if kind==LAUNCH:side=-side
	if beat==RELAY:
		roll=0.
		return [g.player.position-dir*4.8+Vector3.UP*2.85,g.player.position+Vector3.UP+dir*1.1,61.]
	if chasing:
		roll=side_hint*.044*sin(PI*clampf(float(clock)/travel,0.,1.))
		var at:Vector3=g.player.position+Vector3.UP*1.07
		return [at-dir*3.5+Vector3.UP*1.24+side*1.58,at+dir*.9,62.]
	var marker:float=INTRO if not successes else float(track[successes][2])/clip_rate
	var phase:=smoothstep(0.,marker,clock)
	var mid:Vector3=g.player.position.lerp(target.position+Vector3.UP*target.air,.49)+Vector3.UP*1.13
	var focal:=49.
	var az:=0.
	var distance:=3.05
	var height:=0.
	var bank:=0.
	var k:=1.
	match successes if round_no==1 or successes==0 else successes+5:
		0:
			k=phase
			az=lerpf(-1.16,-.67,phase)
			height=.22
		1:
			az=lerpf(-.67,-.29,phase)
			distance-=.52*phase
			height=.22-.48*phase
			bank=-.046*phase
		2:
			az=lerpf(-.29,.4,phase)
			distance=2.53+.36*phase
			height=-.26+.52*phase
			bank=lerpf(-.046,.067,phase)
		3:
			az=lerpf(.4,-.32,phase)
			distance=2.89+.26*phase
			height=.26+.56*phase
			bank=lerpf(.067,-.025,phase)
		4:
			az=lerpf(-.32,-.06,phase)
			height=.82-1.45*phase
			distance=3.15+.21*phase
			bank=lerpf(-.025,.064,phase)
		5,6,7,8,9:
			var high:=branch==LAUNCH
			var n:=successes-CHOICE if round_no==1 else successes
			var angles:=[-.06,-.46,.16,.48,-.14,-.48]
			var lift:=[-.63,-.72,.12,.67,-.39,-.6] if high else [-.63,1.62,.25,.63,.09,1.42]
			var radii:=[3.36,3.11,2.62,3.08,2.74,3.04]
			var follow:=smoothstep(marker,marker+24.,clock) if successes==last_index() else 0.
			az=lerpf(angles[n],angles[n+1],phase)
			height=lerpf(lift[n],lift[n+1],phase)
			distance=lerpf(radii[n],radii[n+1],phase)+follow*(2.18 if high else .82)
			focal=49.+phase*3.+follow*6.
			bank=lerpf(.064,-.062,phase)*(1. if n%2==0 else -1.)
			if not high:
				var low:=phase if n==0 else (1.-phase if n==1 else 0.)
				mid.y-=.46*low+.31*follow
			if successes==last_index():k=1.-smoothstep(marker+12.,marker+30.,clock)
	roll=g.camera_impact_scale*bank*k*(-1. if kind==LAUNCH else 1.)
	var eye:Vector3=mid+(side*cos(az)+dir*sin(az))*distance+Vector3.UP*height
	return [to.lerp(eye,k),sight.lerp(mid,k),lerpf(wide,focal,k)]
