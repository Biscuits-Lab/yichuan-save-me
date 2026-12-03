extends SceneTree

const Graph = preload("res://scripts/tideward_atlas_graph.gd")
const World = preload("res://scripts/tideward_world.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const Data = preload("res://scripts/tideward_data.gd")
const DEST := "res://output/tideward-atlas-production/references/"

class Plate extends Node2D:
	var view: Node
	var map_id := ""
	var bounds: Rect2

	func _draw() -> void:
		if map_id.is_empty():
			return
		var viewport := Rect2(0, 0, 960, 640)
		draw_rect(viewport, Color("dcc9a5"))
		var parent := Graph.parent_map(map_id)
		view.draw_map_preview(parent, viewport, bounds, self, "" if parent == map_id else map_id)

func _initialize() -> void:
	call_deferred("export_atlas")

func xy(point: Vector2) -> Array:
	return [point.x, point.y]

func habitat(profile: Dictionary, position: Vector2) -> Dictionary:
	var names := PackedStringArray()
	for id: String in profile.pets:
		var name: String = Data.creature(id).get("name", id)
		if name not in names:
			names.append(name)
	return {"name": profile.name, "xy": xy(position), "species": Array(names)}

func entry(id: String) -> Dictionary:
	var parent := Graph.parent_map(id)
	var kind := "surface" if parent == id else ("facility" if id == Rooms.COOP else "room")
	if id in Graph.Expedition.MAPS:
		kind = "expedition"
	elif Inner.contains(id):
		kind = "inner"
	var frame := Graph.bounds(id)
	var points := {}
	for key: String in Graph.points(id):
		var site: Dictionary = Graph.points(id)[key]
		points[key] = {"name": site.name, "xy": xy(site.pos), "actor": site.get("actor", false), "resident": Graph.resident_name(id, key), "role": site.get("role", "")}
	var links: Array[Dictionary] = []
	for edge in Graph.links(id):
		links.append({"to": edge.id, "type": edge.type, "xy": xy(edge.position), "dir": xy(edge.direction),
			"source": edge.source, "arrival": edge.get("anchor", ""), "condition": edge.get("gate", ""), "oneWay": edge.get("one_way", false)})
	var habitats: Array[Dictionary] = []
	if id in World.WILD:
		habitats.append(habitat(World.WILD[id], Graph.habitat_center(id)))
	if id == "office":
		for zone: Dictionary in Data.ZONES.values():
			habitats.append(habitat(zone, zone.marker))
	return {"title": Graph.title(id), "parent": parent, "kind": kind, "region": Graph.region(id),
		"box": xy(frame.position) + xy(frame.size), "points": points, "habitats": habitats, "links": links}

func export_atlas() -> void:
	var folder := ProjectSettings.globalize_path(DEST)
	DirAccess.make_dir_recursive_absolute(folder)
	var maps := {}
	for id: String in Graph.ids():
		maps[id] = entry(id)
	var registry := {"maps": maps, "player": {"id": "village", "xy": xy(World.VILLAGE_SPAWN)}}
	var file := FileAccess.open(DEST + "registry.json", FileAccess.WRITE)
	if file == null:
		quit(2)
		return
	file.store_string(JSON.stringify(registry, "  "))
	file.close()
	if DisplayServer.get_name() == "headless":
		print("Atlas registry: ", maps.size(), " pages")
		quit()
		return

	root.size = Vector2i(1280, 720)
	var g: Node = load("res://scenes/tideward.tscn").instantiate()
	g.save_path = folder.path_join("capture-%d.save" % OS.get_process_id())
	root.add_child(g)
	g.set_process(false)
	g.select_starter(0)
	g.clock = 9.0
	g.tell("")
	g.view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(DEST + "field-hud.png")
	g.state = g.State.COOP
	g.view.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(DEST + "coop-wide.png")
	g.state = g.State.EXPLORE

	var sub := SubViewport.new()
	sub.size = Vector2i(960, 640)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	sub.disable_3d = true
	sub.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	root.add_child(sub)
	var plate := Plate.new()
	plate.view = g.view
	sub.add_child(plate)
	for id: String in maps:
		if id == Rooms.COOP:
			continue
		plate.map_id = id
		plate.bounds = Graph.bounds(id)
		plate.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		if sub.get_texture().get_image().save_png(DEST + id + ".png") != OK:
			push_error("Could not capture " + id)
			quit(3)
			return
	print("Atlas capture: ", maps.size(), " pages")
	quit()

