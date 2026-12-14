extends Control

const Ui = preload("res://scripts/lan/ui.gd")
const Profile = preload("res://scripts/lan/profile.gd")
const Avatars = preload("res://scripts/lan/avatars.gd")
const WebLibrary = preload("res://scripts/web_library.gd")

var _entry: VBoxContainer
var _room: VBoxContainer
var _name: LineEdit
var _account_id: LineEdit
var _avatar_id := Avatars.DEFAULT_ID
var _avatar_buttons: Dictionary = {}
var _save_profile_button: Button
var _profile_feedback: Label
var _ip: LineEdit
var _port: LineEdit
var _transport: OptionButton
var _modes: OptionButton
var _host: Button
var _join: Button
var _advanced: VBoxContainer
var _invite_field: LineEdit
var _invite_join: Button
var _room_list: VBoxContainer
var _room_rows: Dictionary = {}
var _empty_list: Label
var _copy_invite: Button
var _share_text: LineEdit
var _cancel: Button
var _status: Label
var _room_title: Label
var _endpoint: Label
var _roster: VBoxContainer
var _ready_or_start: Button


func _ready() -> void:
	theme = Ui.theme()
	var backdrop := ColorRect.new()
	backdrop.color = Ui.BACKGROUND
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 64)
	margin.add_theme_constant_override("margin_right", 64)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var page := _column(margin, 12)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	page.add_child(header)
	var title := _label(header, LanSession.Modes.LOBBY_TITLE, 39)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_cancel = _button(header, "取消连接", func(): LanSession.leave_room())
	_button(header, "返回主菜单", _back_to_title)
	_status = _label(page, "", 17, Ui.ACCENT)
	_status.custom_minimum_size.y = 28

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	page.add_child(scroll)
	var content := _column(scroll, 0)
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_entry = _column(content, 10)
	_build_profile()

	var cards := HBoxContainer.new()
	cards.add_theme_constant_override("separation", 16)
	_entry.add_child(cards)
	var host_card := _card(cards)
	(host_card.get_parent() as Control).size_flags_horizontal = Control.SIZE_FILL
	(host_card.get_parent() as Control).custom_minimum_size.x = 320
	_label(host_card, "创建房间", 26)
	_modes = OptionButton.new()
	host_card.add_child(_modes)
	for id: String in LanSession.Modes.SPECS:
		var spec: Dictionary = LanSession.Modes.SPECS[id]
		var capacity := str(spec.max_players) if spec.min_players == spec.max_players else "%d–%d" % [spec.min_players, spec.max_players]
		_modes.add_item("%s  ·  %s 人" % [spec.title, capacity])
		_modes.set_item_metadata(_modes.item_count - 1, id)
	_host = _button(host_card, "开房", _create_room)
	if OS.has_feature("web") and "webrtc" not in LanSession.supported_transports:
		_label(host_card, "当前浏览器未提供 WebRTC，可用新版浏览器开房。", 15, Ui.MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	elif OS.has_feature("web") and not LanSession.Address.has_web_directory():
		if OS.has_feature("pages_library"):
			_button(host_card, "打开固定大厅", func(): JavaScriptBridge.get_interface("window").yichuanOpenLanLobby())
		else:
			_label(host_card, "请在游戏库选择「蹦蹦炸弹」，再点「进入联机大厅」。", 15, Ui.MUTED).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var join_card := _card(cards)
	_label(join_card, "附近的房间", 26)
	var room_scroll := ScrollContainer.new()
	room_scroll.custom_minimum_size.y = 98
	room_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	room_scroll.follow_focus = true
	join_card.add_child(room_scroll)
	_room_list = _column(room_scroll, 4)
	_room_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_empty_list = _label(_room_list, "", 17, Ui.MUTED)
	var invited := HBoxContainer.new()
	join_card.add_child(invited)
	_invite_field = _field(invited, "", "粘贴房主分享的房间邀请", LanSession.Address.MAX_INVITE + 1024)
	_invite_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_invite_field.text_submitted.connect(func(_value: String): _join_by_invite())
	_invite_join = _button(invited, "用邀请加入", _join_by_invite)
	_invite_field.text_changed.connect(func(_value: String): _invite_join.disabled = _invite_field.text.strip_edges().is_empty())
	var advanced_toggle := _button(_entry, "高级网络设置", func(): _advanced.visible = not _advanced.visible)
	advanced_toggle.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_advanced = _column(_entry, 4)
	_advanced.hide()
	_build_advanced()

	_room = _card(content)
	_room_title = _label(_room, "", 29)
	_endpoint = _label(_room, "", 17, Ui.ACCENT)
	var roster_scroll := ScrollContainer.new()
	roster_scroll.custom_minimum_size.y = 216
	roster_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_room.add_child(roster_scroll)
	_roster = _column(roster_scroll, 6)
	_roster.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 14)
	_room.add_child(actions)
	_ready_or_start = _button(actions, "", _ready_clicked)
	_copy_invite = _button(actions, "分享房间", _copy_room_invite)
	_button(actions, "离开房间", func(): LanSession.leave_room())
	_share_text = _field(_room, "", "", 0)
	_share_text.editable = false
	_share_text.hide()
	LanSession.changed.connect(_refresh)
	LanSession.web_rooms.availability_changed.connect(_refresh)
	LanSession.web_rooms.availability_changed.connect(_consume_invitation)
	LanSession.invitation_opened.connect(_consume_invitation)
	LanSession.discovery.rooms_changed.connect(_refresh_rooms)
	_refresh()
	_consume_invitation()
	if "--check-startup" in OS.get_cmdline_user_args() and is_visible_in_tree():
		print("STARTUP CHECK: title initialized")


