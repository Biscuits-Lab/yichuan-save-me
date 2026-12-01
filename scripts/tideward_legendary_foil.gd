extends RefCounted

# This band follows the raised metal in card-face.png, measured on the 240 x 352 card.
const INSET := 3.3
const BAND := 10.2
const RADIUS := 17.0
const LANES := [0.0, 0.15, 0.82, 1.0]
const OPACITY := [0.0, 0.98, 0.98, 0.0]
const ENAMEL := [
	Color("ff697a"), Color("ffab53"), Color("ffe776"), Color("63df8b"),
	Color("52e1dd"), Color("73aeff"), Color("a882ff"), Color("f187ce"),
]

var positions := PackedVector2Array()
var uvs := PackedVector2Array()
var distances := PackedFloat32Array()
var indices := PackedInt32Array()
var colors := PackedColorArray()
var metal: ImageTexture

func add_section(face: Rect2, center: Vector2, normal: Vector2, fraction: float) -> void:
	distances.append(fraction)
	for lane: float in LANES:
		var at := center + normal * (RADIUS - BAND * lane)
		positions.append(at)
		uvs.append((at - face.position) / face.size)

func build(face: Rect2) -> void:
	var inside := face.grow(-INSET - RADIUS)
	var corners := [Vector2(inside.end.x, inside.position.y), inside.end, Vector2(inside.position.x, inside.end.y), inside.position]
	var arc := PI * RADIUS / 2.0
	var perimeter := 2.0 * (inside.size.x + inside.size.y) + 4.0 * arc
	var length := 0.0
	for side in 4:
		var corner: Vector2 = corners[side]
		var next: Vector2 = corners[(side + 1) % 4]
		var start := (side - 1) * PI / 2.0
		for step in 7:
			var t := step / 6.0
			add_section(face, corner, Vector2.from_angle(start + t * PI / 2.0), (length + t * arc) / perimeter)
		length += arc
		var edge := corner.distance_to(next)
		var pieces := ceili(edge / 14.0)
		var normal := Vector2.from_angle(side * PI / 2.0)
		for step in range(1, pieces):
			var t := float(step) / pieces
			add_section(face, corner.lerp(next, t), normal, (length + t * edge) / perimeter)
		length += edge
	for section in distances.size():
		var head := section * LANES.size()
		var next := ((section + 1) % distances.size()) * LANES.size()
		for lane in LANES.size() - 1:
			var outer := head + lane
			var across := next + lane
			indices.append_array(PackedInt32Array([outer, across, outer + 1, outer + 1, across, across + 1]))
	colors.resize(positions.size())

func draw(ui: Node2D, face: Rect2, grain: Texture2D, strength: float, travel: float) -> void:
	if positions.is_empty():
		build(face)
		# A silver ground under the enamel lifts the pressed recesses at game scale.
		var relief := grain.get_image()
		relief.adjust_bcs(1.0, 0.60, 1.0)
		relief.adjust_bcs(1.52, 1.0, 1.0)
		metal = ImageTexture.create_from_image(relief)
	var shine := sin(travel * PI) * 0.48
	for section in distances.size():
		var distance := distances[section]
		var stop := fposmod(distance - 0.28 * travel + 0.03, 1.0) * ENAMEL.size()
		var first := floori(stop)
		var color: Color = ENAMEL[first].lerp(ENAMEL[(first + 1) % ENAMEL.size()], fmod(stop, 1.0))
		var from_light := absf(wrapf(distance - 0.12 - travel, -0.5, 0.5))
		color = color.lerp(Color("fff4d5"), shine * (1.0 - smoothstep(0.0, 0.075, from_light)))
		for lane in LANES.size():
			colors[section * LANES.size() + lane] = Color(color, strength * OPACITY[lane])
	# Sample the card's real stamped grain in a single textured draw.
	RenderingServer.canvas_item_add_triangle_array(ui.get_canvas_item(), indices, positions, colors, uvs, PackedInt32Array(), PackedFloat32Array(), metal.get_rid())

