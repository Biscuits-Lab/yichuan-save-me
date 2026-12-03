extends RefCounted

const World = preload("res://scripts/tideward_world.gd")
const Rooms = preload("res://scripts/tideward_rooms.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const Data = preload("res://scripts/tideward_data.gd")
const Expedition = World.ExpeditionBook
const COOP_BOUNDS := Rect2(0, -66.6667, 1280, 853.3334)
# These surveys end at the scene edges. The playable road approaches extend beyond the paper.
const CORE_FRAME_PLATES := ["village", "forest", "relay", "archive", "desert", "coast", "mine", "press", "inner_archive"]

const COOP_SITES := {
	"bench": {"name": "工作台", "pos": Vector2(123, 523)},
	"nests": {"name": "草窝", "pos": Vector2(640, 407)},
	"basket": {"name": "收蛋篮", "pos": Vector2(1057, 554)},
}

static func ids() -> Array:
	return World.LOCATIONS.keys() + Rooms.ROSTER.keys() + [Rooms.COOP]

static func parent_map(id: String) -> String:
	return id if id in World.LOCATIONS else Rooms.atlas_parent(id)

static func title(id: String) -> String:
	return World.LOCATIONS[id].name if id in World.LOCATIONS else Rooms.atlas_name(id)

static func region(id: String) -> String:
	var area := parent_map(id)
	if area in ["G", "P", "N", "H"]:
		return "夜渡附册"
	if area in ["L", "K", "C", "T"]:
		return "雾港潮刻"
	return Inner.TITLE if Inner.contains(area) else World.REGIONS[World.region_of(area)].name

static func bounds(id: String) -> Rect2:
	if id in CORE_FRAME_PLATES:
		return World.MAP_BOUNDS
	if id == Rooms.COOP:
		return COOP_BOUNDS
	if id in World.LOCATIONS and id not in Expedition.MAPS:
		return World.area_bounds(id)
	var parent := parent_map(id)
	var frame := World.layout(parent, "" if parent == id else id).texture_rect
	var size := frame.size
	size.x = maxf(size.x, size.y * 1.5)
	size.y = maxf(size.y, size.x / 1.5)
	return Rect2(frame.get_center() - size * 0.5, size)

static func points(id: String) -> Dictionary:
	if id == Rooms.COOP:
		return COOP_SITES
	var parent := parent_map(id)
	return World.points(parent, "" if id == parent else id)

static func resident_name(id: String, site: String) -> String:
	return Expedition.SITES.get(id, {}).get(site, {}).get("npc", "")

static func habitat_center(id: String) -> Vector2:
	if id in World.HABITAT:
		return World.HABITAT[id].get_center()
	return bounds(id).get_center()

static func inhabitants(id: String) -> PackedStringArray:
	var result := PackedStringArray()
	var profiles: Array = [World.WILD[id]] if id in World.WILD else []
	if id == "office":
		profiles = Data.ZONES.values()
	for profile: Dictionary in profiles:
		for key: String in profile.pets:
			var name: String = Data.creature(key).get("name", key)
			if name not in result:
				result.append(name)
	return result

static func link(target: String, kind: String, position: Vector2, direction: Vector2, source: String, label: String) -> Dictionary:
	return {"id": target, "type": kind, "position": position, "direction": direction, "source": source, "label": label}

static func links(id: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var parent := parent_map(id)
	if parent.is_empty():
		return result
	if id == Rooms.COOP:
		result.append(link(parent, "exit", Vector2(640, 667), Vector2.DOWN, "coop_back", "返回"))
		return result
	if parent != id:
		result.append(link(parent, "exit", World.points(parent, id)[Rooms.EXIT].pos, Vector2.DOWN, Rooms.EXIT, "返回"))
		return result

	for gate_id: String in World.LOCATIONS[id].gates:
		var gate: Dictionary = World.GATES[gate_id]
		result.append(link(gate.target, "road", gate.core_edge, gate.dir, gate_id, World.DIRECTION_NAMES[gate.dir]))
	var sites := World.points(id)
	for portal: Dictionary in Expedition.PORTALS:
		var from: String = portal.a
		var to: String = portal.b
		if from.get_slice(".", 0) != id:
			if portal.one or to.get_slice(".", 0) != id:
				continue
			from = portal.b
			to = portal.a
		var key := from.get_slice(".", 1)
		var route := link(to.get_slice(".", 0), "expedition", sites[key].pos, Vector2.ZERO, key, "→")
		route.anchor = to
		route.gate = portal.gate
		route.one_way = portal.one
		result.append(route)
	for room_id: String in Rooms.ROSTER:
		if Rooms.atlas_parent(room_id) == id:
			result.append(link(room_id, "door", sites[room_id].pos, Vector2.UP, room_id, "室内"))
	if id == Rooms.atlas_parent(Rooms.COOP):
		result.append(link(Rooms.COOP, "door", sites.nest.pos, Vector2.UP, "nest", "进入"))
	for site: String in Inner.PORTALS:
		var portal: Dictionary = Inner.PORTALS[site]
		if id == portal.surface.map or id == portal.inner.map:
			var target: String = portal.inner.map if id == portal.surface.map else portal.surface.map
			result.append(link(target, "mirror", sites[site].pos, Vector2.ZERO, site, "夹页镜"))
	return result

