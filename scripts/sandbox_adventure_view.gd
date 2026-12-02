extends RefCounted
const Data = preload("res://scripts/sandbox_data.gd")
const Catalog = preload("res://scripts/sandbox_catalog.gd")
var v
var g
var journal_tab: int = 0

func _init(canvas) -> void:
	v = canvas
	g = canvas.game



func background(first: Vector2i, end: Vector2i) -> void:
	var walls: PackedByteArray = g.adventure.structures.walls
	for y in range(first.y, end.y):
		var row: int = y * Data.WIDTH
		for x in range(first.x, end.x):
			if walls[row + x] != 0:
				if g.fault.active:
					v.fault_view.draw_back_wall(Vector2i(x, y))
					continue
				var cell := Vector2i(x, y)
				v.draw_texture_rect_region(g.art.texture("materials"), Rect2(Vector2(cell) * Data.TILE, Vector2.ONE * Data.TILE), Rect2(g.art.material_region(9, cell)), Color("a99a91"))

func liquids(first: Vector2i, end: Vector2i) -> void:
	var amounts: PackedByteArray = g.adventure.structures.liquid_amount
	var types: PackedByteArray = g.adventure.structures.liquid_type
	for y in range(first.y, end.y):
		var row: int = y * Data.WIDTH
		for x in range(first.x, end.x):
			var index: int = row + x
			var amount: int = amounts[index]
			if amount == 0 or g.world.solid(Vector2i(x, y)):
				continue
			var height: float = amount * 3
			var cell := Vector2i(x, y)
			var lava: bool = types[index] == 2
			var rect := Rect2(Vector2(cell) * Data.TILE + Vector2(0, Data.TILE - height), Vector2(Data.TILE, height))
			var swatch: int = 13 if lava else 12
			var offset: int = posmod(x * Data.TILE + int(g.visual_clock * (4 if lava else 10)), g.art.SWATCH)
			var src := Rect2((swatch % 4) * g.art.SWATCH + offset, (swatch / 4) * g.art.SWATCH + posmod(y, 8) * Data.TILE + Data.TILE - height, Data.TILE, height)
			var tint := Color(1, 1, 1, 0.92 if lava else 0.75)
			# Split the scrolling sample at its own atlas boundary.
			var width: float = minf(Data.TILE, g.art.SWATCH - offset)
			v.draw_texture_rect_region(g.art.texture("materials"), Rect2(rect.position, Vector2(width, height)), Rect2(src.position, Vector2(width, height)), tint)
			if width < Data.TILE:
				v.draw_texture_rect_region(g.art.texture("materials"), Rect2(rect.position + Vector2(width, 0), Vector2(Data.TILE - width, height)), Rect2(Vector2((swatch % 4) * g.art.SWATCH, src.position.y), Vector2(Data.TILE - width, height)), tint)
			if y == 0 or amounts[index - Data.WIDTH] == 0:
				v.draw_texture_rect_region(g.art.texture("materials"), Rect2(rect.position, Vector2(Data.TILE, minf(height, 2))), Rect2(g.art.material_region(swatch, cell)), Color("ffcb8e") if lava else Color("a7dfe9"))

func attack_pose(enemy: Dictionary) -> int:
	if g.adventure.shield_raised(enemy):
		if enemy.get("block_until", 0.0) > enemy.age:
			return 5
		return 3 if fposmod(enemy.age, 3.2) < 0.14 else 4
	if enemy.spec.ai in ["hop", "split"]:
		if enemy.v.y < -80:
			return 4
		if enemy.v.y > 80:
			return 5
		if enemy.jump < 0.16:
			return 3
	elif enemy.windup > 0 and enemy.spec.ai not in ["walk", "fly", "shield"]:
		return 3
	var remaining: float = enemy.get("release_until", 0.0) - enemy.age
	if enemy.charge > 0 or remaining > 0:
		return 4 if remaining > 0.12 else 5
	return 1 + int(enemy.age * 7) % 2 if Vector2(enemy.v).length_squared() > 25 else 0

func enemy(enemy: Dictionary) -> void:
	g.adventure.hydrate(enemy)
	var spec: Dictionary = enemy.spec
	var p: Vector2 = v.render_position(enemy.p,enemy.previous)
	if not v.visible_world.grow(180).has_point(p):
		return
	var tint: Color = Color("fff3cc") if enemy.flash > 0 else Color.WHITE
	if enemy.slow > 0:
		tint = Color("a5dbef")
	if spec.get("fault", false):
		v.fault_view.draw_enemy(enemy, p, tint)
	else:
		var slot: int = 1 + g.art.CAST_SHEETS.find(spec.art) * 4 + int(spec.frame) / 6
		g.art.actor_shadow(v, g.world, p, spec.height, slot)
		var pose := attack_pose(enemy)
		tint *= Color(spec.get("palette", "ffffff"))
		g.adventure.atlases[spec.art].draw(v, spec.frame + pose, p, spec.height, enemy.facing, tint)

	if enemy.windup > 0 and (spec.get("fault", false) or spec.ai not in ["hop", "split", "walk", "fly", "shield"]):
		v.world_label("! " + enemy.get("fault_warning", "蓄力"),p - Vector2(0,spec.height + 12),v.CORAL)
	if enemy.burn > 0:
		v.icon("torch",p - Vector2(0,spec.height + 14),15)
	if enemy.hp < enemy.max_hp:
		var width: float = 60 if enemy.boss_index >= 0 or spec.get("fault_boss", false) else 34
		v.draw_rect(Rect2(p - Vector2(width / 2,spec.height + 6),Vector2(width,3)),v.INK)
		v.draw_rect(Rect2(p - Vector2(width / 2,spec.height + 6),Vector2(width * maxf(0,enemy.hp / enemy.max_hp),3)),v.CORAL)

