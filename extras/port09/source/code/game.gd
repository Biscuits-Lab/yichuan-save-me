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
	KEY_SHIFT:JOY_BUTTON_RIGHT_SHOULDER,KEY_Z:JOY_BUTTON_RIGHT_SHOULDER,KEY_F:JOY_BUTTON_LEFT_SHOULDER,
	KEY_SPACE:JOY_BUTTON_TOUCHPAD,KEY_V:JOY_BUTTON_DPAD_RIGHT,
	KEY_LEFT:JOY_BUTTON_DPAD_LEFT,KEY_RIGHT:JOY_BUTTON_DPAD_RIGHT,
	KEY_UP:JOY_BUTTON_DPAD_UP,KEY_DOWN:JOY_BUTTON_DPAD_DOWN}
const SHORTCUTS:={KEY_H:"H",KEY_N:"N",KEY_L:"L",KEY_C:"C",KEY_R:"R",KEY_B:"B"}
const Moves=preload("res://code/moves.gd")
const Circuit=preload("res://code/circuit.gd")
const Surge=preload("res://code/surge_fx.gd")
var circuit=Circuit.new()
const Style=preload("res://code/style.gd")
var style=Style.new()
@export_group("追击节奏")
@export_range(2.2,4.,.05,"suffix:s") var combo_grace:=2.8
# The sound track is independent of combat timing.
const MUSIC_DB:=-11.0
var music_on:=true
var music:=AudioStreamPlayer.new()
@export var enemies_attack:=true
@export_range(.05,1.,.05) var normal_damage_scale:=.65
var guarding:=false
var dodge_buff:=0.
const DODGE_TIME:=2.
const DODGE_SCALE:=1.35
var string_step:=0
var mix_depth:=0
const HEAVY_HANDS:=["Hammer","SteelHook","PileDriver"]
const HEAVY_KICKS:=["Finish","TwistHeel","TwinWheel"]
var defense_text:=""
var defense_t:=0.
var tech_kind:=0
var tech_frame:=0
var tech_target
var drop_queued:=false
var drop_active:=false
var drop_next:=false
const THROW_RADIUS:=2.75
var throw_target
var throw_landed:=false
var throw_victims:=0
var throw_view_side:=Vector3.ZERO
var shoulder_throw
var intro_active:=false
var intro_age:=0.
var intro_rise:=0.
var getting_up:=false
var tempo:=1.
var action_fraction:=0.
var finishing_shot:=false
var reverse_cut:=false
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
	settings.set_value("controls","contact_rumble",contact_rumble)
	if settings.save(CONTROLS)!=OK:push_warning("Could not save controller settings")

func special_input(kind:int)->bool:
	if intro_left>0. or intro_active or tech_kind or shock.active:return false
	return special.begin(kind)

var pad=DualPad.new()
var flight=preload("res://code/beat_flight.gd").new()
var lens=preload("res://code/fight_camera.gd").new()
var flight_axis:=Vector3.BACK
var slam=preload("res://code/sky_slam.gd").new()

@export_group("手柄")
@export_range(0.,1.,.05) var rumble_strength:=1.0
@export_range(0.,1.,.05) var contact_rumble:=.80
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
	get:return style.meter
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
# Thresholds are measured after the radial stick dead zone.
const WALK_LIMIT:=.68
const RUN_ENTER:=.72
const RUN_EXIT:=.56
const RUN_SPEED:=4.8
const STRAFE_SPEED:=3.45
const BACK_RUN_SPEED:=2.75
const GUARD_SPEED:=.94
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

