extends "res://scripts/lan/transport.gd"

const PEER_CLASS := &"WebSocketMultiplayerPeer"
const Address = preload("res://scripts/lan/room_address.gd")


func can_join() -> bool:
	return ClassDB.can_instantiate(PEER_CLASS)


func room_scheme(_backend: String, tls: TLSOptions) -> String:
	return "wss" if tls != null else "ws"


func guest_address(ip: String, port: int, scheme: String) -> String:
	return Address.endpoint(ip, port, scheme)


func create_host(port: int, bind_ip: String, _remote_limit: int, tls: TLSOptions) -> Error:
	_setup_peer()
	return peer.call("create_server", port, bind_ip, tls)


func create_guest(address: String, port: int) -> Error:
	var url := address
	if address.is_valid_ip_address():
		if not valid_port(port):
			return ERR_INVALID_PARAMETER
		url = guest_address(address, port, "ws")
	elif not address.begins_with("ws://") and not address.begins_with("wss://"):
		return ERR_INVALID_PARAMETER
	if OS.has_feature("web") and url.begins_with("ws://") and str(Address.web_location().protocol) == "https:":
		return ERR_UNAUTHORIZED
	_setup_peer()
	return peer.call("create_client", url)


func _setup_peer() -> void:
	peer = ClassDB.instantiate(PEER_CLASS) as MultiplayerPeer
	peer.set("inbound_buffer_size", 131072)
	peer.set("outbound_buffer_size", 131072)
	peer.set("max_queued_packets", 256)
