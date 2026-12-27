extends SceneTree

func _initialize() -> void:
	call_deferred("write_covers")

func write_covers() -> void:
	var args := OS.get_cmdline_user_args()
	var output := args[0]
	var error := DirAccess.make_dir_recursive_absolute(output)
	if error != OK:
		push_error("Cannot create the Web cover directory: " + output)
		quit(1)
		return

	var modes: Dictionary = load("res://scripts/mode_library.gd").MODES
	for id: String in modes:
		var mode: Dictionary = modes[id]
		var image: Image = mode.cover.get_image()
		var size := Vector2(image.get_size())
		var name := "blast" if id == "lan" else id
		var portrait: Rect2 = mode.portrait
		if not write_crop(image, Rect2(Vector2.ZERO, size), mode.focus, Vector2i(744, 288), output.path_join(name + ".webp")):
			quit(1)
			return
		if not write_crop(image, Rect2(portrait.position * size, portrait.size * size), mode.focus, Vector2i(92, 84), output.path_join(name + "-portrait.webp")):
			quit(1)
			return
	if args.size() > 1:
		# The standalone fighter's poster is outside the main game's imported resources.
		var poster := Image.load_from_file(args[1])
		if poster == null or poster.is_empty():
			push_error("Cannot load the fighter poster: " + args[1])
			quit(1)
			return
		var bounds := Rect2(Vector2.ZERO, Vector2(poster.get_size()))
		if not write_crop(poster, bounds, Vector2(0.5, 0.33), Vector2i(744, 288), output.path_join("fighter.webp")):
			quit(1)
			return
		var face := Rect2(bounds.size * Vector2(0.32, 0.17), bounds.size * Vector2(0.60, 0.40))
		if not write_crop(poster, face, Vector2(0.5, 0.46), Vector2i(92, 84), output.path_join("fighter-portrait.webp")):
			quit(1)
			return
	quit()

func write_crop(image: Image, source: Rect2, focus: Vector2, destination: Vector2i, path: String) -> bool:
	var scale := maxf(destination.x / source.size.x, destination.y / source.size.y)
	var crop := Vector2(destination) / scale
	var region := image.get_region(Rect2i(Rect2(source.position + (source.size - crop) * focus, crop)))
	region.resize(destination.x, destination.y, Image.INTERPOLATE_LANCZOS)
	if region.save_webp(path, true, 0.85) != OK:
		push_error("Cannot write Web cover: " + path)
		return false
	return true
