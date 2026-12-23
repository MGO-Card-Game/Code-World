extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Rarity = preload("res://scripts/shared/rules/content/rarity.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")


static func advance_completed_turn(state: Dictionary, data: Dictionary) -> void:
	var outgoing: Dictionary = state.players[state.activePlayerId]
	outgoing.hasCompletedTurn = true
	if outgoing.has("timedStatPenalties"):
		var kept := []
		var doom_expired := false
		for penalty: Dictionary in outgoing.timedStatPenalties:
			if penalty.appliedOnTurn != state.turn:
				penalty.remainingTurns -= 1
				if penalty.remainingTurns <= 0:
					doom_expired = doom_expired or penalty.kind == "doomPossession"
					continue
			kept.append(penalty)
		if kept.is_empty():
			outgoing.erase("timedStatPenalties")
		else:
			outgoing.timedStatPenalties = kept
		if doom_expired:
			State.add_history(state, "%s身上的厄运终于消散了。" % outgoing.name, {}, data.limits.history)
	start_next_turn(state, data)


## 没有可行动的玩家时，保留轮转起点，等首位未通关者回座后再计回合和补牌。
static func start_next_turn(state: Dictionary, data: Dictionary) -> void:
	var next := State.next_player_id(state)
	state.erase("landingPlayerId")
	state.erase("resumeRollAfterScroll")
	state.erase("tradeTargets")
	state.erase("lastMovementRoll")
	state.erase("usedMovementScroll")
	state.erase("movementOrigin")
	if next.is_empty():
		state.phase = {"kind":"waitingForPlayers"}
		State.add_history(state, "等待未登顶的旅者回座。", {}, data.limits.history)
		return
	state.activePlayerId = next
	state.turn += 1
	var incoming: Dictionary = state.players[state.activePlayerId]
	var line := "轮到%s行动。" % incoming.name
	if incoming.has("skipNextMovement"):
		line = "%s受%s影响，本回合跳过移动骰。" % [incoming.name, incoming.skipNextMovement.reason]
		incoming.erase("skipNextMovement")
		state.phase = {"kind": "turnComplete"}
	else:
		state.phase = {"kind": "awaitingRoll"}
	State.emit(state, {"type": "turnStarted", "playerId": incoming.id, "turn": state.turn})
	# 只跳过移动仍有本回合。离线未轮到的席位不补牌，回座也不追发。
	if incoming.get("hasCompletedTurn", false) and incoming.id not in state.unavailablePlayerIds:
		var region: String = state.map.tiles[incoming.position].region
		var draw := State.deal_cursor(state.map.seed, data, state.turn)
		var kind := Rarity.pick_by_rarity(draw, data.pools.scrolls, data.scrolls, data.rarity.order, data.initial.turnDraw[region])
		Resources.grant_scroll(state, incoming, data, kind)
	State.add_history(state, line, {}, data.limits.history)


static func rebase_event_ids(state: Dictionary, start_id: int) -> Dictionary:
	var offset := start_id - 1
	for event: Dictionary in state.lastEvents:
		event.id += offset
	state.nextEventId += offset
	return state
