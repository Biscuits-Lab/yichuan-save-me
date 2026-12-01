extends RefCounted
## Fogfir-only visibility pass. Geometry is still painted in the existing
## sorted array; this changes foreground opacity, never a depth or collider.
const Layout = preload("res://scripts/tideward_map_layout.gd")
const ENTER_RATIO := 0.19
const EXIT_RATIO := 0.105
const BLOCKING_ALPHA := 0.22
const FADED_ALPHA := 0.52
const FADE_SECONDS := 0.13
const RESTORE_SECONDS := 0.19
const MAX_STEP := 0.05
const COMPOUND := {
	"BankCypress": {"texture": preload("res://assets/generated/tideward/map_kit/fogfir_g2_clean_v01/bankcypress-complete.png"), "world_rect": Rect2(279.8513714, 208.7027027, 94.0, 125.0), "first_source": "BankCypress"},
	"TrailTree11": {"texture": preload("res://assets/generated/tideward/map_kit/fogfir_g2_v03_full_crowns/trailtree11-build02-uncropped.png"), "world_rect": Rect2(340.5, 237.825, 113.0, 110.175), "first_source": "TrailTree11"},
	"TrailTree12": {"texture": preload("res://assets/generated/tideward/map_kit/fogfir_g2_v03_full_crowns/trailtree12-build02-uncropped.png"), "world_rect": Rect2(400.0, 264.1125, 94.0, 89.8875), "first_source": "TrailTree12"},
}
const WEST_MAPLE_ALIASES := {
	"V01CanopyComposition/WestMapleFrontArt": "MapleByWestTrail",
}
const COLLAR_TREES := [
	"RoadsideToVillageWest/Scenery03","RoadsideToVillageWest/Scenery04",
	"RoadsideToVillageWest/Scenery05","RoadsideToVillageWest/Scenery07",
	"RoadsideToVillageWest/Scenery10","RoadsideToDesert/Scenery01",
	"RoadsideToDesert/Scenery03","RoadsideToDesert/Scenery05","RoadsideToDesert/Scenery06",
	"RoadsideToDesert/Scenery08","RoadsideToDesert/Scenery09","RoadsideToDesert/Scenery10",
	"RoadsideToRelay/Scenery04","RoadsideToRelay/Scenery08","RoadsideToRelay/Scenery09",
	"RoadsideToRelay/Scenery10",
]

var diagnostics_enabled := false
var diagnostics: Dictionary = {}
var _poses: Array[Dictionary] = []
var _alpha_cache: Dictionary = {}
var _owner_ids: Dictionary = {}
var _states: Dictionary = {}
var _clock := -1.0
var _last_hero := Vector2.ZERO

static func ownership(id: String) -> String:
	if id == "BankCypress" or id == "MapleByWestTrail" or id == "MapleByNorthTrail":
		return id
	if id.begins_with("TrailTree") and id.trim_prefix("TrailTree").is_valid_int():
		return id
	if id.begins_with("PilotCrownOwners/PilotCrown_"):
		var root := id.get_slice("_", 2)
		return root if root in COMPOUND else ""
	if id in WEST_MAPLE_ALIASES:
		return WEST_MAPLE_ALIASES[id]
	return id if id in COLLAR_TREES else ""

func owner_id(id: String) -> String:
	if not _owner_ids.has(id):
		_owner_ids[id] = ownership(id)
	return _owner_ids[id]

func clear() -> void:
	_states.clear()
	diagnostics.clear()
	_clock = -1.0

func prepare_hero(art: Dictionary) -> void:
	# Match FieldArt.draw exactly: same sampled atlas, frame region and anchor,
	# ignoring only transparent texels. The sparse 2x2 lattice stays in the
	# underlying fully opaque picture; core/head slightly outweigh low hems.
	var img: Image = art.texture.get_image()
	var cell := Vector2i(art.cell)
	@warning_ignore("integer_division")
	var frames := (img.get_width() / cell.x) * (img.get_height() / cell.y)
	_poses.clear()
	for frame in frames:
		@warning_ignore("integer_division")
		var origin := Vector2i(frame % art.columns, frame / art.columns) * cell
		var local := img.get_region(Rect2i(origin, cell))
		var body := local.get_used_rect()
		var points := PackedVector2Array()
		var weights := PackedFloat32Array()
		var total := 0.0
		for y in range(body.position.y, body.end.y, 2):
			for x in range(body.position.x, body.end.x, 2):
				if local.get_pixel(x, y).a < 0.5:
					continue
				var weight := 1.15 if y < body.position.y + floori(body.size.y * .71) else 0.63
				points.append(Vector2(x + 0.5, y + 0.5) - Vector2(art.anchor))
				weights.append(weight)
				total += weight
		_poses.append({"points": points, "weight": weights, "total": total,
			"rect": Rect2(Vector2(body.position) - Vector2(art.anchor), Vector2(body.size))})

