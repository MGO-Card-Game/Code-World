extends RefCounted

const Economy = preload("res://scripts/shared/rules/economy.gd")
const Movement = preload("res://scripts/shared/rules/movement.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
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
	var mover := State.landing_player_id(draft)
	var penalty := {"winnerId": winner.id, "loserId": loser.id, "tileIndex": draft.players[mover].position}
	# 落地者战败时跳过原格和后退落点。决斗契约本身也没有待结算的落点。
	if loser.id == mover or battle.get("pvpResume") == "turnComplete":
		penalty.resume = "turnComplete"
	var steps := Movement.push_back(draft, loser, rules.limits.pvpRetreatSteps)
	penalty.retreatSteps = steps
	var retreat := "后退 %d 格至" % steps if steps > 0 else "留在"
	var line := "%s赢得相遇战，%s%s「%s」" % [winner.name, loser.name, retreat, draft.map.tiles[loser.position].label]
	var waived: bool = (Economy.pvp_gold_transfer_amount(loser, rules) == 0 and loser.scrolls.is_empty()
		and loser.equipment.is_empty() and Selectors.pvp_hp_transfer_amount(winner, loser, rules) == 0)
	if waived:
		penalty.waived = true
		penalty.waiveReason = "noPayable"
		line += "，无可支付的金币、资源或生命，免除额外代价。"
	else:
		line += "，需选择一项额外代价。"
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
	if not state.has("landingPlayerId") and state.activePlayerId == penalty.loserId and penalty.loserId in state.unavailablePlayerIds:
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
			var id: Variant = action.get("instanceId")
			if id is not String or id.is_empty():
				return false
			if action.get("resourceType") == "scroll":
				var index: int = loser.scrolls.find_custom(func(card: Dictionary) -> bool: return card.instanceId == id)
				if index < 0:
					return false
				var scroll := Resources.transfer_public_scroll(state, loser, winner, index, "pvpPenalty", data)
				line = "%s将「%s」交给了%s。" % [loser.name, scroll, winner.name]
			elif action.get("resourceType") == "equipment":
				if not _transfer_equipment(winner, loser, id, penalty):
					return false
				if state.phase.kind == "equipmentChoice":
					return true
				line = "%s交出一件资源给%s。" % [loser.name, winner.name]
			else:
				return false
		_:
			return false
	State.add_history(state, line, {}, data.limits.history)
	# 先让胜者处理收到的卷轴，随后再结算行动席的落点，避免两席的发牌混在一起。
	if state.get("pendingHands", {}).has(winner.id):
		state.phase = {"kind":"turnComplete"} if penalty.get("resume") == "turnComplete" else {"kind":"resolveTile", "tileIndex":penalty.tileIndex}
		return true
	return _finish_penalty(penalty)


func _transfer_equipment(winner: Dictionary, loser: Dictionary, id: String, penalty: Dictionary) -> bool:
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
