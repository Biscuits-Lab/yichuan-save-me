extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")
const Save = preload("res://scripts/tideward_save.gd")
const View = preload("res://scripts/tideward_view.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const World = preload("res://scripts/tideward_world.gd")
const Encounters = preload("res://scripts/tideward_encounters.gd")
const Inner = preload("res://scripts/tideward_inner.gd")

var game: Node
var checks := 0
var failures := 0
var save_path := "res://.tools/tideward-memes-%d.save" % Time.get_ticks_usec()

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
	return condition

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func settle_turn() -> void:
	for i in range(18):
		if game.timer <= 0.0:
			return
		game._process(game.timer + 0.001)
	check(false, "Turn did not settle")

func reachable(map_id: String) -> Dictionary:
	var gate_id: String = World.LOCATIONS[map_id].gates[0]
	var start := Vector2i(World.approach(World.GATES[gate_id]))
	var frontier := [start]
	var visited := {start: true}
	var read_index := 0
	while read_index < frontier.size():
		var cell: Vector2i = frontier[read_index]
		read_index += 1
		for step in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]:
			var next: Vector2i = cell + step
			if not visited.has(next) and World.walkable(map_id, Vector2(next)):
				frontier.append(next)
				visited[next] = true
	return visited

func test_atlas(id: String, rows: int) -> void:
	var atlas: Image = View.MONSTER_SPRITES[id].get_image()
	if not check(atlas.get_size() == Vector2i(448, rows * 88), id + " has the exact atlas grid"):
		return
	for y in range(rows):
		var hashes := {}
		for x in range(4):
			var cell := atlas.get_region(Rect2i(x * 112, y * 88, 112, 88))
			var ink := cell.get_used_rect()
			check(ink.has_area() and ink.position.x > 0 and ink.position.y > 0 and ink.end.x < 112 and ink.end.y in [75, 76, 77, 78], id + " has intact frame %d,%d and a common foot line" % [x, y])
			hashes[hash(cell.get_data())] = true
		check(hashes.size() == 4, id + " keeps four distinct poses in row %d" % y)

func test_snow_king_review_pose() -> void:
	var atlas: Image = View.MONSTER_SPRITES["snow_king"].get_image()
	var open_cell := Rect2i(112, 0, 112, 88)
	var portrait := atlas.get_region(open_cell)
	var visible := portrait.get_used_rect()
	var card_source := View.RecruitFolio.portrait_source("snow_king", atlas)
	check(Data.portrait_frame("snow_king") == 1, "Snow King's static portraits use his open-eyed idle pose")
	check(card_source == Rect2i(open_cell.position + visible.position, visible.size), "Recruitment uses the trimmed open pose in atlas coordinates for both ink and color")
	# Each open pupil fills several rows. The blink in the adjacent idle cell is a thin arc.
	for eye_left: int in [51, 62]:
		var filled_rows := 0
		for y in range(32, 41):
			var blue_pixels := 0
			for x in range(eye_left, eye_left + 10):
				var pixel := portrait.get_pixel(x, y)
				if pixel.a8 >= 145 and pixel.g8 < 130 and pixel.b8 - pixel.r8 > 50 and pixel.b8 - pixel.g8 > 36:
					blue_pixels += 1
			if blue_pixels >= 2:
				filled_rows += 1
		check(filled_rows >= 4, "Snow King's review portrait has an open blue eye at x=%d" % eye_left)

