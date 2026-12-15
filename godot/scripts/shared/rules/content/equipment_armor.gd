extends RefCounted


static func ashen_iron_before_damage(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.incoming > 0 and not context.item.has("battleMemo"):
		context.item.battleMemo = 1
		context.reduceDamage.call(1)
		context.addBattleLog.call("灰铁胸甲卸掉了第一次冲击，伤害减少 1。")


static func blacksmiths_apron_before_damage(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.incoming >= int(parameters.threshold):
		var reduction := int(parameters.reduction)
		context.reduceDamage.call(reduction)
		context.addBattleLog.call("铁匠围裙的厚革吃下这记重击，伤害减少 %d。" % reduction)


static func bloodthirsty_after_opposed_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.attackRoll.sum > context.defenseRoll.sum:
		var bonus := floori(context.random.call() * 2) + 1
		context.modifiers.bonusDamage += bonus
		context.addBattleLog.call("嗜血战甲汲取攻势，本次攻击附加 %d 点伤害。" % bonus)


static func cracked_bulwark_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "defense" and context.item.has("battleMemo"):
		context.modifiers.sidesOverride = int(context.modifiers.get("sidesOverride", 6)) - 1


static func cracked_bulwark_before_damage(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.incoming > 0 and not context.item.has("battleMemo"):
		context.item.battleMemo = 1
		context.addBattleLog.call("裂口重盾被这一击震开，本场防御骰上限 -1。")


static func dusk_bell_before_damage(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.battle.round >= 4 and context.incoming > 0:
		context.reduceDamage.call(2)
		context.addBattleLog.call("暮钟板甲响起沉声，伤害减少 2。")


static func nameless_knight_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "defense" and context.ownHp * 10 < context.ownMaxHp * 3:
		context.modifiers.sidesOverride = int(context.modifiers.get("sidesOverride", 6)) + 1
		context.addBattleLog.call("无名骑士遗甲在濒死时收紧，本次防御骰上限 +1。")


static func oathkeeper_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "defense" and context.opponentBaseAttack > context.ownBaseDefense:
		context.modifiers.flatBonus += 2
		context.addBattleLog.call("缄誓披风在强敌面前收紧，本次防御 +2。")


static func parry_shield_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "attack" and context.item.erase("battleMemo"):
		context.modifiers.sidesOverride = int(context.modifiers.get("sidesOverride", 6)) + 4
		context.addBattleLog.call("招架盾释放反击架势，本次攻击骰上限 +4。")


static func parry_shield_before_damage(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.incoming == 0:
		context.item.battleMemo = 1
		context.addBattleLog.call("招架盾完全挡下攻击，为下一次反击蓄势。")


static func slime_suit_before_roll(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "defense":
		context.modifiers.dieSidesCap = mini(context.modifiers.dieSidesCap, int(parameters.defenseSidesCap))


static func slime_suit_before_damage(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	var cap := int(parameters.damageCap)
	if context.incoming > cap:
		context.capDamage.call(cap)
		context.addBattleLog.call("粘液服吸收了冲击，本次伤害被压到 %d 点。" % cap)


static func steadfast_after_defensive_opposed_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.attackRoll.sum > context.defenseRoll.sum:
		context.modifiers.flatBonus += 2
		context.addBattleLog.call("坚毅披风迎住强攻，本回合防御 +2。")


static func stoneheart_after_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "defense" and 1 in context.roll.dice:
		context.modifiers.damageReduction += 3
		context.addBattleLog.call("岩心甲将防御骰的 1 化作岩障，本次伤害减少 3。")


static func ultimate_wall_modifiers(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> Array:
	var base_attack: int = context.player.baseAttack
	var reduction := base_attack - floori(base_attack / 2.0)
	return [
		{"type": "statBonus", "stat": "attack", "value": -reduction},
		{"type": "statBonus", "stat": "defense", "value": reduction},
	]


static func undying_king_before_damage(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.incoming >= context.ownHp and not context.item.has("battleMemo"):
		context.item.battleMemo = 1
		var retained_hp := ceili(context.ownMaxHp / 2.0)
		context.keepAtLeast.call(retained_hp)
		context.addBattleLog.call("不灭王铠挡住致命一击，保留 %d 点生命。" % retained_hp)


static func waning_moon_before_damage(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.incoming > 0 and not context.item.has("battleMemo"):
		context.item.battleMemo = 1
		var halved := floori(context.incoming / 2.0)
		context.reduceDamage.call(context.incoming - halved)
		context.addBattleLog.call("残月胸甲吸收了这一击的余势，伤害减半至 %d。" % halved)


static func worn_iron_before_damage(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.incoming > 0:
		context.reduceDamage.call(1)
		context.addBattleLog.call("磨损铁甲卸掉了一部分冲击，伤害减少 1。")
