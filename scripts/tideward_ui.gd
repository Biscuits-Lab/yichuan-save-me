extends Node2D

const Data = preload("res://scripts/tideward_data.gd")
const BASE_FONT = preload("res://assets/fonts/NotoSansSC.ttf")
const PIXEL = preload("res://assets/fonts/PressStart2P.ttf")

const SCREEN := Rect2(0, 0, 1280, 720)
const BG := Color("e6d3b3")
const PANEL := Color("fbefd6")
const INSET := Color("f3e4c6")
const LINE := Color("be9a73")
const TEXT := Color("452d23")
const MUTED := Color("775745")
const MINT := Color("733d2f")
const GOLD := Color("8f471e")
const RED := Color("9c382e")
const BRIGHT := Color("fff2d8")
const ART_EDGE := Color("ceb18e")
const ART_MUTED := Color("ead6ba")
const FIELD_PAPER := Color("f3e4c5")
const FRAME_COLORS := {
	"village": [Color("493428"), Color("ba9061")],
	"forest": [Color("3c3829"), Color("b8955c")],
	"desert": [Color("583a2c"), Color("cb9766")],
	"coast": [Color("2e4140"), Color("93aaa0")],
	"office": [Color("383543"), Color("a498ba")],
	"inner": [Color("3b374d"), Color("a49bb9")],
}
const RARITY_INK := {
	"常见": Color("3e5849"), "稀有": Color("24517d"), "史诗": Color("673c85"), "传说": Color("854015"),
}
const RARITY_PAPER := {
	"常见": Color("edf1df"), "稀有": Color("e1edfb"), "史诗": Color("eee3f6"), "传说": Color("ffedc5"),
}
const TYPE_PAPER := {"纸": Color("e6eed6"), "冷": Color("dfeef7"), "热": Color("f9e5c3")}

var game: Node
var font: Font
var bold: Font
var buttons: Array[Dictionary] = []
var keyboard_focus := false
var scene_bounds := SCREEN
var frame_ink := Color("493428")
var frame_trim := Color("ba9061")

func _ready() -> void:
	var weight := TextServerManager.get_primary_interface().name_to_tag("wght")
	font = FontVariation.new()
	font.base_font = BASE_FONT
	font.variation_opentype = {weight: 480}
	bold = FontVariation.new()
	bold.base_font = BASE_FONT
	bold.variation_opentype = {weight: 800}
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	get_viewport().size_changed.connect(update_layout)
	update_layout()

func update_layout() -> void:
	if not is_inside_tree():
		return
	var visible := get_viewport_rect().size
	position = ((visible - SCREEN.size) / 2.0).round()
	scene_bounds = Rect2(-position, visible)
	queue_redraw()

func scene_material(location: String) -> void:
	var key := location
	match location:
		"relay": key = "forest"
		"mine", "press", "inner_archive", "inner_relay", "inner_press": key = "inner"
	var colors: Array = FRAME_COLORS.get(key, FRAME_COLORS.village)
	frame_ink = colors[0]
	frame_trim = colors[1]

func paper_sheet(rect: Rect2) -> void:
	var cover := rect.grow(3)
	panel(Rect2(cover.position + Vector2(4, 8), cover.size), Color("211a147a"), Color.TRANSPARENT)
	panel(cover, frame_ink, frame_ink.darkened(0.55))
	panel(rect, PANEL, frame_trim)

func paper_book(rect: Rect2) -> void:
	panel(Rect2(rect.position + Vector2(5, 15), rect.size).grow(6), Color("16110d79"), Color.TRANSPARENT)
	panel(rect.grow(6), frame_ink, frame_ink.darkened(0.55))
	panel(Rect2(rect.position + Vector2(0, 6), rect.size), Color("d8bc8a"), Color("94704e"))
	panel(Rect2(rect.position + Vector2(0, 3), rect.size), Color("ebd2a5"), LINE)
	panel(rect, PANEL, LINE)
	var hinge := rect.get_center().x
	for i in range(6):
		var x := hinge - 6 + i * 2
		draw_rect(Rect2(x, rect.position.y + 3, 2, rect.size.y - 6), Color(0.34, 0.21, 0.13, 0.03 + 0.035 * (3.0 - absf(i - 3.0))))
	draw_line(Vector2(hinge, rect.position.y + 4), Vector2(hinge, rect.end.y - 4), Color("b19368"))
	for side in [rect.position.x + 9, rect.end.x - 9]:
		draw_line(Vector2(side, rect.position.y + 12), Vector2(side, rect.end.y - 12), Color("e4c896"))

