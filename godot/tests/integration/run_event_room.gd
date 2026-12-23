extends "res://tests/support/scene_smoke.gd"

## 独立的 GameClient 通过回环 WebSocket 进入真实房间。二席首掷触发事件，湖中女神用新获得的武器继续触发。
## 主场景分别以领奖席和旁观席启动，测试断线回座时的空 lastEvents 快照。
const Server = preload("res://scripts/server/websocket_server.gd")
const SEEDS := {2: 9, 3: 294, 4: 433}
var peers: Array[Client] = []


func _play() -> void:
	await _play_rooms(SEEDS)
	if failure.is_empty():
		await _play_rooms({2: 879, 3: 163, 4: 4943})
	if failure.is_empty():
		await _play_rooms({2: 120, 3: 499, 4: 364})
	if failure.is_empty():
		await _play_rooms({2: 117597, 3: 342881, 4: 169301})


func _play_rooms(seeds: Dictionary) -> void:
	for sample: Array in [[2, false], [3, false], [4, false], [2, true]]:
		var size: int = sample[0]
		var observing: bool = sample[1]
		var server := Server.new(Server.Registry.new(Time.get_ticks_msec, func(): return seeds[size]))
		if server.listen(0, "127.0.0.1") != OK:
			failure = "无法启动本机房间服"
			return
		process_frame.connect(server.poll)
		for i in size:
			var peer := client if i == (0 if observing else 1) else Client.new()
			if peer != client:
				peer.identity_path = identities.get_current_dir().path_join("peer%d.cfg" % i)
				peer.error_received.connect(func(message: String): failure = message)
				root.add_child(peer)
			peer.server_url = "ws://127.0.0.1:%d" % server.port()
			peers.append(peer)
		await _round(observing)
		for peer in peers:
			peer.disconnect_from_server()
			if peer != client:
				peer.free()
		peers.clear()
		main._on_leave_room()
		process_frame.disconnect(server.poll)
		server.stop()
		if not failure.is_empty():
			return


func _until(label: String, predicate: Callable) -> bool:
	var deadline := Time.get_ticks_msec() + 10000
	while not predicate.call() and failure.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	if failure.is_empty() and not predicate.call():
		failure = "超时 " + label
	return failure.is_empty()


func _start_round() -> void:
	var owner := peers[0]
	var actor := peers[1]
	owner.create_room("红枫", peers.size())
	if not await _until("创建房间", func(): return owner.room.has("code")): return
	for i in range(1, peers.size()):
		peers[i].join_room(owner.room.code, ["红枫", "苍潮", "青岚", "暮星"][i])
		if not await _until("入座", func(): return owner.room.members.size() == i + 1 and not peers[i].room.is_empty()): return
	owner.start_game()
	if not await _until("开局", func(): return peers.all(func(p: Client): return p.room.get("state") is Dictionary)): return
	for peer in peers:
		for seat: String in peer.room.state.players:
			var hand: Array = peer.room.state.players[seat].scrolls
			if hand.size() != 5 or hand != owner.room.state.players[seat].scrolls or not hand.all(func(c): return c.has("kind")):
				failure = "起手牌数量或可见性错误"
				return
	main._skip_playback()
	actor.dispatch({"type":"rollMovement"})


