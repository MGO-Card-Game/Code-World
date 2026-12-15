extends RefCounted

const BoardMap = preload("res://scripts/shared/rules/map.gd")
const Stages = preload("res://scripts/shared/rules/stages.gd")


static func advance_along_loop(state: Dictionary, player: Dictionary, roll: int) -> Dictionary:
	var region := BoardMap.region_for_position(state.map, player.position)
	var laps_before: int = player.stageProgress[region.id].laps
	var size := int(region.endIndex) - int(region.startIndex) + 1
	player.previousStopPosition = player.position
	var passed_camp := false
	var intercepted := false
	var steps := 0
	while steps < roll:
		steps += 1
		player.position = int(region.startIndex) + (int(player.position) - int(region.startIndex) + 1) % size
		if player.position == region.entryIndex:
			passed_camp = true
		if player.position == region.gateIndex:
			player.stageProgress[region.id].laps += 1
			if Stages.stage_boss_unlocked(player, region):
				intercepted = true
				break
	return {"region": region, "targetTile": state.map.tiles[player.position], "interceptedAtGate": intercepted,
		"passedCamp": passed_camp, "steps": steps, "lapsBefore": laps_before}


static func land_directly_at(state: Dictionary, player: Dictionary, region: Dictionary, position: int, data: Dictionary) -> Dictionary:
	player.previousStopPosition = player.position
	player.position = position
	var intercepted := false
	if position == region.gateIndex:
		player.stageProgress[region.id].laps += 1
		intercepted = Stages.stage_boss_unlocked(player, region)
	if position == region.entryIndex:
		Stages.rest_at_stage_camp(state, player, region, data)
	return {"interceptedAtGate": intercepted, "targetTile": state.map.tiles[position]}
