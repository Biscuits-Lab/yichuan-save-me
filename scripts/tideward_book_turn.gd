extends RefCounted

enum Motion { NONE, SPREAD, RIGHT_PAGE, OPEN_COVER, CLOSE_COVER, OPEN_INSERT, CLOSE_INSERT }

const DURATION := 0.56
const INDEX_TIME := 0.32
const COVER_TIME := 0.66
const INSERT_TIME := 0.36
# The seam and printable paper area in the open ledger illustration.
const SPINE := 627.0
const PAGE_WIDTH := 470.0
const CAPTURE := Rect2(157, 70, 940, 507)
const FRAME_SIZE := Vector2(1280, 720)
const STRIPS := 36
const SHADE := Color("563521")

class PageInk extends "res://scripts/tideward_ui.gd":
	func _ready() -> void:
		texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST

	func hovered(_rect: Rect2) -> bool:
		return false

	func register(_rect: Rect2, _action: String, _index: int, _primary: bool, _circular: bool = false) -> void:
		pass

var surface: Node2D
var game: Node
var viewport: SubViewport
var ink: PageInk
var motion := Motion.NONE
var started := -INF
var duration := DURATION
var painter: Callable

func _init(view: Node2D) -> void:
	surface = view
	game = surface.game

func begin(kind: Motion, length: float, paint: Callable) -> bool:
	if game.dialogue.reduced_motion or DisplayServer.get_name() == "headless":
		return false
	stop()
	if viewport == null:
		viewport = SubViewport.new()
		viewport.size = Vector2i(FRAME_SIZE)
		viewport.disable_3d = true
		viewport.gui_disable_input = true
		viewport.transparent_bg = true
		viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
		ink = PageInk.new()
		ink.game = game
		ink.font = surface.font
		ink.bold = surface.bold
		ink.draw.connect(paint_texture)
		viewport.add_child(ink)
		surface.add_child(viewport)
	motion = kind
	duration = length
	painter = paint
	started = INF
	ink.queue_redraw()
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	RenderingServer.frame_post_draw.connect(capture_rendered, CONNECT_ONE_SHOT)
	return true

func paint_texture() -> void:
	if painter.is_valid():
		ink.frame_ink = surface.frame_ink
		ink.frame_trim = surface.frame_trim
		painter.call(ink)

func stop() -> void:
	motion = Motion.NONE
	started = -INF
	painter = Callable()
	if RenderingServer.frame_post_draw.is_connected(capture_rendered):
		RenderingServer.frame_post_draw.disconnect(capture_rendered)

func capture_rendered() -> void:
	started = game.clock

func playing() -> bool:
	return motion != Motion.NONE and game.clock < started + duration and not game.dialogue.reduced_motion

func captured() -> bool:
	return started != INF

func progress() -> float:
	return clampf((game.clock - started) / duration, 0.0, 1.0)

func draw_spread(forward: bool) -> void:
	var t := smoothstep(0.0, 1.0, progress())
	var angle := PI * (t if forward else 1.0 - t)
	draw_leaf(angle, sin(angle) * (0.90 if forward else -0.90))

func draw_right_page(forward: bool) -> void:
	var t := smoothstep(0.0, 1.0, progress())
	var lift := t if forward else 1.0 - t
	draw_leaf(PI * 0.5 * lift, 0.40 * sin(PI * lift))

func draw_leaf(angle: float, curl: float) -> void:
	var lift := sin(angle)
	var top := PackedVector2Array()
	var bottom := PackedVector2Array()
	var page_offset := Vector2.ZERO
	# Integrate the angle along the sheet to keep its length while the free edge curls.
	for i in range(STRIPS + 1):
		var u := float(i) / STRIPS
		if i > 0:
			var tangent := angle + curl * (u - 0.5 / STRIPS - 0.20)
			page_offset += Vector2.from_angle(tangent) * (PAGE_WIDTH / STRIPS)
		var height := page_offset.y
		var x := SPINE + page_offset.x / (1.0 - 0.00022 * height)
		top.append(Vector2(x, page_top(u) - 0.134 * height))
		bottom.append(Vector2(x, page_bottom(u) - 0.026 * height))
	draw_shadow(top[-1].x, lift)
	var texture := viewport.get_texture()
	# The raised edge is nearest the viewer. Paint outward from the spine.
	for i in range(STRIPS):
		var width := top[i + 1].x - top[i].x
		if absf(width) < 0.15:
			continue
		var u0 := float(i) / STRIPS
		var u1 := float(i + 1) / STRIPS
		var face := signf(width)
		var tone := Color.WHITE.lerp(Color("a7764d"), lift * (0.23 + 0.25 * u0))
		surface.draw_polygon(PackedVector2Array([top[i], top[i + 1], bottom[i + 1], bottom[i]]), PackedColorArray([tone]), PackedVector2Array([
			page_uv(u0, page_top(u0), face), page_uv(u1, page_top(u1), face),
			page_uv(u1, page_bottom(u1), face), page_uv(u0, page_bottom(u0), face),
		]), texture)
	surface.draw_line(top[-1], bottom[-1], Color("9a6335", 0.53 * lift), 2.0, true)

func cover_amount() -> float:
	return progress() if motion == Motion.CLOSE_COVER else 1.0 - progress()

