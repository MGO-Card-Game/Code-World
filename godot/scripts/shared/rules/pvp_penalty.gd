extends RefCounted

const Economy = preload("res://scripts/shared/rules/economy.gd")
const Random = preload("res://scripts/shared/rules/random.gd")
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


## 战斗临时牌在 PvP 结束时已清除。此处仅计算可领取的数量，不提前抽牌。
static func loot_amounts(winner: Dictionary, loser: Dictionary, rules: Dictionary) -> Dictionary:
	return {"gold": Economy.pvp_gold_transfer_amount(loser, rules),
		"hp": Selectors.pvp_hp_transfer_amount(winner, loser, rules),
		"scroll": 0 if loser.scrolls.is_empty() else 1}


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
	var amounts := loot_amounts(winner, loser, rules)
	if amounts.gold == 0 and amounts.hp == 0 and amounts.scroll == 0:
		penalty.waived = true
		penalty.waiveReason = "noPayable"
		line += "，没有可领取的战利品。"
	else:
		line += "，由%s选择一项战利品。" % winner.name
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
	# 只接受战利品类别，客户端不能指定实例、数量或抽牌位置。
	for key in action:
		if key not in ["type", "choice"]:
			return false
	var line: String
	match action.get("choice"):
		"gold":
			var amount := Economy.transfer_pvp_gold(state, loser, winner, data)
			if amount <= 0:
				return false
			line = "%s从%s处夺取了 %d 金币。" % [winner.name, loser.name, amount]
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
			line = "%s从%s身上汲取了 %d 点生命。" % [winner.name, loser.name, amount]
		"scroll":
			if loser.scrolls.is_empty():
				return false
			var index := Random.index(state, loser.scrolls.size())
			var scroll := Resources.transfer_public_scroll(state, loser, winner, index, "pvpPenalty", data)
			line = "%s从%s手中随机夺取了「%s」。" % [winner.name, loser.name, scroll]
		_:
			return false
	State.add_history(state, line, {}, data.limits.history)
	# 先让胜者处理收到的卷轴，随后再结算行动席的落点，避免两席的发牌混在一起。
	if state.get("pendingHands", {}).has(winner.id):
		state.phase = {"kind":"turnComplete"} if penalty.get("resume") == "turnComplete" else {"kind":"resolveTile", "tileIndex":penalty.tileIndex}
		return true
	return _finish_penalty(penalty)


func settle_unavailable_pvp_penalty() -> bool:
	if state.phase.kind != "pvpPenalty":
		return false
	var penalty: Dictionary = state.phase.penalty
	if penalty.get("waived", false):
		return settle_waived_pvp_penalty()
	var amounts := loot_amounts(state.players[penalty.winnerId], state.players[penalty.loserId], data)
	for choice: String in ["gold", "hp", "scroll"]:
		if amounts[choice] > 0:
			return choose_pvp_penalty({"choice": choice})
	return _finish_penalty(penalty)
