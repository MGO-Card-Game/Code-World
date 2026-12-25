extends "res://tests/support/room_fixture.gd"

const Client = preload("res://scripts/client/net/game_client.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Pointer = preload("res://tests/support/pointer.gd")


func _deliver(main: Node, client: Client, sim: Sim, peer: String) -> void:
	client._handle_message(JSON.parse_string(sim.packets[peer].get_string_from_utf8()))
	main._skip_playback()
	for frame in 3:
		await main.get_tree().process_frame


func _capture(main: Node, label: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--room-captures="): continue
		var path := arg.trim_prefix("--room-captures=")
		if path.is_empty() or DisplayServer.get_name() == "headless":
			check.call(false, "请指定桌面截图目录")
			return
		Pointer.hover_at(main.get_window(), Vector2(4, 4))
		await RenderingServer.frame_post_draw
		var image := main.get_viewport().get_texture().get_image()
		check.call(image != null and image.save_png(path.path_join(label + ".png")) == OK, "保存模拟截图 " + label)


func _check_turn_audio(main: Node, client: Client) -> void:
	var sim := Sim.new()
	sim.open(3)
	var sound = main.audio.event_audio
	for event_type: String in ["gameStarted", "turnStarted"]:
		if event_type == "turnStarted":
			sim.host._game._state.phase = {"kind":"turnComplete"}
			sim.act(sim.peer_for(sim.host.snapshot().activePlayerId), {"type":"endTurn"})
		for peer: String in ["a", "b", "c"]:
			var message: Dictionary = JSON.parse_string(sim.packets[peer].get_string_from_utf8())
			client._handle_message(message)
			var mine: bool = client.room.seat == client.room.state.activePlayerId
			check.call(main.playback.queue.current_event().type == event_type and sound.playing() == mine
				and (not mine or sound.latest.stream == sound.YOUR_TURN), "联机只提醒行动席 " + event_type + peer)
			if mine:
				var cue: AudioStreamPlayback = sound.latest.get_stream_playback()
				main._process(0.05)
				client._handle_message(message)
				check.call(cue != null and sound.latest.get_stream_playback() == cue, "重复广播不重播回合提示")
				main._skip_playback()
				client._handle_message(message)
				check.call(not sound.playing(), "跳过演出后不补播回合提示")
			main._on_leave_room()


func _check_battle_speed(main: Node, client: Client) -> void:
	var sim := _encounter()
	var game := sim.host._game
	game._state.lastEvents.clear()
	Pve.start_battle(game._state, game._state.players[A], "pvp", B, game._data)
	sim.host._broadcast(true)
	client._handle_message(JSON.parse_string(sim.packets.b.get_string_from_utf8()))
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	main.get_viewport().push_input(space, true)
	main._process(0.1)
	check.call(main.battle_panel.visible and not main.inputs.space_fast and main.playback.queue.remaining_ms() == 600,
		"联机战斗不能用空格单独加速")
	space.pressed = false
	main.get_viewport().push_input(space, true)
	client._in_flight_request = str(client.room.nextRequestId)
	sim.host.set_playback_speed("a", true)
	client._handle_message(JSON.parse_string(sim.packets.b.get_string_from_utf8()))
	main._process(0.1)
	check.call(main.playback.queue.remaining_ms() == 400 and main.battle_panel.presentation_rate == 2.0
		and client.has_pending_action(), "切速从战斗当前进度继续，保留待确认的行动")
	client._clear_in_flight()
	main._on_leave_room()
	check.call(not main.playback_speed.disabled and not main.playback_speed.button_pressed, "来客离房恢复本机速度与调速权限")


func _check_trade_prefill(main: Node, client: Client) -> void:
	var sim := _market()
	var game := sim.host._game
	var state := game._state
	for seat: String in [A, B]:
		for i in 19:
			Resources.grant_scroll(state, state.players[seat], game._data, "guard")
	Resources.grant_equipment(state, state.players[B], game._data, "shield")
	for kind: String in ["sword", "shield", "charm"]:
		Resources.grant_equipment(state, state.players[A], game._data, kind)
	state.lastEvents.clear()
	sim.host._broadcast()
	await _deliver(main, client, sim, "a")
	Pointer.click_button(main.roster._cards[B])
	await Pointer.settle(main)
	Pointer.click_button(main.roster.info_card)
	await Pointer.settle(main)
	var profile = main.inspect_overlay
	for page in 3:
		profile.inventory._turn(1)
		await Pointer.settle(main)
	var last: String = state.players[B].scrolls.back().instanceId
	Pointer.click_button(profile.inventory.scroll_buttons[last])
	Pointer.click_button(profile.trade)
	await Pointer.settle(main)
	var panel = main.overlay_host.trade_overlay
	var target: Button = panel.right.scrolls._buttons[last]
	check.call(target.button_pressed and panel.right.inventory.get_global_rect().encloses(target.get_global_rect())
		and panel.primary.disabled and panel.notice.text.contains("超过 20 张"), "末页选中同名卷轴，报价自动滚动到所选实例，满手时禁止直接索取")
	Pointer.click_button(panel.left.scrolls._buttons["scroll-1"])
	check.call(not panel.primary.disabled and panel.right.scrolls.selected_ids == [last], "两席满手可一换一")
	var charm: Button = panel.left.equipment._buttons.values().back()
	charm.grab_focus()
	await Pointer.settle(main)
	Pointer.click_button(charm)
	await Pointer.settle(main)
	check.call(panel.left.health.is_visible_in_tree() and panel.left.inventory.get_global_rect().encloses(charm.get_global_rect())
		and panel.right.inventory.get_global_rect().encloses(target.get_global_rect()), "出现生命变化预览时两栏都能看清正在报价的物品")
	Pointer.click_button(panel.cancel)
	main._on_leave_room()


func _check_trade_gold(main: Node) -> void:
	var panel = main.overlay_host.trade_overlay
	var viewport := main.get_viewport()
	for side in [panel.left, panel.right]:
		var gold: SpinBox = side.gold
		var field := gold.get_line_edit()
		var original := gold.value
		var rect := gold.get_global_rect()
		check.call(field.get_global_rect() == rect, "金币输入框占满可点击区域，右边没有隐藏的步进按钮")
		gold.value = 30
		for y in [0.25, 0.75]:
			var point := Vector2(rect.end.x - 8, rect.position.y + rect.size.y * y)
			Pointer.click_at(viewport, point)
			check.call(side.selection().gold == 30, "左键点击金币框右边缘不增减报价")
			for down in [true, false]:
				var event := InputEventMouseButton.new()
				event.position = point
				event.button_index = MOUSE_BUTTON_RIGHT
				event.pressed = down
				viewport.push_input(event, true)
			field.get_menu().hide()
			check.call(side.selection().gold == 30, "右键点击金币框右边缘不改为全部或清零")
		for i in 4:
			Pointer.click_button(side._quick_gold[i])
			check.call(side.selection().gold == [20, 30, 80, 100][i], "快捷金币更新报价 " + side._quick_gold[i].text)
		Pointer.click_button(side._quick_gold[2])
		check.call(gold.value == gold.max_value, "增加金额不超过当前持有金币")
		gold.value = original


func _check_trade_list(main: Node) -> void:
	var panel = main.overlay_host.trade_overlay
	var submit: Rect2 = panel.primary.get_global_rect()
	var gold: Rect2 = panel.left.gold.get_global_rect()
	var last: Button = panel.left.equipment._buttons.values().back()
	Pointer.hover_at(main.get_window(), Vector2(4, 4))
	last.grab_focus()
	for i in 3:
		await main.get_tree().process_frame
	check.call(panel.left.inventory.scroll_vertical > 0 and panel._description.text.contains(last.accessibility_name)
		and panel.left.gold.get_global_rect() == gold and panel.primary.get_global_rect() == submit,
		"长清单可聚焦末件装备，金币和操作区保持原位")
	panel.left.inventory.scroll_vertical = 0
	for i in 3:
		await main.get_tree().process_frame
	check.call(not last.has_focus() and not panel._description.text.contains(last.accessibility_name),
		"滚回顶部时清除屏外装备的焦点和详情")


func _public_transfers(main: Node, client: Client) -> void:
	for source: String in ["搜刮", "相遇战代价"]:
		var sim := Sim.new([4])
		sim.open(4, {A:"青岚", B:"白石"})
		var state := sim.host._game._state
		state.activePlayerId = B
		state.players[A].scrolls = [{"instanceId":"given", "kind":"guard"}]
		if source == "搜刮":
			state.players[B].scrolls = [{"instanceId":"cast", "kind":"plunder"}]
			sim.act("b", {"type":"useMapScroll", "instanceId":"cast"})
			sim.act("b", {"type":"chooseScrollTarget", "targetId":A})
		else:
			var tile: int = state.map.tiles.find_custom(func(t): return t.type == "treasure")
			state.players[B].position = tile
			state.phase = {"kind":"pvpPenalty", "penalty":{"winnerId":B, "loserId":A, "tileIndex":tile}}
			sim.act("a", {"type":"choosePvpPenalty", "choice":"resource", "resourceType":"scroll", "instanceId":"given"})
		for peer: String in ["a", "b", "c", "d"]:
			client._handle_message(JSON.parse_string(sim.packets[peer].get_string_from_utf8()))
			var panel: OutcomeOverlay = main.outcome_overlay
			if source == "搜刮":
				check.call(main.playback.queue.current_event().type == "scrollTargeted" and not panel.visible, "选人演出先于搜刮结果")
				main._process(main.playback.queue.remaining_ms() / 1000.0)
			var giver := "你" if peer == "a" else "青岚"
			var receiver := "你" if peer == "b" else "白石"
			check.call(panel.is_visible_in_tree() and panel.kicker.text == source and panel.title.text.contains(giver)
				and panel.title.text.contains(receiver) and panel.title.text.contains("「护盾卷轴」")
				and not panel.options.visible and not panel.waiting.visible, "各席看见交牌方向和牌名，无须确认 " + source + peer)
			var slot := panel.loot.get_child(0)
			var face: ScrollCard = slot.get_node("Stage/Art/Scroll")
			check.call(face.card_name == "护盾卷轴" and face.art.texture != null, "全桌看到实际卡面 " + source + peer)
			main._process(main.playback.queue.remaining_ms() / 1000.0)
			check.call(panel.is_visible_in_tree() and panel.loot.get_child(0) == slot and panel.title.text.contains(giver),
				"紧随的旁白保留同一张牌 " + source + peer)
			main._skip_playback()
			if source == "搜刮":
				check.call(not panel.visible and client.room.state.phase.kind == "awaitingRoll", "搜刮后可继续地图行动")
			else:
				check.call(panel.is_visible_in_tree() and panel.kicker.text == "宝箱已开启" and panel.options.visible == (peer == "b"),
					"相遇战先展示交牌，再由胜者确认原格宝箱 " + peer)
			main._on_leave_room()


## Use the real room UI and its action callback. Only the path from a peer
## to the authoritative room is simulated, with no WebSocket or platform.
## 从巨龙最后一击开始，名次和击杀都由真实请求结算，不能只改登顶标记。
func _defeat_dragon(sim: Sim, seat: String, turn: int) -> void:
	var game := sim.host._game
	var state := game._state
	var hero: Dictionary = state.players[seat]
	state.activePlayerId = seat
	state.turn = turn
	hero.position = 64
	hero.baseAttack = 200
	Pve.start_battle(state, hero, "boss", "dragon", game._data, {"stageId":"summit", "tileIndex":hero.position})
	state.phase.battle.attacker = "a"
	state.phase.battle.hpB = 1
	sim.host._broadcast()
	check.call(sim.act(sim.peer_for(seat), {"type":"submitScrollChoice","side":"a","instanceIds":[]}).is_empty()
		and game._state.players[seat].stageProgress.summit.bossDefeated
		and game._state.players[seat].finishTurn == turn, "击败巨龙后登顶 " + seat)


func run(main: Node, client: Client) -> void:
	var original: Callable = main.router.dispatch_callable
	# 二席从营地走到 6 号宝箱，自然抽中 300 金币。
	var sim := Sim.new([1502])
	sim.host.create("a", "房主", 3)
	client.start_local_game(1)
	Pointer.key(main.get_viewport(), KEY_F3)
	check.call(not OS.is_debug_build() or main.local_menu.visible, "切换前本机开发面板可打开")
	client.disconnect_from_server()
	await _deliver(main, client, sim, "a")
	check.call(main.room_panel.is_visible_in_tree() and main.room_panel.start_button.disabled and not client.can_debug_local(),
		"房主等待页不继承本机调试状态")
	sim.host.join("b", "旅伴", Protocol.versions())
	await _deliver(main, client, sim, "a")
	check.call(not main.room_panel.start_button.disabled and main.room_panel.start_button.is_visible_in_tree(), "入座后房主可开局")
	await _deliver(main, client, sim, "b")
	check.call(not main.room_panel.start_button.visible, "来客没有开局按钮")
	sim.host.join("c", "第三席", Protocol.versions())
	sim.host.leave("b")
	await _deliver(main, client, sim, "a")
	check.call(main.room_panel.members_row.get_child(1).badge_label.text == "空席"
		and main.room_panel.members_row.get_child(2).name_label.text == "第三席", "等待中间席离开后其他成员仍显示原席号")
	sim.host.leave("c")
	sim.host.join("b", "旅伴", Protocol.versions())
	sim.host.start("a")
	for peer: String in ["a", "b"]:
		await _deliver(main, client, sim, peer)
		var before := sim.host.snapshot()
		Pointer.key(main.get_viewport(), KEY_F3)
		check.call(not main.local_menu.visible and main.local_menu.debug_button == null and not client.can_debug_local()
			and not client.edit_local_game(A, "stock").is_empty() and sim.host.snapshot() == before,
			"主场景联机席位不能用菜单、F3 或直接调用修改对局 " + peer)
	main.router.dispatch_callable = func(action: Dictionary) -> void: sim.act("b", action)
	Pointer.click_button(main.router.movement_die)
	for peer in ["a", "b"]:
		await _deliver(main, client, sim, peer)
		var outcome = main.outcome_overlay
		check.call(outcome.is_visible_in_tree() and client.room.state.phase.kind == "treasureReward"
			and outcome.kicker.text == "宝箱已开启" and outcome.loot.get_child_count() == 1
			and outcome.loot.get_child(0).get_node("Stage/Art/CardName").text == "+300 金币"
			and outcome.loot.get_child(0).get_node("Stage/Art/Icon").texture == outcome.Sprites.reward_icon("gold"),
			"开箱者和旁观席都只显示一笔大奖及金币图标 " + peer)
		check.call(client.room.state.players[B].gold == 350 and outcome.options.visible == (peer == "b")
			and outcome.waiting.visible == (peer == "a")
			and client.room.state.players[B].scrolls == sim.host._game._state.players[B].scrolls,
			"大奖金额和手牌公开，仅开箱者可确认 " + peer)
	main.outcome_overlay.minimize_requested.emit()
	check.call(main.router.restore.visible, "回座前曾收起领奖弹窗")
	var watermark: int = main.playback.queue.watermark()
	sim.reconnect("b", "reward")
	client._handle_message(JSON.parse_string(sim.packets.reward.get_string_from_utf8()))
	check.call(main.outcome_overlay.is_visible_in_tree() and not main.router.restore.visible
		and not main.playback.is_playing() and main.playback.queue.seen_events().is_empty()
		and client.room.state.players[B].gold == 350
		and main.outcome_overlay.loot.get_child(0).get_node("Stage/Art/CardName").text == "+300 金币",
		"回座还原大奖通知，清掉过期演出，不重复入账")
	check.call(watermark > 0 and main.playback.queue.watermark() == watermark, "同房回座保留已收事件的编号")
	var summit_game := sim.host._game
	_defeat_dragon(sim, B, 12)
	await _deliver(main, client, sim, "reward")
	check.call(main.game_room_code.text.contains("冠军观战") and main.router.movement_die.disabled
		and main.roster._cards[B].rank_label.visible and not main.outcome_overlay.visible,
		"先登顶者可旁观，不弹出终局也不允许行动")
	await _capture(main, "summit-spectator")
	sim.host.leave("reward")
	_defeat_dragon(sim, A, 25)
	await _deliver(main, client, sim, "a")
	check.call(client.status == "finished" and client._last_join.is_empty() and main.outcome_overlay.visible
		and main.outcome_overlay.options.buttons.has("returnLobby") and not main.outcome_overlay.options.buttons.has("restart")
		and main.outcome_overlay.title.text.contains(summit_game._state.players[B].name),
		"联机房间已解散，榜单保留已离开的冠军")
	var records: Array = main.outcome_overlay.standings.find_children("*", "Label", true, false).filter(
		func(label: Label): return label.is_visible_in_tree() and label.text.begins_with("击败怪物"))
	check.call(client.room.state.finishOrder == [B, A] and client.room.enemyKills.size() == 2
		and client.room.enemyKills.get(A) == 1 and client.room.enemyKills.get(B) == 1
		and records.size() == 2 and records.all(func(label: Label): return label.text.begins_with("击败怪物 1（含首领 1）")),
		"离开的冠军和最后登顶的旅者各有一次真实首领击杀，榜单与房间一致")
	var ranks: Array = main.outcome_overlay.standings.find_children("*", "Label", true, false).filter(
		func(label: Label): return label.is_visible_in_tree() and label.text.ends_with("回合登顶"))
	check.call(ranks.size() == 2 and ranks[0].accessibility_name.begins_with("冠军  ·  旅伴  ·  第 12 回合登顶")
		and ranks[1].accessibility_name.begins_with("第 2 名  ·  房主  ·  第 25 回合登顶"), "终局读出完整名次、昵称和登顶回合")
	await _capture(main, "summit-final")
	Pointer.click_button(main.outcome_overlay.options.buttons.returnLobby)
	await main.get_tree().process_frame
	check.call(client.status == "idle" and client.room.is_empty() and main.lobby_panel.visible, "查看榜单后返回大厅")

	await _check_trade_prefill(main, client)
	var trade := _market()
	var trade_game := trade.host._game
	var buyer: Dictionary = trade_game._state.players[B]
	for i in 12:
		Resources.grant_scroll(trade_game._state, buyer, trade_game._data, "plunder")
	Resources.grant_equipment(trade_game._state, buyer, trade_game._data, "shield")
	trade.act("a", Trading.proposal(B, {"gold":7, "scrollIds":["scroll-1"]}, {"scrollIds":["scroll-2"]}))
	await _deliver(main, client, trade, "b")
	var panel = main.overlay_host.trade_overlay
	check.call(panel.left.items.get_child(0).accessibility_name.contains("护盾卷轴") and panel.right.coins.text == "7 金币"
		and panel.right.items.get_child(0).accessibility_name.contains("力量卷轴") and panel.primary.visible,
		"交易跨地区显示双方真实报价，二席可直接接受")
	Pointer.click_button(panel.counter)
	await Pointer.settle(main)
	_check_trade_gold(main)
	await _check_trade_list(main)
	check.call(panel.left.scrolls.selected_ids == ["scroll-2"] and panel.right.scrolls.selected_ids == ["scroll-1"]
		and panel.primary.disabled, "发起还价时预选原单资源")
	panel.left.gold.value = 11
	client._in_flight_request = str(client.room.nextRequestId)
	Pointer.click_button(panel.left._quick_gold[3])
	check.call(panel.primary.disabled and panel.cancel.disabled and panel.left.scrolls._buttons["scroll-2"].disabled
		and not panel.right.gold.editable and panel.left._quick_gold[3].disabled and panel.left.gold.value == 11,
		"交易请求提交中锁定双方物品、金币输入和快捷按钮")
	client._clear_in_flight()
	check.call(not panel.primary.disabled and panel.left.gold.value == 11, "解除请求锁后可以继续修改")
	trade.reconnect("b", "returned")
	await _deliver(main, client, trade, "returned")
	check.call(not panel.left.editor.visible and panel.left.scrolls.selected_ids.is_empty() and panel.primary.text == "接受交易"
		and panel.left.gold.value == 0 and panel.right.coins.text == "7 金币", "回座恢复已发布报价，不恢复未发送的还价草稿")
	main.router.dispatch_callable = func(action: Dictionary) -> void: trade.act("returned", action)
	Pointer.click_button(panel.counter)
	await Pointer.settle(main)
	for card: Button in panel.left.scrolls._buttons.values().slice(1, 5):
		card.pressed.emit()
	panel.left.gold.value = 13
	Pointer.click_button(panel.primary)
	await _deliver(main, client, trade, "returned")
	check.call(panel.left.items.get_child_count() == 5 and panel.left.coins.text == "13 金币" and panel.right.coins.text == "7 金币"
		and not panel.primary.visible and panel.cancel.text == "撤回报价", "还价后发送方可撤回，不能接受自己的报价")
	await _deliver(main, client, trade, "a")
	var confirm: Rect2 = panel.primary.get_global_rect()
	var preview: Rect2 = panel.right.changes.get_global_rect()
	panel.right.items.get_child(-1).grab_focus()
	await Pointer.settle(main)
	check.call(panel.right.receipt.scroll_vertical > 0 and panel.left.receipt.scroll_vertical == 0
		and panel.right.changes.get_global_rect() == preview and panel.primary.get_global_rect() == confirm
		and panel.get_global_rect().encloses(confirm) and panel.primary.is_visible_in_tree(), "双方报价独立滚动，交易后属性和确认键始终可见")
	panel.right.receipt.scroll_vertical = 0
	await _capture(main, "trade-participant")
	await _deliver(main, client, trade, "c")
	check.call(panel.title.text == "旁观交易" and panel.left.items.get_child_count() == 5
		and panel.left.items.get_child(0).accessibility_name.contains("护盾卷轴")
		and panel.right.items.get_child(0).accessibility_name.contains("力量卷轴")
		and panel.left.coins.text == "13 金币" and not panel.primary.visible and not panel.counter.visible
		and not panel.cancel.visible and panel.left.scrolls.selected_ids.is_empty(), "第三席看到整张报价单，不能操作")
	await _capture(main, "trade-observer")
	Pointer.click_button(panel.minimize)
	await Pointer.settle(main)
	check.call(not main.overlay_host.visible and main.router.restore.is_visible_in_tree(), "旁观者可以收起报价，查看棋盘")
	Pointer.click_button(main.router.restore)
	await Pointer.settle(main)
	check.call(panel.is_visible_in_tree() and panel.left.items.get_child_count() == 5, "可返回同一份报价")
	trade.host.disconnect_peer("a")
	await _deliver(main, client, trade, "c")
	check.call(not main.lobby_panel.visible and panel.is_visible_in_tree() and client.room.hostSeat == B,
		"房主中断时保留交易和其他玩家的房间")
	trade.advance(Sim.Host.GRACE_MS)
	await _deliver(main, client, trade, "c")
	check.call(not panel.visible and client.status == "online", "超时取消交易后其他玩家仍可继续")
	main._on_leave_room()

	var duel := _encounter()
	var game := duel.host._game
	Pve.start_battle(game._state, game._state.players[A], "pvp", B, game._data)
	game._state.phase.battle.attacker = "a"
	duel.act("a", {"type":"submitScrollChoice", "side":"a", "instanceIds":["scroll-1"]})
	await _deliver(main, client, duel, "b")
	var battle = main.battle_panel
	Pointer.click_button(battle._buttons["scroll-2"])
	check.call(battle.has_selected_cards() and not battle._buttons.has("scroll-1"), "防守席不能看到攻方选择")
	client._in_flight_request = str(client.room.nextRequestId)
	check.call(battle.confirm.disabled and battle._buttons["scroll-2"].disabled, "请求发送后锁定确认与选牌")
	client._clear_in_flight()
	check.call(not battle.confirm.disabled and battle.has_selected_cards() and not battle._buttons["scroll-2"].disabled,
		"请求解除后可保留草稿重试")
	Pointer.click_button(battle.log_button)
	duel.reconnect("b", "defender")
	client._handle_message(JSON.parse_string(duel.packets.defender.get_string_from_utf8()))
	check.call(not main.playback.is_playing() and not main.audio.event_audio.playing() and main.audio.event_audio.latest == null
		and not battle.opening.visible and not battle.initiative.visible
		and battle.log_text.text.count("第 1 轮") == 1 and not battle.log_button.button_pressed, "回座时直接恢复战斗日志轮次，不重播开场或先攻")
	check.call(not battle.has_selected_cards() and battle.confirm.is_visible_in_tree()
		and client.room.state.phase.battle.choiceA == {"status":"submitted"}, "同轮重连只恢复提交状态，清空未提交的选牌")
	main.router.dispatch_callable = original
	main._on_leave_room()
	_public_transfers(main, client)
	_check_turn_audio(main, client)
	_check_battle_speed(main, client)
