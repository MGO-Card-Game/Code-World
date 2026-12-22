extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Progress = preload("res://scripts/shared/data/equipment_progress.gd")


static func _owned(items: Array, id: Variant) -> Dictionary:
	for item: Dictionary in items:
		if item.instanceId == id:
			return item
	return {}


## 先按原装备定价，扣款成功后才写回预览中的新等级和形态。
static func enhancement_offer(item: Dictionary, data: Dictionary) -> Dictionary:
	var upgraded := Progress.enhanced_item(item, data)
	if upgraded.is_empty():
		return {}
	var rarity := Progress.rarity(item, data)
	return {"cost": int(data.forge.enhancePrices.get(rarity, 0)), "item": upgraded,
		"fromRarity": rarity, "toRarity": Progress.rarity(upgraded, data)}


static func enhance_price(item: Dictionary, data: Dictionary) -> int:
	return enhancement_offer(item, data).get("cost", 0)


static func inscription_fee(equipment_rarity: String, scroll_rarity: String, data: Dictionary) -> int:
	var base := int(data.forge.inscriptionBasePrices.get(scroll_rarity, 0))
	var extra := int(data.forge.inscriptionSurcharges.get(equipment_rarity, -1))
	return base + extra if base > 0 and extra >= 0 else 0


static func inscription_price(item: Dictionary, card: Dictionary, data: Dictionary) -> int:
	if item.is_empty() or card.get("temporary", false) or not card.has("kind"):
		return 0
	var info: Dictionary = data.equipment[item.kind]
	if card.kind == item.get("inscription") or card.kind not in data.forge.inscriptions.get(info.category, []):
		return 0
	return inscription_fee(Progress.rarity(item, data), data.scrolls[card.kind].rarity, data)


static func craft(state: Dictionary, action: Dictionary, data: Dictionary) -> bool:
	if state.phase.kind != "forge":
		return false
	var visit: Dictionary = state.phase.forge
	var player: Dictionary = state.players[State.landing_player_id(state)]
	if visit.has("receipt") or visit.playerId != player.id or visit.tileIndex != player.position:
		return false
	var item := _owned(player.equipment, action.get("equipmentId"))
	if item.is_empty():
		return false
	var info: Dictionary = data.equipment[item.kind]
	var cost: int
	var card := {}
	var offer := {}
	match action.get("operation"):
		"enhance":
			if action.has("scrollId"):
				return false
			offer = enhancement_offer(item, data)
			cost = offer.get("cost", 0)
		"inscribe":
			card = _owned(player.scrolls, action.get("scrollId"))
			cost = inscription_price(item, card, data)
		_:
			return false
	if cost <= 0 or not Economy.spend_gold(state, player, cost, "forge"):
		return false
	var receipt := {"equipmentId": item.instanceId, "operation": action.operation, "cost": cost}
	var line: String
	if card.is_empty():
		var upgraded: Dictionary = offer.item
		line = "强化了「%s」" % info.name
		if info.has("evolvesTo"):
			receipt.fromRarity = offer.fromRarity
			receipt.toRarity = offer.toRarity
			receipt.enhanceLevel = upgraded.enhanceLevel
			if upgraded.kind != item.kind:
				receipt.evolvedFrom = item.kind
				line = "将「%s」进化为「%s」" % [info.name, data.equipment[upgraded.kind].name]
			line += "（%s → %s）" % [receipt.fromRarity, receipt.toRarity]
		item.assign(upgraded)
	else:
		# 材料不作为出牌处理。铭刻随装备公开。
		player.scrolls.erase(card)
		if item.has("inscription"):
			receipt.replaced = item.inscription
		item.inscription = card.kind
		line = "为「%s」铭刻了「%s」" % [info.name, data.scrolls[card.kind].name]
	visit.receipt = receipt
	State.add_history(state, "%s花费 %d 金币，%s。" % [player.name, cost, line], {}, data.limits.history)
	return true


static func leave(state: Dictionary) -> bool:
	if state.phase.kind != "forge" or state.phase.forge.playerId != State.landing_player_id(state):
		return false
	state.phase = {"kind": "turnComplete"}
	return true
