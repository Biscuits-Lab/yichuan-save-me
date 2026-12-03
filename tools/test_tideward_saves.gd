extends SceneTree

const RPG = preload("res://scenes/tideward.tscn")
const Data = preload("res://scripts/tideward_data.gd")
const Save = preload("res://scripts/tideward_save.gd")
const World = preload("res://scripts/tideward_world.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")

var directory := "res://.tools/tideward-saves-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
var game: Node
var checks := 0
var failures := 0
var graphical := DisplayServer.get_name() != "headless"


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, message: String) -> bool:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)
	return condition


func isolate(node: Node) -> void:
	if node.scene_file_path == "res://scenes/tideward.tscn":
		node.save_directory = directory


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	root.push_input(event)


func pad(button: JoyButton) -> void:
	var event := InputEventJoypadButton.new()
	event.pressed = true
	event.button_index = button
	root.push_input(event)


func settle() -> void:
	for _frame in 4:
		await process_frame


func capture(name: String) -> void:
	if graphical:
		await settle()
		await RenderingServer.frame_post_draw
		DirAccess.make_dir_recursive_absolute("res://output/previews")
		check(root.get_texture().get_image().save_png("res://output/previews/tideward-saves-" + name + ".png") == OK, "Wrote preview " + name)


func click_action(action: String, index: int = 0) -> void:
	if not graphical:
		game.activate(action, index)
		return
	game.view.queue_redraw()
	await settle()
	for item in game.view.buttons:
		if item.action == action and item.index == index:
			var event := InputEventMouseButton.new()
			event.pressed = true
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = game.view.get_global_transform_with_canvas() * item.rect.get_center()
			event.global_position = event.position
			root.push_input(event)
			return
	check(false, "Missing button " + action)


