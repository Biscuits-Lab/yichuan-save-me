extends "res://scripts/lan/transport.gd"

signal invite_ready(value: String)
signal reply_ready
signal problem(reason: String)

const Address = preload("res://scripts/lan/room_address.gd")
const Signaling = preload("res://scripts/lan/rtc_signaling.gd")
const CHANNELS := [MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED]
const MANUAL_MS := 300000
const AUTO_MS := 25000

var bus: Signaling
var room := ""
var accepting := true
var answer := ""
var _net: WebRTCMultiplayerPeer
var _host := false
var _links := {}
var _limit := 4
var _seat := 0
var _host_route := ""
var _next_knock := 0


func can_join() -> bool:
	if not OS.has_feature("web") or not ClassDB.can_instantiate(&"WebRTCMultiplayerPeer"):
		return false
	return Engine.get_singleton("JavaScriptBridge").get_interface("RTCPeerConnection") != null


func can_host() -> bool:
	return can_join()


func supports_latest_only() -> bool:
	return true


func room_scheme(_backend: String, _tls: TLSOptions) -> String:
	return "rtc"


func configure(signaling: Signaling, room_id: String) -> void:
	bus = signaling
	room = room_id
	bus.open()
	bus.received.connect(_receive_signal)


func create_host(_port: int, _bind_ip: String, limit: int, _tls: TLSOptions) -> Error:
	if bus == null or not can_host():
		return ERR_UNAVAILABLE
	_host = true
	_limit = limit
	_net = WebRTCMultiplayerPeer.new()
	peer = _net
	return _net.create_server(CHANNELS)


func create_guest(invite: String, _port: int) -> Error:
	var info := Address.parse_invite(invite)
	if bus == null or info.get("scheme") != "rtc":
		return ERR_INVALID_PARAMETER
	_net = WebRTCMultiplayerPeer.new()
	peer = _net
	_seat = info.seat if info.seat else _net.generate_unique_id()
	_host_route = info.route
	var error := _net.create_client(_seat, CHANNELS)
	if error != OK:
		return error
	error = _add_link(1, _host_route, info.seat != 0)
	if error != OK:
		return error
	if info.seat:
		return _apply(1, "offer", info.offer)
	_knock()
	return OK


func _add_link(id: int, route: String, manual: bool) -> Error:
	var conn := WebRTCPeerConnection.new()
	# Host candidates on the LAN are sufficient. The room can open completely offline.
	var error := conn.initialize({"iceServers":[]})
	if error != OK:
		return error
	conn.session_description_created.connect(_created.bind(id))
	conn.ice_candidate_created.connect(_candidate.bind(id))
	error = _net.add_peer(conn, id)
	if error != OK:
		conn.close()
		return error
	_links[id] = {
		"conn":conn, "route":route, "manual":manual, "description":"", "ice":[],
		"complete":"", "applied":false, "expires":Time.get_ticks_msec() + (MANUAL_MS if manual else AUTO_MS),
	}
	return OK


func _offer(id: int, route: String, manual: bool) -> Error:
	if not _host or not accepting or _links.size() >= _limit * 3 or _links.has(id):
		return ERR_BUSY
	var error := _add_link(id, route, manual)
	if error == OK:
		error = _links[id].conn.create_offer()
		if error != OK:
			_remove(id)
	return error


func make_invite() -> Error:
	if not _host or not accepting:
		return ERR_UNAVAILABLE
	if bus.directory_online:
		invite_ready.emit(Address.rtc_invite(room, bus.address))
		return OK
	return _offer(_net.generate_unique_id(), "", true)


func accept_reply(value: String) -> Error:
	var text := value.strip_edges()
	if not _host or text.length() > Address.MAX_INVITE or not text.begins_with(Address.REPLY):
		return ERR_INVALID_PARAMETER
	var parts := text.trim_prefix(Address.REPLY).split("/")
	if parts.size() != 3 or parts[0] != room or not Address.valid_peer(parts[1]):
		return ERR_INVALID_PARAMETER
	var id := parts[1].to_int()
	if not _links.has(id) or not _links[id].manual:
		return ERR_DOES_NOT_EXIST
	return _apply(id, "answer", Address.decode_sdp(parts[2]))


func _knock() -> void:
	_next_knock = Time.get_ticks_msec() + 1600
	bus.send(_host_route, {"kind":"join", "room":room, "seat":_seat})


