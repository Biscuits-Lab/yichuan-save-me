extends RefCounted

const UI = preload("res://scripts/tideward_ui.gd")
const World = preload("res://scripts/tideward_world.gd")
const Chronicle = preload("res://scripts/tideward_chronicle.gd")
const Inner = preload("res://scripts/tideward_inner.gd")
const Graph = preload("res://scripts/tideward_atlas_graph.gd")
const SiteNotes = preload("res://scripts/tideward_atlas_site_notes.gd")
const Chart = preload("res://scripts/tideward_atlas_chart.gd")
const FieldArt = preload("res://scripts/tideward_field_art.gd")
const Print = preload("res://scripts/tideward_atlas_print.gd")
const ART_DIR := "res://assets/ui/tideward-atlas/"
const SHEET := Print.SHEET
const ROUTE_VIEW := Rect2(139, 153, 662, 451)
const DETAIL_VIEW := Rect2(430, 131, 710, 473)
const PIN_RADIUS := 16.0
const PAPER := Color("f7dbb2")
const MIRROR_INK := Color("795473")
const AtlasMotion = preload("res://scripts/tideward_atlas_motion.gd")
const ZOOM_TIME := 0.22
const LOUPE_TIME := 0.32
const LOUPE_FRAME := preload("res://assets/ui/tideward-atlas/loupe-frame.png")
const LOUPE_RADIUS := 60.0
const MAGNIFICATION := 1.9
const ZOOM_BAR := Rect2(1033, 631, 98, 28)
const GATE_MARKS := {"北": "↑", "南": "↓", "西": "←", "东": "→"}
const RECORDS := {"archive": "档案馆签注", "relay": "巡线站底稿", "press": "海湾试印本"}
const REGION_TAGS := ["studio", "wild", "sea", "inner"]
const REGION_ENTRIES := ["village", "forest", "coast", Inner.ARCHIVE]
const REGION_LANDS := [Vector2(.273,.49), Vector2(.48,.454), Vector2(.725,.285), Vector2(.822,.765)]
# Borders in the coordinates of the original painting. The villages share a
# boundary with the forest and the forest with the coast, including their roads.
static var region_ground: Array[PackedVector2Array] = [
	PackedVector2Array([
		Vector2(.012,.34), Vector2(.17,.29), Vector2(.29,.265), Vector2(.377,.334),
		Vector2(.391,.516), Vector2(.444,.64), Vector2(.455,.796), Vector2(.36,.85),
		Vector2(.20,.86), Vector2(.02,.89),
	]),
	PackedVector2Array([
		Vector2(.17,.29), Vector2(.24,.17), Vector2(.32,.045), Vector2(.43,.005),
		Vector2(.61,.005), Vector2(.69,.135), Vector2(.67,.262), Vector2(.612,.368),
		Vector2(.661,.425), Vector2(.727,.532), Vector2(.744,.631), Vector2(.67,.73),
		Vector2(.55,.79), Vector2(.455,.796), Vector2(.444,.64), Vector2(.391,.516),
		Vector2(.377,.334), Vector2(.29,.265),
	]),
	PackedVector2Array([
		Vector2(.61,.005), Vector2(.986,.008), Vector2(.993,.22), Vector2(.99,.58),
		Vector2(.94,.645), Vector2(.78,.665), Vector2(.744,.631), Vector2(.727,.532),
		Vector2(.661,.425), Vector2(.612,.368), Vector2(.67,.262), Vector2(.69,.135),
	]),
]
const ROUTE_LABELS := {
	"forest": Vector2(.108, .173), "plain": Vector2(.315, .117), "oasis": Vector2(.549, .117), "desert": Vector2(.792, .169),
	"coast": Vector2(.108, .36), "sea": Vector2(.291, .36), "ship": Vector2(.469, .275), "seabed": Vector2(.448, .425),
	"L": Vector2(.611, .368), "K": Vector2(.772, .272), "C": Vector2(.886, .365), "T": Vector2(.819, .460),
	"mine": Vector2(.108, .618), "under": Vector2(.302, .618), "volcano": Vector2(.500, .548), "snow": Vector2(.506, .686), "sky": Vector2(.712, .602),
	"inner_archive": Vector2(.131, .832), "G": Vector2(.336, .832), "P": Vector2(.539, .779), "N": Vector2(.547, .907), "H": Vector2(.717, .840),
}

var ui: Node2D
var game: Node
var detail := false
var route_chart := false
var zoom := 1.0
var top_left := Vector2.ZERO
var previous_camera := Rect2(Vector2.ZERO, Vector2.ONE)
var zoom_started := -1.0
var compositor: RefCounted
var arrival := -1.0
var lens_sample := Vector2.ZERO
var lens_center := Vector2.ZERO
var world_focus := SHEET.get_center()
var hud_hover := false
var hud_started := -1.0
var hud_from := 0.0
var drag_anchor := Vector2.INF
var drag_camera := Vector2.ZERO
var dragged := false
var inspection := ""
var inspection_started := -1.0
var note_until := -1.0
var note_rect := Rect2()
var note_orders := false
var note_on_left := false
var note_groups := {}
var dismissed_note := ""
var pointer := Vector2.INF
var mouse_region := ""
var detail_pins := {}
var detail_quests := {}
var previous_mouse_mode := -1
var landscape: SubViewport
var landscape_ink: Node2D
var textures := {}
var pet_heads := {}
var brush: Font

func _init(surface: Node2D) -> void:
	ui = surface
	game = ui.game
	compositor = AtlasMotion.new(surface)

func open_chart() -> void:
	detail = false
	reset_zoom()
	inspection = ""
	note_rect = Rect2()
	note_orders = false
	dismissed_note = ""
	drag_anchor = Vector2.INF
	dragged = false
	route_chart = game.location in Graph.Expedition.MAPS
	pointer = game.view.get_local_mouse_position()
	prepare_landscape()
	compositor.start(self, "unroll", SHEET.get_center())

func close_chart() -> void:
	if compositor.kind == "roll": return
	compositor.start(self, "roll", SHEET.get_center())
	update_loupe()
	compositor.tick()

func open_detail(id: String, edge: Dictionary = {}) -> void:
	detail_pins.clear()
	detail_quests = SiteNotes.quest_sites(id, game)
	var returning := detail
	if not returning:
		var labels := ROUTE_LABELS if route_chart else Chart.LABELS
		var chart := map_view()
		world_focus = project(labels.get(Graph.parent_map(id), Vector2(.5,.5)), chart).clamp(chart.position, chart.end)
	compositor.start(self, "neighbor" if returning else "enter", world_focus, edge)
	detail = true
	update_loupe()
	inspection = ""
	reset_zoom()
	arrival = game.clock

func back_to_chart() -> void:
	if detail:
		compositor.start(self, "return", world_focus)
	detail = false
	inspection = ""
	note_rect = Rect2()
	reset_zoom()

func dismiss_note() -> bool:
	if detail or route_chart or inspection.is_empty(): return false
	dismissed_note = inspection
	inspection = ""
	note_rect = Rect2()
	game.view.queue_redraw()
	return true

func draw() -> void:
	compositor.draw(self)

func toggle_route_chart() -> void:
	if game.atlas_registered_count(Graph.Expedition.MAPS.keys()) > 0:
		back_to_chart()
		route_chart = not route_chart
		game.view.queue_redraw()

func reset_zoom() -> void:
	zoom = 1.0
	top_left = Vector2.ZERO
	zoom_started = -1.0

func motion(start: float, duration: float) -> float:
	if start < 0.0 or game.dialogue.reduced_motion:
		return 1.0
	return smoothstep(0.0, duration, game.clock - start)

func map_view() -> Rect2:
	return DETAIL_VIEW if detail else (ROUTE_VIEW if route_chart else SHEET)

