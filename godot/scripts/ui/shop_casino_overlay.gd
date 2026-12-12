class_name ShopCasinoOverlay
extends "res://scripts/ui/reward_modal.gd"

signal camp_exit_requested

const Playback = preload("res://scripts/anim/playback_controller.gd")
const Counter = preload("res://scripts/ui/shop_counter.gd")
const Card = preload("res://scripts/ui/shop_card.gd")
const Scenery = preload("res://scripts/ui/shop_scenery.gd")
const Art = preload("res://scripts/ui/shop_art.gd")
const RESULT_TITLES := {"bust": "一无所获", "gold": "金币入袋", "scroll": "获得卷轴", "equipment": "获得装备", "statGrowth": "永久成长"}

var leave_camp := Button.new()
var leave_shop := Button.new()
var counter := Counter.new()
var scenery := Scenery.new()
var camp_shop_open := false
var _camp_turn := -1
var _known_scrolls := {}
var _receipt_kind := ""
var _receipt_id := ""
var _receipt_after_playback := false


func _ready() -> void:
	super._ready()
	add_child(counter)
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
	var battle_clear := playback.lingering_battle.is_empty()
	if _camp_turn >= 0:
		if kind != "turnComplete" or state.turn != _camp_turn or viewer != state.activePlayerId \
				or not state.get("canUseCampShop", false) or not battle_clear:
			close_camp_shop()
		else:
			_sync_camp_purchase(state.players[viewer], playing, state.get("lastEvents", []))
	var key := []
	if kind == "shop":
		key = [kind, state.turn, state.phase.shop.playerId, state.phase.shop.tileIndex, viewer]
	elif kind == "casino":
		var casino: Dictionary = state.phase.casino
		key = [kind, state.turn, casino.playerId, casino.tileIndex, casino.spins, casino.has("result"), viewer]
	elif _camp_turn >= 0:
		key = ["campShop", _camp_turn, viewer]
	var receipt := _camp_turn >= 0 and not _receipt_kind.is_empty()
	var browsing := kind == "shop" or (_camp_turn >= 0 and not receipt)
	if not browsing or key != phase_key:
		counter.unmount(self)
	_set_phase_key(key)
	_set_reward_layout(receipt or (kind == "casino" and state.phase.casino.has("result")))
	if receipt and leave_camp.get_parent() != options:
		leave_camp.reparent(options, false)
		leave_camp.custom_minimum_size.x = 114
	elif not receipt and leave_camp.get_parent() == options:
		leave_camp.reparent(column, false)
		leave_camp.custom_minimum_size.x = 0
	visible = battle_clear and not playing and not playback.waiting_for_landing() and not key.is_empty()
	if not visible:
		return
	options.locked = pending
	leave_camp.disabled = pending
	leave_shop.disabled = pending
	leave_camp.visible = camp_shop_open
	leave_shop.visible = kind == "shop" and state.phase.shop.playerId == viewer
	waiting.hide()
	if browsing:
		counter.mount(self, camp_shop_open)
	else:
		options.columns = 3 if receipt else 1
	match kind:
		"shop":
			var shop: Dictionary = state.phase.shop
			var region := Art.region(state.map, shop.tileIndex)
			var region_name := ""
			for area: Dictionary in state.map.regions:
				if area.id == region:
					region_name = area.name
					break
			_show_shop(shop, state.players[shop.playerId], shop.playerId == viewer, region, region_name)
		"casino":
			if not _reward_layout:
				_set_inset(Vector2(0.23, 0.24))
			var casino: Dictionary = state.phase.casino
			_show_casino(casino, state.players[casino.playerId], casino.playerId == viewer, state.casinoSpinPrice, state.get("lastEvents", []))
		"turnComplete":
			_show_camp(state.players[viewer])


