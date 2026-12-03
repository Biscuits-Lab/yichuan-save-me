extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const Farm = preload("res://scripts/tideward_farm.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Save = preload("res://scripts/tideward_save.gd")
const World = preload("res://scripts/tideward_world.gd")

var game: Node
var save_path := "res://.tools/tideward-farm-%d.save" % Time.get_ticks_usec()
var checks := 0
var failures := 0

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

func enter_site(id: String) -> void:
	var site: Dictionary = game.field_points()[id]
	game.player = site.pos + Vector2(0, 11) if site.get("actor", false) else site.pos
	game.reset_trail()
	press(KEY_E)

func walk_to(point: Vector2) -> bool:
	for _step in range(140):
		var offset: Vector2 = point - game.player
		var distance := offset.length()
		if distance < 0.1:
			return true
		var before: Vector2 = game.player
		game.walk(offset / distance, minf(distance, 4.0) / game.WALK_SPEED)
		if game.player.is_equal_approx(before) or game.state != game.State.EXPLORE:
			break
	return check(false, "Can walk from %s to %s in the farm" % [game.player, point])

func approach_plot(slot: int) -> bool:
	var bed := World.farm_bed(slot)
	if game.player.y < 366.0:
		for point in [Vector2(320, 320), Vector2(320, 353), Vector2(307, 381.5)]:
			if not walk_to(point):
				return false
	if not walk_to(bed.get_center()):
		return false
	return check(game.interaction() == "farm_plot_%d" % slot, "The correct plot takes focus after walking to it")

func test_plot_paths() -> void:
	var layout := World.layout("village")
	for slot in range(Farm.PLOTS.size()):
		var start := World.farm_bed(slot).get_center()
		for other in range(slot + 1, Farm.PLOTS.size()):
			var destination := World.farm_bed(other).get_center()
			check(layout.segment_clear(start, destination), "Plots %d and %d have a direct walking path" % [slot + 1, other + 1])

func test_plot_camera() -> void:
	if not approach_plot(3):
		return
	check(not game.farm_plot_prompt(3).enabled, "The right-hand plot still requires the pump repair")
	game.view.queue_redraw()
	await process_frame
	await process_frame
	var previous: Vector2 = game.view.field_camera.position
	var start: Vector2 = game.player
	var destination := World.farm_bed(2).get_center()
	var steps := ceili(start.distance_to(destination) / 4.0)
	var largest_shift := 0.0
	for step in range(1, steps + 1):
		if not walk_to(start.lerp(destination, float(step) / steps)):
			return
		game.view.queue_redraw()
		await process_frame
		await process_frame
		var current: Vector2 = game.view.field_camera.position
		largest_shift = maxf(largest_shift, current.distance_to(previous))
		previous = current
	check(largest_shift <= 4.01, "Walking across the middle farm row does not snap the camera (largest shift: %.2f)" % largest_shift)
	check(game.interaction() == "farm_plot_2" and game.farm_plot_prompt(2).enabled,
		"The left-hand plot takes focus and can be cleared")

func click_plot(slot: int) -> void:
	if DisplayServer.get_name() == "headless":
		press(KEY_E)
		return
	game.view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	for entry: Dictionary in game.view.buttons:
		if entry.action == "farm_plot" and entry.index == slot and not entry.primary:
			var event := InputEventMouseButton.new()
			event.pressed = true
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = game.view.get_global_transform_with_canvas() * entry.rect.get_center()
			event.global_position = event.position
			root.push_input(event)
			return
	check(false, "The nearby soil has a direct click target")

func settle_door() -> void:
	for _phase in range(2):
		if game.timer > 0:
			game._process(game.timer + 0.001)

func make_game() -> void:
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = save_path
	root.add_child(game)
	game.set_process(false)

func snap(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var path := "res://output/previews/tideward-%s.png" % name
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
	game.view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(path) == OK, "Preview writes to " + path)

func run() -> void:
	test_plot_paths()
	make_game()
	game.select_starter(0)
	await test_loop()
	for suffix: String in ["", ".bak", ".legacy", ".tmp"]:
		var path := save_path + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("TIDEWARD FARM: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)

func test_loop() -> void:
	check(World.walkable("village", game.field_points().farm.pos), "The village farm is accessible on the normal map")
	enter_site("farm")
	check(game.state == game.State.EXPLORE and game.farm == Farm.fresh(), "Farm is closed before the briefing")
	enter_site("steward")
	check(game.chapter == Farm.START_CHAPTER, "The actual briefing unlocks farming")
	press(KEY_E)
	press(KEY_E)
	check(not game.dialogue.active, "The player finishes the briefing before heading to the seed bag")
	enter_site("farm")
	if not check(game.state == game.State.EXPLORE and game.farm.plots[0].open and game.farm.seeds[0] == Farm.START_SEEDS, "Picking up the seed bag claims one cleared plot and three free seeds on the map"):
		return
	var wallet: int = game.coins
	game.activate("farm_plot", 0)
	check(game.farm.plots[0].crop == -1 and game.interaction() != "farm", "The gift can only be claimed once and distant plots cannot be worked")
	if not approach_plot(0):
		return
	press(KEY_Q)
	check(game.farm_seed == 0, "Locked seed selection cannot bypass its story requirement")
	press(KEY_E)
	var planted: Dictionary = game.farm.plots[0]
	var deadline: int = planted.ready_at
	check(game.state == game.State.EXPLORE and planted.crop == 0 and deadline >= Farm.now() + Farm.CROPS[0].seconds - 1 and game.farm.seeds[0] == Farm.START_SEEDS - 1, "Sowing consumes one seed and starts a fixed growth interval without leaving the map")
	press(KEY_E)
	check(planted.ready_at == deadline and game.farm.harvest[0] == 0 and game.farm.seeds[0] == Farm.START_SEEDS - 1 and not game.farm_plot_prompt(0).enabled, "A growing plot only displays its local countdown")
	if not approach_plot(1):
		return
	game.save_path = save_path + "/unwritable.save"
	press(KEY_E)
	check(game.save_failed and game.coins == wallet and not game.farm.plots[1].open, "Failed saves restore plot status and copper")
	game.save_path = save_path
	press(KEY_E)
	check(game.coins == wallet - Farm.PLOTS[1].price and game.farm.plots[1].open, "Opening the second plot charges its listed price")
	for slot in range(2, Farm.PLOTS.size()):
		if not approach_plot(slot):
			return
		press(KEY_E)
		check(not game.farm.plots[slot].open and not game.farm_plot_prompt(slot).enabled, "Later terraces are reachable and stay locked until their story requirements")
	var farm_chapter: int = game.chapter
	var remaining_coins: int = game.coins
	game.chapter = World.Chapter.OASIS
	game.coins = maxi(remaining_coins, Farm.PLOTS[2].price)
	await test_plot_camera()
	game.chapter = farm_chapter
	game.coins = remaining_coins
	game.farm.plots[0].ready_at = Farm.now() - 1
	check(game.checkpoint(), "Farm progress checkpoints in exploration")
	game.free()
	make_game()
	if not approach_plot(0):
		return
	if not check(game.state == game.State.EXPLORE and game.farm.seeds[0] == Farm.START_SEEDS - 1 and Farm.plot_state(game.farm, 0, game.chapter, Farm.now()) == Farm.PlotState.RIPE, "Coming back preserves elapsed growth, cleared plots and the one-time grant"):
		return
	await snap("farm-ripe")
	await click_plot(0)
	check(game.state == game.State.EXPLORE and game.farm.harvest[0] == 1 and game.farm.plots[0].crop == -1, "Harvest places the crop in storage and frees the plot without opening a page")
	if not open_trade():
		return
	wallet = game.coins
	game.activate("farm_sell", 0)
	check(game.state == game.State.TRADE_CONFIRM and game.farm.harvest[0] == 1 and game.coins == wallet, "Selecting a sale keeps the harvest and balance intact")
	game.activate("confirm_trade")
	check(game.farm.harvest[0] == 0 and game.coins == wallet + Farm.CROPS[0].sale_price, "Selling one crop increases the shared coin balance")
	game.activate("farm_buy", 0)
	game.activate("confirm_trade")
	check(game.farm.seeds[0] == Farm.START_SEEDS and game.coins == wallet + Farm.CROPS[0].sale_price - Farm.CROPS[0].seed_price, "A seed can be bought from the sale proceeds")
	game.activate("farm_buy", 1)
	check(game.state == game.State.FARM_TRADE and game.farm.seeds[1] == 0, "Locked seeds cannot be bought early")
	game.chapter = World.Chapter.OASIS
	game.coins = 80
	game.activate("farm_buy", 1)
	game.activate("confirm_trade")
	check(game.farm.seeds[1] == 1 and game.coins == 80 - Farm.CROPS[1].seed_price, "The forest milestone unlocks berry seeds")
	press(KEY_ESCAPE)
	check(game.state == game.State.SHOP, "Returning from trade preserves the shop counter")
	press(KEY_ESCAPE)
	press(KEY_ESCAPE)
	game.change_room("")
	settle_door()
	game.player = World.VILLAGE_SPAWN
	game.reset_trail()
	if not approach_plot(2):
		return
	press(KEY_E)
	check(game.farm_plot_prompt(2).switch_seed, "The seed switch is offered at an empty bed when two types are in stock")
	press(KEY_Q)
	press(KEY_E)
	check(game.farm.plots[2].crop == 1 and game.farm.seeds[1] == 0, "A story-unlocked plot can sow the new variety")
	game.farm.plots[2].ready_at = Farm.now() - 1
	press(KEY_E)
	check(game.farm.harvest[1] == Farm.CROPS[1].yield, "Advanced plants yield multiple crops")
	if not open_trade():
		return
	await snap("farm-trade")
	wallet = game.coins
	game.save_path = save_path + "/unwritable.save"
	game.activate("farm_sell_all", 1)
	game.activate("confirm_trade")
	check(game.save_failed and game.farm.harvest[1] == Farm.CROPS[1].yield and game.coins == wallet, "A failed sale saves neither the crop debit nor its payout")
	game.save_path = save_path
	game.activate("farm_sell_all", 1)
	game.activate("confirm_trade")
	check(game.farm.harvest[1] == 0 and game.coins == wallet + Farm.CROPS[1].yield * Farm.CROPS[1].sale_price, "Batch sale uses the listed unit price and consumes exact quantity")
	game.coins = Data.MAX_COINS - 12
	game.farm.harvest[0] = 3
	game.activate("farm_sell_all", 0)
	game.activate("confirm_trade")
	check(game.farm.harvest[0] == 2 and game.coins == Data.MAX_COINS - 4, "A nearly full coin bag buys only crops the shop can pay for")
	var saved := Save.read(save_path)
	if not check(saved.get("coins") == game.coins and saved.get("farm") == game.farm, "Planting and trade persist together with the shared economy"):
		return
	saved.version = 10
	saved.erase("farm")
	check(Save.write(save_path + ".legacy", saved) and Save.read(save_path + ".legacy").get("farm") == Farm.fresh(), "Version ten saves preserve progress and initialize unclaimed fields")

func open_trade() -> bool:
	game.change_room(Rooms.STORE)
	settle_door()
	enter_site("merchant")
	game._process(0.95)
	press(KEY_T)
	game.activate("open_farm_trade")
	return check(game.state == game.State.FARM_TRADE, "A normal shop visit opens the farm trade counter")
