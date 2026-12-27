extends RefCounted
## Random four-note phrases with shoulder choices and directional pursuit.
const LAUNCH:=2
const DROP:=3
const CHOICE:=5
const FINAL:=9
const INTRO:=30
const SPAN:=[0.,.415,.39,.40,.39,.48,.37,.35,.35,.416]
# index, clip, strike frame, reaction, contact height. Clips use the source rig's 60 Hz keys.
const FACE:=["G","J","jump","shift"]
const ICON:=["□","△","×","○"]
const OPEN:=[
	[1,"Press",9,"Jab",1.28,"轻拳直刺"],
	[4,"Hammer",26,"Crush",1.03,"沉肩重拳"],
	[11,"K1",10,"Sweep",.49,"轻腿低扫"],
	[13,"K3",19,"Drive",1.12,"重腿蹬击"]]
const LOW:=[
	[3,"A3",12,"Crush",1.04,"轻拳近身"],
	[4,"Hammer",26,"Crush",1.06,"震地重拳"],
	[12,"K2",15,"Whip",1.36,"轻腿侧踢"],
	[13,"K3",19,"Drive",1.12,"转身重腿"]]
const HIGH:=[
	[7,"Aerial",8,"AirCombo",1.26,"凌空轻拳"],
	[10,"Reap",21,"AirCombo",1.18,"贯空重拳"],
	[12,"K2",15,"AirReverse",1.36,"空中轻腿"],
	[13,"K3",19,"AirReverse",1.12,"穿云重腿"]]
var finishing:=false
# Keep the redline phase playable even after a perfect first phrase.
var phase_floor:=0.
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
	return maxf(.075,.145-.01*(round_no-1))

func beat_gap()->int:
	return 2 if round_no<6 else 1

func early_limit()->float:
	return maxf(.13,.30-.022*(round_no-1))

func grace()->float:
	return maxf(.15,.46-.04*(round_no-1))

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
var retry_beat:=0
var successes:=0
var perfect:=0
var target
var clock:=0
var last_sync:=false
var wrong:=0.
var early:=false
var landed:=false
var roll:=0.
var final_ink:=0.
var origin:Vector3
var approach:Vector3
var track:Array

func reset():
	retry_beat=0
	finishing=false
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
	g.clear_meter()
	g.clear_riposte()
	kind=request
	active=true
	target=bot
	phase_floor=bot.max_hp*.5 if bot.champion and bot.hp>bot.max_hp*.5 else 0.
	target.dazed=0.
	finishing=false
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
	PAD=[""]
	KEYS=[""]
	WORDS=[""]
	track=[[]]
	# Teach one attack before asking the player to change buttons. Alternate
	# two heavy punch clips so the same input has a different silhouette.
	for i in 4:
		var step:Array=OPEN[1] if i%2==0 else [10,"Reap",21,"Crush",1.16,"贯穿重拳"]
		append_note(1,step)
	PAD.append("L2/R2")
	KEYS.append("B/K")
	WORDS.append("选择追击")

func append_note(pos:int,step:Array):
	KEYS.append(FACE[pos])
	PAD.append(ICON[pos])
	track.append(step)
	WORDS.append(step[5])

func choose(key:String):
	branch=LAUNCH if key=="B" else DROP
	var high:=branch==LAUNCH
	PAD[CHOICE]="L2" if high else "R2"
	KEYS[CHOICE]=key
	WORDS[CHOICE]="升空击飞" if high else "砸地击倒"
	if high:
		track.append([9,"Chase",14,"AirLift",1.24] if target.air>.01 else [6,"Rise",11,"AirLift",1.37])
	else:
		track.append([8,"Dive",14,"AirSpike",.8])
	append_phrase(HIGH if high else LOW)

