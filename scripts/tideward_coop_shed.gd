extends RefCounted

const UI = preload("res://scripts/tideward_ui.gd")
const Data = preload("res://scripts/tideward_data.gd")
const Coop = preload("res://scripts/tideward_coop.gd")
const Motion = preload("res://scripts/tideward_village_motion.gd")
const SHED = preload("res://assets/generated/tideward/map_kit/lighting_repaint/registered/ground/coop.png")
const NEST = preload("res://assets/generated/tideward/map_kit/lighting_repaint/objects/nest.png")
const NEST_PIXELS := Rect2(116, 232, 1302, 637)
const NEST_FRONT_Y := 588.0
const SPOTS := [344.0, 492.0, 640.0, 788.0, 936.0]
const WORKBENCH := Rect2(14, 435, 218, 192)
const BASKET := Rect2(992, 485, 130, 138)
const STUMP := Rect2(1123, 492, 145, 133)
const DOOR := Rect2(545, 611, 190, 109)
const EXIT_PLATE := Rect2(574, 665, 132, 34)
const SIGN := Rect2(20, 16, 244, 62)
const WALLET := Rect2(1020, 16, 240, 43)
const STRAW_LIGHT := Color("ffe3a1")
const BRASS := Color("be8b57")

var ui: Node2D
var game: Node
var area := UI.SCREEN
var zoom := 1.0
var targets: Array[Dictionary] = []

func _init(surface: Node2D) -> void:
	ui = surface
	game = ui.game

func draw() -> void:
	var viewport: Rect2 = ui.scene_bounds
	zoom = minf(viewport.size.x / UI.SCREEN.size.x, viewport.size.y / UI.SCREEN.size.y)
	var size := UI.SCREEN.size * zoom
	area = Rect2(viewport.get_center() - size / 2.0, size)
	targets.clear()
	if area.size != viewport.size:
		ui.draw_rect(viewport, Color("241810"))
	ui.draw_texture_rect(SHED, area, false)
	var stock: Dictionary = game.coop
	var time := Coop.now()
	var ready := Coop.ready_slots(stock, time)
	for slot in range(Coop.SLOT_COUNT):
		draw_nest(stock, slot, time, slot in ready)
	draw_tools(stock, ready.size())
	draw_sign(stock)
	draw_feedback(stock)
	draw_hint()

func point(local: Vector2) -> Vector2:
	return (area.position + local * zoom).round()

func region(local: Rect2) -> Rect2:
	return Rect2(point(local.position), point(local.end) - point(local.position))

func caption(value: String, at: Vector2, size: int, tint: Color = UI.BRIGHT, heavy: bool = false) -> void:
	ui.write(value, at + Vector2(1, 2), size, Color("25180fe8"), heavy)
	ui.write(value, at, size, tint, heavy)

func centered_caption(value: String, at: Vector2, size: int, tint: Color = UI.BRIGHT) -> void:
	var width: float = ui.font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	caption(value, at - Vector2(width / 2.0, 0), size, tint)

func target(local: Rect2, action: String, index: int, label: String, enabled: bool, primary: bool = false) -> void:
	var hit := region(local)
	targets.append({"rect": hit, "action": action, "index": index, "label": label, "enabled": enabled})
	if enabled:
		ui.register(hit, action, index, primary)

func bubble_at(slot: int) -> Rect2:
	return Rect2(SPOTS[slot] - 59.0, 303, 102, 31)

func draw_bubble(local: Rect2, words: String, ready: bool, highlighted: bool) -> void:
	var box := region(local)
	var fill := Color("ffe0a1") if ready else UI.PANEL
	if highlighted:
		fill = Color("fff2c5")
	var edge := Color("a76430") if ready else Color("8c674e")
	var tail := PackedVector2Array()
	var origin := Vector2(local.get_center().x, local.end.y)
	for offset in [Vector2(-7, -1), Vector2(7, -1), Vector2(7, 3), Vector2(4, 3), Vector2(4, 6), Vector2(1, 6), Vector2(1, 9), Vector2(-2, 9), Vector2(-2, 6), Vector2(-5, 6), Vector2(-5, 3), Vector2(-7, 3)]:
		tail.append(point(origin + offset))
	ui.panel(Rect2(box.position + Vector2(0, 3), box.size), Color("38241880"), Color.TRANSPARENT)
	ui.panel(box, fill, edge)
	ui.draw_colored_polygon(tail, fill)
	ui.draw_polyline(tail, edge, 1.0)
	ui.centered(words, box, roundi(15 * zoom), UI.TEXT, ready)

