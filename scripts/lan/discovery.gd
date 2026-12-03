extends Node

signal rooms_changed

const Address = preload("res://scripts/lan/room_address.gd")
const Modes = preload("res://scripts/lan/modes.gd")
const Profile = preload("res://scripts/lan/profile.gd")
const QUERY := "yichuan/rooms/1?"
const TAG := "yichuan/rooms/1"
const WEB_SERVICE := "yichuan/web/1"
const FIRST_PORT := 24760
const PORT_COUNT := 8
const POLL_MS := 1000
const EXPIRE_MS := 4000
const WEB_EXPIRE_MS := 25000
const MAX_ROOMS := 64

var rooms: Dictionary = {}
var browsing := false
var listing_available := false
var advertising := false
var web_origin := ""
var _web_until := 0
var _socket: PacketPeerUDP
var _advert: Dictionary = {}
var _seen: Dictionary = {}
var _next_poll := 0
var _http: HTTPRequest
var _directory_url := ""
var _request_pending := false


func _ready() -> void:
	set_process(false)


func stop() -> void:
	if _socket != null:
		_socket.close()
		_socket = null
	if _http != null:
		_http.cancel_request()
		_http.queue_free()
		_http = null
	browsing = false
	listing_available = false
	advertising = false
	web_origin = ""
	_web_until = 0
	_request_pending = false
	_advert = {}
	_seen.clear()
	rooms.clear()
	set_process(false)


func browse() -> void:
	if browsing:
		return
	stop()
	browsing = true
	if OS.has_feature("web"):
		if "webrtc" in get_parent().supported_transports:
			get_parent().web_rooms.open()
			set_process(true)
		var location: Variant = Address.web_location()
		if not Address.has_web_directory():
			return
		_directory_url = str(location.origin) + "/lan-rooms.json"
		_http = HTTPRequest.new()
		_http.timeout = 12.0
		_http.body_size_limit = 65536
		add_child(_http)
		_http.request_completed.connect(_directory_received)
	else:
		_socket = PacketPeerUDP.new()
		_socket.set_broadcast_enabled(true)
		if _socket.bind(0, "0.0.0.0") != OK:
			return
	listing_available = true
	_next_poll = 0
	set_process(true)


func advertise(bind_ip: String, game_port: int) -> void:
	stop()
	if OS.has_feature("web") or (":" in bind_ip and bind_ip != "*"):
		return
	_socket = PacketPeerUDP.new()
	_socket.set_broadcast_enabled(true)
	var bind_v4 := "0.0.0.0" if bind_ip == "*" else bind_ip
	for offset in PORT_COUNT:
		var port := FIRST_PORT + (game_port + offset) % PORT_COUNT
		if _socket.bind(port, bind_v4) == OK:
			advertising = true
			set_process(true)
			return


func update_advert(data: Dictionary) -> void:
	_advert = data


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if not web_origin.is_empty() and now >= _web_until:
		web_origin = ""
	if browsing and now >= _next_poll:
		_next_poll = now + POLL_MS
		if _http != null:
			if not _request_pending:
				_request_pending = _http.request(_directory_url) == OK
		elif _socket != null:
			var packet := QUERY.to_ascii_buffer()
			for destination in ["255.255.255.255", "127.0.0.1"]:
				for offset in PORT_COUNT:
					_socket.set_dest_address(destination, FIRST_PORT + offset)
					_socket.put_packet(packet)
	if _socket != null:
		for i in mini(_socket.get_available_packet_count(), 64):
			var packet := _socket.get_packet()
			if advertising:
				if packet.size() == QUERY.length() and packet.get_string_from_ascii() == QUERY and not _advert.is_empty():
					_socket.set_dest_address(_socket.get_packet_ip(), _socket.get_packet_port())
					_socket.put_packet(JSON.stringify(_advert).to_utf8_buffer())
				elif packet.size() <= 80:
					_remember_service(packet.get_string_from_ascii(), _socket.get_packet_ip(), now)
			elif packet.size() <= 1024 and _socket.get_packet_port() >= FIRST_PORT and _socket.get_packet_port() < FIRST_PORT + PORT_COUNT:
				var json := JSON.new()
				if json.parse(packet.get_string_from_utf8()) == OK:
					_remember(json.data, _socket.get_packet_ip(), now)
	if browsing:
		for id: String in _seen.keys():
			var lifetime := WEB_EXPIRE_MS if rooms[id].scheme == "rtc" else EXPIRE_MS
			if now - int(_seen[id]) >= lifetime:
				_seen.erase(id)
				rooms.erase(id)
				rooms_changed.emit()


