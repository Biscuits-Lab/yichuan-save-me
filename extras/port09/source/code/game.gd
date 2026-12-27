extends Node3D

const Moves=preload("res://code/moves.gd")
const Circuit=preload("res://code/circuit.gd")
const Surge=preload("res://code/surge_fx.gd")
var circuit=Circuit.new()
var fx=Surge.new()
const InkPanel=preload("res://code/ink_panel.gd")
var panels=InkPanel.new()
const Reaction=preload("res://code/reaction_strip.gd")
const DualPad=preload("res://code/pad.gd")
var reactions=Reaction.new()
var pad=DualPad.new()
@export_group("手柄")
@export_range(0.,1.,.05) var rumble_strength:=.80
@onready var post:ShaderMaterial=$Post/Print.material
@export_group("漫画镜头")
@export_range(0.0,1.0,0.01) var print_strength:=0.90
@export var show_panels:=true
@export var show_reactions:=true
@export_group("")
var flash:=0.0
var contact_world:=Vector3.ZERO
var ability:=false
var queued_ability:=false
var impulse_recoil:=0.0
var route:=0
var wave:=0
var elite
const INTRO_DURATION:=1.6
var intro_left:=0.
var energy:=0.0
var burst_time:=0.0
var win_beat:=0.0
var last_drop
var run_score:=0
var run_best:=0
var run_time:=0.0
var high_score:=0
var grade:=""
var new_record:=false
const PearBoss=preload("res://code/pear_boss.gd")
const Foe=preload("res://code/foe.gd")
const Pear=preload("res://code/pear_moves.gd")
const ACTIONS={"W":KEY_W,"A":KEY_A,"S":KEY_S,"D":KEY_D,"shift":KEY_SHIFT,"jump":KEY_SPACE,"lock":KEY_Q,
	"switch":KEY_TAB,"C":KEY_C,"R":KEY_R,"trial":KEY_T,
	"X":KEY_X,"enter":KEY_ENTER,"keypad":KEY_KP_ENTER,"restart":KEY_F5,"print":KEY_F4,"stage":KEY_F2,"help":KEY_F1,"pause":KEY_ESCAPE}
const STRIKES={"G":KEY_G,"H":KEY_H,"J":KEY_J,"K":KEY_K,"L":KEY_L,
	"V":KEY_V,"B":KEY_B,"N":KEY_N,"M":KEY_M}
const MOUSE={"P":MOUSE_BUTTON_LEFT,"K":MOUSE_BUTTON_RIGHT,"middle":MOUSE_BUTTON_MIDDLE,
	"next":MOUSE_BUTTON_WHEEL_UP,"previous":MOUSE_BUTTON_WHEEL_DOWN}
@onready var player:CharacterBody3D=$ST
@onready var cam:Camera3D=$Camera
@onready var sfx=$SFX
@onready var hud=$Overlay/HUD
@export var enemy_scene:PackedScene
@export var boss_scene:PackedScene

@export_group("战斗手感")
## 按各招式的原始时长等比调整命中停顿。不会改变伤害与音量。
@export_range(0.5,1.5,0.05) var hit_stop_scale:float=1.0
## 调整命中时的镜头位移、侧倾和视野变化。设为零仍保留跟随与处决特写。
@export_range(0.0,1.5,0.05) var camera_impact_scale:float=1.0
## 命中后按空格取消当前攻击的有效时间，包含命中停顿。
@export_range(0.1,0.5,0.005,"suffix:s") var jump_cancel_window:float=0.325
## 锁定冲膝的冷却时间，左上角进度条同步变化。
@export_range(0.2,2.0,0.01,"suffix:s") var rush_cooldown:float=0.82
@export_group("")

@onready var hero=$ST/Hero
@onready var stage=$PortNine
var foes:Array=[]
var locked
var target
var redirect
var pair
var trial:=false
var time_left:=45.0
var best:=0
var kills:=0
var end:=0
var life:=100.0
var life_lag:=100.0
var chain:=0
var points:=0.0
var chain_t:=0.0
var contacts:=0
var clock:=0.0
var attack_gate:=0.0
var tally:=0
var history:Array=[]
var anim:=""
var move:=0
var frame:=0
var queued:=0
var confirmed:=false
var stun:=0.0
var stop:=0.0
var rush_cd:=0.0
var step_start:=Vector3.ZERO
var step_dir:=Vector3.FORWARD
var step_dist:=0.0
var step_end:=1
var dash:=0
var dash_cd:=0.0
var dash_dir:=Vector3.ZERO
var counter:=false
var perfect_dodge:=false
var jumps:=0
var air_used:=false
var air_dodge:=false
var jump_t:=0.0
var cancelled:=false
var relay:=0
var relay_t:=0.0
var relay_queued:=false
var relay_ready:=0.0
var cue:=""
var cue_key:=""
var cue_age:=0.0
var cue_span:=0.0
var verdict:=""
var verdict_t:=0.0
var pair_score:=0
var pair_frame:=0
var focus:=0.0
var flank:=0.0
var yaw:=0.0
var pitch:=.17
var impulse:=0.0
var impact_side:=1.0
var walk_sound:=0.0
var sparks:Array=[]
var paused:=false
var help:=false
var forced_input:=Vector2.ZERO
var testing:=false
var shot:=0.0
var camera_cut:=false
var floor_time:=0.0

