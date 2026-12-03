extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const Entrance = preload("res://scripts/tideward_recruit_entrance.gd")
const LIFT := 0.20
const FLIP := 0.16
const DEAL := 0.78
const RESULT_SETTLE := 0.28
const DARK_IN := 1.0
const DARK_HOLD := 1.14
const GOLD_BREAK := 1.02
const DARK_OUT := 2.28
const LIGHT_BACK := 2.65
const LEGEND := 4
const EPIC := 3

const TURN_SOUND = preload("res://assets/audio/recruit/turn.wav")
const PRESS_SOUND = preload("res://assets/audio/recruit/press.wav")
const QUILL_SOUND = preload("res://assets/audio/recruit/quill.wav")
const LOW_BELL = preload("res://assets/audio/recruit/low-bell.wav")
const SUNBREAK_SOUND = preload("res://assets/audio/recruit/sunbreak.wav")

# Times on the card clock exclude the legend's character entrance.
const STYLES := {
	"常见": {
		"rank": 1, "tint": Color("afcf9d"), "light": Color("deebbd"), "cloth": Color("304c3a"),
		"hover": 0.12, "impact": 0.53, "shake": 1.6, "stamp": 0.56,
		"portrait": 0.57, "paint": 0.57, "painted": 0.68, "leave": 0.86, "end": 1.08,
		"chord": preload("res://assets/audio/recruit/common.wav"),
	},
	"稀有": {
		"rank": 2, "tint": Color("84bbeb"), "light": Color("b6e6ff"), "cloth": Color("243e5a"),
		"hover": 0.26, "impact": 0.68, "shake": 3.0, "stamp": 0.73,
		"portrait": 0.78, "paint": 0.78, "painted": 0.94, "leave": 1.22, "end": 1.45,
		"chord": preload("res://assets/audio/recruit/rare.wav"),
	},
	"史诗": {
		"rank": 3, "tint": Color("cc98e7"), "light": Color("edd3ff"), "cloth": Color("503456"),
		"hover": 0.44, "impact": 0.86, "shake": 4.8, "stamp": 0.91,
		"portrait": 0.93, "paint": 1.13, "painted": 1.62, "leave": 1.91, "end": 2.15,
		"chord": preload("res://assets/audio/recruit/epic.wav"),
	},
	"传说": {
		"rank": 4, "tint": Color("ffc75c"), "light": Color("ffdf91"), "cloth": Color("613619"),
		"hover": 0.64, "impact": 1.02, "shake": 7.0, "stamp": 1.17,
		"portrait": 1.20, "paint": 1.23, "painted": 1.62, "leave": 2.29, "end": 2.65,
		"chord": preload("res://assets/audio/recruit/legendary.wav"),
	},
}

const SOUNDS := {"turn": TURN_SOUND, "press": PRESS_SOUND, "quill": QUILL_SOUND, "bell": LOW_BELL, "sunbreak": SUNBREAK_SOUND}

var clips: Array[Dictionary] = []
var cues: Array[Dictionary] = []
var cards_end := 0.0
var duration := 0.0
var result_chord: AudioStream
var player: AudioStreamPlayer
var orchestra: AudioStreamPlaybackPolyphonic

static func flip_start(style: Dictionary) -> float:
	return LIFT + float(style.hover)

func prepare(ids: Array[String]) -> void:
	clear()
	cards_end = DEAL if ids.size() > 1 else 0.0
	var best := 0
	for id in ids:
		var rarity := Data.rarity(id)
		var style: Dictionary = STYLES[rarity]
		var profile: Dictionary = Entrance.PROFILES.get(id, {}) if style.rank == LEGEND else {}
		var entrance_time := float(profile.get("duration", 0.0))
		var clip := {
			"id": id, "rarity": rarity, "style": style, "start": cards_end,
			"end": cards_end + float(style.end) + entrance_time,
			"entrance_time": entrance_time,
		}
		clips.append(clip)
		add_card_cues(clip, profile)
		cards_end = clip.end
		if int(style.rank) > best:
			best = style.rank
			result_chord = style.chord
	duration = cards_end + (RESULT_SETTLE if ids.size() > 1 else 0.0)
	cues.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.time < b.time)

