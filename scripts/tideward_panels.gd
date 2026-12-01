extends RefCounted

const UI = preload("res://scripts/tideward_ui.gd")
const Data = preload("res://scripts/tideward_data.gd")
const Save = preload("res://scripts/tideward_save.gd")
const World = preload("res://scripts/tideward_world.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Encounters = preload("res://scripts/tideward_encounters.gd")
const Motion = preload("res://scripts/tideward_village_motion.gd")
const FOOD_ART = preload("res://assets/generated/tideward/meal-items.png")
const BALL_PIXELS := [
	"0000011111100000", "0001123333211000", "0012334444332100", "0123344433333210",
	"0123333333333210", "1233311111133321", "1233124444213321", "1223124334213221",
	"1233124444213321", "1223311111133221", "0122233333222210", "0122222222222210",
	"0012222222222100", "0001122222211000", "0000011111100000",
]
const VIAL_PIXELS := [
	"0000011111100000", "0000124444210000", "0000123333210000", "0000011111100000",
	"0000012442100000", "0000112442110000", "0001223333221000", "0012333333332100",
	"0012433333322100", "0012433333322100", "0012333333322100", "0012333333322100",
	"0012222222222100", "0001222222221000", "0000111111110000",
]
const SCROLL_PIXELS := [
	"0001111111111100", "0014444444444310", "0014333333333210", "0001111111332100",
	"0000124432111000", "0000124432100000", "0001244332100000", "0001244332100000",
	"0001244332100000", "0012443332100000", "0012333332100000", "0111111112111000",
	"1243333333322100", "1222222222222100", "0111111111111000",
]
const CODEX := Rect2(166, 91, 948, 536)
const FIELD_PARTY := Rect2(210, 142, 860, 436)
const PACK := Rect2(266, 139, 748, 442)
const INN_REGISTER := Rect2(803, 161, 443, 403)
const RECORD_BOOK := Rect2(218, 128, 844, 465)
const CHALK := Color("f6ead0")
const SLATE := Color("243831")
const CHALK_MUTED := Color("cad6b9")

var ui: Node2D
var game: Node
var item_stamps := {}

func _init(surface: Node2D) -> void:
	ui = surface
	game = ui.game
	for id in Data.GEAR_ITEMS:
		item_stamps[id] = make_item_stamp(id)

func make_item_stamp(id: String) -> ImageTexture:
	var pattern := BALL_PIXELS if id == "ball" else (SCROLL_PIXELS if id in ["level", "rank"] else VIAL_PIXELS)
	var tone: Color = Data.ITEMS[id].color
	var palette := [Color("56392b"), tone.darkened(0.28), tone, Color("ffefd4")]
	var image := Image.create_empty(16, 16, false, Image.FORMAT_RGBA8)
	for y in range(pattern.size()):
		var row: String = pattern[y]
		for x in range(row.length()):
			var pixel := row.unicode_at(x) - 48
			if pixel > 0:
				image.set_pixel(x, y, palette[pixel - 1])
	var mark := Color("634935")
	match id:
		"supply":
			image.fill_rect(Rect2i(6, 10, 5, 1), mark)
			image.fill_rect(Rect2i(8, 8, 1, 5), mark)
		"boost":
			image.fill_rect(Rect2i(8, 8, 1, 5), mark)
			image.fill_rect(Rect2i(7, 9, 3, 1), mark)
			image.set_pixel(6, 10, mark)
			image.set_pixel(10, 10, mark)
		"level":
			image.fill_rect(Rect2i(6, 6, 4, 1), mark)
			image.fill_rect(Rect2i(5, 9, 4, 1), mark)
		"rank":
			image.fill_rect(Rect2i(6, 7, 3, 2), mark)
			image.set_pixel(7, 6, mark)
			image.set_pixel(7, 9, mark)
	return ImageTexture.create_from_image(image)

func starters() -> void:
	var sheet := Rect2(205, 167, 870, 388)
	ui.paper_sheet(sheet)
	ui.write("选一位外测搭档", Vector2(228, 179), 32, UI.TEXT, true)
	ui.write("挑一位陪你进雾杉林的搭档。选好后，到广场找菈雅。", Vector2(229, 230), 16, UI.MUTED)
	ui.close_button(Rect2(939, 185, 113, 35), "返回")
	for i in range(Data.STARTER_COUNT):
		var id: String = Data.SPECIES[i]
		var spec := Data.creature(id)
		var card := Rect2(228 + 279 * i, 276, 264, 256)
		ui.panel(card, UI.PANEL, UI.LINE)
		var portrait := Rect2(card.position + Vector2(8, 8), Vector2(248, 126))
		portrait_surface(portrait, UI.TYPE_PAPER[spec.type])
		ui.sprite(ui.creature_atlas(id), int(game.clock * 2.8) % 2, portrait.get_center() + Vector2(0, 40), 1.92)
		ui.write(spec.name, card.position + Vector2(12, 140), 21, UI.TEXT, true)
		ui.type_tag(spec.type, Rect2(card.position + Vector2(180, 145), Vector2(71, 24)))
		ui.text_block(spec.description, card.position + Vector2(12, 175), 240, 13)
		ui.button(Rect2(card.position + Vector2(12, 213), Vector2(240, 32)), "选为搭档", "starter", i, i == 0, "" if game.pad.active else str(i + 1))

func save_slots() -> void:
	var sheet := Rect2(305, 143, 670, 434)
	ui.paper_sheet(sheet)
	ui.write("本地存档", sheet.position + Vector2(24, 18), 29, UI.TEXT, true)
	ui.write("选一份进度继续，或从空白存档出发。", sheet.position + Vector2(25, 62), 15, UI.MUTED)
	if not game.standalone:
		ui.close_button(Rect2(sheet.end.x - 128, sheet.position.y + 22, 104, 36), "主菜单")
	for index in game.save_slots.size():
		var row := Rect2(sheet.position + Vector2(24, 100 + index * 96), Vector2(sheet.size.x - 48, 82))
		save_slot_row(row, game.save_slots[index], index)
	if not game.save_notice.is_empty():
		ui.write(game.save_notice, sheet.position + Vector2(25, 396), 15, UI.RED)

func save_slot_row(row: Rect2, entry: Dictionary, index: int) -> void:
	var primary: bool = index == game.preferred_save_slot
	var available: bool = entry.status != Save.SlotStatus.DAMAGED
	var hover: bool = available and ui.hovered(row)
	ui.panel(row, UI.INSET if primary or hover else UI.PANEL, UI.MINT if primary or hover else UI.LINE)
	ui.write("存档 %d" % (index + 1), row.position + Vector2(16, 15), 18, UI.TEXT, true)
	var label := "新游戏"
	var progress: Dictionary = entry.progress
	if not progress.is_empty():
		var leader: Dictionary = progress.party[progress.lead]
		var area: String = World.LOCATIONS[progress.location].name if progress.room.is_empty() else Rooms.ROSTER[progress.room].name
		ui.creature_portrait(leader.id, row.position + Vector2(127, 65), 0.63)
		ui.write(area + " · " + World.QUEST[progress.chapter].title, row.position + Vector2(169, 14), 16, UI.TEXT, true)
		var local_time := int(entry.modified) + int(Time.get_time_zone_from_system().bias) * 60
		var updated := Time.get_datetime_string_from_unix_time(local_time, true).left(16)
		var info := "%s Lv.%d  ·  %s" % [Data.creature(leader.id).name, leader.level, updated]
		ui.write(info, row.position + Vector2(169, 46), 13, UI.MUTED)
		label = "从备份继续" if entry.status == Save.SlotStatus.RECOVERABLE else "继续冒险"
	elif available:
		ui.write("空白存档", row.position + Vector2(169, 30), 16, UI.MUTED)
	else:
		ui.write("存档无法读取", row.position + Vector2(169, 30), 16, UI.RED)
	if available:
		var action := Rect2(row.end.x - 151, row.position.y + 22, 136, 38)
		ui.panel(action, UI.MINT if primary else UI.PANEL, UI.MINT if primary or hover else UI.LINE)
		ui.button_text(action, label, "" if game.pad.active else str(index + 1), UI.BRIGHT if primary else UI.TEXT, true)
		ui.register(row, "save_slot", index, primary)

func team() -> void:
	ui.paper_book(CODEX)
	var from_draw: bool = game.menu_origin == game.State.DRAW
	ui.write("伙伴图鉴", Vector2(662, 112), 26, UI.TEXT, true)
	ui.close_button(Rect2(980, 111, 110, 35), "返回卡池" if from_draw else "收起")
	ui.write("已收集 %d / %d  ·  随身 %d / %d" % [game.party.size(), Data.SPECIES.size(), game.carried.size(), Data.CARRY_LIMIT], Vector2(663, 151), 14, UI.MUTED)
	for i in range(3):
		ui.tab(Rect2(662 + i * 104, 183, 96, 32), ["全部", "已入队", "已发现"][i], "catalog_filter", i, game.catalog_filter == i)
	ui.draw_line(Vector2(663, 226), Vector2(1089, 226), UI.LINE)
	var rows: Array = game.catalog_page()
	for i in range(rows.size()):
		var box := Rect2(662 + (i % 3) * 144, 239 + floori(i / 3.0) * 98, 138, 91)
		catalog_tile(rows[i], i, box)
	if rows.is_empty():
		ui.centered("没有符合条件的伙伴", Rect2(662, 244, 428, 279), 17, UI.MUTED)
	var page: int = game.team_page
	var count: int = game.team_page_count
	ui.button(Rect2(662, 564, 132, 35), "上一页", "team_page", -1, false, game.pad.key("LB", "PgUp"), page > 0)
	ui.button(Rect2(958, 564, 132, 35), "下一页", "team_page", 1, false, game.pad.key("RB", "PgDn"), page + 1 < count)
	ui.centered("%d / %d" % [page + 1, count], Rect2(801, 564, 148, 35), 16, UI.MUTED)
	var selection: int = rows.find(game.catalog_selected)
	catalog_detail(game.catalog_selected if selection >= 0 else "", selection)

func catalog_tile(id: String, slot: int, rect: Rect2) -> void:
	var spec := Data.creature(id)
	var index: int = game.member_index(id)
	var owned := index >= 0
	var known: bool = owned or id in game.seen
	var selected: bool = id == game.catalog_selected
	if selected or ui.hovered(rect):
		ui.panel(rect, UI.INSET, UI.MINT if selected else UI.LINE)
	else:
		ui.draw_line(rect.end - Vector2(rect.size.x - 7, 0), rect.end - Vector2(7, 0), Color("dabc90"))
	ui.creature_portrait(id, rect.position + Vector2(rect.size.x / 2, 49), 0.66, Color.WHITE if known else Color("74685c"))
	if owned:
		ui.write("%d 星" % game.party[index].stars, rect.position + Vector2(7, 4), 12, UI.GOLD, true)
	ui.centered(spec.name, Rect2(rect.position + Vector2(2, 49), Vector2(rect.size.x - 4, 21)), 15, UI.TEXT if known else UI.MUTED, true)
	var status := "随身" if id in game.carried else ("已收服" if owned else ("发现" if known else "未遇到"))
	ui.rarity_tag(id, Rect2(rect.position + Vector2(18, 71), Vector2(43, 17)))
	ui.write(status, rect.position + Vector2(68, 71), 12, UI.MUTED)
	ui.register(rect, "catalog_select", slot, selected and not game.can_set_lead(id))

func catalog_detail(id: String, slot: int) -> void:
	if id.is_empty():
		ui.centered("选择伙伴查看档案", Rect2(191, 120, 428, 456), 18, UI.MUTED)
		return
	var spec := Data.creature(id)
	var index: int = game.member_index(id)
	var owned := index >= 0
	var known: bool = owned or id in game.seen
	ui.write(spec.name, Vector2(191, 111), 29, UI.TEXT, true)
	ui.type_tag(spec.type, Rect2(468, 121, 73, 25))
	ui.rarity_tag(id, Rect2(550, 121, 66, 25))
	var art := Rect2(194, 167, 418, 154)
	var scenery := World.habitat_of(id)
	if scenery.is_empty():
		scenery = "office"
	ui.panel(art.grow(4), Color("e9d2a5"), UI.LINE)
	ui.draw_map_backdrop(scenery, art, 108)
	ui.draw_rect(art, Color("31271d30"))
	ui.sprite(ui.creature_atlas(id), int(game.clock * 2.6) % 2, art.get_center() + Vector2(0, 54), 1.99, false, Color.WHITE if known else Color("465549"))
	ui.text_block(spec.get("description", spec.get("intro", "")), Vector2(192, 340), 424, 15)
	ui.write(World.sightings(id), Vector2(192, 398), 15, UI.GOLD, true)
	ui.draw_line(Vector2(192, 427), Vector2(616, 427), UI.LINE)
	var skills := PackedStringArray()
	for i in range(spec.moves.size()):
		skills.append(Data.skill(id, i).name)
	if id == "naiwa":
		skills.append("闪身步")
	ui.text_block("招式  " + " · ".join(skills), Vector2(192, 437), 420, 14)
	if not owned:
		ui.write("已发现" if known else "未遇到", Vector2(192, 486), 16, UI.MUTED, true)
		if id in Monsters.DRAW_ROSTER:
			ui.write("归档村伙伴卡池可抽到", Vector2(192, 517), 15, UI.GOLD)
		return
	var member: Dictionary = game.party[index]
	ui.write("Lv.%d  ·  %d 星  ·  强化 +%d" % [member.level, member.stars, member.rank], Vector2(192, 481), 15, UI.TEXT, true)
	ui.right("攻击 %d  ·  体力 %d / %d" % [Data.power(member), member.hp, Data.max_hp(member)], Vector2(616, 481), 15)
	ui.hp_bar(member, Rect2(192, 508, 424, 6))
	var xp := "已达最高等级" if member.level == Data.MAX_LEVEL else "经验 %d / %d" % [member.xp, Data.xp_goal(member.level)]
	ui.write(xp, Vector2(192, 525), 13, UI.MUTED)
	ui.right(awakening_status(member), Vector2(616, 525), 13, UI.GOLD)
	if game.menu_origin != game.State.DRAW:
		var leading: bool = index == game.lead
		var lead_label := "设为领队" if id in game.carried else "带上并领队"
		if leading:
			lead_label = "当前领队"
		elif member.hp <= 0:
			lead_label = "体力耗尽"
		var carried: bool = id in game.carried
		var can_carry: bool = game.can_edit_carried(id) and (carried or game.carried.size() < Data.CARRY_LIMIT)
		var carry_label := "收回伙伴" if carried else ("带上伙伴" if can_carry else "队伍已满")
		ui.button(Rect2(192, 564, 100, 35), lead_label, "lead", slot, true, "", game.can_set_lead(id))
		ui.button(Rect2(300, 564, 100, 35), carry_label, "carry_edit", 0, false, "", can_carry)
		ui.button(Rect2(408, 564, 100, 35), "已觉醒" if member.awakened else "历练觉醒", "awaken", 0, false, "", Data.can_awaken(member))
		ui.button(Rect2(516, 564, 100, 35), "升星觉醒", "open_fusion")

func awakening_status(member: Dictionary) -> String:
	if member.awakened:
		return "已觉醒 · 体力 +%d · 攻击 +%d" % [Data.AWAKEN_HP, Data.AWAKEN_POWER]
	if Data.can_awaken(member):
		return "可觉醒"
	return "觉醒条件  Lv.%d · 胜场 %d / %d" % [Data.AWAKEN_LEVEL, member.wins, Data.AWAKEN_WINS]

func carried_party() -> void:
	var fighting: bool = game.team_in_battle
	ui.paper_sheet(FIELD_PARTY)
	ui.write("战斗换人" if fighting else "随身队伍", Vector2(231, 154), 26, UI.TEXT, true)
	ui.write("选择有体力的伙伴，换人会消耗一次行动。" if fighting else "随行 %d / %d" % [game.carried.size(), Data.CARRY_LIMIT], Vector2(232, 197), 15, UI.MUTED)
	ui.close_button(Rect2(930, 158, 116, 36))
	var selected: int = clampi(game.carried_slot, 0, game.carried.size() - 1)
	for i in range(game.carried.size()):
		var id: String = game.carried[i]
		var member: Dictionary = game.party[game.member_index(id)]
		var rect := Rect2(231 + 167 * i, 241, 157, 230)
		ui.panel(rect, UI.INSET if selected == i else UI.PANEL, UI.MINT if selected == i else UI.LINE)
		portrait_surface(Rect2(rect.position + Vector2(6, 6), Vector2(145, 113)), UI.TYPE_PAPER[Data.creature(id).type])
		ui.creature_portrait(id, rect.position + Vector2(78, 108), 1.37)
		ui.write(Data.creature(id).name, rect.position + Vector2(10, 125), 17, UI.TEXT, true)
		ui.write("Lv.%d · %d 星" % [member.level, member.stars], rect.position + Vector2(10, 155), 13, UI.MUTED)
		ui.right("%d / %d" % [member.hp, Data.max_hp(member)], rect.end - Vector2(10, 75), 13)
		ui.hp_bar(member, Rect2(rect.position + Vector2(10, 181), Vector2(137, 5)))
		var caption := "当前出战" if fighting else "当前领队"
		if id != game.active_member().id:
			caption = "体力耗尽" if member.hp <= 0 else ("已觉醒" if member.awakened else ("可觉醒" if Data.can_awaken(member) else "可出战"))
		ui.write(caption, rect.position + Vector2(10, 194), 13, UI.GOLD)
		ui.register(rect, "carried_select", i, selected == i)
	if not fighting:
		ui.button(Rect2(231, 521, 200, 35), "去图鉴编队", "team")
	draw_carried_details(game.carried[selected], selected, fighting)

func draw_carried_details(id: String, slot: int, fighting: bool) -> void:
	var member: Dictionary = game.party[game.member_index(id)]
	var spec := Data.creature(id)
	var rect := Rect2(752, 219, 294, 338)
	ui.panel(rect, UI.INSET, UI.LINE)
	ui.write(spec.name, rect.position + Vector2(12, 9), 22, UI.TEXT, true)
	ui.rarity_tag(id, Rect2(rect.end.x - 66, rect.position.y + 14, 54, 23))
	var xp := "已达最高等级" if member.level == Data.MAX_LEVEL else "经验 %d / %d" % [member.xp, Data.xp_goal(member.level)]
	ui.write("Lv.%d · %d 星 · 强化 +%d" % [member.level, member.stars, member.rank], rect.position + Vector2(12, 48), 14, UI.TEXT, true)
	ui.right("%d / %d" % [member.hp, Data.max_hp(member)], Vector2(rect.end.x - 12, rect.position.y + 48), 14)
	ui.hp_bar(member, Rect2(rect.position + Vector2(12, 72), Vector2(rect.size.x - 24, 6)))
	ui.write(xp, rect.position + Vector2(12, 88), 14, UI.MUTED)
	ui.right("攻击 %d" % Data.power(member), rect.end - Vector2(12, 250), 14)
	ui.draw_line(rect.position + Vector2(12, 122), Vector2(rect.end.x - 12, rect.position.y + 122), UI.LINE)
	ui.write("历练觉醒", rect.position + Vector2(12, 135), 17, UI.TEXT, true)
	ui.write(awakening_status(member), rect.position + Vector2(12, 166), 13, UI.GOLD)
	ui.write("出战取胜可获得经验与觉醒胜场。", rect.position + Vector2(12, 191), 13, UI.MUTED)
	if not fighting:
		ui.button(Rect2(rect.position + Vector2(12, 238), Vector2(86, 33)), "已觉醒" if member.awakened else "历练觉醒", "awaken", 0, false, "", Data.can_awaken(member))
		ui.button(Rect2(rect.position + Vector2(104, 238), Vector2(86, 33)), "升星觉醒", "open_fusion")
		ui.button(Rect2(rect.position + Vector2(196, 238), Vector2(86, 33)), "收回伙伴", "carry_edit", 0, false, "", game.can_edit_carried(id))
	var label := "派上场" if fighting else "设为领队"
	if member.hp <= 0:
		label = "体力耗尽"
	elif id == game.active_member().id:
		label = "当前出战" if fighting else "当前领队"
	ui.button(Rect2(rect.position + Vector2(12, 286), Vector2(270, 37)), label, "switch", slot, true, game.pad.key("A", "Enter"), game.can_set_lead(id))

func items() -> void:
	var heading := "战斗背包" if game.bag_in_battle else "随身背包"
	ui.paper_sheet(PACK)
	ui.hud_plate(Rect2(280, 152, 720, 44))
	ui.write(heading, Vector2(294, 159), 22, UI.BRIGHT, true)
	ui.right("%d 铜币" % game.coins, Vector2(888, 164), 15, UI.ART_MUTED)
	ui.close_button(Rect2(898, 159, 92, 29))
	if not game.bag_in_battle:
		for i in range(2):
			ui.tab(Rect2(284 + i * 91, 210, 84, 32), ["道具", "饮食"][i], "item_page", i, game.item_page == i)
	else:
		ui.write("使用补给会消耗一次行动。", Vector2(285, 215), 14, UI.MUTED)
	if not game.bag_in_battle:
		ui.write("使用对象  " + Data.creature(game.item_target().id).name, Vector2(643, 214), 15, UI.TEXT, true)
		ui.button(Rect2(913, 210, 38, 32), "←", "bag_target", -1, false, "", game.carried.size() > 1)
		ui.button(Rect2(958, 210, 38, 32), "→", "bag_target", 1, false, "", game.carried.size() > 1)
	var rows: Array = game.item_rows()
	for i in range(rows.size()):
		var id: String = rows[i]
		var selected: bool = game.item_selection == i
		var row := Rect2(284, 251 + i * 47, 336, 43)
		if selected or ui.hovered(row):
			ui.panel(row, UI.INSET, ui.frame_trim)
			if selected:
				ui.draw_rect(Rect2(row.position + Vector2(2, 7), Vector2(3, 29)), ui.frame_ink)
		else:
			ui.draw_rect(Rect2(row.position + Vector2(9, 42), Vector2(row.size.x - 18, 1)), Color(UI.LINE, 0.60))
		var left := row.position.x + 11.0
		if not game.pad.active:
			ui.keycap(str(i + 1), Rect2(left, row.position.y + 10, 23, 22), UI.MUTED)
			left += 32
		item_icon(id, Rect2(left, row.position.y + 5, 32, 32))
		ui.write(Data.ITEMS[id].name, Vector2(left + 42, row.position.y + 9), 16, UI.TEXT, true)
		ui.right("×%d" % game.bag[id], row.position + Vector2(row.size.x - 12, 10), 15)
		ui.register(row, "item_select", i, selected and not game.item_blocker(id, game.bag_in_battle).is_empty())
	var member: Dictionary = game.item_target()
	ui.write("%s · 体力 %d / %d" % [Data.creature(member.id).name, member.hp, Data.max_hp(member)], Vector2(285, 521), 15, UI.TEXT)
	ui.hp_bar(member, Rect2(285, 548, 202, 5))
	var index: int = clampi(game.item_selection, 0, rows.size() - 1)
	var current: String = rows[index]
	var item: Dictionary = Data.ITEMS[current]
	ui.panel(Rect2(638, 251, 358, 310), UI.FIELD_PAPER, ui.frame_trim)
	var badge := Rect2(652, 265, 83, 81)
	ui.panel(badge, UI.INSET, UI.LINE)
	item_icon(current, Rect2(662, 274, 64, 64))
	ui.write(item.name, Vector2(752, 276), 22, UI.TEXT, true)
	ui.write("持有 ×%d" % game.bag[current], Vector2(753, 312), 15, UI.MUTED)
	ui.draw_rect(Rect2(652, 358, 330, 1), UI.LINE)
	ui.text_block(item.desc, Vector2(652, 373), 326, 16)
	var blocker: String = game.item_blocker(current, game.bag_in_battle)
	if not blocker.is_empty():
		ui.write(blocker, Vector2(652, 482), 15, UI.GOLD)
	ui.button(Rect2(652, 509, 330, 37), "使用", "item", index, true, game.pad.key("A", "Enter"), blocker.is_empty())

func item_icon(id: String, rect: Rect2) -> void:
	var index := Data.FOOD_ITEMS.find(id)
	if index >= 0:
		ui.draw_texture_rect_region(FOOD_ART, rect, Rect2(index * 64, 0, 64, 64))
	else:
		ui.draw_texture_rect(item_stamps[id], rect, false)

func shop() -> void:
	if game.room_id == Rooms.STORE:
		ui.shop_counter.controls()
		return
	var rows: Array = game.item_rows()
	var clerk: Dictionary = game.field_points()[game.shop_site]
	var shorter := (Data.GEAR_ITEMS.size() - rows.size()) * 49
	var rect := Rect2(744, 50, 532, 628 - shorter)
	Motion.goods_page(ui, rect)
	ui.staff_sprite(game.shop_site, Vector2(820, 144), 52)
	ui.write(World.SHOPS[game.shop_site].name, Vector2(857, 88), 25, Motion.INK, true)
	var posting: bool = game.village_fx.posting(game)
	var wallet: int = game.village_fx.receipt.from_coins if posting else game.coins
	ui.write("%s  ·  %d 铜币" % [clerk.name, wallet], Vector2(858, 123), 15, Motion.FADED)
	Motion.ink_action(ui, Rect2(1075, 89, 99, 30), "离柜", "back", 0, game.pad.key("B", "Esc"))
	ui.draw_line(Vector2(797, 150), Vector2(1168, 150), Color("a27c4b"))
	for i in 2:
		var tab_rect := Rect2(795 + i * 90, 155, 85, 34)
		Motion.ink_action(ui, tab_rect, ["道具", "饮食"][i], "item_page", i)
		if i == game.item_page:
			ui.draw_circle(tab_rect.position + Vector2(12, 17), 2.5, Motion.OXBLOOD)
	for i in rows.size():
		var item_id: String = rows[i]
		var row := Rect2(797, 203 + i * 49, 378, 43)
		var selected: bool = i == game.item_selection
		ui.draw_line(Vector2(row.position.x, row.end.y), row.end - Vector2(8, 0), Color("ad936750"), 1, true)
		if selected or ui.hovered(row):
			ui.draw_circle(row.position + Vector2(6, 20), 3, Motion.OXBLOOD)
		if not game.pad.active:
			ui.write(str(i + 1), row.position + Vector2(16, 10), 14, Motion.FADED)
		item_icon(item_id, Rect2(row.position + Vector2(40, 5), Vector2(31, 31)))
		ui.write(Data.ITEMS[item_id].name, row.position + Vector2(83, 8), 18, Motion.INK, selected)
		ui.right("%d 铜币" % Data.ITEMS[item_id].price, Vector2(1167, row.position.y + 10), 16, Motion.FADED)
		ui.register(row, "item_select", i, false)
	var index: int = clampi(game.item_selection, 0, rows.size() - 1)
	var id: String = rows[index]
	var item: Dictionary = Data.ITEMS[id]
	var blocker: String = game.purchase_blocker(id)
	var top := 456.0 - shorter
	ui.write(item.name, Vector2(810, top), 22, Motion.INK, true)
	var count: int = game.village_fx.receipt.from_count if posting else game.bag[id]
	ui.right("背包 ×%d" % count, Vector2(1167, top + 5), 16, Motion.FADED)
	ui.text_block(item.desc, Vector2(811, top + 36), 355, 16, Motion.FADED)
	if game.village_fx.receipt.is_empty():
		var status: String = game.shop_line if not game.shop_line.is_empty() else blocker
		ui.text_block(status, Vector2(811, top + 80), 355, 15, Motion.OXBLOOD)
	else:
		game.village_fx.draw_receipt(ui, Rect2(109, 370, 518, 248))
	Motion.ink_action(ui, Rect2(800, 550 - shorter, 375, 42), "买一份 · %d 铜币" % item.price, "item", index, game.pad.key("A", "Enter"), blocker.is_empty(), true)

func inn_register() -> void:
	ui.paper_sheet(INN_REGISTER)
	ui.staff_sprite("inn", Vector2(847, 249), 76)
	ui.write("归档旅店", Vector2(889, 175), 26, UI.TEXT, true)
	ui.write("栖禾  ·  住宿登记", Vector2(890, 217), 15, UI.MUTED)
	ui.draw_line(Vector2(825, 257), Vector2(1223, 257), UI.LINE)
	ui.write("床铺", Vector2(826, 275), 18, UI.TEXT, true)
	ui.write("恢复全队伙伴的体力", Vector2(935, 276), 17, UI.MUTED)
	ui.draw_line(Vector2(825, 315), Vector2(1223, 315), UI.LINE)
	ui.write("随行补给", Vector2(826, 333), 18, UI.TEXT, true)
	ui.text_block("补给药剂补至 %d 瓶\n宠物捕获球补至 %d 颗" % [Data.KIT_SUPPLY, Data.PROBE_SUPPLY], Vector2(935, 330), 276, 17)
	ui.draw_line(Vector2(825, 403), Vector2(1223, 403), UI.LINE)
	ui.write("住宿费用", Vector2(826, 422), 18, UI.TEXT, true)
	ui.right("免费", Vector2(1220, 423), 17, Color("52633e"))
	ui.close_button(Rect2(824, 504, 144, 40), "暂不休息")
	ui.button(Rect2(980, 504, 244, 40), "登记休息", "check_in", 0, true, game.pad.key("A", "Enter"))

func record_book() -> void:
	var entry: Dictionary = Rooms.BOOKS[game.book_site]
	ui.paper_book(RECORD_BOOK)
	ui.write(entry.title, Vector2(248, 148), 29, UI.TEXT, true)
	ui.write(entry.folio, Vector2(249, 200), 16, UI.MUTED)
	var illustration := Rect2(249, 261, 356, 233)
	ui.panel(illustration.grow(4), UI.INSET)
	ui.draw_map_backdrop(game.location, illustration, 0)
	ui.draw_rect(illustration, Color("9c623437"))
	UI.trim_art(ui, illustration, UI.INSET)
	ui.write(entry.heading, Vector2(666, 155), 24, UI.TEXT, true)
	ui.draw_line(Vector2(667, 204), Vector2(1034, 204), UI.LINE)
	ui.text_block(entry.body, Vector2(668, 220), 365, 18, UI.TEXT)
	if entry.has("confirm"):
		ui.close_button(Rect2(666, 542, 145, 34), "合上")
		ui.button(Rect2(824, 542, 211, 34), entry.confirm, "read_page", 0, true, game.pad.key("A", "Enter"))
	else:
		ui.button(Rect2(866, 542, 169, 34), "合上", "read_page", 0, true, game.pad.key("A", "Enter"))

func observations() -> void:
	ui.paper_sheet(Rect2(154, 106, 972, 505))
	ui.write("野外观察簿", Vector2(181, 121), 26, UI.TEXT, true)
	ui.write(Encounters.phase(game.chapter).name, Vector2(346, 132), 15, UI.MUTED)
	ui.close_button(Rect2(1000, 122, 98, 34), "合上")
	ui.draw_line(Vector2(181, 169), Vector2(1099, 169), UI.LINE)
	var zones := World.WILD.keys()
	for i in range(zones.size()):
		var zone: String = zones[i]
		var tab := Rect2(181 + 185 * i, 179, 176, 36)
		if World.map_open(zone, game.chapter, game.inner_step):
			ui.tab(tab, World.WILD[zone].name, "observation_zone", i, zone == game.observation_zone)
		else:
			ui.button(tab, World.WILD[zone].name, "observation_zone", i, false, "", false)
	var rows: Array[Dictionary] = game.observation_rows
	var shares := Encounters.rarity_shares(rows)
	ui.write("本地占比", Vector2(182, 231), 15, UI.MUTED, true)
	for i in range(Encounters.RARITIES.size()):
		var rarity: String = Encounters.RARITIES[i]
		var band := Rect2(280 + 204 * i, 224, 192, 30)
		ui.panel(band, UI.RARITY_PAPER[rarity], UI.LINE)
		ui.centered("%s  %.0f%%" % [rarity, shares[rarity]], band, 15, UI.RARITY_INK[rarity], true)
	var column_size := ceili(rows.size() / 2.0)
	for column in range(2):
		var x := 182 + column * 464
		ui.write("伙伴", Vector2(x + 49, 266), 15, UI.MUTED)
		ui.write("稀有度", Vector2(x + 267, 266), 15, UI.MUTED)
		ui.right("每次遇见的几率", Vector2(x + 436, 266), 15, UI.MUTED)
		ui.draw_line(Vector2(x, 288), Vector2(x + 437, 288), UI.LINE)
		for i in range(column * column_size, mini((column + 1) * column_size, rows.size())):
			var row: Dictionary = rows[i]
			var y := 291 + (i - column * column_size) * 33
			ui.creature_portrait(row.id, Vector2(x + 21, y + 30), 0.39)
			ui.write(Data.creature(row.id).name, Vector2(x + 49, y + 6), 16, UI.TEXT, true)
			ui.rarity_tag(row.id, Rect2(x + 264, y + 5, 56, 24))
			ui.right("%.2f%%" % row.percent, Vector2(x + 436, y + 6), 16, UI.TEXT)
			ui.draw_line(Vector2(x, y + 32), Vector2(x + 437, y + 32), Color(UI.LINE, 0.45))
	var levels := Encounters.levels(game.observation_zone, game.chapter)
	ui.write("在%s走动时可能遇见伙伴，触发遭遇后按表抽取。" % World.WILD[game.observation_zone].name, Vector2(182, 567), 15, UI.MUTED)
	ui.right("等级  Lv.%d–%d" % [levels.x, levels.y], Vector2(1098, 567), 15, UI.MUTED)

func surface_clear() -> void:
	var rect := Rect2(300, 473, 680, 196)
	ui.paper_sheet(rect)
	ui.write("表世界已通关", Vector2(324, 489), 26, UI.TEXT, true)
	ui.right("菈雅 · 归档村", Vector2(956, 500), 16, UI.MUTED)
	ui.draw_line(Vector2(324, 528), Vector2(956, 528), UI.LINE)
	ui.text_block(game.note, Vector2(324, 541), 632, 17, UI.TEXT)
	ui.write(game.note_reward, Vector2(324, 600), 16, UI.GOLD)
	ui.close_button(Rect2(602, 611, 143, 38), "稍后再去")
	ui.button(Rect2(757, 611, 199, 38), "进入里世界", "enter_inner_world", 0, true, game.pad.key("A", "Enter"))

func waypoint() -> void:
	var destinations: Array[String] = game.waypoint_destinations()
	var height := 112.0 + maxi(1, destinations.size()) * 48.0
	var rect := Rect2(405, floorf((UI.SCREEN.size.y - height) / 2.0), 470, height)
	ui.paper_sheet(rect)
	ui.write("传送点", rect.position + Vector2(22, 12), 27, UI.TEXT, true)
	ui.write("当前位置 · " + World.LOCATIONS[game.location].name, rect.position + Vector2(22, 53), 16, UI.MUTED)
	ui.close_button(Rect2(rect.end.x - 130, rect.position.y + 22, 108, 36), "返回")
	ui.draw_line(rect.position + Vector2(22, 80), Vector2(rect.end.x - 22, rect.position.y + 80), UI.LINE)
	if destinations.is_empty():
		ui.write("已激活。找到并激活另一处传送点后，即可往返。", rect.position + Vector2(22, 109), 16, UI.TEXT)
		return
	for i in range(destinations.size()):
		var name: String = World.LOCATIONS[destinations[i]].name
		var position := rect.position + Vector2(22, 95 + i * 48)
		ui.button(Rect2(position, Vector2(rect.size.x - 44, 40)), name, "waypoint_destination", i, i == 0)

func pause(confirm_restart: bool) -> void:
	var rect := Rect2(415, 164, 450, 392) if not confirm_restart else Rect2(415, 205, 450, 310)
	ui.paper_sheet(rect)
	ui.write("重新开始冒险？" if confirm_restart else "游戏已暂停", rect.position + Vector2(25, 17), 29, UI.TEXT, true)
	if confirm_restart:
		ui.text_block("选定新伙伴后，会替换这份存档的当前进度。", Vector2(441, 280), 397, 17)
		ui.button(Rect2(441, 365, 398, 43), "保留当前进度", "back", 0, true, game.pad.key("B", "Esc"))
		ui.button(Rect2(441, 423, 398, 43), "从序章重新开始", "confirm_restart")
	else:
		var slot := "存档 %d · " % (game.save_slot + 1) if game.save_slot >= 0 else ""
		var message: String = slot + game.field_name() if game.save_notice.is_empty() else game.save_notice
		if game.save_failed:
			message = "写入存档失败，请检查存档目录。"
		ui.write(message, rect.position + Vector2(26, 70), 17, UI.RED if game.save_failed else UI.MUTED)
		var actions := [
			["继续冒险", "back", game.pad.key("B", "Esc")],
			["手动保存", "save_progress", "" if game.pad.active else "F5"],
		]
		if game.save_slot >= 0:
			actions.append(["保存并选择存档", "save_slots", ""])
		if not game.standalone:
			actions.append(["保存并回到主菜单", "title", ""])
		actions.append(["重新开始此档", "restart", ""])
		for i in actions.size():
			var row := Rect2(rect.position + Vector2(26, 112 + 51 * i), Vector2(398, 43))
			ui.button(row, actions[i][0], actions[i][1], 0, i == 0, actions[i][2])

func portrait_surface(rect: Rect2, fill: Color) -> void:
	ui.draw_rect(rect, fill)
	var line := Color(UI.LINE, 0.17)
	for y in range(int(rect.position.y) + 7, int(rect.end.y), 8):
		ui.draw_line(Vector2(rect.position.x, y), Vector2(rect.end.x, y), line)
