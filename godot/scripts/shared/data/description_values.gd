extends RefCounted

const Encounter = preload("res://scripts/shared/data/encounter_values.gd")
# 只开放规则中已命名且由回调读取的参数。装备的 body.*、位标记等旧字段不可用。
const HOOK_FIELDS := [
	"attack", "bonus", "bonusDamage", "bonusPerScroll", "damageCap", "defenseBonus", "defenseSidesCap",
	"firstRound", "foothill", "heal", "hpPercent", "ignoreDefensePercent", "lastRound", "maxBonus", "maxDamage", "minimumDice",
	"minimumRoll", "mountainside", "pairMultiplier", "penalty", "reduction", "roundCap", "sides", "summit", "threshold",
]
const EFFECT_FIELDS := [
	"amount", "attack", "count", "defense", "defenseBonus", "distance", "hpLoss", "maxAmount", "maxDistance",
	"minimumHp", "movementPenalty", "percent", "price", "sides", "step", "threshold", "turns", "value", "N", "R", "SR", "PR",
]


static func dice(count: int, sides: int) -> String:
	if count == 0:
		return "不掷骰"
	return ("D%d" % sides) if count == 1 else "%dD%d" % [count, sides]


static func number(value: float) -> String:
	return String.num(value).trim_suffix(".0").replace("-", "−")


static func signed(value: int) -> String:
	return ("−" if value < 0 else "+") + str(absi(value))


static func first_dice(count: int) -> String:
	if count < 1:
		return ""
	return "首颗骰" if count == 1 else "前 %d 颗骰" % count


static func modifier_key(mod: Dictionary) -> String:
	match mod.get("type"):
		"statBonus": return mod.get("stat", "")
		"dieSides": return mod.get("die", "") + "DieLimit"
		"diceCount": return mod.get("die", "") + "DiceCount"
		"maxHp": return "maxHp"
	return ""


static func _numbers(source: Dictionary, keys: Array) -> Dictionary:
	var result := {}
	for key: String in keys:
		if Encounter.integer(source.get(key)):
			result[key] = int(source[key])
	return result


static func _at(items: Variant, index: Variant) -> Dictionary:
	if items is Array and Encounter.integer(index) and index >= 0 and index < items.size() and items[int(index)] is Dictionary:
		return items[int(index)]
	return {}


static func _hook(handler: String, rule: Dictionary, rules: Dictionary) -> Dictionary:
	var params: Variant = rules.handlers.get(handler, {}).get("parameters")
	if not params is Dictionary:
		return {}
	if handler.begins_with("enemies.") or handler.begins_with("affixes."):
		return Encounter.resolve(handler, rule, rules)
	var result := _numbers(params, HOOK_FIELDS)
	if handler == "equipment.dragonFang.effects.onAttackRoundStart":
		result.grantName = rules.scrolls.get(params.get("scroll"), {}).get("name")
	return result


