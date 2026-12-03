extends RefCounted

const World = preload("res://scripts/tideward_world.gd")
const Chronicle = preload("res://scripts/tideward_chronicle.gd")
const Patrol = preload("res://scripts/tideward_resident_patrol.gd")
const Yang = preload("res://scripts/tideward_yang_patrol.gd")
const Routes = preload("res://scripts/tideward_resident_routes.gd")

var areas: Dictionary = {}

func area(map_id: String, room: String) -> Dictionary:
	var key := map_id if room.is_empty() else room
	if areas.has(key):
		return areas[key]
	var authored := World.points(map_id, room)
	var points := authored.duplicate()
	var actors := {}
	for id in authored:
		var patrol: Patrol
		if id == "yang":
			patrol = Yang.new(authored)
		elif id in Routes.PROFILES:
			var profile: Dictionary = Routes.PROFILES[id]
			patrol = Patrol.new(authored[id], profile.stops, profile.speed, float(profile.row % 4) * 0.31, profile.row)
		else:
			continue
		actors[id] = patrol
		points[id] = patrol.site
	var created := {"points": points, "actors": actors, "speaker": "", "quiet": 0.0, "last_spoke": {}, "time": 0.0}
	if points.has(World.ECHO_SPRING_SITE):
		var regular_points := points.duplicate()
		regular_points.erase(World.ECHO_SPRING_SITE)
		created["regular_points"] = regular_points
	areas[key] = created
	return created

func arrive(map_id: String, room: String, player: Vector2) -> void:
	var current := area(map_id, room)
	current.speaker = ""
	current.quiet = 0.0
	for patrol: Patrol in current.actors.values():
		patrol.line = ""
		patrol.line_left = 0.0
		if patrol.foot.distance_to(player) < Patrol.Layout.ACTOR_RADIUS:
			patrol.reset(player)

func remarks(id: String, game: Node) -> Array:
	if id == "yang":
		return game.yang_patrol.remarks(game.qa_passed, game.released)
	var profile: Dictionary = Routes.PROFILES[id]
	var later: bool
	match profile.milestone:
		"qa": later = game.qa_passed or game.released
		"archive", "relay", "press": later = game.chronicle[profile.milestone] >= Chronicle.COMPLETE
		_: later = game.chapter >= World.Chapter[profile.milestone.to_upper()]
	return profile.after if later else profile.before

func advance(delta: float, game: Node) -> void:
	var current := area(game.location, game.room_id)
	if current.actors.is_empty():
		return
	var layout := World.layout(game.location, game.room_id)
	current.time += delta
	current.quiet = maxf(0.0, current.quiet - delta)
	for patrol: Patrol in current.actors.values():
		patrol.tick(delta, game.player, layout)
	if not current.speaker.is_empty():
		var talking: Patrol = current.actors[current.speaker]
		if not talking.line.is_empty() and talking.foot.distance_to(game.player) <= Patrol.HEARING_DISTANCE:
			return
		talking.line = ""
		current.speaker = ""
	if current.quiet > 0.0:
		return
	var selected := ""
	var oldest := INF
	var nearest := INF
	for id in current.actors:
		var patrol: Patrol = current.actors[id]
		if patrol.can_speak(game.player):
			var last: float = current.last_spoke.get(id, -1.0)
			var distance := patrol.foot.distance_squared_to(game.player)
			if last < oldest or (last == oldest and distance < nearest):
				selected = id
				oldest = last
				nearest = distance
	if not selected.is_empty():
		current.actors[selected].say(remarks(selected, game))
		current.last_spoke[selected] = current.time
		current.speaker = selected
		current.quiet = Patrol.BUBBLE_TIME + 0.8
