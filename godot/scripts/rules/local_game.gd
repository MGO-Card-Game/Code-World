extends RefCounted

## Authoritative game state for the native first encounter. An unsupported or
## out-of-turn action discards the entire draft, including its random cursor.
const State = preload("res://scripts/rules/game_state.gd")
const Random = preload("res://scripts/rules/random.gd")
const PvE = preload("res://scripts/rules/pve.gd")
const Views = preload("res://scripts/rules/seat_view.gd")

var _state: Dictionary


func _init(seed_value: int, names: Dictionary = {}, seats: Array = ["player1", "player2"]) -> void:
	_state = State.create(seed_value, names, seats)


func snapshot() -> Dictionary:
	return _state.duplicate(true)


func has_seat(seat: String) -> bool:
	return not _state.is_empty() and _state.players.has(seat)


func current_actor() -> String:
	if _state.is_empty():
		return ""
	match _state.phase.kind:
		"battle": return _state.phase.battle.aPlayerId
		"pveReward": return _state.phase.notice.playerId
		_: return _state.activePlayerId


func view_for(seat: String) -> Dictionary:
	return {} if _state.is_empty() else Views.for_seat(_state, seat)


func submit(seat: String, action: Dictionary) -> bool:
	if not has_seat(seat) or seat != current_actor():
		return false
	var draft := _state.duplicate(true)
	draft.lastEvents = []
	match action.get("type"):
		"rollMovement":
			if draft.phase.kind != "awaitingRoll" or not _move(draft):
				return false
		"submitScrollChoice":
			if draft.phase.kind != "battle" or action.get("side") != "a" or draft.phase.battle.choiceA.status != "pending":
				return false
			var cards = action.get("instanceIds", [])
			if cards is not Array or not cards.is_empty() or not PvE.resolve_round(draft):
				return false
		"acknowledgePveReward":
			if draft.phase.kind != "pveReward":
				return false
			draft.phase = {"kind": "turnComplete"}
		"endTurn":
			if draft.phase.kind != "turnComplete":
				return false
			_end_turn(draft)
		_:
			return false
	_state = draft
	return true


static func _move(state: Dictionary) -> bool:
	var player: Dictionary = state.players[state.activePlayerId]
	var stats := State.derived(player)
	var dice := []
	var distance := 0
	for i in int(stats.movementDiceCount):
		var face := Random.die(state, stats.movementSides)
		dice.append(face)
		distance += face
	var origin: int = player.position
	var region := State.region_at(state.map, origin)
	var size := int(region.endIndex) - int(region.startIndex) + 1
	var passed_camp := false
	for step in distance:
		player.position = int(region.startIndex) + (int(player.position) - int(region.startIndex) + 1) % size
		if player.position == region.entryIndex:
			passed_camp = true
		if player.position == region.gateIndex:
			player.stageProgress[region.id].laps += 1
			if State.boss_unlocked(player, region):
				return false
	var tile: Dictionary = state.map.tiles[player.position]
	player.previousStopPosition = origin
	state.movementOrigin = origin
	state.lastMovementRoll = distance
	State.emit(state, {"type": "movementRolled", "playerId": player.id, "value": distance, "sides": stats.movementSides, "dice": dice})
	State.emit(state, {"type": "playerMoved", "playerId": player.id, "from": origin, "to": player.position})
	State.narrate(state, "%s掷出 %d，抵达「%s」。" % [player.name, distance, tile.label])
	if passed_camp and player.hp < player.maxHp:
		_heal(state, player, player.maxHp - player.hp, "camp")
		State.narrate(state, "%s在「%s」休整，生命回满。" % [player.name, state.map.tiles[region.entryIndex].label])
	if not tile.get("safeZone", false):
		for other: Dictionary in state.players.values():
			if other.id != player.id and other.position == player.position and other.id not in state.unavailablePlayerIds:
				return false
	state.phase = {"kind": "turnComplete"}
	match tile.type:
		"battle":
			return PvE.encounter(state, player, tile)
		"start", "gate":
			State.narrate(state, "%s来到「%s」。" % [player.name, tile.label])
		"spring":
			var healed := mini(5, int(player.maxHp) - int(player.hp))
			_heal(state, player, healed, "spring")
			State.narrate(state, "%s在泉水恢复了 %d 点生命。" % [player.name, healed])
		"tunnel":
			for other: Dictionary in state.map.tiles:
				if other.type == "tunnel" and other.id != tile.id:
					player.position = other.id
					State.emit(state, {"type": "playerMoved", "playerId": player.id, "from": tile.id, "to": other.id})
					State.narrate(state, "%s穿过「%s」，从另一端出口抵达了「%s」。" % [player.name, tile.label, other.label])
					return true
			return false
		_:
			return false
	return true


static func _heal(state: Dictionary, player: Dictionary, amount: int, reason: String) -> void:
	if amount == 0:
		return
	var before: int = player.hp
	player.hp += amount
	State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": before, "to": player.hp,
		"maxHp": player.maxHp, "reason": reason})


static func _end_turn(state: Dictionary) -> void:
	var order: Array = state.turnOrder
	var index := order.find(state.activePlayerId)
	for offset in range(1, order.size() + 1):
		var next: String = order[(index + offset) % order.size()]
		if next not in state.unavailablePlayerIds:
			state.activePlayerId = next
			break
	state.turn += 1
	state.erase("lastMovementRoll")
	state.erase("movementOrigin")
	state.phase = {"kind": "awaitingRoll"}
	State.emit(state, {"type": "turnStarted", "playerId": state.activePlayerId, "turn": state.turn})
	State.narrate(state, "轮到%s行动。" % state.players[state.activePlayerId].name)
