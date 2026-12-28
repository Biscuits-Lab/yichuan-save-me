extends RefCounted
## One tap per pulse. The move track varies independently of the face button.
const LAUNCH:=2
const DROP:=3
const CHOICE:=5
const FINAL:=9
const INTRO:=30
const SPAN:=[0.,.415,.39,.40,.39,.48,.37,.35,.35,.416]
# index, clip, strike frame, reaction, contact height. Clips use the source rig's 60 Hz keys.
const FACE:=["G","J","jump","shift"]
const ICON:=["□","△","×","○"]
# One-based face positions in ICON order. Repeated entries are weights.
const PATTERNS:=[
	["1111","2222","3333","4444"],
	["1112","1122","1122","1222"],
	["1234","3242","4242","3212"]]
# Input identity and animation are independent. The first value is the
# gameplay hit profile, the third is the 60 Hz contact key in this clip.
const OPEN:=[
	[[1,"Press",9,"Jab",1.28,"前手直刺"],
	 [2,"Shear",11,"Hook",1.30,"左摆截击"],
	 [3,"A3",12,"Crush",1.05,"肋下双打"],
	 [5,"R",8,"Hook",1.35,"反手贯拳"]],
	[[10,"Reap",21,"Crush",1.08,"沉肩贯拳"],
	 [4,"HookFromLow",11,"Hook",1.30,"转腰重摆"],
	 [10,"Rise",11,"Hook",1.30,"贴身勾拳"],
	 [4,"Hammer",26,"Crush",1.04,"双拳重砸"]],
	[[11,"K1",10,"Sweep",.49,"切膝低扫"],
	 [12,"K2",15,"Whip",1.34,"横身侧踢"],
	 [15,"Rush",15,"Drive",1.05,"抢步顶膝"],
	 [11,"K3",19,"Drive",1.01,"直蹬收势"]],
	[[13,"K3",19,"Drive",1.01,"踏步重蹬"],
	 [13,"Rush",15,"Crush",1.05,"突进重膝"],
	 [13,"K2",15,"Whip",1.34,"高位鞭腿"],
	 [13,"Finish",13,"Wheel",1.07,"回旋双踢"]]]
const LOW:=[
	[[1,"Press",9,"Jab",1.28,"直拳追身"],
	 [2,"Shear",11,"Hook",1.30,"横摆追击"],
	 [3,"A3",12,"Crush",1.05,"近身双打"]],
	[[4,"HookFromLow",11,"Hook",1.30,"低身摆拳"],
	 [10,"Reap",21,"Crush",1.08,"贯穿重拳"],
	 [4,"Hammer",26,"Crush",1.04,"震地重拳"]]]
const AIR_FOLLOW:=[
	[[7,"Aerial",8,"AirCombo",1.24,"凌空双拳"],
	 [9,"Chase",14,"AirReverse",1.14,"追身冲拳"],
	 [2,"Shear",11,"AirCombo",1.30,"空中摆拳"]],
	[[10,"Reap",21,"AirReverse",1.18,"贯空重拳"],
	 [4,"Hammer",26,"AirCombo",1.04,"凌空锤击"],
	 [10,"Rise",11,"AirReverse",1.30,"翻身上勾"]]]
const HIGH:=[
	[7,"Aerial",8,"AirCombo",1.26,"凌空轻拳"],
	[10,"Reap",21,"AirCombo",1.18,"贯空重拳"],
	[12,"K2",15,"AirReverse",1.36,"空中轻腿"],
	[13,"K3",19,"AirReverse",1.12,"穿云重腿"]]
var finishing:=false
var rng:=RandomNumberGenerator.new()
const RELAY:=10
const LAST_ROUND:=3 # Two opening groups, then two single-group relays.
const FOURTH_DAMAGE:=1.5
var round_no:=1
var left_target
var right_target
var chasing:=false
var travel:=0
var feedback:=0.
var tap_flash:=0.
var tap_icon:=""
var queued_tap:=false
var assisted_tap:=false
var queued_route:=""
var lead_time:=0.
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
	return 2

