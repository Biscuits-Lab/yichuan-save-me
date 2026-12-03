extends RefCounted

const UI = preload("res://scripts/tideward_ui.gd")
const Data = preload("res://scripts/tideward_data.gd")
const SHEET := Rect2(234, 139, 812, 442)
const PORTRAIT := Rect2(258, 245, 220, 268)
const PROMOTION := Rect2(495, 245, 527, 125)
const RESERVES := Rect2(495, 385, 527, 128)

var ui: Node2D
var view: Node2D
var game: Node

func _init(surface: Node2D) -> void:
	ui = surface
	view = surface
	game = ui.game

func draw() -> void:
	draw_on(view, true)

func draw_on(surface: Node2D, standalone := false) -> void:
	ui = surface
	if standalone:
		ui.paper_sheet(SHEET)
	if game.evolution_panel:
		draw_evolution()
	else:
		draw_promotion_sheet()
	ui = view

func draw_promotion_sheet() -> void:
	ui.write("伙伴升星", Vector2(257, 155), 30, UI.TEXT, true)
	ui.close_button(Rect2(907, 158, 115, 35), "返回")
	ui.write("融合一只同种、同星的后备伙伴，最高可升至 %d 星。" % Data.MAX_STARS, Vector2(258, 203), 16, UI.MUTED)
	ui.draw_line(Vector2(258, 231), Vector2(1022, 231), UI.LINE)
	var id: String = game.fusion_id
	var member: Dictionary = game.party[game.member_index(id)]
	draw_portrait(member)
	draw_promotion(member)
	draw_reserves(member.id, member.stars)
	var line: String = game.fusion_line
	ui.write("砸开鸡窝产出的奶蛋，可获得重复伙伴作为后备。" if line.is_empty() else line, Vector2(258, 536), 15, UI.MUTED if line.is_empty() else UI.GOLD)

func draw_portrait(member: Dictionary) -> void:
	var spec := Data.creature(member.id)
	ui.panel(PORTRAIT, UI.PANEL, UI.LINE)
	var stage := Rect2(267, 254, 202, 139)
	ui.draw_rect(stage, UI.TYPE_PAPER[spec.type])
	var frame := int(game.clock * 2.8) % 2
	view.sprite(view.creature_atlas(member.id, member.get("awakened", false)), frame, stage.get_center() + Vector2(0, 44),
		1.65, false, Color.WHITE, 0.0, Vector2(112, 88), 4, ui)
	ui.write(Data.member_name(member), Vector2(270, 403), 18, UI.TEXT, true)
	ui.rarity_tag(member.id, Rect2(409, 406, 57, 24))
	var stars := int(member.stars)
	ui.write("★".repeat(stars) + "☆".repeat(Data.MAX_STARS - stars), Vector2(271, 438), 23, UI.GOLD, true)
	ui.write("Lv.%d · 强化 +%d" % [member.level, member.rank], Vector2(271, 476), 14, UI.MUTED)

func draw_promotion(member: Dictionary) -> void:
	ui.panel(PROMOTION, UI.INSET, UI.LINE)
	var stars: int = member.stars
	var maxed := stars >= Data.MAX_STARS
	var blocker: String = game.promote_blocker()
	var hp := Data.max_hp(member)
	var power := Data.power(member)
	var stats := "体力上限 %d  ·  攻击 %d" % [hp, power] if maxed else "体力上限 %d → %d  ·  攻击 %d → %d" % [hp, hp + Data.STAR_HP, power, power + Data.STAR_POWER]
	ui.write("伙伴升星", Vector2(512, 257), 20, UI.TEXT, true)
	ui.write(stats, Vector2(512, 294), 16, UI.GOLD)
	ui.write("消耗一只同种 %d 星后备" % stars if blocker.is_empty() else blocker, Vector2(512, 335), 14, UI.MUTED)
	ui.button(Rect2(854, 271, 151, 40), "已满星" if maxed else "升至 %d 星" % (stars + 1), "fuse_partner", 0, true, "", blocker.is_empty())

