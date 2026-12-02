extends SceneTree

const Session = preload("res://scripts/lan/session.gd")
const Rules = preload("res://scripts/modes/blast_arena/rules.gd")
const Mode = preload("res://scripts/modes/blast_arena/mode.gd")
const Profile = preload("res://scripts/lan/profile.gd")
const ACCOUNTS := {
	"Host": ["LanHost", "robot"],
	"Keeper": ["海风-01", "newt"],
	"Rival": ["Rival_07", "moth"],
	"Dropper": ["Dropper-3", "turtle"],
	"Duplicate": ["lANhOST", "turtle"],
	"Full": ["extra-full", "robot"],
	"InGame": ["extra-live", "robot"],
	"Expired": ["old-invite", "robot"],
	"Watcher": ["observer", "robot"],
}
const REJECTIONS := {"Duplicate": "此玩家 ID", "Full": "房间已满", "InGame": "对局已开始", "Expired": "重新创建"}

var session: Session
var mode: Mode
var name_text: String
var is_host: bool
var capture_dir := ""
var _start_gate := ""


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() < 4:
		_fail("Expected transport, port, test player and isolated profile file")
		return
	var backend := args[0]
	var port := int(args[1])
	name_text = args[2]
	is_host = name_text == "Host"
	for option in args.slice(4):
		if option == "--check-room-limits":
			_start_gate = args[3].get_base_dir().path_join("full-checked")
		else:
			capture_dir = option
	session = root.get_node("LanSession") as Session
	session.profile = Profile.new(args[3])
	if is_host:
		change_scene_to_file("res://scenes/main.tscn")
		await scene_changed
		await _capture("title")
		current_scene.keyboard_shortcut(KEY_L)
		current_scene.keyboard_shortcut(KEY_ENTER)
	else:
		change_scene_to_file(Session.LOBBY_SCENE)
	await scene_changed
	var account: Array = ACCOUNTS[name_text]
	current_scene._account_id.text = account[0]
	current_scene._name.text = name_text
	var avatar: Button = current_scene._avatar_buttons[account[1]]
	avatar.button_pressed = true
	avatar.pressed.emit()
	current_scene._save_profile_button.pressed.emit()
	var saved := Profile.new(args[3]).current()
	if saved.account_id != account[0] or saved.name != name_text or saved.avatar_id != account[1]:
		_fail("Lobby did not save the selected account")
		return
	await _capture("account")
	var invite_file := args[3].get_base_dir().path_join("room.invite")
	if name_text in ["Keeper", "Watcher", "Full", "InGame"]:
		var listed_id: String = Session.Address.parse_invite(FileAccess.get_file_as_string(invite_file)).id
		if not await _until(func(): return current_scene._room_rows.has(listed_id), "nearby room discovery"):
			return
		var row: Button = current_scene._room_rows[listed_id]
		if not str(port) in row.tooltip_text:
			_fail("Listed room lost its game port")
			return
		if name_text == "Watcher":
			if not await _until(func(): return not current_scene._room_rows.has(listed_id), "closed room expiry", 45000):
				return
			print("LAN_TEST_PASS ", backend, " ", name_text)
			quit()
			return
		if name_text in ["Full", "InGame"]:
			var state := "已满" if name_text == "Full" else "对局中"
			if not await _until(func(): return row.disabled and state in row.get_child(0).get_node("Availability").text, "unavailable room row"):
				return
	var started := Time.get_ticks_msec()
	var error: Error = OK
	if is_host:
		error = session.host_room("blast_arena", "", port, "127.0.0.1", backend)
		if error == OK:
			var file := FileAccess.open(invite_file, FileAccess.WRITE)
			file.store_string(session.room_invite)
			file.close()
	elif name_text == "Keeper":
		await _capture("nearby")
		var id: String = Session.Address.parse_invite(FileAccess.get_file_as_string(invite_file)).id
		current_scene._room_rows[id].pressed.emit()
		if session.room_invite != FileAccess.get_file_as_string(invite_file):
			_fail("A guest could not forward the host's complete invitation")
			return
	elif name_text in ["Rival", "Expired"]:
		var invite := FileAccess.get_file_as_string(invite_file)
		if name_text == "Expired":
			invite = invite.replace(Session.Address.parse_invite(invite).id, Session.Address.new_id())
		else:
			# Try an unused local interface first, then the host in the same invitation.
			invite = invite.replace("/127.0.0.1", "/127.0.0.2,127.0.0.1")
		current_scene._invite_field.text = invite
		current_scene._invite_field.text_changed.emit(invite)
		current_scene._invite_join.pressed.emit()
	else:
		error = _join(backend, port)
	if error != OK:
		_fail("Could not open peer: " + error_string(error))
		return
	if REJECTIONS.has(name_text):
		if not await _until(func(): return session.phase == Session.Phase.IDLE, "rejected join"):
			return
		if not str(REJECTIONS[name_text]) in session.notice or Time.get_ticks_msec() - started >= Session.CONNECT_MS:
			_fail("Expected a prompt and specific rejection, got " + session.notice)
			return
		print("LAN_TEST_PASS ", backend, " ", name_text)
		quit()
		return
	if name_text == "Dropper":
		if not current_scene._cancel.visible:
			_fail("The lobby did not expose cancellation during a connection")
			return
		current_scene._cancel.pressed.emit()
		if session.phase != Session.Phase.IDLE or not session.players.is_empty() or _join(backend, port) != OK:
			_fail("Canceling a connection prevented the next join")
			return
	if is_host:
		print("LAN_HOST_LISTENING")
		session.start_match()
		if session.phase != Session.Phase.LOBBY:
			_fail("A four-player mode accepted an incomplete roster")
			return
	if not await _start_round():
		return
	if not await _first_round():
		return
	if is_host:
		await create_timer(0.35).timeout
		session.return_to_lobby()
	if not await _until(func(): return session.phase == Session.Phase.LOBBY and current_scene != null and current_scene.scene_file_path == Session.LOBBY_SCENE, "return to room"):
		return
	if not await _start_round():
		return
	if not await _battery_round():
		return
	if name_text == "Dropper":
		session.leave_room()
		if not await _until(func(): return session.phase == Session.Phase.IDLE and current_scene != null and current_scene.scene_file_path == Session.LOBBY_SCENE, "local return after leaving"):
			return
	else:
		if not await _until(func(): return session.players.size() == 3 and mode.state.players[_slot("Dropper")].stun == Rules.ELIMINATED, "mid-round disconnect"):
			return
		if is_host:
			await create_timer(0.45).timeout
			session.leave_room()
		if not await _until(func(): return session.phase == Session.Phase.IDLE and current_scene != null and current_scene.scene_file_path == Session.LOBBY_SCENE, "return after host closure"):
			return
		if not is_host and session.notice.is_empty():
			_fail("Host closure did not explain disconnect")
			return
	print("LAN_TEST_PASS ", backend, " ", name_text)
	quit()


