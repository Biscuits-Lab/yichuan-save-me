extends SceneTree

const World = preload("res://scripts/tideward_world.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Terrain = preload("res://scripts/tideward_terrain.gd")
const Layout = preload("res://scripts/tideward_map_layout.gd")
const Data = preload("res://scripts/tideward_data.gd")

var failures := 0
var checks := 0
var game: Node
var save_path := "user://map-layout-test-%d.save" % OS.get_process_id()

func _initialize() -> void:
	call_deferred("run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(message)

func validate_area(layout: Layout, id: String) -> void:
	if Rooms.ROSTER.has(id):
		check(layout.texture != null and layout.texture.get_size() == layout.texture_rect.size
			and layout.texture_rect.encloses(layout.exit_region)
			and World.area_bounds(Rooms.ROSTER[id].map, id) == layout.texture_rect, "Room ground and doorway align for " + id)
	else:
		var source_size := World.MAP_SIZE * 2.0 if id in ["office", "village", "relay", "desert", "inner_relay"] else World.MAP_SIZE
		check(layout.texture != null and layout.texture.get_size() == source_size and layout.texture_rect.is_equal_approx(World.MAP_BOUNDS),
			"Ground artwork loads for " + id)
	check(not layout.elements.is_empty() and layout.elements.values().all(
		func(item: Dictionary) -> bool:
			if item.texture == null:
				return id in ["office", "coast"] and item.passage == Layout.Passage.SOLID and not item.footprint.is_empty()
			return item.bounds.has_area()),
		"Individual placed sprites load for " + id)

func test_editing() -> void:
	var scene := preload("res://scenes/tideward/maps/forest.tscn").instantiate()
	var elements: Node2D = scene.get_node("Elements")
	var source := Terrain.from_scene(scene, [], World.outdoor_points.forest)
	elements.hide()
	var empty := Terrain.from_scene(scene, [], World.outdoor_points.forest)
	check(source.texture == empty.texture and empty.elements.is_empty(),
		"Removing every element leaves the independent ground texture")
	elements.show()
	var arch: Sprite2D = elements.get_node("TrailArch")
	var translation := Vector2(24, 35)
	arch.position += translation
	arch.draw_order = Layout.DrawOrder.FOREGROUND
	var hut: Sprite2D = elements.get_node("PatrolHut")
	hut.position += translation
	var moved := Terrain.from_scene(scene, [], World.outdoor_points.forest)
	check(moved.on_footprint("TrailArch", Vector2(306, 181) + translation)
		and not moved.on_footprint("TrailArch", Vector2(306, 181)), "Moving a sprite moves its footprint")
	check(moved.elements.TrailArch.draw_order == Layout.DrawOrder.FOREGROUND
		and moved.elements.TrailArch.point == arch.position, "The inspector layer setting changes runtime depth")
	check(moved.points.forest_hut.pos.is_equal_approx(source.points.forest_hut.pos + translation),
		"Moving a building moves its interaction point")
	arch.passage = Layout.Passage.PASSABLE
	var opened := Terrain.from_scene(scene, [], World.outdoor_points.forest)
	check(opened.walkable(Vector2(306, 181) + translation), "Changing passability opens the original footprint")
	scene.free()

func test_forest() -> void:
	var forest := World.layout("forest")
	check(forest.segment_clear(Vector2(332, 215), Vector2(332, 137)), "Both sides of the ruin arch connect through its opening")
	check(forest.segment_clear(Vector2(384, 132), Vector2(384, 0)), "The northern dirt path reaches the next road")
	check(forest.segment_clear(Vector2(462, 226), Vector2(577, 225)), "The eastern grass around the ruins is connected")
	check(forest.segment_clear(Vector2(493, 352), Vector2(493, 424)), "The bridge floor connects both banks")
	check(not forest.walkable(Vector2(430, 394)) and not forest.walkable(Vector2(511, 390)), "The stream and bridge rail are solid")
	check(forest.walkable(Vector2(455, 136)) and not forest.walkable(Vector2(455, 151)),
		"The maple canopy can cover traversable ground and the trunk blocks the feet")
	var tree: Dictionary = forest.elements.MapleByNorthTrail
	check(Layout.draw_before({"kind": "hero", "point": Vector2(455, 136)}, tree)
		and Layout.draw_before(tree, {"kind": "hero", "point": Vector2(455, 177)}),
		"The tree sorts in front of a hero behind it and behind a hero in front")
	var arch: Image = forest.elements.TrailArch.texture.get_image()
	check(arch.get_pixel(arch.get_width() / 2, arch.get_height() * 0.83).a < 0.1, "The arch opening has transparent pixels")

func snap(name: String) -> void:
	for _frame in range(4):
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	check(image.save_png("res://output/previews/map-layout-" + name + ".png") == OK, "Rendered " + name)

func run() -> void:
	for map in World.LOCATIONS:
		validate_area(World.layout(map), map)
	for room in Rooms.ROSTER:
		validate_area(World.layout(Rooms.ROSTER[room].map, room), room)
	test_editing()
	test_forest()
	check(World.layout("village").segment_clear(Vector2(727, 249), Vector2(744, 249)),
		"The visible shoulder of the village road does not contain a seam")
	check(World.layout("village").segment_clear(Vector2(398, 327), Vector2(398, 333)),
		"The village square joins the southern lane by the nest")
	check(World.layout("desert").segment_clear(Vector2(382, 294), Vector2(382, 304)),
		"The open desert junction connects to the southern passage")
	var render := DisplayServer.get_name() != "headless"
	if render:
		DirAccess.make_dir_recursive_absolute("res://output/previews")
		change_scene_to_file("res://scenes/main.tscn")
		await snap("title")
		current_scene.queue_free()
		await process_frame
	game = preload("res://scenes/tideward.tscn").instantiate()
	game.save_path = save_path
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	game.select_starter(0)
	game.tell("")
	game.location = "forest"
	game.chapter = World.Chapter.OASIS
	game.player = Vector2(332, 215)
	game.reset_trail()
	game.walk(Vector2.UP, 0.62)
	check(game.player.y < 145.0, "Actual player movement crosses the ruin arch")
	game.player = Vector2(493, 391)
	game.reset_trail()
	game.walk(Vector2.RIGHT, 0.36)
	check(game.player.x < 506.5 and game.player.x > 500.0, "A long frame cannot skip a bridge rail")
	if render:
		for example in [
			["forest-arch", "forest", "", Vector2(332, 179)],
			["forest-behind-maple", "forest", "", Vector2(455, 136)],
			["forest-in-front", "forest", "", Vector2(455, 177)],
			["forest-bridge", "forest", "", Vector2(493, 389)],
			["village", "village", "", World.VILLAGE_SPAWN],
			["office", "office", "", Data.SPAWN],
			["inn", "village", Rooms.INN, Vector2(384, 382)],
			["coast", "coast", "", Vector2(350, 275)],
		]:
			game.location = example[1]
			game.room_id = example[2]
			game.player = example[3]
			game.reset_trail()
			game.view.queue_redraw()
			await snap(example[0])
		var north: Dictionary = World.GATES.to_desert
		game.location = "forest"
		game.room_id = ""
		game.player = north.edge - north.dir * 2.0
		game.reset_trail()
		game.walk(north.dir, 0.05)
		check(game.state == game.State.CROSSING, "The rebuilt north road crosses into the adjacent map")
		if game.state == game.State.CROSSING:
			game._process(game.CROSSING_TIME * 0.5)
			await snap("forest-road")
	for suffix in ["", ".bak", ".tmp"]:
		var path: String = save_path + suffix
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("TIDEWARD MAP LAYOUT: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
