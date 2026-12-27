extends Control

const Pear=preload("res://code/pear_moves.gd")

const DARK=Color("101e29eb")
const INK=Color("0c1822")
const BONE=Color("f3f1df")
const COOL=Color("93e1d6")
const HEAT=Color("ffbc6c")
const CUT=Color("ff7355")
const ATTACK_KEYS:="GHJKLNVBM"
const TECHNIQUES:=["直拳","摆拳","重砸","低扫","高扫","正踹","冲膝","挑空","旋风踢"]
const AIR_TECHNIQUES:={0:"连打",7:"追敌",8:"下劈"}
var show_sheet:=true
var pressed_slot:=-1
var pressed_at:=-1.0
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

func _unhandled_key_input(event:InputEvent):
	if not game or game.route or game.trial or game.end or game.paused:return
	if not event is InputEventKey or not event.pressed or event.echo:return
	if event.keycode==KEY_F3:
		show_sheet=not show_sheet
		get_viewport().set_input_as_handled()
		queue_redraw()
		return
	var code:int=event.physical_keycode if event.physical_keycode else event.keycode
	if code<KEY_A or code>KEY_Z:return
	var index:=ATTACK_KEYS.find(String.chr(code))
	if index>=0:
		pressed_slot=index
		pressed_at=game.clock

func panel(at:Vector2,w:float,h:float,c:Color,slant:=0.0):
	if w<=0 or h<=0:return
	draw_colored_polygon(PackedVector2Array([at+Vector2(slant,0),at+Vector2(w+slant,0),at+Vector2(w,h),at+Vector2(0,h)]),c)

func words(s:String,x:float,y:float,px:int,c:Color=BONE,strong:=false,align:=0):
	var f:Font=bold if strong else font
	if align:
		x-=f.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x*(.5 if align==1 else 1.)
	draw_string(f,Vector2(roundf(x),roundf(y)),s,HORIZONTAL_ALIGNMENT_LEFT,-1,px,c)

# Face symbols are geometry, so the combat and pause screens work without a symbol font.
const FACE_TINT:={"□":Color("ff9ab5"),"△":Color("70eed5"),"×":Color("9ccaff"),"○":Color("ff897a")}

func on_pad()->bool:
	return game.get("pad")!=null and game.pad.active

func pad_icon(key:String,p:Vector2,r:float,ink:Color=BONE):
	if not FACE_TINT.has(key):
		words(key,p.x,p.y+r*.58,roundi(r*1.58),ink,true,1)
		return
	draw_circle(p,r,INK,true,-1,true)
	var tone:Color=FACE_TINT[key]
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
	pad_icon(button,Vector2(x+19,cy),12.,INK)
	words(title,x+46,cy+6,17,BONE)

func pad_sheet(bottom:float):
	var y:=bottom-144.
	var air:bool=game.floor_time<=0 and not game.player.is_on_floor()
	var alt:bool=game.pad.modified and not air
	var accent:=HEAT if alt else COOL
	panel(Vector2(29,y),391,144,Color("0c1822ed"),8)
	panel(Vector2(37,y),391,3,accent)
	words("PORT 09    /    "+("空中" if air else "练习"),52,y+26,16,accent,true)
	words("空中追击" if air else ("L2    武技" if alt else "按住 L2    切换武技"),405,y+26,15,accent,false,2)
	var buttons:=["□","△","R1","L1","R2","L3","×","○","R3"]
	var labels:=["连拳","连踢","重砸","挑空","冲膝","爆气","跳跃","闪避","锁定"]
	if alt:labels=["摆拳","正踹","旋风踢","高扫","冲膝","爆气","跳跃","闪避","锁定"]
	if air:
		buttons=["□","△","L1","×","○","R3"]
		labels=["连打","下劈","追敌","跳跃","闪避","锁定"]
	for i in buttons.size():
		var row:=floori(i/3.)
		var tone:=accent if row==0 or (alt and i==3) else (HEAT if row==1 else BONE)
		pad_action(buttons[i],labels[i],49.+122.*(i%3)-row*2.,y+51.+34.*row,tone)
	if air:words("命中时可跳跃取消，再接空中连打",50,y+126,16,COOL)

