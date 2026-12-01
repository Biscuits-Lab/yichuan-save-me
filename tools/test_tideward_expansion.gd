extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const Save = preload("res://scripts/tideward_save.gd")
const Chronicle = preload("res://scripts/tideward_chronicle.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const ROAD_PAIRS := [
	["office", "to_village"], ["village", "to_forest"], ["forest", "to_desert"],
	["desert", "to_coast"], ["coast", "to_mine"],
]

var game: Node
var checks := 0
var failures := 0
var save_path := "res://.tools/tideward-expansion-%d.save" % Time.get_ticks_usec()

func _initialize() -> void:
	call_deferred("run")

func check(result: bool, message: String) -> void:
	checks += 1
	if not result:
		failures += 1
		push_error(message)

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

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
	var region: Dictionary = World.REGIONS[game.viewers_region]
	check(game.chapter < region.unlock and "forest" not in game.visited, "The forest page starts locked and unvisited")
	var gray: Image = game.view.map_panel.unvisited_preview("forest").get_image()
	var pixel := gray.get_pixel(300, 200)
	check(is_equal_approx(pixel.r, pixel.g) and is_equal_approx(pixel.g, pixel.b), "Unexplored art really is grayscale")
	await snap("locked-atlas")
	press(KEY_ESCAPE)
	game.interact_in_field("steward")
	check(game.chapter == World.Chapter.FOREST and not World.task_done(region.tasks[0], game.chapter, false, false), "Briefing unlocks the second region without granting its tasks")
	var gate: Dictionary = World.GATES.to_forest
	game.player = gate.edge - Vector2(1, 0)
	game.reset_trail()
	game.walk(Vector2.RIGHT, 0.04)
	check(game.state == game.State.CROSSING and "forest" not in game.visited, "The crossing starts on the connected road before recording discovery")
	game._process(game.CROSSING_TIME / 2.0)
	await snap("village-forest-road")
	settle()
	check(game.location == "forest" and "forest" in Save.read(save_path).visited, "Crossing publishes and persists discovery on arrival")
	press(KEY_M)
	check(game.viewers_region == World.region_of("forest") and game.map_selected == "forest", "The atlas follows the arrived region")
	check(World.layout("forest").texture != null and World.layout("forest").elements.has("TrailArch"), "A visited place has its ground and scenery available for the atlas")
	await snap("discovered-atlas")
	press(KEY_ESCAPE)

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
	press(KEY_I)
	press(KEY_2)
	game.activate("use_target", game.member_index("tide"))
	var ally: Dictionary = game.item_target()
	ally.hp = Data.max_hp(ally) - 11
	var before: int = game.bag.supply
	var leader: String = game.active_member().id
	await snap("backpack-target")
	game.activate("confirm_item")
	check(game.bag.supply == before - 1 and ally.hp == Data.max_hp(ally) and game.active_member().id == leader and ally.id != leader, "The backpack can heal a selected teammate without switching")
	press(KEY_ESCAPE)

