extends RefCounted

const Book = preload("res://scripts/tideward_expedition_content.gd")
const Scenes = preload("res://scripts/tideward_expedition_lines.gd").SCENES
const Progress = preload("res://scripts/tideward_expedition_state.gd")
const World = preload("res://scripts/tideward_world.gd")
const Data = preload("res://scripts/tideward_data.gd")
const JournalPanel = preload("res://scripts/tideward_expedition_panel.gd")
const FIXED_XP := [6,8,10,10,10,14,16,18]
const NODE_XP := [24,36,44,18,30,62,92,108]
const COINS := [12,20,28,22,28,38,38,38]
const LEVELS := [3,3,4,5,6,7,8,9]
const FLAGS := {"M14":1,"M21":2,"M31":3,"M33":4,"M43":5,"M63":6,"M64":7}
var game
var panel: JournalPanel
var record := Progress.fresh()
var fight := {}
var page_index := 0
var section := 0

func attach(owner) -> void:
	game = owner
	panel = JournalPanel.new()
	panel.game = owner
	owner.add_child(panel)

func reset(saved: Dictionary) -> void:
	fight.clear()
	record = saved.duplicate(true)
	if is_instance_valid(panel): panel.shade.hide()
	refresh_map()

func current() -> String:
	return Progress.main_task(record)

func area_name(area: String) -> String:
	if area in World.LOCATIONS: return World.LOCATIONS[area].name
	return World.Rooms.atlas_name(area)

func location_key() -> String:
	return game.location if game.room_id.is_empty() else game.room_id

func site_name(anchor: String) -> String:
	var parts := anchor.split(".")
	var authored: Dictionary = Book.SITES.get(parts[0], {}).get(parts[1], {})
	if not authored.is_empty(): return authored.name
	if parts[0] in World.Rooms.ROSTER:
		return World.Rooms.ROSTER[parts[0]].points.get(parts[1], {}).get("name", parts[1])
	return World.outdoor_points.get(parts[0], {}).get(parts[1], {}).get("name", parts[1])

func objective() -> Dictionary:
	var id: String = record.track
	var main := current()
	if id.is_empty() or not Progress.available(id, record, main): id = main
	if id.is_empty(): return {"title":"阿渡的署名","goal":"自由勘路 · 打开手册查看待访地点。","site":""}
	var anchors := Progress.targets(id, record)
	var labels := PackedStringArray()
	for anchor in anchors: labels.append(site_name(anchor))
	var area := anchors[0].get_slice(".",0)
	var site := ""
	for anchor in anchors:
		var target_area := anchor.get_slice(".", 0)
		if target_area == location_key():
			site = anchor.get_slice(".", 1)
			break
		if game.room_id.is_empty() and target_area in World.Rooms.ROSTER and World.Rooms.ROSTER[target_area].map == game.location:
			site = target_area
	return {"title": Book.QUESTS[id].title,"goal":area_name(area)+" · "+" / ".join(labels),"site":site}

func show(kicker: String, title: String, body: String, buttons: Array = [], timed := false) -> void:
	game.state = game.State.EXPEDITION
	game.walking = false
	panel.show_page(kicker, title, body, buttons, close, timed)

func close() -> void:
	panel.shade.hide()
	panel.started = -1
	game.state = game.State.EXPLORE

func available_at(anchor: String) -> Array[String]:
	var items: Array[String] = []
	var main := current()
	for id: String in Book.QUESTS:
		if Progress.available(id, record, main) and anchor in Progress.targets(id, record):
			items.append(id)
	return items