func pad_help(x:float,y:float):
	words("01    /    移动与锁定",x-414,y-184,19,COOL)
	var controls:=[
		["左摇杆","移动"],
		["右摇杆","转动镜头，锁定时横拨切敌"],
		["R3","锁定或解除"],
		["方向键左右","切换目标"],
		["○","闪避，按住疾跑"],
		["×","跳跃，命中时取消动作"],
		["L3","满能量爆气 6 秒"]]
	for i in controls.size():
		var cy:float=y-146.+i*30.
		var button:String=controls[i][0]
		if FACE_TINT.has(button):pad_icon(button,Vector2(x-399,cy-6),15.)
		else:words(button,x-414,cy,18,COOL,true)
		words(controls[i][1],x-281,cy,17,BONE)
	words("03    /    模式",x-414,y+76,19,COOL)
	var modes:=[["方向键上","从练习开始闯关"],["方向键下","45 秒限时挑战"],["OPTIONS","暂停和查看操作"]]
	for i in modes.size():
		words(modes[i][0],x-414,y+117+i*36,17,COOL,true)
		words(modes[i][1],x-281,y+117+i*36,17,BONE)
	words("02    /    拳腿与武技",x+32,y-184,19,HEAT)
	for i in 3:
		var ax:float=x+32.+i*126.
		pad_action(["□","△","R1"][i],["连拳","连踢","重砸"][i],ax,y-148,COOL)
		pad_action(["L1","R2","R3"][i],["挑空","冲膝","锁定"][i],ax,y-113,COOL)
	words("按住 L2",x+32,y-66,17,HEAT,true)
	pad_action("□","摆拳",x+157,y-72,HEAT)
	pad_action("△","正踹",x+283,y-72,HEAT)
	pad_action("L1","高扫",x+157,y-37,HEAT)
	pad_action("R1","旋风踢",x+283,y-37,HEAT)
	words("04    /    连招",x+32,y+11,19,HEAT)
	var paths:=[["R1","△","△"],["L1","L1","□","△"],["□","□","□","□","△"],["○","□"],["R2"]]
	var captions:=["重砸追踹，接旋风踢","挑空追击，连打接下劈","三拳命中，按提示处决","精准闪避后反击","击倒后按提示转火"]
	for i in paths.size():
		var cy:float=y+44.+i*37.
		for j in paths[i].size():
			var p:=Vector2(x+46.+j*34.,cy)
			pad_icon(paths[i][j],p,13.,HEAT)
			if j>0:draw_circle(p-Vector2(17,0),1.4,BONE)
		words(captions[i],x+215,cy+6,17,BONE)
	panel(Vector2(x-416,y+237),832,1,Color("384850"))
	pad_action("□","重开本局",x-301,y+274,HEAT)
	pad_action("△","返回练习",x-84,y+274,COOL)
	pad_action("×","继续战斗",x+133,y+274,BONE)

func diamond(p:Vector2,r:float,c:Color,th:float):
	draw_polyline(PackedVector2Array([p+Vector2.UP*r,p+Vector2.RIGHT*r,p+Vector2.DOWN*r,p+Vector2.LEFT*r,p+Vector2.UP*r]),c,th,true)

# Name and radial timer appear only while an enemy is telegraphing a hit.
# The second palm has its own timer. A committed charge keeps its badge until contact.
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

func annotation():
	if game.pair or game.end:return
	for e in game.foes:
		if e.down or game.cam.is_position_behind(e.aim()):continue
		var active=e==game.locked
		var is_elite=e==game.elite
		if is_elite:
			var percent:float=e.warning_progress()
			var top:float=2.24*e.rig.scale.y
			if e.attack>0. and e.current=="Quake":
				top+=sin(PI*clampf((e.attack-.34)/.46,0.,1.))*.65
			if percent>0.:telegraph(e,game.cam.unproject_position(e.aim(top)),percent)
		elif (active or e.bar>0 or e.attack>0 or game.gap(e)<4.3):
			var p:Vector2=game.cam.unproject_position(e.aim(2.37))
			if p.y<16 or p.y>size.y:continue
			var w:=100. if active else 69.
			var left:=p-Vector2(w*.5,3)
			panel(left-Vector2(2,2),w+4,10,INK)
			panel(left,w*clampf(e.display_hp/e.max_hp,0,1),6,CUT)
			panel(left,w*clampf(e.hp/e.max_hp,0,1),6,HEAT if active else BONE)
			for n in [1,2,3]:
				var pt:=left+Vector2(w*n/4.0,0)
				draw_line(pt,pt+Vector2.DOWN*6,INK,1.2)
			if e.attack>0 and e.attack<.47:
				var percent:float=e.attack/.47
				draw_arc(p+Vector2.UP*30,14,-PI*.5,TAU*percent-PI*.5,40,CUT,4,true)
				words("!",p.x,p.y-24,18,CUT,true,1)
		if active and not game.pair:
			var mark:Vector2=game.cam.unproject_position(e.aim(1.24))
			diamond(mark,9,INK,5.0)
			diamond(mark,9,BONE,1.9)
			draw_circle(mark,2.15,HEAT)