func camera() -> Rect2:
	var progress := motion(zoom_started, ZOOM_TIME)
	return Rect2(previous_camera.position.lerp(top_left, progress), previous_camera.size.lerp(Vector2.ONE / zoom, progress))

func zoom_button(step: int) -> void:
	zoom_at(Vector2(0.5, 0.5), step)
	game.view.queue_redraw()

func zoom_wheel(screen_point: Vector2, step: int) -> void:
	var local: Vector2 = game.view.get_global_transform_with_canvas().affine_inverse() * screen_point
	var view := map_view()
	if compositor.kind.is_empty() and view.has_point(local) and (detail or not note_rect.has_point(local)):
		zoom_at((local - view.position) / view.size, step)
		game.view.queue_redraw()

func move_pointer(screen_point: Vector2) -> void:
	if game.state != game.State.WORLD_MAP: return
	pointer = game.view.get_global_transform_with_canvas().affine_inverse() * screen_point
	game.view.keyboard_focus = false
	if drag_anchor.is_finite() and (dragged or pointer.distance_to(drag_anchor) > 4.0):
		dragged = true
		zoom_started = -1.0
		top_left = (drag_camera - (pointer - drag_anchor) / map_view().size / zoom).clamp(Vector2.ZERO, Vector2.ONE * (1.0 - 1.0 / zoom))
	update_loupe()
	game.view.queue_redraw()

func card_offset(index: int) -> Vector2:
	if index == 3: return Vector2.ZERO
	var base: Vector2 = Print.RECTS[REGION_TAGS[index]].get_center()
	return project((base - SHEET.position) / SHEET.size, SHEET) - base

func card_land(index: int, maps: Array) -> Vector2:
	var land: Vector2 = REGION_LANDS[index]
	if REGION_ENTRIES[index] not in maps:
		land = Chart.LABELS[maps.front()] - Vector2(0, .048)
	return project(land, SHEET)

func region_at_pointer() -> String:
	var chart := map_view()
	if not chart.has_point(pointer) or note_rect.has_point(pointer) or ZOOM_BAR.has_point(pointer):
		return ""
	var button: Dictionary = game.view.button_at(pointer)
	var action: String = button.get("action", "")
	# The current-location pin is printed on the terrain. The toolbar has its own exclusion below.
	if action not in ["", "world_chart_place", "world_locate"]:
		return ""
	lens_sample = pointer
	if route_chart:
		if action == "world_chart_place":
			var ids := chart_destinations()
			if button.index >= 0 and button.index < ids.size():
				var id: String = ids[button.index]
				lens_sample = project(ROUTE_LABELS[id], chart) - Vector2(0, 23) + (pointer - button.rect.get_center()) * .30
				return id
		for id: String in chart_destinations():
			var pin := project(ROUTE_LABELS[id], chart) - Vector2(0, 23)
			if pin.distance_to(pointer) <= 28: return id
		return ""
	for part: String in ["heading", "legend", "north", "locate", "close"]:
		if Print.RECTS[part].grow(-6).has_point(pointer): return ""
	for index in REGION_TAGS.size():
		var rect: Rect2 = Print.RECTS[REGION_TAGS[index]]
		rect.position += card_offset(index)
		if not rect.grow(-8).has_point(pointer) or not SHEET.encloses(rect.grow(-8)): continue
		var maps := card_maps(index)
		if maps.is_empty(): continue
		# The paper index points to its landscape, as in the printed prototype.
		lens_sample = card_land(index, maps) + (pointer - rect.get_center()) * .30
		return REGION_TAGS[index]
	var crop := camera()
	var uv := crop.position + (pointer - chart.position) / chart.size * crop.size
	if Chart.INSET.has_point(uv):
		return "inner" if registered_inner() else ""
	for index in region_ground.size():
		if Geometry2D.is_point_in_polygon(uv, region_ground[index]):
			return REGION_TAGS[index]
	return ""

func update_loupe() -> void:
	var region := ""
	if game.state == game.State.WORLD_MAP and not detail and compositor.kind.is_empty() and pointer.is_finite() and not drag_anchor.is_finite() and not game.pad.active and not game.view.keyboard_focus:
		region = region_at_pointer()
		if not region.is_empty():
			lens_center = pointer
	if mouse_region == region: return
	mouse_region = region
	if DisplayServer.get_name() == "headless": return
	if not region.is_empty():
		if previous_mouse_mode < 0 and Input.mouse_mode in [Input.MOUSE_MODE_VISIBLE, Input.MOUSE_MODE_CONFINED]:
			previous_mouse_mode = Input.mouse_mode
			Input.mouse_mode = Input.MOUSE_MODE_CONFINED_HIDDEN if previous_mouse_mode == Input.MOUSE_MODE_CONFINED else Input.MOUSE_MODE_HIDDEN
	elif previous_mouse_mode >= 0:
		if Input.mouse_mode in [Input.MOUSE_MODE_HIDDEN, Input.MOUSE_MODE_CONFINED_HIDDEN]:
			Input.mouse_mode = previous_mouse_mode as Input.MouseMode
		previous_mouse_mode = -1

func leave_pointer() -> void:
	pointer = Vector2.INF
	update_loupe()

func begin_drag(screen_point: Vector2) -> bool:
	move_pointer(screen_point)
	if zoom <= 1.0 or not compositor.kind.is_empty() or not map_view().has_point(pointer):
		return false
	if (not detail and note_rect.has_point(pointer)) or game.view.buttons.any(func(b: Dictionary) -> bool: return b.rect.has_point(pointer)):
		return false
	drag_anchor = pointer
	drag_camera = camera().position
	dragged = false
	update_loupe()
	return true

func end_drag() -> bool:
	if not drag_anchor.is_finite(): return false
	drag_anchor = Vector2.INF
	var consumed := dragged
	dragged = false
	update_loupe()
	return consumed

func inspecting(rect: Rect2) -> bool:
	return not dragged and not game.pad.active and rect.has_point(pointer)

func zoom_at(relative: Vector2, step: int) -> void:
	var target := 1.0 if step == 0 else clampf(zoom * pow(1.32, step), 1.0, 3.5 if detail else 3.0)
	if is_equal_approx(target, zoom) and step != 0:
		return
	previous_camera = camera()
	var focus := previous_camera.position + relative * previous_camera.size
	zoom = target
	top_left = (focus - relative / zoom).clamp(Vector2.ZERO, Vector2.ONE * (1.0 - 1.0 / zoom))
	zoom_started = game.clock

func art(path: String) -> Texture2D:
	if not textures.has(path):
		textures[path] = ResourceLoader.load(ART_DIR + path) if ResourceLoader.exists(ART_DIR + path) else null
	return textures[path]

func local_plate(id: String) -> Texture2D:
	var leaf := "C_high" if id == "C" and "W4" not in game.expedition.record.done else id
	return art("plates/" + leaf + ".webp")

func draw_hud_edge(rect: Rect2) -> void:
	var over: bool = game.state == game.State.EXPLORE and game.view.hovered(rect)
	var level := lerpf(hud_from, float(hud_hover), motion(hud_started, .18))
	if over != hud_hover:
		hud_from = level
		hud_hover = over
		hud_started = game.clock
	if game.dialogue.reduced_motion: level = float(over)
	if level <= .004: return
	var outline := UI.paper_outline(rect.grow(-3))
	outline.append(outline[0])
	game.view.draw_polyline(outline, Color(.98,.83,.53, level * .9), 2.0, true)

