extends RefCounted

const World = preload("res://scripts/tideward_world.gd")
const MapLayout = preload("res://scripts/tideward_map_layout.gd")
const GROUND = preload("res://assets/generated/tideward/map_kit/coast_b01_p22/ground.png")
const ROLE_ATLASES := [
	preload("res://assets/generated/tideward/map_kit/coast_b01_p22/BoardwalkSpan1-role.png"),
	preload("res://assets/generated/tideward/map_kit/coast_b01_p22/BoardwalkSpan2-role.png"),
	preload("res://assets/generated/tideward/map_kit/coast_b01_p22/BoardwalkSpan3-role.png"),
	preload("res://assets/generated/tideward/map_kit/coast_b01_p22/BoardwalkSpan4-role.png"),
	preload("res://assets/generated/tideward/map_kit/coast_b01_p22/BoardwalkSpan5-role.png"),
	preload("res://assets/generated/tideward/map_kit/coast_b01_p22/BoardwalkSpan6-role.png"),
]
const WAKE_PHASE := [0.08, 0.54, 0.32, 0.74, 0.21, 0.61, 0.43, 0.90, 0.16, 0.70, 0.38]
enum BridgePixel { EMPTY, DECK, FASCIA, FRONT_POST }

var view: Node2D
var sea: Image
var hero_sheet: Image
var soles_by_frame := {}
var sections: Array[Dictionary] = []
var pier_tips: Array[Vector2] = []
var surface := Rect2()

func _init(renderer: Node2D) -> void:
	view = renderer

func prepare(layout: MapLayout) -> void:
	if not sections.is_empty():
		return
	sea = GROUND.get_image()
	for i in ROLE_ATLASES.size():
		var element: Dictionary = layout.elements["BoardwalkSpan%d" % (i + 1)]
		sections.append({"element": element, "role": ROLE_ATLASES[i].get_image()})
		# Adjacent sections share their end piling. The final span ends on dry land.
		var columns := [80.5, 151.5] if i < ROLE_ATLASES.size() - 1 else [80.5]
		for column: float in columns:
			pier_tips.append(element.pose * (element.rect.position + Vector2(column, 88.5)))

func project_point(point: Vector2, camera: Rect2) -> Vector2:
	return surface.position + (point - camera.position) * (surface.size / camera.size)

func foot_shape(frame: int) -> Dictionary:
	if soles_by_frame.has(frame):
		return soles_by_frame[frame]
	var art: Dictionary = view.field_hero_art
	if hero_sheet == null:
		hero_sheet = art.texture.get_image()
	var size := Vector2i(art.cell)
	@warning_ignore("integer_division")
	var origin := Vector2i(frame % int(art.columns), frame / int(art.columns)) * size
	var lowest := -1
	var columns: Array[int] = []
	for y in range(size.y - 1, -1, -1):
		for x in size.x:
			if hero_sheet.get_pixelv(origin + Vector2i(x, y)).a >= 0.99:
				columns.append(x)
		if not columns.is_empty():
			lowest = y
			break
	var heel := columns.duplicate()
	if lowest > 0:
		for x in size.x:
			if not heel.has(x) and (columns.has(x - 1) or columns.has(x + 1)):
				if hero_sheet.get_pixelv(origin + Vector2i(x, lowest - 1)).a > 0.99:
					heel.append(x)
	soles_by_frame[frame] = {"columns": heel, "lowest": lowest, "origin": origin}
	return soles_by_frame[frame]