func interact(site: String) -> bool:
	var area := location_key()
	var anchor := area+"."+site
	var options := []
	var ids := available_at(anchor)
	for id in ids:
		options.append([Book.QUESTS[id].title, open_step.bind(id, anchor)])
	if not ids.is_empty():
		match anchor:
			"archive_hall.delivery_ledger":
				options.append(["翻阅旧交付簿", func():
					close()
					game.book_site = site
					game.open_menu(game.State.READ_BOOK)])
			"relay.telegraph":
				options.append(["查看零号版的回传记录", func():
					close()
					game.apply_chronicle(site)])
	for route in Progress.exits(anchor):
		var next_area: String = route[0].get_slice(".",0)
		var name := area_name(next_area)
		options.append(["前往"+name if Progress.unlocked(route[1],record) else "查看通往"+name+"的路标", depart.bind(route[0], route[1])])
	if area == "inner_relay" and site in ["yesterday","today","hinge"] and "M82" in record.done:
		for phase in ["昨夜","今晨"]:
			if phase != record.get("tide","今晨"): options.append(["翻往"+phase, flip.bind(phase)])
	if anchor in ["plain.plain2","oasis.oasis0","sea.sea0","ship.ship4","under.under0","under.under2","volcano.volcano0","snow.snow0","sky.sky0"]:
		options.append(["在驿站歇脚",rest])
	if options.size() == 1:
		options[0][1].call()
		return true
	var point: Dictionary = Book.SITES.get(area,{}).get(site,{})
	if options.is_empty() and point.is_empty(): return false
	var body: String = point.get("detail","")
	if body.is_empty(): body = "手册夹着前一班人的记录。你可以在这里继续勘路。"
	var ending := revisit(area,site)
	if not ending.is_empty(): body = ending
	var name := site_name(anchor)
	if not point.get("npc","").is_empty(): name = point.npc + " · " + name
	show(area_name(area),name,body,options)
	return true

func revisit(area: String, site: String) -> String:
	if area in ["G","P","N","H"] and "Y4" in record.done:
		if site=="G4" and "Y8" in record.done: return "无字灯龛亮着。栗婆经过时，把灯芯往上挑了一点。"
		if site=="P4" and "Y6" in record.done: return "空垄的灯一盏接一盏，蛾子沿着篱笆授粉。"
		if site=="N4" and "Y7" in record.done: return "矮旅客攀着新系的绳结，独自走过了桥。"
		return "渡簿添上了季秋的名字。栗婆到桥亭听末班铃。" if record.choices.get("Y4")=="渡簿" else "种谱留下了季秋的家印。栗婆在瓜棚替她选来年的籽。"
	if area in ["L","K","C","T"] and "W5" in record.done:
		if site=="K4" and "W6" in record.done: return "失落的一拍回到了铜簧上。廊尽头有人跟着轻轻哼唱。"
		if site=="C6" and "W7" in record.done: return "三个摊号都找到了主人，旧摊砖挨着新码头。"
		if site=="T4" and "W8" in record.done: return "检修篮在第四拍停稳，芬恩坐篮巡钟去了。"
		return "玛拉先报晨市。旧摊主赶在第一艘船前支起篷布。" if record.choices.get("W5")=="晨市" else "玛拉报了静港。雾里第一班小船安静地靠上码头。"
	if area=="oasis" and "M32" in record.done: return "先到的水灌满了营地的杯子。" if record.choices.get("M32")=="营地" else "岸灯先冷却下来，船工在校时条上画了圈。"
	if area=="press" and "M83" in record.done: return "首印的%s上留下了阿渡的字。" % record.choices.get("M83","袖珍本")
	return ""

func rest() -> void:
	game.apply_supplies()
	game.checkpoint()
	show("沿途驿站","伙伴歇好了","队伍体力恢复，药剂和捕获球已补足。",[["回到地图",close]])

func depart(target: String, gate: String) -> void:
	if not Progress.unlocked(gate, record):
		var reason: String = Book.QUESTS[gate].title if gate in Book.QUESTS else {"proofs":"瓜蒂印与渡簿拓片","red":"赤炉母表的拓片","white":"白脊母尺的拓片"}.get(gate,"勘路凭证")
		show("路牌", "这条路还没开", "这里还缺一项记录　"+reason)
		return
	var ids := target.split(".")
	var layout := World.layout(ids[0])
	var anchor: Vector2 = layout.points[ids[1]].pos
	var arrival := layout.nearest_floor(anchor+Vector2(0,13),80)
	if not arrival.is_finite(): return
	close()
	game.begin_threshold(ids[0],"",arrival,Vector2.DOWN,Book.MAPS.get(ids[0],{}).get("view","沿原路可以折返。"))

func step_index(id: String) -> int:
	return record.steps.get(id,0)

