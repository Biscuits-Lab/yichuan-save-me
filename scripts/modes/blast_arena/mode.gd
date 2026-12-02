extends "res://scripts/lan/mode.gd"

const Rules = preload("res://scripts/modes/blast_arena/rules.gd")
const SNAPSHOT_EVERY := 3
const MOVE := 0
const PLANT := 1
const RESTART := 2

var state: Dictionary = {}
var running := false
var _rules: Rules


func prepare() -> void:
	if is_host:
		_rules = Rules.new()
		apply_state(_rules.snapshot())


func initial_state(_player_id: int) -> PackedByteArray:
	return _rules.snapshot()


func apply_state(payload: PackedByteArray) -> bool:
	var next := Rules.read_snapshot(payload)
	if next.is_empty():
		return false
	if state.is_empty() or int(next.tick) >= int(state.tick):
		state = next
	return true


func begin() -> void:
	running = true


func move_direction(direction: int) -> void:
	if running:
		send_command(PackedByteArray([MOVE, direction]), true)


func plant_bomb() -> void:
	if running:
		send_command(PackedByteArray([PLANT]))


func use_battery() -> void:
	if running:
		send_command(PackedByteArray([RESTART]))


func receive_command(player_id: int, payload: PackedByteArray) -> void:
	if not running or _rules.result != Rules.RUNNING or not roster.has(player_id):
		return
	var slot := int(roster[player_id].slot)
	if payload.size() == 2 and payload[0] == MOVE:
		_rules.set_direction(slot, payload[1])
	elif payload.size() == 1 and payload[0] == PLANT:
		_rules.queue_bomb(slot)
	elif payload.size() == 1 and payload[0] == RESTART:
		_rules.queue_restart(slot)


func player_left(player_id: int) -> void:
	if _rules.result == Rules.RUNNING:
		_rules.forfeit(int(roster[player_id].slot))


func _physics_process(_delta: float) -> void:
	if not is_host or not running or _rules.result != Rules.RUNNING:
		return
	_rules.advance()
	var continues := _rules.result == Rules.RUNNING
	if _rules.tick % SNAPSHOT_EVERY == 0 or not continues:
		var payload := _rules.snapshot()
		apply_state(payload)
		publish_state(payload, continues)
