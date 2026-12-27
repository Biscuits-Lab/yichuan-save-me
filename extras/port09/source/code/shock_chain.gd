extends RefCounted
## Direct ACT finisher. Only a confirmed hit can spend a seal.
const KICK:=5
const RELAY:=10
const RELAY_TIME:=.85
var g
var active:=false
var finishing:=false
var spent:=false
var beat:=0 # RELAY marks the optional D-pad hand-off.
var branch:=0
var clock:=0
var marker:=0
var target
var left_target
var right_target
var up_target
var down_target
var switch_left:=0.
var final_ink:=0.
var roll:=0.

func reset():
	active=false
	finishing=false
	spent=false
	clock=0
	branch=0
	marker=0
	beat=0
	target=null
	left_target=null
	right_target=null
	up_target=null
	down_target=null
	switch_left=0.
	final_ink=0.
	roll=0.

func begin(kind:int,bot):
	reset()
	if kind!=KICK or not g.special.committed(bot,kind):return
	branch=kind
	active=true
	finishing=true
	target=bot
	g.locked=bot
	g.face(bot.position)
	bot.release_brace()
	bot.dazed=0.
	bot.stagger=.7
	bot.attack=0.
	bot.advect=Vector3.ZERO
	bot.face_hero()
	g.reactions.clear()
	marker=19
	g.pose("K3",.038,1.,true)
	g.panels.cut("破","BREAK KICK",2)

func finish():
	if not active:return
	if not spent:g.special.cancel()
	g.player.velocity.x=0.
	g.player.velocity.z=0.
	if g.life>0. and not g.end:
		g.pose("Guard" if g.floor_time>0 else "Jump",.08)
	g.attack_gate=maxf(g.attack_gate,.2)
	reset()

func handle(key:String)->bool:
	if not active:return false
	if beat==RELAY and key in options():
		var next=options()[key]
		if is_instance_valid(next) and not next.down:
			finish()
			g.locked=next
			g.face(next.position)
			g.pad.pursuit_pulse(-1 if key=="left" else 1)
	return true

func update(dt:float):
	if not active:return
	final_ink=move_toward(final_ink,0.,dt*4.85)
	if g.end or not is_instance_valid(target) or (target.down and not spent):
		finish()
	elif beat==RELAY:
		switch_left=maxf(0.,switch_left-dt)
		if switch_left<=0. or g.pad.move_axis().length()>.22:finish()

func options()->Dictionary:
	return {"left":left_target,"right":right_target,"up":up_target,"down":down_target}

func find_sides()->bool:
	left_target=null
	right_target=null
	up_target=null
	down_target=null
	var right:Vector3=g.player.basis.x
	var forward:Vector3=-g.player.basis.z
	var available:=[]
	for bot in g.foes:
		if bot.down or bot.bound or bot==target or bot.emerging or not g.can_see(bot):continue
		if g.gap(bot)>30.5:continue
		available.append(bot)
		var delta:Vector3=bot.position-g.player.position
		# Freeze the reference frame to the hero's facing, independent of the cut-in.
		if right.dot(delta)<0.:
			if left_target==null or delta.length_squared()<g.player.position.distance_squared_to(left_target.position):
				left_target=bot
		elif right_target==null or delta.length_squared()<g.player.position.distance_squared_to(right_target.position):
			right_target=bot
	# Each prompt maps to one distinct enemy. Sort spare targets by depth.
	available.erase(left_target)
	available.erase(right_target)
	available.sort_custom(func(a,b):return forward.dot(a.position-b.position)>0.)
	if not available.is_empty():
		var first=available.pop_front()
		if not available.is_empty() or forward.dot(first.position-g.player.position)>=0.:up_target=first
		else:down_target=first
	if not available.is_empty():down_target=available.back()
	return left_target!=null or right_target!=null

func advance(dt:float):
	if beat==RELAY:return
	clock+=1
	var p=g.player
	p.velocity.x=0.
	p.velocity.z=0.
	if clock<marker:
		var delta:Vector3=g.flat(target.position-p.position)
		var dist:=1.17
		var drive:=delta.normalized()*clampf((delta.length()-dist)/maxf(dt*(marker-clock),dt),-3.,17.)
		p.velocity.x=drive.x
		p.velocity.z=drive.z
		g.face(target.position)
	if clock==marker:impact()
	if not active or clock<marker+16:return
	if g.end or not spent or not find_sides():
		finish()
		return
	g.pose("Guard",.1)
	g.locked=null if target.down else target
	beat=RELAY
	roll=0.
	switch_left=RELAY_TIME

func impact():
	if spent or not g.special.committed(target,branch) or g.gap(target)>2.05 or not g.can_see(target):
		finish()
		return
	var id:=13
	var dir:Vector3=-g.player.basis.z
	var point:Vector3=target.aim(1.29)-dir*.26
	g.register_hit(g.special.lethal)
	g.deal(target,target.max_hp,id,"AirLift",dir,point,true)
	spent=true
	target.advect=Vector3.ZERO
	target.launch_ko(dir)
	target.vy=5.65
	target.fly_out=dir*8.15
	g.fx.scuff(target.position,dir,1.32)
	g.player.velocity.y=-9.
	g.fx.shock(target.position,1.65)
	g.stop=(.062 if g.finishing_shot else .139)*g.hit_stop_scale
	g.hero.seek_frame(marker)
	g.hero.set_frozen(true)
	target.brace(g.stop)
	g.contacts+=1
	g.contact_world=point
	g.impact_side=1.
	g.impulse=1.17
	g.impulse_recoil=g.impulse
	g.flash=.94
	g.fx.contact(point,true,g.impact_side)
	g.add_ink(point,true,g.impact_side)
	g.pad.buzz(.96,.98,.14)
	final_ink=-1.
	g.panels.clear()
	g.reactions.react(target,id,false,true,true)
	if target.down:g.credit(target)

func camera(to:Vector3,sight:Vector3,wide:float)->Array:
	if beat==RELAY:return [to,sight,wide]
	var dir:Vector3=-g.player.basis.z
	var side:=dir.cross(Vector3.UP)
	var phase:=smoothstep(0.,float(marker),clock+g.action_fraction)
	var follow:=smoothstep(marker,marker+16.,clock)
	var blend:=smoothstep(0.,6.,clock)*(1.-follow)
	var az:=.66-.90*phase
	var distance:=2.85+.75*phase+follow*1.75
	var height:=-.20+.33*phase
	var mid:Vector3=g.player.position.lerp(target.position,.49)+Vector3.UP*(1.13+minf(.52,target.air*.5))
	if g.finishing_shot and not spent:
		var sweep:=smoothstep(2.,13.,clock+g.action_fraction)
		distance=lerpf(3.02,2.27,sweep)
		height=lerpf(.14,-.25,sweep)
		az=.45-.72*phase
		var focus:Vector3=target.aim(1.27).lerp(g.player.position+Vector3.UP*1.16,.46)
		mid=mid.lerp(focus,sweep)
	roll=g.camera_impact_scale*sin(PI*phase)*.064*blend
	var eye:=mid+(side*cos(az)+dir*sin(az))*distance+Vector3.UP*height
	return [to.lerp(eye,blend),sight.lerp(mid,blend),lerpf(wide,53.,blend)]
