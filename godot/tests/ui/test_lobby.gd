extends RefCounted

const Lobby = preload("res://scripts/client/ui/lobby/lobby_screen.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Pointer = preload("res://tests/support/pointer.gd")
const A := "player1"
const B := "player2"

var check: Callable
var main: Node


func run(check_fn: Callable, scene: Node) -> void:
	check = check_fn
	main = scene
	await _test_lobby()
	await _test_waiting_start()


func _test_lobby() -> void:
	# 独立大厅只记录操作信号，回车测试无需连接房间服。
	var lobby := Lobby.new()
	main.add_child(lobby)
	check.call(main.status_row.get_children() == [main.status_chip], "左上角只保留连接状态")
	check.call(lobby.local_button.is_visible_in_tree() and lobby.mute_button.is_visible_in_tree(), "大厅保留本机双人和音效开关")

	var requests: Array = []
	var saved: Array[String] = []
	lobby.create_requested.connect(func(nickname: String, capacity: int) -> void: requests.append([nickname, capacity]))
	lobby.join_requested.connect(func(invite: String, nickname: String) -> void: requests.append([invite, nickname]))
	lobby.player_name_saved.connect(func(nickname: String) -> void: saved.append(nickname))
	var nickname := "雪岭远征队在风暴山脊等待最后一人"
	lobby.set_player_name(nickname)
	check.call(lobby._summary.accessibility_name == nickname and lobby._summary.tooltip_text == nickname
		and lobby._summary.custom_minimum_size.x <= 146, "大厅长名仅在视觉上省略，读屏和悬停保留全名")
	lobby.set_player_name("青岚")
	check.call(not lobby._settings.visible and not lobby._invite_form.visible and lobby._summary.text.contains("青岚"),
		"默认呈现旅者和人数摘要")
	lobby.create_button.pressed.emit()
	check.call(requests == [["青岚", 4]], "默认设置一键建队")
	lobby.set_busy(true)
	check.call(lobby.create_button.text == "连接中…" and lobby.join_button.text == "加入" and lobby.local_button.disabled, "只标记正在连接的入口")
	lobby.set_busy(false)
	lobby.edit_button.pressed.emit()
	check.call(lobby.player_name.has_focus() and lobby._settings.visible, "修改设置聚焦姓名")
	lobby.player_name.text = " 新旅者 "
	lobby._capacity_buttons[0].pressed.emit()
	lobby.player_name.text_submitted.emit(lobby.player_name.text)
	check.call(saved == ["新旅者"] and requests.size() == 1 and not lobby._settings.visible
		and lobby._profile.get_node("Details/Capacity").text.contains("2 人远征") and lobby.edit_button.has_focus(), "回车保存姓名和人数并返回摘要")
	lobby.create_button.pressed.emit()
	check.call(requests.back() == ["新旅者", 2], "建队采用当前旅者和人数")
	lobby.edit_button.pressed.emit()
	lobby.player_name.text = "临时姓名"
	lobby._capacity_buttons[2].pressed.emit()
	var cancel := InputEventKey.new()
	cancel.keycode = KEY_ESCAPE
	cancel.pressed = true
	main.get_viewport().push_input(cancel, true)
	check.call(lobby.player_name.text == "新旅者" and lobby.selected_capacity() == 2
		and saved.size() == 1 and lobby.edit_button.has_focus(), "Esc 撤销未确认的姓名和营地人数")

	for canvas: Vector2 in [Vector2(960, 540), Vector2(1280, 720)]:
		lobby.size = canvas - Vector2(24, 19)
		await Pointer.settle(main)
		var create_pos := lobby.create_button.global_position
		var local_top := lobby.local_button.global_position.y
		var frame := lobby._board.get_global_rect()
		lobby.invite_toggle.pressed.emit()
		await Pointer.settle(main)
		check.call(lobby.room_code_input.has_focus() and lobby._invite_form.is_visible_in_tree()
			and lobby.create_button.global_position == create_pos, "邀请码原位展开且聚焦 %s" % canvas)
		check.call(lobby.local_button.global_position.y == local_top + Lobby.INVITE_HEIGHT
			and lobby._board.get_global_rect().position == frame.position
			and lobby.get_global_rect().encloses(lobby._board.get_global_rect()), "本机入口下移，整块木牌仍在视窗内 %s" % canvas)
		lobby.set_collapsed(true, true)
		check.call(lobby.collapse_button.text.is_empty() and lobby.collapse_button.get_node("LeftIcon").is_visible_in_tree()
			and not lobby.collapse_button.get_node("Arrow").visible, "收起状态只显示展开箭头")
		lobby.set_collapsed(false, true)
		check.call(lobby._invite_form.is_visible_in_tree() and lobby.collapse_button.get_node("Arrow").is_visible_in_tree()
			and not lobby.collapse_button.get_node("LeftIcon").visible, "重新展开保留原位邀请码和收起箭头")
		lobby.invite_toggle.pressed.emit()
		check.call(lobby.invite_toggle.has_focus() and not lobby._invite_form.visible, "收起后返回邀请码入口")
	lobby.invite_toggle.pressed.emit()
	var field := lobby.room_code_input
	field.text_submitted.emit("")
	check.call(lobby.join_button.disabled and requests.size() == 2, "未填满五码不能提交")
	field.text = "k-七7m4q8"
	field.caret_column = field.text.length()
	field.text_changed.emit(field.text)
	check.call(field.text == "K7M4Q" and field.caret_column == 5 and not lobby.join_button.disabled, "粘贴后先过滤，再保留五位")
	field.text = "k-7M4Q"
	field.caret_column = 2
	field.text_changed.emit(field.text)
	check.call(field.text == "K7M4Q" and field.caret_column == 1, "中间编辑后保留光标与后缀")
	var code_font := field.get_theme_font("font")
	check.call(code_font.get_string_size("IIIII", HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x == 155
		and code_font.get_string_size("WWWWW", HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x == 155,
		"宽窄邀请码字符均对齐五个像素格")
	field.text_submitted.emit(field.text)
	check.call(requests.back() == ["K7M4Q", "新旅者"], "回车用当前姓名和邀请码入队")
	lobby.set_busy(true)
	var resting_die := lobby.create_button.icon
	lobby.create_button.mouse_entered.emit()
	field.text_submitted.emit(field.text)
	check.call(lobby.join_button.text == "连接中…" and lobby.local_button.disabled and lobby.invite_toggle.disabled
		and not field.editable and lobby.create_button.icon == resting_die and requests.size() == 3, "连接中锁定设置并阻止重复提交")
	lobby.set_busy(false)
	check.call(lobby.join_button.text == "加入" and field.editable and not lobby.join_button.disabled, "连接结束恢复入队操作")
	var face := lobby._die_face
	for step: int in range(6):
		face = face % 6 + 1
		lobby.create_button.mouse_entered.emit()
		check.call(lobby.create_button.icon == Sprites.scaled("d%d" % face, 24), "建队悬停切换至骰面 %d" % face)
	lobby.invite_toggle.pressed.emit()

	lobby.set_collapsed(true, true)
	check.call(lobby.collapse_button.has_focus() and lobby.player_name.get_focus_mode_with_override() == Control.FOCUS_NONE
		and lobby.local_button.get_mouse_filter_with_override() == Control.MOUSE_FILTER_IGNORE, "收起后仅把手可交互")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	lobby.hide()
	main.get_viewport().push_input(esc, true)
	check.call(lobby._collapsed, "隐藏的大厅不处理 Esc")
	lobby.show()
	main.get_viewport().push_input(esc, true)
	check.call(not lobby._collapsed and lobby.local_button.get_focus_mode_with_override() != Control.FOCUS_NONE, "Esc 展开并恢复焦点")
	lobby.free()


func _check_centered_button(button: Palette.CenteredIconButton) -> void:
	var icon_pos := button.centered_icon_position()
	var width := button.get_theme_font("font").get_string_size(
		button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, button.get_theme_font_size("font_size")).x
	# 原生 Button 先扣除图标占位，再在剩余宽度中居中文字。
	var reserved := button.icon.get_width() + button.get_theme_constant("h_separation")
	var text_left := floorf((button.size.x + reserved - width) * 0.5)
	var gap := text_left - (icon_pos.x + button.icon.get_width())
	var right_margin := button.size.x - (text_left + width)
	check.call(button.alignment == HORIZONTAL_ALIGNMENT_CENTER and button.icon_alignment == HORIZONTAL_ALIGNMENT_LEFT
		and gap >= 6 and gap <= 8 and absf(right_margin - icon_pos.x) <= 1 and icon_pos == icon_pos.floor(),
		"%s 图文紧邻且整组居中" % button.text)


func _test_waiting_start() -> void:
	var room := {"code": "MAINS", "status": "waiting", "seat": A, "hostSeat": A, "capacity": 2,
		"members": [{"seat": A, "name": "青岚", "connected": true}], "state": null}
	var client := main.get_node("/root/GameClient")
	client.room_changed.emit(room)
	await Pointer.settle(main)
	check.call(main.room_panel.start_button.is_visible_in_tree() and main.room_panel.start_button.disabled, "房主独自在席时禁用开始登山")
	_check_centered_button(main.room_panel.start_button)
	check.call(main.room_panel.start_button.accessibility_description == "至少需要 2 名在线旅者", "独自等候时读出开局人数")
	room.members.append({"seat": B, "name": "白石", "connected": true})
	client.room_changed.emit(room)
	await Pointer.settle(main)
	check.call(not main.room_panel.start_button.disabled, "两名旅者在线时启用开始登山")
	_check_centered_button(main.room_panel.start_button)
	var name := "雪岭远征队在风暴山脊等待最后一人"
	room.capacity = 4
	room.members[1].name = name
	room.members[1].connected = false
	client.room_changed.emit(room)
	await Pointer.settle(main)
	var panel: WaitingRoomPanel = main.room_panel
	var guest = panel.members_row.get_child(1)
	check.call(panel.leave_button.text == "解散远征队" and panel.leave_button.accessibility_description.contains("所有人"),
		"开局前房主能识别解散范围")
	check.call(panel.start_button.disabled and panel._readiness.text == "有旅者暂时掉线，等待重连…"
		and panel.start_button.accessibility_description == panel._readiness.text, "已有两席时只解释重连阻塞")
	check.call(guest.name_label.tooltip_text == name and guest.name_label.accessibility_name == name
		and guest.get_global_rect().encloses(guest.name_label.get_global_rect()) and main.get_global_rect().encloses(panel.get_global_rect()),
		"四个席位中的长名留在卡内，读屏可取得全名")
	room.seat = B
	room.members[1].connected = true
	room.members[0].connected = false
	client.room_changed.emit(room)
	check.call(not panel.start_button.visible and panel.start_button.disabled and panel._readiness.text.contains("掉线")
		and panel.members_row.get_child(0).badge_label.text == "房主掉线"
		and panel.leave_button.text == "离开远征队" and panel.leave_button.accessibility_description.contains("自己的席位"), "来客能看到房主掉线，无法代为开局")
	room.members[0].connected = true
	client.room_changed.emit(room)
	check.call(not panel.start_button.visible and panel._readiness.text == "等待房主开始登山…", "房主回座后提示来客等待开局")
	room.seat = A
	room.members.pop_back()
	client.room_changed.emit(room)
	check.call(guest.name_label.tooltip_text.is_empty() and guest.name_label.accessibility_name == "等待旅者入席…",
		"空席不残留上一名旅者的名字")
	client.room_closed.emit("已关闭")