func test_roster() -> void:
	var grades := {"普通": 0, "精英": 0, "首领": 0}
	for id in Monsters.ROSTER:
		var m: Dictionary = Monsters.ROSTER[id]
		grades[m.tier] += 1
		if Monsters.can_capture(id):
			check(not World.habitat_of(id).is_empty() and not m.has("pos"), id + " has a wild habitat instead of a fixed position")
		else:
			var map_id: String = m.location
			var cells := reachable(map_id)
			check(World.walkable(map_id, m.pos), id + " stands on walkable ground")
			var close := cells.keys().any(func(p: Vector2i) -> bool: return Vector2(p).distance_to(m.pos) < 16.0)
			check(close, id + " can be reached from the road entrance")
		check((id in Data.SPECIES) == Monsters.can_capture(id) and Data.affinity(id, "moss") > 0.0, id + " has a valid role in the catalog")
		check(Data.rarity(id) in Data.RARITY_COLORS, id + " has a supported rarity")
		test_atlas(id, 1 + m.moves.size())
	check(grades == {"普通": 29, "精英": 26, "首领": 2} and Data.SPECIES.size() == 72, "The roster has 57 foes, of which 55 can join the 17 original companions")
	check(Data.creature("hachiware_cat").name == "小猫小八" and World.habitat_of(Monsters.XIAOBA) == "forest", "Older Xiaoba keys still resolve to the gray forest cat")
	check(Data.creature(Monsters.HACHIWARE).name == "ハチワレ" and Data.creature("chiikawa_cloud").name == "ちいかわ", "The two series entries use their official Japanese names")
	check(Data.creature(Monsters.USAGI).name == "乌萨奇" and World.habitat_of(Monsters.USAGI) == "mine" and Monsters.USAGI in Monsters.DRAW_ROSTER, "Usagi joins the other two series companions in the mine and the draw pool")
	check(View.MONSTER_SPRITES[Monsters.XIAOBA] != View.MONSTER_SPRITES[Monsters.HACHIWARE], "Xiaoba and Hachiware display distinct atlases")

func test_encounter_tables() -> void:
	for chapter in range(World.Chapter.COMPLETE + 1):
		for zone in World.WILD:
			var rows := Encounters.table(zone, chapter, Inner.Step.COMPLETE)
			check(rows.is_empty() != World.map_open(zone, chapter, Inner.Step.COMPLETE), "Encounter tables follow map progression")
			if rows.is_empty():
				continue
			var total := 0.0
			var listed := {}
			for row in rows:
				total += row.percent
				listed[row.id] = true
			check(is_equal_approx(total, 100.0) and listed.size() == rows.size(), "%s at chapter %d has distinct creatures and totals 100 percent" % [zone, chapter])
	var sky := Encounters.rarity_shares(Encounters.table("sky", World.Chapter.COMPLETE, Inner.Step.COMPLETE))
	check(is_equal_approx(sky["稀有"], 85.0) and is_equal_approx(sky["传说"], 3.0), "The absent common tier goes to the cloud port's rare species")
	var early := Encounters.table("forest", World.Chapter.FOREST, Inner.Step.RECORD)
	var forest_cleared := Encounters.table("forest", World.Chapter.OASIS, Inner.Step.RECORD)
	check(early.all(func(row: Dictionary) -> bool: return row.rarity in ["常见", "稀有"]), "Beginners meet only common and rare wildlife")
	check(forest_cleared.any(func(row: Dictionary) -> bool: return row.id == "spin_raccoon" and row.percent > 0.0), "Restoring the forest unlocks epic encounters")
	var after_beacon := Encounters.table("coast", World.Chapter.MINE, Inner.Step.RECORD)
	var postgame := Encounters.table("coast", World.Chapter.COMPLETE, Inner.Step.RECORD)
	var before_beacon := Encounters.table("coast", World.Chapter.COAST, Inner.Step.RECORD)
	check(not before_beacon.any(func(row: Dictionary) -> bool: return row.id == "loopy"), "Loopy waits for the beacon before appearing in the tidal flats")
	check(after_beacon.any(func(row: Dictionary) -> bool: return row.id == "loopy" and row.rarity == "传说" and is_equal_approx(row.percent, 1.0 / 3.0)), "Loopy shares the existing coastal legendary rate")
	for example in [[after_beacon, 1.0], [postgame, 3.0]]:
		var legendary: float = Encounters.rarity_shares(example[0])["传说"]
		check(is_equal_approx(legendary, example[1]), "Legendary shares reflect the beacon and postgame milestones")
	var rng := RandomNumberGenerator.new()
	rng.seed = 272
	var counts := {}
	for _roll in range(6000):
		var id := Encounters.choose(after_beacon, rng)
		counts[id] = counts.get(id, 0) + 1
	check(counts.size() == after_beacon.size(), "Weighted rolls can select every advertised species")
	var snow := float(counts.get("snow_king", 0)) / 6000.0
	check(snow > 0.001 and snow < 0.007, "Snow King samples near its third of the coastal legendary share")
	check(Encounters.table(Inner.RELAY, World.Chapter.COMPLETE, Inner.Step.RECORD).is_empty(), "The old path opens only with inner progress")

