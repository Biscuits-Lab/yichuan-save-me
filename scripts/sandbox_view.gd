extends Node2D
## Visible chunks use cached pixel textures; sky and interface use screen canvases.
const Data = preload("res://scripts/sandbox_data.gd")
const Catalog = preload("res://scripts/sandbox_catalog.gd")
const AdventureView = preload("res://scripts/sandbox_adventure_view.gd")
const FaultView = preload("res://scripts/sandbox_fault_view.gd")
const INK := Color("182720")
const PANEL := Color("26392f")
const EDGE := Color("697156")
const WHITE := Color("f4eedc")
const MUTED := Color("bdc7b3")
const MINT := Color("a9dfb5")
const GOLD := Color("efce8a")
const CORAL := Color("ec9292")
const LIGHT_STEP := 32
var game: Node
var surface: String = "world"
var buttons: Array[Dictionary] = []
var chunks: Dictionary = {}
var map_texture: ImageTexture
var map_image: Image
var map_dirty: bool = true
var map_time: float = -10.0
var visible_world := Rect2()
var light_image: Image
var light_texture: ImageTexture
var light_filter: CanvasTexture
var styles: Dictionary = {}
var detail
var interface: RefCounted
var fault_view: RefCounted

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	fault_view = FaultView.new(self)
	if surface in ["world", "ui"]:
		detail = AdventureView.new(self)
	if surface == "ui":
		interface = preload("res://scripts/sandbox_interface.gd").new(self)
	if surface == "world":
		texture_repeat = CanvasItem.TEXTURE_REPEAT_MIRROR

func clear_cache() -> void:
	chunks.clear()
	game.world.dirty_chunks.clear()

