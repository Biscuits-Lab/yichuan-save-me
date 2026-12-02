extends SceneTree
var checks := 0
var failures := 0
var capture_dir := ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func settle() -> void:
	for frame in 4:
		await process_frame

func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func entries(action: String) -> Array:
	return current_scene.view.overlay.menu_entries().filter(func(e: Dictionary) -> bool: return e.action == action)

func click_entry(action: String, mode := "", index := 0) -> void:
	for e in entries(action):
		if e.index == index and (mode.is_empty() or e.mode == mode):
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = e.rect.get_center()
			event.global_position = event.position
			event.pressed = true
			root.push_input(event)
			event.pressed = false
			root.push_input(event)
			return
	check(false, "Missing library action %s/%s/%d" % [action, mode, index])

func capture(label: String) -> void:
	if capture_dir.is_empty():
		return
	await settle()
	await RenderingServer.frame_post_draw
	var path := capture_dir.path_join(label + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "Saved " + path)

func open_library() -> void:
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	await settle()

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--capture" in args:
		capture_dir = args[args.find("--capture") + 1]
		DirAccess.make_dir_recursive_absolute(capture_dir)
	await open_library()
	var library = current_scene.view.overlay.library
	var session := root.get_node("LanSession")
	var mode_count := 4 if session.available() else 3
	check(current_scene.state == "title" and library.selected.is_empty(), "Library opens with no mode selected")
	check(entries("mode_cover").size() == mode_count and entries("mode_row").size() == mode_count, "Overview and navigation list show the available modes")
	check(entries("play_mode").is_empty() and entries("weapon").is_empty(), "Overview has no launch or dungeon settings")
	var motion := InputEventMouseMotion.new()
	motion.position = entries("mode_cover")[0].rect.get_center()
	root.push_input(motion)
	check(library.selected.is_empty(), "Hovering a cover leaves the overview open")
	await capture("overview")
	var supported: Array = session.supported_transports.duplicate()
	session.supported_transports.clear()
	key(KEY_L)
	check(library.selected.is_empty() and entries("mode_cover").size() == 3 and entries("mode_row").size() == 3, "Unavailable multiplayer is hidden from the library and shortcuts")
	session.supported_transports.assign(supported)
	click_entry("mode_cover", "tideward")
	check(current_scene.state == "title" and library.selected == "tideward" and entries("play_mode").size() == 1, "A cover selects the RPG without launching it")
	check(entries("mode_cover").is_empty() and entries("weapon").is_empty(), "Only RPG details are active")
	click_entry("guide")
	key(KEY_ESCAPE)
	check(current_scene.state == "title" and library.selected == "tideward", "Closing the guide restores the selected details")
	await capture("tideward")
	click_entry("play_mode", "tideward")
	await settle()
	check(current_scene.scene_file_path.ends_with("tideward.tscn") and current_scene.state == current_scene.State.SAVE_SLOTS, "RPG launch opens the save slots")

	await open_library()
	library = current_scene.view.overlay.library
	key(KEY_RIGHT)
	key(KEY_ENTER)
	check(current_scene.state == "title" and library.selected == "dungeon", "Keyboard navigation opens dungeon details before starting")
	check(entries("weapon").size() == 4 and entries("difficulty").size() == 3, "Only the dungeon offers its four starting weapons and three difficulties")
	click_entry("weapon", "dungeon", 2)
	click_entry("difficulty", "dungeon", 2)
	await capture("dungeon")
	click_entry("mode_row", "sandbox")
	check(library.selected == "sandbox" and entries("weapon").is_empty() and entries("difficulty").is_empty() and entries("play_mode")[0].mode == "sandbox", "Switching the sidebar replaces all dungeon controls")
	await capture("sandbox")
	click_entry("mode_row", "dungeon")
	check(current_scene.selected_weapon == 2 and current_scene.difficulty == 2, "Browsing other modes keeps dungeon settings")
	click_entry("play_mode", "dungeon")
	check(current_scene.state == "dialogue" and current_scene.weapons[0].id == "wand", "Dungeon launch uses the chosen equipment")

	await open_library()
	library = current_scene.view.overlay.library
	key(KEY_B)
	check(library.selected == "sandbox" and current_scene.state == "title", "B selects sandbox details")
	key(KEY_ESCAPE)
	check(library.selected.is_empty() and entries("play_mode").is_empty(), "Back closes the detail and removes the launch action")
	key(KEY_ENTER)
	check(library.selected == "sandbox", "Back restores focus to the previously selected cover")
	key(KEY_ENTER)
	await settle()
	check(current_scene.scene_file_path.ends_with("sandbox.tscn") and current_scene.state == "menu", "Confirming sandbox launch opens its own menu")
	var sandbox: Node = current_scene
	sandbox.save_path = "res://.tools/mode-transition-test.save"
	sandbox.start_world(20261113)
	check(sandbox.state == "playing" and not sandbox.inventory.is_empty(), "Sandbox menu can start a world")
	sandbox.leave_mode()
	await settle()
	check(current_scene.scene_file_path.ends_with("main.tscn") and current_scene.view.overlay.library.selected.is_empty() and auto_accept_quit, "Saving and leaving restores the library overview and window close policy")

	if session.available():
		key(KEY_L)
		check(current_scene.state == "title" and entries("play_mode")[0].mode == "lan" and entries("weapon").is_empty(), "L selects only the P2P demo details")
		await capture("blast")
		key(KEY_ENTER)
		await settle()
		check(current_scene.scene_file_path == session.LOBBY_SCENE, "Confirming the P2P demo opens the multiplayer lobby")
	for suffix in ["", ".bak", ".tmp"]:
		var path: String = "res://.tools/mode-transition-test.save" + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("MODE LIBRARY: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
