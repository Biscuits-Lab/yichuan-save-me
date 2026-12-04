extends Node2D

const Data = preload("res://scripts/tideward_data.gd")
const CatalogOrder = preload("res://scripts/tideward_catalog_order.gd")
const View = preload("res://scripts/tideward_view.gd")
const Gamepad = preload("res://scripts/gamepad.gd")
const TouchControls = preload("res://scripts/tideward_touch_controls.gd")
const Audio = preload("res://scripts/audio.gd")
const Save = preload("res://scripts/tideward_save.gd")
const Recovery = preload("res://scripts/tideward_recovery.gd")
const OpeningScene = preload("res://scripts/tideward_opening.gd")
const World = preload("res://scripts/tideward_world.gd")
const AtlasGraph = preload("res://scripts/tideward_atlas_graph.gd")
const MapLayout = preload("res://scripts/tideward_map_layout.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")
const Combat = preload("res://scripts/tideward_combat.gd")
const Capture = preload("res://scripts/tideward_capture.gd")
const Supplies = preload("res://scripts/tideward_supplies.gd")
const Chronicle = preload("res://scripts/tideward_chronicle.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const Encounters = preload("res://scripts/tideward_encounters.gd")
const Wildlife = preload("res://scripts/tideward_wildlife.gd")
const Coop = preload("res://scripts/tideward_coop.gd")
const Farm = preload("res://scripts/tideward_farm.gd")
const Dialogue = preload("res://scripts/tideward_dialogue.gd")
const VillageMotion = preload("res://scripts/tideward_village_motion.gd")
const RecruitReveal = preload("res://scripts/tideward_recruit_reveal.gd")
const ShopCounter = preload("res://scripts/tideward_shop_counter.gd")
const Residents = preload("res://scripts/tideward_residents.gd")
const BookTurn = preload("res://scripts/tideward_book_turn.gd")

const Expedition = preload("res://scripts/tideward_expedition.gd")
var expedition := Expedition.new()

enum State { STARTER, EXPLORE, BATTLE, TEAM, PAUSE, RESTART, BAG, SHOP, COOP, CROSSING, DRAW, CARRY, WORLD_MAP, DOORWAY, INN_SERVICE, READ_BOOK, DIALOGUE, SURFACE_CLEAR, OBSERVATIONS, ENCOUNTER, FUSION, FARM_TRADE, WAYPOINT, SAVE_SLOTS, OPENING, ITEM_USE, BATTLE_CLOSING, FIELD_RETURN, SHOP_SERVICES, TRADE_CONFIRM, DEFEAT, REWIND_REVIEW, WAYPOINT_CONFIRM, WAYPOINT_SAVED, WAYPOINT_ERROR, ECHO_SPRING, EXPEDITION }
enum Trade { ITEM, SEED, CROP, CROP_BATCH }
const RESERVE_PAGE_SIZE := 6
const PET_ITEMS := ["supply", "boost", "level", "rank", "soda"]
enum Sidestep { READY, ARMED, DODGING, COUNTER, SPENT }
enum Catalog { ALL, PARTY, SEEN }

const BOOK_SECTIONS := [State.BAG, State.CARRY, State.TEAM]
const BOOK_INK_ACTIONS := [
	"item_page", "pet_select", "use_target", "pet_item", "roster_page",
	"pet_lead", "lead", "carry_edit", "catalog_filter", "catalog_sort", "catalog_select",
	"prepare_evolution", "fuse_partner", "fuse_reserves",
]

const MENU_DIRECTIONS := {
	KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN, KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT,
	KEY_KP_8: Vector2.UP, KEY_KP_2: Vector2.DOWN, KEY_KP_4: Vector2.LEFT, KEY_KP_6: Vector2.RIGHT,
}

const WINDUP := 0.30
const STRIKE := 0.40
const Knockout = preload("res://scripts/tideward_knockout.gd")
const WALK_SPEED := 118.0
const CROSSING_TIME := 0.46
const BOUNDARY_DARKEN := 0.16
const BOUNDARY_COVER_HOLD := 0.016
const BOUNDARY_REVEAL := 0.21
const DOOR_TIME := 0.34
const FOLD_TIME := 0.62
const ENCOUNTER_CUE_TIME := 0.22
const INK_HOLD_TIME := 0.08
const ENCOUNTER_TIME := ENCOUNTER_CUE_TIME + 0.43 + INK_HOLD_TIME
const ENCOUNTER_REVEAL_TIME := INK_HOLD_TIME + 0.42
const BATTLE_CLOSE_TIME := 0.32 + INK_HOLD_TIME
const FIELD_REVEAL_TIME := INK_HOLD_TIME + 0.34
const FOOD_ANIMATION_TIME := 1.8
const DRAW_REVEAL_TIME := 0.54
const TRAIL_SPACING := 4.0
const TRAIL_LENGTH := 48
const CORNER_ASSIST_WIDTH := 5
const CORNER_LOOKAHEAD := 7.0
const FOLLOW_GAPS := [22.0, 41.0, 60.0]
const FOLLOW_IDLE_GAPS := [18.0, 33.0, 48.0]
const FOLLOW_SIDES := [16.0, -14.0, 12.0]
const FOLLOW_RESPONSE := 13.0

var state: State = State.STARTER
var opening: OpeningScene
var save_path := ""
var save_directory := "user://"
var save_slot := -1
var save_slots: Array[Dictionary] = []
var preferred_save_slot := -1
var save_notice := ""
var save_failed := false
var rewind_record := {}
var recovery_notice := ""
var rewind_rows: Array = []
var rewind_page := 0
var pad: Node
var audio: Node
var view: Node2D
@onready var dialogue := Dialogue.new()
var village_fx := VillageMotion.new()
var rng := RandomNumberGenerator.new()
var clock := 0.0
var player := Data.SPAWN
var location := "office"
var room_id := ""
var threshold_target: Dictionary = {}
var door_started := 0.0
var door_duration := DOOR_TIME
var book_site := ""
var chapter := World.Chapter.BRIEFING
var inner_step := Inner.Step.RECORD
var facing := Vector2.DOWN
var walking := false
var gait := 0.0
var trail: Array[Vector2] = []
var trail_heading := Vector2.ZERO
var followers: Dictionary = {}
var residents := Residents.new()
var yang_patrol: Residents.Yang:
	get: return residents.area("office", "").actors.yang
var crossing: Dictionary = {}
var party: Array[Dictionary] = []
var carried: Array[String] = []
var visited: Array[String] = []
var visited_rooms: Array[String] = []
var atlas_registration := ""
var atlas_registered_at := -10.0
var active_waypoints: Array[String] = []
var echo_springs_used: Array[String] = []
var waypoint_selection := 0
var waypoint_picker_open := false
var chronicle := Chronicle.INITIAL.duplicate()
var viewers_region := 0
var atlas_inner := false
var map_selected := "village"
var atlas_room := ""
var carried_slot := 0
var pet_selected := ""
var roster_page := 0
var seen: Array[String] = []
var meme_cleared: Array[String] = []
var lead := 0
var bag := Data.STARTING_BAG.duplicate()
var coins := Data.STARTING_COINS
var released := false
var qa_passed := false
var coop := Coop.fresh()
var coop_line := ""
var coop_reward := ""
var coop_show_odds := false
var egg_cracked_at := 0.0
var egg_in_reserve := false
var fusion_stock: Dictionary = {}
var fusion_id := ""
var evolution_panel := false
var evolution_reveal_at := -10.0
var fusion_line := ""
var fusion_origin: State = State.TEAM
var note := ""
var note_started := 0.0
var note_speaker := ""
var note_reward := ""
var zone := ""
var wildlife := Wildlife.new()
var encounter_reveal_until := 0.0
var meadow_hint_until := 0.0
var capture_hint_pending := false
var menu_origin: State = State.EXPLORE
var last_book_section: State = State.BAG
var catalog_return: State = State.EXPLORE
var book_back_queued := false
var team_in_battle: bool:
	get: return state == State.CARRY and menu_origin == State.BATTLE
var bag_in_battle: bool:
	get: return state in [State.BAG, State.ITEM_USE] and menu_origin == State.BATTLE
const OBSERVATION_PAGE_SIZE := 14
var observation_zone := ""
var observation_page := 0
var observation_rows: Array[Dictionary] = []
var shop_site := "merchant"
var shop_line := ""
var pending_trade: Dictionary = {}
var farm := Farm.fresh()
var farm_seed := 0
var farm_line := ""
var draw_result := ""
var draw_batch_results: Array[String] = []
var draw_opened_at := -1.0
var draw_started := 0.0
var draw_input_until := 0.0
var draw_line := ""
var item_page := 0
var item_selection := 0
var bag_target := ""
var pending_item := ""
var item_use_origin: State = State.BAG
var pack_notice := ""
var food_feedback := ""
var food_started := 0.0
var team_page := 0
var catalog_filter := Catalog.ALL
var catalog_sort := CatalogOrder.Sort.DEFAULT
var catalog_selected := ""
var team_page_count: int:
	get: return maxi(1, ceili(float(catalog_rows().size()) / Data.TEAM_PAGE_SIZE))

var enemy: Dictionary = {}
var trial_round := 0
var chapter_battle := false
var inner_trial := false
var meme_guard := false
var partner_guard := ""
var boosts: Dictionary = {}
var sidestep: int:
	get: return tactics_for(active_member(), true).sidestep if not party.is_empty() else Sidestep.READY
	set(value):
		if not party.is_empty():
			tactics_for(active_member(), true).sidestep = value
var turn := 0
var battle_line := ""
var battle_detail := ""
var timer := 0.0
var next_step: Callable
var anim_side := -1
var anim_move := 0
var anim_action := {}
var striking := false
var hit_side := -1
var knockout_started := -1.0
var capture_sequence: Capture
var hit_damage := 0
var battle_tactics: Array[Dictionary] = [{}, {}]
var battle_members: Array[String] = []
var game_window: Window
var previous_scale_aspect: Window.ContentScaleAspect
var previous_window_title := ""
var standalone := false
var touch_controls: TouchControls

func _ready() -> void:
	standalone = ProjectSettings.get_setting("application/run/main_scene") == scene_file_path
	if standalone and OS.has_feature("web") and OS.has_feature("pages_library"):
		var location := JavaScriptBridge.get_interface("location")
		if "library_save=1" in str(location.search).trim_prefix("?").split("&"):
			var library_directory := OS.get_user_data_dir().get_base_dir().path_join("毅川救我")
			for filename in Save.SLOT_FILES:
				var path := library_directory.path_join(filename)
				if FileAccess.file_exists(path) or FileAccess.file_exists(path + ".bak"):
					save_directory = library_directory
					break
	get_tree().auto_accept_quit = false
	game_window = get_window()
	previous_scale_aspect = game_window.content_scale_aspect
	previous_window_title = game_window.title
	game_window.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	game_window.title = Data.MODE_NAME
	rng.randomize()
	reset_trail()
	pad = Gamepad.new()
	add_child(pad)
	audio = Audio.new()
	add_child(audio)
	audio.play_floor_music("office")
	view = View.new()
	view.game = self
	add_child(view)
	dialogue.game = self
	add_child(dialogue)
	expedition.attach(self)
	if standalone and (OS.has_feature("web_ios") or OS.has_feature("web_android") or DisplayServer.is_touchscreen_available()):
		touch_controls = TouchControls.new()
		touch_controls.game = self
		add_child(touch_controls)
	if save_path.is_empty():
		show_save_slots()
		if standalone and "--check-startup" in OS.get_cmdline_user_args() and view.is_visible_in_tree():
			print("STARTUP CHECK: title initialized")
	else:
		var entry := Save.inspect_slot(save_path)
		if not entry.progress.is_empty():
			resume_save(entry.progress, entry.status == Save.SlotStatus.RECOVERABLE)
			return
	reset_encounter()

func show_save_slots() -> void:
	state = State.SAVE_SLOTS
	save_path = ""
	save_slot = -1
	save_notice = ""
	save_slots.clear()
	preferred_save_slot = -1
	var last_saved := -1
	var first_empty := -1
	for index in Save.SLOT_FILES.size():
		var entry := Save.inspect_slot(Save.slot_path(index, save_directory))
		save_slots.append(entry)
		if entry.status == Save.SlotStatus.EMPTY and first_empty < 0:
			first_empty = index
		elif not entry.progress.is_empty() and entry.modified > last_saved:
			last_saved = entry.modified
			preferred_save_slot = index
	if preferred_save_slot < 0:
		preferred_save_slot = first_empty
	view.queue_redraw()

func choose_save_slot(index: int) -> void:
	if state != State.SAVE_SLOTS or index < 0 or index >= Save.SLOT_FILES.size():
		return
	var path := Save.slot_path(index, save_directory)
	var entry := Save.inspect_slot(path)
	if entry.status == Save.SlotStatus.DAMAGED:
		show_save_slots()
		save_notice = "存档 %d 无法读取。" % (index + 1)
		return
	save_slot = index
	save_path = path
	if entry.status == Save.SlotStatus.EMPTY:
		begin_opening()
	else:
		resume_save(entry.progress, entry.status == Save.SlotStatus.RECOVERABLE)
	view.queue_redraw()

func begin_opening() -> void:
	opening = OpeningScene.new(clock)
	state = State.OPENING
	view.queue_redraw()

func advance_opening() -> void:
	if state == State.OPENING and opening.advance(clock):
		opening = null
		state = State.STARTER
	view.queue_redraw()

func resume_save(saved: Dictionary, recovered: bool) -> void:
	wildlife = Wildlife.new()
	restore_progress(saved)
	rewind_record = saved.get("rewind", {})
	if rewind_record.is_empty():
		var progress := progress_snapshot()
		rewind_record = Save.make_record("legacy", progress)
		# A recovered backup stays authoritative until the first gameplay save repairs the primary.
		if not recovered:
			write_progress(progress, rewind_record)
	recovery_notice = ""
	if saved.get("defeated", false):
		show_defeat_choices()
		return
	if recovered:
		tell("已从备份恢复上次进度。")
	elif saved.version < 3:
		tell("已接续办公室的存档。沿走廊向东可前往归档村。")
	else:
		tell("已继续上次工单。")
	state = State.EXPLORE
	play_location_music()
	reset_encounter()

func restore_progress(saved: Dictionary) -> void:
	clear_village_feedback()
	party.assign(saved.party)
	carried.assign(saved.carried)
	visited.assign(saved.visited)
	visited_rooms.assign(saved.visited_rooms)
	atlas_registration = ""
	active_waypoints.assign(saved.active_waypoints)
	echo_springs_used.assign(saved.echo_springs_used)
	chronicle = saved.chronicle
	seen.assign(saved.seen)
	meme_cleared.assign(saved.meme_cleared)
	lead = saved.lead
	bag = saved.bag
	coins = saved.coins
	location = saved.location
	room_id = saved.room
	chapter = saved.chapter
	inner_step = saved.inner_step
	expedition.reset(saved.get("expedition", Expedition.Progress.migrate(chapter)))
	coop = saved.coop
	fusion_stock = saved.fusion_stock
	farm = saved.farm
	released = saved.released
	qa_passed = saved.qa_passed
	player = saved.player
	residents.areas.clear()
	residents.arrive(location, room_id, player)
	reset_trail()

func _exit_tree() -> void:
	if is_instance_valid(view) and view.map_panel != null:
		view.map_panel.leave_pointer()
	get_tree().auto_accept_quit = true
	if is_instance_valid(game_window):
		game_window.content_scale_aspect = previous_scale_aspect
		game_window.title = previous_window_title

func _notification(what: int) -> void:
	if what in [NOTIFICATION_WM_MOUSE_EXIT, NOTIFICATION_WM_WINDOW_FOCUS_OUT] and is_instance_valid(view) and view.map_panel != null:
		view.map_panel.leave_pointer()
	if what != NOTIFICATION_WM_CLOSE_REQUEST or not is_node_ready():
		return
	if state in [State.DEFEAT, State.REWIND_REVIEW] or (battle_active() and not party.is_empty() and carried_members().all(func(member: Dictionary) -> bool: return member.hp <= 0)):
		if save_pending_defeat():
			get_tree().quit()
		return
	if state == State.BATTLE and capture_sequence != null and capture_sequence.result == Capture.Result.CAUGHT:
		_process(timer)
	if state == State.BATTLE_CLOSING:
		# Finish the pending result or recovery save if the window closes during the wipe.
		_process(timer)
		if state == State.FIELD_RETURN:
			if not save_failed:
				get_tree().quit()
			return
	if checkpoint():
		get_tree().quit()

func _process(delta: float) -> void:
	clock += delta
	if state == State.WORLD_MAP:
		view.map_panel.compositor.tick()
	advance_book()
	if state == State.DRAW and draw_in_progress():
		var age := clock - draw_started
		if dialogue.reduced_motion:
			finish_draw_reveal()
		else:
			view.recruit_folio.reveal.tick_audio(age - delta, age)
	if state in [State.EXPLORE, State.DIALOGUE, State.SURFACE_CLEAR]:
		village_fx.tick(delta)
	dialogue.tick(delta)
	if state == State.EXPLORE and not dialogue.blocks_walk():
		walk(move_input(), minf(delta, 0.05), delta)
		if state == State.EXPLORE:
			residents.advance(minf(delta, 0.1), self)
	else:
		if state != State.CROSSING:
			walking = false
			if not battle_active():
				sync_followers()
		if timer > 0.0:
			var elapsed := minf(timer, delta)
			if state == State.BATTLE and capture_sequence != null:
				capture_sequence.advance(elapsed, audio)
			timer -= elapsed
			if state == State.CROSSING:
				if is_boundary_crossing():
					move_boundary_party(elapsed)
				else:
					move_crossing_followers(delta)
			if timer == 0.0:
				var step := next_step
				next_step = Callable()
				step.call()
	view.map_panel.update_loupe()
	view.queue_redraw()

func select_starter(index: int) -> void:
	if state != State.STARTER or index < 0 or index >= Data.STARTER_COUNT:
		return
	clear_village_feedback()
	wildlife = Wildlife.new()
	var id: String = Data.SPECIES[index]
	party.assign([Data.member(id, 3)])
	meadow_hint_until = 0.0
	carried.assign([id])
	visited.clear()
	visited_rooms.clear()
	active_waypoints.clear()
	echo_springs_used.clear()
	chronicle = Chronicle.INITIAL.duplicate()
	seen.assign([id])
	meme_cleared.clear()
	lead = 0
	released = false
	qa_passed = false
	coop = Coop.fresh()
	fusion_stock.clear()
	farm = Farm.fresh()
	farm_seed = 0
	farm_line = ""
	team_page = 0
	catalog_filter = Catalog.ALL
	catalog_sort = CatalogOrder.Sort.DEFAULT
	catalog_selected = id
	menu_origin = State.EXPLORE
	location = "village"
	room_id = ""
	chapter = World.Chapter.BRIEFING
	inner_step = Inner.Step.RECORD
	expedition.reset(Expedition.Progress.fresh())
	player = World.VILLAGE_SPAWN
	residents.areas.clear()
	residents.arrive(location, room_id, player)
	facing = Vector2.DOWN
	bag = Data.STARTING_BAG.duplicate()
	coins = Data.STARTING_COINS
	zone = ""
	reset_trail()
	reset_encounter()
	tell("%s跟到了你身边。先查村里的桥脚潮尺，再走村南去档案阅览室对照旧图。" % Data.CREATURES[id].name)
	state = State.EXPLORE
	play_location_music()
	audio.sfx("start")
	mark_visit(true)
	rewind_record = Save.make_record("first", progress_snapshot())
	recovery_notice = ""
	checkpoint()

func clear_village_feedback() -> void:
	village_fx.reset()
	coop_reward = ""
	coop_line = ""
	draw_result = ""
	draw_batch_results.clear()
	draw_line = ""
	draw_input_until = 0.0
	if is_instance_valid(view):
		view.recruit_folio.reveal.clear()

func progress_snapshot() -> Dictionary:
	return {
		"version": Save.VERSION, "player": player, "party": party, "seen": seen,
		"lead": lead, "bag": bag, "coins": coins, "released": released, "qa_passed": qa_passed,
		"location": location, "room": room_id, "chapter": chapter, "inner_step": inner_step,
		"expedition": expedition.record.duplicate(true), "coop": coop, "fusion_stock": fusion_stock,
		"farm": farm,
		"meme_cleared": meme_cleared,
		"carried": carried, "visited": visited, "visited_rooms": visited_rooms, "chronicle": chronicle,
		"active_waypoints": active_waypoints,
		"echo_springs_used": echo_springs_used,
	}

func write_progress(progress: Dictionary, record: Dictionary) -> bool:
	# Commit the continuation and its recovery point in one file replacement.
	var slot := progress.duplicate()
	slot["rewind"] = record
	save_failed = not Save.write(save_path, slot)
	return not save_failed

func checkpoint() -> bool:
	if party.is_empty() or battle_active() or state in [State.SAVE_SLOTS, State.OPENING, State.STARTER, State.CROSSING, State.DOORWAY, State.DEFEAT, State.REWIND_REVIEW]:
		return true
	mark_visit()
	write_progress(progress_snapshot(), rewind_record)
	if not save_failed:
		village_fx.confirm_save(note, note_started, note_reward)
	return not save_failed

func save_progress() -> void:
	if state not in [State.EXPLORE, State.PAUSE] or party.is_empty():
		return
	if not checkpoint():
		save_notice = ""
		return
	var message := "继续进度已保存到存档 %d。" % (save_slot + 1) if save_slot >= 0 else "继续进度已保存。"
	if state == State.PAUSE:
		save_notice = message
	else:
		tell(message)
	view.queue_redraw()

func leave_for_save_slots() -> void:
	if state == State.PAUSE and save_slot >= 0 and checkpoint():
		get_tree().change_scene_to_file("res://scenes/tideward.tscn")

func leave_for_title() -> void:
	if not standalone and checkpoint():
		get_tree().change_scene_to_file("res://scenes/main.tscn")

func move_input() -> Vector2:
	var x := float(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_KP_6)) \
		- float(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_KP_4))
	var y := float(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_KP_2)) \
		- float(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_KP_8))
	var keyboard := Vector2(x, y).limit_length()
	if not keyboard.is_zero_approx():
		return keyboard
	if touch_controls != null and not touch_controls.direction.is_zero_approx():
		return touch_controls.direction
	if pad.device < 0:
		return Vector2.ZERO
	var p: int = pad.device
	var dpad := Vector2(
		float(Input.is_joy_button_pressed(p, JOY_BUTTON_DPAD_RIGHT)) - float(Input.is_joy_button_pressed(p, JOY_BUTTON_DPAD_LEFT)),
		float(Input.is_joy_button_pressed(p, JOY_BUTTON_DPAD_DOWN)) - float(Input.is_joy_button_pressed(p, JOY_BUTTON_DPAD_UP)))
	if not dpad.is_zero_approx():
		return dpad.limit_length()
	var stick := Vector2(Input.get_joy_axis(p, JOY_AXIS_LEFT_X), Input.get_joy_axis(p, JOY_AXIS_LEFT_Y))
	return stick.limit_length() if stick.length() >= 0.27 else Vector2.ZERO

