extends RefCounted

## 目录保留初始品质。会进化的装备每强化一次，沿 rarity.order 升一档。
static func level(item: Dictionary, data: Dictionary) -> int:
	var info: Dictionary = data.equipment[item.kind]
	if info.has("evolvedFrom"):
		var base: Dictionary = data.equipment[info.evolvedFrom]
		return data.rarity.order.find(info.rarity) - data.rarity.order.find(base.rarity)
	# 普通装备和旧对局仍用一次性强化标记。
	return int(item.get("enhanceLevel", 1 if item.get("enhanced", false) else 0))


static func rarity(item: Dictionary, data: Dictionary) -> String:
	var info: Dictionary = data.equipment[item.kind]
	if not info.has("evolvesTo"):
		return info.rarity
	var order: Array = data.rarity.order
	return order[order.find(info.rarity) + level(item, data)]


## 选牌、预览和结算都看当前实例。鬼切的两个中间品质没有单独的目录条目。
static func weapon(player: Dictionary, data: Dictionary) -> Dictionary:
	for item: Dictionary in player.get("equipment", []):
		if data.equipment[item.kind].category == "weapon":
			return item
	return {}


static func weapon_throw(player: Dictionary, effect: Dictionary, data: Dictionary) -> Dictionary:
	var item := weapon(player, data)
	if item.is_empty():
		return {}
	var grade := rarity(item, data)
	return {"kind": item.kind, "rarity": grade, "amount": int(effect[grade])}


static func empty_slots(player: Dictionary, data: Dictionary) -> int:
	var free: Dictionary = data.slots.duplicate()
	for item: Dictionary in player.equipment:
		var category: String = data.equipment[item.kind].category
		free[category] = maxi(0, int(free[category]) - 1)
	var total := 0
	for category: String in free:
		total += int(free[category])
	return total


static func inscription_copies(item: Dictionary, data: Dictionary) -> int:
	return data.equipment[item.kind].get("inscriptionCopies", 1)


## 报价、预览和落锤共用同一份结果。只改副本，保留原实例 ID 和铭刻。
static func enhanced_item(item: Dictionary, data: Dictionary) -> Dictionary:
	if item.is_empty():
		return {}
	var info: Dictionary = data.equipment[item.kind]
	if not info.get("canEnhance", true) or info.category not in data.forge.enhancements or info.has("evolvedFrom"):
		return {}
	var current := level(item, data)
	if not info.has("evolvesTo"):
		return item.merged({"enhanced": true}, true) if current == 0 else {}
	var order: Array = data.rarity.order
	var next_rank: int = order.find(info.rarity) + current + 1
	var target: Dictionary = data.equipment[info.evolvesTo]
	var last := order.find(target.rarity)
	if next_rank > last:
		return {}
	var upgraded := item.duplicate()
	upgraded.erase("enhanced")
	upgraded.enhanceLevel = current + 1
	if next_rank == last:
		upgraded.kind = info.evolvesTo
	return upgraded
