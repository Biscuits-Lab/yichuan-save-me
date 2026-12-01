extends RefCounted

const UI = preload("res://scripts/tideward_ui.gd")
const World = preload("res://scripts/tideward_world.gd")
const Chronicle = preload("res://scripts/tideward_chronicle.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const ATLAS := Rect2(144, 99, 992, 521)
const RECORDS := {
	"archive": {"name": "档案馆签注", "states": ["待翻阅", "待读取签注", "已抄录"]},
	"relay": {"name": "巡线站底稿", "states": ["待取回", "冷却已恢复", "已取回"]},
	"press": {"name": "海湾试印本", "states": ["待查校样", "校样已查", "已试印"]},
}

var ui: Node2D
var game: Node
var unvisited_art := {}

func _init(surface: Node2D) -> void:
	ui = surface
	game = ui.game

func draw() -> void:
	ui.paper_sheet(ATLAS)
	ui.write("世界地图", Vector2(167, 110), 29, UI.TEXT, true)
	ui.write("灰色地点尚未抵达", Vector2(312, 124), 15, UI.MUTED)
	ui.tab(Rect2(552, 115, 96, 35), "表世界", "world_layer", 0, not game.atlas_inner)
	if game.inner_unlocked():
		ui.tab(Rect2(655, 115, 96, 35), "里世界", "world_layer", 1, game.atlas_inner)
		ui.keycap(game.pad.key("Y", "Q"), Rect2(767, 121, 24, 22), UI.MUTED)
	else:
		ui.button(Rect2(655, 115, 159, 35), "里世界 · 通关后开放", "world_layer", 1, false, "", false)
	ui.close_button(Rect2(1003, 115, 111, 35))
	ui.draw_line(Vector2(168, 157), Vector2(1112, 157), UI.LINE)
	if game.atlas_inner:
		draw_inner()
		return
	for i in range(World.REGIONS.size()):
		var region: Dictionary = World.REGIONS[i]
		var rect := Rect2(167 + 208 * i, 169, 199, 56)
		var selected: bool = game.viewers_region == i
		var unlocked: bool = game.chapter >= region.unlock
		ui.panel(rect, UI.INSET if selected else UI.PANEL, UI.MINT if selected else UI.LINE)
		ui.write(region.name, rect.position + Vector2(12, 5), 18, UI.TEXT if unlocked else UI.MUTED, true)
		var tasks: int = region.tasks.filter(func(task: Dictionary) -> bool: return completed(task)).size()
		var status := "任务 %d / %d" % [tasks, region.tasks.size()] if unlocked else "剧情未解锁"
		ui.write(status, rect.position + Vector2(12, 32), 13, UI.MUTED)
		if not game.pad.active:
			ui.keycap(str(i + 1), Rect2(rect.end.x - 34, rect.position.y + 15, 23, 23), UI.MUTED)
		ui.register(rect, "world_region", i, false)
	var selected_region: Dictionary = World.REGIONS[game.viewers_region]
	for i in range(selected_region.maps.size()):
		draw_location(selected_region.maps[i], i, Rect2(167 + 208 * i, 240, 199, 269))
	draw_chronicle()
	draw_tasks(selected_region)

func unvisited_preview(map_id: String) -> Texture2D:
	var art := World.layout(map_id).texture
	if not unvisited_art.has(map_id):
		var image := art.get_image()
		image.convert(Image.FORMAT_L8)
		unvisited_art[map_id] = ImageTexture.create_from_image(image)
	return unvisited_art[map_id]

func draw_location(map_id: String, index: int, rect: Rect2) -> void:
	var visited: bool = map_id in game.visited
	var unlocked := World.map_open(map_id, game.chapter, game.inner_step)
	var selected: bool = game.map_selected == map_id
	ui.panel(rect, UI.PANEL, UI.MINT if selected else UI.LINE)
	var art := Rect2(rect.position + Vector2(9, 9), Vector2(rect.size.x - 18, 121))
	if visited:
		ui.draw_map_preview(map_id, art)
	else:
		ui.draw_texture_rect(unvisited_preview(map_id), art, false, Color("b3b3b3"))
	UI.trim_art(ui, art, UI.PANEL)
	var profile: Dictionary = World.TOWNS.get(map_id, {})
	if visited and profile.has("services"):
		var label := Rect2(art.position.x + 5, art.end.y - 28, art.size.x - 10, 23)
		ui.hud_plate(label)
		ui.centered(profile.services, label, 13, UI.BRIGHT)
	var pos := rect.position + Vector2(13, 139)
	ui.write(World.LOCATIONS[map_id].name, pos, 22, UI.TEXT if visited else UI.MUTED, true)
	var caption: String = "当前位置" if map_id == game.location else ("已抵达" if visited else ("尚未抵达" if unlocked else "剧情锁定"))
	var town: String = profile.get("name", "")
	if not town.is_empty() and town != World.LOCATIONS[map_id].name:
		caption += " · " + town
	ui.write(caption, pos + Vector2(0, 29), 14, UI.GOLD if map_id == game.location else UI.MUTED, true)
	ui.draw_line(pos + Vector2(0, 51), pos + Vector2(rect.size.x - 26, 51), UI.LINE)
	var i := 0
	for id in World.LOCATIONS[map_id].gates:
		var gate: Dictionary = World.GATES[id]
		var direction: String = World.DIRECTION_NAMES[gate.dir]
		var text := "%s · %s" % [direction, World.LOCATIONS[gate.target].name]
		var reachable: bool = game.can_cross(gate)
		ui.write(text, pos + Vector2(0, 59 + i * 21), 14, UI.TEXT if reachable else UI.MUTED)
		i += 1
	for id in Inner.PORTALS:
		var link: Dictionary = Inner.PORTALS[id]
		if link.inner.map == map_id:
			ui.write("夹页镜 · " + World.LOCATIONS[link.surface.map].name, pos + Vector2(0, 59 + i * 21), 14, UI.MUTED)
	ui.register(rect, "world_location", index, selected)

func draw_inner() -> void:
	var discovered: int = Inner.MAPS.filter(func(id: String) -> bool: return id in game.visited).size()
	ui.panel(Rect2(167, 169, 615, 56), Color("e7e5e8"), Color("a19cad"))
	ui.write("里世界", Vector2(182, 182), 23, Color("4d425b"), true)
	ui.right("已抵达 %d / %d" % [discovered, Inner.MAPS.size()], Vector2(767, 191), 15, Color("62586a"))
	for i in range(Inner.MAPS.size()):
		draw_location(Inner.MAPS[i], i, Rect2(167 + 208 * i, 240, 199, 269))
	ui.panel(Rect2(167, 521, 615, 72), UI.INSET, UI.LINE)
	ui.write("两界的夹页镜", Vector2(180, 528), 17, UI.TEXT, true)
	ui.text_block("首次沿路抵达后，就能从表世界的对应地点往返。", Vector2(181, 554), 590, 15, UI.MUTED)
	ui.panel(Rect2(802, 169, 311, 424), UI.INSET, UI.LINE)
	ui.write(Inner.TITLE, Vector2(817, 179), 23, UI.TEXT, true)
	ui.text_block("正式版删去的旧路还保存在纸背。循着底稿走到逆潮制版所。", Vector2(818, 220), 275, 15, UI.MUTED)
	for i in range(Inner.STEPS.size()):
		var task: Dictionary = Inner.STEPS[i]
		var y := 287 + i * 73
		var current: bool = i == game.inner_step
		var done: bool = i < game.inner_step
		ui.panel(Rect2(817, y, 280, 62), UI.PANEL, UI.MINT if current else UI.LINE)
		ui.write(task.task, Vector2(829, y + 8), 16, UI.TEXT, true)
		ui.write(World.LOCATIONS[task.map].name, Vector2(829, y + 36), 14, UI.MUTED)
		var caption := "已完成" if done else ("进行中" if current else "待解锁")
		ui.right(caption, Vector2(1086, y + 36), 14, Color("405b40") if done else UI.MUTED)

func completed(task: Dictionary) -> bool:
	return World.task_done(task, game.chapter, game.qa_passed, game.released, game.chronicle)

func draw_chronicle() -> void:
	var rect := Rect2(167, 521, 615, 72)
	ui.panel(rect, UI.INSET, UI.LINE)
	ui.write(Chronicle.TITLE, Vector2(180, 528), 17, UI.TEXT, true)
	var index := 0
	for id in RECORDS:
		var record: Dictionary = RECORDS[id]
		var x := 180 + 207 * index
		var stage: int = game.chronicle[id]
		var caption: String = record.states[stage] if game.chapter >= World.map_unlock(id) else "剧情锁定"
		ui.write(record.name, Vector2(x, 555), 14, UI.TEXT)
		ui.write(caption, Vector2(x, 573), 12, Color("405b40") if stage == Chronicle.COMPLETE else UI.MUTED)
		index += 1

func draw_tasks(region: Dictionary) -> void:
	var rect := Rect2(802, 169, 311, 424)
	ui.panel(rect, UI.INSET, UI.LINE)
	ui.write(region.name, Vector2(817, 179), 23, UI.TEXT, true)
	var open: bool = game.chapter >= region.unlock
	var explored: int = region.maps.filter(func(map_id: String) -> bool: return map_id in game.visited).size()
	ui.write("已抵达 %d / %d" % [explored, region.maps.size()] if open else "解锁条件", Vector2(818, 213), 15, UI.MUTED)
	ui.text_block(region.history if open else region.requires, Vector2(818, 242), 280, 15, UI.MUTED if open else UI.GOLD)
	for i in range(region.tasks.size()):
		var task: Dictionary = region.tasks[i]
		var y := 300 + i * 71
		var selected: bool = task.map == game.map_selected
		var done := completed(task)
		ui.panel(Rect2(817, y, 280, 62), UI.PANEL, UI.LINE if not selected else UI.MINT)
		ui.write(task.text, Vector2(829, y + 8), 16, UI.TEXT if open else UI.MUTED, true)
		var reachable: bool = open and game.chapter >= World.map_unlock(task.map)
		var state := "已完成" if done else ("待完成" if reachable else "待解锁")
		ui.write(World.LOCATIONS[task.map].name, Vector2(829, y + 36), 14, UI.MUTED)
		ui.right(state, Vector2(1086, y + 36), 14, Color("405b40") if done else UI.MUTED)
