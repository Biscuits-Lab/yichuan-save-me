extends SceneTree

# Rank rules are tested separately from the real combat event wiring.
const MIX := [1, 2, 13, 14, 11, 12, 4, 6, 9, 8]
const LETTERS := ["", "D", "C", "B", "A", "S", "SS", "SSS"]
var game
var style
var checks := 0
var failed := 0

func _initialize():
	if not OS.get_cmdline_user_args().has("--verify") or DisplayServer.get_name() != "headless":
		push_error("Run check_style.gd with --headless and -- --verify")
		quit(2)
		return
	run.call_deferred()

func step(n := 1):
	for i in n:
		await physics_frame

func check(ok: bool, label: String):
	checks += 1
	if not ok:
		failed += 1
	print("STYLE_TEST ", "OK   " if ok else "FAIL ", label)

func varied():
	for i in 100:
		style.hit(MIX[i % MIX.size()])
		if style.tier == 7:
			break

func rules():
	style.reset()
	check(style.tier == 0 and style.peak == 0 and style.meter == 0, "fresh start")
	style.hit(1)
	var first: float = style.meter
	for i in 79:
		style.hit(1)
	check(first > 0 and style.peak < 7, "repeating a single strike cannot peak at SSS")
	var single: float = style.meter
	style.reset()
	for i in 80:
		style.hit(1 + i % 2)
	check(style.peak < 7, "two-move loop cannot reach SSS")
	var looped: float = style.meter
	style.reset()
	var labels_match := true
	var factors_valid := true
	for i in 80:
		style.hit(MIX[i % MIX.size()])
		labels_match = labels_match and style.tier in range(1, 8) and style.label() == LETTERS[style.tier]
		factors_valid = factors_valid and style.multiplier() >= 1.0 and style.multiplier() <= 3.0
	check(labels_match, "letter matches each earned rank")
	check(style.meter > maxf(single, looped), "varied attacks outperform repetition")
	check(style.tier == 7 and style.peak == 7 and style.label() == "SSS", "mixed attacks reach SSS")
	check(factors_valid and is_equal_approx(style.multiplier(), 3.0), "SSS caps at x3")
	style.hurt()
	check(style.tier < 7 and style.peak == 7, "damage drops current rank and keeps the peak")
	for i in 12:
		style.hurt()
	check(style.tier >= 0 and style.meter >= 0, "damage cannot underflow")
	style.reset()
	style.hit(1)
	style.sync(false)
	var normal: float = style.meter
	style.reset()
	style.hit(1)
	style.sync(true)
	check(style.meter > normal and normal >= first, "precise QTE improves on standard timing")
	var before: float = style.meter
	style.dodge()
	check(style.meter > before, "perfect dodge builds style")
	style.reset()
	varied()
	var full: float = style.meter
	for i in 30:
		style.step(1.0 / 60.0)
	check(is_equal_approx(style.meter, full), "brief gap preserves style")
	for i in 180:
		style.step(1.0 / 60.0)
	check(style.meter < full, "idle time decays style")
	for i in 45 * 60:
		style.step(1.0 / 60.0)
	check(style.tier == 0 and style.meter == 0 and style.peak == 7, "full decay keeps best rank")

func combat():
	game.reset_round(false)
	await step(8)
	check(style.peak == 0 and style.tier == 0, "new round clears style")
	game.forced_input = Vector2.DOWN
	await step(42)
	game.forced_input = Vector2.ZERO
	await step(6)
	game.direct("G")
	await step(36)
	check(game.history.has("Press") and game.contacts == 0 and style.meter == 0, "air swing earns no credit")

	game.reset_round(false)
	game.foes[0].hp=4.*game.normal_damage_scale # Wounded-target KO fixture
	await step(8)
	game.command("lock")
	game.direct("J")
	await step(35)
	check(game.contacts == 1 and not game.cue and style.meter > 0, "real hammer awards style on contact without a QTE")
	var struck: float = style.meter
	game.direct("N")
	check(game.tally == 0 and game.queued == 13 and style.meter == struck, "ordinary follow-up input grants no QTE score")
	await step(39)
	game.direct("M")
	await step(63)
	check(game.history.has("Finish") and game.kills > 0 and style.meter > struck, "ground chain carries style through KO")

	game.reset_round(false)
	await step(8)
	game.command("lock")
	var foe = game.locked
	game.player.position = foe.position + Vector3.BACK * 1.1
	await step(3)
	foe.face_hero()
	game.command("shift")
	game.incoming(foe)
	check(not game.perfect_dodge and not game.counter and not style.meter and not game.energy, "passive contact cannot farm dodge style or burst")
	game.enemies_attack = true
	game.incoming(foe)
	game.enemies_attack = false
	check(game.perfect_dodge and game.life == game.MAX_LIFE and style.meter > 0 and not game.cue and not game.tally, "live perfect dodge rewards style without prompting")
	game.reset_round(false)
	await step(8)
	game.command("lock")
	foe = game.locked
	game.player.position = foe.position + Vector3.BACK * 1.1
	await step(3)
	foe.face_hero()
	varied()
	var original: float = style.meter
	game.incoming(foe)
	check(game.life == game.MAX_LIFE and style.meter == original and style.tier == 7, "passive contact preserves SSS and health")
	game.enemies_attack = true
	game.incoming(foe)
	game.enemies_attack = false
	check(game.life < game.MAX_LIFE and style.tier < 7 and style.peak == 7, "actual enemy contact demotes style")

