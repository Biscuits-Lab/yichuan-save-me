extends Control

var CHOICES:=["开始闯关","自由练习","限时挑战","退出游戏"]
const MODE:=["arcade","practice","timed"]
const BONE:=Color("ffefd6")
const FIRE:=Color("e51e14")
const BLACK:=Color("090e19")
const DUST:=Color("a1b3bf")
var typeface:Font=SystemFont.new()
var condensed:Font=SystemFont.new()
var face:=Control.new()
var pad:=false
var stick:=false
var current:=0
var age:=0.
var changed:=0.
var leaving:=false
var exit_age:=0.
var just_boot:=false
var hover:=-1
var fight:="res://Fight.tscn"

func _ready():
	(typeface as SystemFont).font_names=["Microsoft YaHei UI","Microsoft YaHei","SimHei","Noto Sans CJK SC"]
	(typeface as SystemFont).font_weight=900
	(condensed as SystemFont).font_names=["Bahnschrift","Arial Black"]
	(condensed as SystemFont).font_weight=900
	if OS.has_feature("web"):
		CHOICES[3]="返回大厅" if is_library() else "重新开始"
		typeface=preload("res://fonts/Port09UI.ttf")
		condensed=preload("res://fonts/Port09UI.ttf")
	pad=not Input.get_connected_joypads().is_empty()
	Input.joy_connection_changed.connect(_connected)
	if not OS.get_cmdline_user_args().has("--verify"):Input.mouse_mode=Input.MOUSE_MODE_VISIBLE
	add_child(face)
	face.mouse_filter=Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	face.draw.connect(paint)
	if OS.get_cmdline_user_args().has("--arcade") and not get_tree().has_meta("visited"):
		enter.call_deferred()

func _connected(_device:int,attached:bool):
	pad=attached or not Input.get_connected_joypads().is_empty()
	stick=false

func select(row:int):
	if row!=current:
		current=posmod(row,CHOICES.size())
		changed=age
		$Select.pitch_scale=1.12+current*.045
		$Select.play()

func confirm():
	if leaving:return
	leaving=true
	$Confirm.play()
	$Ringside.material.set_shader_parameter("bell",1.)

func is_library()->bool:
	return OS.has_feature("web") and bool(JavaScriptBridge.eval("location.pathname.endsWith('/fighter/') || location.pathname.endsWith('/fighter/index.html')"))

func enter():
	if current==3:
		if OS.has_feature("web"):
			if is_library():JavaScriptBridge.eval("location.assign('../#fighter')")
			else:JavaScriptBridge.eval("location.reload()")
		else:get_tree().quit()
		return
	get_tree().set_meta("visited",true)
	get_tree().set_meta("selected_mode",MODE[current])
	get_tree().set_meta("menu_pad",pad)
	var status:=get_tree().change_scene_to_file(fight)
	if status!=OK:
		leaving=false
		push_error("Could not open arena")

func _process(dt):
	age+=dt
	if leaving:
		exit_age+=dt
		$Ringside.material.set_shader_parameter("bell",maxf(0.,1.-exit_age*10.))
		if exit_age>.26:
			set_process(false)
			enter()
			return
	face.queue_redraw()

func narrow()->bool:
	return size.x<size.y*1.12

func unit()->float:
	return minf(size.x/640.,size.y/900.)

func origin()->Vector2:
	if narrow():return Vector2(size.x*.5-208.*unit(),size.y*.571)
	return Vector2(size.x*.081,minf(size.y*.47,size.y*.417+15.*unit()))

func mouse_index(pt:Vector2)->int:
	var offset:=(pt-origin())/unit()
	var idx:=floori((offset.y+2.)/84.)
	if idx<0 or idx>=4 or offset.x< -38 or offset.x>425:return -1
	return idx

func _input(event):
	if leaving or just_boot:return
	if event is InputEventJoypadMotion and event.axis==JOY_AXIS_LEFT_Y:
		if absf(event.axis_value)<.27:stick=false
		if not stick and absf(event.axis_value)>.61:
			stick=true
			pad=true
			select(current+signi(int(signf(event.axis_value))))
	elif event is InputEventJoypadButton and event.pressed:
		pad=true
		match event.button_index:
			JOY_BUTTON_DPAD_DOWN:select(current+1)
			JOY_BUTTON_DPAD_UP:select(current-1)
			JOY_BUTTON_A,JOY_BUTTON_START:confirm()
			JOY_BUTTON_B:select(0)
	elif event is InputEventKey and event.pressed and not event.echo:
		pad=false
		match event.keycode:
			KEY_DOWN,KEY_S:select(current+1)
			KEY_UP,KEY_W:select(current-1)
			KEY_ENTER,KEY_KP_ENTER,KEY_SPACE:confirm()
			KEY_ESCAPE:select(0 if current==3 else 3)
	elif event is InputEventMouseMotion and event.relative.length_squared()>2.:
		pad=false
		hover=mouse_index(event.position)
		if hover>=0:select(hover)
		if not OS.get_cmdline_user_args().has("--verify"):
			mouse_default_cursor_shape=Control.CURSOR_POINTING_HAND if hover>=0 else Control.CURSOR_ARROW
	elif event is InputEventMouseButton and event.pressed and event.button_index==MOUSE_BUTTON_LEFT:
		pad=false
		var slot:=mouse_index(event.position)
		if slot>=0:
			select(slot)
			confirm()

