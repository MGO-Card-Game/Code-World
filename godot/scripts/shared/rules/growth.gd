extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")


static func apply_stat_growth(state: Dictionary, player: Dictionary, option: Variant, data: Dictionary) -> bool:
	if option not in data.growth.options:
		return false
	var value: int = data.growth.stats[option].value
	match option:
		"attack":
			player.baseAttack += value
		"defense":
			player.baseDefense += value
		"maxHp":
			increase_max_hp(state, player, value, value, "growth")
	return true


static func increase_max_hp(state: Dictionary, player: Dictionary, value: int, heal: int, reason: String) -> void:
	var maximum: int = player.maxHp
	var hp: int = player.hp
	player.maxHp += value
	player.hp = mini(player.maxHp, hp + heal)
	State.emit(state, {"type": "maxHpChanged", "playerId": player.id, "from": maximum, "to": player.maxHp})
	State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": hp, "to": player.hp,
		"maxHp": player.maxHp, "reason": reason})