func actors() -> void:
	for npc in g.adventure.structures.npcs:
		if not v.visible_world.grow(80).has_point(npc.p):
			continue
		var names: Dictionary = {"guide":"菈雅 · 向导","nurse":"若宇 · 治疗","heide":"海德骑士","miner":"嘉豪 · 矿工"}
		if npc.id == "heide":
			g.adventure.atlases.heide.draw(v,24,npc.p,47)
		elif npc.id == "miner":
			g.adventure.atlases.jiahao.draw(v,0,npc.p,46)
		else:
			g.adventure.atlases.cast.draw(v,{"guide":8,"nurse":0,"miner":6}[npc.id],npc.p,46)
		v.world_label(names[npc.id],npc.p - Vector2(0,59),v.MINT)
		if npc.p.distance_to(g.player) < 72:
			v.world_label("[%s] 交谈" % g.pad.key("X", "E"),npc.p - Vector2(0,42),v.WHITE)
	if g.adventure.companion:
		var p: Vector2 = g.adventure.companion_p
		g.adventure.atlases.heide.draw(v,int(g.visual_clock * 7) % 8,p,44,1 if p.x < g.player.x else -1)
	for shot in g.adventure.shots:
		var p: Vector2 = v.render_position(shot.p,shot.previous)
		if v.visible_world.has_point(p):
			v.draw_set_transform(p,shot.v.angle())
			v.draw_rect(Rect2(-6,-2,12,4),shot.color)
			v.draw_rect(Rect2(-2,-1,7,2),v.WHITE)
			v.draw_set_transform(Vector2.ZERO)
	for hazard in g.adventure.hazards:
		var rect := Rect2(hazard.p - Vector2(hazard.radius,12),Vector2(hazard.radius * 2,12))
		v.draw_rect(rect,Color(1,0.4,0.35,0.35) if hazard.delay > 0 else Color(1,0.6,0.3,0.75))
		if hazard.delay > 0:
			v.world_label("危险",hazard.p - Vector2(0,30),v.CORAL)
	if g.adventure.hook.is_finite():
		v.draw_line(g.player - Vector2(0,20),g.adventure.hook,Color("c9c8af"),2)
	if not g.adventure.fishing.is_empty():
		var fishing: Dictionary = g.adventure.fishing
		var p: Vector2 = g.cell_center(fishing.cell) + Vector2(0,-7)
		v.draw_line(g.player - Vector2(0,25),p,Color(0.9,0.9,0.8,0.7),1)
		v.draw_circle(p,3,v.CORAL)
		if fishing.time >= fishing.bite:
			v.world_label(g.pad.text("! 咬钩了 · 左键收竿", "! 咬钩了 · {RT} 收竿"),p - Vector2(0,24),v.GOLD)



func journal() -> void:
	v.scrim()
	v.box(Rect2(140,58,1000,600),v.INK,v.EDGE,14)
	v.text("旷野手册",Vector2(174,105),30,v.WHITE,true)
	v.text("%s · %s" % [g.adventure.biome_name(),"困难世界" if g.adventure.hardmode() else "初始世界"],Vector2(175,136),16,v.MUTED)
	v.button(Rect2(1025,79,82,32),"关闭","resume")
	v.button(Rect2(174,154,230,34),"成长与 Boss","journal_tab",0,journal_tab == 0)
	v.button(Rect2(421,154,230,34),"怪物图鉴","journal_tab",1,journal_tab == 1)
	if journal_tab == 0:
		for i in range(Catalog.BOSSES.size()):
			var boss: Dictionary = Catalog.BOSSES[i]
			var cleared: bool = g.adventure.bosses.get(boss.id,false)
			var y: float = 220 + i * 49
			v.box(Rect2(174,y - 23,932,43),v.PANEL,v.MINT if cleared else v.EDGE,5)
			g.adventure.atlases[boss.art].draw(v, boss.frame, Vector2(202, y + 13), 27)
			v.text(("✓ " if cleared else "") + boss.name,Vector2(235,y + 3),17,v.MINT if cleared else v.WHITE,true)
			v.text("掉落 " + Data.ITEMS[boss.drop].name,Vector2(552,y + 3),14,v.GOLD)
			v.text("已击败" if cleared else ("可挑战" if i <= g.adventure.stage() else "未解锁"),Vector2(991,y + 3),14,v.MUTED)
	else:
		var keys: Array = Catalog.ENEMIES.keys()
		var behaviors: Dictionary = {"hop":"跳跃追击","charge":"预警冲锋","wolf":"扑击追猎","caster":"扇形弹幕","walk":"地面追击","fly":"飞行追踪","shield":"正面护盾","hazard":"地面预警","fly_shoot":"飞行弹幕","ring":"环形弹幕","split":"分裂繁殖"}
		for i in range(keys.size()):
			var spec: Dictionary = Catalog.ENEMIES[keys[i]]
			var p := Vector2(181 + i % 2 * 475,224 + i / 2 * 39)
			g.adventure.atlases[spec.art].draw(v, spec.frame, p + Vector2(14, 6), 24, 1, Color(spec.get("palette", "ffffff")))
			v.text(spec.name,p + Vector2(39, 0),16,v.WHITE,true)
			v.text("击败 %d · %s" % [g.adventure.bestiary.get(keys[i],0),behaviors[spec.ai]],p + Vector2(230,0),12,v.MUTED)

