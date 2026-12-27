extends Control

const Pear=preload("res://code/pear_moves.gd")

const DARK=Color("101e29eb")
const INK=Color("0c1822")
const BONE=Color("f3f1df")
const COOL=Color("93e1d6")
const HEAT=Color("ffbc6c")
const CUT=Color("ff7355")
var game
var font:Font=SystemFont.new()
var bold:Font=SystemFont.new()

func _ready():
	(font as SystemFont).font_names=["Segoe UI","Microsoft YaHei UI","Noto Sans CJK SC"]
	(bold as SystemFont).font_names=["Bahnschrift","Arial","Microsoft YaHei"]
	(bold as SystemFont).font_weight=700
	if OS.has_feature("web"):
		font=preload("res://fonts/Port09UI.ttf")
		bold=preload("res://fonts/Port09UI.ttf")
	mouse_filter=MOUSE_FILTER_IGNORE

func panel(at:Vector2,w:float,h:float,c:Color,slant:=0.0):
	if w<.10 or h<.10:return
	draw_colored_polygon(PackedVector2Array([at+Vector2(slant,0),at+Vector2(w+slant,0),at+Vector2(w,h),at+Vector2(0,h)]),c)

func words(s:String,x:float,y:float,px:int,c:Color=BONE,strong:=false,align:=0):
	var f:Font=bold if strong else font
	if align:
		x-=f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*(.5 if align==1 else 1.)
	draw_string(f,Vector2(roundf(x),roundf(y)),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,c)

# Face symbols are geometry, so the combat and pause screens work without a symbol font.
const FACE_TINT:={"□":Color("ff9ab5"),"△":Color("70eed5"),"×":Color("9ccaff"),"○":Color("ff897a")}

const FACE_KEYS:={"□":"G","△":"J","×":"K","○":"M"}

func on_pad()->bool:
	return game.get("pad")!=null and game.pad.active

func pad_icon(key:String,p:Vector2,r:float,ink:Color=BONE):
	if not FACE_TINT.has(key):
		words(key,p.x,p.y+r*.58,roundi(r*1.58),ink,true,1)
		return
	draw_circle(p,r,INK,true,-1,true)
	var tone:Color=FACE_TINT[key]
	if not on_pad():
		draw_arc(p,r*.89,0.,TAU,40,tone,maxf(1.3,r*.07),true)
		words(FACE_KEYS[key],p.x,p.y+r*.43,roundi(r*1.21),tone,true,1)
		return
	var pen:=maxf(1.8,r*.145)
	var a:=r*.46
	match key:
		"□":
			draw_rect(Rect2(p-Vector2.ONE*a,Vector2.ONE*a*2.),tone,false,pen,true)
		"△":
			var tip:=p-Vector2(0,r*.62)
			var base:=p+Vector2(0,r*.42)
			draw_polyline(PackedVector2Array([tip,base+Vector2(r*.59,0),base-Vector2(r*.59,0),tip]),tone,pen,true)
		"×":
			draw_line(p-Vector2(a,a),p+Vector2(a,a),tone,pen,true)
			draw_line(p-Vector2(-a,a),p+Vector2(-a,a),tone,pen,true)
		"○":
			draw_arc(p,r*.54,0.,TAU,32,tone,pen,true)

func pad_action(button:String,title:String,x:float,cy:float,accent:Color):
	panel(Vector2(x,cy-13),36,26,accent,3)
	if button=="触板":words(button,x+19,cy+5,15,INK,true,1)
	else:pad_icon(button,Vector2(x+19,cy),12.,INK)
	words(title,x+46,cy+6,17,BONE)


func audio_mark(pos:Vector2,tint:Color):
	draw_circle(pos+Vector2(-8,7),5.,tint,true,-1,true)
	draw_circle(pos+Vector2(6,4),5.,tint,true,-1,true)
	draw_polyline(PackedVector2Array([pos+Vector2(-4,6),pos+Vector2(-4,-8),pos+Vector2(10,-11),pos+Vector2(10,4)]),tint,3.,true)

func diamond(p:Vector2,r:float,c:Color,th:float):
	draw_polyline(PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r,p+Vector2.UP*r]),c,th,true)

const GOLD:=Color("ffce58")
const EMPTY:=Color("394852")

const CORE:=Color("ff2848")
const EXECUTIONS:={"△+○":"过肩摔","□+×":"击飞"}
const COMBO_NAMES:={
	"SweepFromHammer":"沉身扫腿","WheelFromHammer":"旋身摆踢","JabFromWheel":"回身直拳",
	"HammerFromWheel":"转身重锤","HookFromThrust":"踏步勾拳","K2FromBurst":"换步侧踢",
	"FistBurst":"破阵连拳","SteelHook":"钢钩拳","PileDriver":"贯地重拳","BreakThrust":"穿心蹬","TwistHeel":"旋身摆腿","TwinWheel":"双回旋踢"}

func break_keys(key:String,mid:Vector2,r:float):
	var dx:=Vector2(r*1.45,0.)
	pad_icon(key[0],mid-dx,r)
	words("+",mid.x,mid.y+r*.43,roundi(r*1.27),BONE,true,1)
	pad_icon(key[2],mid+dx,r)

# Only project a heart through empty space. Physics queries run after camera
# movement on the simulation tick, not during canvas drawing.
var _cores:Dictionary={}

func _physics_process(_delta:float):
	_cores.clear()
	if not game or game.intro_active or game.end or game.paused:return
	var lens:Vector3=game.cam.global_position
	for bot in game.foes:
		if bot.down or bot.emerging or bot.bound or bot.break_key!="CORE" or not bot.is_visible_in_tree():continue
		# The camera fades foreground actors. A dot on a hidden torso looks
		# like a second target in the air, especially during a close-up.
		if bot.rig.ghosted or (game.special.qte and bot!=game.special.target):continue
		var upper:Vector3=bot.rig.point("spine_03")
		var neck:Vector3=bot.rig.point("head" if bot.champion else "neck_01")
		var shoulder:Vector3
		if bot.champion:
			# The frog's core rides the round belly while it leans back.
			shoulder=bot.rig.point("armL")-bot.rig.point("armR")
			upper=bot.rig.point("belly")
		else:
			shoulder=bot.rig.point("upperarm_l")-bot.rig.point("upperarm_r")
		var normal:=shoulder.cross(neck-upper).normalized()
		if normal.dot(bot.basis.z)>0.:normal=-normal
		var pos:Vector3=upper.lerp(neck,.25)+normal*((.59 if bot.champion else .145)*bot.rig.scale.x)
		if game.cam.is_position_behind(pos):continue
		var ray:=PhysicsRayQueryParameters3D.create(lens,pos,7,[bot.get_rid()])
		var hit:Dictionary=game.get_world_3d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():continue
		_cores[bot]=pos

