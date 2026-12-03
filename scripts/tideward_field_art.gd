extends RefCounted

const Atlas = preload("res://scripts/sprite_atlas.gd")
const PERSON_HEIGHT := 32
const INDOOR_SCALE := 1.16
const PET_CELL := Vector2i(112, 88)
const OPAQUE_ALPHA := 145
const STAFF_POSES := 2
const FOCUS_INK := Color("ffdd99d6")
const OUTLINE_STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

const ROOM_LIGHT := {
	"lighthouse_room": Color("d9e8f4"),
	"relay_room": Color("eadfc1"),
	"mine_watch": Color("dddbf1"),
	"desert_tent": Color("f9d5a9"),
}
const AREA_LIGHT := {
	"coast": Color("e4eff9"), "desert": Color("ffe7c7"), "mine": Color("e9def4"),
	"press": Color("ece0f5"), "inner_archive": Color("d6d8f2"),
	"inner_relay": Color("ccdfeb"), "inner_press": Color("d9dbf6"),
}

static func light(map_id: String, room_id: String) -> Color:
	if not room_id.is_empty():
		return ROOM_LIGHT.get(room_id, Color("fbe2c6"))
	return AREA_LIGHT.get(map_id, Color("fff6e7"))

static func hero_sprite(source: Texture2D, diagonals: Texture2D = null) -> Dictionary:
	var atlas := Atlas.new(source, 4, 4, true)
	var cell: Vector2i = Vector2i(atlas.frames[0].region.size)
	var anchor: Vector2 = atlas.frames[0].anchor + Vector2.DOWN
	var extra := diagonals.get_image() if diagonals != null else null
	return pixel_sheet(source.get_image(), cell, 4, 4, PERSON_HEIGHT / atlas.row_heights[0], anchor, extra)

static func pet_sprite(source: Texture2D) -> Dictionary:
	var image := source.get_image()
	var neutral := image.get_region(Rect2i(Vector2i.ZERO, PET_CELL))
	cut_alpha(neutral)
	var body := neutral.get_used_rect()
	var height := clampf(roundf(body.size.y * 0.34), 12.0, 23.0)
	var anchor := Vector2(body.get_center().x, body.end.y) if body.has_area() else Vector2(59, 75)
	return pixel_sheet(image, PET_CELL, 4, 1, height / maxf(body.size.y, 1.0), anchor)

static func pixel_sheet(source: Image, source_cell: Vector2i, columns: int, rows: int, ratio: float, anchor: Vector2, extra: Image = null) -> Dictionary:
	var cell := Vector2i((Vector2(source_cell) * ratio).round())
	var total_rows := rows if extra == null else rows * 2
	var sheet := Image.create_empty(columns * cell.x, total_rows * cell.y, false, Image.FORMAT_RGBA8)
	for y in total_rows:
		var page := source if y < rows else extra
		for x in columns:
			var grid := Vector2i(x, y)
			var sprite := page.get_region(Rect2i(Vector2i(x, y % rows) * source_cell, source_cell))
			sample(sprite, cell)
			sheet.blit_rect(sprite, Rect2i(Vector2i.ZERO, cell), grid * cell)
	return {
		"texture": ImageTexture.create_from_image(sheet), "cell": Vector2(cell), "columns": columns,
		"anchor": (anchor * Vector2(cell) / Vector2(source_cell)).round(),
	}

static func sample(image: Image, size: Vector2i) -> void:
	image.convert(Image.FORMAT_RGBA8)
	image.resize(size.x, size.y, Image.INTERPOLATE_LANCZOS)
	cut_alpha(image)

static func cut_alpha(image: Image) -> void:
	image.convert(Image.FORMAT_RGBA8)
	var bytes := image.get_data()
	for i in range(3, bytes.size(), 4):
		bytes[i] = 255 if bytes[i] >= OPAQUE_ALPHA else 0
	image.set_data(image.get_width(), image.get_height(), false, Image.FORMAT_RGBA8, bytes)

static func staff_sprite(atlas: RefCounted, index: int, min_cell_width: int = 0) -> Dictionary:
	var frame: Dictionary = atlas.frames[index]
	var source: Image = atlas.texture.get_image().get_region(Rect2i(frame.region))
	var rect := Rect2i(frame.bounds).grow(2).intersection(Rect2i(Vector2i.ZERO, source.get_size()))
	var body := source.get_region(rect)
	var width := maxi(1, roundi(rect.size.x * float(PERSON_HEIGHT) / rect.size.y))
	sample(body, Vector2i(width, PERSON_HEIGHT))
	var cell := Vector2i(maxi(body.get_width() + 2, min_cell_width), body.get_height() + 2)
	var still := Image.create_empty(cell.x, cell.y, false, Image.FORMAT_RGBA8)
	var left := floori((cell.x - body.get_width()) * 0.5)
	still.blit_rect(body, Rect2i(Vector2i.ZERO, body.get_size()), Vector2i(left, 1))
	var sheet := Image.create_empty(2 * STAFF_POSES * cell.x, cell.y, false, Image.FORMAT_RGBA8)
	var poses := [still, breathing_pose(still)]
	var cell_rect := Rect2i(Vector2i.ZERO, cell)
	for i in STAFF_POSES:
		sheet.blit_rect(poses[i], cell_rect, Vector2i(i * cell.x, 0))
		sheet.blit_rect(outline(poses[i]), cell_rect, Vector2i((i + STAFF_POSES) * cell.x, 0))
	return {
		"texture": ImageTexture.create_from_image(sheet), "cell": Vector2(cell), "columns": 2 * STAFF_POSES,
		"anchor": Vector2(roundf(cell.x * 0.5), still.get_used_rect().end.y),
	}

static func breathing_pose(still: Image) -> Image:
	# Move the upper body a pixel during a breath and keep the feet on the same row.
	var upper := Rect2i(0, 0, still.get_width(), still.get_height() - 6)
	var breath := still.duplicate()
	var torso := still.get_region(upper)
	torso.resize(upper.size.x, upper.size.y - 1, Image.INTERPOLATE_NEAREST)
	breath.fill_rect(upper, Color.TRANSPARENT)
	breath.blit_rect(torso, Rect2i(Vector2i.ZERO, torso.get_size()), Vector2i.DOWN)
	return breath

static func outline(body: Image) -> Image:
	var mask := Image.create_empty(body.get_width(), body.get_height(), false, Image.FORMAT_RGBA8)
	for y in range(1, body.get_height() - 1):
		for x in range(1, body.get_width() - 1):
			var point := Vector2i(x, y)
			if body.get_pixelv(point).a <= 0.0:
				continue
			for offset: Vector2i in OUTLINE_STEPS:
				mask.set_pixelv(point + offset, Color.WHITE)
	return mask

static func staff_pose(id: String, clock: float) -> int:
	var phase := fposmod(clock + (id.hash() % 137) * 0.043, 3.8)
	return int(phase >= 2.65 and phase < 3.08)

static func draw(canvas: CanvasItem, art: Dictionary, frame: int, point: Vector2, scale: float, tint: Color, mirror: bool = false) -> void:
	var cell: Vector2 = art.cell
	var columns: int = art.columns
	@warning_ignore("integer_division")
	var source := Rect2(Vector2(frame % columns, frame / columns) * cell, cell)
	canvas.draw_set_transform(point.round(), 0.0, Vector2(-scale if mirror else scale, scale))
	canvas.draw_texture_rect_region(art.texture, Rect2(-art.anchor, cell), source, tint)
	canvas.draw_set_transform(Vector2.ZERO)
