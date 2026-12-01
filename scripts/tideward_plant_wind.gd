extends RefCounted

const Catalog = preload("res://assets/generated/tideward/plant_wind/catalog.gd")
const SOURCE_DIR := "res://assets/generated/tideward/map_kit/lighting_repaint/objects"
const ATLAS_DIR := "res://assets/generated/tideward/plant_wind/"
const WEATHER_PERIOD := 52.3
# Arrival at the local origin, velocity in world pixels per second, duration scale.
const WIND_FRONTS := [
	Vector3(2.4, 125, 1.0), Vector3(13.7, 156, 0.84),
	Vector3(27.1, 113, 1.12), Vector3(41.6, -142, 0.91)
]

var names_by_texture: Dictionary = {}
var timing_seeds: Dictionary = {}
var atlases: Dictionary = {}
var trace_enabled := false
var trace: Dictionary = {}

func asset_for(texture: Texture2D) -> String:
	if not names_by_texture.has(texture):
		var path := texture.resource_path
		var name := path.get_file().get_basename()
		names_by_texture[texture] = name if path.get_base_dir() == SOURCE_DIR and Catalog.TIMINGS.has(name) else ""
	return names_by_texture[texture]

func breeze_phase(at: float, period: float, seed: float) -> float:
	var u := fposmod(at / period + seed, 1.0)
	return fposmod(u + .034 * (sin(TAU * (u + seed)) - sin(TAU * seed)), 1.0)

func sample(asset: String, at: float, point: Vector2, owner: String, area: String) -> Dictionary:
	var identity := area + "/" + owner + "/" + asset
	if not timing_seeds.has(identity):
		var key := "%s@%d,%d" % [identity, roundi(point.x), roundi(point.y)]
		timing_seeds[identity] = key.sha256_text().left(6).hex_to_int() / 16777216.0
	var seed: float = timing_seeds[identity]
	var base: Vector2 = Catalog.TIMINGS[asset]
	var period := base.x * (.90 + .2 * seed)
	var anchor := Vector2(185,302) if area == "desert" else Vector2(326,331)
	var offset := (point.x - anchor.x) + .09 * (point.y - anchor.y)
	var since := WEATHER_PERIOD
	var until := WEATHER_PERIOD
	var index := 0
	for i in WIND_FRONTS.size():
		var front: Vector3 = WIND_FRONTS[i]
		var elapsed := fposmod(at - front.x - offset/front.y, WEATHER_PERIOD)
		until = minf(until, WEATHER_PERIOD-elapsed)
		if elapsed < since:
			since = elapsed
			index = i
	var current: Vector3 = WIND_FRONTS[index]
	var duration := base.y * current.z * (.96 + .08*seed)
	var gust := since < duration
	var phase: float
	if gust:
		phase = since / duration
	else:
		var after := since - duration
		var transition := .63
		if after < transition:
			var target := breeze_phase(at-after+transition,period,seed)
			if target > .5:
				target -= 1
			phase = fposmod(target*smoothstep(0,transition,after),1.0)
		elif until < transition:
			var start := breeze_phase(at+until-transition,period,seed)
			var destination := 0.0 if start <= .5 else 1.0
			phase = fposmod(lerpf(start,destination,smoothstep(0,transition,transition-until)),1.0)
		else:
			phase = breeze_phase(at,period,seed)
	return {"asset":asset, "frame":clampi(floori(phase*Catalog.FRAMES),0,Catalog.FRAMES-1),
		"sheet":"gust" if gust else "breeze", "period":period, "gust_start":at-since,
		"gust_duration":duration, "westward":gust and current.y<0}

func draw(canvas: CanvasItem, item: Dictionary, rect: Rect2, source: Rect2, at: float) -> bool:
	var texture: Texture2D = item.texture
	var asset := asset_for(texture)
	if asset.is_empty() or not source.has_area():
		return false
	var area: String = item.get("wind_map","")
	var owner: String = item.id
	var point: Vector2 = item.get("wind_foot",item.point)
	var pose := sample(asset,at,point,owner,area)
	var transform: Transform2D = item.pose
	var flipped := transform.x.x < 0
	var use_west: bool = flipped != bool(pose.westward)
	var key := asset + ("-west" if use_west else "-east")
	if not atlases.has(key):
		var path := ATLAS_DIR + key + ".png"
		atlases[key] = load(path) if ResourceLoader.exists(path) else null
	var atlas := atlases[key] as Texture2D
	if atlas == null:
		return false
	var size := texture.get_size()
	var pad: Vector4i = Catalog.PADDING
	var cell := size + Vector2(pad.x+pad.z,pad.y+pad.w)
	var before := Vector2(pad.x if is_zero_approx(source.position.x) else 0,
		pad.y if is_zero_approx(source.position.y) else 0)
	var after := Vector2(pad.z if is_equal_approx(source.end.x,size.x) else 0,
		pad.w if is_equal_approx(source.end.y,size.y) else 0)
	var scale := rect.size/source.size
	var dest := Rect2(rect.position-before*scale, rect.size+(before+after)*scale)
	var row := 1 if pose.sheet == "gust" else 0
	var origin := Vector2(int(pose.frame)*cell.x,row*cell.y)
	var uv := Rect2(origin+source.position+Vector2(pad.x,pad.y)-before,source.size+before+after)
	canvas.draw_texture_rect_region(atlas,dest,uv,item.tint)
	if trace_enabled:
		pose.atlas_path = atlas.resource_path
		pose.static_path = texture.resource_path
		pose.flipped = flipped
		pose.src = [uv.position.x,uv.position.y,uv.size.x,uv.size.y]
		pose.dest = [dest.position.x,dest.position.y,dest.size.x,dest.size.y]
		trace[area+"/"+owner] = pose
	return true