func sample(age: float) -> Dictionary:
	for index in clips.size():
		var clip := clips[index]
		if age < float(clip.start) or age >= float(clip.end):
			continue
		var local := age - float(clip.start)
		var entrance_age := local - flip_start(clip.style)
		var entrance_time := float(clip.entrance_time)
		return {"index": index, "card_age": local - clampf(entrance_age, 0.0, entrance_time),
			"entrance_age": entrance_age if entrance_age >= 0.0 and entrance_age < entrance_time else -1.0}
	return {}

func clear() -> void:
	stop_audio()
	clips.clear()
	cues.clear()
	cards_end = 0.0
	duration = 0.0
	result_chord = null

func add_card_cues(clip: Dictionary, profile: Dictionary) -> void:
	var style: Dictionary = clip.style
	var start := float(clip.start)
	var after_entrance := start + float(clip.entrance_time)
	var edge := flip_start(style)
	add_cue(start + 0.04, TURN_SOUND, 0.43)
	for cue: Array in profile.get("cues", []):
		var sound: AudioStream = STYLES[cue[1]].chord if STYLES.has(cue[1]) else SOUNDS[cue[1]]
		add_cue(start + edge + float(cue[0]) * float(clip.entrance_time), sound, cue[2], cue[3])
	add_cue(after_entrance + edge + 0.025, TURN_SOUND, 0.72, 1.22)
	add_cue(after_entrance + float(style.impact), PRESS_SOUND, 0.46 + 0.038 * int(style.rank))
	if style.rank == LEGEND:
		add_cue(after_entrance + DARK_IN, LOW_BELL, 0.54)
		add_cue(after_entrance + GOLD_BREAK + 0.05, SUNBREAK_SOUND, 0.78)
	if style.rank >= EPIC:
		add_cue(after_entrance + float(style.paint), QUILL_SOUND, 0.44)
	add_cue(after_entrance + float(style.painted), style.chord, 0.64)

func add_cue(time: float, sound: AudioStream, volume: float, pitch := 1.0) -> void:
	cues.append({"time": time, "sound": sound, "volume": linear_to_db(volume), "pitch": pitch})

func begin_audio(host: Node, resolved := false) -> void:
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
	if resolved and result_chord and orchestra:
		orchestra.play_stream(result_chord, 0.0, -3.0)

func stop_audio() -> void:
	orchestra = null
	if is_instance_valid(player):
		player.stop()

func tick_audio(previous: float, age: float) -> void:
	if not orchestra or age - previous > 0.25:
		return
	for cue in cues:
		if previous < float(cue.time) and age >= float(cue.time):
			orchestra.play_stream(cue.sound, 0.0, cue.volume, cue.pitch)

static func impulse(elapsed: float, duration: float, strength: float) -> Vector2:
	if elapsed < 0 or elapsed >= duration:
		return Vector2.ZERO
	var falloff := pow(1.0 - elapsed / duration, 1.65)
	return Vector2(cos(elapsed * 76), sin(elapsed * 59 + 0.6) * 0.57) * strength * falloff

static func shake(style: Dictionary, age: float) -> Vector2:
	return impulse(age - float(style.impact), 0.12 + 0.035 * int(style.rank), style.shake)

static func darkness(style: Dictionary, age: float) -> float:
	if style.rank != LEGEND:
		return 0.0
	return smoothstep(DARK_IN, DARK_HOLD, age) * (1.0 - smoothstep(DARK_OUT, LIGHT_BACK, age)) * 0.78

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
	var edge := flip_start(style) + FLIP
	if age < edge or age >= style.end:
		return
	var rank: int = style.rank
	var light: Color = style.light
	var bloom := smoothstep(edge, float(style.impact) + 0.13, age)
	var fade := 1.0 - smoothstep(style.painted - 0.08, style.end, age)
	var intensity := bloom * fade
	var spread := smoothstep(style.impact, style.painted, age)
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


