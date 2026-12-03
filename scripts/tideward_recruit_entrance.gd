extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const FieldArt = preload("res://scripts/tideward_field_art.gd")

# Each cue is a fraction of the entrance, followed by its sound, volume and pitch.
const PROFILES := {
	"elegant_penguin": {
		"duration": 2.52, "reveal": 0.69, "pose": 9, "entry": Vector2(30, -18), "lean": 0.08,
		"light": Color("7ebfe0"), "lamp": Vector2(0.88, 0.16), "drift": -1.0, "fog": 0.15,
		"cues": [[0.20, "稀有", 0.31, 1.48], [0.70, "press", 0.33, 1.45]],
		"far": preload("res://assets/generated/tideward/recruitment/entrances/elegant_penguin.webp"),
		"near": preload("res://assets/generated/tideward/recruitment/entrances/elegant_penguin-ground.webp"),
	},
	"chiikawa_cloud": {
		"duration": 2.50, "reveal": 0.70, "pose": 4, "entry": Vector2(-35, 18), "lean": -0.10,
		"light": Color("f5bc64"), "lamp": Vector2(0.23, 0.26), "drift": 1.0, "fog": 0.10,
		"cues": [[0.21, "turn", 0.30, 0.78], [0.71, "press", 0.48, 0.93]],
		"far": preload("res://assets/generated/tideward/recruitment/entrances/chiikawa_cloud.webp"),
		"near": preload("res://assets/generated/tideward/recruitment/entrances/chiikawa_cloud-ground.webp"),
	},
	"snow_king": {
		"duration": 2.58, "reveal": 0.71, "pose": 9, "entry": Vector2(-15, -40), "lean": -0.065,
		"light": Color("9fe2ff"), "lamp": Vector2(0.34, 0.34), "drift": -1.0, "fog": 0.17,
		"cues": [[0.24, "quill", 0.36, 1.43], [0.67, "press", 0.50, 0.75]],
		"far": preload("res://assets/generated/tideward/recruitment/entrances/snow_king.webp"),
		"near": preload("res://assets/generated/tideward/recruitment/entrances/snow_king-ground.webp"),
	},
	"loopy": {
		"duration": 2.48, "reveal": 0.70, "pose": 5, "entry": Vector2(48, 38), "lean": 0.13,
		"light": Color("eb85ab"), "lamp": Vector2(0.67, 0.37), "drift": 1.0, "fog": 0.16,
		"cues": [[0.18, "常见", 0.25, 0.77], [0.72, "press", 0.44, 1.68]],
		"far": preload("res://assets/generated/tideward/recruitment/entrances/loopy.webp"),
		"near": preload("res://assets/generated/tideward/recruitment/entrances/loopy-ground.webp"),
	},
	"pocket_bell_cat": {
		"duration": 2.55, "reveal": 0.72, "pose": 9, "entry": Vector2(-51, 13), "lean": 0.07,
		"light": Color("f8c863"), "lamp": Vector2(0.205, 0.24), "drift": -1.0, "fog": 0.072,
		"cues": [[0.18, "bell", 0.28, 1.72], [0.32, "bell", 0.28, 1.99], [0.48, "bell", 0.34, 2.18]],
		"far": preload("res://assets/generated/tideward/recruitment/entrances/pocket_bell_cat.webp"),
		"near": preload("res://assets/generated/tideward/recruitment/entrances/pocket_bell_cat-ground.webp"),
	},
	"nightledger_mage": {
		"duration": 2.70, "reveal": 0.73, "pose": 9, "entry": Vector2(25, 15), "lean": -0.07,
		"light": Color("f7854c"), "lamp": Vector2(0.62, 0.57), "drift": 1.0, "fog": 0.10,
		"cues": [[0.25, "quill", 0.38, 0.79], [0.68, "史诗", 0.28, 0.82]],
		"far": preload("res://assets/generated/tideward/recruitment/entrances/nightledger_mage.webp"),
		"near": preload("res://assets/generated/tideward/recruitment/entrances/nightledger_mage-ground.webp"),
	},
	"trailbell_fox": {
		"duration": 2.56, "reveal": 0.71, "pose": 4, "entry": Vector2(-105, 8), "lean": -0.12,
		"light": Color("b2de95"), "lamp": Vector2(0.61, 0.10), "drift": -1.0, "fog": 0.17,
		"cues": [[0.19, "turn", 0.35, 1.32], [0.57, "quill", 0.45, 1.52]],
		"far": preload("res://assets/generated/tideward/recruitment/entrances/trailbell_fox.webp"),
		"near": preload("res://assets/generated/tideward/recruitment/entrances/trailbell_fox-ground.webp"),
	},
	"gpt_princess": {
		"duration": 2.61, "reveal": 0.72, "pose": 9, "entry": Vector2(0, -51), "lean": 0.04,
		"light": Color("93ecd3"), "lamp": Vector2(0.31, 0.32), "drift": 1.0, "fog": 0.092,
		"cues": [[0.26, "turn", 0.32, 0.91], [0.57, "press", 0.37, 1.07], [0.75, "稀有", 0.34, 1.12]],
		"far": preload("res://assets/generated/tideward/recruitment/entrances/gpt_princess.webp"),
		"near": preload("res://assets/generated/tideward/recruitment/entrances/gpt_princess-ground.webp"),
	},
}
const PROPS := {
	"cog": preload("res://assets/generated/tideward/recruitment/entrances/cog.webp"),
	"iris": preload("res://assets/generated/tideward/recruitment/entrances/iris.webp"),
	"bell": preload("res://assets/generated/tideward/recruitment/entrances/bell.webp"),
	"ring": preload("res://assets/generated/tideward/recruitment/entrances/ring.webp"),
	"cup": preload("res://assets/generated/tideward/recruitment/entrances/cup.webp"),
	"lantern": preload("res://assets/generated/tideward/recruitment/entrances/lantern.webp"),
	"flag": preload("res://assets/generated/tideward/recruitment/entrances/flag.webp"),
	"staff": preload("res://assets/generated/tideward/recruitment/entrances/staff.webp"),
	"bubble": preload("res://assets/generated/tideward/recruitment/entrances/bubble.webp"),
	"book": preload("res://assets/generated/tideward/recruitment/entrances/book.webp"),
	"arrow": preload("res://assets/generated/tideward/recruitment/entrances/arrow.webp"),
	"page": preload("res://assets/generated/tideward/recruitment/entrances/page.webp"),
}
const DARK := Color("08090e")
const GROUND_TOP := 311.0 / 432.0