func draw_nest(stock: Dictionary, slot: int, time: int, ready: bool) -> void:
	var x: float = SPOTS[slot]
	var foot := point(Vector2(x, 421))
	var hit := Rect2(x - 59, 346, 118, 85)
	var unlocked: bool = slot < stock.slots
	var occupied: bool = unlocked and slot < stock.hens
	var nest := Rect2(x - 56, 366, 112, 55)
	ui.contact(foot, 94, zoom, 0.45 if unlocked else 0.30)
	var tint := Color("fff1d3") if unlocked else Color("8f7d63b8")
	if occupied:
		# Draw the straw in two pieces so the front rim covers the hen's feet.
		var back_height := NEST_FRONT_Y - NEST_PIXELS.position.y
		var split := nest.position.y + nest.size.y * back_height / NEST_PIXELS.size.y
		var back := Rect2(nest.position, Vector2(nest.size.x, split - nest.position.y))
		var back_pixels := Rect2(NEST_PIXELS.position, Vector2(NEST_PIXELS.size.x, back_height))
		ui.draw_texture_rect_region(NEST, region(back), back_pixels, tint)
		var mirror := slot % 2 == 1
		var frame := (int(game.clock * 1.8) + slot) % 2
		var hen_anchor := x if mirror else x - 16.0
		ui.sprite(ui.creature_atlas(Coop.HEN), frame, point(Vector2(hen_anchor, 409)), 1.03 * zoom, mirror, Color("fff0d5"))
		if ready:
			ui.sprite(ui.creature_atlas("naidan"), 0, point(Vector2(x + 25, 401)), 0.59 * zoom)
		var front := Rect2(nest.position.x, split, nest.size.x, nest.end.y - split)
		var front_pixels := Rect2(NEST_PIXELS.position.x, NEST_FRONT_Y, NEST_PIXELS.size.x, NEST_PIXELS.end.y - NEST_FRONT_Y)
		ui.draw_texture_rect_region(NEST, region(front), front_pixels, tint)
	else:
		ui.draw_texture_rect_region(NEST, region(nest), NEST_PIXELS, tint)
	var busy: bool = game.cracking_egg()
	if not unlocked:
		var next: bool = slot == stock.slots
		var price := Coop.upgrade_price(stock)
		var label := "扩建这窝 · %d 铜币" % price if next else "从左往右扩建鸡窝"
		target(hit, "coop_unlock", slot, label, next and not busy and game.coins >= price)
	elif ready:
		var bubble := bubble_at(slot)
		var take := hit.merge(bubble)
		var room: bool = stock.eggs < Data.MAX_STACK
		var available := room and not busy
		draw_bubble(bubble, "可取蛋", true, available and ui.hovered(region(take)))
		var label := "取这枚奶蛋" if available else ("奶蛋库存已满" if not room else "正在砸蛋，稍后取蛋")
		target(take, "coop_pick_nest", slot, label, available, true)
	elif Coop.is_laying(stock, slot, time):
		var remaining: int = stock.ready_at[slot] - time
		@warning_ignore("integer_division")
		var time_left := "剩余 %02d:%02d" % [remaining / 60, remaining % 60]
		draw_bubble(bubble_at(slot), time_left, false, false)
		target(hit, "coop_hurry_nest", slot, "催产这窝 · %d 铜币" % Coop.ACCELERATE_PRICE, not busy and game.coins >= Coop.ACCELERATE_PRICE)
	else:
		target(hit, "", slot, "等奶鸡入住", false)

func draw_tools(stock: Dictionary, ripe: int) -> void:
	var busy: bool = game.cracking_egg()
	var cost := Coop.upgrade_price(stock)
	var bench := "木工台 · 扩建鸡窝 %d 铜币 [1]" % cost if cost > 0 else "木工台 · 鸡窝已满级"
	target(WORKBENCH, "coop_unlock", 0, bench, cost > 0 and not busy and game.coins >= cost)
	var quantity := mini(ripe, Data.MAX_STACK - stock.eggs)
	var gather := "蛋筐 · 收取全部 ×%d [2]" % quantity if quantity > 0 else "蛋筐 · 暂无可取的奶蛋"
	if stock.eggs >= Data.MAX_STACK:
		gather = "蛋筐 · 奶蛋库存已满"
	target(BASKET, "coop_collect", 0, gather, quantity > 0 and not busy)
	var blocker: String = game.egg_blocker()
	target(STUMP, "coop_crack", 0, "木墩 · 砸一枚奶蛋 [3]" if blocker.is_empty() else "木墩 · " + blocker, blocker.is_empty())
	var foot := point(Vector2(1183, 528))
	if not game.coop_reward.is_empty():
		draw_hatching(foot)
	elif stock.eggs > 0:
		ui.sprite(ui.creature_atlas("naidan"), 0, foot, 0.83 * zoom, false, Color("fff4de"))
	var exit_plate := region(EXIT_PLATE)
	ui.hud_plate(exit_plate, false, ui.hovered(region(DOOR)))
	ui.button_text(exit_plate, "回村", game.pad.key("B", "Esc"), UI.BRIGHT, true)
	target(DOOR, "back", 0, "回归档村", true)

