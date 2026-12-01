extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")
const FieldArt = preload("res://scripts/tideward_field_art.gd")
const Stationery = preload("res://scripts/tideward_village_motion.gd")
const Reveal = preload("res://scripts/tideward_recruit_reveal.gd")
const LegendaryFoil = preload("res://scripts/tideward_legendary_foil.gd")
const Sunburst = preload("res://scripts/tideward_legendary_sunburst.gd")
const UI = preload("res://scripts/tideward_ui.gd")
const BACKDROP = preload("res://assets/generated/tideward/recruitment/guild-folio.webp")

const CARD := Rect2(424, 146, 240, 352)
const ACTION := Rect2(791, 550, 307, 51)
const CATALOG := Rect2(459, 546, 170, 35)
const BACK := Rect2(23, 23, 162, 38)
const STAGE_SKIP := Rect2(1069, 650, 170, 38)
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
var legendary_foil := LegendaryFoil.new()
var sunburst := Sunburst.new()

func _init(view: Node2D) -> void:
	ui = view
	game = view.game

func bounds(rect: Rect2) -> Rect2:
	return Rect2(origin + rect.position * scale_factor, rect.size * scale_factor)

func page_transform() -> void:
	ui.draw_set_transform(origin, 0, Vector2.ONE * scale_factor)

func backdrop(offset := Vector2.ZERO) -> void:
	var surface: Rect2 = ui.scene_bounds
	scale_factor = minf(surface.size.x / UI.SCREEN.size.x, surface.size.y / UI.SCREEN.size.y)
	origin = (surface.get_center() - UI.SCREEN.size * scale_factor / 2.0).round()
	ui.draw_rect(surface, Color("132b30"))
	if not offset.is_zero_approx():
		ui.draw_texture_rect(BACKDROP, bounds(UI.SCREEN).grow(9 * scale_factor), false)
		origin += offset * scale_factor
	ui.draw_texture_rect(BACKDROP, bounds(UI.SCREEN), false)

# During the turn the committed draw is held on the list until its face is visible.
func listed_pool(concealed: bool) -> Dictionary:
	var pool: Dictionary = game.draw_pool()
	if concealed:
		var group: Array = pool[Data.rarity(game.draw_result)]
		group.append(game.draw_result)
		group.sort_custom(func(a: String, b: String) -> bool: return Monsters.DRAW_ROSTER.find(a) < Monsters.DRAW_ROSTER.find(b))
	return pool

func draw() -> void:
	var style: Dictionary = game.draw_style()
	var age: float = game.clock - game.draw_started
	var reduced: bool = game.dialogue.reduced_motion
	if reduced and not style.is_empty():
		age = style.end + 1.0
	var offset := Vector2.ZERO if style.is_empty() or reduced else Reveal.shake(style, age)
	backdrop(offset)
	var turning: bool = game.drawing_card()
	var concealed: bool = not style.is_empty() and age < style.painted
	var pool := listed_pool(concealed)
	var available := 0
	for group: Array in pool.values():
		available += group.size()
	var revealed := not style.is_empty() and not concealed
	var blocked := ""
	if turning:
		blocked = "翻牌中"
		if age >= style.painted:
			blocked = "已落款"
		elif style.rank >= Reveal.EPIC and age >= style.portrait:
			blocked = "墨彩显影" if age >= style.paint else "墨影浮现"
	elif available == 0:
		blocked = "本册旅伴已集齐"
	elif game.coins < Data.DRAW_PRICE:
		blocked = "还差 %d 铜币" % (Data.DRAW_PRICE - game.coins)
	var curtain := 0.0 if style.is_empty() or reduced else Reveal.darkness(style, age)
	var on_stage := curtain > 0.0
	if not on_stage or age < Reveal.GOLD_BREAK:
		draw_card(style, age, blocked.is_empty())
	if curtain < 0.9999:
		page_transform()
		draw_register(pool, available, concealed)
		draw_actions(revealed, turning, blocked, on_stage)
	if on_stage:
		var spot := Sunburst.focus(age)
		var pivot := origin + card_center(spot) * scale_factor
		sunburst.draw(ui, ui.scene_bounds, pivot, scale_factor, age, curtain)
		if age > Reveal.CARD_RISE:
			draw_card(style, age, false, spot, Sunburst.card_zoom(age))
	if not style.is_empty():
		Reveal.banner(ui, origin, scale_factor, Data.rarity(game.draw_result), style, age, neutral_face)
	if on_stage:
		page_transform()
		stage_navigation(age)
	ui.draw_set_transform(Vector2.ZERO)
	ui.draw_menu_focus()