func draw_cover(book: Rect2, cover: Texture2D, crop: Rect2, dock: Rect2, amount: float) -> void:
	const HINGE_PHASE := 0.61
	var closed := Rect2(SPINE, book.position.y, book.end.x - SPINE, book.size.y)
	if amount >= HINGE_PHASE:
		var flight := smoothstep(HINGE_PHASE, 1.0, amount)
		var size := closed.size.lerp(dock.size, flight)
		var center := closed.get_center().lerp(dock.get_center(), flight) + Vector2(0, -40 * sin(PI * flight))
		var rect := Rect2(center - size / 2.0, size)
		surface.draw_texture_rect_region(cover, Rect2(rect.position + Vector2(2, 5), size), crop, Color("22140d88"))
		surface.draw_texture_rect_region(cover, rect, crop)
		return
	var fold := smoothstep(0.0, HINGE_PHASE, amount)
	var angle := PI * fold
	var facing := cos(angle)
	var lift := sin(angle)
	var texture := viewport.get_texture()
	var bottom := book.end.y
	var top := book.position.y
	surface.draw_texture_rect_region(texture, closed, closed, Color(1, 1, 1, 1.0 - smoothstep(0.72, 1.0, fold)))
	if absf(facing) < 0.003:
		return
	var inside := facing > 0.0
	var width := SPINE - book.position.x if inside else closed.size.x
	var tip := SPINE - width * facing * (1.0 + 0.08 * lift)
	var points := PackedVector2Array([
		Vector2(tip, top - 42.0 * lift), Vector2(SPINE, top),
		Vector2(SPINE, bottom), Vector2(tip, bottom - 11.0 * lift),
	])
	if inside:
		var left := Rect2(book.position, Vector2(width, book.size.y))
		textured_quad(points, left, FRAME_SIZE, texture, Color.WHITE.lerp(SHADE, 0.22 * lift))
	else:
		draw_shadow(tip, lift)
		var front := PackedVector2Array([points[1], points[0], points[3], points[2]])
		textured_quad(front, crop, cover.get_size(), cover, Color.WHITE.lerp(SHADE, 0.18 * lift))

func draw_insert(paper: Rect2) -> void:
	var t := progress() if motion == Motion.OPEN_INSERT else 1.0 - progress()
	var first := smoothstep(0.0, 0.68, t)
	var second := smoothstep(0.22, 1.0, t)
	var top := paper.position.y + 18.0 * (1.0 - first)
	var crease := top + paper.size.y * 0.53 * first
	var bottom := crease + paper.size.y * 0.47 * second
	var left := paper.position.x + 51.0 * (1.0 - first)
	var right := paper.end.x - 51.0 * (1.0 - first)
	var middle_y := paper.position.y + paper.size.y * 0.53
	var texture := viewport.get_texture()
	if crease - top >= 0.5:
		var upper := Rect2(paper.position, Vector2(paper.size.x, middle_y - paper.position.y))
		textured_quad(PackedVector2Array([Vector2(left + 14.0 * (1.0 - first), top), Vector2(right - 14.0 * (1.0 - first), top),
			Vector2(right, crease), Vector2(left, crease)]), upper, FRAME_SIZE, texture, Color.WHITE.lerp(SHADE, 0.17 * (1.0 - first)))
	if bottom - crease >= 0.5:
		var lower := Rect2(paper.position.x, middle_y, paper.size.x, paper.end.y - middle_y)
		var inset := 22.0 * (1.0 - second)
		textured_quad(PackedVector2Array([Vector2(left, crease), Vector2(right, crease),
			Vector2(right - inset, bottom), Vector2(left + inset, bottom)]), lower, FRAME_SIZE, texture, Color.WHITE.lerp(SHADE, 0.27 * (1.0 - second)))
		surface.draw_line(Vector2(left + 11, crease), Vector2(right - 11, crease), Color(SHADE, 0.29 * (1.0 - second)), 2)

func textured_quad(points: PackedVector2Array, source: Rect2, atlas_size: Vector2, texture: Texture2D, tone: Color) -> void:
	var start := source.position / atlas_size
	var finish := source.end / atlas_size
	var uv := PackedVector2Array([start, Vector2(finish.x, start.y), finish, Vector2(start.x, finish.y)])
	surface.draw_polygon(points, PackedColorArray([tone]), uv, texture)

func page_top(u: float) -> float:
	return 75.0 + 23.0 * exp(-8.0 * u) + 4.0 * pow(u, 12.0)

func page_bottom(u: float) -> float:
	return 553.0 + 19.0 * exp(-8.0 * u) - 2.0 * pow(u, 12.0)

func page_uv(u: float, y: float, face: float) -> Vector2:
	return Vector2(SPINE + face * u * PAGE_WIDTH, y) / FRAME_SIZE

func draw_shadow(tip_x: float, lift: float) -> void:
	if lift < 0.01:
		return
	var edge := clampf(tip_x + 85.0 * lift, CAPTURE.position.x, CAPTURE.end.x)
	if absf(edge - SPINE) < 1.0:
		return
	var middle := lerpf(SPINE, edge, 0.68)
	var opacity := 0.32 * lift
	shadow_band(SPINE, middle, 0.45 * opacity, opacity)
	shadow_band(middle, edge, opacity, 0.0)

func shadow_band(from: float, to: float, start_alpha: float, end_alpha: float) -> void:
	var u0 := absf(from - SPINE) / PAGE_WIDTH
	var u1 := absf(to - SPINE) / PAGE_WIDTH
	var start := Color(SHADE, start_alpha)
	var finish := Color(SHADE, end_alpha)
	surface.draw_polygon(PackedVector2Array([
		Vector2(from, page_top(u0)), Vector2(to, page_top(u1)),
		Vector2(to, page_bottom(u1)), Vector2(from, page_bottom(u0)),
	]), PackedColorArray([start, finish, finish, start]))
