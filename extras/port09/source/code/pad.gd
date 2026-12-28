extends RefCounted
## Route Godot's SDL-mapped controls by their physical DualSense positions.
## Axis events retain analog movement. Triggers have separate on/off thresholds.
const DEAD:=.16
const FLICK:=.68
const PARTNER:={
	JOY_BUTTON_Y:JOY_BUTTON_B, JOY_BUTTON_B:JOY_BUTTON_Y,
	JOY_BUTTON_X:JOY_BUTTON_A, JOY_BUTTON_A:JOY_BUTTON_X
}
const MUSIC_CHORD:={
	JOY_BUTTON_Y:2, JOY_BUTTON_B:2,
	JOY_BUTTON_X:3, JOY_BUTTON_A:3
}
var game
var active:=false
var guard_held:=false
var throw_tap:=0.
const QUICK_THROW:=.18
var lock_on_release:=false
var device:=-1
var left:=Vector2.ZERO
var right:=Vector2.ZERO
var switched:=false
# Keep analog edges separate from the combo latches. A half-held trigger
# must cross the release threshold even after a pause or device change.
var trigger_locks:Dictionary={}
var real_session:=false
var held:={}
var waiting:={}
var latched:={}
var pending:=""
var remain:=0.
var pulse:=0.
var motors:=Vector2.ZERO
var tail:=Vector2.ZERO
var tail_time:=0.
var priority:=0
var transient_lock:=0.
var hardware_enabled:=false

# Eighth-note bass / percussion envelope, measured from the local MP3.
const MUSIC_MAP=preload("res://audio/beef_haptics.json")
const MUSIC_PRIORITY:=-1
var music_slot:=-1
var music_loop:=-1.
var music_levels:Array=[]


# Fast/light motor, low/heavy motor, duration in seconds. Two one-shot
# commands per contact keep the controller from buzzing across the full combo.
const JAB:=[Vector3(.86,.17,.030),Vector3(.28,.11,.019)]
const HOOK:=[Vector3(.86,.42,.034),Vector3(.20,.31,.038)]
const SWEEP:=[Vector3(.49,.63,.033),Vector3(.15,.38,.042)]
const BOOT:=[Vector3(.64,.86,.042),Vector3(.18,.52,.051)]
const RISE:=[Vector3(.49,.81,.033),Vector3(.71,.24,.045)]
const HEAVY:=[Vector3(.92,1.,.046),Vector3(.14,.61,.071)]
const AIR:=[Vector3(.73,.19,.027),Vector3(.15,.16,.022)]
const DROP:=[Vector3(.61,.95,.040),Vector3(.13,.59,.058)]
const CONTACTS:={1:JAB,2:HOOK,3:HOOK,4:HEAVY,5:HEAVY,6:RISE,7:AIR,8:DROP,
	9:RISE,10:HEAVY,11:SWEEP,12:SWEEP,13:BOOT,14:BOOT,15:BOOT}

func setup(context):
	game=context
	var track:Dictionary=MUSIC_MAP.data
	# Validate the pulse map against the actual original song and beat grid.
	var stretch:float=track.bpm/game.BPM
	if absf(track.duration*stretch-game.music.stream.get_length())<.05 and is_equal_approx(track.downbeat*stretch,game.DOWNBEAT) and track.division==2:
		music_levels=track.levels
	else:
		push_warning("Music rumble disabled: beat map does not match the current track.")
	real_session=not game.testing
	hardware_enabled=real_session and not OS.get_cmdline_user_args().has("--verify")
	if not real_session:return
	Input.joy_connection_changed.connect(connection)
	var pads:=Input.get_connected_joypads()
	if not pads.is_empty():connection(pads[0],true)

func shutdown():
	if Input.joy_connection_changed.is_connected(connection):
		Input.joy_connection_changed.disconnect(connection)
	reset()
	trigger_locks.clear()

func connection(id:int,connected:bool):
	if connected:
		if device<0:
			device=id
			active=true
		return
	for axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]:
		trigger_locks.erase(Vector2i(id,axis))
	if device!=id:return
	var pause_loss:bool=active and not game.end and not game.intro_active
	reset()
	device=-1
	active=false
	if pause_loss:game.menu(true,true)

func reset():
	_release_guard()
	discard()
	stop_rumble()
	held.clear()
	latched.clear()
	left=Vector2.ZERO
	right=Vector2.ZERO
	switched=false

func discard():
	throw_tap=0.
	lock_on_release=false
	waiting.clear()
	_drop_pending()

func _drop_pending():
	pending=""
	remain=0.