func draw_leaf() -> void:
	ui.draw_rect(SHEET, PAPER)
	var fiber := art("fiber.webp")
	if fiber != null:
		ui.draw_texture_rect(fiber, SHEET, true, Color(1, 1, 1, .20))
	var id: String = game.atlas_page()
	if brush == null and ResourceLoader.exists(ART_DIR + "atlas-brush.woff2"):
		brush = load(ART_DIR + "atlas-brush.woff2")
	if detail:
		draw_detail(id)
	else:
		draw_overview()
	if detail or route_chart:
		var heading := Graph.title(id) if detail else "行旅外线"
		var size := 48 if heading.length() > 4 else 58
		ui.draw_string(brush if brush else ui.font, Vector2(148, 151), heading, HORIZONTAL_ALIGNMENT_LEFT, -1, size, UI.TEXT)
	else:
		printed("heading")
	if not detail and game.atlas_registered_count(Graph.Expedition.MAPS.keys()) > 0:
		map_button(Rect2(874, 66, 78, 27), "世界总图" if route_chart else "行旅外线", "world_route_chart", 0)
	printed_button("locate", "world_locate")
	printed_button("close", "world_close")
	draw_zoom()
	ui.draw_rect(SHEET.grow(-10), Color("855b2b46"), false, 1, true)

func printed(part: String, offset := Vector2.ZERO, tint := Color.WHITE) -> void:
	var rect: Rect2 = Print.RECTS[part]
	rect.position += offset
	ui.draw_texture_rect_region(Print.INK, rect, Print.SOURCE[part], tint)

func printed_button(part: String, action: String, index := 0, offset := Vector2.ZERO) -> Rect2:
	var hit: Rect2 = Print.RECTS[part].grow(-8)
	hit.position += offset
	var hot := inspecting(hit)
	printed(part, offset + (Vector2(0,-2) if hot else Vector2.ZERO), Color(1.04,1.04,1.02) if hot else Color.WHITE)
	ui.register(hit, action, index, false)
	return hit

func draw_zoom() -> void:
	ui.panel(ZOOM_BAR, Color("f5e6bfdf"), Color("967b52ad"))
	for step: int in [-1, 0, 1]:
		var rect := Rect2(ZOOM_BAR.position + Vector2((step + 1) * 33, 0), Vector2(33, 28))
		var label := str(snappedf(zoom, .01)).trim_suffix(".0") + "×" if step == 0 else ("−" if step < 0 else "+")
		var enabled := step == 0 or (zoom > 1.001 if step < 0 else zoom < (3.499 if detail else 2.999))
		ui.centered(label, rect, 14 if step == 0 else 21, UI.TEXT if enabled else Color("ab9277"))
		if enabled: ui.register(rect, "world_zoom", step, false)

func draw_bitmap(texture: Texture2D, fragment: Rect2, view: Rect2) -> void:
	if texture == null:
		return
	var crop := camera()
	var visible := fragment.intersection(crop)
	if not visible.has_area():
		return
	var clip := Rect2(view.position + (visible.position - crop.position) / crop.size * view.size, visible.size / crop.size * view.size)
	var size := texture.get_size()
	var source := Rect2((visible.position - fragment.position) / fragment.size * size, visible.size / fragment.size * size)
	ui.draw_texture_rect_region(texture, clip, source)

func project(point: Vector2, view: Rect2) -> Vector2:
	var crop := camera()
	return view.position + (point - crop.position) / crop.size * view.size

func draw_board(view: Rect2) -> void:
	ui.draw_rect(view, Color("f7dcb3"))
	var fiber := art("fiber.webp")
	if fiber != null:
		ui.draw_texture_rect(fiber, view, true, Color(1, 1, 1, 0.20))
	ui.draw_rect(view, Color("ab8058b0"), false, 1.0)

func chart_destinations() -> Array:
	var labels := ROUTE_LABELS if route_chart else Chart.LABELS
	return labels.keys().filter(game.atlas_registered)

func registered_inner() -> bool:
	return game.atlas_registered_count(Inner.MAPS) != 0

func prepare_landscape() -> void:
	if landscape == null:
		landscape = SubViewport.new()
		landscape.name = "AtlasLandscape"
		landscape.disable_3d = true
		landscape.gui_disable_input = true
		landscape.size = Vector2i(Chart.SIZE)
		landscape.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
		game.view.add_child(landscape)
		landscape_ink = Node2D.new()
		landscape.add_child(landscape_ink)
		landscape_ink.draw.connect(draw_landscape)
	# Discovery can change between visits. The page and the glass share this
	# native-resolution painting, without reading pixels back on mouse motion.
	landscape_ink.queue_redraw()
	landscape.render_target_update_mode = SubViewport.UPDATE_ONCE

func draw_landscape() -> void:
	var bounds := Rect2(Vector2.ZERO, Chart.SIZE)
	landscape_ink.draw_texture_rect(art("plates/world-landscape.webp"), bounds, false)
	var complete := Chart.LABELS.keys().all(func(id: String) -> bool: return Inner.contains(id) or game.atlas_registered(id))
	if complete:
		landscape_ink.draw_texture_rect(art("plates/world.webp"), bounds, false)
	else:
		for id: String in Chart.ROADS:
			var ends: Array = Chart.ROADS[id]
			if game.atlas_registered(ends[0]) and game.atlas_registered(ends[1]):
				landscape_ink.draw_texture_rect(art("reveal/" + id + ".webp"), Chart.PATCHES[id], false)
		for id: String in Chart.LABELS:
			if game.atlas_registered(id) and Chart.PATCHES.has(id):
				landscape_ink.draw_texture_rect(art("reveal/" + id + ".webp"), Chart.PATCHES[id], false)
	if registered_inner():
		draw_inner_inset()

func draw_overview() -> void:
	var chart := map_view()
	if route_chart:
		draw_board(chart)
		draw_route_chart()
	else:
		draw_bitmap(landscape.get_texture(), Rect2(Vector2.ZERO, Vector2.ONE), chart)
		if registered_inner():
			var inset_title := Rect2(project(Chart.INSET.position, SHEET), Vector2(Chart.INSET.size.x / camera().size.x * SHEET.size.x, 22))
			if SHEET.encloses(inset_title):
				ui.centered("里世界镜路", inset_title, 13, MIRROR_INK)
	var labels := ROUTE_LABELS if route_chart else Chart.LABELS
	var places := chart_destinations()
	for index in places.size():
		var id: String = places[index]
		var spot := project(labels[id], chart)
		var label := Graph.title(id)
		var inner := Inner.contains(id)
		var size := 11 if inner else (13 if route_chart else 14)
		var pad := 8 if inner else 14
		var length: float = ui.font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var rect := Rect2(spot - Vector2((length + pad) * 0.5, 11), Vector2(length + pad, 23))
		if chart.encloses(rect):
			if inner or not route_chart:
				ui.draw_rect(rect, Color("f9e4bcc7") if not inner else Color("efddc9aa"))
				ui.centered(label, rect, size, MIRROR_INK if inner else UI.TEXT)
				ui.register(rect, "world_chart_place", index, false)
			else:
				map_button(rect, label, "world_chart_place", index, id == game.location, UI.TEXT, size)
	if labels.has(game.location):
		var here := project(labels[game.location] + Vector2(.023, -.033), chart)
		if chart.grow(-23).has_point(here):
			draw_home_tag(here, chart)
	if route_chart:
		draw_regions(mouse_region, lens_sample)
	else:
		printed("north")
		printed("legend")
		draw_chart_cards()

func draw_home_tag(foot: Vector2, chart: Rect2) -> void:
	var head := art("heads/hero.png")
	if head == null: return
	var label := "我在" + Graph.title(game.location)
	var width: float = ui.font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 35
	var left := clampf(foot.x + 2, chart.position.x + 3, chart.end.x - width - 4)
	var pos := Vector2(left, foot.y - 20)
	ui.draw_line(foot, pos + Vector2(6, -4), Color("715137"), 2, true)
	ui.draw_circle(foot + Vector2(1,-4), 5, Color("ab4b2e"), true, -1, true)
	ui.draw_set_transform(pos, deg_to_rad(-8.0))
	var tag := Rect2(0, -26, width, 27)
	ui.panel(tag, Color("f6dfb9"), Color("a3654d"))
	draw_face(Vector2(13,-13), 23, head, true)
	ui.write(label, Vector2(28,-25), 16, Color("662f24"))
	ui.draw_set_transform(Vector2.ZERO)
	ui.register(Rect2(pos + Vector2(0,-30), Vector2(width,32)), "world_locate", 0, false)