func early_limit()->float:
	return lead_time

func grace()->float:
	return maxf(.15,.46-.04*(round_no-1))

func last_index()->int:
	return FINAL if round_no==1 else 4

func schedule(first:bool):
	var now:float=g.music_time
	var step:float=g.BEAT_SEC
	var base:float=g.loop_base+g.DOWNBEAT
	var lead:=1. if first else .155
	var start:float=base+ceil((now+lead-base)/step)*step
	if first:
		due=start
	else:
		# Work from the previous *musical* deadline so a late input never drifts.
		var expected:float=due+step*beat_gap()
		due=start if absf(expected-now)>step*beat_gap()+.15 else maxf(expected,start)
	lead_time=due-now

var branch:=0
var PAD:Array
var KEYS:Array
var WORDS:Array
var g
var kind:=0
var active:=false
var beat:=0
var retry_beat:=0
var challenge:=false
var successes:=0
var perfect:=0
var target
var clock:=0
var last_sync:=false
var corrected:=false
var wrong:=0.
var early:=false
var landed:=false
var roll:=0.
var final_ink:=0.
var origin:Vector3
var approach:Vector3
var track:Array

func reset():
	challenge=false
	retry_beat=0
	finishing=false
	active=false
	round_no=1
	chasing=false
	left_target=null
	right_target=null
	feedback=0.
	tap_flash=0.
	tap_icon=""
	clear_tap()
	lead_time=0.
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
	g.needs_break=false
	g.clear_riposte()
	kind=request
	active=true
	target=bot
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
	append_phrase(OPEN,1)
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
	append_phrase(AIR_FOLLOW if high else LOW,2)

# A full opener contains two groups. Each relay adds one group.
func group_number()->int:
	if round_no==1:return 2 if (beat if beat else successes)>CHOICE else 1
	return mini(round_no+1,4)

func free_note()->bool:
	return active and beat>0 and beat!=RELAY and beat!=CHOICE and group_number()==4

func append_phrase(moves:Array,group:int):
	var sequence:=""
	if group!=4:
		var options:Array=PATTERNS[group-1]
		sequence=options[rng.randi_range(0,options.size()-1)]
	for i in 4:
		var pos:int=rng.randi_range(0,3) if group==4 else int(sequence[i])-1
		var step:Array
		if group==1:
			step=moves[pos][i]
		elif group==2:
			step=moves[pos][i%moves[pos].size()]
		else:
			step=moves[pos]
		append_note(pos,step)

func prompt(index:int):
	corrected=false
	beat=index
	clear_tap()
	wrong=0.
	schedule(index==1)
	open_window()

func open_window():
	# Without pursuit slow motion, the cue must still last the entire bar.
	var span:float=SPAN[beat] if g.pursuit_focus else lead_time+grace()+.05
	g.window(KEYS[beat],WORDS[beat],span)

func clear_tap():
	queued_tap=false
	assisted_tap=false
	queued_route=""
	early=false

func finish():
	if not active:return
	clear_tap()
	tap_flash=0.
	if retry_beat:g.clear_riposte()
	challenge=false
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

func default_route()->String:
	return "B" if (branch if branch else kind)==LAUNCH else "K"

func closest_relay()->String:
	if not find_sides():return ""
	if left_target==null:return "right"
	if right_target==null:return "left"
	var at:Vector3=g.player.position
	return "left" if at.distance_squared_to(left_target.position)<=at.distance_squared_to(right_target.position) else "right"

