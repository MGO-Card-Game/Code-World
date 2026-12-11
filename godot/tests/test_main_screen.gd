extends RefCounted

## 大厅交互与布局，以及对局中的手牌、冒险手记、棋子和阶段页签。

const Lobby = preload("res://scripts/ui/lobby_screen.gd")
const Palette = preload("res://scripts/ui/ui_theme.gd")
const Sprites = preload("res://scripts/ui/pixel_sprites.gd")
const ScrollCardNode = preload("res://scripts/ui/scroll_card.gd")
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
	await _test_board_fits()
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
	_deal(5)
	await _settle()
	var shown := _on_page()
	check.call(shown.size() == 5 and shown.all(func(card) -> bool: return card.name_label.text == card.card_name)
		and _exposed(shown) == 64.0, "five cards keep single-line names with a slight overlap")
	check.call(not main.roster.hand_list.next.is_visible_in_tree(), "no pager for a short hand")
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
	shown = _on_page()
	check.call(shown.size() == 10 and _exposed(shown) >= 34.0 and shown.back().name_label.size == Vector2(64, 18), "ten cards keep the last face fully exposed")
	for index in shown.size() - 1:
		var card: ScrollCardNode = shown[index]
		check.call(card.category_icon.get_global_rect().end.x <= shown[index + 1].global_position.x
			and card.name_label.get_global_rect().end.x <= shown[index + 1].global_position.x
			and card.name_label.text.replace("\n", "") == card.card_name, "stacked name and icon fit the exposed strip of %s" % card.card_name)
	var long_card: ScrollCardNode = shown[7]
	var full_art := long_card.art.get_rect()
	check.call(long_card.name_label.text == "短程\n传送\n符" and shown[4].name_label.text == "D20", "five Chinese characters wrap without splitting D20")
	long_card.mouse_entered.emit()
	check.call(long_card.name_label.text == "短程传送符" and long_card.name_label.get_rect() == Rect2(4, 70, 64, 18)
		and long_card.art.get_rect() == full_art, "hover restores the full name without moving the artwork")
	long_card.mouse_exited.emit()
	check.call(long_card.name_label.text.count("\n") == 2, "leaving restores the compact name")

	_deal(14)
	await _settle()
	var rail: Control = main.roster.hand_list
	shown = _on_page()
	check.call(shown.size() == 8 and _cards().size() == 14 and _exposed(shown) >= 30.0, "long hand pages by eight")
	check.call(rail.next.is_visible_in_tree() and rail.next.text.ends_with("6") and rail.previous.disabled, "pager counts hidden cards")
	rail.next.pressed.emit()
	await _settle()
	shown = _on_page()
	check.call(shown.size() == 6 and shown[0].card_name == "heavyStrike".replace("heavyStrike", "痛击") and rail.previous.text.ends_with("8") and rail.next.disabled, "second page shows the rest")
	_deal(5)
	await _settle()
	check.call(_on_page().size() == 5 and rail.page == 0 and not rail.next.visible, "page resets when the hand shrinks")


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


## 在最小画布、4 人局、底栏各种状态下，整圈 32 格互不重叠，对局区不超出分给它的高度。
func _test_board_fits() -> void:
	state.map.tiles = []
	for index in 32:
		state.map.tiles.append({"id": index, "region": "foothill", "type": "event", "label": "岔路奇遇"})
	for extra: String in ["player3", "player4"]:
		var player: Dictionary = state.players[B].duplicate(true)
		player.id = extra
		state.players[extra] = player
		state.turnOrder.append(extra)
		state.playerDerived[extra] = state.playerDerived[B].duplicate(true)
	var encounter := {"kind": "encounterDecision", "encounter": {"tileIndex": 1, "aPlayerId": A, "bPlayerId": B,
		"choiceA": {"status": "pending"}, "choiceB": {"status": "pending"}}}
	for phase: Dictionary in [{"kind": "awaitingRoll"}, {"kind": "turnComplete"}, encounter]:
		state.phase = phase
		_deal(10)
		await _settle()
		if phase.kind == "awaitingRoll":
			_check_centered_button(main.router.primary_action)
			var caption: Label = main.router.primary_action.get_node("Caption")
			_check_text_shadow(caption, 2)
			_check_text_shadow(main.router.guidance, 2)
			_check_text_shadow(main.board._tile_buttons[0].get_node("Caption"), 1)
			check.call(caption.mouse_filter == Control.MOUSE_FILTER_IGNORE
				and main.router.message.get_theme_color("font_shadow_color").a == 0.0, "文字不拦截掷骰点击，正文保持平涂")
		var board: Control = main.board
		var tiles: Array = board.get_children().filter(func(node: Node) -> bool: return node.get_class() == "Button" and node.has_node("Art"))
		var clashes := 0
		for i in tiles.size():
			for j in range(i + 1, tiles.size()):
				clashes += int(tiles[i].get_rect().intersects(tiles[j].get_rect()))
		var boss: Control = board._boss_button
		var covered := tiles.filter(func(tile: Control) -> bool: return tile.get_rect().intersects(boss.get_rect()))
		var inside := tiles.all(func(tile: Control) -> bool: return Rect2(Vector2.ZERO, board.size).encloses(tile.get_rect()))
		check.call(tiles.size() == 32 and clashes == 0 and covered.is_empty() and inside,
			"full ring fits without overlap in %s: %d tiles, %d clashes, %d under boss card" % [phase.kind, tiles.size(), clashes, covered.size()])
		var area: Rect2 = main.game_panel.get_parent().get_global_rect().grow(0.5)
		check.call(area.encloses(main.game_panel.get_global_rect()), "game screen keeps its height in " + phase.kind)


func _test_board_markers() -> void:
	state.players[A].position = 1
	state.players[B].position = 1
	state.activePlayerId = A
	state.lastEvents = []
	_broadcast()
	main.board.region_tabs.get_child(0).pressed.emit()
	var camp: Button = main.board.get_child(1)
	var mine := camp.get_node(A) as TextureRect
	var theirs := camp.get_node(B) as TextureRect
	check.call(mine.active and not theirs.active, "only the active pawn is marked")
	check.call(absf(mine.position.x - theirs.position.x) >= 17.0 and mine.position.y < 0, "shared tile spreads pawns above the label")
	check.call(mine.texture != theirs.texture, "pawns wear their own player colour")
	check.call(main.board.region_tabs.get_child(0).travelers.get_child_count() == 2 and main.board.region_tabs.get_child(1).travelers.get_child_count() == 0, "stage tabs show who is there")