func close_button(rect: Rect2, label: String = "收起") -> void:
	button(rect, label, "back", 0, false, game.pad.key("B", "Esc"))

func panel(rect: Rect2, fill: Color = PANEL, border: Color = LINE) -> void:
	paint_panel(self, rect, fill, border)

static func paint_panel(surface: CanvasItem, rect: Rect2, fill: Color, border: Color) -> void:
	var outline := paper_outline(rect)
	surface.draw_colored_polygon(outline, fill)
	outline.append(outline[0])
	surface.draw_polyline(outline, border, 1.0)

static func paper_outline(rect: Rect2) -> PackedVector2Array:
	var x := rect.position.x
	var y := rect.position.y
	var r := rect.end.x
	var b := rect.end.y
	var side := minf(rect.size.x, rect.size.y)
	var step := 7.0 if side >= 65.0 else minf(3.0, floorf(side / 3.0))
	if step < 2.0:
		return PackedVector2Array([rect.position, Vector2(r, y), rect.end, Vector2(x, b)])
	if step <= 3.0:
		return PackedVector2Array([
			Vector2(x + step, y), Vector2(r - step, y), Vector2(r - step, y + step), Vector2(r, y + step),
			Vector2(r, b - step), Vector2(r - step, b - step), Vector2(r - step, b), Vector2(x + step, b),
			Vector2(x + step, b - step), Vector2(x, b - step), Vector2(x, y + step), Vector2(x + step, y + step),
		])
	return PackedVector2Array([
		Vector2(x + 7, y), Vector2(r - 7, y), Vector2(r - 7, y + 3), Vector2(r - 3, y + 3),
		Vector2(r - 3, y + 7), Vector2(r, y + 7), Vector2(r, b - 7), Vector2(r - 3, b - 7),
		Vector2(r - 3, b - 3), Vector2(r - 7, b - 3), Vector2(r - 7, b), Vector2(x + 7, b),
		Vector2(x + 7, b - 3), Vector2(x + 3, b - 3), Vector2(x + 3, b - 7), Vector2(x, b - 7),
		Vector2(x, y + 7), Vector2(x + 3, y + 7), Vector2(x + 3, y + 3), Vector2(x + 7, y + 3),
	])

static func trim_art(surface: CanvasItem, rect: Rect2, outer: Color) -> void:
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]:
		var sign_x := 1 if corner.x == rect.position.x else -1
		var sign_y := 1 if corner.y == rect.position.y else -1
		surface.draw_rect(Rect2(corner, Vector2(7 * sign_x, 3 * sign_y)).abs(), outer)
		surface.draw_rect(Rect2(corner, Vector2(3 * sign_x, 7 * sign_y)).abs(), outer)

static func paint_focus(surface: CanvasItem, rect: Rect2) -> void:
	var outline := paper_outline(rect.grow(3))
	outline.append(outline[0])
	surface.draw_polyline(outline, GOLD, 2)

