extends RefCounted

const Scrolls = preload("res://scripts/shared/rules/content/scrolls.gd")
const SUNCHASER_ATTACK := 1
const SUNCHASER_DEFENSE := 2


static func traveler_before_movement_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	c.minimumRoll = maxi(c.minimumRoll, int(parameters.minimumRoll))


static func vanguard_before_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.battle.round == 1:
		var bonus := int(parameters.bonus)
		c.modifiers.flatBonus += bonus
		c.addBattleLog.call("先锋马靴抢得先手，本次攻击总值 +%d。" % bonus)


static func ice_claw_before_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "defense":
		c.modifiers.minimumRoll = maxi(c.modifiers.minimumRoll, int(parameters.minimumRoll))


static func ranger_before_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.ownScrollsUsed == 0:
		var bonus := int(parameters.bonus)
		c.modifiers.dieSidesBonus += bonus
		c.addBattleLog.call("游林靴踏叶无声，本次攻击骰上限 +%d。" % bonus)


static func veterans_march_before_roll(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> void:
	if c.battle.round >= int(parameters.firstRound) and c.battle.round <= int(parameters.lastRound):
		var bonus := int(parameters.bonus)
		c.modifiers.flatBonus += bonus
		var die_name := "攻击" if c.dieKind == "attack" else "防御"
		c.addBattleLog.call("士兵行军靴踩稳了阵脚，本次%s总值 +%d。" % [die_name, bonus])


static func gamekeepers_before_roll(c: Dictionary, _parameters: Dictionary, data: Dictionary) -> void:
	if c.dieKind == "defense" and Scrolls.targets_elite_or_boss(c.battle, data):
		c.modifiers.sidesOverride = int(c.modifiers.get("sidesOverride", 6)) + 1
		c.addBattleLog.call("你绑紧了护卫靴，本次防御骰上限 +1。")


static func runners_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "defense" and not c.item.has("battleMemo"):
		c.item.battleMemo = 1
		c.modifiers.sidesOverride = int(c.modifiers.get("sidesOverride", 6)) + 1
		c.addBattleLog.call("逃亡者短靴借势一闪，本次防御骰上限 +1。")


static func lynx_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and not c.item.has("battleMemo"):
		c.item.battleMemo = 1
		c.modifiers.minimumRoll = maxi(c.modifiers.minimumRoll, 2)
		c.addBattleLog.call("山猫软靴让起手步伐更稳，本场首次攻击时，每颗攻击骰保底 2。")


static func headwind_modifiers(c: Dictionary, parameters: Dictionary, _data: Dictionary) -> Array:
	if c.ownHp * 100 <= c.ownMaxHp * int(parameters.hpPercent):
		return [{"type": "statBonus", "stat": "attack", "value": int(parameters.attack)}]
	return []


static func houndstep_before_movement_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	c.minimumRoll = c.movementSides


static func stormstep_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	if c.dieKind == "attack" and c.battle.round == 1:
		c.modifiers.extraDice += 1
		c.addBattleLog.call("迅雷战靴踏雷而起，本次攻击骰数量 +1。")


static func sunchaser_battle_start(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	var attack: bool = c.random.call() < 0.5
	c.item.battleMemo = SUNCHASER_ATTACK if attack else SUNCHASER_DEFENSE
	c.addBattleLog.call("逐日靴追逐烈阳，本场攻击总值 +3。" if attack else "逐日靴踏住日影，本场防御总值 +3。")


static func sunchaser_before_roll(c: Dictionary, _parameters: Dictionary, _data: Dictionary) -> void:
	var chosen := SUNCHASER_ATTACK if c.dieKind == "attack" else SUNCHASER_DEFENSE
	if c.item.get("battleMemo") == chosen:
		c.modifiers.flatBonus += 3
