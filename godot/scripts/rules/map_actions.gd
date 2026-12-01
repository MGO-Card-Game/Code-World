extends RefCounted

const State = preload("res://scripts/rules/state.gd")
const Movement = preload("res://scripts/rules/movement.gd")
const Stages = preload("res://scripts/rules/stages.gd")
const Selectors = preload("res://scripts/rules/selectors.gd")
const Tiles = preload("res://scripts/rules/tiles.gd")


static func roll_movement(state: Dictionary, data: Dictionary) -> bool:
	if state.phase.kind != "awaitingRoll":
		return false
	var player: Dictionary = state.players[state.activePlayerId]
	var stats := Selectors.derived(player, data)
	var dice := []
	var raw := 0
	if player.has("forcedMovementRoll"):
		raw = player.forcedMovementRoll
		dice.append(raw)
		player.erase("forcedMovementRoll")
	else:
		for i in int(stats.movementDiceCount):
			var face := State.roll_die(state, stats.movementSides)
			dice.append(face)
			raw += face
		for item: Dictionary in player.blessings:
			for effect: Dictionary in data.blessings[item.kind].get("effects", []):
				if effect.type == "movementRollBonus":
					raw += int(effect.value)
	var roll := maxi(1, raw - maxi(0, player.get("nextMovementRollPenalty", 0)))
	player.erase("nextMovementRollPenalty")
	var origin: int = player.position
	state.lastMovementRoll = roll
	state.movementOrigin = origin
	var travel := Movement.advance_along_loop(state, player, roll)
	State.emit(state, {"type": "movementRolled", "playerId": player.id, "value": roll, "sides": stats.movementSides, "dice": dice})
	var moved := {"type": "playerMoved", "playerId": player.id, "from": origin, "to": player.position}
	if travel.steps != roll:
		moved.steps = travel.steps
	State.emit(state, moved)
	var line := "%s掷出 %d，抵达「%s」" % [player.name, roll, travel.targetTile.label]
	State.add_history(state, line + ("，已满足首领挑战条件。" if travel.interceptedAtGate else "。"), {}, data.limits.history)
	if travel.passedCamp:
		Stages.rest_at_stage_camp(state, player, travel.region, data)
	return _settle_movement_destination(state, player, travel, data)


static func _settle_movement_destination(state: Dictionary, player: Dictionary, travel: Dictionary, data: Dictionary) -> bool:
	if travel.interceptedAtGate:
		state.phase = {"kind": "bossGateChoice", "choice": {"playerId": player.id, "stageId": travel.region.id,
			"gateTileIndex": travel.region.gateIndex, "bossEnemyId": travel.region.bossEnemyId, "source": "arrival"}}
		return true
	return Tiles.resolve_tile(state, travel.targetTile, true, data)
