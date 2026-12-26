extends RefCounted


static func _rolled_max_attack(context: Dictionary) -> bool:
	return context.dieKind == "attack" and context.roll.dice.has(context.roll.sides)


static func bandit_chief_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack" or context.attacksPerformed > int(parameters["body.body[0].test.right.right"]):
		return
	context.modifiers.extraAttacks += int(parameters["body.body[1].expression.right"])
	context.addBattleLog.call("山匪头目动作如潮，开场这一击连挥两次。")


static func bandit_chief_after_roll(context: Dictionary, parameters: Dictionary) -> void:
	if not _rolled_max_attack(context):
		return
	var bonus := int(parameters["body.body[1].expression.right"])
	context.modifiers.bonusDamage += bonus
	context.addBattleLog.call("山匪头目的重斧砸中要害，本次伤害 +%d。" % bonus)


static func bandit_lackey_after_damage(context: Dictionary, parameters: Dictionary) -> void:
	var stolen: int = context.stealGold.call(int(parameters.gold))
	if stolen > 0:
		context.addBattleLog.call("山贼喽啰顺手牵羊，偷走 %d 金币，本场累计 %d 金币。" % [stolen, context.battle.stolenGold])


static func bio_slug_before_damage(context: Dictionary, parameters: Dictionary) -> void:
	if int(context.incoming) <= int(parameters["body.body[0].test.right"]):
		return
	context.capDamage.call(int(parameters["body.body[1].expression.arguments[0]"]))
	context.addBattleLog.call("生化蛞蝓的凝胶质吸收了冲击，本次伤害被压到 3 点。")


static func cockatrice_on_battle_start(context: Dictionary, _parameters: Dictionary) -> void:
	context.battle.petrifiedStats = {"attack":context.playerStat.call("attack"), "defense":context.playerStat.call("defense")}
	context.addBattleLog.call("石化凝视使玩家进场时的攻击和防御在首轮归零。")


static func dragon_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.ownHp >= int(parameters["body.body[0].test.right"]):
		return
	if context.dieKind == "defense":
		context.modifiers.flatBonus -= int(parameters["body.body[1].consequent.body[0].expression.right"])
		context.modifiers.sidesOverride = int(parameters["body.body[1].consequent.body[1].expression.right"])
		context.addBattleLog.call("暴怒让巨龙放弃防守，本次防御总值 −2，防御骰恢复为 D6。")
		return
	context.modifiers.flatBonus += int(parameters["body.body[2].expression.right"])
	context.modifiers.sidesOverride = int(parameters["body.body[3].expression.right"])
	context.addBattleLog.call("峰顶巨龙陷入暴怒，本次攻击总值 +2，攻击骰提升为 D8。")
	if context.ownHp >= int(parameters["body.body[5].test.right"]):
		return
	context.modifiers.flatBonus += int(parameters["body.body[6].expression.right"])
	context.addBattleLog.call("峰顶巨龙进入最终阶段，本次攻击总值再 +2。")
	context.dealDamage.call(int(parameters["body.body[8].expression.arguments[0]"]), "真·巨龙打击")


static func frost_fang_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack" or context.ownHp * int(parameters["body.body[0].test.right.left.right"]) <= context.ownMaxHp:
		return
	context.modifiers.flatBonus += int(parameters["body.body[1].expression.right"])
	context.addBattleLog.call("霜牙巨兽亮出霜锋之牙，本次攻击总值 +2。")


static func frost_fang_after_attack(context: Dictionary, parameters: Dictionary) -> void:
	if context.damageDealt <= int(parameters["body.body[0].test.right"]):
		return
	context.penalizeNextPlayerAttack.call(
		int(parameters["body.body[1].expression.arguments[0]"]), "霜冻之铠散出寒气，玩家下次攻击总值 −2。"
	)


static func frost_ogre_after_attack(context: Dictionary, parameters: Dictionary) -> void:
	if context.damageDealt <= 0 or context.battle.has("nextDefenseDieSidesPenaltyA"):
		return
	var penalty := int(parameters.penalty)
	context.battle.nextDefenseDieSidesPenaltyA = penalty
	context.addBattleLog.call("冰冻食人魔造成冻伤，玩家下次防御骰上限 −%d。" % penalty)


static func frost_wraith_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "defense" or context.ownHp * int(parameters["body.body[0].test.right.left.right"]) >= context.ownMaxHp:
		return
	context.modifiers.flatBonus += int(parameters["body.body[1].expression.right"])
	context.addBattleLog.call("霜幕笼罩怨灵，本次防御总值 +2。")


static func hibernating_bear_before_roll(context: Dictionary, _parameters: Dictionary) -> void:
	if context.battle.round == 1:
		context.modifiers.fixedTotal = 0
		context.modifiers.preventAttackDamage = true
		context.addBattleLog.call("冬眠的熊尚未苏醒，本轮攻防为零，不掷攻防骰。")


static func kamaitachi_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack" or context.battle.round < int(parameters.startRound):
		return
	var bonus := int(parameters.bonus)
	context.modifiers.flatBonus += bonus
	context.addBattleLog.call("镰鼬使出疾风刃，本次攻击总值 +%d。" % bonus)