func walk(direction: Vector2, delta: float, elapsed := -1.0) -> void:
	if state != State.EXPLORE:
		return
	var before := player
	if not direction.is_zero_approx():
		var bearing := snappedf(direction.angle(), TAU / 8.0)
		facing = Vector2.from_angle(bearing).round().normalized()
		var movement := direction.limit_length() * WALK_SPEED * delta
		var layout := World.layout(location, room_id)
		var steps := maxi(1, ceili(movement.length() / MapLayout.SWEEP_STEP))
		var step := movement / steps
		for _i in range(steps):
			var from := player
			if not try_walk_step(layout, step) and state == State.EXPLORE:
				player += slide_step(layout, player, step)
			if state != State.EXPLORE:
				return
			var heading := from.direction_to(player)
			if not heading.is_zero_approx():
				if not trail_heading.is_zero_approx() and trail_heading.dot(heading) < 0.98 and not trail.back().is_equal_approx(from):
					append_trail(from)
				if trail.back().distance_to(player) >= TRAIL_SPACING:
					append_trail(player)
				trail_heading = heading
	var distance := player.distance_to(before)
	walking = distance > 0.001
	gait += distance
	move_followers(delta)
	var current_zone := World.encounter_zone(location, player) if room_id.is_empty() else ""
	if current_zone != zone:
		zone = current_zone
		if zone == "forest" and meadow_hint_until == 0.0 and unfamiliar_meadow():
			meadow_hint_until = clock + 2.5
	var contact := wildlife.advance(self, elapsed if elapsed >= 0.0 else delta)
	if not contact.is_empty():
		start_encounter(contact.id, contact.level)

func try_walk_step(layout: MapLayout, step: Vector2) -> bool:
	var next := player + step
	if not room_id.is_empty():
		var threshold := layout.exit_region
		if step.y > 0.0 and next.y >= threshold.end.y and next.x >= threshold.position.x and next.x <= threshold.end.x:
			change_room("")
			return true
	elif location in ["office", "village"] or not World.MAP_BOUNDS.has_point(next):
		var gate := World.exit_at(location, next, step)
		if not gate.is_empty():
			return start_crossing(gate, next)
		if World.beyond_boundary_fade_side(location, next):
			return false
	if field_segment_clear(layout, player, next):
		player = next
		return true
	return false

func reset_encounter(after_battle := false) -> void:
	zone = ""
	wildlife.arrive(player if after_battle else Vector2.INF)

func unfamiliar_meadow() -> bool:
	return chapter == World.Chapter.FOREST and not seen.any(func(id: String) -> bool:
		return id in World.WILD.forest.pets and Data.SPECIES.find(id) >= Data.STARTER_COUNT)

func start_encounter(id: String, level: int) -> void:
	begin_battle(id, level)

func reset_trail() -> void:
	trail.assign([player])
	trail_heading = Vector2.ZERO
	followers.clear()
	walking = false
	gait = 0.0
	sync_followers()

func append_trail(point: Vector2) -> void:
	trail.append(point)
	if trail.size() > TRAIL_LENGTH:
		trail.pop_front()

func following_order() -> Array[String]:
	var pack: Array[String] = carried.duplicate()
	var leader := Data.member_key(active_member())
	pack.erase(leader)
	pack.push_front(leader)
	return pack

func sync_followers() -> void:
	if party.is_empty():
		followers.clear()
		return
	var pack := following_order()
	for id in followers.keys():
		if id not in pack:
			followers.erase(id)
	for slot in range(pack.size()):
		var id := pack[slot]
		if id not in followers:
			var point := player
			var back := -facing
			for direction: Vector2 in [back, back.orthogonal(), -back.orthogonal(), facing]:
				var center: Vector2 = player + direction * FOLLOW_IDLE_GAPS[slot]
				var place: Vector2 = center - direction.orthogonal() * FOLLOW_SIDES[slot]
				if follower_spawn_clear(place):
					point = place
					break
				if follower_spawn_clear(center):
					point = center
					break
			var phase := float(posmod(hash(id), 1000)) / 1000.0 * 3.0
			followers[id] = {"id": party[member_index(id)].id, "member_key": id, "kind": "pet", "point": point, "phase": phase,
				"distance": 0.0, "moving": false, "mirror": player.x > point.x, "rest": 1.0}
		followers[id].slot = slot

func field_segment_clear(layout: MapLayout, from: Vector2, to: Vector2) -> bool:
	if room_id.is_empty() and World.beyond_boundary_fade_side(location, to):
		return false
	for patrol: Residents.Patrol in residents.area(location, room_id).actors.values():
		if not patrol.allows_passage(from, to):
			return false
	return layout.segment_clear(from, to)

func slide_step(layout: MapLayout, from: Vector2, step: Vector2) -> Vector2:
	if step.is_zero_approx():
		return Vector2.ZERO
	if room_id.is_empty():
		var seam := World.road_join_slide(location, from, step)
		if not seam.is_zero_approx() and field_segment_clear(layout, from, from + seam):
			return seam
	if not is_zero_approx(step.x) and not is_zero_approx(step.y):
		var along_x := Vector2(step.x, 0)
		var along_y := Vector2(0, step.y)
		var first := along_x if absf(step.x) >= absf(step.y) else along_y
		if field_segment_clear(layout, from, from + first):
			return first
		var other := step - first
		if field_segment_clear(layout, from, from + other):
			return other
	# Nudge only if there is a continuous L-shaped passage into the intended lane.
	# The search is wider than a frame's movement; the applied step never is.
	var forward := step.normalized()
	var side := forward.orthogonal()
	for offset in range(1, CORNER_ASSIST_WIDTH + 1):
		for sign_side: float in [-1.0, 1.0]:
			var shift := side * offset * sign_side
			var shoulder := from + shift
			if field_segment_clear(layout, from, shoulder) and field_segment_clear(layout, shoulder, shoulder + forward * CORNER_LOOKAHEAD):
				return shift.limit_length(step.length())
	return Vector2.ZERO

func follower_spawn_clear(place: Vector2) -> bool:
	if room_id.is_empty() and World.beyond_boundary_fade_side(location, place):
		return false
	return field_segment_clear(World.layout(location, room_id), player, place)

func trail_point(gap: float) -> Vector2:
	# Include the live head of the trail so appending a sample cannot move a follower's target abruptly.
	var point := player
	var backward := -facing
	for index in range(trail.size() - 1, -1, -1):
		var previous := trail[index]
		var length := point.distance_to(previous)
		if length >= gap:
			return point.lerp(previous, gap / length)
		if length > 0.001:
			backward = (previous - point) / length
		gap -= length
		point = previous
	var extension := point + backward * gap
	return extension if field_segment_clear(World.layout(location, room_id), point, extension) else point

func move_followers(delta: float) -> void:
	sync_followers()
	var side := facing.orthogonal()
	var layout := World.layout(location, room_id)
	for pet: Dictionary in followers.values():
		var slot: int = pet.slot
		pet.rest = move_toward(pet.rest, 0.0 if walking else 1.0, 2.6 * delta)
		var gap := lerpf(FOLLOW_GAPS[slot], FOLLOW_IDLE_GAPS[slot], pet.rest)
		var phase: float = clock + pet.phase
		# Keep the idle fore-and-aft step on the trail even when the side of the lane is blocked.
		gap -= cos(phase * 1.6) * pet.rest * 3.0
		var path := trail_point(gap)
		var offset: Vector2 = side * (FOLLOW_SIDES[slot] * lerpf(0.45, 1.0, pet.rest) + sin(phase * 1.9) * pet.rest * 5.5)
		var target := path + offset
		if not field_segment_clear(layout, path, target):
			target = path
		var point: Vector2 = pet.point
		if not field_segment_clear(layout, point, target):
			target = path
			if not field_segment_clear(layout, point, path):
				# Follow the newest reachable part of the leader's trail behind this slot.
				var previous := player
				var walked := 0.0
				for i in range(trail.size() - 1, -1, -1):
					walked += previous.distance_to(trail[i])
					previous = trail[i]
					if walked >= gap and field_segment_clear(layout, point, previous):
						target = previous
						break
		var step := ((target - point) * (1.0 - exp(-delta * FOLLOW_RESPONSE))).limit_length(WALK_SPEED * 1.3 * delta)
		var next := point + step
		if not field_segment_clear(layout, point, next):
			next = point + slide_step(layout, point, step.limit_length(MapLayout.SWEEP_STEP))
		move_follower(pet, next, delta)
		if not pet.moving and absf(player.x - next.x) > 9.0:
			pet.mirror = player.x > next.x

func move_follower(pet: Dictionary, point: Vector2, delta: float) -> void:
	var motion: Vector2 = point - pet.point
	var distance := motion.length()
	pet.point = point
	pet.distance += distance
	pet.moving = distance > delta * (8.0 if pet.moving else 16.0)
	if absf(motion.x) > maxf(delta * 14.0, distance * 0.35):
		pet.mirror = motion.x > 0.0

func field_points() -> Dictionary:
	return scene_points(location, room_id)

func scene_points(map_id: String, room: String) -> Dictionary:
	var area := residents.area(map_id, room)
	if area.has("regular_points") and not World.echo_spring_present(map_id, chapter, inner_step):
		return area.regular_points
	return area.points

func field_name() -> String:
	if Inner.contains(location):
		return "里世界 · " + World.LOCATIONS[location].name
	if not room_id.is_empty():
		return Rooms.ROSTER[room_id].name
	var town := World.town_at(location, player)
	return World.LOCATIONS[location].name if town.is_empty() else town

func can_cross(gate: Dictionary) -> bool:
	return World.gate_open(gate, chapter, inner_step)

func inner_unlocked() -> bool:
	return chapter == World.Chapter.COMPLETE

func inner_entry_pending() -> bool:
	return inner_unlocked() and Inner.ARCHIVE not in visited

func portal_open(id: String) -> bool:
	return Inner.contains(location) or Inner.surface_link_open(Inner.PORTALS[id], inner_unlocked(), visited)

func interaction() -> String:
	var nearest := ""
	var distance := Data.INTERACT_DISTANCE
	var points := field_points()
	for id in points:
		if id == "farm" and farm.plots[0].open:
			continue
		var point: Dictionary = points[id]
		var candidate := player.distance_to(point.pos)
		if room_id == Rooms.STORE and id == "merchant":
			var surface: Rect2 = World.layout(location, room_id).elements[ShopCounter.ELEMENT].bounds
			candidate = minf(candidate, ShopCounter.service_distance(surface, player))
		if point.has("farm_slot"):
			var bed := World.farm_bed(point.farm_slot)
			candidate = player.distance_to(player.clamp(bed.position, bed.end)) + Data.INTERACT_DISTANCE - 12.0
		if candidate <= distance:
			if location == "office" and point.get("actor", false) and not World.layout(location).segment_clear(player, point.pos):
				continue
			nearest = id
			distance = candidate
	if not room_id.is_empty():
		return nearest
	for id in World.LOCATIONS[location].gates:
		var candidate := player.distance_to(World.gate_sign_position(location, id))
		if candidate <= distance:
			nearest = id
			distance = candidate
	for id in Monsters.bosses_by_map.get(location, []):
		if meme_available(id):
			var candidate := player.distance_to(Monsters.ROSTER[id].pos)
			if candidate < distance:
				nearest = id
				distance = candidate
	return nearest

func meme_available(id: String) -> bool:
	if Monsters.can_capture(id) or id in meme_cleared:
		return false
	match Monsters.ROSTER[id].get("unlock", ""):
		"released":
			return released
		"build":
			return chapter >= World.Chapter.RETURN
	return true