func chest_panel() -> void:
	v.scrim()
	v.box(Rect2(260,110,760,500),v.INK,v.EDGE,14)
	v.text("储物箱",Vector2(294,160),29,v.WHITE,true)
	v.button(Rect2(904,133,81,32),"关闭","resume")
	var storage: Dictionary = g.adventure.structures.chests.get(g.adventure.structures.selected_chest,{})
	var keys: Array = storage.keys().filter(func(id): return storage[id] > 0)
	var pages: int = maxi(1,ceili(keys.size() / 24.0))
	g.adventure.structures.chest_page = clampi(g.adventure.structures.chest_page,0,pages - 1)
	for index in range(mini(24, keys.size() - g.adventure.structures.chest_page * 24)):
		var id: String = keys[g.adventure.structures.chest_page * 24 + index]
		var p := Vector2(300 + index % 4 * 174,214 + index / 4 * 44)
		v.icon(id,p,25)
		v.text(Data.ITEMS[id].name.substr(0,6) + " ×%d" % storage[id],p + Vector2(19,5),12,v.WHITE)
	if keys.is_empty():
		v.centered("箱子空空的。",Vector2(640,339),22,v.MUTED)
	v.button(Rect2(296,465,120,28),"上一页","chest_page",-1)
	v.centered("%d / %d" % [g.adventure.structures.chest_page + 1,pages],Vector2(640,485),14,v.MUTED)
	v.button(Rect2(864,465,120,28),"下一页","chest_page",1)
	v.button(Rect2(296,524,324,46),"存入材料","chest_deposit")
	v.button(Rect2(640,524,344,46),"全部取出","chest_take",0,true)

func npc_panel() -> void:
	v.scrim()
	v.box(Rect2(300,170,680,375),v.INK,v.EDGE,14)
	var id: String = g.adventure.structures.selected_npc
	v.text({"guide":"菈雅 · 向导","nurse":"若宇 · 治疗","heide":"海德骑士","miner":"嘉豪 · 矿工"}[id],Vector2(340,226),30,v.WHITE,true)
	var descriptions: Dictionary = {"guide":"先建封闭房间，铺满背景墙，放工作台、椅子和火把。\n每一场 Boss 都会给下一阶段的材料。按 T 看成长手册。","nurse":"我这显示是对的。花 10 旧银币，恢复全部生命。","heide":"毅川救我！这次换我和你一起迎战。","miner":"装备到位，直接开干。12 旧银币换 10 煤炭和 30 木箭。"}
	var row: int = 0
	for line in descriptions[id].split("\n"):
		v.text(line,Vector2(341,280 + row * 32),16,v.MUTED)
		row += 1
	v.button(Rect2(340,398,600,45),{"guide":"询问下一步","nurse":"治疗 · 10 旧银币","heide":"加入 / 暂停同行","miner":"购买矿工补给 · 12 旧银币"}[id],"town_service",0,true)
	v.button(Rect2(340,462,600,39),"继续探索","resume")

func click(action: String, entry: Dictionary) -> bool:
	match action:
		"journal": g.set_state("journal")
		"journal_tab": journal_tab = entry.index
		"house_check":
			var house: Dictionary = g.adventure.structures.register_house(g.cell_at(g.player - Vector2(0,12)))
			g.notify(house.reason)
		"bag_page": g.adventure.inventory_page += entry.index
		"recipe_page": g.adventure.recipe_page += entry.index
		"chest_deposit": g.adventure.structures.transfer_chest(true)
		"chest_take": g.adventure.structures.transfer_chest(false)
		"chest_page": g.adventure.structures.chest_page += entry.index
		"town_service": g.adventure.town_service()
		_: return false
	return true
