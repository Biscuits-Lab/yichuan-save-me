extends RefCounted

const UI = preload("res://scripts/tideward_ui.gd")
const World = preload("res://scripts/tideward_world.gd")
const Glass = preload("res://scripts/tideward_waypoint_glass.gd")
const FRAME = preload("res://assets/generated/tideward/waypoint-mirror-frame.png")
const FRAME_REGION := Rect2(100, 24, 1048, 1130)
const FRAME_CENTER := Vector2(624, 548)
const RIM_DIAMETER := 1040.0
const GLASS_DIAMETER := 932.0
const ROWS_PER_PAGE := 7
const SELECTED_PAPER := Color("31675f")

var ui: Node2D
var game: Node
var glass: Glass

func _init(surface: Node2D) -> void:
	ui = surface
	game = ui.game
	glass = Glass.new(ui)

func refresh() -> void:
	glass.refresh()

func draw() -> void:
	var routes: Array[String] = game.waypoint_destinations()
	var has_routes := not routes.is_empty()
	var selected := clampi(game.waypoint_selection, 0, maxi(0, routes.size() - 1))
	var map_id: String = routes[selected] if has_routes else game.location
	var picker: bool = has_routes and game.waypoint_picker_open
	var screen: Rect2 = ui.scene_bounds
	var scale := minf(screen.size.x / UI.SCREEN.size.x, screen.size.y / UI.SCREEN.size.y)
	var diameter := floorf(minf(screen.size.x * 0.40, screen.size.y * 0.76))
	var center := screen.position + screen.size * Vector2(0.35 if picker else 0.32, 0.413)
	var border_scale := diameter / RIM_DIAMETER
	var frame := Rect2(center + (FRAME_REGION.position - FRAME_CENTER) * border_scale, FRAME_REGION.size * border_scale)
	var lens_size := Vector2.ONE * GLASS_DIAMETER * border_scale
	var aperture := Rect2(center - lens_size * 0.5, lens_size)

	ui.draw_texture_rect(glass.texture_for(map_id, not game.dialogue.reduced_motion), aperture, false)
	ui.draw_texture_rect_region(FRAME, frame, FRAME_REGION)
	var hint := Rect2(aperture.position.x, center.y + lens_size.y * 0.25, lens_size.x, 35 * scale)
	if has_routes:
		var label := "收起选图" if picker else ("选择地图" if game.pad.active else "点击镜面选图")
		ui.button_text(hint, label, game.pad.key("X", "E"), UI.BRIGHT, true)
		ui.register(aperture, "waypoint_picker", 0, false, true)
	else:
		ui.centered("传送点已激活", hint, roundi(20 * scale), UI.BRIGHT, true)
		ui.centered("再激活一处就能往返", Rect2(hint.position + Vector2(0, 29 * scale), hint.size), roundi(14 * scale), UI.BRIGHT)

	var arrow_size := Vector2.ONE * 53.0 * scale
	var arrow_offset := diameter * 0.5 + arrow_size.x * 0.5 + 13.0 * scale
	if routes.size() > 1:
		for step in [-1, 1]:
			draw_arrow(Rect2(center + Vector2(step * arrow_offset, 0) - arrow_size * 0.5, arrow_size), step)
	var origin_bottom := draw_origin(screen, has_routes, scale)
	draw_destination(map_id, frame, screen, has_routes, picker, scale)
	if picker:
		draw_picker(routes, selected, center + Vector2(arrow_offset + arrow_size.x * 0.5, 0), screen, origin_bottom, scale)
	else:
		var card := Rect2(screen.position + screen.size * Vector2(0.625, 0.28), Vector2(402, 279) * scale)
		ui.recovery_panel.draw_waypoint_card(card, scale, not has_routes)
	ui.close_button(Rect2(screen.position + Vector2(22, 22) * scale, Vector2(108, 37) * scale), "返回")

func draw_arrow(rect: Rect2, step: int) -> void:
	ui.hud_plate(rect, false, ui.hovered(rect))
	var middle := rect.get_center()
	var step_size := rect.size.x * 0.14
	var stroke := PackedVector2Array([
		middle + Vector2(-step * step_size * 0.5, -step_size),
		middle + Vector2(step * step_size * 0.65, 0),
		middle + Vector2(-step * step_size * 0.5, step_size),
	])
	ui.draw_polyline(stroke, UI.BRIGHT, maxf(2.0, rect.size.x / 14.0), true)
	ui.register(rect, "waypoint_cycle", step, false)

func draw_origin(screen: Rect2, show_residents: bool, scale: float) -> float:
	var width := 265.0 * scale
	var padding := 12.0 * scale
	var heading := 38.0 * scale
	var caption: TextParagraph
	if show_residents:
		caption = ui.paragraph(residents(game.location, width - padding * 2, roundi(13 * scale)), width - padding * 2, roundi(13 * scale))
	var height := heading + (caption.get_size().y + 10.0 * scale if caption != null else 0.0)
	var rect := Rect2(screen.end.x - width - 22.0 * scale, screen.position.y + 22.0 * scale, width, ceilf(height))
	ui.hud_plate(rect, true)
	ui.write("当前位置 · " + World.LOCATIONS[game.location].name, rect.position + Vector2(padding, 7.0 * scale), roundi(17 * scale), UI.TEXT, true)
	if caption != null:
		caption.draw(ui.get_canvas_item(), rect.position + Vector2(padding, heading), UI.MUTED)
	return rect.end.y