func append_phrase(moves:Array):
	var bag:=[0,1,2,3]
	for i in range(3,0,-1):
		var j:=rng.randi_range(0,i)
		var picked:int=bag[j]
		bag[j]=bag[i]
		bag[i]=picked
	var pattern:Array
	match round_no:
		1:pattern=[0,0,1,1]
		2:pattern=[0,1,0,1]
		3:pattern=[0,1,2,0]
		_:
			for i in 4:pattern.append(rng.randi_range(0,3))
	for index in pattern:
		var pos:int=bag[index]
		append_note(pos,moves[pos])

func prompt(index:int):
	beat=index
	early=false
	wrong=0.
	schedule(index==1)
	g.window(KEYS[index],WORDS[index],SPAN[index])

func finish():
	if not active:return
	if retry_beat:g.clear_riposte()
	retry_beat=0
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
	early=false
	if beat==RELAY:
		if key in ["B","K"] and not target.down:
			start_finisher(key)
			return true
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
	if beat_left()>early_limit():
		early=true
		wrong=.15
		return true
	if beat_left()< -grace():
		miss()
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
	if last_sync:
		g.circuit.earn(1.5,mini(streak,12)*24)
		g.impulse=maxf(g.impulse,.27+minf(streak,8)*.025)
		g.impact_side=1. if beat%2 else -1.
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
	if split:
		g.panels.cut("挑" if branch==LAUNCH else "压","AIR ROUTE" if branch==LAUNCH else "GROUND ROUTE",1)
	if successes==last_index():
		g.reactions.clear()
		g.panels.cut("破","STUN",1)
	return true

func parry():
	# A timed block grants the same choices as a completed phrase, without
	# crediting any of the unplayed notes.
	g.clear_riposte()
	g.set_guard(false)
	target.daze()
	target.face_hero()
	g.face(target.position)
	g.player.velocity=Vector3.ZERO
	g.locked=null
	beat=RELAY
	retry_beat=0
	wrong=0.
	roll=0.
	find_sides()
	schedule(true)
	g.window("left/right","完美格挡 / 击晕",.42)

func start_finisher(key:String):
	if successes<last_index():
		if track.size()<=last_index():choose(key)
		successes=last_index()
	finishing=true
	branch=LAUNCH if key=="B" else DROP
	landed=false
	beat=0
	clock=0
	clip_rate=1.
	g.cue=""
	g.action_fraction=0.
	g.face(target.position)
	g.locked=target
	g.pad.discard()
	target.dazed=0.
	track[successes]=[6,"Rise",11,"AirLift",1.46,"升龙击飞"] if branch==LAUNCH else [8,"Dive",14,"AirSpike",.69,"断坠击倒"]
	WORDS[successes]=track[successes][5]
	g.pose(track[successes][1],.045,1.,true)
	g.panels.cut("升" if branch==LAUNCH else "坠","SKY BREAK" if branch==LAUNCH else "FAULT LINE",2)

func miss():
	if not beat or beat==RELAY or retry_beat:return
	# The reply is a rest in the same phrase. Leave its target and note intact.
	retry_beat=beat
	beat=0
	feedback=0.
	wrong=0.
	g.cue=""
	g.panels.clear()
	g.reactions.clear()
	g.player.velocity=Vector3.ZERO
	g.pose("Guard",.08)
	g.miss_beat(target)

func recover_note():
	beat=retry_beat
	retry_beat=0
	early=false
	g.action_fraction=0.
	g.face(target.position)
	target.face_hero()
	target.stagger=.6
	g.player.velocity=Vector3.ZERO
	g.pose("Guard",.075)
	schedule(true)
	g.window(KEYS[beat],WORDS[beat],SPAN[beat])

