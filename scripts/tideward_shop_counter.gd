extends RefCounted

const Motion = preload("res://scripts/tideward_village_motion.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Farm = preload("res://scripts/tideward_farm.gd")
const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const WARES = preload("res://assets/generated/tideward/village_stationery/atang-wares.png")
const WARE_CELLS := {"ball": 0, "supply": 1, "boost": 2, "level": 3, "rank": 4, "meal": 5, "soda": 6, "seed": 7}
const ELEMENT := "ShopCounter"
const WARM := Color("ffedc1")
const DARK := Color("392515")
const TILL := Vector2(0.875, 0.41)
const CLERK := Vector2(0.558, 0.255)
const CUSTOMER := Vector2(0.692, 0.595)
const BOOK := Rect2(0.235, 0.174, 0.256, 0.451)
# Width of the open ledger on the counter, in the same units as the player.
const FIELD_BOOK_WIDTH := 15.0

var ui: Node2D
var game: Node
var desk := Rect2()
var blend := 0.0
var last_clock := 0.0
var was_serving := false
var crop := 0
var hint := ""

func _init(view: Node2D) -> void:
	ui = view
	game = view.game

func serving() -> bool:
	return game.room_id == Rooms.STORE and game.state in [game.State.SHOP, game.State.FARM_TRADE]

# Project the same authored fixture that the player can walk up to.
func frame(normal: Rect2) -> Rect2:
	if blend <= 0:
		return normal
	var bounds: Rect2 = World.layout(game.location, Rooms.STORE).elements[ELEMENT].bounds
	var aspect: Vector2 = ui.scene_bounds.size
	var size := aspect / minf(aspect.x / 283.0, aspect.y / 154.0)
	var center := bounds.position + bounds.size * Vector2(0.5, 0.40)
	var t := smoothstep(0.0, 1.0, blend)
	return Rect2(normal.get_center().lerp(center, t) - normal.size.lerp(size, t) / 2, normal.size.lerp(size, t))

static func service_distance(bounds: Rect2, point: Vector2) -> float:
	var left := Vector2(bounds.position.x + 8, bounds.end.y + 4)
	var right := Vector2(bounds.end.x - 8, left.y)
	return point.distance_to(Geometry2D.get_closest_point_to_segment(point, left, right))

func advance() -> void:
	var active := serving()
	var dt := clampf(game.clock - last_clock, 0.0, 0.08)
	last_clock = game.clock
	desk = Rect2()
	hint = ""
	if game.room_id == Rooms.STORE and (game.state == game.State.DRAW or (game.state == game.State.TEAM and game.menu_origin == game.State.DRAW)):
		# The player resumes service on the same side of the counter after closing the folio.
		blend = 1.0
		return
	if active and not was_serving:
		crop = 0
	was_serving = active
	var target := 1.0 if active else 0.0
	if game.room_id != Rooms.STORE or game.state not in [game.State.EXPLORE, game.State.SHOP, game.State.FARM_TRADE]:
		blend = 0.0
	else:
		blend = target if game.dialogue.reduced_motion else move_toward(blend, target, dt / 0.40)

func point(at: Vector2) -> Vector2:
	return desk.position + desk.size * at

func area(box: Rect2) -> Rect2:
	return Rect2(point(box.position), desk.size * box.size)

func stamp(texture: Texture2D, box: Rect2, tint := Color.WHITE) -> void:
	ui.draw_texture_rect(texture, box, false, tint)

func text(value: String, box: Rect2, size: int, color: Color, strong := false) -> void:
	ui.centered(value, box, maxi(8, roundi(size * desk.size.x / 920.0)), color, strong)

func ink(value: String, box: Rect2, size: int, color: Color) -> void:
	text(value, area(box), size, color, true)

func carved(value: String, box: Rect2, size: int, enabled := true) -> void:
	var bounds := area(box)
	text(value, Rect2(bounds.position + Vector2(1, 2), bounds.size), size, DARK, true)
	text(value, bounds, size, WARM if enabled else Color("d4bd93"), true)

func hot(box: Rect2, action: String, index := 0, primary := false) -> void:
	ui.register(area(box), action, index, primary)

func handoff_phase() -> float:
	if not serving() or game.dialogue.reduced_motion:
		return 1.0
	var elapsed := 1.0
	if not game.village_fx.receipt.is_empty():
		elapsed = game.clock - float(game.village_fx.receipt.time)
	return clampf(elapsed / 0.64, 0.0, 1.0)

func ledger_rect(counter_width: float) -> Rect2:
	var field_scale := FIELD_BOOK_WIDTH / (counter_width * BOOK.size.x)
	# Page text and its hit target become active halfway through the camera move.
	var book_size := BOOK.size * lerpf(field_scale, 1.0, smoothstep(0.0, 0.5, blend))
	return Rect2(BOOK.get_center() - book_size / 2.0, book_size)

func draw_objects(bounds: Rect2) -> void:
	desk = Rect2(ui.map_point(bounds.position), bounds.size * ui.scene_bounds.size / ui.field_camera.size)
	stamp(Motion.LEDGER, area(ledger_rect(bounds.size.x)))
	var live := serving()
	var receipt: Dictionary = game.village_fx.receipt if live else {}
	draw_money(receipt)
	draw_goods(live, receipt)
	if live and blend >= 0.50:
		draw_pages(receipt)
		match game.state:
			game.State.SHOP: hint = goods_controls()
			game.State.FARM_TRADE: hint = farm_controls()

func coin(at: Vector2, span: float, height: float, opacity := 1.0) -> void:
	var size := Vector2(span, height) * desk.size.x
	stamp(Motion.COIN, Rect2(point(at) - size / 2, size), Color(1, 0.94, 0.81, opacity))

func draw_money(receipt: Dictionary) -> void:
	coin(TILL + Vector2(-0.014, 0.002), 0.025, 0.017)
	coin(TILL + Vector2(0.007, -0.012), 0.027, 0.018)
	if receipt.is_empty():
		return
	var age: float = game.clock - float(receipt.time)
	if game.dialogue.reduced_motion or age >= 0.93:
		return
	var receiving := int(receipt.coins) > int(receipt.from_coins)
	var pocket := Vector2(0.745, 0.60)
	for i in 3:
		var t := clampf((age - 0.11 - i * 0.075) / 0.34, 0, 1)
		if t <= 0:
			continue
		var p := smoothstep(0, 1, t)
		var at := TILL.lerp(pocket, p) if receiving else pocket.lerp(TILL, p)
		at += Vector2((i - 1) * 0.010, -sin(t * PI) * 0.127 + i * 0.008)
		coin(at, 0.031, lerpf(0.012, 0.025, absf(cos(t * TAU))), 1.0 - smoothstep(0.71, 0.93, age))

func ware(id: String, box: Rect2) -> void:
	var cell: int = WARE_CELLS[id]
	@warning_ignore("integer_division")
	var region := Rect2(Vector2(cell % 4, cell / 4) * 128.0, Vector2(128, 128))
	ui.draw_texture_rect_region(WARES, box, region)

func stock_art(index: int, box: Rect2, produce: bool, enabled := true) -> void:
	if produce:
		ui.farm_panel.crop_art(index, box, enabled)
	else:
		ware(game.item_rows()[index], box)

func shelf_spot(i: int, count: int) -> Vector2:
	return Vector2(0.532 + i * 0.253 / maxf(1, count - 1), 0.24)

func object_box(at: Vector2, width: float) -> Rect2:
	var size := Vector2.ONE * desk.size.x * width
	return Rect2(point(at) - size / 2, size)

func draw_goods(live: bool, receipt: Dictionary) -> void:
	var farm: bool = live and game.state == game.State.FARM_TRADE
	if not live:
		ware("ball", object_box(CLERK, 0.045))
		return
	var count: int = Farm.CROPS.size() if farm else game.item_rows().size()
	for i in count:
		var at := shelf_spot(i, count)
		var sample := object_box(at, 0.046 if farm else 0.049)
		if ui.hovered(sample):
			sample.position.y -= 2
		stock_art(i, sample, farm, not farm or game.chapter >= Farm.CROPS[i].chapter)
	var selected: int = crop if farm else game.item_selection
	if farm and not receipt.is_empty():
		selected = receipt.crop
	var from_shelf := shelf_spot(selected, count)
	var age := 5.0 if receipt.is_empty() else float(game.clock) - float(receipt.time)
	var sold: bool = not receipt.is_empty() and int(receipt.coins) > int(receipt.from_coins)
	var resting := Vector2(0.638, 0.503)
	var pos := resting
	if not receipt.is_empty():
		var p := 1.0 if game.dialogue.reduced_motion else smoothstep(0.02, 0.56, age)
		pos = CUSTOMER.lerp(from_shelf, p) if sold else from_shelf.lerp(CUSTOMER, p)
		pos.y -= sin(PI * p) * 0.084
	var box := object_box(pos, 0.064)
	ui.contact(box.get_center() + Vector2(2, box.size.y * 0.32), box.size.x * 0.88, 1.0, 0.48)
	if farm and not receipt.is_empty() and not sold:
		ware("seed", box)
	else:
		stock_art(selected, box, farm, not farm or game.chapter >= Farm.CROPS[selected].chapter)

func draw_pages(receipt: Dictionary) -> void:
	var left := Rect2(0.265, 0.249, 0.083, 0.113)
	var right := Rect2(0.369, 0.249, 0.090, 0.113)
	var below := Vector2(0, 0.124)
	var footnote := Vector2(0, 0.195)
	var wallet: int = game.coins
	if not receipt.is_empty():
		var posted: bool = not game.village_fx.posting(game)
		wallet = receipt.coins if posted else receipt.from_coins
		ink("钱袋", left, 14, Motion.FADED)
		ink(receipt.name, right, 13, Motion.INK)
		ink("%d 铜" % wallet, Rect2(left.position + below, left.size), 17, Motion.INK)
		var count: int = receipt.count if posted else receipt.from_count
		ink("%d 份" % count, Rect2(right.position + below, right.size), 17, Motion.INK)
		if posted:
			var delta_coins := int(receipt.coins) - int(receipt.from_coins)
			var delta_stock := int(receipt.count) - int(receipt.from_count)
			ink("%+d 铜" % delta_coins, Rect2(left.position + footnote, left.size), 12, Motion.GARDEN if delta_coins > 0 else Motion.OXBLOOD)
			ink("%+d 份" % delta_stock, Rect2(right.position + footnote, right.size), 12, Motion.GARDEN if delta_stock > 0 else Motion.OXBLOOD)
		return
	if game.state == game.State.FARM_TRADE:
		ink("农产簿", left, 15, Motion.INK)
		ink(Farm.CROPS[crop].name, right, 14, Motion.FADED)
		ink("种 %d" % game.farm.seeds[crop], Rect2(left.position + below, left.size), 14, Motion.FADED)
		ink("收 %d" % game.farm.harvest[crop], Rect2(right.position + below, right.size), 14, Motion.FADED)
	else:
		ink("货簿", left, 15, Motion.INK)
		ink("随身钱袋", right, 14, Motion.FADED)
		ink("道具 / 饮食", Rect2(left.position + below, left.size), 12, Motion.INK)
		ink("%d 铜" % wallet, Rect2(right.position + below, right.size), 15, Motion.INK)

func controls() -> void:
	if not desk.has_area() or blend < 0.50:
		return
	var lower: Rect2 = ui.scene_bounds
	var at := Vector2(lower.position.x + 25, lower.end.y - 53)
	var strip := Rect2(at, Vector2(minf(790, maxf(185, ui.font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 28)), 32))
	if not hint.is_empty():
		ui.hud_plate(strip)
		ui.centered(hint, strip, 16, WARM)
	var back := Rect2(lower.end - Vector2(165, 53), Vector2(140, 32))
	ui.hud_plate(back)
	ui.button_text(back, "离柜" if game.state == game.State.SHOP else "回到货架", game.pad.key("B","Esc"), WARM, true)
	ui.register(back, "back", 0, false)

func goods_controls() -> String:
	var rows: Array = game.item_rows()
	var selected: int = game.item_selection
	var id: String = rows[selected]
	var item: Dictionary = Data.ITEMS[id]
	var blocker: String = game.purchase_blocker(id)
	carved("伙伴卡匣  [G]", Rect2(0.025, 0.687, 0.215, 0.12), 16)
	hot(Rect2(0.028, 0.02, 0.177, 0.65), "open_draw")
	hot(Rect2(0.025, 0.686, 0.215, 0.12), "open_draw")
	var unlocked: bool = game.chapter >= Farm.START_CHAPTER
	carved("农产收购  [T]", Rect2(0.245, 0.687, 0.22, 0.12), 16, unlocked)
	if unlocked:
		hot(Rect2(0.245, 0.66, 0.22, 0.19), "open_farm_trade")
	hot(BOOK, "item_page", 1 - game.item_page)
	for i in rows.size():
		hot(Rect2(shelf_spot(i, rows.size()) - Vector2(0.026, 0.119), Vector2(0.052, 0.234)), "item_select", i)
	var selected_action := blocker if not blocker.is_empty() else "%s · %d 铜" % [item.name, item.price]
	carved(selected_action, Rect2(0.485, 0.684, 0.31, 0.13), 16, blocker.is_empty())
	if blocker.is_empty():
		hot(Rect2(0.532, 0.363, 0.224, 0.303), "item", selected, true)
		hot(Rect2(0.805, 0.255, 0.137, 0.32), "item", selected)
		hot(Rect2(0.485, 0.685, 0.31, 0.13), "item", selected)
	wallet_label()
	var status: String = game.shop_line
	if not status.is_empty():
		return status
	return "%s　·　背包 ×%d　·　%s" % [item.desc, game.bag[id], ("点货物买一份" if blocker.is_empty() else blocker)]

func wallet_label() -> void:
	var wallet: int = game.coins
	if game.village_fx.posting(game):
		wallet = game.village_fx.receipt.from_coins
	carved("%d 铜币" % wallet, Rect2(0.803, 0.684, 0.156, 0.13), 16)

func farm_controls() -> String:
	for i in Farm.CROPS.size():
		hot(Rect2(shelf_spot(i, Farm.CROPS.size()) - Vector2(0.039,0.125), Vector2(0.078,0.24)), "counter_crop", i)
	var spec: Dictionary = Farm.CROPS[crop]
	var blocker := Farm.buy_blocker(game.farm, crop, game.chapter, game.coins)
	var ready := Farm.sellable(game.farm, crop, game.coins) if game.chapter >= spec.chapter else 0
	var labels := ["买种 · %d 铜" % spec.seed_price, "卖 1 份 · %d 铜" % spec.sale_price, "卖 %d 份 · %d 铜" % [ready, ready * int(spec.sale_price)] if ready > 1 else "批量出售"]
	var actions := ["farm_buy","farm_sell","farm_sell_all"]
	var enabled := [blocker.is_empty(), ready > 0, ready > 1]
	var x := [0.04,0.27,0.53]
	for i in 3:
		var zone := Rect2(x[i],0.683,0.206,0.14)
		carved(labels[i], zone, 16, enabled[i])
		if enabled[i]:
			hot(zone, actions[i], crop, i == 0)
	if ready > 0:
		hot(Rect2(0.547, 0.37, 0.187, 0.286), "farm_sell_all" if ready > 1 else "farm_sell", crop)
		hot(Rect2(0.805, 0.255, 0.137, 0.32), "farm_sell_all" if ready > 1 else "farm_sell", crop)
	wallet_label()
	if not game.farm_line.is_empty():
		return game.farm_line
	if game.chapter < spec.chapter:
		return Farm.REQUIREMENTS[spec.chapter]
	return "%s　·　种子 %d　·　收成 %d　·　点样品换货，点钱盘出售收成" % [spec.name, game.farm.seeds[crop],game.farm.harvest[crop]]
