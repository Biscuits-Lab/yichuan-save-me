extends SceneTree
## Run headless to check art against gameplay IDs, or pass -- --capture <directory> on a graphical desktop.
const Data = preload("res://scripts/sandbox_data.gd")
const Catalog = preload("res://scripts/sandbox_catalog.gd")
const B = Data.Block
var game: Node
var failures := 0
var checks := 0
var capture_dir := ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(label)

func test_art() -> void:
	for id in range(1, Data.BLOCKS.size()):
		var tile: Image = game.art.objects.get_region(Rect2i(id * 24, 0, 24, 24))
		check(tile.get_used_rect().has_area(), "Missing world tile %d" % id)
	for id in Data.ITEMS:
		check(Data.ITEMS[id].block != B.AIR or game.art.icons.has(id) or game.adventure.icons.has(id) or id == "wall", "Missing icon: " + id)
	var specs: Array = Catalog.ENEMIES.values() + Catalog.BOSSES
	for spec in specs:
		var atlas = game.adventure.atlases[spec.art]
		var frame: int = spec.frame
		check(frame % 6 == 0 and frame + 5 < atlas.frames.size(), "Animation row for " + spec.name)
		var content: Image = atlas.texture.get_image()
		for i in range(frame, frame + 6):
			var part: Image = content.get_region(Rect2i(atlas.frames[i].region))
			var used := part.get_used_rect()
			check(used.size.y > 16 and Rect2i(Vector2i.ONE, part.get_size() - Vector2i(2, 2)).encloses(used), "Sprite spills or is empty: %s/%d" % [spec.name, i])
	for key in ["meadow", "desert", "snow", "jungle", "ocean", "corruption", "cave-shallow", "cave-deep", "cave-lava", "cave-fault", "trees", "edges", "ridgelines", "stars", "hero", "materials", "earth-strata", "slate-strata", "shadows", "blocks", "props", "minerals", "supplies", "relics", "equipment"]:
		check(game.art.texture(key) is Texture2D, "Missing packaged texture: " + key)
	for i in [0, 1, 4, 5, 8, 9]:
		var pos: Vector2i = Vector2i(i % 4, i / 4) * game.art.SWATCH
		var matching := true
		for n in range(game.art.SWATCH):
			matching = matching and game.art.material.get_pixelv(pos + Vector2i(0, n)) == game.art.material.get_pixelv(pos + Vector2i(game.art.SWATCH - 1, n))
			matching = matching and game.art.material.get_pixelv(pos + Vector2i(n, 0)) == game.art.material.get_pixelv(pos + Vector2i(n, game.art.SWATCH - 1))
		check(matching, "Material repeat seam %d" % i)
	check(game.art.material_region(1, Vector2i(15, 0)).end.x == game.art.material_region(1, Vector2i(16, 0)).position.x + game.art.SWATCH, "Stone wraps at a chunk seam")
	for rock: Image in [game.art.earth, game.art.slate]:
		var matched := rock.get_size() == Vector2i(768, 384)
		for y in rock.get_height():
			matched = matched and rock.get_pixel(0, y) == rock.get_pixel(rock.get_width() - 1, y)
		for x in rock.get_width():
			matched = matched and rock.get_pixel(x, 0) == rock.get_pixel(x, rock.get_height() - 1)
		check(matched, "The wide natural stratum repeats seamlessly on both axes")
	var boundary: float = game.art.erosion_at(game.adventure, 362)
	check(boundary > 0.0 and boundary < 1.0, "Eroded caves blend with their neighboring cavern")
	var guard: Dictionary = game.adventure.spawn("p4", game.player)
	guard.age = 0.9
	check(game.view.detail.attack_pose(guard) == 4, "The raised shield matches the damage reduction window")
	game.adventure.damage_enemy(guard, 4, guard.p + Vector2(guard.facing * 20, 0))
	check(game.view.detail.attack_pose(guard) == 5, "A blocked hit selects the shield impact pose")
	var caster: Dictionary = game.adventure.spawn("ranged", game.player)
	caster.windup = 0.2
	check(game.view.detail.attack_pose(caster) == 3, "A casting enemy uses its anticipation frame")
	caster.windup = 0.0
	game.adventure.mob_attack(caster)
	check(game.view.detail.attack_pose(caster) == 4, "A released cast displays the firing frame")
	game.enemies.clear()
	var world = game.world
	world.dirty_chunks.clear()
	world.set_tile(Vector2i(320, 64), B.WOOD)
	check(world.dirty_chunks.has(Vector2i(19, 3)) and world.dirty_chunks.has(Vector2i(20, 4)), "Felling or planting near a seam invalidates the neighboring canopy")
	world.dirty_chunks.clear()
	world.set_tile(Vector2i(320, 64), B.AIR)
	check(world.dirty_chunks.has(Vector2i(19, 3)), "Removing the last trunk refreshes the crown across the seam")
	world.dirty_chunks.clear()
	world.set_tile(Vector2i(352, 80), B.GRASS)
	check(world.dirty_chunks.has(Vector2i(22, 4)), "The grass lip above a newly placed block is refreshed")