func update(dt:float):
	var wall:=dt/maxf(.00001,g.tempo)
	wrong=maxf(0.,wrong-wall)
	final_ink=move_toward(final_ink,0.,wall*4.85)
	feedback=move_toward(feedback,0.,wall*3.65)
	if not active:return
	if retry_beat:
		if not is_instance_valid(target) or target.down or g.end or g.life<=0.:
			finish()
		elif g.riposte_target==null and g.stun<=0.:
			recover_note()
		return
	if beat==RELAY:
		if beat_left()<-.16:due+=g.BEAT_SEC
		var available:=find_sides()
		if g.end or not g.cue or (target.down and not available):finish()
		return
	if beat>0 and not g.end and (beat_left()< -grace() or not g.cue):
		miss()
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
	phase_floor=bot.max_hp*.5 if bot.champion and bot.hp>bot.max_hp*.5 else 0.
	target.dazed=0.
	finishing=false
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
	g.pose("Run",.07,1.68,true)
	g.fx.scuff(origin,approach,1.18)
	g.panels.cut("追","LEFT SHIFT" if side<0 else "RIGHT SHIFT",1)
	PAD=[""]
	KEYS=[""]
	WORDS=[""]
	track=[[]]
	append_phrase(HIGH)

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
	if retry_beat:
		g.player.velocity.x=0.
		g.player.velocity.z=0.
		return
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
		if finishing and not target.down:
			g.clear_meter()
			finish()
			return
		var other:=find_sides()
		if not g.end and (not target.down or other):
			g.set_guard(false)
			g.pose("Guard",.12)
			g.locked=null
			beat=RELAY
			wrong=0.
			schedule(true)
			g.window("left/right","收招 / 转火" if not target.down else "转火",.42)
		else:
			finish()

func impact():
	if not valid() or g.gap(target)>2.05:
		finish()
		return
	var event:Array=track[successes]
	var id:int=event[0]
	var dir:Vector3=-g.player.basis.z
	var last:=successes==last_index()
	var point:Vector3=target.aim(event[4])-dir*.26
	# Keep the last sliver until a finisher is explicitly requested.
	var power:=1.44 if id in [4,10,13] else .70
	var available:=maxf(0.,target.hp-phase_floor)
	var damage:float=available if finishing else minf(power,maxf(0.,available-.05))
	target.take(damage,id,event[3],dir)
	target.advect=Vector3.ZERO
	if last and not finishing:
		target.daze()
		g.player.velocity.y=-9.
	elif successes>=CHOICE or round_no>1:
		if branch==LAUNCH:
			if last and target.down:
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
	g.stop=(.139 if finishing else (.09 if last else float([0.,.055,.064,.080,.085,.099,.054,.057,.062][successes])))*g.hit_stop_scale
	g.sfx.cue("ko" if target.down else g.Moves.TABLE[id][7],.86 if finishing else .70)
	g.hero.seek_frame(clock*clip_rate)
	g.hero.set_frozen(true)
	target.brace(g.stop)
	g.contacts+=1
	g.chain+=1
	g.best=maxi(g.best,g.chain)
	g.chain_t=g.combo_grace
	g.style.hit(id,id==14)
	g.circuit.hit()
	g.contact_world=point
	g.impact_side=-1. if successes==2 else 1.
	g.impulse=1.17 if last else .6+.083*(successes if successes<=CHOICE else successes-4)
	g.impulse_recoil=g.impulse
	g.flash=.94 if last else .46
	g.fx.contact(point,true,g.impact_side)
	g.add_ink(point,true,g.impact_side)
	if last_sync:
		g.flash=maxf(g.flash,.64)
		g.impulse=minf(1.22,g.impulse+.088)
	if last and finishing:
		g.pad.buzz(.96,1.,.14)
		final_ink=1. if branch==LAUNCH else -1.
		g.style.unique[15+kind]=true
		g.style.gain(18.+perfect*2.5,"升龙" if branch==LAUNCH else "断坠")
		g.verdict="PERFECT   ×%d"%last_index() if perfect==last_index() else ("升龙击飞" if branch==LAUNCH else "断坠击倒")
		g.verdict_t=.91
		if target.down:g.credit(target)
		else:g.verdict="奶蛙王 · 第二阶段"
	else:g.pad.contact(id,id==14,true)
	if successes in [2,7] or last:
		if last:g.panels.clear()
		g.reactions.react(target,id,false,true,true)
	if successes==CHOICE:
		g.pad.buzz(.72,.95,.09)
		if branch==LAUNCH:g.fx.scuff(g.player.position,dir,1.21)
	if last and finishing and branch==LAUNCH:
		g.fx.shock(target.position,2.35)

