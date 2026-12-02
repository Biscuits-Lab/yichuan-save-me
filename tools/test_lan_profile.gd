extends SceneTree

const Profile = preload("res://scripts/lan/profile.gd")
const UPDATED := {"account_id": "海风-07", "name": "北岸", "avatar_id": "moth"}
const PREVIOUS := {"account_id": "test_first", "name": "旧昵称", "avatar_id": "robot"}


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		_fail("Expected write or read followed by the test file")
		return
	var path := args[1]
	var profile := Profile.new(path)
	if args[0] == "write":
		var defaults := profile.current()
		if defaults != profile.current() or Profile.validated(defaults.account_id, defaults.name, defaults.avatar_id) != defaults:
			_fail("Invalid default profile")
			return
		if not _save(profile, PREVIOUS) or not _save(profile, UPDATED):
			_fail("Could not save two revisions of the local account")
			return
		if profile.save("有 空格", "不应写入", "turtle") != ERR_INVALID_PARAMETER or profile.current() != UPDATED:
			_fail("An invalid account ID replaced the saved account")
			return
		if profile.save(UPDATED.account_id, UPDATED.name, "missing_avatar") != ERR_INVALID_PARAMETER:
			_fail("The account accepted a missing avatar")
			return
	elif args[0] == "read":
		if profile.current() != UPDATED:
			_fail("A fresh Godot process did not restore ID, nickname and avatar")
			return
		var broken := FileAccess.open(path, FileAccess.WRITE)
		if broken == null:
			_fail("Could not create the corrupt-profile fixture")
			return
		broken.store_string("{broken")
		broken.close()
		var recovered := Profile.new(path)
		if recovered.current() != PREVIOUS:
			_fail("Could not read the last valid backup")
			return
		if not _save(profile, UPDATED) or Profile.new(path).current() != UPDATED:
			_fail("Saving the in-memory account did not repair the corrupt primary")
			return
		if Profile.new(path + ".bak").current() != PREVIOUS:
			_fail("Repairing the primary overwrote the valid backup")
			return
	else:
		_fail("Unknown profile test")
		return
	print("LAN_PROFILE_PASS ", args[0])
	quit()


func _save(profile: Profile, value: Dictionary) -> bool:
	return profile.save(value.account_id, value.name, value.avatar_id) == OK


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
