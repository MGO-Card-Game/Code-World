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
	if context.attackTotal > context.defenseTotal:
		var bonus := floori(context.random.call() * 2) + 1
		context.modifiers.bonusDamage += bonus
		context.addBattleLog.call("嗜血战甲触发，攻击总值 %d 高于防御总值 %d，本次伤害 +%d。" %
			[context.attackTotal, context.defenseTotal, bonus])


static func cracked_bulwark_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "defense" and context.item.has("battleMemo"):
		context.modifiers.sidesOverride = int(context.modifiers.get("sidesOverride", 6)) - 1


static func cracked_bulwark_before_damage(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.incoming > 0 and not context.item.has("battleMemo"):
		context.item.battleMemo = 1
		context.addBattleLog.call("裂口重盾被这一击震开，本场防御骰上限 −1。")


static func dusk_bell_before_damage(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.battle.round >= 4 and context.incoming > 0:
		context.reduceDamage.call(2)
		context.addBattleLog.call("暮钟板甲响起沉声，伤害减少 2。")


static func lucky_cloak_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "defense":
		context.modifiers.fullDamageOnFailedDefense = true


static func nameless_knight_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "defense" and context.ownHp * 10 < context.ownMaxHp * 3:
		context.modifiers.sidesOverride = int(context.modifiers.get("sidesOverride", 6)) + 1
		context.addBattleLog.call("无名骑士遗甲在濒死时收紧，本次防御骰上限 +1。")


static func oathkeeper_before_roll(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "defense" and context.opponentBaseAttack > context.ownBaseDefense:
		var bonus := int(parameters.defenseBonus)
		context.modifiers.flatBonus += bonus
		context.addBattleLog.call("对方基础攻击高于你的基础防御，缄誓披风使本次防御总值 +%d。" % bonus)


static func parry_shield_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "attack" and context.item.erase("battleMemo"):
		context.modifiers.sidesOverride = int(context.modifiers.get("sidesOverride", 6)) + 4
		context.addBattleLog.call("招架盾释放反击架势，本次攻击骰上限 +4。")


static func parry_shield_before_damage(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.incoming == 0:
		context.item.battleMemo = 1
		context.addBattleLog.call("招架盾完全挡下攻击，为下一次反击蓄势。")


static func riposte_after_defensive_opposed_roll(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.defenseTotal > context.attackTotal and not context.item.has("battleMemo"):
		context.item.battleMemo = int(parameters.bonus)
		context.addBattleLog.call("回锋鸢盾触发，防御总值 %d 高于攻击总值 %d，下次攻击总值 +%d。" %
			[context.defenseTotal, context.attackTotal, context.item.battleMemo])


static func riposte_before_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "attack" and context.item.has("battleMemo"):
		var bonus: int = context.item.battleMemo
		context.item.erase("battleMemo")
		context.modifiers.flatBonus += bonus
		context.addBattleLog.call("回锋鸢盾趁势反击，本次攻击总值 +%d。" % bonus)


static func slime_suit_before_roll(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "defense":
		context.modifiers.dieSidesCap = mini(context.modifiers.dieSidesCap, int(parameters.defenseSidesCap))


static func slime_suit_before_damage(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	var cap := int(parameters.damageCap)
	if context.incoming > cap:
		context.capDamage.call(cap)
		context.addBattleLog.call("粘液服吸收了冲击，本次伤害被压到 %d 点。" % cap)


static func steadfast_after_defensive_opposed_roll(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.defenseTotal < context.attackTotal:
		var reduction := int(parameters.reduction)
		context.modifiers.damageReduction += reduction
		context.addBattleLog.call("坚毅披风触发，防御总值 %d 低于攻击总值 %d，本次受到的伤害 −%d。" %
			[context.defenseTotal, context.attackTotal, reduction])


static func soft_armor_before_roll(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "attack":
		context.modifiers.attackDamagePenalty += int(parameters.penalty)


static func stoneheart_after_roll(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if context.dieKind == "defense" and 1 in context.roll.dice:
		context.modifiers.damageReduction += 3
		context.addBattleLog.call("岩心甲将防御骰的 1 化作岩障，本次伤害减少 3。")


static func ultimate_wall_modifiers(context: Dictionary, parameters: Dictionary, data: Dictionary) -> Array:
	# 每次按穿戴者位置取值，换装或跨阶段时无需在装备实例上保存加成。
	var position: int = context.player.position
	for region: Dictionary in data.map.regions:
		if position >= region.startIndex and position <= region.endIndex:
			return [{"type": "statBonus", "stat": "defense", "value": int(parameters[region.id])}]
	return []


static func undying_king_before_lethal_damage(context: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if not context.item.has("battleMemo"):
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


static func wicker_vest_before_damage(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	var bonus := int(parameters.bonus)
	context.addFinalDamage.call(bonus)
	context.addBattleLog.call("藤编背心使最终受到的伤害 +%d。" % bonus)


static func worn_iron_before_damage(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if context.incoming > 0 and context.incoming <= int(parameters.maxDamage):
		var reduction := int(parameters.reduction)
		context.reduceDamage.call(reduction)
		context.addBattleLog.call("磨损铁甲卸去部分冲击，伤害减少 %d。" % reduction)
