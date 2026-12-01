extends RefCounted

const State = preload("res://scripts/rules/state.gd")


static func advance_completed_turn(state: Dictionary, data: Dictionary) -> void:
	var outgoing: Dictionary = state.players[state.activePlayerId]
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
	state.activePlayerId = State.next_player_id(state)
	state.turn += 1
	state.erase("lastMovementRoll")
	state.erase("movementOrigin")
	var incoming: Dictionary = state.players[state.activePlayerId]
	var line := "轮到%s行动。" % incoming.name
	if incoming.has("skipNextMovement"):
		line = "%s受%s影响，本回合无法移动。" % [incoming.name, incoming.skipNextMovement.reason]
		incoming.erase("skipNextMovement")
		state.phase = {"kind": "turnComplete"}
	else:
		state.phase = {"kind": "awaitingRoll"}
	State.emit(state, {"type": "turnStarted", "playerId": incoming.id, "turn": state.turn})
	State.add_history(state, line, {}, data.limits.history)


static func rebase_event_ids(state: Dictionary, start_id: int) -> Dictionary:
	var offset := start_id - 1
	for event: Dictionary in state.lastEvents:
		event.id += offset
	state.nextEventId += offset
	return state