func core_mark(mid:Vector2,r:float,pulse:float,focus:=true):
	var a:=r*(1.+pulse*.16)
	draw_circle(mid,a*1.72,Color(CORE,.18+.14*pulse),true,-1,true)
	draw_circle(mid,a*1.16,INK,true,-1,true)
	draw_circle(mid,a,CORE,true,-1,true)
	draw_circle(mid,a*.45,Color("ffaaa2"),true,-1,true)
	draw_circle(mid,a*.23,BONE,true,-1,true)
	if focus:
		for k in 4:
			var angle:=PI*.5*k-.35+pulse*.12
			draw_arc(mid,a*1.53,angle,angle+.78,12,INK,4.,true)
			draw_arc(mid,a*1.53,angle,angle+.78,12,BONE,1.7,true)

func draw_cores(focus):
	for bot in _cores:
		if not is_instance_valid(bot) or bot.down or bot.rig.ghosted or bot.break_key!="CORE":continue
		var pos:Vector3=_cores[bot]
		var mid:Vector2=game.cam.unproject_position(pos)
		var radius:=clampf(mid.distance_to(game.cam.unproject_position(pos+game.cam.basis.x*.071)),6.,14.)
		var pulse:=pow(maxf(0.,sin(game.clock*8.6)),3.)
		core_mark(mid,radius,pulse,bot==focus)

# Keep a brief missing-health strip even for light taps that the simulation
# resolves within a frame. Slots are reused across waves and round resets.
var _health_echo:Dictionary={}

func _hp_afterimage(e)->float:
	var state:Dictionary=_health_echo.get(e.serial,{})
	if state.is_empty() or state.id!=e.get_instance_id() or e.hp>state.hp:
		state={"id":e.get_instance_id(),"hp":e.hp,"tail":e.display_hp if game.clock-e.last_hit<.25 else e.hp,"time":game.clock}
		_health_echo[e.serial]=state
	var fade:=smoothstep(.15,.52,game.clock-state.time)
	var shown:=lerpf(state.tail,state.hp,fade)
	if e.hp<state.hp:
		state.time=game.clock
		state.tail=shown
		state.hp=e.hp
	return maxf(shown,e.hp)

func _hp_keepouts()->Array[Rect2]:
	var mid:=size.x*.5
	var blocked:Array[Rect2]=[
		Rect2(size.x-376,0,376,84),
		Rect2(size.x-360,size.y*.633-126,360,305)]
	if game.route or game.trial:
		blocked.append(Rect2(mid-202,0,404,164 if boss_visible() else 82))
	var reaction:Rect2=game.reactions.beat_bounds()
	if reaction.has_area():blocked.append(reaction)
	blocked.append(Rect2(0,0,478 if game.energy>=100. else 395,130))
	for at:Vector2 in relay_marks.values():
		blocked.append(Rect2(at-Vector2(20,20),Vector2(40,40)))
	return blocked

# Search only the nearest free rows at the edges of existing labels. A small
# horizontal shift costs less than covering a face or pushing a gauge offscreen.
func _hp_slot(anchor:Vector2,w:float,blocked:Array[Rect2])->Rect2:
	var dims:=Vector2(w,26.)
	var ideal:=(anchor-Vector2(w*.5,42.)).round()
	var best:=Rect2()
	var score:=INF
	for shift in [0.,-.47,.47,-1.,1.,-1.7,1.7]:
		var x:=clampf(roundf(ideal.x+shift*w),10.,size.x-w-10.)
		var rows:=[clampf(ideal.y,15.,size.y-190.)]
		for box in blocked:
			if x+w+6.<=box.position.x or x-6.>=box.end.x:continue
			rows.append(box.position.y-dims.y-7.)
			rows.append(box.end.y+7.)
		for y in rows:
			if y<14. or y>size.y-188.:continue
			var at:=Vector2(x,y)
			var cost:=at.distance_squared_to(ideal)
			if y>anchor.y-15.:cost+=4400.
			if cost>=score:continue
			var area:=Rect2(at,dims)
			var free:=true
			for box in blocked:
				if box.intersects(area.grow(5.)):
					free=false
					break
			if free:
				score=cost
				best=area
				if cost==0.:return best
	return best

func _draw_foe_meter(e,area:Rect2,active:bool):
	var at:=area.position
	var w:=area.size.x
	var hp:=clampf(e.hp/e.max_hp,0.,1.)
	var low:=hp<=.25
	var fresh:=1.-smoothstep(.025,.19,game.clock-e.last_hit)
	var tone:=CUT if low else (BONE if active else Color("b9cad1"))
	var accent:=GOLD if active else (HEAT if e.champion else tone)
	var track:=at+Vector2(34,7)
	var width:=w-84.
	var filled:=maxf(1.,hp*width) if hp>0. else 0.
	var trail:=clampf(_hp_afterimage(e)/e.max_hp,0.,1.)*width
	panel(at+Vector2(-1,2),w-4.,26,Color("08121bc9"),5.)
	panel(at,w-5.,26,INK,5.)
	if active:
		panel(at+Vector2(5,0),w-6.,2,GOLD)
		var tip:=Vector2(area.get_center().x,area.end.y)
		draw_colored_polygon(PackedVector2Array([tip-Vector2(9,0),tip+Vector2(9,0),tip+Vector2(0,11)]),INK)
		draw_colored_polygon(PackedVector2Array([tip-Vector2(6,0),tip+Vector2(6,0),tip+Vector2(0,7)]),GOLD)
	if active or low or e.champion:
		panel(at,4.,26,accent,5.)
		if e.champion:panel(at-Vector2(5,0),3.,26,HEAT,5.)
	for i in e.SEALS:
		var pos:=at+Vector2(11.+i*12.,13.)
		var lit:bool=i<e.SEALS-e.finishes
		diamond(pos,5.,GOLD if lit else EMPTY,2.)
		if lit:diamond(pos,2.,BONE,2.)
	if hp==0. and e.break_key=="CORE":
		var pulse:=.5+.5*sin(game.clock*8.6)
		var center:=track+Vector2(width*.5,6.)
		panel(track+Vector2(0,5),width,2,CORE,1.)
		core_mark(center,5.6,pulse,false)
	else:
		panel(track,width,12.,EMPTY,1.5)
		panel(track,trail,12.,Color("96554b") if low else CUT,1.5)
		panel(track,filled,12.,tone.lerp(Color.WHITE,fresh*.88),1.5)
		for i in range(1,4):
			panel(track+Vector2(roundf(width*i*.25),0),1.5,4.,INK,1.)
		if fresh>0.:
			panel(track+Vector2(filled-1.,-1.),2.,14.,Color(BONE,fresh),1.5)
	var value:="0" if hp==0. else String.num(ceilf(e.hp*10.-.0001)*.1,1).trim_suffix(".0")
	words(value,at.x+w-26,at.y+19,17,CUT if low else (GOLD if active else BONE),true,1)

