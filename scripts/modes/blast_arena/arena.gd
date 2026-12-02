extends Node2D

const Ui = preload("res://scripts/lan/ui.gd")
const Avatars = preload("res://scripts/lan/avatars.gd")
const Rules = preload("res://scripts/modes/blast_arena/rules.gd")
const Parts = Rules.Parts
const BlastMode = preload("res://scripts/modes/blast_arena/mode.gd")
const ART = preload("res://assets/generated/lan_blast/arena.png")
const PART_ART = preload("res://assets/generated/lan_blast/parts.png")
const CLOCK_FONT = preload("res://assets/fonts/PressStart2P.ttf")
const ORIGIN := Vector2(54, 100)
const TILE := 50.0
const FLOOR := Rect2(93, 90, 342, 342)
const PILLAR := Rect2(596, 79, 344, 362)
const BOX := Rect2(1096, 77, 352, 365)
const ROBOT := Rect2(98, 588, 329, 329)
const BOMB := Rect2(648, 630, 241, 250)
const BURST := Rect2(1067, 559, 405, 381)
const COLORS := [Color("7ae3e0"), Color("ff9a64"), Color("b7dc70"), Color("e6a6f0")]
const TOUCH_PAD := Rect2(775, 469, 146, 146)
const TOUCH_BOMB := Rect2(941, 494, 115, 82)
const TOUCH_RESTART := Rect2(1067, 494, 129, 82)

@onready var _mode: BlastMode = $LanMode
var _screen_points: Array[Vector2] = []
var _direction := 0
var _input_frames := 0
var _touch_enabled := false
var _touch_index := -1
var _touch_direction := 0
var _room_button: Button
var _panel_style := Ui.box(Ui.PANEL, Ui.STROKE, 13)
var _notice_style := Ui.box(Ui.BACKGROUND, Ui.ACCENT, 12)
var _pad_style := Ui.box(Ui.BACKGROUND, Ui.STROKE, 10)
var _bomb_button_style := Ui.box(Color("493029"), Color("f6a276"), 10)
var _restart_style := Ui.box(Color("203e33"), Ui.ACCENT, 10)
var _part_texture := CanvasTexture.new()
var _inspected := Parts.Kind.NONE
var _inspect_until := 0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_part_texture.diffuse_texture = PART_ART
	_part_texture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_touch_enabled = DisplayServer.is_touchscreen_available()
	var row := HBoxContainer.new()
	row.position = Vector2(768, 631)
	row.add_theme_constant_override("separation", 12)
	row.theme = Ui.theme()
	add_child(row)
	_room_button = _button(row, "返回房间", func(): LanSession.return_to_lobby())
	_room_button.hide()
	_button(row, "离开联机", func(): LanSession.leave_room())


func _button(parent: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.custom_minimum_size.x = 152
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _physics_process(_delta: float) -> void:
	if not _mode.running or int(_mode.state.result) != Rules.RUNNING:
		return
	_input_frames += 1
	var next := _read_direction()
	if next != _direction or _input_frames >= 4:
		_direction = next
		_input_frames = 0
		_mode.move_direction(_direction)


func _read_direction() -> int:
	if _touch_index != -1:
		return _touch_direction
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)
	var up := Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)
	var down := Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)
	var stick := Vector2(float(right) - float(left), float(down) - float(up))
	var pads := Input.get_connected_joypads()
	if stick.is_zero_approx() and not pads.is_empty():
		stick = Vector2(Input.get_joy_axis(pads[0], JOY_AXIS_LEFT_X), Input.get_joy_axis(pads[0], JOY_AXIS_LEFT_Y))
	return _cardinal(stick, 0.26)


func _cardinal(vector: Vector2, deadzone: float) -> int:
	if vector.length_squared() < deadzone * deadzone:
		return 0
	if absf(vector.x) > absf(vector.y):
		return 2 if vector.x > 0.0 else 4
	return 3 if vector.y > 0.0 else 1


func _unhandled_input(event: InputEvent) -> void:
	if not _mode.running:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE: _mode.plant_bomb()
			KEY_E: _mode.use_battery()
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_A: _mode.plant_bomb()
			JOY_BUTTON_X: _mode.use_battery()
	elif event is InputEventScreenTouch or event is InputEventScreenDrag:
		_touch_enabled = true
		_handle_touch(event)


