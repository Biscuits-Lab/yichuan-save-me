extends SceneTree

const Rules = preload("res://scripts/modes/blast_arena/rules.gd")
const Parts = Rules.Parts

var checks := 0
var failures := 0


func _initialize() -> void:
	_stock()
	_fire()
	_contests()
	_upgrades()
	_push()
	_defense()
	_salvage()
	_wire()
	print("BLAST PARTS: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error(label)


func open_floor() -> Rules:
	var rules := Rules.new(17)
	rules.tick = Rules.COUNTDOWN
	rules._hidden.fill(Parts.Kind.NONE)
	for i in Rules.CELLS:
		if rules.board[i] == Rules.Tile.BOX:
			rules.board[i] = Rules.Tile.FLOOR
	return rules


func advance(rules: Rules, ticks: int) -> void:
	for i in ticks:
		rules.advance()


func _stock() -> void:
	var layouts := {}
	var fair := true
	var pools := true
	for seed_value in 32:
		var r := Rules.new(seed_value)
		layouts[r._hidden.hex_encode()] = true
		var first: Array[int] = []
		var tools: Array[int] = []
		var empty := 0
		for point: Vector2i in Rules.BOXES:
			var part := r._hidden[Rules.cell_of(point)]
			for x: int in [point.x, Rules.WIDTH - 1 - point.x]:
				for y: int in [point.y, Rules.HEIGHT - 1 - point.y]:
					fair = fair and r._hidden[Rules.cell_of(Vector2i(x, y))] == part
			if point in Rules.START_BOXES:
				first.append(part)
			elif point in Rules.TOOL_BOXES:
				tools.append(part)
			elif part == Parts.Kind.NONE:
				empty += 1
		pools = pools and first[0] != first[1] and first[0] in Parts.BASIC and first[1] in Parts.BASIC and empty == 3
		for tool: int in Parts.TOOLS:
			pools = pools and tools.count(tool) == 1
	check(fair, "All four corners receive mirrored stock")
	check(pools, "Each opening has two different basic upgrades, the interior has all three tools, and some wood crates are empty")
	check(layouts.size() == 32, "Round seeds produce different loot layouts")
	check(Rules.new(17)._hidden == Rules.new(17)._hidden, "A fixed seed reproduces the round")
	check(Rules.new(17).snapshot() == Rules.new(18).snapshot(), "Unopened crate stock is absent from the initial packet")


func _fire() -> void:
	var r := Rules.new(53)
	r.tick = Rules.COUNTDOWN
	var first := Rules.cell_of(Vector2i(1, 1))
	var second := first + 1
	var crate := second + 1
	var part := r._hidden[crate]
	r.bombs[first] = {"owner": 0, "fuse": 1, "reach": 2}
	r.bombs[second] = {"owner": 1, "fuse": Rules.FUSE, "reach": 2}
	r.advance()
	check(r.bombs.is_empty() and r.blasts[crate + 1] == 0 and r.actors[0].stun == Rules.STUN_TICKS, "Chained bombs stop their rays at the crate and stun the player")
	check(r.board[crate] == Rules.Tile.FLOOR and r.pickups[crate] == Parts.Kind.NONE, "A destroyed crate conceals its loot throughout its fire")
	advance(r, Rules.BLAST_TICKS - 1)
	r.bombs[second] = {"owner": 1, "fuse": 1, "reach": 2}
	r.advance()
	advance(r, Rules.BLAST_TICKS - 1)
	check(r.pickups[crate] == Parts.Kind.NONE, "A second overlapping blast postpones the original drop")
	r.advance()
	check(r.pickups[crate] == part and r._hidden[crate] == Parts.Kind.NONE, "The same preassigned part is exposed once after the last flame")
	r.bombs[second] = {"owner": 1, "fuse": 1, "reach": 2}
	r.advance()
	advance(r, Rules.BLAST_TICKS)
	check(r.pickups[crate] == Parts.Kind.NONE, "A fresh blast destroys an exposed part permanently")


func _contests() -> void:
	var r := open_floor()
	var cell := int(r.actors[0].cell)
	r.actors[1].cell = cell
	r.pickups[cell] = Parts.Kind.COIL
	r.advance()
	check(r.actors[0].reach + r.actors[1].reach == 5 and r.pickups[cell] == Parts.Kind.NONE, "Two players on one cell can collect exactly one upgrade")
	check(r.actors[r.tick % Rules.SEATS].recent == Parts.Kind.COIL, "An exact tie uses rotating tick priority")
	r.actors[1].cell = Rules.cell_of(Rules.SPAWNS[1])
	for kind: int in Parts.SPECS:
		var spec: Dictionary = Parts.SPECS[kind]
		var count := int(spec.max) - int(spec.base) + 1 if spec.has("stat") else 2
		for i in count:
			r.pickups[cell] = kind
			r.advance()
		check(r.pickups[cell] == kind, "Maxed or duplicate gear stays on the floor: " + str(spec.name))
		if spec.has("stat"):
			check(r.actors[0][spec.stat] == spec.max, "Upgrade stops at its cap: " + str(spec.name))
	r.actors[1].cell = cell
	r.advance()
	check((int(r.actors[1].gear) & Parts.BATTERY_FLAG) != 0 and r.pickups[cell] == Parts.Kind.NONE, "An eligible rival can collect a part under a fully equipped player")


func _upgrades() -> void:
	var r := open_floor()
	var actor := r.actors[0]
	var start := int(actor.cell)
	r.queue_bomb(0)
	r.advance()
	Parts.collect(actor, Parts.Kind.MAGAZINE)
	Parts.collect(actor, Parts.Kind.COIL)
	actor.cell = start + 1
	r.queue_bomb(0)
	r.advance()
	actor.cell = start + 2
	r.queue_bomb(0)
	r.advance()
	check(r.bombs.size() == 2 and not r.bombs.has(start + 2), "Capacity governs simultaneous live bombs")
	check(r.bombs[start].reach == 2 and r.bombs[start + 1].reach == 3, "Only newly planted bombs use a range upgrade")
	r.bombs[start + 1].fuse = 1
	r.advance()
	check(r.blasts[start + 4] > 0 and r.blasts[start + 5] == 0, "Upgraded range affects actual ray length")
	r = open_floor()
	Parts.collect(r.actors[0], Parts.Kind.WHEEL)
	Parts.collect(r.actors[0], Parts.Kind.WHEEL)
	r.set_direction(0, 2)
	r.advance()
	advance(r, Rules.step_ticks(2) - 1)
	check(r.actors[0].cell == start + 1, "Servo wheel still respects its movement interval")
	r.advance()
	check(r.actors[0].cell == start + 2, "Servo wheel advances earlier than the base speed")


func _push() -> void:
	var r := open_floor()
	var start := int(r.actors[0].cell)
	var bomb := start + 1
	var next := start + 2
	r.bombs[bomb] = {"owner": 2, "fuse": 50, "reach": 4}
	r.set_direction(0, 2)
	r.advance()
	check(r.actors[0].cell == start and r.bombs.has(bomb), "A normal robot cannot walk through a bomb")
	Parts.collect(r.actors[0], Parts.Kind.PUSHER)
	r.board[next] = Rules.Tile.BOX
	r.advance()
	check(r.bombs.has(bomb), "A pusher cannot move a bomb into a crate")
	r.board[next] = Rules.Tile.WALL
	r.advance()
	check(r.bombs.has(bomb), "A pusher cannot move a bomb into a wall")
	r.board[next] = Rules.Tile.FLOOR
	r.actors[1].cell = next
	r.advance()
	check(r.bombs.has(bomb), "A pusher cannot move a bomb onto a player")
	r.actors[1].cell = Rules.cell_of(Rules.SPAWNS[1])
	r.bombs[next] = {"owner": 1, "fuse": 30, "reach": 2}
	r.advance()
	check(r.actors[0].cell == start and r.bombs.has(bomb), "Another bomb blocks the push")
	r.bombs.erase(next)
	var fuse := int(r.bombs[bomb].fuse)
	r.advance()
	check(r.actors[0].cell == bomb and not r.bombs.has(bomb) and r.bombs.has(next), "Pusher moves a bomb one tile and takes its original spot")
	check(r.bombs[next].owner == 2 and r.bombs[next].fuse == fuse - 1 and r.bombs[next].reach == 4, "Pushing keeps the bomb owner, range and countdown")


func _defense() -> void:
	var r := open_floor()
	var actor := r.actors[0]
	Parts.collect(actor, Parts.Kind.ARMOR)
	Parts.collect(actor, Parts.Kind.BATTERY)
	r.queue_restart(0)
	r.advance()
	check(int(actor.gear) == (Parts.ARMOR_FLAG | Parts.BATTERY_FLAG), "Restart while healthy does not spend the battery")
	r.blasts[actor.cell] = Rules.BLAST_TICKS
	r.advance()
	check(actor.stun == 0 and actor.guard == Rules.ARMOR_GUARD and actor.gear == Parts.BATTERY_FLAG, "Armor absorbs one hit and consumes itself")
	advance(r, Rules.ARMOR_GUARD)
	check(actor.stun == 0 and actor.guard == 0, "Lingering fire does not hit again during armor protection")
	r.blasts[actor.cell] = Rules.BLAST_TICKS
	r.advance()
	check(actor.stun == Rules.STUN_TICKS, "A later blast stuns the unarmored robot")
	r.queue_restart(0)
	r.queue_restart(0)
	r.advance()
	check(actor.stun == 0 and actor.guard == Rules.RESTART_GUARD and actor.gear == 0, "One battery clears stun and protects against the remaining flame")
	advance(r, Rules.RESTART_GUARD)
	r.blasts[actor.cell] = 2
	r.advance()
	r.queue_restart(0)
	r.advance()
	check(actor.stun > 0 and actor.guard == 0, "An empty slot cannot restart again")
	Parts.collect(actor, Parts.Kind.BATTERY)
	r.queue_restart(0)
	r.forfeit(0)
	r.advance()
	check(actor.stun == Rules.ELIMINATED, "Leaving the match cancels a queued restart")


func _salvage() -> void:
	var r := open_floor()
	var actor := r.actors[0]
	var cell := int(actor.cell)
	Parts.collect(actor, Parts.Kind.PUSHER)
	r.actors[1].cell = cell
	actor.stun = 3
	r.advance()
	check(actor.stun == Rules.ELIMINATED and r.pickups.count(Parts.Kind.PUSHER) == 1 and r.pickups[cell] == 0, "Touch elimination leaves one earned part on a free neighboring cell")
	advance(r, 15)
	check(r.pickups.count(Parts.Kind.PUSHER) == 1, "An eliminated robot cannot shed a part twice")
	r = open_floor()
	r.actors[0].stun = 1
	r.advance()
	check(r.pickups.count(Parts.Kind.NONE) == Rules.CELLS, "Base stats have no salvage value")
	r.forfeit(1)
	r.forfeit(2)
	r.actors[3].stun = 2
	r.advance()
	check(r.result == Rules.RUNNING, "The last stunned player still has a chance to recover")
	r.advance()
	check(r.result == Rules.DRAW, "The final stun expiring can still produce a draw")


func _wire() -> void:
	var r := open_floor()
	var cell := int(r.actors[0].cell)
	r.pickups[cell] = Parts.Kind.WHEEL
	r.advance()
	r.pickups[cell + 1] = Parts.Kind.PUSHER
	Parts.collect(r.actors[0], Parts.Kind.BATTERY)
	var packet := r.snapshot()
	var state := Rules.read_snapshot(packet)
	check(packet.size() == 611 and packet.size() <= 1024 and not state.is_empty(), "The complete state fits the realtime transport channel")
	check(state.players[0].gear == Parts.BATTERY_FLAG and state.players[0].speed == 1 and state.players[0].recent == Parts.Kind.WHEEL and state.pickups[cell + 1] == Parts.Kind.PUSHER, "The client decodes inventory, pickup feedback and floor items")
	advance(r, Rules.NOTICE_TICKS)
	check(Rules.read_snapshot(r.snapshot()).players[0].recent == Parts.Kind.NONE, "The recent pickup message expires")
	packet[packet.size() - 1] = 255
	check(Rules.read_snapshot(packet).is_empty(), "An invalid part is rejected before rendering")
	check(Rules.read_snapshot(packet.slice(0, 452)).is_empty(), "The previous mode packet layout is rejected")
