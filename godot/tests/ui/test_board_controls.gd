extends "res://tests/support/client_scene_case.gd"

## 实际投递指针事件，避免只检查坐标计算、漏掉遮挡和按钮松开时的误触。
const Board = preload("res://scripts/client/ui/board/mountain_board.gd")
const Controls = preload("res://scripts/client/ui/board/board_controls.gd")
const Sim = preload("res://tests/support/room_simulation.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")

var board: Board
var tools: Controls


func _init(check_fn: Callable, scene: Node, game_client: Client) -> void:
	super(check_fn, scene, game_client)
	board = main.board
	tools = main.board_controls


func _mouse(point: Vector2, button: MouseButton, down: bool) -> void:
	var event := InputEventMouseButton.new()
	event.position = point
	event.global_position = point
	event.button_index = button
	event.pressed = down
	window.push_input(event, true)


func _wheel(point: Vector2, button: MouseButton = MOUSE_BUTTON_WHEEL_UP) -> void:
	Pointer.hover_at(window, point)
	_mouse(point, button, true)
	_mouse(point, button, false)


func _drag(point: Vector2, offset: Vector2) -> void:
	Pointer.hover_at(window, point)
	_mouse(point, MOUSE_BUTTON_LEFT, true)
	var event := InputEventMouseMotion.new()
	event.position = point + offset
	event.global_position = event.position
	event.relative = offset
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	window.push_input(event, true)
	_mouse(event.position, MOUSE_BUTTON_LEFT, false)


func run() -> void:
	var old_size := window.size
	var old_mode := window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = canvas
		await _settle()
		client.start_local_game(52)
		main._skip_playback()
		var state := client._local_host._game._state
		state.players[client.room.seat].scrolls = [{"kind":"guard", "instanceId":"guard"}, {"kind":"might", "instanceId":"might"}]
		client._publish_local_room()
		await _settle()
		var resolution := "%dx%d" % [canvas.x, canvas.y]
		check.call(Vector2i(board.size) == canvas and tools.view_toggle.is_visible_in_tree(), "棋盘填满画布 " + resolution)
		_test_header(resolution)
		await _shot("overview-" + resolution)
		for region: Dictionary in state.map.regions:
			await _test_region(region.id, resolution)
			Pointer.click_button(main.board_controls.region_next)
		await _test_actions(resolution)
		main._on_leave_room()
		await _test_party(resolution)
		await _test_movement_dice(resolution)
	window.size = old_size
	window.content_scale_mode = old_mode
	await _settle()


func _test_header(resolution: String) -> void:
	var buttons: Array[Button] = [main.board_controls.region_prev, main.board_controls.region_next, tools.locate, main.board_controls.journal, tools.view_toggle, main.game_menu]
	var icons := {}
	var single_row := true
	var center: Vector2 = main.board_controls.region_title.get_global_rect().get_center()
	for button: Button in buttons:
		var box := button.get_global_rect()
		single_row = (single_row and button.is_visible_in_tree() and box.get_center().y == center.y
			and box.size.x >= 28 and box.size.y >= 32 and button.text.is_empty() and button.icon != null
			and not button.tooltip_text.is_empty() and not button.accessibility_name.is_empty())
		icons[button.icon] = true
	check.call(single_row and icons.size() == buttons.size() and center.x == board.size.x * 0.5,
		"地区名居中，切区箭头和右侧四个图标同排且有悬停和读屏说明 " + resolution)
	var speed: Button = main.playback_speed
	check.call(not tools.view_tools.visible and not main.room_actions.visible and speed.is_visible_in_tree()
		and tools.locate.global_position.x >= board.size.x - 218 and main.game_menu.get_global_rect().end.x + 8 <= speed.global_position.x
		and speed.get_global_rect().end.x <= board.size.x - 12 and speed.get_global_rect().get_center().y == center.y
		and speed.accessibility_name.contains("1×") and speed.tooltip_text.contains("2×"),
		"右上角四个工具和全局倍速不重叠 " + resolution)
	check.call(not tools.has_node("Turn") and not main.game_room_code.visible and main.game_room_code.text.is_empty()
		and not main.game_connection.visible and main.game_menu.accessibility_name == "菜单",
		"本机顶栏不显示回合、昵称和本机席位 " + resolution)
	check.call(main.roster.journal.texts().front().begins_with("第 1 回合 · 开局掷骰 · ")
		and not client.room.state.message.text.contains("第 1 回合"), "开局回合号只写入手记 " + resolution)


