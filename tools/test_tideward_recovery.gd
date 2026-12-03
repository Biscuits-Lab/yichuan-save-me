extends SceneTree

const Save = preload("res://scripts/tideward_save.gd")
const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const Recovery = preload("res://scripts/tideward_recovery.gd")
const Farm = preload("res://scripts/tideward_farm.gd")

var directory := "user://test-defeat-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var path: String
var game: Node
var checks := 0
var failures := 0
var graphics := DisplayServer.get_name() != "headless"
var proof := OS.get_environment("TIDEWARD_RECOVERY_PROOF")

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
	return condition

func frames() -> void:
	for i in 4:
		await process_frame

func capture(name: String) -> void:
	if graphics and not proof.is_empty():
		await frames()
		await RenderingServer.frame_post_draw
		check(root.get_texture().get_image().save_png(proof.path_join(name + ".png")) == OK, "Captured " + name)

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func click(action: String, index := 0) -> void:
	if not graphics:
		game.activate(action, index)
		return
	game.view.queue_redraw()
	await frames()
	for item: Dictionary in game.view.buttons:
		if item.action == action and item.index == index and item.state == game.state:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = root.get_final_transform() * game.view.get_global_transform_with_canvas() * item.rect.get_center()
			event.global_position = event.position
			event.pressed = true
			root.push_input(event)
			event.pressed = false
			root.push_input(event)
			return
	check(false, "Missing clickable action " + action)

func settle() -> void:
	for step in 16:
		if game.timer <= 0:
			return
		game._process(game.timer + 0.001)
	check(false, "A gameplay transition failed to settle")

func isolate(node: Node) -> void:
	if node.scene_file_path == "res://scenes/tideward.tscn":
		node.save_directory = directory

func reopen(slot: int) -> void:
	change_scene_to_file("res://scenes/tideward.tscn")
	await frames()
	game = current_scene
	game.set_process(false)
	key(KEY_1 + slot)

func lose() -> void:
	game.dialogue.clear()
	game.begin_battle("tide", 5)
	settle()
	check(game.can_act(), "A real encounter opened")
	for member: Dictionary in game.carried_members():
		member.hp = 0
	game.handle_knockout()
	settle()
	check(game.state == game.State.DEFEAT, "All carried partners down opens defeat choices")

func go_to_mirror(map_id: String) -> void:
	game.room_id = ""
	game.location = map_id
	game.player = World.waypoint_arrival(map_id)
	game.dialogue.clear()
	game.reset_trail()
	key(KEY_E)
	check(game.state == game.State.WAYPOINT, "E opens the physical mirror in " + map_id)

func test_saved_point() -> Dictionary:
	var initial := Save.read(path)
	if not check(initial.get("rewind", {}).get("kind") == "first", "Choosing the starter creates a recovery point"):
		return {}
	game.chapter = World.Chapter.FOREST
	Farm.claim(game.farm)
	game.coins = 68
	game.party[0].hp = 25
	game.bag.soda = 2
	go_to_mirror("village")
	check(Save.read(path).rewind.progress.coins == Data.STARTING_COINS, "Activating a mirror alone preserves the departure record")
	await capture("镜前存档")
	key(KEY_F5)
	if not check(game.state == game.State.WAYPOINT_SAVED, "First physical save succeeds without an overwrite prompt"):
		return {}
	await capture("存档成功")
	var anchor: Dictionary = Save.read(path).rewind
	check(anchor.kind == "mirror" and anchor.progress.coins == 68 and anchor.progress.party[0].hp == 25, "Stored the real party and wallet at the mirror")
	await click("waypoint_continue")
	check(game.state == game.State.EXPLORE, "Continue returns to the field")
	game.coins = 86
	game.bag.soda = 1
	game.bag.ball = 0
	game.bag.supply = 1
	game.add_partner(Data.member("tide", 3))
	var reserve_id: String = game.add_partner(Data.member("ember", 3))
	game.carried.erase(reserve_id)
	game.chapter = World.Chapter.OASIS
	game.farm.seeds[0] += 2
	key(KEY_F5)
	go_to_mirror("forest")
	pad(JOY_BUTTON_Y)
	check(game.state == game.State.WAYPOINT_CONFIRM, "Controller Y asks for confirmation before replacing a mirror")
	await capture("存档覆盖确认")
	if graphics:
		key(KEY_ENTER)
	else:
		key(KEY_ESCAPE)
	check(game.state == game.State.WAYPOINT and Save.read(path).rewind == anchor, "Default confirmation keeps the old record")
	await click("waypoint_travel")
	settle()
	check(game.location == "village" and Save.read(path).rewind == anchor, "Teleportation updates only the continuation")
	go_to_mirror("village")
	await click("waypoint_travel")
	settle()
	check(game.location == "forest" and Save.read(path).coins == 86 and Save.read(path).rewind == anchor, "The return trip preserves the same recovery point")
	return anchor

