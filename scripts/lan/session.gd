extends Node

signal changed
signal invitation_opened

const Modes = preload("res://scripts/lan/modes.gd")
const Mode = preload("res://scripts/lan/mode.gd")
const Transport = preload("res://scripts/lan/transport.gd")
const Transports = preload("res://scripts/lan/transports.gd")
const Profile = preload("res://scripts/lan/profile.gd")
const Address = preload("res://scripts/lan/room_address.gd")
const Discovery = preload("res://scripts/lan/discovery.gd")
const Rtc = preload("res://scripts/lan/rtc_transport.gd")
const Signaling = preload("res://scripts/lan/rtc_signaling.gd")
const LOBBY_SCENE := "res://scenes/lan/lobby.tscn"
const HOST_ID := 1
const DEFAULT_PORT := 24770
const PROTOCOL_VERSION := 2
const MAX_COMMAND_BYTES := 1024
const MAX_LATEST_BYTES := 1024
const MAX_RELIABLE_BYTES := 65536
const CONNECT_MS := 8000
const LOAD_MS := 15000
const ROOM_REPLACED := "此房间已关闭或重新创建，请使用新的房间邀请。"

enum Phase { IDLE, CONNECTING, LOBBY, LOADING, PLAYING }

var phase: Phase = Phase.IDLE
var players: Dictionary = {}
var mode_id := ""
var transport_id := ""
var is_host := false
var port := DEFAULT_PORT
var bound_address := "*"
var notice := ""
var supported_transports: Array[String] = []
var profile := Profile.new()
var discovery := Discovery.new()
var web_rooms := Signaling.new()
var room_id := ""
var room_invite := ""
var entry_invite := ""
var _hash_callback: Variant

var _local_profile: Dictionary = {}
var _scheme := ""
var _remaining_addresses := PackedStringArray()
var _previous_relay := true
var _epoch := 0
var _deadline := 0
var _mode: Mode
var _transport: Transport
var _pending: Dictionary = {}
var _loaded: Dictionary = {}
var _initial_applied: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(discovery)
	add_child(web_rooms)
	web_rooms.advertised.connect(discovery.remember_browser_room)
	web_rooms.withdrawn.connect(discovery.forget_browser_room)
	changed.connect(_update_advert)
	supported_transports = Transports.available_ids()
	set_process(false)
	multiplayer.connected_to_server.connect(_connected_to_host)
	multiplayer.connection_failed.connect(_connection_failed)
	multiplayer.server_disconnected.connect(_host_disconnected)
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)
	if OS.has_feature("web"):
		var location: Variant = Address.web_location()
		var js := Engine.get_singleton("JavaScriptBridge")
		_hash_callback = js.create_callback(_web_invitation_changed)
		js.get_interface("window").addEventListener("hashchange", _hash_callback)
		if str(location.hash).begins_with("#room="):
			entry_invite = str(location.hash).trim_prefix("#room=").left(Address.MAX_INVITE + 1024).uri_decode()
		if Address.web_flag("lan") or not entry_invite.is_empty():
			_show_lobby.call_deferred(Phase.IDLE, _epoch)


func _web_invitation_changed(_args: Array) -> void:
	var fragment := str(Address.web_location().hash)
	if phase != Phase.IDLE or not fragment.begins_with("#room="):
		return
	entry_invite = fragment.trim_prefix("#room=").left(Address.MAX_INVITE + 1024).uri_decode()
	_show_lobby.call_deferred(Phase.IDLE, _epoch)
	invitation_opened.emit()


func available() -> bool:
	return not supported_transports.is_empty()


func local_player_id() -> int:
	return 0 if phase == Phase.IDLE else multiplayer.get_unique_id()


func room_mode() -> Dictionary:
	return Modes.SPECS.get(mode_id, {})


func host_quick(id: String, backend: String) -> Error:
	if backend == "webrtc":
		return host_room(id, "", 0, "*", backend)
	for candidate in range(DEFAULT_PORT, DEFAULT_PORT + 16):
		var error := host_room(id, "", candidate, "*", backend)
		if error not in [ERR_ALREADY_IN_USE, ERR_CANT_CREATE, FAILED]:
			return error
	return ERR_ALREADY_IN_USE


