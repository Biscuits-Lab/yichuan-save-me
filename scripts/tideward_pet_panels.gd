extends RefCounted

const UI = preload("res://scripts/tideward_ui.gd")
const BookTurn = preload("res://scripts/tideward_book_turn.gd")
const Data = preload("res://scripts/tideward_data.gd")
const Supplies = preload("res://scripts/tideward_supplies.gd")
const ICONS = preload("res://assets/ui/tideward-pet-stats.png")
const LEDGER = preload("res://assets/ui/tideward-pet-book/ledger.png")
const COVER = preload("res://assets/ui/tideward-pet-book/closed-cover.png")
const COVER_CROP := Rect2(92, 39, 1050, 1227)
const PRESCRIPTION = preload("res://assets/ui/tideward-pet-book/prescription.png")
const LEATHER = preload("res://assets/ui/tideward-pet-book/leather-rail.png")
const PAPER_TAB = preload("res://assets/ui/tideward-pet-book/paper-tab.png")
const BOOK := Rect2(76, 54, 1128, 588)
const SIDE_TAB_X := 1179.0
const CLASP := Rect2(1104, 268, 94, 70)
const DOCK_SIZE := Vector2(61, 62)
const FOLDING_SLIP := Rect2(113, 89, 1047, 510)
const ITEM_CLOSE := Rect2(982, 94, 110, 35)
const SLIP := Rect2(103, 94, 1074, 494)
const PET_PROFILE := Rect2(163, 145, 429, 387)
const USE_PROFILE := Rect2(657, 204, 398, 320)
const RULE := Color("6b422c73")
const ROSTER_RULE := Color("75523540")
const HEAL := Color("3c7953")

var ui: Node2D
var view: Node2D
var game: Node
var turn: BookTurn
var previous_section := -1
var previous_page := 0
var previous_entry := ""
var forward := true
var feedback_at := -INF
var feedback_box := Rect2()

func _init(surface: Node2D) -> void:
	ui = surface
	view = surface
	game = ui.game
	turn = BookTurn.new(surface)

func prop(texture: Texture2D, rect: Rect2, offset: Vector2) -> void:
	ui.draw_texture_rect(texture, Rect2(rect.position + offset, rect.size), false, Color("22140d88"))
	ui.draw_texture_rect(texture, rect, false)

func leather_rail(rect: Rect2, tint: Color = Color.WHITE) -> void:
	var texture_size := LEATHER.get_size()
	var edge := texture_size.y
	var cap := minf(rect.size.x * 0.22, rect.size.y * 0.63)
	ui.draw_texture_rect_region(LEATHER, Rect2(rect.position, Vector2(cap, rect.size.y)), Rect2(0, 0, edge, texture_size.y), tint)
	ui.draw_texture_rect_region(LEATHER, Rect2(rect.position + Vector2(cap, 0), Vector2(rect.size.x - 2 * cap, rect.size.y)), Rect2(edge, 0, texture_size.x - 2 * edge, texture_size.y), tint)
	ui.draw_texture_rect_region(LEATHER, Rect2(rect.end.x - cap, rect.position.y, cap, rect.size.y), Rect2(texture_size.x - edge, 0, edge, texture_size.y), tint)

func tag_button(rect: Rect2, label: String, action: String, index: int = 0, primary: bool = false, shortcut: String = "", enabled: bool = true) -> void:
	var hot: bool = enabled and ui.hovered(rect)
	var tint := Color("fff2cd") if hot else Color.WHITE
	if not enabled:
		tint = Color("c8aa87ad")
	if primary:
		leather_rail(rect, tint)
	else:
		ui.draw_texture_rect(PAPER_TAB, rect, false, tint)
	var ink := UI.BRIGHT if primary else (UI.TEXT if enabled else UI.MUTED)
	if shortcut.is_empty():
		ui.centered(label, rect, 15, ink, true)
	else:
		ui.button_text(rect.grow(-7), label, shortcut, ink, true)
	if enabled:
		ui.register(rect, action, index, primary)

func bookmark(rect: Rect2, label: String, action: String, index: int, selected: bool) -> void:
	if selected:
		leather_rail(rect)
		ui.centered(label, rect, 15, UI.BRIGHT, true)
	else:
		tag_button(rect, label, action, index)

func ink_rule(p: Vector2, width: float) -> void:
	ui.draw_line(p, p + Vector2(width, 0), RULE)