func _test_region(region: String, resolution: String) -> void:
	var label := region + " " + resolution
	var camera := board.camera
	var die: Button = main.router.movement_die
	var hand: Control = main.roster.hand_list
	var fixed := [die.get_global_rect(), hand.get_global_rect(), main.board_controls.region_title.get_global_rect()]
	check.call(board._region_id == region and camera.zoom == 1 and camera.position == Vector2.ZERO,
		"切换地区从完整环路开始 " + label)
	Pointer.click_button(tools.view_toggle)
	await _settle()
	check.call(tools.view_tools.visible and tools.zoom_out.disabled and tools.get_node("View").get_child_count() == 4,
		"视角按钮展开缩放、总览与专注 " + label)
	Pointer.click_button(tools.zoom_in)
	await _settle()
	var gate := board._tile_buttons[0]
	check.call(camera.zoom == 2 and gate.get_global_rect().size == Board.TILE_SIZE * 2
		and camera.position == camera.position.round() and tools.zoom_in.tooltip_text.contains("2×"), "整数放大并在提示里显示倍率 " + label)
	check.call(fixed == [die.get_global_rect(), hand.get_global_rect(), main.board_controls.region_title.get_global_rect()]
		and die.is_visible_in_tree() == (region == "foothill") and hand.is_visible_in_tree(),
		"固定手牌、标题与行动区域，预览时隐藏投骰 " + label)
	if region == "foothill":
		var pawn: Control = board._tile_buttons[1].get_node(client.room.seat)
		check.call(board.get_global_rect().encloses(pawn.get_global_rect()) and not pawn.get_global_rect().intersects(die.get_global_rect()),
			"定位后棋子完整可见且避开投骰 " + label)
	check.call(board.get_global_rect().encloses(gate.get_global_rect()), "放大后守关门可见 " + label)
	await _shot(region + "-zoom-" + resolution)
	var before := camera.position
	_drag(gate.get_global_rect().get_center(), Vector2(-18, -11))
	await _settle()
	check.call(camera.position == before - Vector2(18, 11) and not main.inspect_overlay.visible and not camera.dragging,
		"从守关门拖动并在门上松开不会误点 " + label)
	Pointer.click_button(gate)
	await _settle()
	check.call(main.inspect_overlay.is_visible_in_tree() and main.inspect_overlay.portrait.texture == Board.Sprites.boss(board._selected_region().bossEnemyId)
		and not tools.view_tools.visible, "平移后守关门命中正确，点击外部收起视角菜单 " + label)
	if main.inspect_overlay.visible:
		_wheel(board.size * 0.5)
		check.call(camera.zoom == 2, "查看情报的滚轮不穿透 " + label)
		Pointer.click_button(main.inspect_overlay.close_button)
		await _settle()
	var anchor := gate.get_global_rect().get_center()
	_wheel(anchor)
	check.call(camera.zoom == 3 and tools.zoom_in.disabled and gate.get_global_rect().get_center() == anchor,
		"从路点滚轮缩放以指针为中心 " + label)
	_wheel(anchor, MOUSE_BUTTON_WHEEL_DOWN)
	check.call(camera.zoom == 2 and gate.get_global_rect().get_center() == anchor, "反向滚动精确复位 " + label)
	Pointer.click_button(tools.view_toggle)
	await _settle()
	Pointer.click_button(tools.zoom_out)
	check.call(camera.zoom == 1 and camera.position == Vector2.ZERO, "缩小按钮返回整圈 " + label)
	Pointer.click_button(tools.view_toggle)
	var ground := board.size * Vector2(0.37, 0.56)
	_wheel(ground)
	check.call(camera.zoom == 2 and camera.position == -ground.round(), "空地滚轮按指针放大 " + label)
	_drag(ground, -board.size * 3)
	await _settle()
	check.call(camera.position == -board.size and not camera.dragging, "拖过远端时不露出地图之外的区域 " + label)
	_drag(ground, board.size * 3)
	await _settle()
	check.call(camera.position == Vector2.ZERO and not camera.dragging, "反向拖回起点并释放鼠标 " + label)
	Pointer.click_button(tools.view_toggle)
	await _settle()
	Pointer.click_button(tools.overview)
	check.call(camera.zoom == 1 and camera.position == Vector2.ZERO and tools.zoom_out.disabled
		and board._region_id == region, "总览还原当前地区 " + label)
	for level in [2, 3]:
		camera.zoom_at(level, board.size * 0.5)
		var obscured := []
		for i in board._tile_ids.size():
			board._locate_tile(board._tile_ids[i])
			var center := camera.get_transform() * board._pawn_points[i]
			var station := Rect2(center - Vector2.ONE * 22 * level, Vector2.ONE * 44 * level)
			if (not board.get_rect().encloses(station) or station.intersects(die.get_rect())
					or station.intersects(main.router.extras.get_rect()) or station.intersects(hand.get_rect())):
				obscured.append(i)
		check.call(obscured.is_empty(), "%s %d× 定位后被控件遮挡的站位 %s" % [label, level, obscured])
	Pointer.click_button(tools.view_toggle)
	await _settle()
	Pointer.click_button(tools.overview)