func stage_navigation(age: float) -> void:
	var opacity := lerpf(0.28, 0.83, smoothstep(Reveal.GOLD_BREAK, Reveal.CARD_RISE + 0.20, age))
	var skip_ink := CREAM if ui.hovered(bounds(STAGE_SKIP)) else Color(CREAM, opacity)
	var back_ink := CREAM if ui.hovered(bounds(BACK)) else Color(CREAM, opacity)
	ui.button_text(STAGE_SKIP, "直接揭晓", game.pad.key("Y", "空格"), skip_ink, false)
	ui.register(bounds(STAGE_SKIP), "skip_draw", 0, true)
	ui.button_text(BACK, "返回柜台", game.pad.key("B", "Esc"), back_ink, true)
	ui.register(bounds(BACK), "back", 0, false)

func draw_register(pool: Dictionary, available: int, concealed: bool) -> void:
	ui.centered("旅伴招募册", Rect2(762, 98, 366, 51), 39, INK, true)
	var message: String = game.draw_line
	ui.centered("每次招募一位未结识的 Lv.3 旅伴" if message.is_empty() else message, Rect2(751, 155, 389, 29), 16, FADED if message.is_empty() else Stationery.OXBLOOD)
	divider(203)
	ui.write("可招募旅伴", Vector2(767, 218), 22, INK, true)
	ui.right("%d / %d 种" % [available, Monsters.DRAW_ROSTER.size()], Vector2(1125, 222), 17, FADED)
	var y := 250.0
	var weight: int = game.draw_weight(pool)
	for rarity: String in Data.DRAW_WEIGHTS:
		var members: Array = pool[rarity]
		var rate := 0.0 if members.is_empty() else 100.0 * int(Data.DRAW_WEIGHTS[rarity]) / weight
		var accent: Color = UI.RARITY_INK[rarity]
		lozenge(Vector2(771, y + 12), 3.5, accent)
		ui.write(rarity, Vector2(785, y), 17, accent, true)
		ui.right("%.1f%%" % rate, Vector2(1126, y), 17, INK)
		var height := draw_names(members, Vector2(785, y + 25))
		y += 34.0 + height
	divider(492)
	var wallet: int = game.coins + (Data.DRAW_PRICE if concealed else 0)
	var value := "钱袋   %d 铜币" % wallet
	var width: float = ui.font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	var start := Vector2(945 - (width + 32) / 2.0, 510)
	ui.draw_texture_rect(Stationery.COIN, Rect2(start + Vector2(0, 2), Vector2(25, 25)), false)
	ui.write(value, start + Vector2(32, 1), 18, INK)

