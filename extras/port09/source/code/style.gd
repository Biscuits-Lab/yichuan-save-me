extends RefCounted
## Combat rank is independent of the hit count. It carries between waves.
const LABELS:=["–","D","C","B","A","S","SS","SSS"]
const FLOORS:=[0.,.01,32.,76.,132.,200.,279.,366.,441.]
const RATES:=[1.,1.,1.10,1.25,1.50,1.80,2.25,3.0]
const WEIGHTS:=[0.,12.,14.,14.,18.,19.,17.,14.,21.,16.,17.,12.,14.,16.,17.,14.]
const HISTORY:=8
var g
var meter:=0.
var tier:=0
var peak:=0
var history:Array[int]=[]
var unique:Dictionary={}
var idle:=0.
var pulse:=0.
var ascend:=false
var hits_since_evade:=false
var reason:=""
var notice:=0.
var in_sync:=0
var sss_time:=0.
var damage_count:=0

func reset():
	meter=0.
	tier=0
	peak=0
	idle=0.
	pulse=0.
	ascend=false
	reason=""
	notice=0.
	in_sync=0
	hits_since_evade=false
	sss_time=0.
	damage_count=0
	history.clear()
	unique.clear()

func multiplier()->float:
	return RATES[tier]

func label()->String:
	return LABELS[tier]

func fill()->float:
	return clampf(inverse_lerp(FLOORS[tier],FLOORS[tier+1],meter),0.,1.) if tier else 0.

func update_tier():
	var next:=0
	for i in range(1,8):
		if meter>=FLOORS[i]:next=i
	if next==tier:return
	ascend=next>tier
	tier=next
	peak=maxi(peak,tier)
	pulse=.40 if ascend else .24
	if ascend and tier>=2 and g!=null and is_instance_valid(g):g.sfx.rank_up(tier)

func gain(value:float,why:String):
	if value<=0.:
		reason="换招！"
		notice=.63
		return
	# A narrow loop cannot reach a top rank even with perfect prompts.
	var cap:float=FLOORS[8] if unique.size()>=5 else (FLOORS[5]-1. if unique.size()>=3 else FLOORS[3]-1.)
	meter=minf(cap,meter+value)
	idle=0.
	reason=why
	notice=.64
	update_tier()

func hit(id:int,second:=false,finisher:=false):
	if id<=0 or id>=WEIGHTS.size() or (g!=null and g.end):return
	if finisher:
		gain(19.,"处决")
		return
	if second:
		if history.count(id)<2:gain(4.,"追打")
		return
	var repeats:=history.count(id)
	var previous:int=history.back() if not history.is_empty() else 0
	var gain_scale:=1. if repeats==0 else (.56 if repeats==1 else (.19 if repeats==2 else 0.))
	if previous==id:gain_scale*=.32
	history.append(id)
	if history.size()>HISTORY:history.pop_front()
	unique[id]=true
	hits_since_evade=true
	var extra:=0.
	var what:="命中"
	if previous>0 and (previous>=11)!=(id>=11):
		extra=4.
		what="换招"
	if id in [6,7,8,9]:
		extra=5.
		what="空连" if id!=6 else "挑空"
	if id==5 or id==10:
		extra=6.
		what="反击" if id==5 else "转火"
	gain((WEIGHTS[id]+extra)*gain_scale,what if gain_scale>=.4 else "重复")

func sync(clean:bool):
	if g!=null and g.end:return
	if clean:in_sync+=1
	if not history.is_empty() and history.count(history.back())<=2:
		gain(8. if clean else 3.,"完美" if clean else "接招")

func dodge():
	if g!=null and g.end:return
	if hits_since_evade or meter==0.:
		hits_since_evade=false
		gain(18.,"闪避")

func hurt():
	if g!=null and g.end:return
	damage_count+=1
	if tier==0:return
	meter=maxf(0.,minf(FLOORS[tier]-.1,meter*.72-14.))
	update_tier()
	reason="受击"
	notice=.74
	idle=.0
	if meter<=0.:clear_streak()

func clear_streak():
	history.clear()
	unique.clear()
	hits_since_evade=false

func step(dt:float):
	if g!=null and (g.paused or g.end):return
	pulse=maxf(0.,pulse-dt)
	notice=maxf(0.,notice-dt)
	if meter<=0.:return
	if tier==7:sss_time+=dt
	if g!=null and (g.stop>0 or g.shock.active or g.special.kind or g.circuit.wave_delay>0.):return
	var decay:=maxf(0.,dt-maxf(0.,1.95-idle))
	idle+=dt
	if decay<=0.:return
	meter=maxf(0.,meter-decay*(16.+tier*3.))
	update_tier()
	if meter==0.:clear_streak()

# The clear grade rewards sustained style, clean play and score, not peak alone.
func result(score:int)->String:
	var quality:=1
	for threshold in [6900,9000,11200,13900,17200,20300]:
		if score>=threshold:quality+=1
	var ceiling:=mini(7,peak+1)
	if peak<7 or damage_count>2:ceiling=mini(ceiling,6)
	if peak<6:ceiling=mini(ceiling,5)
	return LABELS[clampi(quality,1,maxi(1,ceiling))]