func _test_actions(resolution: String) -> void:
	Pointer.click_button(main.board_controls.region_prev)
	Pointer.click_button(tools.locate)
	await _settle()
	check.call(not board.is_preview() and board.camera.following and main.router.movement_die.is_visible_in_tree(),
		"预览其他地区后一键定位本席 " + resolution)
	var focus_icon := tools.focus_toggle.icon
	Pointer.click_button(tools.view_toggle)
	await _settle()
	Pointer.click_button(tools.focus_toggle)
	check.call(not main.roster.players_list.visible and main.roster.hand_list.is_visible_in_tree()
		and main.router.movement_die.is_visible_in_tree() and tools.focus_toggle.icon != focus_icon
		and tools.focus_toggle.accessibility_name == "退出专注", "专注模式切换图标，保留手牌和中央操作 " + resolution)
	await _shot("focus-" + resolution)
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ESCAPE
		key.pressed = down
		window.push_input(key, true)
	check.call(main.roster.players_list.visible and not main.local_menu.visible and not tools.focus_toggle.button_pressed
		and tools.focus_toggle.icon == focus_icon,
		"Esc 优先退出专注 " + resolution)
	Pointer.click_button(main.board_controls.journal)
	_wheel(main.roster.journal.get_global_rect().get_center())
	check.call(board.camera.zoom == 2 and main.roster.journal.visible, "手记滚动不缩放棋盘 " + resolution)
	Pointer.click_button(main.board_controls.journal)
	Pointer.click_button(main.game_menu)
	await _settle()
	_wheel(board.size * 0.5)
	check.call(board.camera.zoom == 2 and not board.camera.enabled and main.local_menu.visible, "本机菜单拦截滚轮 " + resolution)
	await _shot("menu-" + resolution)
	Pointer.click_button(main.local_menu.resume)
	var actor: String = client.room.seat
	var speed: Button = main.playback_speed
	var processing: bool = main.is_processing()
	var speed_rect := speed.get_global_rect()
	var menu_rect: Rect2 = main.game_menu.get_global_rect()
	main.set_process(false)
	Pointer.click_button(main.router.movement_die)
	check.call(client.room.state.phase.kind == "treasureReward" and main.playback.is_playing()
		and not board.camera.enabled, "放大时仍能投骰 " + resolution)
	main._process(0.16)
	var rolled: Dictionary = client.room.state.duplicate(true)
	Pointer.click_button(speed)
	check.call(speed.text == "2×" and client.load_fast_playback() and main.playback.queue.remaining_ms() == 540
		and client.room.state == rolled, "投骰中途切换 2× 不重播、不提交动作 " + resolution)
	Pointer.click_button(main.game_menu)
	var remaining: float = main.playback.queue.remaining_ms()
	main._process(2.0)
	check.call(main.local_menu.visible and not speed.visible and not main.game_menu.visible and main.playback.queue.remaining_ms() == remaining,
		"投骰中打开菜单暂停事件计时 " + resolution)
	Pointer.click_button(main.local_menu.resume)
	main._process(0.35)
	await _settle()
	check.call(speed.is_visible_in_tree() and speed.text == "2×" and board.travel.visible and board.camera.following
		and main.playback.queue.current_event().type == "playerMoved", "走格沿用 2×，镜头跟随棋子 " + resolution)
	await _shot("travel-" + resolution)
	main._process(15.0)
	var arrival: Tween = main.outcome_overlay.loot._arrival
	check.call(arrival != null and arrival.is_valid(), "宝箱奖励创建进场动画 " + resolution)
	if arrival != null:
		arrival.custom_step(0.04)
		check.call(is_equal_approx(arrival.get_total_elapsed_time(), 0.08), "新领奖动画直接按 2× 进场 " + resolution)
		Pointer.click_button(main.game_menu)
		arrival.custom_step(0.05)
		check.call(main.local_menu.visible and is_equal_approx(arrival.get_total_elapsed_time(), 0.08), "本机菜单暂停领奖动画 " + resolution)
		Pointer.click_button(main.local_menu.resume)
	await _settle()
	check.call(main.outcome_overlay.is_visible_in_tree() and not main.playback.is_playing() and client.room.state == rolled
		and speed.is_visible_in_tree() and speed.text == "2×" and not main.outcome_overlay.options.get_child(0).disabled,
		"自然播放结束后仍等待本席领取，倍速可继续操作 " + resolution)
	var hide_rect: Rect2 = main.outcome_overlay.minimize.get_global_rect()
	check.call(speed.get_global_rect() == speed_rect and main.game_menu.get_global_rect() == menu_rect
		and main.game_menu.is_visible_in_tree() and not main.overlay_host.has_node("DebugSeat")
		and hide_rect.position.y == menu_rect.position.y and hide_rect.size.y == menu_rect.size.y
		and hide_rect.end.x + 8 == menu_rect.position.x
		and not speed_rect.intersects(hide_rect) and not menu_rect.intersects(hide_rect)
		and not speed_rect.intersects(menu_rect), "领奖时菜单与倍速保持原位，不挡暂时隐藏 " + resolution)
	await _shot("reward-speed-" + resolution)
	Pointer.click_button(speed)
	check.call(not client.load_fast_playback() and speed.text == "1×" and client.room.state == rolled,
		"领奖时恢复 1×，不代为领取 " + resolution)
	main.set_process(processing)
	if not main.outcome_overlay.visible:
		return
	Pointer.click_button(main.outcome_overlay.minimize)
	await _settle()
	Pointer.click_button(main.board_controls.region_next)
	Pointer.click_button(tools.locate)
	await _settle()
	var tile: int = client.room.state.players[actor].position
	var pawn: Control = board._tile_buttons[board._tile_ids.find(tile)].get_node(actor)
	check.call(main.router.restore.is_visible_in_tree() and board.get_global_rect().encloses(pawn.get_global_rect())
		and board.camera.following and speed.text == "1×", "返回棋盘保留领奖待办和倍率 " + resolution)
	await _shot("arrival-" + resolution)
	Pointer.click_button(main.router.restore)
	await _settle()
	Pointer.click_button(main.outcome_overlay.options.get_child(0))
	main._skip_playback()
	await _settle()
	Pointer.click_button(tools.view_toggle)
	await _settle()
	Pointer.click_button(tools.focus_toggle)
	Pointer.click_button(main.router.end_turn)
	main._skip_playback()
	await _settle()
	check.call(client.room.seat != actor and main.roster.players_list.visible and not board.is_preview()
		and board.camera.zoom == 1 and main.router.movement_die.is_visible_in_tree(),
		"交接恢复总览并允许下一席投骰 " + resolution)
	Pointer.click_button(main.board_controls.journal)
	await _settle()
	var journal: JournalPanel = main.roster.journal
	check.call(journal.is_visible_in_tree() and journal.lines.get_child(0).text.begins_with("第 2 回合 · 轮到")
		and journal.texts().back().begins_with("第 1 回合 · 开局掷骰 · "), "交接后手记保留连续回合号 " + resolution)
	await _shot("journal-" + resolution)
	Pointer.click_button(main.board_controls.journal)


