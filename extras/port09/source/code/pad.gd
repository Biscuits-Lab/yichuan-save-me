extends RefCounted
## Route Godot's SDL-mapped controls by their physical DualSense positions.
## Axis events retain analog movement. Triggers have separate on/off thresholds.
const DEAD:=.16
const FLICK:=.68
# L2 is an analog axis. Give its threshold crossing a private key in held so
# paired presses and their releases work in either order.
const L2_KEY:=-2
const PARTNER:={
	L2_KEY:JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER:L2_KEY,
	JOY_BUTTON_Y:JOY_BUTTON_B, JOY_BUTTON_B:JOY_BUTTON_Y,
	JOY_BUTTON_X:JOY_BUTTON_A, JOY_BUTTON_A:JOY_BUTTON_X
}
const SPECIAL:={
	L2_KEY:1, JOY_BUTTON_RIGHT_SHOULDER:1,
	JOY_BUTTON_Y:2, JOY_BUTTON_B:2,
	JOY_BUTTON_X:3, JOY_BUTTON_A:3
}
var game
var active:=false
var sprint:=false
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

# Fast/light motor, low/heavy motor, duration in seconds. Two one-shot
# commands per contact keep the controller from buzzing across the full combo.
const JAB:=[Vector3(.73,.13,.027),Vector3(.23,.09,.018)]
const HOOK:=[Vector3(.74,.36,.030),Vector3(.17,.26,.034)]
const SWEEP:=[Vector3(.43,.53,.031),Vector3(.12,.33,.036)]
const BOOT:=[Vector3(.56,.77,.035),Vector3(.15,.43,.045)]
const RISE:=[Vector3(.41,.68,.031),Vector3(.59,.19,.035)]
const HEAVY:=[Vector3(.87,.98,.038),Vector3(.10,.57,.064)]
const AIR:=[Vector3(.61,.16,.023),Vector3(.12,.12,.017)]
const DROP:=[Vector3(.53,.82,.034),Vector3(.11,.47,.038)]
const CONTACTS:={1:JAB,2:HOOK,3:HOOK,4:HEAVY,5:HEAVY,6:RISE,7:AIR,8:DROP,
	9:RISE,10:HEAVY,11:SWEEP,12:BOOT,13:BOOT,14:SWEEP,15:BOOT}

func setup(context):
	game=context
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
	var pause_loss:bool=active and not game.end
	reset()
	device=-1
	active=false
	if pause_loss:game.menu(true,true)

func reset():
	discard()
	stop_rumble()
	held.clear()
	latched.clear()
	left=Vector2.ZERO
	right=Vector2.ZERO
	sprint=false
	switched=false

func discard():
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

func adjust_rumble(step:int):
	if not game.paused or not active or step==0:return
	stop_rumble()
	var current:=clampi(roundi(game.rumble_strength*5.),0,5)
	var level:=clampi(current+signi(step),0,5)
	game.rumble_strength=level*.2
	if not OS.get_cmdline_user_args().has("--verify"):game.save_rumble()
	# Paused games have no simulation clock. Hand the controller a finite
	# duration directly and never leave a pending aftershock in the queue.
	if level>0 and _can_send():
		Input.start_joy_vibration(device,.34*game.rumble_strength,.52*game.rumble_strength,.066)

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
		_strike(Vector3(.48+.23*gain,.13+.14*gain,.022),Vector3(.11,.09,.016),0)
	else:
		_strike(Vector3(.29,.055,.018),Vector3(.07,.025,.009),0)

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

func _haptic_step(dt:float):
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
		if game.shock.beat==10:return "L2/R2"
		if game.shock.beat<game.shock.PAD.size():return game.shock.PAD[game.shock.beat]
	return ""

# Keyboard mirrors the same two physical chords. Press and release share the
# latch, so holding Space or Shift cannot steal a later independent attack.
func keyboard_chord(event:InputEventKey)->bool:
	var key:=event.physical_keycode if event.physical_keycode else event.keycode
	var button:int
	match key:
		KEY_SPACE:button=JOY_BUTTON_A
		KEY_SHIFT:button=JOY_BUTTON_B
		KEY_G:button=JOY_BUTTON_X
		KEY_J:button=JOY_BUTTON_Y
		_:return false
	if event.pressed:
		if not held.has(button):
			held[button]=true
			_arm(button)
	elif not active:
		_release(button)
	return true

func use_keyboard():
	if active:
		reset()
		active=false

func _single(button:int):
	if game.paused or game.end:return
	match button:
		JOY_BUTTON_A:press("jump")
		JOY_BUTTON_B:
			sprint=active and not game.shock.active and held.has(button)
			press("shift")
		JOY_BUTTON_X:press("square" if active else "G")
		JOY_BUTTON_Y:press("J")
		JOY_BUTTON_RIGHT_SHOULDER:press("kick")

