extends RefCounted

const STORE := "general_store"
const INN := "inn_room"
const ARCHIVE := "archive_hall"
const COOP := "coop"
const EXIT := "leave_room"
const COLOR := Color("eec890")
const STOREKEEPER := "路德维希"
const INNKEEPER := "托莲娜"

static func atlas_parent(room: String) -> String:
	return "village" if room == COOP else ROSTER.get(room, {}).get("map", "")

static func atlas_name(room: String) -> String:
	return "鸡窝" if room == COOP else ROSTER[room].name

# Door coordinates are on the exterior art. The south-facing threshold and
# the walkable area use the corresponding interior art's coordinates.
const ROSTER := {
	STORE: {
		"name": "归档杂货铺", "map": "village", "front": Vector2(556, 198), "return": Vector2(555, 232),
		"exit": Vector2(384, 466),
		"points": {
			"merchant": {"name": STOREKEEPER, "role": "与%s交谈" % STOREKEEPER, "pos": Vector2(310, 237), "color": COLOR, "actor": true},
		},
	},
	INN: {
		"name": "归档旅店", "map": "village", "front": Vector2(198, 178), "return": Vector2(198, 218),
		"exit": Vector2(384, 468),
		"points": {
			"inn": {"name": INNKEEPER, "role": "到旅店柜台登记", "pos": Vector2(249, 198), "color": COLOR, "actor": true},
		},
	},
	ARCHIVE: {
		"name": "档案阅览室", "map": "archive", "front": Vector2(197, 184), "return": Vector2(197, 216),
		"exit": Vector2(384, 461),
		"points": {
			"delivery_ledger": {"name": "交付簿", "role": "翻开交付簿", "pos": Vector2(294, 251), "color": COLOR},
			"archivist": {"name": "岑遥", "role": "与岑遥交谈", "pos": Vector2(490, 247), "color": COLOR, "actor": true},
		},
	},
	"chart_store": {
		"name": "图版库", "map": "archive", "front": Vector2(541, 181), "return": Vector2(543, 220),
		"exit": Vector2(384, 465),
		"points": {
			"chart_case": {"name": "出库抄件", "role": "翻看出库抄件", "pos": Vector2(241, 264), "color": COLOR},
			"rusted_coin": {"name": "锈斑金币", "role": "找锈斑金币认旧版", "pos": Vector2(427, 249), "color": COLOR, "actor": true,
				"idle": "这枚旧币背面有渡口的印记。西架的出库抄件也盖着章，读读看，你就知道铜版借给谁了。"},
		},
	},
	"forest_hut": {
		"name": "巡林工棚", "map": "forest", "front": Vector2(663, 173), "return": Vector2(665, 203),
		"exit": Vector2(384, 464),
		"points": {
			"patrol_notes": {"name": "巡林笔记", "role": "翻看巡林笔记", "pos": Vector2(174, 245), "color": COLOR},
			"sekiro": {"name": "Sekiro", "role": "和 Sekiro 说话", "pos": Vector2(399, 267), "color": COLOR, "actor": true,
				"idle": "先喝口水。东边回传箱旁有两行重脚印，像是牛来留下的。过去之前，先照看好你的伙伴。"},
		},
	},
	"relay_room": {
		"name": "巡线值班室", "map": "relay", "front": Vector2(405, 163), "return": Vector2(402, 204),
		"exit": Vector2(384, 466),
		"points": {
			"relay_log": {"name": "值守日志", "role": "翻开值守日志", "pos": Vector2(168, 274), "color": COLOR},
			"lineman": {"name": "向殊", "role": "与向殊交谈", "pos": Vector2(466, 257), "color": Color("c5e698"), "actor": true},
		},
	},
	"desert_tent": {
		"name": "沙海值守帐篷", "map": "desert", "front": Vector2(648, 112), "return": Vector2(646, 130),
		"exit": Vector2(384, 460),
		"points": {
			"water_log": {"name": "水泵交接簿", "role": "翻开水泵交接簿", "pos": Vector2(295, 305), "color": COLOR},
		},
	},
	"lighthouse_room": {
		"name": "回声航标塔", "map": "coast", "front": Vector2(682, 135), "return": Vector2(671, 167),
		"exit": Vector2(380, 466),
		"points": {
			"tide_log": {"name": "点灯记录", "role": "翻开点灯记录", "pos": Vector2(214, 220), "color": Color("a8c9ff")},
		},
	},
	"mine_watch": {
		"name": "矿井值班室", "map": "mine", "front": Vector2(91, 251), "return": Vector2(97, 291),
		"exit": Vector2(384, 466),
		"points": {
			"mine_log": {"name": "构建交接单", "role": "查看构建交接单", "pos": Vector2(227, 236), "color": Color("cbb8ff")},
			"ashen_worker": {"name": "燃烬者", "role": "问问燃烬者", "pos": Vector2(434, 244), "color": COLOR, "actor": true,
				"idle": "夜班交接单在桌上。构建机头顶还是红灯，等它转绿，通往制版所的闸门才会抬起来。"},
		},
	},
}

