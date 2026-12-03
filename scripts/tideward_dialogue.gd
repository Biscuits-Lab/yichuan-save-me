extends Node2D
## NPC speech uses the full shaped label throughout the reveal so earlier characters stay in place.

const LETTER_TIME := 0.049
const PUNCTUATION_TIME := 0.124
const PUNCTUATION := "，。！？、；：,!?;:…"
const LINE_CLOSERS := "，。！？、；：）】》”’」』…,.!?;:)]}"
const LINE_OPENERS := "（【《“‘「『([{"
const BODY_SIZE := 27
const CONFIRM_KEYS := [KEY_E, KEY_ENTER, KEY_KP_ENTER, KEY_KP_5, KEY_SPACE]
const MENU_KEYS := [KEY_ESCAPE, KEY_KP_PERIOD, KEY_TAB, KEY_P, KEY_I, KEY_KP_0, KEY_M, KEY_F5, KEY_F8, KEY_F11]
const PAPER := Color("f1e0b9")
const INK := Color("30251a")
const SHOP_PROMPT_WIDTH := 316.0
const SHOP_CARD_SIZE := Vector2(558, 180)

var game: Node
var body := Label.new()
var speaker_name := ""
var sentence := ""
var reply := ""
var player_speaking := false
var reduced_motion := false
var instant_text := false
var active := false
var map_id := ""
var room_id := ""
var breaks := PackedInt32Array()
var display_ends := PackedInt32Array()
var prefix_widths := PackedFloat32Array()
var shown := 0
var elapsed := 0.0
var wait_for_neutral := false
var held: Dictionary = {}

func _ready() -> void:
	hide()
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body.language = "zh"
	body.visible_characters_behavior = TextServer.VC_CHARS_AFTER_SHAPING
	body.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	body.position = Vector2(18, 42)
	body.add_theme_font_override("font", game.view.font)
	body.add_theme_font_size_override("font_size", BODY_SIZE)
	body.add_theme_color_override("font_color", INK)
	body.add_theme_constant_override("line_spacing", 2)
	add_child(body)
	get_viewport().size_changed.connect(reflow)

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		held.clear()

func begin(who: String, line: String, response: String, reveal_immediately := false) -> void:
	map_id = game.location
	room_id = game.room_id
	reply = response
	player_speaking = false
	active = true
	open_line(who, line, reveal_immediately)
	visible = presenting()

func open_line(who: String, line: String, reveal_immediately := false) -> void:
	speaker_name = who
	sentence = line
	breaks = TextServerManager.get_primary_interface().string_get_character_breaks(line, "zh")
	shown = breaks.size() if instant_text or reveal_immediately else 0
	elapsed = 0.0
	reflow()

func wrap_sentence(width: float) -> void:
	var rows := PackedStringArray()
	var font: Font = game.view.font
	var first := 0
	var inserted := 0
	display_ends.clear()
	while first < breaks.size():
		var start := 0 if first == 0 else breaks[first - 1]
		var stop := first
		while stop < breaks.size():
			var end := breaks[stop]
			if sentence[end - 1] == "\n":
				stop += 1
				break
			var fragment := sentence.substr(start, end - start)
			if stop > first and font.get_string_size(fragment, HORIZONTAL_ALIGNMENT_LEFT, -1, BODY_SIZE).x > width:
				break
			stop += 1
		var hard_break := sentence[breaks[stop - 1] - 1] == "\n"
		if stop < breaks.size() and not hard_break:
			# Keep a closing mark with the preceding glyph, and an opener with the following one.
			while stop > first + 1 and (LINE_CLOSERS.contains(sentence[breaks[stop - 1]]) or LINE_OPENERS.contains(sentence[breaks[stop - 1] - 1])):
				stop -= 1
		rows.append(sentence.substr(start, breaks[stop - 1] - start))
		for i in range(first, stop):
			display_ends.append(breaks[i] + inserted)
		if stop < breaks.size() and not hard_break:
			rows.append("\n")
			inserted += 1
		first = stop
	body.text = "".join(rows)

