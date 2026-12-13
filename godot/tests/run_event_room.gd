extends "res://tests/run_solo_debug_smoke.gd"

## 独立的 GameClient 通过回环 WebSocket 进入真实房间。二席首掷获得随机卷轴。
## 主场景分别以领奖席和旁观席启动，测试断线回座时的空 lastEvents 快照。
const Server = preload("res://scripts/server/websocket_server.gd")
const SEEDS := {2: 9, 3: 294, 4: 433}
var peers: Array[Client] = []
var captures := ""


func _play() -> void:
	await _play_rooms(SEEDS)


func _play_rooms(seeds: Dictionary) -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures="):
			captures = arg.trim_prefix("--captures=")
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
			if hand.size() != 5 or not hand.all(func(c): return c.has("kind") if seat == peer.room.seat else _hidden_card(c)):
				failure = "起手牌数量或可见性错误"
				return
	main._skip_playback()
	actor.dispatch({"type":"rollMovement"})


func _hidden_card(card: Dictionary) -> bool:
	return card.get("hidden", false) and not card.has("kind")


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
	if card.card_name != ("一张卷轴" if observing else label) or (card.art.texture == null) != observing \
			or modal.options.buttons.is_empty() != observing:
		failure = "牌面或权限错误"
		return
	for peer in peers:
		if peer == actor: continue
		if not peer.room.state.players.player2.scrolls.all(_hidden_card) \
				or JSON.stringify(peer.room.state.phase).contains(label) or peer.room.state.lastEvents.any(
				func(ev: Dictionary): return ev.type == "scrollGranted" and ev.has("kind")):
			failure = "等待席收到秘密牌面"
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
	print("WO18 WebSocket PASS ", peers.size(), " seats / ", "observer" if observing else "recipient")
