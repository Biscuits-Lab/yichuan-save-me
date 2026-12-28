extends Node3D

const INTRO_DURATION:=1.6
var intro_left:=0.
const PearBoss=preload("res://code/pear_boss.gd")
const Pear=preload("res://code/pear_moves.gd")
@export var boss_scene:PackedScene

const MAX_LIFE:=150.0
var show_table:=true
const WALK:={"W":KEY_W,"A":KEY_A,"S":KEY_S,"D":KEY_D}
const BUTTONS:={KEY_G:JOY_BUTTON_X,KEY_J:JOY_BUTTON_Y,KEY_K:JOY_BUTTON_A,KEY_M:JOY_BUTTON_B,
	KEY_SHIFT:JOY_BUTTON_LEFT_SHOULDER,KEY_Z:JOY_BUTTON_LEFT_SHOULDER,KEY_F:JOY_BUTTON_RIGHT_SHOULDER,
	KEY_SPACE:JOY_BUTTON_TOUCHPAD,KEY_V:JOY_BUTTON_DPAD_RIGHT,
	KEY_LEFT:JOY_BUTTON_DPAD_LEFT,KEY_RIGHT:JOY_BUTTON_DPAD_RIGHT,
	KEY_UP:JOY_BUTTON_DPAD_UP,KEY_DOWN:JOY_BUTTON_DPAD_DOWN}
const SHORTCUTS:={KEY_H:"H",KEY_N:"N",KEY_L:"L",KEY_C:"C",KEY_R:"R"}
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
const BPM:=140.
const MUSIC_DB:=-11.0
const BEAT_SEC:=60.0/BPM
const DOWNBEAT:=.015
var music_time:=0.
var music_on:=true
var music:=AudioStreamPlayer.new()
var latency:=0.
var loop_base:=0.
var audio_pos:=0.
var audible_clock:=false
@export var enemies_attack:=true
@export var auto_music:=true
@export var auto_burst:=true
@export_range(.05,1.,.05) var normal_damage_scale:=.10
const MUSIC_HITS:=3
var rhythm_hits:=0
var needs_break:=false
var rhythm_time:=0.
var music_target
var riposte_target
var riposte_time:=0.
const PARRY_WINDOW:=.14
var riposte_due:=0.
var counter_source
var counter_deadline:=0.
var counter_evade:=false
var counter_clean:=false
var guarding:=false
var evade_time:=0.
var evade_cooldown:=0.
var defense_text:=""
var defense_t:=0.
var tech_kind:=0
var tech_frame:=0
var tech_target
var drop_queued:=false
var drop_active:=false
var drop_next:=false
const THROW_RADIUS:=2.75
const THROW_RECHARGE:=1.6
var throw_cd:=0.
var throw_target
var throw_counter:=false
var throw_perfect:=false
var throw_landed:=false
var throw_victims:=0
var throw_requested:=false
var throw_axis:=Vector3.ZERO
var throw_view_side:=Vector3.ZERO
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

var pad=DualPad.new()
var flight=preload("res://code/beat_flight.gd").new()
var lens=preload("res://code/fight_camera.gd").new()
var flight_axis:=Vector3.BACK
var slam=preload("res://code/sky_slam.gd").new()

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
var run_score:float:
	get:return style.total()
var perfect_mode:=false
var assisted:=false
var shatter=preload("res://code/shatter.gd").new()
var sss_fx=preload("res://code/sss_fx.gd").new()
var run_best:=0
var run_time:=0.0
var high_score:=0.
var grade:=""
var new_record:=false
const Foe=preload("res://code/foe.gd")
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
const STROLL_SPEED:=1.26
const RETREAT_SPEED:=.96
var walk_sound:=0.0
var sparks:Array=[]
var paused:=false
var help:=false
var forced_input:=Vector2.ZERO
var testing:=false
var shot:=0.0
var camera_cut:=false
var floor_time:=0.0

func toggle_music():
	music_on=not music_on
	music.volume_db=MUSIC_DB if music_on else -80.
	if not music_on:pad.stop_music_rumble()

func setup_music():
	music.name="BEEF"
	music.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
	music.process_mode=Node.PROCESS_MODE_PAUSABLE
	add_child(music)
	var song:AudioStreamMP3=load("res://audio/ElvisMade - BEEF.mp3")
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
	for name_key in WALK:
		var ev:=InputEventKey.new()
		ev.physical_keycode=WALK[name_key]
		bind_key(name_key,ev)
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
	slam.game=self
	lens.setup(stage)
	pad.setup(self)
	post.set_shader_parameter("grade",print_strength)
	fx.process_mode=Node.PROCESS_MODE_PAUSABLE
	add_child(fx)
	fx.setup(self)
	add_child(sss_fx)
	add_child(shatter)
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

