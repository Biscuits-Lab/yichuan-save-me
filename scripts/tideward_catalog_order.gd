extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")

enum Sort { DEFAULT, RARITY, NAME }

const RARITY_ORDER := ["常见", "稀有", "史诗", "传说"]

# Pinyin and romanized kana for the names shown on the catalog tiles.
const ROMANIZED_NAMES := {
	"阿呆": "a dai",
	"波克布林": "bo ke bu lin",
	"啵嘴猫": "bo zui mao",
	"不知火舞": "bu zhi huo wu",
	"柴犬": "chai quan",
	"吃豆人": "chi dou ren",
	"ちいかわ": "chiikawa",
	"茨球": "ci qiu",
	"刀盾狗": "dao dun gou",
	"豆包": "dou bao",
	"哆啦A梦": "duo la a meng",
	"放空水豚": "fang kong shui tun",
	"风间": "feng jian",
	"高雅人士企鹅": "gao ya ren shi qi e",
	"哈利波特": "ha li bo te",
	"ハチワレ": "hachiware",
	"黑妞": "hei niu",
	"嘿咻": "hei xiu",
	"滑板猫": "hua ban mao",
	"黄豆人": "huang dou ren",
	"回头犬鼠": "hui tou quan shu",
	"鸡哥小黑子": "ji ge xiao hei zi",
	"键帽猫": "jian mao mao",
	"节拍鸮鹦鹉": "jie pai xiao ying wu",
	"杰瑞": "jie rui",
	"卡比": "ka bi",
	"林克": "lin ke",
	"龙图表情包熊猫头": "long tu biao qing bao xiong mao tou",
	"鲁班七号": "lu ban qi hao",
	"路障鹅": "lu zhang e",
	"马里奥": "ma li ao",
	"耄耋": "mao die",
	"哞哞小牛": "mou mou xiao niu",
	"奶蛋": "nai dan",
	"奶豆": "nai dou",
	"奶鸡": "nai ji",
	"奶龙": "nai long",
	"奶鼠（美团）": "nai shu mei tuan",
	"奶蛙": "nai wa",
	"逆路企鹅": "ni lu qi e",
	"妮妮": "ni ni",
	"牛来": "niu lai",
	"糯糯龟": "nuo nuo gui",
	"拍肚海豹": "pai du hai bao",
	"泡泡鲵": "pao pao ni",
	"喷嚏熊猫": "pen ti xiong mao",
	"皮蛋": "pi dan",
	"披萨搬运鼠": "pi sa ban yun shu",
	"苹果猫": "ping guo mao",
	"绒绒蛾": "rong rong e",
	"汤姆": "tang mu",
	"瓦豆鲁迪": "wa dou lu di",
	"乌萨奇": "wu sa qi",
	"豌豆射手": "wan dou she shou",
	"香蕉猫": "xiang jiao mao",
	"向日葵": "xiang ri kui",
	"野原新之助": "ye yuan xin zhi zhu",
	"小白": "xiao bai",
	"小乖": "xiao guai",
	"小黑": "xiao hei",
	"小黄鸡": "xiao huang ji",
	"小葵": "xiao kui",
	"小猫小八": "xiao mao xiao ba",
	"小乔": "xiao qiao",
	"雪王": "xue wang",
	"摇摆蟑螂": "yao bai zhang lang",
	"音响山羊": "yin xiang shan yang",
	"正男": "zheng nan",
	"转盘浣熊": "zhuan pan huan xiong",
}

static var _species_by_sort := {}

static func species_in_order(order: Sort) -> Array:
	if order == Sort.DEFAULT:
		return Data.SPECIES
	if not _species_by_sort.has(order):
		var species := Data.SPECIES.duplicate()
		species.sort_custom(func(a: String, b: String) -> bool:
			if order == Sort.RARITY:
				var rarity_a := RARITY_ORDER.find(Data.rarity(a))
				var rarity_b := RARITY_ORDER.find(Data.rarity(b))
				if rarity_a != rarity_b:
					return rarity_a > rarity_b
			var names := name_key(a).naturalnocasecmp_to(name_key(b))
			return a < b if names == 0 else names < 0
		)
		_species_by_sort[order] = species
	return _species_by_sort[order]

static func name_key(id: String) -> String:
	var name: String = Data.creature(id).name
	return ROMANIZED_NAMES.get(name, name)
