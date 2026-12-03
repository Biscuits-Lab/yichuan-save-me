extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")
const Stationery = preload("res://scripts/tideward_village_motion.gd")
const Reveal = preload("res://scripts/tideward_recruit_reveal.gd")
const Entrance = preload("res://scripts/tideward_recruit_entrance.gd")
const LegendaryFoil = preload("res://scripts/tideward_legendary_foil.gd")
const Sunburst = preload("res://scripts/tideward_legendary_sunburst.gd")
const UI = preload("res://scripts/tideward_ui.gd")
const BACKDROP = preload("res://assets/generated/tideward/recruitment/guild-folio.webp")
const RESULT_BACKDROP = preload("res://assets/generated/tideward/recruitment/guild-results-ledger.webp")

const CARD := Rect2(424, 146, 240, 352)
const ACTION := Rect2(791, 545, 307, 38)
const BATCH_ACTION := Rect2(791, 588, 307, 38)
const ACTION_STATUS := Rect2(768, 628, 355, 20)
const CATALOG := Rect2(459, 546, 170, 35)
const BACK := Rect2(23, 23, 162, 38)
const STAGE_SKIP := Rect2(1069, 650, 170, 38)
const STAGE_CARD := Vector2(258, 374)
const STAGE_CENTER := Vector2(640, 273)
const RAIL_CARD := Vector2(119, 172)
const BOOK_CARD := Vector2(136, 216)
const BOOK_TILT := [-0.038, 0.025, -0.026, 0.018, -0.022]
const BOOK_LEFT := Vector2(400, 353)
const BOOK_RIGHT := Vector2(879, 353)
const BOOK_BACK := Rect2(237, 574, 185, 54)
const BOOK_NEXT := Rect2(856, 574, 187, 54)
const INK := Color("3f2b21")
const FADED := Color("71503b")
const CREAM := Color("ffedc7")
const BRASS := Color("c49b54")
const FOREST := Color("25473d")
const CARD_INK := Color("241820")

var ui: Node2D
var game: Node
var origin := Vector2.ZERO
var scale_factor := 1.0
var portrait_regions := {}
var neutral_face: ImageTexture
var reveal := Reveal.new()
var entrance: Entrance
var legendary_foil := LegendaryFoil.new()
var sunburst := Sunburst.new()
var result_input_until := -INF

func _init(view: Node2D) -> void:
	ui = view
	game = view.game
	entrance = Entrance.new(view)

func bounds(rect: Rect2) -> Rect2:
	return Rect2(origin + rect.position * scale_factor, rect.size * scale_factor)

func page_transform() -> void:
	ui.draw_set_transform(origin, 0, Vector2.ONE * scale_factor)

func backdrop(texture: Texture2D = BACKDROP) -> void:
	var surface: Rect2 = ui.scene_bounds
	scale_factor = minf(surface.size.x / UI.SCREEN.size.x, surface.size.y / UI.SCREEN.size.y)
	origin = (surface.get_center() - UI.SCREEN.size * scale_factor / 2.0).round()
	ui.draw_rect(surface, Color("132b30"))
	ui.draw_texture_rect(texture, bounds(UI.SCREEN), false)

func draw() -> void:
	if game.draw_in_progress() and not game.dialogue.reduced_motion:
		draw_performance(game.clock - game.draw_started)
		return
	if not game.draw_batch_results.is_empty():
		draw_batch_page()
		return
	backdrop()
	page_transform()
	var id: String = game.draw_result
	var pool: Dictionary = game.draw_pool()
	var available: int = game.draw_count(pool)
	var single_blocker: String = game.draw_blocker(1, available)
	var batch_blocker: String = game.draw_blocker(Data.DRAW_BATCH_SIZE, available)
	var status := single_blocker if not single_blocker.is_empty() else ("五连 · " + batch_blocker if not batch_blocker.is_empty() else "")
	draw_folio_card(id, single_blocker.is_empty())
	draw_register(pool, available)
	draw_actions(id, single_blocker.is_empty(), batch_blocker.is_empty(), status)
	ui.draw_set_transform(Vector2.ZERO)
	ui.draw_menu_focus()