func test_choices(anchor: Dictionary) -> void:
	lose()
	await capture("战败结算")
	var pending := Save.read(path)
	if not check(pending.get("defeated", false) and pending.get("rewind") == anchor, "Both defeat choices survive closing and reopening"):
		return
	check(pending.coins == 86 and pending.party[2].hp > 0, "Loss pays no reward and a reserve does not prevent defeat")
	await reopen(0)
	check(game.state == game.State.DEFEAT and game.coins == 86, "Continuing a defeated slot restores the choice without charging")
	await click("rewind_review")
	check(game.state == game.State.REWIND_REVIEW and game.rewind_rows.has(["铜币", "86", "68"]), "The preview compares actual saved and current coins")
	check(game.rewind_rows.any(func(row: Array) -> bool: return row[2] == "未拥有"), "The preview identifies partners that would be removed")
	check(game.rewind_rows.has([Data.ITEMS.soda.name, "1", "2"]), "The preview shows exact item quantities")
	await capture("回档对照")
	await click("rewind_page", 1)
	check(game.rewind_page == 1, "The comparison can be paged")
	await capture("回档对照明细")
	key(KEY_ESCAPE)
	check(game.state == game.State.DEFEAT and Save.read(path) == pending, "Cancelling comparison leaves the entire slot untouched")
	game.save_path = path + "/unwritable"
	await click("defeat_rescue")
	check(game.state == game.State.DEFEAT and game.coins == 86 and game.party[0].hp == 0 and not game.recovery_notice.is_empty(), "A failed rescue write leaves the team and wallet intact")
	game.save_path = path
	await click("defeat_rescue")
	game.activate("defeat_rescue")
	settle()
	var saved := Save.read(path)
	check(game.state == game.State.EXPLORE and game.room_id == Rooms.INN and game.coins == 78 and saved.coins == 78, "Rescue reaches the inn and charges once")
	check(game.party.size() == 3 and game.party.all(func(p: Dictionary) -> bool: return p.hp == Data.max_hp(p)), "Rescue restores every owned partner to full HP")
	check(game.chapter == World.Chapter.OASIS and game.farm.seeds[0] == 5 and game.bag.ball == Data.PROBE_SUPPLY and game.bag.supply == Data.KIT_SUPPLY and game.bag.soda == 1, "Quest, farm and other items persist, and only basic supplies are replenished")
	check(saved.rewind == anchor and not saved.get("defeated", false), "Rescue preserves the mirror as a separate recovery point")
	lose()
	await click("rewind_review")
	if graphics:
		await frames()
		key(KEY_ENTER)
		check(game.state == game.State.DEFEAT, "Enter on the review initially selects the safe return action")
		await click("rewind_review")
	game.save_path = path + "/unwritable"
	await click("rewind_confirm")
	check(game.state == game.State.REWIND_REVIEW and game.coins == 78 and game.party.size() == 3, "A failed rewind write keeps the entire running game at defeat")
	game.save_path = path
	await click("rewind_confirm")
	settle()
	var restored := Save.read(path)
	check(restored.get("rewind") == anchor, "Rewinding does not move the record")
	restored.erase("rewind")
	check(restored == anchor.progress, "The continued slot exactly matches the entire recorded adventure")
	await reopen(0)
	check(game.state == game.State.EXPLORE and game.player == World.waypoint_arrival("village") and game.coins == 68 and game.party.size() == 1 and game.party[0].hp == 25, "A fresh session reopens at the mirror with its original wallet, lineup and exact HP")

