extends RefCounted

var peer: MultiplayerPeer


static func valid_port(port: int) -> bool:
	return port >= 1 and port <= 65535


func can_join() -> bool:
	return false


func can_host() -> bool:
	return can_join() and not OS.has_feature("web")


func supports_latest_only() -> bool:
	return false


func room_scheme(backend: String, _tls: TLSOptions) -> String:
	return backend


func guest_address(ip: String, _port: int, _scheme: String) -> String:
	return ip


func create_host(_port: int, _bind_ip: String, _remote_limit: int, _tls: TLSOptions) -> Error:
	return ERR_UNAVAILABLE


func create_guest(_address: String, _port: int) -> Error:
	return ERR_UNAVAILABLE


func tick() -> void:
	pass


func close() -> void:
	if peer != null:
		peer.close()
