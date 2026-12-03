extends RefCounted

# Older saves already identify 小猫小八 by this key.
const XIAOBA := "hachiware_cat"
const HACHIWARE := "chiikawa_hachiware"
const USAGI := "chiikawa_usagi"

const DRAW_ROSTER := [
	"happy_cat", "jerry_mouse", "tom_cat", "moo_calf", XIAOBA,
	"yellow_chick", "qq_yellow_face", "elegant_penguin", "fire_fan_inspector", "chiikawa_cloud", HACHIWARE, USAGI,
	"snow_king", "luo_xiaohei", "heixiu", "loopy",
	"court_cockerel", "fold_guard_dog", "ink_mask_panda", "pod_slinger",
	"sun_lantern_bloom", "wind_fan_finch", "pebble_ponderer", "pocket_bell_cat",
	"nightledger_mage", "trailbell_fox",
	"redclay_scout", "rivet_automaton", "burr_hedgehog", "buoy_otter",
	"tiderig_hare", "gauge_froglit", "bold_brow_painter", "snowmail_pup",
	"starclip_hatchling", "ricepaper_trainee", "blue_quill_pupil", "ribbon_puppeteer",
	"brick_bell_mole", "petal_puff", "golden_morsel", "apricot_courier",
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
		"name": "杰瑞", "tier": "精英", "rarity": "史诗", "type": "纸", "level": 4, "color": Color("cbdd8c"),
		"hp": 21, "force": 2, "xp": 14, "coins": 15, "loot": {"meal": 1},
		"intro": "测试奶酪从茶水间少了一角，脚印一溜儿跑进走廊。",
		"moves": [
			{"name": "奶酪撞", "cue": "眯起眼，把奶酪楔收到身后。"},
			{"name": "样品弹片", "kind": "element", "cue": "蹲下双手护住样品，两小片开始颤。"},
		],
	},
	"tom_cat": {
		"name": "汤姆", "tier": "精英", "rarity": "史诗", "type": "冷", "level": 4, "color": Color("9aebea"),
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
		"name": "不知火舞", "tier": "精英", "rarity": "稀有", "type": "热", "level": 5, "color": Color("ffc58b"),
		"hp": 23, "force": 1, "xp": 15, "coins": 18, "loot": {"boost": 1},
		"intro": "不知火舞束好长发，把折扇一合，示意可以开始实测。",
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
	USAGI: {
		"name": "乌萨奇", "tier": "精英", "rarity": "史诗", "type": "热", "level": 5, "color": Color("ffc58b"),
		"hp": 23, "force": 1, "xp": 14, "coins": 17, "loot": {"level": 1},
		"intro": "两只长耳晃了晃，乌萨奇「呀哈」一声蹦到路边。",
		"moves": [
			{"name": "伏耳弹扑", "cue": "它伏低长耳和圆身，短脚蹬地往前一扑。"},
			{"name": "踩地暖风", "cue": "它收紧小手向下一跺，脚边推出一小圈暖风。", "kind": "element"},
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
	"loopy": {
		"name": "Loopy", "tier": "精英", "rarity": "传说", "type": "冷", "level": 6, "color": Color("a4e6dc"),
		"hp": 28, "force": 1, "xp": 17, "coins": 22, "loot": {"soda": 1},
		"intro": "它在礁石边攒泡沫，桨尾在水下轻轻摆动。",
		"moves": [
			{"name": "桨尾拍击", "cue": "它压低前爪，把桨形尾巴抬离水面。"},
			{"name": "回潮泡浪", "kind": "element", "cue": "它把潮水拢在两爪之间，水泡越卷越紧。", "guard_every": 2},
		],
	},
	"court_cockerel": {
		"name": "鸡哥小黑子", "tier": "精英", "rarity": "史诗", "type": "热", "level": 4, "color": Color("ffc58b"),
		"hp": 24, "force": 1, "xp": 13, "coins": 15, "loot": {"soda": 1},
		"intro": "它用钩爪拨弄橘球，听见脚步就突然侧身。",
		"moves": [
			{"name": "压肩拍球", "cue": "球落到脚边，右翅压低准备侧撞。", "surge_every": 3, "surge_bonus": 2},
			{"name": "炽纹反拍", "cue": "拨球向后转，把热力拢在球面上。", "kind": "element"},
		],
	},
	"fold_guard_dog": {
		"name": "刀盾狗", "tier": "普通", "rarity": "稀有", "type": "纸", "level": 3, "color": Color("cbdd8c"),
		"hp": 23, "force": 0, "xp": 12, "coins": 13, "loot": {"soda": 1},
		"intro": "柴犬脑袋像是直接长在圆滚滚的蛤蟆身上。刀和盾几乎跟它一样高。",
		"moves": [
			{"name": "柴爪挥刀", "cue": "前爪撑地，收刀后顺势向前挥。"},
			{"name": "低蹲立盾", "cue": "压低蛤蟆身，举盾并护住胸口。", "kind": "guard"},
		],
	},
	"ink_mask_panda": {
		"name": "龙图表情包熊猫头", "tier": "精英", "rarity": "史诗", "type": "纸", "level": 6, "color": Color("cbdd8c"),
		"hp": 24, "force": 1, "xp": 15, "coins": 19, "loot": {"soda": 1},
		"intro": "墨脸板在掌心翻来翻去，最后停在一张眯眼的笑脸上。",
		"moves": [
			{"name": "眯眼蹭墨", "cue": "把眼角眯成一线，侧身蹭来。"},
			{"name": "半弯拓印", "cue": "纸脸往前探，掌心托一枚墨印。", "kind": "element"},
		],
	},
	"pod_slinger": {
		"name": "豌豆射手", "tier": "普通", "rarity": "常见", "type": "纸", "level": 2, "color": Color("cbdd8c"),
		"hp": 18, "force": 0, "xp": 11, "coins": 11, "loot": {"soda": 1},
		"intro": "圆圆的豆荚头长着一只管口，两簇叶片撑住细弯茎。",
		"moves": [
			{"name": "豆荚前顶", "cue": "叶茎收紧，豆荚头往前轻轻一顶。"},
			{"name": "豌豆弹", "cue": "管口先收缩，再弹出一粒绿豌豆。", "kind": "element"},
		],
	},
	"sun_lantern_bloom": {
		"name": "向日葵", "tier": "普通", "rarity": "稀有", "type": "热", "level": 4, "color": Color("ffc58b"),
		"hp": 22, "force": 1, "xp": 13, "coins": 15, "loot": {"soda": 1},
		"intro": "金黄的花瓣围着圆圆的花脸，向日葵用两片宽叶稳住细茎。",
		"moves": [
			{"name": "叶片挑砂", "cue": "宽叶贴地卷起，再向前轻轻一挑。"},
			{"name": "花盘摇光", "cue": "圆花盘跟着细茎摇晃，花瓣间亮起一点日光。", "kind": "element", "recover": 2},
		],
	},
	"wind_fan_finch": {
		"name": "小乔", "tier": "精英", "rarity": "史诗", "type": "冷", "level": 6, "color": Color("a4e6dc"),
		"hp": 23, "force": 2, "xp": 15, "coins": 19, "loot": {"soda": 1},
		"intro": "小乔系紧双丸子头上的缎带，把粉色花扇向身侧展开。",
		"moves": [
			{"name": "扇骨轻拨", "cue": "转动扇柄，把大扇贴近肩侧再向前拨。"},
			{"name": "花扇回风", "cue": "大扇展开，扇沿送出一阵短风。", "kind": "element"},
		],
	},
	"pebble_ponderer": {
		"name": "阿呆", "tier": "普通", "rarity": "常见", "type": "纸", "level": 3, "color": Color("cbdd8c"),
		"hp": 21, "force": 0, "xp": 12, "coins": 13, "loot": {"soda": 1},
		"intro": "它把光滑河石翻了一面，又安静地看了好一阵。",
		"moves": [
			{"name": "圆石轻弹", "cue": "用拇指轻弹怀里的圆石。"},
			{"name": "双掌护卵", "cue": "石块升到肩边，双掌从下面托稳。", "kind": "guard"},
		],
	},
	"pocket_bell_cat": {
		"name": "哆啦A梦", "tier": "精英", "rarity": "传说", "type": "纸", "level": 7, "color": Color("cbdd8c"),
		"hp": 27, "force": 1, "xp": 16, "coins": 21, "loot": {"soda": 1},
		"intro": "哆啦A梦蹲着翻找挎袋里的接头，铜铃响了三声。",
		"moves": [
			{"name": "铜铃磕扣", "cue": "猫身微歪，铃扣朝前摆了两下。"},
			{"name": "袋口甩件", "cue": "袋口撑开，一枚发亮的纸轮转到边缘。", "kind": "element", "recover": 2},
		],
	},
	"nightledger_mage": {
		"name": "哈利波特", "tier": "精英", "rarity": "传说", "type": "热", "level": 8, "color": Color("ffc58b"),
		"hp": 26, "force": 2, "xp": 17, "coins": 23, "loot": {"soda": 1},
		"intro": "哈利波特掀开漆灯，把铭在账页的火星一粒粒放出来。",
		"moves": [
			{"name": "账脊轻顶", "cue": "把硬皮账册斜过来，再往前一托。"},
			{"name": "页缝引火", "cue": "点一点页边，夹缝里的火星聚到一起。", "kind": "element"},
		],
	},
	"trailbell_fox": {
		"name": "林克", "tier": "精英", "rarity": "传说", "type": "纸", "level": 8, "color": Color("cbdd8c"),
		"hp": 28, "force": 1, "xp": 17, "coins": 23, "loot": {"soda": 1},
		"intro": "林克身着蓝衣，带着短弓和箭袋穿过旧草径。",
		"moves": [
			{"name": "弓柄轻划", "cue": "弓柄向后收，弓手迈步向前划击。"},
			{"name": "回步发矢", "cue": "林克退半步拉弦，朝前射出一支短箭。", "kind": "element"},
		],
	},
	"redclay_scout": {
		"name": "波克布林", "tier": "普通", "rarity": "稀有", "type": "热", "level": 6, "color": Color("ffc58b"),
		"hp": 24, "force": 1, "xp": 15, "coins": 19, "loot": {"soda": 1},
		"intro": "波克布林抱着木响板，敲得太早时自己还会愣一下。",
		"moves": [
			{"name": "木扣拱鼻", "cue": "矮下前脚，把圆鼻子对准响板角。"},
			{"name": "陶板响火", "cue": "木板内侧摩擦，溅起几粒橘色火星。", "kind": "element"},
		],
	},
	"rivet_automaton": {
		"name": "鲁班七号", "tier": "精英", "rarity": "史诗", "type": "热", "level": 7, "color": Color("ffc58b"),
		"hp": 24, "force": 2, "xp": 16, "coins": 21, "loot": {"soda": 1},
		"intro": "它把折尺试着开合了一回，胸口的铆钮跟着转了半圈。",
		"moves": [
			{"name": "鲨嘴炮", "cue": "鲁班七号从身侧掏出鲨嘴炮，双手架稳后向前开火。", "animation": "shark_cannon"},
			{"name": "簧扣弹钉", "cue": "量具前端弹出一枚带暖光的扣钉。", "kind": "element", "recoil": 1, "surge_every": 3, "surge_bonus": 1},
		],
	},
	"burr_hedgehog": {
		"name": "茨球", "tier": "精英", "rarity": "史诗", "type": "纸", "level": 5, "color": Color("cbdd8c"),
		"hp": 24, "force": 1, "xp": 14, "coins": 17, "loot": {"soda": 1},
		"intro": "茨球抱着竹枝缩成一团，白绒两侧探出小红角。",
		"moves": [
			{"name": "竹枝轻敲", "cue": "把斜抱的竹枝收向肩边，再向前敲一下。"},
			{"name": "竹叶扬落", "cue": "抬起竹枝弹动叶梢，送出一片浅色竹叶。", "kind": "element", "half_bonus": 2},
		],
	},
	"buoy_otter": {
		"name": "皮蛋", "tier": "普通", "rarity": "稀有", "type": "冷", "level": 5, "color": Color("a4e6dc"),
		"hp": 23, "force": 1, "xp": 14, "coins": 17, "loot": {"soda": 1},
		"intro": "皮蛋扶好圆鼓鼓的蓝头盔，抬起白手套做了个起跑手势。",
		"moves": [
			{"name": "短步肩顶", "cue": "白手套收回身前，肩膀压低向前一顶。"},
			{"name": "反手水泡", "cue": "抬手绕过胸前，推出一颗小水泡。", "kind": "element"},
		],
	},
	"tiderig_hare": {
		"name": "黑妞", "tier": "精英", "rarity": "史诗", "type": "纸", "level": 6, "color": Color("cbdd8c"),
		"hp": 25, "force": 1, "xp": 15, "coins": 19, "loot": {"soda": 1},
		"intro": "兔子把红绳绕过长耳，在身边把浮标排好。",
		"moves": [
			{"name": "浮标边磕", "cue": "三角浮标倒过来，尖头朝着自己。"},
			{"name": "赤线绷护", "cue": "双爪拉紧红绳，把浮标撑成小盾。", "kind": "guard"},
		],
	},
	"gauge_froglit": {
		"name": "小乖", "tier": "普通", "rarity": "常见", "type": "冷", "level": 3, "color": Color("a4e6dc"),
		"hp": 19, "force": 0, "xp": 12, "coins": 13, "loot": {"soda": 1},
		"intro": "蛙仔抱着带刻线的水管，看到新水痕就蹲下来量。",
		"moves": [
			{"name": "量筒点地", "cue": "量筒先压到脚边，再轻轻戳一下。"},
			{"name": "两格倒水", "cue": "抬高量筒，一小股凉水越过第二条刻线。", "kind": "element"},
		],
	},
	"bold_brow_painter": {
		"name": "野原新之助", "tier": "普通", "rarity": "稀有", "type": "热", "level": 3, "color": Color("ffc58b"),
		"hp": 21, "force": 1, "xp": 12, "coins": 13, "loot": {"soda": 1},
		"intro": "小新眨着粗眉，手上的粗蜡笔快磨成一小截了。",
		"moves": [
			{"name": "笔尾点点", "cue": "小新先抬抬粗眉，再把蜡笔反握。"},
			{"name": "热蜡弧线", "cue": "粗蜡笔贴着掌心滚成一条暖色线。", "kind": "element", "half_bonus": 1},
		],
	},
	"snowmail_pup": {
		"name": "小白", "tier": "普通", "rarity": "常见", "type": "冷", "level": 2, "color": Color("a4e6dc"),
		"hp": 19, "force": 0, "xp": 11, "coins": 11, "loot": {"soda": 1},
		"intro": "小白从草边跑来，垂耳颤了颤，白尾巴卷成一圈。",
		"moves": [
			{"name": "鼻尖顶碰", "cue": "白绒收成一小团，鼻尖往前凑。"},
			{"name": "雪绒甩风", "cue": "甩甩耳朵，从毛尖抖下一层冷雾。", "kind": "element"},
		],
	},
	"starclip_hatchling": {
		"name": "小葵", "tier": "普通", "rarity": "稀有", "type": "热", "level": 4, "color": Color("ffc58b"),
		"hp": 22, "force": 0, "xp": 13, "coins": 15, "loot": {"soda": 1},
		"intro": "它把捡来的亮片装进小兜，一枚星夹在卷发上反光。",
		"moves": [
			{"name": "抱珠轻撞", "cue": "抱紧圆珠蹲下，下一步才冲过去。"},
			{"name": "星夹闪光", "cue": "发夹上亮了一点，眼睛跟着眨了一下。", "kind": "element", "first_guard": true},
		],
	},
	"ricepaper_trainee": {
		"name": "正男", "tier": "普通", "rarity": "常见", "type": "纸", "level": 2, "color": Color("cbdd8c"),
		"hp": 21, "force": 0, "xp": 11, "coins": 11, "loot": {"soda": 1},
		"intro": "它小心扶着饭团袋，遇到岔路先把纸扇举起来。",
		"moves": [
			{"name": "团袋轻碰", "cue": "它抿着嘴，抱住袋角缓缓迈一步。"},
			{"name": "米纸挡风", "cue": "纸扇展开，稳稳扣在前面。", "kind": "guard"},
		],
	},
	"blue_quill_pupil": {
		"name": "风间", "tier": "普通", "rarity": "稀有", "type": "纸", "level": 4, "color": Color("cbdd8c"),
		"hp": 21, "force": 1, "xp": 13, "coins": 15, "loot": {"soda": 1},
		"intro": "风间把便笺叠得整整齐齐，动手前先量一下距离。",
		"moves": [
			{"name": "板角点记", "cue": "把夹板竖起，用板角作记号。"},
			{"name": "蓝签飞点", "cue": "抽出一枚蓝签贴在笔尖。", "kind": "element"},
		],
	},
	"ribbon_puppeteer": {
		"name": "妮妮", "tier": "精英", "rarity": "史诗", "type": "热", "level": 6, "color": Color("ffc58b"),
		"hp": 24, "force": 1, "xp": 15, "coins": 19, "loot": {"soda": 1},
		"intro": "布兔从手偶袋里探出头，妮妮已经在一旁摆好了姿势。",
		"moves": [
			{"name": "布兔碰掌", "cue": "手偶趴在肘弯，突然往前探头。"},
			{"name": "扯缎暖弧", "cue": "布兔耳朵一齐竖起，红缎线拉直了。", "kind": "element", "surge_every": 3, "surge_bonus": 2},
		],
	},
	"brick_bell_mole": {
		"name": "马里奥", "tier": "精英", "rarity": "史诗", "type": "热", "level": 5, "color": Color("ffc58b"),
		"hp": 24, "force": 1, "xp": 14, "coins": 17, "loot": {"soda": 1},
		"intro": "马里奥扶稳红帽，攥着短扳手检查炉头的铜扣。",
		"moves": [
			{"name": "短柄敲击", "cue": "攥紧短扳手，迈步朝前敲了一下。"},
			{"name": "热铆火星", "cue": "扳手向上一挑，铜口蹦出一点火星。", "kind": "element"},
		],
	},
	"petal_puff": {
		"name": "卡比", "tier": "精英", "rarity": "史诗", "type": "热", "level": 6, "color": Color("ffc58b"),
		"hp": 24, "force": 1, "xp": 15, "coins": 19, "loot": {"soda": 1},
		"intro": "卡比抬起一只红短脚，粉色圆身随着呼吸轻轻起伏。",
		"moves": [
			{"name": "弹身轻撞", "cue": "团身压低，蹬着圆短脚往前一弹。"},
			{"name": "星屑轻吹", "cue": "鼓起脸颊，朝前吹出一颗小星屑。", "kind": "element"},
		],
	},
	"golden_morsel": {
		"name": "吃豆人", "tier": "普通", "rarity": "稀有", "type": "热", "level": 4, "color": Color("ffc58b"),
		"hp": 21, "force": 1, "xp": 13, "coins": 15, "loot": {"soda": 1},
		"intro": "黄色像素圆盘忽然张开缺口，贴着矿道边缘寻找下一粒豆。",
		"moves": [
			{"name": "方口轻啃", "cue": "锯齿边的缺口张大，再迅速合拢。"},
			{"name": "金豆迸光", "cue": "缺口边闪过一颗暖色小像素。", "kind": "element"},
		],
	},
	"apricot_courier": {
		"name": "瓦豆鲁迪", "tier": "普通", "rarity": "稀有", "type": "纸", "level": 3, "color": Color("cbdd8c"),
		"hp": 21, "force": 0, "xp": 12, "coins": 13, "loot": {"soda": 1},
		"intro": "瓦豆鲁迪踩着两只短黄脚停下，奶油色脸上的一双小眼睛眨了眨。",
		"moves": [
			{"name": "短脚推撞", "cue": "压低橙色圆身，迈短步轻轻一撞。"},
			{"name": "团身架防", "cue": "把小手收近脸，两只短脚站稳。", "kind": "guard"},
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
