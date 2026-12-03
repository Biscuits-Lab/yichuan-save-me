extends RefCounted

const Avatars = preload("res://scripts/lan/avatars.gd")
const PATH := "user://lan-profile.json"
const VERSION := 1
const MAX_BYTES := 4096
const ID_MAX := 20
const NAME_MAX := 16

static var _id_format := RegEx.create_from_string(r"\A[\p{L}\p{N}_-]+\z")

var _path: String
var _identity: Dictionary = {}


func _init(path := PATH) -> void:
	_path = path


func current() -> Dictionary:
	if _identity.is_empty():
		_identity = _read(_path)
		if _identity.is_empty():
			_identity = _read(_path + ".bak")
		if _identity.is_empty():
			var rng := RandomNumberGenerator.new()
			_identity = {
				"account_id": "p-%08x%04x" % [rng.randi(), rng.randi_range(0, 65535)],
				"name": "玩家",
				"avatar_id": Avatars.DEFAULT_ID,
			}
	return _identity.duplicate()


func save(account_id: String, name_text: String, avatar_id: String) -> Error:
	var updated := validated(account_id, name_text, avatar_id)
	if updated.is_empty():
		return ERR_INVALID_PARAMETER
	var stored := _read(_path)
	var error := OK
	if updated != stored:
		if not stored.is_empty():
			error = _replace(_path + ".bak", stored)
		if error == OK:
			error = _replace(_path, updated)
	_identity = updated
	return error


static func valid_account_id(id: Variant) -> bool:
	return id is String and not id.is_empty() and id.length() <= ID_MAX and _id_format.search(id) != null


static func validated(account_id: Variant, name_text: Variant, avatar_id: Variant) -> Dictionary:
	if not account_id is String or not name_text is String or not avatar_id is String:
		return {}
	var id: String = account_id.strip_edges()
	if not valid_account_id(id):
		return {}
	if not Avatars.CATALOG.has(avatar_id):
		return {}
	return {"account_id": id, "name": nickname(name_text), "avatar_id": avatar_id}


static func nickname(value: String) -> String:
	var clean := value.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges().left(NAME_MAX)
	return "玩家" if clean.is_empty() else clean


func _read(path: String) -> Dictionary:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null or file.get_length() > MAX_BYTES:
		return {}
	var parser := JSON.new()
	if parser.parse(file.get_as_text()) != OK:
		return {}
	var data: Variant = parser.data
	if not data is Dictionary or data.get("version") != VERSION:
		return {}
	return validated(data.get("account_id"), data.get("name"), data.get("avatar_id"))


func _replace(path: String, identity: Dictionary) -> Error:
	var temp := "%s.%d-%d.tmp" % [path, OS.get_process_id(), Time.get_ticks_usec()]
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	var data := identity.duplicate()
	data.version = VERSION
	file.store_string(JSON.stringify(data))
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temp, path)
	if error != OK and FileAccess.file_exists(temp):
		DirAccess.remove_absolute(temp)
	return error