func _ready():
	for k in ACTIONS:
		var ev:=InputEventKey.new()
		if k in ["W","A","S","D"]:ev.physical_keycode=ACTIONS[k]
		else:ev.keycode=ACTIONS[k]
		bind_key(k,ev)
	for k in STRIKES:
		var strike_ev:=InputEventKey.new()
		strike_ev.physical_keycode=STRIKES[k]
		bind_key("attack_"+k,strike_ev)
	for k in MOUSE:
		var ev:=InputEventMouseButton.new()
		ev.button_index=MOUSE[k]
		bind_key(k,ev)
	testing=OS.get_cmdline_user_args().has("--verify")
	process_mode=Node.PROCESS_MODE_ALWAYS
	$ST.process_mode=Node.PROCESS_MODE_PAUSABLE
	$SFX.process_mode=Node.PROCESS_MODE_PAUSABLE
	hud.game=self
	$Overlay.add_child(panels)
	$Overlay.move_child(panels,0)
	panels.setup(self)
	$Overlay.add_child(reactions)
	$Overlay.move_child(reactions,0)
	reactions.setup(self)
	pad.setup(self)
	post.set_shader_parameter("grade",print_strength)
	fx.process_mode=Node.PROCESS_MODE_PAUSABLE
	add_child(fx)
	fx.setup(self)
	circuit.setup(self)
	stage.process_mode=Node.PROCESS_MODE_PAUSABLE
	var mode:=str(get_tree().get_meta("selected_mode","practice"))
	if get_tree().has_meta("selected_mode"):get_tree().remove_meta("selected_mode")
	route=int(mode=="arcade")
	if get_tree().has_meta("menu_pad"):
		pad.active=get_tree().get_meta("menu_pad")
		get_tree().remove_meta("menu_pad")
	reset_round(mode=="timed")
	if not testing and not OS.has_feature("web"):Input.mouse_mode=Input.MOUSE_MODE_CAPTURED

func _exit_tree():
	pad.shutdown()

func bind_key(k:String,event:InputEvent):
	# Accept both desktop and virtual keyboards (Godot 4.7 routes these
	# to different device IDs even when the physical key is the same).
	event.device=-1
	var id="st_"+k
	if not InputMap.has_action(id):
		InputMap.add_action(id)
		InputMap.action_add_event(id,event)

func reset_round(challenge:bool):
	sfx.clear_mix()
	walk_sound=0.
	intro_left=0.
	if paused:menu(false)
	if challenge:route=0
	win_beat=0
	panels.clear()
	reactions.clear()
	pad.reset()
	flash=0
	impulse_recoil=0
	queued_ability=false
	ability=false
	last_drop=null
	circuit.restart()
	for f in foes:
		remove_child(f)
		f.queue_free()
	foes.clear()
	hero.set_frozen(false)
	locked=null
	target=null
	redirect=null
	pair=null
	trial=challenge
	life=100.0
	life_lag=100.0
	end=0
	tally=0
	kills=0
	contacts=0
	best=0
	chain=0
	points=0
	chain_t=0
	history.clear()
	clock=0
	attack_gate=0
	move=0
	frame=0
	dash=0
	confirmed=false
	queued=0
	rush_cd=0
	dash_cd=0
	relay=0
	relay_t=0
	relay_ready=0
	relay_queued=false
	counter=false
	perfect_dodge=false
	cancelled=false
	air_dodge=false
	jumps=0
	jump_t=0
	air_used=false
	pair_frame=0
	pair_score=0
	time_left=45
	verdict_t=0
	cue=""
	stun=0
	stop=0
	sparks.clear()
	yaw=0
	pitch=.16
	impulse=0
	shot=0
	flank=0
	focus=0
	floor_time=.11
	player.global_position=stage.player_spawn+Vector3.UP*.02
	player.rotation=Vector3.ZERO
	player.velocity=Vector3.ZERO
	circuit.spawn_wave()
	pose("Guard",0.0,1.0,true)
	camera_step(1.0,true)

func spawn_enemy(at:Vector3,boss:bool):
	var bot=PearBoss.new() if boss else Foe.new()
	bot.process_mode=Node.PROCESS_MODE_PAUSABLE
	add_child(bot)
	bot.setup(self,boss_scene if boss else enemy_scene,at,foes.size())
	if boss:
		elite=bot
		bot.promote()
	foes.append(bot)
	reactions.watch(bot)

func pose(key:String,blend:=.05,speed:=1.0,replay:=false):
	if anim!=key or replay:
		anim=key
		hero.play_move(key,blend,speed)

func menu(enabled:bool,show_help:=false):
	if enabled:pad.reset()
	paused=enabled
	help=show_help
	get_tree().paused=enabled
	if pad.real_session:
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if enabled else Input.MOUSE_MODE_CAPTURED
	hud.queue_redraw()

func _notification(what):
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not testing:
		menu(true)