func stage_navigation() -> void:
	ui.draw_rect(STAGE_SKIP, Color("30291eeb"))
	ui.draw_line(Vector2(STAGE_SKIP.position.x, STAGE_SKIP.end.y), STAGE_SKIP.end, BRASS)
	ui.button_text(STAGE_SKIP, "直接揭晓", game.pad.key("Y", "空格"), CREAM, false)
	ui.register(bounds(STAGE_SKIP), "skip_draw", 0, true)
	draw_back()

func draw_register(pool: Dictionary, available: int) -> void:
	ui.centered("伙伴募集", Rect2(762, 98, 366, 51), 39, INK, true)
	var message: String = game.draw_line
	ui.centered("募集到的伙伴以 Lv.3 加入队伍" if message.is_empty() else message, Rect2(751, 150, 389, 27), 16, FADED if message.is_empty() else Stationery.OXBLOOD)
	divider(186)
	ui.write("可募集伙伴", Vector2(767, 193), 21, INK, true)
	ui.right("%d / %d 种" % [available, Monsters.DRAW_ROSTER.size()], Vector2(1125, 197), 16, FADED)
	var y := 225.0
	var weight: int = game.draw_weight(pool)
	for rarity: String in Data.DRAW_WEIGHTS:
		var members: Array = pool[rarity]
		var rate := 0.0 if members.is_empty() else 100.0 * int(Data.DRAW_WEIGHTS[rarity]) / weight
		var accent: Color = UI.RARITY_INK[rarity]
		lozenge(Vector2(771, y + 9), 3.0, accent)
		ui.write(rarity, Vector2(785, y), 15, accent, true)
		ui.right("%.1f%%" % rate, Vector2(1126, y), 15, INK)
		var height := draw_names(members, Vector2(785, y + 19))
		y += 24.0 + height
	divider(492)
	var wallet: int = game.coins
	var value := "钱袋   %d 铜币" % wallet
	var width: float = ui.font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var start := Vector2(945 - (width + 32) / 2.0, 510)
	ui.draw_texture_rect(Stationery.COIN, Rect2(start + Vector2(0, 2), Vector2(25, 25)), false)
	ui.write(value, start + Vector2(32, 1), 18, INK)

func draw_names(members: Array, at: Vector2) -> float:
	const NAME_SIZE := 13
	const LINE_HEIGHT := 16.0
	var line := ""
	var height := 0.0
	for id: String in members:
		var name: String = Data.creature(id).name
		var joined := name if line.is_empty() else line + "、" + name
		if not line.is_empty() and ui.font.get_string_size(joined, HORIZONTAL_ALIGNMENT_LEFT, -1, NAME_SIZE).x > 340:
			ui.write(line, at + Vector2(0, height), NAME_SIZE, FADED)
			height += LINE_HEIGHT
			line = name
		else:
			line = joined
	ui.write("已集齐" if line.is_empty() else line, at + Vector2(0, height), NAME_SIZE, FADED)
	return height + LINE_HEIGHT

func divider(y: float) -> void:
	ui.draw_line(Vector2(768, y), Vector2(934, y), Color("93734c8c"), 1)
	lozenge(Vector2(945, y), 3.5, Color("9b7442"))
	ui.draw_line(Vector2(956, y), Vector2(1125, y), Color("93734c8c"), 1)

func lozenge(at: Vector2, radius: float, color: Color) -> void:
	ui.draw_colored_polygon(PackedVector2Array([at + Vector2.UP * radius, at + Vector2.RIGHT * radius, at + Vector2.DOWN * radius, at + Vector2.LEFT * radius]), color)

func draw_folio_card(id: String, can_draw: bool) -> void:
	if id.is_empty():
		var at := CARD
		if not game.dialogue.reduced_motion:
			at.position.y += sin(game.clock * 1.65) * 3.0 + 25.0 * (1.0 - smoothstep(0.0, 0.32, game.clock - game.draw_opened_at))
		ui.draw_texture_rect(Stationery.CARD_BACK, at, false)
		if can_draw:
			ui.register(bounds(at), "draw_partner", 0, false)
		return
	var style: Dictionary = Reveal.STYLES[Data.rarity(id)]
	draw_show_card(id, style, float(style.end), CARD.get_center(), CARD.size, 0.0)
	page_transform()
	if not game.drawing_card():
		ui.register(bounds(CARD), "draw_catalog", 0, false)

func rail_box(index: int, count: int) -> Rect2:
	var center := Vector2(640.0 + (index - (count - 1) * 0.5) * 214.0, 578)
	return Rect2(center - RAIL_CARD / 2.0, RAIL_CARD)

