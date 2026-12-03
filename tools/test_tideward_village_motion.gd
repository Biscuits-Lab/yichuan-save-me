extends SceneTree

const Run = preload("res://scripts/tideward_run.gd")
const World = preload("res://scripts/tideward_world.gd")
const Motion = preload("res://scripts/tideward_village_motion.gd")
const Data = preload("res://scripts/tideward_data.gd")

var game: Run
var path := "res://.tools/village-motion-%d.save" % Time.get_ticks_usec()
var checks := 0
var failures := 0

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(message)

func test_commissions() -> void:
	var fx := game.village_fx
	game.save_path = path.path_join("unwritable/slot")
	game.location = "archive"
	game.chapter = World.Chapter.COMPLETE
	game.switch_world("fold_archive")
	game._process(game.timer + 0.001)
	game._process(game.timer + 0.001)
	check(game.save_failed and fx.notices.is_empty() and fx.pending.size() == 1, "Unwritten handoff stays pending")
	game.save_path = path
	game.checkpoint()
	game.checkpoint()
	check(fx.notices.size() == 1 and fx.notices[0].mark == Motion.Mark.ACCEPT and fx.pending.is_empty(), "Retry publishes the saved handoff exactly once")
	game.state = Run.State.PAUSE
	game._process(4.5)
	check(fx.notice_time == 0, "Reading time pauses outside a visible field")
	game.state = Run.State.EXPLORE
	var saved := game.Save.read(path)
	game.resume_save(saved, false)
	check(fx.notices.is_empty() and fx.pending.is_empty(), "Resume does not announce the current chapter")

	game.location = "forest"
	game.chapter = World.Chapter.FOREST
	game.bag.supply = Data.MAX_STACK
	game.bag.level = Data.MAX_STACK - 1
	game.coins = Data.MAX_COINS - 4
	game.state = Run.State.BATTLE
	var reward := game.complete_chapter(World.QUEST[game.chapter].win)
	game.checkpoint()
	check(fx.notices.is_empty() and fx.pending.size() == 1, "Story victory waits for the real post-battle write")
	game.end_battle(game.note, "", reward)
	check(fx.notices.is_empty() and game.state == Run.State.BATTLE_CLOSING, "The result stays pending while the battle is still visible")
	game._process(game.timer + 0.001)
	game._process(game.timer + 0.001)
	check(fx.notices.size() == 1 and fx.notices[0].mark == Motion.Mark.COMPLETE, "Returning to the field publishes completion")
	check(fx.notices[0].rewards == reward and reward.contains("4 铜币") and not reward.contains("药剂") and reward.contains("升级卷轴 ×1"), "Completion prints only delivered rewards")
	fx.tick(Motion.READ_TIME + 0.001)
	check(fx.notices.is_empty(), "Paper retires after its reading time")

	game.location = "relay"
	var previous := World.Chronicle.objective("relay", game.chronicle)
	game.interact_in_field("coolant_valve")
	check(fx.notices.size() == 1 and fx.rewrites(World.Chronicle.objective("relay", game.chronicle)), "Same commission changes its tracked goal")
	check(fx.notices[0].previous == previous.goal and fx.notices[0].rewards.is_empty(), "Valve step retains the old line for strike-through")
	game.interact_in_field("coolant_valve")
	check(fx.notices.size() == 1, "A repeat interaction adds no update")

