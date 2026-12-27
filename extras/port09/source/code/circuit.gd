extends RefCounted
## Port 09 has three consecutive waves in a single arena.
const FILE := "user://yichuan_port09.cfg"
var g
var wave_delay:=0.0
var verify:=false

func setup(context):
	g=context
	verify=OS.get_cmdline_user_args().has("--verify")
	if not verify:
		var cfg:=ConfigFile.new()
		if cfg.load(FILE)==OK:
			g.high_score=maxi(0,int(cfg.get_value("arcade","high_score",0)))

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
	wave_delay=0
	g.run_score=0
	g.run_time=0.0
	g.run_best=0
	g.energy=0.0
	g.fx.clear()

func spawn_wave():
	g.wave+=1
	var limit:int=mini(7,3*g.wave) if g.route else 7
	for i in range(g.foes.size(),limit):
		var at:Vector3=g.stage.enemy_spawns[i]
		var boss:bool=g.route==1 and i==6
		# Re-enter along the central fighting strip, ahead of the player's camera.
		if g.route and g.wave>1:
			var fwd:Vector3=g.forward()
			var right:=fwd.cross(Vector3.UP)
			var offset:=float(i-4)
			var dest:Vector3=g.player.position+fwd*(6.4 if boss else 5.8+absf(offset)*1.5)
			if not boss:dest+=right*offset*3.25
			at=Vector3(clampf(dest.x,-11,11),0.0,clampf(dest.z,-21,21))
			if g.player.position.distance_to(at)<2.8:
				at.z+=6.5 if at.z<0 else -6.5
		g.spawn_enemy(at,boss)
	if g.route and g.wave>1:
		g.sfx.cue("prime" if g.elite else "sync",.45,.83 if g.elite else .92)
		g.locked=g.elite if g.elite else g.pick()
		g.cue=""
		g.verdict="REDLINE" if g.elite else "WAVE  02"
		g.verdict_t=.94
		g.attack_gate=1.0
		if g.elite:g.start_boss_intro()

func step(dt:float):
	if g.end:return
	if not g.pair:g.burst_time=maxf(0,g.burst_time-dt)
	if not g.route:return
	g.run_time+=dt
	if wave_delay>0:
		wave_delay=maxf(wave_delay-dt,0)
		if wave_delay==0:spawn_wave()

func earn(amount:float,score:int):
	if g.end:return
	if g.burst_time<=0:g.energy=minf(100,g.energy+amount)
	if g.route:g.run_score+=score

func hit():
	g.run_best=maxi(g.run_best,g.chain)
	earn(12.0,100+mini(20,g.chain)*15+(50 if g.burst_time>0 else 0))

func activate():
	if g.energy<100 or g.burst_time>0:return
	g.energy=0
	g.burst_time=6.0
	g.dash_cd=0
	g.rush_cd=0
	g.impulse=maxf(g.impulse,.84)
	g.sfx.cue("charge",.74,.85)
	g.fx.burst()
	g.panels.cut("燃","OVERDRIVE")

func on_ko(enemy):
	earn(8,1250 if g.elite==enemy else 400)
	if g.kills==g.foes.size() and g.kills<7:
		wave_delay=.67

func finish():
	g.run_score+=roundi(g.life)*5+maxi(0,1800-int(g.clock*18))
	var normalized:int=g.run_score
	g.grade="S" if normalized>=11600 else ("A" if normalized>=9400 else ("B" if normalized>=7300 else "C"))
	if g.run_score<=g.high_score:return
	g.new_record=true
	g.high_score=g.run_score
	if verify:return
	var cfg:=ConfigFile.new()
	cfg.set_value("arcade","high_score",g.high_score)
	if cfg.save(FILE)!=OK:push_warning("Could not save the 毅川揍我 score.")
