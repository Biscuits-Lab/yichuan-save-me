@tool
extends Sprite2D

const Layout = preload("res://scripts/tideward_map_layout.gd")

@export var passage := Layout.Passage.PASSABLE
@export var draw_order := Layout.DrawOrder.FEET:
	set(value):
		draw_order = value
		z_index = value
## Vertices are local to the sprite's foot anchor and follow its transform.
@export var footprints: Array[PackedVector2Array] = []:
	set(value):
		footprints = value
		queue_redraw()
@export var preview_footprints := false:
	set(value):
		preview_footprints = value
		queue_redraw()
## Optional key from this area's interaction points.
@export var site_id := ""
@export var site_offset := Vector2.ZERO

func _draw() -> void:
	if Engine.is_editor_hint() and preview_footprints:
		for polygon in footprints:
			if polygon.size() >= 3:
				draw_colored_polygon(polygon, Color(1.0, 0.37, 0.15, 0.46))

func placement(parent_transform: Transform2D) -> Dictionary:
	var pose := parent_transform * transform
	var shapes: Array = []
	for polygon in footprints:
		if polygon.size() >= 3:
			shapes.append(Layout.transform_polygon(polygon, pose))
	var quad := get_rect() if texture != null else Rect2()
	var source := Rect2()
	if texture != null:
		source = region_rect if region_enabled else Rect2(Vector2.ZERO, texture.get_size())
		source.size /= Vector2(hframes, vframes)
		source.position += Vector2(frame_coords) * source.size
	var artwork := pose
	if flip_h or flip_v:
		var center := quad.get_center()
		var reflection := Transform2D(0, Vector2(-1 if flip_h else 1, -1 if flip_v else 1), 0, Vector2.ZERO)
		reflection.origin = center - reflection * center
		artwork *= reflection
	return {
		"passage": passage, "footprint": shapes, "draw_order": draw_order,
		"point": pose.origin, "site_id": site_id, "site_position": pose * site_offset,
		"texture": texture, "pose": artwork, "rect": quad, "source": source,
		"bounds": pose * quad, "tint": modulate * self_modulate,
	}
