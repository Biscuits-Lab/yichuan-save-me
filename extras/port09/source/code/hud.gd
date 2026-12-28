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

const KEYBOARD:={"□":"G","△":"J","×":"K","○":"M","L1":"Z","R1":"F","L2":"B","R2":"U"}

func on_pad()->bool:
	return game.get("pad")!=null and game.pad.active

func button_text(key:String)->String:
	return key if on_pad() else KEYBOARD.get(key,key)

func pad_icon(key:String,p:Vector2,r:float,ink:Color=BONE):
	if not FACE_TINT.has(key):
		words(button_text(key),p.x,p.y+r*.52,roundi(r*1.58),ink,true,1)
		return
	draw_circle(p,r,INK,true,-1,true)
	var tone:Color=FACE_TINT[key]
	if not on_pad():
		draw_arc(p,r*.89,0.,TAU,40,tone,maxf(1.3,r*.07),true)
		words(KEYBOARD[key],p.x,p.y+r*.43,roundi(r*1.21),tone,true,1)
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

func chord_icons(a:String,b:String,p:Vector2):
	pad_icon(a,p,15.)
	words("+",p.x+21.,p.y+6,18,BONE,true,1)
	pad_icon(b,p+Vector2(42,0),15.)

func audio_mark(pos:Vector2,tint:Color):
	draw_circle(pos+Vector2(-8,7),5.,tint,true,-1,true)
	draw_circle(pos+Vector2(6,4),5.,tint,true,-1,true)
	draw_polyline(PackedVector2Array([pos+Vector2(-4,6),pos+Vector2(-4,-8),pos+Vector2(10,-11),pos+Vector2(10,4)]),tint,3.,true)

func diamond(p:Vector2,r:float,c:Color,th:float):
	draw_polyline(PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r,p+Vector2.UP*r]),c,th,true)

const GOLD:=Color("ffce58")
const EMPTY:=Color("394852")

func execution_meter(at:Vector2,w:float,value:float):
	var full:=value>=1.
	var tint:=GOLD if full else HEAT
	panel(at,w,5.,EMPTY)
	panel(at,w*clampf(value,0.,1.),5.,tint)
	if full:panel(at,w,1.,BONE)
	for i in range(1,5):
		panel(at+Vector2(w*i*.2-1.,0.),1.5,5.,INK,1.)

# Keep a brief missing-health strip even for light taps that the simulation
# resolves within a frame. Slots are reused across waves and round resets.
var _health_echo:Dictionary={}

func _hp_afterimage(e)->float:
	var state:Dictionary=_health_echo.get(e.serial,{})
	if state.is_empty() or state.id!=e.get_instance_id() or e.hp>state.hp:
		state={"id":e.get_instance_id(),"hp":e.hp,"tail":e.display_hp if game.clock-e.last_hit<.25 else e.hp,"time":game.music_time}
		_health_echo[e.serial]=state
	var fade:=smoothstep(.15,.52,game.music_time-state.time)
	var shown:=lerpf(state.tail,state.hp,fade)
	if e.hp<state.hp:
		state.time=game.music_time
		state.tail=shown
		state.hp=e.hp
	return maxf(shown,e.hp)

