extends SceneTree

const Game = preload("res://scenes/tideward.tscn")
const World = preload("res://scripts/tideward_world.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Routes = preload("res://scripts/tideward_resident_routes.gd")
const Patrol = preload("res://scripts/tideward_resident_patrol.gd")
const Chronicle = preload("res://scripts/tideward_chronicle.gd")
const DELTA := 1.0 / 30.0

var game: Node
var checked := 0
var failures := 0
var roster := {}
var populated := 0
var save_path := "user://resident-routes-%d-%d.save" % [OS.get_process_id(), Time.get_ticks_usec()]

func _initialize() -> void:
	call_deferred("run")

func check(valid: bool, description: String) -> void:
	checked += 1
	if not valid:
		failures += 1
		push_error(description)

func check_area(map_id: String, room: String) -> void:
	var area: Dictionary = game.residents.area(map_id, room)
	var authored := World.points(map_id, room)
	var found := 0
	for id in authored:
		if not authored[id].get("actor", false):
			continue
		found += 1
		check(id in area.actors and id not in roster and id in game.view.staff_art, id + " visible actor at exactly one interaction site")
		roster[id] = [map_id, room]
	check(found == area.actors.size(), "Patrols match the map actors in " + map_id + "/" + room)
	if found == 0:
		return
	populated += 1
	game.location = map_id
	game.room_id = room
	game.player = Vector2(-1000, -1000)
	var layout := World.layout(map_id, room)
	var states := {}
	for id in area.actors:
		var p: Patrol = area.actors[id]
		var clear := true
		for i in p.route.size():
			var a := p.home + Vector2(p.route[i])
			var b := p.home + Vector2(p.route[(i + 1) % p.route.size()])
			clear = clear and a.distance_to(b) >= 12.0 and layout.segment_clear(a, b)
			for other in states:
				var peer: Patrol = area.actors[other]
				for j in peer.route.size():
					var near := Geometry2D.get_closest_points_between_segments(a, b,
						peer.home + Vector2(peer.route[j]), peer.home + Vector2(peer.route[(j + 1) % peer.route.size()]))
					clear = clear and near[0].distance_to(near[1]) >= Patrol.Layout.ACTOR_RADIUS * 2.0
		check(clear, id + " has clear legs and clearance from the other routes")
		states[id] = {"stops": [], "frames": {}, "moving": false, "foot": p.foot, "ok": true}
	for i in 1200:
		game.residents.advance(DELTA, game)
		for id in area.actors:
			var p: Patrol = area.actors[id]
			var sample: Dictionary = states[id]
			sample.frames[p.action_frame()] = true
			if sample.moving and not p.walking:
				sample.stops.append(p.stop)
				sample.ok = sample.ok and p.foot.is_equal_approx(p.home + Vector2(p.route[p.stop]))
			sample.ok = sample.ok and sample.foot.distance_to(p.foot) <= p.speed * DELTA + 0.002
			sample.ok = sample.ok and layout.segment_clear(sample.foot, p.foot) and area.points[id].pos == p.foot and p.line.is_empty()
			sample.moving = p.walking
			sample.foot = p.foot
	for id in states:
		var s: Dictionary = states[id]
		check(s.ok and s.stops.slice(0, 6) == [1, 2, 0, 1, 2, 0], id + " completes two loops and is silent at a distance")
		check(s.frames.size() == 7 and -1 in s.frames and 5 in s.frames, id + " plays neutral, all three work and all three gait frames")
		check(authored[id].pos == area.actors[id].home, id + " preserves the authored location across both loops")

func close_position(id: String, p: Patrol) -> Vector2:
	var layout := World.layout(game.location, game.room_id)
	for radius in [14, 11, 17]:
		for angle in 16:
			var probe := p.foot + Vector2.RIGHT.rotated(TAU * angle / 16) * float(radius)
			if layout.walkable(probe):
				game.player = probe
				if game.interaction() == id:
					return probe
	return Vector2.INF

func check_interaction(id: String) -> void:
	game.location = roster[id][0]
	game.room_id = roster[id][1]
	game.state = game.State.EXPLORE
	game.dialogue.clear()
	game.tell("")
	game.chapter = World.Chapter.BRIEFING
	if id == "map_reader": game.chapter = World.Chapter.FOREST
	if id == "tide_watcher": game.chapter = World.Chapter.COAST
	game.chronicle = Chronicle.INITIAL.duplicate()
	game.qa_passed = false
	game.released = false
	game.player = Vector2(-1000, -1000)
	var layout := World.layout(game.location, game.room_id)
	var area: Dictionary = game.residents.area(game.location, game.room_id)
	var p: Patrol = area.actors[id]
	p.reset()
	for i in 330:
		game.residents.advance(DELTA, game)
		if p.walking and p.foot.distance_to(p.home) >= 13.0:
			break
	var from := p.foot - Vector2(9, 0)
	var to := p.foot + Vector2(9, 0)
	check(p.walking and game.field_segment_clear(layout, p.home, p.home) and not p.allows_passage(from, to) and not game.field_segment_clear(layout, from, to), id + " moves its collision to the new foot position")
	var stopped := p.foot
	var next_stop := p.stop
	var approach := close_position(id, p)
	check(approach.is_finite(), id + " has an accessible interaction at the moving foot")
	if not approach.is_finite():
		return
	for i in 5: game._process(DELTA)
	check(p.foot == stopped and p.engaged and p.action_frame() == -1 and p.line.is_empty(), id + " waits when approached")
	game.interact()
	var response: bool = game.state != game.State.EXPLORE or game.dialogue.presenting() or not game.note.is_empty()
	match id:
		"merchant": response = game.state == game.State.SHOP_SERVICES and game.shop_site == id
		"dock_vendor": response = game.state == game.State.SHOP and game.shop_site == id
		"inn": response = game.state == game.State.INN_SERVICE
		"map_reader", "tide_watcher": response = game.state == game.State.OBSERVATIONS
		"priest": response = game.dialogue.presenting() and game.dialogue.speaker_name == "神父"
	check(response, id + " invokes the existing dialogue, quest or service")
	for i in 6: game._process(DELTA)
	check(p.foot == stopped, id + " remains still during interaction")
	game.state = game.State.EXPLORE
	game.dialogue.clear()
	game.player = Vector2(-1000, -1000)
	game.open_menu(game.State.PAUSE)
	game._process(DELTA)
	check(p.foot == stopped, id + " pauses for menus")
	game.close_menu()
	game._process(DELTA)
	check(p.foot != stopped and p.stop == next_stop, id + " resumes the interrupted leg")
	game.residents.areas.clear()
	game.residents.arrive(game.location, game.room_id, p.home)
	check(game.field_points()[id].pos.distance_to(p.home) >= Patrol.Layout.ACTOR_RADIUS, id + " leaves an occupied save or arrival position free")

func check_voice(id: String) -> void:
	if id == "yang": return # Its three review stages have their own regression test.
	var profile: Dictionary = Routes.PROFILES[id]
	game.location = roster[id][0]
	game.room_id = roster[id][1]
	game.residents.areas.clear()
	var area: Dictionary = game.residents.area(game.location, game.room_id)
	var p: Patrol = area.actors[id]
	game.chapter = World.Chapter.BRIEFING
	game.chronicle = Chronicle.INITIAL.duplicate()
	game.qa_passed = false
	game.released = false
	check(game.residents.remarks(id, game) == profile.before, id + " selects early work remarks")
	var late := false
	var early_words := {}
	var later_words := {}
	var exclusive := true
	var last_start := -1000
	var last_line := ""
	# An observer north of the route stays outside interaction range and within earshot of all three stops.
	game.player = p.home + Vector2(0, -85)
	for i in 3600:
		if i == 1800:
			game.chapter = World.Chapter.COMPLETE
			game.chronicle = {"archive": 2, "relay": 2, "press": 2}
			game.qa_passed = true
			late = true
		game.residents.advance(DELTA, game)
		var lines := 0
		for peer: Patrol in area.actors.values():
			if not peer.line.is_empty(): lines += 1
		exclusive = exclusive and lines <= 1
		if not p.line.is_empty() and p.line != last_line:
			exclusive = exclusive and i - last_start >= 224 and not p.walking and area.speaker == id
			last_start = i
			if late: later_words[p.line] = p.line in profile.after
			else: early_words[p.line] = p.line in profile.before
		last_line = p.line
	check(exclusive and not early_words.is_empty() and false not in early_words.values(), id + " has audible, spaced, non-overlapping early remarks")
	check(not later_words.is_empty() and false not in later_words.values() and game.residents.remarks(id, game) == profile.after, id + " switches to story-appropriate later remarks")

func run() -> void:
	game = Game.instantiate()
	game.save_path = save_path
	root.add_child(game)
	game.set_process(false)
	game.select_starter(0)
	for m in World.LOCATIONS: check_area(m, "")
	for r in Rooms.ROSTER: check_area(Rooms.ROSTER[r].map, r)
	check(roster.size() == 24 and populated == 13 and Routes.PROFILES.size() + 1 == roster.size(), "Full live roster across 13 inhabited scenes")
	for id in roster:
		check_interaction(id)
		check_voice(id)
	var atlas: Image = game.view.RESIDENT_ACTIONS.texture.get_image()
	check(atlas.get_size() == Vector2i(240, 748), "The shipped atlas contains 22 rows")
	var overrides: Dictionary = game.view.RESIDENT_ACTION_OVERRIDES
	check("ruoyu" in overrides and game.view.staff_art.ruoyu.atlas.texture == game.view.RUOYU_QA_ART, "Ruoyu uses the QA design for action frames, field idle and dialogue portraits")
	var unique := {}
	for id in Routes.PROFILES:
		var row: int = Routes.PROFILES[id].row
		var sheet := atlas
		if id in overrides:
			sheet = overrides[id].texture.get_image()
			row = 0
			check(sheet.get_size() == Vector2i(240, 34), id + " has a dedicated six-frame atlas")
		for i in 6:
			var cell := sheet.get_region(Rect2i(i * 40, row * 34, 40, 34))
			var rect := cell.get_used_rect()
			var signature := cell.get_data().hex_encode().sha256_text()
			check(rect.position.y == 1 and rect.end.y == 33 and rect.position.x > 0 and rect.end.x < 40 and signature not in unique, id + " distinct transparent anchored frame " + str(i))
			unique[signature] = true
	game.queue_free()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(save_path + suffix): DirAccess.remove_absolute(save_path + suffix)
	print("RESIDENT PATROLS: %d residents, %d populated scenes, %d checks, %d failures" % [roster.size(), populated, checked, failures])
	quit(1 if failures else 0)
