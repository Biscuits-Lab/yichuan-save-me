extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const HEN := "milk_hen"
const SLOT_COUNT := 5
const UPGRADE_PRICES := [30, 60, 100, 150]
const LAY_INTERVAL := 5 * 60
const ACCELERATE_PRICE := 8
const EGG_WEIGHTS := [
	Data.DRAW_WEIGHTS,
	{"常见": 46, "稀有": 31, "史诗": 18, "传说": 5},
	{"常见": 40, "稀有": 33, "史诗": 20, "传说": 7},
	{"常见": 34, "稀有": 35, "史诗": 22, "传说": 9},
	{"常见": 28, "稀有": 36, "史诗": 24, "传说": 12},
]

static func now() -> int:
	return floori(Time.get_unix_time_from_system())

static func fresh() -> Dictionary:
	return {"hens": 0, "slots": 1, "eggs": 0, "ready_at": [0, 0, 0, 0, 0]}

static func upgrade_price(coop: Dictionary) -> int:
	return UPGRADE_PRICES[coop.slots - 1] if coop.slots < SLOT_COUNT else 0

static func egg_weights(coop: Dictionary) -> Dictionary:
	return EGG_WEIGHTS[coop.slots - 1]

static func start_new_nests(coop: Dictionary, time: int) -> void:
	for slot in range(mini(coop.slots, coop.hens)):
		if coop.ready_at[slot] == 0:
			coop.ready_at[slot] = time + LAY_INTERVAL

static func ready_slots(coop: Dictionary, time: int) -> Array[int]:
	var ready: Array[int] = []
	for slot in range(mini(coop.slots, coop.hens)):
		if coop.ready_at[slot] > 0 and time >= coop.ready_at[slot]:
			ready.append(slot)
	return ready

static func next_laying_slot(coop: Dictionary, time: int) -> int:
	var selected := -1
	for slot in range(mini(coop.slots, coop.hens)):
		var deadline: int = coop.ready_at[slot]
		if deadline > time and (selected < 0 or deadline < coop.ready_at[selected]):
			selected = slot
	return selected

static func is_laying(coop: Dictionary, slot: int, time: int) -> bool:
	return slot >= 0 and slot < mini(coop.slots, coop.hens) and coop.ready_at[slot] > time

static func collect(coop: Dictionary, time: int, slot: int = -1) -> int:
	var ready := ready_slots(coop, time)
	if slot >= 0:
		if slot not in ready:
			return 0
		ready.assign([slot])
	var amount := mini(ready.size(), Data.MAX_STACK - coop.eggs)
	for i in range(amount):
		coop.ready_at[ready[i]] = time + LAY_INTERVAL
	coop.eggs += amount
	return amount
