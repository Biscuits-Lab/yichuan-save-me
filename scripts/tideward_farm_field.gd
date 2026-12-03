extends RefCounted

const World = preload("res://scripts/tideward_world.gd")
const Farm = preload("res://scripts/tideward_farm.gd")
const OBJECTS = preload("res://assets/generated/tideward/farm/field-objects.png")
const ROUGH_SOIL := 0
const TILLED_SOIL := 1
const SEEDLING := 2
const YOUNG_PLANT := 3
const RIPE_CROPS := 4
const SEED_BAG := 7
const SPRITES := [
	Rect2(39, 137, 364, 195), Rect2(479, 139, 369, 194), Rect2(997, 173, 213, 155), Rect2(1408, 99, 286, 242),
	Rect2(56, 513, 339, 288), Rect2(501, 542, 326, 249), Rect2(926, 533, 350, 256), Rect2(1426, 536, 256, 261),
]

var ui: Node2D
var sprites: Array[AtlasTexture] = []

func _init(surface: Node2D) -> void:
	ui = surface
	for source in SPRITES:
		var sprite := AtlasTexture.new()
		sprite.atlas = OBJECTS
		sprite.region = source
		sprite.filter_clip = true
		sprites.append(sprite)

func icon(crop: int) -> Texture2D:
	return sprites[TILLED_SOIL if crop < 0 else RIPE_CROPS + crop]

func draw(origin: Vector2, camera: Rect2, viewport: Rect2, target: CanvasItem = null) -> void:
	var game: Node = ui.game
	if not game.farm.plots[0].open and not viewport.has_area():
		var element: Dictionary = World.layout("village").elements.get("farm", {})
		if not element.is_empty():
			var bag: Rect2 = element.bounds
			bag.position += origin
			ui.draw_map_texture(sprites[SEED_BAG], bag, camera, viewport, Rect2(), target)
	var time := Farm.now()
	for slot in range(World.FARM_PLOT_BEDS.size()):
		var bed := World.farm_bed(slot)
		bed.position += origin
		if not bed.intersects(camera):
			continue
		var plot: Dictionary = game.farm.plots[slot]
		ui.draw_map_texture(sprites[TILLED_SOIL if plot.open else ROUGH_SOIL], bed.grow(-1.5), camera, viewport, Rect2(), target)
		if plot.crop >= 0:
			draw_plants(plot, bed, time, camera, viewport, target)

func draw_plants(plot: Dictionary, bed: Rect2, time: int, camera: Rect2, viewport: Rect2, target: CanvasItem) -> void:
	var crop: Dictionary = Farm.CROPS[plot.crop]
	var remaining := int(plot.ready_at) - time
	var frame := SEEDLING if remaining > crop.seconds / 2.0 else YOUNG_PLANT
	if remaining <= 0:
		frame = RIPE_CROPS + int(plot.crop)
	var height := 10.0 if frame == SEEDLING else 16.0 if frame == YOUNG_PLANT else 24.0
	var sprite: AtlasTexture = sprites[frame]
	var size := sprite.get_size() * (height / sprite.get_height())
	for i in range(crop.yield):
		var spread := 0.0 if crop.yield == 1 else (-0.23 if i == 0 else 0.23)
		var foot := bed.position + bed.size * Vector2(0.5 + spread, 0.70 + spread * 0.24)
		ui.draw_map_texture(sprite, Rect2(foot - Vector2(size.x * 0.5, size.y), size), camera, viewport, Rect2(), target)
