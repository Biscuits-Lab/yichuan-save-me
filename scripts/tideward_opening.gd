extends RefCounted

const World = preload("res://scripts/tideward_world.gd")
const FieldArt = preload("res://scripts/tideward_field_art.gd")
const MapLayout = preload("res://scripts/tideward_map_layout.gd")

const LINES := [
	{"speaker": "归档村广场", "line": "见习送信员阿渡把一封信摊在新地图上。信封上写着「回声海湾·第七码头，海德亲收」。"},
	{"speaker": "阿渡", "line": "白天我认得去码头的路。可这封信要等涨潮后送，到那时候，图上这座木桥早就收起来了。"},
	{"speaker": "菈雅", "line": "毅川，你听。雾杉林的巡林回传箱一点回音都没有。罗德托我找人去东边看一眼，问清涨潮后还有哪条路能走。"},
	{"speaker": "毅川", "line": "信先放你这儿，阿渡。别划掉地址。我去林子里走一趟，回来把能走的路指给你。"},
	{"speaker": "罗德", "line": "听，收桥铃。图上那座桥还在，人已经过不去了。阿渡，把信封翻过来。背面的水痕正好压着海德的名字。"},
	{"speaker": "菈雅", "line": "林子里常有受惊的野生伙伴。挑一位搭档同行，路上好互相照应。先来看村桥脚下的潮痕，再到南边档案阅览室比对旧图。"},
]
const CHARACTERS_PER_SECOND := 30.0

var page := 0
var started_at: float
var line_started_at: float
var line_revealed := false

func _init(now: float) -> void:
	started_at = now
	line_started_at = now

func visible_count(now: float) -> int:
	var line: String = LINES[page].line
	if line_revealed:
		return line.length()
	return clampi(1 + floori((now - line_started_at) * CHARACTERS_PER_SECOND), 1, line.length())

func advance(now: float) -> bool:
	var line: String = LINES[page].line
	if visible_count(now) < line.length():
		line_revealed = true
		return false
	if page == LINES.size() - 1:
		return true
	page += 1
	line_revealed = false
	line_started_at = now
	return false

static func draw_plaza(ui, travel: float) -> void:
	var plaza: Vector2 = World.points("village").steward.pos
	var size: Vector2 = ui.field_extent(false, "village") * 0.65
	var center := plaza + Vector2(-12, 43).lerp(Vector2(0, 32), travel)
	var camera := Rect2(center - size * 0.5, size)
	var people: Array[Dictionary] = ui.draw_terrain("village", Vector2.ZERO, camera)
	people.append({"kind": "speaker", "id": "apprentice", "point": plaza + Vector2(-25, 7)})
	people.append({"kind": "speaker", "id": "steward", "point": plaza})
	people.append({"kind": "hero", "point": plaza + Vector2(10, 22)})
	people.sort_custom(MapLayout.draw_before)
	var scale: float = ui.field_zoom(camera)
	var light := FieldArt.light("village", "")
	for item in people:
		var foot: Vector2 = ui.project_point(item.point, camera)
		match item.kind:
			"speaker":
				ui.field_staff(item.id, foot, scale, light, false, null)
			"hero":
				ui.contact(foot, 18.0, scale)
				FieldArt.draw(ui, ui.field_hero_art, 4, foot, scale, light)
			_:
				ui.draw_placement(item, camera)

func draw_dialogue(ui) -> void:
	var frame: Rect2 = ui.scene_bounds
	var width := minf(848.0, frame.size.x - 48.0)
	var box := Rect2(frame.get_center().x - width * 0.5, frame.end.y - 194.0, width, 165.0)
	var entry: Dictionary = LINES[page]
	var line: String = entry.line
	var shown := visible_count(ui.game.clock)
	ui.paper_sheet(box)
	ui.write(entry.speaker, box.position + Vector2(24, 13), 22, ui.TEXT, true)
	ui.right("归档村 · 寄不出的信", box.position + Vector2(width - 24, 19), 15, ui.MUTED)
	ui.text_block(line.left(shown), box.position + Vector2(24, 51), width - 48, 20, ui.TEXT)
	ui.close_button(Rect2(box.position + Vector2(24, 119), Vector2(106, 32)), "返回")
	var label := "继续"
	if shown < line.length():
		label = "读完本句"
	elif page == LINES.size() - 1:
		label = "挑选伙伴"
	ui.button(Rect2(box.position + Vector2(width - 189, 116), Vector2(165, 37)), label, "opening_next", 0, true, ui.game.pad.key("A", "Enter"))