func host_room(id: String, name_text := "", room_port := DEFAULT_PORT, bind_ip := "*", backend := "enet", tls: TLSOptions = null) -> Error:
	var transport := Transports.make(backend)
	if phase != Phase.IDLE or transport == null or not transport.can_host():
		return ERR_UNAVAILABLE
	if not Modes.SPECS.has(id) or (not transport is Rtc and not Transport.valid_port(room_port)):
		return ERR_INVALID_PARAMETER
	var max_players := int(Modes.SPECS[id].max_players)
	var min_players := int(Modes.SPECS[id].min_players)
	if min_players < 2 or min_players > max_players or max_players > 32:
		return ERR_INVALID_PARAMETER
	var new_room := Address.new_id()
	if transport is Rtc:
		_setup_rtc(transport, new_room)
	# Reserve one remote transport slot so a full room can reply to a join request.
	var error := transport.create_host(room_port, bind_ip, max_players, tls)
	if error != OK:
		transport.close()
		return error
	is_host = true
	_epoch = 0
	port = room_port
	bound_address = bind_ip
	mode_id = id
	transport_id = backend
	room_id = new_room
	_scheme = transport.room_scheme(backend, tls)
	room_invite = Address.rtc_invite(room_id, web_rooms.address) if transport is Rtc else Address.invite(room_id, _scheme, port, Address.local_ips(bind_ip))
	var host_profile := _room_profile(name_text)
	host_profile.slot = 0
	host_profile.ready = true
	players = {HOST_ID: host_profile}
	phase = Phase.LOBBY
	notice = ""
	_transport = transport
	if multiplayer is SceneMultiplayer:
		_previous_relay = multiplayer.server_relay
		# Guests exchange all mode traffic with the host. The room owns the roster.
		multiplayer.server_relay = false
	multiplayer.multiplayer_peer = transport.peer
	if transport is Rtc:
		discovery.stop()
	else:
		discovery.advertise(bind_ip, port)
	set_process(true)
	changed.emit()
	return OK


func join_room(address: String, name_text := "", room_port := DEFAULT_PORT, backend := "enet") -> Error:
	return _start_join(PackedStringArray([address]), name_text, room_port, backend, "")


func _setup_rtc(transport: Rtc, id: String) -> void:
	transport.configure(web_rooms, id)
	transport.problem.connect(_rtc_problem.bind(transport), CONNECT_DEFERRED)
	transport.negotiating.connect(_rtc_negotiating.bind(transport))


func _rtc_negotiating(source: Rtc) -> void:
	if phase == Phase.CONNECTING and _transport == source:
		notice = "房主已响应，正在建立 P2P 直连…"
		changed.emit()


func _rtc_problem(reason: String, source: Rtc) -> void:
	if source != _transport:
		return
	if phase == Phase.CONNECTING:
		leave_room(reason)
	else:
		notice = reason
		changed.emit()


func join_invite(value: String) -> Error:
	var info := Address.parse_invite(value)
	if info.is_empty():
		return ERR_INVALID_PARAMETER
	var backend := Transports.for_scheme(info.scheme)
	var transport := Transports.make(backend)
	if transport == null:
		return ERR_UNAVAILABLE
	if transport is Rtc:
		# Rebuild the canonical entry if the user pasted a full webpage URL.
		return _start_join(PackedStringArray([Address.rtc_invite(info.id, info.route)]), "", 0, backend, info.id)
	var addresses := PackedStringArray()
	var discovered: Dictionary = discovery.rooms.get(info.id, {})
	if not discovered.is_empty() and discovered.scheme == info.scheme and discovered.port == info.port:
		addresses.append(transport.guest_address(discovered.address, info.port, info.scheme))
	for ip in info.addresses:
		var address := transport.guest_address(ip, info.port, info.scheme)
		if address not in addresses:
			addresses.append(address)
	var error := _start_join(addresses, "", info.port, backend, info.id)
	if error == OK:
		room_invite = Address.invite(info.id, info.scheme, info.port, info.addresses)
	return error


func join_listed(id: String) -> Error:
	var room: Dictionary = discovery.rooms.get(id, {})
	if room.is_empty():
		return ERR_DOES_NOT_EXIST
	return join_invite(room.invite)


func _start_join(addresses: PackedStringArray, name_text: String, room_port: int, backend: String, expected_room: String) -> Error:
	var transport := Transports.make(backend)
	if phase != Phase.IDLE or transport == null or not transport.can_join():
		return ERR_UNAVAILABLE
	_remaining_addresses = addresses
	port = room_port
	transport_id = backend
	room_id = expected_room
	var error := _connect_next()
	if error != OK:
		transport_id = ""
		room_id = ""
		return error
	discovery.stop()
	_epoch = 0
	_local_profile = _room_profile(name_text)
	phase = Phase.CONNECTING
	notice = "正在连接房主…"
	set_process(true)
	changed.emit()
	return OK