func test_pending_writes(anchor: Dictionary) -> void:
	game.coins = 73
	go_to_mirror("village")
	await click("waypoint_save")
	game.save_path = path + "/unwritable"
	await click("waypoint_write")
	check(game.state == game.State.WAYPOINT_ERROR and Save.read(path).rewind == anchor, "Failed overwrite leaves the prior file and mirror intact")
	game.save_path = path
	await click("waypoint_write")
	check(game.state == game.State.WAYPOINT_SAVED and Save.read(path).rewind.progress.coins == 73, "Retry replaces the mirror only after the disk write succeeds")
	await click("waypoint_continue")
	var before := FileAccess.get_sha256(path)
	var legacy: Dictionary = game.progress_snapshot().duplicate(true)
	legacy.version = 14
	legacy.coins = 44
	var old_path := Save.slot_path(1, directory)
	check(Save.write(old_path, legacy), "Created an older slot without a recovery record")
	await reopen(1)
	check(game.rewind_record.kind == "legacy" and game.rewind_record.progress.coins == 44, "An old slot receives its own recovery point")
	check(Save.read(old_path).get("rewind") == game.rewind_record, "Loading an intact legacy slot immediately persists that recovery point")
	game.coins = 0
	key(KEY_F5)
	check(Save.read(old_path).coins == 0 and Save.read(old_path).rewind.progress.coins == 44, "An ordinary save cannot move the old-slot recovery point")
	game.location = "office"
	game.player = Data.SPAWN
	lose()
	await click("defeat_rescue")
	settle()
	check(game.location == "office" and game.room_id.is_empty() and game.player == Data.STAFF.jiahao.pos + Vector2(20, 0) and game.coins == 0, "A zero-coin rescue returns to Jiahao for free")
	game.coins = 900
	game.chapter = World.Chapter.COMPLETE
	game.location = Inner.ARCHIVE
	game.player = World.waypoint_arrival(Inner.ARCHIVE)
	lose()
	await click("defeat_rescue")
	settle()
	check(game.location == Inner.ARCHIVE and game.player == Inner.PORTALS.fold_archive.inner.spawn and game.coins == 870, "An inner-world rescue uses the archive and caps the charge at 30")
	lose()
	await click("rewind_review")
	await click("rewind_confirm")
	settle()
	check(game.coins == 44 and game.location == "village" and Save.read(old_path).coins == 44, "A legacy slot can rewind before its first mirror save")
	check(FileAccess.get_sha256(path) == before, "Actions in the second slot leave the first slot byte-for-byte intact")

func test_departure_record() -> void:
	await reopen(2)
	for tap in game.OpeningScene.LINES.size() * 2:
		if game.state != game.State.OPENING:
			break
		key(KEY_E)
	key(KEY_3)
	var third := Save.slot_path(2, directory)
	var record: Dictionary = Save.read(third).rewind
	check(record.kind == "first" and record.progress.party[0].id == "tide", "A fresh third slot records its own selected starter")
	game.coins = 52
	for species: String in Data.SPECIES:
		if not game.Knockout.INDEX.data.has(species):
			game.add_partner(Data.member(species, 3))
			game.party[0].hp = 0
			game.lead = 1
			break
	game.active_member().hp = 1
	game.dialogue.clear()
	game.begin_battle("moss", 5)
	settle()
	game.play_attack(false, 0)
	game._process(game.timer + 0.001)
	check(game.active_member().hp == 0 and game.knockout_started >= 0, "A lethal attack starts the actual loss animation")
	game.view.queue_redraw()
	await frames()
	settle()
	check(game.state == game.State.DEFEAT, "A lethal last hit reaches the choice before the first mirror save")
	if graphics:
		await frames()
	await click("rewind_review")
	await click("rewind_confirm")
	settle()
	var restored := Save.read(third)
	check(game.coins == Data.STARTING_COINS and game.party.size() == 1 and game.party[0].id == "tide" and game.player == World.VILLAGE_SPAWN, "First-record rewind restores the very start of this adventure")
	var bad := restored.duplicate(true)
	bad.rewind.progress.coins = -1
	check(Save.write(third, bad) and Save.read(third).is_empty(), "A partially corrupted record is rejected even when its continuation is valid")
	var backup := Save.inspect_slot(third)
	check(backup.status == Save.SlotStatus.RECOVERABLE and backup.progress == restored, "A malformed record falls back to the previous intact slot")
	var invalid: Dictionary = restored.duplicate(true)
	invalid.defeated = true
	check(Save.normalize_progress(invalid).is_empty(), "A healthy lead cannot masquerade as a pending defeat")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	if graphics and not proof.is_empty():
		DirAccess.make_dir_recursive_absolute(proof)
	node_added.connect(isolate)
	path = Save.slot_path(0, directory)
	for pair in [[0, 0], [1, 1], [9, 1], [15, 1], [86, 8], [299, 29], [300, 30], [9999, 30]]:
		check(Recovery.fee(pair[0]) == pair[1], "Rescue fee for %d coins" % pair[0])
	change_scene_to_file("res://scenes/main.tscn")
	await frames()
	await capture("主菜单")
	key(KEY_C)
	key(KEY_ENTER)
	await frames()
	game = current_scene
	if check(game.scene_file_path == "res://scenes/tideward.tscn" and game.state == game.State.SAVE_SLOTS, "Title shortcut reaches the save selector"):
		game.set_process(false)
		key(KEY_1)
		for tap in game.OpeningScene.LINES.size() * 2:
			if game.state != game.State.OPENING:
				break
			key(KEY_E)
		key(KEY_1)
		var anchor := await test_saved_point()
		if not anchor.is_empty():
			await test_choices(anchor)
			await test_pending_writes(anchor)
			await test_departure_record()
	for filename: String in Save.SLOT_FILES:
		for suffix in ["", ".bak"]:
			var file := directory.path_join(filename + suffix)
			if FileAccess.file_exists(file):
				DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(directory)
	print("TIDEWARD DEFEAT AND WAYPOINT SAVES: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