func _hp_keepouts()->Array[Rect2]:
	var mid:=size.x*.5
	var blocked:Array[Rect2]=[
		Rect2(size.x-376,0,376,84),
		Rect2(size.x-360,size.y*.633-126,360,305)]
	if game.route or game.trial:blocked.append(Rect2(mid-202,0,404,164 if boss_visible() else 82))
	var reaction:Rect2=game.reactions.beat_bounds()
	if reaction.has_area():blocked.append(reaction)
	blocked.append(Rect2(0,0,478 if game.energy>=100. else 383,88))
	if game.shock.active:
		blocked.append(Rect2(mid-350,size.y-180,700,180))
		if game.shock.beat==10:
			for bot in [game.shock.left_target,game.shock.right_target]:
				if not is_instance_valid(bot) or bot.down:continue
				var head:Vector3=bot.aim(2.59 if bot.champion else 2.26)
				var at:Vector2=game.cam.unproject_position(head)
				if game.cam.is_position_behind(head) or at.x<75. or at.x>size.x-75.:
					at=Vector2(81. if bot==game.shock.left_target else size.x-81.,size.y*.34)
				else:
					at.y=clampf(at.y-30.,95. if at.x<425. else 65.,size.y*.62)
				blocked.append(Rect2(at-Vector2(65,23),Vector2(130,61)))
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
	var tone:=CUT if low else (BONE if active else COOL)
	var accent:=GOLD if active else (HEAT if e.champion else tone)
	var track:=at+Vector2(34,5)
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
	panel(track,width,10.,EMPTY,1.5)
	panel(track,trail,10.,Color("96554b") if low else CUT,1.5)
	panel(track,filled,10.,tone.lerp(Color.WHITE,fresh*.88),1.5)
	for i in range(1,4):
		panel(track+Vector2(roundf(width*i*.25),0),1.5,4.,INK,1.)
	if fresh>0.:
		panel(track+Vector2(filled-1.,-1.),2.,12.,Color(BONE,fresh),1.5)
	execution_meter(track+Vector2(-1,12),width,e.execution)
	if e.hp>.051:
		var value:=String.num(ceilf(e.hp*10.-.0001)*.1,1).trim_suffix(".0")
		words(value,at.x+w-25,at.y+19,16,CUT if low else (GOLD if active else BONE),true,1)
	else:
		var crack:=at+Vector2(w-15.,13.)
		diamond(crack,7.,CUT,2.)
		draw_polyline(PackedVector2Array([crack+Vector2(3,-9),crack+Vector2(-3,1),crack+Vector2(3,-1),crack+Vector2(-3,9)]),BONE,2.,true)
	if e.execution>=1.:
		var ready:=track+Vector2(width-4.,14.)
		diamond(ready,5.,INK,4.)
		diamond(ready,5.,GOLD,2.)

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

func annotation():
	if game.end or game.paused:return
	var focus=game.locked
	if game.tech_kind==2 and is_instance_valid(game.throw_target):focus=game.throw_target
	if game.shock.active:focus=game.shock.target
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
		if e.down or e.emerging or not e.is_visible_in_tree() or game.cam.is_position_behind(e.aim()):continue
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
			var box:=_hp_slot(top,178. if active else 150.,blocked)
			if not box.has_area():continue
			blocked.append(box)
			labels.append([actor,box,active])
			var pin:=Vector2(clampf(top.x,box.position.x+8.,box.end.x-8.),box.end.y)
			var dot:=top-Vector2(0,6)
			if dot.y>pin.y and pin.distance_to(dot)>24. and dot.y>=85. and dot.y<size.y-163.:
				draw_line(pin,dot,Color(INK,.85),3.,true)
				draw_line(pin,dot,GOLD if active else Color(BONE,.86),1.3,true)
				draw_circle(dot,2.2,GOLD if active else INK)
		if active and not game.shock.active and not game.flight.active and not game.slam.active and not game.tech_kind:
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
	for entry in labels:_draw_foe_meter(entry[0],entry[1],entry[2])

func ink():
	for fx in game.sparks:
		if game.cam.is_position_behind(fx.pos):continue
		var p:Vector2=game.cam.unproject_position(fx.pos)
		var t:float=fx.age/fx.span
		# Avoid subpixel, zero-area triangles at the tail of a held beat.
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
	if on_pad():pad_icon("□",Vector2(x+25,y+74),25.)
	else:words("Enter",x+20,y+83,23,COOL,true,1)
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
	annotation()
	draw_vitals()
	draw_objective(x)
	draw_combo(w)
	if game.perfect_mode:assist_badge()
	if game.flight.active:
		draw_flight(x,h)
	elif game.shock.active:
		if game.tech_kind or game.shock.chasing:return
		if game.shock.retry_beat:counter_bar(x,h)
		elif game.shock.beat or game.shock.successes:draw_shock(x,h-132.)
	elif not game.tech_kind and not game.slam.active:
		guard_alert()
		draw_shortcuts(h)

