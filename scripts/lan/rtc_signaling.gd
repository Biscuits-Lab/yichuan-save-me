extends Node
## Exchanges WebRTC connection descriptions. Gameplay packets use the resulting data channels.
signal received(sender: String, data: Dictionary)
signal advertised(data: Dictionary)
signal withdrawn(id: String, route: String)

const Address = preload("res://scripts/lan/room_address.gd")
const INTERVAL := 700
const MAX_BATCH := 8

var address := ""
var directory_online := false
var _secret := ""
var _open := false
var _channel: Variant
var _callback: Variant
var _http: HTTPRequest
var _url := ""
var _busy := false
var _outbox: Array = []
var _sent: Array = []
var _seen := {}
var _advert := {}
var _next_http := 0
var _next_advert := 0


func _ready() -> void:
	set_process(false)


func open() -> void:
	if _open or not OS.has_feature("web"):
		return
	_open = true
	_secret = Crypto.new().generate_random_bytes(16).hex_encode()
	address = _secret.sha256_text().left(16)
	var js := Engine.get_singleton("JavaScriptBridge")
	if js.get_interface("BroadcastChannel") != null:
		_channel = js.create_object("BroadcastChannel", "yichuan-rtc-1:" + str(Address.web_location().pathname).get_base_dir())
		_callback = js.create_callback(_broadcast_received)
		_channel.onmessage = _callback
	if Address.has_web_directory():
		_url = str(Address.web_location().origin) + "/lan-rtc"
		_http = HTTPRequest.new()
		_http.timeout = 4.0
		_http.body_size_limit = 384 * 1024
		add_child(_http)
		_http.request_completed.connect(_exchange_completed)
	_next_http = 0
	_next_advert = 0
	set_process(true)


func announce(value: Dictionary) -> void:
	if not _advert.is_empty() and value.is_empty():
		_broadcast(_envelope("", {"kind":"closed", "room":_advert.id}))
	_advert = value
	_next_http = 0
	_next_advert = 0


func stop() -> void:
	if not _open:
		return
	announce({})
	if _channel != null:
		_channel.onmessage = null
		_channel.close()
	_channel = null
	_callback = null
	if _http != null:
		_http.cancel_request()
		_http.queue_free()
	_http = null
	_url = ""
	_open = false
	_busy = false
	directory_online = false
	_outbox.clear()
	_sent.clear()
	_seen.clear()
	set_process(false)


func send(target: String, data: Dictionary) -> void:
	if not _open or not Address.valid_id(target):
		return
	var envelope := _envelope(target, data)
	_broadcast(envelope)
	if not _url.is_empty() and _outbox.size() < 32:
		_outbox.append(envelope)
		_next_http = 0


func _envelope(target: String, data: Dictionary) -> Dictionary:
	return {"from":address, "to":target, "serial":Address.new_id(), "data":data}


func _broadcast(envelope: Dictionary) -> void:
	if _channel != null:
		_channel.postMessage(JSON.stringify(envelope))


func _broadcast_received(args: Array) -> void:
	if not _open or args.is_empty():
		return
	var raw: Variant = args[0].data
	if not raw is String or raw.length() > 32768:
		return
	var parsed := JSON.new()
	if parsed.parse(raw) == OK:
		_receive(parsed.data)


func _receive(envelope: Variant) -> void:
	if not envelope is Dictionary or not Address.valid_id(envelope.get("from")) or envelope["from"] == address:
		return
	if envelope.get("to") not in ["", address] or not Address.valid_id(envelope.get("serial")) or not envelope.get("data") is Dictionary:
		return
	if _seen.has(envelope.serial):
		return
	if _seen.size() >= 256:
		_seen.erase(_seen.keys()[0])
	_seen[envelope.serial] = true
	var data: Dictionary = envelope.data
	if envelope.to == address:
		received.emit(envelope["from"], data)
	elif data.get("kind") == "advert" and data.get("room") is Dictionary and data.room.get("route") == envelope["from"]:
		advertised.emit(data.room)
	elif data.get("kind") == "closed" and Address.valid_id(data.get("room")):
		withdrawn.emit(data.room, envelope["from"])


func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	if not _advert.is_empty() and now >= _next_advert:
		_next_advert = now + INTERVAL
		_broadcast(_envelope("", {"kind":"advert", "room":_advert}))
	if _http == null or _url.is_empty() or _busy or now < _next_http:
		return
	_next_http = now + INTERVAL
	_sent = _outbox.slice(0, MAX_BATCH)
	var payload := JSON.stringify({"token":_secret, "advert":_advert, "messages":_sent})
	_busy = _http.request(_url, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, payload) == OK
	if _busy:
		_outbox = _outbox.slice(_sent.size())


func _exchange_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_busy = false
	directory_online = result == HTTPRequest.RESULT_SUCCESS and code == 200
	if not directory_online:
		if code in [404, 405, 501]:
			_url = ""
		else:
			_outbox = (_sent + _outbox).slice(0, 32)
		_sent.clear()
		return
	_sent.clear()
	var parsed := JSON.new()
	if parsed.parse(body.get_string_from_utf8()) != OK or not parsed.data is Dictionary:
		return
	if parsed.data.get("rooms") is Array:
		for room in parsed.data.rooms.slice(0, 64):
			if room is Dictionary:
				advertised.emit(room)
	if parsed.data.get("messages") is Array:
		for envelope in parsed.data.messages.slice(0, MAX_BATCH):
			_receive(envelope)