func reflow() -> void:
	if not is_inside_tree() or not active:
		return
	var viewport_size := get_viewport_rect().size
	position = (viewport_size * Vector2(0.0334, 0.589)).round()
	body.visible_characters = -1
	var width := minf(594.0, viewport_size.x * 0.52 - 54.0)
	if game.state == game.State.SHOP_SERVICES:
		width = SHOP_PROMPT_WIDTH - 36.0
		position = Vector2((viewport_size.x - SHOP_CARD_SIZE.x) / 2.0, viewport_size.y - SHOP_CARD_SIZE.y - 24.0).round()
	wrap_sentence(width)
	body.size = Vector2(width, 0)
	body.size.y = body.get_minimum_size().y
	# Reserve the reward row up front so assigning quest loot never moves a partly read line.
	position.y = minf(position.y, viewport_size.y - body.size.y - 104.0)
	prefix_widths.clear()
	var first := 0
	var right := 0.0
	for last in display_ends:
		for index in range(first, last):
			right = maxf(right, body.get_character_bounds(index).end.x)
		prefix_widths.append(right)
		first = last
	display_prefix()

func display_prefix() -> void:
	body.visible_characters = display_ends[shown - 1] if shown > 0 else 0
	queue_redraw()
	if game.state == game.State.SHOP_SERVICES:
		game.view.queue_redraw()

func presenting() -> bool:
	if game.state == game.State.SHOP_SERVICES and not game.view.shop_counter.focus_ready():
		return false
	return active and game.location == map_id and game.room_id == room_id and game.state in [
		game.State.EXPLORE, game.State.DIALOGUE, game.State.SURFACE_CLEAR, game.State.SHOP_SERVICES]

func shop_choices_ready() -> bool:
	return game.state == game.State.SHOP_SERVICES and presenting() and shown == breaks.size()

func tick(delta: float) -> void:
	if not active:
		return
	if map_id != game.location or room_id != game.room_id:
		clear()
		return
	var was_visible := visible
	visible = presenting()
	if not visible or shown == breaks.size():
		return
	if not was_visible and game.state == game.State.SHOP_SERVICES:
		# Only the part of this frame after the camera settled belongs to the dialogue.
		delta = minf(delta, maxf(0.0, game.view.shop_counter.question_age()))
	elapsed += delta
	var previous := shown
	while shown < breaks.size():
		var after_punctuation := shown > 0 and PUNCTUATION.contains(sentence[breaks[shown - 1] - 1])
		var interval := PUNCTUATION_TIME if after_punctuation else LETTER_TIME
		if elapsed < interval:
			break
		elapsed -= interval
		shown += 1
	if shown != previous:
		display_prefix()

func blocks_walk() -> bool:
	if wait_for_neutral and game.move_input().is_zero_approx():
		wait_for_neutral = false
	return presenting() or wait_for_neutral

func clear() -> void:
	active = false
	hide()
	reply = ""

func advance() -> void:
	if shown < breaks.size():
		shown = breaks.size()
		display_prefix()
	elif not reply.is_empty():
		var response := reply
		reply = ""
		player_speaking = true
		open_line("外测员", response)
	else:
		finish()

func finish() -> void:
	wait_for_neutral = not game.move_input().is_zero_approx()
	clear()
	if game.state in [game.State.DIALOGUE, game.State.SHOP_SERVICES]:
		game.close_menu()
	if game.state != game.State.SURFACE_CLEAR:
		game.tell("")

func button_id(event: InputEvent) -> String:
	if event is InputEventKey and (event.keycode in CONFIRM_KEYS or event.keycode == KEY_BACKSPACE):
		return "key/%d" % event.keycode
	if event is InputEventJoypadButton and event.button_index == JOY_BUTTON_A:
		return "pad/%d" % event.device
	if event is InputEventMouseButton and event.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		return "mouse/%d" % event.button_index
	return ""

func remember_opening_press(event: InputEvent) -> void:
	var id := button_id(event)
	if not id.is_empty() and event.is_pressed():
		held[id] = true