func _start_round() -> bool:
	if not await _until(func(): return session.phase == Session.Phase.LOBBY, "join lobby"):
		return false
	if is_host:
		if not await _until(func(): return session.can_start(), "four ready players"):
			return false
		if not _start_gate.is_empty():
			print("LAN_ROOM_AT_CAPACITY")
			if not await _until(func(): return FileAccess.file_exists(_start_gate), "full-room rejection"):
				return false
			_start_gate = ""
		await _capture("lobby")
		session.start_match()
	else:
		session.start_match()
		if session.phase != Session.Phase.LOBBY:
			_fail("A guest started the game")
			return false
		session.set_ready(true)
	if not await _until(func(): return session.phase == Session.Phase.PLAYING, "load and apply initial state"):
		return false
	current_scene.set_physics_process(false)
	mode = current_scene.get_node("LanMode") as Mode
	if mode == null or mode.state.is_empty() or mode.roster.size() != Rules.SEATS or not mode.running:
		_fail("The scene loaded without a ready adapter and initial state")
		return false
	for actor: Dictionary in mode.state.players:
		if actor.capacity != 1 or actor.reach != 2 or actor.speed != 0 or actor.gear != 0 or actor.recent != Rules.Parts.Kind.NONE:
			_fail("A new round inherited equipment")
			return false
	var expected := ["Host", "Keeper", "Rival", "Dropper"]
	for player: Dictionary in mode.roster.values():
		if not player.name in expected:
			_fail("The joined roster did not contain the expected players")
			return false
		var account: Array = ACCOUNTS[player.name]
		if player.account_id != account[0] or player.avatar_id != account[1]:
			_fail("The joined roster did not retain the saved ID and avatar")
			return false
		expected.erase(player.name)
	if is_host:
		print("LAN_ROUND_STARTED")
	return true


func _join(backend: String, port: int) -> Error:
	if backend == "websocket":
		return session.join_room("ws://127.0.0.1:%d" % port, "", 0, backend)
	return session.join_room("127.0.0.1", "", port, backend)