func skip_intro():
	intro_active=false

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
	intro_left=0.
	slam.reset()
	flight.reset()
	if paused:menu(false)
	if challenge:route=0
	end_tech()
	throw_cd=0.
	throw_requested=false
	throw_victims=0
	throw_landed=false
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
	needs_break=false
	rhythm_hits=0
	rhythm_time=0.
	riposte_time=0.
	riposte_target=null
	riposte_due=0.
	counter_source=null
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
	sss_fx.clear()
	shatter.clear()
	sfx.reset_combat()
	hero.cover(false,1.)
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
	walk_sound=0.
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
		guarding=false
		pad.reset()
	else:pad.stop_rumble()
	paused=enabled
	help=show_help
	get_tree().paused=enabled
	if pad.real_session and (enabled or not OS.has_feature("web")):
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
	sfx.reset_combat()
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
	if event is InputEventMouseMotion:
		if not paused and not locked and not shock.active and not flight.active and intro_left<=0.:
			yaw-=event.relative.x*.0026
			pitch=clampf(pitch+event.relative.y*.002,-.14,.53)
		return
	if event is InputEventKey and (event.echo or (event.pressed and (event.alt_pressed or event.ctrl_pressed or event.meta_pressed))):return
	if (paused or end) and event.is_pressed() and not event.is_echo():
		if (event is InputEventKey and event.keycode==KEY_BACKSPACE) or (event is InputEventJoypadButton and event.button_index in [JOY_BUTTON_TOUCHPAD,JOY_BUTTON_BACK]):
			get_viewport().set_input_as_handled()
			get_tree().paused=false
			Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
			get_tree().change_scene_to_file("res://Start.tscn")
			return
	if pad.dispatch(event):
		get_viewport().set_input_as_handled()
		return
	var code:int
	if event is InputEventMouseButton:
		if paused:return
		if OS.has_feature("web") and event.pressed and Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
		code={MOUSE_BUTTON_LEFT:KEY_G,MOUSE_BUTTON_RIGHT:KEY_K,MOUSE_BUTTON_MIDDLE:KEY_Q,
			MOUSE_BUTTON_WHEEL_UP:KEY_TAB,MOUSE_BUTTON_WHEEL_DOWN:KEY_TAB}.get(event.button_index,0)
	elif event is InputEventKey:
		code=event.physical_keycode if event.physical_keycode else event.keycode
	else:return
	if not code:return
	get_viewport().set_input_as_handled()
	if event.pressed:
		match code:
			KEY_ESCAPE:menu(not paused);return
			KEY_F1:menu(not help,not help);return
			KEY_F2:
				perfect_mode=not perfect_mode
				if perfect_mode and not end:assisted=true
				hud.queue_redraw()
				return
			KEY_F3:show_table=not show_table;hud.queue_redraw();return
			KEY_F4:$Post.visible=not $Post.visible;return
			KEY_F5:reset_round(trial);return
			KEY_F6:toggle_music();hud.queue_redraw();return
			KEY_I:
				if paused:enemies_attack=not enemies_attack;hud.queue_redraw()
				return
			KEY_ENTER,KEY_KP_ENTER:
				if not paused and not shock.active and intro_left<=0.:circuit.enter()
				return
			KEY_T:
				if not paused and not route and not shock.active:reset_round(true)
				return
	if paused or end or intro_left>0.:return
	if pad.active:
		if not event.pressed:return
		pad.reset()
		pad.active=false
	if code in WALK.values():return
	if BUTTONS.has(code):
		# Keyboard and pad share the same release, chord, hit-stop and QTE paths.
		pad.button_input(BUTTONS[code],event.pressed)
		return
	if not event.pressed or tech_kind or slam.active:return
	if code in [KEY_B,KEY_U]:
		pad.trigger_input(code==KEY_B)
		return
	if code==KEY_X:
		start_burst(false,true)
		return
	if shock.active or flight.active or counter_source!=null:return
	match code:
		KEY_TAB:command("next")
		KEY_Q:command("lock")
		_:
			if SHORTCUTS.has(code):pad.press(SHORTCUTS[code])

# F2 changes judgement, not the beat clock. Leave unprompted moves alone.
func assist_press():
	if shock.retry_beat:throw_reply(false)
	else:shock.handle("G")

func register_hit(clean:=false,source:=Style.NORMAL,id:=-1,corrected:=false):
	if end:return
	chain+=1
	chain_t=combo_grace
	best=maxi(best,chain)
	style.hit(clean or perfect_mode,source,id,corrected)
	circuit.hit()

func break_chain(hurt:=false,after_miss:=false):
	if end or (chain<=0 and not hurt):return
	style.broken(hurt,chain,after_miss)
	chain=0
	chain_t=0.

# All attack types share the SSS damage and impact effect.
func deal(bot,power:float,id:int,reaction:String,dir:Vector3,point:Vector3,finisher:=false):
	if bot.down:return
	var damage:float=power*style.damage_scale()
	if style.tier==7:sss_fx.flash(point,dir,style.last_perfect)
	bot.take(damage,id,reaction,dir,finisher)
	sfx.impact(id,finisher)

func flat(v:Vector3)->Vector3:
	return Vector3(v.x,0,v.z)

func gap(e)->float:
	return flat(e.global_position-player.global_position).length()

func can_see(e)->bool:
	var query=PhysicsRayQueryParameters3D.create(player.global_position+Vector3.UP*1.10,e.aim(1.15),1)
	return get_world_3d().direct_space_state.intersect_ray(query).is_empty()