func handle(key:String)->bool:
	if not active:return false
	if g.paused or g.end or retry_beat:return true
	var face:=FACE.find(key)
	if face>=0:
		# Acknowledge each new button edge even during impact or travel, but
		# never carry it into a prompt that hasn't opened yet.
		tap_icon=ICON[face]
		tap_flash=1.
	if not beat:return true
	if beat==RELAY:
		if round_no>=LAST_ROUND and key in ["left","right"]:
			wrong=.16
			return true
		if g.perfect_mode and face>=0:
			key=closest_relay() if target.down else default_route()
			if not key:
				finish()
				return true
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
	if beat_left()< -grace():
		miss()
		return true
	# Reject wrong edges before they can arm the slot, change a route, or
	# upgrade an earlier correct press. A retry is valid until the deadline.
	var matches:bool=key in ["B","K"] if split else key==KEYS[beat]
	if not matches and not ((g.perfect_mode or free_note()) and face>=0):
		if not queued_tap:corrected=true
		wrong=.16
		return true
	wrong=0.
	if split and face<0:queued_route=key
	if beat_left()>beat_window():
		# One slot, never a queue of future hits. Further taps can improve
		# the grade or select an explicit route until the actual pulse.
		if not queued_tap:g.pad.sync_beat(false,0)
		assisted_tap=assisted_tap or g.perfect_mode
		queued_tap=true
		return true
	queued_tap=false
	play_note()
	return true

func play_note():
	if not valid():
		finish()
		return
	var split:=beat==CHOICE
	if not g.answer(KEYS[beat]):return
	if split:choose(queued_route if queued_route else default_route())
	clear_tap()
	last_sync=g.verdict=="PERFECT"
	if last_sync:perfect+=1
	streak=streak+1 if last_sync else 0
	feedback=1.
	g.pad.sync_beat(last_sync,streak)
	if last_sync:
		g.circuit.earn(1.5)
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
	# Hit on the next eighth note so even a heavy swing leaves time to read the next cue.
	var marker:=roundi(g.BEAT_SEC*60.*.5)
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

func resume_relay(bot):
	# An automatic four-slam finish spent a seal. Keep the existing route choices.
	target=bot
	if bot.down and not find_sides():
		target=null
		return
	active=true
	chasing=false
	finishing=false
	beat=RELAY
	retry_beat=0
	feedback=0.
	corrected=false
	clear_tap()
	g.pad.discard()
	g.locked=null if bot.down else bot
	if not bot.down:
		bot.daze()
		g.face(bot.position)
	find_sides()
	schedule(true)
	g.window("left/right","转火" if bot.down else "终结",.42)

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
	clear_tap()
	tap_flash=0.
	g.style.miss()
	open_counter(beat,false)

func open_counter(next_note:int,proactive:bool):
	challenge=proactive
	retry_beat=next_note
	beat=0
	feedback=0.
	wrong=0.
	g.cue=""
	g.panels.clear()
	g.reactions.clear()
	g.player.velocity=Vector3.ZERO
	g.pose("Guard",.08)
	g.warn_counter(target,challenge)

func recover_note():
	corrected=false
	challenge=false
	approach=g.flat(target.position-g.player.position).normalized()
	beat=retry_beat
	retry_beat=0
	clear_tap()
	g.action_fraction=0.
	g.face(target.position)
	target.face_hero()
	target.stagger=.6
	g.player.velocity=Vector3.ZERO
	g.pose("Guard",.075)
	schedule(true)
	open_window()

