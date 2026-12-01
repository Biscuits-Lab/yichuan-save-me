extends RefCounted


var ui: Node2D
var game: Node

func _init(surface: Node2D) -> void:
	ui = surface
	game = surface.game

func trade() -> void:
	ui.shop_counter.controls()

func crop_art(index: int, rect: Rect2, available: bool) -> void:
	var texture: Texture2D = ui.farm_field.icon(index)
	var size := texture.get_size()
	size *= minf(rect.size.x / size.x, rect.size.y / size.y)
	var destination := Rect2(rect.get_center() - size * 0.5, size)
	ui.draw_texture_rect(texture, destination, false, Color.WHITE if available else Color(0.66, 0.59, 0.48, 0.63))