func forward()->Vector3:
	return Vector3.FORWARD.rotated(Vector3.UP,yaw)

func move_axis()->Vector2:
	if pad.active:return pad.move_axis()
	return forced_input if testing else Input.get_vector("st_A","st_D","st_W","st_S")

func direction()->Vector3:
	var axis:=move_axis()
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
	var clean:bool=not shock.queued_tap and absf(shock.beat_left())<=shock.beat_window() if shock.active else cue_progress()>=.3 and cue_progress()<=.82
	clean=clean or perfect_mode or (shock.active and shock.assisted_tap)
	cue=""
	tally+=1
	circuit.earn(9.0 if clean else 4.0)
	if clean:life=minf(MAX_LIFE,life+3)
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
		pose("DL" if move_axis().x<0. else "DR",.038,1.3,true)
		fx.scuff(player.position,player.basis.x,.78)

func defended(evade:bool):
	pad.throw_tap=0.
	defense_t=.7
	defense_text="闪避成功" if evade else "格挡成功"
	var point:Vector3=player.position+Vector3.UP*1.34-player.basis.z*.4
	fx.contact(point,false,-1. if evade else 1.)
	add_ink(point,false,1.)
	impulse=.26 if evade else .48
	pad.buzz(.62 if evade else .48,.12 if evade else .82,.07 if evade else .094)
	circuit.earn(12.)
	if not evade:
		sfx.block()
		pose("Guard",.04,1.,true)

func trigger_drop():
	if paused or end or tech_kind or stun>0. or shock.active:return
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

const ENTRY_RANGE:=3.25
func entry_ready(bot)->bool:
	return is_instance_valid(bot) and not (bot.down or bot.emerging or bot.bound) and (not needs_break or bot.execution>=1.) and gap(bot)<=ENTRY_RANGE and absf(player.position.y-bot.position.y-bot.air)<1.6 and can_see(bot)

func music_candidate():
	# Respect a deliberate close lock. A broken bystander cannot lend it posture.
	if entry_ready(locked):return locked
	if needs_break and is_instance_valid(locked) and not locked.down and gap(locked)<=ENTRY_RANGE and can_see(locked):return null
	if entry_ready(target):return target
	var best
	for bot in foes:
		if entry_ready(bot) and (not best or gap(bot)<gap(best)):best=bot
	return best

func combo_special(kind:int)->bool:
	if kind not in [2,3] or paused or end or intro_active or life<=0. or tech_kind or shock.active or flight.active or slam.active or stun>0. or dash:return false
	var bot=music_candidate()
	if not bot:
		pad.buzz(.08,.18,.042)
		return false
	music_target=bot
	set_guard(false)
	enter_music(kind)
	return shock.active

func grabbable(foe)->bool:
	return is_instance_valid(foe) and not foe.down and not foe.bound and not foe.emerging and foe.air<=.10 and gap(foe)<=2.45 and absf(player.position.y-foe.position.y)<=.8 and can_see(foe)

func quick_throw()->bool:
	if paused or end or intro_active or life<=0. or throw_cd>0. or tech_kind or shock.active or music_target!=null or flight.active or slam.active:return false
	if stun>0. or stop>0. or dash or move or floor_time<=0. or player.velocity.y>1.:return false
	var bot=locked
	if not grabbable(bot):
		bot=null
		for foe in foes:
			if grabbable(foe) and (bot==null or gap(foe)<gap(bot)):bot=foe
	if not bot:return false
	return begin_tech(2,bot,false,false,direction())

func throw_receiver(victim,axis:Vector3):
	var chosen
	var best_cost:=INF
	var aimed:=axis.length()>.26
	var bearing:=axis.normalized()
	for foe in foes:
		if foe==victim or foe.down or foe.bound or foe.emerging or foe.air>1.65:continue
		var lane:=flat(foe.position-player.position)
		var dist:=lane.length()
		if dist>22. or dist<.15 or not can_see(foe):continue
		var cost:=dist
		if aimed:cost+=34.*(1.-bearing.dot(lane/dist))
		if cost<best_cost:
			chosen=foe
			best_cost=cost
	return chosen

# Place the two bodies beside one another. A short throw carries through the
# receiver. A long throw lands on the near side. Sample the actual deck.
func toss_point(foe)->Vector3:
	var axis:=flat(foe.position-player.position)
	var along:=axis.normalized()
	# Slide the aim point around a charging foe rather than snapping it
	# from the far side to the near side as they cross three metres.
	var arc:=PI*smoothstep(2.55,3.45,axis.length())
	var point:Vector3=foe.position+along.rotated(Vector3.UP,arc)*.66
	var query:=PhysicsRayQueryParameters3D.create(point+Vector3.UP*1.15,point-Vector3.UP*1.6,1)
	var floor_hit:=get_world_3d().direct_space_state.intersect_ray(query)
	if floor_hit.is_empty() or absf(point.x)>20.3 or absf(point.z)>27.2 or absf(floor_hit.position.y-foe.position.y)>.65:return foe.position
	return floor_hit.position

