extends RefCounted

const LOBBY_TITLE := "P2P多人demo-蹦蹦炸弹"

# Add an entry here to offer a scene in the LAN lobby.
const SPECS := {
	"blast_arena": {
		"title": "蹦蹦炸弹",
		"scene": "res://scenes/modes/blast_arena.tscn",
		"version": 2,
		"min_players": 4,
		"max_players": 4,
	},
}


static func versions() -> Dictionary:
	var result := {}
	for id in SPECS:
		result[id] = SPECS[id].version
	return result
