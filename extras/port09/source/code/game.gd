extends Node3D

const INTRO_DURATION:=1.6
var intro_left:=0.
const PearBoss=preload("res://code/pear_boss.gd")
const Pear=preload("res://code/pear_moves.gd")
@export var boss_scene:PackedScene

const Moves=preload("res://code/moves.gd")
const Circuit=preload("res://code/circuit.gd")
const Surge=preload("res://code/surge_fx.gd")
var circuit=Circuit.new()
const Style=preload("res://code/style.gd")
var style=Style.new()
@export_group("追击节奏")
@export_range(2.2,4.,.05,"suffix:s") var combo_grace:=2.8
@export_range(.40,1.,.01) var follow_rate:=.50
@export var pursuit_focus:=true
@export_range(.15,.5,.01) var pursuit_rate:=.26
var pursuit_weight:=0.
var pursuit_wall:=0.
@export_group("")
# Use wall time for the music and the judgement grid, including hit stop.
const BPM:=126.
const BEAT_SEC:=60.0/BPM
const DOWNBEAT:=.015*140./BPM
var music_time:=0.
var music_on:=true
var music:=AudioStreamPlayer.new()
var latency:=0.
var loop_base:=0.
var audio_pos:=0.
var audible_clock:=false
@export var enemies_attack:=false
@export var auto_music:=true
@export_range(.05,1.,.05) var normal_damage_scale:=.20
const MUSIC_HITS:=3
var rhythm_hits:=0
var rhythm_time:=0.
var music_target
var riposte_target
var riposte_time:=0.
const PARRY_WINDOW:=.14
var riposte_due:=0.
var reply_guard:=0.
var reply_held:=false
var guarding:=false
var evade_time:=0.
var evade_cooldown:=0.
var defense_text:=""
var defense_t:=0.
var tech_kind:=0
var tech_frame:=0
var tech_target
var tech_unlocked:=false
var unlock_time:=0.
var drop_queued:=false
var drop_active:=false
var drop_next:=false
var shoulder_throw
var intro_active:=false
var intro_age:=0.
var intro_rise:=0.
var getting_up:=false
var tempo:=1.
var action_fraction:=0.
var fx=Surge.new()
const InkPanel=preload("res://code/ink_panel.gd")
var panels=InkPanel.new()
const Reaction=preload("res://code/reaction_strip.gd")
const DualPad=preload("res://code/pad.gd")
var reactions=Reaction.new()
var shock=preload("res://code/shock_chain.gd").new()
var special=preload("res://code/special.gd").new()
var eyes=preload("res://code/eyes.gd").new()
const CONTROLS:="user://yichuan_controls.cfg"

func save_rumble():
	if testing or not pad.real_session:return
	var settings:=ConfigFile.new()
	settings.load(CONTROLS)
	settings.set_value("controls","rumble",rumble_strength)
	settings.set_value("controls","music_rumble",music_rumble)
	if settings.save(CONTROLS)!=OK:push_warning("Could not save controller settings")

func special_input(kind:int)->bool:
	if intro_active or intro_left>0. or flight.active or tech_kind or shock.active or music_target!=null:return false
	return special.begin(kind)

var pad=DualPad.new()
var flight=preload("res://code/beat_flight.gd").new()
var lens=preload("res://code/fight_camera.gd").new()
var flight_axis:=Vector3.BACK

@export_group("手柄")
@export_range(0.,1.,.05) var rumble_strength:=1.0
@export_range(0.,1.,.05) var music_rumble:=.80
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
const Foe=preload("res://code/foe.gd")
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

@export_group("战斗手感")
## 按各招式的原始时长等比调整命中停顿。不会改变伤害与音量。
@export_range(0.5,1.5,0.05) var hit_stop_scale:float=1.0
## 调整命中时的镜头位移、侧倾和视野变化。设为零仍保留跟随与处决特写。
@export_range(0.0,1.5,0.05) var camera_impact_scale:float=1.0
## 命中后按空格取消当前攻击的有效时间，包含命中停顿。
@export_range(0.1,0.5,0.005,"suffix:s") var jump_cancel_window:float=0.37
## 锁定冲膝的冷却时间，左上角进度条同步变化。
@export_range(0.2,2.0,0.01,"suffix:s") var rush_cooldown:float=0.82
@export_group("")

@onready var hero=$ST/Hero
@onready var stage=$PortNine
var foes:Array=[]
var locked
var target
var redirect
var trial:=false
var time_left:=45.0
var best:=0
var kills:=0
var end:=0
const MAX_LIFE:=150.0
const TRIAL_HEAL_CAP:=MAX_LIFE*.80
var life:=MAX_LIFE
var life_lag:=MAX_LIFE
var chain:=0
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
var air_form:=false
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

const MUSIC_DB:=-11.0

func toggle_music():
	music_on=not music_on
	music.volume_db=MUSIC_DB if music_on else -80.
	if not music_on:pad.stop_music_rumble()

func setup_music():
	music.name="BEEF"
	music.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
	music.process_mode=Node.PROCESS_MODE_PAUSABLE
	add_child(music)
	var song:AudioStreamOggVorbis=load("res://audio/BEEF_126.ogg")
	song.loop=true
	song.bpm=BPM
	music.stream=song
	music.volume_db=MUSIC_DB
	audible_clock=not testing
	latency=clampf(AudioServer.get_output_latency(),0.,.5)
	if audible_clock or OS.get_cmdline_user_args().has("--music"):
		music.play()

