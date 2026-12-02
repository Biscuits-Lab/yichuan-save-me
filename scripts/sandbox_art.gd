extends RefCounted
## Shared art for the world, inventory and sandbox title. All coordinates are in world pixels.
const Data = preload("res://scripts/sandbox_data.gd")
const B = Data.Block
const ROOT := "res://assets/generated/sandbox/wilderness/"
const T := Data.TILE
const SWATCH := T * 8
const CAST_SHEETS := ["field-creatures", "ruin-creatures", "deep-creatures", "wild-creatures", "boss-early", "boss-late"]
const MATERIALS := {
	B.GRASS:0, B.DIRT:0, B.STONE:1, B.BEDROCK:2, B.SAND:3, B.SNOW:4, B.PLANK:5,
	B.OBSIDIAN:6, B.CORRUPT_STONE:7, B.DUNGEON_BRICK:8, B.JUNGLE_GRASS:0
}
const ORES := {
	B.COPPER:0, B.IRON:1, B.CRYSTAL:2, B.COAL:3, B.GOLD:4, B.MOLTEN:5, B.MYTHRIL:6, B.STARSHARD:7, B.CORE:8
}
const PROPS := {
	B.TORCH:0, B.BENCH:1, B.FURNACE:2, B.BEACON:3, B.PLATFORM:4, B.DOOR:5, B.CHAIR:6, B.CHEST:7, B.BED:8,
	B.ANVIL:9, B.ALTAR:10, B.CAMPFIRE:11, B.LIFE_CRYSTAL:12, B.HERB:13, B.SAPLING:14, B.ROPE:15, B.DOOR_OPEN:16,
	B.MUSHROOM:17, B.POT:18
}
const SURFACE_EDGES := {B.GRASS:0, B.SAND:1, B.SNOW:2, B.JUNGLE_GRASS:3, B.STONE:4, B.CORRUPT_STONE:5}
const ICON_SHEETS := {
	"minerals":["copper_ore","iron_ore","crystal","coal","gold_ore","molten_ore","mythril_ore","starshard","core","pickaxe","sword","potion","copper_bar","iron_bar","gel","coin"],
	"supplies":["seed","acorn","berry","life_fruit","mana_star","mana_potion","greater_potion","charm","hammer","bucket","water_bucket","lava_bucket","arrow","bullet","fang","shadow"],
	"relics":["royal_gel","feather","scale","soul","core_fragment","jungle_heart","sumo_token","moon_fragment","slime_crown","charged_eye","fossil_lure","build_contract","mechanical_key","thorn_bud","arena_banner","final_ticket"],
	"equipment":["invasion_banner","fishing_rod","fish","cooked_fish","gold_bar","molten_bar","mythril_bar","bow","boots","double_jump","grapple","wings","lava_charm","","wood",""]
}
const SKY_INDEX := {"forest":0, "desert":1, "snow":2, "jungle":3, "ocean":4, "corruption":5}
var icons := {}
var textures := {}
var material: Image
var objects: Image
var edges: Image
var tree_sizes := {}
var earth: Image
var slate: Image
var corruption_mix := PackedFloat32Array()

func _init() -> void:
	material = rgba("materials")
	objects = rgba("blocks")
	edges = rgba("edges")
	earth = rgba("earth-strata")
	slate = rgba("slate-strata")
	for sheet in ICON_SHEETS:
		var ids: Array = ICON_SHEETS[sheet]
		for i in ids.size():
			if ids[i] != "":
				icons[ids[i]] = [sheet, i]
	var prop_icons := {"herb":13, "mushroom":17, "lantern":19, "life_crystal":12}
	for id in prop_icons:
		icons[id] = ["props", prop_icons[id]]

func texture(key: String) -> Texture2D:
	if not textures.has(key):
		textures[key] = load(ROOT + key + ".png")
	return textures[key]

func rgba(key: String) -> Image:
	var result: Image = texture(key).get_image()
	result.convert(Image.FORMAT_RGBA8)
	return result

func draw_icon(canvas: CanvasItem, id: String, rect: Rect2, tint: Color) -> void:
	if icons.has(id):
		var slot: Array = icons[id]
		var cols: int = 5 if slot[0] == "props" else 4
		var i: int = slot[1]
		canvas.draw_texture_rect_region(texture(slot[0]), rect, Rect2(i % cols * 64, i / cols * 64, 64, 64), tint)
	elif id == "wall":
		canvas.draw_texture_rect_region(texture("materials"), rect, Rect2(material_region(9, Vector2i.ZERO)), tint)
	else:
		var id_block: int = Data.ITEMS[id].block
		canvas.draw_texture_rect_region(texture("blocks"), rect, Rect2(id_block * T, 0, T, T), tint)

func material_region(index: int, cell: Vector2i) -> Rect2i:
	var origin := Vector2i(index % 4, index / 4) * SWATCH
	return Rect2i(origin + Vector2i(posmod(cell.x, 8), posmod(cell.y, 8)) * T, Vector2i(T, T))