var view: Node2D
var halo: GradientTexture2D
var actor_regions: Dictionary = {}
var origin := Vector2.ZERO
var scale_factor := 1.0
var curtain := 1.0

func _init(surface: Node2D) -> void:
	view = surface

static func envelope(age: float, start: float, up: float, down: float, end: float) -> float:
	return smoothstep(start, up, age) * (1.0 - smoothstep(down, end, age))

static func portrait_region(sheet: Image, pose: int) -> Rect2i:
	@warning_ignore("integer_division")
	var cell := Rect2i(Vector2i(pose % 4, pose / 4) * FieldArt.PET_CELL, FieldArt.PET_CELL)
	var used := sheet.get_region(cell).get_used_rect()
	return Rect2i(cell.position + used.position, used.size) if used.has_area() else cell

func draw(frame: Rect2, id: String, seconds: float) -> void:
	var profile: Dictionary = PROFILES[id]
	var age := seconds / float(profile.duration)
	curtain = envelope(age, 0.0, 0.076, 0.90, 1.0)
	origin = frame.position + frame.size * Vector2(0.50, 0.54)
	scale_factor = frame.size.y / 410.0
	view.draw_set_transform(Vector2.ZERO)
	view.draw_rect(frame, Color(DARK, curtain))
	var travel := smoothstep(0.13, 0.87, age)
	var extent := frame.size * lerpf(1.035, 1.079, travel)
	var drift := (travel - 0.5) * frame.size.x * 0.026 * float(profile.drift)
	var far := Rect2(frame.get_center() - extent / 2.0 + Vector2(drift, 0), extent)
	var near := Rect2(far.position + Vector2(drift * 1.38, extent.y * GROUND_TOP), Vector2(extent.x, extent.y * (1.0 - GROUND_TOP)))
	var exposure := envelope(age, 0.055, 0.43, 0.87, 1.0)
	var shade := lerpf(0.025, 0.93, exposure)
	draw_plate(profile.far, far, frame, Color(shade, shade, shade, curtain))
	draw_plate(profile.near, near, frame, Color(shade, shade, shade, curtain))
	var lamp := (far.position + extent * Vector2(profile.lamp) - origin) / scale_factor
	var ground := (far.position.y + extent.y * 0.81 - origin.y) / scale_factor
	var color: Color = profile.light
	var flicker := 0.86 + 0.10 * sin(age * 25.0) + 0.04 * sin(age * 59.0 + 0.4)
	glow(lamp, Vector2(302, 276), color, exposure * 0.23 * flicker)
	draw_props(id, age, color, lamp, ground)
	draw_actor(id, profile, age, ground)
	for band in 3:
		var at := Vector2(-180.0 + band * 177.0 + (age - 0.5) * 115.0 * float(profile.drift), 54.0 + band * 42.0)
		glow(at, Vector2(588, 72 + 11 * band), color, exposure * float(profile.fog) * (1.0 - band * 0.17))
	view.draw_set_transform(Vector2.ZERO)
	var matte := Vector2(frame.size.x, frame.size.y * 0.034)
	view.draw_rect(Rect2(frame.position, matte), Color(DARK, curtain * 0.75))
	view.draw_rect(Rect2(Vector2(frame.position.x, frame.end.y - matte.y), matte), Color(DARK, curtain * 0.75))