func side_tab(y: float, label: String, action: String, selected: bool, interactive: bool, retract: float) -> void:
	var hit := Rect2(SIDE_TAB_X - retract, y, 78, 44)
	var hot: bool = interactive and not selected and ui.hovered(hit)
	var extra := 10.0 if selected else (6.0 if hot else 0.0)
	var tab := Rect2(hit.position.x - 24, y, hit.size.x + 24 + extra, hit.size.y)
	var shadow := Rect2(tab.position + Vector2(2, 4), tab.size)
	if selected:
		leather_rail(shadow, Color("271609b8"))
		leather_rail(tab)
	else:
		ui.draw_texture_rect(PAPER_TAB, shadow, false, Color("271609b8"))
		ui.draw_texture_rect(PAPER_TAB, tab, false, Color("fff3d7") if hot else Color("e8c699"))
	var label_rect := Rect2(hit.position + Vector2(6 + extra * 0.5, 0), Vector2(62, hit.size.y))
	ui.centered(label, label_rect, 16, UI.BRIGHT if selected else UI.TEXT, true)
	if not selected and interactive:
		ui.register(hit, action, 0, false)

func tabs(section: int, interactive: bool, retract := 0.0) -> void:
	side_tab(103, "道具", "pack_items", section == game.State.BAG, interactive, retract)
	side_tab(156, "宠物", "pack_pets", section == game.State.CARRY, interactive, retract)
	side_tab(209, "图鉴", "pack_catalog", section == game.State.TEAM, interactive, retract)

func clasp(interactive: bool) -> void:
	var hot: bool = interactive and ui.hovered(CLASP)
	if hot:
		var ratio := LEDGER.get_size() / BOOK.size
		var source := Rect2((CLASP.position - BOOK.position) * ratio, CLASP.size * ratio)
		ui.draw_texture_rect_region(LEDGER, CLASP, source, Color(1.13, 1.10, 1.04))
	ui.centered("合上", Rect2(1145, 277, 45, 47), 14, UI.BRIGHT, true)
	if interactive:
		ui.register(CLASP, "back", 0, false)

func dock() -> Rect2:
	var bottom_right: Vector2 = view.scene_bounds.end - Vector2(22, 19)
	return Rect2(bottom_right - DOCK_SIZE, DOCK_SIZE)

func draw_icon() -> void:
	var hit := dock()
	var hot: bool = ui.hovered(hit)
	var art := Rect2(hit.position - Vector2(0, 2 if hot else 0), hit.size)
	ui.draw_texture_rect_region(COVER, Rect2(art.position + Vector2(2, 5), art.size), COVER_CROP, Color("22140d88"))
	ui.draw_texture_rect_region(COVER, art, COVER_CROP)
	ui.register(hit, "field_book", 0, false)

func book_shade() -> float:
	if turn.motion in [BookTurn.Motion.OPEN_COVER, BookTurn.Motion.CLOSE_COVER]:
		return 1.0 - smoothstep(0.26, 1.0, turn.cover_amount())
	return 1.0

func draw_book() -> void:
	var section: int = game.book_section()
	var motion := turn.motion
	var insert: bool = game.state in [game.State.ITEM_USE, game.State.FUSION]
	var idle := motion == BookTurn.Motion.NONE
	var button_count: int = ui.buttons.size()
	if motion in [BookTurn.Motion.OPEN_COVER, BookTurn.Motion.CLOSE_COVER] and (turn.captured() or motion == BookTurn.Motion.OPEN_COVER):
		var amount := turn.cover_amount()
		if amount < 0.26:
			tabs(section, false, 111.0 * smoothstep(0.0, 0.26, amount))
		turn.draw_cover(BOOK, COVER, COVER_CROP, dock(), amount)
		return
	ui.draw_texture_rect(LEDGER, Rect2(BOOK.position + Vector2(5, 10), BOOK.size), false, Color("22140d88"))
	tabs(section, idle and not insert)
	ui.draw_texture_rect(LEDGER, BOOK, false)
	if motion == BookTurn.Motion.SPREAD:
		if turn.captured():
			draw_page(previous_section if forward else section, true)
			draw_page(section if forward else previous_section, false)
			turn.draw_spread(forward)
		else:
			draw_page(previous_section, true)
			draw_page(previous_section, false)
	elif motion == BookTurn.Motion.RIGHT_PAGE:
		draw_page(section, true, previous_page, previous_entry)
		if forward and turn.captured():
			draw_page(section, false)
		else:
			draw_page(section, false, previous_page, previous_entry)
		if turn.captured():
			turn.draw_right_page(forward)
	else:
		draw_page(section, true)
		draw_page(section, false)
	if not idle or insert:
		ui.buttons.resize(button_count)
	clasp(not insert)
	if insert:
		if game.state == game.State.ITEM_USE:
			var openness := 1.0
			if motion == BookTurn.Motion.OPEN_INSERT:
				openness = turn.progress()
			elif motion == BookTurn.Motion.CLOSE_INSERT:
				openness = 1.0 - turn.progress()
			ui.draw_texture_rect(LEDGER, BOOK, false, Color(0.19, 0.12, 0.08, smoothstep(0.0, 1.0, openness) * 0.32))
		if idle or (not turn.captured() and motion == BookTurn.Motion.CLOSE_INSERT):
			draw_insert()
		elif turn.captured():
			turn.draw_insert(FOLDING_SLIP)
	if idle:
		draw_feedback()

