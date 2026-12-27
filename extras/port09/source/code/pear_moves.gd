extends RefCounted
## 奶蛙王. Animation seconds in each attack clip, metres on the floor.
## Each beat has a separate damage value, reach and recoil. Enemy AI, HUD
## and ground tells all read the same timing data.
const NEAR := 1.74
const FAR := 4.35
const LANE_HALF_WIDTH := .72
const PATTERN := ["Palm", "DoublePalm", "Quake"]
const TABLE := {
	"Palm": {
		"title":"横拍", "duration":.88, "lock":.17, "beats":[.40],
		"reach":1.75, "min_dot":.38, "damage":[21],
		"push":[3.2], "stun":[.30], "stride":.34, "drive_in":.20, "drive_out":.37,
	},
	"DoublePalm": {
		"title":"连环掌", "duration":1.22, "lock":.16, "beats":[.38,.77],
		"reach":1.80, "min_dot":.52, "damage":[21,21],
		"push":[1.65,3.5], "stun":[.21,.31], "stride":.38, "drive_in":.19, "drive_out":.35,
	},
	"Belly": {
		"title":"挺肚冲撞", "duration":1.18, "lock":.26, "beats":[.54], "close":.66,
		"reach":1.34, "min_dot":.58, "damage":[21],
		"push":[4.15], "stun":[.36], "stride":3.35, "drive_in":.36, "drive_out":.64,
	},
	"Quake": {
		"title":"泰山压顶", "duration":1.45, "lock":.28, "beats":[.80],
		"reach":2.20, "min_dot":-1.0, "damage":[25],
		"push":[4.6], "stun":[.40], "stride":.82, "drive_in":.34, "drive_out":.77,
	},
}

static func reach(clip:String)->float:
	var radius:float=TABLE[clip].reach
	return radius*1.12
