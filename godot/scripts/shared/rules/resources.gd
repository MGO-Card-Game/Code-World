extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")
const Rarity = preload("res://scripts/shared/rules/content/rarity.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")


static func pick_scroll(state: Dictionary, data: Dictionary, tier: String = "") -> String:
	var weights: Dictionary = data.rarity.tiers[data.rarity.defaultTier if tier.is_empty() else tier]
	return Rarity.pick_by_rarity(state, data.pools.scrolls, data.scrolls, data.rarity.order, weights)


static func grant_scroll(state: Dictionary, player: Dictionary, data: Dictionary, kind: String = "", tier: String = "", reason := "") -> Dictionary:
	if kind.is_empty():
		kind = pick_scroll(state, data, tier)
	var item := {"instanceId": State.make_instance_id(state, "scroll"), "kind": kind}
	Hand.receive(state, player, item, data)
	var event := item.merged({"type": "scrollGranted", "playerId": player.id})
	if not reason.is_empty():
		event.reason = reason
	State.emit(state, event)
	return {"resourceType": "scroll", "name": data.scrolls[kind].name}


## 搜刮和相遇战交付标记来源，便于在地图上播放单张转移。交易和拿来主义各有整批清单。
static func transfer_public_scroll(state: Dictionary, giver: Dictionary, receiver: Dictionary, index: int, source: String, data: Dictionary) -> String:
	var card: Dictionary = giver.scrolls.pop_at(index)
	Hand.receive(state, receiver, card, data)
	State.emit(state, {"type": "scrollTransferred", "fromId": giver.id, "toId": receiver.id,
		"kind": card.kind, "instanceId": card.instanceId, "publicSource": source})
	return data.scrolls[card.kind].name


static func pick_equipment(state: Dictionary, data: Dictionary, tier: String, min_rarity: String = "", category: String = "") -> String:
	var weights: Dictionary = data.rarity.tiers[tier]
	if not min_rarity.is_empty():
		weights = weights.duplicate()
		for rarity: String in data.rarity.order:
			if rarity == min_rarity:
				break
			weights[rarity] = 0
	var pool: Array = data.pools.equipment if category.is_empty() else data.pools.equipmentByCategory[category]
	return Rarity.pick_by_rarity(state, pool, data.equipment, data.rarity.order, weights)


static func has_free_equipment_slot(player: Dictionary, kind: String, data: Dictionary) -> bool:
	var category: String = data.equipment[kind].category
	var used := 0
	for owned: Dictionary in player.equipment:
		if data.equipment[owned.kind].category == category:
			used += 1
	return used < data.slots[category]


static func grant_equipment(state: Dictionary, player: Dictionary, data: Dictionary, kind: String = "",
		resume: Dictionary = {"kind": "turnComplete"}) -> Dictionary:
	var reward := offer_equipment(state, player, data, kind)
	if reward.has("offered"):
		var choice := {"playerId": player.id, "offered": reward.offered, "source": "reward", "resume": resume}
		if not state.lastEvents.is_empty():
			choice.revealAfterEventId = state.lastEvents.back().id
		state.phase = {"kind": "equipmentChoice", "choice": choice}
		reward.erase("offered")
		reward.pendingEquipmentChoice = true
	return reward


## 满槽时只生成一件待取舍的装备。战利品总览和直接进入取舍的来源各自管理后续阶段。
static func offer_equipment(state: Dictionary, player: Dictionary, data: Dictionary, kind: String) -> Dictionary:
	if kind.is_empty():
		kind = pick_equipment(state, data, data.rarity.defaultTier)
	var info: Dictionary = data.equipment[kind]
	if not info.get("drawable", true):
		Handlers.reject(state, Handlers.Registry.rejection("Equipment requires evolution: " + kind))
		return {}
	var item := {"instanceId": State.make_instance_id(state, "equipment"), "kind": kind}
	var reward := {"resourceType": "equipment", "name": info.name}
	if not has_free_equipment_slot(player, kind, data):
		reward.offered = item
	else:
		State.emit(state, item.merged({"type": "equipmentGranted", "playerId": player.id}))
		if not apply_equipment_stats(state, player, item, data):
			return {}
	return reward


