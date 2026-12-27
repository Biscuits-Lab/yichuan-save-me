extends RefCounted
## One score for the HUD, current rank, results and personal best.
## Half-points are exactly representable. Only landed hits and a chain
## ending can change this number, never the input or the KO callback.
const LABELS:=["–","D","C","B","A","S","SS","SSS"]
const FLOORS:=[0.,.5,3.,6.,10.,15.,20.,26.]
const SSS_DAMAGE:=1.5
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

func damage_scale()->float:
	return SSS_DAMAGE if tier==7 else 1.

func label()->String:
	return LABELS[tier]

func fill()->float:
	if tier==7:return 1.
	if not tier:return 0.
	return inverse_lerp(FLOORS[tier],FLOORS[tier+1],meter)

func rank_for(value:float)->int:
	for i in range(7,0,-1):
		if value>=FLOORS[i]:return i
	return 0

func result(score:float)->String:
	return LABELS[maxi(1,rank_for(score))]

func _change(value:float):
	meter=maxf(0.,meter+value)
	delta=value
	notice=.8
	var next:=rank_for(meter)
	if next==tier:return
	ascend=next>tier
	tier=next
	peak=maxi(peak,tier)
	pulse=.40 if ascend else .24
	if ascend and tier>=2 and is_instance_valid(g):g.sfx.rank_up(tier)

func hit(perfect:bool,count:=1):
	if count<1 or (g!=null and g.end):return
	last_perfect=perfect
	if perfect:in_sync+=count
	var value:=count*(2 if perfect else 1)
	_change(value)

func broken():
	if meter>0. and (g==null or not g.end):_change(-.5)

func step(wall:float):
	if g!=null and (g.paused or g.end):return
	pulse=maxf(0.,pulse-wall)
	notice=maxf(0.,notice-wall)
	if tier==7:sss_time+=wall
