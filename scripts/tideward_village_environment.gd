extends RefCounted

const PREFIX := "res://assets/generated/tideward/map_kit/"
const EAST := preload("res://assets/generated/tideward/village_environment_frames/east-maple.png")
const HONEY := preload("res://assets/generated/tideward/village_environment_frames/honey.png")
const OLIVE := preload("res://assets/generated/tideward/village_environment_frames/olive.png")
const MAPLE := preload("res://assets/generated/tideward/environment_animation/maple.png")
const CYPRESS := preload("res://assets/generated/tideward/environment_animation/cypress.png")
const LEAF := preload("res://assets/generated/tideward/environment_animation/leaf.png")
const DRIFT := preload("res://assets/generated/tideward/environment_animation/leaf-drift.png")
const TREE_FRAMES := {
	PREFIX + "outdoor_concept_r04/village-east-maple.png": EAST,
	PREFIX + "pilot_fogfir_light_r07/maple-honey.png": HONEY,
	PREFIX + "pilot_fogfir_light_r07/maple-olive-edge.png": OLIVE,
	PREFIX + "props/maple.png": MAPLE,
	PREFIX + "props/cypress.png": CYPRESS,
}

var enabled := true
var elapsed := 0.0
var last_clock := -1.0
var was_active := false

func tick(clock: float, active: bool) -> void:
	if active and was_active and clock > last_clock:
		elapsed += clock - last_clock
	last_clock = clock
	was_active = active

func tree(texture: Texture2D) -> Texture2D:
	if enabled:
		return TREE_FRAMES.get(texture.resource_path)
	return null

func frame_offset(atlas: Texture2D, id: String) -> float:
	var fps := 4 if atlas == CYPRESS else 5
	var frame := (floori(elapsed * fps) + (id.hash() & 7)) % 8
	return frame * (atlas.get_width() / 8.0)

func draw_leaves(view: Node2D, camera: Rect2, surface: Rect2) -> void:
	if not enabled:
		return
	leaf(view, LEAF, Rect2(602, 231, 42, 47), camera, surface, 0.37, 3.8)
	leaf(view, DRIFT, Rect2(706, 260, 41, 46), camera, surface, 2.15, 4.7)

func leaf(view: Node2D, atlas: Texture2D, area: Rect2, camera: Rect2, surface: Rect2,
		offset: float, period: float) -> void:
	if not camera.intersects(area):
		return
	var phase := floori(fposmod(elapsed + offset, period) * 8.0)
	if phase <= 0 or phase >= 11:
		return
	var size := Vector2(56, 64)
	var visible := area.intersection(camera)
	var texels := size / area.size
	var source := Rect2(Vector2(phase * size.x, 0.0) + (visible.position - area.position) * texels, visible.size * texels)
	var zoom := surface.size / camera.size
	var screen := Rect2(surface.position + (visible.position - camera.position) * zoom, visible.size * zoom)
	view.draw_texture_rect_region(atlas, screen, source, Color(1.0, 0.94, 0.83, 0.95))

