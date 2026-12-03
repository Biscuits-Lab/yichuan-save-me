extends RefCounted

enum Step { RECORD, VALVE, RELAY, PRESS, COMPLETE }

const TITLE := "未刊路线"
const ARCHIVE := "inner_archive"
const RELAY := "inner_relay"
const PRESS := "inner_press"
const MAPS := [ARCHIVE, RELAY, PRESS, "G", "P", "N", "H"]
const REQUIRED := {ARCHIVE: Step.RECORD, RELAY: Step.VALVE, PRESS: Step.PRESS}
const PHASE_MAPS := ["", ARCHIVE, RELAY, RELAY, PRESS]
const PORTALS := {
	"fold_archive": {
		"surface": {"map": "archive", "pos": Vector2(455, 220), "spawn": Vector2(455, 251)},
		"inner": {"map": ARCHIVE, "pos": Vector2(540, 362), "spawn": Vector2(540, 392)},
	},
	"fold_relay": {
		"surface": {"map": "relay", "pos": Vector2(524, 191), "spawn": Vector2(524, 227)},
		"inner": {"map": RELAY, "pos": Vector2(418, 348), "spawn": Vector2(418, 319)},
	},
	"fold_press": {
		"surface": {"map": "press", "pos": Vector2(668, 233), "spawn": Vector2(652, 263)},
		"inner": {"map": PRESS, "pos": Vector2(607, 221), "spawn": Vector2(612, 254)},
	},
}

const STEPS := [
	{"map": ARCHIVE, "site": "rejected_routes", "task": "收录被删去的路图",
		"goal": "翻阅倒页档案馆的删改簿。",
		"line": "删改簿夹着一张没排进正式版的手绘图。东侧石路通往旧巡线站，底稿就在那里。", "loot": {"supply": 2}},
	{"map": RELAY, "site": "inner_valve", "task": "给旧线路接上旁路",
		"goal": "去断讯巡线站打开西侧旁路阀。",
		"line": "管道有水声了。东侧的转发塔能再试一次合闸。", "loot": {}},
	{"map": RELAY, "site": "inner_tower", "task": "取回断线时的底稿",
		"goal": "在断讯巡线站东侧接通转发塔。",
		"line": "旧塔打出当晚的底稿。向东去逆潮制版所，把这条路压进新版。", "loot": {"boost": 1, "level": 1}},
	{"map": PRESS, "site": "inner_print", "task": "让未刊路线通过校验",
		"goal": "把底稿带到逆潮制版所的旧印版。",
		"line": "旧索引只承认当晚留下的记录。通过这次校验，它就会交出制版权限。",
		"win": "旧版印记与底稿对上了。未刊路线已经入档，表里两边都能找到这条路。",
		"loot": {"level": 1, "rank": 1, "ball": 4}, "coins": 40},
]

static func contains(map_id: String) -> bool:
	return map_id in MAPS

static func surface_link_open(link: Dictionary, unlocked: bool, visited: Array) -> bool:
	return unlocked and (link.inner.map == ARCHIVE or link.inner.map in visited)

static func objective(step: int) -> Dictionary:
	if step == Step.COMPLETE:
		return {"title": TITLE + " · 已入档", "site": "", "goal": "两界的夹页镜均可往返。"}
	var current: Dictionary = STEPS[step]
	return {"title": TITLE, "site": current.site, "goal": current.goal}