func begin_tech(kind:int,bot,caught:bool,clean:bool,axis:Vector3)->bool:
	cancel_attack()
	clear_riposte()
	pad.discard()
	guarding=false
	evade_time=0.
	throw_landed=false
	throw_counter=caught
	throw_perfect=clean
	throw_victims=0
	throw_target=null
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
		# Keep the attacker within reach of the suspended follow-up.
		throw_target=null if shock.challenge else throw_receiver(bot,axis)
		bot.charging=false
		bot.air=0.
		bot.vy=0.
		bot.rig.position.y=0.
		bot.velocity=Vector3.ZERO
		shoulder_throw.start(self,bot,toss_point(throw_target) if throw_target!=null else null)
		var travel:=flat(shoulder_throw.destination-player.position).normalized()
		throw_view_side=travel.cross(Vector3.UP)
		# Choose the side closest to the incoming shot once, then stay on
		# that side when a running target crosses the player's forward axis.
		if throw_view_side.dot(cam.position-player.position)<0.:throw_view_side=-throw_view_side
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
	throw_target=null
	throw_counter=false
	throw_perfect=false
	tech_kind=0
	tech_frame=0

func tech_step(dt:float):
	if not is_instance_valid(tech_target) or end:
		end_tech()
		return
	tech_frame+=1
	player.velocity=Vector3.ZERO
	if tech_kind==2:
		if is_instance_valid(throw_target) and not throw_target.down and shoulder_throw.frame<shoulder_throw.launch_frame:
			shoulder_throw.retarget(toss_point(throw_target))
		shoulder_throw.advance(dt)
		if shoulder_throw.active:return
	else:
		if tech_frame<13:
			player.velocity=-player.basis.z*clampf((gap(tech_target)-1.05)*20.,0.,10.)
		if tech_frame==14:
			tech_impact(tech_target,3)
			for foe in foes:
				if foe!=tech_target and not foe.down and gap(foe)<2.22 and can_see(foe):
					deal(foe,4.8*normal_damage_scale,11,"Sweep",flat(foe.position-player.position).normalized(),foe.aim(.33))
					foe.knock_flat()
					if foe.down:credit(foe)
		if tech_frame<40:return
	end_tech()
	pose("Guard",.12)

func tech_impact(bot,kind:int):
	if not is_instance_valid(bot) or bot.down:return
	var heavy:=kind==2
	if heavy:
		if throw_landed:return
		throw_landed=true
		throw_cd=THROW_RECHARGE
		throw_victims=1
	bot.bound=false
	var point:Vector3=bot.aim(.21 if heavy else .33)
	register_hit(heavy and throw_perfect,Style.COUNTER if throw_counter else Style.NORMAL,-2 if heavy else -3)
	var scale_hit:=1. if throw_counter else normal_damage_scale
	var power:=((5. if throw_perfect else 3.6) if heavy else 5.2)*scale_hit
	deal(bot,power,4 if heavy else 11,"Crush" if heavy else "Sweep",-player.basis.z,point)
	bot.knock_flat()
	contacts+=1
	history.append("ShoulderThrow" if heavy else "LegSweep")
	if history.size()>64:history.pop_front()
	if heavy:
		var center:Vector3=bot.position
		bot.advect=Vector3.ZERO
		fx.shock(center,THROW_RADIUS)
		fx.scuff(center,-player.basis.z,1.05)
		for other in foes:
			if other==bot or other.down or other.bound or other.emerging:continue
			var radial:=flat(other.position-center)
			var distance:=radial.length()
			if distance>THROW_RADIUS or absf(other.position.y+other.air-center.y)>1.5:continue
			var ray:=PhysicsRayQueryParameters3D.create(center+Vector3.UP*.45,other.aim(.62),1)
			if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():continue
			var away:=radial.normalized() if distance>.02 else -player.basis.z
			var falloff:=1.-smoothstep(.75,THROW_RADIUS,distance)
			var contact:Vector3=other.aim(.75)
			deal(other,lerpf(.75,2.6,falloff)*scale_hit*(1.22 if throw_perfect else 1.),4,"Crush",away,contact)
			other.release_brace()
			other.knock_flat()
			other.advect=away*lerpf(1.9,4.1,falloff)
			fx.contact(contact,false,-1.)
			throw_victims+=1
		reactions.react(bot,4,false,true,true)
	else:fx.shock(bot.position,1.38)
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
	return not end and not shock.active and life>0 and locked!=null and not locked.down and not move and not dash and not stun and floor_time>0 and rush_cd<=0 and gap(locked)<=8.75 and absf(locked.position.y-player.position.y)<1.03 and can_see(locked)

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
	if intro_left>0.:return
	if shock.active and shock.handle(key):return
	if tech_kind:return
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
		elif key=="J":id=4
		elif key=="K":id=12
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
	if intro_left>0.:return
	if shock.active and shock.handle(key):return
	if tech_kind:return
	if end or life<=0 or paused:return
	if key in ["lock","middle"]:
		locked=pick() if not locked else null
		if move:redirect=locked if locked!=target else null
		return
	if key in ["next","previous","switch"]:
		switch_target(-1 if key=="previous" else 1)
		return
	if stun>0:return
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
	register_hit(false,Style.NORMAL,move)
	stop=pause*hit_stop_scale+(.016 if ability else .0)
	if hero.has_method("seek_frame"):hero.seek_frame(float(frame)*(21./26. if air_form and move==4 else 1.))
	hero.set_frozen(true)
	impulse=clampf(.45+pause*6,.62,1.23)
	impact_side=-1 if move in [2,12] or second else 1
	contact_world=target.aim(height)-fwd*.25
	flash=1.0 if ability or pause>=.09 else (.63 if move in [6,8,15] else .22)
	impulse_recoil=impulse
	sfx.cue(sound,.92 if pause>=.09 else .81,1.12 if move==15 or (move==14 and not second) else 1.)
	pad.contact(move,second,ability)
	# Count landed attack contacts, never the number of enemies touched.
	if auto_music and not shock.active and not end:
		if needs_break:
			# After taking a counter the opener is gated by one opponent's
			# posture. Alternating between targets cannot pool their gauges.
			if target.execution+target.pressure(move)>=1.:music_target=target
		else:
			rhythm_time=combo_grace
			rhythm_hits=mini(MUSIC_HITS,rhythm_hits+1)
			if rhythm_hits>=MUSIC_HITS:music_target=target
	var knocked:=false
	for e in victims:
		var point:Vector3=e.aim(height)-fwd*.28
		add_ink(point,pause>=.09,impact_side)
		fx.contact(point,pause>=.09 or move==8 or ability,impact_side)
		var damage:=power*normal_damage_scale*(1.35 if burst_time>0 else 1.0)*(1.18 if ability else 1.)
		deal(e,damage,move,reaction,fwd,point)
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