func tell(line: String, speaker: String = "") -> void:
	note = line
	note_started = clock
	note_speaker = speaker
	note_reward = ""
	food_feedback = ""
	if dialogue == null:
		return
	dialogue.clear()
	if state in [State.EXPLORE, State.FIELD_RETURN] and not speaker.is_empty() and not line.is_empty():
		var npc: Dictionary = field_points().get(speaker, Data.STAFF.get(speaker, {}))
		if npc.has("name"):
			var response := ""
			if speaker == "apprentice" and line == npc.get("idle", "") and room_id.is_empty():
				response = "我记住了。先走村东土路，再过林间南边的小桥。"
			dialogue.begin(npc.name, line, response)

func interact() -> void:
	if state != State.EXPLORE:
		return
	var site := interaction()
	if site.is_empty():
		return
	if expedition.interact(site): return
	if site in Inner.PORTALS:
		switch_world(site)
		return
	if site == World.WAYPOINT_SITE:
		open_waypoint()
		return
	if site == World.ECHO_SPRING_SITE:
		open_menu(State.ECHO_SPRING)
		return
	var point: Dictionary = field_points().get(site, {})
	if point.has("farm_slot"):
		work_farm_plot(point.farm_slot)
		return
	if point.has("room"):
		change_room(point.room)
		return
	if site == Rooms.EXIT:
		change_room("")
		return
	if site in Rooms.BOOKS:
		book_site = site
		open_menu(State.READ_BOOK)
		return
	if point.has("observations"):
		show_observations(point.observations)
		return
	if site in Monsters.ROSTER:
		start_encounter(site, Monsters.ROSTER[site].level)
		return
	if site in World.GATES:
		var gate: Dictionary = World.GATES[site]
		if not can_cross(gate):
			tell(gate.locked)
		else:
			tell("沿路向%s走，前往%s。" % [World.DIRECTION_NAMES[gate.dir], World.LOCATIONS[gate.target].name])
		return
	if location != "office":
		interact_in_field(site)
		return
	match site:
		"rhode":
			tell("提审过了，今天的工单结了。你还可以把图鉴补齐。" if released else "给毅川派活。把同伴带去找月之血姬验收，回归过了再提审。", "rhode")
		"jiahao":
			apply_supplies()
			tell("装备到位，直接开干。伙伴体力和基础道具都补齐了。", "jiahao")
			audio.sfx("coffee")
			checkpoint()
		"ruoyu":
			run_qa()
		"yang":
			if released:
				tell("这版已通过。最后那个小改动，留到明天再说。", "yang")
			elif not qa_passed:
				tell("找月之血姬验一遍再来。QA 没签字，这版过不了。", "yang")
			else:
				begin_battle("tide", 4, 1)

func injured_pet_count() -> int:
	var count := 0
	for member in party:
		if member.hp < Data.max_hp(member):
			count += 1
	return count

func use_echo_spring() -> void:
	if state != State.ECHO_SPRING or interaction() != World.ECHO_SPRING_SITE:
		return
	var injured := injured_pet_count()
	if location in echo_springs_used or injured == 0:
		return
	# Commit both changes together so a failed write leaves each pet and the spring intact.
	var progress := progress_snapshot()
	progress.party = party.duplicate(true)
	Recovery.heal_pets(progress.party)
	progress.echo_springs_used = echo_springs_used.duplicate()
	progress.echo_springs_used.append(location)
	if not write_progress(progress, rewind_record):
		return
	Recovery.heal_pets(party)
	echo_springs_used.append(location)
	close_menu()
	audio.sfx("coffee")
	tell("泉声渐息。%d 只伙伴喝下泉水，体力已全部回满。" % injured)

func open_waypoint() -> void:
	if not World.map_open(location, chapter, inner_step):
		return
	if location not in active_waypoints:
		active_waypoints.append(location)
		if not checkpoint():
			active_waypoints.erase(location)
			tell("存档写入失败，传送点未激活。")
			return
		audio.sfx("repair")
	waypoint_selection = 0
	waypoint_picker_open = false
	view.waypoint_panel.refresh()
	open_menu(State.WAYPOINT)

func waypoint_destinations() -> Array[String]:
	var destinations: Array[String] = []
	var in_inner_world := Inner.contains(location)
	for id in World.WAYPOINTS:
		if (id != location and atlas_registered(id) and id in active_waypoints and Inner.contains(id) == in_inner_world
				and World.map_open(id, chapter, inner_step)):
			destinations.append(id)
	return destinations

func toggle_waypoint_picker() -> void:
	if state == State.WAYPOINT and not waypoint_destinations().is_empty():
		waypoint_picker_open = not waypoint_picker_open
		view.queue_redraw()

func cycle_waypoint(offset: int) -> void:
	if state != State.WAYPOINT:
		return
	var count := waypoint_destinations().size()
	if count > 1:
		waypoint_selection = posmod(waypoint_selection + offset, count)
		view.queue_redraw()

func select_waypoint(index: int) -> void:
	if state == State.WAYPOINT and waypoint_picker_open and index >= 0 and index < waypoint_destinations().size():
		waypoint_selection = index
		toggle_waypoint_picker()

func use_waypoint(index: int) -> void:
	if state != State.WAYPOINT or location not in active_waypoints or interaction() != World.WAYPOINT_SITE:
		return
	var destinations := waypoint_destinations()
	if index < 0 or index >= destinations.size():
		return
	var target := destinations[index]
	close_menu()
	begin_threshold(target, "", World.waypoint_arrival(target), Vector2.DOWN, "已传送至%s。" % World.LOCATIONS[target].name)
	audio.sfx("repair")

func request_waypoint_save() -> void:
	if state != State.WAYPOINT or waypoint_picker_open or interaction() != World.WAYPOINT_SITE or location not in active_waypoints:
		return
	recovery_notice = ""
	if rewind_record.get("kind") == "mirror":
		state = State.WAYPOINT_CONFIRM
	else:
		write_waypoint_record()
	view.queue_redraw()

func write_waypoint_record() -> void:
	if state not in [State.WAYPOINT, State.WAYPOINT_CONFIRM, State.WAYPOINT_ERROR] or interaction() != World.WAYPOINT_SITE or location not in active_waypoints:
		return
	if state == State.WAYPOINT and rewind_record.get("kind") == "mirror":
		return
	var progress := progress_snapshot()
	var record := Save.make_record("mirror", progress)
	if write_progress(progress, record):
		rewind_record = record
		state = State.WAYPOINT_SAVED
		audio.sfx("repair")
	else:
		state = State.WAYPOINT_ERROR
	view.queue_redraw()

func start_crossing(id: String, next: Vector2) -> bool:
	var gate: Dictionary = World.GATES[id]
	if not can_cross(gate):
		if note != gate.locked:
			tell(gate.locked)
		return false
	var opposite: Dictionary = World.GATES[gate.other]
	var normal: Vector2 = gate.dir
	var lane: Vector2 = (next - gate.edge).slide(normal)
	if World.boundary_fade_gate(gate):
		# Close the shadow while the party is still walking into the doorway.
		var departure: Vector2 = gate.core_edge + lane - normal * 0.5
		if not field_segment_clear(World.layout(location), player, departure):
			return false
		var arrival := World.approach(opposite) + lane
		if not World.walkable(gate.target, arrival):
			arrival = World.approach(opposite)
		crossing = {"gate": id, "target": gate.target, "direction": normal,
			"departure": departure, "arrival": arrival, "boundary_phase": 0}
		facing = normal
		walking = true
		state = State.CROSSING
		wait_for(BOUNDARY_DARKEN, start_boundary_black)
		return true
	crossing = {
		"gate": id, "target": gate.target, "direction": normal, "offset": gate.edge - opposite.edge,
		"arrival": World.approach(opposite) + lane,
	}
	facing = normal
	sync_followers()
	var side := normal.orthogonal()
	var lane_offset := lane.dot(side)
	var road_limit := World.ROAD_HALF_WIDTH - 2.0
	var finish: Vector2 = crossing.offset + crossing.arrival
	for pet: Dictionary in followers.values():
		var gap := 17.0 if pet.slot == 0 else 29.0
		var lateral := clampf(lane_offset + FOLLOW_SIDES[pet.slot] * 0.7, -road_limit, road_limit)
		pet.cross_from = pet.point
		pet.cross_to = finish - normal * gap + side * (lateral - lane_offset)
		pet.rest = 0.0
	walking = true
	state = State.CROSSING
	wait_for(CROSSING_TIME, finish_crossing)
	return true

func finish_boundary_crossing() -> void:
	crossing.clear()
	mark_visit(true)
	reset_encounter()
	state = State.EXPLORE
	play_location_music()
	tell("抵达%s。" % field_name())
	checkpoint()


func start_boundary_reveal() -> void:
	crossing.boundary_phase = 3
	wait_for(BOUNDARY_REVEAL, finish_boundary_crossing)


func load_boundary_target() -> void:
	# The map and projection change only while the doorway shadow is opaque.
	location = crossing.target
	var direction: Vector2 = crossing.direction
	var arrival: Vector2 = crossing.arrival
	var entry := arrival - direction * (BOUNDARY_REVEAL * WALK_SPEED)
	player = entry if field_segment_clear(World.layout(location), entry, arrival) else arrival
	var stride := gait
	reset_trail()
	gait = stride
	residents.arrive(location, room_id, player)
	zone = ""
	crossing.boundary_phase = 2
	wait_for(BOUNDARY_COVER_HOLD, start_boundary_reveal)


func start_boundary_black() -> void:
	# Render the fully closed source frame before reassigning the map.
	crossing.boundary_phase = 1
	wait_for(BOUNDARY_COVER_HOLD, load_boundary_target)


func boundary_crossing_opacity() -> float:
	match int(crossing.get("boundary_phase", -1)):
		0: return smoothstep(0.0, 1.0, 1.0 - timer / BOUNDARY_DARKEN)
		1, 2: return 1.0
		3: return smoothstep(0.0, 1.0, timer / BOUNDARY_REVEAL)
	return 0.0


func is_boundary_crossing() -> bool:
	return state == State.CROSSING and crossing.has("boundary_phase")


func move_boundary_party(delta: float) -> void:
	var phase: int = crossing.boundary_phase
	if phase == 1 or phase == 2:
		return
	var target: Vector2 = crossing.departure if phase == 0 else crossing.arrival
	var before := player
	player = player.move_toward(target, WALK_SPEED * delta)
	var distance := before.distance_to(player)
	walking = distance > 0.001
	gait += distance
	if walking:
		trail_heading = facing
		if trail.back().distance_to(player) >= TRAIL_SPACING:
			append_trail(player)
	move_followers(delta)


func move_crossing_followers(delta: float) -> void:
	var progress := clampf(1.0 - timer / CROSSING_TIME, 0.0, 1.0)
	for pet: Dictionary in followers.values():
		var start: Vector2 = pet.cross_from
		move_follower(pet, start.lerp(pet.cross_to, progress), delta)

func finish_crossing() -> void:
	var arrival: Vector2 = crossing.arrival
	var offset: Vector2 = crossing.offset
	var distance := offset + arrival - player
	gait += distance.length()
	location = crossing.target
	expedition.refresh_map()
	player = arrival
	mark_visit(true)
	residents.arrive(location, room_id, player)
	crossing.clear()
	for pet: Dictionary in followers.values():
		pet.point = pet.cross_to - offset
		pet.erase("cross_from")
		pet.erase("cross_to")
	trail.assign([player - facing * (World.ARRIVAL_DEPTH - 2.0), player])
	zone = ""
	reset_encounter()
	state = State.EXPLORE
	play_location_music()
	tell("抵达%s。" % field_name())
	checkpoint()

func change_room(target: String) -> void:
	if state != State.EXPLORE or target == room_id:
		return
	if not target.is_empty() and Rooms.ROSTER.get(target, {}).get("map", "") != location:
		return
	var position: Vector2 = World.room_return(room_id) if target.is_empty() else World.points(location, target)[Rooms.EXIT].pos - Vector2(0, 36)
	begin_threshold(location, target, position, Vector2.DOWN if target.is_empty() else Vector2.UP)

func switch_world(id: String) -> void:
	if state != State.EXPLORE:
		return
	var leaving_inner := Inner.contains(location)
	var portal: Dictionary = Inner.PORTALS[id]
	var origin: Dictionary = portal.inner if leaving_inner else portal.surface
	if location != origin.map or not room_id.is_empty():
		return
	if not portal_open(id):
		if not inner_unlocked():
			tell("这页背后还有图。向菈雅交付表世界的外测报告后，夹页镜才能打开。")
		else:
			tell("另一面的落点还没找到。先从版本档案馆进入里世界，沿路走到这里。")
		return
	begin_fold(portal.surface if leaving_inner else portal.inner)

func enter_inner_world() -> void:
	if state != State.SURFACE_CLEAR or not inner_entry_pending():
		return
	close_menu()
	begin_fold(Inner.PORTALS.fold_archive.inner)

func begin_fold(route: Dictionary) -> void:
	var arrival := "你回到了表世界。"
	if Inner.contains(route.map):
		arrival = "里世界 · " + World.LOCATIONS[route.map].name
		if inner_entry_pending():
			arrival = "里世界 · 过去。这里的夹页镜可以原路返回。下一项勘记在" + expedition.objective().goal + "。"
	begin_threshold(route.map, "", route.spawn, Vector2.UP, arrival)
	audio.sfx("repair")

func begin_threshold(map_id: String, room: String, position: Vector2, direction: Vector2, message: String = "") -> void:
	threshold_target = {"map": map_id, "room": room, "pos": position, "dir": direction, "message": message}
	door_started = clock
	door_duration = FOLD_TIME if map_id != location else DOOR_TIME
	state = State.DOORWAY
	tell("")
	wait_for(door_duration / 2.0, pass_threshold)

func pass_threshold() -> void:
	location = threshold_target.map
	room_id = threshold_target.room
	expedition.refresh_map()
	player = threshold_target.pos
	residents.arrive(location, room_id, player)
	facing = threshold_target.dir
	zone = ""
	reset_trail()
	reset_encounter()
	play_location_music()
	wait_for(door_duration / 2.0, finish_doorway)

func finish_doorway() -> void:
	state = State.EXPLORE
	if location == Inner.ARCHIVE and location not in visited and inner_step == Inner.Step.RECORD:
		village_fx.stage(VillageMotion.Mark.ACCEPT, Inner.TITLE, Inner.objective(inner_step).goal)
	if not threshold_target.message.is_empty():
		tell(threshold_target.message)
	threshold_target.clear()
	mark_visit(true)
	checkpoint()

func play_location_music() -> void:
	audio.play_floor_music(World.LOCATIONS[location].music)

func mark_visit(notify: bool = false) -> void:
	var area := ""
	if location not in visited:
		visited.append(location)
		area = location
	if not room_id.is_empty() and register_atlas_room(room_id):
		area = room_id
	if notify and not area.is_empty():
		show_atlas_registration(area)

func register_atlas_room(id: String) -> bool:
	if id in visited_rooms:
		return false
	visited_rooms.append(id)
	return true

func show_atlas_registration(id: String) -> void:
	atlas_registration = World.LOCATIONS[id].name if id in World.LOCATIONS else Rooms.atlas_name(id)
	atlas_registered_at = clock

func field_objective() -> Dictionary:
	var tracked := expedition.objective()
	if not tracked.site.is_empty() or not expedition.record.track.is_empty():
		return tracked
	# Show local directions to the parallel print quest when the main trail is elsewhere.
	if location in Chronicle.GOALS and chronicle[location] < Chronicle.COMPLETE and (room_id.is_empty() or room_id == Rooms.ARCHIVE):
		return World.field_objective(location, room_id, chapter, inner_step, visited, chronicle)
	return tracked

func read_page() -> void:
	if state != State.READ_BOOK:
		return
	var site := book_site
	close_menu()
	if Rooms.BOOKS[site].has("confirm"):
		if Inner.contains(location):
			interact_inner(site)
		else:
			apply_chronicle(site)

func room_dialogue(line: String, speaker: String) -> void:
	tell(line, speaker)
	if not room_id.is_empty() and not speaker.is_empty():
		open_menu(State.DIALOGUE)

func apply_chronicle(site: String) -> bool:
	var event := Chronicle.interact(location, site, chronicle)
	if event.is_empty():
		return false
	var point: Dictionary = field_points()[site]
	room_dialogue(event.line, site if point.get("actor", false) else "")
	var stage: int = event.get("step", chronicle[location])
	if stage > chronicle[location]:
		var previous: String = Chronicle.objective(location, chronicle).goal
		chronicle[location] = stage
		note_reward = grant_rewards(event.get("loot", {}), event.get("coins", 0))
		var goal: String = Chronicle.objective(location, chronicle).goal
		var mark := VillageMotion.Mark.COMPLETE if location == "press" and stage == Chronicle.COMPLETE else VillageMotion.Mark.PROGRESS
		village_fx.stage(mark, Chronicle.TITLE, goal, previous, note_reward)
		audio.sfx("repair")
		checkpoint()
	return true