func batch_box(index: int, count: int) -> Rect2:
	var left_count := floori(count * 0.5)
	var on_left := index < left_count
	var page_count := left_count if on_left else count - left_count
	var column := index if on_left else index - left_count
	var center := BOOK_LEFT if on_left else BOOK_RIGHT
	var spacing := 164.0 if on_left else 146.0
	center.x += (column - (page_count - 1) * 0.5) * spacing
	center.y += sin(index * 2.4) * 4.0
	return Rect2(center - BOOK_CARD / 2.0, BOOK_CARD)

func draw_performance(age: float) -> void:
	backdrop()
	var count := reveal.clips.size()
	var sample := reveal.sample(age)
	var active := int(sample.get("index", -1))
	var clip: Dictionary = reveal.clips[active] if active >= 0 else {}
	var local := float(sample.get("card_age", 0.0))
	var curtain := Reveal.darkness(clip.style, local) if not clip.is_empty() else 0.0
	if curtain > 0.0:
		sunburst.draw(ui, bounds(UI.SCREEN), origin + STAGE_CENTER * scale_factor, scale_factor, local, curtain)
	var settled := smoothstep(reveal.cards_end, reveal.duration, age) if count > 1 else 0.0
	if settled > 0.0:
		ui.draw_texture_rect(RESULT_BACKDROP, bounds(UI.SCREEN), false, Color(Color.WHITE, settled))
	page_transform()
	var known := 0
	for index in count:
		var item := reveal.clips[index]
		var box := rail_box(index, count)
		var shown := age >= float(item.start) + float(item.entrance_time) + float(item.style.painted)
		known += int(shown)
		if index == active:
			if count > 1:
				ui.draw_rect(box.grow(-3), Color("c9ae7648"), false, 1.5)
			continue
		if age >= float(item.end):
			if settled > 0:
				var target := batch_box(index, count)
				box = Rect2(box.position.lerp(target.position, settled), box.size.lerp(target.size, settled))
				draw_book_card(item.id, box, index, settled)
			else:
				draw_result_card(item.id, box, false)
		else:
			var laid := smoothstep(index * 0.073, index * 0.073 + 0.34, age)
			var rest := box.position
			box.position = Vector2(640 - box.size.x / 2, rest.y - 115).lerp(rest, laid)
			box.position.y -= sin(laid * PI) * 19.0
			ui.draw_texture_rect(Stationery.CARD_BACK, box, false, Color(Color.WHITE, laid))
	if not clip.is_empty():
		var initial := CARD if count == 1 else rail_box(active, count)
		var style: Dictionary = clip.style
		var rising := smoothstep(0.0, Reveal.LIFT, local)
		var landing := smoothstep(style.leave, style.end, local)
		var travel := rising * (1.0 - landing)
		var suspended := Entrance.envelope(local, 0.16, Reveal.LIFT, Reveal.flip_start(style), Reveal.flip_start(style) + 0.075)
		var center := initial.get_center().lerp(STAGE_CENTER, travel)
		center.y -= 8.0 * sin(rising * PI) + (5.0 + 3.4 * sin((local - Reveal.LIFT) * 9.0)) * suspended
		center += Reveal.shake(style, local)
		var growth := 0.10 if style.rank == Reveal.LEGEND else 0.035 * (int(style.rank) - 1)
		var size := initial.size.lerp(STAGE_CARD * (1.0 + growth * smoothstep(Reveal.flip_start(style), Reveal.flip_start(style) + 0.35, local)), travel)
		Reveal.flourishes(ui, center, style, local)
		draw_show_card(clip.id, style, local, center, size, 0.024 * suspended * sin(local * 8.0))
	page_transform()
	var heading := "第 %d 张" % (active + 1) if active >= 0 else "五连募集"
	ui.write(heading if count > 1 else "伙伴募集", Vector2(226, 31), 24, CREAM, true)
	if count > 1:
		ui.right("%d / %d" % [known, count], Vector2(1224, 35), 21, CREAM)
	var entrance_age := float(sample.get("entrance_age", -1.0))
	if entrance_age >= 0.0:
		entrance.draw(bounds(UI.SCREEN), clip.id, entrance_age)
	page_transform()
	stage_navigation()
	ui.draw_set_transform(Vector2.ZERO)
	ui.draw_menu_focus()

