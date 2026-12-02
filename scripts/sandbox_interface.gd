extends RefCounted
## The expedition HUD and inventory share the same slots and input rectangles.
const Data = preload("res://scripts/sandbox_data.gd")
const Catalog = preload("res://scripts/sandbox_catalog.gd")
const BELT := Rect2(14, 13, 492, 65)
const VITALS := Rect2(1020, 13, 246, 75)
const CREAM := Color("f6e9c4")
const INK := Color("372e25")
const PINE := Color("223426")
const STONE := Color("635847")
const AMBER := Color("f4c973")
const BAG_COLUMNS := 7
const BAG_SLOTS := 28
var v: Node2D
var g: Node
var frames: Array[StyleBoxTexture] = []
var hud_areas: Array[Rect2] = []
var map_open := true
var tracking_open := false
var fault_tracking_open := true
var catalog_open := false
var last_bag_page := -1
var keyboard_focus := false
var selected_item := "pickaxe"
var selected_recipe := -1
var last_tool := ""
var hint_until := 0

func _init(canvas: Node2D) -> void:
	v = canvas
	g = v.game
	for i in 4:
		var skin := StyleBoxTexture.new()
		skin.texture = g.art.texture("ui-plates")
		skin.region_rect = Rect2(i % 2 * 64, i / 2 * 64, 64, 64)
		for side in [SIDE_TOP, SIDE_LEFT, SIDE_RIGHT, SIDE_BOTTOM]:
			skin.set_texture_margin(side, 8)
		frames.append(skin)

func plate(rect: Rect2, style := 0) -> void:
	v.draw_style_box(frames[style], rect)

func glyph(i: int, center: Vector2, size: float) -> void:
	v.draw_texture_rect_region(g.art.texture("ui-actions"), Rect2(center - Vector2.ONE * size / 2, Vector2.ONE * size), Rect2(i % 4 * 64, i / 4 * 64, 64, 64))

func register(rect: Rect2, action: String, index := 0, item := "") -> void:
	v.buttons.append({"rect": rect, "action": action, "index": index, "item": item, "state": g.state})

func area(rect: Rect2, style := 0) -> void:
	hud_areas.append(rect)
	plate(rect, style)

func blocks_world(p: Vector2) -> bool:
	for rect in hud_areas:
		if rect.has_point(p):
			return true
	return false

func outlined(value: String, at: Vector2, size: int, color := CREAM) -> void:
	v.draw_string_outline(g.bold, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color("17201a"))
	v.text(value, at, size, color, true)

func item_name(id: String) -> String:
	if id == "pickaxe":
		return Catalog.PICK_NAMES[g.pick_tier]
	if id == "sword":
		return ["猎虫剑", "铜剑", "铁剑"][g.sword_tier]
	return Data.ITEMS[id].name

func tool_help(id: String) -> String:
	if id == "pickaxe":
		return g.pad.text("长按左键采掘", "长按 {RT} 采掘")
	if id == "hammer":
		return g.pad.text("左键拆墙", "{RT} 拆墙")
	if id == "potion":
		return g.pad.text("H 治疗", "方向键 ↓ 治疗")
	if id == "sword" or Data.ITEMS[id].has("weapon"):
		return g.pad.text("左键攻击", "{RT} 攻击")
	if Data.ITEMS[id].block != 0 or id in ["wall", "seed", "acorn", "water_bucket", "lava_bucket"]:
		return g.pad.text("右键放置", "{LT} 放置")
	return g.pad.text("左键使用", "{RT} 使用")

func hotbar() -> void:
	area(BELT)
	var held: String = g.held_item()
	var hover := ""
	for i in g.hotbar.size():
		var rect := Rect2(23 + 48 * i, 21, 46, 48)
		var id: String = g.hotbar[i]
		var count: int = g.count_item(id)
		var active: bool = i == g.selected
		plate(rect, 2 if active else 1)
		v.icon(id, rect.get_center() + Vector2(1, -1), 32, Color.WHITE if count > 0 else Color(1, 1, 1, 0.40))
		outlined(str((i + 1) % 10), rect.position + Vector2(4, 12), 10, AMBER if active else CREAM)
		if count > 1:
			var digits := str(count)
			outlined(digits, rect.end - Vector2(5 + g.bold.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x, 4), 11)
		register(rect, "slot", i)
		if rect.has_point(g.pointer) and not g.pad.active:
			hover = id
	if last_tool != held:
		last_tool = held
		hint_until = Time.get_ticks_msec() + 2600
	if not hover.is_empty() or Time.get_ticks_msec() < hint_until:
		var shown: String = held if hover.is_empty() else hover
		outlined(item_name(shown) + "  ·  " + tool_help(shown), Vector2(22, 98), 14)