func enter_music(request:=0):
	var bot=music_target
	clear_meter()
	if not is_instance_valid(bot) or bot.down or end or shock.active or gap(bot)>3.65 or not can_see(bot):return
	var style_id:=request if request else (2 if move>=11 or move in [6,7,9] else 3)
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
	throw_requested=false
	if is_instance_valid(riposte_target):
		riposte_target.attack=0.
		riposte_target.lunge=false
	riposte_target=null
	riposte_time=0.
	riposte_due=0.
	counter_source=null

# A fresh shoulder edge is tied to one specific swing. Holding an old guard
# can still block, but cannot automatically throw each subsequent attacker.
# Normal attacks and rhythm replies have one shared contact time. Each
# Milk Frog move has its own timing, with a separate window per palm.
func counter_window(bot)->float:
	if bot is PearBoss and bot!=riposte_target and Pear.TABLE.has(bot.current):
		var beats:Array=Pear.TABLE[bot.current].beats
		return float(beats[bot.beat]) if bot.beat<beats.size() else 0.
	return .47

func prepare_counter(evade:bool)->bool:
	if paused or end or life<=0. or tech_kind or stun>0. or flight.active or slam.active:return false
	if counter_source!=null:return true
	var source=riposte_target if shock.challenge else null
	if not source:
		if shock.active or not enemies_attack or floor_time<=0.:return false
		for bot in foes:
			if bot.down or bot.bound or bot.emerging or bot.attack<=0. or bot.attack>=counter_window(bot):continue
			if gap(bot)>(4.6 if bot.lunge or (bot is PearBoss and bot.current=="Belly") else 2.55) or not can_see(bot):continue
			if not source or bot.attack>source.attack:source=bot
	if not source or source.attack>=counter_window(source):return false
	counter_source=source
	# The belly only connects once it reaches the player inside the active
	# interval. Latch the chosen beat so a missed palm cannot carry to the next.
	counter_deadline=counter_window(source)
	if source is PearBoss and source.current=="Belly" and source!=riposte_target:
		counter_deadline=Pear.TABLE.Belly.close
	counter_evade=evade
	var remaining:float=riposte_due-music_time if shock.challenge else (counter_window(source)-source.attack)/(source.attack_rate if source is PearBoss else 1.)
	counter_clean=perfect_mode or absf(remaining)<=PARRY_WINDOW
	throw_axis=direction()
	pad.discard()
	cancel_attack()
	dash=0
	player.velocity.x=0.
	player.velocity.z=0.
	face(source.position)
	if evade:
		pose("DL" if move_axis().x<0. else "DR",.038,1.1,true)
		fx.scuff(player.position,player.basis.x,.78)
		pad.buzz(.45,.08,.048)
	else:
		pose("Guard",.038,1.,true)
		pad.buzz(.25,.35,.05)
	return true

func throw_reply(evade:bool):
	if paused or end or not shock.retry_beat or not is_instance_valid(riposte_target):return
	if riposte_target.attack>=.47 or stun>0. or throw_requested:return
	if shock.challenge:
		prepare_counter(evade)
		return
	counter_evade=evade
	throw_requested=true
	throw_perfect=perfect_mode or absf(riposte_due-music_time)<=PARRY_WINDOW
	throw_axis=direction()
	try_counter_throw()