func interact_in_field(site: String) -> void:
	if Inner.contains(location):
		interact_inner(site)
		return
	var quest: Dictionary = World.QUEST[chapter]
	if site == quest.site:
		tell(expedition.objective().goal, site if field_points()[site].get("actor", false) else "")
		return
	if apply_chronicle(site):
		return
	match site:
		"steward":
			if inner_entry_pending():
				tell(World.QUEST[World.Chapter.RETURN].line, site)
				open_menu(State.SURFACE_CLEAR)
				return
			var line := "出门前进杂货铺找%s备药。村南的版本档案馆收着最早的外测图，想查旧路可以过去。" % Rooms.STOREKEEPER
			if chronicle.press == Chronicle.COMPLETE:
				line = "试印本挂到村口了。来送货的人顺着图上的小桥走，今天赶在天黑前就到了。"
			elif chapter == World.Chapter.COMPLETE:
				line = "正式版归档了。要找那条没刊出的路，去档案馆广场翻夹页镜。"
			tell(line, site)
		"inn":
			open_menu(State.INN_SERVICE)
		"merchant", "dock_vendor":
			shop_site = site
			village_fx.receipt.clear()
			shop_line = ""
			item_page = 0
			item_selection = 0
			if room_id == Rooms.STORE:
				show_shop_question()
			else:
				open_menu(State.SHOP)
		"relay_host":
			apply_supplies()
			tell("在炉旁坐一会儿。伙伴的体力恢复了，药剂和捕获球也已补齐。", site)
			audio.sfx("coffee")
			checkpoint()
		"apprentice":
			var line: String = field_points()[site].idle
			if bag.ball == 0:
				line = "球袋空了？旅店的%s有留给巡林人的捕获球。下回过桥时再带上。" % Rooms.INNKEEPER
			elif coop.hens > 0:
				line = "我听见鸡窝里有扑扇声了。等窝里亮起一小点金光，就能去取蛋。"
			room_dialogue(line, site)
		"nest":
			visit_nest()
		"farm":
			visit_farm()
		_:
			var spec: Dictionary = field_points()[site]
			var line: String = spec.get("early", "还没有需要检查的东西。") if site == "pump" and chapter == World.Chapter.OASIS else spec.idle
			var speaker := site if spec.get("actor", false) else ""
			room_dialogue(World.resident_line(speaker, line, chapter, chronicle), speaker)

func interact_inner(site: String) -> void:
	if site == "inner_rest":
		apply_supplies()
		tell("在旧巡线营地歇了一会儿。伙伴恢复了体力，基础药剂和捕获球也已补足。")
		audio.sfx("coffee")
		checkpoint()
		return
	if inner_step < Inner.Step.COMPLETE and site == Inner.STEPS[inner_step].site:
		tell(expedition.objective().goal)
		return
	var line: String = field_points()[site].idle
	if site == "inner_tower" and inner_step < Inner.Step.RELAY:
		line = "旧塔的线圈很烫。先去西边打开旁路阀。"
	tell(line)

func check_in() -> void:
	if state != State.INN_SERVICE or room_id != Rooms.INN:
		return
	close_menu()
	apply_supplies()
	tell("床铺都收拾好了。带上药剂和捕获球，再上路吧。", "inn")
	audio.sfx("coffee")
	checkpoint()

func show_observations(zone_id: String) -> void:
	var rows := Encounters.table(zone_id, chapter, inner_step)
	if rows.is_empty():
		return
	observation_zone = zone_id
	observation_page = 0
	observation_rows = rows
	if state == State.EXPLORE:
		open_menu(State.OBSERVATIONS)
	else:
		view.queue_redraw()

func visit_nest() -> void:
	if state != State.EXPLORE or location != Rooms.atlas_parent(Rooms.COOP) or not room_id.is_empty():
		return
	coop_line = ""
	coop_reward = ""
	coop_show_odds = false
	open_menu(State.COOP)
	if register_atlas_room(Rooms.COOP):
		show_atlas_registration(Rooms.COOP)
		checkpoint()

func coop_unlock() -> void:
	if state != State.COOP or cracking_egg():
		return
	var price := Coop.upgrade_price(coop)
	if price == 0 or coins < price:
		return
	var before := coop.duplicate(true)
	coins -= price
	coop.slots += 1
	Coop.start_new_nests(coop, Coop.now())
	coop_reward = ""
	if not checkpoint():
		coop = before
		coins += price
		coop_line = "存档写入失败，铜币已退回。"
		return
	coop_line = "鸡窝升至 Lv.%d，开放新窝，稀有伙伴概率提高。" % coop.slots
	audio.sfx("repair")

func coop_collect(slot: int = -1) -> void:
	if state != State.COOP or cracking_egg():
		return
	var before := coop.duplicate(true)
	var amount := Coop.collect(coop, Coop.now(), slot)
	if amount == 0:
		return
	coop_reward = ""
	if not checkpoint():
		coop = before
		coop_line = "存档写入失败，奶蛋仍留在鸡窝。"
		return
	coop_line = "收好了 %d 枚奶蛋。" % amount
	audio.sfx("select")

func coop_accelerate(target_slot: int = -1) -> void:
	if state != State.COOP or cracking_egg() or coins < Coop.ACCELERATE_PRICE:
		return
	var time := Coop.now()
	var slot := Coop.next_laying_slot(coop, time) if target_slot < 0 else target_slot
	if not Coop.is_laying(coop, slot, time):
		return
	var deadline: int = coop.ready_at[slot]
	coins -= Coop.ACCELERATE_PRICE
	coop.ready_at[slot] = time
	coop_reward = ""
	if not checkpoint():
		coins += Coop.ACCELERATE_PRICE
		coop.ready_at[slot] = deadline
		coop_line = "存档写入失败，铜币已退回。"
		return
	coop_line = "第 %d 窝的奶蛋现在可以取走了。" % (slot + 1)
	audio.sfx("select")

func cracking_egg() -> bool:
	return not coop_reward.is_empty() and clock - egg_cracked_at < DRAW_REVEAL_TIME

func egg_blocker() -> String:
	if cracking_egg():
		return "正在开蛋"
	return "还没有奶蛋" if coop.eggs == 0 else ""

func coop_crack() -> void:
	if state != State.COOP or not egg_blocker().is_empty():
		return
	var id := Supplies.choose_card(Supplies.draw_pool([], Data.SPECIES), rng, Coop.egg_weights(coop))
	var duplicate := member_index(id) >= 0
	var unseen := id not in seen
	coop.eggs -= 1
	if duplicate:
		change_reserve_count(id, 1, 1)
	else:
		add_partner(Data.member(id, 3))
	if not checkpoint():
		coop.eggs += 1
		if duplicate:
			change_reserve_count(id, 1, -1)
		else:
			remove_new_partner(id, unseen)
		coop_reward = ""
		coop_line = "存档写入失败，奶蛋已退回。"
		return
	coop_reward = id
	egg_in_reserve = duplicate
	egg_cracked_at = clock
	var destination := "一星伙伴已加入融合后备。" if duplicate else recruit_destination(id)
	coop_line = "获得 %s。%s" % [Data.creature(id).name, destination]
	focus_catalog(id)
	audio.sfx("win")

func visit_farm() -> void:
	if chapter < Farm.START_CHAPTER:
		tell("等菈雅交代完外测委托，就有一块田留给你。")
	elif not farm.plots[0].open:
		prepare_farm()
		tell(farm_line)

func open_farm_trade() -> void:
	if state != State.SHOP or room_id != Rooms.STORE or chapter < Farm.START_CHAPTER:
		return
	village_fx.receipt.clear()
	if prepare_farm():
		shop_line = ""
		state = State.FARM_TRADE
	else:
		shop_line = farm_line

func prepare_farm() -> bool:
	farm_line = ""
	if farm.plots[0].open:
		return true
	var before := farm.duplicate(true)
	Farm.claim(farm)
	return commit_farm(before, coins, "阿渡留给你一块田和 %d 粒小芽菜种子。" % Farm.START_SEEDS)

func farm_seed_choices() -> Array[int]:
	var choices: Array[int] = []
	for index in range(Farm.CROPS.size()):
		if chapter >= Farm.CROPS[index].chapter and farm.seeds[index] > 0:
			choices.append(index)
	return choices

func current_farm_seed() -> int:
	var choices := farm_seed_choices()
	return farm_seed if choices.is_empty() or farm_seed in choices else choices[0]

func cycle_farm_seed() -> void:
	if state != State.EXPLORE:
		return
	var slot: int = field_points().get(interaction(), {}).get("farm_slot", -1)
	if slot < 0 or Farm.plot_state(farm, slot, chapter, Farm.now()) != Farm.PlotState.EMPTY:
		return
	var choices := farm_seed_choices()
	if choices.size() < 2:
		return
	farm_seed = choices[(choices.find(current_farm_seed()) + 1) % choices.size()]
	view.queue_redraw()

func farm_plot_prompt(slot: int) -> Dictionary:
	var time := Farm.now()
	var status := Farm.plot_state(farm, slot, chapter, time)
	var seed := current_farm_seed()
	var blocker := Farm.plot_blocker(farm, slot, seed, chapter, time, coins)
	var prompt := {"label": blocker, "enabled": blocker.is_empty(), "switch_seed": false}
	if status == Farm.PlotState.LOCKED:
		return prompt
	if not farm.plots[0].open:
		return {"label": "领取田地和种子", "enabled": true, "switch_seed": false}
	var plot: Dictionary = farm.plots[slot]
	if status == Farm.PlotState.GROWING:
		var remaining: int = plot.ready_at - time
		prompt.label = "%s · %02d:%02d" % [Farm.CROPS[plot.crop].name, floori(remaining / 60.0), remaining % 60]
	elif blocker.is_empty():
		match status:
			Farm.PlotState.UNCLEARED:
				prompt.label = "开垦 · %d 铜币" % Farm.PLOTS[slot].price
			Farm.PlotState.EMPTY:
				prompt.label = "播种 %s · 余 %d" % [Farm.CROPS[seed].name, farm.seeds[seed]]
				prompt.switch_seed = farm_seed_choices().size() > 1
			Farm.PlotState.RIPE:
				prompt.label = "收成%s ×%d" % [Farm.CROPS[plot.crop].name, Farm.CROPS[plot.crop].yield]
	return prompt

func work_farm_plot(slot: int) -> void:
	if state != State.EXPLORE or slot < 0 or slot >= Farm.PLOTS.size():
		return
	if field_points().get(interaction(), {}).get("farm_slot", -1) != slot or chapter < Farm.PLOTS[slot].chapter:
		return
	if not farm.plots[0].open:
		visit_farm()
		return
	var time := Farm.now()
	var seed := current_farm_seed()
	var blocker := Farm.plot_blocker(farm, slot, seed, chapter, time, coins)
	if not blocker.is_empty():
		farm_line = blocker
		return
	var before := farm.duplicate(true)
	var before_coins := coins
	var result := Farm.work_plot(farm, slot, seed, chapter, time)
	coins += result.coins
	if commit_farm(before, before_coins, result.line):
		farm_seed = seed
		audio.sfx("select")
	else:
		tell(farm_line)

func _buy_farm_seed(index: int) -> void:
	var before := farm.duplicate(true)
	var before_coins := coins
	var crop: Dictionary = Farm.CROPS[index]
	farm.seeds[index] += 1
	coins -= crop.seed_price
	if commit_farm(before, before_coins, "买到一粒%s种子，花费 %d 铜币。" % [crop.name, crop.seed_price]):
		village_fx.record_trade(clock, crop.name + "种子", before_coins, coins, before.seeds[index], farm.seeds[index], index)
		audio.sfx("select")

func _sell_farm_crop(index: int, amount: int) -> void:
	var before := farm.duplicate(true)
	var before_coins := coins
	var crop: Dictionary = Farm.CROPS[index]
	var payment: int = crop.sale_price * amount
	farm.harvest[index] -= amount
	coins += payment
	if commit_farm(before, before_coins, "卖出 %s ×%d，收到 %d 铜币。" % [crop.name, amount, payment]):
		village_fx.record_trade(clock, crop.name, before_coins, coins, before.harvest[index], farm.harvest[index], index)
		audio.sfx("select")

func commit_farm(before: Dictionary, before_coins: int, line: String) -> bool:
	if checkpoint():
		farm_line = line
		return true
	farm = before
	coins = before_coins
	farm_line = "存档写入失败，田地、库存和铜币已恢复。"
	return false

func grant_rewards(loot: Dictionary, coin_reward: int) -> String:
	var rewards := PackedStringArray()
	for item in loot:
		var amount := mini(loot[item], Data.MAX_STACK - bag[item])
		if amount > 0:
			bag[item] += amount
			rewards.append("%s ×%d" % [Data.ITEMS[item].name, amount])
	var reward_coins := mini(coin_reward, Data.MAX_COINS - coins)
	if reward_coins > 0:
		coins += reward_coins
		rewards.append("%d 铜币" % reward_coins)
	return "获得 " + "、".join(rewards) if not rewards.is_empty() else ""

func complete_chapter(line: String) -> String:
	var quest: Dictionary = World.QUEST[chapter]
	var rewards := grant_rewards(quest.loot, quest.get("coins", 0))
	chapter += 1
	var following: Dictionary = World.QUEST[chapter]
	if chapter == World.Chapter.FOREST:
		village_fx.stage(VillageMotion.Mark.ACCEPT, following.title, following.goal)
	elif quest.title == following.title:
		village_fx.stage(VillageMotion.Mark.PROGRESS, following.title, following.goal, quest.goal, rewards)
	else:
		village_fx.stage(VillageMotion.Mark.COMPLETE, quest.title, line, "", rewards)
	var site: Dictionary = World.points(location)[quest.site]
	tell(line, quest.site if site.get("actor", false) else "")
	audio.sfx("repair")
	note_reward = rewards
	return note_reward

func run_qa() -> void:
	if qa_passed:
		tell("我这显示已通过。拿着回归记录去评审室。", "ruoyu")
	elif not party.any(func(member: Dictionary) -> bool: return member.id != active_member().id):
		tell("我这至少得两种伙伴才能做兼容性测试。再找一位来。", "ruoyu")
	else:
		qa_passed = true
		tell("我这显示是对的。回归通过了，去找杨梓亮提审吧。", "ruoyu")
		audio.sfx("repair")
		checkpoint()

func apply_supplies() -> void:
	Recovery.supply(party, bag)

func member_index(key: String) -> int:
	for i in range(party.size()):
		if Data.member_key(party[i]) == key:
			return i
	return -1

func active_member() -> Dictionary:
	return party[lead]

func carried_members() -> Array[Dictionary]:
	var members: Array[Dictionary] = []
	for id in carried:
		var index := member_index(id)
		if index >= 0:
			members.append(party[index])
	return members

func add_partner(member: Dictionary) -> String:
	if member.id == Coop.HEN:
		if coop.hens >= Coop.SLOT_COUNT:
			return ""
		coop.hens += 1
		Coop.start_new_nests(coop, Coop.now())
	var key := Data.new_member_key(member.id, party)
	member.uid = key
	party.append(member)
	if member.id not in seen:
		seen.append(member.id)
	if carried.size() < Data.CARRY_LIMIT:
		carried.append(key)
	return key

func recruit_destination(id: String) -> String:
	return "已加入随身队伍。" if id in carried else "已收录到图鉴，可在探索时编队。"

func remove_new_partner(key: String, unseen: bool) -> void:
	var removed: Dictionary = party.pop_back()
	carried.erase(key)
	if removed.id == Coop.HEN:
		coop.hens -= 1
		for slot in range(mini(coop.hens, coop.slots), Coop.SLOT_COUNT):
			coop.ready_at[slot] = 0
	if unseen:
		seen.erase(removed.id)

func begin_battle(id: String, level: int, round_index: int = 0, story: bool = false, calibration: bool = false) -> void:
	if state in [State.ENCOUNTER, State.BATTLE_CLOSING, State.FIELD_RETURN]:
		return
	walking = false
	audio.sfx("start")
	var enter := _enter_battle.bind(id, level, round_index, story, calibration)
	if state == State.BATTLE:
		close_battle_page(enter)
	else:
		state = State.ENCOUNTER
		wait_for(ENCOUNTER_TIME, enter)

func _enter_battle(id: String, level: int, round_index: int, story: bool, calibration: bool) -> void:
	knockout_started = -1.0
	capture_sequence = null
	var from_encounter := state == State.ENCOUNTER
	encounter_reveal_until = clock + ENCOUNTER_REVEAL_TIME
	enemy = Data.encounter_member(id, level)
	expedition.prepare_foe(enemy)
	battle_tactics = [{}, {}]
	trial_round = round_index
	chapter_battle = story
	inner_trial = calibration
	meme_guard = false
	partner_guard = ""
	boosts.clear()
	sidestep = Sidestep.READY
	food_feedback = ""
	turn = 0
	state = State.BATTLE
	battle_members.assign([Data.member_key(active_member())])
	walking = false
	capture_hint_pending = from_encounter and zone == "forest" and id in World.WILD.forest.pets and unfamiliar_meadow() and recruit_blocker().is_empty()
	if id in Data.SPECIES and id not in seen:
		seen.append(id)
	var spec := Data.creature(id)
	var name: String = spec.name
	if not expedition.fight.is_empty():
		var chapter_node: Dictionary = Expedition.Book.QUESTS[expedition.fight.id]
		battle_line = chapter_node.title
		battle_detail = chapter_node.action
	elif inner_trial:
		battle_line = "旧印版校验"
		battle_detail = Inner.STEPS[Inner.Step.PRESS].line
	elif story:
		battle_line = World.QUEST[chapter].title
		battle_detail = World.QUEST[chapter].line
	elif meme_battle():
		battle_line = "%s出现了 · %s" % [name, spec.tier]
		battle_detail = spec.intro
	elif trial_round == 0:
		battle_line = "%s从设备后面蹿了出来。" % name if location == "office" else "野生的%s出现了！" % name
		battle_detail = ""
	elif trial_round == 1:
		battle_line = "%s进入回归测试。" % name
		battle_detail = "杨梓亮：先跑两轮回归，看看这个包稳不稳。"
	else:
		battle_line = "%s进入回归测试。" % name
		battle_detail = "杨梓亮：还有最后一个小改动。跑完这轮就好。"
	if capture_hint_pending:
		battle_detail = "它拨开草叶，盯着你手里的捕获球，随时准备跑回去。"
	elif location == "office" and chapter <= World.Chapter.FOREST and party.size() == 1 and recruitable_battle():
		battle_detail = "它还很有精神。等体力降下来，捕获球会更容易奏效。"
	audio.play_floor_music("server")
	wait_for(ENCOUNTER_REVEAL_TIME + 0.06, enable_commands)

