extends RefCounted

const Tideward = preload("res://scripts/tideward_data.gd")
const LanModes = preload("res://scripts/lan/modes.gd")
const MODES := {
	"tideward": {
		"name": Tideward.MODE_NAME, "genre": "伙伴收集 RPG", "players": "单人游戏", "play": "选择存档",
		"cover": preload("res://assets/generated/mode_library/tideward.png"), "focus": Vector2(0.25, 0.60), "accent": Color("a4cc84"),
		"portrait": Rect2(0.10, 0.31, 0.30, 0.42),
		"about": "和伙伴一起从归档村出发，穿过雾杉林、沙海与海湾。沿途捕获新伙伴，通过回合制战斗找回散落的路图。",
		"entry": "三个本地存档位可以分别记录不同的旅程。",
	},
	"dungeon": {
		"name": "公主抢救计划", "genre": "动作地牢", "players": "单人游戏", "play": "开始地牢",
		"cover": preload("res://assets/generated/mode_library/dungeon.png"), "focus": Vector2(0.47, 0.23), "accent": Color("cea4fa"),
		"portrait": Rect2(0.31, 0.12, 0.33, 0.46),
		"about": "带上武器闯过七层随机地牢，从张江高科一路打到策划城堡，救回 ChatGPT 公主。",
	},
	"sandbox": {
		"name": "像素旷野", "genre": "沙盒生存", "players": "单人游戏", "play": "进入沙盒",
		"cover": preload("res://assets/generated/mode_library/sandbox.png"), "focus": Vector2(0.50, 0.45), "accent": Color("76cedd"),
		"portrait": Rect2(0.435, 0.265, 0.15, 0.21),
		"about": "在随机生成的横版世界里砍树、挖矿、搭建第一间小屋。沿矿道深入地下，制作装备，挑战藏在旷野中的首领。",
		"entry": "首次进入可创建世界，之后可以继续本地保存的进度。",
	},
	"lan": {
		"name": LanModes.LOBBY_TITLE, "headline": LanModes.SPECS["blast_arena"].title, "genre": "P2P 多人对战 Demo", "players": "4 人自由对战", "play": "进入联机大厅",
		"cover": preload("res://assets/generated/mode_library/blast.png"), "focus": Vector2(0.50, 0.55), "accent": Color("ffb772"),
		"portrait": Rect2(0.14, 0.46, 0.25, 0.35),
		"about": "四名玩家从工坊的四角出发。炸开木箱，抢零件提升弹量、射程和移速，用推弹臂、装甲或应急电池打赢最后的对决。",
		"entry": "在大厅创建房间、点选附近的房间，或通过房主分享的邀请加入。",
	},
}

const BACK := Color("17212d")
const RAIL := Color("101923")
const TOP := Color("101720")
const SURFACE := Color("223141")
const LINE := Color("344557")
const INK := Color("f0f4f7")
const MUTED := Color("a7b8c8")
const BLUE := Color("7dcdf0")
const PLAY := Color("9ad99c")

var selected := ""
var last_selected := "tideward"
var keyboard_focus := false
var touch_navigation := DisplayServer.is_touchscreen_available()
var filtered_covers: Dictionary[Texture2D, CanvasTexture] = {}

func observe_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		touch_navigation = true
	elif event is InputEventKey or (event is InputEventMouse and event.device != InputEvent.DEVICE_ID_EMULATION):
		touch_navigation = false

func available_modes() -> Array:
	var ids := MODES.keys()
	if not LanSession.available():
		ids.erase("lan")
	return ids

func select_mode(id: String) -> void:
	if id.is_empty() or id in available_modes():
		selected = id
		if not id.is_empty():
			last_selected = id

func entry(action: String, rect: Rect2, mode := "", index := 0, primary := false) -> Dictionary:
	return {"action": action, "rect": rect, "mode": mode, "index": index, "primary": primary, "state": "title"}

func entries(game: Node) -> Array[Dictionary]:
	var list: Array[Dictionary] = [
		entry("guide", Rect2(1100, 17, 151, 39)),
		entry("overview", Rect2(17, 101, 243, 48)),
	]
	var modes := available_modes()
	for i in modes.size():
		var id: String = modes[i]
		list.append(entry("mode_row", Rect2(17, 200 + i * 62, 243, 54), id))
		if selected.is_empty():
			var card := Rect2(305 + (i % 2) * 481, 156 + floori(i / 2.0) * 249, 465, 232)
			list.append(entry("mode_cover", card, id, 0, id == last_selected or last_selected not in modes and i == 0))
	if not selected.is_empty():
		list.append(entry("play_mode", Rect2(332, 317, 212, 50), selected, 0, true))
	if selected == "dungeon":
		for i in 4:
			list.append(entry("weapon", Rect2(450 + i * 177, 522, 164, 46), selected, i))
		for i in game.Data.DIFFICULTIES.size():
			list.append(entry("difficulty", Rect2(450 + i * 177, 584, 164, 43), selected, i))
	return list

