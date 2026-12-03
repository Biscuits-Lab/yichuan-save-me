extends SceneTree

const Data = preload("res://scripts/tideward_data.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")
const Knockout = preload("res://scripts/tideward_knockout.gd")
const GameScene = preload("res://scenes/tideward.tscn")

var checks := 0
var failures := 0
var game: Node
var save_path := "user://knockout-%d.save" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

class FallPreview extends Node2D:
	var atlas := ImageTexture.new()
	var last_id := ""
	var last_evolved := false
	var rendered := false

	func creature_atlas(id: String, evolved: bool) -> Texture2D:
		last_id = id
		last_evolved = evolved
		return atlas

	func sprite(texture: Texture2D, frame: int, _foot: Vector2, _scale: float, _mirror: bool, _tint: Color, rotation: float) -> void:
		rendered = texture == atlas and frame == 0 and absf(rotation) > 1.0

func test_fallback(id: String, evolved: bool) -> void:
	var target := FallPreview.new()
	Knockout.draw(target, {"id": id, "awakened": evolved}, Knockout.FRAMES - 1, Vector2.ZERO, 1, 1.0)
	check(target.rendered and target.last_id == id and target.last_evolved == evolved, id + " falls using the current form")
	target.free()

func test_atlases() -> void:
	var roster: Array = Data.SPECIES.duplicate()
	for id in Monsters.ROSTER:
		if id not in roster:
			roster.append(id)
	var indexes: Dictionary = Knockout.INDEX.data
	var used := {}
	check(indexes.keys().all(func(id: String) -> bool: return id in roster), "Every dedicated knockout clip belongs to the battle roster")
	check(indexes.has("moss") and indexes.has("overheat_kiln"), "Existing dedicated knockout clips remain available")
	var base := Knockout.BASE.get_image()
	var awakened := Knockout.AWAKENED.get_image()
	var forms := 0
	var cells := 0
	for id: String in roster:
		if not indexes.has(id):
			test_fallback(id, false)
			if not Data.Evolution.form(id).is_empty():
				test_fallback(id, true)
			continue
		var slot := int(indexes[id])
		check(not used.has(slot), id + " has an independent atlas slot")
		used[slot] = true
		var base_rest := 0
		for evolved: bool in [false, true]:
			if evolved and Data.Evolution.form(id).is_empty():
				continue
			var image := awakened if evolved else base
			var poses := {}
			for pose in Knockout.FRAMES:
				var index := slot * Knockout.FRAMES + pose
				@warning_ignore("integer_division")
				var position := Vector2i(index % Knockout.COLUMNS, index / Knockout.COLUMNS) * Vector2i(Knockout.CELL)
				var cell := image.get_region(Rect2i(position, Vector2i(Knockout.CELL)))
				var bounds := cell.get_used_rect()
				var digest := hash(cell.get_data())
				check(bounds.size.x > 12 and bounds.size.y > 11 and cell.get_pixel(0, 0).a == 0.0, id + " has a visible transparent pose " + str(pose))
				check(not poses.has(digest), id + " has seven distinct poses per form")
				poses[digest] = true
				if pose == Knockout.FRAMES - 1:
					if evolved:
						check(digest != base_rest, id + " retains its own awakened resting pose")
					else:
						base_rest = digest
				cells += 1
			forms += 1
		check(Knockout.pose_at(id, 20, false) == Knockout.FRAMES - 1, id + " holds its final pose")
		check(Knockout.pose_at(id, 0, true) == 0 and Knockout.pose_at(id, 0.30, true) == Knockout.FRAMES - 1, id + " supports reduced motion")
	print("KO ART: %d species, %d forms, %d cells" % [roster.size(), forms, cells])

func advance_stage() -> void:
	game._process(game.timer + 0.001)

func settle() -> void:
	for _i in 20:
		if game.timer <= 0.0:
			return
		advance_stage()
	check(false, "The battle transition must finish")