func _receive_signal(sender: String, data: Dictionary) -> void:
	if data.get("room") != room or not (data.get("seat") is int or data.get("seat") is float):
		return
	var id := int(data.seat)
	if data.seat != id or id < 2 or id > 2147483647:
		return
	var kind: Variant = data.get("kind")
	if _host:
		if kind == "join":
			if not accepting:
				bus.send(sender, {"room":room, "seat":id, "kind":"busy"})
			elif not _links.has(id):
				if _offer(id, sender, false) != OK:
					bus.send(sender, {"room":room, "seat":id, "kind":"busy"})
			elif _links[id].route == sender and not _links[id].complete.is_empty():
				_send_description(id)
		elif kind == "answer" and _links.has(id) and (_links[id].route == sender or _links[id].manual):
			if data.get("sdp") is String:
				_apply(id, "answer", data.sdp)
	elif sender == _host_route and id == _seat:
		if kind == "offer" and data.get("sdp") is String:
			_apply(1, "offer", data.sdp)
		elif kind == "busy":
			problem.emit("房间已满或对局已经开始。")


func _apply(id: int, kind: String, description: String) -> Error:
	if not _links.has(id) or description.length() > Address.MAX_INVITE or not description.begins_with("v=0") or not "m=application " in description or not "a=candidate:" in description:
		return ERR_INVALID_PARAMETER
	var link: Dictionary = _links[id]
	if link.applied:
		return ERR_ALREADY_IN_USE
	var error: Error = link.conn.set_remote_description(kind, description)
	if error == OK:
		link.applied = true
	return error


func _created(kind: String, description: String, id: int) -> void:
	if not _links.has(id):
		return
	var link: Dictionary = _links[id]
	if link.conn.set_local_description(kind, description) == OK:
		link.description = description


func _candidate(_mid: String, index: int, candidate: String, id: int) -> void:
	if _links.has(id) and index == 0 and candidate.begins_with("candidate:") and candidate not in _links[id].ice:
		_links[id].ice.append(candidate)


func _send_description(id: int) -> void:
	var link: Dictionary = _links[id]
	if _host and link.manual:
		var value := "%s/%d/%s" % [Address.rtc_invite(room, bus.address), id, Address.encode_sdp(link.complete)]
		invite_ready.emit(value)
		return
	bus.send(link.route, {"room":room, "kind":"offer" if _host else "answer", "seat":id if _host else _seat, "sdp":link.complete})
	if not _host and link.manual:
		answer = "%s%s/%d/%s" % [Address.REPLY, room, _seat, Address.encode_sdp(link.complete)]
		reply_ready.emit()


func tick() -> void:
	var now := Time.get_ticks_msec()
	if not _host and _links.has(1) and not _links[1].manual and not _links[1].applied and now >= _next_knock:
		_knock()
	for id: int in _links.keys():
		var link: Dictionary = _links[id]
		var conn: WebRTCPeerConnection = link.conn
		if conn.get_connection_state() == WebRTCPeerConnection.STATE_CONNECTED:
			link.expires = 0
		elif (link.expires > 0 and now >= int(link.expires)) or conn.get_connection_state() in [WebRTCPeerConnection.STATE_CLOSED, WebRTCPeerConnection.STATE_FAILED]:
			_remove(id)
			if not _host:
				problem.emit("未能与房主直连，请确认双方在同一局域网并获取新邀请。")
			continue
		if link.description.is_empty() or not link.complete.is_empty() or conn.get_gathering_state() != WebRTCPeerConnection.GATHERING_STATE_COMPLETE:
			continue
		# A Godot multiplayer connection negotiates one data media section. Include its ICE
		# candidates in the SDP so a copied invitation works without trickle signaling.
		var full: String = link.description.replace("a=end-of-candidates\r\n", "").strip_edges() + "\r\n"
		for candidate: String in link.ice:
			var line := "a=" + candidate + "\r\n"
			if not line in full:
				full += line
		if not "a=candidate:" in full:
			_remove(id)
			problem.emit("浏览器未提供可用的局域网连接地址，请检查网络后重新邀请。")
			continue
		link.complete = full + "a=end-of-candidates\r\n"
		_send_description(id)


func _remove(id: int) -> void:
	var link: Dictionary = _links[id]
	_links.erase(id)
	if _net.has_peer(id):
		_net.remove_peer(id)
	link.conn.close()


func close() -> void:
	if bus != null and bus.received.is_connected(_receive_signal):
		bus.received.disconnect(_receive_signal)
	for id: int in _links.keys():
		_remove(id)
	super.close()
