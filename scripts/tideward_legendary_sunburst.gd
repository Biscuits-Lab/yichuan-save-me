extends RefCounted

const Reveal = preload("res://scripts/tideward_recruit_reveal.gd")
const AUREOLE = preload("res://assets/generated/tideward/recruitment/oak-sun.webp")
const HONEY := Color("efa33f")
const IVORY := Color("ffebac")
const BRONZE := Color("b86421")
var halo: GradientTexture2D
var shafts: ArrayMesh

static func focus(age: float) -> float:
	return smoothstep(Reveal.DARK_HOLD, Reveal.GOLD_BREAK + 0.08, age) * (1.0 - smoothstep(Reveal.DARK_OUT, Reveal.LIGHT_BACK, age))

static func card_zoom(age: float) -> float:
	var rise := clampf((age - Reveal.CARD_RISE) / 0.36, 0.0, 1.0)
	var land := 1.0 - pow(1.0 - rise, 3.0)
	return (1.0 + 0.31 * focus(age)) * (land + 0.075 * sin(PI * rise))

func prepare_light() -> void:
	var falloff := Gradient.new()
	falloff.offsets = PackedFloat32Array([0.0, 0.10, 0.27, 0.58, 1.0])
	falloff.colors = PackedColorArray([Color.WHITE, Color(1,1,1,0.91), Color(1,1,1,0.54), Color(1,1,1,0.15), Color(1,1,1,0)])
	halo = GradientTexture2D.new()
	halo.gradient = falloff
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5, 0.5)
	halo.fill_to = Vector2(1.0, 0.5)
	halo.width = 384
	halo.height = 384
	shafts = build_shafts()

