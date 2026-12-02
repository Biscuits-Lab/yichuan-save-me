extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const Save = preload("res://scripts/tideward_save.gd")
const View = preload("res://scripts/tideward_view.gd")
const Panels = preload("res://scripts/tideward_panels.gd")
const World = preload("res://scripts/tideward_world.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Coop = preload("res://scripts/tideward_coop.gd")
const Supplies = preload("res://scripts/tideward_supplies.gd")

var game: Node
var save_path := "res://.tools/tideward-test-%d.save" % Time.get_ticks_usec()
var capture_previews := false
var checks := 0
var failures := 0
var office_partner_count := Data.SPECIES.filter(func(id: String) -> bool: return not Data.pet_zone(id).is_empty()).size()

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
	return condition

func settle() -> void:
	for i in range(4):
		await process_frame

func snap(name: String) -> void:
	if not capture_previews:
		return
	if is_instance_valid(game) and game == current_scene and game.scene_file_path.ends_with("tideward.tscn"):
		game.view.queue_redraw()
	await settle()
	await RenderingServer.frame_post_draw
	var path := "res://output/previews/tideward-" + name + ".png"
	check(root.get_texture().get_image().save_png(path) == OK, "Preview writes to " + path)

func press(code: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	if code == KEY_6 and game != null and game.state == game.State.BATTLE_CLOSING:
		advance()

func use_bag_item(code: Key) -> void:
	press(code)
	if not check(game.state == game.State.ITEM_USE, "Selecting a bag item opens confirmation"):
		return
	game.activate("confirm_item")
	if game.state == game.State.BAG:
		press(KEY_ESCAPE)

func click(point: Vector2) -> void:
	var event := InputEventMouseButton.new()
	event.pressed = true
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = point
	event.global_position = point
	root.push_input(event)

func click_button(entries: Array[Dictionary], action: String, arg: int = 0) -> void:
	for entry in entries:
		if entry.action == action and entry.index == arg:
			click(entry.rect.get_center())
			return
	check(false, "Missing clickable action: " + action)

func gamepad_button(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)

func advance() -> void:
	for i in range(18):
		if game.timer <= 0.0:
			return
		game._process(game.timer + 0.001)
	check(false, "A battle turn must settle")

func walk_to(goal: Vector2) -> void:
	if game.dialogue.presenting():
		press(KEY_BACKSPACE)
	for i in range(220):
		var offset: Vector2 = goal - game.player
		if offset.length() < 0.15 or game.state != game.State.EXPLORE:
			return
		game.walk(offset.normalized(), minf(0.04, offset.length() / game.WALK_SPEED))
	check(false, "The path is blocked going to " + str(goal))

func navigate(waypoints: Array) -> void:
	for goal in waypoints:
		walk_to(goal)
		if game.state != game.State.EXPLORE:
			return

func test_routes() -> void:
	var start := Vector2i(Data.SPAWN)
	var pending := [start]
	var reached := {start: true}
	var targets := Data.STAFF.keys() + Data.ZONES.keys()
	var index := 0
	while index < pending.size() and not targets.is_empty():
		var cell: Vector2i = pending[index]
		index += 1
		var point := Vector2(cell)
		for id in Data.STAFF:
			if point.distance_to(Data.STAFF[id].pos) <= Data.INTERACT_DISTANCE:
				targets.erase(id)
		targets.erase(Data.encounter_zone(point))
		for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next := cell + Vector2i(direction) * 4
			if not reached.has(next) and World.walkable("office", Vector2(next)):
				reached[next] = true
				pending.append(next)
	check(targets.is_empty(), "All coworkers and encounter areas are connected to spawn: " + str(targets))
	check(not World.walkable("office", Vector2(699, 190)), "The machine-room desk blocks movement")
	check(not World.walkable("office", Vector2(351, 421)), "The playtest couch blocks movement")
	check(not World.walkable("office", Vector2(659, 348)), "The screening-room seats block movement")
	check(World.walkable("office", Vector2(569, 199)), "The render-room doorway is open")

func test_passages() -> void:
	var view := View.new()
	for location in World.LOCATIONS:
		for id in World.LOCATIONS[location].gates:
			var gate: Dictionary = World.GATES[id]
			var other: Dictionary = World.GATES[gate.other]
			var normal: Vector2 = gate.dir
			if World.boundary_fade_gate(gate):
				var threshold: Vector2 = gate.core_edge
				check(World.exit_at(location, threshold + normal) == id, "The visible doorway opens at the core boundary: " + id)
				check(World.exit_at(location, threshold + normal + normal.orthogonal() * (gate.core_width + 2)).is_empty(), "The jamb blocks crossings beside the doorway: " + id)
				var recovered := World.resume_boundary_fade_side(location, gate.edge - normal * 3.0)
				check(World.MAP_BOUNDS.has_point(recovered) and World.walkable(location, recovered), "Older corridor saves recover on walkable floor: " + id)
				continue
			var edge: Vector2 = gate.edge
			var offset: Vector2 = edge - other.edge
			check(other.other == id and other.target == location and other.dir == -normal, "Passage has a reciprocal exit: " + id)
			check(is_equal_approx(offset.dot(normal), World.MAP_SIZE.dot(normal.abs()) + World.ROAD_LENGTH * 2), "Adjacent map extensions touch: " + id)
			var source_art := World.road_art_bounds(gate)
			var destination_art := World.road_art_bounds(other)
			destination_art.position += offset
			check(gate.road == other.road and source_art.is_equal_approx(destination_art), "Both sides share the same continuous road texture and origin: " + id)
			check(World.area_bounds(location).get_area() > World.MAP_BOUNDS.get_area(), "The playable map has been enlarged: " + location)
			var clear_road := true
			var half_width: float = gate.get("width", World.PASSAGE_HALF_WIDTH)
			for side in [-half_width + 0.5, 0.0, half_width - 0.5]:
				var lane: Vector2 = normal.orthogonal() * float(side)
				for depth in [1.0, 8.0, 17.0, 26.0, World.ARRIVAL_DEPTH]:
					clear_road = clear_road and World.walkable(location, edge + lane - normal * depth)
			check(clear_road, "Every part of the passage aligns with walkable ground: " + id)
			check(World.exit_at(location, edge + normal) == id, "Moving outward through the road opens its passage: " + id)
			check(World.exit_at(location, edge + normal + normal.orthogonal() * (half_width + 6)).is_empty(), "The boundary outside the road remains blocked: " + id)
			var fully_covered := true
			var hero_clear := true
			var source := World.MAP_BOUNDS.merge(World.road_half(gate))
			var destination := World.MAP_BOUNDS.merge(World.road_half(other))
			destination.position += offset
			for phase in [0.0, 0.06, 0.15, 0.33, 0.5, 0.79, 0.85, 0.93, 1.0]:
				var a := World.approach(gate)
				var b := offset + World.approach(other)
				var hero := a.lerp(b, phase)
				view.field_frame(World.passage_bounds(gate), hero)
				var camera := view.field_camera
				var covered := camera.intersection(source).get_area() + camera.intersection(destination).get_area()
				fully_covered = fully_covered and absf(camera.get_area() - covered) < 1.0
				hero_clear = hero_clear and view.scene_bounds.has_point(view.map_point(hero))
				if phase == 1.0:
					view.field_frame(World.passage_bounds(other), hero - offset)
					check((view.field_camera.position + offset).distance_to(camera.position) < 0.02, "The camera has no jump on arrival: " + id)
			check(fully_covered, "Both textures fully cover the camera during travel: " + id)
			check(hero_clear, "The traveling player remains in the full viewport: " + id)
	view.free()

func test_road_join_movement() -> void:
	var walker := preload("res://scenes/tideward.tscn").instantiate()
	walker.save_path = "user://a03-door-test-%d.save" % OS.get_process_id()
	root.add_child(walker)
	walker.set_process(false)
	walker.location = "office"
	walker.state = walker.State.EXPLORE
	walker.player = Vector2(707, 217)
	walker.facing = Vector2.RIGHT
	walker.carried.assign(["shiba", "nailong", "maodie"])
	for id: String in walker.carried:
		walker.party.append(Data.member(id, 4))
	walker.reset_trail()
	for _step in range(84):
		walker.clock += 1.0 / 60.0
		walker.walk(Vector2.RIGHT, 1.0 / 60.0)
	check(walker.is_boundary_crossing() and walker.location == "office", "Walking along the east hall reaches its visible doorway")
	for phase in range(4):
		if walker.is_boundary_crossing():
			walker._process(walker.timer + 0.001)
	check(walker.state == walker.State.EXPLORE and walker.location == "village", "The fade reveals the village landing")
	for id: String in walker.carried:
		check(walker.followers.has(id) and World.walkable("village", walker.followers[id].point), "The companion lands inside the village: " + id)
	walker.party.clear()
	walker.carried.clear()
	walker.location = "office"
	walker.player = Vector2(755, 217)
	walker.reset_trail()
	for _step in range(12):
		walker.walk(Vector2.UP, 1.0 / 60.0)
	check(walker.player.x == 755.0 and walker.player.y >= 210.0, "Walking north against the office jamb stays blocked")

	for location in World.LOCATIONS:
		walker.location = location
		for id in World.LOCATIONS[location].gates:
			var gate: Dictionary = World.GATES[id]
			if World.boundary_fade_gate(gate):
				continue
			var normal: Vector2 = gate.dir
			var mouth: Vector2 = gate.core_edge
			for side in [-1.0, 1.0]:
				walker.player = mouth + normal * 60.0 + normal.orthogonal() * (World.ROAD_HALF_WIDTH * side)
				walker.reset_trail()
				for _step in range(48):
					walker.walk(-normal, 1.0 / 60.0)
					if (walker.player - mouth).dot(normal) < -8.0:
						break
				check((walker.player - mouth).dot(normal) < -8.0, "Holding toward the map from the road shoulder clears %s on side %s" % [id, side])
	var test_path: String = walker.save_path
	walker.free()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(test_path + suffix):
			DirAccess.remove_absolute(test_path + suffix)

func test_art() -> void:
	check(View.SPRITES.size() == Data.ORIGINAL_SPECIES.size(), "Every original partner has a runtime animation atlas")
	for id in View.SPRITES:
		test_atlas(View.SPRITES[id], Vector2i(4, 4 if id == "milk_hen" else 3), Vector2i(112, 88))
	test_atlas(View.NAIWA_SIDESTEP, Vector2i(4, 1), Vector2i(112, 88))
	test_atlas(View.FOOD_REACTIONS, Vector2i(4, 2), Vector2i(112, 88))
	test_atlas(Panels.FOOD_ART, Vector2i(2, 1), Vector2i(64, 64))
	var nest: Image = World.layout("village").elements.nest.texture.get_image()
	check(nest.detect_alpha() != Image.ALPHA_NONE and nest.get_used_rect().has_area(), "The nesting hutch is a transparent imported prop")

func test_atlas(atlas: Texture2D, grid: Vector2i, cell: Vector2i) -> void:
	var sheet := atlas.get_image()
	check(sheet.get_size() == grid * cell, "The texture uses the declared atlas cell size")
	var hashes := {}
	for row in range(grid.y):
		for col in range(grid.x):
			var frame := sheet.get_region(Rect2i(Vector2i(col, row) * cell, cell))
			var bounds := frame.get_used_rect()
			check(bounds.has_area() and Rect2i(Vector2i.ONE, cell - Vector2i(2, 2)).encloses(bounds), "Each frame has content within transparent gutters")
			hashes[hash(frame.get_data())] = true
	check(hashes.size() == grid.x * grid.y, "The atlas contains distinct poses")

func test_legacy_save() -> void:
	var path := save_path + ".legacy"
	var file := FileAccess.open(path, FileAccess.WRITE)
	var party := [Data.member("moss", 4), Data.member("tide", 3)]
	party[0].xp = 7
	file.store_var({
		"version": 1, "player": Vector2(139, 226), "party": party,
		"seen": ["moss", "tide", "ember"], "lead": 0, "bells": 2, "balms": 1, "badge": true,
	})
	file.close()
	var migrated := Save.read(path)
	check(migrated.get("player") == Data.SPAWN, "Old island positions move to the office entrance")
	check(migrated.get("party") == party and migrated.get("seen").size() == 3, "Old parties retain levels, experience and catalog entries")
	check(migrated.bag.ball == 2 and migrated.bag.supply == 1, "Old supplies convert to captured-ball and potion stock")
	check(migrated.get("released") == true and migrated.get("qa_passed") == true, "An old win carries over as an approved build")
	party[0].erase("rank")
	party[1].erase("rank")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_var({
		"version": 2, "player": Vector2(253, 297), "party": party,
		"seen": ["moss", "tide", "ember"], "lead": 1, "probes": 1, "kits": 0, "released": true, "qa_passed": true,
	})
	file.close()
	var office := Save.read(path)
	check(office.location == "office" and office.player == Vector2(253, 297), "The previous office save keeps its position")
	check(office.lead == 1 and office.party[0].xp == 7 and office.party[0].rank == 0, "Version 2 retains the leader and XP and gains zero enhancement")
	check(office.bag.ball == 1 and office.bag.supply == 0 and office.chapter == World.Chapter.BRIEFING, "Version 2 preserves inventory and can start the world quest")
	file = FileAccess.open(path, FileAccess.WRITE)
	party[0].rank = 1
	party[1].rank = 0
	file.store_var({
		"version": 3, "player": Vector2(350, 275), "party": party, "seen": ["moss", "tide", "ember"],
		"lead": 0, "bag": Data.STARTING_BAG.duplicate(), "coins": 47, "released": true, "qa_passed": true,
		"location": "coast", "chapter": World.Chapter.MINE,
	})
	file.close()
	var expedition := Save.read(path)
	check(expedition.location == "coast" and expedition.player == Vector2(350, 275) and expedition.chapter == World.Chapter.MINE, "Version 3 retains the map, position and chapter")
	check(expedition.coins == 47 and expedition.party[0].rank == 1 and expedition.coop == Coop.fresh(), "Version 3 retains currency and enhancements and starts with one empty nest")
	var hen_save := expedition.duplicate(true)
	hen_save.version = 4
	hen_save.erase("coop")
	hen_save.nest_laid = true
	hen_save.party.append(Data.member(Coop.HEN, 3))
	hen_save.party.append(Data.member("naidan", 2))
	hen_save.party.back().xp = 4
	hen_save.seen.append_array([Coop.HEN, "naidan"])
	hen_save.bag.erase("meal")
	hen_save.bag.erase("soda")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_var(hen_save)
	file.close()
	var current := Save.read(path)
	check(current.party == hen_save.party and current.coins == hen_save.coins, "Version 4 retains the party and the original Milk Egg's experience")
	check(current.coop.hens == 1 and current.coop.slots == 1 and Coop.ready_slots(current.coop, Coop.now()) == [0], "The old one-off nest migrates to one hen with a collectable egg")
	check(current.bag.meal == 1 and current.bag.soda == 1 and current.bag.ball == hen_save.bag.ball, "Version 4 receives food without changing previous stock")
	var held_hen := current.duplicate(true)
	held_hen.version = 9
	held_hen.erase("coop")
	held_hen.erase("fusion_stock")
	held_hen.nest_laid = false
	held_hen.party.pop_back()
	for member in held_hen.party:
		member.erase("stars")
	held_hen.carried.erase("naidan")
	held_hen.seen.erase("naidan")
	file = FileAccess.open(path, FileAccess.WRITE)
	file.store_var(held_hen)
	file.close()
	var waiting := Save.read(path)
	check(waiting.coop.hens == 1 and waiting.coop.eggs == 0 and Coop.ready_slots(waiting.coop, Coop.now()) == [0], "A hen captured before the old laying event also starts with a collectable egg")
	check(waiting.fusion_stock.is_empty() and waiting.party.all(func(member: Dictionary) -> bool: return member.stars == 1), "Older partners migrate to one star and no reserve copies")

func reach_site(id: String) -> bool:
	var target: Vector2 = World.approach(World.GATES[id]) if id in World.GATES else game.field_points()[id].pos
	return reach_target(target, id)

func reach_target(target: Vector2, id: String = "", allow_zone: String = "") -> bool:
	var location: String = game.location
	var room: String = game.room_id
	var layout := World.layout(location, room)
	var initial_zone := World.encounter_zone(location, game.player)
	var start := Vector2i(game.player.round())
	var frontier: Array[Vector2i] = [start]
	var previous := {start: start}
	var index := 0
	while index < frontier.size():
		var cell := frontier[index]
		index += 1
		if Vector2(cell).distance_to(target) < (3.0 if id.is_empty() else 17.0):
			var steps: Array[Vector2i] = []
			while cell != start:
				steps.append(cell)
				cell = previous[cell]
			steps.reverse()
			for step in steps:
				walk_to(Vector2(step))
			if id.is_empty():
				return check(game.player.distance_to(target) <= 4.0 or (not allow_zone.is_empty() and game.state == game.State.ENCOUNTER), "Walk to the test point " + str(target))
			return check(game.interaction() == id, "The playable route reaches " + id)
		for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
			var next: Vector2i = cell + direction * 4
			var point := Vector2(next)
			var zone := World.encounter_zone(location, point) if room.is_empty() else ""
			if not previous.has(next) and game.field_segment_clear(layout, Vector2(cell), point) and zone in ["", allow_zone, initial_zone]:
				previous[next] = cell
				frontier.append(next)
	return check(false, "No continuous safe path in %s to %s" % [location, id])

func use_site(id: String, key: Key = KEY_E) -> bool:
	if id in World.GATES:
		if not walk_through(id):
			return false
		advance()
		return true
	if not reach_site(id):
		return false
	press(key)
	if game.state == game.State.DOORWAY:
		advance()
	return true

func walk_through(id: String) -> bool:
	if not reach_site(id):
		return false
	var gate: Dictionary = World.GATES[id]
	var normal: Vector2 = gate.dir
	var lane := Vector2(4, 4).slide(normal)
	walk_to(World.approach(gate) + lane)
	var origin: String = game.location
	for _step in range(14):
		if game.state != game.State.EXPLORE:
			break
		game.walk(normal, 0.04)
	if game.chapter < gate.get("chapter", World.Chapter.BRIEFING):
		var at_edge: Vector2 = game.player - gate.edge
		return check(game.state == game.State.EXPLORE and game.location == origin and at_edge.dot(normal) > -5.0 and game.note == gate.locked, "Walking toward the sealed road checks its chapter: " + id)
	if not check(game.state == game.State.CROSSING and game.location == origin and game.crossing.target == gate.target, "Walking past the border starts the scroll: " + id):
		return false
	var expected := World.approach(World.GATES[gate.other]) + lane
	check(game.facing == normal and game.crossing.arrival.distance_to(expected) < 0.2, "The destination keeps the walking direction and lane: " + id)
	return true

func test_items_and_briefing() -> void:
	if not use_site("to_forest"):
		return
	check(game.location == "village" and game.note.contains("菈雅"), "The forest exit directs a new player to the briefing")
	if not use_site(Rooms.STORE) or not use_site("merchant"):
		return
	check(game.room_id == Rooms.STORE and game.state == game.State.SHOP, "The shopkeeper opens the price board at the indoor counter")
	await snap("16-village-shop")
	var cash: int = game.coins
	press(KEY_5)
	check(game.coins == cash and game.bag.rank == 0, "An unaffordable scroll does not consume coins")
	press(KEY_1)
	check(game.coins == cash - Data.ITEMS.ball.price and game.bag.ball == Data.PROBE_SUPPLY + 1, "A purchase collects the right price and gives one item")
	press(KEY_PAGEDOWN)
	check(game.item_page == 1 and game.item_rows() == Data.FOOD_ITEMS, "Page Down opens the food shelf")
	await snap("34-food-shop")
	press(KEY_1)
	check(game.coins == cash - Data.ITEMS.ball.price - Data.ITEMS.meal.price and game.bag.meal == 2, "The food shelf purchases one meal at its listed price")
	press(KEY_ESCAPE)
	if not use_site(Rooms.EXIT) or not use_site(Rooms.INN) or not use_site("inn"):
		return
	check(game.state == game.State.INN_SERVICE, "The innkeeper opens the register without healing yet")
	await snap("46-inn-register")
	game.activate("check_in")
	check(game.bag.ball == Data.PROBE_SUPPLY + 1, "Restocking does not take away purchased stock")
	if not use_site(Rooms.EXIT) or not use_site("steward", KEY_KP_5):
		return
	check(game.chapter == World.Chapter.FOREST and game.bag.level == 1, "Keypad confirm opens the story route and receives the starting scroll")
	await snap("17-village-briefing")
	press(KEY_KP_0)
	check(game.state == game.State.BAG, "Keypad zero opens the field bag")
	await snap("18-field-bag")
	press(KEY_4)
	press(KEY_ESCAPE)
	var previous := Save.read(save_path)
	check(game.state == game.State.BAG and game.bag.level == 1 and not previous.is_empty() and previous.bag.level == 1 and previous.party[previous.lead].level == 3, "Canceling the scroll keeps the item and the saved level")
	use_bag_item(KEY_4)
	var saved := Save.read(save_path)
	check(game.active_member().level == 4 and game.bag.level == 0 and not saved.is_empty() and saved.party[saved.lead].level == 4 and saved.bag.level == 0, "The level scroll advances the leader and checkpoints both changes")
	check(game.state == game.State.EXPLORE and saved.get("chapter") == World.Chapter.FOREST, "Leaving the bag resumes exploration with the forest route unlocked")

func fight_story(preview: String, boost: bool = false) -> void:
	advance()
	check(game.can_act() and game.chapter_battle, "Quest interactions begin a ready story battle")
	await snap(preview)
	if game.state != game.State.BATTLE:
		return
	var balls: int = game.bag.ball
	press(KEY_3)
	press(KEY_6)
	check(game.bag.ball == balls and game.can_act(), "Story opponents cannot be captured or bypassed by retreat")
	if boost:
		var damage: int = game.attack_damage(0)
		var count: int = game.bag.boost
		var turn: int = game.turn
		press(KEY_I)
		check(game.state == game.State.BAG and game.bag_in_battle, "The bag shows combat consumables")
		if preview.begins_with("20"):
			await snap("21-battle-bag")
		use_bag_item(KEY_2)
		advance()
		check(game.bag.boost == count - 1 and game.turn == turn + 1 and game.attack_damage(0) == damage + Data.BOOST_POWER, "A boost consumes one turn and increases the attack preview")
	var boosted_attacks := 0
	for i in range(18):
		if game.state != game.State.BATTLE:
			break
		var member: Dictionary = game.active_member()
		var move: int = 1 if game.attack_damage(1) >= game.attack_damage(0) else 0
		var incoming := Data.damage(game.enemy, member, 1 if (game.turn + 1) % 3 == 0 else 0)
		if member.hp <= incoming and game.attack_damage(move) < game.enemy.hp and game.bag.supply > 0:
			press(KEY_4)
		else:
			if game.boosts.get(member.id, 0) > 0:
				boosted_attacks += 1
			press(KEY_2 if move == 1 else KEY_1)
		advance()
	if boost:
		check(boosted_attacks == Data.BOOST_HITS and game.boosts.is_empty(), "The boost affects exactly two attacks and does not carry over")

func test_campaign() -> void:
	game.set_process(false)
	game.rng.seed = 605
	press(KEY_ESCAPE)
	game.activate("restart")
	game.activate("confirm_restart")
	for _tap in game.OpeningScene.LINES.size() * 2:
		if game.opening == null:
			break
		press(KEY_E)
	press(KEY_1)
	check(game.location == "village" and game.chapter == World.Chapter.BRIEFING and Save.read(save_path).player == World.VILLAGE_SPAWN, "A new adventure begins at the safe village")
	await snap("15-village")
	if not use_site("nest"):
		return
	check(game.state == game.State.COOP and game.coop == Coop.fresh() and game.party.size() == 1, "The village opens an independent coop with one free nest")
	press(KEY_ESCAPE)
	await test_items_and_briefing()
	if not use_site("to_forest"):
		return
	check(game.location == "forest" and not World.walkable("forest", Vector2(430, 367)), "The locked exit opens and the forest stream blocks movement")
	await snap("19-forest")
	if not use_site("to_desert"):
		return
	check(game.location == "forest" and game.note.contains("路标"), "The forest quest guards the desert exit")
	if not use_site("cache"):
		return
	await fight_story("20-forest-guardian", true)
	if not check(game.chapter == World.Chapter.OASIS and game.bag.level == 1, "Winning against Niulai unlocks the desert and awards a scroll"):
		return
	press(KEY_I)
	use_bag_item(KEY_4)
	if not walk_through("to_desert"):
		return
	if capture_previews:
		for frame in range(12):
			await snap("44-forest-to-desert-%02d" % frame)
			game._process(game.CROSSING_TIME / 12.0)
	advance()
	check(game.location == "desert" and not World.walkable("desert", Vector2(151, 382)), "The desert opens and the oasis pool blocks movement")
	check(game.facing == Vector2.UP and game.player.y > 450.0 and not game.trail.front().is_equal_approx(game.player), "The party emerges facing north from the desert's southern road")
	await snap("22-desert")
	if not use_site("pump"):
		return
	check(game.chapter == World.Chapter.OASIS and game.note.contains("阀门"), "The supply pump needs a spare valve")
	if not use_site("oasis"):
		return
	check(game.chapter == World.Chapter.PUMP, "The player retrieves the valve and gets a new objective")
	await snap("23-desert-oasis")
	if not use_site("pump"):
		return
	check(game.chapter == World.Chapter.COAST and game.bag.rank == 1, "Repairing the supply pump opens the harbor and grants an enhancement")
	var leader: Dictionary = game.active_member()
	var before := Data.damage(leader, Data.member("ember", 4), 0)
	press(KEY_I)
	use_bag_item(KEY_5)
	check(leader.rank == 1 and game.bag.rank == 0 and Data.damage(leader, Data.member("ember", 4), 0) == before + 2, "The enhancement scroll permanently adds two base damage")
	if not use_site("to_coast"):
		return
	check(game.location == "coast" and World.walkable("coast", Vector2(350, 275)) and not World.walkable("coast", Vector2(350, 298)), "The sea channel is traversable only on the boardwalk")
	await snap("24-coast")
	if not use_site("to_mine"):
		return
	check(game.location == "coast" and game.note.contains("航标"), "The mine route is locked until the beacon has been restored")
	if not use_site("beacon"):
		return
	await fight_story("25-coast-guardian", true)
	if not check(game.chapter == World.Chapter.MINE and game.bag.level == 1, "The lighthouse battle advances the story"):
		return
	press(KEY_I)
	use_bag_item(KEY_4)
	if not use_site("to_mine"):
		return
	await snap("26-mine")
	var at_mine: Dictionary = Save.read(save_path)
	check(at_mine.location == "mine" and at_mine.chapter == World.Chapter.MINE and at_mine.party[0].rank == 1, "The checkpoint stores place, chapter, and enhancement")
	change_scene_to_file("res://scenes/tideward.tscn")
	await settle()
	game = current_scene
	game.set_process(false)
	check(game.location == "mine" and game.player == at_mine.player and game.bag == at_mine.bag, "A new scene resumes with the same map, position, and items")
	if not use_site("build"):
		return
	await fight_story("27-mine-guardian")
	if not check(game.chapter == World.Chapter.RETURN and game.bag.rank == 1, "The mine battle restores the build and starts the journey back"):
		return
	for id in ["to_coast_west", "to_desert_west", "to_forest_south", "to_village_west", "steward"]:
		if not use_site(id):
			return
	var complete := Save.read(save_path)
	check(game.location == "village" and game.state == game.State.SURFACE_CLEAR and complete.chapter == World.Chapter.COMPLETE, "The campaign can be completed with the starter and offers the inner world")
	check(complete.bag.ball == Data.PROBE_SUPPLY + 6, "Returning the report grants five capture balls exactly once")
	await snap("28-campaign-complete")
	press(KEY_ESCAPE)
	press(KEY_BACKSPACE) # Finish the steward's invitation before speaking to her again.
	press(KEY_E)
	check(game.state == game.State.SURFACE_CLEAR and game.bag == complete.bag and game.note_reward.is_empty(), "The steward can reopen the offer without repeating the reward")
	press(KEY_ESCAPE)
	if not use_site("to_forest"):
		return
	var arrival: Dictionary = World.GATES.to_village_west
	walk_to(Vector2(arrival.core_edge.x + 34, game.player.y))
	var meadow_route := [
		Vector2(154, 278), Vector2(235, 257), Vector2(322, 240), Vector2(418, 240),
		Vector2(457, 260), Vector2(490, 316), Vector2(489, 371), Vector2(489, 427),
	]
	if not seek_wild_partner("milk_hen", meadow_route + [Vector2(614, 433)]):
		return
	advance()
	await snap("29-milk-hen-encounter")
	game.enemy.hp = 1
	var balls: int = game.bag.ball
	var first_capture := Coop.now()
	press(KEY_3)
	advance()
	if not check(game.member_index(Coop.HEN) >= 0 and game.bag.ball == balls - 1 and game.coop.hens == 1, "The first wild Milk Hen joins both the party and the coop"):
		return
	var first_deadline: int = game.coop.ready_at[0]
	check(first_deadline >= first_capture + Coop.LAY_INTERVAL and first_deadline <= Coop.now() + Coop.LAY_INTERVAL, "The first hen starts a fixed laying interval")
	var members: int = game.party.size()
	var carried: Array = game.carried.duplicate()
	if not seek_wild_partner(Coop.HEN, []):
		return
	game.enemy.hp = 1
	press(KEY_3)
	advance()
	var captured: Dictionary = game.party.back()
	if carried.size() < Data.CARRY_LIMIT:
		carried.append(Data.member_key(captured))
	if not check(game.coop.hens == 2 and game.bag.ball == balls - 2 and game.party.size() == members + 1 and game.carried == carried and captured.id == Coop.HEN and Data.member_key(captured) != Coop.HEN, "The second captured Milk Hen joins the roster as a separate individual"):
		return
	check(Save.read(save_path).coop.hens == 2 and game.coop.ready_at[0] == first_deadline and game.coop.ready_at[1] == 0, "Repeated captures save without resetting the active nest or starting a locked one")
	meadow_route.reverse()
	for step in meadow_route:
		walk_to(step)
		if game.state in [game.State.ENCOUNTER, game.State.BATTLE]:
			advance()
			press(KEY_6)
			advance()
			walk_to(step)
	if not use_site("to_village_west"):
		return
	await test_nesting()
	if game.state == game.State.EXPLORE and game.location == "forest":
		await test_food()
		await test_milk_mouse()
	if game.state == game.State.EXPLORE and game.location == "desert":
		await test_skate_cat()
	if game.state == game.State.EXPLORE and game.location == "coast":
		await test_maodie()

func test_nesting() -> void:
	if not use_site("nest"):
		return
	if not check(game.state == game.State.COOP and game.coop.hens == 2 and game.coop.slots == 1, "Two hens occupy one free nest and one waiting position"):
		return
	var first_deadline: int = game.coop.ready_at[0]
	var coins: int = game.coins
	var party_size: int = game.party.size()
	press(KEY_2)
	press(KEY_3)
	check(game.coop.eggs == 0 and game.coop.ready_at[0] == first_deadline and game.party.size() == party_size, "Early collection and smashing an empty basket have no effect")
	game.coins = 29
	press(KEY_1)
	check(game.coins == 29 and game.coop.slots == 1 and game.coop.ready_at[1] == 0, "Insufficient coins leave the nest locked")
	game.coins = coins
	game.save_path = save_path + "/blocked"
	press(KEY_1)
	check(game.coins == coins and game.coop.slots == 1 and game.coop.ready_at[1] == 0, "A failed coop save restores coins, slots and timers")
	game.save_path = save_path
	var unlocked_at := Coop.now()
	if capture_previews:
		game.view.queue_redraw()
		await settle()
		click_button(game.view.buttons, "coop_unlock")
	else:
		press(KEY_1)
	var second_deadline: int = game.coop.ready_at[1]
	check(game.coins == coins - 30 and game.coop.slots == 2, "The second nest unlocks for exactly 30 copper coins")
	check(game.coop.ready_at[0] == first_deadline and second_deadline >= unlocked_at + Coop.LAY_INTERVAL and second_deadline <= Coop.now() + Coop.LAY_INTERVAL, "A waiting hen starts its timer on unlock without changing the first nest")
	await snap("30-coop-timers")
	var available_coins: int = game.coins
	game.coins = Coop.ACCELERATE_PRICE - 1
	press(KEY_4)
	check(game.coins == Coop.ACCELERATE_PRICE - 1 and game.coop.ready_at[0] == first_deadline, "A low balance cannot accelerate a nest")
	game.coins = available_coins
	game.save_path = save_path + "/blocked"
	press(KEY_4)
	check(game.coins == available_coins and game.coop.ready_at[0] == first_deadline, "A failed acceleration save restores the deadline and coins")
	game.save_path = save_path
	press(KEY_4)
	check(game.coins == available_coins - Coop.ACCELERATE_PRICE and game.coop.eggs == 0 and Coop.ready_slots(game.coop, Coop.now()) == [0] and game.coop.ready_at[1] == second_deadline, "Paid acceleration ripens the earliest growing nest only and waits for collection")
	check(Save.read(save_path).coop == game.coop, "The accelerated deadline is saved")
	# Store absolute deadlines that passed while the game was closed.
	var elapsed := Coop.now() - 60
	game.coop.ready_at[0] = elapsed
	game.coop.ready_at[1] = elapsed
	check(game.checkpoint(), "Two maturing nests can be checkpointed")
	change_scene_to_file("res://scenes/tideward.tscn")
	await settle()
	game = current_scene
	game.set_process(false)
	press(KEY_E)
	if not check(game.state == game.State.COOP and Coop.ready_slots(game.coop, Coop.now()) == [0, 1] and game.coop.eggs == 0, "Reopening keeps both mature eggs in their nests until collection"):
		return
	await snap("30a-coop-ready")
	var collecting_at := Coop.now()
	if capture_previews:
		click_button(game.view.buttons, "coop_pick_nest", 1)
		check(game.coop.eggs == 1 and Coop.ready_slots(game.coop, Coop.now()) == [0], "Clicking the second nest takes only its egg")
		click_button(game.view.buttons, "coop_collect")
	else:
		press(KEY_2)
	check(game.coop.eggs == 2 and game.party.size() == party_size and Coop.ready_slots(game.coop, Coop.now()).is_empty(), "Collecting puts one egg per ready nest in the basket and starts the next cycle")
	var new_deadline: int = game.coop.ready_at[0]
	check(new_deadline >= collecting_at + Coop.LAY_INTERVAL and game.coop.ready_at[1] >= collecting_at + Coop.LAY_INTERVAL and maxi(new_deadline, game.coop.ready_at[1]) <= Coop.now() + Coop.LAY_INTERVAL, "Both refreshed deadlines are one full interval from collection")
	press(KEY_2)
	check(game.coop.eggs == 2 and Save.read(save_path).coop == game.coop, "Repeated collection leaves egg stock and deadlines unchanged")
	var sample := RandomNumberGenerator.new()
	var pool := Supplies.draw_pool([], Data.SPECIES)
	var reward := ""
	for roll_seed in range(1, 65):
		sample.seed = roll_seed
		var candidate := Supplies.choose_card(pool, sample, Coop.egg_weights(game.coop))
		if game.member_index(candidate) < 0 and candidate not in ["milk_mouse", "skate_cat", "maodie"]:
			reward = candidate
			break
	if not check(not reward.is_empty(), "The seeded egg pool can award a new partner"):
		return
	game.rng.seed = sample.seed
	if capture_previews:
		game.view.queue_redraw()
		await settle()
		click_button(game.view.buttons, "coop_crack")
	else:
		press(KEY_3)
	if not check(game.coop.eggs == 1 and game.coop_reward == reward and game.member_index(reward) >= 0 and game.cracking_egg(), "Smashing spends one egg and reveals a randomly drawn catalog partner"):
		return
	press(KEY_3)
	check(game.coop.eggs == 1 and game.party.size() == party_size + 1, "A second press during the reveal spends no egg")
	game._process(game.DRAW_REVEAL_TIME + 0.001)
	await snap("31-coop-egg-result")
	game.rng.seed = sample.seed
	press(KEY_3)
	check(game.coop.eggs == 0 and game.coop_reward == reward and game.party.size() == party_size + 1 and game.reserve_count(reward, 1) == 1, "Drawing an owned partner keeps a one-star copy for fusion")
	var saved := Save.read(save_path)
	check(saved.get("coop") == game.coop and reward in saved.seen and saved.fusion_stock[reward][0] == 1, "Egg stock, deadlines, the recruit and its fusion copy persist together")
	change_scene_to_file("res://scenes/tideward.tscn")
	await settle()
	game = current_scene
	game.set_process(false)
	press(KEY_E)
	if not check(game.state == game.State.COOP and game.coop == saved.coop and game.party == saved.party and game.fusion_stock == saved.fusion_stock, "Reopening keeps the collected and smashed egg transactions"):
		return
	var campaign_coins: int = game.coins
	game.coins = 60 + 100 + 150
	var previous_weights := Coop.egg_weights(game.coop)
	check(previous_weights["传说"] > Data.DRAW_WEIGHTS["传说"], "The first coop upgrade improves egg rarity over the base table")
	for price in [60, 100, 150]:
		var previous_coins: int = game.coins
		var next_slot: int = game.coop.slots
		press(KEY_1)
		check(game.coins == previous_coins - price and game.coop.slots == next_slot + 1 and game.coop.ready_at[next_slot] == 0, "An empty nest unlocks for %d coins but does not lay eggs" % price)
		var weights := Coop.egg_weights(game.coop)
		check(Supplies.draw_weight(pool, weights) == 100 and weights["稀有"] > previous_weights["稀有"] and weights["史诗"] > previous_weights["史诗"] and weights["传说"] > previous_weights["传说"], "Each coop grade raises rare, epic and legendary egg odds")
		previous_weights = weights
	press(KEY_1)
	check(game.coop.slots == 5 and game.coins == 0, "The coop does not add a sixth nest")
	game.coins = campaign_coins
	for _hen in range(3):
		game.add_partner(Data.member(Coop.HEN, 3))
	check(game.coop.hens == 5 and game.coop.ready_at.all(func(deadline: int) -> bool: return deadline > 0), "Five hens can occupy five independently timed nests")
	check(game.checkpoint() and Save.read(save_path).coop == game.coop, "A full coop round-trips through the save")
	await test_egg_fusion(reward)
	press(KEY_TAB)
	game.focus_catalog("milk_hen")
	press(KEY_1 + game.catalog_page().find("milk_hen"))
	if not check(game.active_member().id == "milk_hen", "Milk Hen can lead from its catalog page"):
		return
	await snap("32-milk-hen-catalog")
	press(KEY_TAB)
	if not use_site("to_forest"):
		return
	game.begin_battle(Coop.HEN, 3)
	advance()
	game.enemy.hp = 1
	var balls: int = game.bag.ball
	press(KEY_3)
	check(game.coop.hens == 5 and game.bag.ball == balls and game.can_act(), "A full coop blocks another Milk Hen capture without spending a ball")
	press(KEY_6)
	advance()
	game.begin_battle("moss", 3)
	advance()
	for move in range(2):
		press(KEY_1 if move == 0 else KEY_2)
		check(game.anim_side == 0 and game.anim_move == move and not game.striking, "Milk Hen uses the windup for its selected move")
		game._process(game.WINDUP + 0.001)
		check(game.striking and game.hit_side == 1, "Milk Hen releases its selected move after winding up")
		if move == 1:
			await snap("33-milk-hen-attack")
		advance()
	press(KEY_6)
	advance()

func test_egg_fusion(id: String) -> void:
	var sample := RandomNumberGenerator.new()
	var pool := Supplies.draw_pool([], Data.SPECIES)
	var weights := Coop.egg_weights(game.coop)
	var roll_seed := 0
	for candidate_seed in range(1, 8193):
		sample.seed = candidate_seed
		if Supplies.choose_card(pool, sample, weights) == id:
			roll_seed = candidate_seed
			break
	if not check(roll_seed > 0, "The max-grade pool can still produce the same partner"):
		return
	game.coop.ready_at.fill(Coop.now() - 1)
	press(KEY_2)
	check(game.coop.eggs == 5, "Each of the five mature nests contributes exactly one egg")
	for _copy in range(2):
		game.rng.seed = roll_seed
		press(KEY_3)
		game._process(game.DRAW_REVEAL_TIME + 0.001)
	check(game.coop.eggs == 3 and game.reserve_count(id, 1) == 3, "Repeated egg rewards accumulate as matching one-star reserves")
	press(KEY_ESCAPE)
	press(KEY_TAB)
	game.focus_catalog(id)
	game.activate("open_fusion")
	if not check(game.state == game.State.FUSION, "The recruited partner opens its own fusion panel from the catalog"):
		return
	var index: int = game.member_index(id)
	var member: Dictionary = game.party[index]
	var target := Data.member("moss", 3)
	var base_hp := Data.max_hp(member)
	var base_damage := Data.damage(member, target, 0)
	check(member.stars == 1, "A newly drawn partner starts at one star")
	game.fuse_partner()
	member = game.party[index]
	check(member.stars == 2 and game.reserve_count(id, 1) == 2, "Promoting a one-star partner spends exactly one matching reserve")
	check(Data.max_hp(member) == base_hp + Data.STAR_HP and Data.damage(member, target, 0) == base_damage + Data.STAR_POWER, "The second star increases actual combat health and damage")
	# A reserve at the right star still has to match the partner's species.
	game.fusion_stock[Coop.HEN] = [0, 1]
	game.fuse_partner()
	check(game.party[index].stars == 2 and game.reserve_count(id, 1) == 2 and game.reserve_count(Coop.HEN, 2) == 1, "Promotion cannot spend reserves of the wrong star or species")
	game.fuse_reserves()
	check(game.reserve_count(id, 1) == 0 and game.reserve_count(id, 2) == 1, "Two matching one-star reserves produce one two-star reserve")
	game.fuse_partner()
	member = game.party[index]
	check(member.stars == 3 and game.reserve_count(id, 2) == 0 and Data.max_hp(member) == base_hp + Data.STAR_HP * 2 and Data.damage(member, target, 0) == base_damage + Data.STAR_POWER * 2, "A matching two-star reserve promotes the partner to three stars with a second combat bonus")
	var saved := Save.read(save_path)
	check(not saved.is_empty() and saved.party[index] == member and saved.fusion_stock == game.fusion_stock, "The promoted partner and remaining reserves persist together")
	await snap("31a-fusion-three-stars")
	press(KEY_ESCAPE)
	press(KEY_TAB)
	check(game.state == game.State.EXPLORE, "Closing fusion and the catalog returns to the village")
	press(KEY_P)
	press(KEY_TAB)
	game.focus_catalog(id)
	game.activate("open_fusion")
	press(KEY_ESCAPE)
	press(KEY_TAB)
	check(game.state == game.State.CARRY, "Fusion opened from the carried team's catalog returns through both menus")
	press(KEY_ESCAPE)

func test_food() -> void:
	var leader: Dictionary = game.active_member()
	var second: Dictionary = game.party[(game.lead + 1) % game.party.size()]
	leader.hp = 4
	second.hp = Data.max_hp(second) - 3
	press(KEY_I)
	press(KEY_PAGEDOWN)
	check(game.item_rows() == Data.FOOD_ITEMS, "The field bag can open its food section")
	use_bag_item(KEY_1)
	check(leader.hp == 4 + Data.MEAL_RECOVERY and second.hp == Data.max_hp(second) and game.bag.meal == 1, "A meal heals the whole party up to each member's cap")
	check(Save.read(save_path).bag.meal == 1 and game.food_frame() == 0, "The meal saves the new stock and begins the eating animation")
	game._process(0.7)
	await snap("35-eating")
	game.begin_battle("moss", 2)
	advance()
	press(KEY_7)
	check(game.can_act(), "Only Naiwa can use Sidestep")
	var damage: int = game.attack_damage(0)
	var hp: int = leader.hp
	press(KEY_I)
	check(game.item_rows() == Data.BATTLE_ITEMS, "The battle bag offers soda and healing, with the meal in the field bag")
	use_bag_item(KEY_3)
	check(leader.hp == hp + Data.SODA_RECOVERY and game.bag.soda == 0 and game.food_frame() == 4, "Drinking soda heals the leader, spends one item and animates")
	game._process(0.57)
	await snap("36-drinking")
	advance()
	check(game.turn == 1 and game.attack_damage(0) == damage + Data.BOOST_POWER, "Soda consumes its turn and adds four damage to the next attack")
	press(KEY_1)
	advance()
	check(game.boosts.get(leader.id, 0) == 0, "The attack consumes the soda bonus")
	press(KEY_6)
	advance()
	check(Save.read(save_path).bag.soda == 0, "The battle checkpoint records used drinks")

func seek_wild_partner(id: String, route: Array) -> bool:
	for point in route:
		walk_to(point)
		if game.state in [game.State.ENCOUNTER, game.State.BATTLE]:
			advance()
			if game.enemy.id == id:
				return true
			press(KEY_6)
			advance()
			walk_to(point)
	if not meet_visible_patrol(game.location, id):
		return false
	advance()
	return check(game.enemy.get("id") == id, "The species seen in the field enters battle")

func meet_visible_patrol(habitat: String, species: String) -> bool:
	# Wait away from the spawn sites and approach only the displayed individual.
	for _cycle in range(600):
		game.player = World.waypoint_arrival(game.location)
		game.reset_trail()
		game.walk(Vector2.ZERO, 0.05, 3.0)
		game.walk(Vector2.ZERO, 0.05, 0.7)
		for animal: Dictionary in game.wildlife.visible:
			if animal.zone != habitat or animal.id != species:
				continue
			if habitat in World.HABITAT and not World.HABITAT[habitat].has_point(animal.point):
				continue
			game.player = animal.point
			game.reset_trail()
			game.walk(Vector2.ZERO, 0.01)
			return check(game.state == game.State.ENCOUNTER, "The visible " + species + " opens its encounter")
		game.walk(Vector2.ZERO, 0.05, game.Wildlife.LIFETIME.y + game.Wildlife.RESPAWN.y + 1.0)
	return check(false, "Timed patrol replacements can produce " + species + " in " + habitat)

func test_milk_mouse() -> void:
	if not use_site("to_desert") or not reach_site("to_coast"):
		return
	if not seek_wild_partner("milk_mouse", [Vector2(683, 260), Vector2(678, 285), Vector2(568, 290)]):
		return
	advance()
	await snap("37-milk-mouse")
	game.enemy.hp = 1
	var count: int = game.bag.ball
	press(KEY_3)
	advance()
	check(game.member_index("milk_mouse") >= 0 and game.bag.ball == count - 1 and "milk_mouse" in Save.read(save_path).seen, "Milk Mouse joins the team and catalog when captured")

func test_skate_cat() -> void:
	walk_to(Vector2(game.player.x, 264))
	if not use_site("to_coast"):
		return
	if not seek_wild_partner("skate_cat", [Vector2(160, 286), Vector2(178, 306), Vector2(180, 330), Vector2(220, 344), Vector2(181, 360)]):
		return
	advance()
	await snap("40-skate-cat")
	game.enemy.hp = 1
	var balls: int = game.bag.ball
	press(KEY_3)
	advance()
	if not check(game.member_index("skate_cat") >= 0 and game.bag.ball == balls - 1, "Skateboard Cat joins after a successful capture"):
		return
	press(KEY_TAB)
	game.focus_catalog("skate_cat")
	press(KEY_1 + (Data.SPECIES.find("skate_cat") % Data.TEAM_PAGE_SIZE))
	if not check(game.active_member().id == "skate_cat", "The captured cat can lead from its catalog page"):
		return
	press(KEY_TAB)
	await test_partner_attacks("tide", 2, "41-skate-cat-ollie")
	change_scene_to_file("res://scenes/tideward.tscn")
	await settle()
	game = current_scene
	check(game.state == game.State.EXPLORE and game.active_member().id == "skate_cat" and "skate_cat" in game.seen, "Re-entry restores the captured cat as leader")

func test_maodie() -> void:
	game.set_process(false)
	for point in [Vector2(180, 330), Vector2(178, 292)]:
		walk_to(point)
		if game.state in [game.State.ENCOUNTER, game.State.BATTLE]:
			advance()
			press(KEY_6)
			advance()
			walk_to(point)
	if not use_site("to_mine"):
		return
	if not seek_wild_partner("maodie", [Vector2(415, 289), Vector2(459, 292), Vector2(467, 321), Vector2(631, 332)]):
		return
	advance()
	await snap("42-maodie")
	game.enemy.hp = 1
	var balls: int = game.bag.ball
	press(KEY_3)
	advance()
	if not check(game.member_index("maodie") >= 0 and game.bag.ball == balls - 1, "Maodie joins after a successful capture"):
		return
	press(KEY_TAB)
	game.focus_catalog("maodie")
	press(KEY_1 + (Data.SPECIES.find("maodie") % Data.TEAM_PAGE_SIZE))
	if not check(game.active_member().id == "maodie", "Maodie can lead from his catalog page"):
		return
	press(KEY_TAB)
	await test_partner_attacks("nailong", 4, "43-maodie-rush")
	change_scene_to_file("res://scenes/tideward.tscn")
	await settle()
	game = current_scene
	check(game.location == "mine" and game.state == game.State.EXPLORE and game.active_member().id == "maodie" and "maodie" in game.seen, "Re-entry restores Maodie as the leader in the mine")

func test_partner_attacks(opponent: String, level: int, preview: String) -> void:
	game.apply_supplies()
	game.begin_battle(opponent, level)
	advance()
	for move in range(2):
		press(KEY_1 if move == 0 else KEY_2)
		check(game.anim_side == 0 and game.anim_move == move and not game.striking, "The selected move enters its own windup")
		game._process(game.WINDUP + 0.001)
		check(game.striking and game.hit_side == 1 and game.hit_damage > 0, "The selected move strikes after the windup")
		if move == 1:
			await snap(preview)
		advance()
	press(KEY_6)
	advance()

func test_sidestep() -> void:
	var hp: int = game.active_member().hp
	var damage: int = game.attack_damage(1)
	check(game.can_sidestep(), "Naiwa can use Sidestep at the start of battle")
	await snap("38-sidestep-command")
	press(KEY_7)
	check(game.sidestep == game.Sidestep.ARMED and not game.can_act(), "Sidestep consumes the action and waits for the opponent")
	game._process(game.timer + 0.001)
	game._process(game.WINDUP + 0.001)
	check(game.sidestep == game.Sidestep.DODGING and game.active_member().hp == hp and game.hit_damage == 0, "The next attack actually misses Naiwa")
	game._process(game.STRIKE * 0.34)
	await snap("39-sidestep")
	advance()
	check(game.sidestep == game.Sidestep.COUNTER and game.attack_damage(1) == damage + Data.SIDESTEP_DAMAGE, "Dodging empowers Naiwa's next attack")
	press(KEY_7)
	check(game.can_act() and not game.can_sidestep(), "Sidestep is limited to once per battle")

func test_new_pets() -> bool:
	for zone in Data.ZONES:
		var pool: Array = Data.ZONES[zone].pets
		game.apply_supplies()
		for id: String in pool:
			if game.member_index(id) >= 0:
				continue
			if not meet_visible_patrol(zone, id):
				return false
			advance()
			if not check(game.state == game.State.BATTLE and game.enemy.id == id, "The selected %s patrol uses its displayed species" % zone):
				return false
			game.enemy.hp = 1
			press(KEY_3)
			advance()
			if not check(game.member_index(id) >= 0, "The capture ball can recruit " + Data.CREATURES[id].name):
				return false
	check(game.party.size() == office_partner_count and Save.read(save_path).party.size() == game.party.size(), "The save stores all the office partners")
	check(Data.affinity("naidou", "niulai") > 1.0 and Data.affinity("niulai", "naidou") < 1.0, "Affinity applies across new pets with shared types")
	return true

func isolate_save(node: Node) -> void:
	if node.name == &"Tideward":
		node.save_path = save_path

func run() -> void:
	capture_previews = DisplayServer.get_name() != "headless"
	DirAccess.make_dir_recursive_absolute("res://.tools")
	if capture_previews:
		DirAccess.make_dir_recursive_absolute("res://output/previews")
	node_added.connect(isolate_save)
	test_routes()
	test_passages()
	test_road_join_movement()
	test_art()
	test_legacy_save()
	change_scene_to_file("res://scenes/main.tscn")
	await settle()
	await snap("00-title")
	if capture_previews:
		click_button(current_scene.view.overlay.menu_entries(), "mode_cover")
		click_button(current_scene.view.overlay.menu_entries(), "play_mode")
	else:
		press(KEY_C)
		press(KEY_ENTER)
	await settle()
	game = current_scene
	if not check(game.scene_file_path.ends_with("tideward.tscn"), "Title opens the new mode"):
		finish()
		return
	game.set_process(false)
	game.rng.seed = 508
	check(game.state == game.State.STARTER, "A new work order starts on Rhode's starter selection")
	await snap("01-starters")
	press(KEY_1)
	game.wildlife.rng.seed = 508
	check(game.active_member().id == "moss" and not Save.read(save_path).is_empty(), "A starter creates a valid independent save")
	var movement := InputEventKey.new()
	movement.physical_keycode = KEY_D
	movement.pressed = true
	Input.parse_input_event(movement)
	Input.flush_buffered_events()
	var before: Vector2 = game.player
	game._process(0.03)
	var release: InputEventKey = movement.duplicate()
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	check(game.player.x > before.x and game.player.y == before.y, "Holding D moves Yichuan east through the normal input handler")
	if not walk_through("to_office"):
		finish()
		return
	game._process(game.CROSSING_TIME * 0.5)
	await snap("45-office-door")
	advance()
	check(game.location == "office", "The village entrance retains the original office route")
	press(KEY_E)
	check(game.state == game.State.EXPLORE and game.note.contains("向东"), "Reading the office road sign leaves the player on the road")
	if not use_site("to_village") or not use_site("to_office"):
		finish()
		return
	reach_site("rhode")
	press(KEY_E)
	check(game.note_speaker == "rhode", "Rhode hands out the work order in the office")
	reach_target(Vector2(274, 296))
	game.view.queue_redraw()
	await snap("02-office")
	reach_site("ruoyu")
	press(KEY_E)
	check(game.note_speaker == "ruoyu" and not game.qa_passed, "Ruoyu requires a second companion before signing off")
	meet_visible_patrol("qa", "tide")
	check(game.state == game.State.ENCOUNTER and game.enemy.is_empty(), "A visible playtest partner starts the field encounter")
	advance()
	if not check(game.state == game.State.BATTLE and game.enemy.id == "tide", "Walking around the playtest lab triggers a coolant-newt encounter"):
		finish()
		return
	check(game.can_act(), "The wild encounter opens the command menu")
	await snap("03-encounter")
	press(KEY_2)
	check(game.anim_move == 1 and not game.striking, "Elemental moves enter their own windup")
	game._process(game.WINDUP + 0.001)
	check(game.striking and game.hit_side == 1, "The chosen strike deals damage after its windup")
	await snap("04-elemental")
	advance()
	press(KEY_2)
	advance()
	check(game.enemy.hp > 0 and game.catch_chance() == 100, "Weakening to a quarter health guarantees recruitment")
	press(KEY_3)
	advance()
	check(game.state == game.State.EXPLORE and game.party.size() == 2 and game.bag.ball == 4, "Recruitment consumes a capture ball and adds the lost companion")
	check(Save.read(save_path).party.size() == 2, "Recruitment checkpoints the party")
	press(KEY_TAB)
	check(game.state == game.State.TEAM, "The field catalog opens with Tab")
	await snap("05-team")
	press(KEY_TAB)
	reach_site("jiahao")
	press(KEY_E)
	check(game.note_speaker == "jiahao" and game.bag.ball == Data.PROBE_SUPPLY and game.active_member().hp == Data.max_hp(game.active_member()), "Jiahao replenishes supplies and restores health")
	reach_site("yang")
	press(KEY_E)
	check(game.state == game.State.EXPLORE and game.note_speaker == "yang", "Yang blocks the review until QA has signed off")
	reach_site("ruoyu")
	press(KEY_E)
	check(game.qa_passed and game.note_speaker == "ruoyu" and Save.read(save_path).qa_passed, "Ruoyu signs off and checkpoints QA for two companions")
	game.view.queue_redraw()
	await snap("06-qa")
	reach_site("yang")
	press(KEY_E)
	advance()
	if not check(game.state == game.State.BATTLE and game.trial_round == 1, "Yang starts the review after QA approves the build"):
		finish()
		return
	await snap("07-review")
	var balls: int = game.bag.ball
	press(KEY_3)
	press(KEY_6)
	check(game.bag.ball == balls and game.can_act(), "The review prevents recruitment and retreat")
	for i in range(3):
		press(KEY_2)
		advance()
	check(game.trial_round == 2 and game.enemy.id == "ember" and not game.released, "The review advances to a second regression before approval")
	press(KEY_5)
	check(game.state == game.State.CARRY and game.team_in_battle, "Switching from battle opens the carried party")
	press(KEY_1 + game.carried.find("tide"))
	advance()
	check(game.active_member().id == "tide" and game.turn == 1, "Switching partners uses a turn")
	for i in range(9):
		if game.state != game.State.BATTLE:
			break
		var member: Dictionary = game.active_member()
		var can_finish: bool = Data.damage(member, game.enemy, 1) >= game.enemy.hp
		press(KEY_4 if game.bag.supply > 0 and member.hp <= 10 and not can_finish else KEY_2)
		advance()
	check(game.state == game.State.EXPLORE and game.released and game.bag.supply < Data.KIT_SUPPLY, "Two review wins approve the build and the supply potion is usable")
	await snap("08-approved")
	if not test_new_pets():
		finish()
		return
	press(KEY_TAB)
	game.focus_catalog("moss")
	press(KEY_PAGEDOWN)
	check(game.team_page == 1, "Page Down opens the second catalog page")
	await snap("09-pets-milk")
	gamepad_button(JOY_BUTTON_LEFT_SHOULDER)
	check(game.team_page == 0, "The left shoulder turns back a page")
	await snap("10-pets")
	if capture_previews:
		click_button(game.view.buttons, "team_page", 1)
	else:
		press(KEY_PAGEDOWN)
	check(game.team_page == 1, "The next-page control opens the same page")
	press(KEY_2)
	check(game.active_member().id == "gpt_princess", "Number keys select the active pet from the current page")
	game.view.queue_redraw()
	await snap("11-pets-princess")
	press(KEY_TAB)
	game.begin_battle("nailong", 2)
	advance()
	press(KEY_2)
	game._process(game.WINDUP + 0.001)
	check(game.anim_side == 0 and game.anim_move == 1 and game.striking, "GPT Princess uses her elemental attack")
	await snap("12-pets-battle")
	advance()
	press(KEY_6)
	advance()
	press(KEY_TAB)
	press(KEY_3)
	check(game.active_member().id == "naiwa", "Naiwa can lead from the catalog")
	game.view.queue_redraw()
	await snap("13-naiwa")
	press(KEY_TAB)
	game.apply_supplies()
	game.begin_battle("doubao", 2)
	advance()
	await test_sidestep()
	press(KEY_2)
	game._process(game.WINDUP + 0.001)
	check(game.anim_side == 0 and game.striking and game.battle_line.contains("笑声震荡"), "Naiwa's laugh is used in battle")
	check(game.sidestep == game.Sidestep.SPENT, "The attack after Sidestep consumes the counter bonus")
	advance()
	press(KEY_6)
	advance()
	press(KEY_TAB)
	game.focus_catalog("doubao")
	press(KEY_4)
	game.activate("catalog_filter", game.Catalog.PARTY)
	check(game.catalog_rows().size() == game.party.size() and game.catalog_rows().all(func(id: String) -> bool: return game.member_index(id) >= 0), "The party tab shows only recruited partners")
	game.activate("catalog_filter", game.Catalog.SEEN)
	check(game.catalog_rows().all(func(id: String) -> bool: return id in game.seen), "The discoveries tab only shows known partners")
	game.activate("catalog_filter", game.Catalog.ALL)
	game.focus_catalog("snow_king")
	game.set_lead(game.catalog_page().find("snow_king"))
	check(game.active_member().id == "doubao", "Doubao can lead and unowned slots cannot replace her")
	for _page in range(game.team_page_count):
		press(KEY_PAGEDOWN)
	check(game.team_page == game.team_page_count - 1, "The catalog clamps to the final page")
	press(KEY_TAB)
	game.apply_supplies()
	game.begin_battle("naiwa", 2)
	advance()
	press(KEY_2)
	game._process(game.WINDUP + 0.001)
	check(game.anim_side == 0 and game.striking and game.battle_line.contains("答复飞页"), "Doubao's reply cards are used in battle")
	await snap("14-naiwa-doubao")
	advance()
	press(KEY_6)
	advance()
	press(KEY_F5)
	var saved: Dictionary = Save.read(save_path)
	check(saved.get("released") == true, "The approved build persists to the saved work order")
	press(KEY_ESCAPE)
	game.activate("title")
	await settle()
	check(current_scene.scene_file_path.ends_with("main.tscn") and auto_accept_quit, "Exit returns to the original title and restores the close policy")
	# Damage only the test save. Entering again must load its rolling backup.
	var invalid := FileAccess.open(save_path, FileAccess.WRITE)
	invalid.store_var({"version": 999})
	invalid.close()
	gamepad_button(JOY_BUTTON_X)
	gamepad_button(JOY_BUTTON_A)
	await settle()
	game = current_scene
	check(game.scene_file_path.ends_with("tideward.tscn"), "Gamepad selection and confirmation open the RPG")
	check(game.state == game.State.EXPLORE and game.released and game.party.size() == office_partner_count and game.active_member().id == "doubao", "Re-entry restores the office roster and selected leader from the backup")
	await test_campaign()
	finish()

func finish() -> void:
	for suffix in ["", ".tmp", ".bak", ".legacy"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(save_path + suffix)
	print("TIDEWARD: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
