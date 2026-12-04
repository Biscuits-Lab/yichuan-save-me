extends RefCounted

const BALL = preload("res://assets/generated/tideward/capture-ball.png")
const THROWER = preload("res://assets/generated/tideward/capture-thrower.png")
const CLOSED := Rect2(0, 0, 48, 48)
const LID := Rect2(48, 0, 48, 48)
const BASE := Rect2(96, 0, 48, 48)
const THROW_CELL := Vector2(96, 80)
const THROW_FEET := Vector2(48, 75)
const THROW_SCALE := 1.90
# Offsets from the planted feet to the ball in the windup and outstretched paw.
const COCKED_PAW := Vector2(-15, -44)
const RELEASE_PAW := Vector2(33, -40)
const RELEASE := 0.33
const HIT := 0.89
const PULL := 0.98
const SHUT := 1.36
const LAND := 1.64
const BOUNCE_END := 1.82
const ROCK_ONE := 1.90
const ROCK_TWO := 2.27
const ROCK_TIME := 0.25
const DECIDE := 2.65
const ESCAPE_TIME := 0.72
const SEAL_TIME := 1.04
const RADIUS := 23.0
const HONEY := Color("ffcf74")
const CREAM := Color("fff3c4")
const AQUA := Color("8bf3df")
const INK := Color("553b38")
const CUES := {
	RELEASE: "capture_throw", HIT: "capture_pull", SHUT: "capture_shut",
	LAND: "capture_land", ROCK_ONE: "capture_rock", ROCK_TWO: "capture_rock",
}

enum Result { PENDING, CAUGHT, ESCAPED }
var result := Result.PENDING
var age := 0.0
var reduced_motion: bool

func _init(reduced: bool) -> void:
	reduced_motion = reduced

func suspense_duration() -> float:
	return 0.96 if reduced_motion else DECIDE

func advance(seconds: float, audio: Node) -> void:
	var previous := age
	age += seconds * (DECIDE / suspense_duration() if result == Result.PENDING else 1.0)
	if result != Result.PENDING:
		return
	# After a dropped frame play only the most recent cue crossed by the animation.
	var cue := ""
	for beat: float in CUES:
		if previous < beat and beat <= age and (not reduced_motion or beat in [RELEASE, SHUT]):
			cue = CUES[beat]
	if not cue.is_empty():
		audio.sfx(cue)

func reveal(caught: bool) -> void:
	result = Result.CAUGHT if caught else Result.ESCAPED
	age = 0.0

func shade() -> float:
	if reduced_motion:
		return 0.0
	if result == Result.ESCAPED:
		return 0.22 * (1.0 - smoothstep(0.0, ESCAPE_TIME, age))
	return 0.22 if result == Result.CAUGHT else 0.22 * smoothstep(0.0, HIT, age)

static func flight(start: Vector2, end: Vector2, progress: float) -> Vector2:
	var height := clampf(absf(end.x - start.x) * 0.19, 74.0, 142.0)
	return start.lerp(end, progress) + Vector2.UP * (4.0 * height * progress * (1.0 - progress))

func thrower_foot(ui: Node2D, ally_foot: Vector2) -> Vector2:
	var step_in := smoothstep(0.0, RELEASE - 0.11, age) * (1.0 - smoothstep(HIT + 0.03, SHUT + 0.08, age))
	var planted := maxf(ui.scene_bounds.position.x + 65.0, ally_foot.x - 160.0)
	return Vector2(lerpf(ui.scene_bounds.position.x - 68.0, planted, step_in),
		ally_foot.y - 3.0 - 6.0 * sin(PI * step_in))

func draw_thrower(ui: Node2D, ally_foot: Vector2) -> void:
	if reduced_motion or result != Result.PENDING or age >= SHUT + 0.08:
		return
	var foot := thrower_foot(ui, ally_foot)
	var frame := 0 if age < RELEASE - 0.045 else (1 if age < RELEASE + 0.15 else 2)
	ui.contact(foot, 81.0, 1.0)
	ui.draw_texture_rect_region(THROWER, Rect2(foot.round() - THROW_FEET * THROW_SCALE, THROW_CELL * THROW_SCALE),
		Rect2(Vector2.RIGHT * frame * THROW_CELL.x, THROW_CELL))

