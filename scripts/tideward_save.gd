extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const World = preload("res://scripts/tideward_world.gd")
const Monsters = preload("res://scripts/tideward_monsters.gd")
const Chronicle = preload("res://scripts/tideward_chronicle.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const Coop = preload("res://scripts/tideward_coop.gd")
const Farm = preload("res://scripts/tideward_farm.gd")
const VERSION := 14
const MAX_SAVE_BYTES := 1024 * 1024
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
	if file == null or file.get_length() < 8 or file.get_length() > MAX_SAVE_BYTES:
		return {}
	var value: Variant = file.get_var()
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
	if not World.walkable(value.location, value.player, room):
		var bounds := World.area_bounds(value.location, room)
		if not bounds.has_point(value.player):
			return {}
		# Older map layouts can move the floor beyond the usual outdoor correction radius.
		var radius := 28 if room.is_empty() and value.version >= 13 else 80
		var adjusted := World.layout(value.location, room).nearest_floor(value.player, radius)
		if not adjusted.is_finite() or not World.walkable(value.location, adjusted, room):
			return {}
		value["player"] = adjusted
	value["room"] = room
	if not bounded_int(value.get("chapter"), World.Chapter.BRIEFING, World.Chapter.COMPLETE) or not bounded_int(value.get("coins"), 0, Data.MAX_COINS):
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
	if (value.version < 13 and value.party.size() > Data.SPECIES.size()) or value.seen.size() > Data.SPECIES.size():
		return {}
	if not bounded_int(value.get("lead"), 0, value.party.size() - 1):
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
	if value.party[value.lead].hp <= 0 or (value.qa_passed and owned.size() < 2) or (value.released and not value.qa_passed):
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
	value["carried"] = carried
	var visited: Variant = value.get("visited", inferred_visits(value)) if value.version >= 6 else inferred_visits(value)
	if not unique_subset(visited, World.LOCATIONS.keys(), World.LOCATIONS.size()) or value.location not in visited:
		return {}
	value["visited"] = visited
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
	elif previous_tent:
		value.version = VERSION
	return value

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
	var within_limit := file.get_length() <= MAX_SAVE_BYTES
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
