extends RefCounted

const Data = preload("res://scripts/tideward_data.gd")
const Layout = preload("res://scripts/tideward_map_layout.gd")

const STOP_TIME := 3.7
const HEARING_DISTANCE := 148.0
const BUBBLE_TIME := 2.5
const BUBBLE_INTERVAL := 7.5
const STEP_FRAMES := [3, 4, 5, 4]
var site: Dictionary
var route: Array
var speed: float
var delay: float
var row: int
var home: Vector2
var foot: Vector2:
	get: return site.pos
var stop := 0
var walking := false
var facing_left := false
var engaged := false
var elapsed := 0.0
var distance := 0.0
var line := ""
var line_left := 0.0
var cooldown := 0.0
var spoke_here := false

func _init(point: Dictionary, stops: Array, pace: float, first_delay := 0.0, atlas_row := 0) -> void:
	site = point.duplicate()
	home = point.pos
	route = stops
	speed = pace
	delay = first_delay
	row = atlas_row
	reset()

func reset(player: Vector2 = Vector2.INF) -> void:
	stop = 1 if home.distance_to(player) < Layout.ACTOR_RADIUS else 0
	site.pos = home + Vector2(route[stop])
	walking = false
	facing_left = false
	engaged = false
	elapsed = -delay
	distance = 0.0
	line = ""
	line_left = 0.0
	cooldown = 0.0
	spoke_here = false

func tick(delta: float, player: Vector2, layout: Layout) -> void:
	cooldown = maxf(0.0, cooldown - delta)
	line_left = maxf(0.0, line_left - delta)
	if line_left == 0.0:
		line = ""
	engaged = foot.distance_to(player) <= Data.INTERACT_DISTANCE
	if engaged:
		line = ""
		line_left = 0.0
		return
	if walking:
		var target := home + Vector2(route[stop])
		var next := foot.move_toward(target, speed * delta)
		if not layout.segment_clear(foot, next):
			return
		distance += foot.distance_to(next)
		site.pos = next
		if next.is_equal_approx(target):
			walking = false
			elapsed = 0.0
			spoke_here = false
		return
	elapsed += delta
	if elapsed >= STOP_TIME:
		stop = (stop + 1) % route.size()
		walking = true
		facing_left = home.x + route[stop].x < foot.x
		distance = 0.0

func can_speak(player: Vector2) -> bool:
	return (not walking and not engaged and not spoke_here and cooldown == 0.0
		and elapsed >= 0.55 and elapsed <= STOP_TIME - BUBBLE_TIME and foot.distance_to(player) <= HEARING_DISTANCE)

func say(lines: Array) -> void:
	line = lines[stop]
	line_left = BUBBLE_TIME
	cooldown = BUBBLE_INTERVAL
	spoke_here = true

# Negative selects the already approved neutral / breathing pair.
func action_frame() -> int:
	if engaged:
		return -1
	if walking:
		return STEP_FRAMES[floori(distance / 5.0) % STEP_FRAMES.size()]
	if elapsed < 0.38 or elapsed >= 3.15:
		return -1
	if elapsed < 1.22:
		return 0
	return 1 if elapsed < 2.38 else 2

func allows_passage(from: Vector2, to: Vector2) -> bool:
	var radius_sq := Layout.ACTOR_RADIUS * Layout.ACTOR_RADIUS
	var start_distance := from.distance_squared_to(foot)
	if start_distance < radius_sq:
		# A follower caught by the patrol can always step away.
		return to.distance_squared_to(foot) >= start_distance
	var closest := Geometry2D.get_closest_point_to_segment(foot, from, to) if from != to else from
	return closest.distance_squared_to(foot) >= radius_sq
