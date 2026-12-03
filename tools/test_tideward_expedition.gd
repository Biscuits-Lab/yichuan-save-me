extends SceneTree

const World = preload("res://scripts/tideward_world.gd")
const Book = preload("res://scripts/tideward_expedition_content.gd")
const Progress = preload("res://scripts/tideward_expedition_state.gd")
const Save = preload("res://scripts/tideward_save.gd")
const Data = preload("res://scripts/tideward_data.gd")
var game
var run_number := 0
var fought := 0
var combat_actions := 0
var full_combat := OS.get_environment("TIDEWARD_FULL_COMBAT") == "1"
var assertions := 0
var failure := ""
var qa_dir := ""

func _initialize() -> void:
	call_deferred("run")

func check(ok: bool, description: String) -> bool:
	assertions+=1
	if not ok and failure.is_empty():
		failure=description
		printerr("EXPEDITION FAIL: "+description)
	return ok

func run() -> void:
	qa_dir=OS.get_user_data_dir().path_join("expedition-qa-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(qa_dir)
	for route in 4:
		run_number=route
		fought=0
		game=load("res://scenes/tideward.tscn").instantiate()
		game.save_directory=qa_dir.path_join(str(route))
		DirAccess.make_dir_recursive_absolute(game.save_directory)
		root.add_child(game)
		game.set_process(false)
		game.rng.seed=27831+route
		game.choose_save_slot(0)
		if not check(game.state==game.State.OPENING,"empty slot begins with the letter"): break
		for _i in 20:
			if game.state!=game.State.OPENING: break
			game.advance_opening()
		game.select_starter(route%3)
		if not check(game.state==game.State.EXPLORE and game.expedition.current()=="M13","starter enters the first field objective"):break
		if route==0:
			var old: Dictionary=game.progress_snapshot().duplicate(true)
			old.version=17
			old.chapter=World.Chapter.COMPLETE
			old.erase("expedition")
			var migrated:=Save.normalize_progress(old)
			if not check(not migrated.is_empty() and Progress.main_task(migrated.expedition)=="M71","v17 surface finish migrates to new mountain chapter"): break
			var old_rewind:=Save.make_record("first",old)
			if not check(not Save.normalize_record(old_rewind).is_empty(),"old rewind migrates independently"):break
		for id: String in story_order(route):
			if id in game.expedition.record.done: continue
			if id=="W4" and route==0:
				if not travel("C") or not actor_anchor("C",World.WAYPOINT_SITE): break
				game.interact(); game.request_waypoint_save()
				if not check(game.state==game.State.WAYPOINT_SAVED,"record high water at lost city mirror"):break
				game.cancel()
				game.state=game.State.EXPLORE
			if not do_quest(id): break
			if id=="W4" and route==0:
				var snapshot:=Save.read(game.save_path)
				if not check("W4" not in snapshot.rewind.progress.expedition.done and "W4" in snapshot.expedition.done,"independent rewind kept the earlier waterline"):break
				game.state=game.State.DEFEAT
				game.review_rewind(); game.settle_defeat(true); settle()
				if not check(game.location=="C" and "W4" not in game.expedition.record.done and not near_floor(World.points("C").C5.pos,connected("C")),"rewind restores high water and blocks the plaza"):break
				if not do_quest("W4"):break
			if id in ["M24","M34"]:
				game.expedition.claim_menu()
				game.expedition.panel.options[0].pressed.emit()
				game.expedition.close()
			if id in ["M44","M54","M64","M74","M84","Y4","W4","W5"]:
				var saved:=Save.read(game.save_path)
				if not check(not saved.is_empty() and id in saved.expedition.done,"disk continuation after "+id): break
				game.restore_progress(saved)
			if id=="M84":
				if not check(fought==28,"28 fixed wins, got "+str(fought)): break
				if not check(game.party[0].level>=9 if full_combat else game.party[0].level==10,"no-grind lead reaches level ten"):break
			if id in ["Y5","W5"]:
				var before: int=game.coins
				var anchor: String=Book.QUESTS[id].steps[-1]
				game.expedition.interact(anchor.get_slice(".",1))
				game.expedition.close()
				if not check(before==game.coins,"one-time ending reward "+id): break
		if failure.is_empty():
			check(game.expedition.record.done.size()==74,"all main, character, expedition and bonus records: "+str(game.expedition.record.done.size()))
			for area: String in Book.MAPS:
				check(area in game.visited,"real visit registered "+area)
				if route==0: physical_map(area)
			print("ROUTE ",route," fights ",fought," records ",game.expedition.record.done.size()," choices ",game.expedition.record.choices)
		game.free()
		if not failure.is_empty(): break
	if full_combat: print("FULL-HP COMBAT actions ",combat_actions," wins ",fought)
	print("EXPEDITION QA ",assertions," checks; ",failure if not failure.is_empty() else "PASS")
	quit(1 if not failure.is_empty() else 0)

func story_order(route: int) -> Array:
	var ids:=Book.QUESTS.keys()
	var west:=["W1","W2","W3","W4","W5"]
	var east:=["Y1","Y3","Y2","Y4","Y5"]
	if route in [1,3]:
		for key in west+east: ids.erase(key)
		var after_sea:=ids.find("M54")+1
		for j in west.size():ids.insert(after_sea+j,west[j])
		var after_archive:=ids.find("M64")+1
		for j in east.size():ids.insert(after_archive+j,east[j])
	return ids

func connected(area: String) -> PackedVector2Array:
	var layout:=World.layout(area)
	return preload("res://scripts/tideward_wildlife.gd").connected_floor(layout,World.waypoint_arrival(area),layout.texture_rect)

func near_floor(p: Vector2, samples: PackedVector2Array) -> bool:
	for sample in samples:
		if sample.distance_squared_to(p)<20.0*20.0: return true
	return false

func physical_map(area: String) -> void:
	game.location=area
	game.room_id=""
	game.expedition.refresh_map()
	var floor:=connected(area)
	for key: String in Book.SITES[area]:
		check(near_floor(World.points(area)[key].pos,floor),"walk connectivity "+area+"."+key)

func settle() -> void:
	for _i in 14:
		if game.timer<=0: break
		game._process(game.timer+0.01)

func actor_anchor(area: String, key: String) -> bool:
	var pts: Dictionary=game.field_points()
	if not check(key in pts,"world point exists "+area+"."+key): return false
	var pt: Vector2=pts[key].pos
	var layout:=World.layout(game.location,game.room_id)
	for radius in [0,5,10,15,20,25,30,35]:
		for octant in 16:
			var pos: Vector2=pt+Vector2.RIGHT.rotated(octant*TAU/16.0)*radius
			if layout.walkable(pos):
				game.player=pos
				if game.interaction()==key: return true
	return check(false,"reachable interaction "+area+"."+key+" from "+str(pt))

func neighbors(area: String) -> Array:
	var result := []
	if area in World.Rooms.ROSTER: return [[World.Rooms.ROSTER[area].map,"room",""]]
	for gate_id: String in World.LOCATIONS[area].gates:
		var gate: Dictionary=World.GATES[gate_id]
		if game.can_cross(gate): result.append([gate.target,"road",gate_id])
	for room: String in World.Rooms.ROSTER:
		if World.Rooms.ROSTER[room].map==area: result.append([room,"room",room])
	for key: String in World.Inner.PORTALS:
		var link: Dictionary=World.Inner.PORTALS[key]
		if area==link.inner.map: result.append([link.surface.map,"mirror",key])
		elif area==link.surface.map and World.Inner.surface_link_open(link,game.inner_unlocked(),game.visited):
			result.append([link.inner.map,"mirror",key])
	for p: Dictionary in Book.PORTALS:
		if not Progress.unlocked(p.gate,game.expedition.record):continue
		if p.a.get_slice(".",0)==area:result.append([p.b.get_slice(".",0),"port",p.a,p.b,p.gate])
		elif not p.one and p.b.get_slice(".",0)==area:result.append([p.a.get_slice(".",0),"port",p.b,p.a,p.gate])
	return result

func travel(to: String) -> bool:
	var origin: String=game.expedition.location_key()
	var queue: Array=[origin]
	var paths: Dictionary={origin:[]}
	while not queue.is_empty() and not paths.has(to):
		var src: String=queue.pop_front()
		for edge: Array in neighbors(src):
			if paths.has(edge[0]): continue
			paths[edge[0]]=paths[src]+[edge]
			queue.append(edge[0])
	if not check(paths.has(to),"available physical route "+origin+" -> "+to+" during "+game.expedition.current()):return false
	for edge: Array in paths[to]:
		match edge[1]:
			"port":
				if not actor_anchor(game.location,edge[2].get_slice(".",1)):return false
				game.expedition.depart(edge[3],edge[4])
			"room": game.change_room(edge[2])
			"mirror": game.switch_world(edge[2])
			"road":
				var gate: Dictionary=World.GATES[edge[2]]
				var incoming: Dictionary=World.GATES[gate.other]
				var foot:=World.layout(edge[0]).nearest_floor(World.approach(incoming),85)
				game.begin_threshold(edge[0],"",foot,-incoming.dir)
		settle()
		if not check(game.expedition.location_key()==edge[0],"crossing reaches "+edge[0]+" at "+str(game.expedition.location_key())):return false
	return true

func do_quest(id: String) -> bool:
	var exp=game.expedition
	if not check(Progress.available(id,exp.record,exp.current()),"eligibility "+id):return false
	var q: Dictionary=Book.QUESTS[id]
	var last_coins: int=game.coins
	for i in q.steps.size():
		var anchors:=Progress.targets(id,exp.record)
		var target: String=anchors[run_number%anchors.size()]
		if not travel(target.get_slice(".",0)): return false
		var key:=target.get_slice(".",1)
		if not actor_anchor(target.get_slice(".",0),key):return false
		if game.location=="C" and id=="W3" and i==0:
			var blocked := false
			for rail: Array in World.layout("C").route_barriers:
				var mid: Vector2=(rail[0]+rail[1])/2
				if not World.walkable("C",mid): blocked=true
			if not check(blocked,"flooded city physically blocks crossing"):return false
			var high_floor:=connected("C")
			if not check(not near_floor(World.points("C").C5.pos,high_floor),"flooded plaza unreachable from upper dock"):return false
		game.interact()
		if not check(game.state==game.State.EXPEDITION,"normal E interaction opens page "+id+"/"+key):return false
		for btn: Button in exp.panel.options:
			if btn.text==q.title:
				btn.pressed.emit()
				break
		var opt:=0
		var moment: Array=exp.Scenes.get(id+"."+str(i),["",["继续"]])
		if moment[1].size()>1:
			if Progress.VOTES.get(id,-1)==i:
				opt=(run_number/2)%2 if id=="M71" else run_number%2
			elif str(moment[1][0]).begins_with("!"):opt=1
		exp.panel.options[opt].pressed.emit()
		if (id=="W2" or id=="W4") and i==1:
			if not check(exp.panel.started>=0,"real clock challenge "+id):return false
			exp.panel.options[0].pressed.emit()
			if not check(exp.step_index(id)==i and exp.panel.started<0,"premature brake retries"):return false
			exp.panel.options[0].pressed.emit()
			exp.panel.started-=4030
			exp.panel.options[0].pressed.emit()
		if not exp.fight.is_empty():
			settle()
			if not check(game.state==game.State.BATTLE and not game.can_flee() and not game.recruitable_battle(),"mandatory combat "+id):return false
			if full_combat:
				for turn in 65:
					if not game.can_act(): break
					var pet: Dictionary=game.active_member()
					if pet.hp < Data.max_hp(pet)*0.40 and game.can_use_item("supply",true):
						game.use_item("supply")
					else:
						var move:=0
						for n in range(1,Data.skill_count(pet)):
							if game.attack_damage(n)>game.attack_damage(move):move=n
						game.attack(move)
					combat_actions+=1
					settle()
			else:
				game.enemy.hp=1
				game.attack(0)
				settle()
			if not check(game.state==game.State.EXPLORE and exp.fight.is_empty(),"normal strike and field return "+id): return false
			fought+=1
		elif exp.panel.shade.visible: exp.close()
		if not check((id in exp.record.done) if i+1==q.steps.size() else (exp.step_index(id)==i+1),"persisted action "+id+"/"+str(i)):return false
	if id in ["Y5","W5"]:
		if not check(game.coins==last_coins+12,"12 coins exactly "+id):return false
	if id=="W4":
		if not travel("C"):return false
		if not check(World.layout("C").route_barriers.is_empty(),"water recedes and opens city"):return false
	return true