func _mask(tex: Texture2D, cutoff: float = BLOCKING_ALPHA) -> BitMap:
	# Stable imported texture + effective base-alpha threshold. Never read the
	# GPU pixels or recompute bitmaps on subsequent frames.
	var key := "%s:%d" % [tex.get_instance_id(), roundi(cutoff * 1024.0)]
	if not _alpha_cache.has(key):
		var m := BitMap.new()
		var pixels := tex.get_image()
		if pixels != null and not pixels.is_empty():
			if pixels.is_compressed():
				pixels.decompress()
			m.create_from_image_alpha(pixels, cutoff)
		_alpha_cache[key] = m
	return _alpha_cache[key]

func _prepared(item: Dictionary, owner: String) -> Dictionary:
	if COMPOUND.has(owner):
		var plate: Dictionary = COMPOUND[owner]
		var tex: Texture2D = plate.texture
		return {"bounds": plate.world_rect, "inverted": Transform2D.IDENTITY,
			"paintbox": plate.world_rect, "src": Rect2(Vector2.ZERO, tex.get_size()), "mask": _mask(tex)}
	var pose: Transform2D = item.pose
	if absf(pose.determinant()) < 0.000001:
		return {}
	var tex: Texture2D = item.texture
	var tint: Color = item.tint
	return {"bounds": pose * item.rect, "inverted": pose.affine_inverse(),
		"paintbox": item.rect, "src": item.source, "mask": _mask(tex, clampf(BLOCKING_ALPHA / tint.a, 0.0, 0.9999))}

func _bounds(item: Dictionary, owner: String) -> Rect2:
	if COMPOUND.has(owner):
		return COMPOUND[owner].world_rect
	var transform: Transform2D = item.pose
	return transform * item.rect

func _solid(q: Dictionary, pos: Vector2) -> bool:
	if not q.bounds.has_point(pos):
		return false
	var inv: Transform2D = q.inverted
	var at: Vector2 = inv * pos
	var rect: Rect2 = q.paintbox
	if not rect.has_point(at):
		return false
	var source: Rect2 = q.src
	# Atlas subregions, mirror and noninteger texture scale use the same
	# coordinates as draw_texture_rect_region; no rectangle-only trigger.
	var t := Vector2i((source.position + (at - rect.position) * source.size / rect.size).floor())
	return Rect2i(Vector2i.ZERO, q.mask.get_size()).has_point(t) and q.mask.get_bitv(t)