func _fits_text(label: Label) -> bool:
	return label.get_theme_font("font").get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
		label.get_theme_font_size("font_size")).x <= label.size.x


## 四席使用真实的房间消息，预置一次过门和多页手牌。二席在回座后仍是本席。
func _test_party(resolution: String) -> void:
	var sim := Sim.new([4])
	sim.open(4, {"player1":"赤焰旅者", "player2":"苍潮旅者", "player3":"青竹旅者", "player4":"紫霄旅者"})
	var state := sim.host._game._state
	var hero: Dictionary = state.players.player2
	hero.position = 31
	hero.forcedMovementRoll = 1
	state.players.player1.position = 0
	state.players.player1.stageProgress.foothill.laps = 1
	state.players.player1.stageProgress.foothill.bossKeyPurchased = true
	state.players.player3.position = 12
	state.players.player3.scrolls = [{"kind":"guard", "instanceId":"c-guard"}, {"kind":"might", "instanceId":"c-might"},
		{"kind":"anywhereDoor", "instanceId":"c-door"}, {"kind":"fate", "instanceId":"c-fate"}]
	state.players.player4.position = 23
	var limit: int = {960: 10, 1280: 15, 1920: 27}[int(board.size.x)]
	var kinds := ["might", "guard", "fate", "plunder", "steadfast", "remoteDice", "heavyStrike", "somersault",
			"shortRangeTeleportCharm", "frostNail", "regenerativeTonic", "reverseScale", "bodySwap"]
	hero.scrolls.clear()
	for i in limit:
		hero.scrolls.append({"instanceId": "card-%d" % i, "kind": kinds[i % kinds.size()]})
	sim.host._broadcast()
	client._handle_message({"type":"roomState", "room":sim.rooms.b})
	await _settle()
	var roster: RosterPanel = main.roster
	var local := roster._cards.player2
	var first := roster._cards.player1
	var middle := roster._cards.player3
	var last := roster._cards.player4
	var info := roster.info_card
	var trade := roster.trade_button
	var hand := roster.hand_list
	var end: Button = main.router.end_turn
	var stacked := hand.get_children()
	var fits := stacked.size() == limit and not hand.previous.visible and not hand.next.visible
	for i in stacked.size():
		fits = fits and hand.get_global_rect().encloses(stacked[i].get_global_rect())
		if i > 0:
			var exposed: float = stacked[i].position.x - stacked[i - 1].position.x
			fits = fits and exposed >= 55 and exposed < 72
	check.call(fits, "牌数达到当前画布容量时先交叠，每张至少露出 55 像素 " + resolution)
	await _shot("stacked-" + resolution)
	hero.scrolls.append({"instanceId": "card-extra", "kind": "guard"})
	check.call(local.hp_bar.large and first.position == Vector2(12, 4) and last.position == Vector2(148, 4)
		and local.progress_icons.progress.laps == 0, "二席在左下，其他席按座号左上排列 " + resolution)
	sim.act("b", {"type":"rollMovement"})
	var message := {"type":"roomState", "room":sim.rooms.b}
	client._handle_message(message)
	check.call(local.progress_icons.progress.laps == 0 and not end.visible, "走格前不抢先点亮进度 " + resolution)
	main._skip_playback()
	client._handle_message(message)
	await _settle()
	var notes := roster.journal.texts().filter(func(line: String) -> bool: return line.contains("绕场进度"))
	check.call(notes.size() == 1 and notes[0].contains(hero.name) and notes[0].contains("山脚荒径绕场进度 1/1")
		and local.progress_icons.progress.laps == 1 and sim.rooms.b.state.phase.kind == "bossGateChoice",
		"山脚第一圈过门后弹出首领入口，重复广播不重复记圈 " + resolution)
	sim.act("b", {"type":"chooseBossChallenge", "challenge":false})
	client._handle_message({"type":"roomState", "room":sim.rooms.b})
	main._skip_playback()
	await _settle()
	check.call(board.summary.text == state.map.tiles[0].label,
		"暂不购买后中央恢复当前格名 " + resolution)
	check.call(end.is_visible_in_tree() and end.get_theme_stylebox("normal") is StyleBoxTexture
		and end.get_theme_stylebox("normal") != end.get_theme_stylebox("pressed")
		and not end.get_global_rect().intersects(hand.next.get_global_rect()), "结束回合有独立像素底板和按压样式 " + resolution)
	var camp: Button = main.router.camp_shop
	var gate: Button = main.router.boss_gate
	var camp_rect := camp.get_global_rect()
	var gate_rect := gate.get_global_rect()
	check.call(camp.is_visible_in_tree() and gate.is_visible_in_tree() and not main.router.movement_die.visible
		and gate_rect.merge(camp_rect).get_center().x == board.size.x * 0.5
		and gate_rect.position.y == camp_rect.position.y and gate_rect.end.x < camp_rect.position.x
		and camp_rect.position.y > board.summary.get_global_rect().end.y and camp_rect.end.y < board.size.y * 0.6
		and camp.icon != null, "掷骰过门后首领入口与旅商并排居中，位于格名下方 " + resolution)
	var shown := hand.get_children().filter(func(card: Button) -> bool: return card.focus_mode == Control.FOCUS_ALL)
	var page_size: int = {960: 8, 1280: 14, 1920: 26}[int(board.size.x)]
	var spread: bool = shown.size() == page_size and hand.previous.visible and hand.next.visible \
		and hand.previous.get_global_rect().end.x < shown.front().global_position.x
	for index in range(1, shown.size()):
		spread = spread and shown[index].position.x - shown[index - 1].position.x >= 55
	check.call(spread and shown.back().get_global_rect().end.x < hand.next.global_position.x
		and hand.next.get_global_rect().end.x + 12 <= end.global_position.x, "翻页键贴近牌列，两侧操作留有间隔 " + resolution)
	await _shot("party-" + resolution)
	Pointer.hover_at(window, shown[0].global_position + Vector2(12, 40))
	await main.get_tree().create_timer(0.2).timeout
	check.call(main.roster.tooltip.is_visible_in_tree() and not main.roster.tooltip.primary.intersects(camp_rect)
		and camp.get_global_rect() == camp_rect, "悬停手牌时旅商按钮位置稳定，说明不遮挡 " + resolution)
	Pointer.click_button(camp)
	await _settle()
	check.call(main.shop_casino_overlay.camp_shop_open and not camp.is_visible_in_tree(), "点中央按钮打开旅商 " + resolution)
	Pointer.click_button(main.shop_casino_overlay.leave_camp)
	await _settle()
	check.call(camp.is_visible_in_tree() and camp.get_global_rect() == camp_rect and end.is_visible_in_tree()
		and gate.is_visible_in_tree() and gate.get_global_rect() == gate_rect,
		"离开旅商后可原地打开首领入口 " + resolution)
	Pointer.click_button(first)
	await _settle()
	check.call(info.is_visible_in_tree() and info.title.text == state.players.player1.name and _fits_text(info.title)
		and info.link.text == "档案" and first.tooltip_text.contains("钥匙")
		and first.get_rect().end.x == info.position.x and info.get_rect().end.x == trade.position.x
		and trade.is_visible_in_tree() and trade.text == "交易" and trade.get_rect().end.x < middle.position.x
		and middle.position == Vector2(244, 4) and last.position == Vector2(312, 4)
		and last.get_rect().end.x <= tools.region_prev.global_position.x
		and info.get_rect().merge(trade.get_rect()).end.y < board._tile_buttons[2].position.y,
		"档案紧贴首席，交易木钮在右侧，后续头像让位且避开地区栏和路点 " + resolution)
	await _shot("party-info-" + resolution)
	Pointer.click_button(middle)
	check.call(info.title.text == state.players.player3.name and middle.position == Vector2(80, 4)
		and info.position.x == middle.get_rect().end.x and last.position == Vector2(312, 4),
		"点击已让位的头像时切到正确旅者，只有后方头像继续让位 " + resolution)
	client._handle_message({"type":"roomState", "room":sim.rooms.b})
	check.call(info.visible and info.position.x == 148 and last.position == Vector2(312, 4),
		"重复广播保留档案且不累加位移 " + resolution)
	Pointer.key(window, KEY_TAB)
	check.call(info.has_focus(), "从选中头像按 Tab 聚焦档案 " + resolution)
	Pointer.key(window, KEY_TAB)
	check.call(trade.has_focus(), "从档案按 Tab 聚焦交易 " + resolution)
	Pointer.click_button(last)
	check.call(info.title.text == state.players.player4.name and info.visible and last.position == Vector2(148, 4)
		and info.position.x == last.get_rect().end.x and trade.get_rect().end.x < tools.region_prev.global_position.x,
		"展开末席，交易按钮不压住地区切换 " + resolution)
	Pointer.click_button(last)
	check.call(not info.visible and not trade.visible, "再点原头像收起 " + resolution)
	Pointer.click_button(first)
	Pointer.key(window, KEY_ESCAPE)
	check.call(not info.visible and middle.position == Vector2(80, 4) and last.position == Vector2(148, 4),
		"Esc 收起后恢复原座次 " + resolution)
	Pointer.click_button(first)
	Pointer.click_at(window, board.size * Vector2(0.42, 0.5))
	check.call(not info.visible and not trade.visible, "点空地关闭其他旅者的信息卡 " + resolution)
	Pointer.click_button(middle)
	Pointer.click_at(window, local.hp_bar.get_global_rect().get_center())
	await _settle()
	check.call(main.inspect_overlay.is_visible_in_tree() and main.inspect_overlay.title.text == hero.name
		and not info.visible and not trade.visible and last.position == Vector2(148, 4)
		and local.tooltip_text.contains("1/1") and local.accessibility_description == "查看自己的旅者档案",
		"点击本席头像时收起他人信息并直接进入自己的档案 " + resolution)
	await _shot("party-local-" + resolution)
	Pointer.click_button(main.inspect_overlay.close_button)
	await _settle()
	check.call(not info.visible and local.name_label.is_visible_in_tree() and local.has_focus(),
		"关闭本席档案回到自己的头像 " + resolution)
	Pointer.click_button(board._tile_buttons[0])
	await _settle()
	var intel: Control = main.inspect_overlay.get_node("%EnemyEntries")
	check.call(main.inspect_overlay.visible and intel.get_child(0).find_children("*", "Label", true, false).any(
			func(label: Label) -> bool: return label.text.contains("购买钥匙")),
		"达标后同格查看情报提示购买钥匙 " + resolution)
	await _shot("party-gate-" + resolution)
	Pointer.click_button(main.inspect_overlay.close_button)
	Pointer.click_button(main.board_controls.journal)
	await _settle()
	check.call(not camp.is_visible_in_tree() and roster.journal.visible, "手记占用中央时隐藏旅商按钮 " + resolution)
	await _shot("party-journal-" + resolution)
	Pointer.click_button(main.board_controls.journal)
	Pointer.click_button(main.playback_speed)
	check.call(main.playback_speed.disabled and main.playback_speed.text == "1×"
		and main.playback_speed.tooltip_text.contains("只有房主"), "来客只读房间倍速 " + resolution)
	sim.host.set_playback_speed("a", true)
	client._handle_message(JSON.parse_string(sim.packets.b.get_string_from_utf8()))
	check.call(main.playback_speed.text == "2×" and not client.load_fast_playback(),
		"跟随房主切速不覆盖本机偏好 " + resolution)
	Pointer.click_button(first)
	sim.reconnect("b", "back")
	client._handle_message({"type":"roomState", "room":sim.rooms.back})
	check.call(not info.visible and local.hp_bar.large and local.position.y == board.size.y - 96
		and notes.size() == 1 and roster.journal.texts().count(notes[0]) == 1 and main.playback_speed.text == "2×"
		and not main.playback.is_playing(), "回座后保留本席和倍速，手记不重复、演出不重播 " + resolution)
	sim.host.set_playback_speed("a", false)
	client._handle_message(JSON.parse_string(sim.packets.back.get_string_from_utf8()))
	var original: Callable = main.router.dispatch_callable
	var actions := []
	main.router.dispatch_callable = func(action: Dictionary) -> void:
		actions.append(action)
		sim.act("back", action)
	var next_rect := hand.next.get_global_rect()
	Pointer.click_button(hand.next)
	check.call(hand.page == 1 and actions.is_empty() and hand.next.disabled and hand.next.get_global_rect() == next_rect
		and hand.get_child(page_size).has_focus() and hand.get_child(limit).focus_mode == Control.FOCUS_ALL
		and hand.get_child(limit).position.x - hand.get_child(limit - 1).position.x == 78,
		"末页手牌完整铺开，翻页键不移动也不提交动作 " + resolution)
	Pointer.click_button(hand.previous)
	check.call(hand.page == 0 and actions.is_empty(), "上一页不提交动作 " + resolution)
	Pointer.click_button(end)
	main.router.dispatch_callable = original
	client._handle_message({"type":"roomState", "room":sim.rooms.back})
	main._skip_playback()
	check.call(actions == [{"type":"endTurn"}] and not end.visible and local.hp_bar.large and not local.hp_bar.active,
		"只提交一次结束回合，联机换手不换本席位置 " + resolution)
	Pointer.click_button(local)
	check.call(main.inspect_overlay.visible and main.inspect_overlay.title.text == hero.name and not info.visible,
		"等待别人行动时本席也直接打开档案 " + resolution)
	Pointer.key(window, KEY_ESCAPE)
	Pointer.click_button(first)
	check.call(info.visible and not trade.visible and middle.position == Vector2(202, 4),
		"等待席查看他人档案时不留交易按钮空位 " + resolution)
	client._handle_message({"type":"roomState", "room":sim.rooms.c})
	main._skip_playback()
	await _settle()
	check.call(board.summary.visible and board.summary.text == "林间市集" and roster._cards.player3.hp_bar.large
		and not roster._cards.player2.hp_bar.large and not end.visible, "等待席看到自己的格名，左下角与手牌归属一致 " + resolution)
	await _shot("market-" + resolution)
	await _test_gate_action(sim, resolution)
	Pointer.click_button(main.game_menu)
	check.call(main.room_leave.is_visible_in_tree() and main.game_panel.visible, "菜单展开后才能离开房间 " + resolution)
	Pointer.click_button(main.room_leave)
	check.call(main.lobby_panel.visible and not main.room_actions.visible, "离开后收起房间菜单 " + resolution)


