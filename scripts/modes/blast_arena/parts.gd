extends RefCounted

enum Kind { NONE, MAGAZINE, COIL, WHEEL, PUSHER, ARMOR, BATTERY }

const PUSHER_FLAG := 1
const ARMOR_FLAG := 2
const BATTERY_FLAG := 4
const ALL_FLAGS := PUSHER_FLAG | ARMOR_FLAG | BATTERY_FLAG
const BASIC := [Kind.MAGAZINE, Kind.COIL, Kind.WHEEL]
const TOOLS := [Kind.PUSHER, Kind.ARMOR, Kind.BATTERY]
const SPECS := {
	Kind.MAGAZINE: {"name": "扩容弹仓", "short": "弹量", "effect": "同时可多放一枚炸弹", "stat": "capacity", "base": 1, "max": 4},
	Kind.COIL: {"name": "聚能线圈", "short": "射程", "effect": "十字爆风延长一格", "stat": "reach", "base": 2, "max": 5},
	Kind.WHEEL: {"name": "伺服轮", "short": "移速", "effect": "移动提升一级", "stat": "speed", "base": 0, "max": 3},
	Kind.PUSHER: {"name": "推弹臂", "effect": "迎向炸弹可将它推一格", "flag": PUSHER_FLAG},
	Kind.ARMOR: {"name": "缓冲装甲", "effect": "自动抵挡一次爆风", "flag": ARMOR_FLAG},
	Kind.BATTERY: {"name": "应急电池", "effect": "击晕时可主动重启", "flag": BATTERY_FLAG},
}


static func collect(actor: Dictionary, kind: int) -> bool:
	var spec: Dictionary = SPECS[kind]
	if spec.has("stat"):
		if int(actor[spec.stat]) >= int(spec.max):
			return false
		actor[spec.stat] += 1
	else:
		if (int(actor.gear) & int(spec.flag)) != 0:
			return false
		actor.gear = int(actor.gear) | int(spec.flag)
	return true


static func salvage(actor: Dictionary) -> Array[int]:
	var choices: Array[int] = []
	for kind: int in SPECS:
		var spec: Dictionary = SPECS[kind]
		if spec.has("stat"):
			if int(actor[spec.stat]) > int(spec.base):
				choices.append(kind)
		elif (int(actor.gear) & int(spec.flag)) != 0:
			choices.append(kind)
	return choices
