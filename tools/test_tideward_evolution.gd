extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const Combat = preload("res://scripts/tideward_combat.gd")
const Save = preload("res://scripts/tideward_save.gd")
const Evo = Data.Evolution

var game: Node
var failures := 0
var checks := 0
var matchups := 0
var knockouts := 0
var largest_ratio := 0.0
var largest_hit := ""
var inspected_poses := 0
var proof := OS.get_environment("TIDEWARD_EVOLUTION_PROOF")
var save_path := "user://evolution-%d.save" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("run")

func check(passed: bool, label: String) -> void:
	checks += 1
	if not passed:
		failures += 1
		if failures <= 25:
			push_error(label)

func settle() -> void:
	for i in 15:
		if game.timer <= 0.0:
			return
		game._process(game.timer + 0.002)

func press(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func snap(label: String) -> void:
	if proof.is_empty() or DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute(proof)
	game.view.queue_redraw()
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(proof.path_join(label + ".png")) == OK, label)

func examine_art(id: String) -> void:
	var path := Evo.ATLAS_DIRECTORY.path_join(id + ".png")
	check(ResourceLoader.exists(path), id + " exported atlas exists")
	if not ResourceLoader.exists(path):
		return
	var texture = load(path)
	check(texture != null and texture.get_size() == Vector2(448, 352), id + " 4 by 4 frames")
	if DisplayServer.get_name() == "headless" or texture == null:
		return
	var img: Image = texture.get_image()
	if img.is_compressed():
		img.decompress()
	var poses := {}
	for index in 16:
		var cell := img.get_region(Rect2i((index % 4)*112, (index / 4)*88, 112, 88))
		var bounds := cell.get_used_rect()
		check(bounds.size.x >= 12 and bounds.size.y >= 23 and bounds.position.x > 0 and bounds.end.x < 112 and bounds.end.y >= 72 and bounds.end.y <= 76, id + " transparent trim and grounded frame " + str(index))
		poses[hash(cell.get_data())] = true
		inspected_poses += 1
	check(poses.size() == 16, id + " poses are distinct")

func verify_curves() -> void:
	check(Data.SPECIES.size() == 44 and Evo.DESIGN.data.forms.size() == 44, "All 44 collectible species covered")
	check(Evo.form("overheat_kiln").is_empty() and Evo.form("spindle_cat").is_empty(), "Encounter-only bosses excluded")
	var form_names := {}
	for id in Data.SPECIES:
		var profile := Evo.form(id)
		check(not profile.is_empty(), id + " design exists")
		form_names[profile.form] = true
		var rule := Evo.rule(id)
		examine_art(id)
		for level in range(6, 11):
			for stars in range(1, 4):
				for rank in range(4):
					var original := Data.member(id, level)
					original.stars = stars
					original.rank = rank
					var attacker := original.duplicate()
					attacker.awakened = true
					attacker.hp = Data.max_hp(attacker)
					check(Data.power(attacker)-Data.power(original) == int(rule.attack) and Data.max_hp(attacker)-Data.max_hp(original) == int(rule.hp), id + " stat budget")
					check(Data.skill_count(original) == Data.skill_count(attacker), id + " ordinary skill slots")
					var moves := [Data.skill(id, 0), Data.skill(id, 1)]
					if Evo.is_equippable(id):
						moves.append(Evo.move(attacker))
					for target in Data.SPECIES:
						var foe := Data.member(target, level)
						foe.stars = stars
						foe.rank = rank
						foe.hp = Data.max_hp(foe)
						var best := 0
						for move in moves:
							best = maxi(best, Combat.attack_preview(attacker, foe, move, 1, 0, false))
						matchups += 1
						knockouts += int(best >= int(foe.hp))
						if float(best)/foe.hp > largest_ratio:
							largest_ratio = float(best)/foe.hp
							largest_hit = "%s vs %s at Lv.%d, %d star, rank %d: %d/%d" % [id,target,level,stars,rank,best,foe.hp]
	check(form_names.size() == 44, "Each evolution has a distinct name")
	check(matchups == 116160 and knockouts == 0 and is_equal_approx(largest_ratio,40.0/45.0), "Live combat matches design opening-hit audit")