func grain() -> Texture2D:
	if not neutral_face:
		var texture := Stationery.CARD_FACE.get_image()
		texture.convert(Image.FORMAT_RGBA8)
		texture.adjust_bcs(1.0, 1.0, 0.0)
		neutral_face = ImageTexture.create_from_image(texture)
	return neutral_face

func draw_show_card(id: String, style: Dictionary, age: float, center: Vector2, size: Vector2, angle: float) -> void:
	var flip := smoothstep(Reveal.flip_start(style), Reveal.flip_start(style) + Reveal.FLIP, age)
	var stretch := Vector2(maxf(absf(cos(flip * PI)), 0.025), 1.0) * size / CARD.size
	var face := Rect2(-CARD.size / 2.0, CARD.size)
	var pivot := origin + center * scale_factor
	ui.draw_set_transform(pivot + Vector2(5, 7) * scale_factor, angle, stretch * scale_factor)
	ui.draw_texture_rect(Stationery.CARD_BACK, face, false, Color(0.04, 0.05, 0.04, 0.45))
	ui.draw_set_transform(pivot, angle, stretch * scale_factor)
	if flip < 0.5:
		ui.draw_texture_rect(Stationery.CARD_BACK, face, false)
		return
	ui.draw_texture_rect(Stationery.CARD_FACE, face, false)
	var dye := smoothstep(Reveal.flip_start(style) + Reveal.FLIP, float(style.impact) + 0.14, age)
	if dye > 0:
		ui.draw_texture_rect(grain(), face, false, Color(style.tint, dye * 0.78))
		if style.rank == Reveal.LEGEND:
			var travel := smoothstep(Reveal.GOLD_BREAK, style.leave, age)
			legendary_foil.draw(ui, face, grain(), dye, travel)
	draw_rank(Data.rarity(id), style, age)
	if age >= float(style.portrait):
		draw_portrait(id, style, age)

func draw_rank(rarity: String, style: Dictionary, age: float) -> void:
	var landed := smoothstep(style.stamp, float(style.stamp) + 0.11, age)
	if landed <= 0:
		return
	var badge := Rect2(-100, -145 + 8 * (1 - landed), 142, 31)
	ui.draw_rect(badge, Color(style.cloth, landed * 0.97))
	ui.draw_rect(badge, Color(style.light, landed * 0.71), false, 1)
	ui.write(rarity, badge.position + Vector2(8, 4), 16, Color(CREAM, landed), true)
	for i in int(style.rank):
		Reveal.star(ui, badge.position + Vector2(64 + i * 14, 15), 5, Color(style.light, landed))

static func portrait_source(id: String, sheet: Image) -> Rect2i:
	return Entrance.portrait_region(sheet, Data.portrait_frame(id))

func portrait_region(id: String, atlas: Texture2D) -> Dictionary:
	if not portrait_regions.has(id):
		var sheet := atlas.get_image()
		var sprite := portrait_source(id, sheet)
		var mask := Reveal.alpha_mask(sheet.get_region(sprite)) if Data.rarity(id) in ["史诗", "传说"] else null
		portrait_regions[id] = {"source": Rect2(sprite), "mask": mask}
	return portrait_regions[id]

