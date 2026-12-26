class_name ShopCasinoOverlay
extends "res://scripts/client/ui/common/reward_modal.gd"

signal camp_exit_requested
signal sale_requested

const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Counter = preload("res://scripts/client/ui/shop/shop_counter.gd")
const Card = preload("res://scripts/client/ui/shop/shop_card.gd")
const Scenery = preload("res://scripts/client/ui/shop/shop_scenery.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Wheel = preload("res://scripts/client/ui/shop/casino_wheel.gd")
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")
const Rules = preload("res://scripts/shared/data/rules_data.gd")
const RESULT_TITLES := {"bust": "一无所获", "gold": "金币入袋", "scroll": "获得卷轴", "equipment": "获得装备", "statGrowth": "永久成长"}

var leave_camp := Button.new()
var leave_shop := Button.new()
var receipt_sell := Button.new()
var receipt_recycle := Button.new()
var counter := Counter.new()
var scenery := Scenery.new()
var wheel := Wheel.new()
var _paid_spin := {}
var camp_shop_open := false
var _camp_turn := -1
var _known_scrolls := {}
var _receipt_kind := ""
var _receipt_id := ""
var _receipt_after_playback := false


func set_presentation_rate(rate: float) -> void:
	super.set_presentation_rate(rate)
	counter.presentation_rate = rate


func _ready() -> void:
	super._ready()
	texture_filter = TEXTURE_FILTER_NEAREST
	body.add_child(wheel)
	body.move_child(wheel, 2)
	add_child(counter)
	receipt_sell.text = "出售卷轴"
	receipt_recycle.text = "回收装备"
	var sales := HBoxContainer.new()
	sales.alignment = BoxContainer.ALIGNMENT_CENTER
	sales.add_theme_constant_override("separation", 10)
	_reward_footer.add_child(sales)
	for button: Button in [receipt_sell, receipt_recycle]:
		button.icon = Sprites.scaled("coin", 12)
		button.custom_minimum_size = Vector2(122, 32)
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		Palette.style_ghost_button(button)
		sales.add_child(button)
		button.hide()
	for button: Button in [counter.sell, receipt_sell]:
		button.pressed.connect(func() -> void:
			if button.is_visible_in_tree() and not button.disabled:
				sale_requested.emit())
	leave_camp.text = "离开旅商"
	leave_shop.text = "离开商栈"
	for button: Button in [leave_camp, leave_shop]:
		column.add_child(button)
		Palette.style_ghost_button(button)
		button.custom_minimum_size.y = 30
	leave_shop.pressed.connect(func() -> void:
		if leave_shop.is_visible_in_tree() and not leave_shop.disabled:
			action_requested.emit({"type":"leaveShop"}))
	leave_camp.pressed.connect(func() -> void:
		if leave_camp.is_visible_in_tree() and not leave_camp.disabled:
			camp_exit_requested.emit())


func open_camp_shop(state: Dictionary) -> void:
	camp_shop_open = true
	_camp_turn = state.turn
	var player: Dictionary = state.players[state.activePlayerId]
	for card: Dictionary in player.scrolls:
		_known_scrolls[card.instanceId] = true


func close_camp_shop() -> void:
	camp_shop_open = false
	_camp_turn = -1
	_known_scrolls.clear()
	_receipt_kind = ""
	_receipt_id = ""
	_receipt_after_playback = false


func set_game_state(state: Dictionary, viewer: String, playback: Playback, pending := false) -> void:
	var kind: String = state.get("phase", {}).get("kind", "")
	if state.is_empty():
		scenery.present("", false, {}, {}, 0)
	var playing := playback.is_playing()
	var event := playback.queue.current_event()
	if event.has("wheelPrize") and not state.is_empty():
		_paid_spin = event
	elif not playing or kind != "casino" or not state.phase.casino.has("result"):
		_paid_spin = {}
	var spinning := not _paid_spin.is_empty()
	var battle_clear := playback.lingering_battle.is_empty()
	if _camp_turn >= 0:
		if kind not in ["awaitingRoll", "turnComplete"] or state.turn != _camp_turn or viewer != state.activePlayerId \
				or not state.get("canUseCampShop", false) or not battle_clear:
			close_camp_shop()
		else:
			_sync_camp_purchase(state.players[viewer], playing, state.get("lastEvents", []))
	var key := []
	if spinning:
		key = ["wheel", _paid_spin.id, viewer]
	elif kind == "shop":
		key = [kind, state.turn, state.phase.shop.playerId, state.phase.shop.tileIndex, viewer]
	elif kind == "casino":
		var casino: Dictionary = state.phase.casino
		key = [kind, state.turn, casino.playerId, casino.tileIndex, casino.spins, casino.has("result"), viewer]
	elif _camp_turn >= 0:
		key = ["campShop", _camp_turn, viewer]
	var receipt := _camp_turn >= 0 and not _receipt_kind.is_empty()
	var browsing := not spinning and (kind == "shop" or (_camp_turn >= 0 and not receipt))
	# 取消收购时回到店主菜单，已成交的入账演出结束后直接看货。
	if playing and counter.market.visible:
		counter.market.reset_menu()
	if not browsing or key != phase_key:
		counter.unmount(self)
	var show_wheel: bool = spinning or (kind == "casino" and not state.phase.casino.has("result"))
	if wheel.visible and not show_wheel:
		wheel.reset()
		add_theme_stylebox_override("panel", _decision_frame)
		_set_inset(_inset)
		queue_redraw()
	_set_phase_key(key)
	_set_reward_layout(not spinning and (receipt or (kind == "casino" and state.phase.casino.has("result"))))
	if receipt and leave_camp.get_parent() != options:
		leave_camp.reparent(options, false)
		leave_camp.custom_minimum_size.x = 114
	elif not receipt and leave_camp.get_parent() == options:
		leave_camp.reparent(column, false)
		leave_camp.custom_minimum_size.x = 0
	visible = spinning or (battle_clear and not playing and not playback.waiting_for_landing() and not key.is_empty())
	if not visible:
		return
	options.locked = pending
	receipt_sell.visible = receipt
	receipt_sell.disabled = pending
	receipt_recycle.visible = receipt and state.has("equipmentResale")
	receipt_recycle.disabled = pending
	leave_camp.disabled = pending
	leave_shop.disabled = pending
	leave_camp.visible = camp_shop_open
	leave_shop.visible = kind == "shop" and state.phase.shop.playerId == viewer
	waiting.hide()
	if show_wheel:
		_mount_wheel()
	if spinning:
		animate_spin(event, playback.queue.progress())
		kicker.text = "赌场转盘    ·    第 %d 次转动" % _paid_spin.spinNumber
		title.text = "投入 %d 金币" % [_paid_spin.from - _paid_spin.to]
		details.text = "金币    %d → %d" % [_paid_spin.from, _paid_spin.to]
		options.keep_order([])
		return
	var region := Art.region(state.map, state.phase.shop.tileIndex) if kind == "shop" else "camp"
	if browsing:
		counter.mount(self, region)
	else:
		options.columns = 3 if receipt else 1
	match kind:
		"shop":
			var shop: Dictionary = state.phase.shop
			var region_name := ""
			for area: Dictionary in state.map.regions:
				if area.id == region:
					region_name = area.name
					break
			_show_shop(shop, state.players[shop.playerId], shop.playerId == viewer, region, region_name)
		"casino":
			var casino: Dictionary = state.phase.casino
			_show_casino(casino, state.players[casino.playerId], casino.playerId == viewer, state.casinoSpinPrice,
				state.get("lastEvents", []), state.phase.get("handPending", false))
		"awaitingRoll", "turnComplete":
			_show_camp(state.players[viewer])


## 只有本席真正支付后才会出现扣款提示。领取装备或卷轴时只绘制场景，前景交给领奖弹层。
func sync_scenery(state: Dictionary, viewer: String, playback: Playback, outcome: bool, bag: bool, recycling := false) -> void:
	var phase: Dictionary = state.phase
	if phase.kind == "equipmentChoice":
		phase = phase.choice.get("resume", {})
	# 卸下生命装备时先结算生命值，再播放入账，期间保留柜台背景。
	if playback.is_playing():
		recycling = state.get("lastEvents", []).any(func(e): return e.get("reason") == "equipmentSale" and e.playerId == viewer)
	var place := ""
	if wheel.is_visible_in_tree() or phase.get("kind") == "casino":
		place = "casino"
	elif phase.get("kind") == "shop":
		place = Art.region(state.map, phase.shop.tileIndex)
	elif phase.get("kind") == "forge" and recycling:
		place = "forge"
	elif _camp_turn >= 0:
		place = "camp"
	var change := {}
	var now := playback.queue.current_event()
	if recycling and now.get("type") in ["maxHpChanged", "playerHpChanged"]:
		change = now
	elif not place.is_empty() and place != "casino" and playback.is_playing() and not outcome and not bag:
		for event: Dictionary in state.get("lastEvents", []):
			if event.get("reason") not in ["shop", "scrollSale", "equipmentSale"] or event.get("playerId") != viewer or int(event.id) > int(now.get("id", -1)):
				continue
			if event.type == "goldChanged" or (event.type == "playerHpChanged" and not change.is_empty()):
				change = event
	if not visible and not outcome and not bag and not recycling and change.is_empty():
		place = ""
	scenery.present(place, outcome or recycling or _reward_layout or not change.is_empty(), change, now, playback.queue.progress())


func _sync_camp_purchase(player: Dictionary, playing: bool, events: Array) -> void:
	for card: Dictionary in player.scrolls:
		if not card.get("hidden", false) and card.instanceId not in _known_scrolls:
			_known_scrolls[card.instanceId] = true
			_receipt_kind = card.kind
			_receipt_id = card.instanceId
			_receipt_after_playback = playing
	if playing:
		# 治疗和出售后仍可继续买。只认本席旅商的结算，不接管其它旁白。
		for event: Dictionary in events:
			if event.get("playerId") == player.id and ((event.type == "playerHpChanged" and event.get("reason") == "shop") \
					or event.get("reason") in ["scrollSale", "equipmentSale"]):
				_receipt_kind = ""
				_receipt_id = ""
				_receipt_after_playback = true
		camp_shop_open = false
		if not _receipt_after_playback:
			close_camp_shop()
	elif _receipt_after_playback:
		camp_shop_open = true
		_receipt_after_playback = false


func _show_camp(player: Dictionary) -> void:
	emblem.texture = Sprites.scaled("tent", 24)
	kicker.text = "获得卷轴" if _reward_layout else "旅商补给"
	title.text = "%s持有 %d 金币  ·  生命 %d/%d" % [player.name, player.gold, player.hp, player.maxHp]
	details.text = "%d 金币" % player.gold
	if _reward_layout:
		# 连购两张同名卷轴也会翻开新牌，同一张的重复广播仍保留原节点。
		var receipt := LootCards.item("scroll", _receipt_kind, "旅商补给")
		receipt.instanceId = _receipt_id
		loot.present([receipt])
	else:
		counter.present(player, true, options.locked)
	for id: String in ["scroll", "healing"]:
		options.set_action(id, "", {"type": "buyShopItem", "item": id})
		_goods(id).show_supply(id == "scroll", player, _reward_layout, Hand.full(player, Rules.load_rules()))
	options.keep_order(["scroll", "healing"])


func _show_shop(shop: Dictionary, player: Dictionary, mine: bool, region: String, region_name: String) -> void:
	kicker.text = "沿途商栈"
	details.text = ("%d 金币" if mine else "选购者持有 %d 金币") % player.gold
	details.add_theme_font_size_override("font_size", 24 if mine else 12)
	_bind_offers(shop.offers, player, mine, region)
	if not mine:
		waiting.text = "等待%s选购……" % player.name
		waiting.show()
	counter.present(player, mine, options.locked, region_name)


func _bind_offers(offers: Array, player: Dictionary, mine: bool, region: String) -> void:
	var keys := []
	var full := mine and Hand.full(player, Rules.load_rules())
	for offer: Dictionary in offers:
		var key := "offer-%d" % offer.id
		keys.append(key)
		options.set_action(key, "", {"type": "buyShopOffer", "offerId": int(offer.id)})
		_goods(key).show_offer(offer, player.gold, mine, full, region)
	options.keep_order(keys)


func _goods(key: String) -> Card:
	var button := options.buttons[key]
	var goods := button.get_node_or_null("Goods") as Card
	if goods == null:
		goods = Card.new(button)
		if key.begins_with("offer-"):
			counter.watch(button, key)
	return goods


func _draw() -> void:
	wheel.draw_wheel(self)


func _mount_wheel() -> void:
	if wheel.visible:
		return
	var frame := Palette.wood_panel(20)
	frame.content_margin_left = 406
	add_theme_stylebox_override("panel", frame)
	set_anchors_preset(PRESET_CENTER)
	offset_left = -420
	offset_right = 420
	offset_top = -213
	offset_bottom = 213
	emblem.texture = Sprites.scaled("d6", 24)
	wheel.show()
	queue_redraw()


func animate_spin(event: Dictionary, progress: float) -> void:
	if _paid_spin.is_empty():
		return
	wheel.animate(_paid_spin, progress if event.get("id") == _paid_spin.id else 1.0)
	queue_redraw()


func _show_casino(casino: Dictionary, player: Dictionary, mine: bool, price: int, events: Array, hand_pending: bool) -> void:
	emblem.texture = Sprites.scaled("d6", 24)
	var result_ready := casino.has("result")
	if result_ready:
		var result: Dictionary = casino.result
		kicker.text = RESULT_TITLES[result.kind]
		title.text = "赌场转盘  ·  第 %d 次转动  ·  投入 %d 金币" % [casino.spins, result.price]
		match result.kind:
			"bust":
				loot.present([LootCards.item("bust", "", "", "指针停在空格")])
			"gold":
				var award := LootCards.item("gold", "", "转盘奖励", "+%d 金币" % result.amount)
				for ev: Dictionary in events:
					if ev.type == "goldChanged" and ev.playerId == casino.playerId and ev.get("reason") == "event" \
							and int(ev.to) - int(ev.from) == int(result.amount):
						award = LootCards.coins(ev, "转盘奖励")
				loot.present([award])
			"scroll", "equipment":
				loot.present([LootCards.by_name(result.kind, result.name, "转盘奖励")])
			"statGrowth":
				loot.present([LootCards.item("statGrowth", result.option, "转盘头奖")])
	else:
		kicker.text = "赌场转盘 · 第 %d 次转动" % (casino.spins + 1)
		title.text = "%s持有 %d 金币" % [player.name, player.gold]
		var balance := "还差 %d 金币" % (price - player.gold) if player.gold < price else "转动后剩余 %d 金币" % (player.gold - price)
		details.text = "本次价格 · %d 金币    %s" % [price, balance]
	if not mine:
		waiting.text = "等待%s确认转盘结果……" % player.name if result_ready else "等待%s决定是否转动轮盘……" % player.name
		waiting.show()
		options.keep_order([])
	elif result_ready:
		var label := "确认结果" if casino.result.kind == "bust" else "收下奖励"
		_claim("acknowledgeCasinoResult", "整理手牌" if hand_pending else label, "result")
		options.keep_order(["result"])
	else:
		options.set_action("spin", "转动轮盘", {"type": "spinCasino"}, player.gold < price)
		options.set_action("leaveCasino", "离开赌场", {"type": "leaveCasino"})
		options.keep_order(["spin", "leaveCasino"])
		options.columns = 2
		options.buttons.spin.custom_minimum_size.y = 38
		Palette.style_primary_button(options.buttons.spin, 12)
		Palette.style_ghost_button(options.buttons.leaveCasino)
