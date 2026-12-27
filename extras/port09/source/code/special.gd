extends RefCounted
## Trigger skills have independent timers. Only a face-button chord can
## claim a broken target. Commit a QTE result at the actual impact marker.
const LIFT:=2
const DROP:=3
const THROW:=4
const KICK:=5
const DURATION:={LIFT:3.,DROP:4.5}
const FACES:={JOY_BUTTON_X:"□",JOY_BUTTON_Y:"△",JOY_BUTTON_A:"×",JOY_BUTTON_B:"○"}
const WINDOW:=.90
var game
var cooldowns:={LIFT:0.,DROP:0.}
var qte:=false
var target
var branch:=0
var key:=""
var index:=0
var left:=0.
var elapsed:=0.
var flash:=0.
var lethal:=false

func reset():
	cancel()
	for id in DURATION:cooldowns[id]=0.

func cancel():
	qte=false
	target=null
	branch=0
	lethal=false
	key=""
	index=0
	left=0.
	elapsed=0.
	flash=0.

func matches(bot,request:int)->bool:
	return request in [THROW,KICK] and is_instance_valid(bot) and not bot.down and bot.hp==0. and bot.break_key=="CORE"

func committed(bot,request:int)->bool:
	return not qte and bot==target and branch==request and matches(bot,request)

func consume(bot)->bool:
	var success:bool=lethal and target==bot
	cancel()
	return success

func ready(bot)->bool:
	if game.end or game.dash or game.floor_time<=0. or game.shock.active or game.slam.active or game.flight.active:return false
	if not is_instance_valid(bot) or bot.down or bot.bound or bot.emerging or bot.air>.12 or bot.hp>0. or bot.break_key.is_empty():return false
	return game.gap(bot)<=3.15 and game.can_see(bot)

func candidate():
	if qte or game.tech_kind or game.stun>0. or game.paused or game.intro_active or game.life<=0.:return null
	if is_instance_valid(game.locked) and not game.locked.down:
		return game.locked if ready(game.locked) else null
	if ready(game.target):return game.target
	var closest=null
	for foe in game.foes:
		if ready(foe) and (closest==null or game.gap(foe)<game.gap(closest)):closest=foe
	return closest

func begin(request:int)->bool:
	var bot=candidate()
	if not matches(bot,request):return false
	cancel()
	target=bot
	game.locked=bot
	branch=request
	qte=true
	left=WINDOW
	key=FACES.values().pick_random()
	game.face(bot.position)
	bot.face_hero()
	bot.release_brace()
	bot.advect=Vector3.ZERO
	bot.attack=0.
	bot.stagger=.5
	bot.dazed=0.
	game.reactions.clear()
	game.panels.clear()
	game.pad.discard()
	game.set_guard(false)
	game.cancel_attack()
	game.dash=0
	game.counter=false
	game.relay_queued=false
	game.relay_t=0.
	game.verdict_t=0.
	game.player.velocity=Vector3.ZERO
	game.action_fraction=0.
	game.pose("Guard",.075,.65,true)
	game.pad.buzz(.44,.28,.06)
	return true

func receive(button:int):
	if not qte or game.paused or not FACES.has(button):return
	if FACES[button]!=key and not game.perfect_mode:
		resolve(false)
		return
	var point:Vector3=target.aim(1.40)
	game.fx.contact(point,index==1,1. if index==0 else -1.)
	game.add_ink(point,index==1,1.)
	game.impulse=.37 if index==0 else .65
	game.sfx.cue("body" if index==0 else "counter",.69,1.1)
	game.pad.buzz(.56 if index==0 else .84,.4 if index==0 else .83,.095)
	flash=1.
	if index==1:
		resolve(true)
		return
	index=1
	left=WINDOW
	var choices:=FACES.values()
	choices.erase(key)
	key=choices.pick_random()
	game.pose("Shear" if branch==THROW else "K1",.052,.86,true)
	target.animate("Hook" if branch==THROW else "Sweep",.04,.73,true)
	target.stagger=.72

func resolve(success:bool):
	qte=false
	key=""
	left=0.
	lethal=success
	if not committed(target,branch) or not ready(target):
		cancel()
		return
	if branch==THROW:
		if not game.begin_throw(target):cancel()
	else:
		game.shock.begin(KICK,target)
		if not game.shock.active:cancel()
	if lethal:game.begin_finishing_shot()

func advance(dt:float):
	for id in DURATION:
		cooldowns[id]=maxf(0.,cooldowns[id]-dt)
		if cooldowns[id]<.0001:cooldowns[id]=0.
	flash=maxf(0.,flash-4.*dt)
	if not qte:return
	if game.end or not matches(target,branch) or game.life<=0.:
		cancel()
		return
	elapsed+=dt
	left=maxf(0.,left-dt)
	if left<.0001:resolve(false)

func approach(dt:float):
	var p=game.player
	var delta:Vector3=game.flat(target.position-p.position)
	game.face(target.position)
	target.face_hero()
	p.velocity=delta.normalized()*clampf((delta.length()-1.11)/maxf(.07,dt),-2.,10.)
	if elapsed<.2 and delta.length()>1.52:game.pose("Run",.05,.85)
	elif not index and game.anim=="Run":game.pose("Guard",.07,.67)

func camera(to:Vector3,sight:Vector3,wide:float)->Array:
	var forward:Vector3=-game.player.basis.z
	var side:Vector3=game.player.basis.x*(1. if branch==KICK else -1.)
	var mix_in:=smoothstep(0.,.18,elapsed)
	var arc:=smoothstep(0.,1.65,elapsed)
	var focus:Vector3=game.player.position.lerp(target.position,.61)+Vector3.UP*1.29
	var eye:=focus+side*(2.65-.47*arc)-forward*(1.44-.84*arc)+Vector3.UP*(.34-.48*arc)
	return [to.lerp(eye,mix_in),sight.lerp(focus,mix_in),lerpf(wide,49.-2.*arc,mix_in)]
