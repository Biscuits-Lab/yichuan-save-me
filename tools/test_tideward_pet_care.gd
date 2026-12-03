extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const Save = preload("res://scripts/tideward_save.gd")
const Coop = preload("res://scripts/tideward_coop.gd")
const GameScene = preload("res://scenes/tideward.tscn")

var game: Node
var failures := 0
var save_path := "res://.tools/pet-care-%d.save" % OS.get_process_id()
var screenshots := ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok

func press(code: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = code
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func action(name: String, index: int = 0) -> void:
	await settle_book()
	if screenshots.is_empty():
		game.activate(name, index)
		await settle_book()
		return
	game.view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	for entry in game.view.buttons:
		if entry.action == name and entry.index == index and entry.state == game.state:
			var event := InputEventMouseButton.new()
			event.pressed = true
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = game.view.get_global_transform_with_canvas() * entry.rect.get_center()
			root.push_input(event)
			event.pressed = false
			root.push_input(event)
			await settle_book()
			return
	check(false, "Missing clickable control: " + name)

func screenshot(name: String) -> void:
	if screenshots.is_empty():
		return
	game.view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(screenshots.path_join(name + ".png")) == OK, "Preview writes: " + name)

func settle_book() -> void:
	while game.view.pet_panels.turn.playing():
		await process_frame

func settle_battle() -> void:
	for i in range(18):
		if game.timer <= 0.0:
			return
		game._process(game.timer + 0.001)
	check(false, "Battle settles")

func capture_pet(species: String, level: int) -> Dictionary:
	game.begin_battle(species, level)
	settle_battle()
	game.enemy.hp = 1
	if not check(game.recruit_blocker().is_empty() and game.catch_chance() == 100, "Eligible for guaranteed capture: " + species):
		return {}
	var count: int = game.party.size()
	press(KEY_3)
	settle_battle()
	if not check(game.party.size() == count + 1 and game.state == game.State.EXPLORE, "A successful capture creates a separate member"):
		return {}
	return game.party.back()

func run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--screenshots="):
			screenshots = arg.trim_prefix("--screenshots=")
	if not screenshots.is_empty():
		root.size = Vector2i(1280, 720)
		check(DirAccess.make_dir_recursive_absolute(screenshots) == OK, "Preview directory")
	game = GameScene.instantiate()
	game.save_path = save_path
	root.add_child(game)
	game.state = game.State.STARTER
	game.select_starter(2)
	var leader: Dictionary = game.active_member()
	leader.level = 6
	leader.hp = 27
	game.add_partner(Data.member("moss", 5))
	var first := capture_pet(Coop.HEN, 4)
	var second := capture_pet(Coop.HEN, 2)
	if first.is_empty() or second.is_empty():
		quit(1)
		return
	first.hp = 8
	second.hp = 14
	game.add_partner(Data.member("nailong", 3))
	game.bag.rank = 1
	var first_key := Data.member_key(first)
	var second_key := Data.member_key(second)
	check(first_key != second_key and Data.member_name(first) == "奶鸡" and Data.member_name(second) == "奶鸡", "Same displayed species name, distinct instance identities")
	check(first_key in game.carried and second_key not in game.carried and game.coop.hens == 2, "Both hens are owned, with independent roster placement")
	check(game.checkpoint(), "Two captures persist")
	verify_legacy_hens()
	await screenshot("field-hud")

	press(KEY_P)
	check(Data.member_key(game.selected_pet()) == Data.member_key(leader), "Opening the pet bag focuses the leader")
	await action("pet_select", game.member_index(second_key))
	check(Data.member_key(game.selected_pet()) == second_key, "Right-hand reserve tile selects its own details")
	await screenshot("pet-bag")
	await action("use_from_pet")
	await action("pet_item", game.PET_ITEMS.find("supply"))
	check(game.state == game.State.ITEM_USE and Data.member_key(game.item_target()) == second_key, "Pet-first item selection is pinned to the selected reserve")
	await screenshot("from-pet")
	await action("back")
	check(game.state == game.State.CARRY and second.hp == 14 and game.bag.supply == 3, "Cancel returns to the same pet without applying the item")

	await action("pack_items")
	await action("item_select", Data.GEAR_ITEMS.find("supply"))
	check(game.state == game.State.ITEM_USE and Data.member_key(game.item_target()) == Data.member_key(leader), "Item-first picker starts on the leader")
	await action("use_target", game.member_index(second_key))
	await screenshot("from-item")
	await action("confirm_item")
	check(game.state == game.State.BAG and second.hp == 28 and first.hp == 8 and game.bag.supply == 2, "Confirm only changes the targeted instance and spends one item")
	await action("pack_pets")
	await action("pet_select", game.member_index(first_key))
	await action("use_from_pet")
	await action("pet_item", game.PET_ITEMS.find("supply"))
	await action("confirm_item")
	check(game.state == game.State.CARRY and Data.member_key(game.selected_pet()) == first_key and first.hp == 24 and second.hp == 28, "Pet-first confirmation returns to the same instance, and updates only that pet")
	var saved := Save.read(save_path)
	check(not saved.is_empty() and saved.party[game.member_index(first_key)].hp == 24 and saved.party[game.member_index(second_key)].hp == 28, "Save reopens independent health data")
	await action("use_from_pet")
	await action("pet_item", game.PET_ITEMS.find("supply"))
	game.save_path = save_path + "/cannot-write"
	await action("confirm_item")
	check(game.state == game.State.ITEM_USE and first.hp == 24 and game.bag.supply == 1, "A failed checkpoint restores health and item stock")
	game.save_path = save_path
	check(game.checkpoint(), "Checkpoint recovers after restoring the save path")
	await action("back")
	press(KEY_ESCAPE)
	await settle_book()
	await screenshot("field-hud-after")
	var duplicate := capture_pet(leader.id, 3)
	check(not duplicate.is_empty() and Data.member_key(duplicate) != Data.member_key(leader), "Capturing an already-owned non-hen also creates a separate pet")
	for i in range(game.RESERVE_PAGE_SIZE):
		game.add_partner(Data.member("nailong", 3))
	press(KEY_P)
	await action("roster_page", 1)
	var last: int = game.party.size() - 1
	await action("pet_select", last)
	check(game.roster_page == 1 and Data.member_key(game.selected_pet()) == Data.member_key(game.party[last]), "Reserve paging exposes every owned instance")
	press(KEY_ESCAPE)
	await settle_book()
	verify_battle_targets(first, second)
	finish()