func draw_hatching(foot: Vector2) -> void:
	var elapsed: float = game.clock - game.egg_cracked_at
	var reduced: bool = game.dialogue.reduced_motion
	var atlas: Texture2D = ui.creature_atlas("naidan")
	ui.contact(foot, 43, zoom, 0.55)
	if not reduced and elapsed < 0.38:
		var windup := smoothstep(0.0, 0.38, elapsed)
		var lift := sin(windup * PI)
		ui.sprite(atlas, 0, foot - Vector2(0, 11 * lift * zoom), lerpf(0.85, 1.25, windup) * zoom, false, Color("fff2d7"), sin(windup * TAU * 1.3) * 0.18 * lift)
		return
	if not reduced and elapsed < 0.99:
		var p := clampf((elapsed - 0.38) / 0.61, 0.0, 1.0)
		for side in [-1, 1]:
			draw_shell(atlas, foot, side, p)
		for i in 9:
			var angle := -2.88 + i * 0.32
			var travel := Vector2(cos(angle), sin(angle)) * (20 + i % 3 * 11) * p
			travel.y += 40 * p * p - 20
			ui.draw_circle(foot + travel * zoom, (1.4 + i % 2) * zoom, Color(1, 0.82, 0.46, 1.0 - p))
	if not reduced and elapsed < game.DRAW_REVEAL_TIME:
		return
	var id: String = game.coop_reward
	var rise := 1.0 if reduced else smoothstep(game.DRAW_REVEAL_TIME, 0.85, elapsed)
	var bob := 0.0 if reduced else sin(rise * PI) * 13
	ui.sprite(ui.creature_atlas(id), 0 if reduced else int(game.clock * 2) % 2, foot - Vector2(0, bob * zoom), lerpf(0.65, 1.12, rise) * zoom)

func draw_shell(atlas: Texture2D, foot: Vector2, side: int, progress: float) -> void:
	# Both pieces sample the actual egg frame along the very same broken edge.
	var edge := PackedVector2Array([Vector2(58, 0), Vector2(58, 33), Vector2(64, 42), Vector2(54, 50), Vector2(62, 57), Vector2(56, 65), Vector2(60, 72), Vector2(60, 88)])
	var outer := 0.0 if side < 0 else 112.0
	edge.append(Vector2(outer, 88))
	edge.append(Vector2(outer, 0))
	var uv := PackedVector2Array()
	var points := PackedVector2Array()
	for p in edge:
		uv.append(p / atlas.get_size())
		points.append(p - Vector2(59, 75))
	var spread := ease(progress, 0.55)
	var offset := Vector2(side * 33 * spread, 10 * progress - sin(progress * PI) * 17)
	ui.draw_set_transform(foot + offset * zoom, side * spread * 0.64, Vector2.ONE * zoom * 1.25)
	ui.draw_polygon(points, PackedColorArray([Color(1, 0.96, 0.86, 1.0 - smoothstep(0.54, 1.0, progress))]), uv, atlas)
	ui.draw_set_transform(Vector2.ZERO)