func draw_portrait(id: String, style: Dictionary, age: float) -> void:
	var atlas: Texture2D = ui.creature_atlas(id)
	var portrait := portrait_region(id, atlas)
	var source: Rect2 = portrait.source
	var size := source.size * minf(162.0 / source.size.x, 148.0 / source.size.y)
	Reveal.paint_portrait(ui, atlas, source, portrait.mask, Rect2(Vector2(0, -20) - size / 2.0, size), style, age)
	if age < style.painted:
		return
	var creature: Dictionary = Data.creature(id)
	var title_size := mini(28, floori(28.0 * 197.0 / maxf(1, ui.bold.get_string_size(creature.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x)))
	ui.centered(creature.name, Rect2(-105, 63, 210, 43), title_size, CARD_INK, true)
	var level: int = game.party[game.member_index(id)].level
	ui.centered("%s属性   ·   Lv.%d" % [creature.type, level], Rect2(-92, 108, 184, 28), 17, CARD_INK)

func folio_button(rect: Rect2, label: String, action: String, key: String, primary: bool, enabled := true) -> void:
	var fill := FOREST.lightened(0.13) if enabled and ui.hovered(bounds(rect)) else FOREST
	if not enabled:
		fill = Color("6d604c")
	var left := rect.position.x
	var right := rect.end.x
	var top := rect.position.y
	var bottom := rect.end.y
	var mid := rect.get_center().y
	ui.draw_colored_polygon(PackedVector2Array([Vector2(left, top), Vector2(right, top), Vector2(right - 8, mid), Vector2(right, bottom), Vector2(left, bottom), Vector2(left + 8, mid)]), fill)
	for y: float in [top + 4, bottom - 4]:
		ui.draw_line(Vector2(left + 8, y), Vector2(right - 8, y), Color(BRASS, 0.72), 1)
	ui.button_text(rect, label, key if enabled else "", CREAM, true)
	if enabled:
		ui.register(bounds(rect), action, 0, primary)

func draw_actions(id: String, can_single: bool, can_batch: bool, status: String) -> void:
	var locked: bool = game.drawing_card()
	folio_button(ACTION, "募集 1 次 · %d 铜币" % Data.DRAW_PRICE, "draw_partner", game.pad.key("A", "1"), true, not locked and can_single)
	folio_button(BATCH_ACTION, "募集 %d 次 · %d 铜币" % [Data.DRAW_BATCH_SIZE, Data.DRAW_BATCH_SIZE * Data.DRAW_PRICE], "draw_five", game.pad.key("", str(Data.DRAW_BATCH_SIZE)), false, not locked and can_batch)
	if not status.is_empty():
		ui.centered(status, ACTION_STATUS, 14, FADED, true)
	if not id.is_empty():
		var destination: String = game.recruit_destination(id)
		ui.centered(destination, Rect2(384, 506, 320, 32), 16, CREAM, true)
		if not locked:
			ui.draw_rect(CATALOG, Color("263c35f4") if ui.hovered(bounds(CATALOG)) else Color("20302aeb"))
			ui.draw_line(CATALOG.position + Vector2(0, CATALOG.size.y), CATALOG.end, BRASS, 1)
			ui.centered("查看伙伴图鉴 ›", CATALOG, 16, CREAM, true)
			ui.register(bounds(CATALOG), "draw_catalog", 0, false)
	draw_back()

func draw_back() -> void:
	var back_color := Color("2c3028ee") if ui.hovered(bounds(BACK)) else Color("211f1cee")
	ui.draw_rect(BACK, back_color)
	ui.draw_line(BACK.position + Vector2(0, BACK.size.y), BACK.end, BRASS, 1)
	ui.button_text(BACK, "返回柜台", game.pad.key("B", "Esc"), CREAM, true)
	ui.register(bounds(BACK), "back", 0, false)

func draw_batch_page() -> void:
	backdrop(RESULT_BACKDROP)
	page_transform()
	var count: int = game.draw_batch_results.size()
	var locked: bool = game.drawing_card()
	var hits: Array[Rect2] = []
	for i in count:
		# Cover the rotated card and the small lift on focus without covering a neighbor.
		var hit := bounds(batch_box(i, count).grow_individual(5, 8, 5, 4))
		hits.append(hit)
		if not locked:
			ui.register(hit, "draw_catalog", i, false)
	ui.register(bounds(BOOK_BACK), "back", 0, false)
	if not locked:
		ui.register(bounds(BOOK_NEXT), "continue_recruitment", 0, true)
		if result_input_until != game.draw_input_until:
			# A new batch starts on the continue bookmark.
			result_input_until = game.draw_input_until
			game.pad.focus_context = ""
	var focus: Dictionary = {}
	if not locked and (game.pad.active or ui.keyboard_focus):
		focus = game.pad.focused(ui.buttons, ui.focus_context())
	var action: String = focus.get("action", "")
	for i in count:
		var id: String = game.draw_batch_results[i]
		var highlighted: bool = not locked and (ui.hovered(hits[i]) or (action == "draw_catalog" and focus.index == i))
		draw_book_card(id, batch_box(i, count), i, 1.0, highlighted)

	ui.centered("旅伴名册", Rect2(240, 152, 320, 64), 38, INK, true)
	ui.centered("选择卡牌可查看图鉴", Rect2(242, 486, 316, 34), 17, FADED)
	var wallet := "钱袋  %d 铜币" % game.coins
	var width: float = ui.font.get_string_size(wallet, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
	var at := Vector2(BOOK_RIGHT.x - (width + 34) / 2.0, 175)
	ui.draw_texture_rect(Stationery.COIN, Rect2(at, Vector2(27, 27)), false)
	ui.write(wallet, at + Vector2(34, 0), 20, INK)
	bookmark(BOOK_BACK, "返回柜台", game.pad.key("B", "Esc"), true, action == "back")
	var continuing := action == "continue_recruitment"
	var key: String = game.pad.key("A", "回车") if continuing else ""
	bookmark(BOOK_NEXT, "继续募集", key, not locked, continuing)
	ui.draw_set_transform(Vector2.ZERO)

func bookmark(rect: Rect2, label: String, key: String, enabled: bool, focused: bool) -> void:
	var highlighted: bool = enabled and (focused or ui.hovered(bounds(rect)))
	var color := CREAM.lightened(0.32) if highlighted else (CREAM if enabled else Color("d8c2a28c"))
	ui.centered(label if key.is_empty() else "%s  ·  %s" % [label, key], rect, 17, color, true)
	if highlighted:
		var underline := rect.get_center() + Vector2(0, 13)
		ui.draw_line(underline - Vector2(39, 0), underline + Vector2(39, 0), BRASS, 1.5)

func draw_book_card(id: String, box: Rect2, index: int, settled: float, highlighted := false) -> void:
	var angle := float(BOOK_TILT[index % BOOK_TILT.size()]) * settled
	var center := box.get_center()
	if highlighted and not game.dialogue.reduced_motion:
		center.y -= 5.0
	var card := Rect2(-box.size / 2.0, box.size)
	ui.draw_set_transform(origin + (box.get_center() + Vector2(3, 5)) * scale_factor, angle, Vector2.ONE * scale_factor)
	ui.draw_texture_rect(Stationery.CARD_FACE, card, false, Color(0.22, 0.12, 0.06, 0.31 * settled))
	ui.draw_set_transform(origin + center * scale_factor, angle, Vector2.ONE * scale_factor)
	draw_result_card(id, card, settled > 0.78)
	if highlighted:
		var mark := Vector2(0, card.end.y + 8)
		ui.draw_line(mark - Vector2(17, 0), mark + Vector2(17, 0), BRASS.darkened(0.24), 2.0)
	page_transform()

func draw_result_card(id: String, card: Rect2, details: bool) -> void:
	var creature: Dictionary = Data.creature(id)
	var rarity := Data.rarity(id)
	var accent: Color = UI.RARITY_INK[rarity]
	var style: Dictionary = Reveal.STYLES[rarity]
	var factor := card.size.y / 279.0
	ui.draw_texture_rect(Stationery.CARD_FACE, card, false)
	ui.draw_texture_rect(grain(), card, false, Color(style.tint, 0.57))
	var badge := Rect2(Vector2(card.get_center().x - 51 * factor, card.position.y + 22 * factor), Vector2(102, 28) * factor)
	if not details:
		ui.panel(badge, UI.RARITY_PAPER[rarity], accent.lightened(0.35))
	ui.centered(rarity, badge, maxi(12, roundi((18 if details else 16) * factor)), accent, true)
	var atlas: Texture2D = ui.creature_atlas(id)
	var source: Rect2 = portrait_region(id, atlas).source
	var size := source.size * minf((card.size.x - 34 * factor) / source.size.x, 127.0 * factor / source.size.y)
	var center := Vector2(card.get_center().x, card.position.y + 121 * factor)
	ui.draw_texture_rect_region(atlas, Rect2(center - size / 2, size), source)
	var name_area := Rect2(card.position + Vector2(12, 189 if details else 211) * factor, Vector2(card.size.x - 24 * factor, 35 * factor))
	var nominal := roundi(23 * factor)
	var font_size: int = ui.fitted_font_size(creature.name, name_area.size.x, nominal, true)
	ui.centered(creature.name, name_area, font_size, CARD_INK, true)
	if details:
		var member: Dictionary = game.party[game.member_index(id)]
		var stats := "%s · Lv.%d" % [creature.type, member.level]
		var line := Rect2(card.position + Vector2(10, 225) * factor, Vector2(card.size.x - 20 * factor, 26 * factor))
		ui.centered(stats, line, ui.fitted_font_size(stats, line.size.x, 14), INK)