func _can_send()->bool:
	return hardware_enabled and real_session and device>=0 and Input.get_connected_joypads().has(device)

func stop_rumble():
	if _can_send():Input.stop_joy_vibration(device)
	motors=Vector2.ZERO
	tail=Vector2.ZERO
	tail_time=0.
	pulse=0.
	priority=0
	transient_lock=0.

func adjust_rumble(step:int,music_only:=false):
	if not game.paused or not active or step==0:return
	stop_rumble()
	var current:float=game.music_rumble if music_only else game.rumble_strength
	var level:=clampi(roundi(current*5.)+signi(step),0,5)
	if music_only:game.music_rumble=level*.2
	else:game.rumble_strength=level*.2
	if not OS.get_cmdline_user_args().has("--verify"):game.save_rumble()
	# A bounded preview while paused. Never queue a deferred tail.
	if level>0 and game.rumble_strength>0. and _can_send():
		var gain:float=game.rumble_strength*(game.music_rumble if music_only else 1.)
		Input.start_joy_vibration(device,(.15 if music_only else .43)*gain,.60*gain,.071)

func _drive(v:Vector2,seconds:float):
	motors=v.clamp(Vector2.ZERO,Vector2.ONE)*clampf(game.rumble_strength,0.,1.)
	if _can_send():Input.start_joy_vibration(device,motors.x,motors.y,seconds)

func _strike(head:Vector3,body:Vector3,weight:int):
	if not active or device<0 or game.paused or game.rumble_strength<=0.:return
	# A group hit or simultaneous landings must not restart the same transient.
	if transient_lock>0. and weight<=priority:return
	if weight==0 and pulse>0. and priority>0:return
	if pulse>.024 and weight<priority:return
	priority=weight
	transient_lock=.050
	tail=Vector2(body.x,body.y)
	tail_time=body.z
	pulse=head.z+tail_time
	_drive(Vector2(head.x,head.y),head.z)

func sync_beat(perfect:bool,streak:int):
	# A short click on the real-time clock. Actual hits always take priority.
	var gain:=clampf(float(streak)/8.,0.,1.)
	if perfect:
		_strike(Vector3(.74+.21*gain,.31+.19*gain,.033),Vector3(.21,.18+.13*gain,.024),0)
	else:
		_strike(Vector3(.34,.095,.021),Vector3(.10,.048,.012),0)

func pursuit_pulse(side:int):
	# SDL exposes weak/strong motors, so distinguish sides by cadence and mass.
	if side<0:
		_strike(Vector3(.16,.74,.038),Vector3(.46,.22,.041),0)
	elif side>0:
		_strike(Vector3(.76,.14,.025),Vector3(.19,.46,.037),0)

func contact(move:int,second:bool,enhanced:bool):
	if not CONTACTS.has(move):return
	var stages:Array=CONTACTS[move]
	if second:
		match move:
			14:stages=HEAVY
			7:stages=HOOK
			3:stages=BOOT
	var hit:Vector3=stages[0]
	var after:Vector3=stages[1]
	if enhanced:
		hit.x+=.10
		hit.y+=.11
		after.y+=.07
		after.z+=.01
	var weight:=3 if hit.y>=.85 else (2 if hit.y>=.45 else 1)
	_strike(hit,after,weight)

func buzz(weak:float,strong:float,seconds:float):
	if seconds<=0.:return
	var duration:=minf(.14,seconds)
	var attack:=minf(.039,duration*.45)
	# The landing's low thump follows the aerial spike; the final blow is
	# heavier than a normal kick and takes precedence over secondary impacts.
	var weight:=4 if strong>=.93 else (3 if strong>=.8 else 2)
	_strike(Vector3(weak,strong,attack),Vector3(weak*.22,strong*.53,duration-attack),weight)

func stop_music_rumble():
	if priority==MUSIC_PRIORITY and pulse>0.:stop_rumble()