func setup_music():
	music.name="BEEF"
	music.process_mode=Node.PROCESS_MODE_PAUSABLE
	add_child(music)
	music.playback_type=AudioServer.PLAYBACK_TYPE_STREAM
	var song:AudioStreamOggVorbis=load("res://audio/BEEF_126.ogg")
	song.loop=true
	music.stream=song
	music.volume_db=MUSIC_DB
	if not testing or OS.get_cmdline_user_args().has("--music"):music.play()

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
			contact_rumble=clampf(float(settings.get_value("controls","contact_rumble",settings.get_value("controls","music_rumble",contact_rumble))),0.,1.)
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
	sfx.reset_combat()
	end_finishing_shot()
	special.reset()
	dodge_buff=0.
	string_step=0
	slam.reset()
	flight.reset()
	if paused:menu(false)
	if challenge:route=0
	end_tech()
	throw_victims=0
	throw_landed=false
	guarding=false
	defense_t=0.
	defense_text=""
	drop_active=false
	drop_queued=false
	drop_next=false
	win_beat=0
	shock.reset()
	post.set_shader_parameter("pursuit",0.)
	post.set_shader_parameter("final_ink",0.)
	post.set_shader_parameter("surge",0.)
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
		queued=0
		queued_ability=false
		drop_queued=false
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
		if not paused and not locked and not shock.active and not flight.active and not special.qte and intro_left<=0.:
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
	if not event.pressed or special.qte or tech_kind or slam.active:return
	if flight.active:
		if SHORTCUTS.has(code) or code==KEY_U:flight.tap()
		return
	if shock.active:return
	match code:
		KEY_TAB:command("next")
		KEY_Q:command("lock")
		KEY_X:start_burst(true)
		KEY_U:trigger_drop()
		_:
			if SHORTCUTS.has(code):pad.press(SHORTCUTS[code])

func register_hit(clean:=false,count:=1):
	if end or count<=0:return
	chain+=count
	chain_t=combo_grace
	best=maxi(best,chain)
	style.hit(clean or perfect_mode,count)
	circuit.hit()

func break_chain():
	if chain<=0 or end:return
	chain=0
	chain_t=0.
	style.broken()

# All attack types share the SSS damage and impact effect.
func deal(bot,power:float,id:int,reaction:String,dir:Vector3,point:Vector3,finisher:=false):
	if bot.down:return
	if finisher:
		var launched:bool=shock.active and shock.target==bot and not shock.spent and shock.clock==shock.marker
		var toss:bool=tech_kind==2 and tech_target==bot and not throw_landed
		if not (launched or toss) or not special.committed(bot,special.THROW if toss else shock.branch):return
	elif not bot.break_key.is_empty():return
	var damage:float=power*style.damage_scale()*(DODGE_SCALE if dodge_buff>0. else 1.)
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

func set_guard(held:bool):
	guarding=held and not paused and not end and not tech_kind and not intro_active and not shock.active
	if guarding:
		pad.buzz(.20,.27,.047)
		if not move and not dash:
			pose("Guard",.05)

func defended(evade:bool):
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
	if paused or end or tech_kind or stun>0. or shock.active or special.qte or special.cooldowns[special.DROP]>0. or dash:return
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

func begin_throw(bot)->bool:
	if not special.committed(bot,special.THROW) or bot!=special.candidate():return false
	cancel_attack()
	pad.discard()
	guarding=false
	relay_queued=false
	relay_t=0.
	counter=false
	action_fraction=0.
	throw_landed=false
	throw_victims=0
	throw_target=null
	locked=bot
	face(bot.position)
	tech_target=bot
	tech_kind=2
	tech_frame=0
	player.velocity=Vector3.ZERO
	bot.release_brace()
	bot.dazed=0.
	bot.advect=Vector3.ZERO
	bot.attack=0.
	bot.bound=true
	pad.buzz(.4,.3,.055)
	if not shoulder_throw:shoulder_throw=load("res://code/throw_move.gd").new()
	panels.cut("摔","SHOULDER THROW")
	throw_target=throw_receiver(bot,direction())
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
	return true

func end_tech():
	if tech_kind==2 and not throw_landed:special.cancel()
	if shoulder_throw and shoulder_throw.active:shoulder_throw.reset()
	if is_instance_valid(tech_target):tech_target.bound=false
	tech_target=null
	throw_target=null
	tech_kind=0
	tech_frame=0

