extends RefCounted


static func cornered_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack" or context.ownHp * int(parameters["body.body[1].test.left.right"]) >= context.ownMaxHp:
		return
	context.modifiers.flatBonus += int(parameters["body.body[2].expression.right"])
	context.addBattleLog.call("负伤的野兽发起反扑，本次攻击 +3。")


static func venomous_after_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack":
		return
	context.modifiers.bonusDamage += int(parameters["body.body[1].expression.right"])
	context.addBattleLog.call("毒液渗入伤口，额外造成 1 点伤害。")
