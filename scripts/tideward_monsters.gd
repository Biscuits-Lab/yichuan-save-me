extends RefCounted

# Older saves already identify 小猫小八 by this key.
const XIAOBA := "hachiware_cat"
const HACHIWARE := "chiikawa_hachiware"

const DRAW_ROSTER := [
	"happy_cat", "jerry_mouse", "tom_cat", "moo_calf", XIAOBA,
	"yellow_chick", "qq_yellow_face", "elegant_penguin", "fire_fan_inspector", "chiikawa_cloud", HACHIWARE,
	"snow_king", "luo_xiaohei", "heixiu",
]

const ROSTER := {
	"keycap_cat": {
		"name": "键帽猫", "tier": "普通", "type": "纸", "level": 3, "color": Color("cbdd8c"),
		"hp": 18, "force": 1, "xp": 9, "coins": 8, "loot": {"soda": 1}, "intro": "它把测试键盘当琴，正在连按提交键。",
		"moves": [
			{"name": "双击回车", "cue": "两只前爪依次抬起。", "first_bonus": 2},
		],
	},
	"rest_capybara": {
		"name": "放空水豚", "tier": "普通", "type": "冷", "level": 2, "color": Color("9aebea"),
		"hp": 20, "force": 0, "xp": 8, "coins": 7, "loot": {"meal": 1}, "intro": "晒太阳的水豚终于挪了一下，堵住了石路边的座位。",
		"moves": [
			{"name": "慢半拍", "cue": "眯眼抬头，额头顶了过来。", "first_guard": true},
		],
	},
	"cone_goose": {
		"name": "路障鹅", "tier": "普通", "type": "纸", "level": 3, "color": Color("cbdd8c"),
		"hp": 19, "force": 1, "xp": 9, "coins": 9, "loot": {"supply": 1}, "intro": "村里放了个路锥，它认定整条路都是自己的。",
		"moves": [
			{"name": "羽哨冲撞", "cue": "压低长脖子，展开双翅。", "kind": "element"},
		],
	},
	"dramatic_prairie_dog": {
		"name": "回头犬鼠", "tier": "普通", "type": "纸", "level": 3, "color": Color("cbdd8c"),
		"hp": 17, "force": 0, "xp": 9, "coins": 9, "loot": {"boost": 1}, "intro": "小访客本来背对着路口，你一动它就把脸转了过来。",
		"moves": [
			{"name": "回头定格", "cue": "背过脸，等着突然回头。", "surge_every": 3, "surge_bonus": 3},
		],
	},
	"sneeze_panda": {
		"name": "喷嚏熊猫", "tier": "普通", "type": "冷", "level": 3, "color": Color("9aebea"),
		"hp": 19, "force": 0, "xp": 9, "coins": 10, "loot": {"soda": 1}, "intro": "它把鼻子探进了采样袋，酝酿着一个大喷嚏。",
		"moves": [
			{"name": "阿嚏风团", "cue": "把鼻尖缩了起来，前爪也收拢。", "kind": "element"},
		],
	},
	"slice_rat": {
		"name": "披萨搬运鼠", "tier": "普通", "type": "热", "level": 4, "color": Color("ffc58b"),
		"hp": 18, "force": 0, "xp": 10, "coins": 12, "loot": {"meal": 1}, "intro": "它从废弃的外卖纸盒里拖出一整片战利品。",
		"moves": [
			{"name": "热片回旋", "cue": "拽紧披萨尖，准备把整片抡过来。", "recover": 3},
		],
	},
	"pop_mouth_cat": {
		"name": "啵嘴猫", "tier": "普通", "type": "冷", "level": 4, "color": Color("9aebea"),
		"hp": 18, "force": 1, "xp": 10, "coins": 12, "loot": {"boost": 1}, "intro": "它朝峡谷张圆了嘴，每次闭嘴声压表就跳一下。",
		"moves": [
			{"name": "大口音波", "cue": "嘴巴缩成一点，胸口往后收。", "bonus": 2, "recoil": 2},
		],
	},
	"belly_seal": {
		"name": "拍肚海豹", "tier": "普通", "type": "冷", "level": 5, "color": Color("9aebea"),
		"hp": 23, "force": 0, "xp": 11, "coins": 14, "loot": {"supply": 1}, "intro": "栈桥上砰砰作响，原来它在拍自己的圆肚皮。",
		"moves": [
			{"name": "肚皮反拍", "cue": "侧躺露出肚皮，一只鳍高高举起。", "guard_every": 2},
		],
	},
	"dance_roach": {
		"name": "摇摆蟑螂", "tier": "普通", "type": "热", "level": 6, "color": Color("ffc58b"),
		"hp": 20, "force": 1, "xp": 12, "coins": 16, "loot": {"boost": 1}, "intro": "矿车停了，它还在按着构建机失真的节拍跳舞。",
		"moves": [
			{"name": "低血加拍", "cue": "两根触须打着拍子，翅壳开始左右摆。", "half_bonus": 2},
		],
	},
	"party_kakapo": {
		"name": "节拍鸮鹦鹉", "tier": "精英", "type": "热", "level": 4, "color": Color("ffc58b"),
		"hp": 24, "force": 1, "xp": 13, "coins": 16, "loot": {"level": 1}, "intro": "试玩区的测试音箱正在播同一小节，它抓住了每个重拍。",
		"moves": [
			{"name": "节拍点啄", "cue": "先只点一下头，然后短距离啄击。"},
			{"name": "抢拍火羽", "cue": "压低头后向上甩动，耳罩边冒起火羽。", "kind": "element"},
		],
	},
	"spin_raccoon": {
		"name": "转盘浣熊", "tier": "精英", "type": "纸", "level": 4, "color": Color("cbdd8c"),
		"hp": 25, "force": 1, "xp": 13, "coins": 17, "loot": {"rank": 1}, "intro": "滚落的巡林标盘被它踩在脚下，转起来就停不住。",
		"moves": [
			{"name": "环尾扫击", "cue": "环纹大尾巴拖到右侧。"},
			{"name": "转盘举盾", "cue": "先举起两只前爪，再把大尾巴绕到身前。", "kind": "guard"},
		],
	},
	"shout_goat": {
		"name": "音响山羊", "tier": "精英", "type": "热", "level": 5, "color": Color("ffc58b"),
		"hp": 24, "force": 1, "xp": 14, "coins": 18, "loot": {"rank": 1}, "intro": "它被水泵的异响吵醒，决定喊得比水泵还响。",
		"moves": [
			{"name": "前蹄顶", "cue": "一只前蹄抬起，身体前压。"},
			{"name": "拖长高音", "cue": "抬头深吸气，铜铃开始过热。", "kind": "element", "bonus": 2},
		],
	},
	"wrong_way_penguin": {
		"name": "逆路企鹅", "tier": "精英", "type": "冷", "level": 6, "color": Color("9aebea"),
		"hp": 25, "force": 1, "xp": 15, "coins": 20, "loot": {"level": 1}, "intro": "这只企鹅把路标看反了，正往矿洞方向一头扎过去。",
		"moves": [
			{"name": "歪头滑撞", "cue": "把头转向一边，单脚找平衡。"},
			{"name": "逆向冰犁", "cue": "俯身收翅，脚底结上一层霜。", "kind": "element", "guard_every": 1},
		],
	},
	"overheat_kiln": {
		"name": "加班灶兽", "tier": "首领", "location": "office", "type": "热", "level": 8, "color": Color("ffc58b"),
		"clue": "冒烟的设备",
		"pos": Vector2(602, 178), "hp": 33, "force": 1, "xp": 21, "coins": 32, "loot": {"rank": 1}, "intro": "机器已经冒烟，灶兽还端着茶杯，说这一版应该能跑。", "unlock": "released",
		"moves": [
			{"name": "举杯抖火", "cue": "端平茶杯，炉缝里飞出小火星。", "recover": 3},
			{"name": "整炉过热", "cue": "放下茶杯，打开背上整扇炉门。", "kind": "element", "bonus": 2},
		],
	},
	"spindle_cat": {
		"name": "离线转轴猫", "tier": "首领", "location": "mine", "type": "纸", "level": 7, "color": Color("cbdd8c"),
		"clue": "逆转的转轴",
		"pos": Vector2(656, 241), "hp": 31, "force": 2, "xp": 20, "coins": 28, "loot": {"rank": 1}, "intro": "构建机上线以后，废纸卷还在反转，连矿猫都被带着转。", "unlock": "build",
		"moves": [
			{"name": "正转扫尾", "cue": "尾巴沿铜轴绷成直线。"},
			{"name": "反向回卷", "cue": "两爪反推铜轴，散纸开始往身上卷。", "kind": "element", "guard_every": 1},
		],
	},
	"happy_cat": {
		"name": "Happy猫", "tier": "普通", "rarity": "史诗", "type": "冷", "level": 3, "color": Color("9aebea"),
		"hp": 18, "force": 1, "xp": 11, "coins": 11, "loot": {"soda": 1},
		"intro": "灰白小猫两爪扒住玻璃，蹬着后腿连跳。",
		"moves": [
			{"name": "玻璃门连蹦", "kind": "element", "cue": "两只前爪贴上玻璃，双腿越压越低。", "first_bonus": 1},
		],
	},
	"jerry_mouse": {
		"name": "Jerry鼠", "tier": "精英", "rarity": "史诗", "type": "纸", "level": 4, "color": Color("cbdd8c"),
		"hp": 21, "force": 2, "xp": 14, "coins": 15, "loot": {"meal": 1},
		"intro": "测试奶酪从茶水间少了一角，脚印一溜儿跑进走廊。",
		"moves": [
			{"name": "奶酪撞", "cue": "眯起眼，把奶酪楔收到身后。"},
			{"name": "样品弹片", "kind": "element", "cue": "蹲下双手护住样品，两小片开始颤。"},
		],
	},
	"tom_cat": {
		"name": "Tom猫", "tier": "精英", "rarity": "史诗", "type": "冷", "level": 4, "color": Color("9aebea"),
		"hp": 23, "force": 1, "xp": 14, "coins": 16, "loot": {"boost": 1},
		"intro": "抱着小臂站在机房门口，对一切测试结论都很怀疑。",
		"moves": [
			{"name": "反手试探", "cue": "白爪从身前慢慢抬起。"},
			{"name": "揣手护身", "kind": "guard", "cue": "两只白爪一沉，交叠护住胸口。"},
		],
	},
	"moo_calf": {
		"name": "哞哞小牛", "tier": "普通", "rarity": "常见", "type": "纸", "level": 3, "color": Color("cbdd8c"),
		"hp": 20, "force": 1, "xp": 10, "coins": 9, "loot": {"meal": 1},
		"intro": "小牛耷拉着眼睛，忍了两秒还是哞哞叫。",
		"moves": [
			{"name": "哞哞探头", "cue": "眼皮往下耷，黑顶朝前小小地一探。", "first_guard": true},
		],
	},
	XIAOBA: {
		"name": "小猫小八", "tier": "精英", "rarity": "史诗", "type": "纸", "level": 4, "color": Color("cbdd8c"),
		"hp": 22, "force": 1, "xp": 14, "coins": 16, "loot": {"level": 1},
		"intro": "灰白的小猫抬起头，湿漉漉的大眼睛望着你，嘴角抿成一条皱线。",
		"moves": [
			{"name": "打气一拍", "cue": "它皱着小嘴，慢慢抬起一只爪子。"},
			{"name": "便签展卷", "kind": "element", "cue": "它低下头，把折好的便签捧到胸前。", "recover": 2},
		],
	},
	"yellow_chick": {
		"name": "小黄鸡", "tier": "普通", "rarity": "常见", "type": "热", "level": 2, "color": Color("ffc58b"),
		"hp": 17, "force": 1, "xp": 9, "coins": 7, "loot": {"meal": 1},
		"intro": "小黄鸡抱着浅绿小册，眯着眼从书页上方打量你。",
		"moves": [
			{"name": "怀疑回望", "cue": "它合拢半扇书页，眼睛忽然往侧边一瞥。", "surge_every": 3, "surge_bonus": 2},
		],
	},
	"qq_yellow_face": {
		"name": "黄豆人", "tier": "普通", "rarity": "稀有", "type": "热", "level": 4, "color": Color("ffc58b"),
		"hp": 21, "force": 0, "xp": 11, "coins": 12, "loot": {"soda": 1},
		"intro": "圆脸用手遮眼，隔一会儿再从指缝里偷看。",
		"moves": [
			{"name": "捂脸反应", "cue": "抬手遮眼，从指缝偷看了两次。", "kind": "element", "half_bonus": 2},
		],
	},
	"elegant_penguin": {
		"name": "高雅人士企鹅", "tier": "精英", "rarity": "传说", "type": "冷", "level": 6, "color": Color("9aebea"),
		"hp": 27, "force": 2, "xp": 17, "coins": 22, "loot": {"rank": 1},
		"intro": "它推了推墨镜，端着杯子开始认真品鉴你身后的灯塔。",
		"moves": [
			{"name": "墨镜转身", "cue": "推起墨镜，摆好转身的架势。"},
			{"name": "冰杯品鉴", "kind": "element", "cue": "托高冰杯，空着的鳍开始绕圈。", "guard_every": 1},
		],
	},
	"fire_fan_inspector": {
		"name": "火扇巡检员", "tier": "精英", "rarity": "稀有", "type": "热", "level": 5, "color": Color("ffc58b"),
		"hp": 23, "force": 1, "xp": 15, "coins": 18, "loot": {"boost": 1},
		"intro": "巡检员束好长发，把折扇一合，示意可以开始实测。",
		"moves": [
			{"name": "合扇点击", "cue": "把折扇一合，肘尖往后收。"},
			{"name": "开扇火弧", "kind": "element", "cue": "展开整把扇，举到头顶准备横扫。", "bonus": 2},
		],
	},
	"chiikawa_cloud": {
		"name": "ちいかわ", "tier": "普通", "rarity": "传说", "type": "纸", "level": 6, "color": Color("cbdd8c"),
		"hp": 25, "force": 2, "xp": 17, "coins": 22, "loot": {"rank": 1},
		"intro": "小小的矿灯摇啊摇。它边抹眼泪边把检修旗插稳。",
		"moves": [
			{"name": "鼓劲举旗", "cue": "抹了抹眼睛，然后用两只爪子握紧旗杆。", "kind": "element", "half_bonus": 2},
		],
	},
	HACHIWARE: {
		"name": "ハチワレ", "tier": "精英", "rarity": "史诗", "type": "纸", "level": 5, "color": Color("cbdd8c"),
		"hp": 22, "force": 1, "xp": 14, "coins": 16, "loot": {"level": 1},
		"intro": "蓝白小猫拎着挎包，把捡到的路签排好。看到队伍走来，它举爪打了个招呼。",
		"moves": [
			{"name": "便签击掌", "cue": "它直起身子，举起一只小爪。"},
			{"name": "三签应援", "kind": "element", "cue": "它从挎包里抽出三枚折好的纸签。", "recover": 2},
		],
	},
	"snow_king": {
		"name": "雪王", "tier": "精英", "rarity": "传说", "type": "冷", "level": 5, "color": Color("a2e4f4"),
		"portrait_frame": 1,
		"hp": 25, "force": 1, "xp": 16, "coins": 21, "loot": {"soda": 1},
		"intro": "白雪冠在海风里晃了晃。雪王拄着冰淇淋权杖，来给码头送冰饮。",
		"moves": [
			{"name": "权杖敲冰", "cue": "它把冰淇淋权杖往身后一带。"},
			{"name": "雪顶旋杖", "kind": "element", "cue": "权杖升过肩，冰淇淋尖上的冷气开始打旋。", "recover": 2},
		],
	},
	"luo_xiaohei": {
		"name": "小黑", "tier": "精英", "rarity": "史诗", "type": "冷", "level": 4, "color": Color("8edcbf"),
		"hp": 22, "force": 2, "xp": 15, "coins": 16, "loot": {"boost": 1},
		"intro": "林间露出一对亮眼睛。小黑伏低身子，长尾悄悄翘了起来。",
		"moves": [
			{"name": "影爪扑击", "cue": "前爪贴地，长尾抬向背后。"},
			{"name": "长尾护身", "kind": "guard", "cue": "它把尾巴盘高，再向胸前收拢。"},
		],
	},
	"heixiu": {
		"name": "嘿咻", "tier": "普通", "rarity": "稀有", "type": "纸", "level": 5, "color": Color("bdde9e"),
		"hp": 17, "force": 1, "xp": 12, "coins": 13, "loot": {"soda": 1},
		"intro": "小黑的尾巴分身在轨道边弹了两下，黑团上的浅色圆眼跟着转过来。",
		"moves": [
			{"name": "团影弹起", "cue": "黑团贴地压扁了一点，下一刻就弹起来。", "first_bonus": 2},
		],
	},
}

static var bosses_by_map := group_bosses_by_map()

static func can_capture(id: String) -> bool:
	return id in ROSTER and ROSTER[id].tier != "首领"

static func group_bosses_by_map() -> Dictionary:
	var grouped := {}
	for id in ROSTER:
		if can_capture(id):
			continue
		var location: String = ROSTER[id].location
		if not grouped.has(location):
			grouped[location] = []
		grouped[location].append(id)
	return grouped

static func action(id: String, turn: int, hp: int, max_hp: int) -> int:
	var spec: Dictionary = ROSTER[id]
	if spec.moves.size() < 2:
		return 0
	var interval := 2 if spec.tier == "首领" and hp * 2 <= max_hp else 3
	return int(turn % interval == 0)