func telegraph(e,p:Vector2,percent:float):
	var label:String=Pear.TABLE[e.current].title
	if e.current=="DoublePalm":label+="  %d/2"%(e.beat+1)
	var width:=ceilf(bold.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,17).x)+52.
	var at:=p-Vector2(width*.5,53.)
	at.y=maxf(122. if e.champion else 90.,at.y)
	at.x=clampf(at.x,18.,size.x-width-22.)
	var tone:=CUT if percent>.72 else HEAT
	panel(at,width,35,INK,5)
	panel(at+Vector2(0,33),width*percent,2,tone)
	var center:=at+Vector2(20.,17.)
	draw_circle(center,12,Color("374855"),false,2.,true)
	draw_arc(center,12.,-PI*.5,TAU*percent-PI*.5,32,tone,3.,true)
	words("!",center.x,center.y+6.,17,tone,true,1)
	words(label,at.x+41.,at.y+23.,17,BONE,true)

func boss_visible()->bool:
	return is_instance_valid(game.elite) and not game.elite.down and not game.elite.emerging

func annotation(candidate):
	if game.end or game.paused:return
	var focus=candidate if candidate!=null else game.locked
	if game.special.qte:focus=game.special.target
	elif game.tech_kind==2 and is_instance_valid(game.throw_target):focus=game.throw_target
	elif game.shock.active and not game.tech_kind:focus=game.shock.target
	elif game.flight.active:focus=game.flight.target
	var blocked:=_hp_keepouts()
	var hero_head:Vector3=game.hero.point("head")
	var hero_face:=Rect2()
	if not game.cam.is_position_behind(hero_head):
		var hero_at:Vector2=game.cam.unproject_position(hero_head)
		var safe:=maxf(48.,hero_at.distance_to(game.cam.unproject_position(hero_head+game.cam.basis.x*.39)))
		hero_face=Rect2(hero_at-Vector2(safe,safe*1.3),Vector2(2.*safe,3.1*safe))
		blocked.append(hero_face)
	var labels:=[]
	var visible_foes:=[]
	for e in game.foes:
		if e.down or not e.is_visible_in_tree() or game.cam.is_position_behind(e.aim()):continue
		var top:Vector2=game.cam.unproject_position(e.aim(2.57 if e.champion else 2.24))
		var head:Vector3=e.rig.point("head")+Vector3.UP*.34
		if not game.cam.is_position_behind(head):
			var projected:Vector2=game.cam.unproject_position(head)
			top.y=minf(top.y,projected.y)
			top.x=lerpf(top.x,projected.x,.35)
		var feet:Vector2=game.cam.unproject_position(e.aim(0.))
		if feet.y<0. or top.y>size.y or minf(top.x,feet.x)>size.x or maxf(top.x,feet.x)<0.:continue
		var entry:=[e,top]
		if e==focus:visible_foes.push_front(entry)
		else:visible_foes.append(entry)
		var chest:Vector2=game.cam.unproject_position(e.aim(1.21))
		var extent:=clampf(.4*(chest.y-top.y),26.,94.)
		blocked.append(Rect2(top-Vector2(extent,6),Vector2(extent*2.,maxf(56.,chest.y-top.y))))
	for entry in visible_foes:
		var actor=entry[0]
		var top:Vector2=entry[1]
		var active:bool=actor==focus
		if actor!=game.elite:
			var box:=_hp_slot(top,164. if active or actor.hp<=0. else (149. if actor.champion else 134.),blocked)
			if not box.has_area():continue
			blocked.append(box)
			labels.append([actor,box,active])
			var pin:=Vector2(clampf(top.x,box.position.x+8.,box.end.x-8.),box.end.y)
			var dot:=top-Vector2(0,6)
			if dot.y>pin.y and pin.distance_to(dot)>24. and dot.y>=85. and dot.y<size.y-163.:
				draw_line(pin,dot,Color(INK,.85),3.,true)
				draw_line(pin,dot,GOLD if active else Color(BONE,.86),1.3,true)
				draw_circle(dot,2.2,GOLD if active else INK)
		if active and actor.hp>0. and not game.shock.active and not game.flight.active and not game.slam.active and not game.tech_kind:
			var mark:Vector2=game.cam.unproject_position(actor.aim(1.24))
			if hero_face.grow(12.).has_point(mark):continue
			diamond(mark,9.,INK,5.)
			diamond(mark,9.,GOLD,1.9)
			draw_circle(mark,2.15,BONE)
	if game.tech_kind==2 and not game.throw_landed and is_instance_valid(game.throw_target):
		var at:Vector3=game.shoulder_throw.destination+Vector3.UP*.08
		if not game.cam.is_position_behind(at):
			var pos:Vector2=game.cam.unproject_position(at)
			var tight:float=game.shoulder_throw.release_progress
			draw_set_transform(pos,0.,Vector2(1.,.46))
			for i in 4:
				var a:=i*PI*.5+.18+tight*.7
				for edge in [false,true]:
					draw_arc(Vector2.ZERO,34.-tight*14.,a,a+1.07,14,GOLD if edge else INK,3. if edge else 7.,true)
			draw_set_transform(Vector2.ZERO)
	draw_cores(focus)
	for entry in labels:_draw_foe_meter(entry[0],entry[1],entry[2])

func ink():
	for fx in game.sparks:
		if game.cam.is_position_behind(fx.pos):continue
		var p:Vector2=game.cam.unproject_position(fx.pos)
		var t:float=fx.age/fx.span
		# Avoid subpixel, zero-area triangles as the last sparks fade.
		if t>=.99:continue
		var radius:float=(98 if fx.heavy else 66)*(.69+.31*t)
		var count:=8 if fx.heavy else 5
		for k in count:
			var v:=Vector2.RIGHT.rotated(.53+k*2.39996)
			v.x*=fx.side
			v.y*=.71
			var s:float=radius*(.68+.29*cos(k*7.13))
			var start:=p+v*s*(.12+.69*t)
			var wing:=v.orthogonal()*(1.-t)*(4.1 if fx.heavy else 2.9)
			var tint:=BONE if k%3!=0 else HEAT
			tint.a=1.0-t*t
			draw_colored_polygon(PackedVector2Array([start-wing,p+v*s,start+wing]),tint)
		if t<.44:draw_circle(p,6*(1.-t),BONE)


