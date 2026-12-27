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
const AIR_TECHNIQUES:={0:"连打",2:"下劈",3:"下劈",7:"追敌",8:"下劈"}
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
	if button=="触板":words(button,x+19,cy+5,15,INK,true,1)
	else:pad_icon(button,Vector2(x+19,cy),12.,INK)
	words(title,x+46,cy+6,17,BONE)

func chord_icons(a:String,b:String,p:Vector2):
	pad_icon(a,p,15.)
	words("+",p.x+21.,p.y+6,18,BONE,true,1)
	pad_icon(b,p+Vector2(42,0),15.)

func pad_sheet(bottom:float):
	var y:=bottom-144.
	var air:bool=game.floor_time<=0 and not game.player.is_on_floor()
	var accent:=COOL
	panel(Vector2(29,y),391,144,Color("0c1822ed"),8)
	panel(Vector2(37,y),391,3,accent)
	words("PORT 09    /    "+("空中" if air else "练习"),52,y+26,16,accent,true)
	words("空中追击" if air else rhythm_tip(),405,y+26,15,HEAT if not air else accent,false,2)
	var buttons:=["□","△","×","○","L2","R2","L1","R1","触板"]
	var labels:=["轻拳","重拳","轻腿","重腿","挑空","击倒","闪避","格挡","跳跃"]
	if air:
		buttons=["□","△","×","○","L2","R2"]
		labels=["连打","重拳","侧踢","下劈","追敌","击倒"]
	for i in buttons.size():
		var row:=floori(i/3.)
		var tone:=accent if row==0 else (HEAT if row==1 else BONE)
		pad_action(buttons[i],labels[i],49.+122.*(i%3)-row*2.,y+51.+34.*row,tone)
	if air:words("命中后按触摸板跳跃取消",50,y+126,16,COOL)