func _consume_invitation() -> void:
	if LanSession.entry_invite.is_empty() or LanSession.phase != LanSession.Phase.IDLE:
		return
	var invite := LanSession.entry_invite
	if LanSession.Address.has_web_directory() and LanSession.Address.parse_invite(invite).get("scheme") == "rtc" and not LanSession.web_rooms.directory_online:
		return
	LanSession.entry_invite = ""
	_invite_field.text = invite
	if _commit_profile():
		_join_invitation(invite)


func _build_advanced() -> void:
	var fields := HBoxContainer.new()
	fields.add_theme_constant_override("separation", 10)
	_advanced.add_child(fields)
	var connection := _column(fields, 3)
	_label(connection, "连接方式", 15, Ui.MUTED)
	_transport = OptionButton.new()
	connection.add_child(_transport)
	for id in LanSession.supported_transports:
		if id == "webrtc":
			continue
		_transport.add_item(str(LanSession.Transports.SPECS[id].title))
		var index := _transport.item_count - 1
		_transport.set_item_metadata(index, id)
		if id == "websocket":
			_transport.select(index)
	_transport.item_selected.connect(func(_index: int): _refresh())
	var endpoint := _column(fields, 3)
	endpoint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(endpoint, "手动直连", 15, Ui.MUTED)
	_ip = _field(endpoint, "", "房主地址", 256)
	_ip.text_submitted.connect(func(_value: String): _join_room())
	var port := _column(fields, 3)
	_label(port, "端口", 15, Ui.MUTED)
	_port = _field(port, "", "自动", 5)
	_port.custom_minimum_size.x = 90
	_join = _button(fields, "直接连接", _join_room)
	_join.size_flags_vertical = Control.SIZE_SHRINK_END


func _exit_tree() -> void:
	if LanSession.discovery.browsing:
		LanSession.discovery.stop()
	if LanSession.phase == LanSession.Phase.IDLE:
		LanSession.web_rooms.stop()


