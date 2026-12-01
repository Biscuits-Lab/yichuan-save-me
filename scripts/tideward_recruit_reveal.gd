extends RefCounted

const EDGE := 0.23
const DYE := 0.43
const IMPACT := 0.64
const DARK_IN := 0.72
const DARK_HOLD := 0.86
const GOLD_BREAK := 1.20
const CARD_RISE := 1.40
const DARK_OUT := 3.36
const LIGHT_BACK := 3.94
const LEGEND := 4
const EPIC := 3

const TURN_SOUND = preload("res://assets/audio/recruit/turn.wav")
const PRESS_SOUND = preload("res://assets/audio/recruit/press.wav")
const QUILL_SOUND = preload("res://assets/audio/recruit/quill.wav")
const LOW_BELL = preload("res://assets/audio/recruit/low-bell.wav")
const SUNBREAK_SOUND = preload("res://assets/audio/recruit/sunbreak.wav")

# All visual and audio cues use time since this paid draw was committed.
const STYLES := {
	"常见": {
		"rank": 1, "tint": Color("afcf9d"), "light": Color("deebbd"), "cloth": Color("304c3a"),
		"shake": 1.6, "stamp": 0.76, "portrait": 0.85, "paint": 0.85, "painted": 0.98, "end": 1.04,
		"chord": preload("res://assets/audio/recruit/common.wav"),
	},
	"稀有": {
		"rank": 2, "tint": Color("84bbeb"), "light": Color("b6e6ff"), "cloth": Color("243e5a"),
		"shake": 3.0, "stamp": 0.81, "portrait": 0.94, "paint": 0.94, "painted": 1.15, "end": 1.23,
		"chord": preload("res://assets/audio/recruit/rare.wav"),
	},
	"史诗": {
		"rank": 3, "tint": Color("cc98e7"), "light": Color("edd3ff"), "cloth": Color("503456"),
		"shake": 4.8, "stamp": 0.90, "portrait": 0.99, "paint": 1.37, "painted": 2.02, "end": 2.12,
		"chord": preload("res://assets/audio/recruit/epic.wav"),
	},
	"传说": {
		"rank": 4, "tint": Color("ffc75c"), "light": Color("ffdf91"), "cloth": Color("613619"),
		"shake": 7.0, "stamp": 1.54, "portrait": 1.72, "paint": 2.27, "painted": 3.18, "end": 4.02,
		"chord": preload("res://assets/audio/recruit/legendary.wav"),
	},
}

var player: AudioStreamPlayer
var orchestra: AudioStreamPlaybackPolyphonic

func begin_audio(host: Node, style: Dictionary, reduced: bool) -> void:
	if DisplayServer.get_name() == "headless" or "--no-audio" in OS.get_cmdline_user_args():
		return
	if not is_instance_valid(player):
		player = AudioStreamPlayer.new()
		var bank := AudioStreamPolyphonic.new()
		bank.polyphony = 6
		player.stream = bank
		player.volume_db = -10
		host.add_child(player)
	stop_audio()
	player.play()
	orchestra = player.get_stream_playback() as AudioStreamPlaybackPolyphonic
	if reduced:
		orchestra.play_stream(style.chord, 0.0, -3.0)
	else:
		orchestra.play_stream(TURN_SOUND)

func stop_audio() -> void:
	orchestra = null
	if is_instance_valid(player):
		player.stop()

func tick_audio(previous: float, age: float, style: Dictionary) -> void:
	if not orchestra:
		return
	var rank: int = style.rank
	if previous < IMPACT and age >= IMPACT:
		orchestra.play_stream(PRESS_SOUND, 0.0, -8.0 + rank * 1.5, 1.15 - rank * 0.075)
	if rank == LEGEND and previous < DARK_HOLD and age >= DARK_HOLD:
		orchestra.play_stream(LOW_BELL)
	if rank == LEGEND and previous < GOLD_BREAK and age >= GOLD_BREAK:
		orchestra.play_stream(SUNBREAK_SOUND)
	if rank >= EPIC and previous < style.paint and age >= style.paint:
		orchestra.play_stream(QUILL_SOUND, 0.0, -3, 1.0 if rank == EPIC else 0.83)
	if previous < style.painted and age >= style.painted:
		orchestra.play_stream(style.chord)