## 只有本席真正支付后才会出现扣款提示。领取装备或卷轴时只绘制场景，前景交给领奖弹层。
func sync_scenery(state: Dictionary, viewer: String, playback: Playback, outcome: bool, bag: bool) -> void:
	var phase: Dictionary = state.phase
	if phase.kind == "equipmentChoice":
		phase = phase.choice.get("resume", {})
	var place := ""
	if phase.get("kind") == "shop":
		place = Art.region(state.map, phase.shop.tileIndex)
	elif _camp_turn >= 0:
		place = "camp"
	var change := {}
	var now := playback.queue.current_event()
	if not place.is_empty() and playback.is_playing() and not outcome and not bag:
		for event: Dictionary in state.get("lastEvents", []):
			if event.get("reason") != "shop" or event.get("playerId") != viewer or int(event.id) > int(now.get("id", -1)):
				continue
			if (event.type == "goldChanged" and event.to < event.from) or (event.type == "playerHpChanged" and not change.is_empty()):
				change = event
	if not visible and not outcome and not bag and change.is_empty():
		place = ""
	scenery.present(place, outcome or _reward_layout or not change.is_empty(), change, now, playback.queue.progress())


func _sync_camp_purchase(player: Dictionary, playing: bool, events: Array) -> void:
	for card: Dictionary in player.scrolls:
		if not card.get("hidden", false) and card.instanceId not in _known_scrolls:
			_known_scrolls[card.instanceId] = true
			_receipt_kind = card.kind
			_receipt_id = card.instanceId
			_receipt_after_playback = playing
	if playing:
		# 治疗结算后仍能继续买。只认本席旅商的回血事件，不接管其它旁白。
		for event: Dictionary in events:
			if event.type == "playerHpChanged" and event.get("reason") == "shop" and event.playerId == player.id:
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
	kicker.text = "获得卷轴" if _reward_layout else "安全营地 · 旅商补给"
	title.text = "%s持有 %d 金币  ·  生命 %d/%d" % [player.name, player.gold, player.hp, player.maxHp]
	details.text = "%d 金币" % player.gold
	if _reward_layout:
		# 连购两张同名卷轴也会翻开新牌，同一张的重复广播仍保留原节点。
		var receipt := LootCards.item("scroll", _receipt_kind, "旅商补给")
		receipt.instanceId = _receipt_id
		loot.present([receipt])
	else:
		counter.present("camp", player, true, options.locked)
	for id: String in ["scroll", "healing"]:
		options.set_action(id, "", {"type": "buyShopItem", "item": id})
		_goods(id).show_supply(id == "scroll", player, _reward_layout)
	options.keep_order(["scroll", "healing"])


func _show_shop(shop: Dictionary, player: Dictionary, mine: bool, region: String, region_name: String) -> void:
	kicker.text = "沿途商栈"
	details.text = ("%d 金币" if mine else "选购者持有 %d 金币") % player.gold
	details.add_theme_font_size_override("font_size", 24 if mine else 12)
	var keys := []
	for offer: Dictionary in shop.offers:
		var key := "offer-%d" % offer.id
		keys.append(key)
		options.set_action(key, "", {"type": "buyShopOffer", "offerId": int(offer.id)})
		_goods(key).show_offer(offer, player.gold, mine)
	options.keep_order(keys)
	if not mine:
		waiting.text = "等待%s选购……" % player.name
		waiting.show()
	counter.present(region, player, mine, options.locked, region_name)


func _goods(key: String) -> Card:
	var button := options.buttons[key]
	var goods := button.get_node_or_null("Goods") as Card
	if goods == null:
		goods = Card.new(button)
		if key.begins_with("offer-"):
			counter.watch(button, key)
	return goods


func _show_casino(casino: Dictionary, player: Dictionary, mine: bool, price: int, events: Array) -> void:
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
				loot.present([LootCards.by_name(result.kind, result.name, "转盘奖励", mine)])
			"statGrowth":
				loot.present([LootCards.item("statGrowth", result.option, "转盘头奖")])
	else:
		kicker.text = "赌场转盘 · 第 %d 次转动" % (casino.spins + 1)
		title.text = "%s持有 %d 金币" % [player.name, player.gold]
		details.text = "本次价格 · %d 金币" % price
	if not mine:
		waiting.text = "等待%s确认转盘结果……" % player.name if result_ready else "等待%s决定是否转动轮盘……" % player.name
		waiting.show()
		options.keep_order([])
	elif result_ready:
		_claim("acknowledgeCasinoResult", "确认结果" if casino.result.kind == "bust" else "收下奖励", "result")
		options.keep_order(["result"])
	else:
		options.set_action("spin", "转动轮盘", {"type": "spinCasino"}, player.gold < price)
		options.set_action("leaveCasino", "离开赌场", {"type": "leaveCasino"})
		options.keep_order(["spin", "leaveCasino"])