func paint_cell(out: Image, structures: RefCounted, cell: Vector2i, dst: Vector2i, id: int) -> void:
	if MATERIALS.has(id) or ORES.has(id):
		if id in [B.GRASS, B.DIRT, B.JUNGLE_GRASS, B.STONE] or ORES.has(id):
			var stratum := earth if id in [B.GRASS, B.DIRT, B.JUNGLE_GRASS] else slate
			var position := Vector2i(posmod(cell.x * T, stratum.get_width()), posmod(cell.y * T, stratum.get_height()))
			out.blit_rect(stratum, Rect2i(position, Vector2i(T, T)), dst)
		else:
			out.blit_rect(material, material_region(MATERIALS[id], cell), dst)
		if ORES.has(id):
			out.blend_rect(objects, Rect2i(id * T, T, T, T), dst)
	elif id == B.DOOR or id == B.DOOR_OPEN:
		# A placed door consists of two cells. Pick the upper/lower half of one full-height painting.
		var top: bool = structures.door_root(cell) == cell + Vector2i.DOWN
		out.blit_rect(objects, Rect2i(id * T, T if top else 2 * T, T, T), dst)
	elif id != B.AIR:
		out.blit_rect(objects, Rect2i(id * T, 0, T, T), dst)

func paint_rim(out: Image, cell: Vector2i, dst: Vector2i, id: int, upper: bool) -> void:
	if SURFACE_EDGES.has(id):
		var src := Rect2i(posmod(cell.x, 8) * T, int(SURFACE_EDGES[id]) * T + (0 if upper else T / 2), T, T / 2)
		out.blend_rect(edges, src, dst + Vector2i(0, T / 2 if upper else 0))

func tree_image(variant: int, height: int) -> Image:
	var key := Vector2i(variant, height)
	if not tree_sizes.has(key):
		var source: Image = rgba("trees").get_region(Rect2i(variant % 2 * 192, variant / 2 * 288, 192, 288))
		# Keep the fork and crown registered to the five editable canopy rows at every trunk height.
		var crown := source.get_region(Rect2i(0, 0, 192, 148))
		var stem := source.get_region(Rect2i(0, 148, 192, 140))
		crown.resize(7 * T, 5 * T, Image.INTERPOLATE_LANCZOS)
		stem.resize(7 * T, (height - 2) * T, Image.INTERPOLATE_LANCZOS)
		var stamp := Image.create(7 * T, (height + 3) * T, false, Image.FORMAT_RGBA8)
		stamp.blit_rect(crown, Rect2i(Vector2i.ZERO, crown.get_size()), Vector2i.ZERO)
		stamp.blit_rect(stem, Rect2i(Vector2i.ZERO, stem.get_size()), Vector2i(0, 5 * T))
		tree_sizes[key] = stamp
	return tree_sizes[key]

func paint_trees(out: Image, world: RefCounted, chunk: Rect2i) -> void:
	# Look outside this chunk so the same tree is registered identically on both sides of a seam.
	for x in range(maxi(0, chunk.position.x - 3), mini(Data.WIDTH, chunk.end.x + 3)):
		for y in range(maxi(0, chunk.position.y - 12), mini(Data.HEIGHT, chunk.end.y + 3)):
			var top := Vector2i(x, y)
			if world.tile(top) != B.WOOD or world.tile(top + Vector2i.UP) == B.WOOD:
				continue
			if world.tile(top + Vector2i.LEFT) != B.LEAF and world.tile(top + Vector2i.RIGHT) != B.LEAF and world.tile(top + Vector2i(-2, -1)) != B.LEAF and world.tile(top + Vector2i(2, -1)) != B.LEAF:
				continue
			var height := 1
			while height < 13 and world.tile(top + Vector2i(0, height)) == B.WOOD:
				height += 1
			if height < 3:
				continue
			var variant: int = 2 if world.biome(x) == "霜松雪原" else (3 if x >= 116 and x <= 180 else posmod(x / 8 + world.seed_value, 2))
			var stamp := tree_image(variant, height)
			var bounds := Rect2i(top - Vector2i(3, 3), Vector2i(7, height + 3))
			var part := bounds.intersection(chunk)
			for cy in range(part.position.y, part.end.y):
				for cx in range(part.position.x, part.end.x):
					var c := Vector2i(cx, cy)
					var tile: int = world.tile(c)
					var d := c - top
					var leaf_slot: bool = d.x != 0 and d.y <= 1 and absi(d.x) + absi(d.y) <= 5
					if tile not in [B.WOOD, B.LEAF, B.AIR] or (tile == B.AIR and leaf_slot):
						continue
					var src := Rect2i((c - bounds.position) * T, Vector2i(T, T))
					if tile == B.AIR:
						out.blend_rect(stamp, src, (c - chunk.position) * T)
					else:
						out.blit_rect(stamp, src, (c - chunk.position) * T)