func text(value: String, p: Vector2, size: int = 16, color: Color = WHITE, heavy: bool = false) -> void:
	draw_string(game.bold if heavy else game.font, p, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func centered(value: String, p: Vector2, size: int = 16, color: Color = WHITE, heavy: bool = false) -> void:
	var font: Font = game.bold if heavy else game.font
	text(value, p - Vector2(font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x / 2, 0), size, color, heavy)

func micro(value: String, p: Vector2, size: int = 8, color: Color = MUTED) -> void:
	draw_string(game.pixel, p, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func box(rect: Rect2, color: Color = PANEL, border: Color = EDGE, radius: int = 8) -> void:
	if interface and rect.size.x >= 360 and rect.size.y >= 180 and color in [INK, PANEL]:
		interface.plate(rect)
		return
	var key: Array = [color, border, radius]
	if not styles.has(key):
		var style := StyleBoxFlat.new()
		style.bg_color = color
		style.border_color = border
		style.set_border_width_all(1)
		style.set_corner_radius_all(radius)
		styles[key] = style
	draw_style_box(styles[key], rect)

func button(rect: Rect2, label: String, action: String, index: int = 0, primary: bool = false, enabled: bool = true) -> void:
	var hover: bool = not game.pad.active and rect.has_point(game.pointer) and enabled
	var tab: bool = action in ["bag_filter", "category", "journal_tab"]
	if tab:
		interface.plate(rect, 2 if primary or hover else 1)
	else:
		var fill: Color = GOLD.lightened(0.10) if hover else GOLD
		box(rect, fill if primary and enabled else (Color("405247") if hover else PANEL), GOLD if primary or hover else EDGE, 5)
	var size: int = 16
	while size > 11 and game.font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > rect.size.x - 14:
		size -= 1
	centered(label, rect.get_center() + Vector2(0, size * 0.36), size, INK if primary and enabled and not tab else (WHITE if enabled else MUTED), primary)
	if enabled:
		buttons.append({"rect":rect, "action":action, "index":index, "state":game.state, "primary":primary})

func icon(id: String, p: Vector2, size: float = 28.0, tint: Color = Color.WHITE) -> void:
	if not Data.ITEMS.has(id):
		return
	var rect := Rect2(p - Vector2.ONE * size / 2, Vector2.ONE * size)
	if game.art.icons.has(id) or Data.ITEMS[id].block != 0 or id == "wall":
		game.art.draw_icon(self, id, rect, tint)
	elif game.adventure.icons.has(id):
		var item_tint: Color = tint * Color(Data.ITEMS[id].color) if Data.ITEMS[id].has("armor") else tint
		game.adventure.icons[id].draw(self, 0, p + Vector2(0, size / 2), size, 1, item_tint)

func chunk_texture(c: Vector2i) -> Texture2D:
	if chunks.has(c):
		return chunks[c]
	var size: int = Data.CHUNK * Data.TILE
	var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var corrupted: bool = game.fault.active
	if corrupted:
		fault_view.build_membrane()
	var chunk := Rect2i(c * Data.CHUNK, Vector2i.ONE * Data.CHUNK)
	for y in range(Data.CHUNK):
		for x in range(Data.CHUNK):
			var cell := chunk.position + Vector2i(x, y)
			var id: int = game.world.tile(cell)
			if id != Data.Block.AIR:
				game.art.paint_cell(image, game.adventure.structures, cell, Vector2i(x, y) * Data.TILE, id)
	game.art.paint_trees(image, game.world, chunk)
	for y in range(Data.CHUNK):
		for x in range(Data.CHUNK):
			var cell := chunk.position + Vector2i(x, y)
			var id: int = game.world.tile(cell)
			var dest := Vector2i(x, y) * Data.TILE
			if corrupted:
				fault_view.apply_tile(image, cell, dest, id)
			else:
				if Data.BLOCKS[id].solid and not game.world.solid(cell + Vector2i.UP):
					game.art.paint_rim(image, cell, dest, id, false)
				elif not Data.BLOCKS[id].solid:
					game.art.paint_rim(image, cell, dest, game.world.tile(cell + Vector2i.DOWN), true)

	var result: Texture2D = ImageTexture.create_from_image(image)
	chunks[c] = result
	return result

func _draw() -> void:
	match surface:
		"sky": draw_sky()
		"world": draw_world()
		"ui":
			draw_ui()
			if (game.pad.active or interface.keyboard_focus) and game.state != "playing":
				var focus: Dictionary = game.pad.focused(menu_entries(), game.state)
				if not focus.is_empty():
					draw_rect(focus.rect.grow(3), GOLD, false, 2.0)
					var hint: String = "方向键 / 左摇杆选择 · {A} 确认"
					if game.state != "dead":
						hint += " · {B} 返回"
					centered(game.pad.text("方向键选择 · Enter 确认 · Esc 返回", hint), Vector2(640, 690), 15, WHITE)

func draw_sky() -> void:
	if game.fault.active and game.state not in ["menu", "confirm"]:
		fault_view.draw_horizon()
		return
	var camera: Vector2 = game.camera.get_screen_center_position()
	var center: float = game.player.x / Data.TILE
	var first: int = floori(center - 5)
	var left: String = game.adventure.biome(Vector2(first * Data.TILE, 0))
	var right: String = game.adventure.biome(Vector2(floori(center + 5) * Data.TILE, 0))
	var mix_amount := 0.0
	if left != right:
		for x in range(first + 1, ceili(center + 5) + 1):
			if game.adventure.biome(Vector2(x * Data.TILE, 0)) == right:
				mix_amount = smoothstep(x - 5.0, x + 5.0, center)
				break
	var light: float = game.daylight()
	game.art.draw_vista(self, camera, left, light, 1.0)
	if mix_amount > 0:
		game.art.draw_vista(self, camera, right, light, mix_amount)
	var night: bool = game.is_night()
	var phase: float = fposmod(game.day_fraction() - (0.77 if night else 0.22), 1.0) / (0.45 if night else 0.57)
	var disc := Rect2(90 + phase * 1060, 116 - sin(phase * PI) * 55, 95, 95)
	draw_texture_rect_region(game.art.texture("stars"), disc, Rect2(160 if night else 0, 0, 160, 160), Color(1, 1, 1, 0.85))
	game.art.draw_ridge(self, camera, left, light, 1.0)
	if mix_amount > 0:
		game.art.draw_ridge(self, camera, right, light, mix_amount)

func render_position(current: Vector2, previous: Vector2) -> Vector2:
	return previous.lerp(current, Engine.get_physics_interpolation_fraction()) if game.state == "playing" else current

func draw_world() -> void:
	var viewport_size: Vector2 = get_viewport_rect().size / game.camera.zoom
	visible_world = Rect2(game.camera.get_screen_center_position() - viewport_size / 2, viewport_size).grow(48)
	for dirty in game.world.dirty_chunks:
		chunks.erase(dirty)
	game.world.dirty_chunks.clear()
	if chunks.size() > 128:
		chunks.clear()
	var first: Vector2i = game.cell_at(visible_world.position).max(Vector2i.ZERO)
	var end: Vector2i = (game.cell_at(visible_world.end) + Vector2i.ONE).min(Vector2i(Data.WIDTH, Data.HEIGHT))
	var column := first.x
	while column < end.x:
		var ground: int = game.world.surface_at(column)
		var erosion: float = game.art.erosion_at(game.adventure, column)
		var next := column + 1
		while next < end.x and game.world.surface_at(next) == ground and game.art.erosion_at(game.adventure, next) == erosion:
			next += 1
		game.art.draw_subsoil(self, column, next, ground, first.y, end.y, erosion, game.fault.active)
		column = next

	var chunk_size: int = Data.CHUNK * Data.TILE
	detail.background(first, end)
	var from: Vector2i = Vector2i((visible_world.position / chunk_size).floor())
	var to: Vector2i = Vector2i((visible_world.end / chunk_size).floor())
	for y in range(maxi(0, from.y), mini(Data.HEIGHT / Data.CHUNK - 1, to.y) + 1):
		for x in range(maxi(0, from.x), mini(Data.WIDTH / Data.CHUNK - 1, to.x) + 1):
			var c := Vector2i(x, y)
			draw_texture(chunk_texture(c), Vector2(c) * chunk_size)
	detail.liquids(first, end)
	if game.merchant_present and visible_world.grow(100).has_point(game.merchant_position):
		game.art.actor_shadow(self, game.world, game.merchant_position, 64, 25)
		game.priest_atlas.draw(self, 0, game.merchant_position, 64, 1)
		world_label("神父 · CTO", game.merchant_position - Vector2(0, 83), GOLD)
		if game.can_trade() and game.state == "playing":
			world_label("[E] 购买物资", game.merchant_position - Vector2(0, 65), WHITE)
	for enemy in game.enemies:
		detail.enemy(enemy)
	detail.actors()
	fault_view.draw_actors()
	var p: Vector2 = render_position(game.player, game.previous_player)
	var pose: int = 4 + int(game.visual_clock * 10) % 4 if absf(game.velocity.x) > 5 else int(game.visual_clock * 2) % 2
	if not game.grounded:
		pose = 2 if game.velocity.y < 0 else 3
	if game.mining_progress > 0:
		pose = 8 + int(game.visual_clock * 7) % 2
	if game.sword_time > 0:
		pose = 10 if game.sword_time > 0.15 else 11
	var blinking: bool = game.state != "fault_transition" and game.hurt_time > 0 and int(game.visual_clock * 15) % 2 == 0
	var tint: Color = Color(1, 1, 1, 0.5) if blinking else Color.WHITE
	var fallen: bool = game.state == "dead" and game.fault.pending
	if fallen:
		fault_view.draw_fallen_hero()
	else:
		game.art.actor_shadow(self, game.world, p, 44, 0)
		game.hero_atlas.draw(self, pose, p, 44, game.facing, tint)
	if not fallen and game.sword_time > 0:
		var progress: float = 1 - game.sword_time / 0.24
		draw_set_transform(p - Vector2(0, 23), (progress * 2.5 - 1.25) * game.facing)
		var weapon: String = game.held_item() if Catalog.WEAPONS.get(game.held_item(),{}).get("type","") == "melee" else "sword"
		icon(weapon, Vector2(game.facing * 28, -12), 46)
		draw_set_transform(Vector2.ZERO)
	elif not fallen and game.mining_progress > 0:
		draw_set_transform(p - Vector2(0, 22), sin(game.visual_clock * 20) * 0.65 * game.facing)
		icon("pickaxe", Vector2(game.facing * 21, -6), 32)
		draw_set_transform(Vector2.ZERO)
	elif not fallen and Data.ITEMS[game.held_item()].has("weapon"):
		icon(game.held_item(), p + Vector2(game.facing * 18,-24), 28)
	for particle in game.particles:
		draw_rect(Rect2(particle.p, Vector2.ONE * 3), particle.color)
	draw_lighting()
	if game.state == "playing":
		draw_target()
	for entry in game.texts:
		world_label(entry.text, entry.p, Color(entry.color, minf(1, entry.life * 2)))

func world_label(value: String, p: Vector2, color: Color) -> void:
	var offset: float = game.font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x / 2
	draw_string_outline(game.bold, p - Vector2(offset, 0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, INK)
	draw_string(game.bold, p - Vector2(offset, 0), value, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, color)

func draw_lighting() -> void:
	var origin: Vector2 = (visible_world.position / LIGHT_STEP).floor() * LIGHT_STEP
	var grid_size := Vector2i((visible_world.size / LIGHT_STEP).ceil()) + Vector2i.ONE
	var first_center: Vector2 = origin + Vector2.ONE * LIGHT_STEP / 2.0
	var levels := PackedFloat32Array()
	levels.resize(grid_size.x * grid_size.y)
	var radius: float = 160.0 if game.count_item("lantern") > 0 else 102.0
	add_light(levels, grid_size, first_center, game.player - Vector2(0, 18), radius, 0.8)
	if game.state == "dead" and game.fault.pending:
		add_light(levels, grid_size, first_center, game.fault.death_actor_position() - Vector2(0, 19), 154.0, 1.05)
	if game.fault.active and visible_world.grow(170).has_point(game.fault.priest_site):
		add_light(levels, grid_size, first_center, game.fault.priest_site - Vector2(0, 31), 147.0, 1.03)

	var boss: Dictionary = game.adventure.current_boss()
	if not boss.is_empty():
		add_light(levels, grid_size, first_center, boss.p - Vector2(0, boss.spec.height * 0.5), 175.0, 1.1)
	var light_bounds: Rect2 = visible_world.grow(180)
	for c in game.world.torch_cells:
		var p: Vector2 = game.cell_center(c)
		if light_bounds.has_point(p):
			add_light(levels, grid_size, first_center, p, 175.0, 1.1)
	var core: Vector2 = game.cell_center(game.world.heart_cell)
	if light_bounds.has_point(core) and game.world.tile(game.world.heart_cell) == Data.Block.CORE:
		add_light(levels, grid_size, first_center, core, 175.0, 1.1)

	# Sample the light field smoothly while keeping terrain and actor pixels crisp.
	var resize: bool = light_image == null or light_image.get_size() != grid_size
	if resize:
		light_image = Image.create(grid_size.x, grid_size.y, false, Image.FORMAT_RGBA8)
	var daylight: float = lerpf(0.36, 1.0, game.daylight())
	var ambience: float = 0.23
	if game.fault.active:
		daylight = 0.43
		ambience = 0.24
	for x in range(grid_size.x):
		var surface_y: int = game.world.surface_at(int((first_center.x + x * LIGHT_STEP) / Data.TILE))
		for y in range(grid_size.y):
			var depth: float = (first_center.y + y * LIGHT_STEP) / Data.TILE - surface_y
			var light: float = maxf(levels[y * grid_size.x + x], maxf(ambience, daylight * (1 - clampf(depth / 11, 0, 1))))
			var opacity: float = (1 - light) * 0.92 if light < 0.98 else 0.0
			light_image.set_pixel(x, y, Color(1, 1, 1, opacity))
	if resize:
		light_texture = ImageTexture.create_from_image(light_image)
		light_filter = CanvasTexture.new()
		light_filter.diffuse_texture = light_texture
		light_filter.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	else:
		light_texture.update(light_image)
	var tint := Color("160e20") if game.fault.active else Color(0.025, 0.035, 0.07)
	draw_texture_rect(light_filter, Rect2(origin, Vector2(grid_size * LIGHT_STEP)), false, tint)

func add_light(levels: PackedFloat32Array, grid_size: Vector2i, first_center: Vector2, p: Vector2, radius: float, strength: float) -> void:
	var center: Vector2 = (p - first_center) / LIGHT_STEP
	var reach: float = radius / LIGHT_STEP
	var first := Vector2i((center - Vector2.ONE * reach).ceil()).max(Vector2i.ZERO)
	var last := Vector2i((center + Vector2.ONE * reach).floor()).min(grid_size - Vector2i.ONE)
	for y in range(first.y, last.y + 1):
		for x in range(first.x, last.x + 1):
			var light: float = (1.0 - center.distance_to(Vector2(x, y)) / reach) * strength
			var index: int = y * grid_size.x + x
			levels[index] = maxf(levels[index], light)

func draw_target() -> void:
	if not game.pad.active and game.ui.blocks_world(game.pointer):
		return
	var target: Vector2 = game.mouse_world()
	var item: String = game.held_item()
	if game.pad.active and (item in ["sword", "fishing_rod"] or Data.ITEMS[item].has("weapon")):
		draw_arc(target, 6.0, 0.0, TAU, 16, INK, 4.0, true)
		draw_arc(target, 6.0, 0.0, TAU, 16, WHITE, 1.6, true)
		return
	var c: Vector2i = game.cell_at(target)
	if not game.world.valid(c) or not game.reachable(c):
		return
	var id: int = game.world.tile(c)
	var ok: bool = game.can_mine(c) if item == "pickaxe" else game.can_place(c, item)
	if item == "sword":
		return
	var rect := Rect2(Vector2(c) * Data.TILE, Vector2.ONE * Data.TILE)
	var color: Color = MINT if ok else CORAL
	draw_rect(rect.grow(1), Color(color, 0.18))
	draw_rect(rect.grow(1), color, false, 1.3)
	if game.mining_progress > 0 and game.mining_cell == c:
		draw_rect(Rect2(rect.position - Vector2(0, 6), Vector2(Data.TILE, 3)), INK)
		draw_rect(Rect2(rect.position - Vector2(0, 6), Vector2(Data.TILE * game.mining_progress, 3)), GOLD)
	if id != Data.Block.AIR:
		var label: String = Data.BLOCKS[id].name
		if Data.BLOCKS[id].tier > game.pick_tier:
			label += " · 需要" + Catalog.PICK_NAMES[Data.BLOCKS[id].tier]
		world_label(label, rect.get_center() + Vector2(0, 38), WHITE)

func update_map() -> void:
	if not map_dirty and (game.world.map_cells_changed.is_empty() or game.visual_clock - map_time < 0.6):
		return
	map_time = game.visual_clock
	if map_dirty:
		map_dirty = false
		map_image = Image.create(Data.WIDTH, Data.HEIGHT, false, Image.FORMAT_RGBA8)
		map_image.fill(Color("12232e"))
		for y in range(Data.HEIGHT):
			for x in range(Data.WIDTH):
				if game.world.explored[y * Data.WIDTH + x] != 0:
					update_map_cell(Vector2i(x, y))
	else:
		for cell in game.world.map_cells_changed:
			update_map_cell(cell)
	game.world.map_cells_changed.clear()
	if map_texture == null:
		map_texture = ImageTexture.create_from_image(map_image)
	else:
		map_texture.update(map_image)

func update_map_cell(cell: Vector2i) -> void:
	var id: int = game.world.tile(cell)
	var air: Color = Color("45586a") if cell.y > game.world.surface_at(cell.x) else Color("a5c8cb")
	map_image.set_pixelv(cell, air if id == Data.Block.AIR else Color(Data.BLOCKS[id].color))

func draw_map(rect: Rect2, full: bool = false) -> void:
	update_map()
	box(rect.grow(3), INK, EDGE, 3)
	if map_texture == null:
		return
	var source := Rect2(0, 0, Data.WIDTH, Data.HEIGHT)
	if not full:
		var at: Vector2 = game.player / Data.TILE
		source = Rect2(clampf(at.x - 52, 0, Data.WIDTH - 104), clampf(at.y - 23, 0, Data.HEIGHT - 46), 104, 46)
	draw_texture_rect_region(map_texture, rect, source)
	var p: Vector2 = rect.position + (game.player / Data.TILE - source.position) / source.size * rect.size
	draw_rect(Rect2(p - Vector2.ONE * 2, Vector2.ONE * 4), WHITE)
	var spawn: Vector2 = rect.position + (game.world.spawn / Data.TILE - source.position) / source.size * rect.size
	if rect.has_point(spawn):
		draw_rect(Rect2(spawn - Vector2(3, 6), Vector2(6, 6)), GOLD)
	if game.merchant_present:
		var merchant: Vector2 = rect.position + (game.merchant_position / Data.TILE - source.position) / source.size * rect.size
		if rect.has_point(merchant):
			draw_rect(Rect2(merchant - Vector2(2, 7), Vector2(4, 7)), Color("f1bd7a"))

func blocks_world(p: Vector2) -> bool:
	return game.state != "playing" or (interface != null and interface.blocks_world(p))

func draw_ui() -> void:
	buttons.clear()
	if game.state == "fault_transition":
		return
	if game.state in ["menu", "confirm"]:
		menu()
		if game.state == "confirm":
			buttons.clear()
			modal("开辟一个新世界？", "新世界将替换当前存档，并重新开始采集与建造。", "开辟新世界", "new_confirm")
		draw_message()
		return
	if game.state == "playing":
		interface.hud()
	else:
		buttons.clear()
		match game.state:
			"inventory": interface.inventory()
			"chest": detail.chest_panel()
			"town_npc": detail.npc_panel()
			"fire_keeper": fault_view.draw_heal_panel()
			"fault_priest":
				modal("神父 · CTO", "毅川，退到我身后。故障我来解除。", "解除系统故障", "fault_purge")
				button(Rect2(472, 425, 336, 39), "继续探索", "resume")
			"fault_resolved": modal("系统故障已解除", game.fault.escape_text, "回到旷野", "resume")
			"journal": detail.journal()
			"sandbox_victory": modal("公主，终于救回来了", "终焉策划已被击败。世界和成长记录保留，旷野仍可继续建设。", "继续探索世界", "resume")
			"merchant": merchant_panel()
			"review": review_panel()
			"review_reward": merchant_panel(true)
			"review_failed":
				modal("Code Review 未通过", "神父：先缓一缓，把那些 Bug 重新对上号。", "重新 Review", "review_start")
				button(Rect2(472, 425, 336, 39), "返回补给", "review_return")
			"map": map_panel()
			"guide": guide()
			"paused": pause_panel()
			"dead":
				if game.fault.pending:
					fault_view.draw_revival()
				else:
					modal("哦豁，完蛋。", "旅途还没结束。背包、矿洞和建筑都会保留。", "回到出生地", "respawn")
			"complete": modal("归途已被点亮", "毅川在这片旷野有了自己的家。你可以继续探索和建造。", "继续我的世界", "resume")
			"recall": modal("返回出生地？", "保留所有物资与地图，传送回出生地附近。", "返回出生地", "recall")
	draw_message()
	if game.show_fps:
		micro("%d FPS" % Engine.get_frames_per_second(), Vector2(892, 30), 8, MINT)

func draw_message() -> void:
	if game.message_time <= 0:
		return
	var width: float = minf(1140, game.font.get_string_size(game.message, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 36)
	var y: float = 675 if game.state in ["menu", "confirm"] else (595 if game.state == "playing" else 12)
	box(Rect2(640 - width / 2, y, width, 34), Color("263e3c"), Color("698977"))
	centered(game.message, Vector2(640, y + 23), 16, WHITE)

func menu() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.035, 0.07, 0.09, 0.45))
	interface.plate(Rect2(58, 54, 523, 607))
	text("毅川的", Vector2(88, 172), 42, WHITE, true)
	text("像素旷野", Vector2(86, 244), 66, WHITE, true)
	text("挖下第一块土，建起自己的世界。", Vector2(92, 288), 20, MINT)
	text("采矿建家 / NPC 入住 / 远程与魔法", Vector2(94, 338), 17, MUTED)
	text("8 场 Boss / 困难世界 / 完整成长旅程", Vector2(94, 371), 17, MUTED)
	if game.save_available:
		button(Rect2(92, 414, 455, 54), "继续我的世界  →", "continue", 0, true)
		button(Rect2(92, 481, 455, 47), "开辟新世界", "new")
	else:
		button(Rect2(92, 414, 455, 58), "来了，开辟新世界  →", "new", 0, true)
	button(Rect2(92, 545, 455, 44), "返回游戏库", "leave")
	text(game.pad.text("A / D 移动    空格跳跃    鼠标挖掘与建造", "左摇杆移动 · {A} 跳跃 · 右摇杆瞄准 · {RT} 使用 · {LT} 放置"), Vector2(93, 631), 15, MUTED)
	box(Rect2(853, 83, 349, 36), Color("263f40"), Color("72968a"), 18)
	centered("横版沙盒生存", Vector2(1028, 108), 17, MINT, true)
	var p := Vector2(762, 559)
	game.hero_atlas.draw(self, 0, p, 175, 1)
	game.priest_atlas.draw(self, 0, Vector2(1055, 561), 245, -1)
	box(Rect2(665, 600, 539, 58), Color(0.07, 0.13, 0.16, 0.94), EDGE, 10)
	centered("神父 / CTO · 每 5 个游戏日送补给", Vector2(934, 625), 20, GOLD, true)
	centered("今天已到访，在出生地等你。" if game.merchant_present else "第 %d 天到访 · 还需 %d 个游戏日。" % [game.merchant_info.next_day, game.merchant_info.days], Vector2(934, 649), 14, MUTED)

func scrim() -> void:
	draw_rect(Rect2(0, 0, 1280, 720), Color(0.04, 0.07, 0.065, 0.59))

func merchant_panel(reward: bool = false) -> void:
	scrim()
	box(Rect2(78, 51, 1124, 612), INK, Color("786a51"), 14)
	micro("CTO / FIELD SUPPLY", Vector2(112, 91), 8, GOLD)
	text(Data.PRIEST.name, Vector2(111, 142), 40, WHITE, true)
	text(Data.PRIEST.role, Vector2(112, 168), 14, GOLD)
	var quote: String = "Code Review 通过。\n挑一件物资，算你的奖励。" if reward else Data.PRIEST.quote
	var quote_lines: PackedStringArray = quote.split("\n")
	for row in range(quote_lines.size()):
		text(quote_lines[row], Vector2(112, 194 + row * 23), 16, WHITE)
	game.priest_atlas.draw(self, 0, Vector2(259, 511), 278, 1)
	text("每 5 个游戏日到访", Vector2(112, 548), 20, GOLD, true)
	text("本次第 %d 天 · 下次第 %d 天" % [game.merchant_info.day, game.merchant_info.next_day], Vector2(112, 580), 14, MUTED)
	text("旧银币  %d" % game.count_item("coin"), Vector2(112, 618), 23, GOLD, true)
	text("Code Review 通关" if reward else "救援补给", Vector2(463, 104), 27, WHITE, true)
	text("免费任选 1 件物品 · 不消耗旧银币" if reward else "每次到访补货 · 库存随世界保存", Vector2(463, 130), 14, MUTED)
	button(Rect2(1101, 73, 71, 32), "返回" if reward else "离开", "review_return" if reward else "resume")
	if not reward:
		var reviewed: bool = game.review_completed_visit == game.merchant_visit
		var label: String = "领取 Review 奖励" if game.review_reward_pending else ("本次 Review 已通过" if reviewed else "Code Review · 挑战")
		button(Rect2(930, 113, 242, 30), label, "review_start", 0, not reviewed or game.review_reward_pending, not reviewed or game.review_reward_pending)
	for index in range(Data.OFFERS.size()):
		var offer: Dictionary = Data.OFFERS[index]
		var rect := Rect2(460 + index % 2 * 352, 155 + index / 2 * 112, 337, 101)
		box(rect, PANEL, EDGE, 7)
		icon(offer.id, rect.position + Vector2(30, 30), 32)
		text(Data.ITEMS[offer.id].name + (" ×%d" % offer.amount if offer.amount > 1 and not reward else ""), rect.position + Vector2(57, 27), 17, WHITE, true)
		var stock: int = game.merchant_stock[index]
		text("免费领取 ×1" if reward else "库存 %d / %d" % [stock, offer.stock], rect.position + Vector2(57, 50), 12, GOLD if reward else MUTED)
		var desc: String = offer.desc
		text(desc, rect.position + Vector2(12, 83), 12, MUTED)
		var owned: bool = offer.get("unique", false) and game.count_item(offer.id) > 0
		var available: bool = not owned and (reward or stock > 0)
		var label: String = "免费领取" if reward else ("售罄" if stock <= 0 else "%d 银币" % offer.price)
		button(Rect2(rect.position + Vector2(219, 13), Vector2(105, 37)), "已拥有" if owned else label, "review_claim" if reward else "buy", index, available, available)
	text("击败地表与地下怪物可获得旧银币。提灯与护符放在背包中即可生效。", Vector2(462, 631), 13, MINT)

func review_panel() -> void:
	scrim()
	box(Rect2(96, 52, 1088, 611), INK, EDGE, 14)
	text("Code Review", Vector2(128, 107), 32, WHITE, true)
	text("精神衰弱 · 高难挑战 / 20 张牌 / 60 秒 / 最多 16 回合", Vector2(129, 143), 17, MUTED)
	button(Rect2(1080, 77, 73, 32), "返回", "review_return")
	for index in range(game.review_cards.size()):
		var rect := Rect2(128 + index % 5 * 142, 175 + index / 5 * 103, 130, 85)
		var matched: bool = game.review_matched[index]
		var visible_card: bool = matched or game.review_open.has(index)
		var pair: Dictionary = Data.REVIEW_PAIRS[game.review_cards[index]]
		var color: Color = Color(pair.color)
		box(rect, Color("294d44") if matched else PANEL, MINT if matched else (color if visible_card else EDGE), 9)
		if visible_card:
			micro(pair.code, rect.get_center() + Vector2(-pair.code.length() * 4, -6), 8, color)
			centered(pair.name, rect.get_center() + Vector2(0, 21), 17, MINT if matched else WHITE, true)
		else:
			centered("?", rect.get_center() + Vector2(0, 7), 32, MUTED, true)
			micro("REVIEW", rect.position + Vector2(40, 71), 7, MUTED)
		if not matched and not game.review_open.has(index) and game.review_wait <= 0:
			buttons.append({"rect":rect, "action":"review_flip", "index":index, "state":game.state})
	box(Rect2(858, 175, 296, 394), PANEL, EDGE, 9)
	text("CTO 的随堂 Review", Vector2(879, 210), 19, GOLD, true)
	text("剩余时间", Vector2(880, 251), 14, MUTED)
	var seconds: int = ceili(game.review_time)
	micro("%02d:%02d" % [seconds / 60, seconds % 60], Vector2(880, 288), 20, CORAL if seconds < 20 else MINT)
	text("已配对  %d / %d" % [game.review_pairs, Data.REVIEW_PAIRS.size()], Vector2(880, 333), 20, WHITE, true)
	text("翻牌回合  %d / %d" % [game.review_turns, Data.REVIEW_MAX_TURNS], Vector2(880, 366), 17, MUTED)
	text("每次翻开两张，找到相同的 Bug。", Vector2(880, 411), 13, MUTED)
	text("最多配错 6 次。过关免费任选一件。", Vector2(880, 437), 13, GOLD)
	text("“别把同一个 Bug", Vector2(880, 493), 18, WHITE)
	text("Review 两遍。”", Vector2(880, 523), 18, WHITE)
	text("游戏世界暂停 · %s 返回商店 · 每次神父到访可领取一次奖励" % game.pad.key("B", "Esc"), Vector2(129, 621), 15, MUTED)

func map_panel() -> void:
	scrim()
	box(Rect2(91, 96, 1098, 521), INK, EDGE, 14)
	text("你探索过的世界", Vector2(123, 145), 28, WHITE, true)
	text("种子 %d · 未探索地区保留迷雾" % game.world.seed_value, Vector2(124, 179), 16, MUTED)
	draw_map(Rect2(122, 216, 1036, 345), true)
	text("白点：毅川   金色：出生地   琥珀色：神父", Vector2(124, 594), 14, MUTED)
	button(Rect2(1040, 118, 116, 35), "关闭 · " + game.pad.key("B", "M"), "resume")

func guide() -> void:
	scrim()
	box(Rect2(177, 63, 926, 593), INK, EDGE, 14)
	text("在旷野，慢慢建立自己的生活。", Vector2(215, 115), 28, WHITE, true)
	var entries: Array[String] = [
		"A / D 移动，空格跳跃；S 下穿平台，绳索上 W / S 攀爬。",
		"左键采掘；数字键 / 滚轮切换物品；右键建造、种植或使用桶。",
		"Tab / I 制作：建造、冶炼、战斗、Boss 四类配方均可翻页。",
		"工作台 → 熔炉 → 铁砧 → 祭坛；铜、铁、金、熔火、秘银依次升级。",
		"建封闭住宅、铺背景墙，放工作台、椅子、火把和两格高木门。",
		"F7 检查住房；E 开门、开箱、交谈、采药，合格住宅的床可设重生点。",
		"装备护甲和饰品；Q 发射钩爪。弓枪耗弹药，法杖耗魔力并自动回复。",
		"T 查看 8 场 Boss 成长；召唤物受前置、区域和昼夜条件限制。",
		"击败地狱构建之墙开启困难世界；继续成长并战胜终焉策划救回公主。",
		"CTO 神父每 5 个游戏日到访一次，E 交易；Code Review 可赢一件物资。",
		"M 地图，R 回家，H 治疗；F5 保存，Esc 暂停。30 秒自动保存。"
	]
	if game.pad.active:
		entries[0] = game.pad.text("", "左摇杆移动、攀爬与下穿平台，{A} 跳跃。")
		entries[1] = game.pad.text("", "右摇杆瞄准，推得越远瞄得越远；{RT} 采掘，{LT} 建造，{LB}/{RB} 切换物品。")
		entries[2] = game.pad.text("", "{Y} 打开制作背包，用方向键切换选项，{A} 确认，{B} 返回。")
		entries[5] = game.pad.text("", "{L3} 检查住房；{X} 开门、开箱、交谈、采药，合格住宅的床可设重生点。")
		entries[6] = game.pad.text("", "装备护甲和饰品；{B} 发射钩爪。弓枪耗弹药，法杖耗魔力。")
		entries[7] = "方向键 ↑ 查看 Boss 成长；召唤物受前置、区域和昼夜条件限制。"
		entries[9] = game.pad.text("", "CTO 神父每 5 个游戏日到访一次，{X} 交易；Code Review 可赢一件物资。")
		entries[10] = game.pad.text("", "{Back} 地图，{R3} 回家，方向键 ↓ 治疗；{Start} 暂停并保存。30 秒自动保存。")
	entries.append("首次死亡会遇到防火女。此后她每天在家提供一次疗愈。")
	entries.append("第 10 次复活触发系统故障。找到神父或击败狮子猿即可脱离。")
	for index in range(entries.size()):
		text(entries[index], Vector2(216, 158 + index * 32), 17, MUTED)
	button(Rect2(833, 593, 228, 39), "明白了，继续探索", "resume", 0, true)

func pause_panel() -> void:
	scrim()
	box(Rect2(417, 130, 446, 455), INK, EDGE, 14)
	centered("歇一会儿", Vector2(640, 189), 34, WHITE, true)
	var saved: String = "已保存 " + game.last_saved if not game.last_saved.is_empty() else "世界已暂停"
	centered("保存失败 · 请重试" if not game.save_error.is_empty() else saved, Vector2(640, 223), 16, CORAL if not game.save_error.is_empty() else MUTED)
	button(Rect2(453, 252, 374, 49), "继续探索", "resume", 0, true)
	button(Rect2(453, 314, 374, 45), game.pad.text("保存世界 · F5", "保存世界"), "save")
	button(Rect2(453, 371, 374, 45), "游玩指南", "guide")
	button(Rect2(453, 428, 374, 45), "保存并返回模式主页", "menu")
	button(Rect2(453, 485, 374, 45), "保存并返回游戏库", "leave")

func modal(title: String, body: String, label: String, action: String) -> void:
	scrim()
	box(Rect2(300, 218, 680, 278), INK, EDGE, 14)
	centered(title, Vector2(640, 281), 35, WHITE, true)
	centered(body, Vector2(640, 326), 17, MUTED)
	button(Rect2(472, 362, 336, 46), label, action, 0, true)
	if game.state in ["confirm", "recall"]:
		button(Rect2(472, 425, 336, 39), "再想想", "cancel")

func menu_entries() -> Array[Dictionary]:
	return buttons.filter(func(entry: Dictionary) -> bool: return entry.state == game.state)

func click(p: Vector2) -> bool:
	for entry in buttons.duplicate():
		if entry.state != game.state or not entry.rect.has_point(p):
			continue
		if interface.click(entry) or detail.click(entry.action, entry):
			return true
		match entry.action:
			"new":
				if game.save_available:
					game.set_state("confirm")
				else:
					game.start_world()
			"new_confirm": game.start_world()
			"continue": game.load_world()
			"cancel": game.set_state("menu" if game.state == "confirm" else "playing")
			"resume": game.set_state("playing")
			"inventory": game.set_state("inventory")
			"pause": game.set_state("paused")
			"guide": game.set_state("guide")
			"leave": game.leave_mode()
			"save":
				if game.save_world():
					game.notify("世界已保存。")
			"menu":
				if game.save_world():
					game.set_state("menu")
			"respawn": game.respawn()
			"recall": game.recall_home()
			"keeper_heal": game.fault.heal_at_home()
			"fault_purge": game.fault.priest_purge()
			"slot": game.selected = entry.index
			"equip": game.equip_item(entry.item)
			"category":
				game.recipe_category = entry.index
				game.adventure.recipe_page = 0
			"craft": game.craft(entry.index)
			"buy": game.buy(entry.index)
			"review_start": game.start_review()
			"review_flip": game.flip_review(entry.index)
			"review_return": game.set_state("merchant")
			"review_claim": game.claim_review_reward(entry.index)
		return true
	return false