func close_battle_page(when_covered: Callable) -> void:
	state = State.BATTLE_CLOSING
	wait_for(BATTLE_CLOSE_TIME, when_covered)

func battle_ink_coverage() -> float:
	match state:
		State.ENCOUNTER:
			return clampf((ENCOUNTER_TIME - timer - ENCOUNTER_CUE_TIME) / (ENCOUNTER_TIME - ENCOUNTER_CUE_TIME - INK_HOLD_TIME), 0.0, 1.0)
		State.BATTLE_CLOSING:
			return clampf((BATTLE_CLOSE_TIME - timer) / (BATTLE_CLOSE_TIME - INK_HOLD_TIME), 0.0, 1.0)
		State.BATTLE:
			return clampf((encounter_reveal_until - clock) / (ENCOUNTER_REVEAL_TIME - INK_HOLD_TIME), 0.0, 1.0)
		State.FIELD_RETURN:
			return clampf(timer / (FIELD_REVEAL_TIME - INK_HOLD_TIME), 0.0, 1.0)
	return 0.0

func can_act() -> bool:
	return state == State.BATTLE and timer == 0.0

func battle_active() -> bool:
	return state in [State.BATTLE, State.BATTLE_CLOSING] or team_in_battle or bag_in_battle

func wild_battle() -> bool:
	return trial_round == 0 and not chapter_battle and not inner_trial and not meme_battle()

func meme_battle() -> bool:
	return expedition.fight.is_empty() and enemy.get("id", "") in Monsters.ROSTER

func recruitable_battle() -> bool:
	return not enemy.is_empty() and (wild_battle() or (meme_battle() and Monsters.can_capture(enemy.id)))

func can_flee() -> bool:
	return wild_battle() or meme_battle()

func tactics_for(member: Dictionary, player_side: bool) -> Dictionary:
	var side: Dictionary = battle_tactics[0 if player_side else 1]
	var key := Data.member_key(member)
	if not side.has(key):
		side[key] = {"heal": false, "focus": false, "charge": 0, "evolution_spent": false, "sidestep": Sidestep.READY}
	return side[key]

func battle_skill(member: Dictionary, slot: int, player_side: bool) -> Dictionary:
	if slot == 1 and member.get("awakened", false) and member.get("evolution_prepared", false):
		if not tactics_for(member, player_side).evolution_spent and Data.Evolution.is_equippable(member.id):
			return Data.Evolution.move(member)
	return Data.skill(member.id, slot, member.get("awakened", false))

func skill_available(member: Dictionary, index: int, player_side: bool) -> bool:
	if index < 0 or index >= Data.skill_count(member):
		return false
	var kind: String = battle_skill(member, index, player_side).get("kind", "")
	if kind in ["heal", "focus"]:
		return not tactics_for(member, player_side)[kind] and (kind != "heal" or member.hp < Data.max_hp(member))
	return true

func next_enemy_skill() -> int:
	var round_number := turn + 1
	if not skill_available(enemy, 1, false):
		return 0
	var favorable := Data.affinity(enemy.id, active_member().id) > 1.0
	var signature := int(round_number % 3 == 0 or (trial_round > 0 and favorable and round_number % 2 == 0))
	if meme_battle() and Monsters.ROSTER[enemy.id].moves.size() > 1:
		signature = Monsters.action(enemy.id, round_number, enemy.hp, Data.max_hp(enemy))
	if signature == 1:
		return 1
	if enemy.hp * 2 <= Data.max_hp(enemy) and skill_available(enemy, 2, false):
		return 2
	if round_number >= 2 and skill_available(enemy, 3, false):
		return 3
	return 0

func attack_damage(move: int) -> int:
	var member := active_member()
	if move < 0 or move >= Data.skill_count(member):
		return 0
	return strike_damage(member, enemy, battle_skill(member, move, true), move, true)

func strike_damage(attacker: Dictionary, defender: Dictionary, action: Dictionary, slot: int, player_side: bool) -> int:
	var tactics := tactics_for(attacker, player_side)
	var number := turn + int(player_side)
	var bonus := int(tactics.charge)
	if player_side and boosts.get(Data.member_key(attacker), 0) > 0:
		bonus += Data.BOOST_POWER
	if player_side and attacker.id == "naiwa" and sidestep == Sidestep.COUNTER:
		bonus += Data.SIDESTEP_DAMAGE
	if not tactics.evolution_spent and Data.Evolution.passive(attacker, slot, number, Data.max_hp(attacker)) == "rhythm":
		bonus += 2 + Data.Evolution.stage(attacker.level)
	var guarded: bool = meme_guard if player_side else partner_guard == Data.member_key(defender)
	var damage := Combat.attack_preview(attacker, defender, action, number, bonus, guarded)
	if not player_side and damage>0 and attacker.has("road_power"):
		return maxi(1,roundi(damage * float(attacker.road_power)))
	return damage

func enable_commands() -> void:
	encounter_reveal_until = 0.0
	anim_side = -1
	hit_side = -1
	if capture_hint_pending and enemy.hp * 4 <= Data.max_hp(enemy) and recruit_blocker().is_empty():
		capture_hint_pending = false
		battle_detail = "它停在草边喘气，已经跑不快了。现在投球最稳。"

func wait_for(seconds: float, step: Callable) -> void:
	timer = seconds
	next_step = step

func attack(move: int) -> void:
	if can_act() and skill_available(active_member(), move, true):
		play_attack(true, move)

func can_sidestep() -> bool:
	return can_act() and active_member().id == "naiwa" and sidestep == Sidestep.READY

func use_sidestep() -> void:
	if not can_sidestep():
		return
	sidestep = Sidestep.ARMED
	enable_commands()
	battle_line = "奶蛙使出了闪身步！"
	battle_detail = "它盯住对手，准备横向跨步。"
	audio.sfx("select")
	wait_for(0.48, enemy_turn)

func play_attack(player_turn: bool, move: int) -> void:
	var attacker: Dictionary = active_member() if player_turn else enemy
	var action := battle_skill(attacker, move, player_turn)
	anim_action = action
	anim_side = 0 if player_turn else 1
	anim_move = move
	striking = false
	hit_side = -1
	battle_line = "%s使出了%s！" % [Data.member_name(attacker), action.name]
	battle_detail = action.get("cue", "")
	wait_for(WINDUP, strike.bind(player_turn, move, action))

func strike(player_turn: bool, move: int, action: Dictionary) -> void:
	striking = true
	var attacker: Dictionary = active_member() if player_turn else enemy
	var defender: Dictionary = enemy if player_turn else active_member()
	var kind: String = action.get("kind", "")
	var tactics := tactics_for(attacker, player_turn)
	var route: String = action.get("evolution", "")
	var passive := "" if tactics.evolution_spent else Data.Evolution.passive(attacker, move, turn + int(player_turn), Data.max_hp(attacker))
	if kind in ["heal", "focus"]:
		tactics[kind] = true
		if kind == "heal":
			var recovery := mini(Data.heal_power(attacker), Data.max_hp(attacker) - int(attacker.hp))
			attacker.hp += recovery
			battle_detail = "回复 %d 点体力。" % recovery
		else:
			tactics.charge = Data.focus_power(attacker)
			battle_detail = "蓄势就绪，下次命中额外造成 %d 点伤害。" % tactics.charge
		audio.sfx("select")
		wait_for(STRIKE, resolve_strike.bind(player_turn))
		return
	if action.get("kind", "") == "guard":
		raise_guard(player_turn, Data.member_key(attacker))
		battle_detail = "护盾就位，下一次承受的伤害减半。"
		if route == "brace" or passive == "guard_mend":
			tactics.evolution_spent = true
			recover_evolution(attacker, 3 + Data.Evolution.stage(attacker.level))
		audio.sfx("select")
		wait_for(STRIKE, resolve_strike.bind(player_turn))
		return
	if not player_turn and sidestep == Sidestep.ARMED:
		if not route.is_empty():
			tactics.evolution_spent = true
		sidestep = Sidestep.DODGING
		hit_damage = 0
		battle_line = "奶蛙横跨一步，躲过了攻击！"
		battle_detail = "奶蛙的下一次攻击伤害 +%d。" % Data.SIDESTEP_DAMAGE
		audio.sfx("select")
		wait_for(STRIKE, resolve_strike.bind(false))
		return
	var hit_guard: bool = meme_guard if player_turn else partner_guard == Data.member_key(defender)
	var damage := strike_damage(attacker, defender, action, move, player_turn)
	tactics.charge = 0
	hit_damage = mini(defender.hp, damage)
	if player_turn:
		meme_guard = false
	elif hit_guard:
		partner_guard = ""
	var attacker_key := Data.member_key(attacker)
	if player_turn and boosts.get(attacker_key, 0) > 0:
		boosts[attacker_key] -= 1
	if player_turn and attacker.id == "naiwa" and sidestep == Sidestep.COUNTER:
		sidestep = Sidestep.SPENT
	defender.hp -= hit_damage
	hit_side = 1 if player_turn else 0
	if defender.hp == 0:
		knockout_started = clock
	battle_detail = "造成 %d 点伤害。" % hit_damage
	if not route.is_empty() or not passive.is_empty():
		tactics.evolution_spent = true
		if route == "patch" or passive == "mend":
			recover_evolution(attacker, (4 if route == "patch" else 3) + Data.Evolution.stage(attacker.level))
		if passive == "rhythm":
			battle_detail += " %s发动。" % Data.Evolution.form(attacker.id).move
	if hit_guard:
		battle_detail += " 护盾已消耗。"
	if action.get("kind", "") == "element":
		var affinity: float = Data.affinity(attacker.id, defender.id)
		if affinity > 1.0:
			battle_detail += " 属性克制！"
		elif affinity < 1.0:
			battle_detail += " 对方抵抗了这次攻击。"
	if attacker.id in Monsters.ROSTER:
		apply_skill_effects(attacker, action, (turn + 1) if player_turn else turn, player_turn)
	audio.sfx("hit" if player_turn else "hurt")
	wait_for(STRIKE, resolve_strike.bind(player_turn))

func skill_damage(attacker: Dictionary, defender: Dictionary, action: Dictionary, round_number: int) -> int:
	return Combat.skill_damage(attacker, defender, action, round_number)

func recover_evolution(attacker: Dictionary, amount: int) -> void:
	var recovery := mini(amount, Data.max_hp(attacker) - int(attacker.hp))
	attacker.hp += recovery
	if recovery > 0:
		battle_detail += " 回复 %d 点体力。" % recovery

func raise_guard(player_turn: bool, attacker_id: String) -> void:
	if player_turn:
		partner_guard = attacker_id
	else:
		meme_guard = true

func apply_skill_effects(attacker: Dictionary, action: Dictionary, round_number: int, player_turn: bool) -> void:
	var recovery := 0
	if action.has("recover"):
		recovery = mini(int(action.recover) + Data.skill_grade(attacker) - 1, Data.max_hp(attacker) - attacker.hp)
	if recovery > 0:
		attacker.hp += recovery
		battle_detail += " 出招者回复 %d 点体力。" % recovery
	var recoil := mini(action.get("recoil", 0), attacker.hp - 1)
	if recoil > 0:
		attacker.hp -= recoil
		battle_detail += " 出招者反震损失 %d 点体力。" % recoil
	var cycle: int = action.get("guard_every", 0)
	if (round_number == 1 and action.get("first_guard", false)) or (cycle > 0 and round_number % cycle == 0):
		raise_guard(player_turn, Data.member_key(attacker))
		battle_detail += " 出招者护盾就位。"

func resolve_strike(player_turn: bool) -> void:
	enable_commands()
	if sidestep == Sidestep.DODGING:
		sidestep = Sidestep.COUNTER
	var defender: Dictionary = enemy if player_turn else active_member()
	if defender.hp == 0:
		# The first poses overlap the hit. Keep this fighter on screen through the landing.
		var remaining := knockout_started + Knockout.duration(defender.id) - clock
		wait_for(maxf(0.10, remaining), defeat_enemy if player_turn else handle_knockout)
	elif player_turn:
		wait_for(0.22, enemy_turn)

func enemy_turn() -> void:
	capture_sequence = null
	var move := next_enemy_skill()
	turn += 1
	play_attack(false, move)

func defeat_enemy() -> void:
	var spec := Data.creature(enemy.id)
	var repeated: bool = meme_battle() and enemy.id in meme_cleared
	var base_xp := 6 + int(enemy.level)
	var xp: int = base_xp if repeated else spec.get("xp", base_xp)
	if not expedition.fight.is_empty(): xp = Expedition.FIXED_XP[Expedition.Book.QUESTS[expedition.fight.id].ch - 1]
	var growth := award_battle_growth(xp)
	battle_line = "%s倒下了。" % spec.name
	battle_detail = "%s  ＋%d 经验" % [Data.member_name(active_member()), xp] + growth
	audio.sfx("win")
	if not expedition.fight.is_empty():
		var result := expedition.win()
		battle_line = "勘路交战胜利"
		battle_detail = result + growth
		wait_for(1.40, end_battle.bind(result))
	elif inner_trial:
		var task: Dictionary = Inner.STEPS[Inner.Step.PRESS]
		var reward := grant_rewards(task.loot, task.coins)
		inner_step = Inner.Step.COMPLETE
		village_fx.stage(VillageMotion.Mark.COMPLETE, Inner.TITLE, "未刊路线已入档。", "", reward)
		battle_line = "里世界通关 · " + Inner.TITLE
		battle_detail = reward + growth
		wait_for(1.40, end_battle.bind(task.win, "", reward))
	elif meme_battle():
		var reward := grant_rewards({}, 5 + int(enemy.level) * 2) if repeated else complete_meme_encounter(enemy.id)
		if not reward.is_empty():
			battle_detail += "  ·  " + reward
		wait_for(1.40, end_battle.bind("击退了%s。" % spec.name if repeated else "梗怪调查完成 · %s" % spec.name, "", reward))
	elif chapter_battle:
		var quest: Dictionary = World.QUEST[chapter]
		var reward := complete_chapter(quest.win)
		battle_line = "完成 · %s" % quest.title
		battle_detail = reward + "  ·  ＋%d 经验" % xp + growth
		wait_for(1.40, end_battle.bind(note, note_speaker, reward))
	elif trial_round == 1:
		wait_for(1.05, begin_battle.bind("ember", 5, 2))
	else:
		var result := battle_line
		var speaker := ""
		if trial_round == 2:
			released = true
			battle_line = "构建通过提审！"
			battle_detail = "好吧，这版过了。毅川，今天准时下班。"
			result = battle_detail
			speaker = "yang"
		else:
			var reward := 5 + int(enemy.level) * 2
			coins = mini(Data.MAX_COINS, coins + reward)
			battle_detail += "  ·  ＋%d 铜币" % reward
		wait_for(1.20, end_battle.bind(result, speaker))

func handle_knockout() -> void:
	var fallen := Data.member_name(active_member())
	for i in range(party.size()):
		if Data.member_key(party[i]) in carried and party[i].hp > 0:
			lead = i
			mark_battle_member()
			battle_line = "%s倒下了。%s接替出战！" % [fallen, Data.member_name(party[i])]
			battle_detail = "选择接下来的行动。"
			wait_for(0.85, enable_commands)
			return
	battle_line = "队伍撑不住了。伙伴们需要休息。"
	audio.sfx("dead")
	recovery_notice = ""
	save_pending_defeat()
	wait_for(1.15, close_battle_page.bind(show_defeat_choices))

func save_pending_defeat() -> bool:
	mark_visit()
	var progress := progress_snapshot()
	progress["defeated"] = true
	if write_progress(progress, rewind_record):
		return true
	recovery_notice = "战败记录写入失败。选择救援或回档时会重新保存。"
	return false

func show_defeat_choices() -> void:
	state = State.DEFEAT
	dialogue.clear()
	rewind_rows.clear()
	rewind_page = 0
	view.queue_redraw()

func review_rewind() -> void:
	if state != State.DEFEAT or rewind_record.is_empty():
		return
	rewind_rows = Recovery.comparison(progress_snapshot(), rewind_record.progress)
	rewind_page = 0
	recovery_notice = ""
	state = State.REWIND_REVIEW
	view.queue_redraw()

func turn_rewind_page(step: int) -> void:
	if state == State.REWIND_REVIEW:
		rewind_page = clampi(rewind_page + step, 0, maxi(0, ceili(float(rewind_rows.size()) / Recovery.ROWS_PER_PAGE) - 1))
		view.queue_redraw()