func draw_page(section: int, left: bool, page := -1, selected := "") -> void:
	match section:
		game.State.BAG:
			if left:
				items_left()
			else:
				items_right()
		game.State.CARRY:
			if left:
				pets_left()
			else:
				pets_right(page)
		game.State.TEAM:
			var index: int = game.team_page if page < 0 else page
			var key: String = game.catalog_selected if page < 0 else selected
			if left:
				view.panels.catalog_left(ui, index, key)
			else:
				view.panels.catalog_right(ui, index, key)

func pack_battle() -> void:
	prop(LEDGER, BOOK, Vector2(5, 10))
	items_left()
	items_right()
	tag_button(ITEM_CLOSE, "合上", "back", 0, false, game.pad.key("B", "Esc"))

func begin_cover(section: int, opening: bool) -> bool:
	return turn.begin(BookTurn.Motion.OPEN_COVER if opening else BookTurn.Motion.CLOSE_COVER,
		BookTurn.COVER_TIME, paint_spread.bind(section, section, true))

func begin_turn(from: int, to: int) -> void:
	previous_section = from
	forward = game.BOOK_SECTIONS.find(to) > game.BOOK_SECTIONS.find(from)
	turn.begin(BookTurn.Motion.SPREAD, BookTurn.DURATION, paint_spread.bind(to if forward else from, from if forward else to, false))

func begin_index(section: int, old_page: int, new_page: int, old_entry: String) -> void:
	previous_page = old_page
	previous_entry = old_entry
	forward = new_page > old_page
	var page := old_page if forward else new_page
	var selected: String = old_entry if forward else game.catalog_selected
	turn.begin(BookTurn.Motion.RIGHT_PAGE, BookTurn.INDEX_TIME, paint_index.bind(section, page, selected))

func begin_insert(opening: bool) -> bool:
	return turn.begin(BookTurn.Motion.OPEN_INSERT if opening else BookTurn.Motion.CLOSE_INSERT,
		BookTurn.INSERT_TIME, paint_insert)

func paint_spread(ink: Node2D, left: int, right: int, full: bool) -> void:
	ui = ink
	ui.draw_texture_rect(LEDGER, BOOK, false)
	draw_page(left, true)
	draw_page(right, false)
	if full:
		clasp(false)
	ui = view

func paint_index(ink: Node2D, section: int, page: int, selected: String) -> void:
	ui = ink
	ui.draw_texture_rect(LEDGER, BOOK, false)
	draw_page(section, false, page, selected)
	ui = view

func paint_insert(ink: Node2D) -> void:
	ui = ink
	draw_insert()
	ui = view

func draw_insert() -> void:
	if game.state == game.State.ITEM_USE:
		item_use(true)
	else:
		prop(PRESCRIPTION, FOLDING_SLIP.grow(-7), Vector2(5, 7))
		view.fusion_panel.draw_on(ui)

func press_ink(action: String, index: int) -> void:
	if game.dialogue.reduced_motion:
		return
	for entry in view.buttons:
		if entry.action == action and entry.index == index and entry.state == game.state:
			feedback_box = entry.rect.grow(-3)
			feedback_at = game.clock
			return

func draw_feedback() -> void:
	var age: float = game.clock - feedback_at
	if age >= 0.28:
		return
	var opacity := 1.0 - smoothstep(0.05, 0.28, age)
	var start := Vector2(feedback_box.position.x + 4, feedback_box.end.y - 3)
	var end := start + Vector2(feedback_box.size.x * smoothstep(0.0, 0.12, age) - 6, 0)
	ui.draw_rect(feedback_box, Color(0.73, 0.46, 0.18, opacity * 0.13))
	if end.x > start.x:
		ui.draw_line(start, end, Color(UI.GOLD, opacity * 0.8), 2)