func _build_profile() -> void:
	var data := LanSession.profile.current()
	_avatar_id = data.avatar_id
	var card := _card(_entry)
	var header := HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_BEGIN
	header.add_theme_constant_override("separation", 16)
	card.add_child(header)
	var heading := _label(header, "本地账号", 26)
	heading.autowrap_mode = TextServer.AUTOWRAP_OFF
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_profile_feedback = _label(header, "", 15, Ui.ACCENT)
	_profile_feedback.autowrap_mode = TextServer.AUTOWRAP_OFF
	_profile_feedback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_profile_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_save_profile_button = _button(header, "保存资料", _commit_profile)

	var fields := HBoxContainer.new()
	fields.add_theme_constant_override("separation", 18)
	card.add_child(fields)
	var account := _column(fields, 5)
	account.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(account, "玩家 ID", 16, Ui.MUTED)
	_account_id = _field(account, data.account_id, "", Profile.ID_MAX)
	_account_id.tooltip_text = "最多 %d 个字符，可用汉字、字母、数字、下划线和连字符。" % Profile.ID_MAX
	var nickname := _column(fields, 5)
	nickname.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(nickname, "昵称", 16, Ui.MUTED)
	_name = _field(nickname, data.name, "玩家", Profile.NAME_MAX)

	var avatar := _column(fields, 5)
	_label(avatar, "头像", 16, Ui.MUTED)
	var choices := HBoxContainer.new()
	choices.add_theme_constant_override("separation", 6)
	avatar.add_child(choices)
	var group := ButtonGroup.new()
	for id: String in Avatars.CATALOG:
		var option := Button.new()
		option.text = Avatars.CATALOG[id].title
		option.icon = Avatars.icon(id)
		option.expand_icon = true
		option.custom_minimum_size = Vector2(108, 45)
		option.add_theme_font_size_override("font_size", 15)
		option.add_theme_constant_override("icon_max_width", 34)
		option.toggle_mode = true
		option.button_group = group
		option.button_pressed = id == _avatar_id
		option.pressed.connect(_select_avatar.bind(id))
		choices.add_child(option)
		_avatar_buttons[id] = option
	_account_id.text_changed.connect(_profile_edited)
	_name.text_changed.connect(_profile_edited)


func _select_avatar(id: String) -> void:
	_avatar_id = id
	_profile_edited("")


func _profile_edited(_value: String) -> void:
	_profile_feedback.text = ""


func _commit_profile() -> bool:
	var error := LanSession.profile.save(_account_id.text, _name.text, _avatar_id)
	if error == ERR_INVALID_PARAMETER:
		_profile_feedback.text = "请输入有效的玩家 ID。可用汉字、字母、数字、_ 或 -。"
		_account_id.grab_focus()
		return false
	var data := LanSession.profile.current()
	_account_id.text = data.account_id
	_name.text = data.name
	if error == OK and (not OS.has_feature("web") or OS.is_userfs_persistent()):
		_profile_feedback.text = "已保存到本地"
	else:
		_profile_feedback.text = "本地存储不可用，资料在本次会话有效。"
	return true


func _column(parent: Node, spacing: int) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", spacing)
	parent.add_child(column)
	return column


func _card(parent: Node) -> VBoxContainer:
	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(frame)
	return _column(frame, 13)


