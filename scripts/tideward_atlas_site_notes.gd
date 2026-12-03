extends RefCounted

const Graph = preload("res://scripts/tideward_atlas_graph.gd")
const Progress = preload("res://scripts/tideward_expedition_state.gd")
const Chronicle = preload("res://scripts/tideward_chronicle.gd")

const QUEST_INK := Color("a34f38")
const SHOP_INK := Color("9b722d")
const SPRING_INK := Color("378273")
const WAYPOINT_LIT_INK := Color("4a8099")
const WAYPOINT_UNLIT_INK := Color("ae713f")

# Short cartographic labels and player-facing field notes. A site's full name and
# position still come from the same record used by its interaction in the field.
const NOTES := {
	"oasis": ["营地", "沙海西南的值守营地。水泵交接簿记着，供水泵的备用阀就放在这里。"],
	"pump": ["水泵", "这座泵把绿洲的水送往海湾渡口。值守员在泵边核对供水记录，交接簿收在附近的帐篷里。"],
	"farm": ["种子", "村里的种子袋。初次务农可以在这里领田和种子，再去田畦播种。"],
	"cache": ["回传", "巡林员用这只箱子回报林间路况。旁边的绳索连着警报，检查箱子时可以辨认路标。"],
	"coolant_valve": ["冷却", "巡线站西侧的冷却阀控制旧运水管。先让管道过水，东侧的回传塔才能合闸。"],
	"telegraph": ["回传", "巡线站用这座塔传送水位和路况。塔座接着西侧的冷却管，塔内留有断线前的记录。"],
	"build": ["构建", "矿井深处的构建机在此汇合各地的回传。矿票和离线索引都是核对回程路线的凭据。"],
	"proof_sheet": ["校样", "制版所保留的第一张校样。可以对照图例、签收章与巡线记录，查出哪一段路需要补印。"],
	"printing_press": ["压印", "制版工在这里校对、试印地图。档案馆的签注和巡线站的底稿都要在压印前核准。"],
	"inner_rest": ["补给", "倒页档案馆给巡线人留下的补给箱。可在箱旁整理补给，让同行伙伴歇脚。"],
	"inner_valve": ["旁路", "夹页里的旁路阀控制旧塔的冷却水。可以在这里查看水流，再到转发塔核对线路。"],
	"inner_tower": ["旧塔", "旧转发塔留有另一份巡线底稿。接通旁路供水后，可以在塔边查阅回传记录。"],
	"inner_print": ["印版", "夹页制版所保存的旧印版。在这里对照新旧路线和巡线员留下的签字。"],
	"echo_spring": ["泉水", "取水可恢复同行和后备伙伴的全部体力，也能唤醒倒下的伙伴。每处泉水只能取用一次。"],
	"bench": ["工台", "用铜币扩建鸡窝的工作台。升级后会开放更多草窝。"],
	"nests": ["草窝", "奶鸡在草窝里产蛋。等奶蛋成熟，就能从对应的窝里取走。"],
	"basket": ["蛋篮", "收来的奶蛋放在篮中。敲开一枚，就能认识蛋里孵出的伙伴。"],
	"steward": ["菈雅", "菈雅在村里收发外测委托。巡线时遇见的断路、潮时和回程，都可以带回来与她核对。"],
	"map_reader": ["观察", "希里斯保管林区的野外观察簿。找她可查雾杉林一带的出没记录。"],
	"tide_watcher": ["观察", "菈妮保管潮间带的观察簿。找她可查回声海湾一带的伙伴出没记录。"],
	"relay_host": ["补给", "七本枪在巡线站照看炉火。找他歇脚，可以恢复伙伴体力，补齐药剂和捕获球。"],
	"dock_vendor": ["商贩", "硫酸钠饼干在渔港卖补给。出海前可以在摊位查看货品、添置道具。"],
	"printer": ["制版", "槐生负责把校样制成纸图。档案馆的签注、巡线记录和海湾试印本都经他的手。"],
	"merchant": ["商店", "路德维希照看归档杂货铺。在柜台交谈可以选购补给，也可以打听伙伴招募。"],
	"inn": ["旅店", "托莲娜守着归档旅店的柜台。在这里登记休息，也可以为下一趟路准备补给。"],
	"archivist": ["档案", "岑遥保管档案馆的交付簿。可以带着抄下的路图找她核对签注。"],
	"lineman": ["巡线", "向殊值守巡线站，手抄水位和路况。值守日志里的停塔记录可以和他核对。"],
	"rhode": ["工单", "罗德负责给工作室派工。到他的工位可以了解伙伴验收和提审的顺序。"],
	"jiahao": ["补给", "巡礼负责办公室的补给。找他可以恢复伙伴体力，补齐基础道具。"],
	"ruoyu": ["验收", "月之血姬负责 QA 验收。把伙伴带到她的工位，通过验收后才能找杨梓亮提审。"],
	"yang": ["提审", "杨梓亮负责最后的提审。先拿到 QA 签字，再带着通过验收的版本来找他。"],
	"foot": ["潮尺", "桥脚的刻度用来量水位。对照石上的湿痕和档案馆的旧图，可以判断桥面何时进水。"],
	"sign": ["路牌", "村口并排立着两块路牌。巡线人将桥面、潮时和绕行方向记在这里，供后来的人辨路。"],
	"chart": ["图桌", "菈雅摊放旧路图的桌子。村口的桥和通往渡口的小路都可以在图上对照。"],
	"jetty": ["码头", "夜班船靠泊的第七码头。港阶留下的干湿痕能和潮尺对读，用来判断靠岸的时段。"],
	"index": ["索引", "矿井留下的离线索引。可用它对照检修笼的旧轨、矿票和换班人的回程记录。"],
	"ledger": ["返程", "倒页档案馆的返程簿。翻看同一班次的两份记录，可以对照返程栏里缺少的名字。"],
	"yesterday": ["低渠", "昨夜潮位留下的低水道。水痕和旁路阀都在这张夹页上，与今晨的站台相互对照。"],
	"today": ["高台", "巡线站今晨露出的高台。从这里可以辨认旧塔的位置，对照昨夜低水道的水痕。"],
	"hinge": ["潮铃", "潮铃挂在两张站台夹页的交接处。巡线人用它核对昨夜与今晨的潮时。"],
	"plate": ["印版", "这块印版用于叠合路线、潮时和返程记录。可在制版所核验夹页里的行程。"],
	"edition": ["装订", "首印地图在这张桌上装订。定稿时可以在这里选择袖珍本或村口挂图。"],
	"trace": ["压印", "旧路在纸上留下的压印。把桥脚刻度与交付记录合在一起，能找回原稿上的路。"],
	"pocket": ["图版", "档案馆保存旧图版的地方。出库记录留着铜版如何从村里送往海湾的线索。"],
	"bell": ["站台", "上下两层站台共用值守铃。可对照钟的原读数和巡线记录，查出铃声相差多久。"],
	"plain1": ["风塔", "登塔可以同时看见两片草浪。对照倒伏方向和塔旗，就能辨认通往沙地的路。"],
	"plain2": ["旧渡", "牧人过河的旧渡口。渡板和风屏相连，驿站可供赶路的伙伴歇脚。"],
	"plain3": ["地桩", "草原上的地桩固定着风屏。沿倒伏的草浪找桩，可以分辨牧路和渡路。"],
	"plain4": ["风筝", "满穗守着草原上的旧风筝。风筝和塔旗都能用来观察林缘风向。"],
	"oasis1": ["水井", "水市的试水井通向棚底暗渠。满穗在井边照看试水杆，能帮巡线人辨清来水的方向。"],
	"oasis2": ["饮水", "这支浮标记录营地的饮水。与航标浮标对读，可以辨清两支水槽各把水送到哪里。"],
	"oasis3": ["航标", "这支浮标监看航标的冷却水。下到水槽边，可以和营地一侧的读数对照。"],
	"oasis4": ["旁通", "井壁低渠中的旁通阀。阀门接通慢槽，让去往营地和航标的两支水路持续供水。"],
	"sea1": ["浮标", "旧浮台旁的浮标没有铃声。夜班的票号和潜钟编号能帮你核对这一段换班航线。"],
	"sea2": ["礁门", "从碎礁之间可以同时看见北泊位的甲板灯和南泊位的潜钟绳，在这里判断先查哪一侧。"],
	"ship1": ["配重", "餐梯靠配重升到甲板。船员推餐经过时，需要先配平两侧的重量。"],
	"ship2": ["票夹", "夹子里留着夜班船票。票上的编号可以用来核对换班航线。"],
	"ship3": ["货栈", "夜班甲板的货物在这里中转。沿甲板核查票据时，巡线路线会经过货栈。"],
	"ship4": ["值房", "轮机值房是祝弦值夜的地方，也是船上的歇脚点。夜班的交接可以在这里核实。"],
	"ship5": ["救筏", "救生筏系在船尾。在甲板勘路时，可用它辨认船尾方向。"],
	"seabed1": ["浮绳", "潜线上的换绳点。潜水人要在这里换系安全绳，循索前往沉钟。"],
	"seabed2": ["沉钟", "海床上留下的潜钟。对齐钟声、核对钟号，可以追查潜线的夜班记录。"],
	"seabed3": ["缆沟", "旧缆绳伏在海床沟底。沿潜线追查换班航路时，要顺着这条沟前进。"],
	"seabed4": ["壁刻", "贝壳旁的壁刻是潜水路上的地标，可以在海床调查时辨认位置。"],
	"seabed5": ["尾舱", "沉船留下的尾舱位于海床调查线上，可用来定位沉船的尾部。"],
	"under1": ["木道", "祝弦在木工道附近值守。观察木屑的漂流方向，能找到通往回流码头的路。"],
	"under2": ["回流", "水位差让旧码头重新成为渡口。这里可供歇脚，也能观察通往火口和雪坡的两组痕迹。"],
	"under3": ["水尺", "干码头留下的水尺。将刻度同矿票和运水记录对照，可以校核矿井的回程路线。"],
	"volcano1": ["听汽", "在山坡的听汽台辨认喷口声响。蒸汽的先后次序是校准山站压力表的依据。"],
	"volcano2": ["母表", "火口测站的基准压力表。红表的读数用来和雪线的基准刻度对照。"],
	"volcano4": ["邮袋", "山路的邮袋留在赤炉旁，是巡线时辨认火口邮路的地标。"],
	"snow1": ["脚印", "脚印留在背风处。沿着不易被新雪掩过的痕迹，可以寻找雪线的测站。"],
	"snow2": ["母尺", "雪线测站的基准尺。巡线人在这里记录冰线，与火口一侧的读数对照。"],
	"snow4": ["绳桩", "积雪旁的绳桩固定着山路拉绳，在雪中也能凭它辨认方向。"],
	"sky1": ["风标", "风标立在云桥旁，可以查看桥面的风向，辨认空中站台的位置。"],
	"sky2": ["票亭", "停云守着空席售票亭。这里是辨认航邮班次和站台的地标。"],
	"sky3": ["铃楼", "站里用铃楼报末班。勘查航邮路线时，可以在这里核对班次。"],
	"sky4": ["航邮", "航邮在高处的站台交接。循云桥来到这里，可以查访山线上空的邮路。"],
	"G1": ["园屋", "栗婆守着园边的小屋。旧灯和屋檐上的挂钩都在这里，殿后的小路也通回屋前。"],
	"G4": ["碑圃", "园圃里留着一盏没有刻字的灯龛，可以在这里辨认纹饰，为无主灯留一个位置。"],
	"P4": ["闲垄", "空垄边立着几盏歪倒的瓜灯。调整灯影，可以在篱边观察夜里来授粉的蛾。"],
	"N4": ["石阶", "渡亭旁的石阶贴近水面。扶绳上的高低绳结，关系到矮小的旅客能否走到亭里。"],
	"K4": ["阁楼", "阁楼保存着乐师的铜簧。循磨痕核对三件铜簧的位置，可以在回廊试听和弦。"],
	"C5": ["市集", "城中的市集随潮水涨落。艾妲在广场照看港务，钟楼试闸后的港规也在这里商议。"],
	"C6": ["贝庭", "庭里铺着旧摊位留下的地砖。退潮时或站在浮台上，可以按叫卖声辨认摊号。"],
	"T4": ["吊篮", "检修员靠吊篮穿过钟塔的慢摆。观察摆动节奏，能找到安全的上篮时机。"],
}