func guard_alert():
	for bot in game.foes:
		if bot.down or bot.attack<=0.:continue
		var t:float=bot.warning_progress()
		if t<=0.:continue
		var head:Vector3=bot.rig.point("head")
		var p:Vector2=game.cam.unproject_position(head)
		if game.cam.is_position_behind(head):
			p=Vector2(56. if game.cam.basis.x.dot(head-game.cam.position)<0. else size.x-56.,size.y*.48)
		var edge:=1. if p.x<size.x*.5 else -1.
		p.x=clampf(p.x+edge*66.,55.,size.x-55.)
		p.y=clampf(p.y-18.,96.,size.y-170.)
		var col:=COOL if game.guarding else CUT
		var r:=lerpf(42.,24.,t)
		draw_circle(p,23.,INK)
		draw_arc(p,r,0.,TAU,40,INK,6.,true)
		draw_arc(p,r,-PI*.5,TAU*(1.-t)-PI*.5,40,col,3.,true)
		diamond(p,12.,GOLD if bot==game.counter_source else col,3.)
		chevron(p-Vector2(edge*(r+5.),0.),Vector2.LEFT*edge,col,6.)

func assist_badge():
	var p:=Vector2(size.x-118.,31)
	panel(p,81,35,INK,7.)
	panel(p+Vector2(4,3),47,29,GOLD,6.)
	words("F2",p.x+30,p.y+24,19,INK,true,1)
	star(p+Vector2(68,17),10.,GOLD)

func draw_flight(x:float,h:float):
	var f=game.flight
	var p:=Vector2(x-98.,h-100.)
	panel(p,188.,60.,INK,9.)
	for i in f.MAX_TAPS:
		var at:=p+Vector2(29.+i*44.,24.)
		pad_icon(["□","△","×","○"][i],at,16.+2.*f.tap_flash)
		var col:=GOLD if i<f.combo else (BONE if i<f.taps else EMPTY)
		panel(at+Vector2(-19.,20.),34.,5.,col,2.)
	panel(p+Vector2(-1,56),188.*clampf(game.burst_time/f.DURATION,0.,1.),4.,GOLD,2.)

func counter_bar(x:float,h:float):
	var delta:float=game.riposte_due-game.music_time
	var y:=h-108.
	var live:bool=absf(delta)<=game.PARRY_WINDOW
	panel(Vector2(x-151,y),294,62,INK,8.)
	for i in 2:
		var mid:=x-58.+i*116.
		var selected:bool=game.counter_source!=null and game.counter_evade==(i==0)
		var c:=GOLD if live or selected else (COOL if i==0 else HEAT)
		panel(Vector2(mid-30,y+8),56,32,c,4.)
		words(button_text("L1" if i==0 else "R1"),mid,y+31,21,INK,true,1)
	diamond(Vector2(x,y+24),9.,CUT,3.)
	panel(Vector2(x-128,y+49),256,3,EMPTY)
	panel(Vector2(x-23,y+47),46,7,GOLD,2.)
	draw_circle(Vector2(x-clampf(delta*164.,-128.,128.),y+50),6.,BONE,true,-1,true)

func draw_vitals():
	var burst:bool=game.burst_time>0.
	var ready:bool=game.energy>=100. and not burst
	var charge:float=clampf(game.burst_time/game.flight.DURATION if burst else game.energy*.01,0.,1.)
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
	if game.needs_break:
		words("破防",at.x+223.,at.y+26.,15,CUT,true,1)
	elif game.shock.active:
		for i in 4:panel(at+Vector2(205.+i*11.,17.),8,8,GOLD if i<game.shock.group_number() else EMPTY,2.)
	elif game.auto_music and not burst:
		for i in game.MUSIC_HITS:panel(at+Vector2(206.+i*15.,17.),11.,7.,COOL if i<game.rhythm_hits else EMPTY,2.)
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
	panel(Vector2(gx,line),251,41,INK,9.)
	words("×%d"%game.chain,gx+21,line+29,28,BONE,true)
	var tone:=CUT if meter.delta<0 else (GOLD if meter.last_perfect else hue)
	if meter.notice<=0.:tone=hue
	star(Vector2(gx+158,line+20),9.+3.*smoothstep(.38,.65,meter.notice),tone)
	words(String.num(meter.meter,1).trim_suffix(".0"),gx+237,line+29,26,tone,true,2)
	panel(Vector2(gx,line+41),251,6,EMPTY,2.)
	panel(Vector2(gx,line+41),251*meter.meter/meter.CAP,6,hue,2.)
	for index in range(2,8):
		panel(Vector2(gx+251.*meter.FLOORS[index]/meter.CAP,line+41.),2.,6.,INK,1.)
	if game.chain:
		panel(Vector2(gx+12,line+36),108*clampf(game.chain_t/game.combo_grace,0.,1.),2,BONE,1)