func page_heading(pets_selected: bool) -> void:
	var title := "宠物背包" if pets_selected else ("战斗背包" if game.bag_in_battle else "背包")
	ui.write(title, Vector2(161, 95), 30, UI.TEXT, true)
	ink_rule(Vector2(161, 139), 426)

func items_left() -> void:
	page_heading(false)
	if game.bag_in_battle:
		ui.write("使用道具会消耗一次行动。", Vector2(164, 155), 15, UI.MUTED)
	else:
		bookmark(Rect2(164, 151, 109, 33), "随身道具", "item_page", 0, game.item_page == 0)
		bookmark(Rect2(280, 151, 88, 33), "饮食", "item_page", 1, game.item_page == 1)
		ui.right("%d 铜币" % game.coins, Vector2(587, 158), 15, UI.MUTED)
	var rows: Array = game.item_rows()
	var index: int = clampi(game.item_selection, 0, rows.size() - 1)
	for i in range(rows.size()):
		item_row(rows[i], Rect2(163, 198 + i * 58, 425, 50), i, "item_select", index == i)
	notice()

func items_right() -> void:
	var rows: Array = game.item_rows()
	var index: int = clampi(game.item_selection, 0, rows.size() - 1)
	var id: String = rows[index]
	var item: Dictionary = Data.ITEMS[id]
	view.panels.item_icon(id, Rect2(676, 168, 106, 106), ui)
	ui.write(item.name, Vector2(796, 179), 27, UI.TEXT, true)
	ui.write("持有 ×%d" % game.bag[id], Vector2(798, 227), 15, UI.MUTED)
	ink_rule(Vector2(675, 287), 410)
	ui.text_block(item.desc, Vector2(676, 310), 410, 17)
	var action := "查看用法" if id in ["ball", "meal"] else "选择使用对象"
	tag_button(Rect2(676, 471, 232, 40), action, "item", index, true, game.pad.key("A", "Enter"))

func pets_left() -> void:
	page_heading(true)
	var member: Dictionary = game.selected_pet()
	var key := Data.member_key(member)
	pet_profile(PET_PROFILE, member)
	var carried: bool = key in game.carried
	var lead: bool = key == Data.member_key(game.active_member())
	tag_button(Rect2(173, 375, 171, 39), "使用道具", "use_from_pet", 0, true)
	ui.right("经验 %d / %d" % [member.xp, Data.xp_goal(member.level)] if member.level < Data.MAX_LEVEL else "已达最高等级", Vector2(580, 384), 14, UI.MUTED)
	var can_carry: bool = game.can_edit_carried(key) and (carried or game.carried.size() < Data.CARRY_LIMIT)
	var lead_label := "当前领队" if lead else ("设为领队" if carried else "带上并领队")
	var carry_label := "收回伙伴" if carried else ("带上伙伴" if can_carry else "队伍已满")
	tag_button(Rect2(173, 430, 189, 33), lead_label, "pet_lead", 0, false, "", game.can_set_lead(key))
	tag_button(Rect2(372, 430, 204, 33), carry_label, "carry_edit", 0, false, "", can_carry)
	tag_button(Rect2(173, 472, 189, 32), "进化详情" if member.awakened else "觉醒进化", "open_evolution")
	tag_button(Rect2(372, 472, 204, 32), "伙伴升星", "open_fusion")
	notice()

func pets_right(page := -1) -> void:
	roster(Vector2(677, 118), 402, Data.member_key(game.selected_pet()), "pet_select", false, false, page)