func tech_step(dt:float):
	if not is_instance_valid(tech_target) or end:
		end_tech()
		return
	player.velocity=Vector3.ZERO
	if is_instance_valid(throw_target) and not throw_target.down and shoulder_throw.frame<shoulder_throw.launch_frame:
		shoulder_throw.retarget(toss_point(throw_target))
	shoulder_throw.advance(dt,tempo)
	tech_frame=shoulder_throw.frame
	if shoulder_throw.active:return
	end_tech()
	if not end:pose("Guard",.09)

func tech_impact(bot,kind:int):
	if flight.active:
		flight.throw_impact(bot)
		return
	if kind!=2 or throw_landed or not is_instance_valid(bot) or bot.down or tech_target!=bot:return
	throw_victims=1
	bot.bound=false
	var point:Vector3=bot.aim(.21)
	register_hit(special.lethal)
	deal(bot,bot.max_hp,4,"Crush",-player.basis.z,point,true)
	throw_landed=true
	if not bot.down:bot.knock_flat()
	contacts+=1
	history.append("ShoulderThrow")
	if history.size()>64:history.pop_front()
	var center:Vector3=bot.position
	bot.advect=Vector3.ZERO
	fx.shock(center,THROW_RADIUS)
	fx.scuff(center,-player.basis.z,1.05)
	for other in foes:
		if other==bot or other.down or other.bound or other.emerging or not other.break_key.is_empty():continue
		var radial:=flat(other.position-center)
		var distance:=radial.length()
		if distance>THROW_RADIUS or absf(other.position.y+other.air-center.y)>1.5:continue
		var ray:=PhysicsRayQueryParameters3D.create(center+Vector3.UP*.45,other.aim(.62),1)
		if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():continue
		var away:=radial.normalized() if distance>.02 else -player.basis.z
		var falloff:=1.-smoothstep(.75,THROW_RADIUS,distance)
		var contact:Vector3=other.aim(.75)
		deal(other,lerpf(.75,2.6,falloff),4,"Crush",away,contact)
		other.release_brace()
		other.knock_flat()
		other.advect=away*lerpf(1.9,4.1,falloff)
		fx.contact(contact,false,-1.)
		throw_victims+=1
	reactions.react(bot,4,false,true,true)
	fx.contact(point,true,1.)
	contact_world=point
	add_ink(point,true,-1.)
	impulse=1.21
	impulse_recoil=impulse
	flash=.83
	stop=(.059 if finishing_shot else .126)*hit_stop_scale
	hero.set_frozen(true)
	pad.buzz(.81,.98,.129)
	if bot.down:credit(bot)

func rush_available()->bool:
	return not end and not shock.active and life>0 and locked!=null and not locked.down and not move and not dash and not stun and floor_time>0 and rush_cd<=0 and gap(locked)<=8.75 and absf(locked.position.y-player.position.y)<1.03 and can_see(locked)

# Physical button positions resolve to moves in the current combo.
const OPEN={"G":1,"H":2,"J":4,"K":11,"L":12,"B":6,"N":13,"M":14}
const FOLLOW={
	1:[2,11,12,6,4,14], 2:[13,4,6,12,14], 3:[1,4,11,14], 11:[2,12,6,13,4,14],
	12:[1,4,11,13,6,14], 13:[1,11,14,4], 15:[2,12,4,13,14], 5:[2,13,6,11,14],
	4:[1,4,6,13,11,14], 14:[1,4,14,11], 6:[9,7,8,4,12], 9:[7,8,4,12], 7:[8,4,12]
}
# Buffer a stance change without shortening the current strike or skipping
# the second impact of a double hit. The link commits only after contact.
func queue_face(column:int)->bool:
	if not Moves.CHAINS.has(move) or air_form or dash or stun>0. or queued:return false
	if frame>=move_data()[2] and not confirmed:return true
	if target and (target.down or not target.break_key.is_empty()) and not redirect:return true
	queued=Moves.CHAINS[move][column]
	queued_ability=(move==4 and queued==11) or (move==13 and queued==14) or (move==14 and queued==4)
	return true

