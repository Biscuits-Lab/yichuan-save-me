extends "res://scripts/tideward_resident_patrol.gd"

# Review seats, right end of the projection screen, west aisle.
const STOPS := [Vector2.ZERO, Vector2(46, -15), Vector2(-42, -15)]
const WALK_SPEED := 30.0
const UNSIGNED := ["签字栏还空着。", "这行字号，后排看得清吗？", "第二轮也得记下来。"]
const SIGNED := ["签字齐了，回归表呢？", "投屏就停在这一页。", "两轮结果分开记。"]
const RELEASED := ["这版可以归档了。", "投影该关了。", "明早再翻下一页。"]

var points: Dictionary
func _init(office: Dictionary) -> void:
	super(office.yang, STOPS, WALK_SPEED)
	points = office.duplicate()
	points.yang = site

func remarks(signed_off: bool, released: bool) -> Array:
	return RELEASED if released else (SIGNED if signed_off else UNSIGNED)

func advance(delta: float, player: Vector2, layout: Layout, signed_off: bool, released: bool) -> void:
	tick(delta, player, layout)
	if can_speak(player):
		say(remarks(signed_off, released))
