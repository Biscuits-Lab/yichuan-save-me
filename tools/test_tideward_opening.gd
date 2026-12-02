extends SceneTree

const Save = preload("res://scripts/tideward_save.gd")
const World = preload("res://scripts/tideward_world.gd")
const Data = preload("res://scripts/tideward_data.gd")
const Opening = preload("res://scripts/tideward_opening.gd")
var game: Node
var failures := 0
var results := 0
var proof := ""
var capture := false

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, name: String) -> bool:
	results += 1
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		failures += 1
	return ok

func settle(frames: int = 4) -> void:
	for i in frames:
		await process_frame

func key(code: Key, echo: bool = false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	ev.echo = echo
	root.push_input(ev)
	ev = ev.duplicate()
	ev.pressed = false
	ev.echo = false
	root.push_input(ev)

func hit(action: String) -> Dictionary:
	for b in game.view.buttons:
		if b.action == action:
			return b
	return {}

func click(action: String) -> void:
	var b := hit(action)
	if not check(not b.is_empty(), "Real button " + action):
		return
	var position: Vector2 = game.view.get_global_transform_with_canvas() * b.rect.get_center()
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = root.get_final_transform() * position
	ev.global_position = ev.position
	ev.pressed = true
	root.push_input(ev, false)
	ev = ev.duplicate()
	ev.pressed = false
	root.push_input(ev, false)

func screenshot(file: String) -> void:
	if not capture:
		return
	await settle()
	await RenderingServer.frame_post_draw
	var picture := root.get_texture().get_image()
	check(picture.save_png(proof.path_join(file + ".png")) == OK, "Saved " + file)

func walk_to_steward() -> bool:
	var ev := InputEventKey.new()
	ev.keycode = KEY_W
	ev.physical_keycode = KEY_W
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	for i in 115:
		if game.interaction() == "steward":
			break
		await physics_frame
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	return check(game.interaction() == "steward", "Walked from the village spawn to Raya on the normal field")

func play_new_order() -> void:
	var path := Save.slot_path(0)
	if not check(not FileAccess.file_exists(path), "Starting in a private empty slot"):
		return
	key(KEY_1)
	await settle()
	if not check(game.state == game.State.OPENING and game.opening.page == 0, "Empty slot opened the story at the first line"):
		return
	if capture:
		check(hit("starter").is_empty() and not hit("opening_next").is_empty(), "Only story controls present")
	key(KEY_2)
	key(KEY_F5)
	check(game.party.is_empty() and not FileAccess.file_exists(path), "Number key and save cannot create a partner in the opening")
	key(KEY_ESCAPE)
	check(game.state == game.State.SAVE_SLOTS and game.opening == null and not FileAccess.file_exists(path), "Cancelled story leaves slot empty")
	key(KEY_1)
	await settle()
	for i in Opening.LINES.size():
		if not check(game.opening != null and game.opening.page == i, "Story in order, line %d" % (i + 1)):
			return
		if game.opening.visible_count(game.clock) < str(Opening.LINES[i].line).length():
			key(KEY_SPACE)
		check(game.opening.page == i and game.opening.visible_count(game.clock) == str(Opening.LINES[i].line).length(), "First confirm reveals the current line")
		key(KEY_E, true)
		check(game.opening.page == i, "Held key did not advance")
		if i in [0, 1, Opening.LINES.size() - 1]:
			await screenshot("story-%02d" % (i + 1))
		if capture and i == Opening.LINES.size() - 1:
			click("opening_next")
		elif capture and i == 1:
			key(KEY_ENTER)
		else:
			key(KEY_E)
		await settle()
	check(game.opening == null and game.state == game.State.STARTER and game.party.is_empty() and not FileAccess.file_exists(path), "Final story input only opened the partner picker")
	if capture:
		var ids: Array = game.view.buttons.filter(func(b): return b.action == "starter")
		check(ids.size() == 3, "Exactly three partner cards after the story")
	await screenshot("starter")
	key(KEY_2)
	await settle()
	if not check(game.state == game.State.EXPLORE and game.party.size() == 1 and game.active_member().get("id") == "ember", "A separate choice created the selected starter"):
		return
	var before := Save.read(path)
	if not check(not before.is_empty() and before.chapter == World.Chapter.BRIEFING and before.location == "village" and before.bag == Data.STARTING_BAG, "Initial save in village before mission and grant"):
		return
	await screenshot("village")
	if capture:
		var original_hash := FileAccess.get_sha256(path)
		key(KEY_ESCAPE)
		await settle()
		click("restart")
		await settle()
		click("confirm_restart")
		await settle()
		check(game.opening != null and game.opening.page == 0, "An expressly restarted adventure also shows the opening")
		key(KEY_ESCAPE)
		check(game.state == game.State.PAUSE and FileAccess.get_sha256(path) == original_hash, "Cancelling restart preserves previous slot and returns to pause")
		key(KEY_ESCAPE)
		await settle()
	if not await walk_to_steward():
		return
	key(KEY_E)
	await settle()
	var grant := Save.read(path)
	check(game.chapter == World.Chapter.FOREST and grant.chapter == World.Chapter.FOREST and int(grant.bag.level) == int(before.bag.level) + 1 and int(grant.bag.boost) == int(before.bag.boost) + 1, "Raya interaction granted the two intended items and changed chapter")
	for _tap in 4:
		if not game.dialogue.presenting():
			break
		key(KEY_E)
	key(KEY_E)
	check(game.dialogue.presenting(), "Spoke to Raya again on the field")
	for _tap in 4:
		if not game.dialogue.presenting():
			break
		key(KEY_E)
	key(KEY_F5)
	check(Save.read(path).bag == grant.bag, "Repeat talk did not grant twice")
	await screenshot("accepted")

func run() -> void:
	proof = OS.get_environment("TIDEWARD_OPENING_PROOF")
	if proof.is_empty() or OS.get_environment("TIDEWARD_OPENING_QA") != "1":
		push_error("Use a private test profile and output directory")
		quit(2)
		return
	DirAccess.make_dir_recursive_absolute(proof)
	capture = DisplayServer.get_name() != "headless"
	change_scene_to_file("res://scenes/main.tscn")
	await settle(12)
	if not check(current_scene != null and current_scene.state == "title", "Normal main menu initialized"):
		quit(1)
		return
	await screenshot("title")
	key(KEY_C)
	key(KEY_ENTER)
	await settle(14)
	game = current_scene
	if not check(game.scene_file_path.ends_with("tideward.tscn") and game.state == game.State.SAVE_SLOTS, "Tideward library details opened the save slots"):
		quit(1)
		return
	if "--opening-resume" in OS.get_cmdline_user_args():
		var before := Save.read(Save.slot_path(0))
		key(KEY_1)
		await settle()
		check(not before.is_empty() and game.state == game.State.EXPLORE and game.opening == null and game.party.size() == 1 and game.active_member().id == "ember" and game.chapter == World.Chapter.FOREST and game.bag == before.bag and game.player == before.player, "Fresh process resumed saved progress without reopening the introduction")
		await screenshot("resume")
	else:
		await play_new_order()
	game = null
	change_scene_to_file("res://scenes/main.tscn")
	await settle(6)
	print("OPENING CHECKS ", results, ", FAILED ", failures)
	quit(1 if failures else 0)