func brush(a:Vector2,b:Vector2,width:float,color:Color):
	var edge:=(b-a).normalized().orthogonal()*width*.5
	draw_colored_polygon(PackedVector2Array([a-edge,b,a+edge]),color)

func boss_intro(w:float,h:float):
	var elapsed:float=game.INTRO_DURATION-game.intro_left
	var weight:=smoothstep(.035,.28,elapsed)*smoothstep(.045,.27,game.intro_left)
	var x:=w*.065-(1.-weight)*510.
	var y:=h*.77
	var bar:=h*.033
	draw_rect(Rect2(0,0,w,bar),INK)
	draw_rect(Rect2(0,h-bar,w,bar),INK)
	panel(Vector2(x-10,y+8),359,105,CUT,20)
	panel(Vector2(x-5,y),359,105,INK,20)
	panel(Vector2(x+20,y-28),183,33,HEAT,7)
	panel(Vector2(x+209,y-28),7,33,HEAT,7)
	panel(Vector2(x+221,y-28),3,33,HEAT,7)
	words("BOSS    /    03",x+48,y-4,22,INK,true)
	words("奶蛙王",x+39,y+84,79,Color("a2362d"),true)
	words("奶蛙王",x+35,y+80,79,BONE,true)
	panel(Vector2(x+303,y+23),15,60,CUT,12)
	panel(Vector2(x+325,y+23),6,60,CUT,12)

func draw_intro():
	var x:=size.x*.12
	var y:=size.y*.46
	panel(Vector2(x-20,y-81),460,116,CUT,18.)
	panel(Vector2(x-10,y-90),460,116,INK,18.)
	words("毅川揍我",x+25,y,92,BONE,true)
	pad_icon("□",Vector2(x+25,y+74),25.)
	words("开始",x+65,y+83,25,BONE,true)

func chevron(pt:Vector2,dir:Vector2,color:Color,r:float):
	for i in 2:
		var tip:=pt+dir*(i*r)
		var a:=tip-dir*r*.75
		draw_polyline(PackedVector2Array([a-dir.orthogonal()*r,tip,a+dir.orthogonal()*r]),color,3.4,true)

func star(p:Vector2,s:float,c:Color):
	var pts:=PackedVector2Array()
	for i in 8:
		pts.append(p+Vector2.from_angle(-.2+i*PI*.25)*s*(1. if i%2==0 else .36))
	draw_colored_polygon(pts,c)

const NAMES:=["","直拳","摆拳","贴身连拳","沉肩重拳","闪身反击","升龙","凌空连拳","断坠","飞身追击","贯空重拳","低扫","侧踢","重蹬","回旋踢","冲膝"]

func _draw():
	if not game:return
	if game.intro_active:
		draw_intro()
		if game.perfect_mode:assist_badge()
		return
	self_modulate=Color.WHITE
	if not game.hero:return
	var w:=size.x
	var h:=size.y
	var x:=w*.5
	if game.paused:
		draw_pause(x,h*.5)
		if game.perfect_mode:assist_badge()
		return
	if game.intro_left>0.:
		boss_intro(w,h)
		return
	if game.win_beat>0.:
		panel(Vector2.ZERO,w,35,INK)
		panel(Vector2(0,h-35),w,35,INK)
		panel(Vector2(0,h-38),w*(1.-game.win_beat/.76),3,HEAT)
		return
	if game.end:
		draw_results(x,h*.5)
		return
	if game.eyes.mode:return
	ink()
	var candidate=game.special.candidate()
	place_relay_marks()
	if game.finishing_shot:
		draw_combo(w)
		execution_stamp("过肩摔" if game.tech_kind==2 else "重蹬击飞")
		return
	annotation(candidate)
	draw_vitals()
	draw_skills()
	draw_objective(x)
	if not game.special.qte and not game.tech_kind and not game.flight.active and not game.shock.active and not game.slam.active:
		draw_shortcuts(h)
	draw_combo(w)
	if game.perfect_mode:assist_badge()
	if game.special.qte:
		execution_qte()
	elif game.slam.active:
		name_tag("天坠",GOLD,game.slam.accent())
	elif game.flight.active:
		draw_flight(x,h)
	elif game.shock.active:
		if game.shock.beat==game.shock.RELAY:draw_relay(x,h)
		else:execution_stamp("重蹬击飞")
	elif game.tech_kind==2:
		execution_stamp("过肩摔")
	else:
		if game.perfect_dodge and game.dash>0 and game.dash<=19 and not game.counter:
			name_tag("完美闪避",COOL)
		elif candidate!=null:
			execution_prompt()
		elif game.move:
			name_tag("双拳砸地" if game.ground_drop() else COMBO_NAMES.get(game.anim,NAMES[game.move]),HEAT if game.move>=11 else COOL)
		elif game.defense_t>0. and game.defense_text!="":
			name_tag(game.defense_text,COOL)

func draw_skills():
	for trigger in [2,3]:
		var remaining:float=game.special.cooldowns[trigger]
		var charged:=remaining<=0.
		var progress:=clampf(1.-remaining/game.special.DURATION[trigger],0.,1.)
		var p:=Vector2(31.+(trigger-2)*111.,85.)
		var tone:=COOL if trigger==2 else HEAT
		panel(p,104,33,INK,7.)
		panel(p+Vector2(6,3),36,24,tone if charged else EMPTY,5.)
		var button:="L2" if trigger==2 else "R2"
		if not on_pad():button="B" if trigger==2 else "U"
		words(button,p.x+27,p.y+21,17,INK if charged else BONE,true,1)
		var skill:="升龙" if trigger==2 else "砸地"
		if game.floor_time<=0.:skill="追击" if trigger==2 else "下压"
		words(skill if charged else "%.1f"%(ceilf(remaining*10.)*.1),p.x+75,p.y+21,16 if charged else 18,BONE if charged else tone,true,1)
		panel(p+Vector2(0,29),104,4,EMPTY,1.)
		panel(p+Vector2(0,29),104*progress,4,tone,1.)
	if game.dodge_buff>0.:
		var p:=Vector2(253,85)
		panel(p,99,33,INK,7.)
		chevron(p+Vector2(25,19),Vector2.UP,GOLD,6.)
		words("+%d%%"%roundi((game.DODGE_SCALE-1.)*100.),p.x+63.,p.y+22.,19,GOLD,true,1)
		panel(p+Vector2(0,29),99*minf(1.,game.dodge_buff/game.DODGE_TIME),4,GOLD,1.)

