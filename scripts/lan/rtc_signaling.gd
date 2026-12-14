extends Node
## Exchanges WebRTC connection descriptions. Gameplay packets use the resulting data channels.
signal received(sender: String, data: Dictionary)
signal advertised(data: Dictionary)
signal withdrawn(id: String, route: String)
signal availability_changed

const Address = preload("res://scripts/lan/room_address.gd")
const INTERVAL := 700
const MAX_BATCH := 8
const OFFLINE_GRACE_MS := 15000

var address := ""
var directory_online := false
var local_host_available := false
var target_room := ""
var share_origin := ""
var stun_url := ""
var published_room := ""
var guest_activity := ""
var _secret := ""
var _open := false
var _http: HTTPRequest
var _url := ""
var _busy := false
var _outbox: Array = []
var _sent: Array = []
var _seen := {}
var _advert := {}
var _posting_room := ""
var _next_http := 0
var _last_success := 0
var _listed := {}


func _ready() -> void:
	set_process(false)


func open() -> void:
	if _open or not Address.has_web_directory():
		return
	_open = true
	_secret = Crypto.new().generate_random_bytes(16).hex_encode()
	address = _secret.sha256_text().left(16)
	_url = str(Address.web_location().origin) + "/lan-rtc"
	_http = HTTPRequest.new()
	_http.timeout = 12.0
	_http.body_size_limit = 384 * 1024
	add_child(_http)
	_http.request_completed.connect(_exchange_completed)
	_next_http = 0
	set_process(true)


func announce(value: Dictionary) -> void:
	_advert = value
	_next_http = 0


func stop() -> void:
	if not _open:
		return
	announce({})
	if _http != null:
		_http.cancel_request()
		_http.queue_free()
	_http = null
	_url = ""
	_open = false
	_last_success = 0
	_busy = false
	directory_online = false
	local_host_available = false
	target_room = ""
	share_origin = ""
	stun_url = ""
	published_room = ""
	guest_activity = ""
	_listed.clear()
	_outbox.clear()
	_sent.clear()
	_seen.clear()
	set_process(false)


func send(target: String, data: Dictionary) -> void:
	if not _open or not Address.valid_id(target):
		return
	if not _url.is_empty() and _outbox.size() < 32:
		# A retry can be queued while an earlier poll is still in flight on a slow browser.
		for pending: Dictionary in _sent + _outbox:
			if pending.to == target and pending.data == data:
				return
		_outbox.append(_envelope(target, data))
		_next_http = 0


func _envelope(target: String, data: Dictionary) -> Dictionary:
	return {"from":address, "to":target, "serial":Address.new_id(), "data":data}


func _receive(envelope: Variant) -> void:
	if not envelope is Dictionary or not Address.valid_id(envelope.get("from")) or envelope["from"] == address:
		return
	if envelope.get("to") != address or not Address.valid_id(envelope.get("serial")) or not envelope.get("data") is Dictionary:
		return
	if _seen.has(envelope.serial):
		return
	if _seen.size() >= 256:
		_seen.erase(_seen.keys()[0])
	_seen[envelope.serial] = true
	received.emit(envelope["from"], envelope.data)


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if _http == null or _url.is_empty() or _busy or now < _next_http:
		return
	_next_http = now + INTERVAL
	_sent = _outbox.slice(0, MAX_BATCH)
	_posting_room = _advert.get("id", "")
	var payload := JSON.stringify({"token":_secret, "advert":_advert, "messages":_sent, "target_room":target_room})
	_busy = _http.request(_url, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, payload) == OK
	if _busy:
		_outbox = _outbox.slice(_sent.size())


func _exchange_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	var parsed := JSON.new()
	var valid := result == HTTPRequest.RESULT_SUCCESS and code == 200 and parsed.parse(body.get_string_from_utf8()) == OK
	valid = valid and parsed.data is Dictionary and parsed.data.get("rooms") is Array and parsed.data.get("messages") is Array
	if valid:
		_last_success = Time.get_ticks_msec()
		var host_ip: Variant = parsed.data.get("share_ip", "")
		if host_ip is String and host_ip.is_valid_ip_address() and not Address.is_loopback(host_ip):
			var location: Variant = Address.web_location()
			var domain: String = "[%s]" % host_ip if ":" in host_ip else host_ip
			share_origin = str(location.protocol) + "//" + domain + (":" + str(location.port) if str(location.port) != "" else "")
			var port: Variant = parsed.data.get("stun_port")
			if (port is float or port is int) and port == int(port) and Address.Transport.valid_port(int(port)):
				stun_url = "stun:%s:%d" % [domain, int(port)]
	var online := valid or (directory_online and code not in [404, 405, 501] and Time.get_ticks_msec() - _last_success < OFFLINE_GRACE_MS)
	var can_publish := bool(parsed.data.get("can_host", true)) if valid else (online and local_host_available)
	var published := _posting_room if valid else (published_room if online else "")
	var activity := _guest_activity(parsed.data.get("guests")) if valid else guest_activity
	if directory_online != online or published_room != published or can_publish != local_host_available or activity != guest_activity:
		directory_online = online
		local_host_available = can_publish
		published_room = published
		guest_activity = activity
		availability_changed.emit()
	if not valid:
		if code in [404, 405, 501]:
			_url = ""
		else:
			_outbox = (_sent + _outbox).slice(0, 32)
		_sent.clear()
		return
	_sent.clear()
	var listed := {}
	for entry in parsed.data.rooms.slice(0, 64):
		if entry is Dictionary and Address.valid_id(entry.get("id")) and Address.valid_id(entry.get("route")):
			listed[entry.id] = entry.route
			advertised.emit(entry)
	for id: String in _listed:
		if not listed.has(id):
			withdrawn.emit(id, _listed[id])
	_listed = listed
	for envelope in parsed.data.messages.slice(0, MAX_BATCH):
		_receive(envelope)


func _guest_activity(stats: Variant) -> String:
	if not stats is Dictionary:
		return ""
	var lobby: Variant = stats.get("lobby_seconds")
	var page: Variant = stats.get("page_seconds")
	if (lobby is float or lobby is int) and lobby < 10:
		return "有其他设备正在访问本机大厅，等待玩家加入。"
	if (page is float or page is int) and page < 90:
		return "其他设备已打开本机网页，等待大厅加载。"
	return "本机正在提供大厅，暂未收到其他设备的访问。"