func pad_help(x:float,y:float):
	words("01    /    移动与锁定",x-414,y-184,19,COOL)
	var controls:=[
		["左摇杆","移动"],
		["右摇杆","转动镜头，锁定时横拨切敌"],
		["R3","锁定或解除"],
		["方向左 / 右","切换目标 / 冲膝"],
		["L1 / R1","轻按闪避 / 按住格挡"],
		["触摸板 / Back","跳跃，命中时取消动作"],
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
		words(modes[i][0],x-414,y+106+i*31,17,COOL,true)
		words(modes[i][1],x-281,y+106+i*31,17,BONE)
	words("← →  总震动  %d%%"%roundi(100*game.rumble_strength),x-414,y+207,17,HEAT,true)
	words("↑ ↓  音乐震动  %d%%"%roundi(100*game.music_rumble),x-224,y+207,17,COOL,true)
	words("02    /    拳腿与武技",x+32,y-184,19,HEAT)
	for i in 3:
		var ax:float=x+32.+i*126.
		pad_action(["□","△","×"][i],["轻拳","重拳","轻腿"][i],ax,y-148,COOL)
		pad_action(["○","L2","R2"][i],["重腿","挑空","击倒"][i],ax,y-113,COOL)
	words("L2 + R1",x+32,y-68,18,HEAT,true)
	words("震潮，击退周围的敌人",x+133,y-68,17,BONE)
	var paths:=[["□","□","□"],["L2","□","○"]]
	var captions:=["三连拳","挑空连打，接下劈"]
	for i in paths.size():
		var cy:float=y-34.+i*32.
		for j in paths[i].size():
			var p:=Vector2(x+46.+j*34.,cy)
			pad_icon(paths[i][j],p,13.,HEAT)
			if j>0:draw_circle(p-Vector2(17,0),1.4,BONE)
		words(captions[i],x+188,cy+6,17,BONE)
	tech_help(x,y)
	panel(Vector2(x-416,y+237),832,1,Color("384850"))
	pad_action("□","重开本局",x-301,y+274,HEAT)
	pad_action("△","返回练习",x-84,y+274,COOL)
	pad_action("×","继续战斗",x+133,y+274,BONE)

func rhythm_tip()->String:
	return "命中三次进入音乐模式" if game.auto_music else "自由连招"

func tech_help(x:float,y:float):
	words("04    /    组合技",x+32,y+40,19,HEAT)
	words("本局已解锁" if game.tech_unlocked else "本局首次连段击杀后解锁",x+192,y+39,16,GOLD if game.tech_unlocked else BONE)
	if on_pad():
		chord_icons("△","○",Vector2(x+43,y+70))
		chord_icons("□","×",Vector2(x+244,y+70))
	else:
		words("J + SHIFT",x+32,y+77,17,BONE,true)
		words("G + SPACE",x+233,y+77,17,BONE,true)
	words("过肩摔",x+140,y+77,17,HEAT,true)
	words("扫腿",x+335,y+77,17,COOL,true)
	var controller:=on_pad()
	words("05    /    音乐模式",x+32,y+106,19,HEAT)
	if game.auto_music:
		words("命中 3 次后，按节拍连按 4 次",x+188,y+105,15,BONE)
		if controller:pad_icon("△",Vector2(x+402,y+100),13.)
		else:words("J",x+402,y+106,18,GOLD,true,1)
	else:words("自动开启已关闭",x+188,y+105,16,BONE)
	words("L2 击飞   R2 击倒    /    击晕后 L1、R1 转火" if controller else "B 击飞   K 击倒    /    击晕后 Q、E 转火",x+32,y+134,17,BONE)
	words("反击时踩拍    L1 格挡击晕   /   R1 闪避飞踹" if controller else "反击时踩拍    F 格挡击晕   /   Z 闪避飞踹",x+32,y+162,17,GOLD,true)
	words("飞踹时连按任意键，前三组八拍保持连击。",x+32,y+191,16,BONE)
	words("最后八拍爆气，飞踹造成范围伤害。",x+32,y+219,16,COOL,true)
	words("方向下  退出" if controller else "ESC  退出",x+410,y+219,15,COOL,true,2)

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
	if game.shock.active or game.end:return
	var used:Array[Rect2]=[]
	for e in game.foes:
		if e.down or game.cam.is_position_behind(e.aim()):continue
		var active:bool=e==game.locked
		var full:bool=e.execution>=1.
		if active:
			var mark:Vector2=game.cam.unproject_position(e.aim(1.24))
			diamond(mark,9,INK,5.0)
			diamond(mark,9,GOLD if full else BONE,1.9)
			draw_circle(mark,2.15,HEAT)
		var is_elite=e==game.elite
		if is_elite:
			var percent:float=e.warning_progress()
			var top:float=2.24*e.rig.scale.y
			if e.attack>0. and e.current=="Quake":
				top+=sin(PI*clampf((e.attack-.34)/.46,0.,1.))*.65
			if percent>0.:telegraph(e,game.cam.unproject_position(e.aim(top)),percent)
			# The boss health and execution gauges are fixed below the wave counter.
			continue
		var p:Vector2=game.cam.unproject_position(e.aim(2.37))
		var w:=106. if active else 74.
		if p.y>size.y or p.x<0 or p.x>size.x:continue
		if p.y<0 and game.cam.unproject_position(e.aim(0)).y<0:continue
		p.x=clampf(p.x,w*.5+16.,size.x-w*.5-16.)
		p.y=maxf(p.y,22.)
		# Stagger overlapping labels in a crowd so each enemy keeps a readable gauge.
		var bounds:=Rect2(p-Vector2(w*.5+16.,10.),Vector2(w+32.,21.))
		for pass_index in used.size():
			var lifted:=false
			for prior in used:
				if bounds.intersects(prior) and prior.position.y>bounds.size.y:
					bounds.position.y=prior.position.y-bounds.size.y
					lifted=true
			if not lifted:break
		used.append(bounds)
		p.y=bounds.position.y+10.
		var left:Vector2=(p-Vector2(w*.5,6.)).round()
		panel(left-Vector2(2,2),w+4,17,INK)
		panel(left,w*clampf(e.display_hp/e.max_hp,0,1),6,CUT)
		panel(left,w*clampf(e.hp/e.max_hp,0,1),6,BONE if active else COOL)
		execution_meter(left+Vector2(0,8),w,e.execution)
		if e.attack>0. and e.attack<.47:
			draw_arc(p+Vector2.UP*30,14,-PI*.5,TAU*(e.attack/.47)-PI*.5,40,CUT,4,true)
			words("!",p.x,p.y-24,18,CUT,true,1)
		if full:
			var sigil:=left+Vector2(w+9,6)
			diamond(sigil,6.,INK,5.)
			diamond(sigil,6.,GOLD,2.)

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
	if not game.eyes.mode:
		annotation()
		ink()
	if game.win_beat>0:
		panel(Vector2(0,0),w,42,INK)
		panel(Vector2(0,h-42),w,42,INK)
		panel(Vector2(0,h-45),w*(1.-game.win_beat/.76),3,HEAT)
		words("K.O.     /     07 — 07",38,29,19,HEAT,true)
	elif game.end:
		if not game.paused:draw_results(x,h*.5)
	elif game.flight.active:
		if not game.eyes.mode:
			draw_flight(x,h)
			if game.trial:draw_objective(x)
	elif game.shock.active:
		# Clear the practice sheet and lock markers while the camera is in close.
		if game.shock.beat==10:chase_marks()
		if game.shock.retry_beat:
			draw_vitals()
			var remain:float=game.riposte_due-game.music_time
			var live:bool=absf(remain)<=game.PARRY_WINDOW
			var tint:Color=GOLD if live else (CUT if game.stun>0. else COOL)
			var next:bool=remain< -game.PARRY_WINDOW
			var caption:="继续接拍" if next else ("现在按" if live else "反击预警")
			panel(Vector2(x-313,h-183),626,72,INK,12.)
			panel(Vector2(x-311,h-183),155,52,tint,10.)
			words(caption,x-232,h-148,23,INK,true,1)
			words("L1   格挡击晕" if on_pad() else "F   格挡击晕",x-67,h-149,22,COOL,true,1)
			words("R1   闪避飞踹" if on_pad() else "Z   闪避飞踹",x+114,h-149,22,GOLD,true,1)
			words("第 %02d 拍"%game.shock.retry_beat,x+246,h-149,16,BONE,true,1)
			panel(Vector2(x-299,h-123),598,5,EMPTY)
			var window:float=game.PARRY_WINDOW*350.
			panel(Vector2(x-window,h-125),window*2.,9,GOLD,3.)
			var marker:=x-clampf(remain*350.,-293.,293.)
			draw_circle(Vector2(marker,h-121),7.,BONE)
		elif game.shock.beat or game.shock.successes:draw_shock(x,h-175.)
		if game.shock.feedback>0.:sync_stamp(x+220.,h-223.)
		if game.trial:draw_objective(x)
	elif not game.eyes.mode:
		draw_vitals()
		draw_objective(x)
		draw_foot(w,h)
		if game.route>0:
			draw_chapter()
		if game.verdict_t>0:
			panel(Vector2(x-107,h-165),214,36,DARK,6)
			words(game.verdict,x,h-139,21,COOL if game.verdict=="GOOD" else HEAT,true,1)
	draw_combo(w)
	if not game.end and not game.eyes.mode and not game.flight.active:
		if game.shock.beat!=10 and not game.special.kind:defense_prompt(w)
		if game.unlock_time>0. and game.tech_unlocked:tech_unlock()
	if game.paused:draw_pause(x,h*.5)

func draw_flight(x:float,h:float):
	var f=game.flight
	var tone:=GOLD if f.finale else COOL
	var base:=Vector2(x-294.,h-149.)
	var now:int=clampi(floori(f.beat_in_section),0,7)
	var slide:=fposmod(f.beat_in_section,1.)
	var pulse:=1.-smoothstep(0.,.44,slide)
	panel(base-Vector2(5.,4.),592,94,tone,14.)
	panel(base,583,93,INK,14.)
	panel(base+Vector2(8,6),135,79,CUT if f.finale else tone,11.)
	words("爆气" if f.finale else "飞踹",base.x+79,base.y+43,30,INK,true,1)
	words("0%d   /   04"%f.section,base.x+76,base.y+71,18,INK,true,1)
	words("范围重击" if f.finale else "任意键连打",base.x+168,base.y+34,24,BONE,true)
	words("×%02d"%f.combo,base.x+550,base.y+35,27,tone,true,2)
	for i in 8:
		var at:=base+Vector2(165.+i*48.,56.)
		var height:=9.+(pulse*8. if i==now else 0.)
		panel(at-Vector2(0,height*.5),42,height,tone if i<=now else Color("34444d"),3.)
	var left:=clampf(f.grace_left/(game.BEAT_SEC*(8. if f.finale else 2.)+(.0 if f.finale else .14)),0.,1.)
	panel(base+Vector2(161,75),380,4,EMPTY)
	panel(base+Vector2(161,75),380*left,4,HEAT if left>.30 else CUT)
	if f.section==1 and f.beat_in_section<2.:
		words("完美闪避",x,h-171.,24,GOLD,true,1)

func defense_prompt(w:float):
	var x:=w-357.
	var reply:bool=game.shock.retry_beat>0
	for i in 2:
		var p:=Vector2(x+163.*i,32)
		var dodge:bool=i==1 if reply else i==0
		var lit:bool=(game.evade_time>0. or game.dash>0) if dodge else (game.guarding or game.reply_guard>0.)
		var tint:=COOL if i==0 else GOLD
		panel(p,155,39,tint if lit else DARK,7.)
		panel(p+Vector2(7,5),55,29,INK if lit else tint,5.)
		var key:=("L1" if i==0 else "R1") if on_pad() else ("Z" if dodge else "F")
		words(key,p.x+37,p.y+26,19,tint if lit else INK,true,1)
		var label:=("踩拍闪避" if dodge else "踩拍格挡") if reply else ("轻按闪避" if dodge else "按住格挡")
		words(label,p.x+109,p.y+26,17,INK if lit else BONE,true,1)
		if lit:panel(p+Vector2(0,41),154,3,tint,1.)
	if game.defense_t>0. and game.defense_text:
		var tint:=GOLD if game.defense_text.contains("格挡") else COOL
		var y:=83.
		panel(Vector2(w-194,y),153,35,INK,8.)
		panel(Vector2(w-201,y),5,35,tint,8.)
		words(game.defense_text,w-114,y+25,20,tint,true,1)

func draw_vitals():
	var burst:bool=game.burst_time>0.0
	var ready_to_fire:bool=game.energy>=100.0 and not burst
	var charge:float=clampf(game.burst_time/6.0 if burst else game.energy*.01,0.0,1.0)
	var tone:=HEAT if ready_to_fire or burst else COOL
	panel(Vector2(32,30),339,82,DARK,11)
	panel(Vector2(26,30),5,82,tone,11)
	draw_circle(Vector2(66,52),12,tone)
	draw_circle(Vector2(71,49),10,INK)
	words("毅川  /  ARC",89,59,20,BONE,true)
	if game.auto_music:
		words("节拍",203,58,15,GOLD,true)
		for i in 3:
			panel(Vector2(242.+i*17.,44.),13.,15.,GOLD if i<game.rhythm_hits else EMPTY,4.)
	var health:=clampf(game.life/game.MAX_LIFE,0.,1.)
	var delayed:=clampf(game.life_lag/game.MAX_LIFE,0.,1.)
	var hp_color:=COOL if health>.25 else CUT
	words("%03d"%ceili(game.life),351,59,22,hp_color,true,2)
	panel(Vector2(52,69),298,9,Color("384952"),2)
	panel(Vector2(52,69),298*delayed,9,CUT,2)
	panel(Vector2(52,69),298*health,9,hp_color,2)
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
		words("[ 方向右 ]  冲膝" if on_pad() else "[ V ]   KNEE RUSH",43,140,16,COOL,true)
	elif game.rush_cd>0:
		panel(Vector2(32,118),145,4,INK)
		panel(Vector2(32,118),145*clampf(1.0-game.rush_cd/maxf(.01,game.rush_cooldown),0.,1.),4,COOL)

const HUES:=[Color("fef3de"),Color("c4d3db"),Color("7fdad7"),Color("59eeb2"),Color("ffd260"),Color("ff864a"),Color("ff4769"),Color("fff495")]
const STYLE_NAMES:=["","SPARK","PULSE","DRIVE","FLARE","SOLAR","ECLIPSE","LUNATIC"]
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
	words(str(game.chain),gx+58,line+38,39 if game.chain<100 else 30,BONE,true,1)
	words("HIT" if game.chain==1 else "HITS",gx+93,line+35,18,hue,true)
	words("×%.2f"%meter.multiplier(),gx+246,line+36,29,hue,true,2)
	panel(Vector2(gx,line+51),260,8,Color("384952"),3)
	panel(Vector2(gx,line+51),260*(1. if peak else meter.fill()),8,hue,3)
	for i in 4:panel(Vector2(gx+52*(i+1),line+51),2,8,INK,3)
	if game.chain:
		panel(Vector2(gx+16,line+45),233*clampf(game.chain_t/game.combo_grace,0.,1.),3,BONE,1)
	var nameplate:String=STYLE_NAMES[rank] if rank else "STANDBY"
	panel(Vector2(gx+124,line+60),132,28,INK,6)
	words(nameplate,gx+193,line+81,17,hue,true,1)
	if meter.notice>0.:
		var loss:bool=meter.reason in ["重复","受击","换招！"]
		panel(Vector2(gx+3,line+60),115,28,DARK,6)
		words(meter.reason,gx+62,line+81,17,CUT if loss else hue,true,1)
	if game.paused or game.shock.active or game.flight.active or game.end or game.eyes.mode:return
	if game.jump_t>0 and not game.cancelled and not game.special.kind:
		panel(Vector2(w-235,129),194,27,DARK,4)
		if on_pad():
			words("触摸板 / Back    跳跃取消",w-138,149,15,COOL,true,1)
		else:words("SPACE    /    CANCEL",w-220,149,15,COOL,true)
	if game.relay_t>0. and not game.relay_queued:
		panel(Vector2(w-235,162),194,27,DARK,4)
		words("R2    /    转火追击" if on_pad() else "R    /    转火追击",w-138,182,16,HEAT,true,1)
		panel(Vector2(w-235,189),194*clampf(game.relay_t/1.5,0.,1.),3,HEAT)
	var hit=game.special
	var ready:bool=hit.cooldown<=0
	panel(Vector2(189,119),178,29,DARK,4)
	var key:="L2 + R1" if on_pad() else "U"
	words(key+"   震潮" if ready else "震潮    %.1f s"%hit.cooldown,279,140,16,HEAT if ready else BONE,true,1)
	if not ready:panel(Vector2(189,148),178*(1.-hit.cooldown/hit.RECHARGE),3,HEAT,2)
	if hit.kind:
		panel(Vector2(w-196,32),153,40,INK,9.)
		panel(Vector2(w-206,32),5,40,CUT,9.)
		words("震潮",w-115,60,23,HEAT,true,1)
	elif hit.hint_time>0:
		panel(Vector2(w*.5-146,size.y-93),288,32,INK,5.)
		words(hit.hint,w*.5,size.y-70,17,HEAT,true,1)

func tech_unlock():
	# Keep the central beat / target selection strip and the right rank clear.
	var x:=32.-350.*(1.-smoothstep(.0,.22,game.unlock_time))
	var y:=30. if game.shock.active else 164.
	panel(Vector2(x,y),328,79,INK,10.)
	panel(Vector2(x+5,y+5),72,69,GOLD,9.)
	words("解锁",x+45,y+47,21,INK,true,1)
	words("过肩摔",x+145,y+31,21,BONE,true,1)
	words("/",x+207,y+31,19,GOLD,true,1)
	words("扫腿",x+269,y+31,21,BONE,true,1)
	if on_pad():
		chord_icons("△","○",Vector2(x+124,y+56))
		chord_icons("□","×",Vector2(x+248,y+56))
	else:
		words("J + SHIFT",x+145,y+62,16,HEAT,true,1)
		words("G + SPACE",x+269,y+62,16,COOL,true,1)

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
			panel(Vector2(x-164,81),323,36,DARK,4)
			words("奶蛙王",x-149,103,16,CUT if foe.hp<=foe.max_hp*.5 else HEAT,true)
			panel(Vector2(x-88,90),231,7,EMPTY,2)
			panel(Vector2(x-88,90),231*clampf(foe.display_hp/foe.max_hp,0.,1.),7,CUT,2)
			panel(Vector2(x-88,90),231*clampf(foe.hp/foe.max_hp,0.,1.),7,BONE,2)
			execution_meter(Vector2(x-88,101),231,foe.execution)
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
	words(rhythm_tip(),52,y+27,16,HEAT,true)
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
	if game.clock>2.25 or game.contacts>0 or game.special.kind:return
	var slide:float=1.0-smoothstep(0.,.26,game.clock)+smoothstep(1.90,2.25,game.clock)
	var x:=32.-353.*slide
	var color:=COOL
	panel(Vector2(x,184),300,86,INK,11)
	panel(Vector2(x+306,184),6,86,color,11)
	words("09",x+50,246,49,color,true,1)
	panel(Vector2(x+89,201),2,52,Color("4b5f66"),6)
	words("九号港区",x+113,221,24,BONE)
	words("突破三波，击败奶蛙王",x+113,250,17,color)

func beat_key(key:String,p:Vector2,large:bool,tone:Color):
	if on_pad():
		pad_icon(key,p,29. if large else 15.,tone)
		return
	var title:String={"jump":"SPACE","shift":"SHIFT"}.get(key,key.to_upper())
	var px:=37 if large else 20
	if title.length()>2:px=20 if large else 13
	words(title,p.x,p.y+px*.35,px,tone,true,1)

func chase_marks():
	var q=game.shock
	for side in [-1,1]:
		var bot=q.left_target if side<0 else q.right_target
		if not is_instance_valid(bot) or bot.down:continue
		var tint:=COOL if side<0 else HEAT
		var key:=("L1" if side<0 else "R1") if on_pad() else ("Q" if side<0 else "E")
		var point:Vector3=bot.aim(2.26 if not bot.champion else 2.59)
		var at:Vector2=game.cam.unproject_position(point)
		var edge:bool=game.cam.is_position_behind(point) or at.x<75. or at.x>size.x-75.
		if edge:
			at=Vector2(81. if side<0 else size.x-81.,size.y*.34)
		else:
			at.y=clampf(at.y-30.,143. if game.unlock_time>0. and at.x<425. else 65.,size.y*.62)
		var direction:Vector2=Vector2.RIGHT*side if edge else Vector2.DOWN
		var length:=60. if edge else 19.
		var tip:Vector2=at+direction*(length+6.*(1.-q.rhythm_phase()))
		panel(at-Vector2(57,17),110,34,INK,5)
		panel(at-Vector2(55,15),42,30,tint,4)
		words(key,at.x-32,at.y+7,21,INK,true,1)
		words("%.1fm"%game.gap(bot),at.x+20,at.y+6,18,BONE,true,1)
		draw_colored_polygon(PackedVector2Array([tip-direction.orthogonal()*9.,tip+direction.orthogonal()*9.,tip+direction*10.]),tint)

func can_finish_current()->bool:
	var target=game.shock.target
	return is_instance_valid(target) and not target.down

func relay_footer(base:Vector2):
	# Target choice is untimed. Replace the beat cursor with actions on the
	# stunned enemy, even if nobody on either side can be selected.
	var at:=base+Vector2(0.,87.)
	panel(at,612.,51.,DARK,6.)
	if can_finish_current():
		for slot in 2:
			var x:=at.x+14.+slot*177.
			var tone:=COOL if slot==0 else HEAT
			var key:=("L2" if slot==0 else "R2") if on_pad() else ("B" if slot==0 else "K")
			panel(Vector2(x,at.y+9),52.,33.,tone,5.)
			words(key,x+28,at.y+33,22,INK,true,1)
			words("击飞终结" if slot==0 else "击倒终结",x+68,at.y+33,19,BONE,true)
		panel(at+Vector2(355,11),2,28,EMPTY,3.)
		words("当前敌人",at.x+417,at.y+33,17,GOLD,true,1)
	else:
		words("转火自动挑空，跟随提示接四键空连",at.x+235,at.y+33,19,BONE,true,1)
	panel(at+Vector2(475,11),2,28,EMPTY,3.)
	words("方向下   结束" if on_pad() else "ESC   结束",at.x+544,at.y+33,16,BONE,true,1)

func branch_prompt(at:Vector2,kick:float,tone:Color,relay:bool):
	var q=game.shock
	words("ROUND   %02d"%q.round_no if relay else "05    /    09",at.x+311,at.y+29,17,tone,true,1)
	var heading:="击晕 · 选敌" if can_finish_current() else "选择转火"
	words(heading if relay else "选择追击",at.x+311,at.y+62,25,BONE,true,1)
	for side in [-1,1]:
		var tint:=COOL if side<0 else HEAT
		var key:=("L2" if side<0 else "R2") if on_pad() else ("B" if side<0 else "K")
		var available:=true
		var action:="击飞" if side<0 else "击倒"
		if relay:
			key=("L1" if side<0 else "R1") if on_pad() else ("Q" if side<0 else "E")
			var next=q.left_target if side<0 else q.right_target
			available=is_instance_valid(next) and not next.down
			action="向左" if side<0 else "向右"
			if not available:
				tint=EMPTY
				action="无目标"
		var start:=at+Vector2(306.+side*(197.+kick*15.)-91.,10.)
		panel(start,182,62,tint,11.)
		panel(start+Vector2(11,8),60,46,INK,8.)
		words(key,start.x+45,start.y+41,28,tint if available else Color("738492"),true,1)
		words(action,start.x+121,start.y+40,21 if relay else 27,INK if available else Color("9dadb8"),true,1)
		if not available:continue
		for n in 2:
			var axis:Vector2=Vector2.RIGHT*side if relay else Vector2.DOWN*side
			var tip:=start+Vector2(167,31.)+axis*((0. if relay else 7.)+n*8.)
			draw_polyline(PackedVector2Array([tip-axis*6.+axis.orthogonal()*7.,tip,tip-axis*6.-axis.orthogonal()*7.]),INK,3.,true)

func beat_sequence(base:Vector2,keys:Array,continuation:bool,accent:Color,kick:float):
	var q=game.shock
	var first:=6 if continuation else 1
	var choice:bool=q.round_no==1 and not continuation
	var pitch:=63. if choice else 76.
	for slot in 4:
		var i:=first+slot
		if i>=keys.size():return
		var mid:=base+Vector2((324. if choice else 344.)+slot*pitch,42.)
		var done:bool=i<=q.successes
		var col:=COOL if done else (accent if i==q.beat else Color("536573"))
		var r:=23.+5.*kick if i==q.beat else 20.
		if slot!=3 or choice:draw_line(mid+Vector2(23,0),mid+Vector2(pitch-23.,0),col,2.)
		if not on_pad() and keys[i].length()>2:
			panel(mid-Vector2(29,r-3),55,2.*r-6.,col,4)
			panel(mid-Vector2(26,r-6),49,2.*r-12.,INK,4)
		else:
			draw_arc(mid,r,0,TAU,40,col,3. if i==q.beat else 2.,true)
		beat_key(keys[i],mid,false,BONE if not done else col)
		if done:panel(mid+Vector2(-10,25),19,3,COOL,2.)
	if choice:
		# An open fork marks a decision, not a fixed fifth key.
		var fork:=base+Vector2(569.,42.)
		draw_line(fork-Vector2(17,0),fork,GOLD,3.,true)
		for side in [-1,1]:
			var pt:=fork+Vector2(13,side*13)
			var tint:=COOL if side<0 else HEAT
			draw_line(fork,pt,tint,3.,true)
			diamond(pt,5.,tint,2.)

# The rail is measured in musical beats. It never inherits the fighter's time scale.
const TITLE_RED:=Color("f33c42")

func brush(a:Vector2,b:Vector2,width:float,color:Color):
	var edge:=(b-a).normalized().orthogonal()*width*.5
	draw_colored_polygon(PackedVector2Array([a-edge,b,a+edge]),color)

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

func sync_stamp(x:float,y:float):
	var q=game.shock
	var life:float=clampf(q.feedback,0.,1.)
	var pop:=smoothstep(.62,1.,life)
	var zoom:=1.+(.24 if q.last_sync else .11)*pop
	var tint:=GOLD if q.last_sync else COOL
	tint.a=smoothstep(.0,.28,life)
	var pos:=Vector2(x+9.*pop,y-12.*(1.-life))
	if q.last_sync:perfect_echo(pos,life,q.streak)
	draw_set_transform(pos,-.068-.037*pop,Vector2.ONE*zoom)
	var tag:="PERFECT" if q.last_sync else "GOOD"
	if q.last_sync and q.streak>1:tag+="  ×%d"%q.streak
	var width:=bold.get_string_size(tag,HORIZONTAL_ALIGNMENT_LEFT,-1,25).x*.5+14.
	if q.last_sync:
		brush(Vector2(width,13),Vector2(-width-36.,26.),18.,Color(TITLE_RED,tint.a))
		brush(Vector2(-width,-12),Vector2(width+29.,-24.),13.,Color(INK,tint.a))
	panel(Vector2(-width-4.,-17.),2.*width+8.,39,Color(INK,tint.a),9.)
	panel(Vector2(-width,-17.),2.*width,34,tint,9.)
	if q.last_sync:panel(Vector2(-width+8.,-16.),width*1.6,3.,Color(BONE,tint.a),3.)
	words(tag,4,9,25,Color(INK,tint.a),true,1)
	for i in 3:
		var start:=Vector2(width+12.-3.*i,-11.+9.*i)
		draw_line(start,start+Vector2(20.+8.*pop-4.*i,-3.),Color(INK,tint.a),3.,true)
	draw_set_transform(Vector2.ZERO)

func rhythm_rail(base:Vector2,pulse:float,active:bool):
	var q=game.shock
	var at:=base+Vector2(306.,99.)
	var gap:=maxi(1,q.beat_gap())
	var speed:float=278./(gap*game.BEAT_SEC)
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
	var hint:="光标入金区时按键"
	if q.beat==5:hint="任选追击"
	elif q.round_no>1:hint="限时追击"
	if clean:hint="现在按"
	if not active:hint="准备下一击"
	if q.wrong>0.:hint="早了 · 再按" if q.early else "按键不符 · 再按"
	if late:hint="快按   %.2f s"%deadline
	var row:=base+Vector2(42.,119.)
	panel(row,528.,31.,DARK,6.)
	if late:panel(row+Vector2(211,0),189,31,CUT,4.)
	for i in 3:
		var meter:float=[.57,1.,.77][i]
		var h:float=(7.+pulse*14.)*meter
		panel(row+Vector2(16.+i*6.,16.-h*.5),3.,h,GOLD,1.)
	words("%d BPM"%game.BPM,row.x+42,row.y+22,16,BONE,true)
	words("一拍一键" if gap==1 else "两拍一键",row.x+127,row.y+22,16,COOL,true)
	var hint_tone:=HEAT if q.wrong>0. else (GOLD if clean else BONE)
	words(hint,row.x+303,row.y+22,17 if late else 16,INK if late else hint_tone,true,1)
	words("方向下   结束" if on_pad() else "ESC   结束",row.x+511,row.y+22,16,BONE,true,2)
	for dx in [209.,400.]:panel(row+Vector2(dx,8.),2.,15.,EMPTY,2.)

func draw_shock(x:float,y:float):
	var q=game.shock
	var beat:int=q.beat
	var active:=beat>0
	var idx:int=beat if active else q.successes
	var keys:Array=q.PAD if on_pad() else q.KEYS
	var relay:=beat==10
	var first_round:bool=q.round_no==1
	var fork:=beat==5 or relay
	var continuation:bool=first_round and idx>=5 and q.branch!=0
	var sky:bool=q.branch==2 if continuation or not first_round else q.kind==2
	var pulse:=1.-smoothstep(.0,.35,q.rhythm_phase())
	var tone:=GOLD if fork else (COOL if sky else HEAT)
	var accent:=HEAT if q.wrong>0. else tone
	if active and not relay and q.beat_left()< -q.beat_window():accent=CUT
	var base:=Vector2(x-312,y)
	base.x+=sin(q.wrong*100.)*q.wrong*46.
	for i in 4:
		var p:=base+Vector2(13.-i*4.,5.+i*22.)
		draw_colored_polygon(PackedVector2Array([p,p-Vector2(17.+i*6.+pulse*19.,-11.),p+Vector2(20.,13.)]),accent)
	panel(base-Vector2(5,0),617,87,accent,16)
	panel(base,612,87,INK,16)
	if fork:
		branch_prompt(base,pulse*.4,accent,relay)
	elif idx>0 and idx<keys.size():
		var path:="升龙式" if sky else "断坠式"
		if continuation:path="空中追击" if sky else "倒地追击"
		if not first_round:path="空连 %02d"%(q.round_no-1)
		var title:="%s   /   %02d · %02d"%[path,idx,9 if first_round else 4]
		var label:String=q.WORDS[idx]
		panel(base+Vector2(11,7),100,70,accent,12)
		panel(base+Vector2(23,7),100,2.+3.*pulse,Color(BONE,.3+.7*pulse),1.)
		beat_key(keys[idx],base+Vector2(67,42),true,INK)
		words(title,base.x+135,y+30,16,accent,true)
		words(label,base.x+133,y+65,25 if label.length()>5 else 27,BONE,true)
		beat_sequence(base,keys,continuation,accent,pulse)
	if relay:relay_footer(base)
	else:rhythm_rail(base,pulse,active)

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
		words("RANK" if won else "PEAK",x+202,y-136,15,accent,true,1)
		emblem(game.style.LABELS.find(game.grade) if won else game.style.peak,Vector2(x+202,y-86),.79)
		words("SCORE    %06d"%int(game.run_score),x-280,y-12,20,accent,true)
		words(elapsed(game.run_time),x-49,y-12,20,BONE,true)
		words("NEW RECORD" if last and game.new_record else "BEST    %06d"%int(game.high_score),x+261,y-12,18,accent if last and game.new_record else BONE,true,2)
	else:
		words("TIME    %s"%elapsed(game.clock),x-280,y-12,20,accent,true)
		words("PEAK",x+201,y-135,15,accent,true,1)
		emblem(game.style.peak,Vector2(x+201,y-86),.79)
	panel(Vector2(x-280,y+9),536,2,Color("394850"))
	words("K.O.    %02d"%game.kills,x-280,y+47,20,BONE,true)
	words("MAX HITS    %02d"%(game.run_best if game.route else game.best),x-104,y+47,20,BONE,true)
	words("QTE    %02d"%game.tally,x+246,y+47,20,BONE,true,2)
	words("PEAK   "+game.style.LABELS[game.style.peak],x-280,y+81,18,HUES[game.style.peak],true)
	words("PERFECT   %02d"%game.style.in_sync,x-104,y+81,18,COOL,true)
	words("SSS   %.1f s"%game.style.sss_time,x+246,y+81,18,HEAT,true,2)
	panel(Vector2(x-286,y+102),97,40,accent,7)
	if on_pad():pad_icon("×",Vector2(x-234,y+122),18.)
	else:words("ENTER",x-234,y+129,19,INK,true,1)
	words(call_to_action,x-167,y+130,21,BONE)
	if on_pad():pad_action("△","自由练习",x+123,y+123,COOL)
	else:words("F2   自由练习",x+238,y+129,17,COOL,false,2)
	panel(Vector2(x-152,y+174),305,34,INK,6)
	words("触摸板 / Back   返回标题" if on_pad() else "BACKSPACE   返回标题",x,y+197,17,COOL,true,1)

func draw_pause(x:float,y:float):
	panel(Vector2.ZERO,size.x,size.y,Color("08121bb0"))
	panel(Vector2(x-454,y-312),908,624,INK)
	panel(Vector2(x-454,y-312),908,5,COOL)
	panel(Vector2(x-415,y-280),6,28,COOL,8)
	panel(Vector2(x-403,y-280),6,28,COOL,8)
	words("毅川揍我",x-374,y-253,36,BONE,true)
	panel(Vector2(x-195,y-282),202,34,EMPTY,5.)
	words("%s   音乐 %s   /   %d BPM"%["L3" if on_pad() else "F6","开" if game.music_on else "关",game.BPM],x-92,y-259,16,COOL if game.music_on else BONE,true,1)
	words(("R3" if on_pad() else "I")+"  敌人主动攻击 "+("开" if game.enemies_attack else "关"),x+109,y-258,16,HEAT if game.enemies_attack else BONE,true,1)
	words("触摸板 / Back   返回标题" if on_pad() else "BACKSPACE   返回标题",x+415,y-258,19,COOL,false,2)
	panel(Vector2(x-416,y-226),832,1,Color("384952"))
	panel(Vector2(x-1,y-202),1,430,Color("384952"))
	if on_pad():
		pad_help(x,y)
		return
	words("01    /    移动与锁定",x-414,y-184,19,COOL)
	words("02    /    攻击",x+32,y-184,19,HEAT)
	var controls:=[
		["W A S D","移动"],
		["Z   /   F","轻按闪避  /  按住格挡"],
		["SPACE","跳跃，命中时取消动作"],
		["Q   /   鼠标中键","锁定或解除"],
		["TAB   /   滚轮","切换目标"],
		["X","能量满时爆气 6 秒"]]
	for i in controls.size():
		var cy:float=y-144+i*35
		words(controls[i][0],x-414,cy,18,COOL,true)
		words(controls[i][1],x-258,cy,18,BONE)
	words("U",x-414,y+65,18,COOL,true)
	words("震潮，击退周围的敌人",x-258,y+65,18,BONE)
	words("03    /    模式",x-414,y+108,19,COOL)
	var modes:=[
		["ENTER   /   T","开始闯关  /  45 秒挑战"],
		["F2   /   F5","返回练习  /  重置"],
		["F3   /   F4","招式表  /  漫画滤镜"]]
	for i in modes.size():
		words(modes[i][0],x-414,y+143+i*36,18,COOL,true)
		words(modes[i][1],x-258,y+143+i*36,18,BONE)
	for i in TECHNIQUES.size():
		var row:=floori(i/3.)
		var key_x:float=x+32+(i%3)*128.
		var key_y:=y-162.+38.*row
		var tone:=COOL if row==0 else (HEAT if row==1 else BONE)
		panel(Vector2(key_x,key_y),31,26,tone,4)
		words(ATTACK_KEYS[i],key_x+17,key_y+20,19,INK,true,1)
		words(TECHNIQUES[i],key_x+44,key_y+20,18,BONE)
	words("V 自动索敌。空中 G 连打、B 追敌，J/K/M 下劈。",x+32,y-19,16,COOL)
	words("G · H · C  三连拳      J · N · M  重砸连踢",x+32,y+7,17,BONE)
	tech_help(x,y)
	panel(Vector2(x-416,y+237),832,1,Color("384850"))
	words("ESC    /    返回战斗",x,y+282,19,HEAT,false,1)
