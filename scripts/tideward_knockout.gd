extends RefCounted

const BASE = preload("res://assets/generated/tideward/knockout/base.png")
const AWAKENED = preload("res://assets/generated/tideward/knockout/awakened.png")
const INDEX = preload("res://assets/generated/tideward/knockout/catalog.json")
const Evolution = preload("res://scripts/tideward_evolution.gd")
const CELL := Vector2(112, 88)
const FRAMES := 7
const SLOTS_PER_ROW := 3
const COLUMNS := FRAMES * SLOTS_PER_ROW
# Impact, recoil, buckle, fall, contact, rebound and rest, as fractions of the clip.
const POSE_TIMES := [0.0, 0.08, 0.20, 0.36, 0.54, 0.66, 0.80]

static func duration(id: String) -> float:
	match id:
		"ember", "party_kakapo", "overheat_kiln", "niulai", "rest_capybara", "snow_king":
			return 0.88
		"naidou", "naidan", "milk_mouse", "yellow_chick", "heixiu", "qq_yellow_face":
			return 0.70
	return 0.78

static func pose_at(id: String, age: float, reduced_motion: bool) -> int:
	var progress := age / duration(id)
	if reduced_motion:
		return 0 if progress < POSE_TIMES[2] else FRAMES - 1
	for i in range(FRAMES - 1, 0, -1):
		if progress >= POSE_TIMES[i]:
			return i
	return 0

static func draw(view: Node2D, member: Dictionary, pose: int, foot: Vector2, side: int, scale_factor: float) -> void:
	if not INDEX.data.has(member.id):
		# New roster entries can arrive before their dedicated fall atlas.
		var tilt := float(pose) / (FRAMES - 1)
		var facing := 1.0 if side == 0 else -1.0
		var texture: Texture2D = view.creature_atlas(member.id, member.get("awakened", false))
		var pivot := foot - Vector2(24.0 * facing, 9.0) * tilt * scale_factor
		view.sprite(texture, 0, pivot, scale_factor, side == 0, Color.WHITE, 1.22 * facing * tilt)
		return
	var has_evolved_art: bool = member.get("awakened", false) and not Evolution.uses_base_art(member.id)
	var atlas: Texture2D = AWAKENED if has_evolved_art else BASE
	var frame := int(INDEX.data[member.id]) * FRAMES + pose
	view.sprite(atlas, frame, foot, scale_factor, side == 0, Color.WHITE, 0.0, CELL, COLUMNS)
