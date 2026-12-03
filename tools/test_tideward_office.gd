extends SceneTree

const Office := preload("res://scripts/tideward_research_office_a03.gd")
const World := preload("res://scripts/tideward_world.gd")
const Layout := preload("res://scripts/tideward_map_layout.gd")
const Game := preload("res://scenes/tideward.tscn")
const Doors := [
	[&"render", Vector2(577, 224), Vector2.UP],
	[&"meeting", Vector2(403, 224), Vector2.UP],
	[&"work", Vector2(188, 224), Vector2.UP],
	[&"tea", Vector2(119, 316), Vector2.DOWN],
	[&"qa", Vector2(352, 316), Vector2.DOWN],
	[&"support", Vector2(458, 316), Vector2.DOWN],
	[&"reception", Vector2(554, 316), Vector2.DOWN],
]

var game: Node
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func walk_to(target: Vector2) -> bool:
	var layout := World.layout("office")
	for tick in 900:
		var offset: Vector2 = target - game.player
		if offset.length() < 0.05:
			return true
		var start: Vector2 = game.player
		game.walk(offset.normalized(), minf(1.0 / 60.0, offset.length() / game.WALK_SPEED))
		if start.is_equal_approx(game.player) or not layout.segment_clear(start, game.player):
			return false
		for follower: Dictionary in game.followers.values():
			if not layout.walkable(follower.point):
				return false
	return false

func test_doors() -> void:
	var layout := World.layout("office")
	check(walk_to(Vector2(734, 281)) and walk_to(Vector2(643, 281)), "Walk from the east sill around the end of the glass return")
	check(not layout.segment_clear(Vector2(674, 249), Vector2(704, 249)), "The glass interrupts the shortcut above its free end")
	check(layout.segment_clear(Vector2(674, 273), Vector2(704, 273)), "The visible floor below that same glass is open")
	for door: Array in Doors:
		var sill: Vector2 = door[1]
		var inward: Vector2 = door[2]
		var inside := sill + 22.0 * inward
		var hall := Vector2(sill.x, 281)
		for dx: int in [-9, 0, 9]:
			var axis := sill + Vector2(dx, 0)
			check(layout.segment_clear(axis - inward * 9, axis + inward * 9), "%s is open across the sill at offset %d" % [door[0], dx])
		for dx: int in [-25, 25]:
			var glass := sill + Vector2(dx, 0)
			check(not layout.segment_clear(glass - inward * 9, glass + inward * 9), "%s glazing blocks beside the opening" % door[0])
		check(walk_to(hall) and walk_to(inside) and Office.region_at(game.player) == door[0], "Enter %s with the party" % door[0])
		check(walk_to(hall) and Office.region_at(game.player) == Office.HALL, "Return from %s through the same door" % door[0])
	check(not layout.segment_clear(Vector2(321, 218), Vector2(345, 218)), "Planning partition joins the hall glass")
	check(not layout.segment_clear(Vector2(459, 218), Vector2(485, 218)), "Render partition joins the hall glass")
	check(layout.walkable(Vector2(471, 434)), "The service-room front aisle reaches the front glass")

func test_furniture() -> void:
	var layout := World.layout("office")
	for item_id: String in ["PlanningDraftDesk/Body", "MeetingMapTable/Body", "RenderPatchRack/Body",
			"PlaytestControllers/Body", "PlaytestSofa/Body", "SupportToolChest/Body", "ReviewDesk/Body", "EastVillageSign/Body"]:
		var item: Dictionary = layout.elements[item_id]
		var foot: Vector2 = item.point
		check(not layout.walkable(foot - Vector2(0, 6 if "Sign" not in item_id else 2)), "%s stops the player's feet" % item_id)
		var behind := {"point": foot - Vector2(0, 25), "kind": "hero"}
		var in_front := {"point": foot + Vector2(0, 4), "kind": "hero"}
		check(Layout.draw_before(behind, item) and Layout.draw_before(item, in_front), "%s sorts on the ground contact" % item_id)
	var post: Vector2 = layout.elements["EastVillageSign/Body"].point
	check(layout.walkable(post + Vector2(9, -1)) and layout.walkable(post + Vector2(0, 4)), "The projecting sign and its shadow leave ground beside the post clear")
	for where in [Vector2(188, 170), Vector2(404, 207), Vector2(352, 340), Vector2(721, 286)]:
		check(layout.walkable(where), "Office aisle at %s is open" % where)
	var record: Dictionary = game.progress_snapshot()
	var old_foot := Vector2(114, 146) # Previously open between two of the original desks.
	record.player = old_foot
	var restored: Dictionary = game.Save.normalize_progress(record)
	check(not restored.is_empty() and restored.player != old_foot and layout.walkable(restored.player), "A prior save under the drafting desk resolves to adjacent floor")

