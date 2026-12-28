extends SceneTree
## Default three-wave arcade route. Only synthetic controller input drives play.
## Frame markers use the 60 Hz physics clock for both headless QA and recording.
const FACE:={"G":JOY_BUTTON_X,"J":JOY_BUTTON_Y,"jump":JOY_BUTTON_A,"shift":JOY_BUTTON_B}
const SLAMS:=[JOY_BUTTON_X,JOY_BUTTON_Y,JOY_BUTTON_A,JOY_BUTTON_B]
var g
var frame:=0
var wave:=0
var notes:=0
var counters:=0
var throws:=0
var relays:=0
var finishers:=0
var bursts:=0
var resumes:=0
var impacts:=0
var burst_start:=-1
var burst_contacts:=0
var burst_target
var resume_target
var resume_due:=0
var music_target
var first_music:=false
var throw_landed:=false
var last_kills:=0
var failure:=""
var loose:=OS.get_cmdline_user_args().has("--good")
var mixed:=OS.get_cmdline_user_args().has("--mixed")

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify"):
		push_error("Run auto_run.gd with -- --verify")
		quit(2)
		return
	play.call_deferred()

func step():
	await physics_frame
	frame+=1

# Leave testing enabled throughout. No physical controller events, haptics or saves.
func send(event:InputEvent):
	event.device=0
	g.pad.dispatch(event)

func tap(code:int):
	for down in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.button_index=code
		event.pressed=down
		event.pressure=1. if down else 0.
		send(event)

func trigger(left:bool):
	for value in [.92,0.]:
		var motion:=InputEventJoypadMotion.new()
		motion.axis=JOY_AXIS_TRIGGER_LEFT if left else JOY_AXIS_TRIGGER_RIGHT
		motion.axis_value=value
		send(motion)

func opener():
	if g.music_target or g.tech_kind or g.stop>0. or g.dash:return
	if g.counter_source:return
	for foe in g.foes:
		if foe.attack>0. and not foe.down and g.gap(foe)<2.2:
			var left:float=g.counter_window(foe)-foe.attack
			if left>0. and left<.09:
				tap(JOY_BUTTON_LEFT_SHOULDER)
				if g.counter_source:counters+=1
				return
	if g.move:
		if not g.confirmed or not g.target or g.target.down or g.queued:return
		if g.move in [1,15]:tap(JOY_BUTTON_X)
		elif g.move==2:tap(JOY_BUTTON_Y)
		return
	if not g.locked or g.locked.down:
		tap(JOY_BUTTON_RIGHT_STICK)
	elif g.floor_time>0.:
		if g.gap(g.locked)<=2.65:tap(JOY_BUTTON_X)
		elif g.rush_available():tap(JOY_BUTTON_DPAD_RIGHT)

func rhythm():
	var q=g.shock
	if q.challenge:
		if g.riposte_target and not g.tech_kind and not g.counter_source and g.riposte_due-g.music_time<=.085:
			tap(JOY_BUTTON_LEFT_SHOULDER if counters%2==0 else JOY_BUTTON_RIGHT_SHOULDER)
			counters+=1
			print("COUNTER frame=",frame," wave=",wave," enemy=",q.target.name)
		return
	if q.beat==q.RELAY:
		if q.target.down:
			var left:bool=q.left_target!=null and (q.right_target==null or relays%2==0)
			var next=q.left_target if left else q.right_target
			if not next:return
			tap(JOY_BUTTON_LEFT_SHOULDER if left else JOY_BUTTON_RIGHT_SHOULDER)
			if q.target!=next:failure="relay did not select the indicated enemy"
			relays+=1
			print("RELAY frame=",frame," wave=",wave," enemy=",next.name)
		elif g.energy<100.:
			# A full meter gets the next physics tick to start its own burst.
			trigger(finishers%2==0)
			finishers+=1
		return
	var late:=loose or (mixed and notes%3==2)
	if not q.beat or q.queued_tap or q.beat_left()>(-.177 if late else .04):return
	var index:int=q.beat
	var previous:int=g.tally
	if index==q.CHOICE:trigger(wave!=1)
	else:tap(FACE[q.KEYS[index]])
	if q.last_sync==late or g.tally!=previous+1 or q.successes!=index:
		failure="missed rhythm note %d"%index
	notes+=1