func roster(origin: Vector2, width: float, selected: String, action: String, battle: bool = false, compact: bool = false, page_override := -1) -> void:
	var team: Array[Dictionary]
	if battle:
		team = [game.active_member()]
	else:
		team = game.carried_members()
	roster_heading("当前出战", origin, width, compact)
	if compact:
		roster_tiles(team, origin + Vector2(0, 22), width, selected, action)
	else:
		ledger_roster_rows(team, Rect2(origin + Vector2(0, 35), Vector2(width, 40)), selected, action, 1)
	if battle:
		return
	var reserve: Array[Dictionary] = game.reserve_members()
	var reserve_title := origin + Vector2(0, 108 if compact else 183)
	roster_heading("待出战", reserve_title, width, compact)
	if reserve.is_empty():
		ui.write("暂无待出战宠物", reserve_title + Vector2(0, 26 if compact else 39), 14, UI.MUTED)
		return
	var limit: int = game.RESERVE_PAGE_SIZE
	var pages := ceili(float(reserve.size()) / limit)
	var page: int = clampi(game.roster_page if page_override < 0 else page_override, 0, pages - 1)
	var page_members := reserve.slice(page * limit, (page + 1) * limit)
	if compact:
		roster_tiles(page_members, reserve_title + Vector2(0, 22), width, selected, action)
	else:
		ledger_roster_rows(page_members, Rect2(reserve_title + Vector2(0, 35), Vector2(width, 51)), selected, action, 2)
	if pages > 1:
		var y := reserve_title.y + (174 if compact else 223)
		tag_button(Rect2(origin.x, y, 85, 27), "上一页", "roster_page", -1, false, "", page > 0)
		ui.centered("%d / %d" % [page + 1, pages], Rect2(origin.x + 91, y, 64, 26), 13, UI.MUTED)
		tag_button(Rect2(origin.x + 161, y, 85, 27), "下一页", "roster_page", 1, false, "", page + 1 < pages)

func roster_heading(title: String, origin: Vector2, width: float, compact: bool) -> void:
	ui.write(title, origin, 14 if compact else 18, UI.MUTED if compact else UI.TEXT, true)
	if not compact:
		ink_rule(origin + Vector2(0, 29), width)

func ledger_roster_rows(members: Array[Dictionary], first_row: Rect2, selected: String, action: String, columns: int) -> void:
	const GUTTER := 26.0
	const ROW_GAP := 5.0
	var span := floorf((first_row.size.x - GUTTER * (columns - 1)) / columns)
	for i in range(members.size()):
		var member := members[i]
		var key := Data.member_key(member)
		var offset := Vector2((i % columns) * (span + GUTTER), floori(float(i) / columns) * (first_row.size.y + ROW_GAP))
		var rect := Rect2(first_row.position + offset, Vector2(span, first_row.size.y))
		var p := rect.position
		if key == selected:
			ui.draw_colored_polygon(UI.paper_outline(rect), Color("a55e2238"))
			ui.draw_line(p + Vector2(1, 6), Vector2(p.x + 1, rect.end.y - 6), UI.GOLD, 2)
		elif ui.hovered(rect):
			ui.draw_colored_polygon(UI.paper_outline(rect), Color("a55e2222"))
		var level := "Lv.%d" % member.level
		var health := "体力 %d / %d" % [member.hp, Data.max_hp(member)]
		var name := Data.member_name(member)
		if columns == 1:
			view.creature_portrait(member.id, Vector2(p.x + 30, rect.end.y - 6), 0.51, Color.WHITE, member.awakened, ui)
			write_fitted(name, p + Vector2(66, 8), 136, 17)
			ui.right(level, p + Vector2(261, 10), 14, UI.MUTED)
			ui.right(health, Vector2(rect.end.x - 12, p.y + 4), 13, UI.TEXT)
			ui.pet_hp_bar(member, Rect2(rect.end.x - 116, p.y + 25, 104, 4))
		else:
			view.creature_portrait(member.id, Vector2(p.x + 28, rect.end.y - 9), 0.59, Color.WHITE, member.awakened, ui)
			write_fitted(name, p + Vector2(56, 4), span - 101, 16)
			ui.right(level, Vector2(rect.end.x - 8, p.y + 6), 13, UI.MUTED)
			ui.write(health, p + Vector2(56, 24), 12, UI.TEXT)
			ui.pet_hp_bar(member, Rect2(p + Vector2(56, 42), Vector2(span - 64, 4)))
		ui.draw_line(Vector2(p.x + 8, rect.end.y + 2), rect.end + Vector2(-8, 2), ROSTER_RULE)
		ui.register(rect, action, game.member_index(key), false)

