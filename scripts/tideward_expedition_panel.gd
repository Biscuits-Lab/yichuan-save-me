extends CanvasLayer

const FONT := preload("res://assets/fonts/NotoSansSC.ttf")
var game
var shade := ColorRect.new()
var paper := PanelContainer.new()
var stack := VBoxContainer.new()
var open_book := Button.new()
var options: Array[Button] = []
var clock_label: Label
var started := -1
var closed: Callable

func _ready() -> void:
	layer = 12
	add_child(open_book)
	open_book.text = "勘路手册  J"
	style_button(open_book)
	open_book.add_theme_font_override("font", FONT)
	open_book.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	open_book.offset_left = -127
	open_book.offset_right = -10
	open_book.offset_top = -17
	open_book.offset_bottom = 18
	open_book.pressed.connect(func(): game.expedition.journal())
	open_book.focus_mode = Control.FOCUS_NONE
	open_book.hide()
	add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color("141d24bc")
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	shade.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.add_child(paper)
	var theme_box := StyleBoxFlat.new()
	theme_box.bg_color = Color("f2e7c9")
	theme_box.border_color = Color("775e3d")
	theme_box.set_border_width_all(3)
	theme_box.set_corner_radius_all(8)
	for side in [SIDE_LEFT, SIDE_RIGHT]: theme_box.set_content_margin(side, 24)
	for side in [SIDE_TOP, SIDE_BOTTOM]: theme_box.set_content_margin(side, 16)
	paper.add_theme_stylebox_override("panel", theme_box)
	paper.add_child(stack)
	stack.add_theme_constant_override("separation", 8)
	shade.hide()

func _process(_delta: float) -> void:
	if game == null: return
	open_book.visible = game.state == game.State.EXPLORE and not game.dialogue.presenting()
	if shade.visible and started >= 0 and is_instance_valid(clock_label):
		var seconds := (Time.get_ticks_msec() - started) / 1000.0
		clock_label.text = "齿轮计时　%.1f 秒　·　第四拍拉停" % seconds

func style_button(button: Button) -> void:
	for item: Array in [["normal","e6d5aa","b39a69"],["hover","f9efcf","80653d"],["pressed","e8c687","835f39"]]:
		var box:=StyleBoxFlat.new()
		box.bg_color=Color(item[1])
		box.border_color=Color(item[2])
		box.set_border_width_all(1)
		box.set_corner_radius_all(3)
		button.add_theme_stylebox_override(item[0],box)
	var focus:=StyleBoxFlat.new()
	focus.draw_center=false
	focus.border_color=Color("246059")
	focus.set_border_width_all(3)
	focus.set_corner_radius_all(3)
	button.add_theme_stylebox_override("focus",focus)
	for state_name in ["font_color","font_focus_color","font_hover_color","font_pressed_color"]:
		button.add_theme_color_override(state_name,Color("293431"))

func words(value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	stack.add_child(label)
	return label

func show_page(kicker: String, title: String, body: String, actions: Array, leave: Callable, timed := false) -> void:
	for child in stack.get_children():
		stack.remove_child(child)
		child.queue_free()
	options.clear()
	started = -1
	closed = leave
	paper.custom_minimum_size.x = clampf(get_viewport().get_visible_rect().size.x - 44, 300, 652)
	words(kicker, 15, Color("79623d"))
	words(title, 27, Color("2e3838"))
	words(body, 19, Color("323730"))
	if timed:
		started = Time.get_ticks_msec()
		clock_label = words("", 17, Color("6c4926"))
	for action: Array in actions:
		var button := Button.new()
		style_button(button)
		button.text = action[0]
		button.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
		button.custom_minimum_size.y = 35
		button.add_theme_font_override("font", FONT)
		button.add_theme_font_size_override("font_size", 17)
		button.pressed.connect(action[1])
		stack.add_child(button)
		options.append(button)
	var back := Button.new()
	style_button(back)
	back.text = "合上手册"
	back.add_theme_font_override("font", FONT)
	back.pressed.connect(close)
	stack.add_child(back)
	options.append(back)
	shade.show()
	options[0].grab_focus()

func close() -> void:
	if not shade.visible: return
	started = -1
	shade.hide()
	if closed.is_valid(): closed.call()

func _input(event: InputEvent) -> void:
	if not shade.visible: return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ESCAPE,KEY_J]:
			close()
		elif event.keycode in [KEY_E,KEY_SPACE,KEY_ENTER,KEY_KP_ENTER]:
			var focus := get_viewport().gui_get_focus_owner() as Button
			if focus != null: focus.pressed.emit()
		elif event.keycode in [KEY_UP,KEY_DOWN,KEY_W,KEY_S]:
			cycle(-1 if event.keycode in [KEY_UP,KEY_W] else 1)
		else: return
		get_viewport().set_input_as_handled()
	elif event is InputEventJoypadButton and event.pressed:
		match event.button_index:
			JOY_BUTTON_B: close()
			JOY_BUTTON_A:
				var focus := get_viewport().gui_get_focus_owner() as Button
				if focus != null: focus.pressed.emit()
			JOY_BUTTON_DPAD_UP: cycle(-1)
			JOY_BUTTON_DPAD_DOWN: cycle(1)
			_: return
		get_viewport().set_input_as_handled()

func cycle(delta: int) -> void:
	var i := options.find(get_viewport().gui_get_focus_owner())
	options[posmod(i + delta, options.size())].grab_focus()

