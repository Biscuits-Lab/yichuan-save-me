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
const TILL := Vector2(0.875, 0.41)
const CLERK := Vector2(0.558, 0.255)
const CUSTOMER := Vector2(0.692, 0.595)
const BOOK := Rect2(0.235, 0.174, 0.256, 0.451)
# Width of the open ledger on the counter, in the same units as the player.
const FIELD_BOOK_WIDTH := 15.0
const PUSH_TIME := 0.42
const SETTLE_TIME := 0.08

var ui: Node2D
var game: Node
var desk := Rect2()
var blend := 0.0
var last_clock := 0.0
var was_serving := false
var crop := 0
var focus_started_at := -1.0
var starting_blend := 0.0

func _init(view: Node2D) -> void:
	ui = view
	game = view.game

func serving() -> bool:
	return game.room_id == Rooms.STORE and game.shop_state() in [game.State.SHOP_SERVICES, game.State.SHOP, game.State.FARM_TRADE]

func begin_focus() -> void:
	focus_started_at = -1.0 if game.dialogue.reduced_motion else game.clock
	starting_blend = blend

func question_age() -> float:
	return INF if focus_started_at < 0.0 or game.dialogue.reduced_motion else game.clock - focus_started_at - PUSH_TIME - SETTLE_TIME

func focus_ready() -> bool:
	return question_age() >= -0.00001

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
	if game.room_id == Rooms.STORE and (game.state == game.State.DRAW or (game.state == game.State.TEAM and game.menu_origin == game.State.DRAW)):
		# The player resumes service on the same side of the counter after closing the folio.
		blend = 1.0
		return
	if active and not was_serving:
		crop = 0
	was_serving = active
	var target := 1.0 if active else 0.0
	if game.room_id != Rooms.STORE or (not active and game.state != game.State.EXPLORE):
		blend = 0.0
	elif game.dialogue.reduced_motion:
		blend = target
		if active:
			focus_started_at = -1.0
	elif active and focus_started_at >= 0.0:
		blend = lerpf(starting_blend, 1.0, clampf((game.clock - focus_started_at) / PUSH_TIME, 0.0, 1.0))
	else:
		blend = move_toward(blend, target, dt / PUSH_TIME)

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

func handoff_phase() -> float:
	if not serving() or game.dialogue.reduced_motion:
		return 1.0
	var elapsed := 1.0
	if not game.village_fx.receipt.is_empty():
		elapsed = game.clock - float(game.village_fx.receipt.time)
	return clampf(elapsed / 0.64, 0.0, 1.0)

func ledger_rect(counter_width: float) -> Rect2:
	var field_scale := FIELD_BOOK_WIDTH / (counter_width * BOOK.size.x)
	# The physical book opens with the camera. Its labels wait until the frame settles.
	var book_size := BOOK.size * lerpf(field_scale, 1.0, smoothstep(0.0, 0.5, blend))
	return Rect2(BOOK.get_center() - book_size / 2.0, book_size)

func draw_objects(bounds: Rect2) -> void:
	desk = Rect2(ui.map_point(bounds.position), bounds.size * ui.scene_bounds.size / ui.field_camera.size)
	stamp(Motion.LEDGER, area(ledger_rect(bounds.size.x)))
	var live := serving()
	var receipt: Dictionary = game.village_fx.receipt if live else {}
	draw_money(receipt)
	draw_goods(live, receipt)
	if live and focus_ready():
		draw_pages(receipt)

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
	var service: int = game.shop_state()
	var farm: bool = live and service == game.State.FARM_TRADE
	if not live:
		ware("ball", object_box(CLERK, 0.045))
		return
	var count: int = Farm.CROPS.size() if farm else game.item_rows().size()
	for i in count:
		var sample := object_box(shelf_spot(i, count), 0.046 if farm else 0.049)
		stock_art(i, sample, farm, not farm or game.chapter >= Farm.CROPS[i].chapter)
	if service == game.State.SHOP_SERVICES:
		return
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
	if game.shop_state() == game.State.FARM_TRADE:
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
	if not desk.has_area() or not focus_ready():
		return
	var screen: Rect2 = ui.scene_bounds
	var farm: bool = game.state == game.State.FARM_TRADE
	var row_count: int = Farm.CROPS.size() if farm else game.item_rows().size()
	var width := minf(354, screen.size.x - 56)
	var panel := Rect2(Vector2(screen.end.x - width - 28, screen.position.y + 34), Vector2(width, (321 if farm else 287) + row_count * 32))
	ui.paper_sheet(panel)
	var left := panel.position + Vector2(16, 12)
	var wallet: int = game.village_fx.receipt.from_coins if game.village_fx.posting(game) else game.coins
	ui.write("交易", left, 23, Motion.INK, true)
	ui.right("%d 铜币" % wallet, Vector2(panel.end.x - 16, left.y + 7), 16, Motion.FADED)
	var tab_width := (width - 44) / 3
	for i in 2:
		var tab := Rect2(left + Vector2(i * (tab_width + 6), 36), Vector2(tab_width, 32))
		ui.tab(tab, ["道具", "饮食"][i], "item_page", i, not farm and game.item_page == i)
	var farm_tab := Rect2(left + Vector2(2 * (tab_width + 6), 36), Vector2(tab_width, 32))
	if game.chapter >= Farm.START_CHAPTER:
		ui.tab(farm_tab, "农产", "open_farm_trade", 0, farm)
	else:
		ui.button(farm_tab, "农产", "", 0, false, "", false)
	var list := Rect2(left + Vector2(0, 78), Vector2(width - 32, 31))
	if farm:
		farm_controls(list)
	else:
		goods_controls(list)
	var back := Rect2(panel.end - Vector2(146, 52), Vector2(130, 36))
	ui.close_button(back, "回到货架" if farm else "返回")

