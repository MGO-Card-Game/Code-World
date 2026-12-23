extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")


static func count(player: Dictionary) -> int:
	var total := 0
	for card: Dictionary in player.scrolls:
		if not card.get("temporary", false):
			total += 1
	return total


static func full(player: Dictionary, data: Dictionary) -> bool:
	return count(player) >= int(data.limits.scrollHand)


## 临时牌只在战斗内发放。常驻牌超限时先放在手牌外，保留原实例和抽取顺序。
static func receive(state: Dictionary, player: Dictionary, card: Dictionary, data: Dictionary) -> void:
	if state.get("pendingHands", {}).has(player.id):
		state.pendingHands[player.id].append(card)
		return
	if not full(player, data):
		player.scrolls.append(card)
		if state.has("_receivedScrolls"):
			state._receivedScrolls.get_or_add(player.id, []).append(card)
		return
	# 登顶时满手仍展示个人奖励，观战者不再参与弃牌。
	if State.finished(state, player.id):
		return
	# 19 张时一次拿 3 张，先入手的第 1 张也应和后 2 张一起取舍。
	var batch: Array = state.get("_receivedScrolls", {}).get(player.id, [])
	for earlier: Dictionary in batch:
		player.scrolls.erase(earlier)
	batch.append(card)
	state.get_or_add("pendingHands", {})[player.id] = batch


## 先展示完整的领奖、事件或转盘结果，确认后再统一取舍。
static func present_pending(state: Dictionary) -> void:
	state.erase("_receivedScrolls")
	if not state.has("pendingHands"):
		return
	var phase: Dictionary = state.phase
	if phase.kind in ["mapEventNotice", "equipmentChoice", "pveReward", "treasureReward", "handOverflow"] \
			or (phase.kind == "casino" and phase.casino.has("result")):
		return
	var id: String = state.pendingHands.keys().front()
	state.phase = {"kind":"handOverflow", "choice":{"playerId":id, "cards":_take_pending(state, id), "resume":phase}}


static func _take_pending(state: Dictionary, id: String) -> Array:
	var cards: Array = state.pendingHands[id]
	state.pendingHands.erase(id)
	if state.pendingHands.is_empty():
		state.erase("pendingHands")
	return cards


## 断线时保留全部旧牌，按原顺序收下装得下的新牌，不替玩家卖牌。
static func timeout(state: Dictionary, owner: String, data: Dictionary) -> void:
	var cards: Array
	if state.phase.kind == "handOverflow":
		cards = state.phase.choice.cards
		state.phase = state.phase.choice.resume
	elif state.get("pendingHands", {}).has(owner):
		cards = _take_pending(state, owner)
	else:
		return
	var player: Dictionary = state.players[owner]
	var space := maxi(0, int(data.limits.scrollHand) - count(player))
	player.scrolls.append_array(cards.slice(0, space))
	State.add_history(state, "%s掉线超时，保留原手牌，放弃多出的卷轴。" % player.name, {}, data.limits.history)


## 出售与弃牌都按实例校验，不能用同一张牌重复结算，也不触发使用卷轴的效果。
static func selection(cards: Array, ids: Variant) -> Dictionary:
	if ids is not Array or ids.is_empty() or ids.size() > cards.size():
		return {}
	var available := {}
	for card: Dictionary in cards:
		if not card.get("temporary", false):
			available[card.instanceId] = card
	var picked := {}
	for id: Variant in ids:
		if id is not String or not available.has(id) or picked.has(id):
			return {}
		picked[id] = available[id]
	return picked


static func discard(state: Dictionary, ids: Variant, data: Dictionary) -> Variant:
	if state.phase.kind != "handOverflow":
		return false
	var choice: Dictionary = state.phase.choice
	var player: Dictionary = state.players[choice.playerId]
	var all_cards: Array = player.scrolls + choice.cards
	var picked := selection(all_cards, ids)
	if picked.is_empty() or count(player) + choice.cards.size() - picked.size() > int(data.limits.scrollHand):
		return false
	player.scrolls = all_cards.filter(func(card): return not picked.has(card.instanceId))
	State.add_history(state, "%s整理手牌，弃掉了 %d 张卷轴。" % [player.name, picked.size()], {}, data.limits.history)
	state.phase = choice.resume
	if state.phase.kind == "resolveTile":
		return {"resolveTile":state.phase.tileIndex, "checkEncounter":state.phase.get("checkEncounter", false)}
	return true


static func sale_price(card: Dictionary, data: Dictionary) -> int:
	if card.get("temporary", false) or not data.scrolls.has(card.kind):
		return 0
	return int(data.economy.scrollResale.get(data.scrolls[card.kind].rarity, 0))


## 收藏家只从常规牌池抽取。特殊稀有度按配置换牌，与具体牌名和持有效果无关。
static func exchange_rarity(kind: String, data: Dictionary) -> String:
	var grade: String = data.scrolls[kind].rarity
	return data.rarity.specialScrolls.get(grade, {}).get("exchangeRarity", grade)


static func needs_confirmation(card: Dictionary, data: Dictionary) -> bool:
	return data.scrolls[card.kind].rarity in ["SR", "PR"]
