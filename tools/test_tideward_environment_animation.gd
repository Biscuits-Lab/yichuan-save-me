extends SceneTree

var passed := 0
var failed := 0

func _initialize() -> void:
	call_deferred("run")

func check(value: bool, message: String) -> void:
	if value:
		passed += 1
	else:
		failed += 1
		push_error(message)

func run() -> void:
	var world = load("res://scripts/tideward_world.gd")
	var animation = load("res://scripts/tideward_environment_animation.gd").new()
	animation.sample_clock(10.0, true)
	animation.sample_clock(10.5, true)
	animation.sample_clock(11.0, false)
	animation.sample_clock(40.0, false)
	animation.sample_clock(41.0, true)
	check(is_equal_approx(animation.time, 0.5), "Field animation holds its pose through a menu")
	animation.sample_clock(41.25, true)
	check(is_equal_approx(animation.time, 0.75), "Field animation resumes from the held pose")

	for tree: Array in animation.TREES.values():
		var atlas: Texture2D = tree[0]
		check(atlas.get_width() % int(tree[1]) == 0 and atlas.get_height() > 0, "Imported tree frames tile exactly")

	var canvas := Node2D.new()
	root.add_child(canvas)
	var motion = load("res://scripts/tideward_map_motion.gd").new(canvas)
	for id: String in ["forest", "desert", "coast", "press", "inner_press"]:
		var base: Texture2D = world.layout(id).texture
		motion.texture_for(id, base, 3.0, 1.25)
		var scene: Dictionary = motion.scenes[id]
		var mat: ShaderMaterial = scene.material
		check(scene.has_sequence and scene.sequence_frame == 30, "Water sequence plays on " + id)
		var guide := mat.get_shader_parameter("sequence_guide") as Texture2D
		check(guide != null and guide.get_size() == base.get_size(), "Per-pixel guide matches " + id)
		var sheet := mat.get_shader_parameter("sequence_tiles") as Texture2D
		check(sheet != null and sheet.get_width() % int(mat.get_shader_parameter("sequence_count")) == 0, "Water sheet fits " + id)
		# Switch at the identical game tick, as when comparing two paused captures.
		motion.texture_for(id, base, 3.0)
		check(scene.sequence_frame == -1 and float(mat.get_shader_parameter("sequence_time")) < 0.0, "Original water remains available on " + id)
	var other: Texture2D = world.layout("village").texture
	check(motion.texture_for("village", other, 1.0, 1.0) == other, "Village keeps its authored dry ground")
	canvas.free()
	print("TIDEWARD ENVIRONMENT: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