func settle_defeat(rewind: bool) -> void:
	if (rewind and state != State.REWIND_REVIEW) or (not rewind and state != State.DEFEAT):
		return
	var next: Dictionary
	var message: String
	var speaker := ""
	if rewind:
		next = rewind_record.progress.duplicate(true)
		message = "已读回%s的%s。队伍、背包和委托已恢复。" % [Recovery.place(rewind_record), Recovery.KIND_NAMES[rewind_record.kind]]
	else:
		var cost := Recovery.fee(coins)
		next = Recovery.rescue(progress_snapshot())
		var charge := "本次救援免费" if cost == 0 else "支付了 %d 枚铜币，剩余 %d 枚" % [cost, next.coins]
		message = "在%s醒来。%s。伙伴体力和基础补给已恢复。" % [Recovery.camp_name(location), charge]
		speaker = "jiahao" if location == "office" else ("inn" if not Inner.contains(location) else "")
	if not write_progress(next, rewind_record):
		recovery_notice = "结算未写入，铜币和回档记录均已保留。请重试。"
		view.queue_redraw()
		return
	if rewind:
		wildlife = Wildlife.new()
	recovery_notice = ""
	rewind_rows.clear()
	menu_origin = State.EXPLORE
	var arrived: String = next.location if next.room.is_empty() else next.room
	var registered := not rewind and not atlas_registered(arrived)
	facing = Vector2.UP if next.location == Inner.ARCHIVE else Vector2.DOWN
	restore_progress(next)
	if registered:
		show_atlas_registration(arrived)
	_return_to_field(message, speaker, "", false)

func catch_chance() -> int:
	return Combat.catch_chance(enemy, meme_battle()) if not enemy.is_empty() else 0

func recruit_blocker() -> String:
	if not recruitable_battle():
		return "不可捕获"
	if enemy.id == Coop.HEN and coop.hens >= Coop.SLOT_COUNT:
		return "奶鸡位已满"
	return "捕获球用完了" if bag.ball <= 0 else ""

func recruit() -> void:
	if not can_act() or not recruit_blocker().is_empty():
		return
	bag.ball -= 1
	capture_sequence = Capture.new(dialogue.reduced_motion)
	battle_line = "投出了宠物捕获球！"
	battle_detail = "捕获率 %d%%" % catch_chance()
	wait_for(capture_sequence.suspense_duration(), resolve_recruit)

func resolve_recruit() -> void:
	var name: String = Data.creature(enemy.id).name
	var caught := rng.randi_range(1, 100) <= catch_chance()
	capture_sequence.reveal(caught)
	if caught:
		var member: Dictionary = enemy.duplicate()
		member.hp = maxi(member.hp, ceili(Data.max_hp(member) / 2.0))
		var key := add_partner(member)
		var destination := recruit_destination(key)
		if member.id == Coop.HEN:
			destination += "鸡窝已登记 %d / %d 只。" % [coop.hens, Coop.SLOT_COUNT]
		battle_line = "%s被捕获！%s" % [name, destination]
		battle_detail = "出战伙伴  ＋6 经验" + gain_xp(6)
		var reward := ""
		if meme_battle():
			reward = complete_meme_encounter(member.id)
			focus_catalog(key)
		if not reward.is_empty():
			battle_detail += "  ·  " + reward
		audio.sfx("capture_seal")
		var result := "鸡窝已登记 %d 只奶鸡。回归档村可以查看产蛋。" % coop.hens if member.id == Coop.HEN else battle_line
		wait_for(Capture.SEAL_TIME, end_battle.bind(result, "", reward))
	else:
		battle_line = "%s从捕获球里跳了出来。" % name
		battle_detail = "继续削弱它可以提高捕获率。"
		audio.sfx("capture_escape")
		wait_for(Capture.ESCAPE_TIME, enemy_turn)

func complete_meme_encounter(id: String) -> String:
	if id in meme_cleared:
		return ""
	meme_cleared.append(id)
	var spec: Dictionary = Monsters.ROSTER[id]
	return grant_rewards(spec.loot, spec.coins)

func flee() -> void:
	if can_act() and can_flee():
		end_battle("暂时撤出调查。可以回来再次挑战。" if meme_battle() else "你带着伙伴脱离了战斗。")

func gain_xp(amount: int) -> String:
	var member := active_member()
	var previous_count := Data.skill_count(member)
	if not Data.apply_xp(member, amount):
		return ""
	return " · 升至 Lv.%d" % member.level + Data.learned_skills(member, previous_count)

func mark_battle_member() -> void:
	var id := Data.member_key(active_member())
	if id not in battle_members:
		battle_members.append(id)

func award_battle_growth(amount: int) -> String:
	if amount <= 0:
		return ""
	var notes := PackedStringArray()
	var current := Data.member_key(active_member())
	for id in battle_members:
		var member: Dictionary = party[member_index(id)]
		var was_ready := Data.can_awaken(member)
		member.wins = mini(Data.AWAKEN_WINS, member.get("wins", 0) + 1)
		var xp := amount if id == current else maxi(1, floori(amount / 2.0))
		var previous_count := Data.skill_count(member)
		if Data.apply_xp(member, xp):
			notes.append("%s Lv.%d" % [Data.member_name(member), member.level] + Data.learned_skills(member, previous_count))
		if not was_ready and Data.can_awaken(member):
			notes.append("%s可觉醒" % Data.member_name(member))
	return " · " + "、".join(notes) if not notes.is_empty() else ""

func end_battle(result: String, speaker: String = "", reward: String = "") -> void:
	if state == State.BATTLE:
		close_battle_page(_return_to_field.bind(result, speaker, reward))

func _return_to_field(result: String, speaker: String = "", reward: String = "", persist: bool = true) -> void:
	state = State.FIELD_RETURN
	knockout_started = -1.0
	capture_sequence = null
	trial_round = 0
	chapter_battle = false
	inner_trial = false
	meme_guard = false
	partner_guard = ""
	boosts.clear()
	sidestep = Sidestep.READY
	capture_hint_pending = false
	enable_commands()
	enemy.clear()
	reset_encounter(true)
	tell(result, speaker)
	note_reward = reward
	play_location_music()
	if persist:
		checkpoint()
	wait_for(FIELD_REVEAL_TIME, _resume_field)

func _resume_field() -> void:
	state = State.EXPLORE

func toggle_bag() -> void:
	if state == State.BAG:
		if field_book_active():
			cancel()
		else:
			close_menu()
	elif state == State.EXPLORE or (field_book_active() and state in [State.CARRY, State.TEAM]):
		show_book(State.BAG)
	elif can_act():
		prepare_pack_items()
		open_menu(State.BAG)

func prepare_pack_items() -> void:
	item_page = 0
	item_selection = 0
	pack_notice = ""

func book_section() -> State:
	if state == State.ITEM_USE:
		return item_use_origin
	if state == State.FUSION:
		return fusion_origin
	return state

func field_book_active() -> bool:
	return menu_origin == State.EXPLORE and book_section() in BOOK_SECTIONS

func show_book(target: State, slot := -1) -> void:
	var previous := state
	var opening := previous == State.EXPLORE
	if previous == target or (not opening and (not field_book_active() or state != book_section())):
		return
	match target:
		State.BAG:
			prepare_pack_items()
		State.CARRY:
			if previous != State.TEAM or member_index(pet_selected) < 0:
				carried_slot = slot if slot >= 0 and slot < carried.size() else maxi(0, carried.find(Data.member_key(active_member())))
				focus_pet(carried[carried_slot])
			pack_notice = ""
		State.TEAM:
			catalog_return = previous
			if catalog_selected not in catalog_page():
				select_catalog_slot(0)
	last_book_section = target
	if opening:
		open_menu(target)
		view.pet_panels.begin_cover(target, true)
	else:
		state = target
		view.pet_panels.begin_turn(previous, target)
	view.queue_redraw()

func advance_book() -> void:
	var animation = view.pet_panels.turn
	var motion: int = animation.motion
	if motion == BookTurn.Motion.NONE or animation.playing():
		return
	animation.stop()
	match motion:
		BookTurn.Motion.CLOSE_COVER:
			close_menu()
		BookTurn.Motion.CLOSE_INSERT:
			if state == State.ITEM_USE:
				finish_item_use()
			elif state == State.FUSION:
				state = fusion_origin
	if book_back_queued:
		book_back_queued = false
		cancel()

func open_menu(target: State) -> void:
	menu_origin = state
	state = target
	view.queue_redraw()

func close_menu() -> void:
	view.pet_panels.turn.stop()
	book_back_queued = false
	state = menu_origin
	menu_origin = State.EXPLORE
	view.queue_redraw()

func item_rows() -> Array:
	if bag_in_battle:
		return Data.BATTLE_ITEMS
	if item_page == 1:
		return Data.FOOD_ITEMS
	return World.SHOPS[shop_site].gear if shop_state() == State.SHOP else Data.GEAR_ITEMS

func set_item_page(index: int) -> void:
	if state == State.FARM_TRADE:
		state = State.SHOP
		shop_line = ""
		village_fx.receipt.clear()
	if state in [State.BAG, State.SHOP] and not bag_in_battle:
		var page := clampi(index, 0, 1)
		if page != item_page:
			item_page = page
			item_selection = 0
			shop_line = ""
			village_fx.receipt.clear()
		view.queue_redraw()

func can_use_item(id: String, in_battle: bool) -> bool:
	return item_blocker(id, in_battle).is_empty()

func item_blocker(id: String, in_battle: bool) -> String:
	if party.is_empty() or not Data.ITEMS.has(id):
		return "当前无法使用"
	return Supplies.item_blocker(id, bag[id], item_target(), carried_members(), boosts, in_battle)

func item_target() -> Dictionary:
	if state == State.ITEM_USE and not bag_in_battle:
		var index := member_index(bag_target)
		if index >= 0:
			return party[index]
	return active_member()

func begin_item_use(id: String = "") -> void:
	if state == State.BAG:
		if id not in item_rows():
			return
		bag_target = Data.member_key(active_member())
		roster_page = 0
	elif state == State.CARRY and not team_in_battle:
		bag_target = Data.member_key(selected_pet())
		id = ""
	else:
		return
	item_use_origin = state
	pending_item = id
	pack_notice = ""
	state = State.ITEM_USE
	if field_book_active():
		view.pet_panels.begin_insert(true)
	view.queue_redraw()

func choose_item_target(index: int) -> void:
	if state == State.ITEM_USE and item_use_origin == State.BAG and not bag_in_battle and index >= 0 and index < party.size():
		bag_target = Data.member_key(party[index])
		view.queue_redraw()

func choose_pet_item(index: int) -> void:
	if state == State.ITEM_USE and item_use_origin == State.CARRY and index >= 0 and index < PET_ITEMS.size():
		pending_item = PET_ITEMS[index]
		view.queue_redraw()

func close_item_use() -> void:
	if state == State.ITEM_USE and (not field_book_active() or not view.pet_panels.begin_insert(false)):
		finish_item_use()

func finish_item_use() -> void:
	pending_item = ""
	state = item_use_origin
	view.queue_redraw()

func purchase_blocker(id: String) -> String:
	return Supplies.purchase_blocker(id, bag[id], coins)

func use_item(id: String) -> void:
	var in_battle := battle_active()
	if (state != State.ITEM_USE and not can_act()) or not can_use_item(id, in_battle):
		return
	if state == State.ITEM_USE and id != pending_item:
		return
	var before: Array = [] if in_battle else party.duplicate(true)
	var result := Supplies.apply_item(id, item_target(), carried_members(), boosts, in_battle)
	bag[id] -= 1
	if not in_battle and not checkpoint():
		for index in range(party.size()):
			party[index].assign(before[index])
		bag[id] += 1
		pack_notice = "存档写入失败，道具和宠物状态已恢复。"
		view.queue_redraw()
		return
	audio.sfx("coffee" if id in ["supply", "boost", "meal", "soda"] else "repair")
	if state == State.ITEM_USE:
		close_item_use()
		pack_notice = "%s  %s 剩 ×%d" % [result.line, Data.ITEMS[id].name, bag[id]]
		if in_battle:
			close_menu()
	if in_battle:
		battle_line = result.line
		battle_detail = "下一次攻击伤害 +%d。" % Data.BOOST_POWER if result.attack_bonus else "使用了%s。" % Data.ITEMS[id].name
		wait_for(0.68, enemy_turn)
	else:
		tell(result.line)
	if id in Data.FOOD_ITEMS:
		food_feedback = id
		food_started = clock

func food_frame() -> int:
	var elapsed := clock - food_started
	if food_feedback.is_empty() or elapsed >= FOOD_ANIMATION_TIME:
		return -1
	return (4 if food_feedback == "soda" else 0) + mini(3, int(elapsed * 3.1))

func pick_item(index: int) -> void:
	if state == State.SHOP:
		request_trade(Trade.ITEM, index)
	elif state == State.BAG and index >= 0 and index < item_rows().size():
		item_selection = index
		begin_item_use(item_rows()[index])

func shop_state() -> State:
	return pending_trade.origin if state == State.TRADE_CONFIRM else state

func show_shop_question(reveal_immediately := false) -> void:
	if state == State.EXPLORE:
		open_menu(State.SHOP_SERVICES)
		view.shop_counter.begin_focus()
	else:
		state = State.SHOP_SERVICES
	tell("")
	dialogue.begin(Rooms.STOREKEEPER, "你想做点什么？", "", reveal_immediately)

func open_shop_trade() -> void:
	if dialogue.shop_choices_ready():
		dialogue.clear()
		state = State.SHOP
		view.queue_redraw()

func trade_offer(kind: Trade, index: int) -> Dictionary:
	if kind == Trade.ITEM:
		var rows := item_rows()
		if shop_state() != State.SHOP or index < 0 or index >= rows.size():
			return {}
		var id: String = rows[index]
		var item: Dictionary = Data.ITEMS[id]
		return {"name": item.name, "id": id, "amount": 1, "total": item.price, "blocker": purchase_blocker(id)}
	if shop_state() != State.FARM_TRADE or index < 0 or index >= Farm.CROPS.size():
		return {}
	var crop: Dictionary = Farm.CROPS[index]
	if kind == Trade.SEED:
		return {"name": crop.name + "种子", "amount": 1, "total": crop.seed_price,
			"blocker": Farm.buy_blocker(farm, index, chapter, coins)}
	var available := Farm.sellable(farm, index, coins)
	var blocker := ""
	if chapter < crop.chapter:
		blocker = Farm.REQUIREMENTS[crop.chapter]
	elif available <= 0:
		blocker = "钱袋装不下了。" if farm.harvest[index] > 0 else "收成袋里没有这种作物。"
	var amount := available if kind == Trade.CROP_BATCH else mini(1, available)
	return {"name": crop.name, "amount": amount, "total": amount * int(crop.sale_price), "blocker": blocker}

func trade_notice(message: String) -> void:
	if state == State.FARM_TRADE:
		farm_line = message
	else:
		shop_line = message
	view.queue_redraw()

func request_trade(kind: Trade, index: int) -> void:
	if state not in [State.SHOP, State.FARM_TRADE]:
		return
	var offer := trade_offer(kind, index)
	if offer.is_empty():
		return
	if kind == Trade.ITEM:
		item_selection = index
	village_fx.receipt.clear()
	trade_notice(offer.blocker)
	if not offer.blocker.is_empty():
		return
	pending_trade = {"origin": state, "kind": kind, "index": index, "offer": offer}
	state = State.TRADE_CONFIRM
	view.buttons.clear()
	pad.focus_context = ""

func close_trade_confirmation() -> void:
	state = pending_trade.origin
	pending_trade.clear()
	view.queue_redraw()

func confirm_trade() -> void:
	if state != State.TRADE_CONFIRM:
		return
	var kind: Trade = pending_trade.kind
	var index: int = pending_trade.index
	var offer: Dictionary = pending_trade.offer
	var current := trade_offer(kind, index)
	close_trade_confirmation()
	if current != offer:
		var blocker: String = current.get("blocker", "")
		trade_notice("交易条件有变，请重新确认。" if blocker.is_empty() else blocker)
		return
	match kind:
		Trade.ITEM: _buy_shop_item(offer.id)
		Trade.SEED: _buy_farm_seed(index)
		Trade.CROP, Trade.CROP_BATCH: _sell_farm_crop(index, offer.amount)

func _buy_shop_item(id: String) -> void:
	var price: int = Data.ITEMS[id].price
	coins -= price
	bag[id] += 1
	if not checkpoint():
		coins += price
		bag[id] -= 1
		shop_line = "存档写入失败，本次购买已取消。"
		return
	shop_line = "已买下 %s ×1。" % Data.ITEMS[id].name
	village_fx.record_trade(clock, Data.ITEMS[id].name, coins + price, coins, bag[id] - 1, bag[id])
	audio.sfx("select")

func open_draw() -> void:
	if room_id == Rooms.STORE and dialogue.shop_choices_ready():
		dialogue.clear()
		village_fx.receipt.clear()
		draw_line = ""
		draw_opened_at = clock
		state = State.DRAW
		view.queue_redraw()

func draw_pool() -> Dictionary:
	return Supplies.draw_pool(party)

func draw_weight(pool: Dictionary) -> int:
	return Supplies.draw_weight(pool)

func draw_count(pool: Dictionary) -> int:
	var count := 0
	for group: Array in pool.values():
		count += group.size()
	return count

func draw_blocker(count: int, available: int) -> String:
	if available == 0:
		return "伙伴已募集齐"
	if available < count:
		return "仅剩 %d 位可募集" % available
	var shortfall := count * Data.DRAW_PRICE - coins
	return "还差 %d 铜币" % shortfall if shortfall > 0 else ""

func draw_in_progress() -> bool:
	return (not draw_result.is_empty() or not draw_batch_results.is_empty()) and clock - draw_started < view.recruit_folio.reveal.duration

