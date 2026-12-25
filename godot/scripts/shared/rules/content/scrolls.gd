extends RefCounted

const Progress = preload("res://scripts/shared/data/equipment_progress.gd")


static func empty_slot_bonus(context: Dictionary, parameters: Dictionary) -> void:
	var slots := Progress.empty_slots(context.player, context.rules)
	var bonus := slots * int(parameters.bonus)
	context.modifiers.flatBonus += bonus
	context.addBattleLog.call("%s计入 %d 个空装备槽，总值 +%d。" % [context.title, slots, bonus])


static func sunder_armor(context: Dictionary, _parameters: Dictionary) -> void:
	context.modifiers.halveDefenseTotal = true


static func sacrificial_slash(context: Dictionary, _parameters: Dictionary) -> void:
	context.modifiers.ignoreDefensePercent = 100
	context.modifiers.takeDefenseDamage = true


static func prophecy(context: Dictionary, _parameters: Dictionary) -> void:
	context.modifiers.rollGroupTwice = true


static func targets_elite_or_boss(battle: Dictionary, data: Dictionary) -> bool:
	var enemy: Dictionary = data.enemies.get(battle.get("enemyId", ""), {})
	return battle.kind == "boss" or enemy.get("tier") == "elite" or battle.has("enemyAffix")


static func decapitation_order(context: Dictionary, parameters: Dictionary) -> void:
	var bonus := int(parameters.bonusDamage)
	context.modifiers.bonusDamage += bonus
	context.addBattleLog.call("斩首命令锁定强敌，本次伤害 +%d。" % bonus)


static func headhunt_order(context: Dictionary, parameters: Dictionary) -> void:
	var bonus := int(parameters.bonusDamage)
	context.modifiers.bonusDamage += bonus
	context.addBattleLog.call("猎头令锁定强敌，本次伤害 +%d。" % bonus)