func verify_legacy_hens() -> void:
	var old := Save.read(save_path)
	if not check(not old.is_empty(), "Modern save can be read before migration check"):
		return
	old.version = 12
	old.party = old.party.filter(func(pet): return Data.member_key(pet) != Coop.HEN + "@2")
	var legacy_path := save_path + ".legacy"
	check(Save.write(legacy_path, old), "Fixture for a legacy coop with two captures")
	var migrated := Save.read(legacy_path)
	if check(not migrated.is_empty() and migrated.party.size() == old.party.size() + 1 and migrated.coop == old.coop, "Legacy extra hens appear as pets without changing coop deadlines"):
		var extra: Dictionary = migrated.party.back()
		check(extra.level == 3 and extra.hp == Data.max_hp(extra) and Data.member_key(extra) not in migrated.carried, "A legacy count-only hen becomes a healthy Lv.3 reserve")

func verify_battle_targets(first: Dictionary, second: Dictionary) -> void:
	var first_key := Data.member_key(first)
	var second_key := Data.member_key(second)
	game.carried.assign([Data.member_key(game.active_member()), first_key, second_key])
	game.lead = game.member_index(first_key)
	game.begin_battle("moss", 2)
	settle_battle()
	press(KEY_I)
	press(KEY_2)
	check(game.bag_in_battle and Data.member_key(game.item_target()) == first_key, "Battle picker targets the actual active instance")
	game.activate("use_target", game.member_index(second_key))
	check(Data.member_key(game.item_target()) == first_key, "Field target selection cannot change the battle target")
	game.activate("confirm_item")
	settle_battle()
	check(game.turn == 1 and game.boosts.get(first_key, 0) == Data.BOOST_HITS and game.boosts.get(second_key, 0) == 0, "Combat item costs a turn and buffs only the acting instance")
	check(game.tactics_for(first, true) != null and not is_same(game.tactics_for(first, true), game.tactics_for(second, true)), "Same-species partners have separate battle state")

func finish() -> void:
	for suffix in ["", ".bak", ".legacy", ".legacy.bak"]:
		if FileAccess.file_exists(save_path + suffix):
			DirAccess.remove_absolute(save_path + suffix)
	print("Pet care checks complete, failures: ", failures)
	quit(1 if failures else 0)