func _round(observing: bool) -> void:
	await _start_round()
	if not failure.is_empty(): return
	var owner := peers[0]
	var actor := peers[1]
	if not await _until("事件", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "mapEventNotice")): return
	main._skip_playback()
	for i in 4:
		await process_frame
	var modal: MapEventOverlay = main.map_event_overlay
	if actor.room.state.phase.notice.kind == "weaponInStone":
		await _lake_round(observing, modal)
		return
	if actor.room.state.phase.notice.get("exchangePending", false):
		await _collector_round(observing, modal)
		return
	if actor.room.state.phase.notice.get("checkPending", false):
		await _check_round(observing, modal)
		return
	if not modal.showing_rewards() or modal.loot.get_child_count() != 1 or modal.waiting.visible != observing:
		failure = "领奖和等待席错位"
		return
	var hand: Array = actor.room.state.players.player2.scrolls.duplicate(true)
	if hand.size() != 6:
		failure = "事件未在起手牌后追加一张卷轴"
		return
	var scroll: Dictionary = hand.back()
	var label: String = modal.Catalog.scroll_info(scroll.kind).name
	var slot := modal.loot.get_child(0)
	var card: ScrollCard = slot.get_node("Stage/Art/Scroll")
	if card.card_name != label or card.art.texture == null or card.category_icon.texture == null \
			or modal.options.buttons.is_empty() != observing:
		failure = "牌面或权限错误"
		return
	for peer in peers:
		if peer == actor: continue
		if peer.room.state.players.player2.scrolls != hand or not JSON.stringify(peer.room.state.phase).contains(label) \
				or not peer.room.state.lastEvents.any(func(ev: Dictionary): return ev.type == "scrollGranted" and ev.get("kind") == scroll.kind):
			failure = "等待席未收到公开牌面、奖励通知或发牌事件"
			return
	if peers.size() == 2 and not captures.is_empty():
		await RenderingServer.frame_post_draw
		var file := "gift-observer.png" if observing else "gift-owner.png"
		if root.get_texture().get_image().save_png(captures.path_join(file)) != OK:
			failure = "无法保存 " + file
			return
	var witness := actor if observing else owner
	var request := int(actor.room.nextRequestId)
	client._socket.close()
	if not await _until("掉线", func(): return not witness.room.state.unavailablePlayerIds.is_empty()): return
	if not await _until("回座", func(): return client.status == "online" and client.room.get("resumed", false) \
			and witness.room.state.unavailablePlayerIds.is_empty()): return
	if not client.room.state.lastEvents.is_empty() or not modal.showing_rewards() or modal.loot.get_child(0) != slot \
			or slot.modulate.a != 1.0 or modal.options.buttons.is_empty() != observing:
		failure = "回座丢卡、重播或权限错误"
		return
	if observing:
		actor.dispatch({"type":"acknowledgeMapEvent"})
	else:
		var button := modal.options.buttons.ack
		Pointer.click_button(button)
		if not actor.has_pending_action() or not button.disabled:
			failure = "提交中按钮未锁定"
			return
		Pointer.click_button(button)
	if not await _until("确认", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "turnComplete")): return
	if int(actor.room.nextRequestId) != request + 1 or actor.room.state.players.player2.scrolls != hand or modal.visible:
		failure = "重复提交或重复发奖"
		return
	print("Event WebSocket PASS ", peers.size(), " seats / ", "observer" if observing else "recipient")


func _lake_round(observing: bool, modal: MapEventOverlay) -> void:
	var actor := peers[1]
	var weapon: Dictionary = actor.room.state.players.player2.equipment.front()
	var hand: Array = actor.room.state.players.player2.scrolls
	var charm: Dictionary = hand.filter(func(card): return card.kind == "shortRangeTeleportCharm").front()
	actor.dispatch({"type":"acknowledgeMapEvent"})
	if not await _until("取出石中武器", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "turnComplete")): return
	actor.dispatch({"type":"useMapScroll","instanceId":charm.instanceId,"distance":3 if peers.size() == 4 else 2})
	if not await _until("女神出现", func(): return peers.all(func(p: Client):
		return p.room.state.phase.get("notice", {}).get("lakeWeaponId") == weapon.instanceId)): return
	main._skip_playback()
	for i in 4:
		await process_frame
	_check(modal.visible and modal.waiting.visible == observing and modal.options.buttons.is_empty() == observing,
		"女神只等待实际落地者回答")
	var option: String = {2:"gold", 3:"silver", 4:"honest"}[peers.size()]
	if observing:
		actor.dispatch({"type":"chooseLakeGoddess","option":option})
	else:
		var button := modal.options.buttons[option]
		Pointer.click_button(button)
		_check(actor.has_pending_action() and button.disabled, "女神选择提交时锁定")
	if not await _until("女神结算", func(): return peers.all(func(p: Client): return p.room.state.phase.notice.has("lakeResult"))): return
	main._skip_playback()
	var result: Dictionary = actor.room.state.phase.notice.lakeResult
	var player: Dictionary = actor.room.state.players.player2
	for peer in peers:
		_check(peer.room.state.players.player2 == player and peer.room.state.phase.notice.lakeResult == result,
			"各席看到相同武器与收支")
	var witness := actor if observing else peers[0]
	client._socket.close()
	if not await _until("女神掉线", func(): return not witness.room.state.unavailablePlayerIds.is_empty()): return
	if not await _until("女神回座", func(): return client.status == "online" and client.room.get("resumed", false) \
			and witness.room.state.unavailablePlayerIds.is_empty()): return
	_check(client.room.state.lastEvents.is_empty() and client.room.state.phase.notice.lakeResult == result
		and modal.visible and modal.options.buttons.is_empty() == observing and not main.playback.is_playing(),
		"女神回座显示原结果和对应确认权限")
	actor.dispatch({"type":"acknowledgeMapEvent"})
	if not await _until("女神确认", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "turnComplete")): return
	_check(actor.room.state.players.player2 == player, "女神确认不重复结算")
	print("Lake WebSocket PASS ", peers.size(), " seats / ", "observer" if observing else option)