static func impulse(elapsed: float, duration: float, strength: float) -> Vector2:
	if elapsed < 0 or elapsed >= duration:
		return Vector2.ZERO
	var falloff := pow(1.0 - elapsed / duration, 1.65)
	return Vector2(cos(elapsed * 76), sin(elapsed * 59 + 0.6) * 0.57) * strength * falloff

static func shake(style: Dictionary, age: float) -> Vector2:
	var offset := impulse(age - IMPACT, 0.12 + 0.035 * style.rank, style.shake)
	if style.rank == LEGEND:
		offset += impulse(age - DARK_HOLD, 0.31, 8.0)
		offset += impulse(age - GOLD_BREAK, 0.27, 9.0)
	return offset

static func darkness(style: Dictionary, age: float) -> float:
	if style.rank != LEGEND:
		return 0.0
	return smoothstep(DARK_IN, DARK_HOLD, age) * (1.0 - smoothstep(DARK_OUT, LIGHT_BACK, age))

static func star(ui: Node2D, at: Vector2, size: float, color: Color) -> void:
	if size < 0.75:
		return
	var points := PackedVector2Array([
		at + Vector2(0, -size), at + Vector2(0.21, -0.24) * size, at + Vector2(0.76, 0) * size,
		at + Vector2(0.21, 0.24) * size, at + Vector2(0, size), at + Vector2(-0.21, 0.24) * size,
		at + Vector2(-0.76, 0) * size, at + Vector2(-0.21, -0.24) * size,
	])
	ui.draw_colored_polygon(points, color)

static func arc_stroke(ui: Node2D, at: Vector2, radius: Vector2, angle: float, sweep: float, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for n in 18:
		points.append(at + Vector2.from_angle(angle + sweep * n / 17.0) * radius)
	ui.draw_polyline(points, color, width, true)

# The flourishes follow the card's silhouette. Their scale is measured in folio pixels.
static func flourishes(ui: Node2D, at: Vector2, style: Dictionary, age: float) -> void:
	if age < DYE or age >= style.end:
		return
	var rank: int = style.rank
	var light: Color = style.light
	var bloom := smoothstep(DYE, IMPACT + 0.13, age)
	var fade := 1.0 - smoothstep(style.painted - 0.08, style.end, age)
	var intensity := bloom * fade
	var spread := smoothstep(IMPACT, style.painted, age)
	var radius := Vector2(145, 197) + Vector2(16, 24) * spread
	if rank >= 2:
		for side in 2:
			var angle := -1.23 + side * PI + spread * 0.24
			arc_stroke(ui, at, radius, angle, 0.98 * bloom, Color(light, intensity * 0.83), 2.1)
			if rank >= EPIC:
				arc_stroke(ui, at, radius + Vector2(8, 7), angle + 0.13, 0.67 * bloom, Color(light, intensity * 0.63), 1.15)
	if rank == LEGEND:
		for index in 28:
			var ray := Vector2.from_angle(index * TAU / 28.0)
			var outer := ray * (radius + Vector2(9, 8))
			var length := (12.0 if index % 3 else 26.0) * bloom
			ui.draw_line(at + outer, at + outer + ray * length, Color(light, intensity * 0.72), 1.4, true)
	for index in 2 + rank * 3:
		var phase := fmod(index * 0.618034, 1.0)
		var angle := phase * TAU - 0.7
		var ray := Vector2.from_angle(angle)
		var offset := ray * (radius + Vector2(9, 5) * sin(index * 2.2))
		var drift := Vector2(sin(index * 1.2) * 8.0, -18.0 - phase * 21.0) * spread
		var pos := at + offset + drift
		var alpha := intensity * (0.55 + 0.45 * sin(phase * 5.0 + age * 5.0) ** 2)
		var col := Color(light, alpha)
		if rank == 1:
			ui.draw_line(pos, pos + Vector2(4, -3), col, 1.5, true)
		else:
			star(ui, pos, (3.2 + 3.1 * phase) * bloom, col)

static func alpha_mask(image: Image) -> ImageTexture:
	image.convert(Image.FORMAT_RGBA8)
	var rgba := image.get_data()
	for index in range(0, rgba.size(), 4):
		rgba[index] = 255
		rgba[index + 1] = 255
		rgba[index + 2] = 255
	var mask := Image.create_from_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, rgba)
	return ImageTexture.create_from_image(mask)

