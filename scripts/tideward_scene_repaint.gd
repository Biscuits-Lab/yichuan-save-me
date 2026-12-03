extends RefCounted

const Catalog = preload("res://assets/generated/tideward/map_kit/lighting_repaint/catalog.gd")
const IndoorFurniture = preload("res://assets/generated/tideward/map_kit/indoor_grounds/furniture_catalog.gd")
const FURNITURE_MASKS = preload("res://assets/generated/tideward/map_kit/indoor_grounds/furniture-shadows.png")
const Layout = preload("res://scripts/tideward_map_layout.gd")
const MASKS = preload("res://assets/generated/tideward/map_kit/lighting_repaint/shadow_masks.png")
const B01_CORE_SHA := "19b89ae0638c4467b0749f933b09bb70d79be6557228dd92e6c2cf4b79bac80c"
# Window or lamp position in the corresponding room's world coordinates.
const LIGHTS := {
	"general_store": Vector2(113, 155), "inn_room": Vector2(208, 139),
	"archive_hall": Vector2(395, 105), "chart_store": Vector2(171, 158),
	"forest_hut": Vector2(164, 175), "relay_room": Vector2(376, 168),
	"desert_tent": Vector2(196, 263), "lighthouse_room": Vector2(187, 136),
	"mine_watch": Vector2(130, 162),
}
var textures: Dictionary = {}
var road_crops: Dictionary = {}
var coast_inputs: Dictionary = {}

func art(path: String) -> Texture2D:
	if not textures.has(path):
		textures[path] = load(path)
	return textures[path]

func pixel_digest(texture: Texture2D) -> String:
	var pixels := texture.get_image()
	pixels.convert(Image.FORMAT_RGBA8)
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(pixels.get_data())
	return digest.finish().hex_encode()

func has_registered_coast_shadows(original: Texture2D) -> bool:
	if original.resource_path == "res://assets/generated/tideward/map_kit/coast_b01_p22/ground.png":
		return true
	if not original.resource_path.is_empty() or original.get_size() != Vector2(768, 512):
		return false
	if not coast_inputs.has(original):
		coast_inputs[original] = pixel_digest(original) == B01_CORE_SHA
	return coast_inputs[original]

func ground(area: String, original: Texture2D) -> Texture2D:
	var choices: Dictionary = Catalog.GROUNDS.get(area, {})
	var key := original.resource_path
	if area == "coast" and has_registered_coast_shadows(original):
		key = "@coast_b01"
	return art(choices[key]) if choices.has(key) else original

func road(original: Texture2D) -> Texture2D:
	if road_crops.has(original):
		return road_crops[original]
	var result := original
	if original is AtlasTexture and original.atlas != null:
		var path: String = original.atlas.resource_path
		if path.begins_with("res://assets/generated/tideward/map_kit/coast_b01_p22/"):
			path = "" # Artist-registered coast atlas, shared by both neighboring maps.
		if Catalog.SLEEVES.has(path):
			var match_key := pixel_digest(original)
			var candidates: Dictionary = Catalog.SLEEVES[path]
			if candidates.has(match_key):
				result = art(candidates[match_key])
		elif Catalog.ROADS.has(path):
			var crop := original.duplicate() as AtlasTexture
			crop.atlas = art(Catalog.ROADS[path])
			result = crop
	elif Catalog.ROADS.has(original.resource_path):
		result = art(Catalog.ROADS[original.resource_path])
	road_crops[original] = result
	return result