func _collector_round(observing: bool, modal: MapEventOverlay) -> void:
	var actor := peers[1]
	var count := peers.size() - 1
	var cards: Array = actor.room.state.players.player2.scrolls
	var ids := cards.slice(0, count).map(func(card): return card.instanceId)
	_check(modal.visible and modal.exchange_amounts.visible != observing and modal.waiting.visible == observing,
		"只有行动席能选择置换数量")
	if observing:
		actor.dispatch({"type":"exchangeEventScrolls","instanceIds":ids})
	else:
		Pointer.click_button(modal.exchange_amounts.get_child(count - 1))
		for i in 4:
			await process_frame
		var panel = main.overlay_host.hand_overlay
		for id in ids:
			Pointer.click_button(panel.buttons[id])
		Pointer.click_button(panel.confirm)
		_check(actor.has_pending_action() and panel.confirm.disabled, "置换待回执锁定确认")
	if not await _until("置换", func(): return peers.all(func(p: Client): return p.room.state.phase.notice.has("exchanges"))): return
	main._skip_playback()
	var exchanges: Array = actor.room.state.phase.notice.exchanges
	var hand: Array = actor.room.state.players.player2.scrolls
	_check(exchanges.size() == count and hand.size() == cards.size() and modal.loot.get_child_count() == count,
		"公开置换结果与手牌数量一致")
	for peer in peers:
		_check(peer.room.state.phase.notice.exchanges == exchanges and peer.room.state.players.player2.scrolls == hand,
			"各席看到相同置换顺序与新手牌")
	var witness := actor if observing else peers[0]
	client._socket.close()
	if not await _until("置换掉线", func(): return not witness.room.state.unavailablePlayerIds.is_empty()): return
	if not await _until("置换回座", func(): return client.status == "online" and client.room.get("resumed", false) \
			and witness.room.state.unavailablePlayerIds.is_empty()): return
	_check(client.room.state.lastEvents.is_empty() and client.room.state.phase.notice.exchanges == exchanges
		and modal.showing_rewards() and modal.loot.get_child_count() == count and not main.playback.is_playing()
		and modal.options.buttons.is_empty() == observing, "回座直接显示本批结果，不重复发牌")
	actor.dispatch({"type":"acknowledgeMapEvent"})
	if not await _until("置换确认", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "turnComplete")): return
	_check(actor.room.state.players.player2.scrolls == hand, "确认后手牌不变")
	print("Collector WebSocket PASS ", peers.size(), " seats / ", "observer" if observing else "actor")


func _check_round(observing: bool, modal: MapEventOverlay) -> void:
	var actor := peers[1]
	var option := "guard" if peers.size() == 3 else "bet"
	_check(modal.visible and modal.waiting.visible == observing and modal.options.buttons.is_empty() == observing,
		"检定选择权与旁观席一致")
	if observing:
		actor.dispatch({"type":"chooseMapEventCheck", "option":option})
	else:
		var button := modal.options.buttons[option]
		Pointer.click_button(button)
		_check(actor.has_pending_action() and button.disabled, "检定提交中锁定路线")
	if not await _until("检定结算", func(): return peers.all(func(p: Client): return p.room.state.phase.notice.has("check"))): return
	main._skip_playback()
	var result: Dictionary = actor.room.state.phase.notice.check
	var balance: int = {2:110, 3:70, 4:30}[peers.size()]
	for peer in peers:
		_check(peer.room.state.phase.notice.check == result and peer.room.state.players.player2.gold == balance,
			"各席看到相同骰面和收支")
	var witness := actor if observing else peers[0]
	client._socket.close()
	if not await _until("检定掉线", func(): return not witness.room.state.unavailablePlayerIds.is_empty()): return
	if not await _until("检定回座", func(): return client.status == "online" and client.room.get("resumed", false) \
			and witness.room.state.unavailablePlayerIds.is_empty()): return
	_check(client.room.state.lastEvents.is_empty() and client.room.state.phase.notice.check == result
		and modal.visible and modal.options.buttons.is_empty() == observing and not main.playback.is_playing(),
		"检定回座保留原结果且不重播")
	actor.dispatch({"type":"acknowledgeMapEvent"})
	if not await _until("检定确认", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "turnComplete")): return
	_check(actor.room.state.players.player2.gold == balance, "确认不重复收支")
	print("Event check WebSocket PASS ", peers.size(), " seats / ", "observer" if observing else "actor")
