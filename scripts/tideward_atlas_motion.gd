extends RefCounted

const Leaf = preload("res://scripts/tideward_atlas_leaf.gd")
const Print = preload("res://scripts/tideward_atlas_print.gd")
const SHEET := Print.SHEET
const DURATION := {"unroll": .82, "roll": .465, "enter": .505, "return": .405, "neighbor": .385}
var view: Node2D
var pages: Array[SubViewport] = []
var leaves: Array[Node2D] = []
var active := 0
var kind := ""
var started := 0.0
var origin := SHEET.get_center()
var direction := Vector2.ZERO
var passage := "road"
var closed_at := -1.0
var opened_at := 0.0
var initial_shade := 0.0
var roll_from := 1.0
var outline := PackedVector2Array()

func _init(surface: Node2D) -> void:
	view = surface
	for corner: Vector2 in Print.EDGE:
		outline.append(SHEET.position + corner * SHEET.size)

func prepare(atlas: RefCounted) -> void:
	if not pages.is_empty():
		return
	for i in 2:
		var page := SubViewport.new()
		page.name = "AtlasLeaf%d" % i
		page.transparent_bg = true
		page.disable_3d = true
		page.handle_input_locally = false
		page.size_2d_override = Vector2i(1280, 720)
		page.size_2d_override_stretch = true
		page.render_target_update_mode = SubViewport.UPDATE_DISABLED
		page.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
		view.add_child(page)
		var leaf := Leaf.new()
		leaf.game = view.game
		leaf.atlas = atlas
		var paper := Polygon2D.new()
		paper.polygon = outline
		paper.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
		page.add_child(paper)
		paper.add_child(leaf)
		pages.append(page)
		leaves.append(leaf)

func start(atlas: RefCounted, next: String, focus: Vector2, edge: Dictionary = {}) -> void:
	prepare(atlas)
	if next == "unroll":
		initial_shade = field_shade()
		opened_at = view.game.clock
		closed_at = -1.0
	if next == "roll":
		roll_from = clampf((view.game.clock - started) / .80, 0, 1) if kind == "unroll" else 1.0
	if next != "roll":
		pages[active].render_target_update_mode = SubViewport.UPDATE_DISABLED
		active = 1 - active
		atlas.ui = leaves[active]
		var scale_factor := view.get_global_transform_with_canvas().get_scale().abs()
		pages[active].size = Vector2i(Vector2(1280, 720) * scale_factor.clamp(Vector2.ONE, Vector2(2.5, 2.5)))
		pages[active].render_target_update_mode = SubViewport.UPDATE_ALWAYS
		leaves[active].queue_redraw()
	started = view.game.clock
	kind = next
	origin = focus
	direction = edge.get("direction", Vector2.ZERO)
	passage = edge.get("type", "road")

func progress() -> float:
	if kind.is_empty() or view.game.dialogue.reduced_motion:
		return 1.0
	return clampf((view.game.clock - started) / DURATION[kind], 0.0, 1.0)

# CSS cubic-bezier is specified in time (x) and value (y).
static func timing(t: float, first: Vector2, last: Vector2) -> float:
	if t <= 0.0 or t >= 1.0: return clampf(t, 0, 1)
	var low := 0.0
	var high := 1.0
	for i in 12:
		var u := (low + high) * .5
		if bezier_interpolate(0.0, first.x, last.x, 1.0, u) < t:
			low = u
		else:
			high = u
	return bezier_interpolate(0.0, first.y, last.y, 1.0, (low + high) * .5)

func field_shade() -> float:
	if closed_at < 0 or view.game.dialogue.reduced_motion: return 0.0
	return 1.0 - timing((view.game.clock - closed_at) / .28, Vector2(.25,.1), Vector2(.25,1))

func shade() -> float:
	if view.game.dialogue.reduced_motion: return 1.0
	return lerpf(initial_shade, 1.0, timing((view.game.clock - opened_at) / .28, Vector2(.25,.1), Vector2(.25,1)))

func tick() -> void:
	if kind.is_empty() or progress() < 1.0: return
	var closed := kind == "roll"
	kind = ""
	if closed:
		closed_at = view.game.clock
		pages[active].render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.game.close_menu()

func blit(texture: Texture2D, source: Rect2, dest: Rect2, clip: Rect2, alpha: float) -> void:
	if alpha <= .001: return
	var shown := dest.intersection(clip)
	if not shown.has_area(): return
	var ratio := source.size / dest.size
	var sample := Rect2(source.position + (shown.position - dest.position) * ratio, shown.size * ratio)
	view.draw_texture_rect_region(texture, shown, sample, Color(1, 1, 1, alpha))

func draw_part(page: int, rect: Rect2, scale: Vector2, pivot: Vector2, shift: Vector2, alpha: float, clip: Rect2 = SHEET) -> void:
	var dest := Rect2(pivot + (rect.position - pivot) * scale + shift, rect.size * scale)
	var unit := Vector2(pages[page].size) / Vector2(1280, 720)
	blit(pages[page].get_texture(), Rect2(rect.position * unit, rect.size * unit), dest, clip, alpha)