func _handle_touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.index == _touch_index and not event.pressed:
			_touch_index = -1
			_touch_direction = 0
		elif event.pressed and TOUCH_BOMB.has_point(event.position):
			_mode.plant_bomb()
		elif event.pressed and TOUCH_RESTART.has_point(event.position):
			_mode.use_battery()
		elif event.pressed and _touch_index == -1 and TOUCH_PAD.has_point(event.position):
			_touch_index = event.index
			_touch_direction = _cardinal(event.position - TOUCH_PAD.get_center(), 15.0)
		elif event.pressed:
			for kind: int in Parts.SPECS:
				if _gear_rect(kind).has_point(event.position):
					_inspected = kind
					_inspect_until = Time.get_ticks_msec() + 2500
					break
	elif event is InputEventScreenDrag and event.index == _touch_index:
		_touch_direction = _cardinal(event.position - TOUCH_PAD.get_center(), 15.0)


func _process(delta: float) -> void:
	var state := _mode.state
	if not state.is_empty():
		var first_frame := _screen_points.is_empty()
		_screen_points.resize(Rules.SEATS)
		for slot in Rules.SEATS:
			var actor: Dictionary = state.players[slot]
			var point := _cell_rect(actor.cell).get_center()
			var speed := TILE * Rules.TICKS_PER_SECOND / Rules.step_ticks(actor.speed)
			_screen_points[slot] = point if first_frame else _screen_points[slot].move_toward(point, delta * speed * 1.12)
		_room_button.visible = _mode.is_host and int(state.result) != Rules.RUNNING
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Ui.BACKGROUND)
	_text(LanSession.Modes.SPECS["blast_arena"].title, Vector2(52, 69), 38, Ui.TEXT)
	var field := Rect2(ORIGIN, Vector2(Rules.WIDTH, Rules.HEIGHT) * TILE)
	draw_rect(field.grow(6.0), Ui.STROKE)
	draw_style_box(_panel_style, Rect2(740, 94, 485, 595))
	var state := _mode.state
	if state.is_empty() or _screen_points.is_empty():
		_text("正在等待房主同步场地…", Vector2(775, 158), 21, Ui.MUTED)
		return
	_draw_grid(state)
	_draw_players(state)
	_draw_status(state)


func _cell_rect(cell: int) -> Rect2:
	return Rect2(ORIGIN + Vector2(Rules.point_of(cell)) * TILE, Vector2(TILE, TILE))


func _draw_grid(state: Dictionary) -> void:
	for cell in Rules.CELLS:
		var rect := _cell_rect(cell)
		var coord := Rules.point_of(cell)
		var shade := Color("d5dbe2") if (coord.x + coord.y) % 2 == 0 else Color.WHITE
		draw_texture_rect_region(ART, rect, FLOOR, shade)
		match state.board[cell]:
			Rules.Tile.WALL:
				draw_texture_rect_region(ART, rect.grow(-1), PILLAR)
			Rules.Tile.BOX:
				draw_texture_rect_region(ART, rect.grow(-2), BOX)
		if state.pickups[cell] != Parts.Kind.NONE:
			var bob := Vector2(0, 1.5 * sin((float(state.tick) + cell) * 0.11))
			draw_circle(rect.get_center() + Vector2(0, 12), 13, Color("101b24a6"))
			_part_icon(state.pickups[cell], Rect2(rect.position + bob, rect.size).grow(-5))
		if state.bombs[cell] > 0:
			var urgent: bool = state.bombs[cell] < 24 and state.bombs[cell] % 10 > 4
			draw_rect(rect.grow(-3), Color("ffb476") if urgent else Color("d58556"), false, 2.0)
			draw_texture_rect_region(ART, rect.grow(-7), BOMB, Color("ff997a") if urgent else Color.WHITE)
		if state.blasts[cell] > 0:
			var life := float(state.blasts[cell]) / Rules.BLAST_TICKS
			draw_rect(rect.grow(-4), Color(1.0, 0.52, 0.11, 0.12 + life * 0.32))
			draw_texture_rect_region(ART, rect.grow(-1), BURST, Color(1.0, 1.0, 1.0, 0.45 + life * 0.55))


