extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")


static func _owned(items: Array, id: Variant) -> Dictionary:
	for item: Dictionary in items:
		if item.instanceId == id:
			return item
	return {}


## 界面和房主共用材料筛选。已刻上的同名卷轴无法再次消费。
static func inscription_price(item: Dictionary, card: Dictionary, data: Dictionary) -> int:
	if item.is_empty() or card.get("temporary", false) or not card.has("kind"):
		return 0
	var category: String = data.equipment[item.kind].category
	if card.kind == item.get("inscription") or card.kind not in data.forge.inscriptions.get(category, []):
		return 0
	return int(data.forge.inscriptionPrices.get(data.scrolls[card.kind].rarity, 0))


static func craft(state: Dictionary, action: Dictionary, data: Dictionary) -> bool:
	if state.phase.kind != "forge":
		return false
	var visit: Dictionary = state.phase.forge
	var player: Dictionary = state.players[state.activePlayerId]
	if visit.has("receipt") or visit.playerId != player.id or visit.tileIndex != player.position:
		return false
	var item := _owned(player.equipment, action.get("equipmentId"))
	if item.is_empty():
		return false
	var info: Dictionary = data.equipment[item.kind]
	var cost: int
	var card := {}
	match action.get("operation"):
		"enhance":
			if info.category not in data.forge.enhancements or item.get("enhanced", false) or action.has("scrollId"):
				return false
			cost = data.forge.enhancePrice
		"inscribe":
			card = _owned(player.scrolls, action.get("scrollId"))
			cost = inscription_price(item, card, data)
			if cost <= 0:
				return false
		_:
			return false
	if not Economy.spend_gold(state, player, cost, "forge"):
		return false
	var receipt := {"equipmentId": item.instanceId, "operation": action.operation, "cost": cost}
	var line: String
	if card.is_empty():
		item.enhanced = true
		line = "强化了「%s」" % info.name
	else:
		# 材料不作为出牌处理。铭刻公开，手中剩余的卷轴仍是暗牌。
		player.scrolls.erase(card)
		if item.has("inscription"):
			receipt.replaced = item.inscription
		item.inscription = card.kind
		line = "为「%s」铭刻了「%s」" % [info.name, data.scrolls[card.kind].name]
	visit.receipt = receipt
	State.add_history(state, "%s花费 %d 金币，%s。" % [player.name, cost, line], {}, data.limits.history)
	return true


static func leave(state: Dictionary) -> bool:
	if state.phase.kind != "forge" or state.phase.forge.playerId != state.activePlayerId:
		return false
	state.phase = {"kind": "turnComplete"}
	return true
