extends SceneTree

var checks:=0
var failed:=0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	start.call_deferred()

func check(ok:bool,label:String):
	checks+=1
	if ok:return
	failed+=1
	print("MIX FAIL ",label)

func start():
	var sfx=load("res://code/sound.gd").new()
	root.add_child(sfx)
	await physics_frame
	check(sfx.bank.size()==31 and not sfx.bank.values().has(null),"31 clips load")
	check(sfx.bank.ko.get_length()<.28 and sfx.bank.land.get_length()<.31,"short impact tails")
	check(sfx.bank.perfect.get_length()<.11,"short QTE")
	sfx.cue("whip",.39)
	sfx.cue("sync",.29)
	sfx.cue("jab",.81)
	var first:int=sfx.front[sfx.Lane.HIT]
	var tip:int=sfx.front[sfx.Lane.CUE]
	check(sfx.voices[first].volume_db-sfx.voices[tip].volume_db>=10.,"QTE below contact")
	check(sfx.fades.has(tip),"contact ducks confirmation")
	sfx.cue("ko",.94)
	check(sfx.front[sfx.Lane.HIT]==first and not sfx.takes.has("ko"),"same-frame hits do not stack")
	sfx.cue("land",.78)
	for i in 4:await physics_frame
	sfx.cue("land",.78)
	check(sfx.takes.land==1,"group landing deduplicated")
	sfx.cue("hook",.92)
	check(sfx.front[sfx.Lane.HIT]!=first and sfx.fades.has(first),"different combo beat preserved")
	for i in 7:await physics_frame
	check(not sfx.voices[first].playing,"no old hit still playing")
	sfx.rank_up(1)
	check(not sfx.rank_voice.playing,"baseline style has no rank accent")
	for rank in range(2,8):
		sfx.rank_up(rank)
		check(sfx.rank_voice.playing and sfx.rank_voice.stream!=null and sfx.rank_voice.volume_db<=-15.,"rank %d stays below the impact mix"%rank)
	sfx.clear_mix()
	check(sfx.front.is_empty() and sfx.last.is_empty() and sfx.fades.is_empty(),"reset clears mix state")
	check(not sfx.voices.any(func(voice):return voice.playing),"reset stops playback")
	check(not sfx.rank_voice.playing,"reset stops the rank accent")
	await preload("res://qa/release_fight.gd").finish(sfx)
	print("MIX SUMMARY ",checks," cases, ",failed," failed")
	quit(failed)