func card_maps(index: int) -> Array:
	var ids: Array = Inner.MAPS if index == 3 else World.REGIONS[index].maps
	return ids.filter(func(id: String) -> bool: return Chart.LABELS.has(id) and game.atlas_registered(id))

func draw_chart_cards() -> void:
	var hovered_key := mouse_region
	var keyboard: bool = game.pad.active or game.view.keyboard_focus
	var over_note := not inspection.is_empty() and inspecting(note_rect)
	for index in REGION_TAGS.size():
		var tag: String = REGION_TAGS[index]
		var maps := card_maps(index)
		if maps.is_empty():
			if hovered_key == tag: hovered_key = ""
			continue
		var shift := card_offset(index)
		var rect: Rect2 = Print.RECTS[tag]
		if not SHEET.encloses(Rect2(rect.position + shift, rect.size).grow(-8)): continue
		var entry: String = REGION_ENTRIES[index]
		if entry not in maps: entry = maps[0]
		var hit := printed_button(tag, "world_chart_place", chart_destinations().find(entry), shift)
		if keyboard:
			var button: Dictionary = game.pad.focused(game.view.buttons, game.view.focus_context())
			if not button.is_empty() and button.rect == hit:
				hovered_key = tag
				lens_sample = card_land(index, maps)
				lens_center = lens_sample
	if dragged or not compositor.kind.is_empty():
		hovered_key = ""
		inspection = ""
	elif over_note and not keyboard:
		hovered_key = inspection
	if hovered_key == dismissed_note:
		hovered_key = ""
	else:
		dismissed_note = ""
	if not hovered_key.is_empty():
		note_until = game.clock + .43
		if inspection != hovered_key:
			inspection = hovered_key
			inspection_started = game.clock
			note_orders = false
			note_on_left = hovered_key in ["sea", "inner"]
			var x := SHEET.position.x + 48 if note_on_left else SHEET.end.x - 380
			var resting_note := Rect2(x, SHEET.end.y - 215, 336, 158)
			if not keyboard and resting_note.grow(LOUPE_RADIUS).has_point(pointer):
				note_on_left = not note_on_left
			var index := REGION_TAGS.find(inspection)
			note_groups = inspection_groups(card_maps(index) if index >= 0 else [inspection])
	elif game.clock >= note_until:
		inspection = ""
	if inspection.is_empty():
		note_rect = Rect2()
	else:
		draw_floating_note()

func draw_floating_note() -> void:
	var index := REGION_TAGS.find(inspection)
	var inner := index == 3 or Inner.contains(inspection)
	var region: Dictionary = World.REGIONS[index if index >= 0 and index < 3 else World.region_of(inspection)]
	var title: String = ("里世界夹页" if inner else region.name) if index >= 0 else Graph.title(inspection)
	var size := Vector2(336, 232 if note_orders else 158)
	var rise := 6.0 * (1.0 - motion(inspection_started, .205))
	var left := SHEET.position.x + 48 if note_on_left else SHEET.end.x - size.x - 44
	note_rect = Rect2(left, SHEET.end.y - 57 - size.y + rise, size.x, size.y)
	# The notebook is on top of the chart. Links beneath its paper cannot take the click.
	ui.buttons.assign(ui.buttons.filter(func(b: Dictionary) -> bool: return not b.rect.intersects(note_rect)))
	ui.draw_rect(Rect2(note_rect.position + Vector2(3,5), size), Color("513b2538"))
	ui.panel(note_rect, Color("f9e7c2fa"), Color("a08057"))
	var at := note_rect.position + Vector2(14,9)
	var ink := MIRROR_INK if inner else UI.TEXT
	ui.write(title + "手记", at, 22, ink)
	var switcher := Rect2(note_rect.end.x - 59, at.y + 2, 47, 22)
	map_button(switcher, "手记" if note_orders else "工单", "world_note_orders", 0, false, ink, 13)
	if note_orders:
		draw_orders(at + Vector2(0, 35), region, inner)
		return
	var y := at.y + 37
	for key: String in note_groups:
		var names: PackedStringArray = note_groups[key]
		var summary := "暂无记录" if names.is_empty() else "、".join(names.slice(0, 3))
		ui.write(key, Vector2(at.x, y), 14, ink, true)
		ui.draw_string(ui.font, Vector2(at.x + 72, y + ui.font.get_ascent(15)), summary, HORIZONTAL_ALIGNMENT_LEFT, 231, 15, UI.TEXT)
		y += 22
	ui.draw_line(Vector2(at.x, y+3), Vector2(note_rect.end.x-14, y+3), Color("ba9c73"))
	var entries: Array = card_maps(index) if index >= 0 else [inspection]
	var destinations := chart_destinations()
	var x := at.x
	for id: String in entries:
		var label := Graph.title(id)
		var width: float = ui.font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 9
		map_button(Rect2(x, y+9, width, 22), label, "world_chart_place", destinations.find(id), false, ink, 14)
		x += width + 5

func draw_route_chart() -> void:
	for route: Dictionary in Graph.Expedition.PORTALS:
		var start: String = route.a.get_slice(".", 0)
		var end: String = route.b.get_slice(".", 0)
		if not game.atlas_registered(start) or not game.atlas_registered(end):
			continue
		var a := project(ROUTE_LABELS[start], ROUTE_VIEW)
		var b := project(ROUTE_LABELS[end], ROUTE_VIEW)
		if route.one and Graph.Expedition.PORTALS.any(func(other: Dictionary) -> bool:
				return not other.one and other.a.begins_with(end + ".") and other.b.begins_with(start + ".")):
			var offset := (b - a).orthogonal().normalized() * 8.0
			a += offset
			b += offset
		draw_track(a, b, ROUTE_VIEW, Color("926949"), route.one)
	for id: String in Graph.Expedition.MAPS:
		if not game.atlas_registered(id):
			continue
		var frame := Rect2(project(ROUTE_LABELS[id], ROUTE_VIEW) - Vector2(31, 38), Vector2(62, 41))
		var plate := local_plate(id)
		if plate != null and ROUTE_VIEW.encloses(frame):
			ui.draw_texture_rect(plate, frame, false)

func draw_track(a: Vector2, b: Vector2, frame: Rect2, ink: Color, one_way: bool = false) -> void:
	if not frame.has_point(a) or not frame.has_point(b):
		return
	ui.draw_line(a, b, ink, 2.0, true)
	if one_way:
		var p := a.lerp(b, .64)
		var step := (b - a).normalized()
		var tail := p - step * 9.0
		ui.draw_polyline(PackedVector2Array([tail + step.orthogonal() * 5.0, p, tail - step.orthogonal() * 5.0]), ink, 2.0, true)

func draw_inner_inset() -> void:
	var inset := Rect2(Chart.INSET.position * Chart.SIZE, Chart.INSET.size * Chart.SIZE)
	if game.atlas_registered_count(Inner.MAPS) == Inner.MAPS.size():
		landscape_ink.draw_texture_rect(art("reveal/inner-inset.webp"), inset, false)
		return
	landscape_ink.draw_rect(inset, Color("fae0b7"))
	landscape_ink.draw_rect(inset, Color("a78358"), false)
	var previous := Vector2.INF
	for id: String in [Inner.ARCHIVE, Inner.RELAY, Inner.PRESS]:
		if not game.atlas_registered(id):
			previous = Vector2.INF
			continue
		var at: Vector2 = (Chart.LABELS[id] - Vector2(0, .038)) * Chart.SIZE
		if previous.is_finite():
			landscape_ink.draw_dashed_line(previous, at, MIRROR_INK, 1.5, 6.0, true, true)
		landscape_ink.draw_polyline(PackedVector2Array([at+Vector2(0,-6), at+Vector2(4,0), at+Vector2(0,6), at-Vector2(4,0), at+Vector2(0,-6)]), MIRROR_INK, 1.8, true)
		previous = at

