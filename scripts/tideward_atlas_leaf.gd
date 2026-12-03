extends "res://scripts/tideward_ui.gd"

# The compositor keeps the last leaf on the GPU while the next sheet is being drawn.
var atlas: RefCounted
const HAND := preload("res://assets/ui/tideward-atlas/atlas-hand.woff2")

func _ready() -> void:
	font = FontVariation.new()
	font.base_font = HAND
	font.fallbacks = [game.view.font]
	bold = game.view.bold
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR

func _draw() -> void:
	buttons.clear()
	if atlas != null and atlas.ui == self:
		frame_ink = game.view.frame_ink
		frame_trim = game.view.frame_trim
		atlas.draw_leaf()

func hovered(rect: Rect2) -> bool:
	return not game.pad.active and rect.has_point(atlas.pointer)