func test_waypoint() -> void:
	var office := World.layout("office")
	var village := World.layout("village")
	var mirror: Dictionary = office.elements[World.WAYPOINT_SITE]
	var reference: Dictionary = village.elements[World.WAYPOINT_SITE]
	check(mirror.texture == reference.texture and mirror.source == reference.source and mirror.rect == reference.rect,
		"The office and village use the same complete waypoint sprite and foot anchor")
	check(mirror.pose.x == reference.pose.x and mirror.pose.y == reference.pose.y and mirror.draw_order == reference.draw_order,
		"The office waypoint matches the village scale, orientation and depth order")
	check(mirror.point == World.WAYPOINTS.office and mirror.site_position == mirror.point, "The interaction stays at the office waypoint")
	check(mirror.passage == Layout.Passage.SOLID and mirror.footprint.size() == 1, "Only the base of the office waypoint is solid")
	var shift := Transform2D(0.0, mirror.point - reference.point)
	check(mirror.footprint == [Layout.transform_polygon(reference.footprint[0], shift)], "The office and village share the same base collision")
	check(office.walkable(World.waypoint_arrival("office")), "The landing spot in front of the office waypoint is clear")

func test_interactions() -> void:
	var original: Vector2 = game.player
	var supply = game.residents.area("office", "").actors.jiahao
	supply.reset(supply.home)
	game.player = supply.foot + Vector2(15, 0)
	check(World.walkable("office", game.player) and game.interaction() != "jiahao", "Supplies cannot be collected through the glass")
	game.player = supply.foot - Vector2(13, 0)
	check(game.interaction() == "jiahao", "The same clerk can be reached on the tea-room side")
	supply.reset()
	game.player = World.gate_sign_position("office", "to_village") + Vector2(0, 10)
	game.interact()
	check(game.state == game.State.EXPLORE and game.interaction() == "to_village" and game.note.contains("归档村"), "Reading beside the sign points to the village")
	game.player = original
	game.reset_trail()

func run() -> void:
	var path := "user://office-fit-%d.save" % OS.get_process_id()
	game = Game.instantiate()
	game.save_path = path
	root.add_child(game)
	game.set_process(false)
	game.select_starter(0)
	var gate: Dictionary = World.GATES.to_office
	game.player = World.approach(gate)
	check(game.start_crossing("to_office", gate.edge), "Enter through the village office door")
	for phase in 4:
		if game.is_boundary_crossing():
			game._process(game.timer + 0.001)
	check(game.location == "office" and game.state == game.State.EXPLORE, "Office arrival is playable")
	game.wildlife.grace_until = INF
	test_doors()
	test_furniture()
	test_waypoint()
	test_interactions()
	check(walk_to(Vector2(734, 281)) and walk_to(Vector2(734, 217)), "Return to the east sill around the divider")
	for tick in 60:
		if game.is_boundary_crossing():
			break
		game.walk(Vector2.RIGHT, 1.0 / 60.0)
	check(game.is_boundary_crossing(), "Walking outward through the visible sill starts the return to the village")
	for phase in 4:
		if game.is_boundary_crossing():
			game._process(game.timer + 0.001)
	check(game.location == "village" and game.state == game.State.EXPLORE, "Back in the village")
	game.queue_free()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("OFFICE ROUTES: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