func approach(id: String) -> void:
	var spec: Dictionary = Monsters.ROSTER[id]
	game.location = spec.location
	game.player = spec.pos
	game.reset_trail()
	game.play_location_music()

func encounter(id: String) -> bool:
	if Monsters.can_capture(id):
		game.location = World.habitat_of(id)
		if Inner.contains(game.location):
			game.chapter = World.Chapter.COMPLETE
			game.inner_step = maxi(game.inner_step, Inner.REQUIRED[game.location])
			if Inner.ARCHIVE not in game.visited:
				game.visited.append(Inner.ARCHIVE)
		game.player = World.waypoint_arrival(game.location)
		game.reset_trail()
		game.begin_battle(id, Monsters.ROSTER[id].level)
	else:
		approach(id)
		check(game.interaction() == id, id + " has an accessible boss interaction")
		press(KEY_E)
		check(game.state == game.State.ENCOUNTER and game.enemy.is_empty(), id + " is revealed only after resolving its field clue")
	settle_turn()
	return check(game.can_act() and game.enemy.get("id") == id, id + " starts the correct battle")

func capture(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	DirAccess.make_dir_recursive_absolute("res://output/previews")
	game.view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	var path := "res://output/previews/tideward-meme-" + name + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, "Captured " + name)

func test_effects() -> void:
	# The first retaliatory hit checks damage, shield consumption and safe retreat.
	if encounter("rest_capybara"):
		var hp: int = game.active_member().hp
		press(KEY_1)
		settle_turn()
		check(game.turn == 1 and hp - game.active_member().hp == 4 and game.meme_guard, "Capybara charges and guards on round one")
		var full := Data.damage(game.active_member(), game.enemy, 1)
		check(game.attack_damage(1) == ceili(full / 2.0), "Guard halves the displayed and actual next hit")
		press(KEY_6)
		settle_turn()
		check(game.state == game.State.EXPLORE and not game.meme_guard and game.meme_cleared.is_empty(), "Retreat clears guard without marking a victory")
	check(not game.meme_available("overheat_kiln") and not game.meme_available("spindle_cat"), "Both boss gates start closed")
	check(Monsters.action("overheat_kiln", 2, 65, 65) == 0 and Monsters.action("overheat_kiln", 2, 32, 65) == 1, "Boss action cadence accelerates at half health")
	game.party.assign([Data.member("moss", 7), Data.member("tide", 8)])
	game.carried.assign(["moss", "tide"])
	game.seen.assign(["moss", "tide"])
	game.qa_passed = true
	game.released = true
	game.chapter = World.Chapter.RETURN
	check(game.meme_available("overheat_kiln") and game.meme_available("spindle_cat"), "Approvals and the repaired build unlock the optional bosses")
	if encounter("wrong_way_penguin"):
		game.turn = 2
		game.enemy_turn()
		check(game.anim_side == 1 and game.anim_move == 1 and not game.striking, "Penguin chooses the ice plow wind-up on turn three")
		game._process(game.WINDUP + 0.001)
		check(game.meme_guard and game.striking and game.hit_side == 0, "Penguin's ice plow hits and raises its shield")
		await capture("penguin-shield")
		settle_turn()
		press(KEY_6)
		settle_turn()
	if encounter("spin_raccoon"):
		game.turn = 2
		var hp: int = game.active_member().hp
		game.enemy_turn()
		game._process(game.WINDUP + 0.001)
		check(game.meme_guard and game.active_member().hp == hp, "Raccoon's guard action is a separate non-damaging move")
		await capture("raccoon-guard")
		settle_turn()
		press(KEY_6)
		settle_turn()
	if encounter("overheat_kiln"):
		game.enemy.hp = 30
		game.turn = 1
		game.enemy_turn()
		game._process(game.WINDUP + 0.001)
		check(game.anim_move == 1 and game.hit_side == 0, "Kiln uses its flame release on an even round below half health")
		await capture("kiln-boss")
		settle_turn()
		press(KEY_6)
		settle_turn()