func clocks():
	game.reset_round(false)
	await step(8)
	varied()
	# Enter decay first, so short pauses cannot pass just because of the grace period.
	for i in 180:
		style.step(1.0 / 60.0)
	var before: float = style.meter
	check(before > 0, "meter is live for clock checks")
	game.menu(true)
	await step(12)
	check(is_equal_approx(style.meter, before), "pause freezes decay")
	game.menu(false)
	game.stop = 0.2
	await step(5)
	check(is_equal_approx(style.meter, before), "hit stop freezes decay")
	await step(30)
	check(style.meter < before, "decay resumes when play resumes")
	game.reset_round(true)
	await step(8)
	varied()
	game.time_left = 0.02
	await step(4)
	var at_end: float = style.meter
	await step(190)
	check(game.end == -1 and is_equal_approx(style.meter, at_end) and style.peak == 7, "trial result freezes style and peak")

func tempo_suite():
	# A hit stop holds contact poses, but the pursuit clock is reserved for
	# explicit executions. Check every tick through recovery, including air.
	for attack in ["J","G","B","V","M"]:
		game.reset_round(false)
		await step(6)
		game.direct(attack)
		var steady:=true
		var contact:=false
		for tick in 82:
			await step()
			if game.stop>0:contact=true
			if game.tempo!=1. or game.hero.pace!=1. or Engine.time_scale!=1. or game.cue or game.shock.active or game.tally:steady=false
		check(contact and game.contacts>0,attack+" keeps authored hit stop")
		check(steady and not game.move,attack+" has no QTE slowdown through recovery")
	game.reset_round(false)
	await step(7)
	game.direct("J")
	await step(57)
	check(game.move==4 and game.confirmed and not game.cue,"late input still inside native cancel frames")
	game.direct("N")
	await step(2)
	check(game.tally==0 and game.tempo==1. and game.move==13,"late link keeps normal speed")
	await step(28)
	check(game.history.has("K3") and game.contacts==2,"late follow-up reaches target")
	game.reset_round(false)
	await step(7)
	game.attack_gate=6.0 # isolate timeout from damage breaking the chain
	game.direct("G")
	await step(17)
	check(not game.cue and game.tempo==1. and game.chain==1,"jab builds normal chain without focus")
	await step(138)
	print("STYLE_TEST combo after 155 frames ",[game.chain,game.chain_t,game.life])
	check(game.chain==1 and game.chain_t>.20,"2.8 second continuity after a jab")
	await step(31)
	check(game.chain==0,"chain drops after grace expires")
	game.reset_round(true)
	await step(8)
	game.command("lock")
	game.direct("G")
	await step(11)
	game.direct("H")
	await step(24)
	check(game.special_input(2) and game.shock.active,"a charged target can begin explicit focus")
	for i in 90:
		await step()
		if game.shock.beat==1 and game.cue and game.tempo<1.:break
	check(game.cue and game.tempo<1. and game.tally==0,"slow motion starts on the first execution input")
	var start_time:float=game.time_left
	await step(32)
	check(game.tempo<1. and absf(start_time-game.time_left-32./60.)<.022,"time attack is still wall-clock during slow motion")
	game.menu(true,true)
	var frozen:float=game.cue_age
	await step(9)
	check(game.cue_age==frozen,"pause freezes QTE despite slow motion")
	game.menu(false)
	var struck:float=style.meter
	game.command(game.cue_key)
	await step(1)
	check(game.tally==1 and game.tempo==1. and style.meter>struck,"execution answer restores speed and grants QTE style")
	game.reset_round(false)
	check(game.tempo==1. and game.hero.pace==1. and game.style.tier==0,"reset during focus restores pace and rank")
	game.circuit.enter()
	await step(4)
	game.circuit.earn(0.,100)
	check(game.run_score==100,"base score earn")
	varied()
	game.circuit.earn(0.,100)
	check(game.run_score==400,"SSS triples combat score")
	check(style.result(24000)=="SSS","peak plus score qualifies for SSS")
	for i in 3:style.hurt()
	check(style.result(24000)!="SSS","three hits taken cap the clear grade")

func run():
	game = load("res://Fight.tscn").instantiate()
	root.add_child(game)
	game.enemies_attack=false # Isolate input timing from enemy AI. Route and boss suites test live attacks.
	game.skip_intro()
	# Isolate manual attacks and command routes. Automatic entry is exercised by check_shockchain.
	game.auto_music=false
	await step(12)
	style = game.style
	rules()
	await combat()
	await clocks()
	await tempo_suite()
	print("STYLE_TEST SUMMARY ", checks, " cases, ", failed, " failed")
	await preload("res://qa/release_fight.gd").finish(game)
	quit(1 if failed else 0)