func direct(key:String):
	if intro_left>0.:return
	if special.qte:return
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
		var beat:int=move_data()[2]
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
	if special.qte:return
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
		if dash_cd<=0 and not dash and (not move or frame>=move_data()[4]) and (floor_time>0 or not air_dodge):
			cancel_attack()
			dash=1
			dodge_buff=DODGE_TIME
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
		if frame<maxi(3,int(move_data()[2])-5):return
		if frame>=move_data()[2] and not confirmed:return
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
	jump_t=0
	target=null
	redirect=null
	confirmed=false
	player.velocity.x=0
	player.velocity.z=0

func ground_drop()->bool:
	return move==4 and drop_active and not air_form

func move_data()->Array:
	return Moves.GROUND_DROP if ground_drop() else Moves.TABLE[move]

func strike(id:int,chosen=null,enhanced:=false):
	var prev:=move
	var old=target
	var from_ground:=not air_form and not drop_active
	var falling:bool=drop_next or (drop_queued and id==queued)
	var same_ground:bool=prev==id and id in [4,14] and not (air_form or drop_active or falling)
	cancel_attack()
	air_form=id in [4,12] and (prev in [6,7,9] or (not prev and floor_time<=0.))
	drop_active=falling or id==10
	string_step=(string_step+1)%3 if same_ground else 0
	# Start cooldowns on committed moves. Cancelling a queued input costs nothing.
	if drop_active:special.cooldowns[special.DROP]=special.DURATION[special.DROP]
	elif id in [6,9]:special.cooldowns[special.LIFT]=special.DURATION[special.LIFT]
	move=id
	var crossover:=from_ground and not (drop_active or air_form) and Moves.CHAINS.has(prev) and Moves.CHAINS.has(id) and ((prev>=11)!=(id>=11))
	mix_depth=mix_depth+1 if crossover else 0
	ability=enhanced or (mix_depth>=2 and id in [4,13,14])
	if ability or id==5:
		match id:
			11:panels.cut("扫","SWEEP",2)
			13:panels.cut("破","BREAK",2)
			14:panels.cut("旋","CYCLONE",1)
			8:panels.cut("坠","SPIKE",2)
			4:panels.cut("碎","CRATER",2)
			5:panels.cut("返","COUNTER",1)
			9:panels.cut("追","PURSUIT",1)
	var info=move_data()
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
	if ground_drop():stand=.86
	if target and gap(target)<=reach and not move in [7,8] and can_see(target):
		var step=gap(target)-stand
		if step>(.22 if prev>0 else .03):step_dist=step
	var clip:String=Moves.clip(prev,id)
	if ground_drop():clip=info[0]
	elif air_form and id==4:clip="Reap"
	elif not air_form:
		if not from_ground or not hero.player.has_animation(clip):clip=info[0]
		var authored:=clip
		if id==3:authored="FistBurst"
		elif id==4 and same_ground:authored=HEAVY_HANDS[string_step]
		elif id==13 and prev==12:authored="BreakThrust"
		elif id==14 and same_ground:authored=HEAVY_KICKS[string_step]
		if hero.player.has_animation(authored):clip=authored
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
	var data=move_data()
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
		var begin:=(9 if ground_drop() else 13) if move==4 else (3 if move in [9,10,15] else 0)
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
		var follow=target
		if redirect and not redirect.down and redirect.break_key.is_empty() and gap(redirect)<2.75 and can_see(redirect) and queued not in [7,8,9]:
			follow=redirect
		if confirmed and follow and not follow.down and follow.break_key.is_empty() and (queued!=9 or follow.air>0):
			strike(queued,follow,queued_ability)
			return
		queued=0
		pad.drop_link()
	if frame>=data[1]:
		cancel_attack()