const BOOK_LABELS := {"delivery_ledger": "交付", "water_log": "水簿", "mine_log": "交接", "rejected_routes": "删改"}

# Resolve playable steps on opening a leaf, including tasks with alternate targets.
static func quest_sites(area: String, game: Node) -> Dictionary:
	var result := {}
	var record: Dictionary = game.expedition.record
	var main := Progress.main_task(record)
	for quest: String in Graph.Expedition.QUESTS:
		if not Progress.available(quest, record, main):
			continue
		for anchor: String in Progress.targets(quest, record):
			var target := anchor.get_slice(".", 0)
			if target == area:
				result[anchor.get_slice(".", 1)] = true
			elif Graph.Rooms.atlas_parent(target) == area:
				result[target] = true
	if area == "office" and not game.released:
		if game.qa_passed:
			result["yang"] = true
		elif game.party.any(func(member: Dictionary) -> bool: return member.id != game.active_member().id):
			result["ruoyu"] = true
	var parent := Graph.parent_map(area)
	if parent in Chronicle.GOALS and (area == parent or area == Graph.Rooms.ARCHIVE):
		var room := "" if area == parent else area
		var objective := Graph.World.field_objective(parent, room, game.chapter, game.inner_step, game.visited, game.chronicle)
		if not String(objective.site).is_empty():
			result[objective.site] = true
	return result