# Feather each shaft across its width at several radii, so even the tips have soft edges.
func build_shafts() -> ArrayMesh:
	var lanes := PackedFloat32Array([-1.0, -0.74, -0.41, -0.12, 0.10, 0.36, 0.70, 1.0])
	var feather := PackedFloat32Array([0.0, 0.11, 0.48, 1.0, 0.90, 0.52, 0.12, 0.0])
	var distances := PackedFloat32Array([0.008, 0.25, 0.59, 1.16])
	var falloff := PackedFloat32Array([0.99, 0.94, 0.69, 0.20])
	var shades := PackedColorArray([IVORY, Color("ffdb82"), Color("edac52"), Color("c87b37")])
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	for index in 36:
		var grain := fposmod(index * 0.618034 + 0.16, 1.0)
		var fine := index % 3 == 1
		var angle := TAU * index / 36.0 + 0.085 * sin(1.92 * index)
		var width := (0.008 + grain * 0.018) if fine else (0.072 + grain * 0.105)
		var start := points.size()
		for row in distances.size():
			var radius := distances[row]
			var axis := Vector2.from_angle(angle + radius * 0.023 * sin(index * 1.72))
			for col in lanes.size():
				points.append((axis + axis.orthogonal() * width * lanes[col]) * radius)
				var color := shades[row].lerp(IVORY, 0.30 if fine else 0.0)
				color.a = feather[col] * falloff[row] * (0.59 + 0.41 * grain)
				colors.append(color)
				if row > 0 and col > 0:
					var at := start + row * lanes.size() + col
					var above := at - lanes.size()
					indices.append_array(PackedInt32Array([above-1, above, at, above-1, at, at-1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

func glow(ui: Node2D, size: Vector2, tint: Color) -> void:
	ui.draw_texture_rect(halo, Rect2(-size * 0.5, size), false, tint)

func draw(ui: Node2D, surface: Rect2, pivot: Vector2, scale: float, age: float, curtain: float) -> void:
	if not halo:
		prepare_light()
	ui.draw_set_transform(Vector2.ZERO)
	ui.draw_rect(surface, Color(0.010, 0.006, 0.009, curtain))
	ui.draw_set_transform(pivot, 0, Vector2.ONE * scale)
	var t := age - Reveal.GOLD_BREAK
	if t < 0.0:
		var opening := smoothstep(Reveal.DARK_HOLD, Reveal.GOLD_BREAK, age)
		var width := 25.0 + 105.0 * opening
		glow(ui, Vector2(width * 1.8, 6.0 + 8.0 * opening), Color(HONEY, curtain * 0.55))
		ui.draw_line(Vector2(-width * 0.52, 1.2), Vector2(width * 0.48, -1.2), Color(IVORY, curtain), 1.4, true)
		Reveal.star(ui, Vector2.ZERO, 2.8 + 3.8 * opening, Color(IVORY, curtain))
		return
	var farthest := (surface.size * 0.5 + (surface.get_center() - pivot).abs()).length() / scale
	var burst := 1.0 - smoothstep(0.11, 0.76, t)
	var power := smoothstep(0.0, 0.09, t) * curtain
	glow(ui, Vector2(2.3, 1.75) * farthest, Color(BRONZE, power * (0.48 + 0.25 * burst)))
	draw_shafts(ui, t, farthest, power, burst)
	glow(ui, Vector2(630, 600) * (1.0 + 0.46 * burst), Color(HONEY, power * (0.61 + 0.35 * burst)))
	if burst > 0.0:
		glow(ui, Vector2(920, 560), Color(Color("ffedaf"), power * burst * 0.77))
	if t < 0.70:
		var wave := clampf(t / 0.70, 0.0, 1.0)
		var radius := lerpf(30.0, farthest * 1.03, 1.0 - pow(1.0 - wave, 2.0))
		var rim := power * (1.0 - smoothstep(0.27, 1.0, wave))
		ui.draw_arc(Vector2.ZERO, radius, 0, TAU, 160, Color(HONEY, 0.19 * rim), 8.0 - 5.0 * wave, true)
		ui.draw_arc(Vector2.ZERO, radius, 0, TAU, 160, Color(IVORY, 0.69 * rim), 1.7, true)
	var unfurl := 1.0 - pow(1.0 - clampf(t / 0.63, 0.0, 1.0), 2.7)
	if unfurl > 0.01:
		var diameter := lerpf(180.0, 578.0, unfurl) * lerpf(0.85, 1.0, focus(age))
		ui.draw_set_transform(pivot, -0.18 * (1.0 - unfurl), Vector2.ONE * scale)
		ui.draw_texture_rect(AUREOLE, Rect2(Vector2.ONE * -diameter * 0.5, Vector2.ONE * diameter), false, Color(1, 0.92, 0.77, power * unfurl))
		ui.draw_set_transform(pivot, 0, Vector2.ONE * scale)
	draw_gold_leaf(ui, t, farthest, power)
	var flare := power * (1.0 - smoothstep(0.12, 0.47, t))
	if flare > 0.001:
		glow(ui, Vector2(farthest * 2.65, 76), Color(HONEY, flare * 0.91))
		glow(ui, Vector2(farthest * 2.3, 12), Color(IVORY, flare))
		glow(ui, Vector2(153, 153), Color(IVORY, flare))
		Reveal.star(ui, Vector2.ZERO, 49 * flare, Color(IVORY, flare))

func draw_shafts(ui: Node2D, t: float, reach: float, power: float, burst: float) -> void:
	var throw_distance := reach * lerpf(0.15, 1.18, 1.0 - pow(1.0 - clampf(t / 0.24, 0, 1), 2.0))
	var stretch := Vector2.ONE * throw_distance
	var main := Transform2D(0.045 * t, Vector2.ZERO).scaled_local(stretch)
	ui.draw_mesh(shafts, null, main, Color(1, 1, 1, power * (0.72 + burst * 0.28)))
	var crossing := Transform2D(-0.13 - 0.071 * t, Vector2.ZERO).scaled_local(stretch * 0.92)
	ui.draw_mesh(shafts, null, crossing, Color(1, 0.88, 0.67, power * (0.18 + 0.41 * burst)))

func draw_gold_leaf(ui: Node2D, t: float, reach: float, power: float) -> void:
	var ejection := 1.0 - exp(-3.8 * t)
	for index in 105:
		var seed := fposmod(0.7548777 * index + 0.27, 1.0)
		var ray := Vector2.from_angle(index * 2.39996 + 0.12 * sin(index * 0.71))
		var length := (0.14 + 0.88 * sqrt(seed)) * reach
		var drift := Vector2(7 * sin(t * 1.85 + index), t * (t * (11.0 + seed * 13.0) - 18.0 - 30.0 * seed))
		var pos := ray * length * ejection + drift
		var flash := 0.5 + 0.5 * sin(index * 3.13 + t * (2.0 + seed * 2.5))
		var tint := HONEY.lerp(IVORY, flash)
		tint.a = power * (0.41 + flash * 0.55)
		if t < 0.49:
			var trail := length * 0.15 * (1.0 - t / 0.49)
			ui.draw_line(pos - ray * trail, pos, Color(tint, tint.a * 0.45), 1.2, true)
		if index % 9 == 0:
			Reveal.star(ui, pos, 3.6 + flash * 4.3, tint)
		else:
			var axis := Vector2.from_angle(t * (1.3 + seed) + index)
			var tip := axis * (2.0 + 3.8 * seed)
			var wing := axis.orthogonal() * (0.7 + flash * 1.7)
			ui.draw_colored_polygon(PackedVector2Array([pos - tip, pos + wing, pos + tip, pos - wing]), tint)