func draw_plate(texture: Texture2D, rect: Rect2, clip: Rect2, color: Color) -> void:
	var area := rect.intersection(clip)
	if area.has_area():
		var uv := texture.get_size() / rect.size
		view.draw_texture_rect_region(texture, area, Rect2((area.position - rect.position) * uv, area.size * uv), color)

func glow(at: Vector2, size: Vector2, color: Color, opacity: float) -> void:
	if opacity <= 0.003:
		return
	if not halo:
		var gradient := Gradient.new()
		gradient.offsets = PackedFloat32Array([0.0, 0.36, 0.64, 1.0])
		gradient.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.54), Color(1, 1, 1, 0.13), Color(1, 1, 1, 0)])
		halo = GradientTexture2D.new()
		halo.gradient = gradient
		halo.fill = GradientTexture2D.FILL_RADIAL
		halo.fill_from = Vector2(0.5, 0.5)
		halo.fill_to = Vector2(1.0, 0.5)
		halo.width = 192
		halo.height = 192
	view.draw_set_transform(origin + at * scale_factor, 0, Vector2.ONE * scale_factor)
	view.draw_texture_rect(halo, Rect2(-size / 2.0, size), false, Color(color, opacity * curtain))

func prop(key: String, at: Vector2, width: float, opacity: float, angle := 0.0, pivot := 0.5, depth := 1.0) -> void:
	if opacity <= 0.003:
		return
	var texture: Texture2D = PROPS[key]
	var height := width * texture.get_height() / texture.get_width()
	view.draw_set_transform(origin + at * scale_factor, angle, Vector2(1.0, depth) * scale_factor)
	view.draw_texture_rect(texture, Rect2(-width / 2.0, -height * pivot, width, height), false, Color(Color.WHITE, opacity * curtain))

func draw_actor(id: String, profile: Dictionary, age: float, ground: float) -> void:
	var reveal := float(profile.reveal)
	var silhouette := smoothstep(reveal - 0.18, reveal - 0.035, age)
	if silhouette <= 0.0:
		return
	var atlas: Texture2D = view.creature_atlas(id)
	var pose := int(profile.pose) if age < reveal + 0.13 else Data.portrait_frame(id)
	var key := "%s/%d" % [id, pose]
	if not actor_regions.has(key):
		actor_regions[key] = Rect2(portrait_region(atlas.get_image(), pose))
	var source: Rect2 = actor_regions[key]
	var shown := smoothstep(reveal, reveal + 0.058, age)
	var arrival := smoothstep(reveal - 0.095, reveal + 0.11, age)
	var exit := 1.0 - smoothstep(0.905, 1.0, age)
	var at := Vector2(0, ground) + Vector2(profile.entry) * (1.0 - arrival)
	var size := source.size * (188.0 * lerpf(0.84, 1.0, arrival) / source.size.y)
	var color: Color = profile.light
	glow(at + Vector2((0.5 - float(profile.lamp.x)) * 28.0, 1.0), Vector2(size.x * 1.24, size.x * 0.22), DARK, silhouette * exit * 0.83)
	glow(at - Vector2(0, 104), Vector2(254, 254), color, (0.12 + 0.20 * shown) * silhouette * exit)
	view.draw_set_transform(origin + at * scale_factor, float(profile.lean) * (1.0 - arrival), Vector2.ONE * scale_factor)
	var box := Rect2(Vector2(-size.x / 2.0, -size.y), size)
	view.draw_texture_rect_region(atlas, box, source, Color(0.10, 0.10, 0.11, silhouette * exit * curtain))
	if shown > 0.0:
		view.draw_texture_rect_region(atlas, box, source, Color(Color.WHITE, shown * exit * curtain))