func impact(power:float,sound:String,reaction:String,pause:float,height:float,second:bool):
	var fwd=-player.basis.z
	var radius:float=move_data()[5]
	var victims=[]
	var range_cos=.12 if move==14 else (.64 if move in [1,4] else .42)
	for e in foes:
		if e.down or not e.break_key.is_empty() or e.emerging or e.bound:continue
		if ground_drop():
			var center:Vector3=player.position+fwd*.70
			if e.position.distance_to(center)<=2.55 and e.air<1.35 and can_see(e):
				if e==target:victims.push_front(e)
				else:victims.append(e)
			continue
		if gap(e)>radius:continue
		if move in [9,10,15] and e!=target:continue
		if absf(player.position.y-e.position.y-e.air)>(2.15 if air_form or move in [7,8,9,10] else 1.35):continue
		if gap(e)>.2 and fwd.dot(flat(e.position-player.position).normalized())<range_cos:continue
		if can_see(e):
			if e==target:victims.push_front(e)
			else:victims.append(e)
	if victims.is_empty():
		if not second:
			queued=0
			pad.drop_link()
		return
	target=victims.front()
	confirmed=true
	contacts+=1
	register_hit()
	stop=pause*hit_stop_scale+(.016 if ability else .0)
	if hero.has_method("seek_frame"):hero.seek_frame(float(frame)*(21./26. if air_form and move==4 else 1.))
	hero.set_frozen(true)
	impulse=clampf(.45+pause*6,.62,1.23)
	impact_side=-1 if move in [2,12] or second else 1
	contact_world=target.aim(height)-fwd*.25
	if ground_drop():
		contact_world=player.position+fwd*.70+Vector3.UP*.09
		fx.scuff(contact_world,fwd,1.25)
		fx.shock(contact_world,2.55)
	flash=1.0 if ability or pause>=.09 else (.63 if move in [6,8,15] else .22)
	impulse_recoil=impulse
	sfx.cue(sound,.92 if pause>=.09 else .81,1.12 if move==15 or (move==14 and not second) else 1.)
	pad.contact(move,second,ability)
	var knocked:=false
	for e in victims:
		var point:Vector3=e.aim(height)-fwd*.28
		add_ink(point,pause>=.09,impact_side)
		fx.contact(point,pause>=.09 or move==8 or ability,impact_side)
		var damage:=power*normal_damage_scale*(1.35 if burst_time>0 else 1.0)*(1.18 if ability else 1.)
		if ground_drop() and e!=target:damage*=.65
		deal(e,damage,move,reaction,fwd,point)
		if drop_active and not e.down:e.knock_flat(ground_drop())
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

func start_burst(keyboard:=false)->bool:
	if special.qte or finishing_shot:return false
	if intro_left>0. or (not keyboard and (not pad.active or not pad.held.has(JOY_BUTTON_LEFT_STICK) or not pad.held.has(JOY_BUTTON_RIGHT_STICK))):return false
	if paused or end or life<=0. or intro_active or closing or slam.active or flight.active or tech_kind or stun>0.:
		return false
	if energy<100. or burst_time>0.:
		if not shock.active:
			verdict="能量不足"
			verdict_t=.55
		return false
	var bot=flight.first_target(shock.target if shock.active else locked)
	if not is_instance_valid(bot):return false
	if shock.active:shock.finish()
	cancel_attack()
	set_guard(false)
	reactions.clear()
	panels.clear()
	flight_axis=flat(cam.position-player.position).normalized()
	if flight_axis.length()<.5:flight_axis=player.basis.z
	circuit.activate()
	flight.start(bot)
	return flight.active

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
	return closer<(mini(5,2+wave) if route else 3)