static func mimic_before_roll(context: Dictionary, _parameters: Dictionary) -> void:
	if context.dieKind == "defense":
		context.modifiers.fullDamageOnFailedDefense = true
		context.modifiers.fullDamageOnTie = true
		context.modifiers.failedDefenseNote = "贪婪触发，防御不抵扣伤害"


static func mire_hexer_after_roll(context: Dictionary, parameters: Dictionary) -> void:
	if not _rolled_max_attack(context):
		return
	var bonus := int(parameters["body.body[1].expression.right"])
	context.modifiers.bonusDamage += bonus
	context.addBattleLog.call("腐沼巫兽的蚀骨咒爆发，本次伤害 +%d。" % bonus)


static func golem_before_damage(context: Dictionary, parameters: Dictionary) -> void:
	var threshold := int(parameters.threshold)
	if context.incoming <= 0 or context.incoming > threshold:
		return
	var halved := ceili(context.incoming / 2.0)
	context.capDamage.call(halved)
	context.addBattleLog.call("石像守卫的岩甲将 %d 点伤害减半，向上取整为 %d 点。" % [context.incoming, halved])


static func mist_spider_after_roll(context: Dictionary, parameters: Dictionary) -> void:
	if not _rolled_max_attack(context):
		return
	var bonus := int(parameters["body.body[2].expression.right"])
	context.modifiers.bonusDamage += bonus
	context.addBattleLog.call("雾毒蜘蛛命中要害，本次伤害 +%d。" % bonus)


static func obsidian_sentinel_before_damage(context: Dictionary, parameters: Dictionary) -> void:
	if int(context.incoming) <= int(parameters["body.body[0].test.right"]):
		return
	context.capDamage.call(int(parameters["body.body[1].expression.arguments[0]"]))
	context.addBattleLog.call("黑曜躯壳化解冲击，本次伤害被压到 5 点。")


static func raging_bear_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack":
		return
	var scrolls_used := int(context.opponentScrollsUsed)
	if scrolls_used <= int(parameters["body.body[1].test.right"]):
		return
	context.modifiers.flatBonus += scrolls_used
	context.addBattleLog.call("愤怒的熊被 %d 张卷轴激怒，本次攻击总值 +%d。" % [scrolls_used, scrolls_used])


static func razorback_alpha_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack" or context.ownHp != context.ownMaxHp:
		return
	context.modifiers.flatBonus += int(parameters["body.body[1].expression.right"])
	context.addBattleLog.call("刃脊头狼借势扑杀，本次攻击总值 +2。")


static func rolling_boulder_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind == "attack":
		var total := int(context.battle.round) * int(parameters.factor)
		context.modifiers.fixedTotal = total
		context.addBattleLog.call("势不可挡，第 %d 轮攻击总值为 %d，不掷攻击骰。" % [context.battle.round, total])


static func thunder_roc_after_roll(context: Dictionary, parameters: Dictionary) -> void:
	if not _rolled_max_attack(context):
		return
	var bonus := int(parameters["body.body[1].expression.right"])
	context.modifiers.bonusDamage += bonus
	context.addBattleLog.call("撼雷鹏引雷坠击，本次伤害 +%d。" % bonus)


static func uncanny_flesh_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack" or context.attacksPerformed not in [1, 2]:
		return
	var target := int(parameters.secondAttack if context.attacksPerformed == 1 else parameters.thirdAttack)
	context.modifiers.flatBonus += target - int(context.ownBaseAttack)
	context.addBattleLog.call("诡异肉块膨胀，第 %d 次攻击时，攻击总值 %+d。" % [context.attacksPerformed + 1, target - int(context.ownBaseAttack)])


static func uncanny_flesh_after_attack(context: Dictionary, parameters: Dictionary) -> void:
	if context.attacksPerformed != int(parameters["body.body[0].test.right"]):
		return
	context.loseHp.call(context.ownHp, "诡异肉块在第三次攻击后彻底崩解，生命归零。")


static func watcher_wyvern_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack" or context.ownHp * int(parameters["body.body[0].test.right.left.right"]) >= context.ownMaxHp:
		return
	context.modifiers.flatBonus += int(parameters["body.body[1].expression.right"])
	context.addBattleLog.call("负伤的看守者飞龙陷入狂怒，本次攻击总值 +2。")


static func wyvern_rider_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack":
		return
	if context.battle.get("enemyPhase", 1) == 1:
		if context.ownHp * int(parameters.divisor) < context.ownMaxHp:
			context.modifiers.flatBonus += int(parameters.bonus)
			context.addBattleLog.call("飞龙骑兵负伤狂怒，本次攻击总值 +%d。" % int(parameters.bonus))
	elif not context.battle.get("dragonStrikeUsed", false):
		context.battle.dragonStrikeUsed = true
		context.dealDamage.call(int(parameters.strikeDamage), "巨龙打击")


static func wyvern_rider_on_defeat(context: Dictionary, _parameters: Dictionary) -> void:
	if context.battle.get("enemyPhase", 1) == 1:
		context.revive.call("龙血觉醒")


static func zombie_samurai_before_roll(context: Dictionary, parameters: Dictionary) -> void:
	if context.dieKind != "attack" or not context.get("firstHit", true):
		return
	var extra := int(parameters.extraAttacks)
	context.modifiers.extraAttacks += extra
	context.addBattleLog.call("丧尸武士使出亡者连斩，本轮额外攻击 %d 次。" % extra)