func test_victories() -> void:
	game.party.assign([Data.member("tide", Data.MAX_LEVEL), Data.member("moss", 8)])
	game.carried.assign(["tide", "moss"])
	game.seen.assign(["tide", "moss"])
	game.lead = 0
	game.active_member().rank = Data.MAX_RANK
	for id in Monsters.ROSTER:
		game.apply_supplies()
		if not encounter(id):
			return
		var spec: Dictionary = Monsters.ROSTER[id]
		var expected_stars := 3 if spec.tier == "首领" else (2 if spec.tier == "精英" and spec.level >= 6 else 1)
		check(game.enemy.stars == expected_stars and game.enemy.hp == spec.hp + spec.level * 4 + (expected_stars - 1) * Data.STAR_HP and game.can_flee(), id + " loads its encounter stars and health and permits retreat")
		var balls: int = game.bag.ball
		if Monsters.can_capture(id):
			check(game.recruitable_battle() and id in game.seen, id + " can be caught and discovered")
		else:
			press(KEY_3)
			check(game.bag.ball == balls and game.can_act() and id not in game.seen, id + " has no capture path")
		var previous_coins: int = game.coins
		var item: String = spec.loot.keys()[0]
		var previous_stock: int = game.bag[item]
		for step in range(10):
			if not game.can_act():
				break
			var action := KEY_2 if game.attack_damage(1) > game.attack_damage(0) else KEY_1
			press(action)
			settle_turn()
		check(game.meme_cleared.has(id) and game.coins == previous_coins + spec.coins and game.bag[item] == previous_stock + 1, id + " pays its first-clear reward exactly once")
		check(Save.read(save_path).get("meme_cleared", []).has(id) and not game.meme_available(id), id + " saves its reward and leaves no fixed encounter")
	check(game.meme_cleared.size() == Monsters.ROSTER.size() and game.seen.size() == 2 + Data.SPECIES.size() - Data.ORIGINAL_SPECIES.size(), "All clears persist and catchable foes appear in the catalog")
	var persisted: Dictionary = Save.read(save_path)
	persisted.erase("meme_cleared")
	check(Save.write(save_path, persisted) and Save.read(save_path).get("meme_cleared", [-1]).is_empty(), "Older saves without meme progress reopen normally")

func catch_near_quarter(id: String) -> void:
	if not encounter(id):
		return
	var starting_coins: int = game.coins
	var first: bool = id not in game.meme_cleared
	var spec: Dictionary = Monsters.ROSTER[id]
	var loot: String = spec.loot.keys()[0]
	var stock: int = game.bag[loot]
	var balls: int = game.bag.ball
	game.enemy.hp = Data.max_hp(game.enemy) / 4
	check(game.catch_chance() == 100, id + " is guaranteed at a quarter health")
	press(KEY_3)
	settle_turn()
	var index: int = game.member_index(id)
	check(index >= 0 and game.bag.ball == balls - 1 and not game.meme_available(id), id + " joins the party and clears its encounter")
	check(game.coins == starting_coins + (spec.coins if first else 0) and game.bag[loot] == stock + int(first), id + " capture grants only an unclaimed clear reward")
	check(Save.read(save_path).get("seen", []).has(id) and game.team_page == floori(float(Data.SPECIES.find(id)) / Data.TEAM_PAGE_SIZE), id + " saves and focuses the catalog entry")

func test_repeat_wild() -> void:
	game.lead = game.member_index("moss")
	var lead: Dictionary = game.active_member()
	lead.level = Data.MAX_LEVEL - 1
	lead.hp = Data.max_hp(lead)
	lead.xp = 0
	if not encounter("rest_capybara"):
		return
	var balance: int = game.coins
	var stock: Dictionary = game.bag.duplicate()
	var level: int = game.enemy.level
	game.enemy.hp = 1
	press(KEY_1)
	settle_turn()
	check(game.coins == balance + 5 + 2 * level and lead.xp == 6 + level, "Repeat wildlife victories grant ordinary coins and experience")
	check(game.bag == stock, "A repeat encounter cannot pay the survey items twice")