func take_input(event: InputEvent) -> bool:
	var id := button_id(event)
	if not id.is_empty():
		if not event.is_pressed():
			held.erase(id)
			return false
		if held.has(id):
			return true
	var at_counter: bool = game.state in [game.State.COOP, game.State.SHOP_SERVICES, game.State.SHOP, game.State.DRAW, game.State.FARM_TRADE, game.State.TRADE_CONFIRM]
	if event is InputEventKey and event.keycode in [KEY_F6, KEY_F7] and (presenting() or game.state in [game.State.EXPLORE, game.State.PAUSE] or (at_counter and event.keycode == KEY_F6)):
		if event.pressed and not event.echo:
			if event.keycode == KEY_F6:
				reduced_motion = not reduced_motion
			else:
				instant_text = not instant_text
				if active and instant_text:
					shown = breaks.size()
					display_prefix()
			queue_redraw()
		return true
	if not presenting():
		return false
	if event is InputEventJoypadButton and (not game.pad.active or game.pad.device != event.device):
		return false
	var dismiss: bool = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT) or (event is InputEventKey and event.keycode == KEY_BACKSPACE)
	if shop_choices_ready() and not dismiss:
		return false
	if not id.is_empty():
		if event is InputEventKey and event.echo:
			return true
		held[id] = true
		if event is InputEventMouseButton and not card_rect().has_point(get_global_transform_with_canvas().affine_inverse() * event.position):
			return true
		if dismiss:
			finish()
		else:
			advance()
		return true
	if event is InputEventKey:
		return not event.keycode in MENU_KEYS
	if event is InputEventJoypadButton:
		return not event.button_index in [JOY_BUTTON_B, JOY_BUTTON_X, JOY_BUTTON_Y, JOY_BUTTON_START, JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER]
	return event is InputEventJoypadMotion

func card_rect() -> Rect2:
	if game.state == game.State.SHOP_SERVICES:
		var size := SHOP_CARD_SIZE if shop_choices_ready() else Vector2(SHOP_PROMPT_WIDTH, 69.0 + body.size.y)
		return Rect2(Vector2.ZERO, size)
	var count := breaks.size() if reduced_motion or instant_text else shown
	var right := prefix_widths[count - 1] if count > 0 else 0.0
	var width := maxf(272.0, game.view.bold.get_string_size(speaker_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x + 44.0)
	var reward: String = game.note_reward
	if not reward.is_empty():
		width = maxf(width, game.view.font.get_string_size(reward, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 36.0)
	width = minf(body.size.x + 52.0, maxf(width, right + 52.0))
	return Rect2(Vector2.ZERO, Vector2(ceilf(width), 69.0 + body.size.y + (23.0 if not reward.is_empty() else 0.0)))

func draw_shop_question() -> void:
	if not presenting():
		return
	var view: Node2D = game.view
	var rect := card_rect()
	rect.position = position - view.position
	draw_card(view, rect)
	if not shop_choices_ready():
		view.write("%s 补全" % game.pad.key("A", "E"), rect.position + Vector2(16, rect.size.y - 25), 14, Color("61492b"))
		return
	var divider := rect.position + Vector2(SHOP_PROMPT_WIDTH, 50)
	view.draw_line(divider, Vector2(divider.x, rect.end.y - 12), Color("b99458"))
	var choice := Rect2(divider + Vector2(14, 0), Vector2(rect.size.x - SHOP_PROMPT_WIDTH - 28, 36))
	view.button(choice, "伙伴募集", "open_draw", 0, false, game.pad.key("", "G"))
	choice.position.y += 42
	view.button(choice, "交易", "open_shop_trade", 0, false, game.pad.key("", "T"))
	choice.position.y += 42
	view.close_button(choice, "离开")

func draw_card(surface: CanvasItem, rect: Rect2) -> void:
	var origin := rect.position
	surface.draw_rect(Rect2(origin + Vector2(4, 5), rect.size).grow(3), Color("211913ba"))
	surface.draw_rect(rect.grow(3), Color("b99458"))
	surface.draw_rect(rect.grow(1), Color("291d13"))
	surface.draw_rect(rect, PAPER)
	surface.draw_rect(Rect2(origin, Vector2(rect.size.x, 38)), Color("233e36") if player_speaking else Color("48321e"))
	surface.draw_rect(Rect2(origin + Vector2(11, 11), Vector2(8, 8)), Color("efc573"))
	surface.draw_string(game.view.bold, origin + Vector2(29, 28), speaker_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color("ffebc9"))

func _draw() -> void:
	if not presenting() or game.state == game.State.SHOP_SERVICES:
		return
	var rect := card_rect()
	draw_card(self, rect)
	if not game.note_reward.is_empty():
		draw_string(game.view.font, Vector2(18, rect.end.y - 28), game.note_reward, HORIZONTAL_ALIGNMENT_LEFT, rect.size.x - 36, 16, Color("714719"))
	var has_next: bool = not reply.is_empty() or game.state == game.State.SURFACE_CLEAR
	var action := "补全" if shown < breaks.size() else ("继续" if has_next else "结束")
	var hint := "%s %s · F6 减动 · F7 即时" % [game.pad.key("A", "E"), action]
	draw_string(game.view.font, Vector2(16, rect.end.y - 6), hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color("61492b"))