func _music_step():
	# Use the latency-corrected playback clock, not simulation time. Consume each
	# position once, even if skipped due to a hit, mute, pause or dropped frame.
	if not game.music.playing or game.music.stream_paused or music_levels.is_empty():
		stop_music_rumble()
		return
	if music_loop!=game.loop_base:
		music_loop=game.loop_base
		music_slot=-1
	var position:float=game.music_time-music_loop-game.DOWNBEAT
	var stride:float=game.BEAT_SEC*.5
	var slot:=floori(position/stride)
	var fresh:=slot>music_slot
	music_slot=maxi(music_slot,slot)
	if not active or device<0 or game.intro_active or game.paused or game.end or not game.music_on or game.rumble_strength<=0. or game.music_rumble<=0.:
		stop_music_rumble()
		return
	if not fresh or slot<0 or slot>=music_levels.size() or pulse>0. or position-slot*stride>.045:return
	var sample:Array=music_levels[slot]
	var peak:=maxi(int(sample[0]),int(sample[1]))
	var offbeat:=slot%2!=0
	if peak<(144 if offbeat else 16):return
	var bass:=float(sample[0])/255.
	var attack:=float(sample[1])/255.
	var gain:float=game.music_rumble
	if offbeat:gain*=.54
	elif slot%8==0:gain*=1.12
	var click:=gain*(.075+.38*attack)
	var thump:=gain*(.115+.54*bass)
	# Keep the upbeat short and the low-frequency decay well clear of the next tap.
	var head:=.025 if offbeat else .036
	var decay:=.021 if offbeat else .027+.032*bass
	_strike(Vector3(click,thump,head),Vector3(click*.23,thump*.52,decay),MUSIC_PRIORITY)

func _haptic_step(dt:float):
	_age_haptics(dt)
	_music_step()

func _age_haptics(dt:float):
	transient_lock=maxf(0.,transient_lock-dt)
	if pulse<=0.:return
	if not active or game.rumble_strength<=0. or game.paused:
		stop_rumble()
		return
	pulse=maxf(0.,pulse-dt)
	if pulse<=0.:
		motors=Vector2.ZERO
		tail_time=0.
		tail=Vector2.ZERO
		return
	if pulse<=tail_time:
		_drive(tail,pulse)
		tail_time=0.

func radial(v:Vector2)->Vector2:
	var a:=minf(v.length(),1.)
	if a<=DEAD:return Vector2.ZERO
	var k:float=(a-DEAD)/(1.-DEAD)
	return v.normalized()*k

func move_axis()->Vector2:
	return radial(left) if active else Vector2.ZERO

func prompt()->String:
	if game.shock.active and game.shock.beat:
		if game.shock.beat==10:return "L1/R1"
		if game.shock.free_note():return "□△×○"
		if game.shock.beat<game.shock.PAD.size():return game.shock.PAD[game.shock.beat]
	return ""

func _single(button:int):
	if game.paused or game.end:return
	match button:
		JOY_BUTTON_A:press("jump" if game.shock.active else "kick")
		JOY_BUTTON_B:press("shift" if game.shock.active else "M")
		JOY_BUTTON_X:press("square")
		JOY_BUTTON_Y:press("J")

func _hold_guard():
	guard_held=true
	game.set_guard(true)

func _release_guard():
	if guard_held:
		guard_held=false
		game.set_guard(false)

func _release(button:int):
	held.erase(button)
	if button==JOY_BUTTON_RIGHT_STICK and lock_on_release:
		lock_on_release=false
		if not game.paused and not game.end and not game.flight.active and not game.slam.active and not game.shock.active:
			game.command("lock")
	if button==JOY_BUTTON_RIGHT_SHOULDER:
		var quick:=throw_tap>0. and guard_held
		throw_tap=0.
		_release_guard()
		if quick and not game.shock.active and not game.flight.active and not game.slam.active:
			game.quick_throw()
	if not PARTNER.has(button):return
	if waiting.erase(button):_single(button)
	if not held.has(PARTNER[button]):latched.erase(MUSIC_CHORD[button])

func _arm(button:int):
	var other:int=PARTNER[button]
	var kind:int=MUSIC_CHORD[button]
	# Once committed to a pursuit there are no more entry chords to resolve.
	if game.shock.active:
		_single(button)
		return
	if latched.has(kind):return
	# Only pending inputs can form a chord. Committed singles stay committed.
	if waiting.has(other):
		discard()
		latched[kind]=true
		game.combo_special(kind)
		return
	waiting[button]=.08

func _advance_buttons(dt:float):
	for button in waiting.keys():
		if not waiting.has(button):continue
		waiting[button]-=dt
		if waiting[button]<=0.:
			waiting.erase(button)
			_single(button)

func _trigger_motion(event:InputEventJoypadMotion):
	var key:=Vector2i(event.device,event.axis)
	var is_left:=event.axis==JOY_AXIS_TRIGGER_LEFT
	var value:=event.axis_value
	if trigger_locks.has(key):
		if value<=float(trigger_locks[key]):
			trigger_locks.erase(key)
		return
	var chase:bool=game.shock.active
	if value<(.36 if chase else .46):return
	trigger_locks[key]=.18 if chase else .25
	if game.paused or game.end or game.slam.active or game.counter_source!=null:return
	if device!=event.device or not active:
		reset()
		device=event.device
		active=true
	trigger_input(is_left)