func execution_prompt():
	var mid:=Vector2(size.x*.5,size.y-75.)
	var pulse:=.5+.5*sin(game.clock*8.6)
	panel(mid-Vector2(226,27),439,61,CORE,13.)
	panel(mid-Vector2(223,31),439,60,INK,13.)
	panel(mid-Vector2(218,27),74,52,CORE.lerp(CUT,pulse*.45),12.)
	words("处决",mid.x-174,mid.y+7,21,BONE,true,1)
	break_keys("△+○",mid-Vector2(73.,1.),22.)
	words("过肩摔",mid.x-14,mid.y+6,17,BONE,true)
	panel(mid+Vector2(47,-20),2,39,EMPTY,7.)
	break_keys("□+×",mid+Vector2(112.,-1.),22.)
	words("击飞",mid.x+170,mid.y+6,17,BONE,true)

func execution_qte():
	var q=game.special
	var left:=clampf(q.left/q.WINDOW,0.,1.)
	var fresh:=smoothstep(.82,1.,left)
	var pulse:=clampf(q.flash,0.,1.)
	var accent:=CORE.lerp(GOLD,pulse)
	var mid:=Vector2(size.x*.5,size.y-112.)
	draw_set_transform(mid,-.055,Vector2.ONE)
	for i in 6:
		var side:=-1. if i%2 else 1.
		var p:=Vector2(side*92.,i*11.-28.)
		brush(p,p+Vector2(side*(70.+28.*cos(i*1.73)+fresh*44.),-9.),14.,INK if i%3 else accent)
	panel(Vector2(-138,-32),249,70,accent,22.)
	panel(Vector2(-132,-36),249,67,INK,19.)
	panel(Vector2(-125,-31),61,56,accent,16.)
	words("处决",-86,6,20,BONE,true,1)
	for i in 2:
		var p:=Vector2(69.+i*29.,0.)
		var complete:bool=i<q.index
		diamond(p,9.,COOL if complete else (BONE if i==q.index else EMPTY),2.5)
		if complete:
			draw_polyline(PackedVector2Array([p+Vector2(-5,0),p+Vector2(-1,4),p+Vector2(7,-5)]),COOL,3.,true)
			if pulse>.02:diamond(p,10.+(1.-pulse)*14.,Color(COOL,pulse),2.)
	draw_set_transform(Vector2.ZERO)
	var r:=43.+fresh*6.
	var col:=GOLD if left>.3 else CUT
	draw_circle(mid,r+11.,INK,true,-1,true)
	draw_arc(mid,r+3.,0.,TAU,72,EMPTY,6.,true)
	if left>.001:
		draw_arc(mid,r+3.,-PI*.5,TAU*left-PI*.5,72,col,6.,true)
		draw_circle(mid+Vector2.from_angle(TAU*left-PI*.5)*(r+3.),4.,BONE,true,-1,true)
	pad_icon(q.key,mid,r*.97)

func execution_stamp(move_name:String):
	if not game.special.lethal:
		name_tag(move_name,GOLD)
		return
	var mid:=Vector2(size.x*.5,size.y-66.)
	var flash:=clampf(game.special.flash,0.,1.)
	draw_set_transform(mid,-.054,Vector2.ONE*(1.+flash*.15))
	brush(Vector2(68,-12),Vector2(172,-35),21.,CORE)
	brush(Vector2(-64,16),Vector2(-174,31),19.,CORE)
	panel(Vector2(-119,-19),216,51,CORE,19.)
	panel(Vector2(-115,-25),216,48,INK,17.)
	panel(Vector2(-111,-21),79,40,GOLD,15.)
	words("绝杀",-65,7,21,INK,true,1)
	words(move_name,40,7,21,BONE,true,1)
	draw_set_transform(Vector2.ZERO)

func assist_badge():
	var p:=Vector2(size.x-118.,31)
	panel(p,81,35,INK,7.)
	panel(p+Vector2(4,3),47,29,GOLD,6.)
	words("F2",p.x+30,p.y+24,19,INK,true,1)
	star(p+Vector2(68,17),10.,GOLD)

func name_tag(title:String,tone:Color,pulse:=0.):
	var x:=size.x*.5
	var y:=size.y-79.
	var w:=bold.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,25).x+59.
	panel(Vector2(x-w*.5-10.,y+3.),w,44,tone,12.)
	panel(Vector2(x-w*.5-5.,y),w,44,INK,12.)
	words(title,x,y+31,25+roundi(2.*pulse),BONE,true,1)

func draw_flight(x:float,h:float):
	var f=game.flight
	var tone:=GOLD if f.finale else COOL
	var pos:=Vector2(x-150.,h-102.)
	panel(pos,300,56,INK,12.)
	var dial:=pos+Vector2(-14.,28.)
	draw_circle(dial,24.,INK,true,-1,true)
	draw_arc(dial,17.,0.,TAU,48,EMPTY,3.,true)
	var fraction:float=clampf(game.burst_time/f.DURATION,0.,1.)
	var hand:float=-PI*.5+TAU*fraction
	draw_arc(dial,17.,-PI*.5,hand,48,tone,3.,true)
	draw_line(dial,dial+Vector2.from_angle(hand)*12.,BONE,2.,true)
	draw_circle(dial,2.5,tone,true,-1,true)
	words("终焉连击" if f.finale else "爆气连击",x-70,h-66,23+roundi(f.tap_flash*2.),tone,true,1)
	for i in 4:
		pad_icon(["□","△","×","○"][i],Vector2(x+12.+i*36.,h-77.),16.+2.*f.tap_flash)