func ink():
	for fx in game.sparks:
		if game.cam.is_position_behind(fx.pos):continue
		var p:Vector2=game.cam.unproject_position(fx.pos)
		var t:float=fx.age/fx.span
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

func _draw():
	if not game or not game.hero:return
	var w:=size.x
	var h:=size.y
	var x:=w*.5
	if game.intro_left>0. and not game.paused:
		boss_intro(w,h)
		return
	annotation()
	ink()
	if game.pair:
		# Leave the live choreography clear, including the hero's hands.
		panel(Vector2.ZERO,w,54,INK)
		panel(Vector2(0,h-54),w,54,INK)
		words("毅川   /   FINISHER",39,35,18,BONE,true)
		words("%02d    /    02"%game.pair_score,w-39,35,18,HEAT,true,2)
		panel(Vector2(0,h-54),w*clampf(game.pair_frame/83.,0,1),3,HEAT)
	elif game.win_beat>0:
		panel(Vector2(0,0),w,42,INK)
		panel(Vector2(0,h-42),w,42,INK)
		panel(Vector2(0,h-45),w*(1.-game.win_beat/.76),3,HEAT)
		words("K.O.     /     07 — 07",38,29,19,HEAT,true)
		words("PORT 09",w-36,29,18,BONE,true,2)
	elif not game.end:
		draw_vitals()
		draw_combo(w)
		draw_objective(x)
		draw_foot(w,h)
		if game.route>0:
			draw_chapter()
	if game.pair or not game.end:
		draw_prompt(x,h-165.)
	elif not game.paused and game.win_beat<=0:
		draw_results(x,h*.5)
	if game.paused:draw_pause(x,h*.5)

func draw_vitals():
	var burst:bool=game.burst_time>0.0
	var ready_to_fire:bool=game.energy>=100.0 and not burst
	var charge:float=clampf(game.burst_time/6.0 if burst else game.energy*.01,0.0,1.0)
	var tone:=HEAT if ready_to_fire or burst else COOL
	panel(Vector2(32,30),339,82,DARK,11)
	panel(Vector2(26,30),5,82,tone,11)
	draw_circle(Vector2(66,52),12,tone)
	draw_circle(Vector2(71,49),10,INK)
	words("毅川   /   ARC",89,59,20,BONE,true)
	words("%03d"%int(game.life),351,59,22,COOL if game.life>25 else CUT,true,2)
	panel(Vector2(52,69),298,9,Color("384952"),2)
	panel(Vector2(52,69),298*game.life_lag*.01,9,CUT,2)
	panel(Vector2(52,69),298*game.life*.01,9,COOL if game.life>25 else CUT,2)
	for i in range(1,4):
		panel(Vector2(52+74.5*i,69),2,9,INK,2)
	var burst_key:="L3" if on_pad() else "X"
	var meter_label:="BURST" if burst else burst_key+("   爆气" if ready_to_fire else "  /  %02d"%int(game.energy))
	words(meter_label,50,101,15,tone if ready_to_fire or burst else BONE,true)
	panel(Vector2(129,90),216,7,Color("384952"),2)
	panel(Vector2(129,90),216*charge,7,HEAT,2)
	for i in range(1,6):
		panel(Vector2(129+36*i,90),2,7,INK,2)
	if ready_to_fire:
		panel(Vector2(31,110),336,2,Color(HEAT,.65+.35*sin(game.clock*7.)))
	if game.rush_available():
		panel(Vector2(29,119),155,29,DARK,4)
		words("[ R2 ]  冲膝" if on_pad() else "[ V ]   KNEE RUSH",43,140,16,COOL,true)
	elif game.rush_cd>0:
		panel(Vector2(32,118),145,4,INK)
		panel(Vector2(32,118),145*clampf(1.0-game.rush_cd/maxf(.01,game.rush_cooldown),0.,1.),4,COOL)