func _label(parent: Node, value: String, font_size: int, color := Ui.TEXT) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	if font_size >= 26:
		label.add_theme_font_override("font", Ui.title_font)
	label.add_theme_color_override("font_color", color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	parent.add_child(label)
	return label


func _button(parent: Node, value: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(140, 45)
	button.pressed.connect(action)
	parent.add_child(button)
	return button


func _field(parent: Node, value: String, hint: String, limit: int) -> LineEdit:
	var field := LineEdit.new()
	field.text = value
	field.placeholder_text = hint
	field.max_length = limit
	field.custom_minimum_size.y = 45
	parent.add_child(field)
	return field


func _refresh() -> void:
	var in_room := LanSession.phase in [LanSession.Phase.LOBBY, LanSession.Phase.LOADING]
	var connecting: bool = LanSession.phase == LanSession.Phase.CONNECTING
	_entry.visible = not in_room
	(_room.get_parent() as Control).visible = in_room
	_status.text = LanSession.notice
	var backend = LanSession.Transports.make(_backend_id())
	var hosting = LanSession.Transports.make(_host_backend())
	_host.disabled = connecting or _modes.item_count == 0 or hosting == null or not hosting.can_host()
	if OS.has_feature("web") and not LanSession.web_rooms.local_host_available:
		_host.disabled = true
		if LanSession.web_rooms.directory_online and LanSession.phase == LanSession.Phase.IDLE and _status.text.is_empty():
			_status.text = "点选房间即可加入。要在这台电脑开房，请先配置本机大厅随登录启动。"
	_join.disabled = connecting or backend == null
	_invite_field.editable = not connecting
	_invite_join.disabled = connecting or _invite_field.text.strip_edges().is_empty()
	_transport.disabled = connecting
	_save_profile_button.disabled = connecting
	_account_id.editable = not connecting
	_name.editable = not connecting
	for option: Button in _avatar_buttons.values():
		option.disabled = connecting
	_ip.placeholder_text = "房主 IP 或 ws:// / wss:// 地址" if _backend_id() == "websocket" else "房主 IP，例如 192.168.1.10"
	_cancel.visible = connecting
	if not in_room:
		_share_text.hide()
		if LanSession.phase == LanSession.Phase.IDLE:
			LanSession.discovery.browse()
		_refresh_rooms()
		return
	var spec: Dictionary = LanSession.room_mode()
	var room_number := "  ·  #%s" % LanSession.room_id.right(6) if not LanSession.room_id.is_empty() else ""
	_room_title.text = "%s%s   %d / %d" % [spec.title, room_number, LanSession.players.size(), spec.max_players]
	var transport_title: String = LanSession.Transports.SPECS[LanSession.transport_id].title
	_copy_invite.visible = not LanSession.room_invite.is_empty()
	_copy_invite.disabled = LanSession.phase != LanSession.Phase.LOBBY or LanSession.players.size() >= int(spec.max_players)
	if LanSession.is_host:
		_endpoint.text = "同一局域网的朋友可以点选房间，或通过邀请加入。"
		if LanSession.transport_id == "webrtc" and not LanSession.web_rooms.directory_online:
			_endpoint.text = "正在重新连接局域网房间服务…"
			_copy_invite.disabled = true
		elif LanSession.transport_id == "webrtc" and LanSession.web_rooms.published_room != LanSession.room_id:
			_endpoint.text = "正在向局域网发布房间…"
			_copy_invite.disabled = true
		elif LanSession.transport_id == "webrtc" and LanSession.players.size() == 1 and not LanSession.web_rooms.guest_activity.is_empty():
			_endpoint.text = LanSession.web_rooms.guest_activity
	else:
		_endpoint.text = "已连接房主   ·   %s" % transport_title
	_update_roster(int(spec.max_players))
	if LanSession.is_host:
		_ready_or_start.text = "开始游戏"
		_ready_or_start.disabled = not LanSession.can_start()
		if LanSession.phase == LanSession.Phase.LOBBY and _status.text.is_empty():
			if LanSession.can_start():
				_status.text = "全员已准备，可以开始。"
			else:
				_status.text = "满 %d 人且全员准备后可开始。" % spec.min_players
	else:
		_ready_or_start.text = "取消准备" if _local_ready() else "准备"
		_ready_or_start.disabled = LanSession.phase != LanSession.Phase.LOBBY


func _update_roster(capacity: int) -> void:
	for child in _roster.get_children():
		_roster.remove_child(child)
		child.queue_free()
	var peers_by_slot := {}
	var local_id: int = LanSession.local_player_id()
	for player_id: int in LanSession.players:
		peers_by_slot[LanSession.players[player_id].slot] = player_id
	for slot in capacity:
		var row := HBoxContainer.new()
		row.custom_minimum_size.y = 45
		row.add_theme_constant_override("separation", 10)
		_roster.add_child(row)
		var number := _label(row, str(slot + 1), 17, Ui.MUTED)
		number.custom_minimum_size.x = 32
		if not peers_by_slot.has(slot):
			_label(row, "等待加入", 17, Ui.MUTED).size_flags_horizontal = Control.SIZE_EXPAND_FILL
			continue
		var player_id: int = peers_by_slot[slot]
		var player: Dictionary = LanSession.players[player_id]
		var portrait := TextureRect.new()
		portrait.custom_minimum_size = Vector2(46, 42)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		portrait.texture = Avatars.icon(player.avatar_id)
		row.add_child(portrait)
		var local := "（你）" if player_id == local_id else ""
		var display := _label(row, "%s%s   ·   @%s" % [player.name, local, player.account_id], 18)
		display.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var state := "房主" if player_id == LanSession.HOST_ID else ("已准备" if player.ready else "准备中")
		var status := _label(row, state, 16, Ui.ACCENT if player.ready else Ui.MUTED)
		status.custom_minimum_size.x = 90


func _refresh_rooms() -> void:
	var discovery := LanSession.discovery
	for id: String in _room_rows.keys():
		if not discovery.rooms.has(id):
			var button: Button = _room_rows[id]
			_room_list.remove_child(button)
			button.queue_free()
			_room_rows.erase(id)
	for id: String in discovery.rooms:
		var room: Dictionary = discovery.rooms[id]
		var spec: Dictionary = LanSession.Modes.SPECS[room.mode]
		if not _room_rows.has(id):
			var row := _button(_room_list, "", _join_listed.bind(id))
			row.custom_minimum_size.y = 46
			var line := HBoxContainer.new()
			row.add_child(line)
			line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			line.offset_left = 12
			line.offset_right = -12
			line.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var title := _label(line, "", 18)
			title.name = "RoomTitle"
			title.autowrap_mode = TextServer.AUTOWRAP_OFF
			title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var state := _label(line, "", 17)
			state.name = "Availability"
			state.autowrap_mode = TextServer.AUTOWRAP_OFF
			_room_rows[id] = row
		var button: Button = _room_rows[id]
		var full: bool = room.players >= spec.max_players
		var state := "对局中" if room.playing else ("已满" if full else "加入")
		var line := button.get_child(0)
		var owner := "%s  @%s" % [room.host, room.host_id] if room.has("host_id") else str(room.host)
		line.get_node("RoomTitle").text = "%s  ·  %s  #%s" % [owner, spec.title, id.right(6)]
		var availability: Label = line.get_node("Availability")
		availability.text = "%d/%d   %s" % [room.players, spec.max_players, state]
		availability.add_theme_color_override("font_color", Ui.MUTED if room.playing or full else Ui.ACCENT)
		button.tooltip_text = "点击加入网页房主的房间" if room.scheme == "rtc" else LanSession.Address.endpoint(room.address, room.port, room.scheme)
		button.disabled = room.playing or full or LanSession.phase != LanSession.Phase.IDLE
	_empty_list.visible = _room_rows.is_empty()
	_empty_list.text = "正在寻找同一局域网内的房间…"
	if OS.has_feature("web") and not LanSession.Address.has_web_directory():
		_empty_list.text = "进入局域网大厅后，这里会列出附近的房间。"
	elif OS.has_feature("web") and not LanSession.web_rooms.directory_online:
		_empty_list.text = "正在连接局域网房间服务…"
	elif OS.has_feature("web") and LanSession.web_rooms.local_host_available:
		_empty_list.text = "当前没有房间。你可以开房，等朋友加入。"
	elif OS.has_feature("web"):
		_empty_list.text = "当前没有房间。房主开房后会出现在这里。"


func _join_listed(id: String) -> void:
	var room: Dictionary = LanSession.discovery.rooms.get(id, {})
	if room.is_empty() or _room_rows[id].disabled or not _commit_profile():
		return
	var error := LanSession.join_listed(id)
	if error != OK:
		_status.text = _join_error(error)


func _join_by_invite() -> void:
	if not _invite_join.disabled and _commit_profile():
		_join_invitation(_invite_field.text)


func _join_invitation(value: String) -> void:
	var info := LanSession.Address.parse_invite(value)
	if info.is_empty():
		_status.text = "邀请格式不完整，请粘贴房主复制的整条邀请。"
	elif LanSession.Transports.for_scheme(info.scheme) not in LanSession.supported_transports:
		_status.text = "此设备无法加入这种房间。浏览器可加入跨平台房间。"
	elif info.scheme == "rtc" and not LanSession.Address.has_web_directory():
		_status.text = "请打开房主从局域网游戏页面分享的邀请链接。"
	else:
		var error := LanSession.join_invite(value)
		if error != OK:
			_status.text = _join_error(error)


func _join_error(error: Error) -> String:
	if error == ERR_UNAUTHORIZED:
		return "当前 HTTPS 页面需要 WSS 房间。普通跨平台房间请从局域网游戏页面加入。"
	return "无法发起连接，请检查房间是否仍在开放。"


func _copy_room_invite() -> void:
	var invite := LanSession.room_invite
	if OS.has_feature("web"):
		var location: Variant = LanSession.Address.web_location()
		# Pin the invitation to the owner even if the shared LAN name moves.
		var origin := LanSession.web_rooms.share_origin
		if origin.is_empty() and not LanSession.Address.is_loopback(str(location.hostname)):
			origin = str(location.origin)
		if origin.is_empty():
			_status.text = "服务仅能从本机访问，请用局域网地址启动房间服务。"
			return
		invite = origin + str(location.pathname) + str(location.search) + "#room=" + invite.uri_encode()
		var browser: Variant = Engine.get_singleton("JavaScriptBridge").get_interface("window")
		if browser.yichuanShareInvite != null:
			browser.yichuanShareInvite(invite)
			_status.text = "邀请已生成，朋友打开链接即可加入。"
			return
	elif LanSession.transport_id == "websocket" and not LanSession.discovery.web_origin.is_empty():
		invite = LanSession.discovery.web_origin + "/?lan=1&directory=1#room=" + invite.uri_encode()
	_share_text.text = invite
	_share_text.show()
	_share_text.grab_focus()
	_share_text.select_all()
	if not OS.has_feature("web") and DisplayServer.has_feature(DisplayServer.FEATURE_CLIPBOARD):
		DisplayServer.clipboard_set(invite)
		_status.text = "房间邀请已复制，发给同一局域网的朋友即可。"
	else:
		_status.text = "房间邀请已选中，可复制后分享。"


func _room_port() -> int:
	return _port.text.to_int() if _port.text.is_valid_int() else 0


func _backend_id() -> String:
	return "" if _transport.selected < 0 else str(_transport.get_selected_metadata())


func _host_backend() -> String:
	return "webrtc" if OS.has_feature("web") else _backend_id()


func _create_room() -> void:
	if _host.disabled or not _commit_profile():
		return
	var id := str(_modes.get_selected_metadata())
	var backend := _host_backend()
	var error := LanSession.host_quick(id, backend) if _port.text.is_empty() or backend == "webrtc" else LanSession.host_room(id, "", _room_port(), "*", backend)
	if error != OK:
		_status.text = "请输入有效端口。" if error == ERR_INVALID_PARAMETER else "开房失败，请尝试另一个端口。"


func _join_room() -> void:
	if _join.disabled or not _commit_profile():
		return
	var port := LanSession.DEFAULT_PORT if _port.text.is_empty() else _room_port()
	var error: Error = LanSession.join_room(_ip.text.strip_edges(), "", port, _backend_id())
	if error == ERR_INVALID_PARAMETER:
		_status.text = "请填写有效的 IP 和端口，或粘贴完整 WebSocket 地址。" if _backend_id() == "websocket" else "请填写房主的 IP 和有效端口。"
	elif error != OK:
		_status.text = _join_error(error)


func _local_ready() -> bool:
	return bool(LanSession.players.get(LanSession.local_player_id(), {}).get("ready", false))


func _ready_clicked() -> void:
	if LanSession.is_host:
		LanSession.start_match()
	else:
		LanSession.set_ready(not _local_ready())


func _back_to_title() -> void:
	LanSession.leave_room()
	if OS.has_feature("web") and not ResourceLoader.exists("res://scenes/main.tscn"):
		JavaScriptBridge.get_interface("window").location.assign("/?library=1&directory=1")
		return
	if not WebLibrary.open():
		get_tree().change_scene_to_file("res://scenes/main.tscn")
