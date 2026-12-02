extends Node

# Attach this adapter to a direct child named LanMode in a registered scene.
# The scene can use any root node type. Payloads belong to the mode.
var session: Node
var roster: Dictionary
var local_player_id: int
var is_host: bool


func configure(lan_session: Node, players: Dictionary, player_id: int, authority: bool) -> void:
	session = lan_session
	roster = players
	local_player_id = player_id
	is_host = authority
	prepare()


func prepare() -> void:
	pass


func initial_state(_player_id: int) -> PackedByteArray:
	return PackedByteArray()


func apply_state(_payload: PackedByteArray) -> bool:
	return true


func begin() -> void:
	pass


func receive_command(_player_id: int, _payload: PackedByteArray) -> void:
	pass


func player_left(_player_id: int) -> void:
	pass


func send_command(payload: PackedByteArray, latest_only := false) -> void:
	session.submit_command(self, payload, latest_only)


func publish_state(payload: PackedByteArray, latest_only := false, target_player := 0) -> void:
	session.publish_state(self, payload, latest_only, target_player)
