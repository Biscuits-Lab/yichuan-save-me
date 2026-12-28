extends SceneTree
## Hit-confirm and input buffering matrix. All moves come from actual pad events.
const BUTTONS:={"□":JOY_BUTTON_X,"△":JOY_BUTTON_Y,"×":JOY_BUTTON_A,"○":JOY_BUTTON_B}
const CLASSES:={"□":[1,2,3],"△":[4],"×":[11,12,13],"○":[14]}
const LONG:=[
	"□△×○","○×△□","×○□△×","△□○×△","×××□□□","△△△○○○",
	"□□□×××□","○△×□×△○","□△×○○×△□","△□○×△□○×",
	"□□□□□□□□","△△△△△△△△","××××××××","○○○○○○○○"
]
var g
var cases:=0
var failures:=0
var hits:=0
var longs:=0
var total_inputs:=0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name()!="headless":
		quit(2)
		return
	run.call_deferred()

func fail(reason:String,seq:String,mode:String):
	failures+=1
	print("MIX FAIL ",seq," ",mode," ",reason," history=",g.history," move=",g.move," frame=",g.frame," queued=",g.queued," pending=",g.pad.pending," gap=",g.gap(g.locked) if g.locked else -1.," contacts=",g.contacts)

func tap(button:JoyButton):
	for state in [true,false]:
		var event:=InputEventJoypadButton.new()
		event.device=0
		event.button_index=button
		event.pressed=state
		event.pressure=1. if state else 0.
		g.pad.dispatch(event)

func exercise(seq:String,mode:String):
	cases+=1
	if seq.length()>3:longs+=1
	g.reset_round(false)
	g.enemies_attack=false
	for i in 7:await physics_frame
	g.locked=g.foes[0]
	var foe=g.locked
	# Keep the same ordinary enemy for all eight strikes; manual entry mode.
	foe.hp=80.
	foe.max_hp=80.
	foe.display_hp=80.
	g.player.position=foe.position+Vector3.BACK*1.12
	g.face(foe.position)
	await physics_frame
	var sent:=1
	var acts:=0
	var prior:=0
	var old_hp:float=foe.hp
	var press_at:=0
	tap(BUTTONS[seq[0]])
	for frame in 100*seq.length():
		if g.shock.active or g.tech_kind or g.dash or g.end:
			fail("unexpected non-attack state",seq,mode)
			return
		if acts!=g.history.size():
			if acts>=seq.length() or acts+1!=g.history.size() or g.move not in CLASSES[seq[acts]]:
				fail("wrong move or duplicate input at #"+str(acts+1),seq,mode)
				return
			if acts>0 and (g.contacts<=prior or foe.hp>=old_hp):
				fail("previous attack failed to land",seq,mode)
				return
			if g.target!=foe or not g.hero.player.has_animation(g.anim):
				fail("invalid target or missing move "+g.anim,seq,mode)
				return
			acts+=1
			prior=g.contacts
			old_hp=foe.hp
			match mode:
				"early":press_at=maxi(3,g.Moves.TABLE[g.move][2]-7)
				"impact":press_at=g.Moves.TABLE[g.move][2]
				"late":press_at=g.Moves.TABLE[g.move][4]-1
				"double":press_at=g.Moves.TABLE[g.move][4]-4
		if not g.move:
			if acts!=seq.length() or sent!=acts:
				fail("returned to idle before all links",seq,mode)
				return
			if g.contacts<=prior or foe.hp>=old_hp:
				fail("final hit did not land",seq,mode)
				return
			var count:int=g.contacts
			for idle in 13:await physics_frame
			if g.move or g.queued or g.pad.pending or g.history.size()!=sent or g.contacts!=count or g.locked!=foe:
				fail("stale input or target drift after recovery",seq,mode)
				return
			hits+=count
			total_inputs+=sent
			return
		if sent<seq.length():
			var next:bool=sent==acts and g.frame>=press_at
			if mode=="double" and sent==acts+1 and g.frame>=press_at+2:next=true
			if next:
				tap(BUTTONS[seq[sent]])
				sent+=1
		await physics_frame
	fail("timeout",seq,mode)

func mix_check(ok:bool,label:String):
	if ok:return
	failures+=1
	print("MIX AUDIO FAIL ",label)

func verify_sound():
	# Exercise the actual mixer without enabling speakers under --verify.
	var sfx=g.sfx
	mix_check(sfx.bank.size()==38 and not sfx.bank.values().has(null),"31 legacy and 7 combat clips load")
	mix_check(g.music.stream.resource_path=="res://audio/ElvisMade - BEEF.mp3" and g.music.stream.loop and is_equal_approx(g.music.stream.bpm,140.),"looping background track")
	sfx.reset_combat()
	sfx.impact(1,false)
	var first:int=sfx.slot
	var light=sfx.voices[posmod(first-1,sfx.voices.size())]
	mix_check(light.stream==sfx.bank.Hit_0 and light.volume_db<=-10.,"first light contact stays below full scale")
	sfx.impact(4,true)
	sfx.block()
	mix_check(sfx.slot==first and sfx.variations.Hit==1,"same-frame hits and blocks do not stack")
	sfx.split_shell()
	sfx.split_shell()
	mix_check(sfx.variations.Shell==1 and sfx.slot==(first+1)%sfx.voices.size(),"fracture has its own cooldown")
	sfx.advance(.09)
	sfx.impact(1,false)
	var second=sfx.voices[posmod(sfx.slot-1,sfx.voices.size())]
	mix_check(second.stream==sfx.bank.Hit_1 and second.volume_db==light.volume_db,"next combo hit varies at the same level")
	sfx.advance(.11)
	sfx.impact(4,true)
	var heavy=sfx.voices[posmod(sfx.slot-1,sfx.voices.size())]
	mix_check(heavy.stream==sfx.bank.Hit_4 and heavy.volume_db<=-8. and heavy.volume_db>light.volume_db,"finisher is distinct and headroom is preserved")
	sfx.advance(.12)
	sfx.block()
	var block=sfx.voices[posmod(sfx.slot-1,sfx.voices.size())]
	mix_check(block.volume_db<light.volume_db,"block stays below the contact")
	sfx.reset_combat()
	mix_check(sfx.cooldown.is_empty() and sfx.variations.is_empty(),"restart clears the mix state")
	mix_check(sfx.voices.all(func(voice):return not voice.playing and voice.stream==null) and not sfx.rank_voice.playing,"restart releases the voices")

func run():
	g=load("res://Fight.tscn").instantiate()
	root.add_child(g)
	g.auto_music=false
	g.auto_burst=false
	verify_sound()
	var modes:=["early","impact","late","double"]
	var args:=OS.get_cmdline_user_args()
	for mode in modes:
		if not args.has("--all") and mode!="early" and not args.has("--"+mode):continue
		if args.has("--only") and not args.has("--"+mode):continue
		for a in BUTTONS:
			for b in BUTTONS:
				for c in BUTTONS:
					await exercise(a+b+c,mode)
		for route in LONG:await exercise(route,mode)
		print("MIX checkpoint ",mode," cases=",cases," failures=",failures)
	print("MIX SUMMARY cases=",cases," triples=",cases-longs," extended=",longs," presses=",total_inputs," contacts=",hits," failed=",failures)
	quit(1 if failures or not cases else 0)
