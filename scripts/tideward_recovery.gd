extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const ExpeditionState = preload("res://scripts/tideward_expedition_state.gd")
const KIND_NAMES := {"first": "起行记录", "legacy": "旧档接续记录", "mirror": "传送点存档"}
const ROWS_PER_PAGE := 5

static func fee(coins: int) -> int:
	return 0 if coins <= 0 else clampi(floori(coins / 10.0), 1, 30)

static func camp_name(location: String) -> String:
	if Inner.contains(location):
		return World.LOCATIONS[Inner.ARCHIVE].name
	return World.LOCATIONS.office.name if location == "office" else Rooms.ROSTER[Rooms.INN].name

static func heal_pets(members: Array) -> void:
	for member: Dictionary in members:
		member.hp = Data.max_hp(member)

static func supply(members: Array, items: Dictionary) -> void:
	heal_pets(members)
	items.ball = maxi(items.ball, Data.PROBE_SUPPLY)
	items.supply = maxi(items.supply, Data.KIT_SUPPLY)

static func rescue(current: Dictionary) -> Dictionary:
	var next := current.duplicate(true)
	next.coins -= fee(next.coins)
	next.room = ""
	if Inner.contains(next.location):
		next.location = Inner.ARCHIVE
		next.player = Inner.PORTALS.fold_archive.inner.spawn
	elif next.location == "office":
		next.player = Data.STAFF.jiahao.pos + Vector2(20, 0)
	else:
		next.location = "village"
		next.room = Rooms.INN
		next.player = Vector2(Rooms.ROSTER[Rooms.INN].exit) - Vector2(0, 36)
	if next.location not in next.visited:
		next.visited.append(next.location)
	if not next.room.is_empty():
		if not next.has("visited_rooms"):
			next["visited_rooms"] = []
		if next.room not in next.visited_rooms:
			next.visited_rooms.append(next.room)
	supply(next.party, next.bag)
	return next

static func place(record: Dictionary) -> String:
	var moment: Dictionary = record.progress
	if not moment.room.is_empty():
		return Rooms.ROSTER[moment.room].name
	return World.LOCATIONS[moment.location].name + (" · 传送点" if record.kind == "mirror" else "")

static func stamp(record: Dictionary) -> String:
	var local := int(record.at) + int(Time.get_time_zone_from_system().bias) * 60
	return Time.get_datetime_string_from_unix_time(local, true).left(16)

static func objective(moment: Dictionary) -> String:
	if moment.has("expedition"):
		var id := ExpeditionState.main_task(moment.expedition)
		if id.is_empty(): return "阿渡已署名 · 自由勘路"
		return World.ExpeditionBook.QUESTS[id].title
	return World.field_objective(moment.location, moment.room, moment.chapter, moment.inner_step, moment.visited, moment.chronicle).goal

static func companions(moment: Dictionary) -> String:
	var names := PackedStringArray()
	for key: String in moment.carried:
		for member: Dictionary in moment.party:
			if Data.member_key(member) == key:
				names.append(Data.member_name(member))
				break
	return "、".join(names)

static func comparison(now: Dictionary, then: Dictionary) -> Array:
	var rows := [["铜币", str(now.coins), str(then.coins)], ["同行伙伴", companions(now), companions(then)],
		["委托", objective(now), objective(then)], ["图鉴记录", str(now.seen.size()) + " 种", str(then.seen.size()) + " 种"]]
	var current := {}
	var saved := {}
	var keys: Array = []
	for member: Dictionary in now.party:
		var key := Data.member_key(member)
		current[key] = member
		keys.append(key)
	for member: Dictionary in then.party:
		var key := Data.member_key(member)
		saved[key] = member
		if not current.has(key):
			keys.append(key)
	for key: String in keys:
		var a: Dictionary = current.get(key, {})
		var b: Dictionary = saved.get(key, {})
		if a != b or key in now.carried or key in then.carried:
			var pet: Dictionary = b if a.is_empty() else a
			rows.append([Data.member_name(pet), pet_summary(a), pet_summary(b)])
	for id: String in Data.ITEMS:
		if now.bag[id] != then.bag[id]:
			rows.append([Data.ITEMS[id].name, str(now.bag[id]), str(then.bag[id])])
	if now.active_waypoints != then.active_waypoints:
		rows.append(["已激活传送点", "%d 处" % now.active_waypoints.size(), "%d 处" % then.active_waypoints.size()])
	for map_id: String in World.ECHO_SPRINGS:
		var used_now: bool = map_id in now.echo_springs_used
		var used_then: bool = map_id in then.echo_springs_used
		if used_now != used_then:
			rows.append([World.LOCATIONS[map_id].name + "泉水", "已取水" if used_now else "未取水", "已取水" if used_then else "未取水"])
	return rows

static func pet_summary(member: Dictionary) -> String:
	if member.is_empty():
		return "未拥有"
	return "Lv.%d · %d星 · 体力 %d/%d" % [member.level, member.stars, member.hp, Data.max_hp(member)]