func snap(label: String) -> void:
	game.previous_player = game.player
	game.camera.position = game.player + Vector2(0, -80)
	game.camera.reset_physics_interpolation()
	game.camera.force_update_scroll()
	game.world.reveal(game.player)
	game.ui.map_dirty = true
	game.sky.queue_redraw()
	game.view.queue_redraw()
	game.ui.queue_redraw()
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	check(root.get_texture().get_image().save_png(capture_dir.path_join(label + ".png")) == OK, "Capture " + label)

func at_surface(x: int) -> void:
	game.player = Vector2((x + 0.5) * Data.TILE, game.world.surface_at(x) * Data.TILE - 0.01)
	game.grounded = true

func gallery() -> void:
	game.start_world(20261113)
	game.message_time = 0
	at_surface(Data.WIDTH / 2)
	await snap("01-meadow")
	for entry in [[72, "02-dunes"], [477, "03-snow"], [164, "04-jungle"], [13, "05-coast"], [400, "06-corruption"]]:
		at_surface(entry[0])
		await snap(entry[1])
	at_surface(Data.WIDTH / 2)
	game.elapsed = 390
	await snap("07-night")
	game.elapsed = 50
	var heart: Vector2i = game.world.heart_cell
	game.player = Vector2(heart + Vector2i(-2, 1)) * Data.TILE + Vector2(12, 0)
	game.world.set_tile(heart + Vector2i(-4, 0), B.TORCH)
	await snap("08-cavern")
	game.player = Vector2(298.5 * Data.TILE, 181 * Data.TILE)
	game.world.set_tile(Vector2i(295, 179), B.TORCH)
	await snap("09-underworld")
	# A generated cabin has walls, two door cells and a chest in ordinary saves.
	game.player = Vector2(225.5 * Data.TILE, 91 * Data.TILE)
	game.world.set_tile(Vector2i(226, 90), B.FURNACE)
	await snap("10-cabin")
	at_surface(Data.WIDTH / 2)
	var boss = game.adventure.spawn("brood", game.player + Vector2(124, 0), 0)
	boss.facing = -1
	boss.windup = 0.4
	game.adventure.spawn("ranged", game.player - Vector2(110, 0))
	await snap("11-battle")
	boss.windup = 0.0
	game.adventure.boss_attack(boss, 0)
	await snap("12-release")

func run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--capture" in args:
		capture_dir = args[args.find("--capture") + 1]
		DirAccess.make_dir_recursive_absolute(capture_dir)
	game = load("res://scenes/sandbox.tscn").instantiate()
	game.save_path = OS.get_temp_dir().path_join("yichuan-art-%d.save" % OS.get_process_id())
	root.add_child(game)
	game.set_physics_process(false)
	game.set_process(false)
	game.start_world(20261113)
	test_art()
	if not capture_dir.is_empty():
		await gallery()
	var path: String = game.save_path
	game.queue_free()
	await process_frame
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + suffix):
			DirAccess.remove_absolute(path + suffix)
	print("WILDERNESS ART: %d checks, %d failures" % [checks, failures])
	quit(1 if failures else 0)
