extends RefCounted

const Layout = preload("res://scripts/tideward_map_layout.gd")
const Element = preload("res://scripts/tideward_map_element.gd")

static func read(area: String, connected_ground: Array, sites: Dictionary) -> Layout:
	var packed := load("res://scenes/tideward/maps/%s.tscn" % area) as PackedScene
	var map := packed.instantiate() as Node2D
	var layout := from_scene(map, connected_ground, sites)
	map.free()
	return layout

static func from_scene(map: Node2D, connected_ground: Array, sites: Dictionary) -> Layout:
	var backdrop: Sprite2D = map.get_node("Ground")
	var walkable: Node2D = map.get_node("Walkable")
	var props: Node2D = map.get_node("Elements")
	var ground := connected_ground.duplicate()
	var points := sites.duplicate(true)
	var scenery := {}
	var exit_region := Rect2()
	for node in walkable.get_children():
		var polygon := node as Polygon2D
		if polygon == null or polygon.polygon.size() < 3:
			continue
		var shape := Layout.transform_polygon(polygon.polygon, walkable.transform * polygon.transform)
		ground.append(shape)
		if node.name == &"Exit":
			exit_region = Layout.shape_bounds(shape)
			if points.has("leave_room"):
				points.leave_room.pos = Vector2(exit_region.get_center().x, exit_region.end.y)
	if props.visible:
		collect_elements(props, props.transform, "", points, scenery)
	var layout := Layout.new(ground, scenery, points)
	layout.texture = backdrop.texture
	layout.texture_rect = backdrop.transform * backdrop.get_rect()
	layout.exit_region = exit_region
	var roads := map.get_node_or_null("Roads") as Node2D
	if roads != null:
		for strip: Sprite2D in roads.get_children():
			layout.road_art.append({"texture": strip.texture, "rect": roads.transform * strip.transform * strip.get_rect()})
	return layout

static func collect_elements(group: Node2D, pose: Transform2D, path: String, points: Dictionary, scenery: Dictionary) -> void:
	for child in group.get_children():
		var node := child as Node2D
		if node == null or not node.visible:
			continue
		var id := path + str(node.name)
		var sprite := node as Element
		if sprite == null:
			collect_elements(node, pose * node.transform, id + "/", points, scenery)
			continue
		var element := sprite.placement(pose)
		if not sprite.site_id.is_empty() and points.has(sprite.site_id):
			id = sprite.site_id
			if not Vector2(points[id].pos).is_equal_approx(element.site_position):
				points[id].pos = element.site_position
		element.id = id
		element.kind = "scenery"
		scenery[id] = element