func interrupt():
	end_finishing_shot()
	special.cancel()
	slam.reset()
	flight.reset()
	end_tech()
	shock.finish()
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
	if intro_left>0. or special.qte or flight.active or slam.active or tech_kind or bot.dazed>0.:return false
	if not enemies_attack or life<=0 or shock.active or end or bot.down or bot.bound or bot.hp<=0.:return false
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
	if guarding and not move and not dash and not stun:
		bot.daze(1.4)
		defended(false)
		return true
	if dash>0 and dash<=18:
		if dash<11:
			perfect_dodge=true
			circuit.earn(23.)
			locked=bot
			sfx.cue("parry",.64)
		return true
	if stun>0:return true
	interrupt()
	break_chain()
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
	if special.qte or flight.active or slam.active or tech_kind==2 or bot.dazed>0.:return
	if not enemies_attack or not bot.break_key.is_empty() or life<=0 or shock.active or end or gap(bot)>2.3 or not can_see(bot):return
	var facing:Vector3=-bot.basis.z
	if facing.dot(flat(player.position-bot.position).normalized())<.15:return
	if guarding and not move and not dash and not stun:
		bot.daze(1.4)
		defended(false)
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
	interrupt()
	break_chain()
	player.velocity=facing*3.3
	stun=.34
	impulse=.89
	impact_side=-1
	pad.buzz(.28,.68,.105)
	sfx.cue("hurt",.8,.89)
	add_ink(player.position+Vector3.UP*1.19,false,1.)
	pose("Hit" if life>0 else "Down",.05,1,true)
	if life<=0:end=-1

# Local time ramp. The HUD, QTE deadlines, camera and audio keep wall time.
func begin_finishing_shot():
	finishing_shot=true
	reverse_cut=false
	action_fraction=0.
	panels.portrait(tech_kind==2)

func end_finishing_shot():
	finishing_shot=false
	reverse_cut=false
	action_fraction=0.
	tempo=1.

func advance_shot():
	if not finishing_shot:return
	var tossing:=tech_kind==2 and not throw_landed
	var kicking:bool=shock.active and not shock.spent and not shock.beat
	if not tossing and not kicking:
		end_finishing_shot()
		return
	var mark:float=shoulder_throw.sample if tossing else shock.clock+action_fraction
	if tossing:
		# The hips lift, the opponent rolls over the shoulder, then gravity wins.
		var lift:=smoothstep(15.,27.,mark)*(1.-smoothstep(38.,47.,mark))
		var landing:=1.-smoothstep(3.,9.,shoulder_throw.land_frame-mark)
		tempo=minf(1.-.66*lift,1.-.34*landing)
	else:
		var extend:=smoothstep(1.,8.,mark)*(1.-smoothstep(16.,20.,mark))
		tempo=1.-.72*extend
	if not reverse_cut and mark>=(24. if tossing else 7.):
		reverse_cut=true
		reactions.portrait(tech_target if tossing else shock.target,tossing)

