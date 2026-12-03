extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")
const Chronicle = preload("res://scripts/tideward_chronicle.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const ExpeditionBook = preload("res://scripts/tideward_expedition_content.gd")
const Terrain = preload("res://scripts/tideward_terrain.gd")
const Layout = preload("res://scripts/tideward_map_layout.gd")

enum Chapter { BRIEFING, FOREST, OASIS, PUMP, COAST, MINE, RETURN, COMPLETE }

const MAP_SIZE := Vector2(768, 512)
const MAP_BOUNDS := Rect2(Vector2.ZERO, MAP_SIZE)
const PASSAGE_HALF_WIDTH := 10.0
const ROAD_LENGTH := 176.0
const ROAD_HALF_WIDTH := 20.0
const ROAD_TAPER_DEPTH := 55.0
const ROAD_JOIN_APPROACH := 32.0
const ARRIVAL_DEPTH := 34.0
const BOUNDARY_ENTRY_DEPTH := 18.0
const DIRECTION_NAMES := {Vector2.UP: "北", Vector2.DOWN: "南", Vector2.LEFT: "西", Vector2.RIGHT: "东"}
const VILLAGE_SPAWN := Vector2(333, 272)
const FARM_PLOT_BEDS := [
	Rect2(151, 367, 65, 29), Rect2(217, 367, 65, 29),
	Rect2(149, 403, 64, 29), Rect2(215, 403, 65, 29),
	Rect2(163, 441, 63, 30), Rect2(228, 441, 61, 30),
]
const FARM_PLOT_COLOR := Color("cee3a0")
const LOCATIONS := {
	"office": {"name": "研发办公室", "music": "office", "gates": ["to_village"]},
	"village": {"name": "归档村", "music": "dark_home", "gates": ["to_office", "to_forest", "to_archive"]},
	"archive": {"name": "版本档案馆", "music": "dark_home", "gates": ["to_village_north"]},
	"forest": {"name": "雾杉林", "music": "wilds", "gates": ["to_village_west", "to_desert", "to_relay"]},
	"relay": {"name": "雾杉巡线站", "music": "wilds", "gates": ["to_forest_west"]},
	"desert": {"name": "赤页沙海", "music": "zhangjiang", "gates": ["to_forest_south", "to_coast"]},
	"coast": {"name": "回声海湾", "music": "sumo", "gates": ["to_desert_west", "to_mine"]},
	"mine": {"name": "鸣铁矿洞", "music": "castle", "gates": ["to_coast_west", "to_press"]},
	"press": {"name": "潮汐制版所", "music": "server", "gates": ["to_mine_west"]},
	Inner.ARCHIVE: {"name": "倒页档案馆", "music": "dark_home", "gates": ["to_inner_relay"]},
	Inner.RELAY: {"name": "断讯巡线站", "music": "wilds", "gates": ["to_inner_archive", "to_inner_press"]},
	Inner.PRESS: {"name": "逆潮制版所", "music": "castle", "gates": ["to_inner_relay_west"]},
	"plain": {"name": "风梳草原", "music": "wilds", "gates": []},
	"oasis": {"name": "伏泉绿洲", "music": "zhangjiang", "gates": []},
	"sea": {"name": "三标外海", "music": "sumo", "gates": []},
	"ship": {"name": "白鹭号游轮", "music": "sumo", "gates": []},
	"seabed": {"name": "沉钟浅海", "music": "dark_home", "gates": []},
	"under": {"name": "黑脉地底河", "music": "castle", "gates": []},
	"volcano": {"name": "赤炉火山", "music": "castle", "gates": []},
	"snow": {"name": "白脊雪原", "music": "wilds", "gates": []},
	"sky": {"name": "云泊城", "music": "dark_home", "gates": []},
	"G": {"name": "守灯墓地", "music": "dark_home", "gates": []},
	"P": {"name": "午夜南瓜地", "music": "wilds", "gates": []},
	"N": {"name": "奈何桥", "music": "dark_home", "gates": []},
	"H": {"name": "阎罗殿", "music": "castle", "gates": []},
	"L": {"name": "雾岬灯塔", "music": "sumo", "gates": []},
	"K": {"name": "幽灵古堡", "music": "castle", "gates": []},
	"C": {"name": "失落之城", "music": "dark_home", "gates": []},
	"T": {"name": "潮汐钟楼", "music": "server", "gates": []},
}

const WAYPOINT_SITE := "waypoint"
const ECHO_SPRING_SITE := "echo_spring"
const ECHO_SPRINGS := {"coast": Chapter.COAST, "mine": Chapter.MINE, Inner.PRESS: Chapter.COMPLETE}
const WAYPOINT_COLOR := Color("8fe5df")
const WAYPOINTS := {
	"village": Vector2(410, 264),
	"office": Vector2(470, 255),
	"archive": Vector2(376, 261),
	"forest": Vector2(292, 236),
	"relay": Vector2(349, 224),
	"desert": Vector2(303, 248),
	"coast": Vector2(617, 263),
	"mine": Vector2(260, 279),
	"press": Vector2(265, 269),
	Inner.ARCHIVE: Vector2(413, 258),
	Inner.RELAY: Vector2(346, 230),
	Inner.PRESS: Vector2(292, 245),
	"plain": Vector2(145, 395),
	"oasis": Vector2(196, 558),
	"sea": Vector2(133, 140),
	"ship": Vector2(251, 430),
	"seabed": Vector2(151, 567),
	"under": Vector2(93, 209),
	"volcano": Vector2(153, 558),
	"snow": Vector2(129, 511),
	"sky": Vector2(157, 350),
	"G": Vector2(108, 546),
	"P": Vector2(189, 553),
	"N": Vector2(159, 441),
	"H": Vector2(579, 526),
	"L": Vector2(97, 506),
	"K": Vector2(369, 562),
	"C": Vector2(114, 315),
	"T": Vector2(169, 568),
}

const TOWNS := {
	"village": {"name": "归档村", "services": "旅店 · 杂货与农产"},
	"archive": {"name": "纸桥镇", "services": "旧地图 · 观察簿"},
	"relay": {"name": "雾杉镇", "services": "巡线记录 · 歇脚补给"},
	"coast": {"name": "回声港", "area": Rect2(0, 0, 205, 301), "services": "渔港补给 · 潮汐情报"},
}
const SHOPS := {
	"merchant": {"name": "归档杂货铺", "gear": Data.GEAR_ITEMS},
	"dock_vendor": {"name": "回声港补给摊", "gear": ["ball", "supply", "boost"]},
}

# Paired thresholds face opposite directions. Their difference also places the maps during the scroll.
const ENTRANCES := {
	"to_village": {"edge": Vector2(768, 217), "dir": Vector2.RIGHT, "width": 7.0, "target": "village", "other": "to_office", "sign_element": "EastVillageSign/Body"},
	"to_office": {"edge": Vector2(0, 260), "dir": Vector2.LEFT, "width": 7.0, "target": "office", "other": "to_village"},
	"to_forest": {"edge": Vector2(768, 261), "dir": Vector2.RIGHT, "target": "forest", "other": "to_village_west", "chapter": Chapter.FOREST, "locked": "先在村里对照桥脚潮尺和阅览室旧图，再和阿渡扶稳村口的第二块路牌。"},
	"to_village_west": {"edge": Vector2(0, 257), "dir": Vector2.LEFT, "target": "village", "other": "to_forest"},
	"to_desert": {"edge": Vector2(384, 0), "dir": Vector2.UP, "target": "desert", "other": "to_forest_south", "chapter": Chapter.OASIS, "locked": "巡林员的路标还没复位。先检查巡林回传箱。"},
	"to_forest_south": {"edge": Vector2(383, 512), "dir": Vector2.DOWN, "target": "forest", "other": "to_desert"},
	"to_coast": {"edge": Vector2(768, 252), "dir": Vector2.RIGHT, "target": "coast", "other": "to_desert_west", "chapter": Chapter.COAST, "locked": "供水泵停转了。修好之后，渡口才会开。"},
	"to_desert_west": {"edge": Vector2(0, 282), "dir": Vector2.LEFT, "target": "desert", "other": "to_coast"},
	"to_mine": {"edge": Vector2(768, 283), "dir": Vector2.RIGHT, "target": "mine", "other": "to_coast_west", "chapter": Chapter.MINE, "locked": "雾里看不见矿洞栈道。请海德骑士点亮航标。"},
	"to_coast_west": {"edge": Vector2(0, 286), "dir": Vector2.LEFT, "target": "coast", "other": "to_mine"},
	"to_archive": {"edge": Vector2(368, 512), "dir": Vector2.DOWN, "target": "archive", "other": "to_village_north", "chapter": Chapter.BRIEFING, "locked": "档案馆只对外测队开放。去归档村广场找菈雅领委托。"},
	"to_village_north": {"edge": Vector2(381, 0), "dir": Vector2.UP, "target": "village", "other": "to_archive"},
	"to_relay": {"edge": Vector2(768, 263), "dir": Vector2.RIGHT, "target": "relay", "other": "to_forest_west", "chapter": Chapter.OASIS, "locked": "巡线站在等林间回传箱上线。先去检查回传箱。"},
	"to_forest_west": {"edge": Vector2(0, 269), "dir": Vector2.LEFT, "target": "forest", "other": "to_relay"},
	"to_press": {"edge": Vector2(768, 294), "dir": Vector2.RIGHT, "target": "press", "other": "to_mine_west", "chapter": Chapter.RETURN, "locked": "制版所的闸门由矿井构建机控制。先恢复矿机。"},
	"to_mine_west": {"edge": Vector2(0, 297), "dir": Vector2.LEFT, "target": "mine", "other": "to_press"},
	"to_inner_relay": {"edge": Vector2(768, 256), "dir": Vector2.RIGHT, "target": Inner.RELAY, "other": "to_inner_archive", "chapter": Chapter.COMPLETE, "inner": Inner.Step.VALVE, "locked": "先完成山线勘记，再到倒页档案馆对照账簿、守住删改簿底稿。"},
	"to_inner_archive": {"edge": Vector2(0, 256), "dir": Vector2.LEFT, "target": Inner.ARCHIVE, "other": "to_inner_relay"},
	"to_inner_press": {"edge": Vector2(768, 256), "dir": Vector2.RIGHT, "target": Inner.PRESS, "other": "to_inner_relay_west", "chapter": Chapter.COMPLETE, "inner": Inner.Step.PRESS, "locked": "翻过昨夜与今晨两页，接通旧塔，再到铃心守住夹页，通往制版所的路就会开放。"},
	"to_inner_relay_west": {"edge": Vector2(0, 277), "dir": Vector2.LEFT, "target": Inner.RELAY, "other": "to_inner_press"},
}

const ROADS := {
	"studio-village": ["to_village", "to_office"],
	"village-forest": ["to_forest", "to_village_west"],
	"forest-desert": ["to_desert", "to_forest_south"],
	"desert-coast": ["to_coast", "to_desert_west"],
	"coast-mine": ["to_mine", "to_coast_west"],
	"village-archive": ["to_archive", "to_village_north"],
	"forest-relay": ["to_relay", "to_forest_west"],
	"mine-press": ["to_press", "to_mine_west"],
	"inner-archive-relay": ["to_inner_relay", "to_inner_archive"],
	"inner-relay-press": ["to_inner_press", "to_inner_relay_west"],
}

const REGIONS := [
	{"name": "研发园区", "maps": ["office", "village", "archive"], "unlock": Chapter.BRIEFING, "requires": "", "history": "工作室接手了村里的旧制图房。第一张外测图是村民和策划一起画的。", "tasks": [
		{"text": "在归档村扶稳第二块路牌", "chapter": Chapter.FOREST, "map": "village"},
		{"text": "找月之血姬完成 QA 验收", "flag": "qa", "map": "office"},
		{"text": "通过杨梓亮的提审回归", "flag": "released", "map": "office"},
		{"text": "抄录零号版的交付签注", "chronicle": "archive", "map": "archive"},
	]},
	{"name": "林沙外测线", "maps": ["forest", "desert", "relay", "plain", "oasis"], "unlock": Chapter.FOREST, "requires": "归档村 · 村口的第二块牌", "history": "巡线员沿着运水道布设回传箱。沙海水泵每晚最后报一次水位。", "tasks": [
		{"text": "恢复雾杉林的巡林回传箱", "chapter": Chapter.OASIS, "map": "forest"},
		{"text": "沿空桶找到水市暗渠", "chapter": Chapter.PUMP, "map": "desert"},
		{"text": "在井壁与低渠接回慢槽", "chapter": Chapter.COAST, "map": "desert"},
		{"text": "取回巡线站的离线记录", "chronicle": "relay", "map": "relay"},
	]},
	{"name": "海湾矿区", "maps": ["coast", "mine", "press", "sea", "ship", "seabed", "under", "volcano", "snow", "sky", "L", "K", "C", "T"], "unlock": Chapter.COAST, "requires": "井壁与低渠 · 接回慢槽", "history": "制版工趁低潮印图。海湾的渔船靠纸路图辨认雾中的航标。", "tasks": [
		{"text": "点亮回声海湾的航标", "chapter": Chapter.MINE, "map": "coast"},
		{"text": "恢复鸣铁矿洞的构建机", "chapter": Chapter.RETURN, "map": "mine"},
		{"text": "返回归档村交付报告", "chapter": Chapter.COMPLETE, "map": "village"},
		{"text": "试印保留居民小路的新版图", "chronicle": "press", "map": "press"},
	]},
]

static var GATES := build_gates()

static func build_gates() -> Dictionary:
	var gates := ENTRANCES.duplicate(true)
	for id in ROADS:
		for endpoint in ROADS[id]:
			var gate: Dictionary = gates[endpoint]
			gate.core_edge = gate.edge
			gate.core_width = gate.get("width", PASSAGE_HALF_WIDTH)
			gate.edge += gate.dir * ROAD_LENGTH
			gate.width = ROAD_HALF_WIDTH
			gate.road = id
	return gates

static func road_art_bounds(gate: Dictionary) -> Rect2:
	var size := Vector2(ROAD_LENGTH * 2.0, 640.0) if gate.dir.x != 0 else Vector2(832.0, ROAD_LENGTH * 2.0)
	return Rect2(gate.edge - size / 2.0, size)

static func road_half(gate: Dictionary) -> Rect2:
	var center: Vector2 = gate.core_edge
	var dir: Vector2 = gate.dir
	if dir.x != 0:
		return Rect2(minf(center.x, gate.edge.x), 0, ROAD_LENGTH, MAP_SIZE.y)
	return Rect2(0, minf(center.y, gate.edge.y), MAP_SIZE.x, ROAD_LENGTH)

static func area_bounds(map_id: String, room_id: String = "") -> Rect2:
	if not room_id.is_empty() or map_id in ExpeditionBook.MAPS:
		return layout(map_id, room_id).texture_rect
	var bounds := MAP_BOUNDS
	for id in LOCATIONS[map_id].gates:
		if not boundary_fade_gate(GATES[id]):
			bounds = bounds.merge(road_half(GATES[id]))
	return bounds

static func passage_bounds(gate: Dictionary) -> Rect2:
	var other: Dictionary = GATES[gate.other]
	var shift: Vector2 = gate.edge - other.edge
	var source := MAP_BOUNDS.merge(road_half(gate))
	var destination := MAP_BOUNDS.merge(road_half(other))
	destination.position += shift
	var merged := source.merge(destination)
	if gate.dir.x != 0:
		var top := maxf(source.position.y, destination.position.y)
		return Rect2(merged.position.x, top, merged.size.x, minf(source.end.y, destination.end.y) - top)
	var left := maxf(source.position.x, destination.position.x)
	return Rect2(left, merged.position.y, minf(source.end.x, destination.end.x) - left, merged.size.y)

static func region_of(map_id: String) -> int:
	for i in range(REGIONS.size()):
		if map_id in REGIONS[i].maps:
			return i
	return 0

static func map_unlock(map_id: String) -> int:
	if Inner.contains(map_id):
		return Chapter.COMPLETE
	match map_id:
		"forest": return Chapter.FOREST
		"plain": return Chapter.OASIS
		"oasis": return Chapter.OASIS
		"sea", "ship", "seabed": return Chapter.COAST
		"under", "L", "K", "C", "T": return Chapter.MINE
		"volcano", "snow", "sky": return Chapter.COMPLETE
		"desert", "relay": return Chapter.OASIS
		"coast": return Chapter.COAST
		"mine": return Chapter.MINE
		"press": return Chapter.RETURN
	return Chapter.BRIEFING

static func map_open(map_id: String, chapter: int, inner_step: int) -> bool:
	return chapter >= map_unlock(map_id) and inner_step >= Inner.REQUIRED.get(map_id, 0)

static func gate_open(gate: Dictionary, chapter: int, inner_step: int) -> bool:
	return chapter >= gate.get("chapter", Chapter.BRIEFING) and inner_step >= gate.get("inner", 0)

static func echo_spring_present(map_id: String, chapter: int, inner_step: int) -> bool:
	return ECHO_SPRINGS.get(map_id, -1) == chapter and (map_id != Inner.PRESS or inner_step == Inner.Step.PRESS)

static func task_done(task: Dictionary, chapter: int, qa: bool, released: bool, chronicle: Dictionary = {}) -> bool:
	if task.has("chronicle"):
		return chronicle.get(task.chronicle, 0) == Chronicle.COMPLETE
	match task.get("flag", ""):
		"qa": return qa
		"released": return released
	return chapter >= task.chapter

const SITES := {
	"village": {
		"steward": {"name": "菈雅", "role": "外测委托", "pos": Vector2(334, 217), "color": Color("fbd69a"), "actor": true},
		"fire_keeper": {"name": "火防", "role": "和火防说话", "pos": Vector2(265, 220), "color": Color("efbe92"), "actor": true,
			"idle": "油灯我会替你留着。累了进左边的旅店找%s，她为赶路的伙伴备下了药和捕获球。" % Rooms.INNKEEPER},
		"priest": {"name": "神父", "role": "照看村路", "pos": Vector2(442, 302), "color": Color("f3cf8f"), "actor": true,
			"idle": "我是神父。常有人借着我的灯看图。夜里遇上走不通的路，帮我在图上记一笔，回村再告诉我。"},
		"apprentice": {"name": "阿渡", "role": "与阿渡交谈", "pos": Vector2(515, 263), "color": Color("fbd69a"), "actor": true,
			"idle": "我出村沿东边土路，再过林间南边的小桥。草叶一动，多半是奶鸡在啄食。等它跑不动了，我才投球。"},
		"nest": {"name": "鸡窝", "role": "进入鸡窝", "pos": Vector2(402, 347), "color": Color("f5d776")},
		"farm": {"name": "种子袋", "role": "领取田地和种子", "pos": Vector2(277, 316), "color": FARM_PLOT_COLOR},
	},
	"archive": {
		"road_rubbing": {"name": "路碑拓片", "role": "查看拓片", "pos": Vector2(112, 312), "color": Color("a4e6dc"), "idle": "碑上有两条细线。一条遇到溪水折回，另一条在杉林绕了很远，尽头画着一座桥。"},
		"map_reader": {"name": "希里斯", "role": "翻阅野外观察簿", "pos": Vector2(168, 273), "color": Color("c5e698"), "actor": true, "observations": "forest"},
		"rogier": {"name": "今朝", "role": "找今朝核对路图", "pos": Vector2(511, 281), "color": Color("b3c9e8"), "actor": true,
			"idle": "我在桥两头各走了一遍，图上还是少了一笔。去阅览室翻旧交付簿，画桥的人多半签了名。"},
	},
	"forest": {
		"cache": {"name": "巡林回传箱", "role": "检查路标", "pos": Vector2(614, 204), "color": Color("c5e698"), "idle": "回传箱已重新上线，路标指向赤页沙海。"},
		"trail_sign": {"name": "巡林路碑", "role": "查看巡林路碑", "pos": Vector2(423, 213), "color": Color("c5e698"),
			"idle": "沿土路往东是巡林回传箱。伙伴在林子里四处巡游，每次出现的地方都可能不同。看准一只，靠近就能对战。"},
	},
	"relay": {
		"coolant_valve": {"name": "冷却阀", "role": "检查冷却阀", "pos": Vector2(172, 192), "color": Color("a4e6dc")},
		"telegraph": {"name": "回传塔", "role": "接通回传塔", "pos": Vector2(635, 285), "color": Color("f3cf8f")},
		"relay_host": {"name": "七本枪", "role": "在巡线站歇脚补给", "pos": Vector2(571, 212), "color": Color("fbd69a"), "actor": true},
		"guardian_ape": {"name": "狮子猿", "role": "问问狮子猿", "pos": Vector2(251, 294), "color": Color("e1ce92"), "actor": true,
			"idle": "桥绳是我换的，踩稳就行。塔还烫着，先开西边岩壁下的冷却阀。累了就去七本枪那儿歇脚。"},
	},
	"desert": {
		"oasis": {"name": "绿洲营地", "role": "找备用阀", "pos": Vector2(240, 318), "color": Color("a4e6dc"), "idle": "你已带走备用阀。"},
		"pump": {"name": "供水泵", "role": "检修水泵", "pos": Vector2(600, 117), "color": Color("fbd69a"), "idle": "供水泵正在给渡口送水。", "early": "泵体少了一枚阀门。去绿洲营地找备用件。"},
	},
	"coast": {
		"beacon": {"name": "海德骑士", "role": "航标", "pos": Vector2(618, 195), "color": Color("a8c9ff"), "actor": true, "idle": "灯亮着就能看见矿洞的栈道。走的时候小心脚下。"},
		"dock_vendor": {"name": "硫酸钠饼干", "role": "购买渔港补给", "pos": Vector2(129, 255), "color": Color("fbd69a"), "actor": true},
		"tide_watcher": {"name": "菈妮", "role": "翻阅潮间带观察簿", "pos": Vector2(170, 245), "color": Color("a8c9ff"), "actor": true, "observations": "coast"},
		"onion_knight": {"name": "洋葱骑士", "role": "和洋葱骑士打招呼", "pos": Vector2(142, 298), "color": Color("e9c69d"), "actor": true,
			"idle": "硫酸钠饼干留了两份便当。船工一份，海德一份。灯在栈桥那头，亮了才看得清进矿洞的道。"},
	},
	"mine": {
		"build": {"name": "矿井构建机", "role": "恢复构建", "pos": Vector2(581, 191), "color": Color("cbb8ff"), "idle": "预发包已经重新构建。带着回传记录去归档村吧。"},
	},
	"press": {
		"proof_sheet": {"name": "初版校样", "role": "查看初版校样", "pos": Vector2(164, 242), "color": Color("f3cf8f")},
		"printing_press": {"name": "压印台", "role": "操作压印台", "pos": Vector2(398, 215), "color": Color("f3cf8f")},
		"printer": {"name": "槐生", "role": "与槐生交谈", "pos": Vector2(628, 222), "color": Color("cbb8ff"), "actor": true},
	},
	Inner.ARCHIVE: {
		"rejected_routes": {"name": "删改簿", "role": "翻阅删改簿", "pos": Vector2(301, 239), "color": Color("dce2ff"), "idle": "被撤下的路图已收进手记。"},
		"inner_rest": {"name": "巡线补给箱", "role": "整理补给并休息", "pos": Vector2(120, 248), "color": Color("b0d9c2")},
	},
	Inner.RELAY: {
		"inner_valve": {"name": "旁路阀", "role": "打开旁路阀", "pos": Vector2(213, 216), "color": Color("b0d9c2"), "idle": "旁路供水稳定。"},
		"inner_tower": {"name": "旧转发塔", "role": "接通旧转发塔", "pos": Vector2(594, 241), "color": Color("dce2ff"), "idle": "塔里留着另一份巡线底稿。"},
	},
	Inner.PRESS: {
		"inner_print": {"name": "旧印版", "role": "校验旧印版", "pos": Vector2(383, 221), "color": Color("dce2ff"), "idle": "纸上印着新旧两条路和当晚巡线员的字。"},
	},
}

# List the latest replies first when a resident has several milestones.
const RESIDENT_REPLIES := {
	"rogier": [
		{"record": "press", "stage": Chronicle.COMPLETE, "line": "试印本上的小桥终于对了。下次雨停，我还要量一遍桥头到井边的距离。"},
		{"record": "archive", "stage": Chronicle.COMPLETE, "line": "桥的位置对上了。制版工还得拿雾杉镇的回传底稿，对照那晚的水位。"},
		{"record": "archive", "stage": 1, "line": "你找到纸角的签名了？让岑遥看看。我对路，她识得那几位桥工的字。"},
	],
	"rusted_coin": [
		{"record": "press", "stage": Chronicle.COMPLETE, "line": "试印本送回来了。我拿旧币压住图角。吃过潮气的纸，晾一夜才肯平。"},
		{"record": "archive", "stage": Chronicle.COMPLETE, "line": "签注上的章和我这枚旧币是同一个渡口。试印时，记得把签注和巡线底稿放在一起。"},
	],
	"guardian_ape": [
		{"record": "press", "stage": Chronicle.COMPLETE, "line": "夜巡的人已经用上试印本了。我听见他们从桥那头走回来，脚步比昨晚笃定。"},
		{"record": "relay", "stage": Chronicle.COMPLETE, "line": "底稿收好，拿去给潮汐制版所。夜里有人照图走回来，我就少出去找一趟。"},
		{"record": "relay", "stage": 1, "line": "管道里有水声了。去东边回传塔合闸，底稿就吐出来了。"},
	],
	"onion_knight": [
		{"chapter": Chapter.MINE, "line": "灯亮了！沿海湾东边的栈道走就到矿洞。我把最后一份留在锅里，等船工靠岸。"},
	],
	"sekiro": [
		{"chapter": Chapter.COAST, "line": "泵能给海湾送水了。路上那壶省不得，穿过沙海到渡口再添。"},
		{"chapter": Chapter.OASIS, "line": "北边的林路通了，出发前装满水壶。赤页沙海的备用阀在西南绿洲营地。"},
	],
	"ashen_worker": [
		{"chapter": Chapter.COMPLETE, "line": "报告交了就好。我留着绿灯，等夜班的人来接今晚的回传。"},
		{"chapter": Chapter.RETURN, "line": "矿机吐出新图了。东边的制版所有槐生接活，归档村的菈雅还等着你的报告。"},
	],
	"fire_keeper": [
		{"chapter": Chapter.COMPLETE, "line": "菈雅把归档后的图收好了。你哪天走夜路回来，旅店那盏灯还会亮着。"},
	],
	"priest": [
		{"chapter": Chapter.COMPLETE, "line": "报告收进档案了？好。今晚我往南门多走一段，接那些照着新图回村的人。"},
	],
}

static func resident_line(site: String, fallback: String, chapter: int, records: Dictionary) -> String:
	for reply: Dictionary in RESIDENT_REPLIES.get(site, []):
		if reply.has("record"):
			if records[reply.record] >= reply.stage:
				return reply.line
		elif chapter >= reply.chapter:
			return reply.line
	return fallback

static var outdoor_points := build_outdoor_points()

static func build_outdoor_points() -> Dictionary:
	var result := SITES.duplicate(true)
	for area: String in ExpeditionBook.SITES:
		if not result.has(area): result[area] = {}
		for key: String in ExpeditionBook.SITES[area]:
			var place: Dictionary = ExpeditionBook.SITES[area][key]
			result[area][key] = {"name":place.name,"role":"调查"+place.name,"idle":place.detail,"pos":Vector2(place.xy[0],place.xy[1]),"color":Color("f0cb82"),"expedition":true}
	result["office"] = Data.STAFF.duplicate(true)
	for slot in range(FARM_PLOT_BEDS.size()):
		result.village["farm_plot_%d" % slot] = {"name": "田地", "farm_slot": slot,
			"pos": FARM_PLOT_BEDS[slot].get_center(), "color": FARM_PLOT_COLOR}
	for map_id in WAYPOINTS:
		result[map_id][WAYPOINT_SITE] = {"name": "传送点", "pos": WAYPOINTS[map_id], "color": WAYPOINT_COLOR}
	for map_id in ECHO_SPRINGS:
		# Terrain reads the interaction anchor from the spring placed on this map.
		result[map_id][ECHO_SPRING_SITE] = {"name": "回声泉水", "pos": Vector2.ZERO, "color": Color("8adfc9")}
	for id in Rooms.ROSTER:
		var room: Dictionary = Rooms.ROSTER[id]
		result[room.map][id] = {"name": room.name, "role": "进入" + room.name, "pos": room.front, "color": Rooms.COLOR, "room": id}
	for id in Inner.PORTALS:
		var link: Dictionary = Inner.PORTALS[id]
		result[link.surface.map][id] = {"name": "夹页镜", "pos": link.surface.pos, "color": Color("c6d8ff")}
		result[link.inner.map][id] = {"name": "回表世界", "pos": link.inner.pos, "color": Color("c6d8ff")}
	return result

const QUEST := {
	Chapter.BRIEFING: {"title": "丢失的地图", "goal": "去归档村找菈雅。", "site": "steward", "line": "预发包断线了。出村向东，沿土路找雾杉林的回传箱。旧路图收在南边纸桥镇的档案馆。", "loot": {"level": 1, "boost": 1}},
	Chapter.FOREST: {"title": "雾杉林的路标", "goal": "检查林间东侧的巡林回传箱。", "site": "cache", "line": "牛来听到掉线警报，把回传箱当成了有人要抢的粮袋。", "boss": "niulai", "level": 3,
		"win": "牛来放下了箱子。北边的路标亮了，沿林道就能走到赤页沙海。", "loot": {"level": 1, "supply": 2}, "coins": 14},
	Chapter.OASIS: {"title": "赤页沙海的断水", "goal": "去绿洲营地找备用阀。", "site": "oasis", "line": "你从旧营地找到了备用阀。带它去沙海东边的供水泵。", "loot": {}},
	Chapter.PUMP: {"title": "赤页沙海的断水", "goal": "把备用阀装到供水泵上。", "site": "pump", "line": "供水泵重新转了起来。渡口送来一份谢礼，海湾的路也通了。", "loot": {"rank": 1, "supply": 2}, "coins": 18},
	Chapter.COAST: {"title": "海雾里的航标", "goal": "沿栈桥找到海德骑士，点亮航标。", "site": "beacon", "line": "潮水把奶蛙困在了灯下。它一紧张就挡着灯，说不肯让船靠岸。", "boss": "naiwa", "level": 5,
		"win": "奶蛙跳回了干地。航标重新点亮，矿洞栈道露出了水面。", "loot": {"level": 1, "boost": 1, "supply": 2}, "coins": 20},
	Chapter.MINE: {"title": "停摆的构建机", "goal": "进矿洞深处，把四区的回传记录接回构建机。", "site": "build", "line": "矿机把正常的回传标成了冲突。GPT公主守着最后一份离线索引。", "boss": "gpt_princess", "level": 7,
		"win": "索引和回传记录对齐了。构建成功，把报告带回村里。", "loot": {"rank": 1}, "coins": 24},
	Chapter.RETURN: {"title": "把报告带回家", "goal": "回归档村，找菈雅交付外测报告。", "site": "steward", "line": "报告收好了。那年雨夜走过的路还夹在旧地图里。\n跟我去档案馆翻开夹页镜。", "loot": {"ball": 5}, "coins": 30},
	Chapter.COMPLETE: {"title": "表世界已通关", "goal": "往归档村南边的版本档案馆，调查夹页镜。", "site": ""},
}

const WILD := {
	"plain": {"name": "背风草籽带", "color": Color("b5d7ba"), "levels": Vector2i(3, 4), "limit": 5, "pets": ["milk_hen", "moss", "shiba", "niulai", "trailbell_fox"], "weights": {"milk_hen": 3}},
	"oasis": {"name": "伏泉湿渠", "color": Color("b5d7ba"), "levels": Vector2i(4, 5), "limit": 3, "pets": ["gauge_froglit", "milk_mouse", "sun_lantern_bloom", "tide"], "weights": {"gauge_froglit": 3}},
	"sea": {"name": "外海潮礁", "color": Color("b5d7ba"), "levels": Vector2i(5, 6), "limit": 4, "pets": ["buoy_otter", "belly_seal", "skate_cat", "tiderig_hare"], "weights": {"buoy_otter": 3}},
	"ship": {"name": "货舱夹道", "color": Color("b5d7ba"), "levels": Vector2i(5, 6), "limit": 2, "pets": ["slice_rat", "pocket_bell_cat", "skate_cat"], "weights": {"slice_rat": 3}},
	"seabed": {"name": "沉钟贝床", "color": Color("b5d7ba"), "levels": Vector2i(5, 7), "limit": 3, "pets": ["buoy_otter", "belly_seal", "tide", "naidou"], "weights": {"buoy_otter": 3}},
	"under": {"name": "回流水道", "color": Color("b5d7ba"), "levels": Vector2i(6, 8), "limit": 4, "pets": ["brick_bell_mole", "gauge_froglit", "redclay_scout", "rivet_automaton"], "weights": {"brick_bell_mole": 3}},
	"volcano": {"name": "火口冷岩", "color": Color("b5d7ba"), "levels": Vector2i(7, 9), "limit": 4, "pets": ["ember", "fire_fan_inspector", "redclay_scout", "rivet_automaton"], "weights": {"ember": 3}},
	"snow": {"name": "雪线脚印", "color": Color("b5d7ba"), "levels": Vector2i(7, 9), "limit": 4, "pets": ["snowmail_pup", "snow_king", "wrong_way_penguin", "wind_fan_finch"], "weights": {"snowmail_pup": 3}},
	"sky": {"name": "索道风口", "color": Color("b5d7ba"), "levels": Vector2i(7, 9), "limit": 2, "pets": ["wind_fan_finch", "starclip_hatchling", "chiikawa_cloud"], "weights": {"wind_fan_finch": 3}},
	"forest": {"name": "林间草场", "color": Color("c5e698"), "levels": Vector2i(2, 4),
		"pets": ["milk_hen", "moss", "banana_cat", "niulai", "shiba", "rest_capybara", "cone_goose", "happy_cat", "yellow_chick",
			"dramatic_prairie_dog", "sneeze_panda", "spin_raccoon", "moo_calf", Monsters.XIAOBA, "luo_xiaohei",
			"court_cockerel", "fold_guard_dog", "pod_slinger", "pebble_ponderer", "bold_brow_painter", "snowmail_pup", "ricepaper_trainee", "petal_puff", "apricot_courier"], "weights": {"milk_hen": 5, "moo_calf": 2}},
	"desert": {"name": "遗迹沙地", "color": Color("ffc58b"), "levels": Vector2i(3, 5),
		"pets": ["milk_mouse", "ember", "naidan", "nailong", "doubao", "slice_rat", "pop_mouth_cat", "shout_goat", "qq_yellow_face", "fire_fan_inspector",
			"sun_lantern_bloom", "burr_hedgehog", "gauge_froglit", "starclip_hatchling", "blue_quill_pupil", "brick_bell_mole"],
		"weights": {"milk_mouse": 5}},
	"coast": {"name": "潮间带", "color": Color("a4e6dc"), "levels": Vector2i(4, 6),
		"pets": ["skate_cat", "tide", "apple_cat", "naiwa", "naidou", "belly_seal", "wrong_way_penguin", "elegant_penguin", "snow_king", "party_kakapo", "tom_cat", "loopy",
			"wind_fan_finch", "buoy_otter", "tiderig_hare"],
		"weights": {"skate_cat": 5}},
	"mine": {"name": "矿脉深处", "color": Color("cbb8ff"), "levels": Vector2i(5, 7),
		"pets": ["maodie", "naidou", "nailong", "gpt_princess", "doubao", "dance_roach", "chiikawa_cloud", Monsters.HACHIWARE, Monsters.USAGI, "heixiu", "keycap_cat", "jerry_mouse",
			"ink_mask_panda", "pocket_bell_cat", "redclay_scout", "rivet_automaton", "ribbon_puppeteer", "golden_morsel"],
		"weights": {"maodie": 5}},
	Inner.RELAY: {"name": "断讯旧草径", "color": Color("aacad1"), "levels": Vector2i(6, 8),
		"pets": ["tide", "naiwa", "naidou", "shiba", "sneeze_panda", "spin_raccoon", "happy_cat", "pop_mouth_cat",
			"nightledger_mage", "trailbell_fox"]},
}

# Named landscape features used for map labels.
const HABITAT := {
	"forest": Rect2(500, 403, 183, 50),
	"desert": Rect2(537, 278, 161, 63),
	"coast": Rect2(147, 302, 94, 79),
	"mine": Rect2(431, 302, 247, 103),
	Inner.RELAY: Rect2(518, 324, 106, 37),
}

static var _layouts: Dictionary = {}

static func layout(map_id: String, room_id: String = "") -> Layout:
	var area := map_id if room_id.is_empty() else room_id
	if not _layouts.has(area):
		var roads := []
		if room_id.is_empty():
			for id in LOCATIONS[map_id].gates:
				if not boundary_fade_gate(GATES[id]):
					roads.append(road_floor(GATES[id]))
		var sites: Dictionary = outdoor_points[map_id] if room_id.is_empty() else Rooms.interiors[room_id]
		var entry := Terrain.read(area, roads, sites)
		if area in ExpeditionBook.SITES and area not in ExpeditionBook.MAPS:
			var occupied: Array[Vector2] = []
			for key: String in entry.points:
				if key not in ExpeditionBook.SITES[area]: occupied.append(entry.points[key].pos)
			for key: String in ExpeditionBook.SITES[area]:
				var requested: Vector2 = entry.points[key].pos
				var best := Vector2.INF
				var cost := INF
				for y in range(-84, 85, 6):
					for x in range(-84, 85, 6):
						var candidate := requested + Vector2(x,y)
						var distance := candidate.distance_squared_to(requested)
						if distance >= cost or not entry.walkable(candidate): continue
						if occupied.any(func(p: Vector2): return p.distance_squared_to(candidate)<23.0*23.0): continue
						best = candidate
						cost = distance
				if best.is_finite():
					entry.points[key].pos = best
					occupied.append(best)
		_layouts[area] = entry
	return _layouts[area]

static func road_floor(gate: Dictionary) -> PackedVector2Array:
	var core: Vector2 = gate.core_edge
	var normal: Vector2 = gate.dir
	var side := normal.orthogonal()
	var shoulder := side * ROAD_HALF_WIDTH
	var mouth: Vector2 = side * gate.core_width
	var taper := core + normal * ROAD_TAPER_DEPTH
	var end: Vector2 = gate.edge
	return PackedVector2Array([core - mouth, taper - shoulder, end - shoulder,
		end + shoulder, taper + shoulder, core + mouth])

static func on_waypoint_base(map_id: String, point: Vector2) -> bool:
	return layout(map_id).on_footprint(WAYPOINT_SITE, point)

static func field_objective(location: String, room: String, chapter: int, inner_step: int, visited: Array, chronicle: Dictionary) -> Dictionary:
	if Inner.contains(location):
		return Inner.objective(inner_step)
	var awaiting_entry := chapter == Chapter.COMPLETE and Inner.ARCHIVE not in visited
	if location == "archive" and awaiting_entry and room.is_empty():
		return {"title": "表世界已通关", "goal": "在档案馆广场调查夹页镜。", "site": "fold_archive"}
	if location == "village" and awaiting_entry:
		return {"title": "表世界已通关", "goal": "找菈雅，或去村南的档案馆翻开夹页镜。", "site": "steward"}
	if location == "village" and chapter == Chapter.COMPLETE and Inner.ARCHIVE in visited:
		return {"title": "表世界已通关", "goal": "可从档案馆的夹页镜返回里世界。", "site": ""}
	var side_quest := Chronicle.objective(location, chronicle)
	if location == "archive" and room != Rooms.ARCHIVE and side_quest.site in Rooms.ROSTER[Rooms.ARCHIVE].points:
		return {"title": side_quest.title, "goal": "进西边的档案阅览室，" + ("翻开交付簿。" if chronicle.archive == 0 else "请岑遥确认签注。"), "site": Rooms.ARCHIVE}
	return QUEST[chapter] if side_quest.is_empty() else side_quest

static func waypoint_arrival(map_id: String) -> Vector2:
	return points(map_id)[WAYPOINT_SITE].pos + Vector2(0, 19)

static func farm_bed(slot: int) -> Rect2:
	var element: Dictionary = layout("village").elements.get("farm_plot_%d" % slot, {})
	return element.get("bounds", FARM_PLOT_BEDS[slot])

static func walkable(map_id: String, point: Vector2, room_id: String = "", ignore_waypoint_base: bool = false) -> bool:
	if room_id.is_empty() and beyond_boundary_fade_side(map_id, point):
		return false
	return layout(map_id, room_id).walkable(point, WAYPOINT_SITE if ignore_waypoint_base else "")

static func room_return(room_id: String) -> Vector2:
	var room: Dictionary = Rooms.ROSTER[room_id]
	return Vector2(room["return"]) + Vector2(points(room.map)[room_id].pos) - Vector2(room.front)

static func road_join_slide(map_id: String, point: Vector2, movement: Vector2) -> Vector2:
	for id in LOCATIONS[map_id].gates:
		var gate: Dictionary = GATES[id]
		var normal: Vector2 = gate.dir
		var along := movement.dot(normal)
		if is_zero_approx(along) or absf(along) < absf(movement.cross(normal)):
			continue
		var offset: Vector2 = point - gate.core_edge
		var depth := offset.dot(normal)
		var next_depth := depth + along
		if depth * along > 0.0 or next_depth < -ROAD_JOIN_APPROACH or next_depth > ROAD_TAPER_DEPTH:
			continue
		var lane := offset.slide(normal)
		if lane.is_zero_approx() or lane.length() > ROAD_HALF_WIDTH:
			continue
		var forward := normal * along
		if walkable(map_id, point + forward):
			continue
		# Share the blocked forward step between moving off the jamb and advancing.
		var step_length := absf(along) / sqrt(2.0)
		var side := point - lane.limit_length(step_length)
		if not walkable(map_id, side):
			continue
		var next := side + forward.limit_length(step_length)
		return next - point if walkable(map_id, next) else side - point
	return Vector2.ZERO

# Only S01 (office ⇄ village) is a real boundary cut instead of a scrolling road.
# Keep the old road spec/physics available for compatibility with authored maps and saves.
static func resume_boundary_fade_side(map_id: String, pos: Vector2) -> Vector2:
	if not beyond_boundary_fade_side(map_id, pos):
		return pos
	var gate: Dictionary = GATES.to_office if map_id == "village" else GATES.to_village
	if not Geometry2D.is_point_in_polygon(pos, road_floor(gate)):
		return pos
	var inward := approach(gate)
	var side: Vector2 = gate.dir.orthogonal()
	var core: Vector2 = gate.core_edge
	var lane := clampf((pos - core).dot(side), -gate.core_width + 0.05, gate.core_width - 0.05)
	var near := inward + side * lane
	return near if walkable(map_id, near) else inward


static func beyond_boundary_fade_side(map_id: String, pos: Vector2) -> bool:
	return (map_id == "village" and pos.x < 0.0) or (map_id == "office" and pos.x >= MAP_SIZE.x)


static func boundary_fade_gate(gate: Dictionary) -> bool:
	return gate.get("road", "") == "studio-village"


static func approach(gate: Dictionary) -> Vector2:
	var edge: Vector2 = gate.core_edge if boundary_fade_gate(gate) else gate.edge
	return edge - gate.dir * ARRIVAL_DEPTH

static func gate_sign_position(map_id: String, gate_id: String) -> Vector2:
	var gate: Dictionary = GATES[gate_id]
	if gate.has("sign_element"):
		var sign: Dictionary = layout(map_id).elements.get(gate.sign_element, {})
		return sign.get("point", approach(gate))
	return approach(gate)

static func exit_at(map_id: String, next: Vector2, movement: Vector2 = Vector2.ZERO) -> String:
	for id in LOCATIONS[map_id].gates:
		var gate: Dictionary = GATES[id]
		var normal: Vector2 = gate.dir
		var boundary := boundary_fade_gate(gate)
		var lead_in := 0.0
		if boundary and not movement.is_zero_approx():
			if movement.dot(normal) <= 0.0:
				continue
			lead_in = BOUNDARY_ENTRY_DEPTH
		var edge: Vector2 = gate.core_edge if boundary else gate.edge
		var half_width: float = gate.core_width if boundary else gate.get("width", PASSAGE_HALF_WIDTH)
		var relative := next - edge
		if relative.dot(normal) >= -lead_in and relative.slide(normal).length() <= half_width:
			return id
	return ""

static func points(map_id: String, room_id: String = "") -> Dictionary:
	return layout(map_id, room_id).points

static func map_residents(map_id: String) -> Dictionary:
	var areas := {"": outdoor_points[map_id]}
	for room: Dictionary in Rooms.ROSTER.values():
		if room.map == map_id:
			areas[room.name] = room.points
	var groups := {}
	for area: String in areas:
		var names := PackedStringArray()
		for site: Dictionary in areas[area].values():
			if site.get("actor", false):
				names.append(site.name)
		if not names.is_empty():
			groups[area] = names
	return groups

static func town_at(map_id: String, point: Vector2) -> String:
	var town: Dictionary = TOWNS.get(map_id, {})
	var area: Rect2 = town.get("area", MAP_BOUNDS)
	return town.get("name", "") if area.has_point(point) else ""

static func encounter_zone(map_id: String, point: Vector2) -> String:
	if map_id == "office":
		return Data.encounter_zone(point)
	if map_id in WILD and area_bounds(map_id).has_point(point) and town_at(map_id, point).is_empty():
		if point.distance_squared_to(points(map_id)[WAYPOINT_SITE].pos) >= 38.0 * 38.0:
			return map_id
	return ""

static func habitat_of(id: String) -> String:
	for map_id in WILD:
		if id in WILD[map_id].pets:
			return map_id
	return ""

static func sightings(id: String) -> String:
	var habitat := habitat_of(id)
	if not habitat.is_empty():
		return "%s · %s" % [LOCATIONS[habitat].name, WILD[habitat].name]
	return Data.pet_zone(id).get("name", "")
