extends Node2D
## Animate the crop with canvas commands, without rebuilding an indexed
## Polygon2D mesh every time the view slides in or changes slope.
var texture:Texture2D
var polygon:=PackedVector2Array()
var uv:=PackedVector2Array():
	set(points):
		uv=points
		queue_redraw()

func _draw():
	if texture==null or polygon.size()<3 or polygon.size()!=uv.size():return
	var scale_uv:=texture.get_size()
	var coords:=PackedVector2Array()
	for p in uv:coords.append(p/scale_uv)
	draw_polygon(polygon,PackedColorArray([Color.WHITE]),coords,texture)