func write_invalid(path: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_var({"version": 999})
	file.close()


func test_legacy_office_position(progress: Dictionary) -> void:
	var legacy := progress.duplicate(true)
	legacy.merge({
		"version": 11, "location": "office", "room": "",
		"player": Vector2(440, 448), "visited": ["village", "office"],
	}, true)
	var path := directory.path_join("legacy-office.save")
	check(Save.write(path, legacy), "Saved a walkable office position from Windows v0.13.1")
	var restored := Save.read(path)
	check(restored.get("location") == "office" and World.walkable("office", restored.player), "The old office position resumes on the current office floor")
	check(
		restored.get("party") == legacy.party and restored.get("bag") == legacy.bag
		and restored.get("coins") == legacy.coins and restored.get("chapter") == legacy.chapter,
		"Adjusting the office position preserves the saved progress"
	)

func test_retired_partners(progress: Dictionary) -> void:
	var legacy := progress.duplicate(true)
	legacy.erase("rewind")
	legacy.version = 16
	var retained := Data.member("moss", 7)
	retained.xp = 5
	retained.stars = 2
	retained.rank = 1
	retained.hp = 16
	var first := {"id": "foam_loofah", "uid": "foam_loofah@2", "hp": 22, "level": 6, "wins": 3, "xp": 0, "stars": 1, "rank": 0, "awakened": true}
	var second := {"id": "reef_star", "uid": "reef_star", "hp": 26, "level": 6, "wins": 3, "xp": 0, "stars": 1, "rank": 0, "awakened": true}
	legacy.party = [first, retained, second]
	legacy.seen = ["foam_loofah", "moss", "reef_star"]
	legacy.lead = 0
	legacy.carried = ["foam_loofah@2", "moss", "reef_star"]
	legacy.meme_cleared = ["foam_loofah", "keycap_cat", "reef_star"]
	legacy.fusion_stock = {"foam_loofah": [1, 0], "moss": [2, 0], "reef_star": [0, 1]}
	legacy.qa_passed = true
	legacy.released = true
	legacy.rewind = Save.make_record("mirror", legacy)
	var path := directory.path_join("retired-partners.save")
	check(Save.write(path, legacy), "Saved V16 with both retired forms as companions")
	var migrated := Save.read(path)
	if not check(not migrated.is_empty(), "V16 with retired companions still opens"):
		return
	check(migrated.party == [retained] and migrated.lead == 0 and migrated.carried == ["moss"], "Retiring the lead promotes the remaining carried member and keeps its individual stats")
	check(migrated.fusion_stock == {"moss": [2, 0]} and migrated.meme_cleared == ["keycap_cat"] and migrated.qa_passed and migrated.released, "Retirement removes linked species records and preserves past milestones")
	check(migrated.rewind.progress.party == [retained] and migrated.rewind.progress.carried == ["moss"], "The same migration applies to the saved rewind point")
	migrated.version = Save.VERSION
	check(Save.write(path, migrated) and Save.read(path).party == [retained], "A migrated team with one member can be saved again")

	var lost := legacy.duplicate(true)
	lost.defeated = true
	for member: Dictionary in lost.party:
		member.hp = 0
	check(Save.write(path, lost), "Saved V16 defeat with a retired lead")
	var defeated := Save.read(path)
	check(not defeated.is_empty() and defeated.defeated and defeated.party[0].hp == 0 and defeated.rewind.progress.party == [retained], "A defeated save preserves the defeat and its playable rewind point")

	var empty := legacy.duplicate(true)
	empty.party = [first, second]
	empty.carried = ["foam_loofah@2", "reef_star"]
	empty.fusion_stock.erase("moss")
	empty.rewind = legacy.rewind
	check(Save.write(path, empty), "Saved a V16 party consisting only of retired companions")
	var fallback := Save.read(path)
	check(not fallback.is_empty() and fallback.party.size() == 1 and fallback.party[0].id == Data.ORIGINAL_SPECIES[0] and fallback.party[0].hp > 0 and fallback.carried == [Data.ORIGINAL_SPECIES[0]], "A starter keeps a fully retired party playable")

	legacy.version = Save.VERSION
	check(Save.write(path, legacy) and Save.read(path).is_empty(), "New saves still reject retired species")

func test_surveyed_plain(progress: Dictionary) -> void:
	var old := progress.duplicate(true)
	old.merge({"location":"plain", "room":"", "player":Vector2(231, 232), "chapter":World.Chapter.OASIS}, true)
	old.visited.append("plain")
	var path := directory.path_join("legacy-plain.save")
	check(Save.write(path, old), "Wrote a save on the previous surveyed prairie")
	var restored := Save.read(path)
	if check(not restored.is_empty(), "The relocated pasture trail still loads"):
		check(World.walkable("plain", restored.player) and restored.player.distance_to(old.player) < 96, "The party resumes on a nearby trail")
		check(restored.party == old.party and restored.expedition == old.expedition, "Trail migration preserves the party and quest state")

func run() -> void:
	DirAccess.make_dir_recursive_absolute(directory)
	node_added.connect(isolate)
	var original_path := Save.slot_path(0, directory)
	var second_path := Save.slot_path(1, directory)
	var recovery_path := Save.slot_path(2, directory)
	check(Save.slot_path(0) == "user://tideward-v1.save", "Slot one uses the original user save filename")

	var fixture := RPG.instantiate()
	fixture.save_path = original_path
	root.add_child(fixture)
	fixture.set_process(false)
	fixture.select_starter(0)
	fixture.room_id = Rooms.STORE
	fixture.player = Vector2(358, 279)
	check(fixture.checkpoint(), "Seeded an independent indoor save")
	var legacy := Save.read(original_path)
	if not check(not legacy.is_empty(), "The indoor fixture is readable"):
		fixture.free()
		finish()
		return
	fixture.free()
	test_legacy_office_position(legacy)
	test_surveyed_plain(legacy)
	test_retired_partners(legacy)
	legacy.version = 10
	legacy.erase("farm")
	legacy.coins = 71
	check(Save.write(original_path, legacy), "Created a pre-slot, version-ten save")
	var original_hash := FileAccess.get_sha256(original_path)
	var backup := legacy.duplicate(true)
	backup.coins = 46
	check(Save.write(recovery_path + ".bak", backup), "Created a recoverable backup")
	write_invalid(recovery_path)
	var backup_hash := FileAccess.get_sha256(recovery_path + ".bak")

	change_scene_to_file("res://scenes/main.tscn")
	await settle()
	await capture("title")
	key(KEY_C)
	key(KEY_ENTER)
	await settle()
	game = current_scene
	if not check(game.scene_file_path.ends_with("tideward.tscn") and game.state == game.State.SAVE_SLOTS, "The normal title shortcut opens local slots"):
		finish()
		return
	game.set_process(false)
	check(game.save_slots.size() == 3 and game.save_slots[0].status == Save.SlotStatus.READY and game.save_slots[1].status == Save.SlotStatus.EMPTY and game.save_slots[2].status == Save.SlotStatus.RECOVERABLE, "The selector distinguishes a legacy save, a free slot and a recoverable slot")
	await capture("slots")
	key(KEY_2)
	check(game.opening != null and not FileAccess.file_exists(second_path), "Opening an empty slot waits until the partner is selected")
	key(KEY_ESCAPE)
	check(game.state == game.State.SAVE_SLOTS and game.save_slot == -1 and not FileAccess.file_exists(second_path), "Backing out of a new game leaves the slot empty")
	await click_action("save_slot", 1)
	for _tap in game.OpeningScene.LINES.size() * 2:
		if game.opening == null:
			break
		key(KEY_E)
	key(KEY_3)
	check(game.state == game.State.EXPLORE and Save.read(second_path).get("party", [{}])[0].get("id") == "tide", "The first checkpoint writes to the chosen slot")
	check(FileAccess.get_sha256(original_path) == original_hash, "Starting slot two leaves slot one untouched")

	game.player += Vector2(8, 0)
	var position: Vector2 = game.player
	game.coins = 36
	key(KEY_ESCAPE)
	await click_action("save_progress")
	var saved := Save.read(second_path)
	check(game.state == game.State.PAUSE and saved.get("player") == position and saved.get("coins") == 36 and game.save_notice.contains("存档 2"), "Manual saving records the exact position and currency with confirmation")
	await capture("saved")
	game.save_path = second_path + "/unwritable"
	await click_action("save_progress")
	check(game.save_failed and game.save_notice.is_empty() and Save.read(second_path).get("coins") == 36, "Failed manual saving clears feedback and keeps the committed progress")
	game.save_path = second_path
	await click_action("save_slots")
	await settle()
	game = current_scene
	game.set_process(false)
	check(game.state == game.State.SAVE_SLOTS, "Saving and choosing a slot returns to a fresh selector")
	if graphical:
		await settle()
		game.pad.focused(game.view.buttons, game.view.focus_context())
		# Move focus back to the first row from whichever saved row is newest.
		for _step in game.preferred_save_slot:
			pad(JOY_BUTTON_DPAD_UP)
		pad(JOY_BUTTON_A)
	else:
		key(KEY_1)
	check(game.state == game.State.EXPLORE and game.save_slot == 0 and game.room_id == Rooms.STORE and game.coins == 71 and game.active_member().id == "moss", "Choosing the legacy slot restores its partner, coins and room")
	key(KEY_ESCAPE)
	await click_action("save_slots")
	await settle()
	game = current_scene
	game.set_process(false)
	key(KEY_3)
	check(game.state == game.State.EXPLORE and game.save_slot == 2 and game.coins == 46 and game.note.contains("备份"), "The recovery slot loads the backup and reports it")
	game.coins = 47
	key(KEY_F5)
	check(Save.read(recovery_path).get("coins") == 47 and FileAccess.get_sha256(recovery_path + ".bak") == backup_hash, "F5 rescues the main file while retaining the last readable backup")
	key(KEY_ESCAPE)
	await click_action("save_slots")
	await settle()
	game = current_scene
	game.set_process(false)
	write_invalid(recovery_path)
	write_invalid(recovery_path + ".bak")
	var damaged_hash := FileAccess.get_sha256(recovery_path)
	key(KEY_3)
	check(game.state == game.State.SAVE_SLOTS and game.save_slots[2].status == Save.SlotStatus.DAMAGED, "A stale row is rechecked and two broken files cannot be opened as a new game")
	check(FileAccess.get_sha256(recovery_path) == damaged_hash and Save.read(second_path).get("coins") == 36, "The damaged slot and other progress are both preserved")

	var blocked := directory.path_join("blocked.save")
	check(Save.write(blocked, legacy), "Created a fixture for a failed backup install")
	DirAccess.make_dir_absolute(blocked + ".bak")
	check(not Save.write(blocked, backup) and Save.read(blocked).get("coins") == 71, "Failed backup replacement preserves the primary checkpoint")
	check(Array(DirAccess.get_files_at(directory)).all(func(path: String) -> bool: return not path.ends_with(".tmp") and not path.ends_with(".tmp.bak")), "Failed writes clean up their temporary files")
	DirAccess.remove_absolute(blocked + ".bak")
	key(KEY_ESCAPE)
	await settle()
	check(current_scene.scene_file_path.ends_with("main.tscn"), "Leaving the selector returns to the title")
	finish()


func finish() -> void:
	for name in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(name))
	DirAccess.remove_absolute(directory)
	print("TIDEWARD SAVES: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