func draw_regions(inspected_map: String, lens: Vector2) -> void:
	var side := Vector2(832, 137)
	var region: Dictionary = World.REGIONS[game.viewers_region]
	var inspected_region := -1
	ui.write("区域索引", side, 18, UI.TEXT, true)
	for index in World.REGIONS.size():
		var option: Dictionary = World.REGIONS[index]
		var count: int = game.atlas_registered_count(option.maps)
		var rect := Rect2(side + Vector2(0, 34 + 39 * index), Vector2(325, 33))
		var label: String = option.name if count > 0 else "未登记区域"
		var selected: bool = index == game.viewers_region and count > 0
		ui.button(rect, label, "world_region", index, selected, "", count > 0)
		if count > 0:
			ui.right("%d / %d" % [count, option.maps.size()], rect.position + Vector2(rect.size.x - 10, 8), 13, UI.BRIGHT if selected else UI.MUTED)
			if inspecting(rect):
				inspected_region = index
				var registered: Array = option.maps.filter(game.atlas_registered)
				var available := registered.filter(func(id: String) -> bool: return id in ROUTE_LABELS)
				if not available.is_empty():
					lens = project(ROUTE_LABELS[available[0]], ROUTE_VIEW) - Vector2(0, 24)
	var total: int = game.atlas_registered_count(Graph.Expedition.MAPS.keys())
	ui.write("外线已登记 %d / %d" % [total, Graph.Expedition.MAPS.size()], side + Vector2(0, 157), 15, UI.MUTED, true)
	ui.draw_line(side + Vector2(0, 201), side + Vector2(325, 201), Color("b6956d"))
	if inspected_region >= 0:
		var option: Dictionary = World.REGIONS[inspected_region]
		draw_inspection(option.name, option.maps.filter(game.atlas_registered), lens, side + Vector2(0, 214))
		return
	if not inspected_map.is_empty():
		draw_inspection(Graph.title(inspected_map), [inspected_map], lens, side + Vector2(0, 214))
		return
	inspection = ""
	draw_orders(side + Vector2(0, 207), region, game.atlas_inner)

func draw_orders(at: Vector2, region: Dictionary, inner: bool) -> void:
	if inner:
		ui.write("里世界工单", at, 16, UI.TEXT, true)
		for index in Inner.STEPS.size():
			var task: Dictionary = Inner.STEPS[index]
			var visible: bool = game.atlas_registered(task.map)
			ui.write(task.task if visible else "抵达后可查阅", at + Vector2(0, 30 + 29 * index), 14, UI.TEXT if visible else UI.MUTED)
			var status := "待登记" if not visible else ("已完成" if index < game.inner_step else "待完成")
			ui.right(status, at + Vector2(304, 37 + 29 * index), 13, UI.MUTED)
		return
	ui.write(region.name + "工单", at, 16, UI.TEXT, true)
	for index in region.tasks.size():
		var task: Dictionary = region.tasks[index]
		var visible: bool = game.atlas_registered(task.map)
		var label: String = task.text if visible else "抵达后可查阅"
		ui.write(label, at + Vector2(0, 30 + 29 * index), 14, UI.TEXT if visible else UI.MUTED)
		var status := "待登记" if not visible else ("已完成" if completed(task) else "待完成")
		ui.right(status, at + Vector2(304, 37 + 29 * index), 13, UI.MUTED)
	for id: String in RECORDS:
		if id not in region.maps or not game.atlas_registered(id):
			continue
		var text: String = RECORDS[id] + (" · 已抄录" if game.chronicle[id] == Chronicle.COMPLETE else " · 待记录")
		ui.write(text, at + Vector2(0, 157), 14, UI.MUTED)

func draw_inspection(title: String, maps: Array, lens: Vector2, at: Vector2) -> void:
	if title != inspection:
		inspection = title
		inspection_started = game.clock
	var appear := motion(inspection_started, LOUPE_TIME)
	if game.pad.active or game.view.keyboard_focus:
		lens_sample = lens
		lens_center = lens
	var groups := inspection_groups(maps)
	at.x += (1.0 - appear) * 12.0
	var scan_text := Color(UI.TEXT, .55 + appear * .45)
	var scan_muted := Color(UI.MUTED, .55 + appear * .45)
	ui.write(title, at, 21, scan_text, true)
	var y := at.y + 41.0
	for key: String in groups:
		var summary := listed(groups[key])
		ui.write(key, Vector2(at.x, y), 16, scan_text, true)
		ui.text_block(summary, Vector2(at.x, y + 25), 314, 14, scan_muted)
		y += 42.0 + ui.paragraph(summary, 314, 14).get_size().y

func inspection_groups(maps: Array) -> Dictionary:
	var facilities := PackedStringArray()
	var residents := PackedStringArray()
	var creatures := PackedStringArray()
	for id: String in maps:
		var sites := Graph.points(id)
		var routes := Graph.links(id)
		var paths := routes.map(func(edge: Dictionary) -> String: return edge.source)
		for key: String in sites:
			var site: Dictionary = sites[key]
			var person := Graph.resident_name(id, key)
			if not person.is_empty() and person not in residents:
				residents.append(person)
			if site.get("actor", false):
				if site.name not in residents:
					residents.append(site.name)
			elif key not in paths and key != World.WAYPOINT_SITE and not key.begins_with("farm_plot_") and site.name not in facilities:
				facilities.append(site.name)
		for route: Dictionary in routes:
			var name := Graph.title(route.id)
			if route.type == "door" and game.atlas_registered(route.id) and name not in facilities:
				facilities.append(name)
		for name: String in Graph.inhabitants(id):
			if name not in creatures:
				creatures.append(name)
	return {"关键设施": facilities, "当地人物": residents, "怪物出没": creatures}

func loupe_place(sample: Vector2) -> String:
	if route_chart:
		return mouse_region if ROUTE_LABELS.has(mouse_region) else ""
	if lens_sample.is_equal_approx(pointer) and not (game.pad.active or game.view.keyboard_focus):
		var button: Dictionary = game.view.button_at(pointer)
		if button.get("action") == "world_chart_place":
			var places := chart_destinations()
			if button.index >= 0 and button.index < places.size():
				return places[button.index]
	if Chart.INSET.has_point(sample):
		for id: String in [Inner.ARCHIVE, Inner.RELAY, Inner.PRESS]:
			var center: Vector2 = Chart.LABELS[id] - Vector2(0, .038)
			var offset := (sample - center) / (Chart.INSET.size * Vector2(.16, .38))
			if offset.length_squared() <= 1.0 and game.atlas_registered(id):
				return id
		return ""
	var closest := ""
	var best := 1.0
	for id: String in Chart.LANDMARK_OVALS:
		var oval: Vector4 = Chart.LANDMARK_OVALS[id]
		var offset := (sample - Vector2(oval.x, oval.y)) / Vector2(oval.z, oval.w)
		var distance := offset.length_squared()
		if distance <= best and game.atlas_registered(id):
			closest = id
			best = distance
	return closest