func _test_gate_action(sim: Sim, resolution: String) -> void:
	var state := sim.host._game._state
	var actor: Dictionary = state.players[state.activePlayerId]
	var peer := sim.peer_for(actor.id)
	actor.position = 0
	actor.hp = 5
	actor.gold = 140
	actor.stageProgress.foothill.laps = 1
	sim.host._broadcast()
	client._handle_message({"type":"roomState", "room":sim.rooms[peer]})
	await _settle()
	var gate: Button = main.router.boss_gate
	var camp: Button = main.router.camp_shop
	var die: Button = main.router.movement_die
	var restore: Button = main.router.restore
	var row := gate.get_global_rect().merge(camp.get_global_rect())
	check.call(gate.is_visible_in_tree() and camp.is_visible_in_tree() and die.is_visible_in_tree() and gate.icon != null
		and row.get_center().x == board.size.x * 0.5 and row.position.y >= die.get_global_rect().end.y + 8
		and gate.get_global_rect().end.x < camp.global_position.x and row.end.y < board._pawn_points[22].y - 22,
		"掷骰前首领入口与旅商并排居中，避开骰子与下方棋子 " + resolution)
	await _shot("gate-action-" + resolution)
	var original: Callable = main.router.dispatch_callable
	main.router.dispatch_callable = func(action: Dictionary) -> void: sim.act(peer, action)
	Pointer.click_button(camp)
	await _settle()
	check.call(main.shop_casino_overlay.camp_shop_open and not die.is_visible_in_tree(), "掷骰前可打开门口旅商 " + resolution)
	Pointer.click_button(main.shop_casino_overlay.options.buttons.healing)
	client._handle_message({"type":"roomState", "room":sim.rooms[peer]})
	main._skip_playback()
	await _settle()
	var healed: Dictionary = client.room.state.players[actor.id]
	check.call(healed.hp == 10 and healed.gold == 100 and main.shop_casino_overlay.camp_shop_open,
		"门口旅商掷骰前能支付和治疗，余款可买钥匙 " + resolution)
	Pointer.click_button(main.shop_casino_overlay.leave_camp)
	await _settle()
	Pointer.click_button(gate)
	client._handle_message({"type":"roomState", "room":sim.rooms[peer]})
	main._skip_playback()
	await _settle()
	check.call(main.outcome_overlay.visible and client.room.state.phase.kind == "bossGateChoice", "点击中央入口不误投骰 " + resolution)
	Pointer.click_button(main.outcome_overlay.minimize)
	await _settle()
	check.call(restore.is_visible_in_tree() and restore.get_global_rect().get_center().x == board.size.x * 0.5
		and not restore.get_global_rect().intersects(board.summary.get_global_rect()), "暂时隐藏后在格名下方继续首领入口 " + resolution)
	Pointer.click_button(main.board_controls.journal)
	await _settle()
	check.call(restore.is_visible_in_tree() and not restore.get_global_rect().intersects(main.roster.journal.get_global_rect())
		and not restore.get_global_rect().intersects(main.roster.hand_list.get_global_rect()), "阅读手记时保留恢复入口 " + resolution)
	Pointer.click_button(restore)
	await _settle()
	Pointer.click_button(main.outcome_overlay.options.buttons.decline)
	client._handle_message({"type":"roomState", "room":sim.rooms[peer]})
	main._skip_playback()
	main.router.dispatch_callable = original
	check.call(gate.is_visible_in_tree() and die.is_visible_in_tree() and not restore.visible, "暂不挑战后仍可移动 " + resolution)