func draw_combo(w:float):
	if game.chain:
		var accent:=HEAT if game.points>=78 else COOL
		panel(Vector2(w-254,30),208,82,DARK,11)
		panel(Vector2(w-42,30),5,82,accent,11)
		words(str(game.chain),w-200,88,54 if game.chain<100 else 42,BONE,true,1)
		words("HITS" if game.chain>1 else "HIT",w-148,59,15)
		var tier:="ECLIPSE" if game.points>=78 else ("FLARE" if game.points>=44 else "SURGE")
		words(tier,w-149,88,21,accent,true)
		panel(Vector2(w-242,102),181,4,Color("384952"))
		panel(Vector2(w-242,102),181*game.points/100.,4,accent)
	if game.jump_t>0 and not game.cancelled:
		panel(Vector2(w-235,120),194,29,DARK,4)
		if on_pad():
			pad_icon("×",Vector2(w-198,134),13.)
			words("跳跃取消",w-166,140,16,COOL,true)
		else:words("SPACE    /    CANCEL",w-220,140,15,COOL,true)

func elapsed(seconds:float)->String:
	return "%02d:%02d"%[floori(seconds/60.),floori(seconds)%60]

func draw_objective(x:float):
	if game.route:
		panel(Vector2(x-191,30),375,45,DARK,7)
		panel(Vector2(x-191,30),115,45,HEAT if game.wave==3 else COOL,7)
		words("WAVE  %d / 3"%game.wave,x-130,59,17,INK,true,1)
		words("K.O.",x-51,59,18,BONE,true)
		words("%02d / 07"%game.kills,x+6,59,18,HEAT,true)
		words(elapsed(game.run_time),x+169,59,18,BONE,true,2)
		if is_instance_valid(game.elite) and not game.elite.down:
			var foe=game.elite
			panel(Vector2(x-164,81),323,31,DARK,4)
			if foe.hp<=foe.max_hp*.5:
				panel(Vector2(x+164,81),58,31,CUT,4)
				words("暴走",x+176,103,16,INK,true)
			words("奶蛙王",x-149,103,16,CUT if foe.hp<=foe.max_hp*.5 else HEAT,true)
			panel(Vector2(x-88,93),231,7,Color("384952"),2)
			panel(Vector2(x-88,93),231*clampf(foe.display_hp/foe.max_hp,0.,1.),7,CUT,2)
			panel(Vector2(x-88,93),231*clampf(foe.hp/foe.max_hp,0.,1.),7,HEAT,2)
	elif game.trial:
		panel(Vector2(x-114,32),228,45,DARK,6)
		words("%02d    /    07    ·    %04.1f"%[game.kills,game.time_left],x,63,23,HEAT if game.time_left>8 else CUT,true,1)

func draw_foot(w:float,h:float):
	var y:=h-72
	if game.route:
		panel(Vector2(29,y),227,42,DARK,6)
		words("SCORE",48,y+28,16,COOL,true)
		words("%06d"%int(game.run_score),238,y+29,23,BONE,true,2)
	elif not game.trial:
		if on_pad():pad_sheet(y-9.)
		else:draw_sheet(y-9.)
		panel(Vector2(29,y),391,42,DARK,6)
		panel(Vector2(29,y),85,42,HEAT,6)
		words("方向上" if on_pad() else "ENTER",75,y+28,17,INK,true,1)
		words("开始闯关",135,y+28,18,BONE)
		panel(Vector2(230,y+11),2,20,Color("4b5f66"),3)
		words("方向下" if on_pad() else "T",245 if on_pad() else 253,y+28,17,COOL,true)
		words("45 秒挑战" if on_pad() else "45 秒限时挑战",307 if on_pad() else 280,y+28,17,BONE)
	else:
		panel(Vector2(29,y),200,42,DARK,6)
		words("TIME   /   限时挑战",49,y+28,17,BONE)
	panel(Vector2(w-306,y),270,42,DARK,6)
	words("OPTIONS    /    暂停与操作" if on_pad() else "F1  操作     F2  练习     F5  重置",w-49,y+27,17,BONE,false,2)