func draw_loupe_title(surface: UI, title: String, radius: float) -> void:
	var width := ceilf(surface.bold.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x) + 24.0
	var size := Vector2(width, 30)
	var bounds := UI.SCREEN.grow(-6)
	var pos := lens_center - Vector2(width * .5, radius + size.y + 10)
	var below := pos.y < bounds.position.y
	if below:
		pos.y = lens_center.y + radius + 10
	pos.x = clampf(pos.x, bounds.position.x, bounds.end.x - width)
	var label := Rect2(pos, size)
	var notch := Vector2(clampf(lens_center.x, pos.x + 8, label.end.x - 8), pos.y if below else label.end.y)
	var border := Color("c6a26a")
	surface.draw_colored_polygon(PackedVector2Array([notch - Vector2(5, 0), notch + Vector2(0, -5 if below else 5), notch + Vector2(5, 0)]), border)
	UI.paint_panel(surface, label, Color("503924"), border)
	surface.centered(title, label, 18, Color("ffedcd"), true)

func draw_loupe(surface: UI, page: SubViewport) -> void:
	if detail or dragged or not compositor.kind.is_empty(): return
	var keyboard: bool = game.pad.active or game.view.keyboard_focus
	if (inspection.is_empty() if keyboard else mouse_region.is_empty()): return
	var radius := LOUPE_RADIUS * (lerpf(.48, 1.0, motion(inspection_started, LOUPE_TIME)) if keyboard else 1.0)
	var crop := camera()
	var view := map_view()
	var texture: Texture2D = page.get_texture() if route_chart else landscape.get_texture()
	var sample := lens_sample / Vector2(1280, 720) if route_chart else crop.position + (lens_sample - view.position) / view.size * crop.size
	var texel := Vector2.ONE / Vector2(1280, 720) if route_chart else crop.size / view.size
	var polygon := PackedVector2Array()
	var uv := PackedVector2Array()
	for i in 64:
		var offset := Vector2.from_angle(TAU * i / 64.0) * radius
		polygon.append(lens_center + offset)
		uv.append((sample + offset * texel / MAGNIFICATION).clamp(Vector2.ZERO, Vector2.ONE))
	surface.draw_polygon(polygon, PackedColorArray([Color.WHITE]), uv, texture)
	# The reference frame is sampled at 2x. Its optical centre is (76,76) in the 176px crop.
	var scale := radius / LOUPE_RADIUS
	surface.draw_texture_rect(LOUPE_FRAME, Rect2(lens_center - Vector2(76,76) * scale, Vector2(176,176) * scale), false)
	var place := loupe_place(sample)
	if not place.is_empty():
		draw_loupe_title(surface, Graph.title(place), radius)

func completed(task: Dictionary) -> bool:
	return World.task_done(task, game.chapter, game.qa_passed, game.released, game.chronicle)

func map_button(rect: Rect2, value: String, action: String, index: int, accent: bool = false, ink: Color = UI.TEXT, size: int = 14) -> void:
	var tint := Color("ffeac6") if ui.hovered(rect) else Color("f8e5c4f6")
	ui.panel(rect, tint, Color("9d583c") if accent else Color("a78763"))
	ui.centered(value, rect, size, ink, accent)
	ui.register(rect, action, index, accent)

func detail_relative(point: Vector2, id: String) -> Vector2:
	var bounds := Graph.bounds(id)
	return (point - bounds.position) / bounds.size

func detail_point(point: Vector2, id: String) -> Vector2:
	return project(detail_relative(point, id), DETAIL_VIEW)

func draw_detail(id: String) -> void:
	draw_board(DETAIL_VIEW)
	var plate := local_plate(id)
	draw_bitmap(plate, Rect2(Vector2.ZERO, Vector2.ONE), DETAIL_VIEW)
	if plate == null and id in Graph.Expedition.MAPS:
		draw_survey(id)
	if id == "mine":
		var spring: Dictionary = Graph.points(id).echo_spring
		var foot := detail_relative(spring.pos, id)
		var size := Vector2(.065, .076)
		draw_bitmap(art("landmarks/echo-spring.webp"), Rect2(foot - Vector2(size.x * .5, size.y * .92), size), DETAIL_VIEW)
	var points := Graph.points(id)
	var travel_sites := Graph.links(id).map(func(edge: Dictionary) -> String: return edge.source)
	var scene_id: String = game.room_id if not game.room_id.is_empty() else game.location
	if scene_id == id:
		points = game.field_points()
	var facility_inks := draw_site_anchors(id, points)
	var links: Array[Dictionary] = game.atlas_links()
	var labeled_sites := links.map(func(edge: Dictionary) -> String: return edge.source)
	var occupied := draw_routes(id, links, points, facility_inks)
	if id == scene_id:
		var relative := detail_relative(game.player, id).clamp(Vector2(.012, .015), Vector2(.988, .985))
		var player_mark := draw_player(project(relative, DETAIL_VIEW))
		if player_mark.has_area():
			occupied.append(player_mark)
	var names := PackedStringArray()
	var places := PackedStringArray()
	detail_pins.clear()
	for key: String in points:
		var site: Dictionary = points[key]
		if key == World.ECHO_SPRING_SITE and not World.echo_spring_present(id, game.chapter, game.inner_step):
			continue
		var resident := Graph.resident_name(id, key)
		var actor: bool = site.get("actor", false)
		var person: String = site.name if actor else resident
		var ink: Color = facility_inks.get(key, Color.TRANSPARENT)
		var quest := detail_quests.has(key)
		var compact := false
		if not person.is_empty() and person not in names:
			names.append(person)
		if not actor and key not in travel_sites and key != World.WAYPOINT_SITE and not key.begins_with("farm_plot_"):
			places.append(site.name)
		elif person.is_empty():
			if key in labeled_sites or (ink.a == 0.0 and not quest):
				continue
			compact = true
		var anchor := detail_point(site.pos, id)
		if not DETAIL_VIEW.has_point(anchor):
			continue
		var face: Texture2D
		if not person.is_empty():
			face = art("heads/" + ("" if actor else "expedition-") + key + ".png")
		var preferred := anchor - Vector2(0, 10) if face != null else anchor
		var radius := 7.0 if compact else PIN_RADIUS
		var center := place_detail_pin(preferred, occupied, radius)
		if center.distance_to(anchor) > radius + 2.0:
			ui.draw_line(anchor, center, Color("705335"), 1.5, true)
		detail_pins[key] = {"center": center, "face": face, "person": person, "ink": ink,
			"quest": quest, "compact": compact, "radius": radius}
		occupied.append(Rect2(center, Vector2.ZERO).grow(radius + 2.0))
	var hovered := detail_pin_at(pointer)
	for key: String in detail_pins:
		draw_detail_pin(key, points[key], detail_pins[key], key == hovered)
	draw_field_notes(id, names, places)
	map_button(Rect2(151, 631, 100, 28), "‹  世界总图", "world_overview", 0)
	if not detail_pins.is_empty():
		ui.write("悬停标记查看详情", DETAIL_VIEW.position + Vector2(2, DETAIL_VIEW.size.y + 5), 13, UI.MUTED)
	if not hovered.is_empty():
		draw_site_note(id, hovered, points[hovered], detail_pins[hovered])

func draw_site_anchors(id: String, points: Dictionary) -> Dictionary:
	var inks := {}
	for key: String in points:
		var site: Dictionary = points[key]
		var ink := SiteNotes.facility_ink(id, key, site, game)
		if ink.a > 0.0:
			inks[key] = ink
		elif detail_quests.has(key):
			ink = SiteNotes.QUEST_INK
		else:
			continue
		var anchor := detail_point(site.pos, id)
		if DETAIL_VIEW.grow(-9.0).has_point(anchor):
			ui.draw_circle(anchor, 8.5, Color(ink, .14), true, -1, true)
			ui.draw_arc(anchor, 6.0, PI * .12, PI * .88, 12, Color(ink, .60), 1.15, true)
	return inks