func open_step(id: String, anchor: String, feedback: String = "") -> void:
	if id not in available_at(anchor): return
	var idx := step_index(id)
	var q: Dictionary = Book.QUESTS[id]
	var found: Array = Scenes.get(id+"."+str(idx),[q.action,["在"+site_name(anchor)+"勘记" if idx+1<q.steps.size() else "完成"+q.title]])
	var body: String = found[0]
	if id=="M52":
		body = (["餐梯的上层比下层重一截。把配重移回中档，夜餐托盘才肯停下。","用甲板灯侧照夜票，看见打孔的班次原来是末班。","去货栈守住存根，把船工的名字带出甲板。"] if record.choices.get("M51")=="ship" else ["在白色标记处把安全绳换到自己的扣环，潜钟下沉才有回路。","贴近钟壁听三次回音，钟号的末位随着余震显出来。","沿缆沟护住钟号拓本，在回潮前回到索站。"])[idx]
	if id in ["M72","M73"]:
		var travel := anchor.begins_with("volcano.")
		body += " 红砂停止抖动时，两次短喷之间露出红刻线。" if travel else " 在脚印背风的一面，蓝尺留着没有结霜的细缝。"
	if id=="M54" and idx==1: body += " 祝弦核过夜票，签下证词。" if record.choices.get("M51")=="ship" else " 菈妮播放了潜钟里留存的末班回铃。"
	if id=="M83" and idx==1: body += " 批注已附上%s首桶、%s见证和%s首站。" % [record.choices.get("M32","营地"),"夜票" if record.choices.get("M51")=="ship" else "钟号","火口" if record.choices.get("M71")=="volcano" else "雪线"]
	var actions := []
	for i in found[1].size():
		var verb: String = found[1][i]
		actions.append([verb.trim_prefix("!"),act.bind(id,anchor,i,verb.begins_with("!"),idx)])
	show(q.group+"　·　"+site_name(anchor),q.title,(feedback+"\n" if not feedback.is_empty() else "")+body,actions)

func act(id: String, anchor: String, index: int, wrong: bool, expected: int, timed := false) -> void:
	if step_index(id)!=expected or id not in available_at(anchor): return
	if wrong:
		open_step(id,anchor,"线索和这个做法对不上。再看一眼原处留下的痕迹。")
		return
	if (id=="W2" and expected==1) or (id=="W4" and expected==1):
		if not timed:
			show("绞盘试行","留给船的四秒","从上弦算起，在第四秒拉下把手。过早或过迟都能当场重新上弦。",[["拉停绞盘",act.bind(id,anchor,index,false,expected,true)]],true)
			return
		var elapsed := (Time.get_ticks_msec()-panel.started)/1000.0
		if elapsed<3.5 or elapsed>5.0:
			open_step(id,anchor,"本次用时 %.1f 秒，船还没对准闸口。重新上弦即可。" % elapsed)
			return
	if Progress.VOTES.get(id,-1)==expected:
		record.choices[id]=Progress.CHOICES[id][index]
	if id=="W3" and expected==1: record.choices.W3=anchor.get_slice(".",1)
	var foe: String=Book.QUESTS[id].battles.get(str(expected),"")
	if not foe.is_empty():
		close()
		if id=="M72" and anchor.begins_with("snow."): foe="snowmail_pup"
		if id=="M73" and anchor.begins_with("volcano.") and expected==0: foe="fire_fan_inspector"
		fight={"id":id,"index":expected,"anchor":anchor}
		game.begin_battle(foe,LEVELS[Book.QUESTS[id].ch-1],0,true)
		return
	if id=="M82" and expected in [0,2]: record["tide"] = "昨夜" if expected==0 else "今晨"
	if id=="M82": refresh_map()
	var msg := advance(id)
	game.checkpoint()
	var buttons := [["回到地图", close]]
	if id == "M64" and id in record.done and game.inner_entry_pending():
		buttons = [["稍后再去", close], ["进入里世界", func():
			close()
			game.begin_fold(World.Inner.PORTALS.fold_archive.inner)]]
	show(Book.QUESTS[id].group,Book.QUESTS[id].title,msg,buttons)

func prepare_foe(foe: Dictionary) -> void:
	if fight.is_empty(): return
	var id: String=fight.id
	var tutorial := id in ["M13","M14"]
	var guardian: bool = id in ["M21","M43","M83"] or (id=="M63" and fight.index==1)
	# Escort opponents yield once the road is clear. Guardians hold their position longer.
	foe["road_hp"] = 0.60 if tutorial else (0.90 if guardian else 0.74)
	foe["road_power"] = 0.57 if tutorial else (0.83 if guardian else 0.72)
	foe.hp=Data.max_hp(foe)

