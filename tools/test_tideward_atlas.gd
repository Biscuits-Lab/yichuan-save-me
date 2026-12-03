extends SceneTree

const Graph = preload("res://scripts/tideward_atlas_graph.gd")
const SiteNotes = preload("res://scripts/tideward_atlas_site_notes.gd")
const World = preload("res://scripts/tideward_world.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const Save = preload("res://scripts/tideward_save.gd")

var game: Node
var failures := 0
var walked := 0
var browsed := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> bool:
	if not ok:
		failures += 1
		push_error(message)
	return ok

func press(key: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = key
	event.pressed = true
	root.push_input(event)
	event.pressed = false
	root.push_input(event)

func hover(point: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = game.view.get_global_transform_with_canvas() * point
	event.relative = Vector2(10, 5)
	root.push_input(event, true)

func test_site_notes() -> void:
	for id: String in Graph.ids():
		var points := Graph.points(id)
		var routes := Graph.links(id).map(func(edge: Dictionary) -> String: return edge.source)
		for key: String in points:
			var site: Dictionary = points[key]
			if (key in routes and Graph.resident_name(id, key).is_empty()) or key == World.WAYPOINT_SITE or site.has("farm_slot"):
				continue
			var label := SiteNotes.badge(key, site)
			check(label.length() in [1, 2], "Detail circle needs a legible short label at %s.%s" % [id, key])
			check(SiteNotes.description(id, key, site).length() >= 10, "Missing site-specific hover note at %s.%s" % [id, key])
	var desert := Graph.points("desert")
	check(SiteNotes.badge("oasis", desert.oasis) == "营地" and SiteNotes.badge("pump", desert.pump) == "水泵", "Camp and pump need distinct labels before hover")

func test_site_accents() -> void:
	var saved_record: Dictionary = game.expedition.record.duplicate(true)
	var saved_chapter: int = game.chapter
	var saved_waypoints: Array = game.active_waypoints.duplicate()
	var saved_springs: Array = game.echo_springs_used.duplicate()
	var village := Graph.points("village")
	check(SiteNotes.facility_ink("village", Rooms.STORE, village[Rooms.STORE], game) == SiteNotes.SHOP_INK, "The shop entrance is identifiable before its interior is registered")
	check(SiteNotes.facility_ink("village", Rooms.INN, village[Rooms.INN], game).a == 0.0, "Ordinary entrances do not receive the shop accent")
	var coast := Graph.points("coast")
	check(SiteNotes.facility_ink("coast", "dock_vendor", coast.dock_vendor, game) == SiteNotes.SHOP_INK, "The harbor stall uses the same shop accent")
	game.active_waypoints.erase("coast")
	check(SiteNotes.facility_ink("coast", World.WAYPOINT_SITE, coast.waypoint, game) == SiteNotes.WAYPOINT_UNLIT_INK, "An unregistered circle keeps its warm ink")
	game.active_waypoints.append("coast")
	check(SiteNotes.facility_ink("coast", World.WAYPOINT_SITE, coast.waypoint, game) == SiteNotes.WAYPOINT_LIT_INK, "A registered circle changes ink")
	game.chapter = World.Chapter.COAST
	game.echo_springs_used.erase("coast")
	check(SiteNotes.facility_ink("coast", World.ECHO_SPRING_SITE, coast.echo_spring, game) == SiteNotes.SPRING_INK, "An available spring is highlighted")
	game.echo_springs_used.append("coast")
	check(SiteNotes.facility_ink("coast", World.ECHO_SPRING_SITE, coast.echo_spring, game).a == 0.0, "A spent spring loses its accent")
	game.echo_springs_used.erase("coast")
	game.chapter = World.Chapter.MINE
	check(SiteNotes.facility_ink("coast", World.ECHO_SPRING_SITE, coast.echo_spring, game).a == 0.0, "An out-of-chapter spring does not glow")
	game.expedition.record = SiteNotes.Progress.fresh()
	check(SiteNotes.quest_sites("village", game).has("foot"), "The first actionable bridge clue glows")
	game.expedition.record.steps.M13 = 1
	check(not SiteNotes.quest_sites("village", game).has("foot"), "The completed bridge step stops glowing")
	check(SiteNotes.quest_sites("archive", game).has(Rooms.ARCHIVE) and SiteNotes.quest_sites(Rooms.ARCHIVE, game).has("delivery_ledger"), "An indoor objective marks both the approach and the real interaction")
	game.expedition.record.done.append_array(["W1", "W2"])
	game.expedition.record.steps.W3 = 1
	var options := SiteNotes.quest_sites("C", game)
	check(options.has("C2") and options.has("C3"), "Both available tidal gauges are shown")
	game.expedition.record.steps.W3 = 2
	game.expedition.record.choices.W3 = "C2"
	options = SiteNotes.quest_sites("C", game)
	check(not options.has("C2") and options.has("C3"), "The chosen gauge stops glowing after inspection")
	check(not SiteNotes.quest_sites("office", game).has("ruoyu"), "One starter cannot advance the QA job")
	var other := "moss" if game.active_member().id != "moss" else "shiba"
	game.party.append(Graph.Data.member(other, 1))
	check(SiteNotes.quest_sites("office", game).has("ruoyu"), "A second species opens the QA job")
	game.qa_passed = true
	var office := SiteNotes.quest_sites("office", game)
	check(office.has("yang") and not office.has("ruoyu"), "The job moves from QA to release review")
	game.released = true
	check(not SiteNotes.quest_sites("office", game).has("yang"), "The finished release has no active review")
	game.party.pop_back()
	game.qa_passed = false
	game.released = false
	game.expedition.record = saved_record
	game.chapter = saved_chapter
	game.active_waypoints.assign(saved_waypoints)
	game.echo_springs_used.assign(saved_springs)

func test_scroll() -> void:
	var turn: RefCounted = game.view.map_panel.compositor
	var atlas = game.view.map_panel
	var position: Vector2 = game.player
	game.dialogue.reduced_motion = false
	hover(Vector2(1171, 84))
	check(atlas.mouse_region.is_empty(), "The collapsed HUD map keeps the ordinary pointer")
	press(KEY_M)
	game._process(.20)
	hover(atlas.project(Vector2(.48,.45), atlas.SHEET))
	check(atlas.mouse_region.is_empty(), "A moving scroll does not start inspecting the paper")
	press(KEY_M)
	press(KEY_ESCAPE)
	check(game.state == game.State.WORLD_MAP and turn.kind == "unroll", "A repeated key cannot interrupt the unfurl")
	check(turn.shade() > .75 and turn.progress() < .3, "The field dims ahead of the opening sheet")
	game._process(.64)
	check(turn.kind.is_empty() and not game.view.map_panel.detail, "Opening settles on the overview")
	for sample in [[Vector2(.275,.485),"studio"],[Vector2(.475,.443),"wild"],[Vector2(.50,.461),"wild"],[Vector2(.77,.30),"sea"]]:
		var target: Vector2 = atlas.project(sample[0], atlas.SHEET)
		hover(target)
		check(atlas.mouse_region == sample[1] and atlas.lens_center.is_equal_approx(target) and atlas.lens_sample.is_equal_approx(target), "Moving across painted terrain immediately moves both glass and sample: " + sample[1])
	var pin: Vector2 = atlas.project(Vector2(.32, .48), atlas.SHEET)
	game.view.register(Rect2(pin - Vector2(10, 10), Vector2(20, 20)), "world_locate", 0, false)
	hover(pin)
	check(atlas.mouse_region == "studio" and atlas.lens_sample.is_equal_approx(pin), "The current-location pin keeps the lens on the underlying village")
	game.view.buttons.pop_back()
	hover(atlas.Print.RECTS.locate.get_center())
	check(atlas.mouse_region.is_empty(), "The locate toolbar button keeps the ordinary pointer")
	check(not game.atlas_registered("forest"), "The lens cannot register a hidden location")
	var plateau := Vector2(.513, .235)
	hover(atlas.project(plateau, atlas.SHEET))
	check(atlas.loupe_place(plateau).is_empty(), "Uncharted terrain keeps its landmark name hidden")
	var visits: Array = game.visited.duplicate()
	game.visited.append_array(["desert", "forest", "coast"])
	for landmark in [[plateau, "desert"], [Vector2(.483, .442), "forest"], [Vector2(.719, .269), "coast"]]:
		var uv: Vector2 = landmark[0]
		hover(atlas.project(uv, atlas.SHEET))
		var sample_uv: Vector2 = atlas.camera().position + (atlas.lens_sample - atlas.SHEET.position) / atlas.SHEET.size * atlas.camera().size
		check(not atlas.mouse_region.is_empty() and atlas.loupe_place(sample_uv) == landmark[1], "Loupe names the individual painted landmark: " + landmark[1])
	hover(atlas.project(Vector2(.48, .055), atlas.SHEET))
	check(atlas.loupe_place(Vector2(.48, .055)).is_empty(), "Open terrain does not inherit the last place name")
	game.visited.assign(visits)
	hover(atlas.Print.RECTS.close.get_center())
	check(atlas.mouse_region.is_empty(), "The close control restores the ordinary pointer")
	hover(atlas.project(Vector2(.48,.45), atlas.SHEET))
	press(KEY_M)
	check(atlas.mouse_region.is_empty(), "The glass releases the mouse as soon as the scroll closes")
	game._process(.30)
	check(game.state == game.State.WORLD_MAP and turn.kind == "roll", "The sheet still owns input while rolling up")
	game._process(.17)
	check(game.state == game.State.EXPLORE and turn.field_shade() > .99, "The rolled sheet releases the field before the scrim clears")
	game._process(.29)
	check(turn.field_shade() == 0 and game.player == position, "Closing restores the same field position")
	game.dialogue.reduced_motion = true
	press(KEY_M)
	game._process(0)
	check(turn.kind.is_empty() and turn.shade() == 1, "Reduced motion opens the complete sheet immediately")
	press(KEY_M)
	check(game.state == game.State.EXPLORE and turn.field_shade() == 0, "Reduced motion closes immediately")

func settle() -> void:
	for step in 20:
		if game.timer <= 0.0:
			return
		game._process(game.timer + 0.002)
	check(false, "A route transition did not settle")

func area() -> String:
	if game.state == game.State.COOP:
		return Rooms.COOP
	return game.location if game.room_id.is_empty() else game.room_id

func reset_field(id: String) -> void:
	var parent := Graph.parent_map(id)
	game.state = game.State.EXPLORE
	game.menu_origin = game.State.EXPLORE
	game.location = parent
	game.room_id = "" if id == parent or id == Rooms.COOP else id
	game.dialogue.clear()
	game.residents.arrive(parent, game.room_id, World.WAYPOINTS[parent])
	game.crossing.clear()
	game.threshold_target.clear()
	game.timer = 0
	game.expedition.refresh_map()
	game.reset_trail()

func approach(id: String, site: String, at: Vector2) -> bool:
	for radius in range(2, 41, 2):
		for direction in [Vector2.DOWN, Vector2.UP, Vector2.LEFT, Vector2.RIGHT,
				Vector2(1.0, 1.0).normalized(), Vector2(-1.0, 1.0).normalized()]:
			var candidate: Vector2 = at + direction * radius
			if not World.walkable(Graph.parent_map(id), candidate, game.room_id):
				continue
			game.player = candidate
			game.reset_trail()
			if game.interaction() == site:
				return true
	return false

func walk_route(id: String, edge: Dictionary) -> void:
	reset_field(id)
	match edge.type:
		"road":
			var gate: Dictionary = World.GATES[edge.source]
			var distance := 13.0 if World.boundary_fade_gate(gate) else 2.0
			game.player = (gate.core_edge if World.boundary_fade_gate(gate) else gate.edge) - gate.dir * distance
			game.reset_trail()
			for step in 36:
				game.walk(gate.dir, 0.044)
				if game.state == game.State.CROSSING:
					break
			check(game.state == game.State.CROSSING, "Missing physical road %s → %s" % [id, edge.id])
		"door", "mirror", "exit":
			if id == Rooms.COOP:
				game.visit_nest()
				game.cancel()
			elif check(approach(id, edge.source, edge.position), "Unreachable interaction %s/%s" % [id, edge.source]):
				game.interact()
		"expedition":
			if check(approach(id, edge.source, edge.position), "Unreachable expedition portal %s/%s" % [id, edge.source]):
				game.interact()
				if game.state == game.State.EXPEDITION:
					var label := "前往" + Graph.title(edge.id)
					var choices: Array[Button] = game.expedition.panel.options
					var chosen := choices.find_custom(func(button: Button) -> bool: return button.text == label)
					if check(chosen >= 0, "Missing expedition departure " + label):
						choices[chosen].pressed.emit()
	settle()
	if check(area() == edge.id, "Physical arrival %s → %s (found %s)" % [id, edge.id, area()]):
		walked += 1

func run() -> void:
	test_site_notes()
	var ids := Graph.ids()
	# The lighthouse entry and forest hut are at the far side of their original 768 × 512 surveys.
	for survey in [["coast", "lighthouse_room", Vector2(.888, .264)], ["forest", "forest_hut", Vector2(.863, .338)]]:
		var box := Graph.bounds(survey[0])
		var uv: Vector2 = (Graph.points(survey[0])[survey[1]].pos - box.position) / box.size
		check(uv.distance_to(survey[2]) < .004, "Atlas door moved off its surveyed landmark: " + str(survey[1]))
	var discovered := {"village": true}
	var pending := ["village"]
	var directions := 0
	while not pending.is_empty():
		var from: String = pending.pop_front()
		var neighbors := {}
		for edge: Dictionary in Graph.links(from):
			directions += 1
			var key: String = edge.source + ":" + edge.id
			check(edge.id in ids and not neighbors.has(key), "Invalid or repeated edge " + from)
			neighbors[key] = true
			if not edge.get("one_way", false):
				check(Graph.links(edge.id).any(func(back: Dictionary) -> bool: return back.id == from), "Missing return from " + edge.id)
			if not discovered.has(edge.id):
				discovered[edge.id] = true
				pending.append(edge.id)
	check(discovered.size() == ids.size(), "Every area is connected to the village")

	game = load("res://scenes/tideward.tscn").instantiate()
	var save_path := OS.get_user_data_dir().path_join("atlas-check-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()])
	game.save_path = save_path
	root.add_child(game)
	game.set_process(false)
	game.select_starter(0)
	test_site_accents()
	test_scroll()
	game.toggle_world_map()
	game.select_atlas_map("forest")
	check(game.atlas_page() == "village" and game.atlas_links().is_empty(), "An unregistered page cannot be opened or followed")
	game.toggle_world_map()
	var village_links := Graph.links("village")
	for id in ["office", Rooms.INN]:
		var edge: Dictionary = village_links.filter(func(route: Dictionary) -> bool: return route.id == id)[0]
		walk_route("village", edge)
		check(game.atlas_registered(id) and game.atlas_registration == Graph.title(id), "First arrival did not register " + id)
	var saved := Save.read(game.save_path)
	if check(not saved.is_empty(), "Registration did not produce a readable save"):
		check("office" in saved.visited and Rooms.INN in saved.visited_rooms, "First visits did not persist in the save")
	game.chapter = World.Chapter.OASIS
	game.expedition.record.done.append("M21")
	var forest_gate: Dictionary = village_links.filter(func(route: Dictionary) -> bool: return route.id == "forest")[0]
	walk_route("village", forest_gate)
	var plain_gate: Dictionary = Graph.links("forest").filter(func(route: Dictionary) -> bool: return route.id == "plain")[0]
	walk_route("forest", plain_gate)
	check(game.atlas_registered("plain") and game.atlas_registration == Graph.title("plain"), "First expedition arrival did not register")
	saved = Save.read(game.save_path)
	check("plain" in saved.get("visited", []), "Expedition registration did not persist")
	walked = 0
	game.chapter = World.Chapter.COMPLETE
	game.inner_step = Inner.Step.COMPLETE
	game.expedition.record.done = Graph.Expedition.QUESTS.keys()
	game.visited.assign(World.LOCATIONS.keys())
	game.visited_rooms.assign(Rooms.ROSTER.keys() + [Rooms.COOP])
	for id: String in ids:
		for edge: Dictionary in Graph.links(id):
			walk_route(id, edge)
			reset_field("village")
			game.toggle_world_map()
			game.select_atlas_map(id)
			var links: Array[Dictionary] = game.atlas_links()
			var index := links.find_custom(func(option: Dictionary) -> bool: return option.id == edge.id and option.source == edge.source)
			if check(index >= 0, "Atlas is missing " + id + " → " + edge.id):
				game.activate("world_neighbor", index)
				if check(game.atlas_page() == edge.id and game.location == "village", "Atlas navigation left the chart"):
					browsed += 1
			game.toggle_world_map()
	check(walked == directions and browsed == directions, "Every directed passage works in the field and atlas")
	for path: String in [save_path, save_path + ".bak"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("ATLAS: %d maps, %d physical directions, %d page links, %d failures" % [ids.size(), walked, browsed, failures])
	quit(0 if failures == 0 else 1)