func draw_vitals():
	var burst:bool=game.burst_time>0.
	var ready:bool=game.energy>=100. and not burst and game.foes.any(game.flight._available)
	var charge:float=clampf(game.burst_time/6. if burst else game.energy*.01,0.,1.)
	var hue:=CUT if game.life<=game.MAX_LIFE*.25 else COOL
	var p:=Vector2(33,31)
	panel(p,321,49,INK,11)
	panel(p-Vector2(7,0),4,49,hue,11)
	var paw:=p+Vector2(32.,27.)
	for side in [-1.,1.]:
		draw_circle(paw+Vector2(side*12.,-5.),3.6,hue,true,-1,true)
		draw_circle(paw+Vector2(side*4.7,-12.),4.2,hue,true,-1,true)
		draw_circle(paw+Vector2(side*5.,6.),6.,hue,true,-1,true)
	draw_circle(paw+Vector2(0.,2.),7.2,hue,true,-1,true)
	var at:=p+Vector2(60.,12.)
	panel(at,195,12,EMPTY,3.)
	panel(at,195*clampf(game.life_lag/game.MAX_LIFE,0.,1.),12,CUT,3.)
	panel(at,195*clampf(game.life/game.MAX_LIFE,0.,1.),12,hue,3.)
	for i in range(1,4):panel(at+Vector2(48.75*i,0),2,12,INK,3.)
	words(str(ceili(game.life)),p.x+307,p.y+26,20,BONE,true,2)
	panel(at+Vector2(-3.,18.),195,6,EMPTY,2.)
	panel(at+Vector2(-3.,18.),195*charge,6,GOLD,2.)
	if ready:
		panel(Vector2(369,43),98,26,GOLD,5.)
		words("L3 + R3" if on_pad() else "X  爆气",421,62,17,INK,true,1)

const HUES:=[Color("fef3de"),Color("c4d3db"),Color("7fdad7"),Color("59eeb2"),Color("ffd260"),Color("ff864a"),Color("ff4769"),Color("fff495")]
# The S is an angled ink shape. Overprinted edges distinguish S / SS / SSS
# without relying on installed font weights or the palette.
const S_STROKE:=[Vector2(12,39),Vector2(18,16),Vector2(35,3),Vector2(82,0),
	Vector2(68,22),Vector2(40,22),Vector2(34,29),Vector2(67,39),
	Vector2(62,63),Vector2(44,79),Vector2(-4,84),Vector2(12,62),
	Vector2(36,61),Vector2(43,54),Vector2(14,45),Vector2(24,41)]

func emblem(rank:int,center:Vector2,zoom:float,burst:float=0.):
	if rank==0:return
	var hue:Color=HUES[rank]
	var copies:=maxi(1,rank-4)
	var sc:=zoom*(1.+.17*burst)
	draw_set_transform(center,-.058-.078*burst,Vector2(sc,sc))
	if rank>=5:
		for i in copies:
			var at:=Vector2((i-(copies-1)*.5)*53.-39.,-41.-i*1.4)
			var shape:=PackedVector2Array()
			for p in S_STROKE:shape.append(p+at)
			var border:=shape.duplicate()
			border.append(shape[0])
			var off:=Vector2(-3.,6.)
			var stamp:=PackedVector2Array()
			for v in border:stamp.append(v+off)
			draw_polyline(stamp,INK,16.,true)
			draw_polyline(stamp,Color("fe3b53") if rank==7 else Color("791636"),9.,true)
			draw_polyline(border,INK,8.,true)
			draw_colored_polygon(shape,hue)
			draw_line(at+Vector2(35,7),at+Vector2(72,4),BONE,3.,true)
			draw_line(at+Vector2(20,68),at+Vector2(40,65),Color(INK,.4),1.4,true)
	else:
		var pos:=Vector2(-bold.get_string_size(game.style.LABELS[rank],HORIZONTAL_ALIGNMENT_LEFT,-1,100).x*.5,33.)
		var matrix:=Transform2D(-.055,Vector2(sc,sc),.20,center)
		draw_set_transform_matrix(matrix)
		draw_string_outline(bold,pos+Vector2(-4,5),game.style.LABELS[rank],HORIZONTAL_ALIGNMENT_LEFT,-1,100,13,INK)
		draw_string(bold,pos+Vector2(-4,5),game.style.LABELS[rank],HORIZONTAL_ALIGNMENT_LEFT,-1,100,hue.darkened(.45))
		draw_string_outline(bold,pos,game.style.LABELS[rank],HORIZONTAL_ALIGNMENT_LEFT,-1,100,5,INK)
		draw_string(bold,pos,game.style.LABELS[rank],HORIZONTAL_ALIGNMENT_LEFT,-1,100,hue)
	draw_set_transform(Vector2.ZERO)

func draw_combo(w:float):
	var meter=game.style
	var rank:int=meter.tier
	var hue:Color=HUES[maxi(1,rank)]
	var t:float=clampf(meter.pulse/.4,0.,1.)
	var rise:=t*t if meter.ascend else 0.
	var peak:=rank==7
	var gx:=w-303.
	var y:=size.y*.633
	var base:=Vector2(w-177,y)
	var swatch:=Color("cc1836") if peak else hue.darkened(.51)
	# Two rough ink swipes behind the stamp. Its right edge stays clear at maximum zoom.
	for i in 13:
		var u:=float(i)/12.
		var start:=base+Vector2(-158.+u*80.+16.*sin(i*3.4),53.-u*85.)
		var length:=208.+29.*cos(i*4.48)
		var end:=start+Vector2(length,-28.-13.*u)
		draw_colored_polygon(PackedVector2Array([start,end,end+Vector2(-14,18),start+Vector2(49,3)]),INK if i<3 or i>10 else swatch)
	if rise>.02:
		for i in 13:
			var ray:=Vector2.RIGHT.rotated(.38+i*2.4)
			ray.y*=.62
			var p:=base+ray*(119.+22.*(1.-rise))
			draw_line(p,p+ray*(13.+16.*cos(i*1.3))*rise,Color(hue,t),3.,true)
	emblem(maxi(1,rank),base,1.40 if peak else 1.57,rise*.69)
	var line:=y+68
	panel(Vector2(gx,line),260,51,INK,10)
	panel(Vector2(gx+6,line+8),4,31,hue,6)
	words("×%d"%game.chain,gx+29,line+35,31,BONE,true)
	var pulse:=smoothstep(.38,.78,meter.notice)
	star(Vector2(gx+151,line+25),11.+pulse*2.,hue)
	words("%.1f"%meter.meter,gx+246,line+35,28,hue,true,2)
	panel(Vector2(gx,line+51),260,7,EMPTY,3)
	panel(Vector2(gx,line+51),260*meter.fill(),7,hue,3)
	if game.chain:
		panel(Vector2(gx+18,line+43),226*clampf(game.chain_t/game.combo_grace,0.,1.),3,BONE,1)
	if meter.notice>0.:
		var debit:bool=meter.delta<0.
		var tone:=CUT if debit else (GOLD if meter.last_perfect else COOL)
		var at:=Vector2(gx+171.+8.*pulse,line+62.)
		panel(at,76.,30.,INK,6.)
		if not debit and meter.last_perfect:star(at+Vector2(16,15),9.,tone)
		var value:String="-0.5" if debit else "+%d"%int(meter.delta)
		words(value,at.x+47,at.y+22,21,tone,true,1)
	if peak:
		panel(Vector2(gx+6,line+61),106,28,INK,6.)
		chevron(Vector2(gx+25,line+79),Vector2.UP,GOLD,6.)
		words("×1.5",gx+65,line+82,19,GOLD,true,1)