func meter(id: String, label: String, value: float, maximum: float, y: float, color: Color) -> void:
	v.icon(id, Vector2(1044, y), 23)
	v.text(label, Vector2(1063, y + 1), 12, CREAM)
	var numbers := "%d / %d" % [ceili(value), int(maximum)]
	var width: float = g.bold.get_string_size(numbers, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
	v.text(numbers, Vector2(1249 - width, y + 1), 12, CREAM, true)
	var line := Rect2(1063, y + 6, 186, 5)
	v.draw_rect(line, Color("41443d"))
	v.draw_rect(Rect2(line.position, Vector2(line.size.x * clampf(value / maxf(1, maximum), 0, 1), 5)), color)
	for i in range(1, 5):
		v.draw_line(line.position + Vector2(i * 37, 0), line.position + Vector2(i * 37, 5), Color("323a34"), 1)

func minimap() -> void:
	var rect := Rect2(1040, 94, 226, 121 if map_open else 38)
	area(rect)
	glyph(6, rect.position + Vector2(18, 18), 23)
	v.text(g.adventure.biome_name(), rect.position + Vector2(36, 23), 15, CREAM, true)
	var depth: int = maxi(0, int((g.player.y / Data.TILE - g.world.surface_at(g.cell_at(g.player).x)) * 2))
	v.text("%d m" % depth, rect.position + Vector2(131, 23), 12, v.MUTED)
	v.centered("−" if map_open else "+", rect.position + Vector2(207, 25), 18, AMBER, true)
	register(Rect2(rect.position, Vector2(rect.size.x, 35)), "minimap_toggle")
	if map_open:
		var map := Rect2(rect.position + Vector2(9, 36), Vector2(208, 58))
		v.draw_map(map)
		register(map, "map_full")
		var minutes: int = floori(g.day_fraction() * 1440)
		v.text("第 %d 天   %02d:%02d" % [g.day_number(), minutes / 60, minutes % 60], rect.position + Vector2(12, 111), 11, CREAM)
		var weather: String = "浓雾" if g.fault.active else ("夜晚" if g.is_night() else "白昼")
		v.text(weather + " · " + g.pad.key("Back", "M"), rect.position + Vector2(151, 111), 11, v.MUTED)

func tracking() -> void:
	var objective: Dictionary = g.objective()
	var expanded: bool = fault_tracking_open if g.fault.active else tracking_open
	var rect := Rect2(14, 568 if expanded else 662, 317, 137 if expanded else 43)
	area(rect)
	glyph(2, rect.position + Vector2(25, 21), 27)
	v.text(objective.title, rect.position + Vector2(46, 27), 15, CREAM, true)
	v.centered("−" if expanded else "+", rect.position + Vector2(294, 28), 19, AMBER)
	register(Rect2(rect.position, Vector2(rect.size.x, 41)), "tracking_toggle")
	if expanded:
		var row := 0
		for line in str(objective.text).split("\n"):
			v.text(line, rect.position + Vector2(15, 60 + row * 19), 13, CREAM)
			row += 1
		var provision: String = "神父在出生地" if g.merchant_present else "神父补给 · 还有 %d 天" % g.merchant_info.days
		if g.fault.active:
			provision = "补给中断 · 泄漏 %d 层" % g.fault.leaks
		elif g.fault.keeper_unlocked:
			provision += " · 泄漏 %d/%d" % [g.fault.leaks, g.fault.LIMIT]
		v.text(provision, rect.position + Vector2(15, 111), 12, AMBER)
		v.button(Rect2(rect.end - Vector2(98, 44), Vector2(85, 29)), "检查住房", "house_check")

func shortcuts() -> void:
	var actions := [["inventory", "行囊", 0, g.pad.key("Y", "Tab")], ["journal", "手册", 2, g.pad.key("↑", "T")], ["pause", "暂停", 3, g.pad.key("Start", "Esc")]]
	for i in actions.size():
		var info: Array = actions[i]
		var rect := Rect2(1024 + i * 81, 662, 78, 43)
		area(rect, 2 if not g.pad.active and rect.has_point(g.pointer) else 1)
		glyph(info[2], rect.position + Vector2(19, 21), 24)
		v.text(info[1], rect.position + Vector2(35, 20), 13, CREAM, true)
		v.text(info[3], rect.position + Vector2(36, 33), 10, AMBER)
		register(rect, info[0])

func hud() -> void:
	hud_areas.clear()
	hotbar()
	area(VITALS)
	meter("life_crystal", "生命", g.health, g.max_health(), 34, Color("e98876"))
	meter("mana_star", "魔力", g.adventure.mana, g.adventure.max_mana(), 64, Color("81b9eb"))
	minimap()
	tracking()
	shortcuts()
	if not g.save_error.is_empty():
		outlined(g.pad.text("保存失败 · F5 重试", "保存失败 · 暂停菜单重试"), Vector2(1026, 650), 14, v.CORAL)
	if g.adventure.heal_cooldown > 0:
		outlined("药水冷却 %d 秒" % ceili(g.adventure.heal_cooldown), Vector2(1049, 238 if map_open else 157), 13)
	var boss: Dictionary = g.adventure.current_boss()
	if not boss.is_empty():
		var bar := Rect2(424, 650, 432, 55)
		area(bar)
		var portrait: String = boss.spec.get("drop", "shadow")
		v.icon(portrait, bar.position + Vector2(27, 27), 31)
		v.text(boss.spec.name, bar.position + Vector2(51, 23), 16, CREAM, true)
		v.text("%d%%" % ceili(100 * boss.hp / boss.max_hp), bar.position + Vector2(371, 23), 13, AMBER)
		v.draw_rect(Rect2(476, 683, 357, 7), Color("473430"))
		v.draw_rect(Rect2(476, 683, 357 * clampf(boss.hp / boss.max_hp, 0, 1), 7), v.CORAL)
	if g.adventure.structures.breath < 12:
		outlined("氧气 %d%%" % roundi(g.adventure.structures.breath / 12 * 100), Vector2(608, 107), 15)
	if not g.adventure.event.is_empty() or g.adventure.blood_moon:
		var event: String = "血色加班夜" if g.adventure.event.is_empty() else "%s · 击退 %d / 24" % [g.adventure.event, g.adventure.event_kills]
		outlined(event, Vector2(545, 32), 15, v.CORAL)

func inventory() -> void:
	v.scrim()
	plate(Rect2(29, 36, 604, 625))
	plate(Rect2(645, 36, 606, 625))
	glyph(0, Vector2(69, 78), 42)
	v.text("随身行囊", Vector2(101, 88), 28, CREAM, true)
	v.button(Rect2(328, 61, 91, 33), "持有物品", "bag_filter", 0, not catalog_open)
	v.button(Rect2(425, 61, 90, 33), "全部物品", "bag_filter", 1, catalog_open)
	v.icon("coin", Vector2(548, 79), 24)
	v.text(str(g.count_item("coin")), Vector2(567, 85), 14, AMBER, true)
	glyph(5, Vector2(684, 78), 40)
	v.text("制作", Vector2(720, 88), 28, CREAM, true)
	v.button(Rect2(1154, 61, 72, 33), "关闭", "resume")
	bag()
	recipes()

func bag() -> void:
	var keys: Array = Data.ITEMS.keys()
	if not catalog_open:
		keys = keys.filter(func(id: String) -> bool: return g.count_item(id) > 0)
	var pages := maxi(1, ceili(keys.size() / float(BAG_SLOTS)))
	g.adventure.inventory_page = clampi(g.adventure.inventory_page, 0, pages - 1)
	var start: int = g.adventure.inventory_page * BAG_SLOTS
	if (last_bag_page != g.adventure.inventory_page or selected_item not in keys) and not keys.is_empty():
		if selected_item not in keys.slice(start, start + BAG_SLOTS):
			selected_item = keys[start]
	last_bag_page = g.adventure.inventory_page
	v.text("物品", Vector2(62, 131), 16, CREAM, true)
	v.text("%d 种" % keys.size(), Vector2(110, 131), 12, v.MUTED)
	var hover_name := ""
	for i in BAG_SLOTS:
		var rect := Rect2(62 + i % BAG_COLUMNS * 77, 145 + i / BAG_COLUMNS * 61, 68, 55)
		var at: int = g.adventure.inventory_page * BAG_SLOTS + i
		if at >= keys.size():
			plate(rect, 1)
			continue
		var id: String = keys[at]
		var selected: bool = id == selected_item
		var pointed: bool = rect.has_point(g.pointer) and not g.pad.active and not keyboard_focus
		var focused: bool = (g.pad.active or keyboard_focus) and g.pad.focus_context == g.state and g.pad.focus_rect == rect
		plate(rect, 2 if selected or pointed else 1)
		var count: int = g.count_item(id)
		v.icon(id, rect.get_center(), 38, Color.WHITE if count > 0 else Color(1, 1, 1, 0.42))
		if count > 1:
			var digits := str(count)
			outlined(digits, rect.end - Vector2(5 + g.bold.get_string_size(digits, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x, 5), 12)
		if id == g.adventure.armor or g.adventure.accessories.has(id):
			outlined("装", rect.position + Vector2(4, 13), 10, v.MINT)
		register(rect, "inspect_item", at, id)
		if pointed or focused:
			hover_name = item_name(id)
	if not hover_name.is_empty():
		v.text(hover_name, Vector2(213, 131), 14, AMBER)
	v.button(Rect2(62, 396, 72, 29), "上一页", "bag_page", -1, false, g.adventure.inventory_page > 0)
	v.centered("%d / %d" % [g.adventure.inventory_page + 1, pages], Vector2(325, 416), 13, CREAM)
	v.button(Rect2(524, 396, 69, 29), "下一页", "bag_page", 1, false, g.adventure.inventory_page < pages - 1)
	item_details(selected_item)
	equipment()

func item_details(id: String) -> void:
	plate(Rect2(55, 436, 550, 76), 3)
	v.icon(id, Vector2(91, 473), 41)
	v.text(item_name(id), Vector2(127, 466), 18, INK, true)
	var item: Dictionary = Data.ITEMS[id]
	var worn: bool = id == g.adventure.armor or g.adventure.accessories.has(id)
	var gear: bool = item.has("armor") or item.has("accessory")
	var category := "制作材料"
	if gear:
		category = "护甲 · 防御 +%d" % int(item.armor) if item.has("armor") else "饰品"
	elif item.block != 0:
		category = "建造物资"
	elif item.has("weapon") or id in ["pickaxe", "sword"]:
		category = "随身工具"
	elif item.has("use") or item.has("summon") or id == "potion":
		category = "可使用物品"
	v.text("%s   ·   持有 %d" % [category, g.count_item(id)], Vector2(127, 490), 13, STONE)
	if (gear or Data.equippable(id)) and g.count_item(id) > 0:
		var label: String = ("卸下" if worn else "装备") if gear else "置于快捷栏"
		var rect := Rect2(442, 456, 143, 36)
		v.button(rect, label, "use_bag_item", 0, true)
		v.buttons.back()["item"] = id

func equipment() -> void:
	glyph(7, Vector2(72, 542), 27)
	v.text("穿戴", Vector2(94, 549), 18, CREAM, true)
	v.text("防御 %d   ·   饰品 %d / 5" % [g.adventure.defense(), g.adventure.accessories.size()], Vector2(165, 548), 13, v.MUTED)
	var gear: Array = [g.adventure.armor]
	gear.append_array(g.adventure.accessories)
	for i in 6:
		var rect := Rect2(63 + i * 78, 563, 65, 61)
		plate(rect, 1)
		if i < gear.size() and Data.ITEMS.has(gear[i]):
			v.icon(gear[i], rect.get_center(), 38)
			register(rect, "inspect_item", -i - 1, gear[i])
		else:
			v.centered("护甲" if i == 0 else "饰品", rect.get_center() + Vector2(0, 5), 12, v.MUTED)

func recipe_icon(recipe: Dictionary) -> String:
	if recipe.id.ends_with("pick"):
		return "pickaxe"
	if recipe.id.ends_with("sword"):
		return "sword"
	return recipe.id

func recipe_name(recipe: Dictionary) -> String:
	return recipe.get("name", Data.ITEMS.get(recipe.id, {}).get("name", recipe.id))

func recipes() -> void:
	var category_names := ["建造", "冶炼防具", "战斗探索", "首领事件"]
	for i in category_names.size():
		v.button(Rect2(669 + i * 140, 111, 133, 34), category_names[i], "category", i, g.recipe_category == i)
	var visible: Array[int] = []
	for i in Data.RECIPES.size():
		if Data.RECIPES[i].category == g.recipe_category:
			visible.append(i)
	var pages := maxi(1, ceili(visible.size() / 6.0))
	g.adventure.recipe_page = clampi(g.adventure.recipe_page, 0, pages - 1)
	var start: int = 6 * g.adventure.recipe_page
	var page: Array = visible.slice(start, start + 6)
	if page.is_empty():
		return
	if selected_recipe not in page:
		selected_recipe = page[0]
	for i in page.size():
		var index: int = page[i]
		var recipe: Dictionary = Data.RECIPES[index]
		var rect := Rect2(669 + i % 2 * 278, 158 + i / 2 * 57, 269, 51)
		var reason: String = g.craft_reason(index)
		plate(rect, 2 if index == selected_recipe else 1)
		v.icon(recipe_icon(recipe), rect.position + Vector2(28, 26), 34)
		v.text(recipe_name(recipe), rect.position + Vector2(54, 22), 15, CREAM, true)
		v.text("可制作" if reason.is_empty() else reason, rect.position + Vector2(54, 40), 11, v.MINT if reason.is_empty() else v.MUTED)
		register(rect, "recipe_select", index)
	v.button(Rect2(669, 335, 75, 29), "上一页", "recipe_page", -1, false, g.adventure.recipe_page > 0)
	v.centered("%d / %d" % [g.adventure.recipe_page + 1, pages], Vector2(945, 355), 13, CREAM)
	v.button(Rect2(1142, 335, 74, 29), "下一页", "recipe_page", 1, false, g.adventure.recipe_page < pages - 1)
	recipe_details()

func recipe_details() -> void:
	var recipe: Dictionary = Data.RECIPES[selected_recipe]
	var reason: String = g.craft_reason(selected_recipe)
	plate(Rect2(667, 382, 552, 253), 3)
	v.icon(recipe_icon(recipe), Vector2(709, 426), 49)
	v.text(recipe_name(recipe) + ("  ×%d" % recipe.amount if recipe.amount > 1 else ""), Vector2(748, 420), 22, INK, true)
	var station: String = "随身制作" if recipe.station == 0 else Data.BLOCKS[recipe.station].name
	v.text(station, Vector2(748, 444), 13, STONE)
	v.text(recipe.desc, Vector2(692, 477), 13, INK)
	var i := 0
	for id in recipe.cost:
		var pos := Vector2(702 + i % 3 * 167, 509 + i / 3 * 32)
		v.icon(id, pos, 26)
		var enough: bool = g.count_item(id) >= recipe.cost[id]
		v.text("%s  %d/%d" % [Data.ITEMS[id].name, g.count_item(id), recipe.cost[id]], pos + Vector2(18, 5), 12, PINE if enough else Color("883d30"), true)
		i += 1
	v.text("材料已备齐" if reason.is_empty() else reason, Vector2(694, 604), 14, PINE if reason.is_empty() else Color("883d30"), true)
	v.button(Rect2(1016, 579, 176, 38), "制作", "craft", selected_recipe, true, reason.is_empty())

func click(entry: Dictionary) -> bool:
	match entry.action:
		"minimap_toggle": map_open = not map_open
		"map_full": g.set_state("map")
		"tracking_toggle":
			if g.fault.active:
				fault_tracking_open = not fault_tracking_open
			else:
				tracking_open = not tracking_open
		"bag_filter":
			catalog_open = entry.index == 1
			last_bag_page = -1
			g.adventure.inventory_page = 0
		"inspect_item": selected_item = entry.item
		"use_bag_item": g.equip_item(entry.item)
		"recipe_select": selected_recipe = entry.index
		_: return false
	return true

func navigate(code: Key) -> bool:
	var directions := {KEY_LEFT:Vector2.LEFT, KEY_RIGHT:Vector2.RIGHT, KEY_UP:Vector2.UP, KEY_DOWN:Vector2.DOWN}
	if directions.has(code):
		keyboard_focus = true
		g.pad.move_focus(v.menu_entries(), g.state, directions[code])
		return true
	if code in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		keyboard_focus = true
		var choice: Dictionary = g.pad.focused(v.menu_entries(), g.state)
		if not choice.is_empty():
			v.click(choice.rect.get_center())
		return true
	return false
