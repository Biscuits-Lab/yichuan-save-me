extends RefCounted
## Draw only the real M2 mirror aperture; all unlock and transfer rules stay in the run.
const SITE := "fold_relay"
const SURFACE := "relay"
const INNER := "inner_relay"
const FADE_IN := 0.24
const SIZE := Vector2i(160, 156)
var _shape := PackedVector2Array([
	Vector2(76, 39), Vector2(87, 39), Vector2(98, 45), Vector2(106, 51),
	Vector2(113, 63), Vector2(115, 76), Vector2(115, 143), Vector2(109, 148),
	Vector2(51, 148), Vector2(46, 143), Vector2(46, 78), Vector2(48, 67),
	Vector2(54, 56), Vector2(61, 48), Vector2(68, 43)
])
var _texture: ImageTexture
var _first_ready := {}
var _previous_game := 0

func matches(location: String, site: String) -> bool:
	return site == SITE and (location == SURFACE or location == INNER)

func seed_restored_field(surface_ready: bool, inner_ready: bool, clock: float, game_instance: int) -> void:
	# View-only initialization; neither save data nor gameplay readiness is written.
	_previous_game = game_instance
	_first_ready.clear()
	if surface_ready:
		_first_ready[SURFACE] = clock - FADE_IN - 0.001
	if inner_ready:
		_first_ready[INNER] = clock - FADE_IN - 0.001

func amount(location: String, ready: bool, is_active_field: bool, clock: float, game_instance: int) -> float:
	if not ready:
		return 0.0
	if game_instance != _previous_game:
		_first_ready.clear()
		_previous_game = game_instance
	# One short ramp per side in this visit to the run; the ready look then stands still.
	if not _first_ready.has(location):
		if not is_active_field:
			return 0.0
		_first_ready[location] = clock
	return 0.8 * smoothstep(0.0, FADE_IN, maxf(0.0, clock - float(_first_ready[location])))

func texture() -> ImageTexture:
	if _texture != null:
		return _texture
	var px := Image.create_empty(SIZE.x, SIZE.y, false, Image.FORMAT_RGBA8)
	px.fill(Color.TRANSPARENT)
	for y in range(39, 149):
		for x in range(46, 116):
			if not Geometry2D.is_point_in_polygon(Vector2(x + 0.5, y + 0.5), _shape):
				continue
			var edge_dist := INF
			for i in range(_shape.size()):
				var a := _shape[i]
				var b := _shape[(i + 1) % _shape.size()]
				edge_dist = minf(edge_dist, Vector2(x, y).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(x, y), a, b)))
			var cyan := maxf(0.0, 1.0 - edge_dist / 8.0)
			var low := clampf((y - 45.0) / 105.0, 0.0, 1.0)
			var sheen := maxf(0.0, 1.0 - absf(float(x) + 0.28 * y - 108.0) / 13.0)
			var speck := float((x * 11 + y * 17) % 9) / 9.0
			var core := Color("#172d54").lerp(Color("#265674"), 0.2 + 0.4 * low)
			core = core.lerp(Color("#8dbdde"), 0.34 * cyan + 0.18 * sheen + 0.025 * speck)
			core.a = 0.89
			px.set_pixel(x, y, core)
	_texture = ImageTexture.create_from_image(px)
	return _texture

var _wet_pool: ImageTexture

func wet_pool() -> ImageTexture:
	if _wet_pool != null:
		return _wet_pool
	var img := Image.create_empty(48, 38, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for y in range(38):
		for x in range(48):
			var radial := Vector2((x - 23.5)/24.0, (y - 15.0)/15.0).length()
			var broad := maxf(0.0, 1.0 - radial)
			var ripple := 0.55 + 0.45 * pow(0.5 + 0.5 * sin(y * 2.7 + x * 0.12), 2.0)
			var local := pow(broad, 1.6) * 0.20
			var reflection := maxf(0.0, 1.0-absf(x-23.5)/7.0) * maxf(0.0, 1.0-absf(y-23.0)/14.0)
			local += reflection * ripple * 0.075
			img.set_pixel(x,y,Color(0.77, 0.48, 0.24, local))
	_wet_pool = ImageTexture.create_from_image(img)
	return _wet_pool