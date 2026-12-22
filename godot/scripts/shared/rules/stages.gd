extends RefCounted

const BoardMap = preload("res://scripts/shared/rules/map.gd")
const State = preload("res://scripts/shared/rules/state.gd")


static func stage_boss_unlocked(player: Dictionary, region: Dictionary) -> bool:
	for requirement: Dictionary in region.requirements:
		if player.stageProgress[region.id][requirement.type] < requirement.target:
			return false
	return true


static func stage_index(board: Dictionary, stage_id: String) -> int:
	for i in board.regions.size():
		if board.regions[i].id == stage_id:
			return i
	return -1


static func next_stage(board: Dictionary, stage_id: String) -> Dictionary:
	var index := stage_index(board, stage_id)
	if index >= 0 and index + 1 < board.regions.size():
		return board.regions[index + 1]
	return {}


static func record_boss_defeat(player: Dictionary, stage_id: String) -> void:
	player.stageProgress[stage_id].bossDefeated = true


static func can_open_boss_gate(state: Dictionary, player: Dictionary) -> bool:
	if state.phase.kind not in ["awaitingRoll", "turnComplete"] or state.activePlayerId != player.id:
		return false
	var region := BoardMap.region_for_position(state.map, player.position)
	return player.position == region.gateIndex and stage_boss_unlocked(player, region)


static func record_elite_victory(player: Dictionary, region_id: String) -> void:
	player.stageProgress[region_id].eliteVictories += 1


static func rest_at_stage_camp(state: Dictionary, player: Dictionary, region: Dictionary, data: Dictionary) -> void:
	if player.hp >= player.maxHp:
		return
	var before: int = player.hp
	player.hp = player.maxHp
	State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": before,
		"to": player.hp, "maxHp": player.maxHp, "reason": "camp"})
	State.add_history(state, "%s在「%s」休整，生命回满。" % [player.name, state.map.tiles[region.entryIndex].label], {}, data.limits.history)