func write(value: String, pos: Vector2, size: int, color: Color = TEXT, heavy: bool = false) -> void:
	var face := bold if heavy else font
	draw_string(face, pos + Vector2(0, face.get_ascent(size)), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func text_block(value: String, pos: Vector2, width: float, size: int, color: Color = MUTED) -> void:
	var flags := TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	draw_multiline_string(font, pos + Vector2(0, font.get_ascent(size)), value, HORIZONTAL_ALIGNMENT_LEFT, width, size, -1, color, flags)

func paragraph(value: String, width: float, size: int) -> TextParagraph:
	var lines := TextParagraph.new()
	lines.width = width
	lines.break_flags = TextServer.BREAK_MANDATORY | TextServer.BREAK_WORD_BOUND | TextServer.BREAK_ADAPTIVE
	lines.add_string(value, font, size)
	return lines

func right(value: String, pos: Vector2, size: int, color: Color = MUTED) -> void:
	var width := font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	write(value, pos - Vector2(width, 0), size, color)

func centered(value: String, rect: Rect2, size: int, color: Color = TEXT, heavy: bool = false) -> void:
	var face := bold if heavy else font
	var size_text := face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
	write(value, rect.get_center() - size_text / 2, size, color, heavy)

func fitted_font_size(value: String, width: float, size: int, heavy: bool = false) -> int:
	var face := bold if heavy else font
	var measured := face.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	return clampi(floori(size * width / maxf(1.0, measured)), 1, size)

func pixel(value: String, pos: Vector2, size: int, color: Color = TEXT) -> void:
	draw_string(PIXEL, pos + Vector2(0, PIXEL.get_ascent(size)), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func hovered(rect: Rect2) -> bool:
	return not game.pad.active and rect.has_point(get_local_mouse_position())

func register(rect: Rect2, action: String, index: int, primary: bool, circular: bool = false) -> void:
	buttons.append({"rect": rect, "action": action, "index": index, "state": game.state, "primary": primary, "circular": circular})

func button(rect: Rect2, label: String, action: String, index: int = 0, primary: bool = false, shortcut: String = "", enabled: bool = true) -> void:
	var hover := enabled and hovered(rect)
	var fill := MINT if primary and enabled else (PANEL if enabled else INSET)
	if hover:
		fill = fill.lightened(0.12) if primary else INSET
	panel(rect, fill, MINT if (enabled and primary) or hover else LINE)
	if enabled:
		draw_line(rect.end - Vector2(rect.size.x - 5, 2), rect.end - Vector2(5, 2), Color(TEXT, 0.17), 2)
	var color := BRIGHT if primary and enabled else (TEXT if enabled else MUTED)
	button_text(rect, label, shortcut, color, enabled)
	if enabled:
		register(rect, action, index, primary)

func hud_button(rect: Rect2, label: String, action: String, shortcut: String = "", primary: bool = false, enabled: bool = true) -> void:
	var hover := enabled and hovered(rect)
	var paper := primary and enabled
	hud_plate(rect, paper, hover)
	var color := TEXT if paper else (BRIGHT if enabled else ART_MUTED)
	button_text(rect, label, shortcut, color, enabled)
	if enabled:
		register(rect, action, 0, primary)

func hud_plate(rect: Rect2, paper: bool = false, highlighted: bool = false) -> void:
	var fill := (PANEL if highlighted else FIELD_PAPER) if paper else frame_ink.lerp(frame_trim, 0.19 if highlighted else 0.0)
	var trim := frame_trim.lightened(0.22) if highlighted else frame_trim
	panel(Rect2(rect.position + Vector2(2, 3), rect.size), Color("211a14a0"), Color.TRANSPARENT)
	panel(rect, frame_ink.darkened(0.55), frame_ink.darkened(0.65))
	panel(rect.grow(-2), fill, trim)
	draw_rect(Rect2(rect.position + Vector2(6, 3), Vector2(rect.size.x - 12, 1)), Color(trim, 0.55))

func button_text(rect: Rect2, label: String, shortcut: String, color: Color, heavy: bool) -> void:
	if shortcut.is_empty():
		centered(label, rect, 16, color, heavy)
	else:
		var face := bold if heavy else font
		var width := face.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var cap := key_width(shortcut)
		var left := rect.get_center().x - (width + cap + 9.0) / 2.0
		centered(label, Rect2(left, rect.position.y, width, rect.size.y), 16, color, heavy)
		keycap(shortcut, Rect2(left + width + 9, rect.get_center().y - 11, cap, 22), color)

func key_width(value: String) -> float:
	return maxf(24, ceilf(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x) + 10)

func keycap(value: String, rect: Rect2, color: Color) -> void:
	var outline := paper_outline(rect)
	outline.append(outline[0])
	draw_polyline(outline, color, 1)
	centered(value, rect, 12, color, true)

func tab(rect: Rect2, label: String, action: String, index: int, selected: bool) -> void:
	panel(rect, INSET if selected or hovered(rect) else PANEL, MINT if selected else LINE)
	centered(label, rect, 16, MINT if selected else TEXT, selected)
	register(rect, action, index, false)

func rarity_tag(id: String, rect: Rect2) -> void:
	var rarity := Data.rarity(id)
	panel(rect, RARITY_PAPER[rarity], Color(RARITY_INK[rarity]).lightened(0.55))
	centered(rarity, rect, 13, RARITY_INK[rarity], true)

func type_tag(type: String, rect: Rect2) -> void:
	panel(rect, TYPE_PAPER[type])
	centered("%s属性" % type, rect, 13, TEXT, true)

func focus_context() -> String:
	var context := "%d/%d/%d/%d/%d/%d" % [game.state, game.menu_origin, game.catalog_filter, game.team_page, game.item_page, int(game.atlas_inner)]
	if game.state == game.State.WAYPOINT and game.waypoint_picker_open:
		return "%s/%d" % [context, game.waypoint_selection]
	return context

func move_focus(direction: Vector2) -> void:
	keyboard_focus = true
	if game.state == game.State.WAYPOINT and (game.waypoint_picker_open or not is_zero_approx(direction.x)):
		var step := direction.y if absf(direction.y) > absf(direction.x) else direction.x
		game.cycle_waypoint(int(signf(step)))
		return
	game.pad.move_focus(buttons, focus_context(), direction)

func confirm_focus() -> void:
	var entry: Dictionary = game.pad.focused(buttons, focus_context())
	if not entry.is_empty() and entry.state == game.state:
		game.activate(entry.action, entry.index)

func button_at(point: Vector2) -> Dictionary:
	for entry in buttons:
		if entry.state == game.state and entry.rect.has_point(point):
			var rect: Rect2 = entry.rect
			if entry.get("circular", false) and rect.get_center().distance_to(point) > rect.size.x * 0.5:
				continue
			return entry
	return {}

func click(viewport_point: Vector2) -> void:
	keyboard_focus = false
	var entry := button_at(get_global_transform_with_canvas().affine_inverse() * viewport_point)
	if not entry.is_empty():
		game.activate(entry.action, entry.index)

func hp_bar(member: Dictionary, rect: Rect2, dark: bool = false) -> void:
	var fraction := clampf(float(member.hp) / Data.max_hp(member), 0, 1)
	draw_rect(rect, Color("435a51") if dark else LINE)
	var color := Color("d57643") if fraction <= 0.25 else Color("549565")
	draw_rect(Rect2(rect.position, Vector2(roundf(rect.size.x * fraction), rect.size.y)), color)

static func health_label(member: Dictionary) -> String:
	if member.hp == 0:
		return "体力耗尽"
	if member.hp >= Data.max_hp(member):
		return "健康"
	return "体力过低" if member.hp * 4 <= Data.max_hp(member) else "受伤"

static func health_ink(member: Dictionary, dark: bool = false) -> Color:
	match health_label(member):
		"健康": return Color("8bcc9b") if dark else Color("34714a")
		"体力过低", "体力耗尽": return Color("ffac81") if dark else Color("a34022")
		_: return Color("efc477") if dark else Color("85531e")

func pet_hp_bar(member: Dictionary, rect: Rect2, dark: bool = false) -> void:
	var fraction := clampf(float(member.hp) / Data.max_hp(member), 0.0, 1.0)
	draw_rect(rect, Color("ffffff2f") if dark else LINE)
	draw_rect(Rect2(rect.position, Vector2(roundf(rect.size.x * fraction), rect.size.y)), health_ink(member, dark))

