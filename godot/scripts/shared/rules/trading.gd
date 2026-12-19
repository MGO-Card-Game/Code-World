extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const MAX_SAFE_INTEGER := 9007199254740991

var state: Dictionary
var data: Dictionary


func _init(draft: Dictionary, rules: Dictionary) -> void:
	state = draft
	data = rules


static func _owned_item(inventory: Array, id: String) -> Dictionary:
	for item: Dictionary in inventory:
		if item.instanceId == id:
			return item
	return {}


static func trade_offer_has_value(offer: Dictionary) -> bool:
	return offer.gold > 0 or not offer.scrolls.is_empty() or not offer.equipment.is_empty()


static func create_trade_offer(player: Dictionary, action: Dictionary) -> Dictionary:
	var gold: Variant = action.get("gold")
	if typeof(gold) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(gold) or gold != floor(gold):
		return {}
	if gold < 0 or gold > MAX_SAFE_INTEGER or gold > player.gold:
		return {}
	var offer := {"gold": int(gold), "scrolls": [], "equipment": []}
	for field: String in ["scrolls", "equipment"]:
		var ids: Variant = action.get("scrollInstanceIds" if field == "scrolls" else "equipmentInstanceIds")
		if ids is not Array:
			return {}
		var seen := {}
		for id: Variant in ids:
			if id is not String or seen.has(id):
				return {}
			var item := _owned_item(player[field], id)
			if item.is_empty() or item.get("temporary", false):
				return {}
			seen[id] = true
			offer[field].append(item.duplicate(true))
	return offer if trade_offer_has_value(offer) else {}


static func _instance_ids(items: Array) -> Dictionary:
	var ids := {}
	for item: Dictionary in items:
		ids[item.instanceId] = true
	return ids


func _capacity_error(player: Dictionary, outgoing: Array, incoming: Array) -> String:
	var outgoing_ids := _instance_ids(outgoing)
	var counts := {}
	var retained: Array = player.equipment.filter(func(item: Dictionary) -> bool: return not outgoing_ids.has(item.instanceId))
	for item: Dictionary in retained + incoming:
		var category: String = data.equipment[item.kind].category
		counts[category] = int(counts.get(category, 0)) + 1
	# Report the first full slot in a stable order, independent of JSON key order.
	for category: String in ["weapon", "armor", "shoes", "accessory"]:
		if counts.get(category, 0) > data.slots[category]:
			return "%s的%s槽位不足" % [player.name, Catalog.load_catalog().equipmentCategories.names[category]]
	return ""


func _trade_capacity_error(a: Dictionary, b: Dictionary, offer_a: Dictionary, offer_b: Dictionary) -> String:
	var delta: int = offer_b.scrolls.size() - offer_a.scrolls.size()
	if Resources.Hand.count(a) + delta > data.limits.scrollHand or Resources.Hand.count(b) - delta > data.limits.scrollHand:
		return "交易后卷轴手牌将超过 %d 张" % data.limits.scrollHand
	var reason := _capacity_error(a, offer_a.equipment, offer_b.equipment)
	return reason if not reason.is_empty() else _capacity_error(b, offer_b.equipment, offer_a.equipment)


func submit_trade_offer(action: Dictionary) -> bool:
	if state.phase.kind != "tradeOffer" or action.get("side") not in ["a", "b"]:
		return false
	var trade: Dictionary = state.phase.trade
	var key: String = "offer" + action.side.to_upper()
	var player: Dictionary = state.players.get(trade[action.side + "PlayerId"], {})
	if trade[key].status != "pending" or player.is_empty():
		return false
	var offer := create_trade_offer(player, action)
	if offer.is_empty():
		return false
	trade.erase("error")
	trade[key] = {"status": "offered", "offer": offer}
	if trade.offerA.status != "offered" or trade.offerB.status != "offered":
		State.add_history(state, "%s已经提交交易报价，等待对方。" % player.name, {}, data.limits.history)
		return true
	var a: Dictionary = trade.offerA.offer
	var b: Dictionary = trade.offerB.offer
	var reason := _trade_capacity_error(state.players[trade.aPlayerId], state.players[trade.bPlayerId], a, b)
	if not reason.is_empty():
		trade.offerA = {"status": "pending"}
		trade.offerB = {"status": "pending"}
		trade.error = reason + "，请双方调整报价。"
		State.add_history(state, "交易报价无法装入行囊：%s，双方需要重新报价。" % reason, {}, data.limits.history)
		return true
	state.phase = {"kind": "tradeConfirmation", "trade": {"aPlayerId": trade.aPlayerId, "bPlayerId": trade.bPlayerId,
		"tileIndex": trade.tileIndex, "offerA": a, "offerB": b, "confirmationA": "pending", "confirmationB": "pending"}}
	State.add_history(state, "交易双方已收到完整报价，等待最终确认。互相确认前不会转移任何资源。", {}, data.limits.history)
	return true


func confirm_trade(action: Dictionary) -> Variant:
	if state.phase.kind != "tradeConfirmation" or action.get("side") not in ["a", "b"] or action.get("accept") is not bool:
		return false
	var trade: Dictionary = state.phase.trade
	var key: String = "confirmation" + action.side.to_upper()
	if trade[key] != "pending":
		return false
	var player: Dictionary = state.players[trade[action.side + "PlayerId"]]
	if not action.accept:
		return _cancel(player, trade)
	trade[key] = "accepted"
	if trade.confirmationA == "pending" or trade.confirmationB == "pending":
		State.add_history(state, "%s确认了报价，等待对方最终确认。" % player.name, {}, data.limits.history)
		return true
	if not execute_trade(trade):
		if state.has("_ruleRejection"):
			return false
		State.add_history(state, "报价中的资源已经变化，交易取消，双方相安无事。", {}, data.limits.history)
	return {"resolveTile": trade.tileIndex}