func elapsed(seconds:float)->String:
	return "%02d:%02d"%[floori(seconds/60.),floori(seconds)%60]

func draw_objective(x:float):
	if game.route:
		# Each wave owns a group of small slashes. Cleared ones go mint.
		var n:=0
		panel(Vector2(x-113.,33.),222,34,INK,8.)
		for i in game.circuit.WAVES.size():
			for j in game.circuit.WAVES[i]:
				var color:=COOL if n<game.kills else (GOLD if i+1==game.wave else EMPTY)
				panel(Vector2(x-94.+i*11.+n*11.,43.),7.,14.,color,4.)
				n+=1
		words("%d/%d"%[game.kills,game.circuit.TOTAL],x+70,57,18,BONE,true,1)
		if boss_visible():
			var boss=game.elite
			panel(Vector2(x-165,78),80,26,HEAT,5.)
			words("奶蛙王",x-123,97,17,INK,true,1)
			_draw_foe_meter(boss,Rect2(x-75,78,240,26),boss==game.locked)
			var warning:float=boss.warning_progress()
			if warning>0. and Pear.TABLE.has(boss.current):telegraph(boss,Vector2(x,175.),warning)
	elif game.trial:
		panel(Vector2(x-87,32),174,36,DARK,6)
		words("%d/7   ·   %04.1f"%[game.kills,game.time_left],x,57,20,HEAT if game.time_left>8 else CUT,true,1)

func chase_marks():
	var q=game.shock
	for side in [-1,1]:
		var bot=q.left_target if side<0 else q.right_target
		if not is_instance_valid(bot) or bot.down:continue
		var tint:=COOL if side<0 else HEAT
		var key:=button_text("L1" if side<0 else "R1")
		var point:Vector3=bot.aim(2.26 if not bot.champion else 2.59)
		var at:Vector2=game.cam.unproject_position(point)
		var edge:bool=game.cam.is_position_behind(point) or at.x<75. or at.x>size.x-75.
		if edge:
			at=Vector2(81. if side<0 else size.x-81.,size.y*.34)
		else:
			at.y=clampf(at.y-30.,95. if at.x<425. else 65.,size.y*.62)
		var direction:Vector2=Vector2.RIGHT*side if edge else Vector2.DOWN
		var tip:Vector2=at+direction*(37. if edge else 22.)
		panel(at-Vector2(28,16),52,32,INK,6)
		words(key,at.x,at.y+7,20,tint,true,1)
		draw_colored_polygon(PackedVector2Array([tip-direction.orthogonal()*8.,tip+direction.orthogonal()*8.,tip+direction*9.]),tint)

func perfect_echo(p:Vector2,life:float,streak:int):
	var power:=clampf(streak*.14,0.,1.)
	var sweep:=1.-life*life
	var radius:=56.+sweep*(72.+9.*power)
	var gold:=Color(GOLD,.94*smoothstep(.0,.55,life))
	draw_set_transform(p,-.08,Vector2(1.,.40))
	for i in 2:
		var r:=radius-19.*i
		var phase:=sweep*.84+i*1.14
		for side in [0.,PI]:
			draw_arc(Vector2.ZERO,r,phase+side,phase+side+2.24,32,Color(INK,gold.a*.86),9.-i*3.,true)
			draw_arc(Vector2.ZERO,r,phase+side,phase+side+2.24,32,gold,5.-i*2.,true)
	# Short ink flecks follow the rim. The footprint stays beside the action.
	for i in 12:
		var v:=Vector2.from_angle(i*TAU/12.+.16)
		var start:=v*(radius+7.+3.*sin(i*7.))
		var span:float=12.+life*(21.+power*13.) if i%3==0 else 10.+life*8.
		brush(start,start+v*span,5.+2.*power,gold)

