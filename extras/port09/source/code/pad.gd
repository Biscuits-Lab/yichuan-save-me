extends RefCounted
## Route Godot's SDL-mapped controls by their physical DualSense positions.
## Axis events retain analog movement. Triggers have separate on/off thresholds.
const DEAD:=.16
const FLICK:=.68
const FACE_BUTTONS:=[JOY_BUTTON_A,JOY_BUTTON_B,JOY_BUTTON_X,JOY_BUTTON_Y]
var game
var active:=false
var guard_held:=false
var duet_button:=-1
var duet_left:=0.
var duet_target
const PARTNERS:={JOY_BUTTON_X:JOY_BUTTON_A,JOY_BUTTON_A:JOY_BUTTON_X,JOY_BUTTON_Y:JOY_BUTTON_B,JOY_BUTTON_B:JOY_BUTTON_Y}
const DUET_WINDOW:=.15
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
const FACE_COMMANDS:={"square":0,"J":1,"kick":2,"M":3}
var pending:=""
var on_link:=false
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
	left=Vector2.ZERO
	right=Vector2.ZERO
	switched=false

func _clear_duet():
	duet_button=-1
	duet_left=0.
	duet_target=null

func discard():
	_clear_duet()
	lock_on_release=false
	_drop_pending()

func drop_link():
	if on_link:_drop_pending()

func _drop_pending():
	on_link=false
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

func adjust_rumble(step:int,contact_only:=false):
	if not game.paused or not active or step==0:return
	stop_rumble()
	var current:float=game.contact_rumble if contact_only else game.rumble_strength
	var level:=clampi(roundi(current*5.)+signi(step),0,5)
	if contact_only:game.contact_rumble=level*.2
	else:game.rumble_strength=level*.2
	if not OS.get_cmdline_user_args().has("--verify"):game.save_rumble()
	# A bounded preview while paused. Never queue a deferred tail.
	if level>0 and game.rumble_strength>0. and _can_send():
		var gain:float=game.rumble_strength*(game.contact_rumble if contact_only else 1.)
		Input.start_joy_vibration(device,(.15 if contact_only else .43)*gain,.60*gain,.071)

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
	var gain:float=game.contact_rumble
	if gain<=0.:return
	_strike(Vector3(hit.x*gain,hit.y*gain,hit.z),Vector3(after.x*gain,after.y*gain,after.z),weight)

func buzz(weak:float,strong:float,seconds:float):
	if seconds<=0.:return
	var duration:=minf(.14,seconds)
	var attack:=minf(.039,duration*.45)
	# The landing's low thump follows the aerial spike; the final blow is
	# heavier than a normal kick and takes precedence over secondary impacts.
	var weight:=4 if strong>=.93 else (3 if strong>=.8 else 2)
	_strike(Vector3(weak,strong,attack),Vector3(weak*.22,strong*.53,duration-attack),weight)

func _haptic_step(dt:float):
	_age_haptics(dt)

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
	if game.shock.active:return "方向键" if game.shock.beat==game.shock.RELAY else ""
	if game.special.qte:return game.special.key
	return "△+○ / □+×" if game.special.candidate()!=null else ""

# Only delay a single press when there is a valid break target. A tap
# commits on release, never requiring the full two-button grace period.
func _flush_face():
	var first:=duet_button
	_clear_duet()
	if first>=0 and not (game.tech_kind or game.shock.active or game.flight.active or game.slam.active):
		_single(first)

func _face(button:int):
	if duet_button>=0:
		if duet_left>0. and held.has(duet_button) and PARTNERS[button]==duet_button and duet_target==game.special.candidate():
			var kind:int=game.special.THROW if button in [JOY_BUTTON_Y,JOY_BUTTON_B] else game.special.KICK
			_clear_duet()
			game.special_input(kind)
			return
		_flush_face()
	var bot=game.special.candidate()
	if bot==null:
		_single(button)
	else:
		duet_target=bot
		duet_button=button
		duet_left=DUET_WINDOW

func _single(button:int):
	if game.paused or game.end:return
	match button:
		JOY_BUTTON_A:press("kick")
		JOY_BUTTON_B:press("M")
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
	if duet_button==button:_flush_face()
	held.erase(button)
	if button==JOY_BUTTON_RIGHT_STICK and lock_on_release:
		lock_on_release=false
		if not game.paused and not game.end and not game.flight.active and not game.slam.active and not game.shock.active:
			game.command("lock")
	if button==JOY_BUTTON_LEFT_SHOULDER:_release_guard()

