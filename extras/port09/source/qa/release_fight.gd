extends RefCounted

# --fixed-fps can advance a whole fight in less than a second. The dummy
# mixer still retires voices on a wall-clock thread, after the fight exits.
static func finish(fight:Node) -> void:
	var tree:=fight.get_tree()
	fight.queue_free()
	for i in 12:
		await tree.process_frame
		OS.delay_msec(15)

# Use real third-wave surfacing and entry timing. Only isolate bystanders;
# check_route exercises all fifteen opponents through ordinary combat.
static func await_entrance(game) -> bool:
	var tree:SceneTree=game.get_tree()
	for foe in game.foes:
		if foe==game.elite:continue
		foe.bound=true
		if foe.serial<8:
			foe.emerging=false
			foe.down=true
			foe.rig.visible=false
	for i in 120:
		if not game.circuit.arriving:break
		if game.intro_left>0.:return false
		await tree.physics_frame
	return game.intro_left>0. and not game.circuit.arriving and game.elite!=null and not game.elite.emerging and game.elite.current=="Entrance"
