extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")


static func _owned(items: Array, id: Variant) -> Dictionary:
	for item: Dictionary in items:
		if item.instanceId == id:
			return item
	return {}


## 界面、房主与自动对局共用报价。返回 0 表示无法加工。
static func enhance_price(item: Dictionary, data: Dictionary) -> int:
	if item.is_empty() or item.get("enhanced", false):
		return 0
	var info: Dictionary = data.equipment[item.kind]
	if info.category not in data.forge.enhancements:
		return 0
	return int(data.forge.enhancePrices.get(info.rarity, 0))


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
	return inscription_fee(info.rarity, data.scrolls[card.kind].rarity, data)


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
			if action.has("scrollId"):
				return false
			cost = enhance_price(item, data)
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