func advance_music(wall:float):
	music_time+=wall
	if not audible_clock or not music.playing:return
	var now:=music.get_playback_position()
	if now<audio_pos-1.:
		# Keep absolute time monotonic across a music loop. Re-align future
		# prompts to the first kick rather than carrying a partial beat.
		loop_base+=music.stream.get_length()
	audio_pos=now
	var played:=loop_base+now+AudioServer.get_time_since_last_mix()-latency
	music_time=maxf(music_time-wall,played)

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
	if not testing:
		get_tree().auto_accept_quit=false
		var settings:=ConfigFile.new()
		if settings.load(CONTROLS)==OK:
			rumble_strength=clampf(float(settings.get_value("controls","rumble",rumble_strength)),0.,1.)
			music_rumble=clampf(float(settings.get_value("controls","music_rumble",music_rumble)),0.,1.)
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
	special.game=self
	shock.g=self
	$Overlay.add_child(eyes)
	$Overlay.move_child(eyes,hud.get_index())
	eyes.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	eyes.process_mode=Node.PROCESS_MODE_PAUSABLE
	eyes.setup(self)
	setup_music()
	flight.game=self
	lens.setup(stage)
	pad.setup(self)
	post.set_shader_parameter("grade",print_strength)
	fx.process_mode=Node.PROCESS_MODE_PAUSABLE
	add_child(fx)
	fx.setup(self)
	style.g=self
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

func intro_input(event:InputEvent):
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F6:
		toggle_music()
		return
	if getting_up:return
	if event is InputEventJoypadButton and event.button_index==JOY_BUTTON_X and event.pressed:
		pad.device=event.device
		pad.active=true
	elif event is InputEventKey and event.pressed and not event.echo and (event.keycode in [KEY_ENTER,KEY_KP_ENTER,KEY_G] or event.physical_keycode==KEY_G):
		pad.use_keyboard()
	else:return
	getting_up=true
	pad.buzz(.44,.32,.08)

func skip_intro():
	if not intro_active:return
	intro_active=false
	intro_rise=1.
	getting_up=false
	hero.meditate(intro_age,1.)
	for bot in foes:bot.visible=true
	pad.reset()
	pose("Guard",.08,1.,true)
	camera_step(1.,true)
	hud.queue_redraw()

func intro_step(dt:float):
	intro_age+=dt
	if getting_up:intro_rise=minf(1.,intro_rise+dt/1.25)
	if intro_rise>=1.:
		skip_intro()
		return
	hero.meditate(intro_age,intro_rise)
	# Orbit in front of ST with the skyline behind him. Pull around the
	# shoulder as his weight settles on his feet and reveal the arena.
	var push:=smoothstep(0.,4.,intro_age)
	var rise:=smoothstep(.16,1.,intro_rise)
	var sweep:=smoothstep(.15,.96,intro_rise)
	var angle:=lerpf(-.36-.055*sin(intro_age*.65),PI+.29,sweep)
	var arm:=Vector3.FORWARD.rotated(Vector3.UP,angle)
	var right:=arm.cross(Vector3.UP)
	var focus_y:=lerpf(.50,1.15,rise)
	var dist:=lerpf(2.57-.28*push+.026*sin(intro_age*.88),4.028,rise)
	var apex:=.52*sin(rise*PI)
	var offset:=lerpf(.55,-.26,rise)
	var pivot:=player.position+Vector3.UP*focus_y
	var center:=pivot+right*offset+Vector3.FORWARD*.72*rise
	cam.position=pivot+arm*dist+Vector3.UP*(lerpf(.31+.14*(1.-push),1.053,rise)+apex)
	cam.look_at(center,Vector3.UP)
	cam.fov=lerpf(39.,51.,rise)
	if intro_rise>.30:
		for bot in foes:bot.visible=true
	hud.queue_redraw()

func _exit_tree():
	if not testing:get_tree().auto_accept_quit=true
	music.stop()
	music.stream=null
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
	intro_left=0.
	flight.reset()
	if paused:menu(false)
	if challenge:route=0
	end_tech()
	tech_unlocked=false
	unlock_time=0.
	guarding=false
	evade_time=0.
	evade_cooldown=0.
	defense_t=0.
	defense_text=""
	drop_active=false
	drop_queued=false
	drop_next=false
	win_beat=0
	music_target=null
	rhythm_hits=0
	rhythm_time=0.
	riposte_time=0.
	riposte_target=null
	riposte_due=0.
	reply_guard=0.
	reply_held=false
	shock.reset()
	pursuit_weight=0.
	pursuit_wall=0.
	post.set_shader_parameter("pursuit",0.)
	post.set_shader_parameter("final_ink",0.)
	post.set_shader_parameter("surge",0.)
	special.reset()
	fx.clear()
	eyes.clear()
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
	trial=challenge
	life=MAX_LIFE
	life_lag=MAX_LIFE
	end=0
	tally=0
	kills=0
	contacts=0
	best=0
	chain=0
	style.reset()
	tempo=1.
	action_fraction=0.
	hero.set_pace(1.)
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
	if enabled:
		reply_held=false
		guarding=false
		pad.reset()
	else:pad.stop_rumble()
	paused=enabled
	help=show_help
	get_tree().paused=enabled
	if pad.real_session:
		Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if enabled else Input.MOUSE_MODE_CAPTURED
	hud.queue_redraw()

var closing:=false
func stop_playback():
	# The Vorbis mixer retains a playback reference until the next audio mix.
	# Allow the device to drain before quitting, including from the pause menu.
	if closing:return
	closing=true
	paused=true
	pad.stop_rumble()
	music.stream_paused=false
	music.stop()
	await get_tree().create_timer(.10,true,false,true).timeout

func _notification(what):
	if what==NOTIFICATION_WM_CLOSE_REQUEST and is_node_ready() and not testing:
		if closing:return
		await stop_playback()
		get_tree().quit()
		return
	if what==NOTIFICATION_APPLICATION_FOCUS_OUT and is_node_ready() and not testing and not intro_active:
		menu(true)

