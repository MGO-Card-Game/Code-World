extends RefCounted

const Economy = preload("res://scripts/shared/rules/economy.gd")
const Growth = preload("res://scripts/shared/rules/growth.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const Random = preload("res://scripts/shared/rules/random.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const State = preload("res://scripts/shared/rules/state.gd")
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")


static func variable_shop_price(base_price: int, random_value: float, data: Dictionary) -> int:
	var bounded := clampf(random_value, 0.0, 0.999999999)
	return Economy.round_gold(base_price * (data.shop.priceMin + bounded * data.shop.priceSpan), data)


static func stat_growth_shop_price(stat_purchases: int, data: Dictionary) -> int:
	var prices: Dictionary = data.shop.prices.statGrowth
	return Economy.round_gold(prices.base * pow(prices.multiplier, maxi(0, stat_purchases)), data)


static func roll_shop_stock(state: Dictionary, player: Dictionary, data: Dictionary) -> Dictionary:
	var prices: Dictionary = data.shop.prices
	var tier: String = Economy.stage_rewards(state.map.tiles[player.position].region, data).shop
	var scroll := Resources.pick_scroll(state, data, tier)
	var scroll_base: int = prices.scroll[data.scrolls[scroll].rarity]
	var offers := [{"id": 0, "stock": {"type": "scroll", "kind": scroll},
		"price": variable_shop_price(scroll_base, State.next_random(state), data)}]
	for category: String in data.shop.categories:
		var gear := Resources.pick_equipment(state, data, tier, "", category)
		var gear_base: int = prices.equipment[data.equipment[gear].rarity]
		offers.append({"id": offers.size(), "stock": {"type": "equipment", "kind": gear},
			"price": variable_shop_price(gear_base, State.next_random(state), data)})
	var options: Array = data.growth.options
	var option: String = options[Random.index(state, options.size())]
	offers.append({"id": offers.size(), "stock": {"type": "statGrowth", "option": option},
		"price": stat_growth_shop_price(player.statPurchases, data)})
	return {"playerId": player.id, "tileIndex": player.position, "offers": offers, "resaleId": state.nextEventId}


static func buy_shop_offer(state: Dictionary, offer_id: Variant, data: Dictionary) -> bool:
	if state.phase.kind != "shop" or typeof(offer_id) not in [TYPE_INT, TYPE_FLOAT]:
		return false
	if offer_id is float and offer_id != floorf(offer_id):
		return false
	var shop: Dictionary = state.phase.shop
	var player: Dictionary = state.players.get(shop.playerId, {})
	if player.is_empty() or player.position != shop.tileIndex:
		return false
	var offer := {}
	for candidate: Dictionary in shop.offers:
		if candidate.id == offer_id:
			offer = candidate
			break
	if offer.is_empty() or offer.get("sold", false):
		return false
	var stock: Dictionary = offer.stock
	if stock.type == "scroll" and (not data.scrolls.has(stock.get("kind")) or Hand.full(player, data)):
		return false
	if not Economy.spend_gold(state, player, offer.price, "shop"):
		return false
	offer.sold = true
	var paid := "%s在商栈花费 %d 金币" % [player.name, offer.price]
	match stock.type:
		"scroll":
			var reward := Resources.grant_scroll(state, player, data, stock.kind)
			Resources.announce_reward(state, paid + "购买了", reward, data)
		"equipment":
			var reward := Resources.grant_equipment(state, player, data, stock.kind, {"kind": "shop", "shop": shop})
			if reward.is_empty():
				return false
			Resources.announce_reward(state, paid + "购买了", reward, data)
		"statGrowth":
			if not Growth.apply_stat_growth(state, player, stock.option, data):
				return false
			player.statPurchases += 1
			State.add_history(state, "%s，获得%s。" % [paid, data.growth.stats[stock.option].name], {}, data.limits.history)
		_:
			return Handlers.reject(state, Handlers.Registry.rejection("Unsupported shop stock: " + str(stock.type)))
	return true


static func sell_scrolls(state: Dictionary, action: Dictionary, data: Dictionary) -> bool:
	var player: Dictionary = state.players[State.landing_player_id(state)]
	if state.phase.kind == "shop":
		var shop: Dictionary = state.phase.shop
		if shop.playerId != player.id or shop.tileIndex != player.position:
			return false
	elif not Economy.can_use_shop(state, player):
		return false
	var picked := Hand.selection(player.scrolls, action.get("instanceIds"))
	if picked.is_empty():
		return false
	var total := 0
	for card: Dictionary in picked.values():
		var price := Hand.sale_price(card, data)
		if price <= 0 or (Hand.needs_confirmation(card, data) and not is_same(action.get("accept"), true)):
			return false
		total += price
	# 固定回收价，不套用商栈浮动、十位取整或金币赐福。公开记录中只写数量与总额。
	player.scrolls = player.scrolls.filter(func(card): return not picked.has(card.instanceId))
	var before: int = player.gold
	player.gold += total
	State.emit(state, {"type":"goldChanged", "playerId":player.id, "from":before, "to":player.gold, "reason":"scrollSale"})
	State.add_history(state, "%s出售了 %d 张卷轴，获得 %d 金币。" % [player.name, picked.size(), total], {}, data.limits.history)
	return true


static func leave_shop(state: Dictionary, data: Dictionary) -> bool:
	if state.phase.kind != "shop":
		return false
	var player: Dictionary = state.players.get(state.phase.shop.playerId, {})
	if player.is_empty():
		return false
	state.phase = {"kind": "turnComplete"}
	State.add_history(state, "%s离开商栈。" % player.name, {}, data.limits.history)
	return true