func draw_sign(stock: Dictionary) -> void:
	ui.hud_plate(region(SIGN), false, game.coop_show_odds or ui.hovered(region(SIGN)))
	ui.draw_texture_rect_region(NEST, region(Rect2(31, 38, 33, 16)), NEST_PIXELS)
	ui.write("鸡窝", point(Vector2(72, 23)), roundi(20 * zoom), UI.BRIGHT, true)
	var odds_tab := region(Rect2(186, 25, 68, 24))
	ui.panel(odds_tab, Color("6a462c") if game.coop_show_odds else Color("2a1c13"), BRASS.darkened(0.20))
	ui.centered("砸蛋概率", odds_tab, roundi(13 * zoom), STRAW_LIGHT)
	var occupied := mini(stock.hens, stock.slots)
	var summary := "Lv.%d · %d 只入住" % [stock.slots, occupied]
	if stock.hens > occupied:
		summary += " · %d 只候位" % (stock.hens - occupied)
	ui.write(summary, point(Vector2(72, 51)), roundi(14 * zoom), STRAW_LIGHT)
	ui.hud_plate(region(WALLET))
	ui.centered("◆", region(Rect2(1030, 16, 20, 43)), roundi(15 * zoom), Color("edaa60"))
	ui.centered("%d 铜币" % game.coins, region(Rect2(1049, 16, 95, 43)), roundi(16 * zoom), UI.BRIGHT, true)
	ui.draw_line(point(Vector2(1146, 25)), point(Vector2(1146, 50)), BRASS.darkened(0.25))
	ui.sprite(ui.creature_atlas("naidan"), 0, point(Vector2(1164, 49)), 0.40 * zoom)
	ui.centered("奶蛋 ×%d" % stock.eggs, region(Rect2(1176, 16, 75, 43)), roundi(16 * zoom), UI.BRIGHT, true)
	if game.coop_show_odds:
		var weights := Coop.egg_weights(stock)
		var rates := PackedStringArray()
		for rarity in weights:
			rates.append("%s %d%%" % [rarity, weights[rarity]])
		var text := "  ·  ".join(rates)
		var size := roundi(14 * zoom)
		var width: float = ceilf(ui.font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) + 22 * zoom
		var odds := Rect2(point(Vector2(SIGN.position.x, SIGN.end.y + 7)), Vector2(width, 32 * zoom))
		ui.hud_plate(odds)
		ui.centered(text, odds, size, STRAW_LIGHT)
	target(SIGN, "coop_odds", 0, "查看砸蛋概率" if not game.coop_show_odds else "收起砸蛋概率", true, true)

func draw_feedback(stock: Dictionary) -> void:
	var line: String = game.coop_line
	if not game.coop_reward.is_empty():
		var age: float = game.clock - game.egg_cracked_at
		if age < game.DRAW_REVEAL_TIME and not game.dialogue.reduced_motion:
			return
		var id: String = game.coop_reward
		var lift := 0.0 if game.dialogue.reduced_motion else 7.0 * (1.0 - smoothstep(game.DRAW_REVEAL_TIME, 0.83, age))
		var slip := Rect2(753, 505 + lift, 334, 100)
		ui.draw_texture_rect(Motion.PARCHMENT, region(slip), false)
		var pos := slip.position + Vector2(47, 13)
		ui.write("融合后备" if game.egg_in_reserve else "新伙伴", point(pos), roundi(14 * zoom), Motion.OXBLOOD, true)
		ui.write("%s · %s" % [Data.creature(id).name, Data.rarity(id)], point(pos + Vector2(0, 20)), roundi(21 * zoom), Motion.INK, true)
		var destination: String = "一星后备 +1" if game.egg_in_reserve else ("Lv.3 · 加入随身队伍" if id in game.carried else "Lv.3 · 已收录到图鉴")
		ui.write(destination, point(pos + Vector2(0, 51)), roundi(15 * zoom), Motion.FADED)
		return
	if line.is_empty() and stock.hens == 0:
		line = "雾杉林南边的草场里能遇见奶鸡。"
	if not line.is_empty():
		var size := roundi(15 * zoom)
		var width: float = ceilf(ui.font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x) + 24 * zoom
		var box := Rect2(point(Vector2(640, 562)) - Vector2(roundf(width / 2), 0), Vector2(width, 30 * zoom))
		ui.hud_plate(box)
		ui.centered(line, box, size, Color("ffc9ab") if game.save_failed else UI.BRIGHT)

func draw_hint() -> void:
	var focus: Dictionary = {}
	if game.pad.active or ui.keyboard_focus:
		focus = game.pad.focused(ui.buttons, ui.focus_context())
	for entry in targets:
		var selected: bool = not focus.is_empty() and focus.action == entry.action and focus.index == entry.index
		if selected or (focus.is_empty() and ui.hovered(entry.rect)):
			var rect: Rect2 = entry.rect
			if entry.action == "coop_pick_nest" and entry.enabled:
				if selected:
					UI.paint_focus(ui, region(bubble_at(entry.index)))
				return
			if entry.action == "coop_odds" or entry.action == "back":
				if selected:
					var plate := rect if entry.action == "coop_odds" else region(EXIT_PLATE)
					UI.paint_focus(ui, plate)
				return
			var below: bool = entry.action in ["coop_hurry_nest", "coop_pick_nest"]
			var y := rect.end.y + 4 if below else rect.position.y - 26
			ui.map_label(entry.label, Vector2(rect.get_center().x, y), STRAW_LIGHT)
			return