func drawing_card() -> bool:
	return draw_in_progress() or (clock < draw_input_until and (not draw_result.is_empty() or not draw_batch_results.is_empty()))

func finish_draw_reveal() -> void:
	if state != State.DRAW or not draw_in_progress():
		return
	var reveal: RecruitReveal = view.recruit_folio.reveal
	draw_started = clock - reveal.duration - 0.001
	draw_input_until = maxf(draw_input_until, clock + 0.22)
	reveal.begin_audio(audio, true)
	view.queue_redraw()

func confirm_selection() -> void:
	if state == State.EXPLORE:
		interact()
		return
	if state == State.WAYPOINT and waypoint_picker_open:
		select_waypoint(waypoint_selection)
		return
	if state == State.DRAW and clock < draw_input_until:
		return
	view.confirm_focus()

func draw_partner(count: int = 1) -> void:
	if state != State.DRAW or room_id != Rooms.STORE or drawing_card() or not draw_batch_results.is_empty():
		return
	if count != 1 and count != Data.DRAW_BATCH_SIZE:
		return
	var pool := draw_pool()
	if not draw_blocker(count, draw_count(pool)).is_empty():
		return
	var results: Array[String] = []
	for i in count:
		var id := Supplies.choose_card(pool, rng)
		if id.is_empty():
			return
		results.append(id)
		pool[Data.rarity(id)].erase(id)
	if count == 1:
		award_card(results[0])
	elif save_recruitment(results):
		draw_result = ""
		draw_batch_results.assign(results)
		begin_draw_reveal(results)

func save_recruitment(results: Array[String]) -> bool:
	var original_count := party.size()
	var original_seen := seen.duplicate()
	for id in results:
		if add_partner(Data.member(id, 3)).is_empty():
			break
	if party.size() == original_count + results.size():
		var charge := results.size() * Data.DRAW_PRICE
		coins -= charge
		if checkpoint():
			return true
		coins += charge
		draw_line = "存档写入失败，本次铜币已退回。"
	else:
		draw_line = "本次募集未完成。"
	while party.size() > original_count:
		remove_new_partner(Data.member_key(party.back()), false)
	seen.assign(original_seen)
	draw_result = ""
	draw_batch_results.clear()
	view.recruit_folio.reveal.clear()
	draw_input_until = 0.0
	return false

func award_card(id: String) -> void:
	if not save_recruitment([id]):
		return
	draw_batch_results.clear()
	draw_result = id
	focus_catalog(id)
	begin_draw_reveal([id])

func begin_draw_reveal(ids: Array[String]) -> void:
	var reveal: RecruitReveal = view.recruit_folio.reveal
	reveal.prepare(ids)
	draw_started = clock - reveal.duration - 0.001 if dialogue.reduced_motion else clock
	draw_input_until = clock + 0.54
	draw_line = ""
	reveal.begin_audio(audio, dialogue.reduced_motion)
	view.queue_redraw()

func open_draw_catalog(index: int) -> void:
	if state != State.DRAW or drawing_card():
		return
	var id := draw_result
	if index >= 0 and index < draw_batch_results.size():
		id = draw_batch_results[index]
	if not id.is_empty():
		open_menu(State.TEAM)
		focus_catalog(id)

func focus_catalog(id: String) -> void:
	var key := id if catalog_filter == Catalog.PARTY else id.get_slice("@", 0)
	var index := catalog_rows().find(key)
	if index < 0:
		catalog_filter = Catalog.ALL
		key = id.get_slice("@", 0)
		index = catalog_rows().find(key)
	if index < 0:
		return
	@warning_ignore("integer_division")
	team_page = index / Data.TEAM_PAGE_SIZE
	catalog_selected = key

func catalog_rows() -> Array:
	var species := CatalogOrder.species_in_order(catalog_sort)
	match catalog_filter:
		Catalog.PARTY:
			if catalog_sort == CatalogOrder.Sort.DEFAULT:
				return party.map(func(member: Dictionary) -> String: return Data.member_key(member))
			var by_species := {}
			for member in party:
				var members: Array = by_species.get_or_add(member.id, [])
				members.append(Data.member_key(member))
			var rows := []
			for id in species:
				if by_species.has(id):
					rows.append_array(by_species[id])
			return rows
		Catalog.SEEN:
			return species.filter(func(id: String) -> bool: return id in seen)
	return species

func catalog_page(page := -1) -> Array:
	var first := (team_page if page < 0 else page) * Data.TEAM_PAGE_SIZE
	return catalog_rows().slice(first, first + Data.TEAM_PAGE_SIZE)

func set_catalog_filter(filter: int) -> void:
	if state != State.TEAM or filter < Catalog.ALL or filter > Catalog.SEEN or catalog_filter == filter:
		return
	catalog_filter = filter as Catalog
	team_page = 0
	select_catalog_slot(0)

func set_catalog_sort(order: int) -> void:
	if state != State.TEAM or order < CatalogOrder.Sort.DEFAULT or order > CatalogOrder.Sort.NAME or catalog_sort == order:
		return
	catalog_sort = order as CatalogOrder.Sort
	team_page = 0
	select_catalog_slot(0)

func select_catalog_slot(slot: int) -> void:
	var rows := catalog_page()
	if slot >= 0 and slot < rows.size():
		catalog_selected = rows[slot]
	else:
		catalog_selected = ""
	view.queue_redraw()

func can_set_lead(id: String) -> bool:
	var index := member_index(id)
	return menu_origin != State.DRAW and index >= 0 and index != lead and party[index].hp > 0

func toggle_team() -> void:
	if state == State.TEAM:
		if field_book_active() and catalog_return in [State.BAG, State.CARRY]:
			show_book(catalog_return)
		else:
			cancel()
	elif state == State.EXPLORE or (field_book_active() and state in [State.BAG, State.CARRY]):
		show_book(State.TEAM)

func choose_follower() -> void:
	if state != State.EXPLORE or carried.size() >= Data.CARRY_LIMIT:
		return
	show_book(State.TEAM)
	catalog_filter = Catalog.PARTY
	for member in party:
		var key := Data.member_key(member)
		if key not in carried:
			focus_catalog(key)
			return
	focus_catalog(Data.member_key(active_member()))

func toggle_carried(slot: int = -1) -> void:
	if state == State.CARRY:
		cancel()
	elif state == State.EXPLORE or (field_book_active() and state in [State.BAG, State.TEAM]):
		show_book(State.CARRY, slot)
	elif can_act():
		carried_slot = slot if slot >= 0 and slot < carried.size() else maxi(0, carried.find(Data.member_key(active_member())))
		focus_pet(carried[carried_slot])
		pack_notice = ""
		open_menu(State.CARRY)

func reserve_members() -> Array[Dictionary]:
	return party.filter(func(member: Dictionary) -> bool: return Data.member_key(member) not in carried)

func move_roster_page(offset: int) -> void:
	var pages := maxi(1, ceili(float(reserve_members().size()) / RESERVE_PAGE_SIZE))
	var previous := roster_page
	roster_page = clampi(roster_page + offset, 0, pages - 1)
	if state == State.CARRY and field_book_active() and roster_page != previous:
		view.pet_panels.begin_index(State.CARRY, previous, roster_page, "")
	view.queue_redraw()

func selected_pet() -> Dictionary:
	var index := member_index(pet_selected)
	return active_member() if index < 0 else party[index]

func focus_pet(key: String) -> void:
	pet_selected = key
	roster_page = 0
	var reserves := reserve_members()
	for index in range(reserves.size()):
		if Data.member_key(reserves[index]) == key:
			@warning_ignore("integer_division")
			roster_page = index / RESERVE_PAGE_SIZE
			return

func select_pet(index: int) -> void:
	if state == State.CARRY and not team_in_battle and index >= 0 and index < party.size():
		pet_selected = Data.member_key(party[index])
		view.queue_redraw()

func managing_pet_key() -> String:
	return catalog_selected if state == State.TEAM else Data.member_key(selected_pet())

func can_edit_carried(id: String) -> bool:
	return state in [State.CARRY, State.TEAM] and menu_origin not in [State.BATTLE, State.DRAW] and id != Data.member_key(active_member()) and member_index(id) >= 0

func toggle_member_carried(id: String) -> void:
	if not can_edit_carried(id):
		return
	var old := carried.duplicate()
	if id in carried:
		carried.erase(id)
	elif carried.size() < Data.CARRY_LIMIT:
		carried.append(id)
	else:
		return
	if not checkpoint():
		carried.assign(old)
		return
	carried_slot = clampi(carried_slot, 0, carried.size() - 1)
	if state == State.CARRY:
		focus_pet(id)
	audio.sfx("select")

func select_carried(slot: int) -> void:
	if state == State.CARRY and slot >= 0 and slot < carried.size():
		carried_slot = slot

func switch_carried(slot: int) -> void:
	if state != State.CARRY or slot < 0 or slot >= carried.size():
		return
	carried_slot = slot
	var id: String = carried[slot]
	if not team_in_battle:
		focus_pet(id)
		set_explore_lead(id)
		return
	if not can_set_lead(id):
		return
	lead = member_index(id)
	var name := Data.member_name(active_member())
	audio.sfx("select")
	mark_battle_member()
	close_menu()
	battle_line = "%s接替出战！" % name
	battle_detail = "换人消耗一次行动。"
	wait_for(0.65, enemy_turn)

func awaken(id: String) -> void:
	var index := member_index(id)
	var preview := state == State.FUSION and evolution_panel and fusion_id == id
	if (not preview and state not in [State.CARRY, State.TEAM]) or menu_origin in [State.BATTLE, State.DRAW] or index < 0:
		return
	var member := party[index]
	if not Data.can_awaken(member):
		return
	var old_hp: int = member.hp
	member.awakened = true
	member.hp = Data.max_hp(member)
	if not checkpoint():
		member.awakened = false
		member.hp = old_hp
		return
	audio.sfx("win")
	var rule := Data.Evolution.rule(member.id)
	var message := "%s进化为%s！体力上限 +%d，攻击 +%d。" % [Data.creature(member.id).name, Data.member_name(member), rule.hp, rule.attack]
	if preview:
		fusion_line = message
		evolution_reveal_at = clock
		view.queue_redraw()
	else:
		tell(message)

func prepare_evolution_move() -> void:
	if state != State.FUSION or not evolution_panel or menu_origin in [State.BATTLE, State.DRAW]:
		return
	var member := party[member_index(fusion_id)]
	if not member.get("awakened", false) or not Data.Evolution.is_equippable(member.id):
		return
	var old: bool = member.get("evolution_prepared", false)
	member.evolution_prepared = not old
	if not checkpoint():
		member.evolution_prepared = old
		return
	var action := Data.skill(member.id, 1) if old else Data.Evolution.move(member)
	fusion_line = "二号招已装备「%s」。" % action.name
	view.queue_redraw()

func open_fusion(id: String, preview_evolution: bool = false) -> void:
	if state not in [State.TEAM, State.CARRY] or menu_origin in [State.BATTLE, State.DRAW] or member_index(id) < 0:
		return
	fusion_id = id
	evolution_panel = preview_evolution
	evolution_reveal_at = -10.0
	fusion_line = ""
	fusion_origin = state
	state = State.FUSION
	if field_book_active():
		view.pet_panels.begin_insert(true)
	view.queue_redraw()

func reserve_count(id: String, stars: int) -> int:
	if stars < 1 or stars >= Data.MAX_STARS or not fusion_stock.has(id):
		return 0
	return fusion_stock[id][stars - 1]

func change_reserve_count(id: String, stars: int, delta: int) -> void:
	var counts: Array = fusion_stock.get(id, [0, 0])
	counts[stars - 1] += delta
	if counts == [0, 0]:
		fusion_stock.erase(id)
	else:
		fusion_stock[id] = counts

func promote_blocker() -> String:
	var index := member_index(fusion_id)
	if state != State.FUSION or index < 0:
		return "请选择伙伴"
	var stars: int = party[index].stars
	if stars >= Data.MAX_STARS:
		return "已达三星"
	return "需要一只同种 %d 星后备" % stars if reserve_count(party[index].id, stars) == 0 else ""

func fuse_partner() -> void:
	if not promote_blocker().is_empty():
		return
	var member := party[member_index(fusion_id)]
	var stars: int = member.stars
	var hp: int = member.hp
	var previous_count := Data.skill_count(member)
	change_reserve_count(member.id, stars, -1)
	member.stars += 1
	if hp > 0:
		member.hp += Data.STAR_HP
	if not checkpoint():
		member.stars = stars
		member.hp = hp
		change_reserve_count(member.id, stars, 1)
		fusion_line = "存档写入失败，后备已退回。"
		return
	fusion_line = "%s升至 %d 星。体力上限 +%d，攻击 +%d。" % [Data.member_name(member), member.stars, Data.STAR_HP, Data.STAR_POWER]
	fusion_line += Data.learned_skills(member, previous_count)
	audio.sfx("win")

func reserve_fuse_blocker() -> String:
	var index := member_index(fusion_id)
	if state != State.FUSION or index < 0:
		return "请选择伙伴"
	if party[index].stars >= Data.MAX_STARS:
		return "已达三星"
	return "需要两只同种 1 星后备" if reserve_count(party[index].id, 1) < 2 else ""

func fuse_reserves() -> void:
	if not reserve_fuse_blocker().is_empty():
		return
	var species: String = party[member_index(fusion_id)].id
	change_reserve_count(species, 1, -2)
	change_reserve_count(species, 2, 1)
	if not checkpoint():
		change_reserve_count(species, 1, 2)
		change_reserve_count(species, 2, -1)
		fusion_line = "存档写入失败，后备已退回。"
		return
	fusion_line = "已融合一只 2 星%s后备。" % Data.creature(species).name
	audio.sfx("repair")

func toggle_world_map() -> void:
	if state == State.WORLD_MAP:
		view.map_panel.close_chart()
	elif state == State.EXPLORE:
		viewers_region = World.region_of(location)
		atlas_inner = Inner.contains(location)
		map_selected = location
		atlas_room = room_id
		view.map_panel.open_chart()
		open_menu(State.WORLD_MAP)

func atlas_registered(id: String) -> bool:
	return id in visited or id in visited_rooms

func atlas_registered_count(ids: Array) -> int:
	return ids.filter(atlas_registered).size()

func atlas_maps() -> Array:
	return Inner.MAPS if atlas_inner else World.REGIONS[viewers_region].maps

func atlas_rooms() -> Array[String]:
	var rooms: Array[String] = []
	for id: String in visited_rooms:
		if Rooms.atlas_parent(id) == map_selected:
			rooms.append(id)
	return rooms

func atlas_page() -> String:
	return map_selected if atlas_room.is_empty() else atlas_room

func atlas_links() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if atlas_registered(atlas_page()):
		for route: Dictionary in AtlasGraph.links(atlas_page()):
			if atlas_registered(route.id):
				result.append(route)
	return result

func select_atlas_map(id: String, edge: Dictionary = {}) -> void:
	var parent := AtlasGraph.parent_map(id)
	if state != State.WORLD_MAP or parent.is_empty() or not atlas_registered(id):
		return
	if view.map_panel.compositor.kind == "roll": return
	if view.map_panel.detail and atlas_page() == id:
		view.map_panel.reset_zoom()
		return
	view.map_panel.open_detail(id, edge)
	atlas_inner = Inner.contains(parent)
	if not atlas_inner:
		viewers_region = World.region_of(parent)
	map_selected = parent
	atlas_room = "" if id == parent else id
	view.queue_redraw()

func select_region(index: int) -> void:
	if state != State.WORLD_MAP or index < 0 or index >= World.REGIONS.size():
		return
	var maps: Array = World.REGIONS[index].maps.filter(atlas_registered)
	if not maps.is_empty():
		select_atlas_map(location if location in maps else maps[0])

func select_world_tab(show_inner: bool) -> void:
	if state != State.WORLD_MAP or show_inner == atlas_inner:
		return
	if show_inner:
		var maps := Inner.MAPS.filter(atlas_registered)
		if not maps.is_empty():
			select_atlas_map(location if location in maps else maps[0])
	else:
		if atlas_registered_count(World.REGIONS[viewers_region].maps) > 0:
			select_region(viewers_region)
			return
		for index in World.REGIONS.size():
			if atlas_registered_count(World.REGIONS[index].maps) > 0:
				select_region(index)
				return

func select_atlas_room(index: int) -> void:
	if state != State.WORLD_MAP or not atlas_registered(map_selected):
		return
	var rooms := atlas_rooms()
	if index >= -1 and index < rooms.size():
		select_atlas_map(map_selected if index == -1 else rooms[index])

func change_page(offset: int) -> void:
	if state == State.REWIND_REVIEW:
		turn_rewind_page(offset)
		return
	if state == State.TEAM:
		var page := clampi(team_page + offset, 0, team_page_count - 1)
		if page != team_page:
			var previous := team_page
			var selection := catalog_selected
			team_page = page
			select_catalog_slot(0)
			if field_book_active():
				view.pet_panels.begin_index(State.TEAM, previous, page, selection)
	elif (state == State.CARRY and not team_in_battle) or (state == State.ITEM_USE and item_use_origin == State.BAG and not bag_in_battle):
		move_roster_page(offset)
	elif state == State.WORLD_MAP and not atlas_inner:
		var step := signi(offset)
		if step != 0:
			for index in range(viewers_region + step, World.REGIONS.size() if step > 0 else -1, step):
				if atlas_registered_count(World.REGIONS[index].maps) > 0:
					select_region(index)
					break
	else:
		set_item_page(item_page + offset)