func draw(ui: Node2D, member: Dictionary, ally_foot: Vector2, foot: Vector2, scale_factor: float) -> void:
	var mouth := foot + Vector2(-21, -29) * scale_factor
	var floor_point := Vector2(mouth.x + 17.0, foot.y)
	var rest := floor_point + Vector2.UP * RADIUS
	if result == Result.CAUGHT:
		ui.contact(floor_point, 51.0, 1.0)
		var snap := sin(PI * clampf(age / 0.14, 0.0, 1.0)) * 0.13 if not reduced_motion else 0.0
		draw_shell(ui, rest, 0.0, 0.0, 1.0, snap)
		draw_seal(ui, rest)
	elif result == Result.ESCAPED:
		draw_escape(ui, member, foot, scale_factor, rest)
	elif age < HIT:
		ui.draw_battler(member, foot, 1, scale_factor)
		var progress := clampf((age - RELEASE) / (HIT - RELEASE), 0.0, 1.0)
		if reduced_motion:
			draw_shell(ui, mouth, 0.0, 0.0, smoothstep(0.0, HIT, age))
		elif age < RELEASE:
			var swing := smoothstep(RELEASE - 0.10, RELEASE, age)
			var grip := COCKED_PAW.lerp(RELEASE_PAW, swing) + Vector2.UP * 14.0 * sin(PI * swing)
			draw_shell(ui, thrower_foot(ui, ally_foot) + grip * THROW_SCALE, lerpf(-0.75, -0.45, swing))
		else:
			var hand := thrower_foot(ui, ally_foot) + RELEASE_PAW * THROW_SCALE
			var ball := flight(hand, mouth, progress)
			var under := ally_foot.lerp(floor_point, progress)
			ui.contact(Vector2(ball.x, under.y), lerpf(38.0, 22.0, sin(PI * progress)), 1.0, 0.32)
			draw_trail(ui, hand, mouth, progress)
			draw_shell(ui, ball, -0.45 * (1.0 - progress) + TAU * progress)
	elif age < SHUT:
		var pull := smoothstep(PULL, SHUT, age)
		var recoil := sin(PI * smoothstep(HIT, PULL, age))
		var captured_foot := foot if reduced_motion else foot.lerp(mouth, pull) + Vector2(13, -8) * recoil
		draw_pet(ui, member, captured_foot, scale_factor * (1.0 if reduced_motion else 1.0 - pull),
			1.0 - pull if reduced_motion else 1.0, 0.0 if reduced_motion else 0.42 * pull)
		var gap := smoothstep(HIT, PULL, age) * (1.0 - smoothstep(SHUT - 0.08, SHUT, age))
		if not reduced_motion:
			draw_intake(ui, mouth, foot + Vector2.UP * 28.0 * scale_factor, pull)
		draw_shell(ui, mouth, 0.0, gap)
	else:
		var ball := rest
		var tilt := 0.0
		var squash := 0.0
		if not reduced_motion:
			if age < LAND:
				var fall := clampf((age - SHUT) / (LAND - SHUT), 0.0, 1.0)
				ball = mouth.lerp(rest, fall * fall)
			elif age < BOUNCE_END:
				var bounce := (age - LAND) / (BOUNCE_END - LAND)
				ball.y -= 12.0 * sin(PI * bounce)
				squash = 0.16 * (1.0 - smoothstep(0.0, 0.30, bounce))
			else:
				var beat := ROCK_TWO if age >= ROCK_TWO else ROCK_ONE
				var rock := clampf((age - beat) / ROCK_TIME, 0.0, 1.0)
				tilt = sin(TAU * rock) * (1.0 - rock) * (0.64 if beat == ROCK_ONE else -0.64)
				ball = floor_point + (Vector2.UP * RADIUS).rotated(tilt)
		ui.contact(floor_point, 51.0, 1.0)
		draw_shell(ui, ball, tilt, 0.0, 1.0, squash)

static func draw_pet(ui: Node2D, member: Dictionary, foot: Vector2, size: float, opacity: float, tilt: float) -> void:
	if size < 0.06 or opacity < 0.02:
		return
	var atlas: Texture2D = ui.creature_atlas(member.id, member.get("awakened", false))
	ui.sprite(atlas, int(ui.game.clock * 3.0) % 2, foot, size, false, Color(1, 1, 1, opacity), tilt)

static func draw_shell(ui: Node2D, at: Vector2, tilt := 0.0, gap := 0.0, opacity := 1.0, squash := 0.0) -> void:
	var size := Vector2.ONE * RADIUS * 2.0
	var tint := Color(1, 1, 1, opacity)
	ui.draw_set_transform(at.round() + Vector2.DOWN * RADIUS * squash, tilt, Vector2(1.0 + squash, 1.0 - squash))
	var rect := Rect2(-size / 2.0, size)
	if gap <= 0.01:
		ui.draw_texture_rect_region(BALL, rect, CLOSED, tint)
	else:
		var lift := gap * 11.0
		ui.draw_rect(Rect2(-RADIUS + 2.0, -lift + 1.0, size.x - 4.0, lift * 1.45 + 4.0), Color(INK, opacity))
		ui.draw_rect(Rect2(-RADIUS + 5.0, 1.0, size.x - 10.0, 3.0), Color(AQUA, opacity))
		ui.draw_texture_rect_region(BALL, Rect2(rect.position + Vector2.DOWN * lift * 0.45, size), BASE, tint)
		ui.draw_texture_rect_region(BALL, Rect2(rect.position + Vector2.UP * lift, size), LID, tint)
	ui.draw_set_transform(Vector2.ZERO)