func _first_round() -> bool:
	if not await _until(func(): return int(mode.state.tick) > Rules.COUNTDOWN + 5, "start countdown"):
		return false
	var keeper := _slot("Keeper")
	var spawn: Vector2i = Rules.SPAWNS[keeper]
	var inward := Vector2i(1 if spawn.x == 1 else -1, 0)
	var side := spawn + inward
	var safe := spawn + Vector2i(0, 1 if spawn.y == 1 else -1)
	var crate := Rules.cell_of(spawn + inward * 2)
	if name_text == "Keeper":
		if not await _walk_to(side):
			return false
		mode.plant_bomb()
		if not await _until(func(): return mode.state.bombs[Rules.cell_of(side)] > 0, "guest bomb placement"):
			return false
		if not await _walk_to(spawn) or not await _walk_to(safe):
			return false
	else:
		mode.plant_bomb()
	if not await _until(func(): return _has_active_cell(mode.state.bombs), "reliable bomb placement"):
		return false
	await _capture("arena")
	if not await _until(func(): return mode.state.blasts[crate] > 0, "opening crate blast"):
		return false
	if mode.state.board[crate] != Rules.Tile.FLOOR or mode.state.pickups[crate] != Rules.Parts.Kind.NONE:
		_fail("Opening crate exposed a part inside the blast")
		return false
	if not await _until(func(): return mode.state.pickups[crate] != Rules.Parts.Kind.NONE, "visible crate pickup"):
		return false
	var part := int(mode.state.pickups[crate])
	if part not in Rules.Parts.BASIC:
		_fail("An opening crate did not contain a basic upgrade")
		return false
	await _capture("parts-on-floor")
	if name_text == "Keeper":
		await create_timer(0.40).timeout
		if not await _walk_to(spawn) or not await _walk_to(side) or not await _walk_to(Rules.point_of(crate)):
			return false
	if not await _until(func(): return mode.state.players[keeper].recent == part and mode.state.pickups[crate] == Rules.Parts.Kind.NONE, "single authoritative pickup"):
		return false
	var stat: Dictionary = Rules.Parts.SPECS[part]
	for slot in Rules.SEATS:
		var expected: int = int(stat.base) + int(slot == keeper)
		if mode.state.players[slot][stat.stat] != expected:
			_fail("The pickup was duplicated or awarded to the wrong player")
			return false
	print("LAN_PART_SYNC ", part, " ", mode.state.players[keeper][stat.stat], " ", crate)
	await _capture("parts-equipped")
	if not await _until(func(): return mode.state.result != Rules.RUNNING, "round result"):
		return false
	if mode.state.result != keeper:
		_fail("Peers disagreed with the expected survivor")
		return false
	return true


func _walk_to(point: Vector2i) -> bool:
	var slot := _slot(name_text)
	var cutoff := Time.get_ticks_msec() + 2200
	while Time.get_ticks_msec() < cutoff:
		var actor: Dictionary = mode.state.players[slot]
		var delta := point - Rules.point_of(actor.cell)
		if delta == Vector2i.ZERO:
			mode.move_direction(0)
			return true
		if actor.stun != 0:
			break
		var direction := Vector2i(signi(delta.x), 0) if delta.x != 0 else Vector2i(0, signi(delta.y))
		mode.move_direction(Rules.DIRECTIONS.find(direction))
		await create_timer(0.025).timeout
	mode.move_direction(0)
	_fail("Guest did not reach " + str(point))
	return false


func _battery_round() -> bool:
	if not await _until(func(): return int(mode.state.tick) > Rules.COUNTDOWN, "second round countdown"):
		return false
	var keeper := _slot("Keeper")
	# Exercise the rare tool in every transport run without depending on the random crate position.
	if is_host:
		mode._rules.pickups[mode._rules.actors[keeper].cell] = Rules.Parts.Kind.BATTERY
	if not await _until(func(): return (int(mode.state.players[keeper].gear) & Rules.Parts.BATTERY_FLAG) != 0, "battery collected by guest"):
		return false
	if name_text == "Keeper":
		mode.plant_bomb()
	if not await _until(func(): return mode.state.players[keeper].stun > 0, "guest stunned with battery"):
		return false
	if name_text == "Keeper":
		await _capture("battery-ready")
		await create_timer(0.25).timeout
		var use: InputEvent
		if session.transport_id == "websocket":
			use = InputEventJoypadButton.new()
			use.button_index = JOY_BUTTON_X
		else:
			use = InputEventKey.new()
			use.keycode = KEY_E
		use.pressed = true
		root.push_input(use)
		use.pressed = false
		root.push_input(use)
	return await _until(func(): return mode.state.players[keeper].stun == 0 and mode.state.players[keeper].gear == 0 and mode.state.players[keeper].guard > 0, "guest battery consumed and recovery synchronized")


func _slot(player_name: String) -> int:
	for player: Dictionary in mode.roster.values():
		if player.name == player_name:
			return int(player.slot)
	return -1


func _has_active_cell(cells: PackedByteArray) -> bool:
	for value in cells:
		if value > 0:
			return true
	return false




func _until(predicate: Callable, operation: String, timeout_ms := 10000) -> bool:
	var deadline := Time.get_ticks_msec() + timeout_ms
	while not predicate.call():
		if Time.get_ticks_msec() >= deadline:
			_fail("Timed out waiting for " + operation + " (" + session.notice + ")")
			return false
		await process_frame
	return true


func _capture(label: String) -> void:
	var render_here := name_text == "Keeper" if label in ["nearby", "parts-equipped", "battery-ready"] else is_host
	if capture_dir.is_empty() or not render_here:
		return
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	if image == null or image.save_png(capture_dir.path_join(label + ".png")) != OK:
		_fail("Could not save " + label)


func _fail(message: String) -> void:
	push_error("%s: %s" % [name_text, message])
	quit(1)
