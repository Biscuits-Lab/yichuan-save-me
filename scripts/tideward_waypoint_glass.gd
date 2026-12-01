extends RefCounted

const World = preload("res://scripts/tideward_world.gd")
const GLASS = preload("res://scripts/tideward_waypoint_glass.gdshader")

class Preview:
	var surface: SubViewport
	var canvas: Node2D
	var icon: SubViewport

var ui: Node2D
var previews: Dictionary = {}
var lens: SubViewport
var lens_map := ""
var animated := false

func _init(surface: Node2D) -> void:
	ui = surface

func surface(size: Vector2i, label: String) -> SubViewport:
	var result := SubViewport.new()
	result.name = label
	result.size = size
	result.disable_3d = true
	result.transparent_bg = true
	result.world_2d = World2D.new()
	result.render_target_update_mode = SubViewport.UPDATE_DISABLED
	ui.add_child(result)
	return result

func preview(map_id: String) -> Preview:
	if not previews.has(map_id):
		var result := Preview.new()
		result.surface = surface(Vector2i(World.MAP_SIZE), "WaypointMap_" + map_id)
		result.canvas = Node2D.new()
		result.canvas.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		result.canvas.draw.connect(ui.draw_map_preview.bind(map_id, World.MAP_BOUNDS, World.MAP_BOUNDS, result.canvas))
		result.surface.add_child(result.canvas)
		result.surface.render_target_update_mode = SubViewport.UPDATE_ONCE
		previews[map_id] = result
	return previews[map_id]

func projection(pixels: int, label: String, art: Texture2D, motion: bool, icon: bool) -> SubViewport:
	var result := surface(Vector2i(pixels, pixels), label)
	var screen := ColorRect.new()
	screen.size = Vector2(result.size)
	var material := ShaderMaterial.new()
	material.shader = GLASS
	material.set_shader_parameter("map_art", art)
	material.set_shader_parameter("ripples", motion)
	material.set_shader_parameter("icon", icon)
	screen.material = material
	result.add_child(screen)
	result.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if motion else SubViewport.UPDATE_ONCE
	return result

func texture_for(map_id: String, motion: bool) -> Texture2D:
	if lens == null:
		lens = projection(512, "WaypointGlass", preview(map_id).surface.get_texture(), motion, false)
	elif map_id != lens_map or motion != animated:
		var screen: ColorRect = lens.get_child(0)
		var material: ShaderMaterial = screen.material
		material.set_shader_parameter("map_art", preview(map_id).surface.get_texture())
		material.set_shader_parameter("ripples", motion)
		lens.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if motion else SubViewport.UPDATE_ONCE
	lens_map = map_id
	animated = motion
	return lens.get_texture()

func icon_for(map_id: String) -> Texture2D:
	var map := preview(map_id)
	if map.icon == null:
		map.icon = projection(80, "WaypointIcon_" + map_id, map.surface.get_texture(), false, true)
	return map.icon.get_texture()

func refresh() -> void:
	if not previews.has("village"):
		return
	# The village preview includes the active save's planted fields.
	var village: Preview = previews.village
	village.canvas.queue_redraw()
	village.surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	if village.icon != null:
		village.icon.render_target_update_mode = SubViewport.UPDATE_ONCE
	if lens_map == "village" and not animated:
		lens.render_target_update_mode = SubViewport.UPDATE_ONCE
