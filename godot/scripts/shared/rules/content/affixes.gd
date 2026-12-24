extends RefCounted


static func cornered_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack" or context.ownHp * int(parameters["body.body[1].test.left.right"]) >= context.ownMaxHp:
		return
	context.modifiers.flatBonus += int(parameters["body.body[2].expression.right"])
	context.addBattleLog.call("负伤的野兽发起反扑，本次攻击总值 +3。")


static func cunning_before_damage(context: Dictionary, _parameters: Dictionary) -> void:
	if context.battle.get("cunningUsed", false) or context.pendingDamage.call() <= 0:
		return
	context.battle.cunningUsed = true
	context.capDamage.call(0)
	context.addBattleLog.call("狡黠的对手避开了本场首次伤害。")


static func venomous_after_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack":
		return
	var bonus := int(parameters["body.body[1].expression.right"])
	context.modifiers.bonusDamage += bonus
	context.addBattleLog.call("毒液渗入伤口，本次伤害 +%d。" % bonus)