func paint(v: Node2D) -> void:
	v.draw_rect(Rect2(0, 0, 1280, 720), BACK)
	v.draw_rect(Rect2(0, 0, 1280, 72), TOP)
	v.draw_rect(Rect2(0, 72, 278, 594), RAIL)
	v.draw_line(Vector2(278, 72), Vector2(278, 666), LINE)
	v.draw_line(Vector2(0, 72), Vector2(1280, 72), LINE)
	# Three book spines mark the library in the main navigation.
	v.draw_rect(Rect2(29, 26, 5, 23), BLUE)
	v.draw_rect(Rect2(37, 23, 6, 26), INK)
	v.draw_line(Vector2(48, 26), Vector2(54, 48), BLUE, 4)
	v.text("毅川救我", Vector2(69, 47), 27, INK, true)
	v.draw_line(Vector2(199, 24), Vector2(199, 50), LINE)
	v.text("游戏库", Vector2(224, 45), 20, BLUE, true)
	v.draw_rect(Rect2(223, 69, 61, 3), BLUE)
	v.text("游戏模式", Vector2(30, 184), 15, MUTED, true)
	if selected.is_empty():
		v.text("全部游戏", Vector2(305, 132), 34, INK, true)
	else:
		paint_detail(v, MODES[selected])
	for target in entries(v.game):
		paint_control(v, target)
	v.draw_rect(Rect2(0, 665, 1280, 55), TOP)
	v.draw_line(Vector2(0, 665), Vector2(1280, 665), LINE)
	var hint: String = v.game.pad.text("方向键  浏览      Enter  查看详情", "方向键 / 摇杆  浏览      {A}  查看详情") if selected.is_empty() else v.game.pad.text("方向键  浏览      Enter  确认      Esc  返回全部游戏", "方向键 / 摇杆  浏览      {A}  确认      {B}  返回全部游戏")
	if touch_navigation and not v.game.pad.active and not keyboard_focus:
		hint = "轻点封面或左侧模式名查看详情" if selected.is_empty() else "轻点左侧模式名切换游戏，点「全部游戏」返回封面。"
	v.text(hint, Vector2(30, 698), 15, MUTED)
	var version := "v" + str(ProjectSettings.get_setting("application/config/version"))
	v.draw_string(v.game.font, Vector2(950, 698), version, HORIZONTAL_ALIGNMENT_RIGHT, 300, 14, MUTED)

func paint_detail(v: Node2D, mode: Dictionary) -> void:
	var hero := Rect2(305, 100, 946, 302)
	var backdrop := SURFACE.lerp(mode.accent, 0.07)
	v.draw_rect(hero, backdrop)
	var art := Rect2(645, 100, 606, 302)
	cover(v, mode, art)
	var fade := Rect2(art.position, Vector2(96, art.size.y))
	v.draw_polygon(PackedVector2Array([fade.position, Vector2(fade.end.x, fade.position.y), fade.end, Vector2(fade.position.x, fade.end.y)]), PackedColorArray([backdrop, Color(backdrop, 0), Color(backdrop, 0), backdrop]))
	v.draw_rect(hero, LINE, false, 1)
	v.draw_rect(Rect2(333, 151, 34, 3), mode.accent)
	v.text(mode.genre, Vector2(332, 195), 18, mode.accent, true)
	v.text(mode.get("headline", mode.name), Vector2(330, 253), 45, INK, true)
	v.text(mode.players, Vector2(333, 288), 17, MUTED)
	v.text("玩法简介", Vector2(306, 448), 23, INK, true)
	v.paragraph(mode.about, Vector2(306, 485), 920, 18, MUTED)
	if selected == "dungeon":
		v.text("初始武器", Vector2(306, 553), 18, INK, true)
		v.text("难度", Vector2(306, 613), 18, INK, true)
	else:
		v.draw_line(Vector2(306, 544), Vector2(1251, 544), LINE)
		v.text(mode.entry, Vector2(306, 583), 17, MUTED)