func elapsed(seconds:float)->String:
	return "%02d:%02d"%[floori(seconds/60.),floori(seconds)%60]

func draw_objective(x:float):
	if game.route:
		# Each wave owns a group of small slashes. Cleared ones go mint.
		var n:=0
		panel(Vector2(x-125.,33.),250,34,INK,8.)
		for i in game.circuit.WAVES.size():
			for j in game.circuit.WAVES[i]:
				var color:=COOL if n<game.kills else (GOLD if i+1==game.wave else EMPTY)
				panel(Vector2(x-110.+i*9.+n*9.,43.),5.5,14.,color,4.)
				n+=1
		words("%d/%d"%[game.kills,game.circuit.TOTAL],x+84,57,18,BONE,true,1)
		if boss_visible():
			var boss=game.elite
			panel(Vector2(x-165,78),80,26,HEAT,5.)
			words("奶蛙王",x-123,97,17,INK,true,1)
			_draw_foe_meter(boss,Rect2(x-75,78,240,26),boss==game.locked)
			var warning:float=boss.warning_progress()
			if warning>0.:telegraph(boss,Vector2(x,175.),warning)
	elif game.trial:
		panel(Vector2(x-87,32),174,36,DARK,6)
		words("%d/7   ·   %04.1f"%[game.kills,game.time_left],x,57,20,HEAT if game.time_left>8 else CUT,true,1)

const ARROW:={"left":Vector2.LEFT,"right":Vector2.RIGHT,"up":Vector2.UP,"down":Vector2.DOWN}
const ARROW_HUE:={"left":COOL,"right":HEAT,"up":Color("a3c4ff"),"down":Color("ff9ab5")}

func dpad_mark(at:Vector2,key:String,lit:bool):
	var dir:Vector2=ARROW[key]
	var hue:Color=ARROW_HUE[key] if lit else EMPTY
	draw_circle(at,18.,INK,true,-1,true)
	draw_circle(at,14.5,hue,true,-1,true)
	var tip:=at+dir*8.
	draw_line(at-dir*7.,tip,INK,3.,true)
	draw_polyline(PackedVector2Array([at+dir.orthogonal()*7.,tip,at-dir.orthogonal()*7.]),INK,3.,true)

var relay_marks:Dictionary={}

func place_relay_marks():
	relay_marks.clear()
	if not game.shock.active or game.shock.beat!=game.shock.RELAY:return
	var choices:Dictionary=game.shock.options()
	for key in choices:
		var bot=choices[key]
		if not is_instance_valid(bot) or bot.down:continue
		var point:Vector3=bot.aim(2.59 if bot.champion else 2.26)
		var at:Vector2=game.cam.unproject_position(point)
		if game.cam.is_position_behind(point):
			at=size*.5+Vector2(size.x*.41,size.y*.29)*ARROW[key]
		at.x=clampf(at.x,45.,size.x-45.)
		if at.x>size.x-360.:at.y=minf(at.y,size.y*.633-132.)
		at.y=clampf(at.y-32.,150. if at.x<425. else 98.,size.y*.65)
		var step_y:=41. if at.y<size.y*.38 else -41.
		# Separate stacked target markers before placing health bars.
		for i in relay_marks.size():
			var clash:=false
			for other:Vector2 in relay_marks.values():
				if other.distance_squared_to(at)<1600.:
					clash=true
					break
			if not clash:break
			at.y+=step_y
		relay_marks[key]=at

func draw_relay(x:float,h:float):
	if relay_marks.is_empty():return
	for key in relay_marks:dpad_mark(relay_marks[key],key,true)
	var hub:=Vector2(x,h-103.)
	panel(hub+Vector2(60,-17),137,34,INK,6.)
	words("十字键转火" if on_pad() else "方向键转火",hub.x+130,hub.y+7,18,COOL,true,1)
	var remaining:=clampf(game.shock.switch_left/game.shock.RELAY_TIME,0.,1.)
	draw_circle(hub,17.,INK,true,-1,true)
	draw_arc(hub,13.,-PI*.5,TAU*remaining-PI*.5,40,GOLD,2.5,true)
	star(hub,7.,GOLD)
	for key in ARROW:
		dpad_mark(hub+ARROW[key]*35.,key,relay_marks.has(key))

func draw_results(x:float,y:float):
	var won:bool=game.end==1
	var hue:=GOLD if won else CUT
	panel(Vector2.ZERO,size.x,size.y,Color("09191f63"))
	var p:=Vector2(x-223,y-112)
	panel(p+Vector2(-5,6),430,224,hue,23.)
	panel(p,430,224,INK,23.)
	var rank:int=game.style.LABELS.find(game.grade) if won and game.route else game.style.peak
	emblem(maxi(1,rank),Vector2(x-101,y-21),.86)
	var mid:=Vector2(x+94.,y-62.)
	if won:
		draw_polyline(PackedVector2Array([mid+Vector2(-69,0),mid+Vector2(-60,9),mid+Vector2(-43,-11)]),hue,5.,true)
	else:
		for i in [-1,1]:
			draw_line(mid+Vector2(-65,-10.*i),mid+Vector2(-45,10.*i),CUT,4.,true)
	words("%d/%d"%[game.kills,game.circuit.TOTAL if game.route else 7],mid.x-22,mid.y+9,25,BONE,true)
	star(mid+Vector2(-56,40),13.,hue)
	words("%.1f"%game.run_score,mid.x-22,mid.y+51,32,hue,true)
	draw_arc(mid+Vector2(-56,78),9.,0,TAU,24,COOL,2.5,true)
	draw_polyline(PackedVector2Array([mid+Vector2(-56,72),mid+Vector2(-56,78),mid+Vector2(-52,81)]),COOL,2.,true)
	words(elapsed(game.run_time if game.route else game.clock),mid.x-22,mid.y+86,20,BONE,true)
	panel(Vector2(x-180,y+43),346,1.5,EMPTY)
	if on_pad():
		pad_icon("×",Vector2(x-161,y+77),16.)
		words("重开",x-138,y+84,18,BONE,true)
		pad_icon("△",Vector2(x-54,y+77),16.)
		words("练习",x-31,y+84,18,BONE,true)
		words("触板  回标题",x+46,y+84,18,COOL,true)
	else:
		words("Enter  重开",x-96,y+84,19,BONE,true,1)
		words("退格  回标题",x+78,y+84,19,COOL,true,1)
	if game.assisted:assist_badge()

