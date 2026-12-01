extends RefCounted

const SEA := preload("res://assets/generated/tideward/coast_b01_environment/sea.png")
const WEST := preload("res://assets/generated/tideward/coast_b01_environment/shore-west.png")
const EAST := preload("res://assets/generated/tideward/coast_b01_environment/shore-east.png")
var enabled := true
var elapsed := 0.0
var previous_time := -1.0
var active_last := false

func tick(clock: float, active: bool) -> void:
	if active and active_last and clock > previous_time:
		elapsed += clock - previous_time
	previous_time = clock
	active_last = active

func draw(view: Node2D, camera: Rect2, surface: Rect2) -> void:
	if not enabled:
		return
	var sea_frame := floori(elapsed * 6.0) % 8
	stamp(view, SEA, Rect2(279,141,50,17), camera, surface, sea_frame, 8, 0.72)
	stamp(view, SEA, Rect2(414,363,48,17), camera, surface, (sea_frame+3)%8, 8, 0.76)
	stamp(view, WEST, Rect2(152,367,45,27), camera, surface, floori(elapsed*6.0)%12, 12, 0.88)
	stamp(view, EAST, Rect2(520,360,47,25), camera, surface, (floori(elapsed*6.0)+5)%12, 12, 0.88)

func stamp(view: Node2D, atlas: Texture2D, area: Rect2, camera: Rect2, surface: Rect2,
		frame: int, count: int, opacity: float) -> void:
	if not area.intersects(camera):
		return
	var size := Vector2(atlas.get_width()/float(count), atlas.get_height())
	var visible := area.intersection(camera)
	var texels := size / area.size
	var uv := Rect2(Vector2(frame*size.x, 0.0) + (visible.position-area.position)*texels, visible.size*texels)
	var zoom := surface.size / camera.size
	var screen := Rect2(surface.position+(visible.position-camera.position)*zoom, visible.size*zoom)
	view.draw_texture_rect_region(atlas, screen, uv, Color(1,1,1,opacity))