func draw_scroll() -> void:
	var elapsed: float = view.game.clock - started
	var closing := kind == "roll"
	# The prototype releases the input lock at 820 ms. The paper takes 800 ms
	# and its two curls have their own 840 ms animation.
	var phase := maxf(0.0, roll_from - elapsed / .48) if closing else minf(elapsed / .80, 1.0)
	var curl_phase := phase if closing else minf(elapsed / .84, 1.0)
	var a := Vector2(.42,0) if closing else Vector2(.26,.74)
	var b := Vector2(1,1) if closing else Vector2(.28,1)
	# Horizontal inset, vertical inset and sheet scale at the CSS keyframes.
	var mid := Vector3(.004, .06, .99)
	var pose: Vector3
	if phase < .65:
		pose = Vector3(.04, .488, .91).lerp(mid, timing(phase / .65, a, b))
	else:
		pose = mid.lerp(Vector3(0,0,1), timing((phase - .65) / .35, a, b))
	var center := SHEET.get_center()
	var span := SHEET.size * (Vector2.ONE - 2.0 * Vector2(pose.x, pose.y)) * pose.z
	var reveal := Rect2(center - span * .5, span)
	a = Vector2(.42,0) if closing else Vector2.ZERO
	b = Vector2(1,1) if closing else Vector2(.58,1)
	var curl := Vector2(.46,1).lerp(Vector2(.04,1), timing(curl_phase / .65, a,b))
	if curl_phase >= .91:
		curl = Vector2(.001,.5).lerp(Vector2.ZERO, timing((curl_phase - .91) / .09, a,b))
	elif curl_phase >= .65:
		curl = Vector2(.04,1).lerp(Vector2(.001,.5), timing((curl_phase - .65) / .26, a,b))
	# Ink emerges at the tangent of each curl. The outer frame and the rolls
	# have separate easing curves, so clipping to the frame alone exposes ink early.
	var ink_height := SHEET.size.y * pose.z * (1.0 - 2.0 * (curl.x + .03 * curl.y))
	var ink_span := Vector2(span.x, ink_height)
	var ink_clip := reveal.intersection(Rect2(center - ink_span * .5, ink_span))
	draw_part(active, SHEET, Vector2.ONE * pose.z, center, Vector2.ZERO, 1.0, ink_clip)
	for part in ["top_roll", "bottom_roll"]:
		var box: Rect2 = Print.RECTS[part]
		box.position.y += SHEET.size.y * curl.x * (1.0 if part == "top_roll" else -1.0)
		var dest := Rect2(center + (box.position - center) * pose.z, box.size * pose.z)
		blit(Print.INK, Print.SOURCE[part], dest, reveal, curl.y)

func draw(atlas: RefCounted) -> void:
	if pages.is_empty(): return
	leaves[active].queue_redraw()
	var t := progress()
	var still := kind.is_empty() or t >= 1.0
	if still:
		draw_part(active, SHEET, Vector2.ONE, origin, Vector2.ZERO, 1.0)
		view.buttons.append_array(leaves[active].buttons)
		atlas.draw_loupe(view, pages[active])
		return
	if kind in ["unroll", "roll"]:
		draw_scroll()
		return
	view.draw_colored_polygon(outline, atlas.PAPER)
	var old := 1 - active
	var ease_t := 1.0 - pow(1.0 - t, 2.2)
	var center := SHEET.get_center()
	if kind == "enter":
		draw_part(old, SHEET, Vector2.ONE * lerpf(1, 2.2, ease_t), origin, Vector2.ZERO, 1.0 - smoothstep(.12, .88, t))
		draw_part(active, SHEET, Vector2.ONE * lerpf(.82, 1, ease_t), center, Vector2.ZERO, smoothstep(.14, 1, t))
	elif kind == "return":
		draw_part(active, SHEET, Vector2.ONE * lerpf(1.7, 1, ease_t), origin, Vector2.ZERO, ease_t)
		draw_part(old, SHEET, Vector2.ONE * lerpf(1, .85, ease_t), center, Vector2.ZERO, 1.0 - smoothstep(0, .82, t))
	else:
		var travel := direction * Vector2(143, 76)
		var away := smoothstep(0, .36, t)
		var into := smoothstep(.26, 1, t)
		var size := Vector2.ONE
		if passage == "mirror": size.x = lerpf(1, .78, away)
		elif passage in ["door", "exit"]: size *= lerpf(1, 1.16, away)
		# The paper stays on the desk while the regional artwork passes across it.
		draw_part(active, SHEET, Vector2.ONE, center, Vector2.ZERO, 1.0)
		var plate: Rect2 = atlas.DETAIL_VIEW
		view.draw_rect(plate, atlas.PAPER)
		draw_part(old, plate, size, plate.get_center(), -travel * away, 1.0 - away, plate)
		draw_part(active, plate, Vector2.ONE, center, travel * (1.0 - into), into, plate)