func start_fight(id: String) -> void:
	game.dialogue.clear()
	game.begin_battle(id, 4)
	settle()
	check(game.can_act() and game.knockout_started < 0.0, "Every encounter starts with a fresh animation")

func test_opponent() -> void:
	start_fight("overheat_kiln")
	game.enemy.hp = 1
	var balance: int = game.coins
	var balls: int = game.bag.ball
	game.handle_key(KEY_1)
	advance_stage()
	check(game.enemy.hp == 0 and game.hit_side == 1 and game.knockout_started == game.clock, "The lethal hit starts the defeated opponent's animation with the damage number")
	game.handle_key(KEY_3)
	game.handle_key(KEY_6)
	game.handle_key(KEY_I)
	check(game.bag.ball == balls and game.coins == balance and not game.can_act(), "Actions and rewards wait for the fall")
	advance_stage()
	check(game.state == game.State.BATTLE and game.enemy.id == "overheat_kiln" and game.coins == balance, "The boss stays in the arena through its landing")
	game._process(game.timer - 0.02)
	check(Knockout.pose_at(game.enemy.id, game.clock - game.knockout_started, false) == 6 and game.coins == balance, "The resting frame is visible before first-clear rewards")
	advance_stage()
	var reward_balance: int = game.coins
	check(reward_balance > balance and game.enemy.hp == 0 and not game.can_act(), "The reward is applied with the defeated fighter still down")
	settle()
	check(game.coins == reward_balance and game.state == game.State.EXPLORE, "The post-battle transition preserves a single reward")

func test_party() -> void:
	var first: Dictionary = game.party[0]
	first.awakened = true
	game.add_partner(Data.member("shiba", 5))
	first.hp = 1
	start_fight("niulai")
	game.play_attack(false, 0)
	advance_stage()
	check(game.hit_side == 0 and first.hp == 0 and game.lead == 0, "The awakened ally takes the fatal hit in its own slot")
	advance_stage()
	game._process(game.timer - 0.02)
	check(game.lead == 0 and not game.can_act() and game.active_member().awakened, "A reserve waits for the awakened ally's resting frame")
	advance_stage()
	check(game.active_member().id == "shiba" and not game.can_act(), "The live reserve enters after the downed pose")
	settle()
	game.active_member().hp = 1
	game.play_attack(false, 0)
	advance_stage()
	advance_stage()
	advance_stage()
	check(game.active_member().hp == 0 and game.room_id.is_empty(), "The last partner stays down through the loss message")
	advance_stage()
	check(game.state == game.State.BATTLE_CLOSING and game.active_member().hp == 0, "The return transition closes over the fallen party")
	settle()
	check(game.state == game.State.DEFEAT and game.active_member().hp == 0, "The fallen party waits for the player's decision")
	game.activate("defeat_rescue")
	settle()
	check(game.state == game.State.EXPLORE and game.active_member().hp > 0 and game.knockout_started < 0, "Recovery restores the party at the destination")

func test_nonlethal() -> void:
	start_fight("moss")
	game.handle_key(KEY_1)
	advance_stage()
	check(game.enemy.hp > 0 and game.knockout_started < 0, "A nonlethal hit keeps the ordinary hurt animation")
	settle()
	game.enemy.hp = 1
	game.handle_key(KEY_3)
	advance_stage()
	check(game.enemy.hp > 0 and game.knockout_started < 0, "A successful capture preserves the living pose")
	settle()
	start_fight("moss")
	game.handle_key(KEY_6)
	check(game.knockout_started < 0, "Retreat leaves both combatants standing")
	settle()

func run() -> void:
	test_atlases()
	game = GameScene.instantiate()
	game.save_path = save_path
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	game.select_starter(0)
	game.location = "forest"
	game.reset_trail()
	test_opponent()
	test_party()
	test_nonlethal()
	game.free()
	for suffix in ["", ".bak", ".tmp"]:
		DirAccess.remove_absolute(save_path + suffix)
	print("TIDEWARD KNOCKOUT: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
