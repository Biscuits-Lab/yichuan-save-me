extends RefCounted

const Parts = preload("res://scripts/modes/blast_arena/parts.gd")
const WIDTH := 13
const HEIGHT := 11
const CELLS := WIDTH * HEIGHT
const SEATS := 4
const RUNNING := -2
const DRAW := -1
const TICKS_PER_SECOND := 60
const COUNTDOWN := 2 * TICKS_PER_SECOND
const ROUND_LENGTH := 150 * TICKS_PER_SECOND
const INPUT_TIMEOUT := 18
const STEP_TICKS := 7
const FUSE := 96
const BLAST_TICKS := 21
const STUN_TICKS := 180
const ARMOR_GUARD := 30
const RESTART_GUARD := 60
const NOTICE_TICKS := 100
const ELIMINATED := 255
const DIRECTIONS := [Vector2i.ZERO, Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
const SPAWNS := [Vector2i(1, 1), Vector2i(11, 1), Vector2i(1, 9), Vector2i(11, 9)]
const PILLARS := [Vector2i(2, 2), Vector2i(4, 2), Vector2i(4, 4), Vector2i(2, 5), Vector2i(6, 3)]
const BOXES := [
	Vector2i(3, 1), Vector2i(5, 1), Vector2i(3, 2), Vector2i(5, 2),
	Vector2i(1, 3), Vector2i(3, 3), Vector2i(5, 3), Vector2i(1, 4),
	Vector2i(2, 4), Vector2i(5, 4), Vector2i(3, 5), Vector2i(6, 5),
]
const START_BOXES := [Vector2i(3, 1), Vector2i(1, 3)]
const TOOL_BOXES := [Vector2i(5, 3), Vector2i(5, 4), Vector2i(6, 5)]
const HEADER := 7
const PLAYER_BYTES := 8
const GRID_OFFSET := HEADER + SEATS * PLAYER_BYTES
const STATE_BYTES := GRID_OFFSET + CELLS * 4

enum Tile { FLOOR, WALL, BOX }

var tick := 0
var result := RUNNING
var board := PackedByteArray()
var blasts := PackedByteArray()
var pickups := PackedByteArray()
var _hidden := PackedByteArray()
var _rng := RandomNumberGenerator.new()
var bombs: Dictionary = {}
var actors: Array[Dictionary] = []


func _init(round_seed: int = -1) -> void:
	if round_seed < 0:
		_rng.randomize()
	else:
		_rng.seed = round_seed
	board.resize(CELLS)
	blasts.resize(CELLS)
	pickups.resize(CELLS)
	_hidden.resize(CELLS)
	for y in HEIGHT:
		for x in WIDTH:
			if x == 0 or x == WIDTH - 1 or y == 0 or y == HEIGHT - 1:
				board[cell_of(Vector2i(x, y))] = Tile.WALL
	for point: Vector2i in PILLARS:
		_mirror(board, point, Tile.WALL)
	_stock_crates()
	for spawn: Vector2i in SPAWNS:
		actors.append({
			"cell": cell_of(spawn), "capacity": Parts.SPECS[Parts.Kind.MAGAZINE].base,
			"reach": Parts.SPECS[Parts.Kind.COIL].base, "speed": 0, "stun": 0, "gear": 0, "guard": 0,
			"dir": 0, "last_input": -INPUT_TIMEOUT, "next_step": 0, "place": false, "restart": false,
			"recent": Parts.Kind.NONE, "notice_until": 0,
		})


static func cell_of(point: Vector2i) -> int:
	return point.y * WIDTH + point.x


@warning_ignore("integer_division")
static func point_of(cell: int) -> Vector2i:
	return Vector2i(cell % WIDTH, cell / WIDTH)


func _mirror(layer: PackedByteArray, point: Vector2i, value: int) -> void:
	for x: int in [point.x, WIDTH - 1 - point.x]:
		for y: int in [point.y, HEIGHT - 1 - point.y]:
			layer[cell_of(Vector2i(x, y))] = value


func _stock_crates() -> void:
	var starting := Parts.BASIC.duplicate()
	var tools := Parts.TOOLS.duplicate()
	var workshop := Parts.BASIC.duplicate()
	workshop.append(Parts.BASIC[_rng.randi_range(0, Parts.BASIC.size() - 1)])
	while workshop.size() < BOXES.size() - START_BOXES.size() - TOOL_BOXES.size():
		workshop.append(Parts.Kind.NONE)
	for point: Vector2i in BOXES:
		var bag := workshop
		if point in START_BOXES:
			bag = starting
		elif point in TOOL_BOXES:
			bag = tools
		var part: int = bag.pop_at(_rng.randi_range(0, bag.size() - 1))
		_mirror(board, point, Tile.BOX)
		_mirror(_hidden, point, part)


static func step_ticks(speed: int) -> int:
	return STEP_TICKS - speed


func set_direction(slot: int, direction: int) -> void:
	if direction >= 0 and direction < DIRECTIONS.size():
		actors[slot].dir = direction
		actors[slot].last_input = tick


func queue_bomb(slot: int) -> void:
	if tick >= COUNTDOWN and actors[slot].stun == 0:
		actors[slot].place = true


func queue_restart(slot: int) -> void:
	var actor := actors[slot]
	if tick >= COUNTDOWN and actor.stun > 0 and actor.stun < ELIMINATED and (int(actor.gear) & Parts.BATTERY_FLAG) != 0:
		actor.restart = true


func forfeit(slot: int) -> void:
	actors[slot].stun = ELIMINATED
	actors[slot].restart = false


func advance() -> void:
	if result != RUNNING:
		return
	tick += 1
	if tick <= COUNTDOWN:
		return
	for cell in CELLS:
		if blasts[cell] > 0:
			blasts[cell] -= 1
	for slot in SEATS:
		var actor := actors[slot]
		actor.guard = maxi(0, int(actor.guard) - 1)
		if actor.restart:
			actor.gear = int(actor.gear) & ~Parts.BATTERY_FLAG
			actor.stun = 0
			actor.guard = RESTART_GUARD
			actor.restart = false
		if actor.stun == 0:
			# Place at the authoritative cell occupied when this step begins.
			if actor.place:
				_plant(slot, actor)
			_move(actor)
		actor.place = false
	_explode_due()
	_resolve_hits()
	_reveal_and_collect()
	_check_result()


func _move(actor: Dictionary) -> void:
	if actor.dir == 0 or tick < int(actor.next_step) or tick - int(actor.last_input) > INPUT_TIMEOUT:
		return
	var direction: Vector2i = DIRECTIONS[int(actor.dir)]
	var target := cell_of(point_of(actor.cell) + direction)
	if board[target] != Tile.FLOOR:
		return
	if bombs.has(target):
		if (int(actor.gear) & Parts.PUSHER_FLAG) == 0:
			return
		var beyond := cell_of(point_of(target) + direction)
		if board[beyond] != Tile.FLOOR or bombs.has(beyond) or _occupied(beyond):
			return
		bombs[beyond] = bombs[target]
		bombs.erase(target)
	actor.cell = target
	actor.next_step = tick + step_ticks(int(actor.speed))


func _occupied(cell: int) -> bool:
	for actor in actors:
		if actor.stun != ELIMINATED and actor.cell == cell:
			return true
	return false


func _plant(slot: int, actor: Dictionary) -> void:
	var cell := int(actor.cell)
	if bombs.has(cell):
		return
	var count := 0
	for bomb: Dictionary in bombs.values():
		if int(bomb.owner) == slot:
			count += 1
	if count < int(actor.capacity):
		bombs[cell] = {"owner": slot, "fuse": FUSE, "reach": int(actor.reach)}


func _explode_due() -> void:
	var pending: Array[int] = []
	for cell: int in bombs:
		bombs[cell].fuse -= 1
		if int(bombs[cell].fuse) <= 0 or blasts[cell] > 0:
			pending.append(cell)
	var broken_this_step := {}
	while not pending.is_empty():
		var origin: int = pending.pop_back()
		if not bombs.has(origin):
			continue
		var reach := int(bombs[origin].reach)
		bombs.erase(origin)
		_ignite(origin)
		for direction: Vector2i in DIRECTIONS.slice(1):
			for distance in range(1, reach + 1):
				var point := point_of(origin) + direction * distance
				var target := cell_of(point)
				if board[target] == Tile.WALL:
					break
				_ignite(target)
				if board[target] == Tile.BOX or broken_this_step.has(target):
					broken_this_step[target] = true
					board[target] = Tile.FLOOR
					break
				if bombs.has(target):
					pending.append(target)
					break


func _ignite(cell: int) -> void:
	blasts[cell] = BLAST_TICKS
	pickups[cell] = Parts.Kind.NONE


func _reveal_and_collect() -> void:
	for cell in CELLS:
		if _hidden[cell] != Parts.Kind.NONE and board[cell] == Tile.FLOOR and blasts[cell] == 0:
			pickups[cell] = _hidden[cell]
			_hidden[cell] = Parts.Kind.NONE
	# All movement and damage have resolved. Rotate priority for exact same-tick ties.
	for offset in SEATS:
		var actor := actors[(tick + offset) % SEATS]
		var cell := int(actor.cell)
		var part := int(pickups[cell])
		if actor.stun == 0 and part != Parts.Kind.NONE and Parts.collect(actor, part):
			pickups[cell] = Parts.Kind.NONE
			actor.recent = part
			actor.notice_until = tick + NOTICE_TICKS


func _eliminate(actor: Dictionary) -> void:
	actor.stun = ELIMINATED
	var choices := Parts.salvage(actor)
	if choices.is_empty():
		return
	for offset: Vector2i in DIRECTIONS:
		var cell := cell_of(point_of(actor.cell) + offset)
		if board[cell] == Tile.FLOOR and blasts[cell] == 0 and pickups[cell] == Parts.Kind.NONE and _hidden[cell] == Parts.Kind.NONE and not bombs.has(cell) and not _occupied(cell):
			pickups[cell] = choices[_rng.randi_range(0, choices.size() - 1)]
			return


func _resolve_hits() -> void:
	for actor in actors:
		if actor.stun == ELIMINATED:
			continue
		if actor.stun == 1:
			_eliminate(actor)
		elif actor.stun > 1:
			actor.stun -= 1
		elif actor.guard == 0 and blasts[int(actor.cell)] > 0:
			if (int(actor.gear) & Parts.ARMOR_FLAG) != 0:
				actor.gear = int(actor.gear) & ~Parts.ARMOR_FLAG
				actor.guard = ARMOR_GUARD
			else:
				actor.stun = STUN_TICKS
	for actor in actors:
		if int(actor.stun) in [0, ELIMINATED]:
			continue
		for opponent in actors:
			if opponent.stun == 0 and opponent.cell == actor.cell:
				_eliminate(actor)
				break


func _check_result() -> void:
	var survivors: Array[int] = []
	for slot in SEATS:
		if actors[slot].stun != ELIMINATED:
			survivors.append(slot)
	if survivors.size() == 1 and actors[survivors[0]].stun == 0:
		result = survivors[0]
	elif survivors.is_empty() or tick >= COUNTDOWN + ROUND_LENGTH:
		result = DRAW


func snapshot() -> PackedByteArray:
	var payload := PackedByteArray()
	payload.resize(GRID_OFFSET)
	payload.encode_u32(0, tick)
	payload.encode_u16(4, maxi(0, COUNTDOWN + ROUND_LENGTH - maxi(tick, COUNTDOWN)))
	payload[6] = result + 2
	for slot in SEATS:
		var actor := actors[slot]
		var at := HEADER + slot * PLAYER_BYTES
		payload[at] = int(actor.cell)
		payload[at + 1] = int(actor.stun)
		payload[at + 2] = int(actor.capacity)
		payload[at + 3] = int(actor.reach)
		payload[at + 4] = int(actor.speed)
		payload[at + 5] = int(actor.gear)
		payload[at + 6] = int(actor.guard)
		payload[at + 7] = int(actor.recent) if tick < int(actor.notice_until) else Parts.Kind.NONE
	payload.append_array(board)
	payload.append_array(blasts)
	var fuses := PackedByteArray()
	fuses.resize(CELLS)
	for cell: int in bombs:
		fuses[cell] = int(bombs[cell].fuse)
	payload.append_array(fuses)
	payload.append_array(pickups)
	return payload


static func read_snapshot(payload: PackedByteArray) -> Dictionary:
	if payload.size() != STATE_BYTES or payload[6] > SEATS + 1:
		return {}
	var players: Array[Dictionary] = []
	for slot in SEATS:
		var at := HEADER + slot * PLAYER_BYTES
		var player := {
			"cell": payload[at], "stun": payload[at + 1],
			"capacity": payload[at + 2], "reach": payload[at + 3],
			"speed": payload[at + 4], "gear": payload[at + 5], "guard": payload[at + 6], "recent": payload[at + 7],
		}
		if player.cell >= CELLS or (player.stun > STUN_TICKS and player.stun != ELIMINATED):
			return {}
		if player.gear > Parts.ALL_FLAGS or player.guard > RESTART_GUARD or player.recent > Parts.Kind.BATTERY:
			return {}
		for kind: int in Parts.BASIC:
			var spec: Dictionary = Parts.SPECS[kind]
			if player[spec.stat] < spec.base or player[spec.stat] > spec.max:
				return {}
		players.append(player)
	var visible_parts := payload.slice(GRID_OFFSET + CELLS * 3)
	for kind in visible_parts:
		if kind > Parts.Kind.BATTERY:
			return {}
	return {
		"tick": payload.decode_u32(0), "remaining": payload.decode_u16(4),
		"result": payload[6] - 2, "players": players,
		"board": payload.slice(GRID_OFFSET, GRID_OFFSET + CELLS),
		"blasts": payload.slice(GRID_OFFSET + CELLS, GRID_OFFSET + CELLS * 2),
		"bombs": payload.slice(GRID_OFFSET + CELLS * 2, GRID_OFFSET + CELLS * 3), "pickups": visible_parts,
	}