func cancel_trade(action: Dictionary) -> Variant:
	if state.phase.kind != "tradeOffer" or action.get("side") not in ["a", "b"]:
		return false
	var trade: Dictionary = state.phase.trade
	var player: Dictionary = state.players.get(trade[action.side + "PlayerId"], {})
	return false if player.is_empty() else _cancel(player, trade)


func _cancel(player: Dictionary, trade: Dictionary) -> Dictionary:
	State.add_history(state, "%s取消了交易，双方相安无事。" % player.name, {}, data.limits.history)
	return {"resolveTile": trade.tileIndex}


# Resolve both snapshots against the current inventories before moving anything.
static func _live_offer(player: Dictionary, offer: Dictionary) -> Dictionary:
	if player.is_empty() or player.gold < offer.gold:
		return {}
	var live := {"scrolls": [], "equipment": []}
	for field: String in ["scrolls", "equipment"]:
		for offered: Dictionary in offer[field]:
			var item := _owned_item(player[field], offered.instanceId)
			if item.is_empty() or item.kind != offered.kind or item.get("temporary", false):
				return {}
			live[field].append(item)
	return live


func _change_gold(player: Dictionary, delta: int) -> void:
	if delta != 0:
		var before: Variant = player.gold
		player.gold += delta
		State.emit(state, {"type": "goldChanged", "playerId": player.id, "from": before, "to": player.gold, "reason": "trade"})


static func _take_scrolls(player: Dictionary, cards: Array) -> Array:
	var ids := _instance_ids(cards)
	var taken := []
	var kept := []
	for card: Dictionary in player.scrolls:
		if ids.has(card.instanceId):
			taken.append(card)
		else:
			kept.append(card)
	player.scrolls = kept
	return taken


func _emit_transfers(items: Array, source: Dictionary, recipient: Dictionary, event: String) -> void:
	for item: Dictionary in items:
		State.emit(state, {"type": event, "fromId": source.id, "toId": recipient.id, "instanceId": item.instanceId, "kind": item.kind})


func _describe_offer(offer: Dictionary, hide_scrolls: bool) -> String:
	var parts := PackedStringArray()
	if offer.gold > 0:
		parts.append("%d 金币" % offer.gold)
	if hide_scrolls:
		if not offer.scrolls.is_empty():
			parts.append("一张卷轴" if offer.scrolls.size() == 1 else "%d 张卷轴" % offer.scrolls.size())
	else:
		for item: Dictionary in offer.scrolls:
			parts.append(data.scrolls[item.kind].name)
	for item: Dictionary in offer.equipment:
		parts.append(data.equipment[item.kind].name)
	return "、".join(parts)


func _summary(trade: Dictionary, a: Dictionary, b: Dictionary, hide_scrolls: bool) -> String:
	return "%s交出%s，%s交出%s，交易完成。" % [a.name, _describe_offer(trade.offerA, hide_scrolls), b.name, _describe_offer(trade.offerB, hide_scrolls)]


func execute_trade(trade: Dictionary) -> bool:
	var a: Dictionary = state.players.get(trade.aPlayerId, {})
	var b: Dictionary = state.players.get(trade.bPlayerId, {})
	var from_a := _live_offer(a, trade.offerA)
	var from_b := _live_offer(b, trade.offerB)
	if from_a.is_empty() or from_b.is_empty() or not _trade_capacity_error(a, b, trade.offerA, trade.offerB).is_empty():
		return false
	var delta: int = trade.offerB.gold - trade.offerA.gold
	_change_gold(a, delta)
	_change_gold(b, -delta)
	# Cards move in inventory order. Equipment and the receipt follow the offer order.
	var cards_a := _take_scrolls(a, from_a.scrolls)
	var cards_b := _take_scrolls(b, from_b.scrolls)
	b.scrolls.append_array(cards_a)
	_emit_transfers(cards_a, a, b, "scrollTransferred")
	a.scrolls.append_array(cards_b)
	_emit_transfers(cards_b, b, a, "scrollTransferred")
	# Equip both incoming sets without healing before either max-HP bonus is removed.
	for item: Dictionary in from_a.equipment:
		if not Resources.apply_equipment_stats(state, b, item.duplicate(true), data, false):
			return false
	for item: Dictionary in from_b.equipment:
		if not Resources.apply_equipment_stats(state, a, item.duplicate(true), data, false):
			return false
	for item: Dictionary in from_a.equipment:
		if Resources.remove_equipment_stats(state, a, item.instanceId, data).is_empty():
			return false
	for item: Dictionary in from_b.equipment:
		if Resources.remove_equipment_stats(state, b, item.instanceId, data).is_empty():
			return false
	_emit_transfers(from_a.equipment, a, b, "equipmentTransferred")
	_emit_transfers(from_b.equipment, b, a, "equipmentTransferred")
	var secret := {}
	if not cards_a.is_empty() or not cards_b.is_empty():
		secret = {"owner": a.id, "counterparty": b.id, "publicText": _summary(trade, a, b, true)}
	State.add_history(state, _summary(trade, a, b, false), secret, data.limits.history)
	return true