func draw_sheet(bottom:float):
	if not show_sheet:
		panel(Vector2(29,bottom-32),137,32,DARK,4)
		words("F3   显示招式",44,bottom-10,16,BONE)
		return
	var y:=bottom-144.
	var air:bool=game.floor_time<=0 and not game.player.is_on_floor()
	panel(Vector2(29,y),391,144,Color("0c1822e1"),8)
	panel(Vector2(37,y),391,3,COOL)
	words("PORT 09    /    练习",52,y+27,16,COOL,true)
	words("F3   收起招式",405,y+27,15,BONE,false,2)
	for i in TECHNIQUES.size():
		var row:=floori(i/3.)
		var px:float=51.+122.*(i%3)-row*2.
		var py:=y+39.+34.*row
		var active:bool=i==pressed_slot and game.clock>=pressed_at and game.clock-pressed_at<.24
		var tone:=COOL if row==0 else (HEAT if row==1 else BONE)
		var title:String=AIR_TECHNIQUES.get(i,TECHNIQUES[i]) if air else TECHNIQUES[i]
		if active:panel(Vector2(px-3,py-1),108,26,tone,4)
		panel(Vector2(px,py),29,24,INK if active else tone,3)
		words(ATTACK_KEYS[i],px+16,py+19,18,tone if active else INK,true,1)
		words(title,px+41,py+19,17,INK if active else BONE)

func draw_chapter():
	if game.clock>2.25 or game.contacts>0:return
	var slide:float=1.0-smoothstep(0.,.26,game.clock)+smoothstep(1.90,2.25,game.clock)
	var x:=32.-353.*slide
	var color:=COOL
	panel(Vector2(x,184),300,86,INK,11)
	panel(Vector2(x+306,184),6,86,color,11)
	words("09",x+50,246,49,color,true,1)
	panel(Vector2(x+89,201),2,52,Color("4b5f66"),6)
	words("九号港区",x+113,221,24,BONE)
	words("突破三波，击败奶蛙王",x+113,250,17,color)

const BEATS={
	"BREAK":"破势追踹", "CYCLONE":"旋风踢", "CRATER":"落地重砸", "CHASE":"空中追击",
	"AIR RUSH":"空中连打", "SPIKE":"下劈坠击", "COUNTER":"闪身反击", "RELAY":"转火追击",
	"BODY  1/2":"突进拳   1/2", "CRUSH  2/2":"终结踢   2/2", "RUSH":"突进连拳",
	"HIGH KICK":"高扫", "DRIVE":"正踹", "CROSS":"摆拳"
}
func draw_prompt(x:float,y:float):
	if game.cue:
		var frac:float=clampf(game.cue_age/game.cue_span,0,1)
		var key:String=game.hint_key()
		var accent=HEAT if key in ["K","L","N","M","C","R"] else COOL
		if frac>=.3 and frac<=.82:
			panel(Vector2(x-152,y-4),86,58,BONE,5)
		panel(Vector2(x-148,y),296,50,DARK,5)
		panel(Vector2(x-148,y),78,50,accent,5)
		if on_pad():pad_icon(game.pad.prompt(),Vector2(x-107,y+25),21.,INK)
		else:words(key,x-107,y+36,30,INK,true,1)
		words(BEATS.get(game.cue,game.cue),x+40,y+32,21,BONE,true,1)
		panel(Vector2(x-148,y+50),296,7,INK)
		panel(Vector2(x-148+296*.30,y+50),296*.52,7,accent)
		var px:=x-148+296*frac
		draw_line(Vector2(px,y+47),Vector2(px,y+62),BONE,3)
	elif game.verdict_t>0:
		panel(Vector2(x-107,y),214,36,DARK,6)
		words(game.verdict,x,y+26,21,HEAT if game.verdict!="SYNC" else COOL,true,1)

func draw_results(x:float,y:float):
	var won:bool=game.end==1
	var last:bool=game.route>0 and won
	var accent:=HEAT if last else (COOL if won else CUT)
	var headline:="CLEAR" if won else "RETRY"
	var call_to_action:="再战"
	var nameplate:="PORT  09    /    PRACTICE"
	if game.route:
		headline="ALL CLEAR" if won else "RETRY"
		call_to_action="再闯一轮" if won else "重新挑战"
		nameplate="PORT  09    /    WAVE  %d / 3"%game.wave
	elif game.trial:
		nameplate="PORT  09    /    TIME ATTACK"
	panel(Vector2.ZERO,size.x,size.y,Color("09191f63"))
	panel(Vector2(x-344,y-163),641,334,accent,44)
	panel(Vector2(x-335,y-170),641,334,INK,44)
	panel(Vector2(x-279,y-144),15,6,accent,2)
	panel(Vector2(x-259,y-144),33,6,accent,2)
	words(nameplate,x-211,y-135,16,accent,true)
	words(headline,x-278,y-59,58,BONE,true)
	if game.route:
		words("RANK",x+239,y-130,15,accent,true,1)
		words(str(game.grade) if won else "–",x+239,y-53,74,accent,true,1)
		words("SCORE    %06d"%int(game.run_score),x-280,y-12,20,accent,true)
		words(elapsed(game.run_time),x-49,y-12,20,BONE,true)
		words("NEW RECORD" if last and game.new_record else "BEST    %06d"%int(game.high_score),x+261,y-12,18,accent if last and game.new_record else BONE,true,2)
	else:
		words("TIME    %s"%elapsed(game.clock),x-280,y-12,20,accent,true)
	panel(Vector2(x-280,y+9),536,2,Color("394850"))
	words("K.O.    %02d"%game.kills,x-280,y+47,20,BONE,true)
	words("MAX HITS    %02d"%(game.run_best if game.route else game.best),x-104,y+47,20,BONE,true)
	words("QTE    %02d"%game.tally,x+246,y+47,20,BONE,true,2)
	panel(Vector2(x-286,y+80),97,45,accent,7)
	if on_pad():pad_icon("×",Vector2(x-234,y+102),18.)
	else:words("ENTER",x-234,y+109,19,INK,true,1)
	words(call_to_action,x-167,y+110,21,BONE)
	if on_pad():pad_action("△","自由练习",x+123,y+103,COOL)
	else:words("F2   自由练习",x+238,y+109,17,COOL,false,2)