func test_captures() -> void:
	game.meme_cleared.erase("keycap_cat")
	catch_near_quarter("keycap_cat")
	var legacy: Dictionary = Save.read(save_path)
	legacy.seen.erase("spin_raccoon")
	check(Save.write(save_path, legacy) and Save.read(save_path).seen.has("spin_raccoon"), "Pre-capture-era clears are discoverable after reopening")
	catch_near_quarter("spin_raccoon")
	press(KEY_TAB)
	press(KEY_1 + (Data.SPECIES.find("spin_raccoon") % Data.TEAM_PAGE_SIZE))
	check(game.active_member().id == "spin_raccoon", "A captured elite can be equipped from its catalog slot")
	await capture("captured-catalog")
	press(KEY_TAB)
	if encounter("happy_cat"):
		var full: int = game.skill_damage(game.enemy, game.active_member(), Data.skill("happy_cat", 0), 1)
		var before: int = game.active_member().hp
		press(KEY_2)
		settle_turn()
		check(before - game.active_member().hp == ceili(full / 2.0) and game.partner_guard.is_empty(), "A recruited elite uses its animated guard and consumes it on the next hit")
		press(KEY_6)
		settle_turn()
	game.lead = game.member_index("keycap_cat")
	if encounter("happy_cat"):
		press(KEY_2)
		check(game.anim_move == 1 and Data.skill("keycap_cat", 1).get("technique", false), "The ordinary creature's learned guard uses its existing stance")
		settle_turn()
		press(KEY_1)
		check(game.anim_side == 0 and game.anim_move == 0, "A caught ordinary creature uses its own signature attack")
		settle_turn()
		press(KEY_6)
		settle_turn()

func test_card_shop() -> void:
	game.location = "village"
	game.player = Vector2(Rooms.ROSTER[Rooms.STORE].front) + Vector2(0, 13)
	game.reset_trail()
	game.apply_supplies()
	game.coins = Data.DRAW_PRICE * Monsters.DRAW_ROSTER.size() + 3
	press(KEY_E)
	settle_turn()
	check(game.room_id == Rooms.STORE, "The village storefront enters its own room")
	game.player = Vector2(Rooms.ROSTER[Rooms.STORE].points.merchant.pos) + Vector2(0, 18)
	game.reset_trail()
	press(KEY_E)
	check(game.state == game.State.SHOP_SERVICES and game.dialogue.active and not game.dialogue.presenting(), "Speaking to the indoor merchant starts the camera before the question")
	game._process(0.95)
	press(KEY_T)
	var starting_balls: int = game.bag.ball
	var starting_coins: int = game.coins
	game.save_path = "res://.tools/absent-shop-directory-%d/game.save" % Time.get_ticks_usec()
	press(KEY_1)
	game.activate("confirm_trade")
	check(game.save_failed and game.bag.ball == starting_balls and game.coins == starting_coins, "A failed shop save rolls back both the item and payment")
	game.save_path = save_path
	press(KEY_ESCAPE)
	press(KEY_G)
	check(game.state == game.State.DRAW and game.draw_weight(game.draw_pool()) == 100, "The village draw menu exposes the full weighted deck")
	await capture("card-shop-opening")
	var previous_coins: int = game.coins
	var previous_members: int = game.party.size()
	game.save_path = "res://.tools/absent-draw-directory-%d/game.save" % Time.get_ticks_usec()
	press(KEY_1)
	check(game.coins == previous_coins and game.party.size() == previous_members and game.draw_result.is_empty(), "Failed draw saves roll back payment and recruitment")
	game.save_path = save_path
	game.rng.seed = 1127
	var drawn := {}
	for i in range(Monsters.DRAW_ROSTER.size()):
		press(KEY_1)
		var id: String = game.draw_result
		if not check(id in Monsters.DRAW_ROSTER and id not in drawn, "Each pull draws one unique card from the advertised deck"):
			break
		drawn[id] = true
		check(game.coins == previous_coins - (i + 1) * Data.DRAW_PRICE and game.party.back().level == 3, "A pull charges the stated price and recruits at level three")
		check(Save.read(save_path).party.back().id == id, "The draw result is committed before the flip ends")
		press(KEY_1)
		check(game.party.size() == previous_members + i + 1, "Repeated input during the flip cannot charge a second pull")
		game._process(game.view.recruit_folio.reveal.duration + 0.01)
		if id == "snow_king":
			# Sample the middle of the open idle pose after the card has finished turning.
			var previous_clock: float = game.clock
			game.clock += fposmod(1.5 - game.clock * 2.7, 2.0) / 2.7
			await capture("snow-king-draw")
			game.activate("draw_catalog")
			check(game.state == game.State.TEAM and game.catalog_selected == id, "Snow King opens its own catalog portrait")
			game.clock = 0.5
			await capture("snow-king-catalog")
			press(KEY_ESCAPE)
			game.clock = previous_clock
		elif Data.rarity(id) == "传说":
			await capture("legendary-draw")
	check(drawn.size() == Monsters.DRAW_ROSTER.size() and game.draw_weight(game.draw_pool()) == 0, "The deck depletes without duplicates")
	var balance: int = game.coins
	press(KEY_1)
	check(game.coins == balance and game.party.size() == previous_members + Monsters.DRAW_ROSTER.size(), "An empty pool never spends coins")
	await capture("card-shop-complete")
	game.activate("draw_catalog")
	check(game.state == game.State.TEAM and game.catalog_selected == game.draw_result, "The revealed card opens its own entry in the catalog")
	press(KEY_ESCAPE)
	check(game.state == game.State.DRAW and game.draw_result == game.catalog_selected, "Closing the card catalog returns to the revealed card")
	press(KEY_ESCAPE)
	check(game.state == game.State.SHOP_SERVICES, "Esc returns to the store choices")
	press(KEY_ESCAPE)
	press(KEY_TAB)
	check(game.state == game.State.TEAM, "Card recruits are available through the usual catalog")
	await capture("card-catalog")
	press(KEY_ESCAPE)
	game.party.clear()
	game.seen.assign(Data.SPECIES)
	for id in Data.SPECIES:
		game.add_partner(Data.member(id, 6))
	game.carried.assign(["moss", "ember", "tide"])
	game.lead = 0
	check(game.checkpoint() and Save.read(save_path).get("party", []).size() == Data.SPECIES.size(), "A complete collection can round-trip through a save")