func _remember_service(message: String, source: String, now: int) -> void:
	var parts := message.split("|")
	if parts.size() != 3 or parts[0] != WEB_SERVICE or not parts[1].is_valid_int() or not Address.Transport.valid_port(parts[1].to_int()):
		return
	var ip := parts[2] if Address.is_loopback(source) else source
	if not ip.is_valid_ip_address() or Address.is_loopback(ip) or ip == "0.0.0.0":
		return
	web_origin = Address.endpoint(ip, parts[1].to_int(), "http")
	_web_until = now + 6500


func _directory_received(result: int, status: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_request_pending = false
	if not browsing or result != HTTPRequest.RESULT_SUCCESS or status != 200:
		return
	var json := JSON.new()
	if json.parse(body.get_string_from_utf8()) != OK or not json.data is Array:
		return
	for entry: Variant in json.data.slice(0, MAX_ROOMS):
		if entry is Dictionary and entry.get("address") is String:
			_remember(entry, entry.address, Time.get_ticks_msec())


func remember_browser_room(data: Dictionary) -> void:
	if browsing and data.get("scheme") == "rtc" and Address.valid_id(data.get("route")):
		_remember(data, "", Time.get_ticks_msec())


func forget_browser_room(id: String, route: String) -> void:
	if rooms.has(id) and rooms[id].get("route") == route:
		_seen.erase(id)
		rooms.erase(id)
		rooms_changed.emit()


func _remember(data: Variant, ip: String, now: int) -> void:
	if not data is Dictionary or data.get("tag") != TAG or not Address.valid_id(data.get("id")):
		return
	var rtc: bool = data.get("scheme") == "rtc" and ip.is_empty() and Address.valid_id(data.get("route"))
	if (not rtc and not ip.is_valid_ip_address()) or not Modes.SPECS.has(data.get("mode")) or not data.get("scheme") is String:
		return
	var session := get_parent()
	if session.Transports.for_scheme(data.scheme) not in session.supported_transports:
		return
	var spec: Dictionary = Modes.SPECS[data.mode]
	if data.get("version") != spec.version or data.get("protocol") != session.PROTOCOL_VERSION:
		return
	if not (data.get("port") is float or data.get("port") is int) or data.port != int(data.port) or (not rtc and not Address.Transport.valid_port(int(data.port))):
		return
	if not (data.get("players") is float or data.get("players") is int) or data.players < 1 or data.players > spec.max_players or data.players != int(data.players):
		return
	if not data.get("playing") is bool or not data.get("host") is String or data.host.length() > 16:
		return
	if not rooms.has(data.id) and rooms.size() >= MAX_ROOMS:
		return
	_seen[data.id] = now
	var room := {"id": data.id, "mode": data.mode, "scheme": data.scheme, "port": int(data.port), "players": int(data.players), "host": data.host, "playing": data.playing, "address": ip}
	if Profile.valid_account_id(data.get("host_id")):
		room.host_id = data.host_id
	if rtc:
		room.route = data.route
		room.invite = Address.rtc_invite(data.id, data.route)
	else:
		room.invite = Address.invite(data.id, data.scheme, int(data.port), PackedStringArray([ip]))
	if not rtc and data.get("invite") is String:
		var advertised := Address.parse_invite(data.invite)
		if advertised.get("id") == data.id and advertised.scheme == data.scheme and advertised.port == int(data.port):
			room.invite = data.invite
	if rooms.has(data.id):
		# Both loopback and broadcast can answer for a room on this machine.
		if str(rooms[data.id].address).begins_with("127."):
			room.address = rooms[data.id].address
	if rooms.get(data.id) != room:
		rooms[data.id] = room
		rooms_changed.emit()