func poly(points:Array,paint_color:Color):
	face.draw_colored_polygon(PackedVector2Array(points),paint_color)

func brush(x:float,y:float,width:float):
	var a:=Vector2(x,y)
	var d:=Vector2(width,-5.)
	var h:=Vector2(-16.,70.)
	poly([a,a+d*.86,a+d*.93+h*.08,a+d*.84+h*.29,a+d*.97+h*.42,a+d*.91+h*.81,a+d*.71+h*.99,a+h],FIRE)
	poly([a+h*.66,a+h*.79+d*.91,a+h*.93+d*.94,a+h],Color("c2150d"))
	for i in 45:
		var t:=fmod(float(i)*.618,1.)
		var right_side:=i%3!=0
		var root:=a+h*t+d*(.81 if right_side else .06)
		var strand:=(.05+.131*absf(cos(1.43*i)))*(1. if right_side else -.56)
		poly([root,root+h*(.02+.087*absf(sin(i))),root+d*strand+h*.038],FIRE if i%4 else Color("b81c10"))
	for i in 15:
		var q:=a+d*(.32+fmod(.0715*i,.66))+h*(1.022+.095*sin(i))
		face.draw_line(q,q+Vector2(15.+11.*sin(i),-.56),Color("be2717"),1.5,true)

func paint():
	if just_boot:return
	var u:=unit()
	var anchor:=origin()
	var t:=age-changed
	var pop:=1.-smoothstep(0.,.145,t)
	for i in 4:
		var active:=i==current
		var pos:=anchor+Vector2(-6.*i,84.*i)*u
		face.draw_set_transform(pos,-.021,Vector2(u,u))
		if active:
			brush(-10.-pop*18,0,422.+pop*20.)
			for j in 2:
				var a:=Vector2(10.+j*15.+3.*sin(age*5.),18)
				poly([a,a+Vector2(10,0),a+Vector2(25,14),a+Vector2(6,32),a+Vector2(-4,32),a+Vector2(13,14)],BONE)
		else:
			face.draw_line(Vector2(15,35),Vector2(42,35),Color("697984"),3.0,true)
		var base:=Vector2(69.+(10.-pop*9. if active else 0.),51)
		var font_px:=40 if active else 34
		face.draw_set_transform_matrix(Transform2D(Vector2(u,-.018*u),Vector2(-.11*u,u),pos))
		for j in 4:
			var loc:=base+Vector2(j*(font_px+7.),0)
			face.draw_string(typeface,loc+Vector2(1,3),CHOICES[i][j],HORIZONTAL_ALIGNMENT_LEFT,-1,font_px,Color("13080888"))
			face.draw_string(typeface,loc,CHOICES[i][j],HORIZONTAL_ALIGNMENT_LEFT,-1,font_px,BONE if active else Color("e1e4dd"))
	face.draw_set_transform(Vector2(size.x*.069,size.y-.064*size.y),0.,Vector2(u,u))
	if narrow():face.draw_set_transform(Vector2(size.x*.5-201*u,size.y*.968),0.,Vector2(u,u))
	if pad:
		for i in 2:
			var v:=Vector2(11.+i*28.,-8.)
			var a:=Vector2.UP if i==0 else Vector2.DOWN
			poly([v+a*8.,v-a*6.+Vector2.RIGHT*8.,v-a*6.-Vector2.RIGHT*8.],BONE)
		face.draw_circle(Vector2(173,-7),14.,BONE)
		for d in [-1.,1.]:
			var v:=Vector2(6,d*6.)
			face.draw_line(Vector2(173,-7)-v,Vector2(173,-7)+v,BLACK,3.,true)
	else:
		face.draw_string(condensed,Vector2(0,0),"W / S",HORIZONTAL_ALIGNMENT_LEFT,-1,22,BONE)
		face.draw_string(condensed,Vector2(152,0),"ENTER",HORIZONTAL_ALIGNMENT_LEFT,-1,21,BONE)
	face.draw_string(typeface,Vector2(67,0),"选择",HORIZONTAL_ALIGNMENT_LEFT,-1,20,DUST)
	face.draw_string(typeface,Vector2(202 if pad else 233,0),"确认",HORIZONTAL_ALIGNMENT_LEFT,-1,20,DUST)
	face.draw_set_transform(Vector2.ZERO)
	if leaving:
		var a:=size.x*(1.32*smoothstep(.04,.24,exit_age))
		poly([Vector2.ZERO,Vector2(a,0),Vector2(a-size.x*.24,size.y),Vector2(-size.x*.25,size.y)],FIRE)
		poly([Vector2(-size.x*.10,0),Vector2(a-75.,0),Vector2(a-size.x*.24-75.,size.y),Vector2(-size.x*.4,size.y)],BLACK)
