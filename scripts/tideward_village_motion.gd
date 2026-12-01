extends RefCounted

const PARCHMENT = preload("res://assets/generated/tideward/village_stationery/commission.png")
const LEDGER = preload("res://assets/generated/tideward/village_stationery/ledger.png")
const CARD_BACK = preload("res://assets/generated/tideward/village_stationery/card-back.png")
const CARD_FACE = preload("res://assets/generated/tideward/village_stationery/card-face.png")
const SEAL = preload("res://assets/generated/tideward/village_stationery/seal.png")
const COIN = preload("res://assets/generated/tideward/village_stationery/copper.png")

const INK := Color("462d21")
const FADED := Color("6c5034")
const OXBLOOD := Color("82382b")
const GARDEN := Color("405c40")
const READ_TIME := 4.20
const REWRITE_TIME := 1.05
const SETTLE_TRADE := 0.46

enum Mark { ACCEPT, PROGRESS, COMPLETE }

# Stateful presentation is scoped to one loaded adventure. These records are never saved.
var pending: Array[Dictionary] = []
var notices: Array[Dictionary] = []
var notice_time := 0.0
var receipt: Dictionary = {}
var covered_note_started := -1.0

func reset() -> void:
	pending.clear()
	notices.clear()
	notice_time = 0.0
	receipt.clear()
	covered_note_started = -1.0

func stage(mark: Mark, title: String, goal: String, previous := "", rewards := "") -> void:
	pending.append({"mark": mark, "title": title, "goal": goal, "previous": previous, "rewards": rewards})

func confirm_save(note: String, note_started: float, reward: String) -> void:
	for event in pending:
		if event.mark == Mark.COMPLETE and event.goal == note and event.rewards == reward:
			covered_note_started = note_started
	notices.append_array(pending)
	pending.clear()

func tick(delta: float) -> void:
	while not notices.is_empty():
		var duration := REWRITE_TIME if notices.front().mark == Mark.PROGRESS else READ_TIME
		if notice_time + delta < duration:
			notice_time += delta
			return
		delta -= duration - notice_time
		notices.pop_front()
		notice_time = 0.0

func record_trade(clock: float, name: String, before_coins: int, after_coins: int, before_count: int, after_count: int, crop := -1) -> void:
	receipt = {"time": clock, "name": name, "from_coins": before_coins, "coins": after_coins, "from_count": before_count, "count": after_count, "crop": crop}

func posting(game: Node) -> bool:
	return not receipt.is_empty() and not game.dialogue.reduced_motion and game.clock - float(receipt.time) < SETTLE_TRADE

static func goods_page(ui: Node2D, rect: Rect2) -> void:
	var size := LEDGER.get_size()
	ui.draw_texture_rect_region(LEDGER, rect, Rect2(size.x * 0.50, 0, size.x * 0.50, size.y * 0.94))

static func ink_action(ui: Node2D, rect: Rect2, label: String, action: String, index := 0, shortcut := "", enabled := true, primary := false) -> void:
	var words := label if shortcut.is_empty() else "%s  [%s]" % [label, shortcut]
	var ink := OXBLOOD if enabled else FADED.lightened(0.18)
	var size := 16
	while size > 12 and ui.bold.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > rect.size.x - 8:
		size -= 1
	ui.centered(words, rect, size, ink, enabled)
	if enabled:
		var width: float = minf(rect.size.x - 8, ui.bold.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 5)
		var tip := rect.get_center() + Vector2(width / 2, size * 0.75)
		ui.draw_line(tip - Vector2(width, 0), tip, Color(ink, 0.82 if ui.hovered(rect) else 0.45), 2 if ui.hovered(rect) else 1, true)
		ui.register(rect, action, index, primary)

# Both pages change on the same beat. Input always uses the authoritative stock.
func draw_receipt(ui: Node2D, rect: Rect2) -> void:
	if receipt.is_empty():
		return
	var elapsed: float = maxf(0, ui.game.clock - float(receipt.time))
	var reduced: bool = ui.game.dialogue.reduced_motion
	var entry := 1.0 if reduced else smoothstep(0.0, 0.18, elapsed)
	rect.position.y += (1.0 - entry) * 9.0
	ui.draw_texture_rect(LEDGER, rect, false)
	var left := rect.position + rect.size * Vector2(0.127, 0.17)
	var right := rect.position + rect.size * Vector2(0.56, 0.17)
	var coin_delta := int(receipt.coins) - int(receipt.from_coins)
	var item_delta := int(receipt.count) - int(receipt.from_count)
	var settled := not posting(ui.game)
	ui.write("钱袋", left, 19, FADED, true)
	ui.write(receipt.name, right, 19, INK, true)
	var row := Vector2(0, rect.size.y * 0.20)
	var qty_left: int = receipt.coins if settled else receipt.from_coins
	var qty_right: int = receipt.count if settled else receipt.from_count
	ui.write("%d 铜币" % qty_left, left + row, 25, INK, true)
	ui.write("%d 份" % qty_right, right + row, 25, INK, true)
	if settled:
		var detail := Vector2(0, rect.size.y * 0.43)
		ui.write("原有 %d　%+d" % [receipt.from_coins, coin_delta], left + detail, 15, GARDEN if coin_delta > 0 else OXBLOOD)
		ui.write("原有 %d　%+d" % [receipt.from_count, item_delta], right + detail, 15, GARDEN if item_delta > 0 else OXBLOOD)
	var flight := 1.0 if reduced else smoothstep(0.10, SETTLE_TRADE, elapsed)
	var near := rect.position + rect.size * Vector2(0.45, 0.74)
	var far := rect.position + rect.size * Vector2(0.57, 0.74)
	var coin_at := far.lerp(near, flight) if coin_delta > 0 else near.lerp(far, flight)
	coin_at.y -= sin(PI * flight) * rect.size.y * 0.20
	ui.draw_texture_rect(COIN, Rect2(coin_at - Vector2(14, 14), Vector2(28, 28)), false)

