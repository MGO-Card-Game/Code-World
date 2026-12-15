extends RefCounted


static func targets_elite_or_boss(battle: Dictionary, data: Dictionary) -> bool:
	var enemy: Dictionary = data.enemies.get(battle.get("enemyId", ""), {})
	return battle.kind == "boss" or enemy.get("tier") == "elite" or battle.has("enemyAffix")


static func decapitation_order(context: Dictionary, parameters: Dictionary) -> void:
	var bonus := int(parameters["body.body[0].expression.right"])
	context.modifiers.bonusDamage += bonus
	context.addBattleLog.call("斩首命令锁定强敌，额外造成 %d 点伤害。" % bonus)


static func headhunt_order(context: Dictionary, parameters: Dictionary) -> void:
	var bonus := int(parameters["body.body[0].expression.right"])
	context.modifiers.bonusDamage += bonus
	context.addBattleLog.call("猎头令锁定强敌，额外造成 %d 点伤害。" % bonus)
