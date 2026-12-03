extends RefCounted

const Provider = preload("res://scripts/lan/transport.gd")
const SPECS := {
	"enet": {"title": "ENet  ·  UDP", "script": preload("res://scripts/lan/enet_transport.gd")},
	"websocket": {"title": "WebSocket  ·  跨平台", "schemes": ["ws", "wss"], "script": preload("res://scripts/lan/websocket_transport.gd")},
	"webrtc": {"title": "WebRTC  ·  网页直连", "schemes": ["rtc"], "script": preload("res://scripts/lan/rtc_transport.gd")},
}


static func make(id: String) -> Provider:
	return SPECS[id].script.new() if SPECS.has(id) else null


static func for_scheme(scheme: String) -> String:
	for id: String in SPECS:
		if scheme in SPECS[id].get("schemes", [id]):
			return id
	return ""


static func available_ids() -> Array[String]:
	var ids: Array[String] = []
	for id: String in SPECS:
		if make(id).can_join():
			ids.append(id)
	return ids