func draw_survey(id: String) -> void:
	var sites := Graph.points(id)
	for edge: Array in Graph.Expedition.MAPS[id].edges:
		var a := detail_point(sites[edge[0]].pos, id)
		var b := detail_point(sites[edge[1]].pos, id)
		draw_track(a, b, DETAIL_VIEW, Color("ad8155"))
	for key: String in sites:
		if key == World.WAYPOINT_SITE:
			continue
		var point := detail_point(sites[key].pos, id)
		var height := 27 if Graph.resident_name(id, key).is_empty() else 44
		var label := Rect2(point - Vector2(57, height), Vector2(114, 18))
		if DETAIL_VIEW.encloses(label):
			ui.centered(sites[key].name, label, 13, UI.MUTED)
	ui.write("勘线路径", DETAIL_VIEW.position + Vector2(12, 9), 13, UI.MUTED, true)

func place_detail_pin(preferred: Vector2, occupied: Array[Rect2], radius: float = PIN_RADIUS) -> Vector2:
	var limits := DETAIL_VIEW.grow(-radius - 3.0)
	var center := preferred.clamp(limits.position, limits.end)
	var clearance := Rect2(center, Vector2.ZERO).grow(radius + 3.0)
	if not occupied.any(func(other: Rect2) -> bool: return other.intersects(clearance)):
		return center
	var distances := [16.0, 27.0, 40.0, 74.0, 106.0] if radius < PIN_RADIUS else [40.0, 74.0, 106.0]
	for distance: float in distances:
		for i in 8:
			var offset := Vector2.UP.rotated(i * TAU / 8) * distance
			var candidate := (center + offset).clamp(limits.position, limits.end)
			var box := Rect2(candidate, Vector2.ZERO).grow(radius + 3.0)
			if not occupied.any(func(other: Rect2) -> bool: return other.intersects(box)):
				return candidate
	return center

func detail_pin_at(point: Vector2) -> String:
	if game.state != game.State.WORLD_MAP or not detail or not compositor.kind.is_empty() or drag_anchor.is_finite() or game.pad.active or game.view.keyboard_focus or not DETAIL_VIEW.has_point(point):
		return ""
	for key: String in detail_pins:
		var center: Vector2 = detail_pins[key].center
		var hit_radius: float = detail_pins[key].radius + 2.0
		if center.distance_squared_to(point) <= hit_radius * hit_radius:
			return key
	return ""

func draw_detail_pin(key: String, site: Dictionary, pin: Dictionary, hovered: bool) -> void:
	var center: Vector2 = pin.center
	var ink := Color("843d26") if hovered else Color("604329")
	if hovered:
		ui.draw_circle(center, pin.radius + 3.0, Color("ffecac"), true, -1, true)
		ui.draw_arc(center, pin.radius + 3.0, 0, TAU, 48, ink, 1.5, true)
	if pin.compact:
		draw_site_accent(center, pin.ink, pin.quest)
		return
	if pin.face != null:
		var stamp := motion(arrival + .24, .34)
		if stamp > 0.0:
			draw_face(center, 30.0 * (1.0 + .26 * (1.0 - stamp)), pin.face, false)
	else:
		ui.draw_circle(center + Vector2(0, 1), PIN_RADIUS + 1.0, Color("46332380"), true, -1, true)
		ui.draw_circle(center, PIN_RADIUS, ink, true, -1, true)
		ui.draw_circle(center, PIN_RADIUS - 1.7, Color("ffedbd") if hovered else Color("f9e5be"), true, -1, true)
		var label := SiteNotes.badge(key, site) if pin.person.is_empty() else String(pin.person).left(2)
		ui.centered(label, Rect2(center, Vector2.ZERO).grow(PIN_RADIUS), 13, ink, true)
	draw_site_accent(center + Vector2(11, -12), pin.ink, pin.quest)

func draw_site_accent(at: Vector2, ink: Color, quest: bool) -> void:
	if ink.a == 0.0 and not quest:
		return
	var limits := DETAIL_VIEW.grow(-8.0)
	at = at.clamp(limits.position, limits.end)
	var breath := .5 if game.dialogue.reduced_motion else .5 + .5 * sin(game.clock * TAU / 3.6)
	var radius := 6.0 + breath * .9
	var opacity := .20 + breath * .09
	if ink.a > 0.0:
		ui.draw_circle(at, radius, Color(ink, opacity), true, -1, true)
		var paper := Color("fff0d2")
		ui.draw_circle(at, 5.0, paper, true, -1, true)
		if ink == SiteNotes.SHOP_INK:
			ui.draw_polyline(PackedVector2Array([at + Vector2(-3, 3.5), at + Vector2(-3, -1.5),
				at + Vector2(0, -3.5), at + Vector2(3, -1.5), at + Vector2(3, 3.5)]), ink, 1.7, true)
			ui.draw_line(at + Vector2(-4, 3.5), at + Vector2(4, 3.5), ink, 1.3, true)
		elif ink == SiteNotes.SPRING_INK:
			ui.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -4.4), at + Vector2(3.4, .7),
				at + Vector2(2.6, 3), at + Vector2(0, 4.0), at + Vector2(-2.6, 3), at + Vector2(-3.4, .7)]), ink)
			ui.draw_circle(at + Vector2(-.7, 1.1), 1.0, paper, true, -1, true)
		else:
			ui.draw_arc(at, 3.6, 0, TAU, 24, ink, 1.5, true)
			ui.draw_circle(at, 1.35, ink, true, -1, true)
	if quest:
		if ink.a > 0.0:
			at = (at + Vector2(6, -4)).clamp(limits.position, limits.end)
		ui.draw_circle(at, radius, Color(SiteNotes.QUEST_INK, opacity), true, -1, true)
		ui.draw_colored_polygon(PackedVector2Array([at + Vector2.UP * 4.4, at + Vector2.RIGHT * 3.5,
			at + Vector2.DOWN * 4.4, at + Vector2.LEFT * 3.5]), SiteNotes.QUEST_INK)
		ui.draw_circle(at, 1.0, Color("fff0d2"), true, -1, true)

func draw_site_note(id: String, key: String, site: Dictionary, pin: Dictionary) -> void:
	var title: String = site.name
	var category := "特殊地点"
	if not pin.person.is_empty():
		category = "当地人物"
		if pin.person != title:
			title = "%s · %s" % [pin.person, title]
	elif key in Graph.Rooms.BOOKS:
		category = "可翻阅的记录"
	var body := SiteNotes.description(id, key, site)
	if key == World.WAYPOINT_SITE:
		category = "传送圈"
		body = "已登记。可在实地使用传送圈，前往已登记的目的地。" if id in game.active_waypoints else "尚未登记。到传送圈旁互动，即可登记这个目的地。"
	elif site.get("room", "") == Graph.Rooms.STORE:
		category = "商店入口"
		body = "从这里进入归档杂货铺，在柜台可以交易和招募伙伴。"
	elif key in World.SHOPS:
		category = "商店"
	elif key == World.ECHO_SPRING_SITE and id in game.echo_springs_used:
		body = "你已在这里为伙伴取过水。泉眼里只剩浅水，这一处的泉水已经用尽。"
	if pin.quest:
		category += " · 任务点"
	var width := 246.0
	var size := Vector2(width + 28, 63 + ceilf(ui.paragraph(body, width, 15).get_size().y))
	var center: Vector2 = pin.center
	var edge := DETAIL_VIEW.grow(-5)
	var pos := center + Vector2(PIN_RADIUS + 10, -29)
	if pos.x + size.x > edge.end.x:
		pos.x = center.x - PIN_RADIUS - 10 - size.x
	pos = pos.clamp(edge.position, edge.end - size)
	var card := Rect2(pos, size)
	ui.draw_rect(Rect2(pos + Vector2(2, 3), size), Color("3b2d264a"))
	ui.panel(card, Color("fff0d2"), Color("855b3c"))
	ui.write("%s · %s" % [Graph.title(id), category], pos + Vector2(14, 7), 12, Color("805e42"))
	ui.write(title, pos + Vector2(14, 23), ui.fitted_font_size(title, width, 19, true), UI.TEXT, true)
	ui.draw_line(pos + Vector2(14, 49), pos + Vector2(size.x - 14, 49), Color("c4a478"))
	ui.text_block(body, pos + Vector2(14, 54), width, 15, Color("4d382c"))