func win() -> String:
	var id: String=fight.id
	var expected: int=fight.index
	fight.clear()
	if expected!=step_index(id) or id in record.done: return ""
	return advance(id)

func advance(id: String) -> String:
	var q: Dictionary = Book.QUESTS[id]
	var step := step_index(id)+1
	if step<q.steps.size():
		record.steps[id]=step
		var target: String = Progress.targets(id,record)[0]
		return "已记下。下一处在"+area_name(target.get_slice(".",0))+"的"+site_name(target)+"。"
	record.steps.erase(id)
	record.done.append(id)
	if record.track==id: record.track=""
	var result: String=q.out
	if id.begins_with("M"):
		var ch: int=q.ch-1
		# Chapter one's first two opening pages precede the starter. Divide its award over the two playable nodes.
		var count := 2 if ch==0 else 4
		var slot := (int(id.right(1))-1)%count
		var xp := floori(float(NODE_XP[ch])/count)+int(slot < NODE_XP[ch]%count)
		var money := floori(float(COINS[ch])/count)+int(slot < COINS[ch]%count)
		var growth: String=game.gain_xp(xp)
		for member: Dictionary in game.carried_members():
			if Data.member_key(member)!=Data.member_key(game.active_member()): Data.apply_xp(member,ceili(xp*0.5))
		var prize: String=game.grant_rewards({},money)
		result+="　勘记经验 +%d%s　%s" % [xp,growth,prize]
		if id in FLAGS: game.chapter=maxi(game.chapter,FLAGS[id])
		if id=="M81": game.inner_step=maxi(game.inner_step,World.Inner.Step.VALVE)
		if id=="M82": game.inner_step=maxi(game.inner_step,World.Inner.Step.PRESS)
		if id=="M83": game.inner_step=World.Inner.Step.COMPLETE
		if id.ends_with("4") or id in ["M13","M21","M33","M43","M61","M62","M72","M73","M81","M83"]:
			game.apply_supplies()
			result+="　队伍在站点歇脚，体力与基础补给已恢复。"
	elif id in ["Y5","W5"] or id[0] not in ["Y","W"]:
		var amount:=12 if id in ["Y5","W5"] or id.begins_with("X") else 10
		result+="　"+str(game.grant_rewards({},amount))
	refresh_map()
	game.audio.sfx("repair")
	return result

func flip(phase: String) -> void:
	record.tide=phase
	refresh_map()
	game.checkpoint()
	show("错潮夹页",phase+"的断讯巡线站","昨夜水退，阀门可以操作。今晨水涨，旧塔线头浮出水面。")

func visible_prop(id: String) -> bool:
	if id.begins_with("LowTideMarket"): return "W4" in record.done
	match id:
		"NPCG1": return "Y5" not in record.done
		"GrannySeeds": return "Y5" in record.done and record.choices.get("Y4")=="种谱"
		"GrannyFerry": return "Y5" in record.done and record.choices.get("Y4")=="渡簿"
		"MarketStall": return record.choices.get("W5")=="晨市"
		"QuietBoat": return record.choices.get("W5")=="静港"
		"AfterLamp": return "Y8" in record.done
		"Choir": return "W6" in record.done
		"Technician": return "W8" in record.done
	return true

func refresh_map() -> void:
	if game==null or not game.room_id.is_empty(): return
	if game.location=="inner_relay":
		var relay:=World.layout(game.location)
		relay.route_barriers.clear()
		if "M81" in record.done:
			var inactive: String="inner_tower" if record.get("tide","今晨")=="昨夜" else "inner_valve"
			var pos: Vector2=relay.points[inactive].pos
			relay.route_barriers.append([pos-Vector2(16,-10),pos+Vector2(16,10)])
		return
	if game.location not in Book.MAPS: return
	var layout:=World.layout(game.location)
	layout.route_barriers.clear()
	for rail: Array in Book.MAPS[game.location].barriers:
		if not Progress.unlocked(rail[0],record):
			layout.route_barriers.append([Vector2(rail[1][0],rail[1][1]),Vector2(rail[2][0],rail[2][1])])
	if game.location=="C":
		game.view.minimap_cache.erase("C")
		layout.texture = load("res://assets/generated/tideward/map_kit/field_remaster/C-terrain.webp" if "W4" in record.done else "res://assets/generated/tideward/map_kit/field_remaster/C_high-terrain.webp")