func _connect_next() -> Error:
	var error := ERR_CANT_CONNECT
	while not _remaining_addresses.is_empty():
		var address := _remaining_addresses[0]
		_remaining_addresses.remove_at(0)
		var transport := Transports.make(transport_id)
		if transport is Rtc:
			_setup_rtc(transport, room_id)
		error = transport.create_guest(address, port)
		if error == OK:
			_transport = transport
			multiplayer.multiplayer_peer = transport.peer
			var wait_ms := CONNECT_MS if _remaining_addresses.is_empty() else 1800
			if transport is Rtc:
				wait_ms = Rtc.AUTO_MS
			_deadline = Time.get_ticks_msec() + wait_ms
			break
		transport.close()
	return error


func _update_advert() -> void:
	if is_host and (discovery.advertising or _transport is Rtc):
		var advert := {
			"tag": Discovery.TAG, "id": room_id, "protocol": PROTOCOL_VERSION,
			"scheme": _scheme, "port": port, "mode": mode_id, "version": room_mode().version, "invite": room_invite,
			"host": players[HOST_ID].name, "host_id": players[HOST_ID].account_id,
			"players": players.size(), "playing": phase != Phase.LOBBY,
			"loopback_only": bound_address.begins_with("127."),
		}
		if _transport is Rtc:
			_transport.accepting = phase == Phase.LOBBY and players.size() < int(room_mode().max_players)
			advert.route = web_rooms.address
			web_rooms.announce(advert)
		else:
			discovery.update_advert(advert)


func set_ready(ready: bool) -> void:
	if phase == Phase.LOBBY and not is_host:
		_request_ready.rpc_id(HOST_ID, ready)


func can_start() -> bool:
	if not is_host or phase != Phase.LOBBY or players.size() < int(room_mode().min_players):
		return false
	for player: Dictionary in players.values():
		if not player.ready:
			return false
	return true


func start_match() -> void:
	if not can_start():
		return
	var epoch := _epoch + 1
	for player_id: int in players:
		if player_id != HOST_ID:
			_prepare_match.rpc_id(player_id, epoch)
	_begin_loading(epoch)


func return_to_lobby(reason := "") -> void:
	if not is_host or phase not in [Phase.LOADING, Phase.PLAYING]:
		return
	for player_id: int in players:
		players[player_id].ready = player_id == HOST_ID
		if player_id != HOST_ID:
			_match_ended.rpc_id(player_id, _epoch, reason)
	_enter_lobby(reason)
	_send_roster()


func leave_room(reason := "") -> void:
	var was_in_mode := phase in [Phase.LOADING, Phase.PLAYING]
	var was_host := is_host
	if was_host and _transport is Rtc:
		web_rooms.announce({})
	web_rooms.target_room = ""
	phase = Phase.IDLE
	is_host = false
	mode_id = ""
	transport_id = ""
	room_id = ""
	room_invite = ""
	_scheme = ""
	_remaining_addresses.clear()
	discovery.stop()
	bound_address = "*"
	players.clear()
	_local_profile.clear()
	_pending.clear()
	_clear_match()
	set_process(false)
	_close_transport()
	if was_host and multiplayer is SceneMultiplayer:
		multiplayer.server_relay = _previous_relay
	notice = reason
	changed.emit()
	if was_in_mode:
		_show_lobby.call_deferred(Phase.IDLE, _epoch)


func _close_transport() -> void:
	if _transport != null:
		_transport.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
		_transport = null


func submit_command(adapter: Mode, payload: PackedByteArray, latest_only: bool) -> void:
	if not _mode_is_active(adapter) or not _valid_command(payload):
		return
	if is_host:
		_handle_command(HOST_ID, _epoch, payload)
	elif latest_only and _transport.supports_latest_only():
		_latest_command.rpc_id(HOST_ID, _epoch, payload)
	else:
		_reliable_command.rpc_id(HOST_ID, _epoch, payload)


func publish_state(adapter: Mode, payload: PackedByteArray, latest_only: bool, target_player: int) -> void:
	var limit := MAX_LATEST_BYTES if latest_only else MAX_RELIABLE_BYTES
	if not is_host or not _mode_is_active(adapter) or payload.size() > limit:
		return
	var send_latest := latest_only and _transport.supports_latest_only()
	for player_id: int in players:
		if player_id == HOST_ID or (target_player != 0 and target_player != player_id):
			continue
		if send_latest:
			_latest_state.rpc_id(player_id, _epoch, payload)
		else:
			_reliable_state.rpc_id(player_id, _epoch, payload)


