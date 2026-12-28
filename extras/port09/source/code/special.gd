extends RefCounted
## Defer a full gauge until an attack, counter or timed phrase has resolved.
var game
var resume_target

func reset():
	resume_target=null

func advance():
	var g=game
	if g.flight.active or g.paused or g.end or g.life<=0. or g.intro_active:return
	var q=g.shock
	if resume_target!=null:
		var bot=resume_target
		reset()
		if is_instance_valid(bot) and g.flight.combo==g.flight.MAX_TAPS and g.stun<=0. and not q.active:
			q.resume_relay(bot)
		return
	if not g.auto_burst or g.energy<100. or g.burst_time>0. or g.circuit.intermission():return
	if g.needs_break or g.stun>0. or g.stop>0. or g.dash or g.tech_kind or g.slam.active:return
	if g.riposte_target or g.counter_source or g.throw_requested or g.guarding:return
	if q.active:
		# The current note, scripted retaliation and turn choice all take priority.
		if q.beat!=q.RELAY or not is_instance_valid(q.target) or q.target.down:return
		var bot=q.target
		if g.flight.can_catch(bot) and g.start_burst(true):resume_target=bot
	elif not g.move and not g.music_target:
		g.start_burst(true)