static func facility_ink(area: String, key: String, site: Dictionary, game: Node) -> Color:
	if key == Graph.World.WAYPOINT_SITE:
		return WAYPOINT_LIT_INK if area in game.active_waypoints else WAYPOINT_UNLIT_INK
	if key == Graph.World.ECHO_SPRING_SITE and area not in game.echo_springs_used and Graph.World.echo_spring_present(area, game.chapter, game.inner_step):
		return SPRING_INK
	if site.get("room", "") == Graph.Rooms.STORE or key in Graph.World.SHOPS:
		return SHOP_INK
	return Color.TRANSPARENT

static func badge(key: String, site: Dictionary) -> String:
	if NOTES.has(key):
		return NOTES[key][0]
	return BOOK_LABELS.get(key, String(site.name).trim_suffix("》").right(2))

static func description(map_id: String, key: String, site: Dictionary) -> String:
	if NOTES.has(key):
		return NOTES[key][1]
	if Graph.Rooms.BOOKS.has(key):
		var book: Dictionary = Graph.Rooms.BOOKS[key]
		return "%s。%s" % [book.heading, String(book.body).get_slice("\n\n", 0)]
	var record: Dictionary = Graph.Expedition.SITES.get(map_id, {}).get(key, {})
	if not String(record.get("detail", "")).is_empty():
		return record.detail
	if not String(site.get("idle", "")).is_empty():
		return site.idle
	return String(site.get("role", "调查" + String(site.name))) + "。"