const BOOKS := {
	"rejected_routes": {
		"title": "删改簿", "folio": "倒页档案馆 · 未刊路线",
		"heading": "留在纸背的路",
		"body": "退回意见｜路径和正式版不符。\n\n暴雨那晚，小桥还不能走。巡线员沿东边的旧石道拐了很远，摸到断讯巡线站，才把村里的信送过去。\n\n底稿仍在转发塔里，去印版前先把它带回来。",
		"confirm": "带走这页路图",
	},
	"delivery_ledger": {
		"title": "交付簿", "folio": "零号版本 · 首次外测",
		"heading": "手绘路图",
		"body": "放行范围｜归档村、林道渡口\n\n村南的小桥修好后，从井边出发的人可以不再绕过整个苗圃。修桥的人用蓝墨水补画了过溪的路，在纸角签了名。\n\n换新版时留一份签注，免得下次又把居民用的路覆盖掉。",
		"confirm": "记下交付页",
	},
	"chart_case": {
		"title": "出库抄件", "folio": "图版库 · 西架第七格",
		"heading": "海湾借出的铜版",
		"body": "空格里原先放的是归档村南线铜版。借出人是潮汐制版所的槐生。\n\n备注里夹着一段绳结。沿海的领图人用不同绳结分辨图幅，即使摸黑也能找到去渡口的那张。",
	},
	"patrol_notes": {
		"title": "巡林笔记", "folio": "雾杉林 · 雨前巡线",
		"heading": "从溪边到回传箱",
		"body": "雨一大，沿溪的路就比杉林小径先没在水里。东侧工棚留着几根备用路桩。\n\n巡线人会在日落前查一遍回传箱。离线时先用纸记，再带去雾杉巡线站。",
	},
	"relay_log": {
		"title": "值守日志", "folio": "雾杉巡线站 · 夜班交接",
		"heading": "断线后的值班顺序",
		"body": "值班人｜向殊\n\n报警后先看西边冷却阀，再去东边回传塔合闸。管道有水声才能合闸。\n\n林路和水位都留一份纸本。回传晚了，去渡口的人还能照底稿走。",
	},
	"water_log": {
		"title": "水泵交接簿", "folio": "赤页沙海 · 值守帐篷",
		"heading": "渡口的第一桶水",
		"body": "水先过一遍沙滤，再把夜里蓄的第一桶送去海湾。\n\n备用阀放在西南边的绿洲营地。值守员修好水泵后记下当天的第一笔水位，等雾杉巡线站回传。",
	},
	"tide_log": {
		"title": "点灯记录", "folio": "回声海湾 · 塔内留档",
		"heading": "让晚船看得见岸",
		"body": "守灯人会在涨潮前擦净透镜，第一束光对准东北礁口。\n\n起雾时去矿洞的栈道只能靠灯辨认。海德把手摇灯留在塔下，给当晚多出来的渔船指路。",
	},
	"mine_log": {
		"title": "构建交接单", "folio": "鸣铁矿洞 · 夜班",
		"heading": "从矿机到制版所",
		"body": "构建机对齐各地的回传之后，电子版先交工作室。第二份留在东边的潮汐制版所。\n\n海上的船收不到更新。点灯当晚，槐生要赶在落潮前把纸图印出来。",
	},
}

static var interiors := build_interior_points()

static func build_interior_points() -> Dictionary:
	var points := {}
	for id in ROSTER:
		var room: Dictionary = ROSTER[id]
		points[id] = room.points.duplicate()
		points[id][EXIT] = {"name": "出口", "role": "离开" + room.name, "pos": room.exit, "color": COLOR}
	return points
