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


func _check_trade_list(main: Node) -> void:
	var panel = main.overlay_host.trade_overlay
	var submit: Rect2 = panel.primary.get_global_rect()
	var gold: Rect2 = panel.gold.get_global_rect()
	var last: Button = panel.equipment._buttons.values().back()
	Pointer.hover_at(main.get_window(), Vector2(4, 4))
	last.grab_focus()
	for i in 3:
		await main.get_tree().process_frame
	check.call(panel.body_scroll.scroll_vertical > 0 and panel._description.text.contains(last.accessibility_name)
		and panel.gold.get_global_rect() == gold and panel.primary.get_global_rect() == submit,
		"长清单可聚焦末件装备，金币和操作区保持原位")
	panel.body_scroll.scroll_vertical = 0
	for i in 3:
		await main.get_tree().process_frame
	check.call(not last.has_focus() and not panel._description.text.contains(last.accessibility_name),
		"滚回顶部时清除屏外装备的焦点和详情")


## Use the real room UI and its action callback. Only the path from a peer
## to the authoritative room is simulated, with no WebSocket or platform.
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
			and (peer == "b" or client.room.state.players[B].scrolls.all(func(card): return card.get("hidden", false))),
			"大奖金额公开，仅开箱者可确认，旁观席看不到手牌 " + peer)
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
	sim.host._game._state.phase = {"kind":"gameOver", "winnerId":B}
	sim.host.disconnect_peer("reward")
	await _deliver(main, client, sim, "a")
	check.call(main.outcome_overlay.options.buttons.restart.disabled, "终局存在掉线席时停用重开")
	sim.reconnect("reward", "reward2")
	await _deliver(main, client, sim, "a")
	check.call(not main.outcome_overlay.options.buttons.restart.disabled, "终局全员回座后恢复房主重开")
	main._on_leave_room()

	var trade := _encounter()
	var trade_game := trade.host._game
	var buyer: Dictionary = trade_game._state.players[B]
	for i in 12:
		Resources.grant_scroll(trade_game._state, buyer, trade_game._data, "plunder")
	Resources.grant_equipment(trade_game._state, buyer, trade_game._data, "shield")
	trade.act("a", {"type":"chooseEncounterIntent", "side":"a", "intent":"trade"})
	trade.act("b", {"type":"chooseEncounterIntent", "side":"b", "intent":"trade"})
	trade.act("a", {"type":"submitTradeOffer", "side":"a", "gold":7, "scrollInstanceIds":["scroll-1"], "equipmentInstanceIds":[]})
	await _deliver(main, client, trade, "b")
	var panel = main.overlay_host.trade_overlay
	await _check_trade_list(main)
	Pointer.click_button(panel.scrolls._buttons["scroll-2"])
	check.call(not panel.primary.disabled and not panel.scrolls._buttons.has("scroll-1"), "己方可挑选暗牌，无法查看另一侧报价")
	trade.reconnect("b", "returned")
	await _deliver(main, client, trade, "returned")
	check.call(panel.scrolls.selected_ids.is_empty() and panel.primary.disabled and panel.gold.value == 0,
		"同回合同阶段重连清除未提交报价草稿")
	main.router.dispatch_callable = func(action: Dictionary) -> void: trade.act("returned", action)
	Pointer.click_button(panel.scrolls._buttons["scroll-2"])
	for card: Button in panel.scrolls._buttons.values().slice(1, 5):
		card.pressed.emit()
	panel.gold.value = 13
	Pointer.click_button(panel.primary)
	await _deliver(main, client, trade, "returned")
	check.call(panel.left.items.get_child(0).accessibility_name.contains("护盾卷轴") and panel.left.coins.text == "13 金币"
		and panel.right.items.get_child(0).accessibility_name.contains("力量卷轴") and panel.primary.visible,
		"交易方看到双方牌面并可确认")
	var confirm: Rect2 = panel.primary.get_global_rect()
	var preview: Rect2 = panel.left.changes.get_global_rect()
	panel.left.items.get_child(-1).grab_focus()
	for i in 3:
		await main.get_tree().process_frame
	check.call(panel.left.receipt.scroll_vertical > 0 and panel.right.receipt.scroll_vertical == 0
		and panel.left.changes.get_global_rect() == preview and panel.primary.get_global_rect() == confirm
		and panel.get_global_rect().encloses(confirm), "双方报价独立滚动，交易后属性和确认键始终可见")
	panel.left.receipt.scroll_vertical = 0
	await _capture(main, "trade-participant")
	await _deliver(main, client, trade, "c")
	check.call(panel.details.text.contains("旁观交易") and panel.left.items.get_child(0).accessibility_name == "卷轴 × 1"
		and panel.right.items.get_child_count() == 1 and panel.right.items.get_child(0).accessibility_name == "卷轴 × 5"
		and panel.right.coins.text == "13 金币" and not panel.primary.visible
		and not panel.cancel.visible and panel.scrolls.selected_ids.is_empty(),
		"第三席实际界面只显示卷轴数量，没有确认入口")
	await _capture(main, "trade-observer")
	trade.host.disconnect_peer("a")
	await _deliver(main, client, trade, "c")
	check.call(main.lobby_panel.visible and not main.overlay_host.visible and main.notice.text.contains("房主"),
		"房主中断后收起交易并返回大厅")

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
	check.call(not main.playback.is_playing() and not battle.opening.visible and not battle.initiative.visible
		and battle.log_text.text.count("第 1 回合") == 1 and not battle.log_button.button_pressed, "回座时直接恢复战斗日志回合，不重播开场或先攻")
	check.call(not battle.has_selected_cards() and battle.confirm.is_visible_in_tree()
		and client.room.state.phase.battle.choiceA == {"status":"submitted"}, "同轮重连只恢复提交状态，清空未提交的选牌")
	main.router.dispatch_callable = original
	main._on_leave_room()
