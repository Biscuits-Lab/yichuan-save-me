extends RefCounted

const Transport = preload("res://scripts/lan/transport.gd")
const PREFIX := "ycroom://"
const MAX_ADDRESSES := 12
static var _id_format := RegEx.create_from_string(r"\A[0-9a-f]{16}\z")


static func new_id() -> String:
	return Crypto.new().generate_random_bytes(8).hex_encode()


static func valid_id(value: Variant) -> bool:
	return value is String and value.length() == 16 and _id_format.search(value) != null


static func is_loopback(hostname: String) -> bool:
	var host := hostname.trim_prefix("[").trim_suffix("]").to_lower()
	return host in ["localhost", "::1", "0:0:0:0:0:0:0:1"] or host.ends_with(".localhost") or (host.begins_with("127.") and host.is_valid_ip_address())


static func local_ips(bind_ip: String) -> PackedStringArray:
	if bind_ip not in ["*", "0.0.0.0", "::"]:
		return PackedStringArray([bind_ip])
	var ipv4 := PackedStringArray()
	var ipv6 := PackedStringArray()
	var link_local := PackedStringArray()
	for ip in IP.get_local_addresses():
		if is_loopback(ip):
			continue
		if ip.contains(":"):
			if bind_ip != "0.0.0.0" and ip not in ["::", "0:0:0:0:0:0:0:0"] and not ip.to_lower().begins_with("fe80:") and not "%" in ip:
				ipv6.append(ip)
		elif bind_ip != "::":
			if ip.begins_with("169.254."):
				link_local.append(ip)
			else:
				ipv4.append(ip)
	ipv4.append_array(ipv6)
	ipv4.append_array(link_local)
	if ipv4.is_empty():
		ipv4.append("::1" if bind_ip == "::" else "127.0.0.1")
	return ipv4.slice(0, MAX_ADDRESSES)


static func invite(room_id: String, scheme: String, port: int, addresses: PackedStringArray) -> String:
	return "%s%s/%s/%d/%s" % [PREFIX, room_id, scheme, port, ",".join(addresses)]


static func parse_invite(value: String) -> Dictionary:
	var trimmed := value.strip_edges()
	if (trimmed.begins_with("http://") or trimmed.begins_with("https://")) and "#room=" in trimmed:
		trimmed = trimmed.get_slice("#room=", 1).uri_decode()
	if trimmed.length() > 1024 or not trimmed.begins_with(PREFIX):
		return {}
	var parts := trimmed.trim_prefix(PREFIX).split("/", true)
	if parts.size() != 4 or not valid_id(parts[0]) or parts[1].length() > 32 or not parts[1].is_valid_ascii_identifier():
		return {}
	if not parts[2].is_valid_int() or not Transport.valid_port(parts[2].to_int()):
		return {}
	var addresses := parts[3].split(",", true)
	if addresses.size() > MAX_ADDRESSES:
		return {}
	for ip in addresses:
		if not ip.is_valid_ip_address() or ip in ["0.0.0.0", "::", "255.255.255.255"]:
			return {}
	return {"id": parts[0], "scheme": parts[1], "port": parts[2].to_int(), "addresses": addresses}


static func endpoint(ip: String, port: int, scheme: String) -> String:
	var hostname := "[%s]" % ip if ":" in ip else ip
	return "%s://%s:%d" % [scheme, hostname, port]


static func web_location() -> Variant:
	if OS.has_feature("web"):
		return Engine.get_singleton("JavaScriptBridge").get_interface("window").location
	return null


static func has_web_directory() -> bool:
	return OS.has_feature("web") and "lan=1" in str(web_location().search).trim_prefix("?").split("&")
