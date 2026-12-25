extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Scrolls = preload("res://scripts/shared/rules/content/scrolls.gd")


## 只掷两次，保留原始骰面供首颗骰、双骰效果和战斗回放使用。
static func lucky_spear_roll(context: Dictionary, parameters: Dictionary, _data: Dictionary) -> Dictionary:
	var sides := int(parameters.sides)
	var first := State.roll_die(context.state, sides)
	var second := State.roll_die(context.state, sides)
	var multiplier := int(parameters.pairMultiplier)
	var value := (first + second) * multiplier if first == second else maxi(first, second)
	return {"sides": sides, "dice": [first, second], "sum": value, "pairMultiplier": multiplier}


static func black_iron_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack":
		c.modifiers.rollAttempts = maxi(c.modifiers.rollAttempts, 2)
		c.modifiers.rollSelection = "lowest"
		c.addBattleLog.call("黑铁巨剑沉重难驭，每颗攻击骰掷 2 次取低。")


static func black_iron_after_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack":
		var bonus := int(parameters.bonusDamage)
		c.modifiers.bonusDamage += bonus
		c.addBattleLog.call("黑铁巨剑以重量碾过防线，本次伤害 +%d。" % bonus)


static func dragon_fang_attack_start(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.ownHp * 2 < c.ownMaxHp:
		c.grantBattleScroll.call(parameters.scroll)


static func awakened_oni_before_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack":
		c.modifiers.ignoreDefensePercent = maxi(c.modifiers.ignoreDefensePercent, int(parameters.ignoreDefensePercent))


static func shadowless_after_opposed_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.attackTotal > c.defenseTotal:
		var bonus := int(parameters.bonusDamage)
		c.modifiers.bonusDamage += bonus
		c.addBattleLog.call("无影剑触发，攻击总值 %d 高于防御总值 %d，本次伤害 +%d。" %
			[c.attackTotal, c.defenseTotal, bonus])


static func old_knight_after_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.roll.sides in c.roll.dice:
		c.modifiers.bonusDamage += 1
		c.addBattleLog.call("旧骑士长剑掷出 %d，本次伤害 +1。" % c.roll.sides)


static func scout_shortbow_before_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and not c.item.has("battleMemo"):
		c.item.battleMemo = 1
		var bonus := int(parameters.bonus)
		c.modifiers.flatBonus += bonus
		c.addBattleLog.call("斥候短弓射出第一箭，本次攻击总值 +%d。" % bonus)


static func shieldbreaker_after_opposed_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.attackTotal < c.defenseTotal:
		var bonus := int(parameters.bonusDamage)
		c.modifiers.bonusDamage += bonus
		c.addBattleLog.call("破盾钉锤触发，攻击总值 %d 低于防御总值 %d，本次伤害 +%d。" %
			[c.attackTotal, c.defenseTotal, bonus])


static func whetstone_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack":
		c.modifiers.minimumRoll = maxi(c.modifiers.minimumRoll, 2)


static func formation_breaker_before_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	var bonus := mini(int(parameters.maxBonus), c.ownScrollsUsed * int(parameters.bonusPerScroll))
	if c.dieKind == "attack" and bonus > 0:
		c.modifiers.flatBonus += bonus
		c.addBattleLog.call("破阵长柄斧借卷轴之力，本次攻击总值 +%d。" % bonus)


static func monster_hunter_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.opponentHp * 2 < c.opponentMaxHp:
		c.modifiers.flatBonus += 1
		c.addBattleLog.call("猎魔短刃嗅到血味，本次攻击总值 +1。")


static func twin_rapier_after_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind != "attack":
		return
	var previous: Variant = c.item.get("battleMemo")
	var face: int = c.roll.dice[0]
	c.item.battleMemo = face
	if previous != null and previous != face:
		c.modifiers.flatBonus += 1
		c.addBattleLog.call("双生刺剑换手（%d → %d），本次攻击总值 +1。" % [previous, face])


static func cold_iron_after_roll(c: Dictionary, _parameters: Dictionary, data: Dictionary) -> void:
	if c.dieKind == "attack" and Scrolls.targets_elite_or_boss(c.battle, data):
		c.modifiers.bonusDamage += 3
		c.addBattleLog.call("寒铁长枪贯穿强敌，本次伤害 +3。")


static func momentum_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.item.erase("battleMemo"):
		c.modifiers.flatBonus += 2
		c.addBattleLog.call("蓄势战锤释放积蓄的惯性，本次攻击总值 +2。")


static func momentum_after_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.roll.dice[0] <= 2:
		c.item.battleMemo = 1
		c.addBattleLog.call("蓄势战锤借低点蓄力（%d），下次攻击总值 +2。" % c.roll.dice[0])


static func dawn_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and not c.item.has("battleMemo"):
		c.item.battleMemo = 1
		c.modifiers.minimumRoll = maxi(c.modifiers.minimumRoll, 4)
		c.addBattleLog.call("晨曦长戟迎光刺出，本场首次攻击时，每颗攻击骰保底 4。")


static func starbreaker_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.item.erase("battleMemo"):
		c.modifiers.extraDice += 1
		c.addBattleLog.call("断星剑的余势未散，本次攻击骰数量 +1。")


static func starbreaker_after_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.roll.sides in c.roll.dice:
		c.item.battleMemo = 1
		c.addBattleLog.call("断星剑掷出 %d，下次攻击骰数量 +1。" % c.roll.sides)


static func echo_after_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind != "attack":
		return
	var echo := floori(c.roll.sum / 2.0)
	if echo > 0:
		c.item.battleMemo = echo
		c.addBattleLog.call("回响之剑留下余响，下一次防御总值 +%d。" % echo)


static func echo_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "defense" and c.item.has("battleMemo"):
		var echo: int = c.item.battleMemo
		c.item.erase("battleMemo")
		c.modifiers.flatBonus += echo
		c.addBattleLog.call("回响之剑的余响回荡，本次防御总值 +%d。" % echo)


static func throne_breaker_battle_start(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	c.grantBattleScroll.call("throneBreakerStrike")