func _process(_delta: float) -> void:
	if _transport != null:
		_transport.tick()
	var now := Time.get_ticks_msec()
	if _deadline > 0 and now >= _deadline:
		if is_host:
			return_to_lobby("等待玩家加载超时。")
		elif phase == Phase.CONNECTING:
			if _transport is Rtc:
				_retry_or_leave(_transport.timeout_reason())
			else:
				_retry_or_leave("连接超时。请确认房间仍在开放，并连接同一局域网。")
		else:
			leave_room("等待联机响应超时。")
	for player_id: int in _pending.keys():
		if now >= int(_pending[player_id]):
			_pending.erase(player_id)
			multiplayer.multiplayer_peer.disconnect_peer(player_id)


func _room_profile(name_text: String) -> Dictionary:
	var identity := profile.current()
	if not name_text.strip_edges().is_empty():
		identity.name = Profile.nickname(name_text)
	return identity


func _mode_is_active(adapter: Mode) -> bool:
	return phase == Phase.PLAYING and is_instance_valid(_mode) and _mode == adapter


func _valid_command(payload: PackedByteArray) -> bool:
	return not payload.is_empty() and payload.size() <= MAX_COMMAND_BYTES


func _connected_to_host() -> void:
	if phase == Phase.CONNECTING:
		var details := {
			"modes": Modes.versions(),
			"room": room_id,
			"account_id": _local_profile.account_id,
			"avatar_id": _local_profile.avatar_id,
		}
		_deadline = Time.get_ticks_msec() + (Rtc.ROSTER_MS if _transport is Rtc else CONNECT_MS)
		_request_seat.rpc_id(HOST_ID, PROTOCOL_VERSION, details, _local_profile.name)


func _connection_failed() -> void:
	if phase == Phase.CONNECTING:
		_retry_or_leave("无法连接房主。请刷新房间列表或向房主索取新邀请。")


func _retry_or_leave(reason: String) -> void:
	if not _remaining_addresses.is_empty():
		_close_transport()
		if _connect_next() == OK:
			return
	leave_room(reason)


func _host_disconnected() -> void:
	if phase == Phase.CONNECTING:
		_connection_failed()
	elif phase != Phase.IDLE and not is_host:
		leave_room("房主已离开或连接中断。")


func _peer_connected(player_id: int) -> void:
	if not is_host:
		return
	if _pending.size() + players.size() > int(room_mode().max_players):
		multiplayer.multiplayer_peer.disconnect_peer(player_id)
		return
	_pending[player_id] = Time.get_ticks_msec() + (Rtc.ROSTER_MS if _transport is Rtc else CONNECT_MS)


func _peer_disconnected(player_id: int) -> void:
	_pending.erase(player_id)
	if not is_host or not players.erase(player_id):
		return
	# Multiple sockets may close in one poll. Update survivors after all removals.
	_finish_departure.call_deferred(player_id, room_id)


func _finish_departure(player_id: int, departed_room: String) -> void:
	if not is_host or room_id != departed_room:
		return
	match phase:
		Phase.LOADING:
			return_to_lobby("有玩家在加载时离开。")
		Phase.PLAYING:
			if is_instance_valid(_mode):
				_mode.player_left(player_id)
			_send_roster()
		Phase.LOBBY:
			_send_roster()


func _send_roster() -> void:
	for player_id: int in players:
		if player_id != HOST_ID:
			_receive_roster.rpc_id(player_id, mode_id, int(room_mode().version), players)
	changed.emit()


