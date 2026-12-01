extends RefCounted
## Fogfir only. A single 1:1 visual surface; no physics, actors or map resources.
## Roots and depth stay in world coordinates even while crossing an adjacent map.

const SWAY = preload("res://scripts/tideward_fogfir_grass.gdshader")
const ATLAS = preload("res://assets/generated/tideward/map_kit/fogfir_prototype_v01/short-grass-atlas.png")
const PANEL_SIZE := Vector2(16.0, 12.0)
const MAP_SIZE := Vector2i(768, 512)
const FPS := 24.0
# center, spread, count, local indirect warmth. No blades in bridge deck or water.
const PATCHES := [
	[133.0,273.0,32.0,11.0,17,0.53],[168.0,265.0,22.0,10.0,22,0.54],
	[159.0,248.0,13.0,13.0,17,0.53],[204.0,260.0,26.0,15.0,25,0.62],
	[240.0,276.0,34.0,14.0,27,0.72],[283.0,262.0,26.0,15.0,24,0.81],
	[357.0,259.0,24.0,7.0,23,0.66],[390.0,263.0,26.0,8.0,21,0.70],
	[417.0,273.0,17.0,9.0,21,0.68],[445.0,286.0,17.0,14.0,24,0.85],
	[470.0,315.0,11.0,11.0,23,0.84],[508.0,326.0,12.0,14.0,22,0.82],
	[545.0,291.0,28.0,14.0,28,0.79],[557.0,259.0,22.0,15.0,22,0.92],
	[599.0,287.0,27.0,12.0,22,0.91],[648.0,283.0,16.0,10.0,21,0.83],
	[495.0,221.0,21.0,11.0,20,0.80],[543.0,215.0,13.0,9.0,20,0.80],
	[442.0,191.0,28.0,15.0,19,0.72],[392.0,158.0,21.0,14.0,19,0.63],
	[520.0,442.0,17.0,11.0,25,0.80],[555.0,424.0,25.0,12.0,29,0.78],
	[580.0,440.0,28.0,16.0,28,0.96],[624.0,454.0,22.0,15.0,26,0.94],
	[653.0,435.0,21.0,15.0,24,0.91],[576.0,475.0,25.0,6.0,17,0.64],
	[662.0,411.0,20.0,7.0,15,0.64],[529.0,417.0,14.0,7.0,14,0.70],
]
var host: Node
var viewport: SubViewport
var material: ShaderMaterial
var wind_time := 0.0
var last_clock := -1.0
var last_frame := -1
var locations := PackedVector2Array()

func _init(parent: Node) -> void:
	host = parent

func sample(layout: RefCounted, clock: float, advance: bool) -> Texture2D:
	if last_clock < 0.0:
		wind_time = maxf(clock, 0.0)
	elif advance:
		wind_time += clampf(clock - last_clock, 0.0, 0.10)
	last_clock = clock
	return render_at(layout, wind_time)

func render_at(layout: RefCounted, t: float) -> Texture2D:
	if viewport == null:
		_create(layout)
	var frame := floori(t * FPS)
	if frame != last_frame:
		last_frame = frame
		material.set_shader_parameter("wind_time", float(frame) / FPS)
		viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	return viewport.get_texture()

func _create(layout: RefCounted) -> void:
	viewport = SubViewport.new()
	viewport.name = "FogfirShortGrassVisualSurface"
	viewport.size = MAP_SIZE
	viewport.transparent_bg = true
	viewport.disable_3d = true
	viewport.world_2d = World2D.new()
	viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	material = ShaderMaterial.new()
	material.shader = SWAY
	material.set_shader_parameter("depth_light_field",preload("res://assets/generated/tideward/map_kit/depth_pilot_cal/pilot-world-light-field.png"))
	# Fixed placement seed; random phases are local accents on the shared gust.
	var rng := RandomNumberGenerator.new()
	rng.seed = 147257263
	var values: Array[Color] = []
	var occupied := {}
	for patch: Array in PATCHES:
		for i in range(ceili(float(patch[4]) * (0.77 if patch[5] > 0.68 else 0.88))):
			var angle := rng.randf_range(-PI, PI)
			var radius := sqrt(rng.randf())
			var root := (Vector2(patch[0], patch[1]) + Vector2(cos(angle)*patch[2], sin(angle)*patch[3])*radius).round()
			if root.y > 345.0 and root.y < 429.0 and absf(root.x - 493.0) < 20.0:
				continue
			if not layout.walkable(root) or not layout.walkable(root + Vector2(1.0,-1.0)):
				continue
			var bin := Vector2i((root/3.0).floor())
			if occupied.has(bin):
				continue
			occupied[bin] = true
			var family := clampi(i % 8, 0, 7)
			var amplitude := rng.randf_range(0.42, 0.80)
			locations.append(root)
			values.append(Color((family + 0.5)/8.0, rng.randf(), clampf(patch[5] + rng.randf_range(-0.15,0.13),0.0,1.0),amplitude))
	var quad := QuadMesh.new()
	quad.size = PANEL_SIZE
	var batch := MultiMesh.new()
	batch.transform_format = MultiMesh.TRANSFORM_2D
	batch.use_custom_data = true
	batch.mesh = quad
	batch.instance_count = locations.size()
	for i in range(locations.size()):
		# Raster panel bottom root row sits exactly at the engine world root.
		batch.set_instance_transform_2d(i, Transform2D(0.0,locations[i]+Vector2(0.0,-4.0)))
		batch.set_instance_custom_data(i,values[i])
	var item := MultiMeshInstance2D.new()
	item.name = "ShortTurfBatches"
	item.multimesh = batch
	item.texture = ATLAS
	item.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	item.material = material
	viewport.add_child(item)
	host.add_child(viewport)
