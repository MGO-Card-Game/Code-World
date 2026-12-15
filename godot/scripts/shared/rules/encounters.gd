extends RefCounted

const Pve = preload("res://scripts/shared/rules/pve.gd")
const State = preload("res://scripts/shared/rules/state.gd")


static func start_encounter_decision(state: Dictionary, a: Dictionary, b: Dictionary, tile_index: int, data: Dictionary) -> void:
	state.phase = {"kind": "encounterDecision", "encounter": {"aPlayerId": a.id, "bPlayerId": b.id, "tileIndex": tile_index,
		"choiceA": {"status": "pending"}, "choiceB": {"status": "pending"}}}
	State.add_history(state, "%s遇见%s，双方决定战斗、交易或友好招呼。" % [a.name, b.name], {}, data.limits.history)


static func choose_encounter_opponent(state: Dictionary, opponent_id: Variant, data: Dictionary) -> bool:
	if state.phase.kind != "encounterChoice":
		return false
	var choice: Dictionary = state.phase.choice
	if opponent_id not in choice.opponentIds or opponent_id == choice.challengerId or opponent_id in state.unavailablePlayerIds:
		return false
	var challenger: Dictionary = state.players.get(choice.challengerId, {})
	var opponent: Dictionary = state.players.get(opponent_id, {})
	if challenger.is_empty() or opponent.is_empty() or challenger.position != choice.tileIndex or opponent.position != choice.tileIndex:
		return false
	if state.map.tiles[choice.tileIndex].get("safeZone", false):
		return false
	start_encounter_decision(state, challenger, opponent, choice.tileIndex, data)
	return true


static func choose_encounter_intent(state: Dictionary, action: Dictionary, data: Dictionary) -> Variant:
	if state.phase.kind != "encounterDecision" or action.get("side") not in ["a", "b"] or action.get("intent") not in ["battle", "trade", "greet"]:
		return false
	var encounter: Dictionary = state.phase.encounter
	var key: String = "choice" + action.side.to_upper()
	if encounter[key].status != "pending":
		return false
	var a: Dictionary = state.players.get(encounter.aPlayerId, {})
	var b: Dictionary = state.players.get(encounter.bPlayerId, {})
	if a.is_empty() or b.is_empty():
		return false
	var player := a if action.side == "a" else b
	if action.intent == "battle":
		State.add_history(state, "%s选择拔出武器，相遇立即转为战斗！" % player.name, {}, data.limits.history)
		return Pve.start_battle(state, a, "pvp", b.id, data)
	encounter[key] = {"status": "chosen", "intent": action.intent}
	if encounter.choiceA.status == "pending" or encounter.choiceB.status == "pending":
		State.add_history(state, "%s已经作出相遇选择，等待对方。" % player.name, {}, data.limits.history)
		return true
	if encounter.choiceA.intent == "trade" and encounter.choiceB.intent == "trade":
		state.phase = {"kind": "tradeOffer", "trade": {"aPlayerId": a.id, "bPlayerId": b.id,
			"tileIndex": encounter.tileIndex, "offerA": {"status": "pending"}, "offerB": {"status": "pending"}}}
		State.add_history(state, "%s与%s都愿意交易，开始准备报价。" % [a.name, b.name], {}, data.limits.history)
		return true
	State.add_history(state, "%s与%s友好招呼后相安无事。" % [a.name, b.name], {}, data.limits.history)
	return {"resolveTile": encounter.tileIndex}
