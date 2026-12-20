extends RefCounted

const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")


static func bonus(player: Dictionary, type: String, target: String, data: Dictionary) -> int:
	var total := 0
	for item: Dictionary in player.equipment:
		var definition: Dictionary = data.equipment[item.kind]
		total += _sum(definition.get("modifiers", []), type, target)
		if item.get("enhanced", false):
			total += _sum([data.forge.enhancements[definition.category]], type, target)
		var effects: Dictionary = definition.get("effects", {})
		if effects.has("modifiers"):
			var result := Handlers.dispatch_effect(effects.modifiers, {"player": player, "item": item}, data)
			# Battle entry validates the complete equipment before mutating state.
			if result.ok:
				total += _sum(result.value, type, target)
	for blessing: Dictionary in player.blessings:
		total += _sum(data.blessings[blessing.kind].get("modifiers", []), type, target)
	if type == "diceCount" and target == "attack":
		total += Blessings.attack_dice_bonus(player, data)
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


static func combat_stat(player: Dictionary, stat: String, data: Dictionary) -> int:
	var base: int = player.baseAttack if stat == "attack" else player.baseDefense
	return maxi(0, base + bonus(player, "statBonus", stat, data))


static func pvp_hp_transfer_amount(winner: Dictionary, loser: Dictionary, data: Dictionary) -> int:
	return maxi(0, mini(int(data.limits.hpTransfer), mini(winner.maxHp - winner.hp, loser.hp - 1)))


static func derived(player: Dictionary, data: Dictionary) -> Dictionary:
	return {
		"attack": combat_stat(player, "attack", data),
		"defense": combat_stat(player, "defense", data),
		"blessingCapacity": Blessings.blessing_capacity(player),
		"movementSides": maxi(data.limits.minimumDie, int(data.limits.movementDie) + bonus(player, "dieSides", "movement", data)),
		"movementDiceCount": maxi(1, 1 + bonus(player, "diceCount", "movement", data)),
	}


static func enemy_modifiers(battle: Dictionary, data: Dictionary) -> Array:
	var enemy: Dictionary = data.enemies[battle.enemyId]
	var modifiers: Array = enemy.get("modifiers", []).duplicate()
	if battle.has("enemyAffix"):
		modifiers.append_array(data.eliteBaseModifiers)
		modifiers.append_array(data.affixes[battle.enemyAffix].modifiers)
	return modifiers


static func enemy_die_sides_bonus(battle: Dictionary, die: String, data: Dictionary) -> int:
	return _sum(enemy_modifiers(battle, data), "dieSides", die)


static func enemy_dice_count_bonus(battle: Dictionary, die: String, data: Dictionary) -> int:
	return _sum(enemy_modifiers(battle, data), "diceCount", die)


static func battle_has_elite_enemy(battle: Dictionary, data: Dictionary) -> bool:
	return data.enemies.get(battle.get("enemyId", ""), {}).get("tier") == "elite"


static func enemy_stats(battle: Dictionary, data: Dictionary) -> Dictionary:
	var enemy: Dictionary = data.enemies[battle.enemyId]
	var modifiers := enemy_modifiers(battle, data)
	var title: String = enemy.name
	if battle.has("enemyAffix"):
		title = str(data.affixes[battle.enemyAffix].name) + title
	return {"name":title, "maxHp":int(enemy.maxHp) + _sum(modifiers, "maxHp", ""),
		"attack":int(enemy.attack) + _sum(modifiers, "statBonus", "attack"),
		"defense":int(enemy.defense) + _sum(modifiers, "statBonus", "defense")}


static func playable_scrolls(player: Dictionary, timing: String, battle: Dictionary, data: Dictionary,
		rejections: Dictionary = {}) -> Array:
	var playable := []
	for item: Dictionary in player.equipment:
		if timing in data.equipment[item.kind].get("effects", {}).get("blockedScrollTimings", []):
			return playable
	for card: Dictionary in player.scrolls:
		var definition: Dictionary = data.scrolls[card.kind]
		if timing not in definition.timings:
			continue
		if definition.has("usableAgainst") and not battle.is_empty():
			var id: String = definition.usableAgainst.handler
			var result := Handlers.registry.dispatch(id, [battle, data], data)
			if not result.ok:
				rejections[card.instanceId] = result
				continue
			if not result.value:
				continue
		playable.append(card.instanceId)
	return playable