func _physics_process(dt):
	if paused or not is_node_ready():return
	var wall:float=dt
	sfx.advance(wall)
	if intro_left>0.:
		tick_intro(wall)
		pad._haptic_step(wall)
		return
	dodge_buff=maxf(0.,dodge_buff-wall)
	special.advance(wall)
	defense_t=maxf(0.,defense_t-wall)
	pad.advance(wall)
	advance_shot()
	dt=wall*tempo
	if flight.active:
		var old_finale:bool=flight.finale
		flight.update(wall)
		if not old_finale and flight.finale and show_panels and flight.combo>0:
			reactions.clear()
			panels.clear()
			eyes.play(2)
	clock+=wall
	style.step(wall)
	sss_fx.advance(wall)
	shatter.advance(wall)
	win_beat=maxf(win_beat-dt,0)
	circuit.step(dt,wall)
	if intro_left>0.:return
	attack_gate=maxf(attack_gate-dt,0)
	if not special.qte and not shock.active and not flight.active and not slam.active and not tech_kind and not circuit.intermission():chain_t=maxf(chain_t-dt,0)
	rush_cd=maxf(rush_cd-dt,0)
	dash_cd=maxf(dash_cd-dt,0)
	jump_t=maxf(jump_t-dt,0)
	verdict_t=maxf(verdict_t-dt,0)
	relay_t=maxf(relay_t-dt,0)
	relay_ready=maxf(relay_ready-dt,0)
	stun=maxf(stun-dt,0)
	if not chain_t:break_chain()
	life_lag=move_toward(life_lag,life,dt*45)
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
	elif special.qte:
		special.approach(dt)
	elif slam.active:
		slam.advance(dt)
	elif flight.active:
		flight.advance(dt)
	elif tech_kind:
		tech_step(dt)
	elif shock.active:
		if tick:shock.advance(wall)
	elif life<=0 or stun>0:
		player.velocity=player.velocity.move_toward(Vector3.ZERO,dt*12)
	elif dash:
		dash+=1
		# Load the planted leg, travel while the two soles are clear, and
		# brake on the lead foot at the authored twelfth frame.
		var reach:=1.81 if anim=="DB" else (2.10 if anim=="DF" else 1.96)
		var fraction:=smoothstep(1.,12.,dash-1.)-smoothstep(1.,12.,dash-2.)
		var drive:=dash_dir*(reach*fraction/maxf(dt,.001))
		player.velocity.x=drive.x
		player.velocity.z=drive.z
		if counter and dash>=18:
			dash=0
			counter=false
			strike(5,locked)
		elif dash>=24:dash=0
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
	if not flight.active and not slam.active and not tech_kind:
		hero.set_music_motion("",2.,0.,0,false)
	hero.cover(guarding and not (move or dash or stun or tech_kind or flight.active or slam.active or end or shock.active),wall)
	for bot in foes:
		if flight.active and not flight.drives(bot):
			bot.rig.player.speed_scale=0.
			continue
		if special.qte and bot!=special.target:
			bot.rig.player.speed_scale=0.
			continue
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
		post.set_shader_parameter("pursuit",0.)
		post.set_shader_parameter("final_ink",shock.final_ink)
		post.set_shader_parameter("accent",absf(shock.final_ink))
		post.set_shader_parameter("punch",flash*flash)
		post.set_shader_parameter("heat",minf(burst_time*2.,1.) if flight.active else 0.)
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
	var pressure:=dir.length()
	var heading:=dir.normalized()
	var facing:=flat(locked.position-player.position).normalized() if locked else forward()
	var alignment:=heading.dot(facing)
	var retreat:=alignment<(-.24 if anim=="WalkBack" or (anim=="Run" and player.basis.z.dot(heading)>.42) else -.42)
	var running:=not guarding and pressure>=(RUN_EXIT if anim=="Run" else RUN_ENTER)
	var speed:float=RETREAT_SPEED if retreat else STROLL_SPEED
	if running:
		speed=BACK_RUN_SPEED if retreat else RUN_SPEED
		if locked:speed=lerpf(STRAFE_SPEED,speed,alignment*alignment)
		speed*=lerpf(.59,1.,smoothstep(RUN_EXIT,1.,pressure))
	else:
		if guarding:speed=minf(speed,GUARD_SPEED)
		speed*=minf(1.,pressure/WALK_LIMIT)
	var drive:=heading*speed
	for other in foes:
		if other.down or other.air>.35 or gap(other)>.86:continue
		var approach:=flat(other.position-player.position).normalized()
		drive-=approach*maxf(0.,drive.dot(approach))
	# Accelerate out of a walk. Braking and entering guard have priority.
	var previous:=flat(player.velocity)
	var accel:=31. if running and previous.dot(heading)>=0. else 47.
	var planar:=previous.move_toward(drive,dt*accel)
	if guarding:planar=planar.limit_length(GUARD_SPEED)
	player.velocity.x=planar.x
	player.velocity.z=planar.z
	if not locked and pressure>.01:
		var look:Vector3=facing if guarding else (-heading if retreat else heading)
		player.rotation.y=lerp_angle(player.rotation.y,atan2(-look.x,-look.z),minf(1.,dt*(23. if running else 18.)))
	if not floor_time:pose("Jump",.16)

