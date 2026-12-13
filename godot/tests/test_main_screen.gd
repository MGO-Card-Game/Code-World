extends RefCounted

## 大厅交互与布局，以及对局中的手牌、冒险手记、棋子和阶段页签。

const Lobby = preload("res://scripts/ui/lobby_screen.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const ScrollCardNode = preload("res://scripts/ui/scroll_card.gd")
const Pointer = preload("res://tests/test_battle_pve.gd")
const KINDS := ["plunder", "remoteDice", "might", "guard", "fate", "steadfast", "anywhereDoor",
	"shortRangeTeleportCharm", "heavyStrike", "somersault", "frostNail", "regenerativeTonic", "reverseScale", "bodySwap"]
const A := "player1"
const B := "player2"

var check: Callable
var main: Node
var state: Dictionary
var code := "MAINS"


func _init(check_fn: Callable, scene: Node, fixture: Dictionary) -> void:
	check = check_fn
	main = scene
	state = fixture


func run() -> void:
	await _test_lobby()
	await _test_waiting_start()
	var actions: Array[Dictionary] = []
	var capture := func(action: Dictionary) -> void: actions.append(action)
	main.router.dispatch_callable = capture
	main.roster.dispatch_callable = capture
	await _test_hand_layouts()
	await _test_card_clicks()
	await _test_card_detail()
	_test_journal()
	_test_board_markers()
	await _test_map_tools()
	await _test_map_input(actions)
	await _test_reading_priority()
	await _test_board_fits()
	await _test_map_handoff()
	main.get_node("/root/GameClient").room_closed.emit("已关闭")


func _test_lobby() -> void:
	# 独立大厅只记录操作信号，回车测试无需连接房间服。
	var lobby := Lobby.new()
	lobby.show_dev_tools = false
	main.add_child(lobby)
	check.call(main.status_row.get_children() == [main.status_chip], "左上角只保留连接状态")
	check.call(not lobby.solo_debug_button.visible and lobby.mute_button.is_visible_in_tree(), "隐藏调试入口时仍可操作音效")
	lobby.show_dev_tools = true
	check.call(lobby.solo_debug_button.is_visible_in_tree(), "可显式启用调试入口")

	var requests: Array = []
	var saved: Array[String] = []
	lobby.create_requested.connect(func(nickname: String, capacity: int) -> void: requests.append([nickname, capacity]))
	lobby.join_requested.connect(func(invite: String, nickname: String) -> void: requests.append([invite, nickname]))
	lobby.player_name_saved.connect(func(nickname: String) -> void: saved.append(nickname))
	lobby.set_player_name("青岚")
	check.call(not lobby._settings.visible and not lobby._invite_form.visible and lobby._summary.text.contains("青岚"),
		"默认呈现旅者和人数摘要")
	lobby.create_button.pressed.emit()
	check.call(requests == [["青岚", 4]], "默认设置一键建队")
	lobby.set_busy(true)
	check.call(lobby.create_button.text == "连接中…" and lobby.join_button.text == "加入"
		and lobby.solo_debug_button.text == "单人双席调试", "只标记正在连接的入口")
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
		await _settle()
		var create_pos := lobby.create_button.global_position
		var local_top := lobby.local_button.global_position.y
		var frame := lobby._board.get_global_rect()
		lobby.invite_toggle.pressed.emit()
		await _settle()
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
	lobby.solo_debug_button.pressed.emit()
	lobby.set_busy(true)
	check.call(lobby.solo_debug_button.text == "连接中…" and lobby.create_button.text == "创建远征队"
		and lobby.join_button.text == "加入", "调试连接中只更新调试文案")
	lobby.set_busy(false)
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


func _check_text_shadow(label: Label, offset: int) -> void:
	check.call(label.get_theme_color("font_shadow_color") == Palette.INK
		and label.get_theme_constant("shadow_offset_x") == offset and label.get_theme_constant("shadow_offset_y") == offset
		and label.get_theme_constant("shadow_outline_size") == 0, "%s 使用 %dpx 硬阴影" % [label.name, offset])


func _test_waiting_start() -> void:
	var room := {"code": code, "status": "waiting", "seat": A, "hostSeat": A, "capacity": 2,
		"members": [{"seat": A, "name": "青岚", "connected": true}], "state": null}
	var client := main.get_node("/root/GameClient")
	client.room_changed.emit(room)
	await _settle()
	check.call(main.start_button.is_visible_in_tree() and main.start_button.disabled, "房主独自在席时禁用开始登山")
	_check_centered_button(main.start_button)
	room.members.append({"seat": B, "name": "白石", "connected": true})
	client.room_changed.emit(room)
	await _settle()
	check.call(not main.start_button.disabled, "两名旅者在线时启用开始登山")
	_check_centered_button(main.start_button)
	client.room_closed.emit("已关闭")


func _broadcast(viewer := A) -> void:
	main.get_node("/root/GameClient").room_changed.emit(JSON.parse_string(JSON.stringify({
		"code": code, "seat": viewer, "hostSeat": A, "status": "playing", "state": state})))


func _deal(count: int) -> void:
	state.players[A].scrolls = []
	state.viewerPlayableScrollIds.map = []
	for index in count:
		state.players[A].scrolls.append({"instanceId": "h%d" % index, "kind": KINDS[index]})
	state.lastEvents = []
	_broadcast()


func _settle() -> void:
	for frame in 3:
		await main.get_tree().process_frame


func _cards() -> Array:
	return main.roster.hand_list.get_children().filter(func(node: Node) -> bool: return node is ScrollCardNode)


## 当前页上的卡牌：停在屏幕外的不算。
func _on_page() -> Array:
	var rail: Rect2 = main.roster.hand_list.get_global_rect().grow(1.0)
	return _cards().filter(func(card: Control) -> bool: return rail.encloses(card.get_global_rect()))


## 每张牌没被下一张盖住的宽度。
func _exposed(cards: Array) -> float:
	var narrowest := 999.0
	for index in cards.size() - 1:
		narrowest = minf(narrowest, cards[index + 1].global_position.x - cards[index].global_position.x)
	return narrowest


func _test_hand_layouts() -> void:
	var window: Window = main.get_window()
	var old_size := window.size
	var old_mode := window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.size = Vector2i(960, 540)
	_deal(0)
	await _settle()
	var die: Button = main.router.movement_die
	var die_rect := die.get_global_rect()
	check.call(_cards().is_empty() and main.roster._empty_hand.is_visible_in_tree() and die.is_visible_in_tree(),
		"空手牌保留移动骰与暂无卷轴提示")
	_deal(5)
	await _settle()
	var shown := _on_page()
	check.call(shown.size() == 5 and shown.all(func(card) -> bool: return card.name_label.text == card.card_name)
		and _exposed(shown) == 78.0 and shown[2].get_global_rect().get_center().x == die_rect.get_center().x,
		"五张手牌沿棋盘中线排开，牌间留 6 像素")
	check.call(not main.roster.hand_list.next.is_visible_in_tree(), "no pager for a short hand")
	check.call(die.visible and die.get_global_rect() == die_rect and main.roster._empty_hand == null, "发牌不移动骰子")
	for card: ScrollCardNode in shown:
		check.call(card.face.size == Vector2(72, 92) and card.art.get_rect() == Rect2(4, 4, 64, 64)
			and card.art.texture.get_size() == Vector2(64, 64) and card.category_icon.get_rect() == Rect2(6, 6, 12, 12)
			and not card.back_mark.visible, "square art and corner icon geometry for %s" % card.card_name)
	check.call(shown[0].category_icon.texture == Sprites.scaled("scroll", 12)
		and shown[2].category_icon.texture == Sprites.scaled("sword", 12)
		and shown[3].category_icon.texture == Sprites.scaled("shield", 12)
		and shown[4].category_icon.texture == Sprites.scaled("d6", 12), "map, attack, defense and dual timing have distinct icons")

	_deal(10)
	await _settle()
	check.call(die.visible and die.get_global_rect() == die_rect, "十张手牌不挤动骰子")
	shown = _on_page()
	check.call(shown.size() == 10 and _exposed(shown) >= 55.0 and shown.back().name_label.size == Vector2(64, 18), "十张手牌时每张至少露出 55 像素")
	for index in shown.size() - 1:
		var card: ScrollCardNode = shown[index]
		check.call(card.category_icon.get_global_rect().end.x <= shown[index + 1].global_position.x
			and card.name_label.get_global_rect().end.x <= shown[index + 1].global_position.x
			and card.name_label.text.replace("\n", "") == card.card_name, "stacked name and icon fit the exposed strip of %s" % card.card_name)
	var long_card: ScrollCardNode = shown[7]
	var full_art := long_card.art.get_rect()
	var narrow := _exposed(shown) < 67
	var expected := "短程\n传送\n符" if narrow else "短程传送符"
	check.call(long_card.name_label.text == expected and shown[4].name_label.text == "D20", "长牌名按可用宽度换行，D20 始终完整")
	long_card.mouse_entered.emit()
	check.call(long_card.name_label.text == "短程传送符" and long_card.name_label.get_rect() == Rect2(4, 70, 64, 18)
		and long_card.art.get_rect() == full_art, "hover restores the full name without moving the artwork")
	check.call(long_card.category_icon.get_rect() == Rect2(6, 6, 24, 24)
		and long_card.category_icon.texture == Sprites.scaled("scroll", 24),
		"悬停时地图卷轴角标原样放大到 24px")
	long_card.mouse_exited.emit()
	check.call(long_card.name_label.text == expected and long_card.category_icon.size == Vector2(12, 12)
		and long_card.category_icon.texture == Sprites.scaled("scroll", 12), "leaving restores the compact name and map icon")

	_deal(14)
	await _settle()
	check.call(die.visible and die.get_global_rect() == die_rect, "出现翻页键后骰子仍在原位")
	var rail: Control = main.roster.hand_list
	shown = _on_page()
	check.call(shown.size() == 8 and _cards().size() == 14 and _exposed(shown) >= 62.0, "960 画布翻页时每页八张，每张至少露出 62 像素")
	check.call(rail.next.is_visible_in_tree() and rail.next.text.ends_with("6") and rail.previous.disabled, "pager counts hidden cards")
	_activate_by_tab(rail.next)
	await _settle()
	shown = _on_page()
	check.call(shown.size() == 6 and shown[0].card_name == "痛击" and shown[0].has_focus()
		and rail.previous.text.ends_with("8") and rail.next.disabled, "翻页后焦点移到新页第一张牌")
	_broadcast()
	await _settle()
	check.call(rail.page == 1 and shown[0].has_focus(), "同一席重复广播保留页码和焦点")
	window.size = Vector2i(1280, 720)
	await _settle()
	check.call(not rail.next.visible and rail.page == 0 and _on_page().size() == 14 and shown[0].has_focus(),
		"加宽后合并为一页，不丢失焦点")
	shown.back().grab_focus()
	window.size = Vector2i(960, 540)
	await _settle()
	check.call(rail.page == 1 and shown.back().has_focus() and _on_page().has(shown.back()),
		"缩窄后自动显示聚焦牌所在页")
	for i in 11:
		state.players[B].scrolls.append({"instanceId": "b%d" % i, "kind": "guard"})
	_broadcast(B)
	await _settle()
	check.call(rail.page == 0 and _on_page().size() == 8 and not main.router.card_detail.visible, "下一席从手牌首页开始，不保留上一席的卷轴说明")
	state.players[B].scrolls = []
	_deal(5)
	await _settle()
	check.call(_on_page().size() == 5 and rail.page == 0 and not rail.next.visible, "page resets when the hand shrinks")
	window.size = old_size
	window.content_scale_mode = old_mode
	await _settle()


## 交叠时点哪张露出的部分就该点中哪张。
func _test_card_clicks() -> void:
	for count: int in [5, 10]:
		_deal(count)
		await _settle()
		var cards := _on_page()
		var hits: Array[int] = []
		var listeners: Array[Callable] = []
		for index in cards.size():
			var listener := func() -> void: hits.append(index)
			listeners.append(listener)
			cards[index].pressed.connect(listener)
		for index in cards.size():
			var point: Vector2 = cards[index].global_position + Vector2(12, 40)
			var viewport: Viewport = main.get_viewport()
			var motion := InputEventMouseMotion.new()
			motion.position = point
			viewport.push_input(motion, true)
			for down in [true, false]:
				var press := InputEventMouseButton.new()
				press.position = point
				press.button_index = MOUSE_BUTTON_LEFT
				press.pressed = down
				viewport.push_input(press, true)
			if main.inspect_overlay.visible:
				main._close_inspect()
				await _settle()
		check.call(hits == range(cards.size()), "each exposed strip clicks its own card with %d cards: %s" % [count, hits])
		for index in cards.size():
			cards[index].pressed.disconnect(listeners[index])


func _test_card_detail() -> void:
	_deal(5)
	await _settle()
	var card: Button = _cards()[2]
	var rest := card.get_global_rect()
	card.mouse_entered.emit()
	check.call(main.router.card_detail.visible and main.router.card_detail.text.begins_with("力量卷轴：本次攻击 +3") and not main.router.message.visible, "hovered card explains itself in the dock")
	check.call(card.face.position.y < 0 and card.z_index > 0 and card.get_global_rect() == rest, "face lifts while the click area stays put")
	card.mouse_exited.emit()
	check.call(not main.router.card_detail.visible and main.router.message.visible and card.face.position.y == 0, "leaving restores the narration")
	card.mouse_entered.emit()
	_deal(2)
	check.call(not main.router.card_detail.visible and main.router.message.visible, "detail clears when the hovered card leaves the hand")


func _test_journal() -> void:
	state.history = [{"text": "旧事二"}, {"text": "旧事一"}]
	state.lastEvents = []
	_broadcast()
	var journal: Node = main.roster.journal
	check.call(journal.texts() == ["旧事二", "旧事一"], "journal lists history newest first")
	var next_id: int = main.playback.queue.watermark() + 1
	state.history = [{"text": "结局"}, {"text": "旧事二"}, {"text": "旧事一"}]
	state.lastEvents = [{"id": next_id, "type": "narration", "text": "途中"}]
	_broadcast()
	check.call(journal.texts() == ["旧事二", "旧事一"], "journal does not run ahead of playback")
	main._skip_playback()
	check.call(journal.texts() == ["结局", "旧事二", "旧事一"], "journal catches up after playback")
	state.history = [{"text": "另一席看到的内容"}]
	state.lastEvents = [{"id": next_id + 1, "type": "narration", "text": "换席"}]
	_broadcast(B)
	check.call(journal.texts().is_empty(), "seat change drops the previous seat's lines at once")
	main._skip_playback()
	check.call(journal.texts() == ["另一席看到的内容"], "new seat gets its own history")
	code = "MAIN2"
	state.history = []
	state.lastEvents = []
	_broadcast()
	check.call(journal.texts().is_empty(), "new room starts an empty journal")
	var original_turn: int = state.turn
	state.turn = 123
	state.history = [{"text":"旅者受沼泽影响，本回合无法移动。"}, {"text":"经过营地。"}, {"text":"轮到青岚行动。"}]
	_broadcast()
	_broadcast()
	check.call(journal.texts() == ["第 123 回合 · 旅者受沼泽影响，本回合无法移动。","经过营地。","第 122 回合 · 轮到青岚行动。"],
		"跳过移动仍交接回合，重复广播不重复编号")
	state.history = []
	for i in 12:
		state.history.append({"text":"第 %d 次掷骰" % i})
	_broadcast()
	check.call(journal._title.text.contains("第 123 回合") and journal.texts().size() == 12,
		"开场记录滚出手记后仍可查看回合号，不挤掉本席历史")
	state.turn = original_turn
	state.history = []
	_broadcast()


func _test_map_tools() -> void:
	state.phase = {"kind": "awaitingRoll"}
	_deal(5)
	await _settle()
	var board: Node = main.board
	var journal: Control = main.roster.journal
	var a: Control = main.roster._cards[A]
	var b: Control = main.roster._cards[B]
	check.call(a.position.x == 10 and b.position.x == 12 and a.position.y > b.position.y, "两位旅者分居左下、左上")
	var die: Button = main.router.movement_die
	check.call(die.is_visible_in_tree() and not board.summary.visible and not main.router.info.visible, "轮到本席时只在中央显示移动骰")
	Pointer.click_button(main.journal_toggle)
	await _settle()
	check.call(journal.is_visible_in_tree() and not board.summary.visible and not die.visible and board._tile_buttons[0].visible, "手记占用中央时仍能看到门格")
	Pointer.click_button(main.region_title)
	await _settle()
	check.call(not journal.visible and board.region_tabs.is_visible_in_tree() and not board.summary.visible and not die.visible, "地区选择和手记共用中心区域")
	Pointer.click_button(board.region_tabs.get_child(1))
	await _settle()
	check.call(not board.region_tabs.visible and board._tile_buttons[0].is_visible_in_tree() and board.summary.visible and not die.visible
		and board._region_id == "mountainside" and main.region_title.text == "山腰", "点击地区切换环路和标题")
	Pointer.click_button(main.region_next)
	await _settle()
	check.call(board._region_id == "foothill" and die.visible, "回到自己所在地区后恢复骰子")
	Pointer.click_button(main.region_prev)
	await _settle()
	check.call(board._region_id == "mountainside", "上一地区可绕到最后一个地区")
	Pointer.click_button(main.region_next)
	Pointer.click_button(main.journal_toggle)
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	main.get_viewport().push_input(esc, true)
	check.call(not journal.visible and die.visible and not board.summary.visible, "Esc 收起手记并恢复移动骰")
	var first: ScrollCardNode = _cards().front()
	first.mouse_entered.emit()
	check.call(main.router.card_detail.is_visible_in_tree() and not board.summary.visible and not die.visible and board._tile_buttons[0].visible, "卷轴详情暂时替换移动骰")
	first.mouse_exited.emit()
	check.call(die.visible and not main.router.info.visible, "离开手牌后中央恢复移动骰")


func _key(keycode: Key) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = keycode
		event.pressed = down
		main.get_viewport().push_input(event, true)


## 走真实的 Tab 顺序，不能用 grab_focus 跳过被手牌说明隐藏的控件。
func _activate_by_tab(button: Button) -> void:
	for step in 40:
		if button.has_focus():
			_key(KEY_ENTER)
			return
		_key(KEY_TAB)
	check.call(false, "Tab 无法到达 %s" % button.get_path())


func _test_map_input(actions: Array[Dictionary]) -> void:
	Pointer._hover_at(main.get_viewport(), Vector2(240, 260))
	# 预览灵活行动会走实际环路，补全原本只展示门与营地的山脚地图。
	for i in range(2, 32):
		state.map.tiles.insert(i, {"id":i, "region":"foothill", "type":"event", "label":"岔路奇遇"})
	_deal(10)
	state.viewerPlayableScrollIds.map = ["h0", "h1"]
	_broadcast()
	await _settle()
	actions.clear()
	_activate_by_tab(main.playback_speed)
	check.call(main.playback_speed.text == "2×" and main.playback_speed.accessibility_name.contains("2×")
		and main.playback_speed.accessibility_description.contains("1×") and actions.is_empty(),
		"Tab 和回车切换倍速，读屏可区分当前和下一档，不提交行动")
	_key(KEY_ENTER)
	check.call(main.playback_speed.text == "1×" and actions.is_empty(), "同一焦点可切回 1×")
	_activate_by_tab(main.region_next)
	check.call(main.board.is_preview() and main.board.summary.visible, "键盘切换到地区预览")
	_activate_by_tab(main.region_prev)
	check.call(not main.board.is_preview(), "键盘切回自己的地区")
	_activate_by_tab(main.board._tile_buttons[0])
	check.call(main.inspect_overlay.visible and main.inspect_overlay.title.text == "山匪头目"
		and not main.playback_speed.visible, "键盘聚焦守关门查看情报，详情页不留外层倍速焦点")
	_key(KEY_ESCAPE)
	check.call(not main.overlay_host.visible, "Esc 关闭情报")
	_activate_by_tab(main.roster._cards[A])
	check.call(main.roster.info_card.visible and not main.inspect_overlay.visible, "第一次按回车展开旅者信息")
	_activate_by_tab(main.roster.info_card)
	check.call(main.inspect_overlay.visible and main.inspect_overlay.title.text == state.players[A].name, "键盘查看旅者档案")
	_key(KEY_ESCAPE)
	actions.clear()
	_activate_by_tab(main.router.movement_die)
	check.call(actions == [{"type": "rollMovement"}], "十张手牌时 Tab 仍可掷骰")
	var cards := _on_page()
	check.call(cards[0].face.modulate == Color.WHITE and cards[2].face.modulate == Palette.CARD_UNUSABLE_TINT,
		"可用卷轴保持原色，战斗卷轴变暗")
	actions.clear()
	_activate_by_tab(cards[0])
	check.call(actions == [{"type": "useMapScroll", "instanceId": "h0"}] and main.router.card_detail.visible,
		"键盘聚焦显示卷轴说明并可直接使用")
	_activate_by_tab(cards[1])
	await _settle()
	check.call(cards[1]._selection_outline.is_visible_in_tree() and main.board.movement_picker.visible
		and main.board.movement_picker.targets.size() == 6 and not main.inspect_overlay.visible, "灵活行动在地图上选择六个可达落点")
	_key(KEY_ESCAPE)
	actions.clear()
	Pointer._click_at(main.get_viewport(), cards[0].global_position + Vector2(12, 40))
	check.call(actions == [{"type": "useMapScroll", "instanceId": "h0"}], "鼠标可点击叠牌露出部分直接出牌")
	state.phase = {"kind": "turnComplete"}
	_broadcast()
	await _settle()
	actions.clear()
	_activate_by_tab(main.router.end_turn)
	Pointer.click_button(main.router.end_turn)
	check.call(actions == [{"type": "endTurn"}, {"type": "endTurn"}], "键盘与鼠标各提交一次结束回合")


func _test_reading_priority() -> void:
	var journal: Control = main.roster.journal
	var event: Control = main.map_event_overlay
	Pointer.click_button(main.journal_toggle)
	state.phase = {"kind": "encounterChoice", "choice": {"challengerId": A, "tileIndex": 1, "opponentIds": [B]}}
	_broadcast()
	await _settle()
	var card: Button = _cards().front()
	card.mouse_entered.emit()
	check.call(not journal.visible and main.router.choices.is_visible_in_tree() and main.router.guidance.is_visible_in_tree()
		and not main.router.card_detail.visible and main.journal_toggle.disabled, "相遇选项取代手记，悬停卷轴不遮挡问题")
	card.mouse_exited.emit()
	var choice: Dictionary = state.phase
	state.phase = {"kind": "awaitingRoll"}
	_broadcast()
	Pointer.click_button(main.roster._cards[A])
	Pointer.click_button(main.roster.info_card)
	check.call(main.inspect_overlay.is_visible_in_tree(), "收到新选择前正在查看档案")
	state.phase = choice
	_broadcast()
	check.call(not main.overlay_host.visible and main.router.choices.is_visible_in_tree(), "新选择不会被已打开的旅者档案遮住")
	state.phase = {"kind": "awaitingRoll"}
	_broadcast()
	Pointer.click_button(main.journal_toggle)
	state.phase = {"kind": "mapEventNotice", "notice": {"playerId": A, "kind": "hotSpring", "lines": [{"text": "发现温泉"}]}}
	_broadcast()
	await _settle()
	check.call(event.is_visible_in_tree() and not journal.visible, "新事件弹窗收起手记")
	Pointer.click_button(event.minimize)
	await _settle()
	Pointer.click_button(main.journal_toggle)
	check.call(journal.visible and main.router.restore.is_visible_in_tree(), "阅读手记时仍可恢复隐藏事件")
	Pointer.click_button(main.router.restore)
	check.call(event.is_visible_in_tree() and not journal.visible, "恢复事件后不残留手记")
	state.phase = {"kind": "awaitingRoll"}
	state.history = [{"text": "甲席记录"}]
	_broadcast()
	Pointer.click_button(main.journal_toggle)
	check.call(journal.visible, "切席前正在阅读")
	state.history = [{"text": "乙席记录"}]
	_broadcast(B)
	check.call(not journal.visible and journal.texts() == ["乙席记录"] and not main.router.restore.visible, "切席收起手记并清空前一席内容和恢复入口")
	_broadcast()


## 4 人局、不同阶段下，整圈 32 格互不重叠，玩家点击区域不会挤进手牌或地图。
func _test_board_fits() -> void:
	state.map.tiles = []
	for index in 32:
		state.map.tiles.append({"id": index, "region": "foothill", "type": "event", "label": "岔路奇遇"})
	state.map.tiles[0].type = "gate"
	state.map.tiles[1].type = "start"
	state.map.regions[0].name = "山脚荒径"
	await _test_crowded_layout()
	for extra: String in ["player3", "player4"]:
		var player: Dictionary = state.players[B].duplicate(true)
		player.id = extra
		state.players[extra] = player
		state.turnOrder.append(extra)
		state.playerDerived[extra] = state.playerDerived[B].duplicate(true)
		await _test_crowded_layout()
		if extra == "player3":
			_deal(5)
			await _settle()
			check.call(main.roster._cards.size() == 3 and main.roster._cards[extra].position.x > main.roster._cards[B].position.x,
				"三人局两位对手在左上角并排")
	var encounter := {"kind": "encounterDecision", "encounter": {"tileIndex": 1, "aPlayerId": A, "bPlayerId": B,
		"choiceA": {"status": "pending"}, "choiceB": {"status": "pending"}}}
	for phase: Dictionary in [{"kind": "awaitingRoll"}, {"kind": "turnComplete"}, encounter]:
		state.phase = phase
		_deal(10)
		await _settle()
		if phase.kind == "awaitingRoll":
			var die: Button = main.router.movement_die
			check.call(die.icon.get_size() == Vector2(60, 60) and die.icon_alignment == HORIZONTAL_ALIGNMENT_CENTER
				and die.text.is_empty() and die.tooltip_text.is_empty() and die.get_theme_stylebox("normal") is StyleBoxEmpty
				and main.router.roll_glow.is_visible_in_tree() and main.router._pulse.is_running(), "骰面周围只显示闪烁金边，不显示文案和提示框")
			_check_text_shadow(main.router.guidance, 2)
			check.call(main.board._tile_buttons[0].get_node("Art").mouse_filter == Control.MOUSE_FILTER_IGNORE
				and main.router.message.get_theme_color("font_shadow_color").a == 0.0, "路点图标不拦截悬停，正文保持平涂")
		var board: Control = main.board
		var tiles: Array = board.camera.get_children().filter(func(node: Node) -> bool: return node.get_class() == "Button" and node.has_node("Art"))
		var clashes := 0
		for i in tiles.size():
			for j in range(i + 1, tiles.size()):
				clashes += int(tiles[i].get_rect().intersects(tiles[j].get_rect()))
		check.call(board._tile_buttons[0].visible and board.summary.visible == (phase.kind == "turnComplete")
			and main.router.movement_die.visible == (phase.kind == "awaitingRoll") and main.router.end_turn.visible == (phase.kind == "turnComplete")
			and main.router.choices.is_visible_in_tree() == (phase.kind == "encounterDecision"), "中央交互不影响守关门 " + phase.kind)
		var inside := tiles.all(func(tile: Control) -> bool: return Rect2(Vector2.ZERO, board.size).encloses(tile.get_rect()))
		check.call(tiles.size() == 32 and clashes == 0 and board.camera.get_child_count() == 32 and inside,
			"full ring fits without overlap in %s: %d tiles, %d clashes" % [phase.kind, tiles.size(), clashes])
		var area: Rect2 = main.game_panel.get_parent().get_global_rect().grow(0.5)
		check.call(area.encloses(main.game_panel.get_global_rect()), "game screen keeps its height in " + phase.kind)


func _fits_text(label: Label) -> bool:
	return label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x <= label.size.x


func _separate(controls: Array) -> bool:
	for i in controls.size():
		var box: Rect2 = controls[i].get_global_rect()
		for j in range(i + 1, controls.size()):
			if box.intersects(controls[j].get_global_rect()):
				return false
	return true


func _test_crowded_layout() -> void:
	var previous := state
	state = state.duplicate(true)
	var count: int = state.turnOrder.size()
	state.turn = 123
	state.unavailablePlayerIds = [B]
	state.canOpenBossGate = true
	for i in count:
		var player: Dictionary = state.players[state.turnOrder[i]]
		player.name = "青赤碧紫"[i] + "山".repeat(15)
		player.position = 0
		player.hp = 1
		player.baseAttack = 123
		player.baseDefense = 456
		player.gold = [999999, 999, 9999, 99999][i]
	_deal(10)
	main._on_status_changed("offline")
	await _settle()
	var controls := [main.game_room_code, main.game_connection, main.region_prev,
		main.region_title, main.region_next, main.journal_toggle, main.game_menu, main.playback_speed,
		main.roster.hand_list, main.router.boss_gate, main.router.movement_die,
		main.board_controls.locate, main.board_controls.view_toggle]
	check.call(main.game_room_code.text.contains(code) and main.game_connection.is_visible_in_tree()
		and _fits_text(main.game_connection) and _fits_text(main.game_room_code)
		and not main.board_controls.has_node("Turn") and main.game_menu.accessibility_name == "菜单" and not main.room_leave.visible,
		"%d 人局断线提示、房间号和菜单图标均可用，顶栏不显示回合与昵称" % count)
	for id: String in state.turnOrder:
		var card: Control = main.roster._cards[id]
		var parts := [card.hp_bar]
		if id == A:
			parts.append_array([card.name_label, card.progress_icons, card.attack_value, card.defense_value, card.gold_value])
		check.call(card.hp_bar.large == (id == A) and card.name_label.is_visible_in_tree() == (id == A)
			and card.accessibility_name.begins_with("本席") == (id == A) and card.name_label.clip_text
			and card.tooltip_text.contains(state.players[id].name) and card.tooltip_text.contains("掉线") == (id == B)
			and card.hp_text.text == "1/18" and card.attack_value.text == "123" and card.defense_value.text == "456"
			and card.gold_value.text == str(state.players[id].gold) and _separate(parts)
			and parts.all(func(part: Control) -> bool: return card.get_global_rect().encloses(part.get_global_rect())),
			"%d 人局头像布局和状态，完整昵称、掉线、生命和属性可读 %s" % [count, id])
		controls.append(card)
		# 两人并排时两个棋子的透明边缘允许重叠 4px。
		if count > 2:
			controls.append(main.board._tile_buttons[0].get_node(id))
	check.call(_on_page().size() == 10 and main.router.boss_gate.is_visible_in_tree()
		and _separate(controls + main.board._tile_buttons), "%d 人同在门口，十张手牌、全部操作和 32 路点互不遮挡" % count)
	Pointer.click_button(main.board_controls.view_toggle)
	await _settle()
	controls.append_array(main.board_controls.view_tools.get_children())
	check.call(main.board_controls.zoom_in.is_visible_in_tree() and _separate(controls + main.board._tile_buttons),
		"断线提示不挤占缩放操作")
	main._on_status_changed("online")
	await _settle()
	controls.erase(main.game_connection)
	check.call(main.board_controls.zoom_in.is_visible_in_tree() and _separate(controls + main.board._tile_buttons),
		"%d 人局恢复连接时缩放、总览、定位和专注按钮不挡原有操作" % count)
	main._on_status_changed(main.get_node("/root/GameClient").status)
	Pointer.click_button(main.board_controls.view_toggle)
	state = previous


func _test_map_handoff() -> void:
	var window: Window = main.get_window()
	var previous_size := window.size
	var previous_mode := window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	state.phase = {"kind":"awaitingRoll"}
	state.activePlayerId = A
	state.players[B].hp = 4
	state.players[B].name = "测试很长的旅者名称是否越过头像或遮挡操作区"
	_deal(10)
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = canvas
		await _settle()
		var board: Control = main.board
		var controls: Array[Control] = [main.roster.hand_list, main.router.movement_die, main.router.end_turn, main.region_title,
			main.journal_toggle, main.game_menu, main.playback_speed, main.board_controls.view_toggle, main.board_controls.locate]
		var cards := _on_page()
		var span: Rect2 = cards.front().get_global_rect().merge(cards.back().get_global_rect())
		var rail: Rect2 = main.roster.hand_list.get_global_rect()
		check.call(main.router.movement_die.get_rect().get_center().distance_to(board.size * Vector2(0.5, 0.46)) < 1
			and rail.size.x == canvas.x - 392 and cards.size() == 10 and rail.encloses(span)
			and ((canvas.x == 960 and _exposed(cards) >= 55 and span.size.x == rail.size.x)
				or (canvas.x > 960 and _exposed(cards) == 78
					and span.position.x == maxf(rail.position.x, (board.size.x - span.size.x) * 0.5))),
			"移动骰保持居中，十张手牌在最小画布用足空间，宽屏完全铺开 %s" % canvas)
		var ok := Vector2i(board.size) == canvas
		for index in 4:
			var card: Control = main.roster._cards[state.turnOrder[index]]
			var origin := Vector2(10, canvas.y - 96) if index == 0 else Vector2(12 + (index - 1) * 68, 4)
			ok = ok and card.global_position == origin and card.size == (Vector2(210, 88) if index == 0 else Vector2(68, 68))
			controls.append(card)
		for i in controls.size():
			var box := controls[i].get_global_rect()
			ok = ok and board.get_global_rect().encloses(box)
			for j in range(i + 1, controls.size()):
				ok = ok and not box.intersects(controls[j].get_global_rect())
			for tile: Control in board._tile_buttons:
				ok = ok and not box.intersects(tile.get_global_rect())
		check.call(ok, "地图铺满画布，头像、手牌、骰子和路点互不遮挡 %s" % canvas)

	window.size = Vector2i(960, 540)
	await _settle()
	var board: Control = main.board
	var clear := true
	for i in 32:
		var station := Rect2(board._pawn_points[i] - Vector2(22, 22), Vector2(44, 44))
		for j in 32:
			clear = clear and not station.intersects(board._tile_buttons[j].get_rect())
			if i != j:
				clear = clear and not station.intersects(Rect2(board._pawn_points[j] - Vector2(22, 22), Vector2(44, 44)))
	check.call(clear, "所有转角及直线路段的站位均避开格子和相邻旅者")
	var camp: Button = board._tile_buttons[1]
	var positions := {}
	for id: String in state.turnOrder:
		var card: Control = main.roster._cards[id]
		positions[id] = card.get_global_rect()
		check.call(camp.has_node(id) and not camp.get_node(id).get_global_rect().intersects(camp.get_global_rect()), "同格站位 " + id)
	state.activePlayerId = B
	_broadcast(A)
	await main.get_tree().create_timer(0.31).timeout
	for id: String in state.turnOrder:
		var card: Control = main.roster._cards[id]
		check.call(card.get_global_rect() == positions[id] and card.hp_bar.active == (id == B)
			and is_equal_approx(card.hp_bar.emphasis, 1.0 if id == B else 0.0), "联机换回合不移动玩家，金圈只跟随当前玩家 " + id)
	_broadcast(B)
	await _settle()
	check.call(main.roster._cards[B].get_global_rect() == positions[A] and main.roster._cards[A].get_global_rect() == positions[B]
		and main.roster._hand_owner == B, "换席后左下角和手牌同时交给新席")
	check.call(main.roster._cards[B].hp_text.text == "4/18" and board._tile_buttons[1].get_node(B).active, "残血数字和行动棋子与回合一致")
	window.size = previous_size
	window.content_scale_mode = previous_mode
	await _settle()


func _test_board_markers() -> void:
	state.players[A].position = 1
	state.players[B].position = 1
	state.activePlayerId = A
	state.lastEvents = []
	_broadcast()
	main.board.region_tabs.get_child(0).pressed.emit()
	var camp: Button = main.board.camera.get_child(1)
	var mine := camp.get_node(A) as TextureRect
	var theirs := camp.get_node(B) as TextureRect
	check.call(mine.active and not theirs.active, "only the active pawn is marked")
	check.call(absf(mine.position.x - theirs.position.x) >= 17.0 and not mine.get_global_rect().intersects(camp.get_global_rect())
		and not theirs.get_global_rect().intersects(camp.get_global_rect()), "shared tile spreads pawns inside the ring and clears the tile")
	check.call(mine.texture != theirs.texture, "pawns wear their own player colour")
	check.call(main.board.region_tabs.get_child(0).travelers.get_child_count() == 2 and main.board.region_tabs.get_child(1).travelers.get_child_count() == 0, "stage tabs show who is there")
