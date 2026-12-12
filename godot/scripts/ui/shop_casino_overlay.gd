class_name ShopCasinoOverlay
extends "res://scripts/ui/phase_modal.gd"

signal camp_exit_requested

const Playback = preload("res://scripts/anim/playback_controller.gd")
const RESULT_TITLES := {"bust": "一无所获", "gold": "金币入袋", "scroll": "获得卷轴", "equipment": "获得装备", "statGrowth": "永久成长"}

var details := Label.new()
var options := ActionList.new()
var waiting := Label.new()
var leave_camp := Button.new()
var leave_shop := Button.new()
var camp_shop_open := false
var _camp_turn := -1
var _known_scrolls := {}
var _receipt := ""
var _receipt_kind := ""
var _receipt_after_playback := false


func _ready() -> void:
	skip.hide()
	details.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	details.add_theme_constant_override("line_spacing", 6)
	waiting.add_theme_color_override("font_color", Palette.MUTED)
	leave_camp.text = "离开旅商"
	leave_shop.text = "离开商栈"
	for control: Control in [details, options, waiting]:
		body.add_child(control)
	for button: Button in [leave_camp, leave_shop]:
		column.add_child(button)
		Palette.style_ghost_button(button)
		button.custom_minimum_size.y = 30
	leave_shop.pressed.connect(func() -> void:
		if leave_shop.is_visible_in_tree():
			action_requested.emit({"type":"leaveShop"}))
	options.chosen.connect(action_requested.emit)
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
	_receipt = ""
	_receipt_kind = ""
	_receipt_after_playback = false


func set_game_state(state: Dictionary, viewer: String, playback: Playback) -> void:
	var kind: String = "" if state.is_empty() else state.phase.kind
	phase_key = []
	if kind == "shop":
		phase_key = [kind, state.turn, state.phase.shop.playerId, state.phase.shop.tileIndex, viewer]
	elif kind == "casino":
		phase_key = [kind, state.turn, state.phase.casino.playerId, state.phase.casino.tileIndex, state.phase.casino.spins, state.phase.casino.has("result"), viewer]
	var playing := playback.is_playing()
	var battle_clear := playback.lingering_battle.is_empty()
	if _camp_turn >= 0:
		if kind != "turnComplete" or state.turn != _camp_turn or not state.get("canUseCampShop", false) or not battle_clear:
			close_camp_shop()
		else:
			_sync_camp_purchase(state.players[viewer], playing)
	visible = battle_clear and not playing and (kind in ["shop", "casino"] or camp_shop_open)
	if not visible:
		return
	# 货架两列并排，退出始终固定在滚动区下方。单个转盘结果只需紧凑窗口。
	var inset := Vector2(0.1, 0.08) if kind == "shop" else Vector2(0.23, 0.24)
	set_anchor_and_offset(SIDE_LEFT, inset.x, 0)
	set_anchor_and_offset(SIDE_RIGHT, 1.0 - inset.x, 0)
	set_anchor_and_offset(SIDE_TOP, inset.y, 0)
	set_anchor_and_offset(SIDE_BOTTOM, 1.0 - inset.y, 0)
	options.columns = 2 if kind == "shop" else 1
	leave_camp.visible = camp_shop_open
	leave_shop.visible = kind == "shop" and state.phase.shop.playerId == viewer
	waiting.hide()
	match kind:
		"shop":
			var shop: Dictionary = state.phase.shop
			_show_shop(shop, state.players[shop.playerId], shop.playerId == viewer)
		"casino":
			var casino: Dictionary = state.phase.casino
			_show_casino(casino, state.players[casino.playerId], casino.playerId == viewer, state.casinoSpinPrice)
		"turnComplete":
			_show_camp(state.players[viewer])


func _sync_camp_purchase(player: Dictionary, playing: bool) -> void:
	for card: Dictionary in player.scrolls:
		if not card.get("hidden", false) and card.instanceId not in _known_scrolls:
			_known_scrolls[card.instanceId] = true
			var info := Catalog.scroll_info(card.kind)
			_receipt_kind = card.kind
			_receipt = "获得卷轴 · %s\n%s" % [info.name, card_description(info)]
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
	emblem.texture = Sprites.scaled("tent", 24) if _receipt_kind.is_empty() else Sprites.scroll_thumbnail(_receipt_kind)
	kicker.text = "安全营地 · 旅商补给"
	title.text = "%s持有 %d 金币" % [player.name, player.gold]
	details.text = "生命 %d/%d" % [player.hp, player.maxHp]
	if not _receipt.is_empty():
		details.text += "\n" + _receipt
	options.set_action("scroll", "神秘卷轴 · %d 金币" % prices.scrollPrice,
		{"type": "buyShopItem", "item": "scroll"}, player.gold < prices.scrollPrice, Sprites.scaled("scroll", 24))
	options.set_action("healing", "恢复生命 · %d 点 · %d 金币" % [prices.healingAmount, prices.healingPrice],
		{"type": "buyShopItem", "item": "healing"}, player.hp >= player.maxHp or player.gold < prices.healingPrice, Sprites.scaled("heart", 24))
	options.keep_order(["scroll", "healing"])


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


func _show_casino(casino: Dictionary, player: Dictionary, mine: bool, price: int) -> void:
	emblem.texture = Sprites.scaled("d6", 24)
	var result_ready := casino.has("result")
	if result_ready:
		var result: Dictionary = casino.result
		kicker.text = "赌场转盘 · 第 %d 次转动" % casino.spins
		title.text = RESULT_TITLES[result.kind]
		match result.kind:
			"bust":
				details.text = "投入 %d 金币，指针停在空格。" % result.price
			"gold":
				emblem.texture = Sprites.scaled("coin", 24)
				details.text = "投入 %d 金币，赢得 %d 金币。" % [result.price, result.amount]
			"scroll":
				var label: String = result.name if mine else result.get("publicName", "一张卷轴")
				details.text = "%s已放入行囊。" % label
				if mine:
					emblem.texture = Sprites.scroll_thumbnail(Catalog.scroll_kind_by_name(label))
			"equipment":
				emblem.texture = Sprites.scaled("bag", 24)
				details.text = "%s已放入行囊。" % result.name
			"statGrowth":
				emblem.texture = Sprites.scaled("star", 24)
				var growth := Catalog.stat_growth_info(result.option)
				details.text = "%s\n%s" % [growth.name, growth.description]
	else:
		kicker.text = "赌场转盘 · 第 %d 次转动" % (casino.spins + 1)
		title.text = "%s持有 %d 金币" % [player.name, player.gold]
		details.text = "本次价格 · %d 金币" % price
	if not mine:
		waiting.text = "等待%s确认转盘结果……" % player.name if result_ready else "等待%s决定是否转动轮盘……" % player.name
		waiting.show()
		options.keep_order([])
	elif result_ready:
		options.set_action("result", "确认结果", {"type": "acknowledgeCasinoResult"})
		options.keep_order(["result"])
	else:
		options.set_action("spin", "转动轮盘", {"type": "spinCasino"}, player.gold < price)
		options.set_action("leaveCasino", "离开赌场", {"type": "leaveCasino"})
		options.keep_order(["spin", "leaveCasino"])
