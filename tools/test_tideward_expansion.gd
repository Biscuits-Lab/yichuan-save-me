extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const Save = preload("res://scripts/tideward_save.gd")
const Chronicle = preload("res://scripts/tideward_chronicle.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const Progress = preload("res://scripts/tideward_expedition_state.gd")
const ROAD_PAIRS := [
	["office", "to_village"], ["village", "to_forest"], ["forest", "to_desert"],
	["desert", "to_coast"], ["coast", "to_mine"],
]

var game: Node
var checks := 0
var failures := 0
var case_dir := OS.get_user_data_dir().path_join("expansion-qa-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
var save_path := ""

func _initialize() -> void:
	call_deferred("run")

func check(result: bool, message: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error(message)

func press(key: Key) -> void:
	settle_atlas()
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	root.push_input(event)
	event.pressed = false
	root.push_input(event)
	settle_atlas()

func settle_atlas() -> void:
	if game.state == game.State.WORLD_MAP:
		var turn: RefCounted = game.view.map_panel.compositor
		if not turn.kind.is_empty():
			game._process(turn.DURATION[turn.kind] + .001)

func settle_book() -> void:
	var turn = game.view.pet_panels.turn
	for _edge in 4:
		if turn.motion == game.BookTurn.Motion.NONE: return
		if not turn.captured():
			await process_frame
			await RenderingServer.frame_post_draw
		game._process(turn.duration + .002)

func settle() -> void:
	for i in range(14):
		if game.timer <= 0:
			return
		game._process(game.timer + 0.002)
	check(false, "Timers must settle")

func snap(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	game.view.queue_redraw()
	for i in range(3):
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png("res://output/previews/tideward-expansion-" + tag + ".png") == OK, "Preview captured: " + tag)

func test_world_map() -> void:
	check(game.visited == ["village"], "A new save only marks the starting village")
	press(KEY_M)
	check(game.state == game.State.WORLD_MAP and game.map_selected == "village", "M opens the atlas at the current place")
	press(KEY_2)
	var region: Dictionary = World.REGIONS[World.region_of("forest")]
	check(game.viewers_region == World.region_of("village") and not game.atlas_registered("forest"), "An undiscovered region cannot be selected by number")
	game.activate("world_location", game.atlas_maps().find("office"))
	check(game.map_selected == "village" and game.atlas_links().is_empty(), "A locked location and its links cannot be opened")
	game.select_world_tab(true)
	check(not game.atlas_inner, "A new game cannot open the inner layer")
	await snap("locked-atlas")
	press(KEY_ESCAPE)
	check(not game.atlas_registered(Rooms.COOP), "The coop is initially unknown")
	game.interact_in_field("nest")
	check(game.state == game.State.COOP and game.atlas_registration == "鸡窝" and Rooms.COOP in Save.read(save_path).get("visited_rooms", []),
		"First opening the coop registers it and writes the checkpoint")
	var first_registration: float = game.atlas_registered_at
	press(KEY_ESCAPE)
	game.clock += 4.0
	game.interact_in_field("nest")
	check(game.atlas_registered_at == first_registration and game.visited_rooms.count(Rooms.COOP) == 1, "Reopening the coop does not register it again")
	press(KEY_ESCAPE)
	use_site("steward", Vector2(334, 241))
	check(game.chapter == World.Chapter.BRIEFING and not game.can_cross(World.GATES.to_forest), "The steward points to the field survey before the forest road opens")
	press(KEY_BACKSPACE)
	if not play_step("M13", "foot"): return
	if not walk_road("to_archive"): return
	check("archive" in Save.read(save_path).visited and game.field_objective().site == Rooms.ARCHIVE, "The first chapter opens the archive and marks its reading room")
	if not walk_path(Vector2(197, 205)): return
	press(KEY_E)
	settle()
	if not play_step("M13", "delivery_ledger"): return
	if not walk_path(Vector2(384, 444)): return
	press(KEY_E)
	settle()
	if not walk_road("to_village_north"): return
	if not play_step("M14", "apprentice") or not play_step("M14", "sign"): return
	check(game.chapter == World.Chapter.FOREST and not World.task_done(region.tasks[0], game.chapter, false, false), "The second sign opens the road without granting the forest objectives")
	press(KEY_M)
	press(KEY_2)
	check(game.viewers_region == World.region_of("village") and not game.atlas_registered("forest"), "The story milestone alone cannot disclose that region")
	press(KEY_ESCAPE)
	if not walk_path(World.GATES.to_forest.core_edge - Vector2(12, 0)): return
	walk_through_gate("to_forest")
	check(game.state == game.State.CROSSING and "forest" not in game.visited, "The crossing starts on the connected road before recording discovery")
	game._process(game.CROSSING_TIME / 2.0)
	await snap("village-forest-road")
	settle()
	check(game.location == "forest" and "forest" in Save.read(save_path).visited, "Crossing publishes and persists discovery on arrival")
	check(game.atlas_registration == World.LOCATIONS.forest.name, "First arrival presents the map registration")
	press(KEY_M)
	check(game.viewers_region == World.region_of("forest") and game.map_selected == "forest", "The atlas follows the arrived region")
	check(game.atlas_links().size() == 1 and game.atlas_links()[0].id == "village", "Only the already registered neighbour is offered")
	game.activate("world_neighbor", 0)
	check(game.map_selected == "village" and game.location == "forest", "Following a map arrow only changes the viewed page")
	press(KEY_2)
	check(game.map_selected == "forest", "The number shortcut opens the new page after arrival")
	check(World.layout("forest").texture != null and World.layout("forest").elements.has("TrailArch"), "A visited place has its ground and scenery available for the atlas")
	await snap("discovered-atlas")
	press(KEY_M)

func test_party_and_growth() -> void:
	game.add_partner(Data.member("tide", 4))
	game.add_partner(Data.member("naiwa", 5))
	game.add_partner(Data.member("doubao", 4))
	check(game.carried == ["moss", "tide", "naiwa"] and game.party.size() == 4, "The fourth capture stays in the collection")
	game.begin_battle("ember", 2)
	settle()
	press(KEY_5)
	check(game.state == game.State.CARRY and game.team_in_battle, "The battle command opens only the carried roster")
	press(KEY_4)
	check(game.state == game.State.CARRY and game.active_member().id == "moss", "The battle menu cannot select a reserve")
	await snap("battle-switch")
	press(KEY_3)
	settle()
	check(game.active_member().id == "naiwa" and game.turn == 1, "Carried teammate changes consume one turn")
	var frog: Dictionary = game.active_member()
	frog.xp = Data.xp_goal(frog.level) - 1
	game.enemy.hp = 1
	press(KEY_1)
	settle()
	check(frog.level == 6 and frog.wins == 1 and not Data.can_awaken(frog), "Victory gives levels and awakening has an independent win requirement")
	check(game.party[0].wins == 1 and game.party[0].xp > 0 and game.party[3].xp == 0, "Only partners that entered gain progression")
	for _fight in range(2):
		game.begin_battle("ember", 2)
		settle()
		game.enemy.hp = 1
		press(KEY_1)
		settle()
	check(Data.can_awaken(frog), "Three victories and level six enable awakening")
	press(KEY_P)
	await settle_book()
	await snap("awakening-ready")
	var previous_hp := Data.max_hp(frog)
	var target := Data.member("tide", 4)
	var previous_damage := Data.damage(frog, target, 0)
	game.activate("awaken")
	game.activate("awaken")
	check(frog.awakened and Data.max_hp(frog) == previous_hp + Data.AWAKEN_HP and frog.hp == Data.max_hp(frog), "Awakening permanently raises health once")
	check(Data.damage(frog, target, 0) == previous_damage + Data.AWAKEN_POWER, "Awakening raises attack")
	var loaded := Save.read(save_path)
	check(loaded.party[2].awakened and loaded.carried == game.carried and loaded.visited == game.visited, "Awakening, roster and travel survive reading the save")
	await snap("awakened")
	press(KEY_ESCAPE)
	await settle_book()
	press(KEY_I)
	await settle_book()
	press(KEY_2)
	await settle_book()
	game.activate("use_target", game.member_index("tide"))
	var ally: Dictionary = game.item_target()
	ally.hp = Data.max_hp(ally) - 11
	var before: int = game.bag.supply
	var leader: String = game.active_member().id
	await snap("backpack-target")
	game.activate("confirm_item")
	await settle_book()
	check(game.bag.supply == before - 1 and ally.hp == Data.max_hp(ally) and game.active_member().id == leader and ally.id != leader, "The backpack can heal a selected teammate without switching")
	press(KEY_ESCAPE)
	await settle_book()

func test_legacy_v5() -> void:
	var legacy := Save.read(save_path)
	legacy.version = 5
	legacy.chapter = World.Chapter.PUMP
	legacy.erase("visited")
	legacy.erase("visited_rooms")
	legacy.erase("carried")
	for member in legacy.party:
		if member.awakened:
			member.hp = mini(member.hp, Data.max_hp(member) - Data.AWAKEN_HP)
		member.erase("awakened")
		member.erase("wins")
	var path := save_path + ".legacy"
	check(Save.write(path, legacy), "v5 fixture written")
	var migrated := Save.read(path)
	check(not migrated.is_empty(), "v5 save loads")
	if migrated.is_empty():
		return
	check(migrated.carried[0] == game.active_member().id and migrated.carried.size() == Data.CARRY_LIMIT, "Graph migration keeps the old lead and a portable roster")
	check("forest" in migrated.visited and "desert" in migrated.visited and "coast" not in migrated.visited, "Legacy discovery infers completed story locations only")
	check(not migrated.party[2].awakened and migrated.party[2].wins == 0, "Legacy members start with ordinary stats")

func test_road_previews() -> void:
	game.chapter = World.Chapter.COMPLETE
	for pair in ROAD_PAIRS:
		game.location = pair[0]
		var gate: Dictionary = World.GATES[pair[1]]
		enter_preview_gate(pair[1])
		check(game.state == game.State.CROSSING, "Outgoing road triggers: " + gate.road)
		game._process(game.CROSSING_TIME / 2)
		await snap("road-" + gate.road)
		settle()
		check(game.location == gate.target, "Outgoing road arrives: " + gate.road)
		enter_preview_gate(gate.other)
		settle()
		check(game.location == pair[0], "The same path crosses in reverse: " + gate.road)

func enter_preview_gate(gate_id: String) -> void:
	var gate: Dictionary = World.GATES[gate_id]
	if World.boundary_fade_gate(gate):
		take_road(gate_id)
		return
	game.player = Vector2(gate.edge) - Vector2(gate.dir) * 2.0
	game.reset_trail()
	game.walk(gate.dir, 0.048)

func walk_to(target: Vector2) -> bool:
	if game.dialogue.presenting():
		press(KEY_BACKSPACE)
	for _step in range(220):
		var before: Vector2 = game.player
		var offset := target - before
		if offset.length() < 0.1:
			return true
		game.walk(offset.normalized(), minf(0.045, offset.length() / game.WALK_SPEED))
		if flee_wild_contact():
			continue
		if game.player == before or game.state != game.State.EXPLORE:
			return false
	return false

func flee_wild_contact() -> bool:
	if game.state != game.State.ENCOUNTER: return false
	settle()
	if not game.can_act() or not game.can_flee(): return false
	press(KEY_6)
	settle()
	return game.state == game.State.EXPLORE

# Find a route through the same swept collision checks used by normal field movement.
func walk_path(target: Vector2) -> bool:
	if game.dialogue.presenting(): press(KEY_BACKSPACE)
	if walk_to(target): return true
	var start: Vector2 = game.player
	var layout := World.layout(game.location, game.room_id)
	var queue: Array[Vector2i] = [Vector2i.ZERO]
	var previous := {Vector2i.ZERO: Vector2i.ZERO}
	var index := 0
	while index < queue.size():
		var cell := queue[index]
		index += 1
		var at := start + Vector2(cell)
		if at.distance_to(target) < 12 and game.field_segment_clear(layout, at, target):
			var path: Array[Vector2] = [target]
			while cell != Vector2i.ZERO:
				path.append(start + Vector2(cell))
				cell = previous[cell]
			path.reverse()
			for point in path:
				if not walk_to(point): break
			if game.player.distance_to(target) < 0.2: return true
			break
		for dir: Vector2i in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var next := cell + dir * 8
			if not previous.has(next) and game.field_segment_clear(layout, at, start + Vector2(next)):
				previous[next] = cell
				queue.append(next)
	check(false, "Walk from %s to %s in %s/%s (stopped at %s)" % [start, target, game.location, game.room_id, game.player])
	return false

func walk_road(id: String) -> bool:
	var gate: Dictionary = World.GATES[id]
	if not walk_path(gate.core_edge - gate.dir * 12.0): return false
	walk_through_gate(id)
	check(game.state == game.State.CROSSING, "Enter " + id + " on foot")
	settle()
	var arrived: bool = game.location == gate.target
	check(arrived, "Arrive and register " + gate.target)
	return arrived

func click_option(label: String) -> bool:
	for option: Button in game.expedition.panel.options:
		if option.text == label:
			option.pressed.emit()
			return true
	check(false, "Missing choice: " + label)
	return false

func play_step(id: String, site: String, leave_open := false, choice := 0) -> bool:
	var exp = game.expedition
	var index: int = exp.step_index(id)
	var point: Vector2 = game.field_points()[site].pos
	var layout := World.layout(game.location, game.room_id)
	var approach := layout.nearest_floor(point + Vector2(0, 14), 18)
	if not walk_path(approach): return false
	check(game.interaction() == site, "E reaches %s/%s (found %s)" % [id, site, game.interaction()])
	press(KEY_E)
	if game.state != game.State.EXPEDITION:
		check(false, "Open live quest " + id + " at " + site)
		return false
	if site == "delivery_ledger":
		if not click_option("翻阅旧交付簿"): return false
		check(game.state == game.State.READ_BOOK, "The shared ledger still opens its independent folio")
		game.activate("read_page")
		check(game.chronicle.archive == 1 and exp.step_index(id) == index, "Reading the side quest clue leaves the survey battle pending")
		press(KEY_E)
	for button: Button in exp.panel.options:
		if button.text == exp.Book.QUESTS[id].title:
			button.pressed.emit()
			break
	exp.panel.options[choice].pressed.emit()
	if not exp.fight.is_empty():
		settle()
		if not game.can_act():
			check(false, "Start encounter at " + id)
			return false
		check(not game.can_flee() and not game.recruitable_battle(), "Mandatory field encounter at " + id)
		game.enemy.hp = 1
		press(KEY_1)
		settle()
	elif not leave_open and exp.panel.shade.visible:
		exp.close()
	var advanced: bool = id in exp.record.done or exp.step_index(id) == index + 1
	check(advanced, "Complete %s/%s through the field interaction" % [id, site])
	return advanced

func use_site(id: String, approach: Vector2) -> void:
	check(walk_to(approach), "Can walk across painted ground to " + id)
	var nearby: String = game.interaction()
	check(nearby == id, "E targets %s (found %s)" % [id, nearby])
	if nearby == id:
		press(KEY_E)

func take_road(gate_id: String) -> void:
	if game.dialogue.presenting():
		press(KEY_BACKSPACE)
	var gate: Dictionary = World.GATES[gate_id]
	if game.state != game.State.EXPLORE:
		check(false, "Road fixture needs exploration before " + gate_id)
		return
	game.player = gate.core_edge - gate.dir * 12.0
	game.reset_trail()
	walk_through_gate(gate_id)

func walk_through_gate(gate_id: String) -> void:
	var gate: Dictionary = World.GATES[gate_id]
	for _step in range(64):
		game.walk(gate.dir, 0.045)
		if flee_wild_contact(): continue
		if game.state != game.State.EXPLORE:
			return

func test_legacy_v6() -> void:
	var previous := Save.read(save_path)
	previous.version = 6
	previous.erase("chronicle")
	var path := save_path + ".v6"
	check(Save.write(path, previous), "v6 fixture written")
	var migrated := Save.read(path)
	check(migrated.get("chronicle") == Chronicle.INITIAL, "v6 saves start the new side quest from its first step")
	check(migrated.get("party") == previous.party and migrated.get("visited") == previous.visited and migrated.get("chapter") == previous.chapter, "v6 migration preserves partners, visits and main story")

func test_chronicle() -> void:
	check(game.can_cross(World.GATES.to_archive) and not game.atlas_registered("archive"), "The first survey can enter the archive before registering it")
	for pair in [["forest", "to_relay"], ["mine", "to_press"]]:
		game.location = pair[0]
		take_road(pair[1])
		var gate: Dictionary = World.GATES[pair[1]]
		check(game.state == game.State.EXPLORE and game.note == gate.locked and gate.target not in game.visited, "Story milestone gates " + gate.target)
		check(not game.atlas_registered(gate.target), "The atlas leaves the unvisited expansion sealed: " + gate.target)

	game.location = "village"
	take_road("to_archive")
	check(game.state == game.State.CROSSING, "Village trail is continuous from its painted edge")
	game._process(game.CROSSING_TIME / 2.0)
	await snap("road-village-archive")
	settle()
	check(game.location == "archive" and "archive" in Save.read(save_path).get("visited", []), "Entering the archive records discovery")
	check(walk_to(Vector2(381, 250)), "Archive entrance reaches its courtyard")
	check(game.field_objective().site == Rooms.ARCHIVE, "The courtyard waypoint leads to the reading room")
	use_site(Rooms.ARCHIVE, Vector2(197, 205))
	settle()
	check(game.room_id == Rooms.ARCHIVE, "The archive door reaches the reading room")
	use_site("archivist", Vector2(490, 268))
	check(game.chronicle.archive == 0, "Archivist directs players to the ledger first")
	press(KEY_ESCAPE)
	use_site("delivery_ledger", Vector2(294, 271))
	check(game.state == game.State.READ_BOOK and game.chronicle.archive == 0, "Opening the ledger shows the folio before recording the clue")
	await snap("archive-ledger")
	game.activate("read_page")
	check(game.chronicle.archive == 1 and game.field_objective().site == "archivist", "Ledger changes the next waypoint")
	use_site("archivist", Vector2(490, 268))
	check(game.chronicle.archive == Chronicle.COMPLETE and not game.note_reward.is_empty(), "Archivist records the signature and grants a reward")
	await snap("archive-field")
	var archive_coins: int = game.coins
	press(KEY_ESCAPE)
	press(KEY_E)
	check(game.coins == archive_coins and game.note_reward.is_empty(), "Rereading the signature does not grant duplicate rewards")
	press(KEY_ESCAPE)
	press(KEY_M)
	check(game.map_selected == "archive" and World.REGIONS[game.viewers_region].maps.size() == 3, "World map opens on the third place in the region")
	check(game.view.map_panel.completed(World.REGIONS[0].tasks[-1]), "The regional task list records the signature")
	await snap("chronicle-atlas")
	press(KEY_ESCAPE)
	use_site(Rooms.EXIT, Vector2(384, 444))
	settle()
	check(game.room_id.is_empty(), "The reading room returns to the same courtyard")
	take_road("to_village_north")
	settle()
	check(game.location == "village", "The same village path supports the return trip")

	set_chapter_fixture(World.Chapter.OASIS)
	game.location = "forest"
	take_road("to_relay")
	check(game.state == game.State.CROSSING, "Forest trail is continuous from its painted edge")
	game._process(game.CROSSING_TIME / 2.0)
	await snap("road-forest-relay")
	settle()
	check(game.location == "relay", "Forest road reaches the patrol station")
	check(walk_to(Vector2(125, 273)), "The forest trail opens into the station clearing")
	use_site("telegraph", Vector2(635, 305))
	check(game.chronicle.relay == 0 and game.note.contains("冷却阀"), "The hot tower explains the cooling requirement")
	use_site("coolant_valve", Vector2(182, 212))
	check(game.chronicle.relay == 1 and game.field_objective().site == "telegraph", "Cooling powers the tower and saves the first step")
	take_road("to_forest_west")
	settle()
	check(game.location == "forest", "The same forest trail supports the return trip")

	set_chapter_fixture(World.Chapter.RETURN)
	game.location = "mine"
	take_road("to_press")
	check(game.state == game.State.CROSSING, "Mine tunnel is continuous from its painted edge")
	game._process(game.CROSSING_TIME / 2.0)
	await snap("road-mine-press")
	settle()
	check(game.location == "press", "Mine tunnel reaches the plateworks")
	check(walk_to(Vector2(142, 297)), "Entrance leads onto the plateworks floor")
	use_site("printing_press", Vector2(398, 239))
	check(game.chronicle.press == 0 and game.note.contains("校样"), "Press needs the proof sheet before the records")
	use_site("proof_sheet", Vector2(164, 258))
	use_site("printing_press", Vector2(398, 239))
	check(game.chronicle.press == 1 and game.note.contains("巡线站的离线记录"), "Press identifies the missing regional record")
	take_road("to_mine_west")
	settle()
	check(game.location == "mine", "The same tunnel supports the return trip")

	game.location = "forest"
	take_road("to_relay")
	settle()
	check(walk_to(Vector2(125, 273)), "Station remains walkable on a later visit")
	if not play_step("B1", "bell"): return
	use_site("telegraph", Vector2(635, 305))
	if not click_option("查看零号版的回传记录"): return
	check(game.chronicle.relay == Chronicle.COMPLETE and game.note_reward.contains("铜币"), "Tower produces the recorded detour and its reward")
	check(game.expedition.step_index("B1") == 1, "Copying the tower record leaves the separate clock repair available")
	if not play_step("B1", "telegraph"): return
	await snap("relay-field")
	game.location = "mine"
	take_road("to_press")
	settle()
	check(walk_to(Vector2(142, 297)), "Press remains accessible after retrieving the missing record")
	use_site("printing_press", Vector2(398, 239))
	check(game.chronicle.press == Chronicle.COMPLETE and game.chapter == World.Chapter.RETURN, "Final print completes the side quest independently of the main story")
	check(Save.read(save_path).get("chronicle") == game.chronicle, "Chapter stages and the trial print persist")
	await snap("press-field")
	var print_coins: int = game.coins
	game.free()
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = save_path
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	check(game.location == "press" and game.chronicle.press == Chronicle.COMPLETE, "Reopening resumes inside the plateworks with the completed print")
	press(KEY_E)
	check(game.coins == print_coins and game.note_reward.is_empty(), "Reopening cannot regrant the one-time print reward")

func test_inner_world() -> void:
	game.location = "archive"
	game.player = Vector2(455, 244)
	game.reset_trail()
	use_site("fold_archive", Vector2(455, 241))
	check(game.state == game.State.EXPLORE and game.note.contains("交付"), "The mirror explains why it is closed before report delivery")
	press(KEY_M)
	press(KEY_Q)
	check(not game.atlas_inner, "The inner atlas stays locked before the surface ending")
	press(KEY_M)
	game.location = "village"
	game.player = Vector2(580, 271)
	game.reset_trail()
	if not play_step("M64", "sign"): return
	if not play_step("M64", "steward", true): return
	var old := Save.read(save_path)
	check(old.get("chapter") == World.Chapter.COMPLETE and old.location == "village" and "M64" in old.expedition.done, "Report and clearance are saved before deciding whether to cross")
	check(game.expedition.panel.options.any(func(b: Button) -> bool: return b.text == "进入里世界"), "The signed report offers immediate mirror entry")
	await snap("surface-clear")
	click_option("稍后再去")
	check(game.location == "village" and game.state == game.State.EXPLORE and game.expedition.current() == "M71", "Deferring returns to the village with the mountain trail in the journal")
	use_site("steward", Vector2(334, 241))
	check(game.state == game.State.SURFACE_CLEAR and game.note_reward.is_empty() and game.coins == old.coins, "The steward reopens the handoff without paying twice")
	game.activate("enter_inner_world")
	check(game.state == game.State.DOORWAY and Inner.ARCHIVE not in game.visited, "First entry fades before recording discovery")
	settle()
	var arrived := Save.read(save_path)
	check(game.location == Inner.ARCHIVE and game.player == Inner.PORTALS.fold_archive.inner.spawn and game.note.contains("过去"), "First crossing arrives at the inner mirror")
	check(arrived.location == Inner.ARCHIVE and Inner.ARCHIVE in arrived.visited and arrived.inner_step == Inner.Step.RECORD, "Mirror arrival saves discovery and the initial road gate")
	check(arrived.party == old.party and arrived.bag == old.bag and arrived.coins == old.coins, "Crossing worlds carries the party, bag and coins")
	old.version = 8
	old.erase("inner_step")
	old.erase("expedition")
	check(Save.write(save_path + ".v8", old), "Write a genuine pre-expedition fixture")
	var migrated := Save.read(save_path + ".v8")
	check(migrated.inner_step == Inner.Step.RECORD and Progress.main_task(migrated.expedition) == "M71", "Cleared v8 saves retain the mirror and start the mountain chapter")
	reopen_game()
	check(game.state == game.State.EXPLORE and game.location == Inner.ARCHIVE and game.player == arrived.player, "Reload resumes at the saved inner landing")
	press(KEY_M)
	game.activate("world_location", Inner.MAPS.find(Inner.RELAY))
	check(game.atlas_inner and game.map_selected == Inner.ARCHIVE and not game.atlas_registered(Inner.RELAY), "Unvisited inner maps stay sealed")
	press(KEY_Q)
	check(not game.atlas_inner and game.location == Inner.ARCHIVE, "Reading the surface atlas keeps the player in the inner world")
	press(KEY_M)
	use_site("fold_archive", Vector2(540, 382))
	settle()
	check(game.location == "archive" and not game.portal_open("fold_relay"), "Archive mirror returns without opening other mirrors")
	use_site("fold_archive", Vector2(455, 242))
	settle()
	if not walk_path(World.GATES.to_inner_relay.core_edge - Vector2(12, 0)): return
	walk_through_gate("to_inner_relay")
	check(game.state == game.State.EXPLORE and game.note == World.GATES.to_inner_relay.locked, "Archive road remains gated until the eighth chapter record")

	# The independent four-route suite plays chapter seven. Resume chapter eight at its real mirror.
	var record := Progress.migrate(World.Chapter.COMPLETE)
	for id in ["M71", "M72", "M73", "M74"]: record.done.append(id)
	record.choices.M71 = "volcano"
	game.expedition.reset(record)
	if not walk_path(Vector2(540, 382)): return
	if not play_step("M81", "ledger") or not play_step("M81", "rejected_routes"): return
	check(game.inner_step == Inner.Step.VALVE and Save.read(save_path).inner_step == Inner.Step.VALVE, "Recording and defending the folio opens the first road and persists")
	if not walk_road("to_inner_relay"): return
	check(game.location == Inner.RELAY and not World.layout(Inner.RELAY).route_barriers.is_empty(), "Arriving on foot loads the current tide's barrier")
	if not play_step("M82", "yesterday") or not play_step("M82", "inner_valve", false, 1): return
	check(game.expedition.record.tide == "昨夜" and not game.can_cross(World.GATES.to_inner_press), "The low-water valve alone cannot open the press road")
	if not play_step("M82", "today") or not play_step("M82", "inner_tower") or not play_step("M82", "hinge"): return
	check(game.inner_step == Inner.Step.PRESS and game.expedition.record.tide == "今晨", "The tower and recovered bell open the press road")
	await snap("inner-relay")
	if not walk_path(Vector2(418, 327)): return
	use_site("fold_relay", Vector2(418, 327))
	settle()
	check(game.location == "relay" and game.inner_step == Inner.Step.PRESS, "The discovered relay mirror exits to its matching surface map")
	use_site("fold_relay", Vector2(524, 212))
	settle()
	check(game.location == Inner.RELAY and game.inner_step == Inner.Step.PRESS, "Re-entering the relay mirror retains the quest")
	if not walk_road("to_inner_press"): return
	if not play_step("M83", "plate"): return
	if not walk_path(Vector2(612, 242)): return
	use_site("fold_press", Vector2(612, 242))
	settle()
	check(game.location == "press", "The last mirror returns to the surface press")
	if not play_step("M83", "edition"): return
	check(game.inner_step == Inner.Step.COMPLETE and game.chapter == World.Chapter.COMPLETE and "M83" in Save.read(save_path).expedition.done, "Winning calibration and choosing the surface first edition saves both clearances")
	var balance: int = game.coins
	press(KEY_E)
	if game.expedition.panel.shade.visible: game.expedition.close()
	check(game.coins == balance and game.state == game.State.EXPLORE, "Revisiting the edition cannot duplicate the ending reward")
	if not walk_path(Vector2(656, 247)): return
	use_site("fold_press", Vector2(656, 247))
	settle()
	reopen_game()
	check(game.location == Inner.PRESS and game.inner_step == Inner.Step.COMPLETE, "The completed realm remains explorable after reloading its mirror")

func test_town_services() -> void:
	game.location = "village"
	game.player = Vector2(485, 287)
	game.reset_trail()
	use_site("apprentice", Vector2(512, 281))
	check(game.state == game.State.EXPLORE and game.note.contains("投球"), "The village apprentice gives capture advice during exploration")
	var dialogue = game.dialogue
	check(dialogue.active and dialogue.shown == 0, "The real apprentice interaction starts a new line at its first character")
	game._process(0.18)
	check(dialogue.shown > 0 and dialogue.shown < dialogue.breaks.size(), "NPC text becomes visible progressively")
	press(KEY_E)
	check(dialogue.speaker_name == "阿渡" and dialogue.sentence == game.note and dialogue.body.visible_characters == dialogue.body.text.length(), "First confirmation fills the NPC line")
	var end: int = dialogue.body.text.length() - 1
	check(dialogue.body.get_character_bounds(end).position.y == dialogue.body.get_character_bounds(end - 1).position.y, "Final Chinese full stop shares a row with its preceding character")
	press(KEY_E)
	check(dialogue.player_speaking and dialogue.shown == 0, "Next confirmation begins the player response")
	press(KEY_E)
	press(KEY_E)
	check(not dialogue.active and game.state == game.State.EXPLORE, "Reading both lines returns to the field")
	game.location = "forest"
	game.player = Vector2(451, 246)
	game.reset_trail()
	use_site("trail_sign", Vector2(431, 234))
	check(game.state == game.State.EXPLORE and game.note.contains("巡游") and game.note.contains("靠近"), "The sign explains how to approach roaming partners without interrupting movement")
	game.location = "archive"
	game.player = Vector2(183, 302)
	game.reset_trail()
	use_site("map_reader", Vector2(167, 291))
	check(game.field_name() == "纸桥镇" and game.state == game.State.OBSERVATIONS and game.observation_zone == "forest", "The chart reader opens the forest observation table in Paper Bridge Town")
	await snap("town-observations")
	var mine_index := World.WILD.keys().find("mine")
	if DisplayServer.get_name() == "headless":
		game.activate("observation_zone", mine_index)
	else:
		var tabs: Array = game.view.buttons.filter(func(b: Dictionary) -> bool: return b.action == "observation_zone")
		var paper := Rect2(154, 106, 972, 505)
		check(tabs.all(func(b: Dictionary) -> bool: return paper.encloses(b.rect)), "Every unlocked habitat is clickable inside the observation sheet")
		for tab: Dictionary in tabs:
			if tab.index == mine_index:
				game.view.click(game.view.get_global_transform_with_canvas() * tab.rect.get_center())
				break
	check(game.observation_zone == "mine" and game.observation_rows.any(func(row: Dictionary) -> bool: return row.id == "maodie"), "Changing habitats shows the active mine probabilities")
	var mine_rows: Array = game.observation_rows.duplicate()
	game.activate("observation_page", 1)
	check(game.observation_page == 1 and mine_rows.size() > game.OBSERVATION_PAGE_SIZE, "The last mine sightings are available on a second page")
	game.activate("observation_zone", World.WILD.keys().find("coast"))
	check(game.observation_page == 0, "Changing habitat starts at its first sightings page")
	press(KEY_ESCAPE)
	game.location = "relay"
	game.player = Vector2(549, 233)
	game.reset_trail()
	game.active_member().hp = 1
	game.bag.ball = 0
	use_site("relay_host", Vector2(571, 231))
	check(game.field_name() == "雾杉镇" and game.active_member().hp == Data.max_hp(game.active_member()) and game.bag.ball == Data.PROBE_SUPPLY, "The relay host restores the team and tops up essentials")
	game.location = "coast"
	game.player = Vector2(104, 277)
	game.reset_trail()
	use_site("dock_vendor", Vector2(129, 273))
	check(game.state == game.State.SHOP and game.field_name() == "回声港" and game.item_rows() == ["ball", "supply", "boost"], "The port vendor has a local stock list")
	var balls: int = game.bag.ball
	press(KEY_1)
	check(game.state == game.State.TRADE_CONFIRM and game.bag.ball == balls, "The port vendor also waits for purchase confirmation")
	game.activate("confirm_trade")
	check(game.bag.ball == balls + 1 and Save.read(save_path).get("bag", {}).get("ball") == balls + 1, "The port completes and saves purchases")
	await snap("port-shop")
	press(KEY_ESCAPE)
	use_site("tide_watcher", Vector2(170, 264))
	check(game.state == game.State.OBSERVATIONS and game.observation_zone == "coast", "The tide watcher shows the coastal pool")
	press(KEY_ESCAPE)
	check(World.encounter_zone("coast", game.player).is_empty() and World.encounter_zone("coast", Vector2(176, 340)) == "coast", "The harbor is safe while wildlife lives in the tidal flats")

func test_profile_npcs() -> void:
	var cast: Image = game.view.PROFILE_CAST.get_image()
	var size := Vector2i(208, 232)
	check(cast.get_size() == size * Vector2i(4, 3) and game.view.PROFILE_FRAMES.size() == 10, "The resident sheet maps ten portraits")
	check(game.view.staff_art.ruoyu.atlas.texture == game.view.RUOYU_QA_ART and game.view.staff_art.priest.atlas.texture == game.view.RESIDENT_ACTION_OVERRIDES.priest.texture, "Ruoyu and the priest use their dedicated art")
	for id in game.view.PROFILE_FRAMES:
		var index: int = game.view.PROFILE_FRAMES[id]
		@warning_ignore("integer_division")
		var tile: Image = cast.get_region(Rect2i(Vector2i(index % 4, index / 4) * size, size))
		var ink := tile.get_used_rect()
		check(ink.has_area() and ink.end.y == 224 and ink.position.x > 0 and ink.end.x < size.x, id + " has transparent margins and the common foot line")
	var locations := [
		["office", "", "rhode", Vector2(237, 271)],
		["office", "", "ruoyu", Vector2(384, 335)],
		["village", "", "steward", Vector2(334, 241)],
		["village", "", "fire_keeper", Vector2(265, 239)],
		["village", "", "priest", Vector2(428, 302)],
		["archive", "", "rogier", Vector2(511, 301)],
		["archive", "chart_store", "rusted_coin", Vector2(427, 268)],
		["forest", "forest_hut", "sekiro", Vector2(399, 287)],
		["relay", "", "guardian_ape", Vector2(251, 312)],
		["coast", "", "onion_knight", Vector2(135, 294)],
		["coast", "", "beacon", Vector2(618, 209)],
		["mine", "mine_watch", "ashen_worker", Vector2(434, 264)],
	]
	var dialogue_checks := {
		"fire_keeper": [World.Chapter.BRIEFING, "托莲娜", "归档后的图"],
		"priest": [World.Chapter.BRIEFING, "借着我的灯", "照着新图"],
		"rogier": [World.Chapter.FOREST, "旧交付簿", "试印本"],
		"rusted_coin": [World.Chapter.FOREST, "出库抄件", "试印本"],
		"sekiro": [World.Chapter.FOREST, "回传箱", "海湾送水"],
		"guardian_ape": [World.Chapter.OASIS, "冷却阀", "试印本"],
		"onion_knight": [World.Chapter.COAST, "海德", "灯亮了"],
		"ashen_worker": [World.Chapter.MINE, "红灯", "夜班的人"],
	}
	var chapter: int = game.chapter
	var records: Dictionary = game.chronicle
	for entry in locations:
		var id: String = entry[2]
		game.location = entry[0]
		game.room_id = entry[1]
		game.player = entry[3]
		game.reset_trail()
		check(World.walkable(game.location, game.player, game.room_id) and game.interaction() == id, id + " can be approached at the normal interaction distance")
		press(KEY_E)
		check(game.note_speaker == id and not game.note.is_empty(), id + " speaks in the world")
		var late_line: String = game.note
		if id in ["fire_keeper", "sekiro", "rogier", "onion_knight"]:
			await snap("npc-" + id)
		if game.dialogue.presenting():
			press(KEY_BACKSPACE)
		if id not in dialogue_checks:
			continue
		var cues: Array = dialogue_checks[id]
		check(late_line.contains(cues[2]), id + " remembers the completed local work")
		game.chapter = cues[0]
		game.chronicle = Chronicle.INITIAL.duplicate()
		game.tell("")
		press(KEY_E)
		check(game.note_speaker == id and game.note.contains(cues[1]), id + " gives the route clue before the milestone")
		if game.dialogue.presenting():
			press(KEY_BACKSPACE)
		game.chapter = chapter
		game.chronicle = records

func reopen_game() -> void:
	if is_instance_valid(game): game.free()
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = save_path
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	game.rng.seed = 57261

func set_chapter_fixture(chapter: int) -> void:
	game.chapter = chapter
	game.expedition.reset(Progress.migrate(chapter))

func start_case(label: String, chapter := World.Chapter.BRIEFING) -> void:
	save_path = case_dir.path_join(label + ".save")
	reopen_game()
	game.select_starter(0)
	set_chapter_fixture(chapter)

func run() -> void:
	DirAccess.make_dir_recursive_absolute(case_dir)
	if DisplayServer.get_name() != "headless": DirAccess.make_dir_recursive_absolute("res://output/previews")
	start_case("atlas")
	await test_world_map()
	start_case("party")
	await test_party_and_growth()
	test_legacy_v5()
	start_case("roads")
	game.add_partner(Data.member("tide", 4))
	game.add_partner(Data.member("naiwa", 5))
	await test_road_previews()
	test_legacy_v6()
	start_case("chronicle")
	await test_chronicle()
	start_case("mirror", World.Chapter.RETURN)
	await test_inner_world()
	start_case("town", World.Chapter.COMPLETE)
	await test_town_services()
	start_case("residents", World.Chapter.COMPLETE)
	game.chronicle = {"archive": Chronicle.COMPLETE, "relay": Chronicle.COMPLETE, "press": Chronicle.COMPLETE}
	game.visited.append(Inner.ARCHIVE)
	await test_profile_npcs()
	game.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(case_dir):
		DirAccess.remove_absolute(case_dir.path_join(file))
	DirAccess.remove_absolute(case_dir)
	print("TIDEWARD EXPANSION: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
