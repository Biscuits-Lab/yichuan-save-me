extends RefCounted

const ATLAS := preload("res://assets/generated/tideward/waypoint-flames.png")
const CELL := Vector2(74, 92)
const PADDING := Vector2(12, 28)
const COLUMNS := 8
const FRAMES := 48

static func apply(item: Dictionary, registered: bool, clock: float, reduced_motion: bool) -> void:
	var fps := 15.0 if registered else 12.0
	var frame := 0 if reduced_motion else posmod(floori(clock * fps), FRAMES)
	var index := frame + (FRAMES if registered else 0)
	@warning_ignore("integer_division")
	var tile := Vector2(index % COLUMNS, index / COLUMNS)
	var original: Rect2 = item.rect
	var texel: Vector2 = original.size / item.source.size
	item.texture = ATLAS
	item.source = Rect2(tile * CELL, CELL)
	item.rect = Rect2(original.position - PADDING * texel, CELL * texel)
	item.bounds = item.pose * item.rect
