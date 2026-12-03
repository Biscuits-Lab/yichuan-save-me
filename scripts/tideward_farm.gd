extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const World = preload("res://scripts/tideward_world.gd")
const START_CHAPTER := World.Chapter.FOREST
const START_SEEDS := 3
const PLOTS := [
	{"chapter": START_CHAPTER, "price": 0},
	{"chapter": START_CHAPTER, "price": 12},
	{"chapter": World.Chapter.OASIS, "price": 24},
	{"chapter": World.Chapter.COAST, "price": 40},
	{"chapter": World.Chapter.MINE, "price": 60},
	{"chapter": World.Chapter.RETURN, "price": 85},
]
const CROPS := [
	{"name": "小芽菜", "chapter": START_CHAPTER, "seconds": 60, "yield": 1, "seed_price": 3, "sale_price": 8},
	{"name": "雾杉浆果", "chapter": World.Chapter.OASIS, "seconds": 180, "yield": 2, "seed_price": 8, "sale_price": 12},
	{"name": "潮盐瓜", "chapter": World.Chapter.MINE, "seconds": 300, "yield": 2, "seed_price": 14, "sale_price": 24},
]
const REQUIREMENTS := {
	START_CHAPTER: "领取外测委托后开放",
	World.Chapter.OASIS: "修复巡林回传箱后开放",
	World.Chapter.COAST: "修好供水泵后开放",
	World.Chapter.MINE: "点亮回声航标后开放",
	World.Chapter.RETURN: "修复矿井构建机后开放",
}

enum PlotState { LOCKED, UNCLEARED, EMPTY, GROWING, RIPE }

static func fresh() -> Dictionary:
	var plots: Array[Dictionary] = []
	for _plot in PLOTS:
		plots.append({"open": false, "crop": -1, "ready_at": 0})
	return {"plots": plots, "seeds": [0, 0, 0], "harvest": [0, 0, 0]}

static func claim(farm: Dictionary) -> void:
	farm.plots[0].open = true
	farm.seeds[0] += START_SEEDS

static func now() -> int:
	return floori(Time.get_unix_time_from_system())

static func plot_state(farm: Dictionary, slot: int, chapter: int, time: int) -> PlotState:
	var plot: Dictionary = farm.plots[slot]
	if chapter < PLOTS[slot].chapter:
		return PlotState.LOCKED
	if not plot.open:
		return PlotState.UNCLEARED
	if plot.crop == -1:
		return PlotState.EMPTY
	return PlotState.RIPE if time >= plot.ready_at else PlotState.GROWING

static func plot_blocker(farm: Dictionary, slot: int, seed: int, chapter: int, time: int, coins: int) -> String:
	match plot_state(farm, slot, chapter, time):
		PlotState.LOCKED:
			return REQUIREMENTS[PLOTS[slot].chapter]
		PlotState.UNCLEARED:
			return "铜币不足" if coins < PLOTS[slot].price else ""
		PlotState.EMPTY:
			return "种子用完了 · 杂货铺有售" if farm.seeds[seed] <= 0 else ""
		PlotState.GROWING:
			return "等待成熟"
		PlotState.RIPE:
			var crop: int = farm.plots[slot].crop
			return "收成袋空间不足" if farm.harvest[crop] + CROPS[crop].yield > Data.MAX_STACK else ""
	return ""

static func work_plot(farm: Dictionary, slot: int, seed: int, chapter: int, time: int) -> Dictionary:
	var plot: Dictionary = farm.plots[slot]
	match plot_state(farm, slot, chapter, time):
		PlotState.UNCLEARED:
			plot.open = true
			return {"coins": -PLOTS[slot].price, "line": "已开垦第 %d 块田。选好种子就能播种。" % (slot + 1)}
		PlotState.EMPTY:
			farm.seeds[seed] -= 1
			plot.crop = seed
			plot.ready_at = time + CROPS[seed].seconds
			return {"coins": 0, "line": "播下了%s。成熟后回来收成。" % CROPS[seed].name}
		PlotState.RIPE:
			var crop: Dictionary = CROPS[plot.crop]
			farm.harvest[plot.crop] += crop.yield
			plot.crop = -1
			plot.ready_at = 0
			return {"coins": 0, "line": "收成 %s ×%d。%s会在杂货铺收购。" % [crop.name, crop.yield, Rooms.STOREKEEPER]}
	return {}

static func buy_blocker(farm: Dictionary, index: int, chapter: int, coins: int) -> String:
	var crop: Dictionary = CROPS[index]
	if chapter < crop.chapter:
		return REQUIREMENTS[crop.chapter]
	if farm.seeds[index] >= Data.MAX_STACK:
		return "种袋已满"
	return "铜币不足" if coins < crop.seed_price else ""

static func sellable(farm: Dictionary, index: int, coins: int) -> int:
	@warning_ignore("integer_division")
	var room: int = (Data.MAX_COINS - coins) / CROPS[index].sale_price
	return mini(farm.harvest[index], room)

static func valid(value: Variant, chapter: int) -> bool:
	if not value is Dictionary or not value.get("plots") is Array or value.plots.size() != PLOTS.size():
		return false
	if not valid_stock(value.get("seeds"), chapter) or not valid_stock(value.get("harvest"), chapter):
		return false
	for slot in range(PLOTS.size()):
		var plot: Variant = value.plots[slot]
		if not plot is Dictionary or not plot.get("open") is bool or not plot.get("crop") is int or not plot.get("ready_at") is int:
			return false
		if plot.crop < -1 or plot.crop >= CROPS.size() or plot.ready_at < 0 or (plot.crop == -1) != (plot.ready_at == 0):
			return false
		if plot.open and chapter < PLOTS[slot].chapter:
			return false
		if plot.crop >= 0 and (not plot.open or chapter < CROPS[plot.crop].chapter):
			return false
	return value.plots[0].open or value == fresh()

static func valid_stock(stock: Variant, chapter: int) -> bool:
	if not stock is Array or stock.size() != CROPS.size():
		return false
	for index in range(CROPS.size()):
		var count: Variant = stock[index]
		if not count is int or count < 0 or count > Data.MAX_STACK or (count > 0 and chapter < CROPS[index].chapter):
			return false
	return true