func ground_step(travel:Vector3,wall:float):
	var distance:=travel.length()
	var moving:=anim in ["Run","Walk","WalkBack"]
	if distance<.0001:
		walk_sound=0.
		pose("Guard",.105)
		hero.set_pace(tempo)
		return
	if locked:face(locked.position)
	var line:Vector3=player.basis.inverse()*(travel/distance)
	var speed:=distance/maxf(wall,.001)
	var running:=not guarding and speed>(1.38 if anim=="Run" else 1.60)
	var next:="Run" if running else ("WalkBack" if line.z>(.07 if anim=="WalkBack" else .16) else "Walk")
	pose(next,.075 if moving else .095)
	var stride:float=hero.step_length(line)
	var cycle:float=hero.player.get_animation(next).length
	hero.set_pace(clampf(speed*cycle/(2.*stride),0.,1.65))
	if not moving or walk_sound==0.:
		walk_sound=0.
		if player.is_on_floor():fx.scuff(player.position,travel/distance,.38)
	walk_sound+=distance
	if walk_sound>=stride:
		walk_sound=fmod(walk_sound,stride)
		sfx.cue("step",.32 if running else .21)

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
		# Keep a stable world-space orbit while ST reverses direction between foes.
		var turn:=flight_axis.rotated(Vector3.UP,flight.elapsed*.39)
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
	elif special.qte or (shock.active and not tech_kind):
		var framing=special.camera(to,sight,wide) if special.qte else shock.camera(to,sight,wide)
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
		if finishing_shot and not throw_landed:
			var t:float=shoulder_throw.sample
			var close:=smoothstep(6.,24.,t)*(1.-smoothstep(39.,50.,t))
			var shoulder:Vector3=hero.point("spine_03")
			var focus_close:Vector3=shoulder.lerp(victim_hip,.50)
			var orbit:float=smoothstep(15.,45.,t)
			var punch_in:Vector3=focus_close+throw_view_side*(2.94-.55*orbit)+axis*(orbit*1.1-.8)+Vector3.UP*(.20-.58*orbit)
			focus_point=focus_point.lerp(focus_close,close)
			dolly=dolly.lerp(punch_in,close)
		var enter:=smoothstep(0.,12.,tech_frame)
		to=to.lerp(dolly,enter)
		sight=sight.lerp(focus_point,enter)
		wide=lerpf(wide,50.+spread*8.+windup*4.,enter)
	elif tech_kind and is_instance_valid(tech_target):
		var focus_point:Vector3=(tech_target.position+player.position)*.5+Vector3.UP*.90
		var focus_mix:=smoothstep(0.,7.,tech_frame)
		to=to.lerp(focus_point+right*3.28-fwd*1.35+Vector3.UP*.61,focus_mix)
		sight=sight.lerp(focus_point,focus_mix)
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
	var recovery:=maxf(0.,impulse_recoil-impulse)*camera_impact_scale
	to+=kick*(fwd*.155+right*(.067 if leg_impact else .037)*impact_side+Vector3.UP*(.018-.061*climb))-recovery*(fwd*.103+right*.035*impact_side-Vector3.UP*.023*climb)
	var roll:float=shock.roll+kick*(.014 if leg_impact else .008)*impact_side
	if finishing_shot and tech_kind:roll+=.055*sin(PI*smoothstep(12.,56.,float(tech_frame)))*camera_impact_scale
	if flight.active and not circuit.intermission():roll=.046*camera_impact_scale*sin(flight.elapsed*PI*1.16)
	if slam.active:roll=.042*camera_impact_scale*sin(slam.phase*PI)
	var wall:=dt/maxf(tempo,.00001) if not cut else dt
	var eye:Vector3=lens.frame(self,pivot,to,sight,wide-1.56*kick+.55*recovery,roll,wall,cut,flight.active or slam.active)
	var focus_enemy=special.target if special.qte else flight.target if flight.active else (shock.target if shock.active else (tech_target if tech_kind else (target if move else locked)))
	lens.show_fighters(self,eye,pivot,focus_enemy)
