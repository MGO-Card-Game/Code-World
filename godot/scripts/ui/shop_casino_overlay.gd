class_name ShopCasinoOverlay
extends "res://scripts/ui/reward_modal.gd"

signal camp_exit_requested

const Playback = preload("res://scripts/anim/playback_controller.gd")
const RESULT_TITLES := {"bust": "一无所获", "gold": "金币入袋", "scroll": "获得卷轴", "equipment": "获得装备", "statGrowth": "永久成长"}

var leave_camp := Button.new()
var leave_shop := Button.new()
var camp_shop_open := false
var _camp_turn := -1
var _known_scrolls := {}
var _receipt_kind := ""
var _receipt_after_playback := false


func _ready() -> void:
	super._ready()
	skip.hide()
	leave_camp.text = "离开旅商"
	leave_shop.text = "离开商栈"
	for button: Button in [leave_camp, leave_shop]:
		column.add_child(button)
		Palette.style_ghost_button(button)
		button.custom_minimum_size.y = 30
	leave_shop.pressed.connect(func() -> void:
		if leave_shop.is_visible_in_tree():
			action_requested.emit({"type":"leaveShop"}))
	leave_camp.pressed.connect(func() -> void:
		if leave_camp.is_visible_in_tree():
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
	_receipt_after_playback = false


func set_game_state(state: Dictionary, viewer: String, playback: Playback) -> void:
	var kind: String = "" if state.is_empty() else state.phase.kind
	var key := []
	if kind == "shop":
		key = [kind, state.turn, state.phase.shop.playerId, state.phase.shop.tileIndex, viewer]
	elif kind == "casino":
		key = [kind, state.turn, state.phase.casino.playerId, state.phase.casino.tileIndex, state.phase.casino.spins, state.phase.casino.has("result"), viewer]
	_set_phase_key(key)
	var playing := playback.is_playing()
	var battle_clear := playback.lingering_battle.is_empty()
	if _camp_turn >= 0:
		if kind != "turnComplete" or state.turn != _camp_turn or not state.get("canUseCampShop", false) or not battle_clear:
			close_camp_shop()
		else:
			_sync_camp_purchase(state.players[viewer], playing)
	visible = battle_clear and not playing and (kind in ["shop", "casino"] or camp_shop_open)
	var result: bool = kind == "casino" and state.phase.casino.has("result")
	var receipt := camp_shop_open and not _receipt_kind.is_empty()
	_set_reward_layout(result or receipt)
	var camp_actions: Container = options if receipt else column
	if leave_camp.get_parent() != camp_actions:
		leave_camp.reparent(camp_actions, false)
		leave_camp.custom_minimum_size.x = 114 if receipt else 0
	if not visible:
		return
	if not _reward_layout:
		_set_inset(Vector2(0.1, 0.08) if kind == "shop" else Vector2(0.23, 0.24))
	options.columns = 3 if receipt else (2 if kind == "shop" else 1)
	leave_camp.visible = camp_shop_open
	leave_shop.visible = kind == "shop" and state.phase.shop.playerId == viewer
	waiting.hide()
	match kind:
		"shop":
			var shop: Dictionary = state.phase.shop
			_show_shop(shop, state.players[shop.playerId], shop.playerId == viewer)
		"casino":
			var casino: Dictionary = state.phase.casino
			_show_casino(casino, state.players[casino.playerId], casino.playerId == viewer, state.casinoSpinPrice, state.get("lastEvents", []))
		"turnComplete":
			_show_camp(state.players[viewer])


func _sync_camp_purchase(player: Dictionary, playing: bool) -> void:
	for card: Dictionary in player.scrolls:
		if not card.get("hidden", false) and card.instanceId not in _known_scrolls:
			_known_scrolls[card.instanceId] = true
			_receipt_kind = card.kind
			_receipt_after_playback = playing
	if playing:
		camp_shop_open = false
		if not _receipt_after_playback:
			close_camp_shop()
	elif _receipt_after_playback:
		# The server delivered the new card together with its purchase animation.
		camp_shop_open = true
		_receipt_after_playback = false


func _show_camp(player: Dictionary) -> void:
	var prices := Catalog.camp_shop_info()
	emblem.texture = Sprites.scaled("tent", 24)
	kicker.text = "获得卷轴" if _reward_layout else "安全营地 · 旅商补给"
	title.text = "%s持有 %d 金币" % [player.name, player.gold]
	details.text = "生命 %d/%d" % [player.hp, player.maxHp]
	if _reward_layout:
		title.text += "  ·  " + details.text
		loot.present([LootCards.item("scroll", _receipt_kind, "旅商补给")])
	options.set_action("scroll", "神秘卷轴 · %d 金币" % prices.scrollPrice,
		{"type": "buyShopItem", "item": "scroll"}, player.gold < prices.scrollPrice, Sprites.scaled("scroll", 24))
	options.set_action("healing", "恢复生命 · %d 点 · %d 金币" % [prices.healingAmount, prices.healingPrice],
		{"type": "buyShopItem", "item": "healing"}, player.hp >= player.maxHp or player.gold < prices.healingPrice, Sprites.scaled("heart", 24))
	options.keep_order(["scroll", "healing"])
	for button: Button in options.buttons.values():
		button.custom_minimum_size.x = 236 if _reward_layout else 0


func _show_shop(shop: Dictionary, player: Dictionary, mine: bool) -> void:
	emblem.texture = Sprites.scaled("bag", 24)
	kicker.text = "沿途商栈"
	title.text = "%s正在挑选商品" % player.name
	details.text = "持有 %d 金币" % player.gold
	var keys := []
	for offer: Dictionary in shop.offers:
		var key := "offer-%d" % offer.id
		keys.append(key)
		var sold: bool = offer.get("sold", false)
		var price := "已售罄" if sold else "%d 金币" % offer.price
		if not sold and mine and player.gold < offer.price:
			price += " · 金币不足"
		var stock: Dictionary = offer.stock
		var icon: Texture2D
		var concealed: bool = stock.type == "scroll" and (not mine or not stock.has("kind") or stock.get("hidden", false))
		match stock.type:
			"scroll":
				if not concealed:
					icon = Sprites.scroll_thumbnail(stock.kind)
			"equipment":
				icon = Sprites.equipment_icon(Catalog.equipment_info(stock.kind).get("category", ""))
			"statGrowth":
				icon = Sprites.scaled("star", 24)
		var caption := "一张卷轴 · 牌面仅对正在选购的玩家可见" if concealed else _stock_text(stock)
		options.set_action(key, "%s\n%s" % [caption, price],
			{"type": "buyShopOffer", "offerId": int(offer.id)}, not mine or sold or concealed or player.gold < offer.price, icon)
	if not mine:
		waiting.text = "等待%s选购……" % player.name
		waiting.show()
	options.keep_order(keys)


func _stock_text(stock: Dictionary) -> String:
	var info: Dictionary
	var category: String
	match stock.type:
		"scroll":
			info = Catalog.scroll_info(stock.kind)
			category = "明牌卷轴"
		"equipment":
			info = Catalog.equipment_info(stock.kind)
			category = info.get("categoryName", "装备")
		"statGrowth":
			info = Catalog.stat_growth_info(stock.option)
			return "永久成长 · %s\n%s" % [info.name, info.description]
	return category if info.is_empty() else "%s · %s · %s\n%s" % [category, info.rarity, info.name, card_description(info)]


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
