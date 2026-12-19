extends RefCounted

const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Rewards = preload("res://scripts/shared/rules/rewards.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const State = preload("res://scripts/shared/rules/state.gd")
const Turns = preload("res://scripts/shared/rules/turns.gd")

var state: Dictionary
var data: Dictionary
# Tiles can start another battle. The engine supplies the resolver at the action boundary.
var resolve_tile: Callable


func _init(draft: Dictionary, rules: Dictionary, tile_resolver: Callable) -> void:
	state = draft
	data = rules
	resolve_tile = tile_resolver


static func finish_pvp(draft: Dictionary, battle: Dictionary, winner_side: String, rules: Dictionary) -> bool:
	var winner: Dictionary = draft.players[battle[winner_side + "PlayerId"]]
	var loser: Dictionary = draft.players[battle.bPlayerId if winner_side == "a" else battle.aPlayerId]
	var penalty := {"winnerId": winner.id, "loserId": loser.id, "tileIndex": draft.players[draft.activePlayerId].position}
	if battle.has("pvpResume"):
		penalty.resume = battle.pvpResume
	# Affordability uses permanent HP before removing a max-HP blessing.
	var waived: bool = (Economy.pvp_gold_transfer_amount(loser, rules) == 0 and loser.scrolls.is_empty()
		and loser.equipment.is_empty() and Selectors.pvp_hp_transfer_amount(winner, loser, rules) == 0)
	var offered := Blessings.detach_blessing(draft, loser, rules)
	if not offered.is_empty() and not Blessings.has_free_blessing_slot(winner):
		var choice := penalty.merged({"source": "pvp", "offered": offered})
		var line := "%s赢得相遇战，但赐福槽位已满，需要决定是否用%s的赐福替换一个已有赐福" % [winner.name, loser.name]
		if waived:
			choice.penaltyWaived = true
			choice.penaltyWaiveReason = "noPayable"
			line += "；%s没有可支付的金币、资源或生命，免除本次代价" % loser.name
		draft.phase = {"kind": "blessingChoice", "choice": choice}
		State.add_history(draft, line + "。", {}, rules.limits.history)
		return true
	var line := "%s赢得相遇战" % winner.name
	if not offered.is_empty():
		if not Blessings.receive_transferred_blessing(draft, winner, loser.id, offered, rules):
			return false
		line += "并夺得%s的赐福" % loser.name
	if waived:
		penalty.waived = true
		penalty.waiveReason = "noPayable"
		line += "，%s没有可支付的金币、资源或生命，本次不再承受额外代价。" % loser.name
	else:
		line += "，%s需要选择代价。" % loser.name
	draft.phase = {"kind": "pvpPenalty", "penalty": penalty}
	State.add_history(draft, line, {}, rules.limits.history)
	return true


func _finish_penalty(penalty: Dictionary) -> bool:
	if penalty.get("resume") == "turnComplete":
		state.phase = {"kind": "turnComplete"}
		return true
	return resolve_tile.call(state, state.map.tiles[penalty.tileIndex], false, data)


func settle_waived_pvp_penalty() -> bool:
	if state.phase.kind != "pvpPenalty" or not state.phase.penalty.get("waived", false):
		return false
	var penalty: Dictionary = state.phase.penalty
	if state.activePlayerId == penalty.loserId and penalty.loserId in state.unavailablePlayerIds:
		state.phase = {"kind": "turnComplete"}
		Turns.advance_completed_turn(state, data)
		return true
	return _finish_penalty(penalty)


func choose_pvp_penalty(action: Dictionary) -> bool:
	if state.phase.kind != "pvpPenalty" or state.phase.penalty.get("waived", false):
		return false
	var penalty: Dictionary = state.phase.penalty
	var winner: Dictionary = state.players[penalty.winnerId]
	var loser: Dictionary = state.players[penalty.loserId]
	var line: String
	match action.get("choice"):
		"gold":
			var amount := Economy.transfer_pvp_gold(state, loser, winner, data)
			if amount <= 0:
				return false
			line = "%s支付 %d 金币给%s。" % [loser.name, amount, winner.name]
		"hp":
			var amount := Selectors.pvp_hp_transfer_amount(winner, loser, data)
			if amount <= 0:
				return false
			var loser_before: int = loser.hp
			var winner_before: int = winner.hp
			loser.hp -= amount
			winner.hp += amount
			State.emit(state, {"type": "playerHpChanged", "playerId": loser.id, "from": loser_before, "to": loser.hp,
				"maxHp": loser.maxHp, "reason": "pvpTransfer"})
			State.emit(state, {"type": "playerHpChanged", "playerId": winner.id, "from": winner_before, "to": winner.hp,
				"maxHp": winner.maxHp, "reason": "pvpTransfer"})
			line = "%s转移 %d 点生命给%s。" % [loser.name, amount, winner.name]
		"resource":
			if not _transfer_resource(winner, loser, action, penalty):
				return false
			if state.phase.kind == "equipmentChoice":
				return true
			line = "%s交出一件资源给%s。" % [loser.name, winner.name]
		_:
			return false
	State.add_history(state, line, {}, data.limits.history)
	# 先让胜者处理收到的卷轴，随后再结算行动席的落点，避免两席的发牌混在一起。
	if state.get("pendingHands", {}).has(winner.id):
		state.phase = {"kind":"turnComplete"} if penalty.get("resume") == "turnComplete" else {"kind":"resolveTile", "tileIndex":penalty.tileIndex}
		return true
	return _finish_penalty(penalty)


func _transfer_resource(winner: Dictionary, loser: Dictionary, action: Dictionary, penalty: Dictionary) -> bool:
	var id: Variant = action.get("instanceId")
	if id is not String or id.is_empty():
		return false
	if action.get("resourceType") == "scroll":
		var index: int = loser.scrolls.find_custom(func(card: Dictionary) -> bool: return card.instanceId == id)
		if index < 0:
			return false
		var card: Dictionary = loser.scrolls.pop_at(index)
		Resources.Hand.receive(state, winner, card, data)
		State.emit(state, {"type": "scrollTransferred", "fromId": loser.id, "toId": winner.id, "instanceId": id, "kind": card.kind})
		return true
	if action.get("resourceType") != "equipment":
		return false
	var item := Resources.remove_equipment_stats(state, loser, id, data)
	if item.is_empty():
		return false
	State.emit(state, {"type": "equipmentTransferred", "fromId": loser.id, "toId": winner.id, "instanceId": id, "kind": item.kind})
	if Resources.has_free_equipment_slot(winner, item.kind, data):
		return Resources.apply_equipment_stats(state, winner, item, data)
	var resume := {"kind": "turnComplete"} if penalty.get("resume") == "turnComplete" else {"kind": "resolveTile", "tileIndex": penalty.tileIndex}
	state.phase = {"kind": "equipmentChoice", "choice": {"playerId": winner.id, "offered": item, "source": "transfer", "resume": resume}}
	State.add_history(state, "%s交出%s；%s需要选择是否替换同类装备。" % [loser.name, data.equipment[item.kind].name, winner.name], {}, data.limits.history)
	return true


func settle_unavailable_pvp_penalty() -> bool:
	if state.phase.kind != "pvpPenalty":
		return false
	var penalty: Dictionary = state.phase.penalty
	var winner: Dictionary = state.players[penalty.winnerId]
	var loser: Dictionary = state.players[penalty.loserId]
	if penalty.get("waived", false):
		return settle_waived_pvp_penalty()
	if Economy.pvp_gold_transfer_amount(loser, data) > 0:
		return choose_pvp_penalty({"choice": "gold"})
	if Selectors.pvp_hp_transfer_amount(winner, loser, data) > 0:
		return choose_pvp_penalty({"choice": "hp"})
	if not loser.scrolls.is_empty():
		return choose_pvp_penalty({"choice": "resource", "resourceType": "scroll", "instanceId": loser.scrolls[0].instanceId})
	if not loser.equipment.is_empty():
		return choose_pvp_penalty({"choice": "resource", "resourceType": "equipment", "instanceId": loser.equipment[0].instanceId})
	return _finish_penalty(penalty)


func choose_blessing(replace: Variant, instance_id: Variant) -> bool:
	if state.phase.kind != "blessingChoice" or replace is not bool:
		return false
	var choice: Dictionary = state.phase.choice
	if choice.source != "pvp":
		return Rewards.choose_blessing(state, replace, instance_id, data)
	var winner: Dictionary = state.players[choice.winnerId]
	var loser: Dictionary = state.players[choice.loserId]
	var offered: Dictionary = choice.offered
	var name_offered: String = data.blessings[offered.kind].name
	var line: String
	if replace:
		var removed := Blessings.detach_blessing(state, winner, data, instance_id)
		if removed.is_empty() or not Blessings.receive_transferred_blessing(state, winner, loser.id, offered, data):
			return false
		line = "%s放弃%s，接纳了%s的%s。" % [winner.name, data.blessings[removed.kind].name, loser.name, name_offered]
	else:
		line = "%s保留已有赐福，%s失去的%s随之消散。" % [winner.name, loser.name, name_offered]
	State.add_history(state, line, {}, data.limits.history)
	var penalty := {"winnerId": winner.id, "loserId": loser.id, "tileIndex": choice.tileIndex}
	if choice.has("resume"):
		penalty.resume = choice.resume
	if choice.has("penaltyWaived"):
		penalty.waived = choice.penaltyWaived
	if choice.has("penaltyWaiveReason"):
		penalty.waiveReason = choice.penaltyWaiveReason
	state.phase = {"kind": "pvpPenalty", "penalty": penalty}
	if penalty.get("waived", false):
		return settle_waived_pvp_penalty()
	if loser.id in state.unavailablePlayerIds:
		if not settle_unavailable_pvp_penalty():
			return false
		if state.phase.kind == "turnComplete" and state.activePlayerId == loser.id:
			Turns.advance_completed_turn(state, data)
	return true