func try_counter_throw():
	if not throw_requested:return
	var source=riposte_target
	if not shock.retry_beat or not is_instance_valid(source) or source.down or source.bound or source.attack>=.47:
		throw_requested=false
		return
	if source.air>.02 or floor_time<=0. or gap(source)>2.65 or absf(source.position.y-player.position.y)>.75 or not can_see(source):return
	var clean:=throw_perfect
	var axis:=throw_axis
	defended(counter_evade)
	shock.finish()
	shock.reset()
	clear_riposte()
	clear_meter()
	pursuit_weight=0.
	pursuit_wall=0.
	reactions.clear()
	begin_tech(2,source,true,clean,axis)

func start_burst(automatic:=false,keyboard:=false)->bool:
	if intro_left>0.:return false
	if not automatic and not keyboard and not (pad.active and pad.held.has(JOY_BUTTON_LEFT_STICK) and pad.held.has(JOY_BUTTON_RIGHT_STICK)):return false
	if paused or end or life<=0. or intro_active or closing or slam.active or flight.active or tech_kind or stun>0.:
		return false
	if energy<100. or burst_time>0.:
		if not shock.active:
			verdict="能量不足"
			verdict_t=.55
		return false
	var bot=shock.target if shock.active else locked
	if not flight.can_catch(bot):bot=pick(60.)
	if not flight.can_catch(bot):return false
	if shock.active:shock.finish()
	clear_riposte()
	cancel_attack()
	set_guard(false)
	reactions.clear()
	panels.clear()
	evade_time=0.
	flight_axis=flat(cam.position-player.position).normalized()
	if flight_axis.length()<.5:flight_axis=player.basis.z
	circuit.activate()
	flight.start(bot)
	return flight.active

func warn_counter(bot,proactive:bool):
	clear_meter()
	if not is_instance_valid(bot) or bot.down or end or life<=0:return
	verdict="反击" if proactive else "断拍"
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
	counter_source=null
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
	if end or e.credited or not e.down or e.finishes<e.SEALS:return
	e.credited=true
	var away:=flat(e.position-player.position).normalized()
	shatter.queue_ko(e,-player.basis.z if away.is_zero_approx() else away)
	kills+=1
	if locked==e:locked=null
	if trial and chain>=2 and life<MAX_LIFE*.8:life=minf(MAX_LIFE*.8,life+15)
	if route:circuit.on_ko(e)
	if (route and kills>=circuit.TOTAL) or (trial and kills>=7):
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
	if (not trial and not route) or (not route and g>26) or shock.active or slam.active or bot.stagger>0:return false
	var closer:=0
	for other in foes:
		if other!=bot and not other.down and gap(other)<g-.02:closer+=1
	return closer<3

func interrupt():
	slam.reset()
	flight.reset()
	end_tech()
	shock.finish()
	special.reset()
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

func boss_contact(bot,clip:String,beat:int)->bool:
	if intro_left>0. or flight.active or slam.active or tech_kind or bot.dazed>0.:return false
	if not enemies_attack or life<=0 or shock.active or end or bot.down or bot.bound:return false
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
	if counter_source==bot:
		defended(counter_evade)
		begin_tech(2,bot,true,counter_clean,throw_axis)
		return true
	if evade_time>0. or guarding:
		defended(evade_time>0.)
		return true
	if dash>0 and dash<=18:
		if dash<11:
			perfect_dodge=true
			circuit.earn(23.)
			locked=bot
			sfx.cue("parry",.64)
		return true
	if stun>0:return true
	break_chain(true)
	interrupt()
	clear_meter()
	var damage:float=spec.damage[beat]
	life=maxf(life-damage,0)
	stun=spec.stun[beat]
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
	clear_riposte()
	clear_meter()
	hero.set_pace(1.)
	post.set_shader_parameter("pursuit",0.)
	post.set_shader_parameter("final_ink",0.)
	pad.reset()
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
		pad.reset()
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

