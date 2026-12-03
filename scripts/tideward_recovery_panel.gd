extends RefCounted

const UI = preload("res://scripts/tideward_ui.gd")
const Recovery = preload("res://scripts/tideward_recovery.gd")
const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const Knockout = preload("res://scripts/tideward_knockout.gd")
const SEAL := Color("305e51")
const PAPER := Color("fff4db")

var ui: Node2D
var game: Node

func _init(surface: Node2D) -> void:
	ui = surface
	game = surface.game

func slot_name() -> String:
	return "存档 %d" % (game.save_slot + 1) if game.save_slot >= 0 else "当前冒险"

func fit(value: String, pos: Vector2, width: float, size: int, color: Color = UI.TEXT, bold := false) -> void:
	var face: Font = ui.bold if bold else ui.font
	var shown := value
	if face.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
		while not shown.is_empty() and face.get_string_size(shown + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > width:
			shown = shown.left(-1)
		shown += "…"
	ui.write(shown, pos, size, color, bold)

func action(rect: Rect2, label: String, id: String, primary: bool, filled := false) -> void:
	var fill := SEAL if filled else UI.INSET
	ui.panel(rect, fill.lightened(0.08) if ui.hovered(rect) else fill, SEAL if filled else UI.LINE)
	ui.centered(label, rect, 18, UI.BRIGHT if filled else UI.TEXT, true)
	ui.register(rect, id, 0, primary)

func draw_waypoint_card(rect: Rect2, scale: float, primary: bool) -> void:
	ui.paper_sheet(rect)
	var p := rect.position + Vector2(20, 15) * scale
	ui.write("在传送点存档", p, roundi(23 * scale), UI.TEXT, true)
	ui.write("当前回档记录", p + Vector2(0, 43) * scale, roundi(15 * scale), UI.MUTED)
	var record: Dictionary = game.rewind_record
	if not record.is_empty():
		fit(Recovery.place(record), p + Vector2(0, 68) * scale, rect.size.x - 40 * scale, roundi(20 * scale), UI.TEXT, true)
		ui.write(Recovery.KIND_NAMES[record.kind] + "  ·  " + Recovery.stamp(record), p + Vector2(0, 99) * scale, roundi(14 * scale), UI.MUTED)
	ui.draw_line(p + Vector2(0, 137) * scale, Vector2(rect.end.x - 20 * scale, p.y + 137 * scale), UI.LINE)
	ui.write("将记下此刻的队伍、背包和委托。", p + Vector2(0, 152) * scale, roundi(16 * scale), UI.MUTED)
	var button := Rect2(p + Vector2(0, 194) * scale, Vector2(rect.size.x - 40 * scale, 46 * scale))
	ui.panel(button, SEAL.lightened(0.08) if ui.hovered(button) else SEAL, SEAL)
	ui.button_text(button, "在此存档", game.pad.key("Y", "F5"), UI.BRIGHT, true)
	ui.register(button, "waypoint_save", 0, primary)

func draw() -> void:
	var loss: bool = game.state in [game.State.DEFEAT, game.State.REWIND_REVIEW]
	var art: Texture2D = ui.ARENA_ART.get(game.location) if loss else null
	if art == null:
		art = World.layout(game.location).texture
	ui.draw_backdrop(art, ui.scene_bounds, 45)
	ui.draw_rect(ui.scene_bounds, Color("181a14b0"))
	ui.paper_sheet(Rect2(68, 52, 1144, 614))
	ui.panel(Rect2(69, 53, 463, 612), UI.INSET, UI.LINE)
	var image_rect := Rect2(70, 54, 461, 285)
	ui.draw_backdrop(art, image_rect, 35)
	if loss:
		var team: Array = game.carried_members()
		for i in team.size():
			var foot := Vector2(301 + (i - (team.size() - 1) * 0.5) * 114, 306 - (i % 2) * 12)
			var pet: Dictionary = team[i]
			Knockout.draw(ui, pet, Knockout.FRAMES - 1, foot, 0, 1.25)
	else:
		var glass = ui.waypoint_panel.glass
		ui.draw_texture_rect(glass.texture_for(game.location, not game.dialogue.reduced_motion), Rect2(201, 86, 204, 204), false)
		ui.draw_texture_rect_region(ui.waypoint_panel.FRAME, Rect2(188, 74, 229, 247), ui.waypoint_panel.FRAME_REGION)
	ui.write("战败地点" if loss else "传送点", Vector2(96, 358), 16, UI.MUTED)
	fit(game.field_name(), Vector2(96, 388), 385, 30, UI.TEXT, true)
	ui.write("随身铜币", Vector2(96, 446), 18, UI.MUTED)
	ui.right("%d 枚" % game.coins, Vector2(504, 440), 24, UI.GOLD)
	ui.draw_line(Vector2(95, 488), Vector2(505, 488), UI.LINE)
	for i in game.carried.size():
		var member: Dictionary = game.party[game.member_index(game.carried[i])]
		var x: int = 93 + 138 * i
		ui.creature_portrait(member.id, Vector2(x + 47, 548), 0.68, Color.WHITE, member.get("awakened", false))
		fit(Data.member_name(member), Vector2(x, 553), 128, 16, UI.TEXT, true)
		ui.write("体力 %d/%d" % [member.hp, Data.max_hp(member)], Vector2(x, 581), 14, UI.MUTED)
	ui.write("战败结算" if loss else "传送圆镜", Vector2(564, 81), 15, SEAL, true)
	ui.right(slot_name(), Vector2(1176, 81), 15, UI.MUTED)
	if game.state == game.State.DEFEAT:
		draw_loss()
	elif game.state == game.State.REWIND_REVIEW:
		draw_review()
	else:
		draw_mirror_result()
	if not game.recovery_notice.is_empty():
		ui.write(game.recovery_notice, Vector2(564, 625), 16, UI.RED, true)

func record_line(y: int) -> void:
	var record: Dictionary = game.rewind_record
	var box := Rect2(564, y, 610, 71)
	ui.panel(box, UI.INSET, UI.LINE)
	ui.draw_texture_rect(ui.WAYPOINT_ART, Rect2(578, y + 12, 36, 46), false)
	fit(Recovery.place(record), Vector2(627, y + 7), 340, 20, UI.TEXT, true)
	ui.write("%s · %s" % [slot_name(), Recovery.KIND_NAMES[record.kind]], Vector2(627, y + 40), 15, UI.MUTED)
	ui.right(Recovery.stamp(record), Vector2(1160, y + 22), 17, UI.MUTED)

func draw_loss() -> void:
	var fee := Recovery.fee(game.coins)
	var camp := Recovery.camp_name(game.location)
	ui.write("队伍倒下了", Vector2(564, 117), 34, UI.TEXT, true)
	ui.write("所有出战伙伴都已倒下。你想怎样继续这趟旅途？", Vector2(564, 177), 18, UI.MUTED)
	ui.draw_line(Vector2(564, 224), Vector2(1174, 224), UI.LINE)
	ui.write("接受救援", Vector2(564, 246), 23, UI.TEXT, true)
	ui.right("本次免费" if fee == 0 else "−%d 铜币" % fee, Vector2(1174, 248), 19, SEAL)
	ui.text_block("带着现有伙伴和委托进度回%s，全队恢复体力。钱袋剩 %d 枚。" % [camp, game.coins - fee], Vector2(564, 288), 610, 18)
	ui.write("至少带回 %d 个捕获球和 %d 瓶补给药剂。" % [Data.PROBE_SUPPLY, Data.KIT_SUPPLY], Vector2(564, 325), 16, UI.MUTED)
	var cost := "免费返回" if fee == 0 else "付 %d 枚铜币，返回" % fee
	action(Rect2(564, 359, 330, 46), cost + camp, "defeat_rescue", true, true)
	ui.draw_line(Vector2(564, 430), Vector2(1174, 430), UI.LINE)
	ui.write("回到" + Recovery.KIND_NAMES[game.rewind_record.kind], Vector2(564, 450), 23, UI.TEXT, true)
	ui.write("%s · %s" % [Recovery.stamp(game.rewind_record), Recovery.place(game.rewind_record)], Vector2(564, 492), 18, UI.MUTED)
	ui.write("回档免费。确认前可以查看进度差异。", Vector2(564, 529), 17, UI.MUTED)
	action(Rect2(564, 563, 221, 45), "查看回档记录", "rewind_review", false)

func draw_review() -> void:
	ui.write("要回到这份记录吗？", Vector2(564, 112), 30, UI.TEXT, true)
	record_line(165)
	ui.write("确认后，整份冒险将恢复为当时的状态。", Vector2(564, 250), 17, UI.MUTED)
	var cols := [564, 716, 946]
	for i in 3:
		ui.write(["项目", "当前", "回档后"][i], Vector2(cols[i], 292), 16, UI.MUTED, true)
	var first: int = game.rewind_page * Recovery.ROWS_PER_PAGE
	for i in mini(Recovery.ROWS_PER_PAGE, game.rewind_rows.size() - first):
		var row: Array = game.rewind_rows[first + i]
		var y := 328 + i * 40
		ui.draw_line(Vector2(564, y - 4), Vector2(1175, y - 4), UI.LINE)
		for j in 3:
			fit(row[j], Vector2(cols[j], y), [144, 221, 225][j], 16, UI.TEXT if j != 1 else UI.MUTED, j == 2)
	var pages := maxi(1, ceili(float(game.rewind_rows.size()) / Recovery.ROWS_PER_PAGE))
	if pages > 1:
		ui.button(Rect2(564, 531, 90, 28), "上一页", "rewind_page", -1, false, "", game.rewind_page > 0)
		ui.centered("%d / %d" % [game.rewind_page + 1, pages], Rect2(661, 531, 70, 28), 15)
		ui.button(Rect2(736, 531, 90, 28), "下一页", "rewind_page", 1, false, "", game.rewind_page + 1 < pages)
	action(Rect2(564, 575, 213, 42), "返回战败选择", "back", true)
	action(Rect2(792, 575, 175, 42), "确认回档", "rewind_confirm", false)

func draw_mirror_result() -> void:
	var status: int = game.state
	var title := "替换上次的存档？"
	var line := "每个存档位保留一份传送点记录。本次将替换下面这份记录。"
	if status == game.State.WAYPOINT_SAVED:
		title = "新的回档点已记下"
		line = "战败时可以回到这面镜前，队伍和背包会恢复为此刻的状态。"
	elif status == game.State.WAYPOINT_ERROR:
		title = "这次存档未写入"
		line = "你还在镜前，原来的回档记录仍可使用。"
	ui.write(title, Vector2(564, 117), 31, UI.TEXT, true)
	ui.text_block(line, Vector2(564, 178), 600, 18)
	record_line(255)
	ui.write("本次冒险", Vector2(564, 366), 18, SEAL, true)
	fit(Recovery.companions(game.progress_snapshot()) + "  ·  %d 铜币" % game.coins, Vector2(564, 410), 600, 22, UI.TEXT, true)
	ui.text_block(game.field_objective().goal, Vector2(564, 458), 605, 18)
	if status == game.State.WAYPOINT_CONFIRM:
		action(Rect2(564, 546, 190, 48), "保留原记录", "back", true)
		action(Rect2(772, 546, 190, 48), "确认存档", "waypoint_write", false, true)
	elif status == game.State.WAYPOINT_ERROR:
		action(Rect2(564, 546, 190, 48), "重试存档", "waypoint_write", true, true)
		action(Rect2(772, 546, 190, 48), "返回镜前", "back", false)
	else:
		action(Rect2(564, 546, 190, 48), "继续探索", "waypoint_continue", true, true)
		action(Rect2(772, 546, 190, 48), "返回镜前", "back", false)
