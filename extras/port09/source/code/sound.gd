extends Node

# Keep the former menu, step and score stingers opt-in.
@export var legacy_cues:=false
@export var enabled:=true:
	set(value):
		enabled=value
		if not enabled and is_node_ready():
			rank_voice.stop()
			for voice in voices:voice.stop()

const BANK := {
	"up":"Up_Rush","knee":"Arc_Rush","whirl":"Arc_Whirl",
	"whip":"Fist_Whip","throw":"Fist_Throw","perfect":"Fist_Confirm","sync":"Fist_Seal",
	"evade":"Slip","step":"Step","charge":"Charge","parry":"Perfect",
	"fail":"Slam","prime":"Prime"
}
# Close mic mixes of existing samples. Keep transient peaks below full scale even
# when a confirm, a movement tail and the next contact share one audio buffer.
const CONTACTS := {
	"jab":.92, "hook":1., "crush":1., "launch":.99, "chase":.91, "air1":.90,
	"air2":.95, "dive":.98, "land":.93, "low":.93, "high":.97, "kick":.98,
	"finish":1.06, "body":.94, "ko":1.03, "swing":.99, "counter":1., "hurt":.85
}
const PITCHES := [1., .957, 1.027, .983, 1.049, .972, 1.011]
# The rank accents leave the first 50–90 ms clear for the strike or QTE.
const RANK_STREAMS := [
	preload("res://audio/SW_Rank_Lift.wav"),
	preload("res://audio/SW_Rank_Flare.wav"),
	preload("res://audio/SW_Rank_Crown.wav")
]
const RANK_CLIP := [0,0,1,1,1,2]
const RANK_PITCH := [.91,1.11,.88,1.02,1.19,1.]
const RANK_DB := [-16.,-14.5,-13.,-11.5,-10.5,-9.]
var rank_voice:=AudioStreamPlayer.new()
var takes: Dictionary={}
var last_land:=-10
var voices: Array[AudioStreamPlayer]=[]
var bank: Dictionary={}
var slot:=0
var playback:=true
func _ready():
	var args:=OS.get_cmdline_user_args()
	# The fixed-step test runner advances the event track without an audio device.
	playback=not args.has("--verify") or args.has("--music")
	rank_voice.name="StyleAccent"
	add_child(rank_voice)
	for key in BANK:
		var path:String="res://audio/SW_"+BANK[key]+".wav"
		bank[key]=load(path)
	for key in CONTACTS:
		bank[key]=load("res://audio/SW_Press_"+key+".wav")
		takes[key]=0
	for group in CLIPS:
		for index in CLIPS[group]:
			var tag:String=group+"_"+str(index)
			bank[tag]=load("res://audio/Combat/"+tag+".wav")
	for i in 16:
		var voice:=AudioStreamPlayer.new()
		add_child(voice)
		voices.append(voice)

func cue(id:String, volume:=0.75, pitch:=1.0):
	if not enabled or not legacy_cues or not bank.has(id) or bank[id]==null: return
	if id=="land":
		var now:=Engine.get_physics_frames()
		# A sweep can bring multiple enemies down on the same physics frame.
		if now-last_land<3:return
		last_land=now
	if CONTACTS.has(id):
		var take:int=takes[id]
		pitch*=float(PITCHES[take])
		volume*=float(CONTACTS[id])
		takes[id]=(take+1)%PITCHES.size()
	var voice:=voices[slot]
	slot=(slot+1)%voices.size()
	voice.stream=bank[id]
	voice.volume_db=linear_to_db(volume*0.77)
	voice.pitch_scale=pitch
	voice.play()

# D is the entry tier. A dedicated channel keeps an upgrade from stealing
# a combat voice or piling up multiple tails on a large single hit.
func rank_up(tier:int) -> void:
	if not enabled or not legacy_cues or tier<2 or tier>7:return
	var idx:=tier-2
	rank_voice.stream=RANK_STREAMS[RANK_CLIP[idx]]
	rank_voice.pitch_scale=RANK_PITCH[idx]
	rank_voice.volume_db=RANK_DB[idx]
	rank_voice.play()

const CLIPS:={"Hit":5,"Shell":2}
const HEAVY:=[4,5,6,8,10,13,14,15]
var cooldown:={}
var variations:={}

func reset_combat():
	for voice in voices:
		voice.stop()
		voice.stream=null
	rank_voice.stop()
	rank_voice.stream=null
	cooldown.clear()
	variations.clear()

func advance(wall:float):
	for key in cooldown:cooldown[key]=maxf(0.,cooldown[key]-wall)

# One contact per impact, including splash hits. Sequence locally so audio
# variations never alter the combat RNG or the note pattern.
func sample(group:String,start:int,count:int,db:float,hold:float,pitch:=1.):
	if not enabled or cooldown.get(group,0.)>0.:return
	var index:int=variations.get(group,0)
	var tag:=group+"_"+str(start+index%count)
	var voice:=voices[slot]
	slot=(slot+1)%voices.size()
	voice.stream=bank[tag]
	voice.volume_db=db
	voice.pitch_scale=pitch*PITCHES[index%PITCHES.size()]
	if playback:voice.play()
	cooldown[group]=hold
	variations[group]=index+1

func impact(id:int,finisher:bool):
	var heavy:=finisher or id in HEAVY
	if finisher:sample("Hit",4,1,-9.,.11,.89)
	elif heavy:sample("Hit",2,2,-8.6,.10,.94)
	else:sample("Hit",0,2,-11.,.085)

func split_shell():
	sample("Shell",0,2,-7.,.18)

func block():
	sample("Hit",2,2,-13.,.14,.76)