func draw_pause(x:float,y:float):
	panel(Vector2.ZERO,size.x,size.y,Color("08121bb0"))
	panel(Vector2(x-454,y-312),908,624,INK)
	panel(Vector2(x-454,y-312),908,5,COOL)
	panel(Vector2(x-415,y-280),6,28,COOL,8)
	panel(Vector2(x-403,y-280),6,28,COOL,8)
	words("毅川揍我",x-374,y-253,36,BONE,true)
	words("方向键上   返回标题" if on_pad() else "BACKSPACE   返回标题",x+415,y-258,19,COOL,false,2)
	panel(Vector2(x-416,y-226),832,1,Color("384952"))
	panel(Vector2(x-1,y-202),1,430,Color("384952"))
	if on_pad():
		pad_help(x,y)
		return
	words("01    /    移动与锁定",x-414,y-184,19,COOL)
	words("02    /    攻击",x+32,y-184,19,HEAT)
	var controls:=[
		["W A S D","移动"],
		["SHIFT","闪避，按住疾跑"],
		["SPACE","跳跃，命中时取消动作"],
		["Q   /   鼠标中键","锁定或解除"],
		["TAB   /   滚轮","切换目标"],
		["X","能量满时爆气 6 秒"]]
	for i in controls.size():
		var cy:float=y-144+i*35
		words(controls[i][0],x-414,cy,18,COOL,true)
		words(controls[i][1],x-258,cy,18,BONE)
	words("03    /    模式",x-414,y+80,19,COOL)
	var modes:=[
		["ENTER   /   T","开始闯关  /  45 秒挑战"],
		["F2   /   F5","返回练习  /  重置"],
		["F3   /   F4","招式表  /  漫画滤镜"]]
	for i in modes.size():
		words(modes[i][0],x-414,y+120+i*38,18,COOL,true)
		words(modes[i][1],x-258,y+120+i*38,18,BONE)
	for i in TECHNIQUES.size():
		var row:=floori(i/3.)
		var key_x:float=x+32+(i%3)*128.
		var key_y:=y-162.+38.*row
		var tone:=COOL if row==0 else (HEAT if row==1 else BONE)
		panel(Vector2(key_x,key_y),31,26,tone,4)
		words(ATTACK_KEYS[i],key_x+17,key_y+20,19,INK,true,1)
		words(TECHNIQUES[i],key_x+44,key_y+20,18,BONE)
	words("V 自动索敌。空中 G 连打、B 追敌、M 下劈。",x+32,y-19,16,COOL)
	words("04    /    连招",x+32,y+27,19,HEAT)
	var combos:=[
		["J  ·  N  ·  M","重砸追踹，接旋风踢"],
		["K  ·  H  ·  N  ·  M","旋风踢，击倒后按 R 转火"],
		["G  ·  H  ·  C","按提示接 G、K 双拍处决"],
		["B  ·  B  ·  G  ·  M","挑空追击，连打接下劈"]]
	for i in combos.size():
		words(combos[i][0],x+32,y+71+i*42,18,HEAT,true)
		words(combos[i][1],x+187,y+71+i*42,18,BONE)
	panel(Vector2(x-416,y+237),832,1,Color("384850"))
	words("ESC    /    返回战斗",x,y+282,19,HEAT,false,1)
