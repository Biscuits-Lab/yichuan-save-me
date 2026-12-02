extends SceneTree
const Data = preload("res://scripts/sandbox_data.gd")
var game: Node
var checks := 0
var failures := 0
var captures := ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func settle() -> void:
	game.ui.queue_redraw()
	game.view.queue_redraw()
	game.sky.queue_redraw()
	for i in 4:
		await process_frame

func entry(action: String, index := -999, item := "") -> Dictionary:
	for e in game.ui.menu_entries():
		if e.action == action and (index == -999 or e.index == index) and (item.is_empty() or e.get("item", "") == item):
			return e
	return {}

func click(action: String, index := -999, item := "") -> void:
	var target := entry(action, index, item)
	check(not target.is_empty(), "Visible action " + action)
	if not target.is_empty():
		var event := InputEventMouseButton.new()
		event.position = target.rect.get_center()
		event.global_position = event.position
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = true
		root.push_input(event)
		event.pressed = false
		root.push_input(event)
	await settle()

func key(code: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = code
	e.pressed = true
	root.push_input(e)
	e.pressed = false
	root.push_input(e)
	await settle()

func snap(name: String) -> void:
	if captures.is_empty():
		return
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(captures.path_join(name + ".png")) == OK, "Saved " + name)

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--capture" in args:
		captures = args[args.find("--capture") + 1]
		DirAccess.make_dir_recursive_absolute(captures)
	game = load("res://scenes/sandbox.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("yichuan-ui-%d.save" % OS.get_process_id())
	root.add_child(game)
	game.set_process(false)
	game.set_physics_process(false)
	game.start_world(20261113)
	game.grounded = true
	game.message_time = 0
	game.inventory.wood = 16
	game.inventory.boots = 1
	game.camera.force_update_scroll()
	await settle()
	var ui = game.ui
	check(ui.interface.frames.size() == 4 and game.art.texture("ui-actions").get_size() == Vector2(256, 128), "The exported HUD has four nine-slice skins and eight action glyphs")
	check(not ui.blocks_world(Vector2(185, 325)) and not ui.blocks_world(Vector2(640, 664)), "The previous tall sidebar and bottom belt now allow world interaction")
	await click("slot", 3)
	check(game.selected == 3 and not game.left_held, "Clicking a tool selects it without mining")
	await click("minimap_toggle")
	check(not ui.interface.map_open and not ui.blocks_world(Vector2(1120, 195)), "Folding the map also releases the covered world area")
	await click("minimap_toggle")
	await click("map_full")
	check(game.state == "map", "The minimap opens the full explored map")
	await key(KEY_M)
	await click("tracking_toggle")
	check(not entry("house_check").is_empty(), "Expanded objectives expose house inspection")
	await click("tracking_toggle")
	check(entry("house_check").is_empty(), "Collapsed objectives leave no hidden button")
	await key(KEY_1)
	await snap("hud")
	await click("inventory")
	check(game.state == "inventory" and entry("inspect_item", -999, "mithril_ore").is_empty(), "The initial bag only lists carried items")
	await click("inspect_item", -999, "boots")
	await click("use_bag_item")
	check(game.adventure.accessories.has("boots"), "The inspected accessory can be worn")
	await click("use_bag_item")
	check(not game.adventure.accessories.has("boots"), "The equipment slot can be emptied")
	await click("bag_filter", 1)
	await click("bag_page", 1)
	check(game.adventure.inventory_page == 1 and not entry("bag_page", -1).is_empty(), "All items can be paged")
	await click("bag_filter", 0)
	var bench := -1
	for i in Data.RECIPES.size():
		if Data.RECIPES[i].id == "bench":
			bench = i
			break
	await click("recipe_select", bench)
	await snap("crafting")
	await click("craft", bench)
	check(game.count_item("bench") == 1 and game.count_item("wood") == 8, "The selected recipe crafts exactly once")
	await key(KEY_2)
	check(game.recipe_category == 1 and game.adventure.recipe_page == 0, "Keyboard category changes select a visible recipe")
	check(entry("craft").is_empty(), "A recipe missing its materials or station cannot be submitted")
	await key(KEY_RIGHT)
	check(ui.interface.keyboard_focus, "Arrow navigation has a visible keyboard focus")
	var close := entry("resume")
	game.pad.focus_context = game.state
	game.pad.focus_rect = close.rect
	await key(KEY_ENTER)
	check(game.state == "playing" and not ui.interface.keyboard_focus, "Enter activates the focused action and returns to the world")
	await key(KEY_T)
	await click("journal_tab", 1)
	await snap("bestiary")
	await key(KEY_ESCAPE)
	var save: String = game.save_path
	game.queue_free()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(save + suffix):
			DirAccess.remove_absolute(save + suffix)
	print("WILDERNESS UI: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