func _release(button:int):
	held.erase(button)
	if button==JOY_BUTTON_B:sprint=false
	if not PARTNER.has(button):return
	if waiting.erase(button):_single(button)
	if not held.has(PARTNER[button]):latched.erase(SPECIAL[button])

func _arm(button:int):
	var other:int=PARTNER[button]
	var kind:int=SPECIAL[button]
	# Once committed to a pursuit there are no more special chords to resolve.
	if game.shock.active:
		_single(button)
		return
	if latched.has(kind):return
	if held.has(other) and (other==L2_KEY or waiting.has(other)):
		discard()
		latched[kind]=true
		game.special_input(kind)
		return
	if button==L2_KEY:return
	# While in range of a full gauge, give both orders a six-tick chord
	# window. A single tap still fires on release without waiting.
	if kind!=1 and game.special.find_victim():
		waiting[button]=.098
	else:
		waiting[button]=.032 if button in [JOY_BUTTON_A,JOY_BUTTON_B] else .049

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
			if is_left and active and event.device==device and held.has(L2_KEY):
				_release(L2_KEY)
		return
	var chase:bool=game.shock.active
	if value<(.36 if chase else .46):return
	trigger_locks[key]=.18 if chase else .25
	if game.paused or game.end:return
	if device!=event.device or not active:
		reset()
		device=event.device
		active=true
	if chase:
		game.shock.handle("left" if is_left else "right")
	elif is_left:
		held[L2_KEY]=true
		_arm(L2_KEY)
	else:
		press("R" if game.relay_t>0. else "V")

func dispatch(event):
	if event is InputEventKey:
		if event.pressed and not event.echo:use_keyboard()
		return false
	if event is InputEventMouseButton:
		if event.pressed:use_keyboard()
		return false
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
				elif not switched and absf(v)>=FLICK and game.locked and not game.paused and not game.shock.active:
					switched=true
					game.command("next" if v>0. else "previous")
			JOY_AXIS_RIGHT_Y:right.y=v
		return true
	var button:int=event.button_index
	if not event.pressed:
		_release(button)
		return true
	if held.has(button):return true
	held[button]=true
	if button==JOY_BUTTON_START:
		game.menu(not game.paused,not game.paused)
		return true
	if game.paused:
		match button:
			JOY_BUTTON_LEFT_STICK:
				game.beat_audio=not game.beat_audio
				game.hud.queue_redraw()
			JOY_BUTTON_RIGHT_STICK:
				game.enemies_attack=not game.enemies_attack
				game.hud.queue_redraw()
			JOY_BUTTON_DPAD_LEFT:adjust_rumble(-1)
			JOY_BUTTON_DPAD_RIGHT:adjust_rumble(1)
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
	if PARTNER.has(button):
		_arm(button)
		return true
	match button:
		JOY_BUTTON_LEFT_SHOULDER:press("B")
		JOY_BUTTON_LEFT_STICK:game.command("X")
		JOY_BUTTON_RIGHT_STICK:game.command("lock")
		JOY_BUTTON_DPAD_RIGHT:game.command("next")
		JOY_BUTTON_DPAD_LEFT:game.command("previous")
		JOY_BUTTON_DPAD_UP:
			if not game.route and not game.trial and not game.shock.active:game.circuit.enter()
		JOY_BUTTON_DPAD_DOWN:
			if game.shock.active:game.shock.abort()
			elif not game.route:game.reset_round(true)
	return true

func resolve(code:String)->String:
	# A second heavy is an uppercut after the hammer. Keep J as a direct
	# attack on the keyboard and read execution inputs before these links.
	if active and code=="J" and game.move==4:return "B"
	if code=="square":
		if game.dash:return "G"
		match game.move:
			1,5,11,15:return "H"
			2:return "C"
			12:return "B"
		return "G"
	if code=="kick":
		match game.move:
			1,11,15:return "L"
			2,4,5,12:return "N"
			6,7,9,13:return "M"
		return "K"
	return code

# A single unconsumed press may bridge a short recovery or hit-stop. Timing
# bonuses are reserved for real presses inside the displayed sync window.
func press(code:String):
	if game.paused or game.end:return
	if game.shock.active:
		# Read raw face positions, irrespective of the normal strike graph.
		game.shock.handle({"square":"G","kick":"K"}.get(code,code))
		return
	if game.special.kind:return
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
	_haptic_step(dt)
	_advance_buttons(dt)
	if active and not game.shock.active and not game.locked and not game.end:
		var cam_input:=radial(right)
		game.yaw-=cam_input.x*(1.55+1.56*absf(cam_input.x))*dt
		game.pitch=clampf(game.pitch+cam_input.y*1.97*dt,-.14,.53)
	if not pending:return
	remain-=dt
	if remain<=0 or try_action(pending,true):_drop_pending()
