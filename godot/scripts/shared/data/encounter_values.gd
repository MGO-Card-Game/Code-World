extends RefCounted

## 只映射 enemies.gd、affixes.gd 中实际读取的参数。相同的旧键在不同回调中含义不同。
const MAX_ROLL := {"bonusDamage":"body.body[1].expression.right"}
const HALF_HP := {"divisor":"body.body[0].test.right.left.right", "bonus":"body.body[1].expression.right"}
const DAMAGE_CAP := {"threshold":"body.body[0].test.right", "cap":"body.body[1].expression.arguments[0]"}
const FIELDS := {
	"affixes.cornered.effects.beforeRoll": {
		"divisor":"body.body[1].test.left.right", "bonus":"body.body[2].expression.right"},
	"affixes.venomous.effects.afterRoll": MAX_ROLL,
	"enemies.banditChief.effects.afterRoll": MAX_ROLL,
	"enemies.banditChief.effects.beforeRoll": {
		"previousAttacks":"body.body[0].test.right.right", "extraAttacks":"body.body[1].expression.right"},
	"enemies.banditLackey.effects.afterDamage": {"gold":"gold"},
	"enemies.bioSlug.effects.beforeDamage": DAMAGE_CAP,
	"enemies.dragon.effects.beforeRoll": {
		"rageHp":"body.body[0].test.right",
		"defenseLoss":"body.body[1].consequent.body[0].expression.right",
		"defenseBase":"body.body[1].consequent.body[1].expression.right",
		"attack":"body.body[2].expression.right", "attackSides":"body.body[3].expression.right",
		"strikeHp":"body.body[5].test.right", "strikeAttack":"body.body[6].expression.right",
		"strikeDamage":"body.body[8].expression.arguments[0]"},
	"enemies.frostFang.effects.afterAttack": {
		"damageThreshold":"body.body[0].test.right", "penalty":"body.body[1].expression.arguments[0]"},
	"enemies.frostFang.effects.beforeRoll": HALF_HP,
	"enemies.frostOgre.effects.afterAttack": {"penalty":"penalty"},
	"enemies.frostWraith.effects.beforeRoll": HALF_HP,
	"enemies.golem.effects.beforeDamage": {"threshold":"threshold"},
	"enemies.kamaitachi.effects.beforeRoll": {"startRound":"startRound", "bonus":"bonus"},
	"enemies.mireHexer.effects.afterRoll": MAX_ROLL,
	"enemies.mistSpider.effects.afterRoll": {"bonusDamage":"body.body[2].expression.right"},
	"enemies.obsidianSentinel.effects.beforeDamage": DAMAGE_CAP,
	"enemies.razorbackAlpha.effects.beforeRoll": {"bonus":"body.body[1].expression.right"},
	"enemies.rollingBoulder.effects.beforeRoll": {"factor":"factor"},
	"enemies.thunderRoc.effects.afterRoll": MAX_ROLL,
	"enemies.uncannyFlesh.effects.afterAttack": {"collapseAt":"body.body[0].test.right"},
	"enemies.uncannyFlesh.effects.beforeRoll": {"secondAttack":"secondAttack", "thirdAttack":"thirdAttack"},
	"enemies.watcherWyvern.effects.beforeRoll": HALF_HP,
	"enemies.wyvernRider.effects.beforeRoll": {"divisor":"divisor", "bonus":"bonus", "strikeDamage":"strikeDamage"},
	"enemies.zombieSamurai.effects.beforeRoll": {"extraAttacks":"extraAttacks"},
}


static func enemy(rules: Dictionary, id: String, timing: String) -> Dictionary:
	var rule: Dictionary = rules.enemies[id]
	var handler: String = rule.effects[timing].handler
	return resolve(handler, rule, rules)


static func resolve(handler: String, rule: Dictionary, rules: Dictionary) -> Dictionary:
	var parameters: Dictionary = rules.handlers.get(handler, {}).get("parameters", {})
	var fields: Dictionary = FIELDS.get(handler, {})
	var values := {}
	for key: String in fields:
		var value: Variant = parameters.get(fields[key])
		if not integer(value):
			return {}
		values[key] = int(value)
	# 只有门槛与截断值相等，才能把两者概括为一次伤害上限。
	if values.has("cap") and values.threshold != values.cap:
		return {}
	if values.get("previousAttacks", 0) != 0 or values.get("damageThreshold", 0) != 0:
		return {}
	if values.has("divisor"):
		if values.divisor <= 0:
			return {}
		values.hpPercent = 100.0 / values.divisor
	if handler == "enemies.wyvernRider.effects.onDefeat":
		var hp: Variant = rule.get("revival", {}).get("maxHp")
		if not integer(hp):
			return {}
		values.reviveHp = int(hp)
	if handler == "enemies.uncannyFlesh.effects.beforeRoll":
		# 膨胀把目标值与怪物原始攻击之差加到总值，词条加成另算。
		if not integer(rule.get("attack")):
			return {}
		for step: String in ["second", "third"]:
			var bonus := int(values[step + "Attack"]) - int(rule.attack)
			values[step + "Bonus"] = ("−" if bonus < 0 else "+") + str(absi(bonus))
	if handler == "enemies.dragon.effects.beforeRoll":
		# 暴怒覆盖基础面数，仍叠加龙鳞。保持与 standard_dice_spec 相同的顺序。
		var modifiers: Array = rule.get("modifiers", [])
		if modifiers.size() != 1 or modifiers[0].get("type") != "dieSides" or modifiers[0].get("die") != "defense":
			return {}
		if not integer(modifiers[0].get("value")) or not integer(rules.limits.get("baseDie")):
			return {}
		values.baseSides = int(rules.limits.baseDie)
		values.initialSides = maxi(2, values.baseSides + int(modifiers[0].value))
		values.defenseSides = maxi(2, values.defenseBase + int(modifiers[0].value))
	return values


static func integer(value: Variant) -> bool:
	return value is int or (value is float and is_finite(value) and floor(value) == value)
