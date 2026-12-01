extends RefCounted


static func bonus(player: Dictionary, type: String, target: String, data: Dictionary) -> int:
	var total := 0
	for item: Dictionary in player.equipment:
		total += _sum(data.equipment[item.kind].get("modifiers", []), type, target)
	for blessing: Dictionary in player.blessings:
		total += _sum(data.blessings[blessing.kind].get("modifiers", []), type, target)
	if type == "statBonus":
		for penalty: Dictionary in player.get("timedStatPenalties", []):
			total -= maxi(0, int(penalty.get(target, 0)))
	return total


static func _sum(modifiers: Array, type: String, target: String) -> int:
	var value := 0
	for modifier: Dictionary in modifiers:
		if modifier.type == type and modifier.get("stat", modifier.get("die", "")) == target:
			value += int(modifier.value)
	return value


static func derived(player: Dictionary, data: Dictionary) -> Dictionary:
	var capacity := 1
	for stage: Dictionary in player.stageProgress.values():
		capacity += int(stage.bossDefeated)
	return {
		"attack": maxi(0, int(player.baseAttack) + bonus(player, "statBonus", "attack", data)),
		"defense": maxi(0, int(player.baseDefense) + bonus(player, "statBonus", "defense", data)),
		"blessingCapacity": capacity,
		"movementSides": maxi(data.limits.minimumDie, int(data.limits.movementDie) + bonus(player, "dieSides", "movement", data)),
		"movementDiceCount": maxi(1, 1 + bonus(player, "diceCount", "movement", data)),
	}


static func enemy_stats(battle: Dictionary, data: Dictionary) -> Dictionary:
	var enemy: Dictionary = data.enemies[battle.enemyId]
	var modifiers: Array = enemy.get("modifiers", []).duplicate()
	var title: String = enemy.name
	if battle.has("enemyAffix"):
		var affix: Dictionary = data.affixes[battle.enemyAffix]
		modifiers.append_array(data.eliteBaseModifiers)
		modifiers.append_array(affix.modifiers)
		title = str(affix.name) + title
	return {"name":title, "maxHp":int(enemy.maxHp) + _sum(modifiers, "maxHp", ""),
		"attack":int(enemy.attack) + _sum(modifiers, "statBonus", "attack"),
		"defense":int(enemy.defense) + _sum(modifiers, "statBonus", "defense")}
