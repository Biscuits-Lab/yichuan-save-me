extends RefCounted

const MOTION = preload("res://scripts/tideward_map_motion.gdshader")
const FOGFIR_WATER_COVERAGE = preload("res://assets/generated/tideward/map_kit/fogfir_g1_r01/forest-water-coverage-r01.png")
const FOGFIR_WATER_FIELD = preload("res://assets/generated/tideward/map_kit/fogfir_prototype_v01/fogfir-water-depth-field.png")
const FOGFIR_WATER_PIGMENT = preload("res://assets/generated/tideward/map_kit/fogfir_prototype_v01/fogfir-water-pigment.png")
const FOGFIR_WATER_RIPPLES = preload("res://assets/generated/tideward/map_kit/fogfir_prototype_v01/fogfir-water-ripples.png")
const MOTION_FPS := 24.0
const FLOW := {
	"coast": Vector2(2.4, 2.1),
	"forest": Vector2(1.25, 1.45),
	"desert": Vector2(1.15, 1.4),
	"press": Vector2(1.0, 1.6),
	"inner_press": Vector2(1.0, 1.6),
}

const SEQUENCE_GUIDE_DIR := "res://assets/generated/tideward/environment_flow/"
const SHORE = preload("res://assets/generated/tideward/environment_animation/shore.png")
const WATER_SEQUENCES := {
	"forest": [preload("res://assets/generated/tideward/environment_animation/stream.png"), 12, 8.0, 0.83],
	"press": [preload("res://assets/generated/tideward/environment_animation/channel.png"), 8, 8.0, 0.84],
	"inner_press": [preload("res://assets/generated/tideward/environment_animation/channel.png"), 8, 8.0, 0.84],
	"desert": [preload("res://assets/generated/tideward/environment_animation/pool.png"), 8, 4.0, 0.86],
	"coast": [preload("res://assets/generated/tideward/environment_animation/sea.png"), 8, 6.0, 0.62],
}

var surface: Node2D
var scenes: Dictionary = {}

func _init(canvas: Node2D) -> void:
	surface = canvas

func texture_for(id: String, base: Texture2D, time: float, sequence_time: float = -1.0) -> Texture2D:
	if not FLOW.has(id):
		return base
	if not scenes.has(id):
		scenes[id] = create_scene(id, base)
	var scene: Dictionary = scenes[id]
	var frame := floori(time * MOTION_FPS)
	var sequence_frame := floori(sequence_time * MOTION_FPS) if sequence_time >= 0.0 and scene.has_sequence else -1
	if frame != scene.frame or sequence_frame != scene.sequence_frame:
		scene.frame = frame
		scene.sequence_frame = sequence_frame
		scene.material.set_shader_parameter("sequence_time", sequence_frame / MOTION_FPS if sequence_frame >= 0 else -1.0)
		scene.material.set_shader_parameter("motion_time", frame / MOTION_FPS)
		scene.viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return scene.texture

func create_scene(id: String, art: Texture2D) -> Dictionary:
	var material := ShaderMaterial.new()
	material.shader = MOTION
	material.set_shader_parameter("water_flow", FLOW[id])
	var has_sequence := bind_water_sequence(material, id, art)

	material.set_shader_parameter("forest_catchment", id == "forest")
	if id == "forest":
		material.set_shader_parameter("forest_water_coverage", FOGFIR_WATER_COVERAGE)
		material.set_shader_parameter("forest_water_field", FOGFIR_WATER_FIELD)
		material.set_shader_parameter("forest_water_pigment", FOGFIR_WATER_PIGMENT)
		material.set_shader_parameter("forest_water_ripples", FOGFIR_WATER_RIPPLES)

	var viewport := SubViewport.new()
	viewport.name = "MapWater_" + id
	viewport.size = Vector2i(art.get_size())
	viewport.disable_3d = true
	viewport.world_2d = World2D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var ground := Sprite2D.new()
	ground.centered = false
	ground.texture = art
	ground.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	ground.material = material
	viewport.add_child(ground)
	surface.add_child(viewport)
	return {"viewport": viewport, "material": material, "texture": viewport.get_texture(), "frame": -1, "sequence_frame": -1, "has_sequence": has_sequence}

func bind_water_sequence(material: ShaderMaterial, id: String, art: Texture2D) -> bool:
	var guide_name := id
	var path := art.resource_path
	if id == "forest" and path.ends_with("/fogfir_g1_r02/forest-ground-r02.png"):
		guide_name = "forest_v04"
	elif id == "desert" and (path.ends_with("/outdoor_concept_r05/desert-ground.png") or path.ends_with("/registered/ground/desert.png")):
		guide_name = "desert_r05"
	elif id == "coast" and (path.ends_with("/coast_b01_p22/ground.png") or path.ends_with("/registered/ground/coast.png")):
		guide_name = "coast_b01"
	elif id == "inner_press" and path.ends_with("/field_remaster/inner_press-terrain.webp"):
		guide_name = "inner_press_remaster"
	elif not path.ends_with("/painted/ground/" + id + ".png"):
		return false
	var guide := load(SEQUENCE_GUIDE_DIR + guide_name + ".png") as Texture2D
	if guide == null or guide.get_size() != art.get_size():
		return false
	var sequence: Array = WATER_SEQUENCES[id]
	material.set_shader_parameter("sequence_guide", guide)
	material.set_shader_parameter("sequence_tiles", sequence[0])
	material.set_shader_parameter("sequence_count", sequence[1])
	material.set_shader_parameter("sequence_rate", sequence[2])
	material.set_shader_parameter("sequence_opacity", sequence[3])
	material.set_shader_parameter("sequence_shore", SHORE)
	return true
