extends RefCounted

const Scrolls = preload("res://scripts/shared/rules/content/scrolls.gd")


static func _oni_unlocked(player: Dictionary) -> bool:
	var victories := 0
	for progress: Dictionary in player.stageProgress.values():
		victories += int(progress.eliteVictories)
	return victories >= 2


static func black_iron_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack":
		c.modifiers.rollAttempts = maxi(c.modifiers.rollAttempts, 2)
		c.modifiers.rollSelection = "lowest"
		c.addBattleLog.call("黑铁巨剑沉重难驭，本次攻击投 2 次并取较低值。")


static func black_iron_after_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack":
		var bonus := int(parameters.bonusDamage)
		c.modifiers.bonusDamage += bonus
		c.addBattleLog.call("黑铁巨剑以重量碾过防线，额外造成 %d 点伤害。" % bonus)


static func oni_modifiers(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> Array:
	return [{"type": "dieSides", "die": "attack", "value": 3}] if _oni_unlocked(c.player) else []


static func oni_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and _oni_unlocked(c.player):
		c.modifiers.minimumDamage = maxi(c.modifiers.minimumDamage, 3)
		c.addBattleLog.call("鬼切已经解锁，本次攻击至少造成 3 点固定伤害。")


static func shadowless_after_opposed_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.attackRoll.sum > c.defenseRoll.sum:
		var bonus := int(parameters.bonusDamage)
		c.modifiers.bonusDamage += bonus
		c.addBattleLog.call("无影剑越过防守的空隙，本次攻击附加 %d 点伤害。" % bonus)


static func old_knight_after_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.roll.sides in c.roll.dice:
		c.modifiers.bonusDamage += 1
		c.addBattleLog.call("旧骑士长剑掷出 %d，额外造成 1 点伤害。" % c.roll.sides)


static func whetstone_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack":
		c.modifiers.minimumRoll = maxi(c.modifiers.minimumRoll, 2)


static func sigil_carver_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	var bonus := mini(2, c.ownScrollsUsed)
	if c.dieKind == "attack" and bonus > 0:
		c.modifiers.flatBonus += bonus
		c.addBattleLog.call("符匠刻刀吸下本场卷轴的余墨，本次攻击 +%d。" % bonus)


static func monster_hunter_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.opponentHp * 2 < c.opponentMaxHp:
		c.modifiers.flatBonus += 1
		c.addBattleLog.call("猎魔短刃嗅到血味，本次攻击 +1。")


static func twin_rapier_after_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind != "attack":
		return
	var previous: Variant = c.item.get("battleMemo")
	var face: int = c.roll.dice[0]
	c.item.battleMemo = face
	if previous != null and previous != face:
		c.modifiers.flatBonus += 1
		c.addBattleLog.call("双生刺剑换手（%d → %d），本次攻击 +1。" % [previous, face])


static func cold_iron_after_roll(c: Dictionary, _parameters: Dictionary, data: Dictionary) -> void:
	if c.dieKind == "attack" and Scrolls.targets_elite_or_boss(c.battle, data):
		c.modifiers.bonusDamage += 3
		c.addBattleLog.call("寒铁长枪贯穿强敌，额外造成 3 点伤害。")


static func momentum_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.item.erase("battleMemo"):
		c.modifiers.flatBonus += 2
		c.addBattleLog.call("蓄势战锤释放积蓄的惯性，本次攻击 +2。")


static func momentum_after_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.roll.dice[0] <= 2:
		c.item.battleMemo = 1
		c.addBattleLog.call("蓄势战锤借低点蓄力（%d），下一次攻击 +2。" % c.roll.dice[0])


static func dawn_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and not c.item.has("battleMemo"):
		c.item.battleMemo = 1
		c.modifiers.minimumRoll = maxi(c.modifiers.minimumRoll, 4)
		c.addBattleLog.call("晨曦长戟迎光刺出，本场第一次攻击的骰子最低为 4。")


static func starbreaker_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.item.erase("battleMemo"):
		c.modifiers.extraDice += 1
		c.addBattleLog.call("断星剑的余势未散，本次攻击额外投 1 个骰子。")


static func starbreaker_after_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.roll.sides in c.roll.dice:
		c.item.battleMemo = 1
		c.addBattleLog.call("断星剑掷出 %d，下一次攻击将额外投 1 个骰子。" % c.roll.sides)


static func echo_after_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind != "attack":
		return
	var echo := floori(c.roll.sum / 2.0)
	if echo > 0:
		c.item.battleMemo = echo
		c.addBattleLog.call("回响之剑留下余响，下一次防御 +%d。" % echo)


static func echo_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "defense" and c.item.has("battleMemo"):
		var echo: int = c.item.battleMemo
		c.item.erase("battleMemo")
		c.modifiers.flatBonus += echo
		c.addBattleLog.call("回响之剑的余响回荡，本次防御 +%d。" % echo)


static func throne_breaker_battle_start(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	c.grantBattleScroll.call("throneBreakerStrike")
