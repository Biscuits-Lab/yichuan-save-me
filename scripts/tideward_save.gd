extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")
const Chronicle = preload("res://scripts/tideward_chronicle.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const Coop = preload("res://scripts/tideward_coop.gd")
const Farm = preload("res://scripts/tideward_farm.gd")
const ExpeditionState = preload("res://scripts/tideward_expedition_state.gd")
const OldField = preload("res://assets/generated/tideward/map_kit/field_remaster/previous_floor.gd")
const VERSION := 19
const RETIRED_PARTNERS := ["foam_loofah", "reef_star"]
const MAX_SAVE_BYTES := 1024 * 1024
const MAX_SLOT_BYTES := 2 * MAX_SAVE_BYTES + 4096
const SLOT_FILES := ["tideward-v1.save", "tideward-slot-2.save", "tideward-slot-3.save"]

enum SlotStatus { EMPTY, READY, RECOVERABLE, DAMAGED }

static func slot_path(index: int, directory: String = "user://") -> String:
	return directory.path_join(SLOT_FILES[index])

static func inspect_slot(path: String) -> Dictionary:
	var progress := read(path)
	if not progress.is_empty():
		return {"status": SlotStatus.READY, "progress": progress, "modified": FileAccess.get_modified_time(path)}
	var backup := path + ".bak"
	progress = read(backup)
	if not progress.is_empty():
		return {"status": SlotStatus.RECOVERABLE, "progress": progress, "modified": FileAccess.get_modified_time(backup)}
	var occupied := FileAccess.file_exists(path) or FileAccess.file_exists(backup) \
		or DirAccess.dir_exists_absolute(path) or DirAccess.dir_exists_absolute(backup)
	return {"status": SlotStatus.DAMAGED if occupied else SlotStatus.EMPTY, "progress": {}, "modified": 0}

static func read(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() < 8 or file.get_length() > MAX_SLOT_BYTES:
		return {}
	var value: Variant = file.get_var()
	if not value is Dictionary:
		return {}
	var has_record: bool = value.has("rewind") and bounded_int(value.get("version"), 15, VERSION)
	var record: Variant = value.get("rewind")
	value.erase("rewind")
	if file.get_length() > MAX_SAVE_BYTES and not record is Dictionary:
		return {}
	var progress := normalize_progress(value)
	if progress.is_empty():
		return {}
	if has_record:
		var validated := normalize_record(record)
		if validated.is_empty():
			return {}
		progress["rewind"] = validated
	elif progress.get("defeated", false):
		return {}
	return progress

static func normalize_record(value: Variant) -> Dictionary:
	if not value is Dictionary or value.get("kind") not in ["first", "legacy", "mirror"] or not bounded_int(value.get("at"), 1, 253402300799):
		return {}
	var moment: Variant = value.get("progress")
	if not moment is Dictionary or moment.has("rewind") or moment.get("defeated", false):
		return {}
	var snapshot := normalize_progress(moment)
	return {} if snapshot.is_empty() else {"kind": value.kind, "at": value.at, "progress": snapshot}

static func make_record(kind: String, progress: Dictionary) -> Dictionary:
	return {"kind": kind, "at": int(Time.get_unix_time_from_system()), "progress": progress.duplicate(true)}

static func on_previous_plain_trail(point: Vector2) -> bool:
	# The first prairie used 38-pixel half-width trails and 44-pixel clearings.
	var sites := World.points("plain")
	for edge: Array in World.ExpeditionBook.MAPS.plain.edges:
		var a: Vector2 = sites[edge[0]].pos
		var b: Vector2 = sites[edge[1]].pos
		if point.distance_squared_to(Geometry2D.get_closest_point_to_segment(point, a, b)) <= 38.0 * 38.0:
			return true
	for key: String in World.ExpeditionBook.SITES.plain:
		if point.distance_squared_to(sites[key].pos) <= 44.0 * 44.0:
			return true
	return false

static func previous_field_position(area: String, point: Vector2) -> Vector2:
	var old: Dictionary = OldField.MAPS[area]
	var pins := World.points(area)
	var nearest := -1
	var distance := INF
	for i in old.ids.size():
		var d: float = point.distance_squared_to(old.sites[i])
		if d < distance and pins.has(old.ids[i]):
			nearest = i
			distance = d
	if nearest < 0: return point
	# A sleeve on a mirror map can already be a valid spot in both revisions.
	if not old.floor.any(func(polygon: Array) -> bool: return Geometry2D.is_point_in_polygon(point, PackedVector2Array(polygon))):
		return point
	var spot: Vector2 = pins[old.ids[nearest]].pos
	if old.ids[nearest] == World.WAYPOINT_SITE: return World.waypoint_arrival(area)
	var layout := World.layout(area)
	var offset := (point-Vector2(old.sites[nearest])).limit_length(18.0)
	var floor := layout.nearest_floor(spot + offset, 44)
	return floor if floor.is_finite() else World.waypoint_arrival(area)

static func normalize_progress(value: Variant) -> Dictionary:
	if not value is Dictionary or not bounded_int(value.get("version"), 1, VERSION):
		return {}
	if not value.get("player") is Vector2 or not value.player.is_finite():
		return {}
	if value.version == 1:
		# The office has a new layout. Keep the party, supplies and completed trial.
		value.player = Data.SPAWN
		value["probes"] = value.get("bells")
		value["kits"] = value.get("balms")
		value["released"] = value.get("badge")
		value["qa_passed"] = value.released
	if value.version < 3:
		if not bounded_int(value.get("probes"), 0, Data.PROBE_SUPPLY) or not bounded_int(value.get("kits"), 0, Data.KIT_SUPPLY):
			return {}
		value["location"] = "office"
		value["chapter"] = World.Chapter.BRIEFING
		value["coins"] = Data.STARTING_COINS
		value["bag"] = Data.STARTING_BAG.duplicate()
		value.bag.ball = value.probes
		value.bag.supply = value.kits
	if value.get("location") not in World.LOCATIONS:
		return {}
	var room: Variant = value.get("room") if value.version >= 8 else ""
	if not room is String or (not room.is_empty() and (room not in Rooms.ROSTER or Rooms.ROSTER[room].map != value.location)):
		return {}
	var previous_field: bool = room.is_empty() and value.version < 19 and OldField.MAPS.has(value.location)
	if previous_field:
		value.player = previous_field_position(value.location, value.player)
	var previous_tent: bool = room == "desert_tent" and value.version < 12
	if previous_tent:
		# Keep the same spot on the tent floor when its cutaway changes scale about the south door.
		if not World.area_bounds(value.location, room).has_point(value.player):
			return {}
		var doorstep := Vector2(384, 470)
		value.player = doorstep + (value.player - doorstep) * Vector2(494.0 / 714.0, 236.0 / 374.0)
	if room.is_empty():
		value.player = World.resume_boundary_fade_side(value.location, value.player)
	if room.is_empty() and World.on_waypoint_base(value.location, value.player):
		# Older saves may place the player on what is now the device's base.
		value["player"] = World.waypoint_arrival(value.location)
	if not World.layout(value.location,room).walkable(value.player, "", true):
		var bounds := World.area_bounds(value.location, room)
		if not bounds.has_point(value.player):
			return {}
		# Older map layouts can move the floor beyond the usual outdoor correction radius.
		var radius := 28 if room.is_empty() and value.version >= 13 else 80
		var adjusted := World.layout(value.location, room).nearest_floor(value.player, radius)
		if not adjusted.is_finite() and value.location == "plain" and room.is_empty() and on_previous_plain_trail(value.player):
			adjusted = World.layout("plain").nearest_floor(value.player, 96)
		if not adjusted.is_finite() or not World.walkable(value.location, adjusted, room):
			return {}
		value["player"] = adjusted
	value["room"] = room
	if not bounded_int(value.get("chapter"), World.Chapter.BRIEFING, World.Chapter.COMPLETE) or not bounded_int(value.get("coins"), 0, Data.MAX_COINS):
		return {}
	if value.version < 18:
		value["expedition"] = ExpeditionState.migrate(value.chapter)
	elif not ExpeditionState.valid(value.get("expedition")):
		return {}
	if not value.get("bag") is Dictionary:
		return {}
	if value.version < 5:
		for id in Data.FOOD_ITEMS:
			value.bag[id] = Data.STARTING_BAG[id]
	if value.bag.size() != Data.ITEMS.size():
		return {}
	for id in Data.ITEMS:
		if not bounded_int(value.bag.get(id), 0, Data.MAX_STACK):
			return {}
	if not value.get("released") is bool or not value.get("qa_passed") is bool:
		return {}
	if not value.get("party") is Array or not value.get("seen") is Array:
		return {}
	if not bounded_int(value.get("lead"), 0, value.party.size() - 1):
		return {}
	var defeated: Variant = value.get("defeated", false)
	if not defeated is bool or (defeated and value.version < 15):
		return {}
	if value.version < 17 and not remove_retired_partners(value, defeated):
		return {}
	defeated = value.get("defeated", false)
	if (value.version < 13 and value.party.size() > Data.SPECIES.size()) or value.seen.size() > Data.SPECIES.size():
		return {}
	var observed: Array[String] = []
	for id in value.seen:
		if id not in Data.SPECIES or id in observed:
			return {}
		observed.append(id)
	var owned: Array[String] = []
	var member_keys := {}
	var hen_count := 0
	for member in value.party:
		if not member is Dictionary or member.get("id") not in observed:
			return {}
		var key: Variant = member.get("uid", member.id) if value.version >= 13 else member.id
		if not valid_member_key(key, member.id) or member_keys.has(key):
			return {}
		member["uid"] = key
		member_keys[key] = true
		if not bounded_int(member.get("level"), 2, Data.MAX_LEVEL):
			return {}
		member["wins"] = member.get("wins", 0) if value.version >= 6 else 0
		member["awakened"] = member.get("awakened", false) if value.version >= 6 else false
		if not bounded_int(member.wins, 0, Data.AWAKEN_WINS) or not member.awakened is bool:
			return {}
		if member.awakened and (member.level < Data.AWAKEN_LEVEL or member.wins < Data.AWAKEN_WINS):
			return {}
		var prepared: Variant = member.get("evolution_prepared", false) if value.version >= 14 else false
		if not prepared is bool or (prepared and (not member.awakened or not Data.Evolution.is_equippable(member.id))):
			return {}
		member["evolution_prepared"] = prepared
		if value.version < 10:
			member["stars"] = 1
		if not bounded_int(member.get("stars"), 1, Data.MAX_STARS):
			return {}
		if not bounded_int(member.get("hp"), 0, Data.max_hp(member)) or not bounded_int(member.get("xp"), 0, Data.xp_goal(member.level) - 1):
			return {}
		if value.version < 3:
			member["rank"] = 0
		if not bounded_int(member.get("rank"), 0, Data.MAX_RANK):
			return {}
		if member.id not in owned:
			owned.append(member.id)
		hen_count += int(member.id == Coop.HEN)
	if (value.party[value.lead].hp <= 0) != defeated:
		return {}
	# QA records a past milestone even when a retired companion leaves the party.
	if value.released and not value.qa_passed:
		return {}
	var has_hen := Coop.HEN in owned
	if value.version < 10:
		var laid: Variant = value.get("nest_laid", false)
		if not laid is bool or (laid and (not has_hen or "naidan" not in owned)):
			return {}
		var coop := Coop.fresh()
		if has_hen:
			coop.hens = 1
			coop.ready_at[0] = Coop.now()
		value["coop"] = coop
		value["fusion_stock"] = {}
		value.erase("nest_laid")
	elif not valid_coop(value.get("coop"), has_hen) or not valid_fusion_stock(value.get("fusion_stock"), owned):
		return {}
	if value.version >= 13 and hen_count != value.coop.hens:
		return {}
	if value.version < 11:
		value["farm"] = Farm.fresh()
	elif not Farm.valid(value.get("farm"), value.chapter):
		return {}
	var leader := Data.member_key(value.party[value.lead])
	var carried: Variant = value.get("carried", default_carry(member_keys.keys(), leader)) if value.version >= 6 else default_carry(owned, leader)
	if not unique_subset(carried, member_keys.keys(), Data.CARRY_LIMIT) or leader not in carried:
		return {}
	if defeated:
		for member: Dictionary in value.party:
			if Data.member_key(member) in carried and member.hp > 0:
				return {}
	value["carried"] = carried
	var visited: Variant = value.get("visited", inferred_visits(value)) if value.version >= 6 else inferred_visits(value)
	if not unique_subset(visited, World.LOCATIONS.keys(), World.LOCATIONS.size()) or value.location not in visited:
		return {}
	value["visited"] = visited
	# Early saves only identify the interior the player was standing in.
	var visited_rooms: Variant = value.get("visited_rooms", [] if room.is_empty() else [room])
	var atlas_rooms := Rooms.ROSTER.keys()
	atlas_rooms.append(Rooms.COOP)
	if not unique_subset(visited_rooms, atlas_rooms, atlas_rooms.size()) or (not room.is_empty() and room not in visited_rooms):
		return {}
	for id: String in visited_rooms:
		if Rooms.atlas_parent(id) not in visited:
			return {}
	value["visited_rooms"] = visited_rooms
	var inner_step: Variant = value.get("inner_step") if value.version >= 9 else Inner.Step.RECORD
	if not bounded_int(inner_step, Inner.Step.RECORD, Inner.Step.COMPLETE):
		return {}
	for map_id in Inner.MAPS:
		if map_id in visited and not World.map_open(map_id, value.chapter, inner_step):
			return {}
	if inner_step > Inner.Step.RECORD and Inner.PHASE_MAPS[inner_step] not in visited:
		return {}
	value["inner_step"] = inner_step
	var active_waypoints: Variant = value.get("active_waypoints", [])
	if not unique_subset(active_waypoints, World.WAYPOINTS.keys(), World.WAYPOINTS.size()):
		return {}
	for id in active_waypoints:
		if id not in visited or not World.map_open(id, value.chapter, inner_step):
			return {}
	value["active_waypoints"] = active_waypoints
	var springs: Variant = value.get("echo_springs_used") if value.version >= 16 else []
	if not unique_subset(springs, World.ECHO_SPRINGS.keys(), World.ECHO_SPRINGS.size()):
		return {}
	for map_id: String in springs:
		if map_id not in visited or value.chapter < World.ECHO_SPRINGS[map_id]:
			return {}
	value["echo_springs_used"] = springs
	if value.version < 7:
		value["chronicle"] = Chronicle.INITIAL.duplicate()
	if not value.get("chronicle") is Dictionary or value.chronicle.size() != Chronicle.INITIAL.size():
		return {}
	for id in Chronicle.INITIAL:
		var step: Variant = value.chronicle.get(id)
		if not bounded_int(step, 0, Chronicle.COMPLETE):
			return {}
		if step > 0 and (id not in visited or value.chapter < World.map_unlock(id)):
			return {}
	if value.chronicle.press == Chronicle.COMPLETE and not Chronicle.has_print_records(value.chronicle):
		return {}
	var cleared: Variant = value.get("meme_cleared", [])
	if not cleared is Array or cleared.size() > Monsters.ROSTER.size():
		return {}
	var checked: Array[String] = []
	for id in cleared:
		if id not in Monsters.ROSTER or id in checked:
			return {}
		checked.append(id)
		if Monsters.can_capture(id) and id not in observed:
			observed.append(id)
	value["seen"] = observed
	value["meme_cleared"] = checked
	if value.version < 13 and value.coop.hens > hen_count:
		# Older captures recorded additional hens in the coop without saving their stats.
		for number in range(hen_count + 1, int(value.coop.hens) + 1):
			var hen := Data.member(Coop.HEN, 3)
			hen.uid = "%s@%d" % [Coop.HEN, number]
			value.party.append(hen)
		value.version = VERSION
	elif previous_tent or previous_field:
		value.version = VERSION
	return value

static func remove_retired_partners(progress: Dictionary, was_defeated: bool) -> bool:
	var legacy_keys: Array[String] = []
	var retired_keys := {}
	var surviving_party: Array[Dictionary] = []
	var positions := {}
	var lead := -1
	var first_healthy := -1
	for i in progress.party.size():
		var member: Variant = progress.party[i]
		if not member is Dictionary or not member.get("id") is String or not member.get("hp") is int:
			return false
		var key: Variant = member.get("uid", member.id) if progress.version >= 13 else member.id
		if not valid_member_key(key, member.id) or key in positions or key in retired_keys:
			return false
		legacy_keys.append(key)
		if member.id in RETIRED_PARTNERS:
			if member.id not in progress.seen:
				return false
			retired_keys[key] = true
			continue
		if i == progress.lead:
			lead = surviving_party.size()
		if first_healthy < 0 and member.hp > 0:
			first_healthy = surviving_party.size()
		positions[key] = surviving_party.size()
		surviving_party.append(member)

	progress.seen = progress.seen.filter(func(id: Variant) -> bool: return id not in RETIRED_PARTNERS)
	if progress.get("meme_cleared") is Array:
		progress.meme_cleared = progress.meme_cleared.filter(func(id: Variant) -> bool: return id not in RETIRED_PARTNERS)
	if progress.get("fusion_stock") is Dictionary:
		for id in RETIRED_PARTNERS:
			progress.fusion_stock.erase(id)
	if retired_keys.is_empty():
		return true

	if (progress.party[progress.lead].hp <= 0) != was_defeated:
		return false
	var old_leader := legacy_keys[progress.lead]
	var old_carried: Variant = progress.get("carried", default_carry(legacy_keys, old_leader)) if progress.version >= 6 else default_carry(legacy_keys, old_leader)
	if not unique_subset(old_carried, legacy_keys, Data.CARRY_LIMIT) or old_leader not in old_carried:
		return false
	var carried: Array = old_carried.filter(func(key: Variant) -> bool: return key not in retired_keys)
	if surviving_party.is_empty():
		var starter := Data.member(Data.ORIGINAL_SPECIES[0], 3)
		if was_defeated:
			starter.hp = 0
		surviving_party.append(starter)
		if starter.id not in progress.seen:
			progress.seen.append(starter.id)
		carried.append(starter.id)
		lead = 0
	elif lead < 0:
		for key in carried:
			var slot: int = positions[key]
			if (surviving_party[slot].hp <= 0) == was_defeated:
				lead = slot
				break
		if lead < 0:
			lead = maxi(0, first_healthy)
		var replacement := surviving_party[lead]
		if not was_defeated and replacement.hp == 0:
			replacement.hp = 1
		var replacement_key := Data.member_key(replacement) if progress.version >= 13 else str(replacement.id)
		if replacement_key not in carried:
			carried.append(replacement_key)

	progress.party = surviving_party
	progress.lead = lead
	progress.carried = carried
	progress["defeated"] = surviving_party[lead].hp <= 0
	return true

static func valid_member_key(key: Variant, species: String) -> bool:
	if not key is String:
		return false
	if key == species:
		return true
	var prefix := species + "@"
	if not key.begins_with(prefix):
		return false
	var suffix: String = key.substr(prefix.length())
	return suffix.is_valid_int() and suffix.length() <= 9 and int(suffix) >= 2 and str(int(suffix)) == suffix

static func valid_coop(value: Variant, has_hen: bool) -> bool:
	if not value is Dictionary or not bounded_int(value.get("slots"), 1, Coop.SLOT_COUNT) or not bounded_int(value.get("hens"), 0, Coop.SLOT_COUNT):
		return false
	if (value.hens > 0) != has_hen or not bounded_int(value.get("eggs"), 0, Data.MAX_STACK):
		return false
	if not has_hen and value.eggs > 0:
		return false
	var times: Variant = value.get("ready_at")
	if not times is Array or times.size() != Coop.SLOT_COUNT:
		return false
	var occupied := mini(value.slots, value.hens)
	for slot in range(Coop.SLOT_COUNT):
		var deadline: Variant = times[slot]
		if not deadline is int or deadline < 0 or (deadline > 0) != (slot < occupied):
			return false
	return true

static func valid_fusion_stock(value: Variant, owned: Array[String]) -> bool:
	if not value is Dictionary or value.size() > owned.size():
		return false
	for id in value:
		var counts: Variant = value[id]
		if id not in owned or not counts is Array or counts.size() != Data.MAX_STARS - 1:
			return false
		for count in counts:
			if not count is int or count < 0:
				return false
	return true

static func default_carry(owned: Array, leader: String) -> Array[String]:
	var result: Array[String] = [leader]
	for id in owned:
		if result.size() == Data.CARRY_LIMIT:
			break
		if id != leader:
			result.append(id)
	return result

static func inferred_visits(value: Dictionary) -> Array[String]:
	var result: Array[String] = [value.location]
	var past_milestones := {
		"village": World.Chapter.FOREST, "forest": World.Chapter.OASIS, "desert": World.Chapter.PUMP,
		"coast": World.Chapter.MINE, "mine": World.Chapter.RETURN,
	}
	for id in past_milestones:
		if id not in result and value.chapter >= past_milestones[id]:
			result.append(id)
	if "office" not in result and value.qa_passed:
		result.append("office")
	return result

static func unique_subset(values: Variant, allowed: Array, maximum: int) -> bool:
	if not values is Array or values.size() > maximum:
		return false
	var used := {}
	for id in values:
		if id not in allowed or used.has(id):
			return false
		used[id] = true
	return true

static func bounded_int(value: Variant, minimum: int, maximum: int) -> bool:
	return value is int and value >= minimum and value <= maximum

static func write(path: String, data: Dictionary) -> bool:
	var temp := "%s.%d-%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return false
	file.store_var(data)
	file.flush()
	var write_error := file.get_error()
	var within_limit := file.get_length() <= (MAX_SLOT_BYTES if data.has("rewind") else MAX_SAVE_BYTES)
	file.close()
	var saved := write_error == OK and within_limit and preserve_backup(path, temp + ".bak") and DirAccess.rename_absolute(temp, path) == OK
	if not saved:
		DirAccess.remove_absolute(temp)
	return saved

static func preserve_backup(path: String, pending_backup: String) -> bool:
	# A damaged primary must never replace the last readable backup.
	if read(path).is_empty():
		return true
	var saved := DirAccess.copy_absolute(path, pending_backup) == OK \
		and DirAccess.rename_absolute(pending_backup, path + ".bak") == OK
	if not saved and FileAccess.file_exists(pending_backup):
		DirAccess.remove_absolute(pending_backup)
	return saved