func _test_movement_dice(resolution: String) -> void:
	var sim := Sim.new([108])
	check.call(sim.open(4).is_empty(), "建立四人房测试移动骰")
	var game := sim.host._game
	var hero: Dictionary = game._state.players[game.current_actor()]
	var peer := sim.peer_for(hero.id)
	var count := 3 if window.size.x == 1280 else 2
	for i in count - 1:
		Resources.grant_equipment(game._state, hero, game._data, "inkBambooBracelet")
	game._state.lastEvents.clear()
	sim.host._broadcast()
	var before := sim.rooms.duplicate(true)
	var processing: bool = main.is_processing()
	main.set_process(false)
	client._handle_message({"type":"roomState", "room":before[peer]})
	await _settle()
	var button: Button = main.router.movement_die
	var area := button.get_global_rect()
	var center := board.size * Vector2(0.5, 0.46)
	check.call(button.is_visible_in_tree() and area.get_center().distance_to(center) < 1
		and button.icon.get_width() == 60 + (count - 1) * 72 and main.router.roll_glow.get_global_rect() == area,
		"待掷骰与金边按照真实装备数量居中 " + resolution)
	await _shot("dice-ready-" + resolution)
	var original: Callable = main.router.dispatch_callable
	var actions := []
	main.router.dispatch_callable = func(action: Dictionary) -> void:
		actions.append(action)
		sim.act(peer, action)
	# 点击最外侧的骰子，验证整组只有一个投掷动作。
	Pointer.click_at(window, area.get_center() + Vector2((count - 1) * 36, 0))
	check.call(actions == [{"type":"rollMovement"}], "点击末颗骰子只发一次请求 " + resolution)
	var rolled: Array = game._state.lastEvents.front().dice
	var captured := false
	for seat: String in before:
		if seat == peer: continue
		main._on_leave_room()
		client._handle_message({"type":"roomState", "room":before[seat]})
		client._handle_message({"type":"roomState", "room":sim.rooms[seat]})
		main._process(0.1 / main._presentation_rate)
		await _settle()
		var dice := board.travel.dice
		var faces := dice.get_children().filter(func(face): return face.is_visible_in_tree())
		check.call(faces.size() == count and faces.all(func(face): return face._lift > 0)
			and not button.visible and button.disabled and not board.summary.visible, "旁观席看到投掷过程 " + seat)
		button.pressed.emit()
		main._process(0.4 / main._presentation_rate)
		await _settle()
		check.call(faces.map(func(face): return face._face) == rolled and actions.size() == 1
			and dice.get_global_rect().get_center().distance_to(center) < 1, "旁观席逐颗落定且无法代掷 " + seat)
		if not captured:
			await _shot("dice-observer-" + resolution)
			captured = true
		main._process(0.25 / main._presentation_rate)
		check.call(not dice.visible and board.travel.lines.is_visible_in_tree(), "投掷后显示行动席的路线 " + seat)
	main.router.dispatch_callable = original
	main._on_leave_room()
	main.set_process(processing)