func test_counters() -> void:
	var fx := game.village_fx
	game.location = "village"
	game.room_id = game.Rooms.STORE
	var bounds: Rect2 = World.layout(game.location, game.room_id).elements[game.ShopCounter.ELEMENT].bounds
	var counter = game.view.shop_counter
	var old_blend: float = counter.blend
	counter.blend = 0.0
	var field_book: Rect2 = counter.ledger_rect(bounds.size.x)
	check(is_equal_approx(field_book.size.x * bounds.size.x, 15.0), "The field ledger fits in the character's hands")
	counter.blend = 0.5
	check(counter.ledger_rect(bounds.size.x).is_equal_approx(counter.BOOK), "The drawn ledger reaches reading size when the controls appear")
	counter.blend = old_blend
	game.player = Vector2(bounds.end.x - 20, bounds.end.y + 18)
	check(World.walkable(game.location, game.player, game.room_id) and game.interaction() == "merchant", "Shopkeeper can serve a walkable position at the customer edge")
	game.player.y += Data.INTERACT_DISTANCE + 12
	check(game.interaction() != "merchant", "The counter does not capture interaction beyond its physical reach")
	game.coins = 24
	game.bag.ball = 2
	game.player.y -= Data.INTERACT_DISTANCE + 12
	var pool_before: Dictionary = game.draw_pool()
	game.interact()
	game._process(0.95)
	game.open_draw()
	check(game.state == Run.State.DRAW and not game.view.shop_counter.serving(), "Recruitment has its own screen")
	check(game.draw_pool() == pool_before, "Entering the folio leaves the eligible pool intact")
	game.cancel()
	check(game.state == Run.State.SHOP_SERVICES and game.view.shop_counter.serving() and game.coins == 24, "Closing an unopened draw returns to the service choices without charging")
	game.open_shop_trade()
	game.pick_item(0)
	check(game.state == Run.State.TRADE_CONFIRM and game.coins == 24 and game.bag.ball == 2 and fx.receipt.is_empty(), "Selecting a purchase only opens a quote")
	game.cancel()
	game.confirm_trade()
	check(game.state == Run.State.SHOP and game.pending_trade.is_empty() and game.coins == 24 and game.bag.ball == 2, "Cancelling returns to the goods without a purchase")
	game.pick_item(0)
	game.confirm_trade()
	game.confirm_trade()
	check(fx.receipt.from_coins == 24 and fx.receipt.coins == 19 and fx.receipt.from_count == 2 and fx.receipt.count == 3, "Receipt records both sides of the purchase")
	check(fx.posting(game), "Numbers stay on their initial values before posting")
	game.dialogue.reduced_motion = true
	check(not fx.posting(game), "Reduced motion displays final entries immediately")
	game.dialogue.reduced_motion = false
	game.save_path = path.path_join("unwritable/slot")
	game.pick_item(0)
	game.confirm_trade()
	check(fx.receipt.is_empty() and game.coins == 19 and game.bag.ball == 3 and game.save_failed, "Failed purchase removes stale receipt and refunds cost")
	game.save_path = path
	game.open_farm_trade()
	game.farm.harvest[0] = 3
	game.coins = Data.MAX_COINS - 17
	game.activate("farm_sell_all", 0)
	check(game.pending_trade.offer.amount == 2 and game.pending_trade.offer.total == 16 and game.farm.harvest[0] == 3, "The sale quote lists the exact wallet-limited quantity and payout")
	game.coins += 2
	game.confirm_trade()
	check(game.state == Run.State.FARM_TRADE and game.coins == Data.MAX_COINS - 15 and game.farm.harvest[0] == 3 and fx.receipt.is_empty(), "A changed quantity requires a fresh quote")
	game.coins -= 2
	game.activate("farm_sell_all", 0)
	game.confirm_trade()
	check(fx.receipt.coins == Data.MAX_COINS - 1 and fx.receipt.count == 1 and fx.receipt.from_count == 3, "Bulk sale reflects only what the wallet accepted")
	game.activate("farm_buy", 0)
	game.confirm_trade()
	check(fx.receipt.crop == 0 and fx.receipt.count == fx.receipt.from_count + 1 and fx.receipt.coins == fx.receipt.from_coins - 3, "Seed purchase uses the same book")
	game.save_path = path.path_join("unwritable/slot")
	var before: int = game.farm.harvest[0]
	game.coins = 50
	game.activate("farm_sell_all", 0)
	game.confirm_trade()
	check(fx.receipt.is_empty() and game.farm.harvest[0] == before and game.coins == 50, "An unwritten sale has no positive feedback")
	game.state = Run.State.DRAW
	game.draw_result = "moss"
	game.award_card("happy_cat")
	check(game.draw_result.is_empty() and game.member_index("happy_cat") == -1 and game.coins == 50, "An unwritten recruitment reveals no card")
	game.state = Run.State.COOP
	game.coop.eggs = 2
	game.coop_crack()
	check(game.coop_reward.is_empty() and game.coop.eggs == 2, "A refunded egg has no hatching effect")