func rewrites(quest: Dictionary) -> bool:
	if notices.is_empty() or quest.is_empty():
		return false
	var event: Dictionary = notices.front()
	return event.mark == Mark.PROGRESS and event.title == quest.title and event.goal == quest.goal

func receiving(quest: Dictionary) -> bool:
	if quest.is_empty() or notices.is_empty():
		return false
	var event: Dictionary = notices.front()
	return event.mark == Mark.ACCEPT and event.title == quest.title and event.goal == quest.goal

func draw_tracker(ui: Node2D, location: String, quest: Dictionary) -> void:
	if receiving(quest):
		return
	var origin: Vector2 = ui.scene_bounds.position + Vector2(15, 13)
	var width := 326.0
	var text_width := width - 91
	var body = ui.paragraph(quest.goal, text_width, 16)
	var rewriting: bool = rewrites(quest) and not ui.game.dialogue.reduced_motion
	var content_height: float = body.get_size().y
	if rewriting:
		var previous = ui.paragraph(notices.front().previous, text_width, 16)
		content_height = maxf(content_height, previous.get_size().y)
		if notice_time < 0.34:
			body = previous
	var sheet := Rect2(origin, Vector2(width, 89 + ceilf(content_height)))
	ui.draw_texture_rect(PARCHMENT, sheet, false)
	var pos := origin + Vector2(46, 13)
	ui.write(location, pos, 15, FADED)
	ui.write(quest.title, pos + Vector2(0, 22), 19, OXBLOOD, true)
	var goal_at := pos + Vector2(0, 49)
	var ink := INK
	if rewriting and notice_time >= 0.34:
		ink = FADED.lightened(0.35).lerp(INK, smoothstep(0.34, 0.71, notice_time))
	body.draw(ui.get_canvas_item(), goal_at, ink)
	if rewriting and notice_time > 0.09 and notice_time < 0.34:
		var n := smoothstep(0.09, 0.32, notice_time)
		for i in body.get_line_count():
			var w: float = body.get_line_size(i).x
			var at := goal_at + Vector2(0, (i + 0.5) * body.get_line_size(i).y)
			ui.draw_line(at, at + Vector2(w * n, -1), OXBLOOD, 1.6, true)

func draw_notice(ui: Node2D, tracked: Dictionary) -> void:
	if notices.is_empty():
		return
	var event: Dictionary = notices.front()
	if rewrites(tracked):
		return
	var done := int(event.mark) == Mark.COMPLETE
	var progressing := int(event.mark) == Mark.PROGRESS
	var reduced: bool = ui.game.dialogue.reduced_motion
	var entry := 1.0 if reduced else smoothstep(0.0, 0.20 if done else 0.18, notice_time)
	var exit_at := REWRITE_TIME if progressing else READ_TIME
	var fade := 1.0 if reduced else 1.0 - smoothstep(exit_at - 0.25, exit_at, notice_time)
	var width: float = clampf(ui.scene_bounds.size.x * 0.42, 460.0, 555.0)
	var usable := width - (181 if done else 145)
	var line = ui.paragraph(event.goal, usable, 17)
	var reward = ui.paragraph(event.rewards, usable, 15)
	var rewarded := not str(event.rewards).is_empty()
	var height: float = 91.0 + line.get_size().y + (reward.get_size().y + 9.0 if rewarded else 0)
	var origin: Vector2 = ui.scene_bounds.position + ui.scene_bounds.size * Vector2(0.296, 0.115)
	var rect := Rect2(origin, Vector2(width, height))
	if receiving(tracked) and not reduced:
		var fold := smoothstep(READ_TIME - 0.36, READ_TIME, notice_time)
		rect.position = rect.position.lerp(ui.scene_bounds.position + Vector2(15, 13), fold)
		rect.size = rect.size.lerp(Vector2(326, 108), fold)
	var paper := rect
	paper.size.x *= lerpf(0.33, 1.0, entry)
	paper.position.x = rect.get_center().x - paper.size.x / 2
	paper.position.y -= 5 * (1.0 - entry)
	ui.draw_texture_rect(PARCHMENT, paper, false, Color(1, 1, 1, fade))
	if entry < 0.70:
		return
	var ink_alpha := fade * smoothstep(0.70, 1.0, entry)
	if receiving(tracked) and not reduced:
		ink_alpha *= 1.0 - smoothstep(READ_TIME - 0.36, READ_TIME - 0.23, notice_time)
	var pos := rect.position + Vector2(width * 0.145, 13)
	var heading := "委托办结" if done else ("目标更新" if progressing else "接取委托")
	ui.write(heading, pos, 15, Color(OXBLOOD, ink_alpha), true)
	ui.write(event.title, pos + Vector2(0, 22), 25, Color(INK, ink_alpha), true)
	line.draw(ui.get_canvas_item(), pos + Vector2(0, 56), Color(FADED, ink_alpha))
	if rewarded and (reduced or notice_time >= 0.46):
		reward.draw(ui.get_canvas_item(), pos + Vector2(0, 61 + line.get_size().y), Color(GARDEN, ink_alpha))
	if done:
		var press := 1.0 if reduced else smoothstep(0.13, 0.32, notice_time)
		var seal_size := Vector2(55, 65) * lerpf(1.30, 1.0, press)
		var seal_at := origin + Vector2(width - 78, height * 0.51 - (1.0 - press) * 12)
		ui.draw_texture_rect(SEAL, Rect2(seal_at - seal_size / 2, seal_size), false, Color(1, 1, 1, press * fade))