func _input(event):
	if not is_node_ready() or testing or closing:return
	if intro_active:
		intro_input(event)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_F6:
		toggle_music()
		hud.queue_redraw()
		return
	if OS.has_feature("web") and not paused and event is InputEventMouseButton and event.pressed and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
	if (paused or end) and event.is_pressed() and not event.is_echo():
		if (event is InputEventKey and event.keycode==KEY_BACKSPACE) or (event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_TOUCHPAD,JOY_BUTTON_BACK]):
			get_viewport().set_input_as_handled()
			get_tree().paused=false
			get_tree().change_scene_to_file("res://Start.tscn")
			return
	if paused and event is InputEventKey and event.pressed and not event.echo and event.keycode==KEY_I:
		enemies_attack=not enemies_attack
		hud.queue_redraw()
		return
	if pad.dispatch(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseMotion:
		if not paused and locked==null and not shock.active and not flight.active:
			yaw-=event.relative.x*.0026
			pitch=clampf(pitch+event.relative.y*.002,-.14,.53)
		return
	if event is InputEventKey and event.echo:return
	if event.is_action_pressed("st_pause"):
		if shock.active and not paused:
			shock.abort()
			return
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
		if not paused and not shock.active:circuit.enter()
		return
	if event.is_action_pressed("st_restart"):
		reset_round(trial)
		return
	if event.is_action_pressed("st_trial") and not route and not shock.active:
		reset_round(true)
		return
	if paused:
		if event.is_action_pressed("st_P"):menu(false)
		return
	if event is InputEventKey:
		var physical:int=event.physical_keycode if event.physical_keycode else event.keycode
		if flight.active:
			if event.pressed:flight.tap()
			return
		if physical==KEY_F:
			if not event.pressed:reply_held=false
			if event.pressed and riposte_target!=null:guard_reply()
			else:set_guard(event.pressed)
			return
		if physical==KEY_Z and event.pressed:
			if riposte_target!=null:evade_reply()
			else:evade_note()
			return
		if shock.active and event.pressed:
			var key_id:int=event.physical_keycode if event.physical_keycode else event.keycode
			if key_id in [KEY_Q,KEY_E]:
				shock.handle("left" if key_id==KEY_Q else "right")
				return
		if event.pressed and event.keycode==KEY_U:
			special_input(1)
			return
		if pad.keyboard_chord(event):return
		for key in STRIKES:
			if event.is_action_pressed("st_attack_"+key):
				pad.press(key)
				return
	if flight.active:
		if event is InputEventMouseButton and event.pressed:flight.tap()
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
	pursuit_wall=0.
	verdict_t=0

func answer(key:String)->bool:
	if not cue or cue_key!=key or cue_age>=cue_span:return false
	var clean:bool=absf(shock.beat_left())<=shock.beat_window() if shock.active else cue_progress()>=.3 and cue_progress()<=.82
	cue=""
	tally+=1
	circuit.earn(9.0 if clean else 4.0,180 if clean else 75)
	if clean:life=minf(MAX_LIFE,life+3)
	style.sync(clean)
	verdict="PERFECT" if clean else "GOOD"
	verdict_t=.31
	sfx.cue("perfect" if clean else "sync",.44 if clean else .29)
	return true

func set_guard(held:bool):
	guarding=held and not paused and not end and not tech_kind and not intro_active and not (shock.active and shock.beat==10)
	if guarding:
		pad.buzz(.20,.27,.047)
		if (not shock.active and not move and not dash) or (shock.active and shock.beat):
			pose("Guard",.05)

func evade_note():
	if paused or end or intro_active or tech_kind or evade_cooldown>0. or stun>0.:return
	if not shock.active and riposte_time<=0.:
		command("shift")
		return
	if shock.active and shock.beat==10:return
	evade_time=.38
	evade_cooldown=.61
	pad.buzz(.45,.08,.048)
	if not shock.active or shock.beat or shock.retry_beat:
		pose("DL" if pad.move_axis().x<0. else "DR",.038,1.3,true)
		fx.scuff(player.position,player.basis.x,.78)

func defended(evade:bool):
	defense_t=.7
	defense_text="闪避成功" if evade else "格挡成功"
	var point:Vector3=player.position+Vector3.UP*1.34-player.basis.z*.4
	fx.contact(point,false,-1. if evade else 1.)
	add_ink(point,false,1.)
	impulse=.26 if evade else .48
	pad.buzz(.62 if evade else .48,.12 if evade else .82,.07 if evade else .094)
	style.gain(15. if evade else 9.,defense_text)
	circuit.earn(12.,175 if evade else 125)
	if not evade:pose("Guard",.04,1.,true)

func trigger_drop():
	if intro_left>0. or flight.active or paused or end or tech_kind or stun>0. or shock.active or special.kind:return
	if relay_t>0.:
		command("R")
		return
	if move:
		if queued or not confirmed or not is_instance_valid(target) or target.down:return
		queued=8 if move in [6,7,9] else 4
		drop_queued=true
		return
	drop_next=true
	strike(4 if floor_time>0. else 8)
	drop_next=false

func combo_special(kind:int)->bool:
	if intro_left>0. or flight.active or paused or end or tech_kind or shock.active or special.kind or music_target!=null:return false
	if not tech_unlocked:return special.decline("连段击杀一名敌人解锁")
	if stun>0. or dash or floor_time<=0. or player.velocity.y>1.:return false
	var bot=locked
	if not is_instance_valid(bot) or bot.down or bot.bound or gap(bot)>2.45 or not can_see(bot):
		bot=pick(2.45)
	if not is_instance_valid(bot) or bot.air>.1 or bot.bound or absf(player.position.y-bot.position.y)>.8:
		return special.decline("靠近地面目标")
	cancel_attack()
	clear_riposte()
	pad.discard()
	guarding=false
	locked=bot
	face(bot.position)
	tech_target=bot
	tech_kind=kind
	tech_frame=0
	player.velocity=Vector3.ZERO
	bot.release_brace()
	bot.dazed=0.
	bot.advect=Vector3.ZERO
	bot.attack=0.
	bot.bound=true
	pad.buzz(.4,.3,.055)
	if kind==2:
		if not shoulder_throw:shoulder_throw=load("res://code/throw_move.gd").new()
		panels.cut("摔","SHOULDER THROW")
		shoulder_throw.start(self,bot)
	else:
		panels.cut("扫","LOW SWEEP")
		pose("K1",.043,.72,true)
		bot.face_hero()
		bot.animate("Idle",.05)
	return true

func end_tech():
	if shoulder_throw and shoulder_throw.active:shoulder_throw.reset()
	if is_instance_valid(tech_target):tech_target.bound=false
	tech_target=null
	tech_kind=0
	tech_frame=0

func tech_step(dt:float):
	if not is_instance_valid(tech_target) or end:
		end_tech()
		return
	tech_frame+=1
	player.velocity=Vector3.ZERO
	if tech_kind==2:
		shoulder_throw.advance(dt)
		if shoulder_throw.active:return
	else:
		if tech_frame<13:
			player.velocity=-player.basis.z*clampf((gap(tech_target)-1.05)*20.,0.,10.)
		if tech_frame==14:
			tech_impact(tech_target,3)
			for foe in foes:
				if foe!=tech_target and not foe.down and gap(foe)<2.22 and can_see(foe):
					foe.take(4.8*normal_damage_scale,11,"Sweep",flat(foe.position-player.position).normalized())
					foe.knock_flat()
					if foe.down:credit(foe)
		if tech_frame<40:return
	end_tech()
	pose("Guard",.12)

func tech_impact(bot,kind:int):
	if not is_instance_valid(bot) or bot.down:return
	var heavy:=kind==2
	bot.bound=false
	var point:Vector3=bot.aim(.21 if heavy else .33)
	bot.take((8. if heavy else 5.2)*normal_damage_scale,4 if heavy else 11,"Crush" if heavy else "Sweep",-player.basis.z)
	bot.knock_flat()
	chain+=1
	contacts+=1
	chain_t=combo_grace
	best=maxi(best,chain)
	style.gain(35. if heavy else 28.,"过肩摔" if heavy else "扫腿")
	circuit.hit()
	history.append("ShoulderThrow" if heavy else "LegSweep")
	if history.size()>64:history.pop_front()
	fx.shock(bot.position,2. if heavy else 1.38)
	fx.contact(point,true,1.)
	contact_world=point
	add_ink(point,true,-1.)
	impulse=1.21 if heavy else .91
	impulse_recoil=impulse
	flash=.83
	stop=(.126 if heavy else .084)*hit_stop_scale
	hero.set_frozen(true)
	pad.buzz(.81,.98 if heavy else .85,.129)
	if bot.down:credit(bot)

func rush_available()->bool:
	return not end and not special.kind and not shock.active and life>0 and locked!=null and not locked.down and not move and not dash and not stun and floor_time>0 and rush_cd<=0 and gap(locked)<=8.75 and absf(locked.position.y-player.position.y)<1.03 and can_see(locked)

func hint_key()->String:
	return cue_key

# Dedicated keys always start the named attack. Mouse inputs retain the two
# context-sensitive strings, so both schemes share the same hit confirms.
const OPEN={"G":1,"H":2,"J":4,"K":11,"L":12,"B":6,"N":13,"M":14}
const FOLLOW={
	1:[2,11,12,6,4,14], 2:[13,4,6,12,14], 3:[1,4,11,14], 11:[2,12,6,13,4,14],
	12:[1,4,11,13,6,14], 13:[1,11,14,4], 15:[2,12,4,13,14], 5:[2,13,6,11,14],
	4:[1,4,6,13,11,14], 14:[1,4,14,11], 6:[9,7,8,4,12], 9:[7,8,4,12], 7:[8,4,12]
}
func direct(key:String):
	if intro_left>0. or flight.active:return
	if shock.active and shock.handle(key):return
	if special.kind or tech_kind:return
	if paused or end or life<=0 or stun>0:return
	if dash:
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
		elif pad.active and key=="J":id=4
		elif pad.active and key=="K":id=12
		elif key in ["M","K","J"]:id=8
		else:return
	if move:
		if queued or not FOLLOW.has(move) or not FOLLOW[move].has(id):return
		var beat:int=Moves.TABLE[move][2]
		if frame<maxi(3,beat-7) or (frame>=beat and not confirmed):return
		if target and target.down:return
		# Finishers retain their authored impact when linked from a clean hit.
		queued_ability=confirmed and ((move==13 and id==14) or (move==14 and id==4) or (move==4 and id==13) or (move==7 and id==8))
		queued=id
		return
	if id==9:
		var lifted=pick(9,false,true)
		if lifted:strike(9,lifted)
	elif id!=7 or not air_used:
		strike(id)

func command(key:String):
	if intro_left>0. or flight.active:return
	if shock.active and shock.handle(key):return
	if special.kind or tech_kind:return
	if end or life<=0 or paused:return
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
		if key=="C" and move in [2,13]:
			if confirmed and target and not target.down:
				queued=14 if move==13 else 3
				queued_ability=move==13
			return
		if not Moves.LINKS.has(move) or not Moves.LINKS[move].has(key):return
		if frame<maxi(3,int(Moves.TABLE[move][2])-5):return
		if frame>=Moves.TABLE[move][2] and not confirmed:return
		if key=="F" and not confirmed:return
		if target!=null and target.down:return
		if move==7 and frame<8:return
		queued_ability=key=="F" and confirmed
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
	air_form=false
	drop_queued=false
	drop_active=false
	queued_ability=false
	ability=false
	hero.set_frozen(false)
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

func strike(id:int,chosen=null,enhanced:=false):
	var prev:=move
	var old=target
	var falling:bool=drop_next or (drop_queued and id==queued)
	cancel_attack()
	air_form=id in [4,12] and (prev in [6,7,9] or (not prev and floor_time<=0.))
	drop_active=falling or id==10
	move=id
	ability=enhanced
	if enhanced or id==5:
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
	if air_form and id==4:clip="Reap"
	var natural:=Moves.BRIDGES.has("%d:%d"%[prev,id]) or (prev==1 and id==2) or (prev==11 and id==12) or (prev==12 and id==13) or (prev==13 and id==14)
	pose(clip,.04 if natural else (.09 if id in [2,4,12,13,14] else .055),21./26. if air_form and id==4 else 1.0,true)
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
	if air_form and frame<data[2] and target and target.air>.05 and not target.down and gap(target)<2.6:
		var lift:float=target.position.y+target.air-player.position.y
		player.velocity.y=clampf(lift*16.,-9.,9.)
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
	if move==3 and frame==20:impact(1.25,"hook","Hook",.065,1.47,true)
	if move==7 and frame==16:impact(.8,"air2","AirReverse",.054,1.2,true)
	if move==14:
		if frame==22:sfx.cue("whirl",.30,.86)
		if frame==26:impact(1.75,"finish","Return",.124,1.36,true)
	if queued and frame>=data[4]:
		if confirmed and target and not target.down and (queued!=9 or target.air>0):
			var follow=target
			if redirect and not redirect.down and gap(redirect)<2.75 and can_see(redirect) and queued not in [7,8,9]:
				follow=redirect
			strike(queued,follow,queued_ability)
			return
		queued=0
	if frame>=data[1]:
		cancel_attack()

func impact(power:float,sound:String,reaction:String,pause:float,height:float,second:bool):
	var fwd=-player.basis.z
	var radius:float=Moves.TABLE[move][5]
	var victims=[]
	var range_cos=.12 if move==14 else (.64 if move in [1,4] else .42)
	for e in foes:
		if e.down or gap(e)>radius:continue
		if move in [9,10,15] and e!=target:continue
		if absf(player.position.y-e.position.y-e.air)>(2.15 if air_form or move in [7,8,9,10] else 1.35):continue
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
	chain_t=combo_grace
	style.hit(move,second)
	circuit.hit()
	stop=pause*hit_stop_scale+(.016 if ability else .0)
	if hero.has_method("seek_frame"):hero.seek_frame(float(frame)*(21./26. if air_form and move==4 else 1.))
	hero.set_frozen(true)
	impulse=clampf(.45+pause*6,.62,1.23)
	impact_side=-1 if move in [2,12] or second else 1
	contact_world=target.aim(height)-fwd*(.46 if target.champion else .25)
	flash=1.0 if ability or pause>=.09 else (.63 if move in [6,8,15] else .22)
	impulse_recoil=impulse
	sfx.cue(sound,.92 if pause>=.09 else .81,1.12 if move==15 or (move==14 and not second) else 1.)
	pad.contact(move,second,ability)
	# Count landed attack contacts, never the number of enemies touched.
	if auto_music and not shock.active and not end:
		rhythm_time=combo_grace
		rhythm_hits=mini(MUSIC_HITS,rhythm_hits+1)
		if rhythm_hits>=MUSIC_HITS:music_target=target
	var knocked:=false
	for e in victims:
		var point:Vector3=e.aim(height)-fwd*(.46 if e.champion else .28)
		add_ink(point,pause>=.09,impact_side)
		fx.contact(point,pause>=.09 or move==8 or ability,impact_side)
		var damage:=power*normal_damage_scale*(1.35 if burst_time>0 else 1.0)*(1.18 if ability else 1.)
		if e==music_target:damage=minf(damage,maxf(0.,e.hp-.05))
		e.take(damage,move,reaction,fwd)
		if drop_active and e!=music_target:e.knock_flat()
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
	if knocked:offer_relay()

func clear_meter():
	rhythm_hits=0
	rhythm_time=0.
	music_target=null

func enter_music():
	var bot=music_target
	clear_meter()
	if not is_instance_valid(bot) or bot.down or end or shock.active or gap(bot)>3.65 or not can_see(bot):return
	var style_id:=2 if move>=11 or move in [6,7,9] else 3
	pad.discard()
	cancel_attack()
	dash=0
	counter=false
	relay_queued=false
	relay_t=0
	verdict_t=0.
	player.velocity=Vector3.ZERO
	if bot.air>0.:bot.vy=minf(bot.vy,0.)
	action_fraction=0.
	shock.begin(style_id,bot)

func clear_riposte():
	if is_instance_valid(riposte_target):
		riposte_target.attack=0.
		riposte_target.lunge=false
	riposte_target=null
	riposte_time=0.
	riposte_due=0.
	reply_guard=0.
	reply_held=false

func evade_reply():
	if paused or end or not shock.retry_beat or not is_instance_valid(riposte_target):return
	if riposte_target.attack>=.47 or stun>0.:return
	if absf(riposte_due-music_time)>PARRY_WINDOW:
		evade_note()
		return
	var source=riposte_target
	shock.finish()
	clear_riposte()
	pad.discard()
	guarding=false
	evade_time=0.
	defense_t=.92
	defense_text="完美闪避"
	style.gain(25.,defense_text)
	pad.buzz(.86,.52,.105)
	pose("DL",.025,1.34,true)
	fx.scuff(player.position,player.basis.x,1.15)
	# Start the aerial sequence.
	begin_flight(source)

func begin_flight(source):
	flight_axis=flat(cam.position-player.position).normalized()
	if flight_axis.length()<.5:flight_axis=player.basis.z
	flight.start(source)

func guard_reply():
	if paused or end or not shock.retry_beat or not is_instance_valid(riposte_target):return
	if riposte_target.attack>=.47 or stun>0.:return
	var perfect:bool=absf(riposte_due-music_time)<=PARRY_WINDOW
	pose("Guard",.038,1.,true)
	evade_time=0.
	if not perfect:
		reply_guard=.42
		reply_held=true
		pad.buzz(.30,.32,.052)
		return
	var point:Vector3=player.position+Vector3.UP*1.34-player.basis.z*.57
	shock.parry()
	defense_t=1.32
	defense_text="完美格挡"
	flash=.70
	contact_world=point
	impulse=.75
	impulse_recoil=impulse
	fx.contact(point,true,-1.)
	add_ink(point,true,-1.)
	pad.buzz(.93,.98,.124)
	style.gain(22.,"完美格挡")
	circuit.earn(16.,280)
	panels.cut("破","PERFECT GUARD",1)

func miss_beat(bot):
	clear_meter()
	if not is_instance_valid(bot) or bot.down or end or life<=0:return
	verdict="断拍"
	verdict_t=.66
	pad.discard()
	pad.buzz(.19,.64,.079)
	guarding=false
	riposte_target=bot
	bot.dazed=0.
	var first:float=loop_base+DOWNBEAT
	var ready_time:float=music_time+(.98 if bot.air>.1 or not player.is_on_floor() else .57)
	riposte_due=first+ceil((ready_time-first)/BEAT_SEC)*BEAT_SEC
	riposte_time=riposte_due-music_time+1.1
	reply_guard=0.
	reply_held=false
	evade_time=0.
	locked=bot
	player.velocity.y=minf(0.,player.velocity.y)
	bot.release_brace()
	bot.stagger=0.
	bot.attack=0.
	bot.vy=minf(0.,bot.vy)
	bot.slam=false
	bot.combo=false
	bot.wait=0.
	bot.face_hero()

func credit(e):
	if end:return
	kills+=1
	if not tech_unlocked and (shock.active or chain>=2):
		tech_unlocked=true
		unlock_time=3.1
	if locked==e:locked=null
	if trial and chain>=2 and life<TRIAL_HEAL_CAP:life=minf(TRIAL_HEAL_CAP,life+10)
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

func add_ink(center:Vector3,heavy:bool,side:float):
	sparks.append({"pos":center,"age":0.,"span":.19 if heavy else .139,"heavy":heavy,"side":side})

func land_hit(bot,heavy:bool):
	if heavy:shock.ground(bot)
	impulse=maxf(impulse,.85 if heavy else .31)
	if heavy:pad.buzz(.25,.84,.095)
	sfx.cue("land",.78 if heavy else .45,.92 if bot.down else 1.04)
	if heavy:
		fx.scuff(bot.position,-player.basis.z,1.25)
		add_ink(bot.position+Vector3.UP*.18,true,-1.)

func pursuit(bot,g:float)->bool:
	if (not trial and not route) or (not route and g>26) or shock.active or bot.stagger>0:return false
	var closer:=0
	for other in foes:
		if other!=bot and not other.down and gap(other)<g-.02:closer+=1
	return closer<3

func interrupt():
	flight.reset()
	end_tech()
	shock.finish()
	special.kind=0
	eyes.clear()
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
	if flight.active:return
	if not enemies_attack and bot!=riposte_target:return
	var beat_reply:bool=shock.active and shock.retry_beat>0 and riposte_target==bot
	if life<=0 or special.kind or (shock.active and not beat_reply) or end or gap(bot)>2.3 or not can_see(bot):return
	var facing:Vector3=-bot.basis.z
	if facing.dot(flat(player.position-bot.position).normalized())<.15:return
	if evade_time>0. or guarding or (beat_reply and (reply_guard>0. or reply_held)):
		defended(evade_time>0.)
		return
	if dash>0 and dash<=18:
		if dash<11:
			perfect_dodge=true
			style.dodge()
			circuit.earn(23.0,250)
			locked=bot
			sfx.cue("parry",.64)
		return
	if player.position.y-bot.position.y>1.25 or stun>0:return
	life=maxf(life-(21 if bot==elite else 14),0)
	if not beat_reply or life<=0.:
		interrupt()
		clear_meter()
		chain=0
		style.hurt()
		player.velocity=facing*3.3
	stun=.34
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
	if flight.active or not enemies_attack or life<=0 or shock.active or special.kind or end or bot.down or bot.bound:return false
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
	if evade_time>0. or guarding:
		defended(evade_time>0.)
		return true
	if dash>0 and dash<=18:
		if dash<11:
			perfect_dodge=true
			circuit.earn(23.0,250)
			locked=bot
			style.dodge()
			sfx.cue("parry",.64)
		return true
	if stun>0:return true
	interrupt()
	clear_meter()
	var damage:float=spec.damage[beat]
	life=maxf(life-damage,0)
	stun=spec.stun[beat]
	chain=0
	style.hurt()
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
	interrupt()
	hero.set_pace(1.)
	post.set_shader_parameter("pursuit",0.)
	post.set_shader_parameter("final_ink",0.)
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
	var intro_eye:=sight+orbit*lerpf(5.04,4.88,slide)+Vector3.UP*lerpf(1.58,.94,slide)
	var ray:=PhysicsRayQueryParameters3D.create(center,intro_eye,1)
	if get_world_3d().direct_space_state.intersect_ray(ray):
		intro_eye=center+front*4.85+Vector3.UP*.68
	cam.global_position=intro_eye
	cam.look_at(sight)
	cam.fov=36.3

# Local slow motion only. Button sampling, vibration, the challenge clock and
# the score clock stay on wall time. The AOE uses its authored impact marker.
func pursuing()->bool:
	if shock.active and shock.beat==10 and not end:return true
	if not pursuit_focus or cue.is_empty() or end or stun>0. or queued or dash:return false
	return shock.active and shock.beat>0

func cue_progress()->float:
	# The sweet spot is finite. A late press still continues, without a timing bonus.
	return clampf(cue_age/(maxf(cue_span,.001)*(.69 if pursuing() else 1.)),0.,1.)

func follow_tempo()->float:
	if flight.active:return 1.
	if special.kind==1 and special.clock<special.CONTACT[1]:return .60
	if end or stun>0 or queued or stop>0 or dash or cue.is_empty():return 1.
	if pursuing():
		# Ease toward the anticipation pose. Keep a nonzero timescale for CharacterBody3D.
		var ratio:=cue_age/maxf(.001,cue_span)
		return maxf(.00001,pursuit_rate*(1.-smoothstep(.43,.72,ratio)))
	return lerpf(follow_rate,1.,smoothstep(.79,.98,cue_age/maxf(cue_span,.001)))

func _physics_process(dt):
	if paused or not is_node_ready():return
	var wall:float=dt
	advance_music(wall)
	if intro_left>0.:
		tick_intro(dt)
		return
	if intro_active:
		intro_step(wall)
		pad._haptic_step(wall)
		return
	if music_target!=null and stop<=0.:enter_music()
	unlock_time=maxf(0.,unlock_time-wall)
	evade_time=maxf(0.,evade_time-wall)
	evade_cooldown=maxf(0.,evade_cooldown-wall)
	defense_t=maxf(0.,defense_t-wall)
	reply_guard=maxf(0.,reply_guard-wall)
	pad.advance(wall)
	if flight.active:
		var old_finale:bool=flight.finale
		flight.update(wall)
		if not old_finale and flight.finale and show_panels:
			reactions.clear()
			panels.clear()
			eyes.play(2)
	tempo=follow_tempo()
	var holding:=pursuing()
	if holding:pursuit_wall+=wall
	pursuit_weight=move_toward(pursuit_weight,1. if holding else 0.,wall*7.)
	dt*=tempo
	special.tick(wall)
	clock+=dt
	rhythm_time=maxf(0.,rhythm_time-dt)
	if rhythm_time<=0. and music_target==null:rhythm_hits=0
	if riposte_target!=null:
		riposte_time=maxf(0.,riposte_time-dt)
		if not is_instance_valid(riposte_target) or riposte_target.down or riposte_time<=0. or end:
			clear_riposte()
	style.step(dt)
	win_beat=maxf(win_beat-dt,0)
	circuit.step(dt,wall)
	if intro_left>0.:return
	attack_gate=maxf(attack_gate-dt,0)
	if not shock.active and not flight.active:chain_t=maxf(chain_t-dt,0)
	rush_cd=maxf(rush_cd-dt,0)
	dash_cd=maxf(dash_cd-dt,0)
	jump_t=maxf(jump_t-dt,0)
	verdict_t=maxf(verdict_t-dt,0)
	relay_t=maxf(relay_t-dt,0)
	relay_ready=maxf(relay_ready-dt,0)
	stun=maxf(stun-dt,0)
	if not chain_t:
		chain=0
	life_lag=move_toward(life_lag,life,dt*MAX_LIFE*.30)
	if cue:
		cue_age+=dt
		if holding:cue_age=minf(cue_age,cue_span*.72)
		elif cue_age>=cue_span:cue=""
	shock.update(dt)
	if trial and not end:
		time_left=maxf(time_left-wall,0)
		if time_left<=0:
			end=-1
			interrupt()
			sfx.cue("fail",.7,.67)
	if locked and ((gap(locked)>30.5 and not shock.active) or locked.down):locked=null
	if relay_queued and not shock.active and relay_ready<=0 and not end and life>0 and stun<=0:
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
	# The attack and execution clips use integer 60 Hz keys. Advance their event
	# tracks fractionally together with the poses, once per authored frame.
	var tick:=true
	if tempo<1. and not was_stopped:
		action_fraction+=tempo
		tick=action_fraction>=1.
		if tick:action_fraction-=1.
	elif tempo>=1.:action_fraction=0.
	if was_stopped:
		stop=maxf(stop-dt,0)
		if not stop:hero.set_frozen(false)
	elif flight.active:
		flight.advance(dt)
	elif tech_kind:
		tech_step(dt)
	elif special.kind:
		if tick:special.advance()
	elif shock.active:
		if tick:shock.advance(dt)
	elif life<=0 or stun>0:
		player.velocity=player.velocity.move_toward(Vector3.ZERO,dt*12)
	elif evade_time>0. and riposte_time>0. and not move:
		player.velocity.x=0.
		player.velocity.z=0.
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
		if tick:attack_step(dt)
	else:
		locomotion(dt)
	if not was_stopped:
		player.velocity.y=maxf(player.velocity.y-19.0*dt,-28.0)
		player.velocity*=tempo
		player.move_and_slide()
		player.velocity/=tempo
		player.position.x=clampf(player.position.x,-20.5,20.5)
		player.position.z=clampf(player.position.z,-27.4,27.4)
		if player.position.y< -4:player.position=stage.player_spawn+Vector3.UP*.1
	var walk_scale:=clampf(flat(player.velocity).length()/2.07,.13,1.05) if anim=="Walk" else 1.
	hero.set_pace(tempo*walk_scale)
	if not flight.active:shock.animate_hero()
	for bot in foes:
		bot.step(dt)
		if bot.brace_time<=0.:bot.rig.player.speed_scale=1. if bot.down and bot.air>0. and shock.active and shock.beat==10 else tempo
	if locked and not shock.active and not flight.active and not move and not special.kind and not tech_kind and not dash:face(locked.position)
	impulse=maxf(0,impulse-8.0*dt)
	for i in range(sparks.size()-1,-1,-1):
		sparks[i].age+=dt
		if sparks[i].age>=sparks[i].span:sparks.remove_at(i)
	camera_step(dt)
	flash=maxf(0.,flash-dt*5.5)
	impulse_recoil=maxf(0.,impulse_recoil-dt*4.6)
	if $Post.visible:
		post.set_shader_parameter("pursuit",pursuit_weight)
		post.set_shader_parameter("final_ink",shock.final_ink)
		post.set_shader_parameter("accent",shock.feedback if shock.active and shock.last_sync else 0.)
		post.set_shader_parameter("punch",flash*flash)
		post.set_shader_parameter("heat",minf(burst_time*2.,1.))
		var surge:=0.
		if flight.finale:
			surge=(1.-smoothstep(7.42,8.,flight.beat_in_section))*(.78+.22*impulse)
		post.set_shader_parameter("surge",surge)
		if flash>0.01 and not cam.is_position_behind(contact_world):
			post.set_shader_parameter("epicenter",cam.unproject_position(contact_world)/get_viewport().get_visible_rect().size)
	hud.queue_redraw()

func locomotion(dt:float):
	var dir:=direction() if not end else Vector3.ZERO
	var drive:=dir*1.88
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
		pose("Walk",.14)
		walk_sound+=dt*drive.length()
		if walk_sound==dt*drive.length() and player.is_on_floor():fx.scuff(player.position,dir,.38)
		if walk_sound>1.67:
			walk_sound=0
			sfx.cue("step",.21)
	else:pose("Guard",.14)
func camera_step(dt:float,cut:=false):
	if shock.active and shock.beat==10:
		yaw=player.rotation.y
	elif locked and tech_kind!=2 and not flight.active:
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
	if special.kind:
		var span:=sin(PI*float(special.clock)/special.LENGTH[special.kind])
		if special.kind==1:
			to+=span*(Vector3.UP*2.95-fwd*1.8)
			wide+=span*13.
	if flight.active:
		# Keep a stable world-space orbit while ST reverses direction between foes.
		var turn:=flight_axis.rotated(Vector3.UP,(flight.section-1.+flight.beat_in_section*.125)*.76)
		var dest:Vector3=flight.target.aim(1.1) if is_instance_valid(flight.target) else pivot
		var separation:Vector3=dest-pivot
		var lead:Vector3=separation.limit_length(5.6)*.34
		var swing:=sin(PI*flight.phase)
		var push:=smoothstep(0.,.72,flight.phase)*(1.-smoothstep(.77,1.,flight.phase))
		sight=pivot+lead
		sight.y-=.29
		# Damp the up-down kick arc and keep the launch point in view.
		var lag:Vector3=(flight.origin-player.position).limit_length(3.1)
		sight+=lag*.27
		to=sight+turn*(5.1+.39*lead.length()-.51*push)+Vector3.UP*(2.28+.54*swing+.53*lead.length())
		wide=57.+5.*swing+(4. if flight.finale else 0.)
	elif shock.active and not shock.retry_beat:
		var framing=shock.camera(to,sight,wide)
		to=framing[0]
		sight=framing[1]
		wide=framing[2]
	elif tech_kind and is_instance_valid(tech_target):
		var focus_point:Vector3=(tech_target.position+player.position)*.5+Vector3.UP*.90
		if tech_kind==2:
			var arc:=sin(PI*clampf((tech_frame-20.)/40.,0.,1.))
			focus_point.y+=.48*arc
			wide+=6.*arc
		var focus_mix:=smoothstep(0.,7.,tech_frame)
		to=to.lerp(focus_point+right*3.28-fwd*1.35+Vector3.UP*.61,focus_mix)
		sight=sight.lerp(focus_point,focus_mix)
	elif is_instance_valid(riposte_target) and riposte_time>0.:
		# Carry the cut to the side of the punch, leaving room for a dodge.
		var elapsed:float=riposte_target.attack
		var blend:=smoothstep(0.,.16,elapsed)*(1.-smoothstep(.72,1.14,elapsed))
		blend*=1.-smoothstep(2.1,3.4,gap(riposte_target))
		var center:Vector3=pivot.lerp(riposte_target.aim(1.10),.52)
		var axis:Vector3=flat(riposte_target.position-player.position).normalized()
		var shoulder:Vector3=axis.cross(Vector3.UP)
		var dolly:=smoothstep(.14,.47,elapsed)
		to=to.lerp(center+shoulder*(3.36-.44*dolly)-axis*1.26+Vector3.UP*(.52-.37*dolly),blend)
		sight=sight.lerp(center,blend)
		wide=lerpf(wide,49.,blend)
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
	if pursuit_weight>0.:
		# Camera motion follows real time so that a held beat still has parallax.
		var drift:=pursuit_weight*sin(pursuit_wall*1.26)
		to+=right*drift*.16+Vector3.UP*drift*.045
		wide-=pursuit_weight*2.4
	var recovery:=maxf(0.,impulse_recoil-impulse)*camera_impact_scale
	to+=kick*(fwd*.155+right*(.067 if leg_impact else .037)*impact_side+Vector3.UP*(.018-.061*climb))-recovery*(fwd*.103+right*.035*impact_side-Vector3.UP*.023*climb)
	var roll:float=shock.roll+kick*(.014 if leg_impact else .008)*impact_side
	if flight.active:roll=.046*camera_impact_scale*sin(flight.beat_in_section*PI*.5)
	var wall:=dt/maxf(tempo,.00001) if not cut else dt
	var eye:Vector3=lens.frame(self,pivot,to,sight,wide-1.56*kick+.55*recovery,roll,wall,cut,flight.active)
	var focus_enemy=flight.target if flight.active else (shock.target if shock.active else (tech_target if tech_kind else (target if move else locked)))
	lens.show_fighters(self,eye,pivot,focus_enemy)