func draw_props(id: String, age: float, color: Color, lamp: Vector2, ground: float) -> void:
	match id:
		"elegant_penguin":
			var beam := envelope(age, 0.085, 0.20, 0.77, 0.96)
			var scan := lerpf(-250, 40, smoothstep(0.10, 0.72, age))
			view.draw_set_transform(origin, 0, Vector2.ONE * scale_factor)
			view.draw_colored_polygon(PackedVector2Array([lamp, Vector2(scan - 62, ground), Vector2(scan + 36, ground + 7)]), Color(color, beam * curtain * 0.13))
			var lift := smoothstep(0.20, 0.59, age)
			var glass := Vector2(-126.0 + 17.0 * lift, lerpf(79, 23, lift))
			glow(glass, Vector2(159, 159), color, beam * 0.29)
			prop("cup", glass, 65.0 + 7.0 * lift, envelope(age, 0.18, 0.32, 0.66, 0.90), lerpf(-0.16, 0.05, lift))
		"chiikawa_cloud":
			var sway := sin(age * 22.0) * 35.0 * (1.0 - smoothstep(0.39, 0.69, age))
			var x := lerpf(-148, -103, smoothstep(0.16, 0.60, age)) + sway
			var lit := envelope(age, 0.075, 0.25, 0.87, 1.0)
			glow(Vector2(x, -24), Vector2(166, 166), color, lit * 0.52)
			prop("lantern", Vector2(x, -78), 41, lit, sway * 0.007, 0.06)
			var set_down := smoothstep(0.46, 0.66, age)
			var flutter := sin(age * 29.0) * (1.0 - smoothstep(0.58, 0.78, age))
			prop("flag", Vector2(137, ground - 34.0 * (1.0 - set_down)), 83, envelope(age, 0.37, 0.53, 0.88, 1.0), -0.035 + flutter * 0.07, 1.0)
		"snow_king":
			var fall := smoothstep(0.54, 0.67, age)
			var at := Vector2(116, ground - 50.0 * (1.0 - fall))
			var ice := envelope(age, 0.12, 0.43, 0.83, 1.0)
			glow(Vector2(lerpf(-83, 141, smoothstep(0.13, 0.67, age)), ground - 9), Vector2(242, 106), color, ice * 0.42)
			prop("staff", at, 36, envelope(age, 0.39, 0.53, 0.69, 0.94), lerpf(0.15, -0.06, fall), 1.0)
			var wave := smoothstep(0.65, 0.89, age)
			glow(Vector2(119, ground), Vector2(50, 18) + Vector2(422, 160) * wave, color, ice * wave * (1.0 - wave) * 1.6)
		"loopy":
			draw_bubbles(age, color)
		"pocket_bell_cat":
			draw_clockworks(age, color)
		"nightledger_mage":
			var open := smoothstep(0.24, 0.67, age)
			var ember := envelope(age, 0.09, 0.26, 0.82, 1.0)
			glow(Vector2(-28, ground - 31), Vector2(336, 336), color, ember * 0.46)
			prop("book", Vector2(-48.0 - 14.0 * open, ground - 9.0 - 78.0 * open), 104.0 + 39.0 * open, ember * (1.0 - 0.45 * smoothstep(0.66, 0.86, age)), -0.24 + 0.21 * open, 0.5, 0.45 + 0.55 * open)
			var crest := smoothstep(0.43, 0.76, age)
			for i in 7:
				var height := crest * (1.0 - i * 0.10)
				var at := Vector2(99.0 * sin(height * TAU * 1.32) * (0.35 + height) - 36.0, ground - 22.0 - height * 206.0)
				glow(at, Vector2.ONE * (64.0 - 4 * i), color, envelope(age, 0.36, 0.52, 0.75, 0.93) * (0.68 - i * 0.072))
		"trailbell_fox":
			var flight := clampf((age - 0.43) / 0.40, 0, 1)
			var at := Vector2(-257, 32).lerp(Vector2(308, -71), flight)
			var trace := envelope(age, 0.42, 0.56, 0.64, 0.85)
			glow(at + Vector2(44, -9), Vector2(106, 106), color, trace * 0.43)
			prop("arrow", at, 115, trace, -0.20)
		"gpt_princess":
			draw_pages(age, color, ground)
	dust(age, color)

