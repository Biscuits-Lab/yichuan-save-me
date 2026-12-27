extends RefCounted
## Validate the target before spending its gauge. The shockwave has no QTE.
const RADIUS:=8.5
const RECHARGE:=8.
const CONTACT:=[0,23]
const LENGTH:=[0,46]
var game
var kind:=0
var clock:=0
var cooldown:=0.
var victims:=0
var exit_to_relay:=false
var hint:=""
var hint_time:=0.

func reset():
	kind=0
	clock=0
	exit_to_relay=false
	cooldown=0
	victims=0
	hint_time=0
	hint=""

func eligible(bot)->bool:
	if not is_instance_valid(bot) or bot.down or bot.air>.01 or bot.bound:return false
	if absf(bot.position.y-game.player.position.y)>1.15 or game.gap(bot)>3.6:return false
	if bot.execution<1.:return false
	return game.can_see(bot)

func find_victim():
	if is_instance_valid(game.locked) and not game.locked.down:
		return game.locked if eligible(game.locked) else null
	if eligible(game.target):return game.target
	var result
	var best:=3.61
	for bot in game.foes:
		if eligible(bot) and game.gap(bot)<best:
			best=game.gap(bot)
			result=bot
	return result

func decline(reason:String)->bool:
	hint=reason
	hint_time=.85
	return false

func begin(request:int)->bool:
	if kind or request<1 or request>3 or game.paused or game.end or game.life<=0 or game.shock.active or game.stun>0 or game.dash:return false
	if game.floor_time<=0 or game.player.velocity.y>1.:return decline("落地后发动")
	if request==1 and cooldown>0:return decline("震潮冷却中")
	var target=find_victim() if request!=1 else null
	if request!=1 and not target:return decline("靠近处决条已满的目标")
	game.pad.discard()
	game.cancel_attack()
	game.relay_queued=false
	game.relay_t=0
	game.verdict_t=0.
	hint_time=0
	game.player.velocity=Vector3.ZERO
	game.pad.sprint=false
	game.action_fraction=0.
	if target:
		game.shock.begin(request,target)
		return true
	cooldown=RECHARGE
	kind=1
	clock=0
	victims=0
	exit_to_relay=false
	game.sfx.cue("prime",.40,.88)
	game.pose("Hammer",.048,26./23.,true)
	game.history.append("震潮")
	if game.history.size()>64:game.history.pop_front()
	if game.show_panels:game.eyes.play(1)
	return true

func tick(dt:float):
	cooldown=maxf(0,cooldown-dt)
	hint_time=maxf(0,hint_time-dt)

func advance():
	clock+=1
	if clock==CONTACT[1]:impact()
	if clock>=LENGTH[1]:
		kind=0
		game.pose("Guard",.11)
		if exit_to_relay:game.offer_relay()

func impact():
	var epicenter:Vector3=game.player.position
	var targets:=[]
	game.fx.shock(epicenter,RADIUS)
	game.sfx.cue("crush",.82,.86)
	for bot in game.foes:
		if not bot.down and not bot.bound and game.gap(bot)<=RADIUS and absf(bot.position.y+bot.air-epicenter.y)<2.35 and game.can_see(bot):
			targets.append(bot)
	victims=targets.size()
	game.contact_world=epicenter+Vector3.UP*.6
	game.flash=.74
	game.impulse=1.15
	game.impulse_recoil=1.15
	game.impact_side=1
	game.fx.scuff(epicenter,-game.player.basis.z,1.27)
	if victims==0:
		game.pad.buzz(.21,.34,.053)
		return
	game.pad.buzz(.90,1.,.16)
	game.stop=.122*game.hit_stop_scale
	game.hero.seek_frame(26.)
	game.hero.set_frozen(game.stop>0)
	game.contacts+=1
	game.chain+=victims
	game.best=maxi(game.best,game.chain)
	game.chain_t=game.combo_grace
	game.style.unique[16]=true
	game.style.hits_since_evade=true
	game.style.gain(19.+minf(4,victims)*3.,"震潮")
	game.circuit.hit()
	for bot in targets:
		var dir:Vector3=game.flat(bot.position-epicenter).normalized()
		if dir.is_zero_approx():dir=-game.player.basis.z
		var point:Vector3=bot.aim(.99)-dir*.25
		game.add_ink(point,true,1.)
		game.fx.contact(point,true,1.)
		bot.take(2.6,4,"Crush",dir)
		bot.advect=dir*(2.8 if bot.champion else 4.18)
		bot.stagger=.92
		if game.stop>0 and bot.air<=0.:bot.brace(game.stop)
		if bot.down:
			game.credit(bot)
			exit_to_relay=true
