extends Node2D

const RADIUS := 75.0
const TRAVEL := 54.0
const ACTION_RADIUS := 57.0
const DEAD_ZONE := 0.18
const FILL := Color("2a231ec4")
const TRIM := Color("f6e0b9d6")

var game: Node
var direction := Vector2.ZERO
var stick_origin := Vector2.ZERO
var finger := -1
var drag_enabled := false

func _ready() -> void:
	hide()
	get_viewport().size_changed.connect(reset_drag)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		reset_drag()

func _process(_delta: float) -> void:
	var exploring := can_walk()
	if visible != exploring:
		visible = exploring
		if not exploring:
			clear_drag()

func can_walk() -> bool:
	return game.state == game.State.EXPLORE and not game.dialogue.presenting()

func action_center() -> Vector2:
	return get_viewport_rect().end - Vector2(185.0, 166.0)

func reset_drag() -> void:
	finger = -1
	clear_drag()

func clear_drag() -> void:
	direction = Vector2.ZERO
	drag_enabled = false
	queue_redraw()

func update_direction(point: Vector2) -> void:
	var offset := ((point - stick_origin) / TRAVEL).limit_length()
	var strength := remap(offset.length(), DEAD_ZONE, 1.0, 0.0, 1.0)
	direction = offset.normalized() * maxf(strength, 0.0)
	queue_redraw()

func take_input(event: InputEvent) -> bool:
	if event is InputEventScreenDrag and event.index == finger:
		if drag_enabled and can_walk():
			update_direction(event.position)
		return true
	if not event is InputEventScreenTouch:
		return false
	if event.index == finger:
		if not event.pressed or event.canceled:
			reset_drag()
		return true
	if not event.pressed or event.canceled or not can_walk():
		return false
	if event.position.distance_to(action_center()) <= ACTION_RADIUS:
		game.interact()
		return true
	if finger < 0 and game.view.button_at(game.view.get_global_transform_with_canvas().affine_inverse() * event.position).is_empty():
		finger = event.index
		stick_origin = event.position
		drag_enabled = true
		update_direction(event.position)
		return true
	return false

func _draw() -> void:
	if drag_enabled:
		draw_circle(stick_origin, RADIUS, FILL, true, -1.0, true)
		draw_arc(stick_origin, RADIUS - 1.0, 0.0, TAU, 40, TRIM, 2.0, true)
		for axis in [Vector2.UP, Vector2.DOWN, Vector2.LEFT, Vector2.RIGHT]:
			draw_line(stick_origin + axis * 56.0, stick_origin + axis * 64.0, TRIM, 2.0, true)
		draw_circle(stick_origin + direction * TRAVEL, 26.0, TRIM, true, -1.0, true)
	var action := action_center()
	draw_circle(action, ACTION_RADIUS, FILL, true, -1.0, true)
	draw_arc(action, ACTION_RADIUS - 1.0, 0.0, TAU, 32, TRIM, 2.0, true)
	var font: Font = game.view.bold
	var width := font.get_string_size("交互", HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
	draw_string(font, action + Vector2(-width * 0.5, 8.0), "交互", HORIZONTAL_ALIGNMENT_LEFT, -1, 25, TRIM)
