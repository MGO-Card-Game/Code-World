extends RefCounted

const Stages = preload("res://scripts/rules/stages.gd")
const State = preload("res://scripts/rules/state.gd")


static func grant_gold(state: Dictionary, player: Dictionary, base_amount: float, reason: String, data: Dictionary) -> int:
	var multiplier := 1.0
	for blessing: Dictionary in player.blessings:
		var blessing_multiplier := 1.0
		for effect: Dictionary in data.blessings[blessing.kind].get("effects", []):
			if effect.type == "goldGainMultiplier":
				blessing_multiplier *= float(effect.multiplier)
		multiplier *= blessing_multiplier
	var amount := maxi(0, floori(maxi(0, floori(base_amount)) * multiplier))
	if amount == 0:
		return 0
	var before: int = player.gold
	player.gold += amount
	State.emit(state, {"type": "goldChanged", "playerId": player.id, "from": before, "to": player.gold, "reason": reason})
	return amount


static func boss_key_price(board: Dictionary, stage_id: String, data: Dictionary) -> int:
	return (Stages.stage_index(board, stage_id) + 1) * int(data.economy.bossKeyPerStage)


static func spend_gold(state: Dictionary, player: Dictionary, amount: int, reason: String) -> bool:
	if amount <= 0 or player.gold < amount:
		return false
	var before: int = player.gold
	player.gold -= amount
	State.emit(state, {"type": "goldChanged", "playerId": player.id, "from": before, "to": player.gold, "reason": reason})
	return true


static func salvage_equipment(state: Dictionary, player: Dictionary, kind: String, data: Dictionary) -> int:
	return grant_gold(state, player, data.economy.equipmentSalvage[data.equipment[kind].rarity], "salvage", data)