func draw_clockworks(age: float, color: Color) -> void:
	glow(Vector2(0, 11), Vector2(442, 442), Color("f67548"), envelope(age, 0.12, 0.28, 0.86, 0.99) * 0.24)
	var bell := Vector2(lerpf(-155, -132, smoothstep(0.13, 0.32, age)), lerpf(-106, -86, smoothstep(0.16, 0.33, age)))
	var sway := 0.0
	for beat: float in [0.18, 0.32, 0.48]:
		var elapsed := age - beat
		if elapsed >= 0.0:
			sway += sin(elapsed * 46.0) * exp(-elapsed * 9.5) * 0.33
		var ring := clampf(elapsed / 0.32, 0, 1)
		prop("ring", bell + Vector2(41.0 * ring, 27), 40.0 + ring * 125.0, sin(ring * PI) * (1.0 - ring) * 0.43, 0.31 * ring)
	prop("bell", bell, 53, envelope(age, 0.11, 0.20, 0.61, 0.83), sway, 0.08)
	var spin := smoothstep(0.32, 0.72, age)
	var back := smoothstep(0.65, 0.845, age)
	var opacity := envelope(age, 0.33, 0.55, 0.825, 0.99) * (1.0 - 0.39 * back)
	var size := lerpf(98, 252, smoothstep(0.35, 0.61, age)) + 16.0 * back
	var hub := Vector2(0, lerpf(40, 4, spin) - 8.0 * back)
	var settle := sin((age - 0.62) * 31.0) * envelope(age, 0.58, 0.64, 0.66, 0.78) * 0.087
	prop("cog", hub, size, opacity, -1.88 + 2.2 * spin + settle)
	prop("iris", hub, size * 0.615, opacity * 0.98, 0.77 - 2.48 * spin - settle)
	glow(hub, Vector2(328, 328), color.lightened(0.25), envelope(age, 0.63, 0.75, 0.87, 0.97) * 0.40)

func draw_bubbles(age: float, color: Color) -> void:
	var rise := smoothstep(0.26, 0.72, age)
	var at := Vector2(lerpf(-117, -37, rise) + sin(age * 22.0) * 10.0, lerpf(64, -44, rise))
	var opacity := envelope(age, 0.24, 0.42, 0.68, 0.79)
	glow(at, Vector2(140, 140), color, opacity * 0.36)
	prop("bubble", at, 62.0 + rise * 57.0, opacity * 0.91, -0.23 + rise * 0.19, 0.5, 1.0 + 0.085 * sin(age * 28.0))
	var pop := smoothstep(0.70, 0.87, age)
	if pop > 0.0 and pop < 1.0:
		for i in 6:
			var ray := Vector2.from_angle(TAU * i / 6.0)
			prop("bubble", at + ray * Vector2(22.0 + pop * 94.0, 14.0 + pop * 54.0), 13.0 + (i % 3) * 5.0, (1.0 - pop) * 0.58)

func draw_pages(age: float, color: Color, ground: float) -> void:
	for i in 12:
		var fold := smoothstep(0.26 + i * 0.013, 0.78, age)
		var ray := Vector2.from_angle(i * TAU / 12.0)
		var grain := fposmod(i * 0.617 + 0.28, 1.0)
		var start := Vector2(268.0 * ray.x, lerpf(-158, 6, grain) + 150.0 * fold)
		var at := start.lerp(Vector2(152.0 * ray.x, -4.0 + 118.0 * ray.y), fold)
		var opacity := envelope(age, 0.12 + i * 0.017, 0.37, 0.84, 0.97) * (0.55 + 0.28 * grain)
		prop("page", at, 19.0 + 18.0 * grain, opacity, (1.0 - fold) * (grain - 0.5) * 2.0 + 0.24 * ray.y, 0.5, 0.65 + 0.35 * absf(cos(age * 8.0 - i)))
	var stamp := envelope(age, 0.46, 0.59, 0.82, 0.98)
	glow(Vector2(0, ground - 11), Vector2(186, 186), color, stamp * 0.53)
	prop("page", Vector2(0, ground - 3), 65.0 + 41.0 * smoothstep(0.46, 0.66, age), stamp * 0.88, -0.065, 0.5, 0.30)

func dust(age: float, color: Color) -> void:
	view.draw_set_transform(origin, 0, Vector2.ONE * scale_factor)
	for i in 26:
		var phase := fposmod(i * 0.618034, 1.0)
		var life := clampf((age - 0.16 - phase * 0.44) / 0.38, 0, 1)
		var opacity := sin(life * PI) * (0.24 + 0.35 * phase) * curtain
		if opacity <= 0.01:
			continue
		var at := Vector2(-240 + 480 * phase + sin(i + life * 5) * life * 28, -90 + fposmod(i * 0.39701, 1.0) * 188 - life * 47)
		view.draw_rect(Rect2(at.round(), Vector2.ONE * (2 if i % 3 else 3)), Color(color, opacity))