func draw_vista(canvas: Node2D, camera: Vector2, biome: String, daylight: float, alpha: float) -> void:
	var key: String = biome if SKY_INDEX.has(biome) else "forest"
	var plate: String = "meadow" if key == "forest" else key
	var tint := Color("616e98").lerp(Color.WHITE, daylight)
	tint.a = alpha
	var offset: float = (camera.x - Data.WIDTH * T * 0.5) * 0.032
	canvas.draw_texture_rect(texture(plate), Rect2(-280 - offset, -60, 1840, 915), false, tint)

func draw_ridge(canvas: Node2D, camera: Vector2, biome: String, daylight: float, alpha: float) -> void:
	var idx: int = SKY_INDEX.get(biome, 0)
	var shift: float = fposmod(camera.x * 0.19, 1920)
	var tint := Color("56688c").lerp(Color("c3d2d0"), daylight)
	tint.a = alpha
	for i in range(4):
		var left: float = i * 960 - shift
		if left > 1280 or left + 960 < 0:
			continue
		var flip: bool = i % 2 == 1
		canvas.draw_set_transform(Vector2(left + (960 if flip else 0), 0), 0, Vector2(-1 if flip else 1, 1))
		canvas.draw_texture_rect_region(texture("ridgelines"), Rect2(0, 353, 960, 310), Rect2(0, idx * 140, 512, 140), tint)
	canvas.draw_set_transform(Vector2.ZERO)

func cave_plate(canvas: Node2D, key: String, bounds: Rect2, alpha: float = 1.0) -> void:
	if bounds.size.y > 0:
		var tint := Color("a1a9b3")
		tint.a = alpha
		canvas.draw_texture_rect_region(texture(key), bounds, bounds, tint, false, false)

func erosion_at(adventure: RefCounted, column: int) -> float:
	if corruption_mix.is_empty():
		corruption_mix.resize(Data.WIDTH)
		for x in Data.WIDTH:
			var affected := 0
			for neighbor in range(x - 5, x + 6):
				if adventure.biome(Vector2(neighbor * T, 0)) == "corruption":
					affected += 1
			corruption_mix[x] = smoothstep(0.0, 1.0, affected / 11.0)
	return corruption_mix[column]

func draw_subsoil(canvas: Node2D, x: int, end_x: int, ground: int, first_y: int, end_y: int, erosion: float, fault: bool) -> void:
	var start := maxi(ground, first_y)
	if end_y <= start:
		return
	var left := float(x * T)
	var width := float((end_x - x) * T)
	var bounds := Rect2(left, start * T, width, (end_y - start) * T)
	if fault:
		cave_plate(canvas, "cave-fault", bounds)
		return
	# Keep cavern plates registered in world space even on cliff steps and after excavation.
	var deep := ground + 15
	var lava := 157
	var shallow_end := mini(end_y, deep + 4)
	cave_plate(canvas, "cave-shallow", Rect2(left, start * T, width, (shallow_end - start) * T))
	for y in range(maxi(start, deep), mini(end_y, deep + 4)):
		cave_plate(canvas, "cave-deep", Rect2(left, y * T, width, T), (y - deep + 1) / 5.0)
	var middle := maxi(start, deep + 4)
	cave_plate(canvas, "cave-deep", Rect2(left, middle * T, width, (mini(end_y, lava + 4) - middle) * T))
	if erosion > 0:
		cave_plate(canvas, "cave-fault", Rect2(left, start * T, width, (mini(end_y, lava + 4) - start) * T), erosion)
	for y in range(maxi(start, lava), mini(end_y, lava + 4)):
		cave_plate(canvas, "cave-lava", Rect2(left, y * T, width, T), (y - lava + 1) / 5.0)
	var bottom := maxi(start, lava + 4)
	cave_plate(canvas, "cave-lava", Rect2(left, bottom * T, width, (end_y - bottom) * T))

func actor_shadow(canvas: Node2D, world: RefCounted, at: Vector2, height: float, slot: int) -> void:
	var cell := Vector2i(((at + Vector2(0, 1)) / T).floor())
	for offset in 4:
		var support := cell + Vector2i(0, offset)
		if not world.valid(support) or not world.solid(support):
			continue
		var floor_y := float(support.y * T)
		var gap := clampf(floor_y - at.y, 0, 72)
		var width := height * (0.82 + gap * 0.002)
		var rect := Rect2(at.x - width * 0.37 + gap * 0.12, floor_y - 1.5, width, minf(8, height * 0.12))
		var source := Rect2(slot % 6 * 72, slot / 6 * 16, 72, 16)
		canvas.draw_texture_rect_region(texture("shadows"), rect, source, Color(1, 1, 1, 1.0 - gap / 86.0))
		break