func journal(which := 0, page := 0) -> void:
	if game.state not in [game.State.EXPLORE,game.State.EXPEDITION]: return
	section=which
	page_index=page
	var choices := []
	var main := current()
	if which==0:
		var goal := objective()
		for i in range(1,6):
			choices.append([["","八章勘路","人物与远征","夜渡附册","雾港潮刻","领取伙伴凭条"][i],journal.bind(i,0)])
		show("外测员 · 毅川","勘路手册",goal.title+"　"+goal.goal+"\n已收录 %d / %d 项。" % [record.done.size(),Book.QUESTS.size()],choices)
		return
	if which==5:
		claim_menu()
		return
	var ids := []
	for id: String in Book.QUESTS:
		var group:=1 if id.begins_with("M") else (3 if id.begins_with("Y") else (4 if id.begins_with("W") else 2))
		if group==which: ids.append(id)
	var size:=4
	var total:=ceili(float(ids.size())/size)
	for id: String in ids.slice(page*size,(page+1)*size):
		var status := "已收录" if id in record.done else ("可勘查" if Progress.available(id,record,main) else "待发现")
		choices.append([status+"　"+Book.QUESTS[id].title,read_task.bind(id)])
	if page>0: choices.append(["上一页",journal.bind(which,page-1)])
	if page+1<total: choices.append(["下一页",journal.bind(which,page+1)])
	choices.append(["手册目录",journal.bind(0,0)])
	show("勘路手册　%d / %d" % [page+1,total],["","八章勘路","人物与远征","夜渡附册","雾港潮刻"][which],"选一则记录查看地点、证词与进度。",choices)

func read_task(id: String) -> void:
	var q: Dictionary=Book.QUESTS[id]
	var body: String=q.out if id in record.done else q.action
	var buttons := []
	if Progress.available(id,record,current()):
		var next:=Progress.targets(id,record)[0]
		body+="\n前往"+area_name(next.get_slice(".",0))+" · "+site_name(next)
		buttons.append(["在地图上追踪",track.bind(id)])
	elif id not in record.done and q.pre in Book.QUESTS: body+="\n先完成「"+Book.QUESTS[q.pre].title+"」。"
	if id in record.choices: body+="\n我的记录　"+str({"ship":"游轮夜票","seabed":"海床钟号","volcano":"赤炉火山","snow":"白脊雪原"}.get(record.choices[id],record.choices[id]))
	buttons.append(["返回列表",journal.bind(section,page_index)])
	show(q.group,q.title,body,buttons)

func track(id: String) -> void:
	record.track=id
	close()
	game.checkpoint()

func claim_menu() -> void:
	var buttons:=[]
	for voucher in ["M24","M34","备一","备二"]:
		var gate: String={"备一":"M34","备二":"M64"}.get(voucher,voucher)
		if gate not in record.done or voucher in record.get("claims",[]): continue
		for i in Data.STARTER_COUNT:
			var species: String=Data.SPECIES[i]
			var owned: bool=game.party.any(func(member): return member.id==species)
			if (voucher.begins_with("M") and owned) or (not voucher.begins_with("M") and not owned): continue
			buttons.append([("招募" if voucher.begins_with("M") else ("1★后备" if voucher=="备一" else "2★后备"))+"　"+Data.creature(species).name,claim.bind(voucher,species)])
		if not buttons.is_empty(): break
	buttons.append(["手册目录",journal.bind(0,0)])
	show("勘路手册","伙伴凭条","草原与绿洲的签记可以邀请另外两种初始伙伴。两份后备凭条可兑换已经结识的初始伙伴。",buttons)

func claim(voucher: String, species: String) -> void:
	if voucher in record.get("claims",[]): return
	var member:=Data.member(species,maxi(3,game.active_member().level-1) if voucher.begins_with("M") else 3)
	if voucher=="备二": member.stars=2; member.hp=Data.max_hp(member)
	game.add_partner(member)
	if not record.has("claims"): record.claims=[]
	record.claims.append(voucher)
	game.checkpoint()
	claim_menu()