func apply(cl: float, pose_id: int, hero: Vector2, world_origin: Vector2, pixel_to_world: Vector2, actors: Array) -> void:
	if _poses.is_empty():
		return
	if _clock >= 0.0 and (cl < _clock or _last_hero.distance_squared_to(hero) > 64.0 * 64.0):
		clear()
	var dt := clampf(cl - _clock, 0.0, MAX_STEP) if _clock >= 0.0 else 0.0
	_clock = cl
	_last_hero = hero
	var sprite: Dictionary = _poses[clampi(pose_id, 0, _poses.size()-1)]
	var shape: Rect2 = sprite.rect
	var box := Rect2(world_origin + shape.position * pixel_to_world, shape.size * pixel_to_world)
	var candidates: Dictionary = {}
	var seen_compounds: Dictionary = {}
	var ahead_of_actor := false
	var witness: Dictionary = {}
	for ri in actors.size():
		var item: Dictionary = actors[ri]
		if item.kind == "hero":
			ahead_of_actor = true
			continue
		if item.kind != "scenery" or not item.has("fogfir_tree") or item.draw_order != Layout.DrawOrder.FEET:
			continue
		var owner: String = item.fogfir_tree
		if item.tint.a <= BLOCKING_ALPHA or item.texture == null:
			continue
		if seen_compounds.has(owner):
			continue
		if COMPOUND.has(owner):
			seen_compounds[owner] = true
		# The *already-sorted rank* determines physically in front, including
		# equal Y ties; world Y is not separately reimplemented.
		var within := _bounds(item, owner).intersects(box)
		if diagnostics_enabled:
			witness[owner] = {"draw_after_hero": ahead_of_actor, "aabb": within, "ratio":0.0,
				"root_y": item.point.y, "rank": ri, "target":1.0, "actual":1.0}
		if not ahead_of_actor or not within:
			continue
		var layer := _prepared(item, owner)
		if not layer.is_empty():
			if not candidates.has(owner):
				candidates[owner] = []
			candidates[owner].append(layer)
	# Same tree multiple constituent surfaces are queried as one union; feet,
	# actors and surroundings have not moved. The companion is not a trigger.
	var scores: Dictionary = {}
	var points: PackedVector2Array = sprite.points
	var weights: PackedFloat32Array = sprite.weight
	for owner: String in candidates:
		var hit := 0.0
		var group: Array = candidates[owner]
		for i in points.size():
			var p := world_origin + points[i] * pixel_to_world
			for q: Dictionary in group:
				if _solid(q, p):
					hit += weights[i]
					break
		scores[owner] = hit / maxf(sprite.total, 0.001)
		if diagnostics_enabled:
			witness[owner].ratio = scores[owner]
		if not _states.has(owner) and scores[owner] >= ENTER_RATIO:
			_states[owner] = {"target":false,"progress":0.0}
	for owner: String in _states.keys():
		var state: Dictionary = _states[owner]
		var ratio: float = scores.get(owner, 0.0)
		state.target = ratio >= (EXIT_RATIO if state.target else ENTER_RATIO)
		var destination := 1.0 if state.target else 0.0
		state.progress = move_toward(state.progress, destination, dt / (FADE_SECONDS if state.target else RESTORE_SECONDS))
		if not state.target and state.progress == 0.0:
			_states.erase(owner)
		if diagnostics_enabled:
			if not witness.has(owner):
				witness[owner] = {"draw_after_hero":false,"aabb":false,"ratio":0.0}
			witness[owner].target = FADED_ALPHA if state.target else 1.0
			witness[owner].actual = opacity(owner)
	if diagnostics_enabled:
		diagnostics = witness

func opacity(owner: String) -> float:
	if not _states.has(owner):
		return 1.0
	var q: float = _states[owner].progress
	return lerpf(1.0,FADED_ALPHA,q * q * (3.0 - 2.0 * q))


# R02 kept passability/foot anchors in the real scene. Only this forest's render
# source is resolved here, before culling. All three clean trees remain one
# placement in exploration, still/backdrop and either crossing direction.
func render_source(item: Dictionary) -> Dictionary:
	if item.draw_order != Layout.DrawOrder.FEET:
		return item
	var owner := owner_id(item.id)
	if not COMPOUND.has(owner):
		return item
	if item.id != owner:
		# Historical PilotCrownOwners pieces are still present in World.layout.
		# Hide only their art so no collider/interaction can be lost.
		return {}
	var authored: Dictionary = COMPOUND[owner]
	var visual := item.duplicate()
	visual.texture = authored.texture
	visual.rect = authored.world_rect
	visual.bounds = authored.world_rect
	visual.pose = Transform2D.IDENTITY
	visual.source = Rect2(Vector2.ZERO, authored.texture.get_size())
	visual.tint = Color.WHITE
	return visual

func placement(item: Dictionary, drawn: Dictionary) -> Dictionary:
	if not item.has("fogfir_tree"):
		return item
	var owner: String = item.fogfir_tree
	if COMPOUND.has(owner):
		if drawn.has(owner):
			return {}
		drawn[owner] = true
		var plate: Dictionary = COMPOUND[owner]
		var texture: Texture2D = plate.texture
		var assembled := item.duplicate()
		assembled.texture = texture
		assembled.rect = plate.world_rect
		assembled.pose = Transform2D.IDENTITY
		assembled.source = Rect2(Vector2.ZERO,texture.get_size())
		# Already composited same-root visual-only sprites, one opacity. Ground
		# and cast shadows are not members and draw normally.
		assembled.tint = Color(1,1,1,opacity(owner))
		return assembled
	var alpha := opacity(owner)
	if alpha >= 1.0:
		return item
	var tinted := item.duplicate()
	var color: Color = item.tint
	color.a *= alpha
	tinted.tint = color
	return tinted