func _draw_players(state: Dictionary) -> void:
	var local_slot := _local_slot()
	for slot in Rules.SEATS:
		var status := int(state.players[slot].stun)
		if status == Rules.ELIMINATED:
			continue
		var point := _screen_points[slot]
		var accent: Color = COLORS[slot]
		draw_circle(point + Vector2(0, 14), 16, Color("10171f"))
		draw_arc(point + Vector2(0, 14), 16, 0.0, TAU, 28, accent, 2.3 if slot == local_slot else 1.6, true)
		var tint := Color("a7b1c0") if status > 0 else Color.WHITE
		draw_texture_rect_region(ART, Rect2(point - Vector2(19, 25), Vector2(38, 38)), ROBOT, tint)
		if int(state.players[slot].guard) > 0:
			draw_arc(point - Vector2(0, 2), 22, 0.0, TAU, 28, Color("85eeff"), 2.5, true)
		var label := str(slot + 1) if status == 0 else str(ceili(float(status) / Rules.TICKS_PER_SECOND))
		_badge(point - Vector2(0, 22), label, accent if status == 0 else Color("ffd168"))


func _badge(point: Vector2, caption: String, color: Color) -> void:
	var width := Ui.body_font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
	draw_rect(Rect2(point - Vector2(width * 0.5 + 5, 9), Vector2(width + 10, 21)), Color("12202b"))
	_text(caption, point + Vector2(-width * 0.5, 7), 15, color)


func _draw_status(state: Dictionary) -> void:
	var seconds := ceili(float(state.remaining) / Rules.TICKS_PER_SECOND)
	@warning_ignore("integer_division")
	var clock := "%02d:%02d" % [seconds / 60, seconds % 60]
	draw_string(CLOCK_FONT, Vector2(1084, 140), clock, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Ui.ACCENT)
	_text("对战玩家", Vector2(772, 139), 22, Ui.TEXT)
	var local_slot := _local_slot()
	var profiles: Dictionary = {}
	for player: Dictionary in _mode.roster.values():
		profiles[int(player.slot)] = player
	for slot in Rules.SEATS:
		var y := 153 + slot * 43
		var actor: Dictionary = state.players[slot]
		var profile: Dictionary = profiles.get(slot, {})
		var label := "淘汰" if actor.stun == Rules.ELIMINATED else ("击晕" if actor.stun > 0 else "存活")
		draw_rect(Rect2(768, y, 431, 38), Color("16212c"))
		draw_rect(Rect2(768, y, 4, 38), COLORS[slot])
		if not profile.is_empty():
			draw_texture_rect(Avatars.icon(profile.avatar_id), Rect2(782, y + 4, 34, 30), false)
		_text("%d  %s%s" % [slot + 1, profile.get("name", "玩家"), "（你）" if slot == local_slot else ""], Vector2(828, y + 26), 18, Ui.TEXT, 298)
		_text(label, Vector2(1146, y + 26), 16, Ui.MUTED if actor.stun == Rules.ELIMINATED else COLORS[slot])
	var local: Dictionary = state.players[local_slot]
	_draw_gear(local)
	if _touch_enabled:
		_draw_touch(local)
	else:
		_text("WASD / 方向键移动　 空格放弹　 E 重启", Vector2(772, 485), 17, Ui.TEXT)
		_text("手柄左摇杆移动　 A 放弹　 X 重启", Vector2(772, 517), 16, Ui.MUTED)
		_text("炸开木箱，等爆风散去后拾取零件。", Vector2(772, 561), 17, Ui.TEXT)
		_text("触碰击晕的对手可将其淘汰。", Vector2(772, 590), 16, Ui.MUTED)
	_draw_round_message(state)


func _gear_rect(kind: int) -> Rect2:
	var index := kind - 1
	return Rect2(768 + (index % 3) * 146, 359 + floori(index / 3.0) * 42, 139, 36)


