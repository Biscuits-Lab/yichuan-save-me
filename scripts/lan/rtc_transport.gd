extends "res://scripts/lan/transport.gd"

signal problem(reason: String)
signal negotiating

const Address = preload("res://scripts/lan/room_address.gd")
const Signaling = preload("res://scripts/lan/rtc_signaling.gd")
const CHANNELS := [MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED, MultiplayerPeer.TRANSFER_MODE_UNRELIABLE_ORDERED]
const AUTO_MS := 60000
const ROSTER_MS := 25000

var bus: Signaling
var room := ""
var accepting := true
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
	return can_join() and Address.has_web_directory()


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
	if bus == null or not can_host() or not bus.local_host_available:
		return ERR_UNAVAILABLE
	_host = true
	_limit = limit
	_net = WebRTCMultiplayerPeer.new()
	peer = _net
	return _net.create_server(CHANNELS)


func create_guest(invite: String, _port: int) -> Error:
	var info := Address.parse_invite(invite)
	if bus == null or not Address.has_web_directory() or info.get("scheme") != "rtc":
		return ERR_INVALID_PARAMETER
	_net = WebRTCMultiplayerPeer.new()
	peer = _net
	_seat = _net.generate_unique_id()
	_host_route = info.route
	var error := _net.create_client(_seat, CHANNELS)
	if error != OK:
		return error
	error = _add_link(1, _host_route)
	if error != OK:
		return error
	bus.target_room = room
	_knock()
	return OK


func _add_link(id: int, route: String) -> Error:
	var conn := WebRTCPeerConnection.new()
	# A local Binding server also works when the browser suppresses host candidates.
	var servers := [] if bus.stun_url.is_empty() else [{"urls":[bus.stun_url]}]
	var error := conn.initialize({"iceServers":servers})
	if error != OK:
		return error
	conn.session_description_created.connect(_created.bind(id))
	conn.ice_candidate_created.connect(_candidate.bind(id))
	error = _net.add_peer(conn, id)
	if error != OK:
		conn.close()
		return error
	_links[id] = {
		"conn":conn, "route":route, "description":"", "ice":[],
		"complete":"", "applied":false, "remote_ice":{}, "expires":Time.get_ticks_msec() + AUTO_MS,
	}
	return OK


func _offer(id: int, route: String) -> Error:
	if not _host or not accepting or _links.size() >= _limit * 3 or _links.has(id):
		return ERR_BUSY
	var error := _add_link(id, route)
	if error == OK:
		error = _links[id].conn.create_offer()
		if error != OK:
			_remove(id)
	return error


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
			if _links.has(id) and _links[id].route == sender:
				if not _links[id].applied and not _links[id].complete.is_empty():
					_send_description(id)
			elif not accepting or _offer(id, sender) != OK:
				bus.send(sender, {"room":room, "seat":id, "kind":"busy"})
		elif kind == "answer" and _links.has(id) and _links[id].route == sender:
			if data.get("sdp") is String:
				_apply(id, "answer", data.sdp)
	elif sender == _host_route and id == _seat:
		if kind == "offer" and data.get("sdp") is String:
			_apply(1, "offer", data.sdp)
		elif kind == "busy":
			problem.emit("房间已满或对局已经开始。")
		elif kind == "gone":
			problem.emit("这个房间已关闭，请从附近的房间选择或使用新的邀请。")


func _apply(id: int, kind: String, description: String) -> Error:
	if not _links.has(id) or description.length() > 24576 or not description.begins_with("v=0") or not "m=application " in description or not "a=candidate:" in description:
		return ERR_INVALID_PARAMETER
	var link: Dictionary = _links[id]
	var mid := ""
	var candidates := PackedStringArray()
	for line in description.split("\n", false):
		if line.begins_with("a=mid:"):
			mid = line.strip_edges().trim_prefix("a=mid:")
		elif line.begins_with("a=candidate:"):
			candidates.append(line.strip_edges().trim_prefix("a="))
	if link.applied:
		# Repeated descriptions can contain candidates from slower interfaces.
		for candidate in candidates:
			if not link.remote_ice.has(candidate) and link.remote_ice.size() < 64:
				link.conn.add_ice_candidate(mid, 0, candidate)
				link.remote_ice[candidate] = true
		return OK
	var error: Error = link.conn.set_remote_description(kind, description)
	if error == OK:
		link.applied = true
		for candidate in candidates:
			link.remote_ice[candidate] = true
		if not _host:
			negotiating.emit()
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
		_links[id].complete = ""


func _send_description(id: int) -> void:
	var link: Dictionary = _links[id]
	bus.send(link.route, {"room":room, "kind":"offer" if _host else "answer", "seat":id if _host else _seat, "sdp":link.complete})


func tick() -> void:
	var now := Time.get_ticks_msec()
	if not _host and _links.has(1) and _links[1].expires > 0 and now >= _next_knock:
		if not _links[1].applied:
			_knock()
		elif not _links[1].complete.is_empty():
			_send_description(1)
			_next_knock = now + 1600
	for id: int in _links.keys():
		var link: Dictionary = _links[id]
		var conn: WebRTCPeerConnection = link.conn
		if conn.get_connection_state() == WebRTCPeerConnection.STATE_CONNECTED:
			link.expires = 0
		elif (link.expires > 0 and now >= int(link.expires)) or conn.get_connection_state() in [WebRTCPeerConnection.STATE_CLOSED, WebRTCPeerConnection.STATE_FAILED]:
			if not _host:
				problem.emit(timeout_reason() if link.expires > 0 else "与房主的 P2P 连接已断开。")
			_remove(id)
			continue
		if link.description.is_empty() or not link.complete.is_empty() or link.expires == 0:
			continue
		var gathered := conn.get_gathering_state() == WebRTCPeerConnection.GATHERING_STATE_COMPLETE
		if not gathered and link.ice.is_empty():
			continue
		# Deliver all host candidates with the negotiated data channel through the LAN directory.
		var full: String = link.description.replace("a=end-of-candidates\r\n", "").strip_edges() + "\r\n"
		for candidate: String in link.ice:
			var line := "a=" + candidate + "\r\n"
			if not line in full:
				full += line
		if not "a=candidate:" in full:
			_remove(id)
			problem.emit("浏览器未提供可用的局域网连接地址，请检查网络后重新邀请。")
			continue
		link.complete = full + ("a=end-of-candidates\r\n" if gathered else "")
		_send_description(id)


func timeout_reason() -> String:
	if not bus.directory_online:
		return "大厅连接中断，请检查房主电脑是否在线。"
	if _links.has(1) and not _links[1].applied:
		return "已连接大厅，房主未响应。请确认房间仍在开放。"
	if _links.has(1) and _links[1].expires == 0:
		return "已直连房主，等待房间确认超时。"
	return "已收到房主响应，P2P 直连超时。请检查双方的局域网 UDP 通信。"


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
