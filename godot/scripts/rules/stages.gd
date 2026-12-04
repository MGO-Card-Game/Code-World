extends RefCounted

const State = preload("res://scripts/rules/state.gd")


static func stage_boss_unlocked(player: Dictionary, region: Dictionary) -> bool:
	for requirement: Dictionary in region.requirements:
		if player.stageProgress[region.id][requirement.type] < requirement.target:
			return false
	return true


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