func _trigger_motion(event:InputEventJoypadMotion):
	var key:=Vector2i(event.device,event.axis)
	var is_left:=event.axis==JOY_AXIS_TRIGGER_LEFT
	var value:=event.axis_value
	if trigger_locks.has(key):
		if value<=float(trigger_locks[key]):
			trigger_locks.erase(key)
		return
	if value<.46:return
	trigger_locks[key]=.25
	if game.paused or game.end or game.slam.active or game.intro_left>0.:return
	if device!=event.device or not active:
		reset()
		device=event.device
		active=true
	if game.flight.active:
		game.flight.tap()
		return
	if game.special.qte or game.tech_kind or game.shock.active:return
	_clear_duet()
	if game.special.cooldowns[game.special.LIFT if is_left else game.special.DROP]>0.:return
	if is_left:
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
				elif not switched and absf(v)>=FLICK and game.locked and not game.paused and not game.special.qte and not game.shock.active and not game.flight.active and not game.slam.active:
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
	if game.intro_left>0.:return true
	if game.special.qte:
		game.special.receive(button)
		return true
	if game.slam.active:return true
	if game.flight.active:
		game.flight.tap()
		return true
	if game.tech_kind:return true
	if game.shock.active:
		if game.shock.beat!=game.shock.RELAY:return true
		const ARROWS:={JOY_BUTTON_DPAD_LEFT:"left",JOY_BUTTON_DPAD_RIGHT:"right",JOY_BUTTON_DPAD_UP:"up",JOY_BUTTON_DPAD_DOWN:"down"}
		if ARROWS.has(button):
			game.shock.handle(ARROWS[button])
			return true
		# The hand-off is an option, never a pause in the fight.
		game.shock.finish()
	if button in [JOY_BUTTON_LEFT_STICK,JOY_BUTTON_RIGHT_STICK]:
		if held.has(JOY_BUTTON_LEFT_STICK) and held.has(JOY_BUTTON_RIGHT_STICK):
			lock_on_release=false
			game.start_burst()
		elif button==JOY_BUTTON_RIGHT_STICK:
			lock_on_release=true
		return true
	if button in FACE_BUTTONS:
		_face(button)
		return true
	_clear_duet()
	if button==JOY_BUTTON_LEFT_SHOULDER:
		_hold_guard()
		return true
	match button:
		JOY_BUTTON_RIGHT_SHOULDER:press("shift")
		JOY_BUTTON_TOUCHPAD,JOY_BUTTON_BACK:press("jump")
		JOY_BUTTON_DPAD_RIGHT:
			if not game.shock.active:press("V")
		JOY_BUTTON_DPAD_LEFT:game.command("previous")
		JOY_BUTTON_DPAD_UP:
			if not game.route and not game.trial and not game.shock.active:game.circuit.enter()
		JOY_BUTTON_DPAD_DOWN:
			if not game.route:game.reset_round(true)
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
			2,4,5,12:return "N"
			6,7,9:return "K"
		return "K"
	return code

# A single input can bridge recovery or hit stop.
func press(code:String):
	if game.paused or game.end or game.shock.active or game.tech_kind or game.special.qte:return
	if game.queued and code not in ["shift","jump","R"]:
		# Keep exactly one future face input through a long heavy recovery.
		# Resolve its type in the NEXT stance, never against the old clip.
		on_link=FACE_COMMANDS.has(code) and game.move!=0 and not game.air_form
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
	if raw=="B" and game.special.cooldowns[game.special.LIFT]>0.:return true
	var key:=resolve(raw)
	if game.shock.active and game.shock.handle(key):return true
	# Avoid spending an early tap for an execution / relay after the source move ends.
	if retry and (game.shock.active or game.end or game.relay_t>0.):return true
	if retry and game.queued and raw not in ["jump","shift"]:return false
	if game.stun>0:return false
	if game.dash and not game.perfect_dodge:return false
	if FACE_COMMANDS.has(raw) and game.queue_face(FACE_COMMANDS[raw]):return true
	var before:=[game.move,game.queued,game.dash,game.jumps,game.relay_queued,game.counter]
	if key in ["shift","jump","C","R"]:
		if key=="C" and (retry or (raw=="square" and game.frame<11)):
			if game.move!=2:return true
			if game.frame<5:return false
			if game.frame>=11 and not game.confirmed:return true
			if game.target and game.target.down:return true
			game.queued=3
			return true
		game.command(key)
	else:
		game.direct(key)
	return before!=[game.move,game.queued,game.dash,game.jumps,game.relay_queued,game.counter]

func advance(dt:float):
	if duet_button>=0:
		duet_left=maxf(0.,duet_left-dt)
		if duet_left<=0.:_flush_face()
	_haptic_step(dt)
	if game.special.qte:return
	if active and not game.flight.active and not game.slam.active and not game.shock.active and not game.locked and not game.end:
		var cam_input:=radial(right)
		game.yaw-=cam_input.x*(1.55+1.56*absf(cam_input.x))*dt
		game.pitch=clampf(game.pitch+cam_input.y*1.97*dt,-.14,.53)
	if not pending:return
	if on_link:
		if game.queued and game.move:return
		if not game.move or game.frame!=0 or game.dash or game.stun>0.:
			_drop_pending()
			return
		on_link=false
	remain-=dt
	if remain<=0 or try_action(pending,true):_drop_pending()
