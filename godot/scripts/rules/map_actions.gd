extends RefCounted

const State = preload("res://scripts/rules/state.gd")
const BoardMap = preload("res://scripts/rules/map.gd")
const Pve = preload("res://scripts/rules/pve.gd")
const Economy = preload("res://scripts/rules/economy.gd")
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
		_present_boss_gate(state, player, travel.region, "arrival")
		return true
	return Tiles.resolve_tile(state, travel.targetTile, true, data)


static func _present_boss_gate(state: Dictionary, player: Dictionary, region: Dictionary, source: String) -> void:
	state.phase = {"kind": "bossGateChoice", "choice": {"playerId": player.id, "stageId": region.id,
		"gateTileIndex": region.gateIndex, "bossEnemyId": region.bossEnemyId, "source": source}}


static func open_boss_gate(state: Dictionary, data: Dictionary) -> bool:
	var player: Dictionary = state.players.get(state.activePlayerId, {})
	if player.is_empty() or not Stages.can_open_boss_gate(state, player):
		return false
	var region := BoardMap.region_for_position(state.map, player.position)
	_present_boss_gate(state, player, region, "standing")
	State.add_history(state, "%s在「%s」守关门前查看首领入口。" % [player.name, region.name], {}, data.limits.history)
	return true


static func _gate_region(state: Dictionary, player: Dictionary, choice: Dictionary) -> Dictionary:
	if player.is_empty() or player.position != choice.gateTileIndex:
		return {}
	var index := Stages.stage_index(state.map, choice.stageId)
	return state.map.regions[index] if index >= 0 else {}


static func buy_boss_key(state: Dictionary, data: Dictionary) -> bool:
	if state.phase.kind != "bossGateChoice":
		return false
	var choice: Dictionary = state.phase.choice
	var player: Dictionary = state.players.get(choice.playerId, {})
	var region := _gate_region(state, player, choice)
	if region.is_empty() or not Stages.stage_boss_unlocked(player, region):
		return false
	var progress: Dictionary = player.stageProgress[region.id]
	var price := Economy.boss_key_price(state.map, region.id, data)
	if progress.bossKeyPurchased or not Economy.spend_gold(state, player, price, "bossKey"):
		return false
	progress.bossKeyPurchased = true
	State.add_history(state, "%s花费 %d 金币购买了%s的首领钥匙。" % [player.name, price, region.name], {}, data.limits.history)
	return true


static func choose_boss_challenge(state: Dictionary, challenge: Variant, data: Dictionary) -> bool:
	if state.phase.kind != "bossGateChoice" or challenge is not bool:
		return false
	var choice: Dictionary = state.phase.choice
	var player: Dictionary = state.players.get(choice.playerId, {})
	var region := _gate_region(state, player, choice)
	if region.is_empty():
		return false
	if not challenge:
		state.phase = {"kind": "awaitingRoll" if choice.source == "standing" else "turnComplete"}
		State.add_history(state, "%s暂不挑战%s首领，继续整备。" % [player.name, region.name], {}, data.limits.history)
		return true
	if not Stages.stage_boss_unlocked(player, region) or not player.stageProgress[region.id].bossKeyPurchased:
		return false
	return Pve.start_battle(state, player, "boss", choice.bossEnemyId, data,
		{"stageId": region.id, "tileIndex": choice.gateTileIndex})
