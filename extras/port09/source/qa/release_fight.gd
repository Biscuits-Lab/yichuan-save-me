extends RefCounted

# --fixed-fps can advance a whole fight in less than a second. The dummy
# mixer still retires voices on a wall-clock thread, after the fight exits.
static func finish(fight:Node) -> void:
	var tree:=fight.get_tree()
	fight.queue_free()
	for i in 12:
		await tree.process_frame
		OS.delay_msec(15)