func draw_destination(map_id: String, frame: Rect2, screen: Rect2, can_travel: bool, picker: bool, scale: float) -> void:
	var width := 298.0 * scale
	var padding := 14.0 * scale
	var font_size := roundi(15 * scale)
	var detail: TextParagraph = ui.paragraph(residents(map_id, width - padding * 2, font_size), width - padding * 2, font_size)
	var heading := 38.0 * scale
	var height := ceilf(heading + detail.get_size().y + 12 * scale)
	var action_width := 143.0 * scale if can_travel else 0.0
	var gap := 12.0 * scale if can_travel else 0.0
	var group_width := width + action_width + gap
	var top := minf(frame.end.y - 31.0 * scale, screen.end.y - height - 22.0 * scale)
	var rect := Rect2(frame.get_center().x - group_width * 0.5, top, width, height)
	ui.hud_plate(rect, true)
	ui.write(World.LOCATIONS[map_id].name, rect.position + Vector2(padding, 1.0 * scale), roundi(25 * scale), UI.TEXT, true)
	detail.draw(ui.get_canvas_item(), rect.position + Vector2(padding, heading), UI.MUTED)
	if can_travel:
		var button_size := Vector2(action_width, 48.0 * scale)
		var button := Rect2(Vector2(rect.end.x + gap, rect.get_center().y - button_size.y * 0.5), button_size)
		ui.hud_plate(button, false, ui.hovered(button))
		ui.button_text(button, "传送", game.pad.key("A", "Enter"), UI.BRIGHT, true)
		ui.register(button, "waypoint_travel", 0, not picker)

func draw_picker(routes: Array[String], selected: int, anchor: Vector2, screen: Rect2, origin_bottom: float, scale: float) -> void:
	var width := 338.0 * scale
	var margin := 13.0 * scale
	var heading := 53.0 * scale
	var min_y := origin_bottom + 16.0 * scale
	var bottom := screen.end.y - 24.0 * scale
	var page := floori(float(selected) / ROWS_PER_PAGE)
	var start := page * ROWS_PER_PAGE
	var count := mini(ROWS_PER_PAGE,routes.size()-start)
	var row_height := floorf(minf(78.0 * scale, (bottom - min_y - heading - margin) / count))
	var height := heading + count * row_height + margin
	var top := clampf(anchor.y - height * 0.44, min_y, bottom - height)
	var left := minf(anchor.x + 18.0 * scale, screen.end.x - 22.0 * scale - width)
	var rect := Rect2(left, top, width, height)
	ui.paper_sheet(rect)
	ui.write("选择地图", rect.position + Vector2(margin, 7.0 * scale), roundi(24 * scale), UI.TEXT, true)
	ui.draw_line(rect.position + Vector2(margin, heading - 8.0 * scale), Vector2(rect.end.x - margin, rect.position.y + heading - 8.0 * scale), UI.LINE)
	if routes.size()>ROWS_PER_PAGE:
		var pages:=ceili(float(routes.size())/ROWS_PER_PAGE)
		ui.centered("%d / %d" % [page+1,pages],Rect2(rect.position+Vector2(width-145*scale,6*scale),Vector2(85,31)*scale),roundi(17*scale),UI.TEXT)
		for direction in [-1,1]:
			var arrow:=Rect2(rect.position+Vector2(width-(177 if direction<0 else 51)*scale,7*scale),Vector2(37,31)*scale)
			ui.panel(arrow,UI.PANEL,UI.LINE)
			ui.centered("‹" if direction<0 else "›",arrow,roundi(22*scale),UI.TEXT)
			ui.register(arrow,"waypoint_page",direction,false)
	for i in range(start, start+count):
		var row := Rect2(rect.position + Vector2(margin, heading + (i-start) * row_height), Vector2(width - margin * 2, row_height - 5.0 * scale))
		var current := i == selected
		var fill := SELECTED_PAPER if current else (UI.INSET if ui.hovered(row) else UI.PANEL)
		ui.panel(row, fill, SELECTED_PAPER.darkened(0.25) if current else UI.LINE)
		var icon_size := Vector2.ONE * minf(row.size.y - 10.0 * scale, 56.0 * scale)
		var icon := Rect2(Vector2(row.position.x + 9.0 * scale, row.get_center().y - icon_size.y * 0.5), icon_size)
		ui.draw_texture_rect(glass.icon_for(routes[i]), icon, false)
		ui.draw_arc(icon.get_center(), icon_size.x * 0.5, 0.0, TAU, 40, UI.ART_EDGE, 1.0, true)
		var label := Rect2(icon.end.x + 12.0 * scale, row.position.y, row.end.x - icon.end.x - 20.0 * scale, row.size.y)
		var text_color := UI.BRIGHT if current else UI.TEXT
		ui.centered(World.LOCATIONS[routes[i]].name, label, roundi(19 * scale), text_color, true)
		ui.register(row, "waypoint_destination", i, current)

func residents(map_id: String, width: float, font_size: int) -> String:
	var groups := World.map_residents(map_id)
	if groups.is_empty():
		return "暂无常驻人物"
	var lines := PackedStringArray()
	for area: String in groups:
		var names: PackedStringArray = groups[area]
		if not area.is_empty():
			lines.append("%s · %s" % ["、".join(names), area])
			continue
		var line := ""
		for name in names:
			var joined := name if line.is_empty() else "%s、%s" % [line, name]
			if not line.is_empty() and ui.font.get_string_size(joined, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
				lines.append(line)
				line = name
			else:
				line = joined
		lines.append(line)
	return "\n".join(lines)