func observe_burst():
	var b=g.flight
	if b.active and burst_start<0:
		bursts+=1
		burst_start=frame
		burst_contacts=g.contacts
		burst_target=b.target
		if music_target!=null:
			if burst_target!=music_target:failure="automatic burst switched the rhythm target"
			resume_target=burst_target
		if b.taps or b.combo or g.energy!=0.:failure="burst did not start with a clean input queue"
		print("BURST START frame=",frame," wave=",wave," enemy=",burst_target.name," burst=",bursts)
	if burst_start<0:return
	var count:int=g.contacts-burst_contacts
	if count!=b.combo or count>b.taps or count>4:failure="burst contacts do not match accepted slams"
	if count>impacts:
		if count!=impacts+1:failure="multiple burst impacts on one frame"
		impacts=count
		print("IMPACT frame=",frame," burst=",bursts," hit=",count," enemy=",burst_target.name)
	if b.active:return
	if impacts!=4 or b.taps!=4 or burst_target.bound:failure="burst ended without four distinct slams and release"
	print("BURST END frame=",frame," burst=",bursts," hits=",impacts)
	burst_start=-1
	impacts=0
	if resume_target!=null:
		if resume_target.down:resume_target=null
		else:resume_due=frame+4

func observe():
	if g.intro_left>0.:return
	if wave!=g.wave:
		wave=g.wave
		print("WAVE ",wave," frame=",frame)
		for foe in g.foes:
			if foe.down and not foe.emerging:continue
			if foe.max_hp!=(48. if foe.champion else 18.) or foe.hp!=foe.max_hp:
				failure="wave did not spawn at default health"
	if g.kills!=last_kills:
		last_kills=g.kills
		print("FINISHER frame=",frame," wave=",wave," kills=",g.kills)
	if g.tech_kind==2 and g.throw_counter and g.throw_landed:
		if not throw_landed:throws+=1
		throw_landed=true
	else:throw_landed=false
	observe_burst()
	if g.flight.active:return
	var q=g.shock
	if resume_target!=null:
		if q.active and q.beat==q.RELAY:
			if q.target!=resume_target:failure="burst resumed on a different enemy"
			resumes+=1
			print("RESUME frame=",frame," enemy=",q.target.name)
			resume_target=null
		elif frame>=resume_due:failure="burst did not resume the waiting finisher choice"
	music_target=q.target if q.active else null
	if q.active and not first_music:
		first_music=true
		if g.contacts!=3 or g.tally!=0:failure="first phrase did not start after three ordinary contacts"
		print("MUSIC frame=",frame," contacts=",g.contacts," enemy=",q.target.name)

func decide():
	if g.intro_left>0. or g.end or g.stun>0.:return
	if g.flight.active:
		var interval:=7 if bursts==1 else 20
		var index:int=g.flight.taps
		if index<4 and frame-burst_start==index*interval:tap(SLAMS[index])
	elif resume_target!=null:return
	elif g.shock.active:rhythm()
	elif not g.circuit.arriving and g.circuit.wave_delay<=0.:opener()

func play():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	if not g.testing or g.pad.hardware_enabled or not g.circuit.verify or not g.enemies_attack or not g.auto_music or not g.auto_burst or not is_equal_approx(g.normal_damage_scale,.10):
		print("FAIL: default automatic arcade settings or verification mode missing")
		quit(1)
		return
	for i in 12:await step()
	tap(JOY_BUTTON_DPAD_UP)
	if g.route!=1 or g.wave!=1 or not g.circuit.arriving or g.life!=150.:
		print("FAIL: D-pad up did not start at full health")
		quit(1)
		return
	for i in 14000:
		await step()
		observe()
		if g.end or failure:break
		decide()
	if g.end==1:
		print("FINISH frame=",frame," kills=",g.kills," grade=",g.grade," life=",g.life)
	var valid:bool=g.route==1 and g.end==1 and wave==3 and g.kills==10 and g.foes.size()==10
	valid=valid and g.foes.all(func(e):return e.down and e.finishes==2)
	valid=valid and first_music and notes>0 and notes==g.tally and counters>0 and throws==counters
	valid=valid and relays>0 and bursts>=2 and resumes>0 and burst_start<0 and not g.assisted and not g.perfect_mode
	print("SCORE ",[g.style.timing_points(),g.style.flow_points(),g.style.guard_points()]," tier=",g.grade," perfect=",g.style.perfect_notes," good=",g.style.good_notes)
	print("AUTO_RUN notes=",notes," counters=",counters," throws=",throws," relays=",relays," bursts=",bursts," resumes=",resumes)
	valid=valid and g.style.good_notes+g.style.perfect_notes==notes and not g.style.missed
	if loose:valid=valid and g.grade=="A" and g.run_score==700
	elif mixed:valid=valid and g.grade=="SS" and g.run_score>=900 and g.run_score<920
	else:valid=valid and g.grade=="SSS" and g.run_score==1000
	if failure or not valid:
		print("FAIL: ",failure," frame=",frame," state=",[wave,g.kills,g.life,g.energy,g.contacts,g.move,g.shock.beat,g.flight.combo])
		quit(1)
		return
	for i in 168:await step()
	print("PLAYTHROUGH CLEAR ",frame," frames, ",g.run_score," points")
	quit(0)
