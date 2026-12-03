extends SceneTree

const Profile = preload("res://scripts/lan/profile.gd")
const Session = preload("res://scripts/lan/session.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var directory := args[0]
	var name_text := args[1]
	var session := root.get_node("LanSession") as Session
	session.profile = Profile.new(directory.path_join(name_text + ".json"))
	change_scene_to_file(Session.LOBBY_SCENE)
	await scene_changed
	current_scene._account_id.text = name_text
	current_scene._name.text = name_text
	current_scene._host.pressed.emit()
	if not session.is_host or session.transport_id != "websocket" or not session.discovery.advertising:
		push_error("The default Create button did not open a discoverable cross-platform room")
		quit(1)
		return
	current_scene._copy_invite.pressed.emit()
	var shared := Session.Address.parse_invite(current_scene._share_text.text)
	if shared != Session.Address.parse_invite(session.room_invite) or not current_scene._share_text.visible:
		push_error("The Share button did not expose the complete room invitation")
		quit(1)
		return
	var addresses: PackedStringArray = Session.Address.parse_invite(session.room_invite).addresses
	if addresses[0].begins_with("169.254."):
		for address in addresses:
			if not address.begins_with("169.254."):
				push_error("A link-local adapter was preferred over a routable address")
				quit(1)
				return
	print("LAN_ROOM_OPEN ", session.room_invite)
	session.changed.connect(func():
		print("LAN_ROOM_SIZE ", session.players.size())
		for id: int in session.players:
			if id != Session.HOST_ID:
				print("LAN_GUEST ", session.players[id].account_id)
	)
	while not FileAccess.file_exists(directory.path_join(name_text + ".stop")):
		await create_timer(0.1).timeout
	session.leave_room()
	quit()
