extends RefCounted

## 草稿只在本地编辑。发出的每一版报价都从发件人视角记录，只有收件人可接受或还价。
const State = preload("res://scripts/shared/rules/state.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const MAX_SAFE_INTEGER := 9007199254740991
const MAX_COUNTERS := 2

var state: Dictionary
var data: Dictionary


func _init(draft: Dictionary, rules: Dictionary) -> void:
	state = draft
	data = rules


static func start_error(snapshot: Dictionary, actor: String, target: String) -> String:
	if actor != snapshot.activePlayerId or snapshot.phase.kind not in ["awaitingRoll", "turnComplete"]:
		return "只能在自己的地图回合发起交易"
	if actor == target or not snapshot.players.has(target):
		return "请选择其他旅者"
	if State.finished(snapshot, target) or State.finished(snapshot, actor):
		return "已登顶的旅者不能交易"
	if target in snapshot.get("unavailablePlayerIds", []):
		return "对方已离线"
	if target in snapshot.get("tradeTargets", []):
		return "本回合已报价"
	return ""


static func _owned_item(inventory: Array, id: String) -> Dictionary:
	for item: Dictionary in inventory:
		if item.instanceId == id:
			return item
	return {}


static func has_value(offer: Dictionary) -> bool:
	return offer.gold > 0 or not offer.scrolls.is_empty() or not offer.equipment.is_empty()


## 编辑器与对局模拟共用同一套请求字段，不允许客户端直接提交物品对象。
static func proposal(target_id: String, give: Dictionary, want: Dictionary, counter := false) -> Dictionary:
	return {"type":"counterTrade" if counter else "proposeTrade", "targetId":target_id,
		"gold":give.get("gold", 0), "scrollInstanceIds":give.get("scrollIds", []).duplicate(),
		"equipmentInstanceIds":give.get("equipmentIds", []).duplicate(), "requestGold":want.get("gold", 0),
		"requestScrollInstanceIds":want.get("scrollIds", []).duplicate(),
		"requestEquipmentInstanceIds":want.get("equipmentIds", []).duplicate()}


## 两栏各自允许为空。只接受实例编号，名称、强化和铭刻等信息均取自持有者。
static func create_trade_offer(player: Dictionary, action: Dictionary, requesting := false) -> Dictionary:
	var gold: Variant = action.get("requestGold" if requesting else "gold")
	if typeof(gold) not in [TYPE_INT, TYPE_FLOAT] or not is_finite(gold) or gold != floor(gold):
		return {}
	if gold < 0 or gold > MAX_SAFE_INTEGER or gold > player.gold:
		return {}
	var offer := {"gold": int(gold), "scrolls": [], "equipment": []}
	for field: String in ["scrolls", "equipment"]:
		var key := "scrollInstanceIds" if field == "scrolls" else "equipmentInstanceIds"
		if requesting:
			key = "requestScrollInstanceIds" if field == "scrolls" else "requestEquipmentInstanceIds"
		var ids: Variant = action.get(key)
		if ids is not Array or ids.size() > player[field].size():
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
	return offer


static func _instance_ids(items: Array) -> Dictionary:
	var ids := {}
	for item: Dictionary in items:
		ids[item.instanceId] = true
	return ids


static func _capacity_error(player: Dictionary, outgoing: Array, incoming: Array, data: Dictionary) -> String:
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


static func offer_error(a: Dictionary, b: Dictionary, offer_a: Dictionary, offer_b: Dictionary, data: Dictionary) -> String:
	if offer_a.is_empty() or offer_b.is_empty():
		return "物品或金币不足，请调整报价"
	if offer_a.gold == offer_b.gold and offer_a.scrolls.is_empty() and offer_a.equipment.is_empty() \
			and offer_b.scrolls.is_empty() and offer_b.equipment.is_empty():
		return "请至少选择一项要交出或索取的资源"
	var delta: int = offer_b.scrolls.size() - offer_a.scrolls.size()
	for player: Dictionary in [a, b]:
		var limit := Resources.Hand.limit(player, data)
		var change := delta if player.id == a.id else -delta
		if Resources.Hand.count(player) + change > limit:
			return "交易后卷轴手牌将超过 %d 张" % limit
	var reason := _capacity_error(a, offer_a.equipment, offer_b.equipment, data)
	return reason if not reason.is_empty() else _capacity_error(b, offer_b.equipment, offer_a.equipment, data)


static func _same_items(first: Dictionary, second: Dictionary) -> bool:
	return first.gold == second.gold and _instance_ids(first.scrolls) == _instance_ids(second.scrolls) \
		and _instance_ids(first.equipment) == _instance_ids(second.equipment)


static func unchanged(trade: Dictionary, give: Dictionary, want: Dictionary) -> bool:
	return _same_items(give, trade.want) and _same_items(want, trade.give)


func propose(action: Dictionary) -> bool:
	var counter: bool = action.type == "counterTrade"
	var target: Variant = action.get("targetId")
	if target is not String:
		return false
	var actor: String = state.activePlayerId
	var resume: String = state.phase.kind
	var count := 0
	if counter:
		if state.phase.kind != "tradeOffer":
			return false
		var previous: Dictionary = state.phase.trade
		actor = previous.toId
		if target != previous.fromId or target in state.unavailablePlayerIds or previous.counterCount >= MAX_COUNTERS:
			return false
		count = previous.counterCount + 1
		resume = previous.resume
	elif not start_error(state, actor, target).is_empty():
		return false
	var a: Dictionary = state.players[actor]
	var b: Dictionary = state.players[target]
	var give := create_trade_offer(a, action)
	var want := create_trade_offer(b, action, true)
	if not offer_error(a, b, give, want, data).is_empty():
		return false
	if counter:
		if unchanged(state.phase.trade, give, want):
			return false
	else:
		state.get_or_add("tradeTargets", []).append(target)
	state.phase = {"kind":"tradeOffer", "trade":{"fromId":actor, "toId":target, "give":give, "want":want,
		"counterCount":count, "resume":resume}}
	var line := "%s向%s发出了交易报价。" % [a.name, b.name]
	if counter:
		line = "%s向%s提出了第 %d 次还价。" % [a.name, b.name, count]
	elif not has_value(want):
		line = "%s想赠送物品或金币给%s。" % [a.name, b.name]
	elif not has_value(give):
		line = "%s请求%s赠送物品或金币。" % [a.name, b.name]
	State.add_history(state, line, {}, data.limits.history)
	return true


## 面板打开期间不允许移动或使用物品。成交前再校验一次原物品、余额与最终容量。
static func _available(player: Dictionary, offer: Dictionary) -> bool:
	if player.gold < offer.gold:
		return false
	for field: String in ["scrolls", "equipment"]:
		for offered: Dictionary in offer[field]:
			if _owned_item(player[field], offered.instanceId) != offered or offered.get("temporary", false):
				return false
	return true


func respond(accept: Variant) -> bool:
	if state.phase.kind != "tradeOffer" or accept is not bool:
		return false
	var trade: Dictionary = state.phase.trade
	var a: Dictionary = state.players[trade.fromId]
	var b: Dictionary = state.players[trade.toId]
	if not accept:
		return cancel("%s拒绝了%s的报价。" % [b.name, a.name])
	if a.id in state.unavailablePlayerIds or b.id in state.unavailablePlayerIds:
		return false
	if not _available(a, trade.give) or not _available(b, trade.want) \
			or not offer_error(a, b, trade.give, trade.want, data).is_empty():
		return cancel("双方的资源或容量已变化，交易取消。")
	# reducer 只提交整份成功的草稿。后续装备钩子失败时也不保留任何转账。
	if not _exchange(a, b, trade.give, trade.want):
		return false
	state.phase = {"kind":trade.resume}
	return true


func cancel(reason := "") -> bool:
	if state.phase.kind != "tradeOffer":
		return false
	var trade: Dictionary = state.phase.trade
	if reason.is_empty():
		reason = "%s撤回了交易报价。" % state.players[trade.fromId].name
	state.phase = {"kind":trade.resume}
	State.add_history(state, reason, {}, data.limits.history)
	return true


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
		State.emit(state, {"type": event, "reason": "trade", "fromId": source.id, "toId": recipient.id, "instanceId": item.instanceId, "kind": item.kind})


func _describe_offer(offer: Dictionary) -> String:
	var parts := PackedStringArray()
	if offer.gold > 0:
		parts.append("%d 金币" % offer.gold)
	for item: Dictionary in offer.scrolls:
		parts.append("「%s」" % data.scrolls[item.kind].name)
	for item: Dictionary in offer.equipment:
		parts.append("「%s」" % Catalog.equipped_info(item).name)
	return "、".join(parts)


## 每一席先穿上换入的装备再卸下旧装备，避免临时压低生命上限。交易不回血。
## 预览用独立副本执行同一套逻辑，按实例保留强化和铭刻。
static func exchange_gear(draft: Dictionary, player: Dictionary, outgoing: Array, incoming: Array, rules: Dictionary) -> bool:
	for item: Dictionary in incoming:
		if not Resources.apply_equipment_stats(draft, player, item.duplicate(true), rules, false):
			return false
	for item: Dictionary in outgoing:
		if Resources.remove_equipment_stats(draft, player, item.instanceId, rules).is_empty():
			return false
	return true


func _exchange(a: Dictionary, b: Dictionary, give: Dictionary, want: Dictionary) -> bool:
	var delta: int = want.gold - give.gold
	_change_gold(a, delta)
	_change_gold(b, -delta)
	# Cards move in inventory order. Equipment and the receipt follow the offer order.
	var cards_a := _take_scrolls(a, give.scrolls)
	var cards_b := _take_scrolls(b, want.scrolls)
	b.scrolls.append_array(cards_a)
	_emit_transfers(cards_a, a, b, "scrollTransferred")
	a.scrolls.append_array(cards_b)
	_emit_transfers(cards_b, b, a, "scrollTransferred")
	if not exchange_gear(state, a, give.equipment, want.equipment, data) \
			or not exchange_gear(state, b, want.equipment, give.equipment, data):
		return false
	_emit_transfers(give.equipment, a, b, "equipmentTransferred")
	_emit_transfers(want.equipment, b, a, "equipmentTransferred")
	var line: String
	if not has_value(want):
		line = "%s向%s赠送了%s。" % [a.name, b.name, _describe_offer(give)]
	elif not has_value(give):
		line = "%s向%s赠送了%s。" % [b.name, a.name, _describe_offer(want)]
	else:
		line = "%s交出%s，%s交出%s，交易完成。" % [a.name, _describe_offer(give), b.name, _describe_offer(want)]
	State.add_history(state, line, {}, data.limits.history)
	return true
