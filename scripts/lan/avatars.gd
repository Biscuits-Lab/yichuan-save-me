extends RefCounted

const DEFAULT_ID := "robot"
const STARTER_FRAME := Rect2(24, 22, 73, 56)
const CATALOG := {
	"robot": {
		"title": "机器人",
		"texture": "res://assets/generated/lan_blast/arena.png",
		"region": Rect2(113, 590, 290, 235),
	},
	"turtle": {
		"title": "糯糯龟",
		"texture": "res://assets/generated/tideward/starters/nuonuo-turtle.png",
		"region": STARTER_FRAME,
	},
	"moth": {
		"title": "绒绒蛾",
		"texture": "res://assets/generated/tideward/starters/rongrong-moth.png",
		"region": STARTER_FRAME,
	},
	"newt": {
		"title": "泡泡鲵",
		"texture": "res://assets/generated/tideward/starters/paopao-newt.png",
		"region": STARTER_FRAME,
	},
}

static var _icons: Dictionary = {}


static func icon(id: String) -> Texture2D:
	var key := id if CATALOG.has(id) else DEFAULT_ID
	if not _icons.has(key):
		var spec: Dictionary = CATALOG[key]
		var texture := AtlasTexture.new()
		texture.atlas = load(spec.texture) as Texture2D
		texture.region = spec.region
		texture.filter_clip = true
		_icons[key] = texture
	return _icons[key]
