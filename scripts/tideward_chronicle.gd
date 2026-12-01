extends RefCounted

const TITLE := "零号版本"
const COMPLETE := 2
const INITIAL := {"archive": 0, "relay": 0, "press": 0}
const GOALS := {
	"archive": [
		{"site": "delivery_ledger", "goal": "翻开阅览室桌上的旧交付簿。"},
		{"site": "archivist", "goal": "请岑遥确认零号版的签注。"},
		{"site": "", "goal": "已抄录签注。巡线站可能还有零号版的回传。"},
	],
	"relay": [
		{"site": "coolant_valve", "goal": "打开西侧岩壁下的冷却阀。"},
		{"site": "telegraph", "goal": "冷却已恢复。去接通东侧的回传塔。"},
		{"site": "", "goal": "已取得离线记录。带它去潮汐制版所。"},
	],
	"press": [
		{"site": "proof_sheet", "goal": "查看入口北侧的初版校样。"},
		{"site": "printing_press", "goal": "到压印台校对并试印地图。"},
		{"site": "", "goal": "初版已试印，居民修过的路也留在了图上。"},
	],
}

static func has_print_records(progress: Dictionary) -> bool:
	return progress.archive == COMPLETE and progress.relay == COMPLETE

static func objective(location: String, progress: Dictionary) -> Dictionary:
	if location not in GOALS:
		return {}
	var stage: int = progress[location]
	if location == "press" and stage == 1 and not has_print_records(progress):
		var missing := "档案馆签注与巡线记录"
		if progress.archive == COMPLETE:
			missing = "巡线站的离线记录"
		elif progress.relay == COMPLETE:
			missing = "档案馆的交付签注"
		return {"title": TITLE, "site": "", "goal": "试印前还需取得%s。" % missing}
	if location == "archive" and progress.press == COMPLETE:
		return {"title": TITLE, "site": "", "goal": "岑遥已为村民预留了新版地图的位置。"}
	if location == "relay" and progress.press == COMPLETE:
		return {"title": TITLE, "site": "", "goal": "巡线队已经能沿新版地图离开林区。"}
	var task: Dictionary = GOALS[location][stage]
	return {"title": TITLE, "site": task.site, "goal": task.goal}

static func interact(location: String, site: String, progress: Dictionary) -> Dictionary:
	if location not in GOALS:
		return {}
	var stage: int = progress[location]
	match site:
		"delivery_ledger":
			return {"step": maxi(stage, 1), "line": "交付簿夹着旧路图。归档村的泥路本来直通林场，有人用蓝墨水补画了过溪的小桥。"}
		"archivist":
			if progress.press == COMPLETE:
				return {"line": "槐生送来了试印本。我给上夜班的巡线员留了一张，明早他能顺着原来的路回村。"}
			if stage == 0:
				return {"line": "零号版本还是张手画图。你先翻翻桌上的交付簿，看看第一版是谁签的字。"}
			if stage == COMPLETE:
				return {"line": "原件还在簿里。要印新版，可以用你抄下来的签注。"}
			return {
				"step": COMPLETE, "loot": {"level": 1}, "coins": 12,
				"line": "修桥的人签了字。你抄一份，制版时把这段路留在图上。",
			}
		"coolant_valve":
			if stage >= 1:
				return {"line": "冷却管里能听到稳定的水声。水正沿旧运水道回到沙海。"}
			return {"step": 1, "line": "你打开了冷却阀。水沿石壁下的旧管道流进来，东边的回传塔终于能通电了。"}
		"telegraph":
			if stage == 0:
				return {"line": "塔座发烫，合闸杆卡在保护位。先去西侧打开冷却阀。"}
			if stage == COMPLETE:
				return {"line": "回传塔正在记录下一次水位，旧的离线底稿已收好。"}
			return {
				"step": COMPLETE, "loot": {"supply": 2}, "coins": 18,
				"line": "回传塔吐出断线前的记录。暴雨夜，巡线员把被水淹的近路划掉，登记了绕林去渡口的便道。",
			}
		"lineman":
			if progress.press == COMPLETE:
				return {"line": "新版图送到了。以后赶夜路，就给新来的巡线员发这张。"}
			if stage == COMPLETE:
				return {"line": "那晚我和牛来绕了大半圈才把阀门送到。把记录带给制版工吧，下次来送阀门的人就有图了。"}
			return {"line": "水位和路况由我们手抄一份，再传回工作室。塔热的时候，得先开西边的冷却阀。"}
		"proof_sheet":
			return {"step": maxi(stage, 1), "line": "校样的图例留着一行小字。涨潮后以巡线记录为准。纸背盖着归档村的旧签收章。"}
		"printing_press":
			if stage == 0:
				return {"line": "压印台旁夹着几张没核准的版。先去入口边看初版校样，找出要补的那条路。"}
			if stage == COMPLETE:
				return {"line": "试印本已经送到海湾。渔船上的那一叠晾干后，就会送回档案馆。"}
			if not has_print_records(progress):
				return {"line": objective(location, progress).goal}
			return {
				"step": COMPLETE, "loot": {"rank": 1, "ball": 3}, "coins": 30,
				"line": "压印台压出第一张新版图。上面有按时亮起的航标，也有雨夜那条绕林路。槐生先给渡口送了一摞。",
			}
		"printer":
			if stage == COMPLETE:
				return {"line": "明天落潮时再印一批。今夜赶船的人先领，归档村的每户也都有一份。"}
			return {"line": "矿洞的构建机下发新地图，这儿用铜版印成纸图。海上没信号，船上得留个看得见的底稿。"}
	return {}
