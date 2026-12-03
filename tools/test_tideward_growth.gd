extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const Combat = preload("res://scripts/tideward_combat.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")
const LEVELS := {"常见": [2, 7, 0], "稀有": [2, 6, 10], "史诗": [2, 5, 9], "传说": [1, 4, 8]}
var failures := 0
var checks := 0
var game: Node
var proof := OS.get_environment("TIDEWARD_GROWTH_PROOF")

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func catalog() -> Array:
	var out := []
	for id in Data.CREATURES.keys() + Monsters.ROSTER.keys():
		var rarity := Data.rarity(id)
		var levels: Array = LEVELS[rarity]
		var spec := Data.creature(id)
		var names := []
		for index in 4:
			var move := Data.skill(id, index)
			if not move.is_empty():
				names.append([move.name, move.get("kind", "hit")])
		var rows := []
		for stars in range(1, Data.MAX_STARS + 1):
			var previous := 0
			for level in range(1, Data.MAX_LEVEL + 1):
				var member := Data.member(id, level)
				member.stars = stars
				member.hp = Data.max_hp(member)
				var expected := 1 + int(level >= levels[0]) + int(stars >= 2 and level >= levels[1]) + int(stars == 3 and levels[2] > 0 and level >= levels[2])
				var count := Data.skill_count(member)
				var first := Combat.attack_preview(member, member, Data.skill(id, 0), 1, 0, false)
				var prefix := "%s Lv%d %d星 " % [id, level, stars]
				check(count == expected, prefix + "unlock thresholds")
				check(first >= previous and first > 0 and first * 2 < member.hp, prefix + "neutral opening damage is progressive and below half health")
				if stars > 1:
					check(first > rows[(stars - 2) * Data.MAX_LEVEL + level - 1][1], prefix + "promotion improves first-hit damage")
				for i in count:
					check(not Data.skill(id, i).is_empty(), prefix + "unlocked skill exists")
				previous = first
				rows.append([count, first, member.hp, Data.heal_power(member), Data.focus_power(member)])
		out.append({"id": id, "name": spec.name, "rarity": rarity, "skills": names, "rows": rows})
	return out

func key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	root.push_input(ev)
	ev.pressed = false
	root.push_input(ev)

func settle_turn() -> void:
	for i in 14:
		if game.timer <= 0:
			return
		game._process(game.timer + 0.001)

func run() -> void:
	var profiles := catalog()
	game = preload("res://scenes/tideward.tscn").instantiate()
	game.save_path = "user://growth-%d.save" % OS.get_process_id()
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	var hero := Data.member("snow_king", 8)
	hero.stars = 3
	hero.hp = Data.max_hp(hero) - 29
	game.party.assign([hero])
	game.carried.assign([hero.id])
	game.begin_battle("overheat_kiln", 8)
	settle_turn()
	check(game.enemy.stars == 3 and Data.skill_count(game.enemy) == 4, "Boss uses its natural three-star profile")
	if not proof.is_empty():
		DirAccess.make_dir_recursive_absolute(proof)
		var f := FileAccess.open(proof.path_join("curves.json"), FileAccess.WRITE)
		f.store_string(JSON.stringify(profiles))
		f.close()
		if DisplayServer.get_name() != "headless":
			for i in 4:
				await process_frame
			await RenderingServer.frame_post_draw
			check(root.get_texture().get_image().save_png(proof.path_join("battle.png")) == OK, "Four skill battle HUD captured")
			var registered := []
			for button in game.view.buttons:
				if button.action == "attack":
					registered.append(button.index)
			check(registered == [0, 1, 2, 3], "All four skill controls are registered for mouse and focus")
	var hp: int = hero.hp
	key(KEY_8)
	check(game.anim_move == 2 and game.anim_side == 0, "Keyboard 8 uses the learned third skill")
	game._process(game.WINDUP + 0.001)
	check(hero.hp == mini(Data.max_hp(hero), hp + Data.heal_power(hero)), "Heal grants exactly its listed amount")
	settle_turn()
	key(KEY_8)
	check(game.can_act() and not game.skill_available(hero, 2, true), "Healing is limited to once per creature per battle")
	var before: int = game.attack_damage(0)
	key(KEY_9)
	check(game.anim_move == 3 and game.anim_side == 0, "Keyboard 9 prepares the fourth skill")
	settle_turn()
	check(not game.skill_available(hero, 3, true) and game.attack_damage(0) == before + Data.focus_power(hero), "Focus raises the next preview by the listed value")
	var expected: int = mini(game.attack_damage(0), game.enemy.hp)
	var target_hp: int = game.enemy.hp
	key(KEY_1)
	game._process(game.WINDUP + 0.001)
	check(target_hp - game.enemy.hp == expected and game.tactics_for(hero, true).charge == 0, "Focus raises the actual hit once")
	game.begin_battle("moss", 1)
	settle_turn()
	check(game.skill_available(hero, 3, true), "A new battle refreshes limited techniques")
	hero.stars = 1
	hero.level = 1
	key(KEY_8)
	key(KEY_9)
	check(game.can_act(), "Locked shortcuts consume no turn")
	var old := {"id": "moss", "level": 2, "rank": 0}
	check(Data.skill_count(old) == 2 and Data.skill_power(old) == Data.skill_power(Data.member("moss", 2)), "Missing star fields default to one star")
	print("TIDEWARD GROWTH: %d species, %d profiles, %d checks, %d failures" % [profiles.size(), profiles.size()*30, checks, failures])
	quit(1 if failures else 0)