func test_legacy_v5() -> void:
	var legacy := Save.read(save_path)
	legacy.version = 5
	legacy.chapter = World.Chapter.PUMP
	legacy.erase("visited")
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
		if game.player == before or game.state != game.State.EXPLORE:
			return false
	return false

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
	game.player = gate.core_edge - gate.dir * 12.0
	game.reset_trail()
	for _step in range(48):
		game.walk(gate.dir, 0.045)
		if game.state == game.State.CROSSING:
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
	game.state = game.State.EXPLORE
	game.chapter = World.Chapter.BRIEFING
	for pair in [["village", "to_archive"], ["forest", "to_relay"], ["mine", "to_press"]]:
		game.location = pair[0]
		take_road(pair[1])
		var gate: Dictionary = World.GATES[pair[1]]
		check(game.state == game.State.EXPLORE and game.note == gate.locked and gate.target not in game.visited, "Story milestone gates " + gate.target)
		var tint: Color = game.view.map_panel.unvisited_preview(gate.target).get_image().get_pixel(260, 235)
		check(is_equal_approx(tint.r, tint.g) and is_equal_approx(tint.g, tint.b), "Unvisited expansion has grayscale art: " + gate.target)

	game.chapter = World.Chapter.FOREST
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

	game.chapter = World.Chapter.OASIS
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

	game.chapter = World.Chapter.RETURN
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
	use_site("telegraph", Vector2(635, 305))
	check(game.chronicle.relay == Chronicle.COMPLETE and game.note_reward.contains("铜币"), "Tower produces the recorded detour and its reward")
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
	game.activate("enter_inner_world")
	check(game.state == game.State.EXPLORE and game.location == "archive" and game.note.contains("交付"), "The mirror is gated until the surface report is handed in")
	press(KEY_M)
	press(KEY_Q)
	check(not game.atlas_inner, "The inner atlas stays locked before the surface ending")
	press(KEY_ESCAPE)
	game.location = "village"
	game.player = Vector2(334, 241)
	game.reset_trail()
	use_site("steward", Vector2(334, 241))
	check(game.state == game.State.SURFACE_CLEAR and game.inner_unlocked(), "Handing in the report opens the surface ending with the mirror unlocked")
	await snap("surface-clear")
	var old := Save.read(save_path)
	check(old.get("chapter") == World.Chapter.COMPLETE and old.get("location") == "village", "Clearance is saved before choosing when to enter")
	old.version = 8
	old.erase("inner_step")
	check(Save.write(save_path + ".v8", old), "Previous release save fixture is present")
	var migrated := Save.read(save_path + ".v8")
	check(migrated.get("inner_step") == Inner.Step.RECORD and migrated.get("chapter") == World.Chapter.COMPLETE, "An already completed v8 save can start the inner quest")

	press(KEY_ESCAPE)
	check(game.state == game.State.EXPLORE and game.location == "village" and game.field_objective().site == "steward", "Deferring leaves the player in the village with a clear way back")
	use_site("steward", Vector2(334, 241))
	check(game.state == game.State.SURFACE_CLEAR and game.note_reward.is_empty() and game.coins == old.coins, "Reopening the handoff does not pay double")
	if DisplayServer.get_name() == "headless":
		game.activate("enter_inner_world")
	else:
		await snap("surface-clear-reopened")
		press(KEY_ENTER)
	check(game.state == game.State.DOORWAY and game.location == "village" and Inner.ARCHIVE not in game.visited, "Accepting the handoff fades from the village before marking discovery")
	settle()
	check(game.location == Inner.ARCHIVE and game.player == Inner.PORTALS.fold_archive.inner.spawn and game.note.contains("过去"), "The first entrance arrives at the inner mirror and introduces the past")
	var arrived := Save.read(save_path)
	check(arrived.get("location") == Inner.ARCHIVE and Inner.ARCHIVE in arrived.get("visited", []) and arrived.get("inner_step") == Inner.Step.RECORD, "Arrival saves the new world and its first objective")
	check(arrived.get("party") == old.party and arrived.get("bag") == old.bag and arrived.get("coins") == old.coins, "Switching worlds carries the party, items and coins")
	await snap("inner-archive")
	game.free()
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = save_path
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	check(game.state == game.State.EXPLORE and game.location == Inner.ARCHIVE and game.player == arrived.get("player"), "Reopening resumes at the inner landing without repeating the handoff")
	press(KEY_M)
	var grayscale: Color = game.view.map_panel.unvisited_preview(Inner.RELAY).get_image().get_pixel(352, 260)
	check(game.atlas_inner and game.map_selected == Inner.ARCHIVE and is_equal_approx(grayscale.r, grayscale.b), "Inner atlas follows the player and grays out undiscovered places")
	press(KEY_Q)
	check(not game.atlas_inner and game.location == Inner.ARCHIVE, "Looking at the surface atlas does not move the player")
	press(KEY_ESCAPE)
	use_site("fold_archive", Vector2(540, 382))
	settle()
	check(game.location == "archive" and not game.portal_open("fold_relay"), "The archive mirror returns to the surface without opening undiscovered counterparts")
	use_site("fold_archive", Vector2(455, 242))
	settle()

	take_road("to_inner_relay")
	check(game.state == game.State.EXPLORE and game.note == World.GATES.to_inner_relay.locked, "The old stone road needs the archive record")
	game.player = Inner.PORTALS.fold_archive.inner.spawn
	game.reset_trail()
	check(walk_to(Vector2(447, 374)) and walk_to(Vector2(424, 270)), "The mirror landing reaches the open archive floor")
	use_site("rejected_routes", Vector2(301, 257))
	check(game.state == game.State.READ_BOOK and game.inner_step == Inner.Step.RECORD, "The route is collected by confirming the folio")
	await snap("inner-folio")
	game.activate("read_page")
	check(game.inner_step == Inner.Step.VALVE and Save.read(save_path).get("inner_step") == Inner.Step.VALVE, "The record opens the first road and checkpoints independently")
	take_road("to_inner_relay")
	check(game.state == game.State.CROSSING, "The archive's east lane reaches the connected road")
	game._process(game.CROSSING_TIME / 2.0)
	await snap("inner-archive-relay-road")
	settle()
	check(game.location == Inner.RELAY, "The road arrives at the inner relay")
	check(walk_to(Vector2(128, 256)), "The relay's west entrance leads onto the clearing")
	use_site("inner_tower", Vector2(594, 260))
	check(game.inner_step == Inner.Step.VALVE and game.note.contains("旁路阀"), "The tower explains the cooling prerequisite")
	use_site("inner_valve", Vector2(213, 235))
	check(game.inner_step == Inner.Step.RELAY, "Opening the valve allows the tower to be powered")
	use_site("inner_tower", Vector2(594, 260))
	check(game.inner_step == Inner.Step.PRESS, "Powering the tower retrieves the trace and unlocks the press")
	await snap("inner-relay")

	use_site("fold_relay", Vector2(418, 327))
	settle()
	check(game.location == "relay" and game.inner_step == Inner.Step.PRESS, "The discovered relay mirror returns to the matching surface map")
	use_site("fold_relay", Vector2(524, 212))
	settle()
	check(game.location == Inner.RELAY and game.inner_step == Inner.Step.PRESS, "Re-entering from the relay resumes the active inner route")
	take_road("to_inner_press")
	check(game.state == game.State.CROSSING, "The relay's east road reaches the inner press")
	game._process(game.CROSSING_TIME / 2.0)
	await snap("inner-relay-press-road")
	settle()
	check(game.location == Inner.PRESS and walk_to(Vector2(142, 277)), "The foundry passage leads onto the workshop floor")
	use_site("inner_print", Vector2(383, 243))
	settle()
	check(game.inner_trial and game.can_act() and not game.can_flee() and not game.recruitable_battle(), "The old print launches an independent story trial")
	await snap("inner-trial")
	game.enemy.hp = 1
	press(KEY_1)
	settle()
	check(game.state == game.State.EXPLORE and game.inner_step == Inner.Step.COMPLETE and game.chapter == World.Chapter.COMPLETE, "The trial records inner clearance without changing the surface chapter")
	check(Save.read(save_path).get("inner_step") == Inner.Step.COMPLETE, "The completed inner chapter is persisted")
	var balance: int = game.coins
	press(KEY_E)
	check(game.coins == balance and game.state == game.State.EXPLORE, "Revisiting the press cannot grant the ending reward twice")
	press(KEY_M)
	await snap("inner-atlas")
	press(KEY_ESCAPE)
	use_site("fold_press", Vector2(612, 242))
	settle()
	check(game.location == "press", "The last mirror returns to the surface press")
	use_site("fold_press", Vector2(656, 247))
	settle()
	check(game.location == Inner.PRESS and Save.read(save_path).get("location") == Inner.PRESS, "The completed realm remains explorable and resumes at its saved location")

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
	check(game.state == game.State.EXPLORE and game.note.contains("草丛"), "The sign warns about encounters without interrupting movement")
	game.location = "archive"
	game.player = Vector2(183, 302)
	game.reset_trail()
	use_site("map_reader", Vector2(167, 291))
	check(game.field_name() == "纸桥镇" and game.state == game.State.OBSERVATIONS and game.observation_zone == "forest", "The chart reader opens the forest observation table in Paper Bridge Town")
	await snap("town-observations")
	game.activate("observation_zone", 3)
	check(game.observation_zone == "mine" and game.observation_rows.any(func(row: Dictionary) -> bool: return row.id == "maodie"), "Changing habitats shows the active mine probabilities")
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

func run() -> void:
	DirAccess.make_dir_recursive_absolute("res://.tools")
	DirAccess.make_dir_recursive_absolute("res://output/previews")
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = save_path
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	game.select_starter(0)
	await test_world_map()
	await test_party_and_growth()
	test_legacy_v5()
	await test_road_previews()
	test_legacy_v6()
	await test_chronicle()
	await test_inner_world()
	await test_town_services()
	await test_profile_npcs()
	for postfix in ["", ".bak", ".tmp", ".legacy", ".v6", ".v8"]:
		DirAccess.remove_absolute(save_path + postfix)
	print("TIDEWARD EXPANSION: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