func test_five_draw() -> void:
	game.state = game.State.STARTER
	game.select_starter(0)
	game.location = "village"
	game.room_id = Rooms.STORE
	game.player = Vector2(Rooms.ROSTER[Rooms.STORE].points.merchant.pos) + Vector2(0, 18)
	game.reset_trail()
	press(KEY_E)
	game._process(0.95)
	press(KEY_G)
	if not check(game.state == game.State.DRAW, "The usual shop dialogue opens recruitment"):
		return
	var price := Data.DRAW_PRICE * Data.DRAW_BATCH_SIZE
	var original_party: Array[Dictionary] = game.party.duplicate(true)
	var original_seen: Array[String] = game.seen.duplicate()
	var original_carried: Array[String] = game.carried.duplicate()
	game.coins = price - 1
	press(KEY_5)
	check(game.coins == price - 1 and game.party == original_party and game.draw_batch_results.is_empty(), "A shortfall blocks the entire batch")

	game.coins = price * 2
	game.save_path = "res://.tools/absent-five-draw-directory-%d/game.save" % Time.get_ticks_usec()
	press(KEY_5)
	check(game.save_failed and game.coins == price * 2 and game.party == original_party and game.seen == original_seen and game.carried == original_carried and game.draw_batch_results.is_empty(), "Failed batch saves restore the balance, party, seen and carried lists")
	game.save_path = save_path

	press(KEY_5)
	var results: Array[String] = game.draw_batch_results.duplicate()
	var drawn := {}
	for id in results:
		drawn[id] = true
		var member: int = game.member_index(id)
		check(id in Monsters.DRAW_ROSTER and member >= original_party.size() and game.party[member].level == 3, "A batch entry is a newly recruited Lv.3 member")
	var progress := Save.read(save_path)
	check(results.size() == Data.DRAW_BATCH_SIZE and drawn.size() == results.size() and game.draw_result.is_empty(), "The gallery holds five distinct recruits")
	check(game.coins == price and progress.get("coins") == price and progress.get("party") == game.party, "One save commits the five recruits and their total price")
	press(KEY_5)
	check(game.coins == price and game.draw_batch_results == results, "Repeating the shortcut on the gallery cannot buy a second batch")
	if results.size() != Data.DRAW_BATCH_SIZE:
		return
	check(game.draw_in_progress(), "Playback follows the already committed batch")
	game.activate("continue_recruitment")
	game.activate("draw_catalog", 2)
	check(game.state == game.State.DRAW and game.draw_batch_results == results, "The result controls wait for playback")
	press(KEY_SPACE)
	game._process(0.55)
	check(not game.drawing_card() and game.coins == price and game.draw_batch_results == results, "Skipping preserves the cards, order and charge")
	game.activate("draw_catalog", 2)
	check(game.state == game.State.TEAM and game.catalog_selected == results[2], "A batch result opens its corresponding guide entry")
	press(KEY_ESCAPE)
	check(game.state == game.State.DRAW and game.draw_batch_results == results, "Leaving the guide returns to the same batch results")
	game.activate("continue_recruitment")
	check(game.draw_batch_results.is_empty(), "Continuing returns to both recruitment choices")

	for id in Monsters.DRAW_ROSTER:
		if game.draw_count(game.draw_pool()) < Data.DRAW_BATCH_SIZE:
			break
		if game.member_index(id) < 0:
			game.add_partner(Data.member(id, 3))
	var remaining: int = game.draw_count(game.draw_pool())
	press(KEY_5)
	check(remaining == 4 and game.coins == price and game.draw_batch_results.is_empty(), "Fewer than five available recruits blocks a batch without charging")
	press(KEY_1)
	check(game.coins == price - Data.DRAW_PRICE and not game.draw_result.is_empty(), "The remaining pool can still be recruited from singly")

