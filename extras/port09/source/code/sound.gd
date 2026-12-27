extends Node

const BANK := {
	"up":"Up_Rush","knee":"Arc_Rush","whirl":"Arc_Whirl",
	"whip":"Fist_Whip","throw":"Fist_Throw","perfect":"Fist_Confirm","sync":"Fist_Seal",
	"evade":"Slip","step":"Step","charge":"Charge","parry":"Perfect",
	"fail":"Slam","prime":"Prime"
}
const CONTACTS := [
	"jab","hook","crush","launch","chase","air1","air2","dive","land",
	"low","high","kick","finish","body","ko","swing","counter","hurt"
]
const PITCHES := [1., .976, 1.022, .983, 1.033, .98, 1.011]
enum Lane { HIT, LAND, MOVE, CUE, FOOT }
const LEVEL := [.86, .62, .76, .78, .81]
const GAP := [3, 8, 3, 5, 6]
var bank:Dictionary={}
var takes:Dictionary={}
var voices:Array[AudioStreamPlayer]=[]
var last:Dictionary={}
var front:Dictionary={}
var fades:Dictionary={}

const RANK_STREAMS := [
	preload("res://audio/SW_Rank_Lift.wav"),
	preload("res://audio/SW_Rank_Flare.wav"),
	preload("res://audio/SW_Rank_Crown.wav")
]
const RANK_CLIP := [0,0,1,1,1,2]
const RANK_PITCH := [.91,1.11,.88,1.02,1.19,1.]
const RANK_DB := [-16.,-14.5,-13.,-11.5,-10.5,-9.]
var rank_voice:=AudioStreamPlayer.new()

func _ready():
	rank_voice.name="StyleAccent"
	add_child(rank_voice)
	for key in BANK:
		bank[key]=load("res://audio/SW_"+BANK[key]+".wav")
	for key in CONTACTS:
		bank[key]=load("res://audio/SW_Press_"+key+".wav")
	for i in Lane.size()*2:
		var voice:=AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)

func clear_mix():
	rank_voice.stop()
	for fade in fades.values():fade.kill()
	fades.clear()
	for voice in voices:voice.stop()
	last.clear()
	takes.clear()
	front.clear()

func lane_of(id:String)->int:
	if id=="land":return Lane.LAND
	if id in CONTACTS:return Lane.HIT
	if id=="step":return Lane.FOOT
	if id in ["whirl","throw","whip","knee","up","evade"]:return Lane.MOVE
	return Lane.CUE

func soften(slot:int):
	var old:=voices[slot]
	if not old.playing or fades.has(slot):return
	var fade:=create_tween()
	fades[slot]=fade
	fade.tween_property(old,"volume_db",-48.,.044)
	fade.tween_callback(old.stop)

func cue(id:String,volume:=.75,pitch:=1.):
	if not bank.get(id):return
	var group:=lane_of(id)
	var now:=Engine.get_physics_frames()
	if now-int(last.get(group,-100))<GAP[group]:return
	# One clear impact per beat. Let the previous tail fade out under a new strike.
	if group==Lane.HIT:
		for other in [Lane.LAND,Lane.MOVE,Lane.CUE]:
			if front.has(other):soften(front[other])
	elif now-int(last.get(Lane.HIT,-100))<5:
		volume*=.48
	if id in ["perfect","sync"]:volume*=.68
	if id in CONTACTS:
		var take:int=takes.get(id,0)
		pitch*=PITCHES[take]
		takes[id]=(take+1)%PITCHES.size()
		volume=lerpf(volume,.84,.28)
	var prev:int=front.get(group,group*2+1)
	soften(prev)
	var slot:=prev^1
	if fades.has(slot):
		fades[slot].kill()
		fades.erase(slot)
	front[group]=slot
	last[group]=now
	var voice:=voices[slot]
	voice.stream=bank[id]
	voice.volume_db=linear_to_db(clampf(volume*LEVEL[group],.001,.83))
	voice.pitch_scale=pitch
	voice.play()

func rank_up(tier:int) -> void:
	if tier<2 or tier>7:return
	var idx:=tier-2
	rank_voice.stream=RANK_STREAMS[RANK_CLIP[idx]]
	rank_voice.pitch_scale=RANK_PITCH[idx]
	rank_voice.volume_db=RANK_DB[idx]-6.
	rank_voice.play()