static func _effect(effect: Dictionary, rule: Dictionary, rules: Dictionary) -> Dictionary:
	if effect.has("resolve"):
		if not effect.resolve is Dictionary:
			return {}
		return _hook(effect.resolve.get("handler", ""), rule, rules)
	if effect.has("apply"):
		if not effect.apply is Dictionary:
			return {}
		effect = effect.apply
	var values := _numbers(effect, EFFECT_FIELDS)
	match effect.get("type"):
		"maxRoll", "fixedRoll":
			values.firstDice = first_dice(values.get("count", 0))
		"flatBonus":
			# 突破在同一句中同时显示固定加值和取上限值的骰数。
			var first := _at(rule.get("effects"), 0)
			if first.get("type") == "maxRoll" and Encounter.integer(first.get("count")):
				values.firstDice = first_dice(first.count)
		"adjustBaseStat":
			if effect.get("stat") in ["attack", "defense"]:
				values.statLabel = effect.stat
		"startPvpBattle":
			return _numbers(rules.limits, ["pvpRetreatSteps"])
		"grantGold", "heal":
			if effect.get("amount") is Dictionary:
				var amount := _numbers(effect.amount, ["dice", "sides", "multiplier"])
				if amount.get("dice", 0) <= 0 or amount.get("sides", 0) <= 0:
					return {}
				values.dice = dice(amount.dice, amount.sides)
				if amount.has("multiplier"):
					values.multiplier = amount.multiplier
		"fixedMovementDice":
			if values.get("count", 0) > 0 and values.get("sides", 0) > 0:
				values.dice = dice(values.count, values.sides)
		"goldGainMultiplier":
			var factor: Variant = effect.get("multiplier")
			if (factor is float or factor is int) and is_finite(factor):
				values.gainPercent = (factor - 1.0) * 100.0
		"grantScroll":
			var scroll: Dictionary = rules.scrolls.get(effect.get("kind"), {})
			var heal := _at(scroll.get("effects"), 0)
			if heal.get("type") == "heal" and Encounter.integer(heal.get("amount")):
				values.grantName = scroll.get("name")
				values.heal = int(heal.amount)
		"placeTrap":
			if effect.has("grantScroll"):
				# 瘟疫与虚弱只有显式的两个引用，不能用 merged 静默覆盖同名字段。
				if effect.has("grantName") or effect.has("heldAttackPenalty"):
					return {}
				var scroll: Dictionary = rules.scrolls.get(effect.grantScroll, {})
				values.grantName = scroll.get("name")
				values.merge(_numbers(scroll, ["heldAttackPenalty"]))
	return values


## 一个文本块只能选择一个数值来源。无选择器时仅允许条目本身的展示字段。
static func resolve(block: Dictionary, rule: Dictionary, rules: Dictionary) -> Dictionary:
	if block.has("hook"):
		var hooks: Variant = rule.get("effects")
		if not hooks is Dictionary or not hooks.get(block.hook) is Dictionary:
			return {}
		return _hook(hooks[block.hook].get("handler", ""), rule, rules)
	if block.has("effect"):
		return _effect(_at(rule.get("effects"), block.effect), rule, rules)
	if block.has("modifier"):
		var mod := _at(rule.get("modifiers"), block.modifier)
		var attributes := _numbers(mod, ["value"])
		var key := modifier_key(mod)
		if not key.is_empty() and not attributes.is_empty():
			attributes.statLabel = key
		return attributes
	var values := _numbers(rule, ["inscriptionCopies", "heldAttackPenalty"])
	if rule.has("evolvesTo"):
		var target: Dictionary = rules.equipment.get(rule.evolvesTo, {})
		var order: Array = rules.rarity.order
		var step := order.find(target.get("rarity")) - order.find(rule.rarity)
		if step > 0 and step <= 3 and rule.rarity in order:
			values.evolutionStep = ["一", "二", "三"][step - 1]
			values.evolutionName = target.get("name")
	return values


static func render(block: Dictionary, rule: Dictionary, rules: Dictionary, terms: Dictionary = {}) -> String:
	if not block.get("text") is String:
		return ""
	var text: String = block.text
	var sources := int(block.has("hook")) + int(block.has("effect")) + int(block.has("modifier"))
	if sources > 1:
		return ""
	var values := resolve(block, rule, rules)
	if sources > 0 and values.is_empty():
		# 不带数值的时机说明也要检查回调或效果存在。
		var valid_effect := block.has("effect") and not _at(rule.get("effects"), block.effect).is_empty()
		var valid_hook: bool = block.has("hook") and rule.get("effects") is Dictionary \
			and rule.effects.get(block.hook) is Dictionary and rules.handlers.has(rule.effects[block.hook].get("handler"))
		if not valid_effect and not valid_hook:
			return ""
	if values.has("statLabel"):
		values.statLabel = terms.get(values.statLabel, {}).get("label")
	for key: String in values:
		var token := "{%s}" % key
		if token not in text:
			continue
		var value: Variant = values[key]
		if value is int or value is float:
			text = text.replace(token, number(value))
		elif value is String and not value.is_empty() and "{" not in value and "}" not in value:
			text = text.replace(token, value)
		else:
			return ""
	if "{" in text or "}" in text:
		return ""
	return text
