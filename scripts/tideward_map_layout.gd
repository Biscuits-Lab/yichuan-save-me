extends RefCounted

const ResidentRoutes = preload("res://scripts/tideward_resident_routes.gd")

enum Passage { PASSABLE, FLOOR, SOLID }
enum DrawOrder { GROUND, FEET, FOREGROUND }

const CELL_SIZE := 16.0
const SWEEP_STEP := 1.5
const ACTOR_RADIUS := 8.0

var route_barriers: Array = []
var elements: Dictionary
var points: Dictionary
var texture: Texture2D
var texture_rect: Rect2
var road_art: Array[Dictionary] = []
var exit_region: Rect2
var _cells: Dictionary = {}

func _init(ground: Array, scenery: Dictionary, sites: Dictionary) -> void:
	elements = scenery.duplicate()
	points = sites
	for shape in ground:
		_index(shape, "floor")
	for id in points:
		if points[id].get("actor", false) and not points[id].get("mobile", false) and id not in ResidentRoutes.PROFILES:
			var foot: Vector2 = points[id].pos
			_index(Vector3(foot.x, foot.y, ACTOR_RADIUS), "solid", id)
	for id in elements:
		var object: Dictionary = elements[id]
		match object.passage:
			Passage.FLOOR:
				for shape in object.footprint:
					_index(shape, "floor")
			Passage.SOLID:
				for shape in object.footprint:
					_index(shape, "solid", id)

func _index(shape: Variant, layer: String, id: String = "") -> void:
	var bounds := shape_bounds(shape)
	var first := _cell_at(bounds.position)
	var last := _cell_at(bounds.end)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var cell := Vector2i(x, y)
			if not _cells.has(cell):
				_cells[cell] = {"floor": [], "solid": []}
			_cells[cell][layer].append(shape if id.is_empty() else {"id": id, "shape": shape})

static func _cell_at(point: Vector2) -> Vector2i:
	return Vector2i((point / CELL_SIZE).floor())

static func shape_bounds(shape: Variant) -> Rect2:
	if shape is Rect2:
		return shape
	if shape is Vector3:
		return Rect2(Vector2(shape.x, shape.y), Vector2.ZERO).grow(shape.z)
	var bounds := Rect2(shape[0], Vector2.ZERO)
	for point: Vector2 in shape:
		bounds = bounds.expand(point)
	return bounds

static func transform_polygon(polygon: PackedVector2Array, pose: Transform2D) -> PackedVector2Array:
	var transformed := PackedVector2Array()
	for point in polygon:
		transformed.append(pose * point)
	return transformed

static func _contains(shape: Variant, point: Vector2) -> bool:
	if shape is Rect2:
		return shape.has_point(point)
	if shape is Vector3:
		return point.distance_squared_to(Vector2(shape.x, shape.y)) < shape.z * shape.z
	return Geometry2D.is_point_in_polygon(point, shape)

func walkable(point: Vector2, ignored_element: String = "", static_floor := false) -> bool:
	if not static_floor:
		for rail: Array in route_barriers:
			if Geometry2D.get_closest_point_to_segment(point,rail[0],rail[1]).distance_squared_to(point) <= 36.0: return false
	var cell: Variant = _cells.get(_cell_at(point))
	if cell == null:
		return false
	for solid: Dictionary in cell.solid:
		if solid.id != ignored_element and _contains(solid.shape, point):
			return false
	for shape in cell.floor:
		if _contains(shape, point):
			return true
	return false

func on_footprint(id: String, point: Vector2) -> bool:
	for shape in elements.get(id, {}).get("footprint", []):
		if _contains(shape, point):
			return true
	return false

func segment_clear(from: Vector2, to: Vector2) -> bool:
	var steps := maxi(1, ceili(from.distance_to(to) / SWEEP_STEP))
	for i in range(1, steps + 1):
		if not walkable(from.lerp(to, float(i) / steps)):
			return false
	return true

func nearest_floor(point: Vector2, radius: int) -> Vector2:
	if walkable(point):
		return point
	var nearest := Vector2.INF
	var distance := float(radius * radius) + 1.0
	for y in range(-radius, radius + 1, 2):
		for x in range(-radius, radius + 1, 2):
			var offset := Vector2(x, y)
			if offset.length_squared() < distance and walkable(point + offset):
				nearest = point + offset
				distance = offset.length_squared()
	return nearest

static func draw_before(a: Dictionary, b: Dictionary) -> bool:
	var order_a: int = a.get("draw_order", DrawOrder.FEET)
	var order_b: int = b.get("draw_order", DrawOrder.FEET)
	if order_a != order_b:
		return order_a < order_b
	var foot_a: Vector2 = a.point
	var foot_b: Vector2 = b.point
	if foot_a.y != foot_b.y:
		return foot_a.y < foot_b.y
	# Ground contacts at the same depth put the object in front of the character.
	if a.kind != b.kind:
		if a.kind == "scenery" or b.kind == "scenery":
			return b.kind == "scenery"
		return a.kind < b.kind
	return a.get("id", "") < b.get("id", "")