func _input(event):
	if not is_node_ready() or testing:return
	if OS.has_feature("web") and not paused and event is InputEventMouseButton and event.pressed and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	if (paused or end) and event.is_pressed() and not event.is_echo():
		if (event is InputEventKey and event.keycode==KEY_BACKSPACE) or (event is InputEventJoypadButton and event.button_index==JOY_BUTTON_DPAD_UP):
			get_viewport().set_input_as_handled()
			get_tree().paused=false
			get_tree().change_scene_to_file("res://Start.tscn")
			return
	if pad.dispatch(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if not paused and locked==null and not pair:
			yaw-=event.relative.x*.0026
			pitch=clampf(pitch+event.relative.y*.002,-.14,.53)
		return
	if event is InputEventKey and event.echo:return
	if event.is_action_pressed("st_pause"):
		menu(not paused)
		return
	if event.is_action_pressed("st_help"):
		menu(not help,not help)
		return
	if event.is_action_pressed("st_print"):
		$Post.visible=not $Post.visible
		return
	if event.is_action_pressed("st_stage"):
		route=0
		reset_round(false)
		return
	if event.is_action_pressed("st_enter") or event.is_action_pressed("st_keypad"):
		if not paused and not pair:circuit.enter()
		return
	if event.is_action_pressed("st_restart"):
		reset_round(trial)
		return
	if event.is_action_pressed("st_trial") and not route:
		reset_round(true)
		return
	if paused:
		if event.is_action_pressed("st_P"):menu(false)
		return
	if event is InputEventKey:
		for key in STRIKES:
			if event.is_action_pressed("st_attack_"+key):
				pad.press(key)
				return
	for key in ["X","P","K","lock","middle","next","previous","switch","C","R","shift","jump"]:
		if event.is_action_pressed("st_"+key):
			get_viewport().set_input_as_handled()
			if key in ["shift","jump","C","R"]:pad.press(key)
			else:command(key)
			break

func flat(v:Vector3)->Vector3:
	return Vector3(v.x,0,v.z)

func gap(e)->float:
	return flat(e.global_position-player.global_position).length()

func can_see(e)->bool:
	var query=PhysicsRayQueryParameters3D.create(player.global_position+Vector3.UP*1.10,e.aim(1.15),1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func forward()->Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP,yaw)

func direction()->Vector3:
	var axis:Vector2=forced_input if testing else Input.get_vector("st_A","st_D","st_W","st_S")
	if pad.active:axis=pad.move_axis()
	return Vector3(axis.x,0,axis.y).rotated(Vector3.UP,yaw)

func pick(radius:float=30.5,frontal:=false,air_only:=false):
	var found
	var cost:=100000.0
	var look:Vector3=forward()
	if frontal and direction().length()>.25:look=direction().normalized()
	for e in foes:
		if e.down or gap(e)>radius or (air_only and e.air<=0):continue
		var facing=look.dot(flat(e.position-player.position).normalized())
		if frontal and facing<.4:continue
		var w:float=gap(e)+(1.0-facing)*(1.65 if frontal else 5.0)
		if w<cost and can_see(e):
			found=e
			cost=w
	return found

func switch_target(inc:int):
	var candidates=foes.filter(func(e):return not e.down and gap(e)<30.5 and can_see(e))
	if candidates.is_empty():
		locked=null
	elif not candidates.has(locked):
		locked=pick()
	else:
		# World azimuth stays stable while the camera is tracking the new lock.
		candidates.sort_custom(func(a,b):return target_bearing(a)<target_bearing(b))
		locked=candidates[posmod(candidates.find(locked)+inc,candidates.size())]
	if move:redirect=locked if locked!=target else null

func target_bearing(e)->float:
	var v:Vector3=e.position-player.position
	return atan2(v.x,-v.z)

func face(at:Vector3):
	var diff=flat(at-player.position)
	if diff.length_squared()>.0001: player.rotation.y=atan2(-diff.x,-diff.z)

func window(key:String,tag:String,span:float):
	cue=tag
	cue_key=key
	cue_span=span
	cue_age=0.0
	verdict_t=0

func answer(key:String)->bool:
	if not cue or cue_key!=key or cue_age>=cue_span:return false
	var clean:=cue_age/cue_span>=.3 and cue_age/cue_span<=.82
	cue=""
	tally+=1
	circuit.earn(9.0 if clean else 4.0,180 if clean else 75)
	if clean:life=minf(100,life+3)
	points=minf(100,points+(18 if clean else 8))
	verdict="PERFECT" if clean else "SYNC"
	verdict_t=.31
	sfx.cue("perfect" if clean else "sync",.44 if clean else .29)
	return true

func rush_available()->bool:
	return not end and life>0 and locked!=null and not locked.down and not move and not dash and not stun and floor_time>0 and rush_cd<=0 and gap(locked)<=8.75 and absf(locked.position.y-player.position.y)<1.03 and can_see(locked)

func hint_key()->String:
	match cue:
		"BODY  1/2","COUNTER":return "G"
		"CRUSH  2/2":return "K"
		"HIGH KICK":return "L"
		"DRIVE":return "N"
		"CYCLONE":return "M"
		"CROSS":return "H"
		"BREAK":return "N"
		"SPIKE":return "M"
		"CRATER":return "J"
		"CHASE":return "B"
		"AIR RUSH":return "G"
	return cue_key

# Dedicated keys always start the named attack. Mouse inputs retain the two
# context-sensitive strings, so both schemes share the same hit confirms.
const OPEN={"G":1,"H":2,"J":4,"K":11,"L":12,"B":6,"N":13,"M":14}
const FOLLOW={
	1:[2,11,12,6,4], 2:[13,4,6,12], 11:[2,12,6,13],
	12:[4,13,6,14], 13:[14,4], 15:[2,12,4,13], 5:[2,13,6],
	4:[6,13], 14:[4], 6:[9,7,8], 9:[7,8], 7:[8]
}
func direct(key:String):
	if intro_left>0.:return
	if paused or end or life<=0 or stun>0:return
	if pair or dash:
		if key in ["G","K"]:command("P" if key=="G" else "K")
		return
	if key=="V":
		if not locked and not move and floor_time>0 and rush_cd<=0:
			locked=pick(8.75,true)
		command("V")
		return
	if not OPEN.has(key):return
	var id:int=OPEN[key]
	if move in [6,7,9] or (not move and floor_time<=0):
		if key=="B":id=9
		elif key=="G":id=7
		elif key in ["M","K"]:id=8
		else:return
	if move:
		if queued or not FOLLOW.has(move) or not FOLLOW[move].has(id):return
		var beat:int=Moves.TABLE[move][2]
		if frame<maxi(3,beat-7) or (frame>=beat and not confirmed):return
		if target and target.down:return
		if cue and key==hint_key():
			var tag:=cue
			if answer(cue_key) and tag in ["SPIKE","BREAK","CRATER","CYCLONE","CHASE","AIR RUSH"]:
				queued_ability=true
		cue=""
		queued=id
		return
	if id==9:
		var lifted=pick(9,false,true)
		if lifted:strike(9,lifted)
	elif id!=7 or not air_used:
		strike(id)

func command(key:String):
	if intro_left>0.:return
	if end or life<=0 or paused:return
	if pair!=null:
		if cue in ["BODY  1/2","CRUSH  2/2"] and answer(key):pair_score+=1
		return
	if key in ["lock","middle"]:
		locked=pick() if not locked else null
		if move:redirect=locked if locked!=target else null
		return
	if key in ["next","previous","switch"]:
		switch_target(-1 if key=="previous" else 1)
		return
	if stun>0:return
	if key=="X":
		circuit.activate()
		return
	if key=="R" and relay_t>0 and not dash:
		answer(key)
		relay_queued=true
		return
	if key=="V":
		if rush_available():
			rush_cd=rush_cooldown*(.45 if burst_time>0 else 1.0)
			strike(15,locked)
		return
	if key=="shift":
		if dash_cd<=0 and not dash and (not move or frame>=Moves.TABLE[move][4]) and (floor_time>0 or not air_dodge):
			cancel_attack()
			dash=1
			dash_cd=.5
			perfect_dodge=false
			counter=false
			air_dodge=floor_time<=0
			if locked:face(locked.position)
			dash_dir=direction().normalized()
			var nose:Vector3=-player.basis.z
			if dash_dir.length_squared()<.1:dash_dir=-nose
			var angle=dash_dir.dot(nose)
			var key_anim="DF" if angle>.70 else ("DB" if angle<-.70 else ("DR" if dash_dir.dot(player.basis.x)>0 else "DL"))
			pose(key_anim,.052,1,true)
			if not air_dodge:fx.scuff(player.position,dash_dir,.82)
			sfx.cue("evade",.64)
		return
	if dash:
		if key=="P" and perfect_dodge and dash<=19:
			answer(key)
			counter=true
		return
	if key=="jump":
		if move:
			if jump_t>0 and not cancelled:
				cancel_attack()
				cancelled=true
				air_used=false
				jumps=2
				player.velocity.y=5.25
				floor_time=0
				pose("Jump",.045,1.18,true)
				sfx.cue("step",.4)
		elif floor_time>0 or jumps<2:
			jumps+=1
			floor_time=0
			player.velocity.y=7.65 if jumps==1 else 6.85
			pose("Jump",.09,1,true)
			sfx.cue("step",.45)
		return
	if move:
		if queued:return
		if key=="C" and ((move==13 and cue=="CYCLONE") or (move==2 and cue=="RUSH")):
			if answer(key):
				queued=14 if move==13 else 3
				queued_ability=move==13
			return
		if not Moves.LINKS.has(move) or not Moves.LINKS[move].has(key):return
		if frame<maxi(3,int(Moves.TABLE[move][2])-5):return
		if frame>=Moves.TABLE[move][2] and not confirmed:return
		if key=="F" and not confirmed:return
		if target!=null and target.down:return
		if move==7 and frame<8:return
		if answer(key) and key=="F":queued_ability=true
		cue=""
		queued=Moves.LINKS[move][key]
		return
	if floor_time<=0:
		if key=="F":
			var lifted=pick(9,false,true)
			if lifted:strike(9,lifted)
		elif key=="P" and not air_used:strike(7)
		elif key=="K":strike(8)
	elif key in ["P","K","F"]:
		strike({"P":1,"K":11,"F":6}[key])
func cancel_attack():
	queued_ability=false
	ability=false
	hero.set_frozen(false)
	if pair:
		pair.bound=false
		pair=null
	move=0
	queued=0
	frame=0
	stop=0
	cue=""
	jump_t=0
	target=null
	redirect=null
	confirmed=false
	player.velocity.x=0
	player.velocity.z=0

func strike(id:int,chosen=null,special:=false):
	var prev:=move
	var old=target
	cancel_attack()
	move=id
	ability=special
	if special or id==5:
		match id:
			13:panels.cut("破","BREAK",2)
			14:panels.cut("旋","CYCLONE",1)
			8:panels.cut("坠","SPIKE",2)
			4:panels.cut("碎","CRATER",2)
			5:panels.cut("返","COUNTER",1)
			9:panels.cut("追","PURSUIT",1)
	var info=Moves.TABLE[move]
	if chosen!=null:target=chosen
	elif prev and old and not old.down:target=old
	elif locked and not locked.down and can_see(locked):target=locked
	else:target=pick(3.85 if move in [4,5] else 2.89,true)
	if id in [9,10,15] and target:locked=target
	if id!=10:
		relay_t=0
		relay=0
		relay_queued=false
	if target:face(target.position)
	elif direction().length_squared()>.1:face(player.position+direction())
	step_start=player.position
	step_dir=-player.basis.z
	step_dist=0
	var stand=1.24 if move>=11 else (1.06 if move==1 else 1.09)
	if move in [9,10,15]:stand=.98 if move==15 else 1.10
	var reach:=3.85 if move in [4,5] else 2.89
	if move in [9,10,15]:reach=9
	step_end=maxi(3,info[2]-1)
	if move==4:step_end=25
	if target and gap(target)<=reach and not move in [7,8] and can_see(target):
		var step=gap(target)-stand
		if step>(.22 if prev>0 else .03):step_dist=step
	var clip:String=Moves.clip(prev,id)
	var natural:=Moves.BRIDGES.has("%d:%d"%[prev,id]) or (prev==1 and id==2) or (prev==11 and id==12) or (prev==12 and id==13) or (prev==13 and id==14)
	pose(clip,.04 if natural else (.09 if id in [2,4,12,13,14] else .055),1.0,true)
	history.append(clip)
	if history.size()>64:history.pop_front()
	if id==15:sfx.cue("knee",.36)
	if id in [9,10]:sfx.cue("evade",.38,.91)
	if id==7:
		air_used=true
		player.velocity.y=1.28 if cancelled else 2.4
	if id==8:player.velocity.y=.56

func attack_step(dt:float):
	frame+=1
	var data=Moves.TABLE[move]
	if frame==data[9]:
		if move>=11 or move==8:sfx.cue("whirl",.25)
		elif move in [4,5,10]:sfx.cue("throw",.39)
		elif move in [6,9]:sfx.cue("up",.33)
		else:sfx.cue("whip",.39,.83 if move==2 else 1.0)
	if move==4 and frame==5:sfx.cue("prime",.46)
	if move in [4,6,10,13,14,15] and frame==data[9] and player.is_on_floor():
		fx.scuff(player.position,step_dir,1.0 if move in [4,14,15] else .67)
	if move==8:
		var spike_target=target and target.air>.05 and not target.down and gap(target)<2.1
		if frame<data[2] and spike_target:
			var arc:float=0.38*sin(PI*float(frame)/float(data[2]))
			var height:float=target.position.y+target.air+.14+arc
			player.velocity.y=clampf((height-player.position.y)*16.0,-7.6,7.6)
		elif frame==data[2] or (not spike_target and frame>=5 and frame<data[2]):
			player.velocity.y=-13.4
	if move==9 and target and not target.down and frame<=step_end:
		player.velocity.y=clampf((target.position.y+target.air-.18-player.position.y)/maxf(dt,(step_end-frame+1)*dt),-7,11.5)
	if frame<=step_end and step_dist>0:
		var begin:=13 if move==4 else (3 if move in [9,10,15] else 0)
		# Finish the weight transfer before the impact frame. At long range the knee
		# closes distance throughout its approach, never on the first frame of contact.
		var settle:=0 if move in [9,10,15] or step_dist>.97 else (3 if move in [4,12,13,14] else 1)
		var t:=smoothstep(float(begin),float(step_end-settle),float(frame))
		var pos_delta:float=step_dist*t-(player.position-step_start).dot(step_dir)
		var cap:=47.7 if move in [9,10,15] else (23.6 if move in [1,4] else 13.3)
		var step:=step_dir*clampf(pos_delta/dt,0,cap)
		player.velocity.x=step.x
		player.velocity.z=step.z
	else:
		player.velocity.x=0
		player.velocity.z=0
	if frame==data[2]:
		impact(data[3],data[7],data[8],data[6],data[10],false)
	if move==3 and frame==20 and not pair:impact(1.25,"hook","Hook",.065,1.47,true)
	if move==7 and frame==16:impact(.8,"air2","AirReverse",.054,1.2,true)
	if move==14:
		if frame==22:sfx.cue("whirl",.30,.86)
		if frame==26:impact(1.75,"finish","Return",.124,1.36,true)
	if pair:return
	if queued and frame>=data[4]:
		if confirmed and target and not target.down and (queued!=9 or target.air>0):
			var follow=target
			if redirect and not redirect.down and gap(redirect)<2.75 and can_see(redirect) and queued not in [7,8,9]:
				follow=redirect
			strike(queued,follow,queued_ability)
			return
		queued=0
	if frame>=data[1]:
		var keep=cue=="RELAY"
		cancel_attack()
		if keep and relay_t>0:
			window("R","RELAY",relay_t)

func impact(power:float,sound:String,reaction:String,pause:float,height:float,second:bool):
	var fwd=-player.basis.z
	var radius:float=Moves.TABLE[move][5]
	var victims=[]
	var range_cos=.12 if move==14 else (.64 if move in [1,4] else .42)
	for e in foes:
		if e.down or gap(e)>radius:continue
		if move in [9,10,15] and e!=target:continue
		if absf(player.position.y-e.position.y-e.air)>(2.15 if move in [7,8,9,10] else 1.35):continue
		if gap(e)>.2 and fwd.dot(flat(e.position-player.position).normalized())<range_cos:continue
		if can_see(e):
			if e==target:victims.push_front(e)
			else:victims.append(e)
	if victims.is_empty():
		if not second:queued=0
		return
	target=victims.front()
	confirmed=true
	contacts+=1
	chain+=1
	best=maxi(best,chain)
	chain_t=2.2
	circuit.hit()
	points=minf(points+(17 if move<5 else 26),100)
	stop=pause*hit_stop_scale+(.016 if ability else .0)
	if hero.has_method("seek_frame"):hero.seek_frame(float(frame))
	hero.set_frozen(true)
	impulse=clampf(.45+pause*6,.62,1.23)
	impact_side=-1 if move in [2,12] or second else 1
	contact_world=target.aim(height)-fwd*(.46 if target.champion else .25)
	flash=1.0 if ability or pause>=.09 else (.63 if move in [6,8,15] else .22)
	impulse_recoil=impulse
	sfx.cue(sound,.92 if pause>=.09 else .81,1.12 if move==15 or (move==14 and not second) else 1.)
	var weight:=1. if pause>=.09 or move==8 else (.68 if move>=11 or move in [5,6,9] else .39)
	pad.buzz(.38+.43*weight,.11+.81*weight*weight,.034+.091*weight)
	var knocked:=false
	for e in victims:
		var point:Vector3=e.aim(height)-fwd*(.46 if e.champion else .28)
		add_ink(point,pause>=.09,impact_side)
		fx.contact(point,pause>=.09 or move==8 or ability,impact_side)
		e.take(power*(1.35 if burst_time>0 else 1.0)*(1.18 if ability else 1.),move,reaction,fwd)
		if e.air<=0 and not e.bound:e.brace(stop)
		if (move==4 or (move==14 and second)) and e.air<=0:fx.scuff(e.position,fwd,.92)
		if e.down:
			knocked=true
			credit(e)
	reactions.react(target,move,second,ability)
	if move==6:
		player.velocity.y=7.53
		jumps=1
		air_used=false
		cancelled=false
		floor_time=0.0
	if move==9:player.velocity.y=3.2
	if move==7 and second:player.velocity.y=1.46 if cancelled else 2.64
	jump_t=jump_cancel_window if not target.down and move not in [8,10] else 0.0
	if move==3 and not second and target.hp<=1.251 and not target.down and target.air<=0 and gap(target)<1.82:
		pair=target
		pair.release_brace()
		panels.cut("决","FINISHER",2)
		pair.bound=true
		pair_frame=0
		pair_score=0
		stop=0
		hero.set_frozen(false)
		pose("Pair",.046,1,true)
		pair.animate("Pair",.035,1,true)
		locked=pair
		cue=""
		jump_t=0
	elif knocked:
		offer_relay()
	elif not queued and move==4 and not second:
		window("N","BREAK",.39)
	elif not queued and move==7 and second:
		window("M","SPIKE",.345)
	elif not queued and move==9:
		window("P","AIR RUSH",.32)
	elif not queued and move==14 and second:
		window("J","CRATER",.36)
	elif not queued and not second and Moves.WINDOWS.has(move):
		var q=Moves.WINDOWS[move]
		window(q[0],q[1],q[2])

func credit(e):
	if end:return
	kills+=1
	if locked==e:locked=null
	if trial and chain>=2 and life<80:life=minf(80,life+10)
	if route:circuit.on_ko(e)
	if (route or trial) and kills>=7:
		if route:
			win_beat=.76
			last_drop=e
			circuit.finish()
		end=1
		cue=""
		burst_time=0
		sfx.cue("charge",.62,1.2)

func offer_relay():
	queued=0
	if relay<3 and pick(8.75) and not end:
		relay_t=1.5
		relay_ready=.29 if move==10 else .245
		window("R","RELAY",1.05)

func pair_step():
	pair_frame+=1
	if pair_frame==2:window("P","BODY  1/2",.39)
	if pair_frame==21:
		reactions.react(pair,3,false,false,true)
		pad.buzz(.68,.54,.075)
		impulse_recoil=.86
		impact_side=1.
		contact_world=pair.aim(1.03)
		flash=.64
		fx.contact(contact_world,false,1.)
		add_ink(pair.aim(1.03)-player.basis.z*-.27,false,1)
		sfx.cue("swing",.79)
		impulse=.76
	if pair_frame==23:window("K","CRUSH  2/2",.31)
	if pair_frame==42:
		cue=""
		add_ink(pair.aim(1.32)+player.basis.z*.30,true,-1)
		sfx.cue("ko",.94)
		impulse=1.12
		pair.take(2.65 if pair_score==2 else 1.25,3,"Crush",-player.basis.z)
		reactions.react(pair,3,true,false,true)
		pad.buzz(.89,.98,.14)
		impact_side=-1.
		impulse_recoil=1.12
		flash=1.
		contact_world=pair.aim(1.32)
		fx.contact(contact_world,true,-1)
		if pair_score==2:
			life=minf(100,life+9)
			verdict="DOUBLE  //  +9"
			verdict_t=.68
		contacts+=1
		chain+=1
		best=maxi(best,chain)
		chain_t=2.2
		circuit.hit()
		if pair.down:credit(pair)
	if pair_frame>=83:
		var finished=pair.down
		pair.bound=false
		pair=null
		cancel_attack()
		if finished:offer_relay()

func add_ink(center:Vector3,heavy:bool,side:float):
	sparks.append({"pos":center,"age":0.,"span":.19 if heavy else .139,"heavy":heavy,"side":side})

func land_hit(bot,heavy:bool):
	impulse=maxf(impulse,.85 if heavy else .31)
	if heavy:pad.buzz(.25,.84,.095)
	sfx.cue("land",.78 if heavy else .45,.92 if bot.down else 1.04)
	if heavy:
		fx.scuff(bot.position,-player.basis.z,1.25)
		add_ink(bot.position+Vector3.UP*.18,true,-1.)

func pursuit(bot,g:float)->bool:
	if (not trial and not route) or (not route and g>26) or pair or bot.stagger>0:return false
	var closer:=0
	for other in foes:
		if other!=bot and not other.down and gap(other)<g-.02:closer+=1
	return closer<3

func interrupt():
	pad.discard()
	cancel_attack()
	relay_queued=false
	relay_t=0
	relay_ready=0
	relay=0
	counter=false
	perfect_dodge=false
	dash=0

func incoming(bot):
	if life<=0 or pair or end or gap(bot)>2.3 or not can_see(bot):return
	var facing:Vector3=-bot.basis.z
	if facing.dot(flat(player.position-bot.position).normalized())<.15:return
	if dash>0 and dash<=18:
		if dash<11:
			perfect_dodge=true
			circuit.earn(23.0,250)
			locked=bot
			window("P","COUNTER",.28)
			sfx.cue("parry",.64)
		return
	if player.position.y-bot.position.y>1.25 or stun>0:return
	interrupt()
	life=maxf(life-(21 if bot==elite else 14),0)
	stun=.34
	chain=0
	points=maxf(0,points-25)
	player.velocity=facing*3.3
	impulse=.89
	impact_side=-1
	pad.buzz(.28,.68,.105)
	sfx.cue("hurt",.8,.89)
	add_ink(player.position+Vector3.UP*1.19,false,1.)
	pose("Hit" if life>0 else "Down",.05,1,true)
	if life<=0:end=-1

# True consumes the contact, even on a dodge. A moving belly charge may
# test the lane over several ticks but can award exactly one parry or hit.
func boss_contact(bot,clip:String,beat:int)->bool:
	if life<=0 or pair or end or bot.down or bot.bound:return false
	var spec:Dictionary=Pear.TABLE[clip]
	var offset:=flat(player.position-bot.position)
	if offset.length()>Pear.reach(clip):return false
	var facing:Vector3=-bot.basis.z
	var radial:=clip=="Quake"
	if facing.dot(offset.normalized())<float(spec.min_dot):return false
	if clip=="Belly" and absf(offset.dot(bot.basis.x))>Pear.LANE_HALF_WIDTH:return false
	if not can_see(bot):return false
	var altitude:float=player.position.y-bot.position.y
	if absf(altitude)>(.35 if radial else (1.0 if clip=="Belly" else 1.25)):return false
	if dash>0 and dash<=18:
		if dash<11:
			perfect_dodge=true
			circuit.earn(23.0,250)
			locked=bot
			window("P","COUNTER",.28)
			sfx.cue("parry",.64)
		return true
	if stun>0:return true
	interrupt()
	var damage:float=spec.damage[beat]
	life=maxf(life-damage,0)
	stun=spec.stun[beat]
	chain=0
	points=maxf(0,points-25)
	if radial and not offset.is_zero_approx():facing=offset.normalized()
	player.velocity=facing*float(spec.push[beat])
	var heavy:=radial or clip=="Belly"
	impulse=1.08 if heavy else (.67 if clip=="DoublePalm" and beat==0 else .89)
	impulse_recoil=impulse
	impact_side=1. if clip=="DoublePalm" and beat==0 else -1.
	pad.buzz(.41 if heavy else .28,.86 if heavy else .58,.135 if heavy else .086)
	sfx.cue("body" if clip=="Belly" else "hurt",.80,.86 if heavy else (.98 if beat else .9))
	var contact:=player.position+Vector3.UP*(.52 if radial else (.96 if heavy else 1.32))-facing*.22
	add_ink(contact,heavy,impact_side)
	pose("Hit" if life>0 else "Down",.05,1,true)
	if life<=0:end=-1
	return true

func start_boss_intro():
	intro_left=INTRO_DURATION
	cancel_attack()
	pad.discard()
	panels.clear()
	reactions.clear()
	fx.clear()
	sparks.clear()
	relay_queued=false
	relay_t=0.
	verdict=""
	verdict_t=0.
	dash=0
	counter=false
	flash=0.
	impulse=0.
	impulse_recoil=0.
	post.set_shader_parameter("punch",0.)
	post.set_shader_parameter("heat",0.)
	for foe in foes:
		if foe.down:foe.rig.hide()
	face(elite.position)
	pose("Guard",.08)
	elite.face_hero()
	elite.animate("Entrance",0.,1.,true)
	elite.rig.track_eyes(hero.point("head"),1.)
	tick_intro(0.)

func tick_intro(dt:float):
	var prev:=intro_left
	intro_left=maxf(0.,intro_left-dt)
	if prev>1.43 and intro_left<=1.43:sfx.cue("step",.41,.78)
	if prev>1.37 and intro_left<=1.37:sfx.cue("whip",.28,.87)
	hud.queue_redraw()
	if intro_left<=.00001:
		intro_left=0.
		elite.animate("Idle",.08)
		elite.wait=.52
		attack_gate=.52
		pad.discard()
		camera_step(0.,true)
		return
	var t:=1.-intro_left/INTRO_DURATION
	var slide:=smoothstep(0.,1.,t)
	var angle:=lerpf(.735,.54,slide)
	var front:Vector3=-elite.global_basis.z
	var side:Vector3=elite.global_basis.x
	var center:Vector3=elite.global_position+Vector3.UP*lerpf(.89,1.06,smoothstep(.79,1.,t))
	var sight:=center+side*.65
	var orbit:=front*cos(angle)-side*sin(angle)
	var lens:=sight+orbit*lerpf(5.04,4.88,slide)+Vector3.UP*lerpf(1.58,.94,slide)
	var ray:=PhysicsRayQueryParameters3D.create(center,lens,1)
	if get_world_3d().direct_space_state.intersect_ray(ray):
		lens=center+front*4.85+Vector3.UP*.68
	cam.global_position=lens
	cam.look_at(sight)
	cam.fov=36.3

func _physics_process(dt):
	if paused or not is_node_ready():return
	if intro_left>0.:
		tick_intro(dt)
		return
	clock+=dt
	pad.advance(dt)
	win_beat=maxf(win_beat-dt,0)
	circuit.step(dt)
	if intro_left>0.:return
	attack_gate=maxf(attack_gate-dt,0)
	chain_t=maxf(chain_t-dt,0)
	rush_cd=maxf(rush_cd-dt,0)
	dash_cd=maxf(dash_cd-dt,0)
	jump_t=maxf(jump_t-dt,0)
	verdict_t=maxf(verdict_t-dt,0)
	relay_t=maxf(relay_t-dt,0)
	relay_ready=maxf(relay_ready-dt,0)
	stun=maxf(stun-dt,0)
	if not chain_t:
		chain=0
		points=move_toward(points,0,dt*42)
	life_lag=move_toward(life_lag,life,dt*30)
	if cue:
		cue_age+=dt
		if cue_age>=cue_span:cue=""
	if trial and not end:
		time_left=maxf(time_left-dt,0)
		if time_left<=0:
			end=-1
			interrupt()
			sfx.cue("fail",.7,.67)
	if locked and (gap(locked)>30.5 or (locked.down and not pair)):locked=null
	if relay_queued and not pair and relay_ready<=0 and not end and life>0 and stun<=0:
		relay_queued=false
		var next=pick(8.75)
		if next and relay_t>0:
			relay+=1
			relay_t=0
			strike(10,next)
	if player.is_on_floor() and player.velocity.y<=0:
		floor_time=.088
		jumps=0
		air_used=false
		air_dodge=false
		cancelled=false
	else:
		floor_time=maxf(0,floor_time-dt)
	var was_stopped=stop>0
	if was_stopped:
		stop=maxf(stop-dt,0)
		if not stop:hero.set_frozen(false)
	elif pair:
		pair_step()
	elif life<=0 or stun>0:
		player.velocity=player.velocity.move_toward(Vector3.ZERO,dt*12)
	elif dash:
		dash+=1
		var drive=dash_dir*11.2*clampf((13.-dash)/9.,0,1)
		player.velocity.x=drive.x
		player.velocity.z=drive.z
		if counter and dash>=18:
			dash=0
			counter=false
			strike(5,locked)
		elif dash>=30:dash=0
	elif move:
		attack_step(dt)
	else:
		locomotion(dt)
	if not was_stopped and not pair:
		player.velocity.y=maxf(player.velocity.y-19.0*dt,-28.0)
		player.move_and_slide()
		player.position.x=clampf(player.position.x,-20.5,20.5)
		player.position.z=clampf(player.position.z,-27.4,27.4)
		if player.position.y< -4:player.position=stage.player_spawn+Vector3.UP*.1
	for bot in foes:bot.step(dt)
	if locked and not pair and not move and not dash:face(locked.position)
	impulse=maxf(0,impulse-8.0*dt)
	for i in range(sparks.size()-1,-1,-1):
		sparks[i].age+=dt
		if sparks[i].age>=sparks[i].span:sparks.remove_at(i)
	camera_step(dt)
	flash=maxf(0.,flash-dt*5.5)
	impulse_recoil=maxf(0.,impulse_recoil-dt*4.6)
	if $Post.visible:
		post.set_shader_parameter("punch",flash*flash)
		post.set_shader_parameter("heat",minf(burst_time*2.,1.))
		if flash>0.01 and not cam.is_position_behind(contact_world):
			post.set_shader_parameter("epicenter",cam.unproject_position(contact_world)/get_viewport().get_visible_rect().size)
	hud.queue_redraw()

func locomotion(dt:float):
	var dir:=direction() if not end else Vector3.ZERO
	var run:bool=pad.sprint if pad.active else Input.is_action_pressed("st_shift")
	var speed:=9.6 if run else 6.0
	var drive=dir*speed
	for other in foes:
		if other.down or other.air>.35 or gap(other)>(1.11 if other.champion else .86):continue
		var approach:=flat(other.position-player.position).normalized()
		drive-=approach*maxf(0,drive.dot(approach))
	player.velocity.x=move_toward(player.velocity.x,drive.x,dt*53)
	player.velocity.z=move_toward(player.velocity.z,drive.z,dt*53)
	if not locked and dir.length_squared()>.01:
		player.rotation.y=lerp_angle(player.rotation.y,atan2(-dir.x,-dir.z),minf(1,dt*18))
	if not floor_time:
		pose("Jump",.16)
	elif drive.length()>.15:
		pose("Run" if drive.length()>3.0 else "Walk",.14,1.88 if run else 1.30,true)
		walk_sound+=dt*drive.length()
		if walk_sound==dt*drive.length() and player.is_on_floor():fx.scuff(player.position,dir,.38)
		if walk_sound>1.67:
			walk_sound=0
			sfx.cue("step",.21)
	else:pose("Guard",.14)
func camera_step(dt:float,cut:=false):
	if locked:
		var line=flat(locked.global_position-player.position)
		if line.length()>.1:
			yaw=lerp_angle(yaw,atan2(-line.x,-line.z),1.0 if cut else 1.0-exp(-dt*10.))
		pitch=lerpf(pitch,.17,1.0-exp(-dt*6.))
	var side_view=locked!=null and (move>=11 or (move in [2,4] and flank>.04) or queued>=12)
	var close_range=move in [4,6,7,8,9,10,11,12,13,14,15] or side_view
	focus=lerpf(focus,1.0 if close_range else 0.0,1.0-exp(-dt*6.7))
	flank=lerpf(flank,1.0 if side_view else 0.0,1.0-exp(-dt*(5.9 if side_view else 4.7)))
	var fwd:=forward()
	var right:=fwd.cross(Vector3.UP)
	var kick:=impulse*impulse*camera_impact_scale
	var leg_impact:=move>=11 or move==8
	var climb:=1. if move in [6,9] else (-1. if move in [4,8] else .0)
	var pivot:Vector3=player.position+Vector3.UP*1.15
	var off:=1.15+flank*1.26+focus*.32
	var dist:=3.91-focus*.48-flank*.81
	var sight:=pivot+fwd*.72+right*.26
	if locked and locked.air>0:
		sight.y=lerpf(sight.y,locked.aim().y,.40)
	var to:=pivot+right*off-fwd*dist*cos(pitch)+Vector3.UP*(.43+dist*sin(pitch))
	var wide:=51.0-focus*3.1
	if pair:
		var middle:Vector3=(player.position+pair.position)*.5
		var axis:Vector3=-player.basis.z
		var lateral:Vector3=axis.cross(Vector3.UP)
		var k:=float(pair_frame)
		sight=middle+Vector3.UP*(1.41+.07*sin(k*.11))
		if k<23:
			to=middle+lateral*(2.45-k*.018)-axis*(.7-k*.025)+Vector3.UP*1.45
			wide=51
		elif k<42:
			to=middle-lateral*(2.4-(k-23)*.017)+axis*.64+Vector3.UP*(.81+(k-23)*.026)
			wide=50
		else:
			to=middle+lateral*(2.1+(k-42)*.038)-axis*.83+Vector3.UP*(1.4+(k-42)*.021)
			sight.y-=clampf((k-46)*.015,0,.55)
			wide=48
	elif win_beat>0 and last_drop:
		var v:float=1.0-win_beat/.76
		var axis:Vector3=-player.basis.z
		var lateral:Vector3=axis.cross(Vector3.UP)
		var center:Vector3=(player.position+last_drop.position)*.5
		var orbit:=lateral*(2.45+v*.92)-axis*(1.32-1.6*v)
		var mix_in:=smoothstep(.0,.12,v)
		to=to.lerp(center+orbit+Vector3.UP*(1.06+v*.30),mix_in)
		sight=sight.lerp(center+Vector3.UP*(1.12-v*.36),mix_in)
		wide=lerpf(wide,48.0,mix_in)
	var rc=PhysicsRayQueryParameters3D.create(pivot,to,1)
	var block=get_world_3d().direct_space_state.intersect_ray(rc)
	if block:
		to=block.position+block.normal*.17
	var recovery:=maxf(0.,impulse_recoil-impulse)*camera_impact_scale
	to+=kick*(fwd*.155+right*(.067 if leg_impact else .037)*impact_side+Vector3.UP*(.018-.061*climb))-recovery*(fwd*.103+right*.035*impact_side-Vector3.UP*.023*climb)
	cam.global_position=to
	if cam.global_position.distance_squared_to(sight)>.01:
		cam.look_at(sight)
	cam.rotate_object_local(Vector3.FORWARD,kick*(.014 if leg_impact else .008)*impact_side)
	cam.fov=wide-1.56*kick+.55*recovery
	# Only fade bodies lying between the camera and ST, never the locked target.
	var ray:Vector3=pivot-to
	var dist_sq:=ray.length_squared()
	if dist_sq>.01:
		for bot in foes:
			if (bot.down and not bot.champion) or bot==pair or bot==locked or bot==target or bot==reactions.actor:
				bot.rig.silhouette(false)
				continue
			var chest:Vector3=bot.rig.point(&"belly") if bot.down and bot.champion else bot.aim()
			var t:=ray.dot(chest-to)/dist_sq
			var closest:Vector3=to+t*ray
			var width:=.88 if bot.rig.ghosted else .71
			if bot.champion:width*=1.33
			bot.rig.silhouette(t>.02 and t<.94 and absf(closest.y-chest.y)<1.32 and flat(closest-chest).length()<width)