func trigger_input(is_left:bool):
	if game.intro_left>0. or game.paused or game.end or game.slam.active or game.counter_source!=null or game.flight.active:return
	if game.shock.active:
		if game.shock.free_note() or (game.perfect_mode and game.shock.beat not in [game.shock.CHOICE,game.shock.RELAY]):
			game.assist_press()
		else:game.shock.handle("B" if is_left else "K")
	elif is_left:
		press("B")
	else:
		game.trigger_drop()

func dispatch(event):
	if not (event is InputEventJoypadMotion or event is InputEventJoypadButton):return false
	if event is InputEventJoypadMotion and event.axis in [JOY_AXIS_TRIGGER_LEFT,JOY_AXIS_TRIGGER_RIGHT]:
		_trigger_motion(event)
		return true
	if device!=event.device or not active:
		if event is InputEventJoypadMotion and absf(event.axis_value)<.26:return true
		if event is InputEventJoypadButton and not event.pressed:return true
		reset()
		device=event.device
		active=true
	if event is InputEventJoypadMotion:
		var v:float=event.axis_value
		match event.axis:
			JOY_AXIS_LEFT_X:left.x=v
			JOY_AXIS_LEFT_Y:left.y=v
			JOY_AXIS_RIGHT_X:
				right.x=v
				if absf(v)<.32:switched=false
				elif not switched and absf(v)>=FLICK and game.locked and not game.paused and not game.shock.active and not game.flight.active and not game.slam.active:
					switched=true
					game.command("next" if v>0. else "previous")
			JOY_AXIS_RIGHT_Y:right.y=v
		return true
	return button_input(event.button_index,event.pressed)

func button_input(button:int,pressed:bool)->bool:
	if not pressed:
		_release(button)
		return true
	if held.has(button):return true
	held[button]=true
	if button==JOY_BUTTON_START:
		game.menu(not game.paused,not game.paused)
		return true
	if game.paused:
		match button:
			JOY_BUTTON_RIGHT_STICK:game.enemies_attack=not game.enemies_attack;game.hud.queue_redraw()
			JOY_BUTTON_LEFT_STICK:game.toggle_music()
			JOY_BUTTON_DPAD_LEFT:adjust_rumble(-1)
			JOY_BUTTON_DPAD_RIGHT:adjust_rumble(1)
			JOY_BUTTON_DPAD_UP:adjust_rumble(1,true)
			JOY_BUTTON_DPAD_DOWN:adjust_rumble(-1,true)
			JOY_BUTTON_A,JOY_BUTTON_B:game.menu(false)
			JOY_BUTTON_X:game.reset_round(game.trial)
			JOY_BUTTON_Y:
				game.route=0
				game.reset_round(false)
		return true
	if game.end:
		if button==JOY_BUTTON_A:game.circuit.enter()
		elif button==JOY_BUTTON_Y:
			game.route=0
			game.reset_round(false)
		return true
	if game.intro_left>0. or game.slam.active or game.tech_kind or game.counter_source!=null:return true
	if game.flight.active:
		if button in [JOY_BUTTON_X,JOY_BUTTON_Y,JOY_BUTTON_A,JOY_BUTTON_B]:game.flight.tap()
		return true
	if not game.shock.active and button in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
		if game.prepare_counter(button==JOY_BUTTON_LEFT_SHOULDER):return true
	if game.perfect_mode and game.shock.active and button!=JOY_BUTTON_DPAD_DOWN:
		var shoulder:=button in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]
		if not (shoulder and (game.shock.retry_beat or game.shock.beat==game.shock.RELAY)):
			if button in [JOY_BUTTON_LEFT_STICK,JOY_BUTTON_RIGHT_STICK] and held.has(JOY_BUTTON_LEFT_STICK) and held.has(JOY_BUTTON_RIGHT_STICK):
				lock_on_release=false
				if game.start_burst():return true
			if game.shock.retry_beat or not PARTNER.has(button) or shoulder:
				game.assist_press()
				return true
	if button in [JOY_BUTTON_LEFT_STICK,JOY_BUTTON_RIGHT_STICK]:
		# Delay R3's single action until release. Either stick may start
		# the chord, without a transient target switch on the first press.
		if held.has(JOY_BUTTON_LEFT_STICK) and held.has(JOY_BUTTON_RIGHT_STICK):
			lock_on_release=false
			game.start_burst()
		elif button==JOY_BUTTON_RIGHT_STICK:
			lock_on_release=not game.shock.active
		return true
	if game.shock.active and game.shock.free_note() and button!=JOY_BUTTON_DPAD_DOWN:
		# Preserve the four face glyphs for feedback. Extra gameplay keys
		# on the free phrase use the same timed judgement, never auto-perfect.
		if button not in [JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_X,JOY_BUTTON_Y]:
			game.shock.handle("G")
			return true
	if game.shock.active or game.riposte_time>0.:
		if game.shock.active and game.shock.beat==10 and button in [JOY_BUTTON_LEFT_SHOULDER,JOY_BUTTON_RIGHT_SHOULDER]:
			game.shock.handle("left" if button==JOY_BUTTON_LEFT_SHOULDER else "right")
			return true
		match button:
			JOY_BUTTON_RIGHT_SHOULDER:
				if game.riposte_target!=null:game.throw_reply(false)
				else:_hold_guard()
				return true
			JOY_BUTTON_LEFT_SHOULDER:
				if game.riposte_target!=null:game.throw_reply(true)
				else:game.evade_note()
				return true
	if PARTNER.has(button):
		_arm(button)
		return true
	if game.shock.active and button!=JOY_BUTTON_DPAD_DOWN:return true
	match button:
		JOY_BUTTON_RIGHT_SHOULDER:
			_hold_guard()
			if not game.move and not game.stun and not game.dash:throw_tap=QUICK_THROW
		JOY_BUTTON_LEFT_SHOULDER:game.evade_note()
		JOY_BUTTON_TOUCHPAD,JOY_BUTTON_BACK:press("jump")
		JOY_BUTTON_DPAD_RIGHT:
			if not game.shock.active:press("V")
		JOY_BUTTON_DPAD_LEFT:game.command("previous")
		JOY_BUTTON_DPAD_UP:
			if not game.route and not game.trial and not game.shock.active:game.circuit.enter()
		JOY_BUTTON_DPAD_DOWN:
			if game.shock.active:game.shock.abort()
			elif not game.route:game.reset_round(true)
	return true

