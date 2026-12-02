extends RefCounted

const BASE_FONT = preload("res://assets/fonts/NotoSansSC.ttf")
const BACKGROUND := Color("111820")
const PANEL := Color("1c2732")
const STROKE := Color("35495b")
const TEXT := Color("e6edf1")
const MUTED := Color("a9bbcb")
const ACCENT := Color("69d6bf")

static var body_font := _weighted_font(490)
static var title_font := _weighted_font(730)


static func _weighted_font(weight: int) -> FontVariation:
	var variation := FontVariation.new()
	variation.base_font = BASE_FONT
	var tag := TextServerManager.get_primary_interface().name_to_tag("wght")
	variation.variation_opentype = {tag: weight}
	return variation


static func box(fill: Color, border: Color, radius := 8, padding := 12) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = padding
	style.content_margin_top = padding
	style.content_margin_right = padding
	style.content_margin_bottom = padding
	return style


static func theme() -> Theme:
	var result := Theme.new()
	result.default_font = body_font
	result.default_font_size = 19
	result.set_color("font_color", "Label", TEXT)
	result.set_stylebox("panel", "PanelContainer", box(PANEL, STROKE, 12, 21))
	result.set_stylebox("normal", "Button", box(Color("273c4a"), STROKE))
	result.set_stylebox("hover", "Button", box(Color("304d58"), ACCENT))
	result.set_stylebox("pressed", "Button", box(Color("1d4444"), ACCENT))
	result.set_stylebox("disabled", "Button", box(PANEL, Color("2b3b46")))
	result.set_stylebox("normal", "LineEdit", box(BACKGROUND, STROKE))
	var focus := box(Color.TRANSPARENT, ACCENT)
	focus.draw_center = false
	result.set_stylebox("focus", "Button", focus)
	result.set_stylebox("focus", "LineEdit", focus)
	return result