func place(area: String, item: Dictionary, map_origin: Vector2, owns_shadows: bool, visible: Array[Dictionary]) -> void:
	var texture: Texture2D = item.texture
	var placed_furniture := IndoorFurniture.PROPS.has(texture.resource_path)
	var spec: Array = IndoorFurniture.PROPS[texture.resource_path] if placed_furniture else Catalog.PROPS.get(texture.resource_path, [])
	if area in ["village", "office"] or spec.is_empty():
		visible.append(item)
		return
	if area in ["mine", "press", "inner_archive", "inner_relay", "inner_press"] and Catalog.VARIANTS.has(texture.resource_path):
		var alternatives: Array = Catalog.VARIANTS[texture.resource_path]
		var index := posmod(hash(item.id), alternatives.size() + 1)
		if index < alternatives.size():
			spec = alternatives[index]
	item.texture = art(spec[0])
	if not owns_shadows and item.tint.a > 0.01:
		if spec[4]:
			object_shadows(area, item, map_origin, spec, visible, FURNITURE_MASKS if placed_furniture else MASKS)
		elif texture.resource_path.get_file().begins_with("wall_"):
			wall_contact(item, spec, visible, FURNITURE_MASKS if placed_furniture else MASKS)
	visible.append(item)

func as_rect(values: Array) -> Rect2:
	return Rect2(values[0], values[1], values[2], values[3])

func add_shadow(item: Dictionary, suffix: String, uv: Array, transform: Transform2D, tint: Color, visible: Array[Dictionary], masks: Texture2D = MASKS) -> void:
	if absf(transform.determinant()) < 0.001:
		return
	var unit := Rect2(0, 0, 1, 1)
	var color := tint
	color.a *= float(item.tint.a)
	visible.append({
		"kind":"scenery", "id":str(item.id) + suffix, "site_id":"", "draw_order":Layout.DrawOrder.GROUND,
		"point":item.point, "pose":transform, "rect":unit, "source":as_rect(uv),
		"texture":masks, "bounds":transform * unit, "tint":color,
		"passage":Layout.Passage.PASSABLE, "footprint":[],
	})

func wall_contact(item: Dictionary, spec: Array, visible: Array[Dictionary], masks: Texture2D) -> void:
	var rect: Rect2 = item.rect
	var pose: Transform2D = item.pose
	var along := pose.x * rect.size.x
	var under := pose.y.normalized() * 5.0
	var start := pose * Vector2(rect.position.x, rect.end.y) - under * 0.53
	add_shadow(item, "/base", spec[3], Transform2D(along, under, start), Color(0.13, 0.12, 0.16, 0.36), visible, masks)

func object_shadows(area: String, item: Dictionary, map_origin: Vector2, spec: Array, visible: Array[Dictionary], masks: Texture2D) -> void:
	var source: Rect2 = item.source
	var rect: Rect2 = item.rect
	var pose: Transform2D = item.pose
	var box := as_rect(spec[1]).intersection(source)
	if not box.has_area():
		return
	var ratio := rect.size / source.size
	var body := Rect2(rect.position + (box.position - source.position) * ratio, box.size * ratio)
	var left := pose * Vector2(body.position.x, body.end.y)
	var across := pose.x * body.size.x
	var height := (pose.y * body.size.y).length()
	var foot := left + across * 0.5
	var shift := Vector2(0.46, -0.29) * minf(height, 145.0)
	var cool := Color(0.19, 0.23, 0.30, 0.44)
	if LIGHTS.has(area):
		var away := (foot - map_origin - Vector2(LIGHTS[area])).normalized()
		if absf(away.y) < 0.12:
			away.y = -0.12 if away.y < 0 else 0.12
		shift = away * clampf(height * 0.36, 4.0, 44.0)
		cool = Color(0.20, 0.16, 0.21, 0.40)
	elif area.begins_with("inner_") or area in ["mine", "press"]:
		shift *= 0.72
		cool = Color(0.10, 0.16, 0.24, 0.48)
	# The last row of the silhouette lands on the actual sprite foot. Its top travels away from the light.
	add_shadow(item, "/cast", spec[2], Transform2D(across, -shift, left + shift), cool, visible, masks)
	var contact_depth := Vector2(0.0, clampf(height * 0.13, 4.5, 17.0))
	add_shadow(item, "/contact", spec[3], Transform2D(across, contact_depth, left - contact_depth * (13.0 / 24.0)), Color(0.10, 0.11, 0.15, 0.67), visible, masks)