func roster_tiles(members: Array[Dictionary], origin: Vector2, width: float, selected: String, action: String) -> void:
	const HEIGHT := 62.0
	const GAP := 10.0
	var span := floorf((width - 2 * GAP) / 3.0)
	for i in range(members.size()):
		var member := members[i]
		var key := Data.member_key(member)
		var offset := Vector2((i % 3) * (span + GAP), floori(i / 3.0) * (HEIGHT + GAP))
		var rect := Rect2(origin + offset, Vector2(span, HEIGHT))
		var p := rect.position
		if key == selected:
			ui.draw_colored_polygon(UI.paper_outline(rect), Color("a55e223e"))
			ui.draw_line(p + Vector2(2, 6), p + Vector2(2, HEIGHT - 6), UI.GOLD, 2)
		elif not action.is_empty() and ui.hovered(rect):
			ui.draw_colored_polygon(UI.paper_outline(rect), Color("a55e2222"))
		view.creature_portrait(member.id, p + Vector2(26, 52), 0.54, Color.WHITE, member.awakened, ui)
		write_fitted(Data.member_name(member), p + Vector2(52, 8), span - 59, 15)
		var health := "Lv.%d · %d/%d" % [member.level, member.hp, Data.max_hp(member)]
		ui.write(health, p + Vector2(52, 31), ui.fitted_font_size(health, span - 59, 12), UI.MUTED)
		ui.pet_hp_bar(member, Rect2(p + Vector2(52, 49), Vector2(span - 59, 4)))
		ui.draw_line(p + Vector2(4, HEIGHT), rect.end - Vector2(4, 0), ROSTER_RULE)
		if not action.is_empty():
			ui.register(rect, action, game.member_index(key), false)

func write_fitted(value: String, pos: Vector2, width: float, preferred: int, color: Color = UI.TEXT) -> void:
	var measured: float = ui.bold.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, preferred).x
	var size := clampi(floori(preferred * width / maxf(1.0, measured)), 10, preferred)
	ui.write(value, pos, size, color, true)

func item_row(id: String, rect: Rect2, index: int, action: String, selected: bool, reason: String = "") -> void:
	if selected or ui.hovered(rect):
		ui.draw_texture_rect(PAPER_TAB, rect, false, Color.WHITE if selected else Color("f3d7b7b3"))
	else:
		ink_rule(rect.position + Vector2(3, rect.size.y), rect.size.x - 9)
	view.panels.item_icon(id, Rect2(rect.position + Vector2(8, 6), Vector2(35, 35)), ui)
	ui.write(Data.ITEMS[id].name, rect.position + Vector2(52, 9), 17, UI.TEXT, true)
	ui.right("×%d" % game.bag[id], Vector2(rect.end.x - 26, rect.position.y + 9), 16, UI.TEXT)
	if not reason.is_empty():
		ui.right(reason, Vector2(rect.end.x - 66, rect.position.y + 12), 13, UI.GOLD)
	ui.register(rect, action, index, false)

