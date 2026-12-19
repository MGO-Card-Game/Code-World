extends RefCounted

const Economy = preload("res://scripts/shared/rules/economy.gd")
const Growth = preload("res://scripts/shared/rules/growth.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const Random = preload("res://scripts/shared/rules/random.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const State = preload("res://scripts/shared/rules/state.gd")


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
	return {"playerId": player.id, "tileIndex": player.position, "offers": offers}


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
	if stock.type == "scroll" and not data.scrolls.has(stock.get("kind")):
		return false
	if not Economy.spend_gold(state, player, offer.price, "shop"):
		return false
	offer.sold = true
	var paid := "%s在商栈花费 %d 金币" % [player.name, offer.price]
	match stock.type:
		"scroll":
			var reward := Resources.grant_scroll(state, player, data, stock.kind)
			Resources.announce_reward(state, player, paid + "购买了", reward, data)
		"equipment":
			var reward := Resources.grant_equipment(state, player, data, stock.kind, {"kind": "shop", "shop": shop})
			if reward.is_empty():
				return false
			Resources.announce_reward(state, player, paid + "购买了", reward, data)
		"statGrowth":
			if not Growth.apply_stat_growth(state, player, stock.option, data):
				return false
			player.statPurchases += 1
			State.add_history(state, "%s，获得%s。" % [paid, data.growth.stats[stock.option].name], {}, data.limits.history)
		_:
			return Handlers.reject(state, Handlers.Registry.rejection("Unsupported shop stock: " + str(stock.type)))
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