static func grant_random_resource_reward(state: Dictionary, player: Dictionary, data: Dictionary, equipment_tier: String,
		resume: Dictionary = {"kind": "turnComplete"}, scroll_tier: String = "") -> Dictionary:
	if State.roll_die(state, data.limits.resourceDie) == data.limits.scrollFace:
		return grant_scroll(state, player, data, "", scroll_tier)
	return grant_equipment(state, player, data, pick_equipment(state, data, equipment_tier), resume)


static func grant_map_event_resource(state: Dictionary, player: Dictionary, resource: String, data: Dictionary) -> Dictionary:
	match resource:
		"scroll": return grant_scroll(state, player, data)
		"equipment": return grant_equipment(state, player, data)
		"random": return grant_random_resource_reward(state, player, data, data.rarity.sources.eventDefault)
		_:
			Handlers.reject(state, Handlers.Registry.rejection("Unsupported map event resource: " + resource))
			return {}


static func apply_equipment_stats(state: Dictionary, player: Dictionary, item: Dictionary, data: Dictionary, heal_for_max_hp: bool = true) -> bool:
	player.equipment.append(item)
	return _change_equipment_stats(state, player, item, data, true, heal_for_max_hp)


static func remove_equipment_stats(state: Dictionary, player: Dictionary, instance_id: String, data: Dictionary) -> Dictionary:
	for index in player.equipment.size():
		var item: Dictionary = player.equipment[index]
		if item.instanceId == instance_id:
			player.equipment.remove_at(index)
			if _change_equipment_stats(state, player, item, data, false, false):
				return item
			break
	return {}


static func _change_equipment_stats(state: Dictionary, player: Dictionary, item: Dictionary, data: Dictionary,
		equipping: bool, heal_for_max_hp: bool) -> bool:
	var info: Dictionary = data.equipment[item.kind]
	var effects: Dictionary = info.get("effects", {})
	if not Handlers.supports_equipment_effects(state, effects, data):
		return false
	var hook := "onEquip" if equipping else "onUnequip"
	if effects.has(hook):
		var result := Handlers.dispatch_effect(effects[hook], {"state": state, "player": player, "item": item}, data)
		if not result.ok:
			return Handlers.reject(state, result)
	var bonus := 0
	for modifier: Dictionary in info.modifiers:
		if modifier.type == "maxHp":
			bonus += int(modifier.value)
	if bonus == 0:
		return true
	var maximum: int = player.maxHp
	var hp: int = player.hp
	player.maxHp += bonus if equipping else -bonus
	if not equipping:
		player.hp = mini(hp, player.maxHp)
	elif heal_for_max_hp:
		player.hp = mini(hp + bonus, player.maxHp)
	State.emit(state, {"type": "maxHpChanged", "playerId": player.id, "from": maximum, "to": player.maxHp})
	if hp != player.hp:
		State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": hp, "to": player.hp,
			"maxHp": player.maxHp, "reason": "equipment"})
	return true


static func announce_reward(state: Dictionary, prefix: String, reward: Dictionary, data: Dictionary) -> void:
	State.add_history(state, prefix + reward.name + "。", {}, data.limits.history)


static func notice_item(reward: Dictionary, source: String) -> Dictionary:
	return {"source": source, "resourceType": reward.resourceType, "name": reward.name}


static func consume_scroll(state: Dictionary, player: Dictionary, instance_id: String) -> String:
	for i in player.scrolls.size():
		var card: Dictionary = player.scrolls[i]
		if card.instanceId == instance_id:
			player.scrolls.remove_at(i)
			State.emit(state, {"type": "scrollConsumed", "playerId": player.id, "instanceId": instance_id, "kind": card.kind})
			return card.kind
	return ""


static func consume_scrolls(state: Dictionary, player: Dictionary, instance_ids: Array) -> Array:
	var kinds := []
	for id: String in instance_ids:
		var kind := consume_scroll(state, player, id)
		if not kind.is_empty():
			kinds.append(kind)
	return kinds