func rhythm_rail(base:Vector2,pulse:float,active:bool):
	var q=game.shock
	var at:=base+Vector2(306.,99.)
	var speed:float=278./maxf(q.beat_gap()*game.BEAT_SEC,q.lead_time)
	var left:float=q.beat_left() if active else 0.
	var window:float=q.beat_window()
	var clean:=active and absf(left)<=window
	var deadline:float=maxf(0.,left+q.grace())
	var late:=active and left< -window
	var open:float=minf(278.,q.early_limit()*speed)
	var limit:float=minf(278.,q.grace()*speed)
	var zone:=clampf(window*speed,5.,140.)
	var tint:=GOLD if clean else Color("ce9142")
	panel(at-Vector2(306,15),612,30,INK,5.)
	panel(at-Vector2(279,3),558,6,EMPTY)
	if active:
		panel(at-Vector2(open,3.),open+limit,6.,COOL)
		panel(at+Vector2(limit,-10.),3.,20.,CUT,1.)
		for i in 3:panel(at+Vector2(limit+6.+i*7.,-4.),3.,8.,CUT,3.)
	panel(at-Vector2(zone,5),zone*2.,10,tint,2.)
	for i in range(-4,5):
		if i==0:continue
		var tick:=at+Vector2(i*69.5,0.)
		var ht:=5. if i%2 else 8.
		if not active or tick.x<at.x-open or tick.x>at.x+limit+25.:
			draw_line(tick-Vector2(0,ht),tick+Vector2(0,ht),Color("758691"),2.)
	diamond(at,8.+3.*pulse,GOLD,2.)
	if active:
		var cursor:=at+Vector2(clampf(-left*speed,-278.,278.),0.)
		if late:
			panel(cursor-Vector2(0.,4.),deadline*speed,8.,CUT)
		draw_line(cursor-Vector2(0,11),cursor+Vector2(0,11),INK,8.)
		draw_line(cursor-Vector2(0,11),cursor+Vector2(0,11),BONE,4.)
		if clean:draw_circle(cursor,5.5,BONE,true,-1,true)
	elif q.feedback>0. and q.last_sync:
		for side in [-1,1]:
			var echo:=at+Vector2(side*270.*(1.-q.feedback*q.feedback),0.)
			panel(echo-Vector2(3.,9.),5.,18.,Color(GOLD,q.feedback),4.)

func draw_shock(x:float,y:float):
	var q=game.shock
	var beat:int=q.beat
	var active:=beat>0
	var idx:int=beat if active else q.successes
	var pulse:=1.-smoothstep(.0,.35,q.rhythm_phase())
	var base:=Vector2(x-306.,y-9.)
	var mid:=base+Vector2(306.,54.)
	if beat==q.RELAY:chase_marks()
	var tone:=GOLD if q.queued_tap or q.last_sync and not active else COOL
	if q.wrong>0. or (active and beat!=q.RELAY and q.beat_left()< -q.beat_window()):tone=CUT
	var fork:bool=beat==q.CHOICE or (beat==q.RELAY and not q.target.down)
	if fork:
		for side in [-1,1]:
			var tint:=COOL if side<0 else HEAT
			var p:=mid+Vector2(side*68.,0.)
			panel(p-Vector2(57,23),108,46,INK,6.)
			words(button_text("L2" if side<0 else "R2"),p.x-9,p.y+8,23,tint,true,1)
			chevron(p+Vector2(28.,4.*side),Vector2.DOWN*side,tint,7.)
	elif beat==q.RELAY:
		star(mid,11.+4.*pulse,GOLD)
		for side in [-1,1]:
			var bot=q.left_target if side<0 else q.right_target
			if not is_instance_valid(bot) or bot.down:continue
			var at:=mid+Vector2(85.*side,0.)
			panel(at-Vector2(60,22),113,44,INK,7.)
			var hue:=COOL if side<0 else HEAT
			words(button_text("L1" if side<0 else "R1"),at.x-10.*side,at.y+8,23,hue,true,1)
			chevron(at+Vector2(side*25,0),Vector2.RIGHT*side,hue,8.)
	elif idx>0 and idx<q.WORDS.size():
		var key:String=q.PAD[idx]
		var free:bool=q.group_number()==4 and not q.finishing
		if q.finishing:key="L2" if q.branch==q.LAUNCH else "R2"
		var matched:bool=not active or q.queued_tap
		var lit:=GOLD if matched and (q.queued_tap or q.last_sync) else tone
		var error:bool=q.wrong>0.
		var edge:=CUT if error else lit
		var focus:=mid+Vector2(4.*sin(q.wrong*101.) if error else 0.,0.)
		# The large key is the current note. Show only the remaining keys
		# on its right so a group of four never reads as five presses.
		var ordinal:=idx-5 if idx>q.CHOICE else idx
		if FACE_TINT.has(key):
			for i in 4:
				var done:bool=i<ordinal-1 or (matched and i==ordinal-1)
				panel(mid+Vector2(-158.+i*29.,-4.),25,9,INK,2.)
				panel(mid+Vector2(-156.+i*29.,-2.),21,5,lit if done else EMPTY,2.)
		var radius:float=27.+1.5*pulse+1.8*q.tap_flash
		draw_circle(focus,radius+6.,INK,true,-1,true)
		draw_circle(focus,radius+3.,edge,true,-1,true)
		if free:
			draw_circle(focus,radius,INK,true,-1,true)
			star(focus,15.+pulse*3.,GOLD)
			for i in 4:
				var at:=mid+Vector2(70.+i*43.,0.)
				var accent:float=q.tap_flash if q.tap_icon==q.ICON[i] else 0.
				draw_circle(at,18.+accent*3.,GOLD,true,-1,true)
				pad_icon(q.ICON[i],at,16.)
		else:
			if not FACE_TINT.has(key):draw_circle(focus,radius,INK,true,-1,true)
			pad_icon(key,focus,radius if FACE_TINT.has(key) else 16.)
		if not free and FACE_TINT.has(key):
			for i in range(1,5-ordinal):
				var at:=mid+Vector2(20.+i*54.,0.)
				draw_circle(at,20.,EMPTY,true,-1,true)
				pad_icon(q.PAD[idx+i],at,18.25)
	if beat!=q.RELAY:rhythm_rail(base,pulse,active)
	if q.feedback>0. and q.last_sync:
		perfect_echo(mid+Vector2(0,45),q.feedback,q.streak)
		draw_set_transform(Vector2.ZERO)
		star(mid+Vector2(0,45),14.*q.feedback,GOLD)

