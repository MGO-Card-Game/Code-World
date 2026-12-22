extends "res://tests/integration/run_event_room.gd"

## 2～4 个独立的客户端。二席首掷进入商栈，初始 50 金币均足够购买第一张卷轴。
const SHOP_SEEDS := {2: 10, 3: 236, 4: 126}


func _play() -> void:
	await _play_rooms(SHOP_SEEDS)


func _round(observing: bool) -> void:
	await _start_round()
	if not failure.is_empty(): return
	if not await _until("进入商栈", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "shop")): return
	main._skip_playback()
	for frame in 5:
		await process_frame
	var shop: ShopCasinoOverlay = main.shop_casino_overlay
	var actor := peers[1]
	var offer: Dictionary = actor.room.state.phase.shop.offers[0]
	var secret: String = offer.stock.kind
	var label := shop.Catalog.scroll_name(secret)
	var witness := actor if observing else peers[0]
	if not _correct_view(shop, observing, label):
		failure = "购前货架错误"
		return
	client._socket.close()
	if not await _until("断线", func(): return not witness.room.state.unavailablePlayerIds.is_empty()): return
	if not await _until("重新入座", func(): return client.status == "online" and client.room.get("resumed", false) \
			and witness.room.state.unavailablePlayerIds.is_empty()): return
	main._skip_playback()
	for frame in 5:
		await process_frame
	if not client.room.state.lastEvents.is_empty() or not _correct_view(shop, observing, label):
		failure = "回座错误或泄露牌面"
		return
	var request := int(actor.room.nextRequestId)
	if peers.size() == 2 and not captures.is_empty():
		await RenderingServer.frame_post_draw
		var file := "shop-observer.png" if observing else "shop-owner.png"
		if root.get_texture().get_image().save_png(captures.path_join(file)) != OK:
			failure = "无法保存 " + file
			return
	if observing:
		actor.dispatch({"type":"buyShopOffer", "offerId":0})
	else:
		var button := shop.options.buttons["offer-0"]
		Pointer.click_button(button)
		if not actor.has_pending_action() or not button.disabled or not shop.leave_shop.disabled \
				or not shop.counter.bag.disabled:
			failure = "等待购买答复时仍可提交"
			return
		Pointer.click_button(button)
	if not await _until("售罄", func(): return peers.all(func(p: Client): return p.room.state.phase.shop.offers[0].get("sold", false))): return
	main._skip_playback()
	var buyer: Dictionary = actor.room.state.players.player2
	if int(actor.room.nextRequestId) != request + 1 or buyer.scrolls.size() != 6 or buyer.scrolls.back().kind != secret \
			or int(buyer.gold) != 50 - int(offer.price) or not shop.options.buttons["offer-0"].disabled \
			or not shop.options.buttons["offer-0"].text.contains("已售罄") or not _correct_view(shop, observing, label, true):
		failure = "扣款、发牌、售罄或重复提交错误"
		return
	for peer in peers:
		if peer == actor: continue
		var view: Dictionary = peer.room.state
		if view.phase.shop.offers[0].stock.get("kind") != secret or view.players.player2.scrolls != buyer.scrolls \
				or not view.lastEvents.any(func(e: Dictionary): return e.type == "scrollGranted" and e.get("kind") == secret):
			failure = "购入卷轴后已售货位、手牌和发放记录应公开"
			return
	actor.dispatch({"type":"leaveShop"})
	if not await _until("离开", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "turnComplete")): return
	main._skip_playback()
	if shop.visible or shop.scenery.visible or not shop.counter.description.text.is_empty():
		failure = "离店残留货架或详情"
		return
	print("Shop WebSocket PASS ", peers.size(), " seats / ", "observer" if observing else "buyer", " / balance ", buyer.gold)


func _correct_view(shop: ShopCasinoOverlay, observing: bool, label: String, sold := false) -> bool:
	if not shop.is_visible_in_tree() or shop.waiting.visible != observing or shop.leave_shop.visible == observing \
			or shop.options.buttons.size() != 6:
		return false
	var button := shop.options.buttons["offer-0"]
	var card := button.get_node("Goods") as ShopCasinoOverlay.Card
	if observing and not sold:
		return button.disabled and card.art == null and card.rarity == "" and not button.accessibility_name.contains(label) \
			and not shop.counter.preview_name.text.contains(label) and shop.counter.description.text.contains("仅对正在选购")
	return card.art != null and card.caption == label and button.accessibility_name.contains(label)