func stock_row(rect: Rect2, name: String, detail: String, action: String, index: int, selected: bool) -> void:
	ui.panel(rect, ui.INSET if selected or ui.hovered(rect) else ui.PANEL, ui.MINT if selected else ui.LINE)
	ui.write(name, rect.position + Vector2(42, 5), 16, Motion.INK, selected)
	ui.right(detail, Vector2(rect.end.x - 10, rect.position.y + 7), 14, Motion.FADED)
	ui.register(rect, action, index, false)

func goods_controls(row: Rect2) -> void:
	var rows: Array = game.item_rows()
	var selected: int = game.item_selection
	for i in rows.size():
		var stock: Dictionary = Data.ITEMS[rows[i]]
		stock_row(row, stock.name, "%d 铜币" % stock.price, "item_select", i, i == selected)
		ware(rows[i], Rect2(row.position + Vector2(9, 2), Vector2(27, 27)))
		row.position.y += 32
	var id: String = rows[selected]
	var item: Dictionary = Data.ITEMS[id]
	var blocker: String = game.purchase_blocker(id)
	ui.write("背包 ×%d" % game.bag[id], row.position + Vector2(0, 8), 15, Motion.FADED)
	ui.text_block(item.desc, row.position + Vector2(0, 30), row.size.x, 15, Motion.INK)
	var purchase := Rect2(row.position + Vector2(0, 76), Vector2(row.size.x, 38))
	ui.button(purchase, "购买 · %d 铜币" % item.price, "item", selected, true, game.pad.key("A", "Enter"), blocker.is_empty())
	var status: String = game.shop_line
	ui.write(status if not status.is_empty() else blocker, row.position + Vector2(0, 120), 15, Motion.OXBLOOD)

func farm_controls(row: Rect2) -> void:
	for i in Farm.CROPS.size():
		var available: bool = game.chapter >= Farm.CROPS[i].chapter
		stock_row(row, Farm.CROPS[i].name, "收成 ×%d" % game.farm.harvest[i] if available else "未解锁", "counter_crop", i, i == crop)
		ui.farm_panel.crop_art(i, Rect2(row.position + Vector2(9, 2), Vector2(27, 27)), available)
		row.position.y += 32
	var spec: Dictionary = Farm.CROPS[crop]
	var blocker := Farm.buy_blocker(game.farm, crop, game.chapter, game.coins)
	var ready := Farm.sellable(game.farm, crop, game.coins) if game.chapter >= spec.chapter else 0
	ui.write("种子 ×%d" % game.farm.seeds[crop], row.position + Vector2(0, 8), 15, Motion.FADED)
	var labels := [
		"购买种子 · %d 铜币" % spec.seed_price,
		"出售 1 份 · %d 铜币" % spec.sale_price,
		"出售 %d 份 · %d 铜币" % [ready, ready * int(spec.sale_price)] if ready > 1 else "批量出售",
	]
	var actions := ["farm_buy", "farm_sell", "farm_sell_all"]
	var enabled := [blocker.is_empty(), ready > 0, ready > 1]
	for i in 3:
		var action := Rect2(row.position + Vector2(0, 35 + i * 38), Vector2(row.size.x, 34))
		ui.button(action, labels[i], actions[i], crop, i == 0, "", enabled[i])
	var status: String = game.farm_line
	ui.write(status if not status.is_empty() else blocker, row.position + Vector2(0, 151), 15, Motion.OXBLOOD)

func confirmation() -> void:
	var trade: Dictionary = game.pending_trade
	var offer: Dictionary = trade.offer
	var selling: bool = trade.kind in [game.Trade.CROP, game.Trade.CROP_BATCH]
	var screen: Rect2 = ui.scene_bounds
	var size := Vector2(minf(392, screen.size.x - 56), 208)
	var panel := Rect2(screen.get_center() - size / 2, size)
	ui.draw_rect(screen, Color("1b140cb8"))
	ui.paper_sheet(panel)
	var left := panel.position + Vector2(20, 16)
	ui.write("确认交易", left, 24, Motion.INK, true)
	ui.write("%s ×%d" % [offer.name, offer.amount], left + Vector2(0, 47), 20, Motion.INK)
	ui.write("%s %d 铜币" % ["将收到" if selling else "将支付", offer.total], left + Vector2(0, 80), 16, Motion.FADED)
	var width := (size.x - 50) / 2
	var cancel := Rect2(left + Vector2(0, 132), Vector2(width, 40))
	ui.close_button(cancel, "取消")
	var confirm := Rect2(cancel.position + Vector2(width + 10, 0), cancel.size)
	ui.hud_button(confirm, "确认出售" if selling else "确认购买", "confirm_trade")