func _part_icon(kind: int, rect: Rect2, tint := Color.WHITE) -> void:
	var index := kind - 1
	var size := PART_ART.get_size() / Vector2(3, 2)
	var cell := Rect2(Vector2(index % 3, floori(index / 3.0)) * size, size)
	draw_texture_rect_region(_part_texture, rect, cell.grow(-size.x * 0.075), tint)


func _draw_gear(actor: Dictionary) -> void:
	_text("我的零件", Vector2(772, 348), 20, Ui.TEXT)
	var hint := ""
	for kind: int in Parts.SPECS:
		var spec: Dictionary = Parts.SPECS[kind]
		var rect := _gear_rect(kind)
		var label: String = spec.name
		var active := true
		if spec.has("stat"):
			label = "%s %d/%d" % [spec.short, actor[spec.stat], spec.max]
		else:
			active = (int(actor.gear) & int(spec.flag)) != 0
		draw_rect(rect, Color("213542") if active else Color("192730"))
		_part_icon(kind, Rect2(rect.position + Vector2(6, 2), Vector2(32, 32)), Color.WHITE if active else Color("9aabb6"))
		_text(label, rect.position + Vector2(44, 25), 16, Ui.TEXT if active else Ui.MUTED)
		if (_touch_enabled and _inspected == kind and Time.get_ticks_msec() < _inspect_until) or (not _touch_enabled and rect.has_point(get_local_mouse_position())):
			hint = "%s · %s" % [spec.name, spec.effect]
	if hint.is_empty() and actor.recent != Parts.Kind.NONE:
		hint = "拾取%s · %s" % [Parts.SPECS[actor.recent].name, Parts.SPECS[actor.recent].effect]
	if actor.stun > 0 and actor.stun < Rules.ELIMINATED and (int(actor.gear) & Parts.BATTERY_FLAG) != 0:
		hint = "消耗应急电池即可解除击晕"
	_text(hint, Vector2(875, 347), 15, Ui.ACCENT, 325)


func _draw_touch(actor: Dictionary) -> void:
	draw_style_box(_pad_style, TOUCH_PAD)
	draw_style_box(_bomb_button_style, TOUCH_BOMB)
	var can_restart: bool = actor.stun > 0 and actor.stun < Rules.ELIMINATED and (int(actor.gear) & Parts.BATTERY_FLAG) != 0
	draw_style_box(_restart_style if can_restart else _pad_style, TOUCH_RESTART)
	var center := TOUCH_PAD.get_center()
	for i in range(1, Rules.DIRECTIONS.size()):
		var pos := center + Vector2(Rules.DIRECTIONS[i]) * 44.0
		_text(["", "↑", "→", "↓", "←"][i], pos + Vector2(-10, 7), 20, Ui.ACCENT if i == _touch_direction else Ui.TEXT)
	_text("放弹", TOUCH_BOMB.get_center() + Vector2(-25, 8), 24, Ui.TEXT)
	_text("重启", TOUCH_RESTART.get_center() + Vector2(-25, 8), 24, Ui.ACCENT if can_restart else Ui.MUTED)


func _draw_round_message(state: Dictionary) -> void:
	var result: int = state.result
	if result == Rules.RUNNING and int(state.tick) >= Rules.COUNTDOWN:
		return
	var message := ""
	if result == Rules.RUNNING:
		message = str(ceili(float(Rules.COUNTDOWN - int(state.tick)) / Rules.TICKS_PER_SECOND))
	elif result == Rules.DRAW:
		message = "平局"
	else:
		message = "%d 号玩家获胜" % (result + 1)
	var card := Rect2(214, 330, 330, 88)
	draw_style_box(_notice_style, card)
	var width := Ui.title_font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 31).x
	_text(message, card.get_center() + Vector2(-width * 0.5, 12), 31, Ui.TEXT)


func _local_slot() -> int:
	return int(_mode.roster.get(_mode.local_player_id, {}).get("slot", 0))


func _text(value: String, baseline: Vector2, size_px: int, color: Color, width := -1.0) -> void:
	var font: Font = Ui.title_font if size_px >= 31 else Ui.body_font
	draw_string(font, baseline, value, HORIZONTAL_ALIGNMENT_LEFT, width, size_px, color)