func draw_face(center: Vector2, side: float, face: Texture2D, current: bool) -> void:
	var ink := Color("9a432d") if current else Color("6e5841")
	ui.draw_circle(center, side * .55, ink, true, -1, true)
	ui.draw_circle(center, side * .5, Color("faedc9"), true, -1, true)
	ui.draw_texture_rect(face, Rect2(center - Vector2.ONE * side * .5, Vector2.ONE * side), false)

func current_pet() -> Texture2D:
	var member: Dictionary = game.active_member()
	if member.is_empty():
		return null
	var key := "%s/%d" % [member.id, int(member.awakened)]
	if not pet_heads.has(key):
		if member.id == "moss" and not member.awakened:
			pet_heads[key] = art("heads/moss.png")
		else:
			var sheet: Texture2D = game.view.creature_atlas(member.id, member.awakened)
			var neutral := sheet.get_image().get_region(Rect2i(Vector2i.ZERO, FieldArt.PET_CELL))
			var silhouette := neutral.get_used_rect()
			silhouette.size.y = maxi(1, roundi(silhouette.size.y * .68))
			pet_heads[key] = ImageTexture.create_from_image(neutral.get_region(silhouette)) if silhouette.size.x > 0 else null
	return pet_heads[key]

func draw_player(foot: Vector2) -> Rect2:
	if not DETAIL_VIEW.has_point(foot):
		return Rect2()
	foot = foot.clamp(DETAIL_VIEW.position + Vector2(38, 50), DETAIL_VIEW.end - Vector2(42, 8))
	var hero := art("heads/hero.png")
	if hero == null:
		return Rect2()
	var bounds := Rect2(foot - Vector2(33, 44), Vector2(74, 73))
	var stamp := motion(arrival + .25, .36)
	var scale_factor := 1.0 + (1.0 - stamp) * .32 - sin(stamp * PI) * .075
	if stamp < .005: return bounds
	var center := foot - Vector2(0, 19)
	var pulse := 0.0 if game.dialogue.reduced_motion else fmod(maxf(0, game.clock - arrival), 2.7) / 2.7
	if pulse > 0:
		ui.draw_arc(foot, 3.0 + pulse * 13, 0, TAU, 32, Color(.65,.24,.15,(1.0-pulse)*.6), 1.4, true)
	ui.draw_line(center, foot + Vector2(0, 4), Color("782d20"), 2.0, true)
	draw_face(center, 46.0 * scale_factor, hero, true)
	var pet := current_pet()
	if pet != null:
		var bob := 0.0 if game.dialogue.reduced_motion else sin((game.clock - arrival) * 2.15) * 1.8
		draw_face(center + Vector2(25, 12 + bob), 23.0 * scale_factor, pet, false)
	var label := Rect2(Vector2(foot.x - 32, minf(foot.y + 8, DETAIL_VIEW.end.y - 22)), Vector2(64, 20))
	ui.panel(label, Color("f8e5c4"), Color("9d583c"))
	ui.centered("你在这里", label, 12, Color("8c432c"), true)
	return bounds

func draw_routes(id: String, links: Array[Dictionary], points: Dictionary, facility_inks: Dictionary) -> Array[Rect2]:
	var occupied: Array[Rect2] = []
	var marked_sources := {}
	for index in links.size():
		var edge: Dictionary = links[index]
		var tint := MIRROR_INK if edge.type == "mirror" else UI.TEXT
		var prefix: String = (GATE_MARKS.get(edge.label, edge.label) as String) if edge.type == "road" else edge.label
		if edge.type == "expedition":
			var side := detail_relative(edge.position, id) - Vector2(.5, .5)
			prefix = ("←" if side.x < 0.0 else "→") if absf(side.x) > absf(side.y) else ("↑" if side.y < 0.0 else "↓")
		var label := "%s %s" % [prefix, Graph.title(edge.id)]
		var width: float = ui.font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 16
		var screen := detail_point(edge.position, id)
		if edge.type != "road" and edge.type != "exit" and not DETAIL_VIEW.has_point(screen):
			continue
		screen.y += 10.0 if edge.type == "exit" else -11.0
		var margin := Vector2(width * .5 + 4, 15)
		var minimum := DETAIL_VIEW.position + margin
		var maximum := DETAIL_VIEW.end - margin
		var center := screen.clamp(minimum, maximum)
		if edge.type == "road":
			var direction: Vector2 = edge.direction
			if direction.x != 0:
				center.x = minimum.x if direction.x < 0 else maximum.x
			else:
				center.y = minimum.y if direction.y < 0 else maximum.y
		var preferred := Rect2(center - Vector2(width * .5, 12), Vector2(width, 25))
		var axis := Vector2.RIGHT if edge.type == "road" and edge.direction.y != 0 else Vector2.DOWN
		var rect := open_badge_position(preferred, occupied, axis)
		if rect.position != preferred.position:
			ui.draw_line(center, rect.get_center(), Color(tint, .60), 1.0, true)
		occupied.append(rect)
		map_button(rect, label, "world_neighbor", index, false, tint)
		var site: Dictionary = points.get(edge.source, {})
		if edge.source not in marked_sources and not site.get("actor", false) and Graph.resident_name(id, edge.source).is_empty():
			draw_site_accent(rect.position + Vector2(3, 3), facility_inks.get(edge.source, Color.TRANSPARENT), detail_quests.has(edge.source))
			marked_sources[edge.source] = true
	return occupied

func open_badge_position(preferred: Rect2, occupied: Array[Rect2], axis: Vector2) -> Rect2:
	var stride := preferred.size.dot(axis) + 5.0
	for row in [0, -1, 1, -2, 2, -3, 3]:
		var candidate := Rect2(preferred.position + axis * stride * row, preferred.size)
		if DETAIL_VIEW.encloses(candidate) and not occupied.any(func(other: Rect2) -> bool: return other.grow(2).intersects(candidate)):
			return candidate
	return preferred

func draw_field_notes(id: String, people: PackedStringArray, places: PackedStringArray) -> void:
	var side := Vector2(151, 80)
	var caption := Graph.region(id)
	if Graph.parent_map(id) != id:
		caption += "  ·  " + Graph.title(Graph.parent_map(id))
	ui.write(caption, side, 16, UI.MUTED, true)
	ui.draw_line(side + Vector2(0, 88), side + Vector2(246, 88), Color("b6956d"))
	var fauna := Graph.inhabitants(id)
	var species := "无野外巡游记录" if fauna.is_empty() else "、".join(fauna)
	var y := draw_note("怪物出没", species, side + Vector2(0, 109), 0)
	y = draw_note("特殊地点", listed(places), Vector2(side.x, y), 1)
	draw_note("当地人物", listed(people), Vector2(side.x, y), 2)

func draw_note(key: String, text: String, at: Vector2, order: int) -> float:
	var next := at.y + maxf(93.0, 54.0 + ui.paragraph(text, 255, 15).get_size().y)
	var show := motion(arrival + order * .065, .38)
	at.y += (1.0 - show) * 10
	if brush != null:
		ui.draw_string(brush, at + Vector2(0, 23), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color(UI.TEXT, show))
	else:
		ui.write(key, at, 22, Color(UI.TEXT, show), true)
	ui.text_block(text, at + Vector2(0, 33), 255, 15, Color(UI.MUTED, show))
	return next

func listed(names: PackedStringArray) -> String:
	if names.is_empty():
		return "暂无记录"
	var excerpt := "、".join(names.slice(0, mini(names.size(), 8)))
	return excerpt + " 等 %d 项" % names.size() if names.size() > 8 else excerpt