func panel_and_save() -> void:
	game.select_starter(0)
	var member: Dictionary = game.party[0]
	game.toggle_carried()
	game.activate("open_evolution")
	check(game.evolution_panel and game.state == game.State.FUSION, "Carried roster opens the two-form preview")
	game.activate("awaken")
	check(not member.awakened, "Cannot evolve below thresholds")
	member.level = 6
	member.wins = 2
	game.activate("awaken")
	check(not member.awakened, "Three participated victories required")
	member.wins = 3
	await snap("01-before")
	game.activate("awaken")
	game.activate("awaken")
	check(member.awakened and member.hp == 53 and Data.power(member) == 11, "Confirm exactly once through menu")
	check(not member.get("evolution_prepared", false), "Original second move remains equipped on evolution")
	member.hp = 31
	game.checkpoint()
	var saved := Save.read(save_path)
	check(not saved.is_empty() and saved.party[0].awakened and saved.party[0].hp == 31 and not saved.party[0].get("evolution_prepared",false), "Prior awakened save without loadout retains HP and default move")
	var legacy_file := FileAccess.open(save_path, FileAccess.READ)
	var legacy: Dictionary = legacy_file.get_var()
	legacy_file.close()
	legacy.version = 13
	legacy.party[0].erase("evolution_prepared")
	check(Save.write(save_path+".v13", legacy), "Write V13 fixture")
	var migrated := Save.read(save_path+".v13")
	check(migrated.party[0].hp == 31 and Data.member_name(migrated.party[0]) == "折屏糯龟" and not migrated.party[0].evolution_prepared, "V13 already-awakened companion inherits its own form without healing or equipping")
	game.activate("prepare_evolution")
	saved = Save.read(save_path)
	check(saved.party[0].get("evolution_prepared",false), "Loadout persists")
	await snap("02-equipped")
	game.activate("prepare_evolution")
	check(not member.evolution_prepared, "Original move can be restored")
	game.activate("prepare_evolution")
	press(KEY_ESCAPE)
	press(KEY_ESCAPE)
	check(game.state == game.State.EXPLORE, "Return to exploration")
	await snap("03-follow")
	game.begin_battle("moss", 6)
	settle()
	check(game.view.creature_atlas("moss",true) != game.view.creature_atlas("moss",false) and not game.enemy.awakened, "Same-species enemy stays in base form")
	await snap("04-same-species-battle")
	press(KEY_2)
	game._process(game.WINDUP + 0.001)
	check(game.partner_guard == "moss" and member.hp == 34, "Equipped technique responds to battle keyboard")
	await snap("05-shield")
	settle()
	check(game.partner_guard.is_empty(), "Opponent consumes the shield on its next actual hit")
	check(game.battle_skill(member,1,true).name == Data.skill("moss",1).name, "Original skill returns after cast")
	var ally := Data.member("tide",6)
	game.add_partner(ally)
	game.toggle_carried()
	game.switch_carried(1)
	settle()
	check(game.active_member().id == "tide", "Regular battle switch sends the second pet")
	game.toggle_carried()
	game.switch_carried(0)
	settle()
	check(game.active_member().id == "moss", "Original pet returns through battle switch")
	check(not game.battle_skill(member,1,true).has("evolution"), "Switching keeps per-creature usage")
	game.begin_battle("moss",6)
	check(game.battle_skill(member,1,true).has("evolution"), "New battle refreshes optional move")
	var twin := Data.member("moss", 6)
	var twin_key: String = game.add_partner(twin)
	game.tactics_for(member,true).evolution_spent = true
	check(twin_key != Data.member_key(member) and not game.tactics_for(twin,true).evolution_spent, "Same-species companions keep individual use records")
	check(Data.member_name(twin) == "糯糯龟" and not game.battle_skill(twin,1,true).has("evolution"), "Another individual keeps base form and original move")

func actual_turns() -> void:
	for id in Data.SPECIES:
		var profile := Evo.form(id)
		for level in [6,8,10]:
			var actor := Data.member(id,level)
			actor.awakened = true
			actor.wins = 3
			actor.evolution_prepared = Evo.is_equippable(id)
			actor.hp = floori(Data.max_hp(actor)/2.0)
			game.party.assign([actor])
			game.lead = 0
			game.carried.assign([id])
			game.begin_battle("overheat_kiln",10)
			settle()
			game.turn = 2
			if profile.route == "finish":
				game.enemy.hp = floori(Data.max_hp(game.enemy)/2.0)
			game.meme_guard = profile.route == "pierce"
			var slot := 1 if actor.evolution_prepared or profile.route == "guard_mend" else 0
			var before_hp: int = actor.hp
			var enemy_hp: int = game.enemy.hp
			var expected: int = mini(enemy_hp,game.attack_damage(slot))
			game.attack(slot)
			game._process(game.WINDUP + 0.001)
			check(enemy_hp-game.enemy.hp == expected, id + " actual damage equals preview")
			var spent: bool = game.tactics_for(actor,true).evolution_spent
			check(spent == (Evo.rule(id).category != "属性特化"), id + " correct one-use trigger")
			if profile.route in ["brace","patch","mend","guard_mend"]:
				var points := (4 if profile.route == "patch" else 3) + Evo.stage(level)
				check(int(actor.hp)-before_hp == points, id + " healing tier")
			if actor.evolution_prepared:
				check(not game.battle_skill(actor,1,true).has("evolution"),id + " original slot restored")
			if profile.route == "rhythm":
				check(int(game.attack_damage(0)) == Combat.attack_preview(actor,game.enemy,Data.skill(id,0),3,0,false), id + " no repeated passive damage")

func run() -> void:
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = save_path
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	verify_curves()
	await panel_and_save()
	actual_turns()
	for tail in ["",".bak",".tmp",".v13",".v13.bak"]:
		DirAccess.remove_absolute(save_path+tail)
	print("TIDEWARD EVOLUTION: 44 species; %d opening matchups; %d one-hit KOs; worst %s; %d rendered atlas cells; %d checks; %d failures" % [matchups,knockouts,largest_hit,inspected_poses,checks,failures])
	quit(int(failures > 0))
