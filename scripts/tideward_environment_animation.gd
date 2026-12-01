extends RefCounted

# The key is the texture after the map has assembled and sorted its scenery.
# A tree keeps the original destination, crop, tint, transform and footprint.
const TREES := {
	"maple": [preload("res://assets/generated/tideward/environment_animation/maple.png"), 8, 5],
	"orange_tree": [preload("res://assets/generated/tideward/environment_animation/orange_tree.png"), 8, 5],
	"cypress": [preload("res://assets/generated/tideward/environment_animation/cypress.png"), 8, 4],
	"palm": [preload("res://assets/generated/tideward/environment_animation/palm.png"), 10, 6],
	"bankcypress-complete": [preload("res://assets/generated/tideward/environment_animation/bankcypress.png"), 8, 4],
	"trailtree11-build02-uncropped": [preload("res://assets/generated/tideward/environment_animation/trailtree11.png"), 8, 5],
	"trailtree12-build02-uncropped": [preload("res://assets/generated/tideward/environment_animation/trailtree12.png"), 8, 5],
}
const LEAF = preload("res://assets/generated/tideward/environment_animation/leaf.png")
const LEAF_DRIFT = preload("res://assets/generated/tideward/environment_animation/leaf-drift.png")
const DUST = preload("res://assets/generated/tideward/environment_animation/dust.png")
const LEAF_SITES := {
	"forest": [
		["TrailTree12", Vector2(12, -35), 0.40, 5.75, LEAF],
		["TrailTree11", Vector2(-30, -32), 3.25, 6.75, LEAF_DRIFT],
		["MapleByWestTrail", Vector2(5, -30), 2.00, 6.25, LEAF],
	],
	"village": [
		["BorderScenery04", Vector2(9, -30), 1.80, 6.50, LEAF],
		["BorderScenery12", Vector2(4, -22), 4.00, 7.25, LEAF_DRIFT],
	],
}
const DUST_SITES := [
	[Rect2(153, 242, 85, 29), 0.60, 4.75],
	[Rect2(314, 268, 72, 24), 3.50, 6.00],
]

var enabled := true
var time := 0.0
var previous_clock := -1.0
var was_playing := false
var tree_art: Dictionary = {}
var plants := preload("res://scripts/tideward_plant_wind.gd").new()

func sample_clock(clock: float, playing: bool) -> void:
	if playing and was_playing and previous_clock >= 0.0:
		time += maxf(0.0, clock - previous_clock)
	previous_clock = clock
	was_playing = playing

func draw_tree(canvas: CanvasItem, item: Dictionary, rect: Rect2, source: Rect2) -> bool:
	if not enabled:
		return false
	if plants.draw(canvas, item, rect, source, time):
		return true
	var original: Texture2D = item.texture
	if not tree_art.has(original):
		var path := original.resource_path
		var sheet: Array = []
		if path.begins_with("res://assets/generated/tideward/map_kit/"):
			sheet = TREES.get(path.get_file().get_basename(), [])
			if not sheet.is_empty() and path.contains("/lighting_repaint/objects/"):
				sheet = [load(path.replace("/objects/", "/wind/")), sheet[1], sheet[2]]
		tree_art[original] = sheet
	var art: Array = tree_art[original]
	if art.is_empty():
		return false
	var phase := posmod(hash(item.id), int(art[1]))
	var frame := posmod(floori(time * int(art[2])) + phase, int(art[1]))
	source.position.x += frame * original.get_width()
	canvas.draw_texture_rect_region(art[0], rect, source, item.tint)
	return true

func draw_ground(canvas: CanvasItem, layout: RefCounted, location: String, origin: Vector2, camera: Rect2, surface: Rect2) -> void:
	if not enabled:
		return
	if location == "desert":
		for site: Array in DUST_SITES:
			var trail: Rect2 = site[0]
			trail.position += origin
			draw_burst(canvas, DUST, trail, camera, surface, site[1], site[2])
	for site: Array in LEAF_SITES.get(location, []):
		if not layout.elements.has(site[0]):
			continue
		var point: Vector2 = layout.elements[site[0]].point
		var trail := Rect2(origin + point + Vector2(site[1]), Vector2(47, 54))
		draw_burst(canvas, site[4], trail, camera, surface, site[2], site[3])

func draw_burst(canvas: CanvasItem, sheet: Texture2D, trail: Rect2, camera: Rect2, surface: Rect2, phase: float, period: float) -> void:
	var frame := floori(fposmod(time + phase, period) * 8.0)
	if frame >= 12:
		return
	var visible := trail.intersection(camera)
	if not visible.has_area():
		return
	var cell := sheet.get_size() / Vector2(12, 1)
	var uv_scale := cell / trail.size
	var source := Rect2(Vector2(cell.x * frame, 0) + (visible.position - trail.position) * uv_scale, visible.size * uv_scale)
	var zoom := surface.size / camera.size
	var dest := Rect2(surface.position + (visible.position - camera.position) * zoom, visible.size * zoom)
	canvas.draw_texture_rect_region(sheet, dest, source)