static func paint_portrait(ui: Node2D, atlas: Texture2D, source: Rect2, mask: Texture2D, rect: Rect2, style: Dictionary, age: float) -> void:
	if age < style.portrait:
		return
	var progress := smoothstep(style.paint, style.painted, age)
	if progress >= 1.0:
		ui.draw_texture_rect_region(atlas, rect, source)
		return
	if style.rank < EPIC:
		ui.draw_texture_rect_region(atlas, rect, source, Color(1, 1, 1, progress))
		return
	var appear := smoothstep(style.portrait, style.portrait + 0.09, age)
	var rim := Color(style.light, 0.9 * appear)
	for offset in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2)]:
		ui.draw_texture_rect(mask, Rect2(rect.position + offset, rect.size), false, rim)
	ui.draw_texture_rect(mask, rect, false, Color(Color("1a1021"), appear))
	if progress <= 0.0:
		return
	# Stagger columns of source pixels so the wet edge follows the sprite's alpha.
	var columns := mini(21, int(source.size.x))
	for column in columns:
		var left := floorf(source.size.x * column / columns)
		var right := floorf(source.size.x * (column + 1) / columns)
		var x := (left + right) * 0.5 / source.size.x
		var slope := 0.31 * x + 0.035 * sin(x * 11)
		var fill := clampf(progress * 1.38 - slope, 0, 1)
		var wet := clampf(progress * 1.38 - slope + 0.045, 0, 1)
		var scale := rect.size / source.size
		var band := Rect2(left, source.size.y * (1 - wet), right - left, source.size.y * wet)
		if band.has_area():
			ui.draw_texture_rect_region(mask, Rect2(rect.position + band.position * scale, band.size * scale), band, Color(style.light))
		band = Rect2(left, source.size.y * (1 - fill), right - left, source.size.y * fill)
		if band.has_area():
			ui.draw_texture_rect_region(atlas, Rect2(rect.position + band.position * scale, band.size * scale), Rect2(source.position + band.position, band.size))

static func banner(ui: Node2D, origin: Vector2, scale: float, label: String, style: Dictionary, age: float, grain: Texture2D) -> void:
	if age < style.stamp:
		return
	var rank: int = style.rank
	var beat := clampf((age - style.stamp) / 0.29, 0, 1)
	var land := smoothstep(0, 0.60, beat)
	var pop := lerpf(0.67, 1.0, land) + 0.15 * sin(PI * beat)
	var base := Vector2(148 - 26 * (1 - land), 152 + 19 * (1 - land))
	ui.draw_set_transform(origin + base * scale, -0.055 * (1 - beat), Vector2.ONE * pop * scale)
	var light: Color = style.light
	var cloth: Color = style.cloth
	var hem := PackedVector2Array([Vector2(-108,-48), Vector2(103,-48), Vector2(91,0), Vector2(103,48), Vector2(-108,48), Vector2(-100,0)])
	ui.draw_colored_polygon(hem, Color(cloth.darkened(0.25), 0.98))
	var weave := Rect2(grain.get_size() * 0.28, grain.get_size() * 0.4)
	ui.draw_texture_rect_region(grain, Rect2(-97, -40, 178, 80), weave, Color(cloth.lightened(0.15), 0.36))
	var border := PackedVector2Array([Vector2(-100,-43),Vector2(95,-43),Vector2(84,0),Vector2(95,43),Vector2(-100,43)])
	ui.draw_polyline(border, Color(light,0.82), 1.6, true)
	for sign_y in [-1, 1]:
		ui.draw_line(Vector2(-98, sign_y*38), Vector2(-68, sign_y*38), Color(light,0.55), 1, true)
	var size := 45 + rank * 5
	ui.centered(label, Rect2(-94, -51, 179, 74), size, light, true)
	ui.draw_line(Vector2(-58, 30), Vector2(-26,30), Color(light,0.66), 1.2, true)
	ui.draw_line(Vector2(24, 30), Vector2(56,30), Color(light,0.66), 1.2, true)
	for index in rank:
		star(ui, Vector2((index - (rank - 1)*0.5)*11 - 1, 30), 4.3, light)
	ui.draw_set_transform(origin, 0, Vector2.ONE * scale)