@rpc("any_peer", "call_remote", "reliable")
func _request_seat(protocol: int, details: Dictionary, name_text: String) -> void:
	var player_id := multiplayer.get_remote_sender_id()
	if not is_host or not _pending.has(player_id):
		return
	if details.get("room", "") not in ["", room_id]:
		_join_rejected.rpc_id(player_id, ROOM_REPLACED)
		return
	if phase != Phase.LOBBY:
		_join_rejected.rpc_id(player_id, "对局已开始，请等候下一局。")
		return
	if players.size() >= int(room_mode().max_players):
		_join_rejected.rpc_id(player_id, "房间已满。")
		return
	var versions: Variant = details.get("modes")
	if protocol != PROTOCOL_VERSION or not versions is Dictionary or versions.get(mode_id) != room_mode().version:
		_join_rejected.rpc_id(player_id, "联机协议或模式版本不一致。请使用同一版游戏。")
		return
	var identity := Profile.validated(details.get("account_id"), name_text, details.get("avatar_id"))
	if identity.is_empty():
		_join_rejected.rpc_id(player_id, "玩家资料无效。请检查玩家 ID 和头像。")
		return
	var used_slots: Array[int] = []
	var account_key: String = identity.account_id.to_lower()
	for player: Dictionary in players.values():
		if player.account_id.to_lower() == account_key:
			_join_rejected.rpc_id(player_id, "此玩家 ID 已在房间中使用。请更换 ID 后重试。")
			return
		used_slots.append(int(player.slot))
	var slot := 0
	while slot in used_slots:
		slot += 1
	_pending.erase(player_id)
	identity.slot = slot
	identity.ready = false
	players[player_id] = identity
	_send_roster()


@rpc("authority", "call_remote", "reliable")
func _join_rejected(reason: String) -> void:
	if phase == Phase.CONNECTING:
		if reason == ROOM_REPLACED:
			_retry_or_leave(reason)
		else:
			leave_room(reason)


@rpc("authority", "call_remote", "reliable")
func _receive_roster(id: String, version: int, roster: Dictionary) -> void:
	if phase == Phase.IDLE or is_host:
		return
	if not _valid_roster(id, version, roster):
		leave_room("房间模式或玩家资料不兼容。")
		return
	if phase == Phase.CONNECTING:
		mode_id = id
		_remaining_addresses.clear()
		phase = Phase.LOBBY
		_deadline = 0
		notice = ""
	players = roster
	changed.emit()


func _valid_roster(id: String, version: int, roster: Dictionary) -> bool:
	var spec: Dictionary = Modes.SPECS.get(id, {})
	if spec.is_empty() or int(spec.version) != version or (not mode_id.is_empty() and mode_id != id):
		return false
	if not roster.has(HOST_ID) or not roster.has(local_player_id()) or roster.size() > int(spec.max_players):
		return false
	var slots := {}
	var accounts := {}
	for player_id: Variant in roster:
		var player: Variant = roster[player_id]
		if not player_id is int or player_id <= 0 or not player is Dictionary:
			return false
		var slot: Variant = player.get("slot")
		if not slot is int or slot < 0 or slot >= int(spec.max_players) or slots.has(slot) or not player.get("ready") is bool:
			return false
		var identity := Profile.validated(player.get("account_id"), player.get("name"), player.get("avatar_id"))
		if identity.is_empty() or identity.account_id != player.account_id or identity.name != player.name:
			return false
		var account_key: String = identity.account_id.to_lower()
		if accounts.has(account_key):
			return false
		slots[slot] = true
		accounts[account_key] = true
	return roster[HOST_ID].slot == 0


@rpc("any_peer", "call_remote", "reliable")
func _request_ready(ready: bool) -> void:
	var player_id := multiplayer.get_remote_sender_id()
	if is_host and phase == Phase.LOBBY and players.has(player_id):
		players[player_id].ready = ready
		_send_roster()


@rpc("authority", "call_remote", "reliable")
func _prepare_match(epoch: int) -> void:
	if phase == Phase.LOBBY and epoch > _epoch:
		_begin_loading(epoch)


func _refresh_load_deadline() -> void:
	var wait_ms := Rtc.AUTO_MS if _transport is Rtc else LOAD_MS
	# Let the host cancel a stalled match before a guest gives up on the room.
	_deadline = Time.get_ticks_msec() + wait_ms + (0 if is_host else CONNECT_MS)


func _begin_loading(epoch: int) -> void:
	_epoch = epoch
	phase = Phase.LOADING
	notice = "正在加载对局…"
	_refresh_load_deadline()
	changed.emit()
	_load_mode.call_deferred(epoch)


func _load_mode(epoch: int) -> void:
	if phase != Phase.LOADING or epoch != _epoch:
		return
	var error := get_tree().change_scene_to_file(str(room_mode().scene))
	if error != OK:
		_load_failed()
		return
	await get_tree().scene_changed
	if phase != Phase.LOADING or epoch != _epoch:
		return
	_mode = get_tree().current_scene.get_node_or_null("LanMode") as Mode
	if _mode == null:
		_load_failed()
		return
	_mode.configure(self, players.duplicate(true), local_player_id(), is_host)
	_refresh_load_deadline()
	if is_host:
		_loaded[HOST_ID] = true
		_send_initial_state()
	else:
		_mode_loaded.rpc_id(HOST_ID, epoch)