func draw_evolution() -> void:
	var member: Dictionary = game.party[game.member_index(game.fusion_id)]
	var id: String = member.id
	var profile := Data.Evolution.form(id)
	var rule := Data.Evolution.rule(id)
	var evolved: bool = member.get("awakened", false)
	ui.write("觉醒进化", Vector2(257, 155), 30, UI.TEXT, true)
	ui.close_button(Rect2(907, 158, 115, 35), "返回")
	ui.write("%s　→　%s" % [Data.creature(id).name, Data.awakened_name(id)], Vector2(258, 202), 20, UI.TEXT, true)
	ui.draw_line(Vector2(258, 231), Vector2(1022, 231), UI.LINE)
	var frame := int(game.clock * 2.8) % 2
	for index in 2:
		var rect := Rect2(257 + index * 184, 246, 174, 149)
		ui.panel(rect, UI.TYPE_PAPER[Data.creature(id).type], UI.LINE)
		var pose := frame
		var elapsed: float = game.clock - game.evolution_reveal_at
		if index == 1 and elapsed >= 0.0 and elapsed < 0.9 and not Data.Evolution.uses_base_art(id):
			pose = 12 + mini(3, int(elapsed * 4.0 / 0.9))
		view.sprite(view.creature_atlas(id, index == 1), pose, rect.get_center() + Vector2(0, 42),
			1.5, false, Color.WHITE, 0.0, Vector2(112, 88), 4, ui)
		ui.centered("进化形态" if index == 1 else "原形", Rect2(rect.position + Vector2(0, 6), Vector2(rect.size.x, 22)), 14, UI.MUTED, true)
	var current_hp := Data.max_hp(member)
	var current_attack := Data.power(member)
	var base_hp := current_hp - (int(rule.hp) if evolved else 0)
	var base_attack := current_attack - (int(rule.attack) if evolved else 0)
	ui.write("体力上限　%d → %d" % [base_hp, base_hp + int(rule.hp)], Vector2(262, 412), 18, UI.TEXT, true)
	ui.write("面板攻击　%d → %d" % [base_attack, base_attack + int(rule.attack)], Vector2(262, 445), 18, UI.TEXT, true)
	var upgrade: Dictionary = profile.get("signature_upgrade", {})
	var title: String = upgrade.get("name", profile.move if not str(profile.move).is_empty() else rule.name)
	ui.write(title, Vector2(650, 247), 23, UI.TEXT, true)
	ui.write("%s　·　%s" % [rule.category, rule.name], Vector2(650, 282), 15, UI.GOLD)
	ui.text_block(Data.Evolution.description(id, maxi(member.level, Data.AWAKEN_LEVEL)), Vector2(650, 313), 365, 16)
	var instructions := "沿用本体招式。"
	if not upgrade.is_empty():
		instructions = "觉醒后，「%s」自动升级为「%s」。" % [Data.skill(id, upgrade.slot).name, upgrade.name]
	elif rule.category == "新招":
		instructions = "与「%s」共用第二格。新招每场一次，用后恢复原招。" % Data.skill(id, 1).name
	elif rule.category == "原招精通":
		instructions = "满足条件时自动发动，每只伙伴每场一次。"
	ui.text_block(instructions, Vector2(650, 400), 365, 15)
	ui.draw_line(Vector2(258, 475), Vector2(1022, 475), UI.LINE)
	var line: String = game.fusion_line
	if line.is_empty():
		line = "Lv.%d / %d　·　出战胜场 %d / %d" % [member.level, Data.AWAKEN_LEVEL, member.get("wins", 0), Data.AWAKEN_WINS]
	ui.text_block(line, Vector2(260, 498), 490, 16)
	var button := Rect2(775, 497, 242, 43)
	if evolved and rule.category == "新招":
		ui.button(button, "换回「%s」" % Data.skill(id, 1).name if member.get("evolution_prepared", false) else "装备「%s」" % profile.move, "prepare_evolution", 0, true)
	else:
		ui.button(button, "已进化" if evolved else "确认进化", "awaken", 0, true, "", Data.can_awaken(member))

func draw_reserves(id: String, stars: int) -> void:
	ui.panel(RESERVES, UI.PANEL, UI.LINE)
	ui.write("同种后备伙伴", Vector2(512, 397), 20, UI.TEXT, true)
	for i in range(Data.MAX_STARS - 1):
		var rank := i + 1
		var badge := Rect2(512 + 123 * i, 435, 111, 28)
		ui.panel(badge, UI.INSET)
		ui.centered("%d 星  × %d" % [rank, game.reserve_count(id, rank)], badge, 15, UI.GOLD if stars == rank else UI.MUTED, stars == rank)
	var blocker: String = game.reserve_fuse_blocker()
	ui.write("两只 1 星后备融合为一只 2 星后备" if blocker.is_empty() else blocker, Vector2(512, 477), 14, UI.MUTED)
	ui.button(Rect2(854, 425, 151, 40), "融合 2 星后备", "fuse_reserves", 0, not game.promote_blocker().is_empty(), "", blocker.is_empty())