func incoming(bot):
	if flight.active or slam.active or tech_kind==2:return
	if not enemies_attack and bot!=riposte_target:return
	var beat_reply:bool=shock.active and shock.retry_beat>0 and riposte_target==bot
	if life<=0 or (shock.active and not beat_reply) or end or gap(bot)>2.3 or not can_see(bot):return
	var facing:Vector3=-bot.basis.z
	if facing.dot(flat(player.position-bot.position).normalized())<.15:return
	if counter_source==bot:
		defended(counter_evade)
		begin_tech(2,bot,true,counter_clean,throw_axis)
		return
	if evade_time>0. or guarding:
		defended(evade_time>0.)
		return
	if dash>0 and dash<=18:
		if dash<11:
			perfect_dodge=true
			circuit.earn(23.0)
			locked=bot
			sfx.cue("parry",.64)
		return
	if player.position.y-bot.position.y>1.25 or stun>0:return
	life=maxf(life-(21 if bot==elite else 14),0)
	break_chain(true,beat_reply and not shock.challenge)
	interrupt()
	clear_meter()
	if beat_reply:
		needs_break=true
		for foe in foes:
			foe.execution=0.
			foe.dazed=0.
		shock.reset()
		reactions.clear()
		panels.clear()
		pursuit_weight=0.
		pursuit_wall=0.
		guarding=false
		verdict_t=0.
	player.velocity=facing*3.3
	stun=.34
	impulse=.89
	impact_side=-1
	pad.buzz(.28,.68,.105)
	sfx.cue("hurt",.8,.89)
	add_ink(player.position+Vector3.UP*1.19,false,1.)
	pose("Hit" if life>0 else "Down",.05,1,true)
	if life<=0:end=-1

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
	if flight.active or slam.active:return 1.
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
	sfx.advance(wall)
	if intro_left>0.:
		tick_intro(wall)
		pad._haptic_step(wall)
		return
	if music_target!=null and stop<=0.:enter_music()
	special.advance()
	evade_time=maxf(0.,evade_time-wall)
	evade_cooldown=maxf(0.,evade_cooldown-wall)
	defense_t=maxf(0.,defense_t-wall)
	if counter_source!=null:
		if not is_instance_valid(counter_source) or counter_source.down or counter_source.bound or counter_source.attack>=counter_deadline or (counter_source.attack<=0. and counter_source!=riposte_target):
			counter_source=null
	throw_cd=maxf(0.,throw_cd-wall)
	pad.advance(wall)
	if throw_requested:try_counter_throw()
	if flight.active:flight.update(wall)
	tempo=follow_tempo()
	var holding:=pursuing()
	if holding:pursuit_wall+=wall
	pursuit_weight=move_toward(pursuit_weight,1. if holding else 0.,wall*7.)
	dt*=tempo
	clock+=dt
	rhythm_time=maxf(0.,rhythm_time-dt)
	if rhythm_time<=0. and music_target==null:rhythm_hits=0
	if riposte_target!=null:
		riposte_time=maxf(0.,riposte_time-dt)
		if not is_instance_valid(riposte_target) or riposte_target.down or riposte_time<=0. or end:
			clear_riposte()
	style.step(wall)
	sss_fx.advance(wall)
	shatter.advance(wall)
	win_beat=maxf(win_beat-dt,0)
	circuit.step(dt,wall)
	if intro_left>0.:return
	attack_gate=maxf(attack_gate-dt,0)
	if not shock.active and not flight.active and not slam.active and not tech_kind and not circuit.intermission():chain_t=maxf(chain_t-dt,0)
	rush_cd=maxf(rush_cd-dt,0)
	dash_cd=maxf(dash_cd-dt,0)
	jump_t=maxf(jump_t-dt,0)
	verdict_t=maxf(verdict_t-dt,0)
	relay_t=maxf(relay_t-dt,0)
	relay_ready=maxf(relay_ready-dt,0)
	stun=maxf(stun-dt,0)
	if not chain_t:break_chain()
	life_lag=move_toward(life_lag,life,dt*45)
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
	var walking_ground:=false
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
	elif slam.active:
		slam.advance(dt)
	elif flight.active:
		flight.advance(dt)
	elif tech_kind:
		tech_step(dt)
	elif shock.active:
		if tick:shock.advance(dt)
	elif life<=0 or stun>0:
		player.velocity=player.velocity.move_toward(Vector3.ZERO,dt*12)
	elif counter_source!=null or (evade_time>0. and riposte_time>0. and not move):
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
		walking_ground=floor_time>0.
	var before_slide:Vector3=player.position
	if not was_stopped:
		player.velocity.y=maxf(player.velocity.y-19.0*dt,-28.0)
		player.velocity*=tempo
		player.move_and_slide()
		player.velocity/=tempo
		player.position.x=clampf(player.position.x,-20.5,20.5)
		player.position.z=clampf(player.position.z,-27.4,27.4)
		if player.position.y< -4:player.position=stage.player_spawn+Vector3.UP*.1
	# Travel already includes time scaling, collision sliding and arena limits.
	# Running a second tempo multiplier here would make the planted foot slip.
	if walking_ground:
		ground_step(flat(player.position-before_slide),wall)
	else:
		hero.set_pace(tempo)
	if not flight.active and not slam.active and not tech_kind:shock.animate_hero()
	hero.cover(guarding and not (move or dash or stun or tech_kind or flight.active or slam.active or end or (shock.active and not shock.retry_beat)),wall)
	for bot in foes:
		bot.step(dt)
		bot.sync_playback(tempo)
	if locked and not shock.active and not flight.active and not slam.active and not move and not tech_kind and not dash:face(locked.position)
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
		if flight.active:
			surge=minf(1.,burst_time*3.)*((.78 if flight.finale else .42)+.17*impulse)
		elif slam.active:
			surge=slam.accent()
		post.set_shader_parameter("surge",surge)
		if flash>0.01 and not cam.is_position_behind(contact_world):
			post.set_shader_parameter("epicenter",cam.unproject_position(contact_world)/get_viewport().get_visible_rect().size)
	hud.queue_redraw()

func locomotion(dt:float):
	var dir:=direction().limit_length() if not end else Vector3.ZERO
	var facing:=flat(locked.position-player.position).normalized() if locked else forward()
	# Keep the hero facing forward on a pull-back. A small dead band around
	# sideways stick travel prevents repeated 180° turns at the threshold.
	var retreat:=dir.normalized().dot(facing)<(-.24 if anim=="WalkBack" else -.42)
	var drive:=dir*(RETREAT_SPEED if retreat else STROLL_SPEED)
	for other in foes:
		if other.down or other.air>.35 or gap(other)>.86:continue
		var approach:=flat(other.position-player.position).normalized()
		drive-=approach*maxf(0,drive.dot(approach))
	player.velocity.x=move_toward(player.velocity.x,drive.x,dt*53)
	player.velocity.z=move_toward(player.velocity.z,drive.z,dt*53)
	if not locked and dir.length_squared()>.0001:
		var look:Vector3=-dir if retreat else dir
		player.rotation.y=lerp_angle(player.rotation.y,atan2(-look.x,-look.z),minf(1,dt*18))
	if not floor_time:pose("Jump",.16)

