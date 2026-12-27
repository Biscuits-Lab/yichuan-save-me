extends RefCounted
## Port 09 has three consecutive waves in a single arena.
const FILE := "user://yichuan_port09_act.cfg"
const WAVES := [3,5,7]
const TOTAL := 15
# Horizontal offsets and depth from the player's position. Leave a gap in the
# middle so the lead actor stays visible over the player's shoulders.
const FORMATIONS := [
	[Vector2(1.15,6.8),Vector2(-3.4,8.2),Vector2(4.15,8.7)],
	[Vector2(-1.68,6.9),Vector2(1.63,7.15),Vector2(-4.65,9.1),Vector2(4.61,8.8),Vector2(-.42,10.6)],
	[Vector2(-3.75,6.95),Vector2(3.74,7.2),Vector2(-1.29,6.45),Vector2(1.25,6.84),Vector2(-5.76,9.88),Vector2(5.62,9.44),Vector2(.74,9.1)]
]
var g
var breach=preload("res://code/breach_fx.gd").new()
var arriving:=false
var reveal:=0.
var entry_axis:=Vector3.FORWARD

func intermission()->bool:
	return g.route and (wave_delay>0. or reveal>0.)
var wave_delay:=0.0
var verify:=false

func setup(context):
	g=context
	g.add_child(breach)
	verify=OS.get_cmdline_user_args().has("--verify")
	if not verify:
		var cfg:=ConfigFile.new()
		if cfg.load(FILE)==OK:
			g.high_score=maxf(0.,float(cfg.get_value("arcade","high_score",0)))

func enter():
	if not g.route and not g.trial and not g.end:
		g.route=1
	if g.route or g.end:
		g.reset_round(g.trial)

func restart():
	g.new_record=false
	g.grade=""
	g.wave=0
	g.elite=null
	g.burst_time=0
	wave_delay=0.
	arriving=false
	reveal=0.
	breach.clear()
	g.assisted=g.perfect_mode
	g.run_time=0.0
	g.run_best=0
	g.energy=0.0
	g.fx.clear()

# The decorative crates and service equipment have no physics body.
# These footprints in the basin include room for a monster's shoulders.
const EQUIPMENT:=[
	Rect2(-10.7,-19.8,6.75,5.55),Rect2(5.1,-20.8,6.9,5.65),
	Rect2(-10.95,-1.8,4.65,5.45),Rect2(5.35,1.25,5.8,6.6),
	Rect2(-12.75,16.2,5.7,5.65),Rect2(6.05,18.2,4.9,4.65)]

func lane_open(origin:Vector3,at:Vector3)->bool:
	var dest:=Vector2(at.x,at.z)
	var player:=Vector2(origin.x,origin.z)
	for box:Rect2 in EQUIPMENT:
		if box.has_point(dest):return false
		if box.has_point(player):continue
		for j in range(1,7):
			if box.has_point(dest.lerp(player,j/7.)):return false
	return true

func formation()->Array[Vector3]:
	var positions:Array[Vector3]=[]
	var origin:Vector3=g.flat(g.player.position)
	# Turn the entire fan away from the walls rather than clamping enemies
	# individually onto one another or letting them surface inside a ramp.
	for angle in [0.,.52,-.52,1.05,-1.05,1.57,-1.57,2.1,-2.1,2.62,-2.62,PI]:
		var axis:Vector3=g.forward().rotated(Vector3.UP,angle)
		var side:=axis.cross(Vector3.UP)
		positions.clear()
		for lane in FORMATIONS[g.wave-1]:
			var at:Vector3=origin+side*lane.x+axis*lane.y
			if absf(at.x)>10.9 or absf(at.z)>24.8 or not lane_open(origin,at):break
			positions.append(at)
		if positions.size()==WAVES[g.wave-1]:return positions
	# From a raised outer deck the fan needs to start farther into the basin.
	positions.clear()
	var inward:Vector3=(-origin).normalized()
	for lane in FORMATIONS[g.wave-1]:
		positions.append(origin.limit_length(10.)+inward*lane.y+inward.cross(Vector3.UP)*lane.x)
	return positions

func spawn_wave():
	if g.route and g.wave>=WAVES.size():return
	g.wave+=1
	if not g.route:
		for at in g.stage.enemy_spawns:g.spawn_enemy(at,false)
		return
	arriving=true
	var positions:=formation()
	var center:=Vector3.ZERO
	for point in positions:center+=point
	entry_axis=g.flat(center/positions.size()-g.player.position).normalized()
	if g.wave>1:
		g.yaw=atan2(-entry_axis.x,-entry_axis.z)
		if g.flight.active:
			g.flight_axis=-entry_axis.rotated(Vector3.UP,-g.flight.elapsed*.39)
			g.flight.origin=g.player.position
			g.flight.phase=0.
	reveal=0.
	for i in positions.size():
		var boss:bool=g.wave==WAVES.size() and i==positions.size()-1
		g.spawn_enemy(positions[i],boss)
		var bot=g.foes.back()
		bot.surface_after(.076*i)
		breach.open(bot.spawn,.076*i,boss,bot.serial)
		wave_delay=maxf(wave_delay,bot.rise_duration-bot.rise_clock)
	g.verdict="REDLINE" if g.elite else "WAVE  %02d"%g.wave
	g.verdict_t=1.1
	g.attack_gate=1.25-.1*(g.wave-1)

func step(dt:float,wall:float):
	if g.end:return
	if not g.shock.active and not g.flight.active:g.burst_time=maxf(0,g.burst_time-dt)
	if not g.route:return
	g.run_time+=wall
	breach.advance(wall)
	reveal=maxf(0.,reveal-wall)
	if arriving:
		wave_delay=0.
		for bot in g.foes:
			if not bot.emerging:continue
			bot.rise(wall)
			wave_delay=maxf(wave_delay,bot.rise_duration-bot.rise_clock)
		if wave_delay<=0.:
			arriving=false
			reveal=.52
			if g.elite and g.wave==WAVES.size():g.start_boss_intro()
			if g.wave>1 and not g.locked and not g.flight.active:
				g.locked=g.elite if g.elite and not g.elite.down else g.pick()
	elif wave_delay>0 and not g.eyes.mode and not g.shock.active:
		wave_delay=maxf(wave_delay-wall,0)
		if wave_delay==0:spawn_wave()

func earn(amount:float):
	if g.end:return
	if g.burst_time<=0:g.energy=minf(100,g.energy+amount)

func hit():
	g.run_best=maxi(g.run_best,g.chain)
	earn(12. if g.shock.active or g.flight.active else 5.)

func activate():
	if g.energy<100 or g.burst_time>0:return
	g.energy=0
	g.burst_time=6.0
	g.dash_cd=0
	g.rush_cd=0
	g.impulse=maxf(g.impulse,.84)
	g.sfx.cue("charge",.74,.85)
	g.sfx.cue("up",.41,1.24)
	g.fx.burst()
	g.panels.cut("停","TIME STOP")

func on_ko(_enemy):
	earn(8.)
	if g.kills==g.foes.size() and g.kills<TOTAL:
		wave_delay=.32

func finish():
	g.grade=g.style.result(g.run_score)
	if g.assisted or g.run_score<=g.high_score:return
	g.new_record=true
	g.high_score=g.run_score
	if verify:return
	var cfg:=ConfigFile.new()
	cfg.set_value("arcade","high_score",g.high_score)
	if cfg.save(FILE)!=OK:push_warning("Could not save the Lunatic score.")