func draw_names(members: Array, at: Vector2) -> float:
	var line := ""
	var height := 0.0
	for id: String in members:
		var name: String = Data.creature(id).name
		var joined := name if line.is_empty() else line + "、" + name
		if not line.is_empty() and ui.font.get_string_size(joined, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x > 340:
			ui.write(line, at + Vector2(0, height), 15, FADED)
			height += 20
			line = name
		else:
			line = joined
	ui.write("已集齐" if line.is_empty() else line, at + Vector2(0, height), 15, FADED)
	return height + 20.0

func divider(y: float) -> void:
	ui.draw_line(Vector2(768, y), Vector2(934, y), Color("93734c8c"), 1)
	lozenge(Vector2(945, y), 3.5, Color("9b7442"))
	ui.draw_line(Vector2(956, y), Vector2(1125, y), Color("93734c8c"), 1)

func lozenge(at: Vector2, radius: float, color: Color) -> void:
	ui.draw_colored_polygon(PackedVector2Array([at + Vector2.UP * radius, at + Vector2.RIGHT * radius, at + Vector2.DOWN * radius, at + Vector2.LEFT * radius]), color)

static func card_center(spot: float) -> Vector2:
	return CARD.get_center().lerp(UI.SCREEN.get_center() + Vector2(0, -13), spot)

func draw_card(style: Dictionary, age: float, can_draw: bool, spot := 0.0, zoom := 1.0) -> void:
	var reduced: bool = game.dialogue.reduced_motion
	var has_card := not style.is_empty()
	var center := card_center(spot)
	var turn := 1.0
	var angle := 0.0
	if not reduced:
		if has_card:
			var travel := clampf(age / Reveal.DYE, 0, 1)
			center.y -= sin(travel * PI) * 21
			angle = -0.075 * sin(travel * TAU)
			turn = smoothstep(Reveal.EDGE, Reveal.DYE, age) if age >= Reveal.EDGE else 1.0 - smoothstep(0.055, Reveal.EDGE, age)
		else:
			center.y += sin(game.clock * 1.65) * 3.0
			angle = -0.018
		var entering := 1.0 - smoothstep(0.0, 0.32, game.clock - game.draw_opened_at)
		center.y += 25.0 * entering
		angle += 0.045 * entering
	var flip := Vector2(maxf(turn, 0.025), 1) * zoom
	var pivot := origin + center * scale_factor
	var face := Rect2(-CARD.size / 2.0, CARD.size)
	if has_card and spot == 0.0:
		page_transform()
		Reveal.flourishes(ui, center, style, age)
	ui.draw_set_transform(pivot + Vector2(5, 7) * scale_factor, angle, flip * scale_factor)
	ui.draw_texture_rect(Stationery.CARD_BACK, face, false, Color(0.04, 0.05, 0.04, 0.45))
	ui.draw_set_transform(pivot, angle, flip * scale_factor)
	if has_card and age >= Reveal.EDGE:
		ui.draw_texture_rect(Stationery.CARD_FACE, face, false)
		var dye := smoothstep(Reveal.DYE, Reveal.IMPACT, age)
		if dye > 0.0:
			if not neutral_face:
				var grain := Stationery.CARD_FACE.get_image()
				grain.convert(Image.FORMAT_RGBA8)
				grain.adjust_bcs(1.0, 1.0, 0.0)
				neutral_face = ImageTexture.create_from_image(grain)
			ui.draw_texture_rect(neutral_face, face, false, Color(style.tint, dye))
			if style.rank == Reveal.LEGEND:
				var travel := smoothstep(Reveal.DYE, style.end, age)
				legendary_foil.draw(ui, face, neutral_face, dye, travel)
		if age >= style.portrait:
			draw_portrait(game.draw_result, style, age)
	else:
		ui.draw_texture_rect(Stationery.CARD_BACK, face, false)
	page_transform()
	var hit := bounds(Transform2D(angle, center) * face)
	if can_draw and not has_card:
		ui.register(hit, "draw_partner", 0, false)
	elif has_card and not game.drawing_card():
		ui.register(hit, "draw_catalog", 0, false)

static func portrait_source(id: String, sheet: Image) -> Rect2i:
	var frame := Data.portrait_frame(id)
	@warning_ignore("integer_division")
	var cell := Rect2i(Vector2i(frame % 4, frame / 4) * FieldArt.PET_CELL, FieldArt.PET_CELL)
	var visible := sheet.get_region(cell).get_used_rect()
	return Rect2i(cell.position + visible.position, visible.size) if visible.has_area() else cell

func draw_portrait(id: String, style: Dictionary, age: float) -> void:
	var atlas: Texture2D = ui.creature_atlas(id)
	if not portrait_regions.has(id):
		var sheet := atlas.get_image()
		var sprite := portrait_source(id, sheet)
		var mask := Reveal.alpha_mask(sheet.get_region(sprite)) if style.rank >= Reveal.EPIC else null
		portrait_regions[id] = {"source": Rect2(sprite), "mask": mask}
	var source: Rect2 = portrait_regions[id].source
	var size := source.size * minf(162.0 / source.size.x, 148.0 / source.size.y)
	Reveal.paint_portrait(ui, atlas, source, portrait_regions[id].mask, Rect2(Vector2(0, -20) - size / 2.0, size), style, age)
	if age < style.painted:
		return
	var rarity := Data.rarity(id)
	var ink: Color = style.cloth.darkened(0.55)
	ui.centered(rarity, Rect2(-84, -143, 168, 29), 17, ink, true)
	var creature: Dictionary = Data.creature(id)
	var title_size := mini(28, floori(28.0 * 197.0 / maxf(1, ui.bold.get_string_size(creature.name, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x)))
	ui.centered(creature.name, Rect2(-105, 63, 210, 43), title_size, CARD_INK, true)
	var level: int = game.party[game.member_index(id)].level
	ui.centered("%s属性   ·   Lv.%d" % [creature.type, level], Rect2(-92, 108, 184, 28), 17, CARD_INK)

func draw_actions(revealed: bool, turning: bool, blocked: String, on_stage: bool) -> void:
	var enabled := blocked.is_empty()
	var fill := FOREST.lightened(0.13) if enabled and ui.hovered(bounds(ACTION)) else FOREST
	if not enabled:
		fill = Color("6d604c")
	var left := ACTION.position.x
	var right := ACTION.end.x
	var top := ACTION.position.y
	var bottom := ACTION.end.y
	var mid := ACTION.get_center().y
	ui.draw_colored_polygon(PackedVector2Array([Vector2(left, top), Vector2(right, top), Vector2(right - 8, mid), Vector2(right, bottom), Vector2(left, bottom), Vector2(left + 8, mid)]), fill)
	for y: float in [top + 4, bottom - 4]:
		ui.draw_line(Vector2(left + 8, y), Vector2(right - 8, y), Color(BRASS, 0.72), 1)
	var label := "翻一张   ·   %d 铜币" % Data.DRAW_PRICE if enabled else blocked
	ui.button_text(ACTION, label, game.pad.key("A", "1") if enabled else "", CREAM, true)
	if enabled:
		ui.register(bounds(ACTION), "draw_partner", 0, true)
	if turning and not revealed and not on_stage:
		ui.draw_rect(CATALOG, Color("26372ff0"))
		ui.button_text(CATALOG, "直接揭晓", game.pad.key("Y", "空格"), CREAM, false)
		ui.register(bounds(CATALOG), "skip_draw", 0, true)
	if revealed:
		var destination: String = game.recruit_destination(game.draw_result)
		ui.centered(destination, Rect2(384, 506, 320, 32), 16, CREAM, true)
		if not turning:
			ui.draw_rect(CATALOG, Color("263c35f4") if ui.hovered(bounds(CATALOG)) else Color("20302aeb"))
			ui.draw_line(CATALOG.position + Vector2(0, CATALOG.size.y), CATALOG.end, BRASS, 1)
			ui.centered("查看伙伴图鉴 ›", CATALOG, 16, CREAM, true)
			ui.register(bounds(CATALOG), "draw_catalog", 0, false)
	if on_stage:
		return
	var back_color := Color("2c3028ee") if ui.hovered(bounds(BACK)) else Color("211f1cee")
	ui.draw_rect(BACK, back_color)
	ui.draw_line(BACK.position + Vector2(0, BACK.size.y), BACK.end, BRASS, 1)
	ui.button_text(BACK, "返回柜台", game.pad.key("B", "Esc"), CREAM, true)
	ui.register(bounds(BACK), "back", 0, false)