func is_water(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.y < 293 or cell.y > 305 or cell.x >= sea.get_width():
		return false
	var color := sea.get_pixelv(cell)
	return color.g >= color.r + 0.049 and color.b >= color.r + 0.035

func draw_wakes(camera: Rect2, bounds: Rect2, clock: float) -> void:
	surface = bounds
	var layout := World.layout("coast")
	prepare(layout)
	var stroke := surface.size / camera.size * Vector2(1.0, 0.67)
	for i in pier_tips.size():
		var tip := pier_tips[i]
		if not camera.grow(12.0).has_point(tip):
			continue
		var x0 := floori(tip.x)
		var phase := fposmod(clock / 1.19 + float(WAKE_PHASE[i]), 1.0)
		for x in range(-3, 4):
			var point := Vector2(x0 + x, 293.01)
			var cell := Vector2i(point.floor())
			if is_water(cell):
				var color := sea.get_pixelv(cell).darkened(0.24)
				color.a = 0.39 if absi(x) <= 2 else 0.24
				view.draw_rect(Rect2(project_point(point, camera), stroke), color)
		for wave in range(2):
			var age := phase + float(wave)
			if age > 1.74:
				continue
			var radius := 3.84 + 2.16 * age
			var depth := 1.36 + 1.24 * age
			var fade := 0.92 * (1.0 - smoothstep(0.23, 1.18, age)) if wave == 0 else 0.60 * (1.0 - smoothstep(1.01, 1.74, age))
			var limit := mini(9, floori(radius))
			for x in range(-limit, limit + 1):
				if wave == 1 and ((x == 0 and i % 2 == 0) or (x == 3 and i % 3 == 1)):
					continue
				var u := minf(0.98, absf(float(x)) / radius)
				var arc := sqrt(maxf(0.0, 1.0 - u * u))
				var point := Vector2(x0 + x, 293.21 + depth * arc + maxf(0.0, age - 0.36) * 0.81)
				var cell := Vector2i(point.floor())
				var alpha := fade * lerpf(1.0, 0.60, u)
				if alpha < 0.08 or not is_water(cell) or (cell.y > 293 and layout.walkable(Vector2(cell) + Vector2(0.5, 0.5))):
					continue
				var color := Color(0.91, 0.97, 0.98, alpha) if age < 0.61 else Color(0.48, 0.77, 0.84, alpha)
				if wave == 1:
					color = Color(0.44, 0.80, 0.96, alpha)
				view.draw_rect(Rect2(project_point(point, camera), stroke), color)

func role_at(point: Vector2, section: Dictionary) -> int:
	var element: Dictionary = section.element
	var mask: Image = section.role
	var local: Vector2 = element.pose.affine_inverse() * point - element.rect.position
	var cell := Vector2i(local.floor())
	return mask.get_pixelv(cell).r8 if Rect2i(Vector2i.ZERO, mask.get_size()).has_point(cell) else BridgePixel.EMPTY

func on_deck(point: Vector2) -> bool:
	for section in sections:
		if role_at(point, section) == BridgePixel.DECK:
			return true
	return false

func draw_foot_contact(hero: Vector2, foot: Vector2, scale: float, frame: int, camera: Rect2) -> bool:
	var layout := World.layout("coast")
	var supported := sections.any(func(section: Dictionary) -> bool: return layout.on_footprint(section.element.id, hero))
	if not supported:
		return false
	var shape := foot_shape(frame)
	var anchor: Vector2 = view.field_hero_art.anchor
	var world_foot := camera.position + (foot.round() - surface.position) / (surface.size / camera.size)
	for x: int in shape.columns:
		var point := world_foot + Vector2(x, shape.lowest - 0.24) - anchor
		if on_deck(point + Vector2(0.12, 0.04)) and on_deck(point + Vector2(0.84, 0.52)):
			view.draw_rect(Rect2(project_point(point, camera), Vector2(scale, 0.5 * scale)), Color(0.16, 0.11, 0.085, 0.28))
	return true

func draw_front_pier(hero: Vector2, foot: Vector2, frame: int, camera: Rect2) -> void:
	var near_fascia := hero.y >= 288.6
	var at_fourth_post := Rect2(431.5, 276, 11.5, 4.5).grow(0.0001).has_point(hero)
	if not near_fascia and not at_fourth_post:
		return
	var shape := foot_shape(frame)
	var size := Vector2i(view.field_hero_art.cell)
	var zoom := surface.size / camera.size
	var origin: Vector2 = camera.position + (foot.round() - surface.position) / zoom - view.field_hero_art.anchor
	for y in range(maxi(0, shape.lowest - 2), shape.lowest + 1):
		for x in size.x:
			if hero_sheet.get_pixelv(shape.origin + Vector2i(x, y)).a < 0.99:
				continue
			var boot := Rect2(origin + Vector2(x, y), Vector2.ONE)
			for section in sections:
				var role := role_at(boot.position + Vector2(0.45, 0.45), section)
				if not ((near_fascia and role == BridgePixel.FASCIA) or (at_fourth_post and role == BridgePixel.FRONT_POST)):
					continue
				var element: Dictionary = section.element
				var pose: Transform2D = element.pose
				var rect: Rect2 = element.rect
				var overlap := (pose.affine_inverse() * boot).intersection(rect)
				if not overlap.has_area():
					continue
				var source := Rect2((overlap.get_center() - rect.position).floor(), Vector2.ONE)
				var clip := (pose * Rect2(rect.position + source.position, Vector2.ONE)).intersection(boot)
				if not clip.has_area():
					continue
				if role == BridgePixel.FRONT_POST and section.role.get_pixelv(Vector2i(source.position)).r8 != role:
					continue
				view.draw_texture_rect_region(element.texture, Rect2(project_point(clip.position, camera), clip.size * zoom), source)
				break

