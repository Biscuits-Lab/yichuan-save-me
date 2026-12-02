extends "res://scripts/lan/transport.gd"

const PEER_CLASS := &"ENetMultiplayerPeer"
const CHANNELS := 2


func can_join() -> bool:
	return not OS.has_feature("web") and ClassDB.can_instantiate(PEER_CLASS)


func supports_latest_only() -> bool:
	return true


func create_host(port: int, bind_ip: String, remote_limit: int, tls: TLSOptions) -> Error:
	if tls != null:
		return ERR_INVALID_PARAMETER
	peer = ClassDB.instantiate(PEER_CLASS) as MultiplayerPeer
	peer.call("set_bind_ip", bind_ip)
	return peer.call("create_server", port, remote_limit, CHANNELS)


func create_guest(address: String, port: int) -> Error:
	if not address.is_valid_ip_address() or not valid_port(port):
		return ERR_INVALID_PARAMETER
	peer = ClassDB.instantiate(PEER_CLASS) as MultiplayerPeer
	return peer.call("create_client", address, port, CHANNELS)


func close() -> void:
	if peer != null and peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTING:
		# ENet flushes queued packets on close. Discard the queued connect first.
		var pending: Object = peer.call("get_peer", MultiplayerPeer.TARGET_PEER_SERVER)
		if pending != null:
			pending.call("reset")
	super.close()
