extends RefCounted

# Stops are offsets from each map's authored interaction point, in world pixels.
const PROFILES := {
	"rhode": {
		"row": 0, "speed": 31.0, "work": "工单对号",
		"stops": [Vector2.ZERO, Vector2(40, -12), Vector2(26, 18)],
		"places": ["工单架", "分派过道", "回单位"],
		"before": ["先按工位分一摞。", "这张少了接单人。", "回单夹在蓝页里。"],
		"milestone": "qa", "after": ["验收单别折角。", "签好的单放上层。", "这一摞送评审室。"]
	},
	"jiahao": {
		"row": 1, "speed": 30.0, "work": "试扳手",
		"stops": [Vector2.ZERO, Vector2(20, 4), Vector2(8, 20)],
		"places": ["工具箱", "补给架", "发放台"],
		"before": ["扳口再收一格。", "探针装够三支。", "扳手回原槽。"],
		"milestone": "qa", "after": ["回归前再查一遍。", "给伙伴多备一盒。", "有松动就叫我。"]
	},
	"ruoyu": {
		"row": 2, "speed": 30.0, "work": "按键验收",
		"stops": [Vector2.ZERO, Vector2(24, -12), Vector2(-28, -12)],
		"places": ["测试台", "右侧工位", "记录架"],
		"before": ["复现一遍看看。", "先记哪颗键亮。", "这格得再测。"],
		"milestone": "qa", "after": ["签名的墨干了。", "日志也留一份。", "结果递给评审室。"]
	},
	"steward": {
		"row": 3, "speed": 28.0, "work": "展开村图",
		"stops": [Vector2.ZERO, Vector2(34, -8), Vector2(22, 22)],
		"places": ["交接处", "村路口", "广场东沿"],
		"before": ["地图角又卷了。", "东边路标还正。", "这一折朝井边。"],
		"milestone": "complete", "after": ["外测的图收好了。", "给夜路留一份。", "这笔是村里人补的。"]
	},
	"fire_keeper": {
		"row": 4, "speed": 23.0, "work": "护住灯芯",
		"stops": [Vector2.ZERO, Vector2(-34, -2), Vector2(-18, 20)],
		"places": ["留灯处", "旅店小路", "灯架旁"],
		"before": ["灯芯再短一点。", "风从门缝里来。", "这盏给夜归的人。"],
		"milestone": "complete", "after": ["交回的图也得避火。", "夜里这盏还亮。", "门边留一盏。"]
	},
	"priest": {
		"row": 0, "speed": 20.0, "work": "检查提灯",
		"stops": [Vector2.ZERO, Vector2(20, 3), Vector2(5, 18)],
		"places": ["广场东南角", "广场东沿", "南向村路旁"],
		"before": ["灯罩得擦干净。", "这盏够亮到天黑。", "从这里看，路口有点暗。"],
		"milestone": "complete", "after": ["今晚多备一盏灯。", "新图夹在灯下。", "走夜路的人快回来了。"]
	},
	"apprentice": {
		"row": 5, "speed": 32.0, "work": "调试终端",
		"stops": [Vector2.ZERO, Vector2(38, 8), Vector2(-16, 26)],
		"places": ["村口", "东侧土路", "观察点"],
		"before": ["终端还有两格电。", "草叶动了一下。", "桥头再记一笔。"],
		"milestone": "forest", "after": ["回传箱有记录了。", "脚印往林里去了。", "这段路能走通。"]
	},
	"map_reader": {
		"row": 6, "speed": 27.0, "work": "记录脚印",
		"stops": [Vector2.ZERO, Vector2(38, -6), Vector2(14, 26)],
		"places": ["观察点", "广场路沿", "记录处"],
		"before": ["这枚爪印带着泥。", "草尖倒向南边。", "画在上一页旁。"],
		"milestone": "archive", "after": ["蓝墨那笔对上了。", "旧桥和新图各一页。", "签注别夹反。"]
	},
	"rogier": {
		"row": 7, "speed": 29.0, "work": "校准罗盘",
		"stops": [Vector2.ZERO, Vector2(36, 10), Vector2(-24, 22)],
		"places": ["制图点", "广场石沿", "测线处"],
		"before": ["针尖先稳住。", "这段桥往西偏。", "两端得量两次。"],
		"milestone": "archive", "after": ["桥工签的是这里。", "新线正对旧石阶。", "这回把水位也抄上。"]
	},
	"relay_host": {
		"row": 8, "speed": 23.0, "work": "扣紧行囊",
		"stops": [Vector2.ZERO, Vector2(26, 6), Vector2(-22, 18)],
		"places": ["补给台", "站台东沿", "休息点"],
		"before": ["扣子要扣到底。", "水和干粮分开放。", "夜班这包轻些。"],
		"milestone": "relay", "after": ["塔的回信到了。", "给交班人留份水。", "这一包随底稿走。"]
	},
	"guardian_ape": {
		"row": 9, "speed": 25.0, "work": "试桥绳",
		"stops": [Vector2.ZERO, Vector2(36, 8), Vector2(-22, 22)],
		"places": ["桥绳堆", "桥头路沿", "盘绳处"],
		"before": ["这个结还能再紧。", "湿绳得摊开晾。", "多盘一圈备用。"],
		"milestone": "relay", "after": ["夜巡能照图回了。", "旧绳换到干处。", "绳头收好。"]
	},
	"beacon": {
		"row": 10, "speed": 24.0, "work": "检查引航灯",
		"stops": [Vector2.ZERO, Vector2(22, 12), Vector2(4, 34)],
		"places": ["守灯点", "礁口一侧", "栈桥上沿"],
		"before": ["灯罩又沾了盐。", "礁口朝这一边。", "手摇灯挂稳了。"],
		"milestone": "mine", "after": ["晚船见得着岸了。", "栈道那头也亮着。", "盐霜还是得擦。"]
	},
	"dock_vendor": {
		"row": 11, "speed": 24.0, "work": "包好便当",
		"stops": [Vector2.ZERO, Vector2(-16, 8), Vector2(10, 13)],
		"places": ["补给摊", "摊位西沿", "包餐处"],
		"before": ["饭盒系个活结。", "船工的多包一份。", "这包得趁热。"],
		"milestone": "mine", "after": ["晚船的饭还热。", "给巡灯的留一盒。", "靠岸就能取。"]
	},
	"tide_watcher": {
		"row": 12, "speed": 24.0, "work": "读潮位",
		"stops": [Vector2.ZERO, Vector2(32, 10), Vector2(12, 26)],
		"places": ["观潮点", "东侧岸线", "读尺处"],
		"before": ["刻线刚露一格。", "浪头比刚才低。", "这一笔用蓝墨。"],
		"milestone": "mine", "after": ["灯影越过第二格。", "今晚的潮记下了。", "栈道影子在退。"]
	},
	"onion_knight": {
		"row": 13, "speed": 23.0, "work": "掂量水囊",
		"stops": [Vector2.ZERO, Vector2(-12, -12), Vector2(24, 6)],
		"places": ["送餐点", "西侧歇脚处", "锅边"],
		"before": ["壶里还有半壶。", "别把塞子拧歪。", "这份给船工。"],
		"milestone": "mine", "after": ["晚船靠岸再盛。", "锅里留着一份。", "栈道的灯亮啦。"]
	},
	"printer": {
		"row": 14, "speed": 24.0, "work": "检查校样",
		"stops": [Vector2.ZERO, Vector2(-34, 12), Vector2(-14, 31)],
		"places": ["校样桌", "印台一侧", "晾纸处"],
		"before": ["纸边先压平。", "墨要再晾一会。", "版角对齐了。"],
		"milestone": "press", "after": ["试印本先放平。", "签注齐了再收版。", "这一页留给村里。"]
	},
	"merchant": {
		"row": 15, "speed": 24.0, "work": "清点货签",
		"stops": [Vector2.ZERO, Vector2(32, 6), Vector2(-30, 6)],
		"places": ["杂货柜台", "货签架", "收货处"],
		"before": ["货签别压反。", "探针还余一盒。", "进价记在背面。"],
		"milestone": "forest", "after": ["外测的人来得早。", "把种子往前摆。", "柜台留点零钱。"]
	},
	"inn": {
		"row": 16, "speed": 22.0, "work": "叠好客巾",
		"stops": [Vector2.ZERO, Vector2(28, 4), Vector2(-22, 4)],
		"places": ["旅店柜前", "布草台", "登记处"],
		"before": ["巾角要对齐。", "再叠一条干的。", "楼上那间留灯。"],
		"milestone": "complete", "after": ["房间已经收拾好。", "夜归的人用得着。", "灯留到天亮。"]
	},
	"archivist": {
		"row": 17, "speed": 24.0, "work": "核对卷签",
		"stops": [Vector2.ZERO, Vector2(-36, 6), Vector2(18, 24)],
		"places": ["阅览台", "卷架一侧", "盖章台"],
		"before": ["卷签朝外才好找。", "蓝章在这一页。", "摊平再收卷。"],
		"milestone": "archive", "after": ["签注归回原卷。", "借图记录补齐了。", "这枚章认得了。"]
	},
	"rusted_coin": {
		"row": 18, "speed": 23.0, "work": "辨认旧币",
		"stops": [Vector2.ZERO, Vector2(32, 2), Vector2(-26, 18)],
		"places": ["鉴定台", "侧窗", "出库核对处"],
		"before": ["币沿有一道细口。", "斜着才看得清。", "印记正对渡口。"],
		"milestone": "archive", "after": ["和抄件是同个章。", "旧版也要留底。", "这枚先压着图角。"]
	},
	"sekiro": {
		"row": 19, "speed": 31.0, "work": "系水壶",
		"stops": [Vector2.ZERO, Vector2(30, 14), Vector2(-26, 7)],
		"places": ["水壶架", "棚内过道", "出发点"],
		"before": ["绳扣得留活头。", "水晃声刚刚好。", "走前再摸摸壶塞。"],
		"milestone": "coast", "after": ["泵送来的水清了。", "渡口也能添满。", "路上别省这口水。"]
	},
	"lineman": {
		"row": 20, "speed": 28.0, "work": "检修护腕",
		"stops": [Vector2.ZERO, Vector2(34, 10), Vector2(-20, 19)],
		"places": ["值守台", "测线点", "交接处"],
		"before": ["护套松了半扣。", "听听接头声。", "表针没乱跳。"],
		"milestone": "relay", "after": ["回传信号稳了。", "底稿按班次夹。", "交班要写水位。"]
	},
	"ashen_worker": {
		"row": 21, "speed": 26.0, "work": "查检修灯",
		"stops": [Vector2.ZERO, Vector2(35, 5), Vector2(-16, 24)],
		"places": ["交接台", "检灯处", "值班桌边"],
		"before": ["灯轮还能再拧。", "夜班先看指示灯。", "把手套烘干。"],
		"milestone": "return", "after": ["绿灯这回稳了。", "构建单夹这里。", "矿机吐出新图了。"]
	}
}