func paint_control(v: Node2D, target: Dictionary) -> void:
	var r: Rect2 = target.rect
	var p := r.position
	var hover: bool = not v.game.pad.active and not keyboard_focus and r.has_point(v.pointer_position)
	match target.action:
		"guide":
			v.box(r, SURFACE if hover else TOP, BLUE if hover else LINE, 4)
			var label := "地牢手册" if selected == "dungeon" else "操作指南"
			if touch_navigation and not v.game.pad.active:
				v.center(label, r.get_center() + Vector2(0, 6), 16, INK)
			else:
				v.text(label, p + Vector2(15, 26), 16, INK)
				v.center(v.game.pad.key("LB", "F1"), p + Vector2(121, 25), 14, BLUE, true)
		"overview":
			var active := selected.is_empty()
			v.box(r, SURFACE if active or hover else RAIL, LINE if active or hover else RAIL, 3)
			for i in 4:
				v.draw_rect(Rect2(p + Vector2(13 + (i % 2) * 9, 17 + floori(i / 2.0) * 9), Vector2(6, 6)), BLUE if active else MUTED)
			v.text("全部游戏", p + Vector2(44, 31), 18, INK, true)
			v.center(str(available_modes().size()), p + Vector2(222, 30), 15, MUTED)
		"mode_row":
			var mode: Dictionary = MODES[target.mode]
			var active: bool = selected == target.mode
			if active or hover:
				v.draw_rect(r, Color("294052") if active else SURFACE)
			if active:
				v.draw_rect(Rect2(p, Vector2(3, r.size.y)), BLUE)
			cover(v, mode, Rect2(p + Vector2(10, 6), Vector2(46, 42)), true)
			v.text(mode.name, p + Vector2(65, 34), 15 if target.mode == "lan" else 18, INK if active or hover else MUTED, active)
		"mode_cover":
			var mode: Dictionary = MODES[target.mode]
			v.draw_rect(r, Color("304456") if hover else SURFACE)
			cover(v, mode, Rect2(p, Vector2(r.size.x, r.size.y - 52)))
			v.draw_rect(Rect2(p.x, r.end.y - 52, 4, 52), mode.accent)
			v.text(mode.name, Vector2(p.x + 17, r.end.y - 16), 22, INK, true)
			var arrow := Vector2(r.end.x - 22, r.end.y - 26)
			v.draw_polyline(PackedVector2Array([arrow + Vector2(-3, -5), arrow + Vector2(2, 0), arrow + Vector2(-3, 5)]), BLUE if hover else MUTED, 2)
			v.draw_rect(r, BLUE if hover else LINE, false, 1)
		"play_mode":
			var color := Color("17291f")
			v.box(r, PLAY.lightened(0.12) if hover else PLAY, PLAY, 4)
			v.draw_colored_polygon(PackedVector2Array([p + Vector2(22, 17), p + Vector2(22, 33), p + Vector2(34, 25)]), color)
			v.text(MODES[target.mode].play, p + Vector2(49, 33), 20, color, true)
		"weapon", "difficulty":
			var weapon: bool = target.action == "weapon"
			var option: Dictionary = v.game.Data.WEAPONS[target.index] if weapon else v.game.Data.DIFFICULTIES[target.index]
			var active: bool = target.index == (v.game.selected_weapon if weapon else v.game.difficulty)
			v.box(r, Color("2b4557") if active or hover else SURFACE, BLUE if active or hover else LINE, 3)
			if weapon:
				v.item_icon(option.id, p + Vector2(24, 23), 0.44)
				v.text(option.name, p + Vector2(47, 30), 16, INK, active)
			else:
				v.center(option.name, r.get_center() + Vector2(0, 6), 17, INK, active)

func paint_help(v: Node2D) -> void:
	v.scrim()
	v.box(Rect2(251, 145, 778, 417), RAIL, LINE, 6)
	v.text("游戏库操作", Vector2(286, 208), 30, INK, true)
	v.draw_line(Vector2(286, 234), Vector2(994, 234), LINE)
	var rows := [
		["鼠标 / 触控", "点选封面或模式名查看详情，再点启动按钮进入。"],
		["键盘", "方向键浏览，Enter 确认，Esc 返回全部游戏。"],
		["手柄", v.game.pad.text("方向键或左摇杆浏览，确认键选择，返回键返回。", "方向键或左摇杆浏览，{A} 确认，{B} 返回。")],
		["快捷选择", "C 未刊之路　 B 像素旷野" + ("　 L 蹦蹦炸弹" if LanSession.available() else "")],
	]
	for i in rows.size():
		var y := 278 + i * 53
		v.text(rows[i][0], Vector2(286, y), 17, BLUE, true)
		v.text(rows[i][1], Vector2(430, y), 17, INK)
	v.button(Rect2(806, 484, 186, 45), "返回 · " + v.game.pad.key("B", "Esc"), "close_guide")

func cover(v: Node2D, mode: Dictionary, rect: Rect2, portrait := false) -> void:
	var texture: Texture2D = mode.cover
	if not filtered_covers.has(texture):
		var art := CanvasTexture.new()
		art.diffuse_texture = texture
		art.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		filtered_covers[texture] = art
	var size := texture.get_size()
	var source := Rect2(Vector2.ZERO, size)
	if portrait:
		var frame: Rect2 = mode.portrait
		source = Rect2(frame.position * size, frame.size * size)
	var scale := maxf(rect.size.x / source.size.x, rect.size.y / source.size.y)
	var crop := rect.size / scale
	source.position += (source.size - crop) * Vector2(mode.focus)
	source.size = crop
	v.draw_texture_rect_region(filtered_covers[texture], rect, source)