func ground(bot):
	if not active or branch!=DROP or bot!=target or landed:return
	if successes==CHOICE:
		bot.animate("AirKO",.025,1.,true)
		g.fx.shock(bot.position,1.91)
		return
	if successes!=last_index() or not bot.down:return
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

func animate_hero():
	var clip:=""
	var phase:=2.
	if active and not retry_beat and beat!=RELAY:
		if chasing and clock>=travel:
			clip="Rise"
			phase=clampf((clock-travel)/10.,0.,1.85)
		elif successes>0 and not chasing:
			clip=track[successes][1]
			var contact:=maxi(1,roundi(float(track[successes][2])/clip_rate))
			phase=float(clock)/contact if clock<=contact else 1.+(clock-contact)/16.
	g.hero.set_music_motion(clip,phase,1. if last_sync else .68,successes+round_no,g.player.position.y>g.stage.player_spawn.y+.12 and not g.player.is_on_floor())

func camera(to:Vector3,sight:Vector3,wide:float)->Array:
	# Track both live rigs. Vary the camera height and orbit across the line of action.
	var dir:Vector3=-g.player.basis.z
	var side:=dir.cross(Vector3.UP)
	if round_no>1:side*=side_hint
	elif kind==LAUNCH:side=-side
	var rear:Vector3=g.player.position-dir*5.45+Vector3.UP*3.70
	var front:Vector3=g.player.position+Vector3.UP*.95+dir*1.06
	if beat==RELAY:
		roll=0.
		return [rear,front,63.]
	if chasing or (round_no>1 and successes==0):
		var travel_t:=clampf(float(clock)/maxi(1,travel),0.,1.)
		var glide:=smoothstep(0.,1.,travel_t)
		var lift_t:=smoothstep(float(travel),travel+17.,float(clock))
		var arc:=sin(PI*glide)
		roll=side_hint*.062*arc*g.camera_impact_scale
		var at:Vector3=g.player.position+Vector3.UP*1.09
		var lead:Vector3=(target.aim(1.1)-at).limit_length(4.6)*.43
		var aim:Vector3=at+lead
		var span:float=5.26+arc*.85-glide*1.5-lift_t*.54
		var azimuth:=lerpf(-.94,-.19,glide)+lift_t*.13
		var lens:Vector3=aim+(side*cos(azimuth)+dir*sin(azimuth))*span
		lens.y+=2.46+arc*1.58-glide*1.54-lift_t*1.37
		return [lens,aim,62.+6.*arc-7.*glide-5.*lift_t]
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
			if successes==last_index():
				k=1.-smoothstep(marker+9.,marker+30.,clock)
				to=rear
				sight=front
				wide=63.
	# Roll into the blow, then let the next musical accent breathe in the lens.
	var beat_push:=1.-smoothstep(.0,.42,rhythm_phase())
	var drive:=sin(PI*phase)
	var accent:float=g.camera_impact_scale*float(last_sync)
	distance+=.26*drive-.16*beat_push
	height+=.24*drive*(1. if successes%2 else -1.)
	az+=.075*sin(g.music_time*PI/g.BEAT_SEC)*g.pursuit_weight
	focal+=3.*drive-.96*accent*beat_push
	roll=g.camera_impact_scale*bank*k*(-1. if kind==LAUNCH else 1.)
	var eye:Vector3=mid+(side*cos(az)+dir*sin(az))*distance+Vector3.UP*height
	return [to.lerp(eye,k),sight.lerp(mid,k),lerpf(wide,focal,k)]