func item_use(in_book := false) -> void:
	var member: Dictionary = game.item_target()
	var id: String = game.pending_item
	var item: Dictionary = Data.ITEMS.get(id, {})
	var by_pet: bool = game.item_use_origin == game.State.CARRY
	var supply := id == "supply"
	var reason: String = game.item_blocker(id, game.bag_in_battle) if not item.is_empty() else ""
	prop(PRESCRIPTION, FOLDING_SLIP.grow(-7) if in_book else SLIP, Vector2(5, 8))
	var title := "给%s使用道具" % Data.member_name(member) if by_pet else "使用%s" % item.name
	write_fitted(title, Vector2(264, 158), 345, 25)
	ink_rule(Vector2(264, 194), 345)
	if not item.is_empty():
		ui.right("持有 ×%d" % game.bag[id], Vector2(1059, 162), 15, UI.MUTED)
	if by_pet:
		ui.write("选择道具", Vector2(263, 201), 15, UI.MUTED, true)
		for i in range(game.PET_ITEMS.size()):
			var option: String = game.PET_ITEMS[i]
			item_row(option, Rect2(154, 230 + i * 56, 456, 47), i, "pet_item", option == id, game.item_blocker(option, false))
	elif id == "meal":
		ui.write("作用对象 · 随身队伍", Vector2(263, 201), 15, UI.MUTED, true)
		draw_meal_team(Rect2(153, 230, 457, 269))
	elif id == "ball":
		view.panels.item_icon(id, Rect2(162, 232, 84, 84), ui)
		ui.text_block(item.desc, Vector2(262, 236), 340, 17)
	else:
		ui.write("使用对象", Vector2(263, 201), 15, UI.MUTED, true)
		roster(Vector2(153, 219), 457, Data.member_key(member), "" if game.bag_in_battle else "use_target", game.bag_in_battle, true)
	var after := {}
	if not item.is_empty() and reason.is_empty() and id != "meal":
		after = member.duplicate()
		Supplies.apply_item(id, after, [], {}, game.bag_in_battle)
	if supply:
		supply_preview(member, after, reason)
	elif id == "meal":
		view.panels.item_icon(id, Rect2(USE_PROFILE.position + Vector2(9, 12), Vector2(90, 90)), ui)
		ui.write(item.name, USE_PROFILE.position + Vector2(112, 25), 23, UI.TEXT, true)
		ink_rule(USE_PROFILE.position + Vector2(8, 111), USE_PROFILE.size.x - 14)
		ui.text_block(item.desc, USE_PROFILE.position + Vector2(9, 129), USE_PROFILE.size.x - 18, 17)
	else:
		ui.write("当前对象", Vector2(USE_PROFILE.position.x + 7, 178), 15, UI.MUTED, true)
		pet_profile(USE_PROFILE, member, after)
		if not item.is_empty() and reason.is_empty():
			var description_y := 271
			if id == "rank":
				ui.write("攻击力  %d → %d" % [Data.power(member), Data.power(after)], USE_PROFILE.position + Vector2(10, 230), 15, UI.GOLD, true)
				description_y = 256
			ui.text_block(item.desc, USE_PROFILE.position + Vector2(10, description_y), USE_PROFILE.size.x - 20, 15)
	if not reason.is_empty() and not supply:
		ui.write(reason, USE_PROFILE.position + Vector2(10, 253), 16, UI.GOLD, true)
	var footer := "选择道具后确认使用" if item.is_empty() else "消耗 %s ×1" % item.name
	if game.bag_in_battle:
		footer += "  ·  消耗一次行动"
	if not game.pack_notice.is_empty():
		footer = game.pack_notice
	var cancel_area := Rect2(757, 528, 114, 36)
	var confirm_area := Rect2(882, 528, 174, 36)
	if supply:
		ui.text_block(footer, Vector2(667, 453), 378, 14, UI.TEXT)
		cancel_area = Rect2(736, 507, 114, 42)
		confirm_area = Rect2(861, 507, 183, 42)
	else:
		ui.write(footer, Vector2(181, 537), 14, UI.TEXT)
	tag_button(cancel_area, "取消", "back", 0, false, game.pad.key("B", "Esc"))
	tag_button(confirm_area, "确认使用", "confirm_item", 0, true, game.pad.key("A", "Enter"), not item.is_empty() and reason.is_empty())

func supply_preview(member: Dictionary, after: Dictionary, reason: String) -> void:
	var cap := Data.max_hp(member)
	view.creature_portrait(member.id, Vector2(721, 279), 1.40, Color.WHITE, member.awakened, ui)
	write_fitted(Data.member_name(member), Vector2(784, 199), 259, 29)
	ui.write("Lv.%d · %s" % [member.level, member_role(member)], Vector2(786, 246), 16, UI.MUTED)
	ink_rule(Vector2(667, 293), 378)
	ui.write("当前体力", Vector2(667, 311), 15, UI.MUTED, true)
	ui.write("%d / %d" % [member.hp, cap], Vector2(667, 334), 27, UI.TEXT, true)
	var bar := Rect2(667, 381, 378, 10)
	if after.is_empty():
		ui.pet_hp_bar(member, bar)
		ui.write(reason, Vector2(667, 405), 16, UI.GOLD, true)
	else:
		ui.centered("→", Rect2(797, 330, 58, 44), 22, UI.MUTED)
		ui.write("用药后", Vector2(860, 311), 15, UI.MUTED, true)
		ui.write("%d / %d" % [after.hp, cap], Vector2(860, 334), 27, HEAL, true)
		draw_health_projection(bar, member, after)
		ui.write("每瓶最多恢复 %d 点体力" % Data.HEAL_AMOUNT, Vector2(667, 405), 14, UI.MUTED)
		ui.right("预计恢复 +%d" % (after.hp - member.hp), Vector2(1045, 405), 15, HEAL)
	ink_rule(Vector2(667, 439), 378)

func draw_meal_team(area: Rect2) -> void:
	var members: Array[Dictionary] = game.carried_members()
	for i in range(members.size()):
		var member := members[i]
		var rect := Rect2(area.position + Vector2(0, i * 82), Vector2(area.size.x, 75))
		ink_rule(rect.position + Vector2(0, rect.size.y), rect.size.x)
		view.creature_portrait(member.id, rect.position + Vector2(42, 64), 0.72, Color.WHITE, member.awakened, ui)
		ui.write("%s  Lv.%d" % [Data.member_name(member), member.level], rect.position + Vector2(86, 10), 16, UI.TEXT, true)
		var cap := Data.max_hp(member)
		var after := mini(cap, member.hp + Data.MEAL_RECOVERY)
		ui.write("体力  %d / %d → %d / %d" % [member.hp, cap, after, cap], rect.position + Vector2(86, 42), 15, UI.MUTED)