static func draw_trail(ui: Node2D, hand: Vector2, mouth: Vector2, progress: float) -> void:
	var last := flight(hand, mouth, maxf(0.0, progress - 0.14))
	for i in range(1, 8):
		var part := i / 7.0
		var next := flight(hand, mouth, maxf(0.0, progress - 0.14 * (1.0 - part)))
		if next.distance_squared_to(last) > 0.5:
			ui.draw_line(last, next, Color(INK, 0.48 * part), 2.0 + 7.0 * part, true)
			ui.draw_line(last, next, Color(HONEY, 0.86 * part), 1.0 + 4.0 * part, true)
		last = next

static func glint(ui: Node2D, at: Vector2, radius: float, color: Color) -> void:
	if radius < 1.0:
		return
	var center := at.round()
	var shape := PackedVector2Array()
	for point: Vector2 in [Vector2(0, -1), Vector2(.20, -.23), Vector2(.76, 0), Vector2(.20, .23),
			Vector2(0, 1), Vector2(-.20, .23), Vector2(-.76, 0), Vector2(-.20, -.23)]:
		shape.append(center + point * radius)
	ui.draw_colored_polygon(shape, color)

func draw_intake(ui: Node2D, mouth: Vector2, body: Vector2, pull: float) -> void:
	var impact := clampf((age - HIT) / 0.23, 0.0, 1.0)
	if impact < 1.0:
		var radius := lerpf(15.0, 58.0, 1.0 - (1.0 - impact) ** 2)
		ui.draw_arc(mouth, radius, 0.0, TAU, 40, Color(CREAM, 0.88 * (1.0 - impact)), 3.0, true)
		for i in 6:
			var ray := Vector2.from_angle(TAU * i / 6.0 + 0.25)
			ui.draw_line(mouth + ray * (radius + 3.0), mouth + ray * (radius + 13.0), Color(HONEY, 1.0 - impact), 3.0)
	if age >= PULL:
		var center := body.lerp(mouth, pull)
		var energy := sin(PI * pull)
		for strand in 2:
			var ribbon := PackedVector2Array()
			for j in 12:
				var u := j / 11.0
				var wave := sin(u * TAU + pull * 4.0 + strand * PI) * sin(PI * u)
				ribbon.append(mouth.lerp(center, u) + Vector2.UP * wave * (1.0 - pull) * 29.0)
			ui.draw_polyline(ribbon, Color(AQUA if strand == 0 else CREAM, 0.90 * energy), 2.5, true)
		for i in 7:
			var angle := TAU * i / 7.0 + pull * 3.8
			var orbit := Vector2(cos(angle) * 63.0, sin(angle) * 36.0) * (1.0 - pull)
			glint(ui, center + orbit, sin(PI * pull) * (4.0 + i % 3), AQUA if i % 2 else CREAM)

func draw_seal(ui: Node2D, ball: Vector2) -> void:
	var latch := ball + Vector2(0, 2)
	ui.draw_rect(Rect2(latch - Vector2(3, 2), Vector2(6, 5)), AQUA)
	ui.draw_rect(Rect2(latch - Vector2(1, 1), Vector2(2, 2)), CREAM)
	if reduced_motion:
		return
	var pulse := clampf(age / 0.55, 0.0, 1.0)
	var spread := 1.0 - (1.0 - pulse) ** 2
	for direction: Vector2 in [Vector2(-0.90, -0.42), Vector2(-0.34, -1), Vector2(0.44, -0.91), Vector2(0.95, -0.24)]:
		var pos := ball + direction * lerpf(16.0, 69.0, spread) + Vector2.DOWN * 12.0 * pulse * pulse
		glint(ui, pos, 10.0 * sin(PI * pulse), HONEY if direction.x < 0.0 else AQUA)
	glint(ui, latch, 8.0 * (1.0 - pulse), CREAM)

func draw_escape(ui: Node2D, member: Dictionary, foot: Vector2, scale_factor: float, rest: Vector2) -> void:
	var emerge := clampf((age - 0.045) / 0.43, 0.0, 1.0)
	var grow := 1.0 - (1.0 - emerge) ** 2
	var ball := rest
	var pet_foot := foot
	var tilt := 0.0
	if not reduced_motion:
		pet_foot = rest.lerp(foot, grow) + Vector2.UP * 69.0 * sin(PI * emerge)
		ball += Vector2(-73.0 * grow, -30.0 * sin(PI * emerge))
		tilt = -1.3 * grow
	draw_pet(ui, member, pet_foot, scale_factor * (1.0 if reduced_motion else grow), grow, 0.0)
	var opacity := 1.0 - smoothstep(0.16, 0.49, age)
	if opacity > 0.0:
		ui.contact(Vector2(ball.x, foot.y), 47.0, 1.0, opacity * 0.50)
		draw_shell(ui, ball, tilt, smoothstep(0.0, 0.09, age), opacity)
		if not reduced_motion:
			glint(ui, rest, 17.0 * sin(PI * clampf(age / 0.18, 0.0, 1.0)), CREAM)