func test_split_catalog() -> void:
	game.state = game.State.STARTER
	game.select_starter(2)
	game.party[0] = Data.member("tide", Data.MAX_LEVEL)
	game.chapter = World.Chapter.MINE
	game.apply_supplies()
	if encounter(Monsters.XIAOBA):
		for move in range(2):
			game.turn = 2 * move
			game.enemy_turn()
			check(game.anim_move == move and not game.striking, "Xiaoba reaches the proper windup row for move %d" % move)
			game._process(game.WINDUP + 0.001)
			check(game.anim_move == move and game.striking, "Xiaoba releases move %d in its own row" % move)
			if move == 1:
				await capture("xiaoba-paper-strike")
			settle_turn()
		press(KEY_6)
		settle_turn()
	for id in [Monsters.XIAOBA, Monsters.HACHIWARE, "chiikawa_cloud", Monsters.USAGI]:
		catch_near_quarter(id)
		press(KEY_TAB)
		check(game.state == game.State.TEAM and game.catalog_selected == id, id + " opens its own catalog entry after capture")
		var previous_clock: float = game.clock
		game.clock = 0.0
		await capture("split-" + id)
		game.clock = previous_clock
		press(KEY_ESCAPE)
	var saved := Save.read(save_path)
	var catches := ["hachiware_cat", Monsters.HACHIWARE, "chiikawa_cloud", Monsters.USAGI]
	check(saved.get("party", []).size() == 5 and catches.all(func(id: String) -> bool: return id in saved.seen), "The Chiikawa trio and the legacy Xiaoba key persist as four independent catches")

func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tools")
	test_roster()
	test_snow_king_review_pose()
	test_encounter_tables()
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = save_path
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	game.select_starter(0)
	await process_frame
	await capture("village")
	await test_effects()
	if encounter("yellow_chick"):
		game.enemy_turn()
		check(game.battle_line.contains("怀疑回望") and game.anim_move == 0 and not game.striking, "The corrected chick uses its booklet windup")
		game._process(game.WINDUP + 0.001)
		check(game.striking and game.hit_side == 0, "The booklet move releases in combat")
		await capture("suspicious-chick")
		settle_turn()
		press(KEY_6)
		settle_turn()
	test_victories()
	test_repeat_wild()
	await test_captures()
	await test_card_shop()
	test_five_draw()
	await test_split_catalog()
	for suffix in ["", ".bak", ".tmp"]:
		var path: String = save_path + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("TIDEWARD MEMES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