func ground_step(travel:Vector3,wall:float):
	var distance:=travel.length()
	if distance<.0001:
		if anim in ["Walk","WalkBack"]:walk_sound=0.
		pose("Guard",.12)
		hero.set_pace(tempo)
		return
	if locked:face(locked.position)
	var line:Vector3=player.basis.inverse()*(travel/distance)
	var next:="WalkBack" if line.z>(.07 if anim=="WalkBack" else .16) else "Walk"
	pose(next,.085 if anim in ["Walk","WalkBack"] else .115)
	var stride:float=hero.step_length(line)
	var cycle:float=hero.player.get_animation(next).length
	hero.set_pace(clampf(distance*cycle/(2.*stride*wall),0.,1.25))
	if walk_sound==0. and player.is_on_floor():fx.scuff(player.position,travel/distance,.38)
	walk_sound+=distance
	if walk_sound>=stride:
		walk_sound=fmod(walk_sound,stride)
		sfx.cue("step",.21)

func camera_step(dt:float,cut:=false):
	if shock.active and shock.beat==10:
		yaw=player.rotation.y
	elif locked and tech_kind!=2 and not flight.active and not slam.active:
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
	if route and (circuit.arriving or circuit.reveal>0.) and not slam.active and not move and not shock.active:
		# Angle the camera over ST's shoulder toward the new emergence fan,
		# including when a burst had taken the view to the other side.
		var toward:Vector3=circuit.entry_axis
		var shoulder:=toward.cross(Vector3.UP)
		var show:float=1. if circuit.arriving else smoothstep(0.,.52,circuit.reveal)
		var perspective:=pivot-toward*4.05+shoulder*1.20+Vector3.UP*1.62
		var group_focus:=pivot+toward*3.35+shoulder*.05-Vector3.UP*.47
		if flight.active:
			to=pivot-toward*5.1+Vector3.UP*2.28
			sight=pivot-Vector3.UP*.29
			wide=57.
		sight=sight.lerp(group_focus,show)
		to=to.lerp(perspective,show)
		wide=lerpf(wide,56.,show)
	elif slam.active:
		var shot_frame:Array=slam.camera(pivot)
		to=shot_frame[0]
		sight=shot_frame[1]
		wide=shot_frame[2]
	elif flight.active:
		var hit_shot:Array=flight.camera(pivot)
		to=hit_shot[0]
		sight=hit_shot[1]
		wide=hit_shot[2]
	elif shock.active and not shock.retry_beat:
		var framing=shock.camera(to,sight,wide)
		to=framing[0]
		sight=framing[1]
		wide=framing[2]
	elif tech_kind==2 and is_instance_valid(tech_target):
		var travel:Vector3=shoulder_throw.destination-player.position
		var distance:=flat(travel).length()
		var axis:=flat(travel).normalized()
		var p:float=shoulder_throw.release_progress
		var spread:=smoothstep(24.,48.,tech_frame)
		var windup:=smoothstep(6.,31.,tech_frame)*(1.-smoothstep(.14,.98,p))
		var victim_hip:Vector3=tech_target.rig.point("hips" if tech_target.champion else "pelvis")
		var focus_point:=pivot.lerp(victim_hip,.5+.14*p)
		focus_point.y+=.19*windup-.15*p
		var arrival:=smoothstep(.46,1.,p)
		var separation:=clampf(distance*.58,1.4,13.)*spread
		var dolly:=focus_point+throw_view_side*(3.52+separation*.74)-axis*(1.16+separation*.44)
		dolly+=Vector3.UP*(.77+.26*separation+.70*arrival)
		var enter:=smoothstep(0.,12.,tech_frame)
		to=to.lerp(dolly,enter)
		sight=sight.lerp(focus_point,enter)
		wide=lerpf(wide,50.+spread*8.+windup*4.,enter)
	elif tech_kind and is_instance_valid(tech_target):
		var focus_point:Vector3=(tech_target.position+player.position)*.5+Vector3.UP*.90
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
	if flight.active and not circuit.intermission():roll=.028*camera_impact_scale*impact_side*kick
	if slam.active:roll=.042*camera_impact_scale*sin(slam.phase*PI)
	var wall:=dt/maxf(tempo,.00001) if not cut else dt
	var eye:Vector3=lens.frame(self,pivot,to,sight,wide-1.56*kick+.55*recovery,roll,wall,cut,flight.active or slam.active)
	var focus_enemy=flight.target if flight.active else (shock.target if shock.active else (tech_target if tech_kind else (target if move else locked)))
	lens.show_fighters(self,eye,pivot,focus_enemy)