func set_lead(slot: int) -> void:
	var rows := catalog_page()
	if state != State.TEAM or slot < 0 or slot >= rows.size():
		return
	select_catalog_slot(slot)
	set_explore_lead(catalog_selected)

func set_explore_lead(key: String) -> void:
	if state not in [State.TEAM, State.CARRY] or team_in_battle or not can_set_lead(key):
		return
	var old := carried.duplicate()
	var previous := lead
	if key not in carried:
		if carried.size() < Data.CARRY_LIMIT:
			carried.append(key)
		else:
			carried[carried.find(Data.member_key(active_member()))] = key
	lead = member_index(key)
	if not checkpoint():
		carried.assign(old)
		lead = previous
		return
	if state == State.CARRY:
		focus_pet(key)
	var name := Data.member_name(active_member())
	audio.sfx("select")
	tell("%s成为领队。" % name)

func cancel() -> void:
	if field_book_active():
		if view.pet_panels.turn.playing():
			if view.pet_panels.turn.motion not in [BookTurn.Motion.CLOSE_COVER, BookTurn.Motion.CLOSE_INSERT]:
				book_back_queued = true
			return
		if state == book_section():
			if not view.pet_panels.begin_cover(state, false):
				close_menu()
			return
	match state:
		State.REWIND_REVIEW:
			recovery_notice = ""
			show_defeat_choices()
		State.WAYPOINT_CONFIRM, State.WAYPOINT_ERROR, State.WAYPOINT_SAVED:
			state = State.WAYPOINT
			view.queue_redraw()
		State.SAVE_SLOTS:
			leave_for_title()
		State.OPENING, State.STARTER:
			opening = null
			if party.is_empty():
				if save_slot >= 0:
					show_save_slots()
				else:
					leave_for_title()
			else:
				state = State.PAUSE
		State.TEAM:
			close_menu()
		State.WORLD_MAP:
			if view.map_panel.compositor.kind == "roll": return
			if view.map_panel.detail:
				view.map_panel.back_to_chart()
			elif not view.map_panel.dismiss_note():
				view.map_panel.close_chart()
		State.CARRY, State.INN_SERVICE, State.READ_BOOK, State.OBSERVATIONS, State.COOP, State.ECHO_SPRING:
			close_menu()
		State.SHOP_SERVICES:
			dialogue.finish()
		State.SHOP:
			if room_id == Rooms.STORE:
				village_fx.receipt.clear()
				show_shop_question(true)
			else:
				close_menu()
		State.TRADE_CONFIRM:
			close_trade_confirmation()
		State.WAYPOINT:
			if waypoint_picker_open:
				toggle_waypoint_picker()
			else:
				close_menu()
		State.FUSION:
			if not field_book_active() or not view.pet_panels.begin_insert(false):
				state = fusion_origin
				view.queue_redraw()
		State.DIALOGUE:
			tell("")
			close_menu()
		State.SURFACE_CLEAR:
			close_menu()
			tell("准备好就来找我。也可以直接去村南的档案馆，在广场翻开夹页镜。", "steward")
		State.BAG:
			toggle_bag()
		State.ITEM_USE:
			close_item_use()
		State.DRAW:
			var reveal: RecruitReveal = view.recruit_folio.reveal
			draw_started = minf(draw_started, clock - reveal.duration - 0.001)
			draw_input_until = 0.0
			reveal.stop_audio()
			village_fx.receipt.clear()
			shop_line = ""
			show_shop_question(true)
		State.FARM_TRADE:
			village_fx.receipt.clear()
			shop_line = ""
			state = State.SHOP
			view.queue_redraw()
		State.EXPLORE:
			save_notice = ""
			state = State.PAUSE
		State.PAUSE:
			state = State.EXPLORE
		State.RESTART:
			state = State.PAUSE

func activate(action: String, index: int = 0) -> void:
	if action != "back" and view.pet_panels.turn.playing():
		return
	if field_book_active() and action in BOOK_INK_ACTIONS:
		view.pet_panels.press_ink(action, index)
	match action:
		"defeat_rescue": settle_defeat(false)
		"rewind_review": review_rewind()
		"rewind_confirm": settle_defeat(true)
		"rewind_page": turn_rewind_page(index)
		"waypoint_save": request_waypoint_save()
		"waypoint_write": write_waypoint_record()
		"waypoint_continue":
			if state == State.WAYPOINT_SAVED:
				close_menu()
		"save_slot": choose_save_slot(index)
		"opening_next": advance_opening()
		"save_progress": save_progress()
		"save_slots": leave_for_save_slots()
		"starter": select_starter(index)
		"interact": interact()
		"drink_echo_spring": use_echo_spring()
		"team": toggle_team()
		"carried": toggle_carried()
		"field_book":
			if state == State.EXPLORE:
				show_book(last_book_section)
		"choose_follower": choose_follower()
		"inspect_follower":
			if state == State.EXPLORE:
				toggle_carried(index)
		"carried_select": select_carried(index)
		"switch": switch_carried(index)
		"pack_pets": show_book(State.CARRY)
		"pack_items": show_book(State.BAG)
		"pack_catalog": show_book(State.TEAM)
		"pet_select": select_pet(index)
		"pet_lead": set_explore_lead(Data.member_key(selected_pet()))
		"roster_page": change_page(index)
		"use_from_pet": begin_item_use()
		"use_target": choose_item_target(index)
		"pet_item": choose_pet_item(index)
		"confirm_item":
			if state == State.ITEM_USE:
				use_item(pending_item)
		"carry_edit":
			if state in [State.TEAM, State.CARRY]:
				toggle_member_carried(managing_pet_key())
		"awaken":
			if state == State.FUSION:
				awaken(fusion_id)
			elif state in [State.TEAM, State.CARRY]:
				awaken(managing_pet_key())
		"prepare_evolution": prepare_evolution_move()
		"open_fusion", "open_evolution":
			if state in [State.TEAM, State.CARRY]:
				open_fusion(managing_pet_key(), action == "open_evolution")
		"fuse_partner": fuse_partner()
		"fuse_reserves": fuse_reserves()
		"world_map": toggle_world_map()
		"waypoint_picker": toggle_waypoint_picker()
		"waypoint_cycle": cycle_waypoint(index)
		"waypoint_destination": select_waypoint(index)
		"waypoint_page":
			if state == State.WAYPOINT and waypoint_picker_open:
				var count:=waypoint_destinations().size()
				var size: int=view.waypoint_panel.ROWS_PER_PAGE
				if count>0:
					waypoint_selection=posmod(floori(float(waypoint_selection)/size)+index,ceili(float(count)/size))*size
					view.queue_redraw()
		"waypoint_travel": use_waypoint(waypoint_selection)
		"enter_inner_world": enter_inner_world()
		"observation_zone":
			var zones := World.WILD.keys()
			if state == State.OBSERVATIONS and index >= 0 and index < zones.size():
				show_observations(zones[index])
		"observation_page":
			if state == State.OBSERVATIONS and not observation_rows.is_empty():
				observation_page = clampi(observation_page + index, 0, ceili(observation_rows.size() / float(OBSERVATION_PAGE_SIZE)) - 1)
				view.queue_redraw()
		"world_close":
			if state == State.WORLD_MAP: view.map_panel.close_chart()
		"world_region": select_region(index)
		"world_layer": select_world_tab(index == 1)
		"world_route_chart":
			if state == State.WORLD_MAP:
				view.map_panel.toggle_route_chart()
		"world_overview":
			if state == State.WORLD_MAP:
				view.map_panel.back_to_chart()
				view.queue_redraw()
		"world_locate":
			select_atlas_map(location if room_id.is_empty() else room_id)
		"world_chart_place":
			var destinations: Array = view.map_panel.chart_destinations()
			if index >= 0 and index < destinations.size():
				select_atlas_map(destinations[index])
		"world_zoom":
			if state == State.WORLD_MAP:
				view.map_panel.zoom_button(index)
		"world_note_orders":
			if state == State.WORLD_MAP and not view.map_panel.inspection.is_empty():
				view.map_panel.note_orders = not view.map_panel.note_orders
				view.queue_redraw()
		"world_location":
			var maps := atlas_maps()
			if index >= 0 and index < maps.size():
				select_atlas_map(maps[index])
		"world_neighbor":
			var links := atlas_links()
			if index >= 0 and index < links.size():
				var edge := links[index].duplicate()
				if edge.type == "expedition":
					edge.direction = (view.map_panel.detail_relative(edge.position, atlas_page()) - Vector2(.5,.5)).normalized()
				select_atlas_map(edge.id, edge)
		"world_room": select_atlas_room(index)
		"team_page": change_page(index)
		"catalog_filter": set_catalog_filter(index)
		"catalog_sort": set_catalog_sort(index)
		"catalog_select": select_catalog_slot(index)
		"lead": set_lead(index)
		"attack": attack(index)
		"recruit": recruit()
		"supply": use_item("supply")
		"bag": toggle_bag()
		"item": pick_item(index)
		"item_select":
			if state == State.BAG:
				pick_item(index)
			elif state == State.SHOP and index >= 0 and index < item_rows().size():
				item_selection = index
				shop_line = ""
				village_fx.receipt.clear()
				view.queue_redraw()
		"item_page": set_item_page(index)
		"counter_crop":
			if state == State.FARM_TRADE and index >= 0 and index < Farm.CROPS.size():
				view.shop_counter.crop = index
				farm_line = ""
				village_fx.receipt.clear()
		"open_draw": open_draw()
		"open_shop_trade": open_shop_trade()
		"open_farm_trade": open_farm_trade()
		"farm_cycle_seed": cycle_farm_seed()
		"farm_plot": work_farm_plot(index)
		"farm_buy": request_trade(Trade.SEED, index)
		"farm_sell": request_trade(Trade.CROP, index)
		"farm_sell_all": request_trade(Trade.CROP_BATCH, index)
		"confirm_trade": confirm_trade()
		"coop_unlock": coop_unlock()
		"coop_collect": coop_collect()
		"coop_crack": coop_crack()
		"coop_accelerate": coop_accelerate()
		"coop_pick_nest": coop_collect(index)
		"coop_hurry_nest": coop_accelerate(index)
		"coop_odds":
			if state == State.COOP:
				coop_show_odds = not coop_show_odds
		"check_in": check_in()
		"read_page": read_page()
		"draw_partner": draw_partner()
		"draw_five": draw_partner(Data.DRAW_BATCH_SIZE)
		"skip_draw": finish_draw_reveal()
		"draw_catalog": open_draw_catalog(index)
		"continue_recruitment":
			if state == State.DRAW and not draw_batch_results.is_empty() and not drawing_card():
				draw_batch_results.clear()
				view.recruit_folio.reveal.clear()
				draw_opened_at = clock
				view.queue_redraw()
		"sidestep": use_sidestep()
		"flee": flee()
		"back": cancel()
		"title": leave_for_title()
		"restart":
			if state == State.PAUSE:
				state = State.RESTART
		"confirm_restart":
			if state == State.RESTART:
				begin_opening()

func _unhandled_input(event: InputEvent) -> void:
	if state == State.EXPEDITION: return
	if touch_controls != null:
		# Native journal buttons receive Godot's mouse events. Field taps are handled once below.
		if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
			return
		if touch_controls.take_input(event):
			get_viewport().set_input_as_handled()
			return
		if event is InputEventScreenTouch:
			# Pass taps through the same hit targets and dialogue handling as clicks.
			var tap := InputEventMouseButton.new()
			tap.button_index = MOUSE_BUTTON_LEFT
			tap.position = event.position
			tap.pressed = event.pressed and not event.canceled
			event = tap
	pad.observe(event)
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		view.map_panel.move_pointer(event.position)
	if dialogue.take_input(event):
		get_viewport().set_input_as_handled()
		return
	if state == State.WORLD_MAP and view.map_panel.compositor.progress() < 1.0:
		get_viewport().set_input_as_handled()
		return
	var was_talking := dialogue.presenting()
	if event is InputEventJoypadButton or event is InputEventJoypadMotion:
		handle_gamepad(event)
	elif event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if state == State.WORLD_MAP:
				if event.pressed:
					if not view.map_panel.begin_drag(event.position): view.click(event.position)
				elif view.map_panel.drag_anchor.is_finite() and not view.map_panel.end_drag():
					view.click(event.position)
			elif event.pressed:
				view.click(event.position)
		elif event.pressed and state == State.WORLD_MAP and event.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			var delta := 1 if event.button_index == MOUSE_BUTTON_WHEEL_UP else -1
			view.map_panel.zoom_wheel(event.position, delta)
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		handle_key(event.keycode)
	if not was_talking and dialogue.presenting():
		dialogue.remember_opening_press(event)

func handle_key(key: int) -> void:
	if state == State.EXPEDITION: return
	if state == State.EXPLORE and key == KEY_J:
		expedition.journal()
		return
	if view.pet_panels.turn.playing() and key not in [KEY_ESCAPE, KEY_KP_PERIOD, KEY_F8, KEY_F11]:
		return
	if state == State.OPENING and key in [KEY_E, KEY_SPACE]:
		advance_opening()
		return
	if state == State.SHOP_SERVICES and key in [KEY_E, KEY_SPACE]:
		confirm_selection()
		return
	match key:
		KEY_ESCAPE, KEY_KP_PERIOD: cancel()
		KEY_TAB:
			if state == State.BATTLE or team_in_battle:
				toggle_carried()
			else:
				toggle_team()
		KEY_P: toggle_carried()
		KEY_PAGEUP: change_page(-1)
		KEY_PAGEDOWN: change_page(1)
		KEY_7, KEY_8, KEY_9:
			if state == State.TEAM:
				set_lead(key - KEY_1)
			elif key == KEY_7:
				use_sidestep()
			elif state == State.BATTLE:
				attack(2 + key - KEY_8)
		KEY_E:
			if state == State.WAYPOINT:
				toggle_waypoint_picker()
			else:
				interact()
		KEY_G: open_draw()
		KEY_SPACE:
			if state == State.DRAW:
				finish_draw_reveal()
		KEY_T: open_shop_trade()
		KEY_I, KEY_KP_0: toggle_bag()
		KEY_ENTER, KEY_KP_5, KEY_KP_ENTER:
			confirm_selection()
		KEY_F5:
			if state == State.WAYPOINT:
				request_waypoint_save()
			else:
				save_progress()
		KEY_M: toggle_world_map()
		KEY_Q:
			if state == State.WORLD_MAP:
				select_world_tab(not atlas_inner)
			else:
				cycle_farm_seed()
		KEY_F8: AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))
		KEY_F11:
			var mode := DisplayServer.window_get_mode()
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if mode == DisplayServer.WINDOW_MODE_FULLSCREEN else DisplayServer.WINDOW_MODE_FULLSCREEN)
		_:
			if key >= KEY_1 and key <= KEY_6:
				use_number(key - KEY_1)
			elif state != State.EXPLORE and MENU_DIRECTIONS.has(key):
				view.move_focus(MENU_DIRECTIONS[key])

func use_number(index: int) -> void:
	if state == State.SAVE_SLOTS:
		choose_save_slot(index)
	elif state == State.STARTER:
		select_starter(index)
	elif state == State.TEAM and index < Data.TEAM_PAGE_SIZE:
		set_lead(index)
	elif state == State.CARRY:
		switch_carried(index)
	elif state == State.WORLD_MAP and not atlas_inner and index < World.REGIONS.size():
		select_region(index)
	elif state in [State.BAG, State.SHOP]:
		pick_item(index)
	elif state == State.DRAW:
		match index:
			0: draw_partner()
			4: draw_partner(Data.DRAW_BATCH_SIZE)
	elif state == State.COOP:
		match index:
			0: coop_unlock()
			1: coop_collect()
			2: coop_crack()
			3: coop_accelerate()
	elif state == State.BATTLE:
		match index:
			0, 1: attack(index)
			2: recruit()
			3: use_item("supply")
			4: toggle_carried()
			5: flee()

func handle_gamepad(event: InputEvent) -> void:
	if event.device != pad.device or not pad.active:
		return
	if view.pet_panels.turn.playing():
		if event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_B:
			cancel()
		return
	var direction: Vector2 = pad.menu_direction(event)
	if state != State.EXPLORE and not direction.is_zero_approx():
		view.move_focus(direction)
	if not event is InputEventJoypadButton or not event.pressed:
		return
	match event.button_index:
		JOY_BUTTON_A:
			confirm_selection()
		JOY_BUTTON_B: cancel()
		JOY_BUTTON_X:
			if state == State.WAYPOINT:
				toggle_waypoint_picker()
			else:
				toggle_bag()
		JOY_BUTTON_Y:
			if state == State.WAYPOINT:
				request_waypoint_save()
			elif state == State.DRAW:
				finish_draw_reveal()
			elif state == State.WORLD_MAP:
				select_world_tab(not atlas_inner)
			else:
				toggle_carried()
		JOY_BUTTON_LEFT_SHOULDER:
			if state == State.EXPLORE:
				toggle_team()
			else:
				change_page(-1)
		JOY_BUTTON_RIGHT_SHOULDER:
			if state == State.EXPLORE:
				toggle_world_map()
			else:
				change_page(1)
		JOY_BUTTON_LEFT_STICK:
			if state == State.EXPLORE: expedition.journal()
		JOY_BUTTON_RIGHT_STICK: cycle_farm_seed()
		JOY_BUTTON_START:
			if state in [State.EXPLORE, State.PAUSE]:
				cancel()