func update(dt:float):
	var wall:=dt/maxf(.00001,g.tempo)
	wrong=maxf(0.,wrong-wall)
	final_ink=move_toward(final_ink,0.,wall*4.85)
	feedback=move_toward(feedback,0.,wall*3.65)
	tap_flash=move_toward(tap_flash,0.,wall*6.7)
	if not active:return
	if retry_beat:
		# Preserve the exact prompt until the paired throw releases both rigs.
		if g.tech_kind:return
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
	if beat>0 and queued_tap and not g.end and g.cue and beat_left()<=0.:
		wrong=0.
		play_note()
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
	if round_no>=LAST_ROUND:return false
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
	if round_no>=LAST_ROUND:return
	g.cue=""
	g.pad.discard()
	g.pad.pursuit_pulse(side)
	g.panels.clear()
	g.reactions.clear()
	target=bot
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
	append_phrase(HIGH,group_number())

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
		g.register_hit(false,g.Style.RELAY)
		g.deal(target,.35,6,"AirLift",approach,point)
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
		if track[successes][1] in ["Rush","HookFromLow","Shear","A3"]:offset=.86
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
	# The second fist/heel is follow-through within the same note. Give it
	# contact feedback, never another input, health, meter or score change.
	var clip:String=track[successes][1]
	var follow_key:=20 if clip=="A3" else (26 if clip=="Finish" else 0)
	var follow_tick:=roundi(follow_key/clip_rate)
	if follow_key and clock==follow_tick and valid():
		var hit_dir:Vector3=-p.basis.z
		var at:Vector3=target.aim(1.47 if clip=="A3" else 1.36)-hit_dir*.25
		target.animate("Hook" if clip=="A3" else "Return",.028,1.,true)
		g.fx.contact(at,false,-g.impact_side)
		g.pad.contact(3 if clip=="A3" else 14,true,false)
		g.sfx.sample("Hit",2,2,-12.,.09)
		g.impulse=maxf(g.impulse,.39)
	if not last:
		# Show the actual floor bounce or rise before opening the follow-up.
		var settle:=maxi(3,follow_tick-marker+2)
		# Budget the landing and hit stop even for a trigger near the end of PERFECT.
		if successes==CHOICE:settle=11 if branch==DROP else 9
		if successes==CHOICE and branch==DROP and clock>=marker:p.velocity.y=-12.
		if clock==marker+settle:
			if g.route==1 and g.enemies_attack and round_no==1 and successes==4:
				# The defender takes one turn between the two groups, never over a face prompt.
				clear_tap()
				tap_flash=0.
				open_counter(CHOICE,true)
			else:prompt(successes+1)
		return
	if branch==DROP and clock>=marker:p.velocity.y=-13.
	if clock>=marker+30:
		var other:=find_sides()
		if not g.end and (not target.down or other):
			g.set_guard(false)
			g.pose("Guard",.12)
			g.locked=null
			beat=RELAY
			wrong=0.
			schedule(true)
			if round_no==LAST_ROUND:g.window("B/K","终结",.42)
			else:g.window("left/right","收招 / 转火" if not target.down else "转火",.42)
			# Spend before rendering a choice the player cannot take yet.
			g.special.advance()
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
	var accent:=not finishing and (successes==4 or (round_no==1 and successes==FINAL))
	g.register_hit(last_sync and not finishing,g.Style.FINISH if finishing else g.Style.NOTE,id,corrected)
	if accent:
		power*=FOURTH_DAMAGE
		if g.style.tier!=7:g.sss_fx.flash(point,dir,last_sync)
		g.fx.shock(target.position+Vector3.UP*target.air,1.08)
	g.deal(target,target.hp if finishing else power,id,event[3],dir,point,finishing)
	target.advect=Vector3.ZERO
	if last and not target.down:
		target.daze()
		if finishing:
			# First execution. Keep the same victim in range for the
			# second trigger or let the player transfer the combo.
			target.air=maxf(.02,target.air)
			target.vy=4.6 if branch==LAUNCH else -10.
			target.slam=branch==DROP
			target.animate("AirLift" if branch==LAUNCH else "AirSpike",.03,1.,true)
			g.fx.shock(target.position,1.65)
		g.player.velocity.y=-9.
	elif successes>=CHOICE or round_no>1:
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
	g.stop=(.139 if finishing else (.09 if last else float([0.,.055,.064,.080,.085,.099,.054,.057,.062][successes])))*g.hit_stop_scale
	g.hero.seek_frame(clock*clip_rate)
	g.hero.set_frozen(true)
	target.brace(g.stop)
	g.contacts+=1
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
		g.verdict="PERFECT   ×%d"%last_index() if perfect==last_index() else ("升龙击飞" if branch==LAUNCH else "断坠击倒")
		g.verdict_t=.91
		if target.down:g.credit(target)
	else:g.pad.contact(id,id==14,true)
	if last:g.panels.clear()
	if finishing:g.reactions.react(target,id,false,true,true)
	else:g.reactions.beat_hit(target,id,last_sync)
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
		g.deal(enemy,1.55,4,"Crush",away.normalized(),enemy.aim())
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