func draw_shortcuts(h:float):
	var pad:=on_pad()
	var practice:bool=not game.route and not game.trial
	var expanded:bool=practice and game.show_table
	var at:=Vector2(30.,h-(168. if expanded else 60.))
	var hint:="Options  暂停与操作" if pad else "Esc  暂停    F1  操作"
	if not game.enemies_attack:hint+="    敌方停手"
	if practice and not pad:hint+="    F3  练习表"
	if not expanded:
		panel(at,bold.get_string_size(hint,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+30.,32.,DARK,6.)
		words(hint,at.x+17,at.y+22,16,COOL,true)
		return
	panel(at,425.,138.,DARK,9.)
	panel(at+Vector2(9,0),425.,3.,COOL)
	words(hint,at.x+22,at.y+26,16,COOL,true)
	for i in 4:
		pad_action(["□","△","×","○"][i],["轻拳","重拳","轻腿","重腿"][i],at.x+20.+100.*i,at.y+53.,BONE)
	words("同键连打     L1 防御     R1 闪避     触板 跳跃" if pad else "同键连打     F 防御     Z 闪避     空格 跳跃",at.x+18,at.y+93,17,BONE)
	words("十字键上  闯关          十字键下  挑战" if pad else "Enter  闯关          T  挑战          V  冲锋",at.x+18,at.y+122,17,HEAT,true)

func draw_pause(x:float,y:float):
	var pad:=on_pad()
	panel(Vector2.ZERO,size.x,size.y,Color("08121bb0"))
	panel(Vector2(x-475,y-254),914,532,COOL,28.)
	panel(Vector2(x-468,y-264),914,532,INK,28.)
	for i in 2:panel(Vector2(x-403+i*14,y-227),8,29,COOL,6.)
	words("操作指南" if game.help else "暂停",x-356,y-202,27,BONE,true)
	var music_at:=Vector2(x-107,y-212)
	audio_mark(music_at,COOL)
	if not game.music_on:draw_line(music_at-Vector2(14,14),music_at+Vector2(14,14),CUT,3.,true)
	words(("L3" if pad else "F6")+"  音乐  "+("开" if game.music_on else "关"),x-80,y-205,19,BONE,true)
	words(("R3" if pad else "I")+"  敌方攻击  "+("开" if game.enemies_attack else "关"),x+155,y-205,19,HEAT,true)
	for dy in [-178.,-64.,48.,113.,185.]:panel(Vector2(x-411,y+dy),822,2,EMPTY)
	var pairs:=[["□","轻拳"],["△","重拳"],["×","轻腿"],["○","重腿"],["L2","升龙  3 s"],["R2","下砸  4.5 s"],["L1","防御"],["R1","闪避"]]
	if not pad:
		pairs[0][1]="轻拳 / 左键"
		pairs[2][1]="轻腿 / 右键"
		pairs[4][0]="B"
		pairs[5][0]="U"
		pairs[6][0]="F"
		pairs[7]=["Z","闪避 / Shift"]
	for i in pairs.size():
		pad_action(pairs[i][0],pairs[i][1],x-396.+207.*(i%4),y-144.+floori(i/4.)*46.,COOL if i<4 else HEAT)
	var flow:=[["左摇杆","移动"],["触板","跳跃"],["R3","锁定"],["十字左","切换目标"],["十字右","冲锋"],["L3 + R3","爆气"],["十字键","转火"],["上 / 下","闯关 / 挑战"]]
	if not pad:
		flow=[["WASD","移动"],["空格","跳跃"],["Q","锁定 / 中键"],["Tab","切换 / 滚轮"],["V","冲锋"],["X","爆气"],["方向键","转火"],["Enter / T","闯关 / 挑战"]]
	for i in flow.size():
		var pos:=Vector2(x-333.+207.*(i%4),y-25.+floori(i/4.)*45.)
		words(flow[i][0],pos.x,pos.y,17,HEAT,true,2)
		words(flow[i][1],pos.x+13,pos.y,17,BONE)
	core_mark(Vector2(x-384,y+80),8.,.65)
	words("处决",x-360,y+87,19,BONE,true)
	break_keys("△+○",Vector2(x-200,y+80.),17.)
	words("过肩摔",x-150,y+87,18,BONE,true)
	break_keys("□+×",Vector2(x+21,y+80.),17.)
	words("重蹬击飞",x+73,y+87,18,BONE,true)
	chevron(Vector2(x+198,y+80),Vector2.RIGHT,COOL,6.)
	words("QTE × 2  绝杀",x+240,y+87,19,GOLD,true)
	if pad:
		for i in 2:
			var mid:=Vector2(x-244.+256.*i,y+149.)
			var tint:=COOL if i==0 else HEAT
			words("左右  震动" if i==0 else "上下  命中",mid.x-11,mid.y+6,17,tint,true,2)
			var amount:float=game.rumble_strength if i==0 else game.contact_rumble
			for j in 5:
				panel(mid+Vector2(11+j*14,-7),10.,14.,tint if amount*5.>j+.5 else EMPTY,3.)
		words("同键连打接连招",x+212,y+155,18,BONE,true)
		for i in 3:
			var at:=Vector2(x-370.+172.*i,y+226)
			pad_icon(["□","△","×"][i],at,17.)
			words(["重开","练习","继续"][i],at.x+29,at.y+7,19,BONE,true)
		words("触板 / Back  回标题",x+176,y+233,18,COOL,true)
	else:
		words("F2  完美辅助  "+("开" if game.perfect_mode else "关"),x-394,y+155,18,GOLD,true)
		words("F3  练习表",x-142,y+155,18,BONE,true)
		words("F4  滤镜",x+54,y+155,18,BONE,true)
		words("同键连打接连招",x+223,y+155,18,BONE,true)
		words("Esc  继续",x-393,y+233,20,COOL,true)
		words("F5  重开",x-140,y+233,20,BONE,true)
		words("退格  回标题",x+223,y+233,20,BONE,true)