func test_recruit_reveal() -> void:
	game.save_path = path
	game.state = Run.State.DRAW
	game.coins = 48
	var previous_end := 0.0
	for rarity: String in Data.DRAW_WEIGHTS:
		var style: Dictionary = Run.RecruitReveal.STYLES[rarity]
		check(style.end > previous_end and Run.RecruitReveal.flip_start(style) + Run.RecruitReveal.FLIP <= style.impact and style.impact < style.stamp and style.stamp < style.portrait, rarity + " floats, flips, dyes and stamps before showing the companion")
		check((style.paint > style.portrait) == (style.rank >= Run.RecruitReveal.EPIC), rarity + " has the intended silhouette hold")
		check(is_zero_approx(Run.RecruitReveal.darkness(style, Run.RecruitReveal.flip_start(style))), rarity + " floats before any gold effects")
		check((Run.RecruitReveal.darkness(style, style.painted) > 0.7) == (style.rank == Run.RecruitReveal.LEGEND), rarity + " uses the intended stage when the portrait is signed")
		check(Run.RecruitReveal.darkness(style, style.end) == 0.0, rarity + " returns to the guild folio")
		previous_end = style.end
	var before := game.draw_pool()
	game.award_card("snow_king")
	var reveal: RefCounted = game.view.recruit_folio.reveal
	var clip: Dictionary = reveal.clips[0]
	var edge := Run.RecruitReveal.flip_start(clip.style)
	var during: Dictionary = reveal.sample(edge + 0.80)
	check(is_equal_approx(during.card_age, edge) and during.entrance_age > 0.0, "The legendary entrance freezes the face-down card clock")
	var after: Dictionary = reveal.sample(edge + float(clip.entrance_time) + 0.08)
	check(after.entrance_age < 0.0 and is_equal_approx(after.card_age, edge + 0.08), "The card flips only after the entrance")
	game._process(edge + 0.16)
	game.draw_partner()
	game.activate("draw_catalog")
	before["传说"].erase("snow_king")
	check(game.draw_pool() == before and game.coins == 36 and game.state == Run.State.DRAW, "The entrance uses a committed result and rejects purchases and catalog actions")
	game.dialogue.reduced_motion = true
	game._process(0.01)
	game.dialogue.reduced_motion = false
	game._process(0.25)
	check(not game.drawing_card() and game.draw_result == "snow_king", "Turning motion back on cannot replay a paid reveal")
	game.award_card("tom_cat")
	game._process(1.22)
	game.handle_key(KEY_SPACE)
	game.draw_partner()
	check(game.coins == 24 and game.draw_result == "tom_cat", "Skipping the ink does not buy another card")
	game._process(0.25)
	game.activate("draw_catalog")
	check(game.state == Run.State.TEAM and game.catalog_selected == "tom_cat", "Skipped reveal opens the matching saved companion")

func run() -> void:
	game = load("res://scenes/tideward.tscn").instantiate()
	game.save_path = path
	root.add_child(game)
	current_scene = game
	game.set_process(false)
	game.select_starter(0)
	test_commissions()
	test_counters()
	test_recruit_reveal()
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("TIDEWARD VILLAGE MOTION: %d checks, %d failures" % [checks, failures])
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures else 0)