func pet_profile(rect: Rect2, member: Dictionary, after: Dictionary = {}) -> void:
	var p := rect.position
	var kind: String = Data.creature(member.id).type
	view.creature_portrait(member.id, p + Vector2(72, 98), 1.45, Color.WHITE, member.awakened, ui)
	write_fitted(Data.member_name(member), p + Vector2(147, 19), rect.size.x - 155, 29)
	ui.write("Lv.%d · %d 星 · %s" % [member.level, member.stars, member_role(member)], p + Vector2(148, 62), 16, UI.GOLD)
	ink_rule(p + Vector2(9, 108), rect.size.x - 18)
	var size := floorf((rect.size.x - 18.0) / 4.0)
	var stats := [
		["攻击力", str(Data.power(member)), 0],
		["速度", str(member.get("speed", "—")), 1],
		["属性", kind, {"纸": 2, "冷": 3, "热": 4}[kind]],
		["强化", "+%d" % member.rank, 5],
	]
	for i in range(stats.size()):
		var cell := p + Vector2(10 + i * size, 117)
		icon(stats[i][2], cell + Vector2(2, 3), UI.GOLD)
		ui.write(stats[i][0], cell + Vector2(22, 2), 13, UI.MUTED)
		ui.write(stats[i][1], cell + Vector2(3, 23), 20, UI.TEXT, true)
		if i > 0:
			ui.draw_line(cell, cell + Vector2(0, 48), RULE)
	ink_rule(p + Vector2(9, 176), rect.size.x - 18)
	var cap := Data.max_hp(member)
	icon(6, p + Vector2(10, 187), UI.GOLD)
	ui.write("体力 %d / %d" % [member.hp, cap], p + Vector2(30, 183), 16, UI.TEXT, true)
	ui.right(UI.health_label(member), Vector2(rect.end.x - 9, p.y + 185), 14, UI.health_ink(member))
	ui.pet_hp_bar(member, Rect2(p + Vector2(10, 210), Vector2(rect.size.x - 20, 7)))
	if not after.is_empty() and (after.hp != member.hp or Data.max_hp(after) != cap):
		heal_preview(Rect2(p + Vector2(10, 224), Vector2(rect.size.x - 20, 33)), member, after)

func member_role(member: Dictionary) -> String:
	var key := Data.member_key(member)
	if key == Data.member_key(game.active_member()):
		return "当前出战" if game.bag_in_battle else "领队"
	return "当前出战" if key in game.carried else "待出战"

func heal_preview(rect: Rect2, before: Dictionary, after: Dictionary) -> void:
	var cap := Data.max_hp(after)
	ui.write("用药后 %d / %d" % [after.hp, cap], rect.position, 14, UI.TEXT, true)
	ui.right("预计恢复 +%d" % maxi(0, after.hp - before.hp), Vector2(rect.end.x, rect.position.y), 14, HEAL)
	draw_health_projection(Rect2(rect.position + Vector2(0, 26), Vector2(rect.size.x, 8)), before, after)

func draw_health_projection(bar: Rect2, before: Dictionary, after: Dictionary) -> void:
	var cap := Data.max_hp(after)
	ui.draw_rect(bar, UI.LINE)
	var current := roundf(bar.size.x * float(mini(before.hp, after.hp)) / cap)
	var projected := roundf(bar.size.x * float(after.hp) / cap)
	ui.draw_rect(Rect2(bar.position, Vector2(current, bar.size.y)), UI.health_ink(before))
	ui.draw_rect(Rect2(bar.position + Vector2(current, 0), Vector2(projected - current, bar.size.y)), HEAL)
	for x in range(ceili(current), floori(projected - bar.size.y), 8):
		ui.draw_line(bar.position + Vector2(x, bar.size.y - 1), bar.position + Vector2(x + bar.size.y - 1, 0), HEAL.darkened(0.32), 1)

func icon(index: int, pos: Vector2, tint: Color) -> void:
	ui.draw_texture_rect_region(ICONS, Rect2(pos, Vector2(16, 16)), Rect2(index * 24, 0, 24, 24), tint)

func notice() -> void:
	if not game.pack_notice.is_empty():
		ui.text_block(game.pack_notice, Vector2(173, 518), 417, 14, UI.GOLD)
