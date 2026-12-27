extends RefCounted
## Route Godot's SDL-mapped controls by their physical DualSense positions.
## Axis events retain analog movement. Triggers have separate on/off thresholds.
const DEAD:=.16
const FLICK:=.68
var game
var active:=false
var modified:=false
var sprint:=false
var device:=-1
var left:=Vector2.ZERO
var right:=Vector2.ZERO
var switched:=false
var trigger:=false
var real_session:=false
var held:={}
var pending:=""
var remain:=0.
var pulse:=0.

func setup(context):
	game=context
	real_session=not game.testing
	if not real_session:return
	Input.joy_connection_changed.connect(connection)
	var pads:=Input.get_connected_joypads()
	if not pads.is_empty():connection(pads[0],true)

func shutdown():
	if Input.joy_connection_changed.is_connected(connection):
		Input.joy_connection_changed.disconnect(connection)
	reset()

func connection(id:int,connected:bool):
	if connected:
		if device<0:
			device=id
			active=true
		return
	if device!=id:return
	var pause_loss:bool=active and not game.end
	reset()
	device=-1
	active=false
	if pause_loss:game.menu(true,true)

func reset():
	discard()
	if real_session and device>=0 and Input.get_connected_joypads().has(device):
		Input.stop_joy_vibration(device)
	held.clear()
	left=Vector2.ZERO
	right=Vector2.ZERO
	trigger=false
	sprint=false
	modified=false
	switched=false
	pulse=0.

func discard():
	pending=""
	remain=0.

func buzz(weak:float,strong:float,seconds:float):
	if not real_session or not active or device<0 or game.rumble_strength<=0:return
	if pulse>.035 and strong<.54:return
	pulse=seconds
	Input.start_joy_vibration(device,weak*game.rumble_strength,strong*game.rumble_strength,seconds)

func radial(v:Vector2)->Vector2:
	var a:=minf(v.length(),1.)
	if a<=DEAD:return Vector2.ZERO
	var k:float=(a-DEAD)/(1.-DEAD)
	return v.normalized()*k

func move_axis()->Vector2:
	return radial(left) if active else Vector2.ZERO

func prompt()->String:
	match game.hint_key():
		"G","H","C":return "□"
		"K","L","N","M":return "△"
		"J":return "R1"
		"B":return "L1"
		"V","R":return "R2"
	return game.hint_key()

func use_keyboard():
	if active:
		reset()
		active=false

func dispatch(event):
	if event is InputEventKey:
		if event.pressed and not event.echo:use_keyboard()
		return false
	if event is InputEventMouseButton:
		if event.pressed:use_keyboard()
		return false
	if not (event is InputEventJoypadMotion or event is InputEventJoypadButton):return false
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
				elif not switched and absf(v)>=FLICK and game.locked and not game.paused:
					switched=true
					game.command("next" if v>0. else "previous")
			JOY_AXIS_RIGHT_Y:right.y=v
			JOY_AXIS_TRIGGER_LEFT:
				if v>.46:modified=true
				elif v<.25:modified=false
			JOY_AXIS_TRIGGER_RIGHT:
				if v>.46 and not trigger:
					trigger=true
					if not game.paused and not game.end:press("R" if game.relay_t>0. else "V")
				elif v<.25:trigger=false
		return true
	var button:int=event.button_index
	if not event.pressed:
		held.erase(button)
		if button==JOY_BUTTON_B:sprint=false
		return true
	if held.has(button):return true
	held[button]=true
	if button==JOY_BUTTON_START:
		game.menu(not game.paused,not game.paused)
		return true
	if game.paused:
		match button:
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
	# Keep the displayed QTE valid even when L2 is still held.
	if game.cue and modified:
		var glyph:String={JOY_BUTTON_X:"□",JOY_BUTTON_Y:"△",JOY_BUTTON_LEFT_SHOULDER:"L1",JOY_BUTTON_RIGHT_SHOULDER:"R1"}.get(button,"")
		if glyph!="" and glyph==prompt():
			press(game.hint_key())
			return true
	match button:
		JOY_BUTTON_A:press("jump")
		JOY_BUTTON_B:
			sprint=true
			press("shift")
		JOY_BUTTON_X:
			press("H" if modified and not game.pair and not game.dash and game.floor_time>0 else "square")
		JOY_BUTTON_Y:
			press("N" if modified and not game.pair and game.floor_time>0 else "triangle")
		JOY_BUTTON_LEFT_SHOULDER:press("L" if modified and game.floor_time>0 else "B")
		JOY_BUTTON_RIGHT_SHOULDER:press("M" if modified else "J")
		JOY_BUTTON_LEFT_STICK:game.command("X")
		JOY_BUTTON_RIGHT_STICK:game.command("lock")
		JOY_BUTTON_DPAD_RIGHT:game.command("next")
		JOY_BUTTON_DPAD_LEFT:game.command("previous")
		JOY_BUTTON_DPAD_UP:
			if not game.route and not game.trial and not game.pair:game.circuit.enter()
		JOY_BUTTON_DPAD_DOWN:
			if not game.route and not game.pair:game.reset_round(true)
	return true

func resolve(code:String)->String:
	if code=="square":
		if game.pair or game.dash:return "G"
		match game.move:
			1,5,11,15:return "H"
			2:return "C"
			12,13,14:return "J"
		return "G"
	if code=="triangle":
		if game.pair:return "K"
		match game.move:
			1,11,15:return "L"
			2,4,5,12:return "N"
			6,7,9,13:return "M"
		return "K"
	return code

# A single unconsumed press may bridge a short recovery or hit-stop. Timing
# bonuses are reserved for real presses inside the displayed sync window.
func press(code:String):
	if game.intro_left>0.:return
	if game.paused or game.end:return
	if game.queued and code not in ["shift","jump","R"]:
		pending=code
		remain=.155
		return
	discard()
	if try_action(code,false):return
	if code=="R" or game.pair or (game.dash and code not in ["square","G","jump"]):return
	if game.move or game.stun>0. or game.dash or (code=="V" and game.rush_cd>0):
		pending=code
		remain=.155 if code!="shift" else .115

func try_action(raw:String,retry:bool)->bool:
	var key:=resolve(raw)
	# Avoid spending an early tap for an execution / relay after the source move ends.
	if retry and (game.pair or game.end or game.relay_t>0.):return true
	if retry and game.queued and raw not in ["jump","shift"]:return false
	if game.stun>0:return false
	if game.dash and not game.perfect_dodge:return false
	var before:=[game.move,game.queued,game.dash,game.jumps,game.tally,game.relay_queued,game.counter]
	if key in ["shift","jump","C","R"]:
		if key=="C" and (retry or (raw=="square" and game.frame<11 and game.cue!="RUSH")):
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
	pulse=maxf(0,pulse-dt)
	if active and not game.pair and not game.locked and not game.end:
		var cam_input:=radial(right)
		game.yaw-=cam_input.x*(1.55+1.56*absf(cam_input.x))*dt
		game.pitch=clampf(game.pitch+cam_input.y*1.97*dt,-.14,.53)
	if not pending:return
	remain-=dt
	if remain<=0 or try_action(pending,true):discard()