func draw_results(x:float,y:float):
	var won:bool=game.end==1
	var hue:=GOLD if won else CUT
	var s=game.style
	var rank:int=s.LABELS.find(s.result(game.run_score))
	panel(Vector2.ZERO,size.x,size.y,Color("09191f73"))
	var base:=Vector2(x-295,y-151)
	panel(base+Vector2(-6,6),566,302,hue,24.)
	panel(base,566,302,INK,24.)
	emblem(maxi(1,rank),Vector2(x-135,y-49),1.05)
	var l:=x+4
	if won:
		var vals:=[s.timing_points(),s.flow_points(),s.guard_points()]
		for i in 3:
			var row:=y-94+i*42
			var tone:Color=[GOLD,COOL,HEAT][i]
			words(["节奏","连贯","防守"][i],l,row,17,BONE)
			panel(Vector2(l+49,row-11),123,8,EMPTY,2.)
			panel(Vector2(l+49,row-11),123.*vals[i]/[600.,250.,150.][i],8,tone,2.)
			words(str(vals[i]),l+233,row,21,tone,true,2)
	else:
		words("%d / %d"%[game.kills,game.circuit.TOTAL if game.route else 7],l+73,y-42,40,BONE,true,1)
	var mid:=Vector2(x-140.,y+45.)
	star(mid-Vector2(69,13),14.,hue)
	words(str(int(game.run_score)),mid.x+12.,mid.y,42,hue,true,1)
	draw_arc(Vector2(l+9,y+32),9.,0,TAU,24,COOL,2.5,true)
	draw_polyline(PackedVector2Array([Vector2(l+9,y+26),Vector2(l+9,y+32),Vector2(l+14,y+35)]),COOL,2.,true)
	words(elapsed(game.run_time if game.route else game.clock),l+29,y+39,20,BONE,true)
	if game.route and not game.assisted:
		star(Vector2(l+143,y+31),10.,GOLD if game.new_record else COOL)
		words("新纪录" if game.new_record else str(int(game.high_score)),l+233,y+38,18,GOLD if game.new_record else COOL,true,2)
	panel(Vector2(x-232,y+70),464,1.5,EMPTY)
	if on_pad():
		pad_icon("×",Vector2(x-201,y+108),16.)
		words("重开",x-176,y+115,18,BONE,true)
		pad_icon("△",Vector2(x-65,y+108),16.)
		words("练习",x-39,y+115,18,BONE,true)
		words("触板 / Back  回标题",x+64,y+115,18,COOL,true)
	else:
		words("Enter  重开",x-109,y+115,19,BONE,true,1)
		words("退格  回标题",x+97,y+115,19,COOL,true,1)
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
	words("L1 闪避    R1 轻按摔 / 长按防    触板 跳跃" if pad else "Z 闪避    F 轻按摔 / 长按防    空格 跳跃",at.x+18,at.y+93,17,BONE)
	words("十字键上  闯关          十字键下  挑战" if pad else "Enter  闯关          T  挑战          V  冲膝",at.x+18,at.y+122,17,HEAT,true)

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
	var pairs:=[["□","轻拳"],["△","重拳"],["×","轻腿"],["○","重腿"],["L2","挑飞"],["R2","击倒"],["L1","闪避"],["R1","轻按摔 / 长按防"]]
	if not pad:
		pairs[0][1]="轻拳 / 左键"
		pairs[2][1]="轻腿 / 右键"
		pairs[6][1]="闪避 / Shift"
	for i in pairs.size():
		pad_action(pairs[i][0],pairs[i][1],x-396.+207.*(i%4),y-144.+floori(i/4.)*46.,COOL if i<4 else HEAT)
	var flow:=[["左摇杆","移动"],["触板","跳跃"],["R3","锁定"],["右摇杆","横拨切换"],["十字右","冲膝"],["L3 + R3","爆气"],["十字下","退出连段"],["上 / 下","闯关 / 挑战"]]
	if not pad:
		flow=[["WASD","移动"],["空格","跳跃"],["Q","锁定 / 中键"],["Tab","切换 / 滚轮"],["V","冲膝"],["X","爆气"],["方向下","退出连段"],["Enter / T","闯关 / 挑战"]]
	for i in flow.size():
		var pos:=Vector2(x-333.+207.*(i%4),y-25.+floori(i/4.)*45.)
		words(flow[i][0],pos.x,pos.y,17,HEAT,true,2)
		words(flow[i][1],pos.x+13,pos.y,17,BONE)
	words("近身",x-401,y+87,18,BONE,true)
	chord_icons("□","×",Vector2(x-326,y+80))
	words("或",x-250,y+87,17,BONE,true,1)
	chord_icons("△","○",Vector2(x-212,y+80))
	words("入拍",x-136,y+87,18,COOL,true)
	words("L1 / R1  反摔或转火" if pad else "Z / F  反摔或转火",x-40,y+87,18,BONE,true)
	words("L2 / R2  终结" if pad else "B / U  终结",x+225,y+87,18,GOLD,true)
	if pad:
		for i in 2:
			var mid:=Vector2(x-244.+256.*i,y+149.)
			var tint:=COOL if i==0 else HEAT
			words("左右  总震动" if i==0 else "上下  音乐震动",mid.x-11,mid.y+6,17,tint,true,2)
			var amount:float=game.rumble_strength if i==0 else game.music_rumble
			for j in 5:
				panel(mid+Vector2(11+j*14,-7),10.,14.,tint if amount*5.>j+.5 else EMPTY,3.)
		words("连续命中三次入拍",x+212,y+155,18,BONE,true)
		for i in 3:
			var at:=Vector2(x-370.+172.*i,y+226)
			pad_icon(["□","△","×"][i],at,17.)
			words(["重开","练习","继续"][i],at.x+29,at.y+7,19,BONE,true)
		words("触板 / Back  回标题",x+176,y+233,18,COOL,true)
	else:
		words("F2  完美辅助  "+("开" if game.perfect_mode else "关"),x-394,y+155,18,GOLD,true)
		words("F3  练习表",x-142,y+155,18,BONE,true)
		words("F4  滤镜",x+54,y+155,18,BONE,true)
		words("连续命中三次入拍",x+223,y+155,18,BONE,true)
		words("Esc  继续",x-393,y+233,20,COOL,true)
		words("F5  重开",x-140,y+233,20,BONE,true)
		words("退格  回标题",x+223,y+233,20,BONE,true)