func resolve(code:String)->String:
	if code=="square":
		if game.dash:return "G"
		match game.move:
			1,5,11,15:return "H"
			2:return "C"
		return "G"
	if code=="kick":
		match game.move:
			1,11,15:return "L"
			2,4,5:return "N"
			6,7,9:return "K"
		return "K"
	return code

# A single unconsumed press may bridge a short recovery or hit-stop. Timing
# bonuses are reserved for real presses inside the displayed sync window.
func press(code:String):
	if game.paused or game.end:return
	if game.shock.active:
		# Read raw face positions, irrespective of the normal strike graph.
		game.shock.handle("G" if code=="square" else code)
		return
	if game.queued and code not in ["shift","jump","R"]:
		pending=code
		remain=.155
		return
	_drop_pending()
	if try_action(code,false):return
	if code=="R" or (game.dash and code not in ["square","G","jump"]):return
	if game.move or game.stun>0. or game.dash or (code=="V" and game.rush_cd>0):
		pending=code
		remain=.155 if code!="shift" else .115

func try_action(raw:String,retry:bool)->bool:
	var key:=resolve(raw)
	if game.shock.active and game.shock.handle(key):return true
	# Avoid spending an early tap for an execution / relay after the source move ends.
	if retry and (game.shock.active or game.end or game.relay_t>0.):return true
	if retry and game.queued and raw not in ["jump","shift"]:return false
	if game.stun>0:return false
	if game.dash and not game.perfect_dodge:return false
	var before:=[game.move,game.queued,game.dash,game.jumps,game.tally,game.relay_queued,game.counter]
	if key in ["shift","jump","C","R"]:
		if key=="C" and (retry or (raw=="square" and game.frame<11)):
			if game.move!=2:return true
			if game.frame<5:return false
			if game.frame>=11 and not game.confirmed:return true
			if game.target and game.target.down:return true
			game.queued=3
			game.cue=""
			return true
		game.command(key)
	else:
		game.direct(key)
	return before!=[game.move,game.queued,game.dash,game.jumps,game.tally,game.relay_queued,game.counter]

func advance(dt:float):
	throw_tap=maxf(0.,throw_tap-dt)
	_haptic_step(dt)
	_advance_buttons(dt)
	if active and not game.flight.active and not game.slam.active and not game.shock.active and not game.locked and not game.end:
		var cam_input:=radial(right)
		game.yaw-=cam_input.x*(1.55+1.56*absf(cam_input.x))*dt
		game.pitch=clampf(game.pitch+cam_input.y*1.97*dt,-.14,.53)
	if not pending:return
	remain-=dt
	if remain<=0 or try_action(pending,true):_drop_pending()