func _load_failed() -> void:
	if is_host:
		return_to_lobby("无法加载联机模式。")
	else:
		leave_room("无法加载联机模式。")


@rpc("any_peer", "call_remote", "reliable")
func _mode_loaded(epoch: int) -> void:
	var player_id := multiplayer.get_remote_sender_id()
	if is_host and phase == Phase.LOADING and epoch == _epoch and players.has(player_id) and not _loaded.has(player_id):
		_loaded[player_id] = true
		_refresh_load_deadline()
		_send_initial_state()


func _send_initial_state() -> void:
	if _loaded.size() != players.size():
		return
	_initial_applied[HOST_ID] = true
	for player_id: int in players:
		if player_id == HOST_ID:
			continue
		var payload := _mode.initial_state(player_id)
		if payload.size() > MAX_RELIABLE_BYTES:
			return_to_lobby("模式初始状态超过联机消息上限。")
			return
		_receive_initial.rpc_id(player_id, _epoch, payload)


@rpc("authority", "call_remote", "reliable")
func _receive_initial(epoch: int, payload: PackedByteArray) -> void:
	if phase != Phase.LOADING or epoch != _epoch or not is_instance_valid(_mode):
		return
	if payload.size() > MAX_RELIABLE_BYTES or not _mode.apply_state(payload):
		leave_room("无法读取模式初始状态。")
		return
	_refresh_load_deadline()
	_initial_ack.rpc_id(HOST_ID, epoch)


@rpc("any_peer", "call_remote", "reliable")
func _initial_ack(epoch: int) -> void:
	var player_id := multiplayer.get_remote_sender_id()
	if not is_host or phase != Phase.LOADING or epoch != _epoch or not _initial_applied.has(HOST_ID) or not players.has(player_id):
		return
	_initial_applied[player_id] = true
	if _initial_applied.size() == players.size():
		for remote_id: int in players:
			if remote_id != HOST_ID:
				_begin_match.rpc_id(remote_id, epoch)
		_begin_match(epoch)


@rpc("authority", "call_remote", "reliable")
func _begin_match(epoch: int) -> void:
	if phase == Phase.LOADING and epoch == _epoch and is_instance_valid(_mode):
		phase = Phase.PLAYING
		_deadline = 0
		notice = ""
		_mode.begin()
		changed.emit()


@rpc("authority", "call_remote", "reliable")
func _match_ended(epoch: int, reason: String) -> void:
	if phase in [Phase.LOADING, Phase.PLAYING] and epoch == _epoch:
		_enter_lobby(reason)


func _enter_lobby(reason: String) -> void:
	_clear_match()
	phase = Phase.LOBBY
	notice = reason
	changed.emit()
	_show_lobby.call_deferred(Phase.LOBBY, _epoch)


func _clear_match() -> void:
	_mode = null
	_deadline = 0
	_loaded.clear()
	_initial_applied.clear()


func _show_lobby(expected: Phase, epoch: int) -> void:
	if phase == expected and epoch == _epoch:
		var scene := get_tree().current_scene
		if scene == null or scene.scene_file_path != LOBBY_SCENE:
			get_tree().change_scene_to_file(LOBBY_SCENE)


@rpc("any_peer", "call_remote", "reliable")
func _reliable_command(epoch: int, payload: PackedByteArray) -> void:
	_handle_command(multiplayer.get_remote_sender_id(), epoch, payload)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _latest_command(epoch: int, payload: PackedByteArray) -> void:
	_handle_command(multiplayer.get_remote_sender_id(), epoch, payload)


func _handle_command(player_id: int, epoch: int, payload: PackedByteArray) -> void:
	if is_host and epoch == _epoch and players.has(player_id) and _mode_is_active(_mode) and _valid_command(payload):
		_mode.receive_command(player_id, payload)


@rpc("authority", "call_remote", "reliable")
func _reliable_state(epoch: int, payload: PackedByteArray) -> void:
	_handle_state(epoch, payload, MAX_RELIABLE_BYTES)


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _latest_state(epoch: int, payload: PackedByteArray) -> void:
	_handle_state(epoch, payload, MAX_LATEST_BYTES)


func _handle_state(epoch: int, payload: PackedByteArray, limit: int) -> void:
	if not is_host and epoch == _epoch and payload.size() <= limit and _mode_is_active(_mode):
		_mode.apply_state(payload)
