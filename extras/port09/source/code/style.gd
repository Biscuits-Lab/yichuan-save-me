extends RefCounted
## Live momentum controls damage. The port record measures the entire run.
const LABELS:=["–","D","C","B","A","S","SS","SSS"]
const FLOORS:=[0.,.5,3.,7.,12.,19.,27.,36.]
const GRADES:=[0,0,400,550,680,800,900,970]
const CAP:=40.
const SSS_DAMAGE:=1.5
enum { NORMAL, NOTE, COUNTER, RELAY, FINISH, BURST }
var g
var meter:=0.
var tier:=0
var peak:=0
var pulse:=0.
var ascend:=false
var delta:=0.
var notice:=0.
var in_sync:=0
var sss_time:=0.
var last_perfect:=false
var perfect_notes:=0
var good_notes:=0
var missed:=0
var hurts:=0
var breaks:=0
var phrase:=0
var best_phrase:=0
var last_id:=-1
var repeats:=0
var cooling:=false
var cool_clock:=0.

func reset():
	meter=0.
	tier=0
	peak=0
	pulse=0.
	ascend=false
	delta=0.
	notice=0.
	in_sync=0
	sss_time=0.
	last_perfect=false
	perfect_notes=0
	good_notes=0
	missed=0
	hurts=0
	breaks=0
	phrase=0
	best_phrase=0
	last_id=-1
	repeats=0
	cooling=false
	cool_clock=0.

func damage_scale()->float:
	return SSS_DAMAGE if tier==7 else 1.

func label()->String:
	return LABELS[tier]

func fill()->float:
	if not tier:return 0.
	return inverse_lerp(FLOORS[tier],CAP if tier==7 else FLOORS[tier+1],meter)

func rank_for(value:float)->int:
	for i in range(7,0,-1):
		if value>=FLOORS[i]:return i
	return 0

func result(score:float)->String:
	for i in range(7,1,-1):
		if score>=GRADES[i]:return LABELS[i]
	return "D"

func timing_points()->int:
	var attempts:=perfect_notes+good_notes+missed
	return roundi(600.*(perfect_notes+.5*good_notes)/maxi(1,attempts))

func flow_points()->int:
	return maxi(0,roundi(250.*mini(12,best_phrase)/12.)-25*breaks)

func guard_points()->int:
	return maxi(0,150-40*hurts)

func total()->int:
	# A retry only displays credit for completed enemies. No progress is banked.
	var progress:=clampf(float(g.kills)/(g.circuit.TOTAL if g.route else 7),0.,1.)
	return roundi((timing_points()+flow_points()+guard_points())*progress)

func _change(value:float):
	var before:=meter
	meter=clampf(meter+value,0.,CAP)
	delta=meter-before
	notice=.65 if delta!=0. else 0.
	var next:=rank_for(meter)
	if next==tier:return
	ascend=next>tier
	tier=next
	peak=maxi(peak,tier)
	pulse=.40 if ascend else .24
	if ascend and tier>=2 and is_instance_valid(g):g.sfx.rank_up(tier)

func hit(perfect:bool,source:=NORMAL,id:=-1,corrected:=false):
	if g!=null and (g.end or g.paused):return
	cooling=false
	cool_clock=0.
	last_perfect=perfect and not corrected
	if last_perfect:in_sync+=1
	var points:=2. if perfect else 1.
	var ceiling:=35.
	if source==NORMAL:
		# Only unprompted, repeated moves lose value. A 1111 phrase is legitimate.
		repeats=repeats+1 if id==last_id and id!=-1 else 0
		last_id=id
		ceiling=18.
		if repeats==1:points*=.5
		elif repeats>1:points=0.
	else:
		last_id=-1
		repeats=0
		if source==NOTE:
			if perfect and not corrected:perfect_notes+=1
			else:good_notes+=1
			phrase+=1
			best_phrase=maxi(best_phrase,phrase)
			if perfect and not corrected:ceiling=CAP
			else:
				ceiling=26.
				points=-1. if meter>=27. else 1.
		elif source==COUNTER and perfect:ceiling=CAP
		elif source in [RELAY,FINISH]:points=2.
	_change(minf(points,maxf(0.,ceiling-meter)))

func miss():
	if g!=null and (g.paused or g.end):return
	missed+=1
	phrase=0
	_change(-4.)

func broken(hurt:=false,length:=0,after_miss:=false):
	if g!=null and (g.end or g.paused):return
	phrase=0
	last_id=-1
	repeats=0
	if hurt:hurts+=1
	elif length>=2:breaks+=1
	cooling=true
	cool_clock=0.
	# A missed prompt and its landed reply together cost one damage penalty.
	_change((-12. if after_miss else -16.) if hurt else -8.)

func step(wall:float):
	if g!=null and (g.paused or g.end):return
	pulse=maxf(0.,pulse-wall)
	notice=maxf(0.,notice-wall)
	if g!=null and (g.intro_active or g.circuit.intermission()):return
	if tier==7:sss_time+=wall
	if not cooling or not meter or (g!=null and (g.shock.active or g.flight.active or g.slam.active or g.tech_kind)):return
	cool_clock+=wall
	if cool_clock>=.5:
		var steps:=floori(cool_clock/.5)
		cool_clock-=.5*steps
		_change(-float(steps))
