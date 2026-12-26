extends RefCounted

const Stages = preload("res://scripts/shared/rules/stages.gd")
const State = preload("res://scripts/shared/rules/state.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Progress = preload("res://scripts/shared/data/equipment_progress.gd")
const Random = preload("res://scripts/shared/rules/random.gd")


static func stage_rewards(stage_id: String, data: Dictionary) -> Dictionary:
	# 缺少地区的旧战斗沿用山脚档，不从玩家结算时的位置推断。
	var stages: Dictionary = data.economy.stageRewards
	return stages.get(stage_id, stages.foothill)


static func round_gold(price: float, data: Dictionary) -> int:
	var scale: int = data.economy.goldScale
	return floori(price / scale + 0.5) * scale


static func gold_gain(player: Dictionary, base_amount: float, data: Dictionary) -> int:
	var multiplier := 1.0
	for blessing: Dictionary in player.blessings:
		var blessing_multiplier := 1.0
		for effect: Dictionary in data.blessings[blessing.kind].get("effects", []):
			if effect.type == "goldGainMultiplier":
				blessing_multiplier *= float(effect.multiplier)
		multiplier *= blessing_multiplier
	return maxi(0, floori(maxi(0, floori(base_amount)) * multiplier))


static func grant_gold(state: Dictionary, player: Dictionary, base_amount: float, reason: String, data: Dictionary) -> int:
	return credit_gold(state, player, gold_gain(player, base_amount, data), reason)


## 返还已扣除的金币时按原额入账，只有新收益才应用赐福倍率。
static func credit_gold(state: Dictionary, player: Dictionary, amount: int, reason: String) -> int:
	if amount <= 0:
		return 0
	var before: int = player.gold
	player.gold += amount
	State.emit(state, {"type": "goldChanged", "playerId": player.id, "from": before, "to": player.gold, "reason": reason})
	return amount


static func boss_key_price(board: Dictionary, stage_id: String, data: Dictionary) -> int:
	return (Stages.stage_index(board, stage_id) + 1) * int(data.economy.bossKeyPerStage)


static func spend_gold(state: Dictionary, player: Dictionary, amount: int, reason: String) -> bool:
	if amount <= 0 or player.gold < amount:
		return false
	var before: int = player.gold
	player.gold -= amount
	State.emit(state, {"type": "goldChanged", "playerId": player.id, "from": before, "to": player.gold, "reason": reason})
	return true


static func salvage_equipment(state: Dictionary, player: Dictionary, item: Dictionary, data: Dictionary) -> int:
	# 放弃新品和换下旧装备均按商栈基价折算，再由 grant_gold 计入点石成金。
	var base: int = data.economy.equipmentSalvage[Progress.rarity(item, data)]
	var amount := floori(base * data.economy.equipmentResale.autoSalvagePercent / 100.0)
	return grant_gold(state, player, amount, "salvage", data)


static func can_sell_equipment(state: Dictionary, player: Dictionary) -> bool:
	if player.id != State.landing_player_id(state) or player.equipment.is_empty():
		return false
	var kind: String = state.phase.kind
	if kind not in ["shop", "forge"]:
		return can_use_shop(state, player)
	var visit: Dictionary = state.phase[kind]
	return visit.playerId == player.id and visit.tileIndex == player.position


## 商栈和铁匠铺按进店编号报价，旅商在同一回合、同一地点沿用同一份报价。
## 使用独立随机序列，查看、回座及成交均不改变正常对局的随机数。
static func equipment_resale_prices(state: Dictionary, player: Dictionary, data: Dictionary) -> Dictionary:
	var kind: String = state.phase.kind
	var visit: Dictionary = state.phase.get(kind, {})
	var key := "resale/%d/%d/%d/%d" % [state.map.seed, state.turn, player.position, visit.get("resaleId", 0)]
	var cursor := {"rngSeed": Random.normalize(key.hash())}
	var config: Dictionary = data.economy.equipmentResale
	var premium := int(config.forgePremiumPercent) if kind == "forge" else 0
	var prices := {}
	for tier: String in data.rarity.order:
		var base := floori(int(data.economy.equipmentSalvage[tier]) * (100 + premium) / 100.0)
		var spread := floori(base * int(config.spreadPercent) / 100.0)
		prices[tier] = base + Random.index(cursor, 2 * spread + 1) - spread
	return prices


static func sell_equipment(state: Dictionary, action: Dictionary, data: Dictionary) -> bool:
	var player: Dictionary = state.players[State.landing_player_id(state)]
	if not can_sell_equipment(state, player) or not is_same(action.get("accept"), true) \
			or action.get("equipmentId") is not String or action.equipmentId.is_empty():
		return false
	var prices := equipment_resale_prices(state, player, data)
	var item := Resources.remove_equipment_stats(state, player, action.equipmentId, data)
	if item.is_empty():
		return false
	var amount := grant_gold(state, player, prices[Progress.rarity(item, data)], "equipmentSale", data)
	State.add_history(state, "%s回收了「%s」，获得 %d 金币。" % [
		player.name, data.equipment[item.kind].name, amount], {}, data.limits.history)
	return true


static func pvp_gold_transfer_amount(loser: Dictionary, data: Dictionary) -> int:
	return floori(maxi(0, floori(loser.gold)) * float(data.economy.pvpTransferPercent) / 100)


static func transfer_gold(state: Dictionary, payer: Dictionary, recipient: Dictionary, requested: float, reason: String) -> int:
	var amount := maxi(0, mini(floori(requested), floori(payer.gold)))
	if amount > 0:
		var from_before: Variant = payer.gold
		var to_before: Variant = recipient.gold
		payer.gold -= amount
		recipient.gold += amount
		State.emit(state, {"type": "goldChanged", "playerId": payer.id, "from": from_before, "to": payer.gold, "reason": reason})
		State.emit(state, {"type": "goldChanged", "playerId": recipient.id, "from": to_before, "to": recipient.gold, "reason": reason})
	return amount


static func transfer_pvp_gold(state: Dictionary, loser: Dictionary, winner: Dictionary, data: Dictionary) -> int:
	return transfer_gold(state, loser, winner, pvp_gold_transfer_amount(loser, data), "pvpTransfer")


static func can_use_shop(state: Dictionary, player: Dictionary) -> bool:
	if player.id != state.activePlayerId:
		return false
	var position: int = player.position
	if position < 0 or position >= state.map.tiles.size():
		return false
	var tile: String = state.map.tiles[position].type
	return (tile == "gate" and state.phase.kind in ["awaitingRoll", "turnComplete"]) \
		or (tile == "start" and state.phase.kind == "turnComplete")


static func buy_shop_item(state: Dictionary, item: Variant, data: Dictionary) -> bool:
	var player: Dictionary = state.players.get(state.activePlayerId, {})
	if player.is_empty() or not can_use_shop(state, player):
		return false
	var shop: Dictionary = data.economy.shop
	var place: String = state.map.tiles[player.position].label
	if item == "scroll":
		if Resources.Hand.full(player, data):
			return false
		if not spend_gold(state, player, shop.scroll.price, "shop"):
			return false
		var reward := Resources.grant_scroll(state, player, data)
		var prefix := "%s在%s花费 %d 金币购买了" % [player.name, place, shop.scroll.price]
		Resources.announce_reward(state, prefix, reward, data)
		return true
	if item != "healing" or player.hp >= player.maxHp or not spend_gold(state, player, shop.healing.price, "shop"):
		return false
	var hp_before: int = player.hp
	player.hp = mini(player.maxHp, hp_before + int(shop.healing.amount))
	State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": hp_before, "to": player.hp,
		"maxHp": player.maxHp, "reason": "shop"})
	State.add_history(state, "%s在%s花费 %d 金币，恢复了 %d 点生命。" % [player.name, place, shop.healing.price, player.hp - hp_before],
		{}, data.limits.history)
	return true
