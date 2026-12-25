extends RefCounted

const Values = preload("res://scripts/shared/data/description_values.gd")

## 只读已展开的卡面、规则效果和已公开的上下文。这里不访问对局、事件队列或节点。
static func compose(info: Dictionary, effects: Array, context: Dictionary, catalog: Dictionary) -> String:
	if context.has("trapEffect"):
		return context.trapEffect.trim_suffix("。").replace("。\n", "\n").replace("。", "\n")
	if context.has("trapIndex"):
		return "放在第 %d 格 · %s" % [context.trapIndex, context.landing]
	if context.has("landing"):
		var verb := "传送至" if "skipsPath" in info.get("keywords", []) else "前往"
		return verb + str(context.landing)
	# 三张同时亮牌时每张只有 126 像素，跨阶段代价按当前场景显示。
	if info.get("forfeitsMovement", false) and not effects.is_empty() and effects[0].has("amount"):
		var cost := "跳过下次移动骰" if context.get("battle", false) else "跳过本回合的移动骰"
		return "恢复 %d 点生命，%s" % [effects[0].amount, cost]
	if effects.size() == 2 and effects[0].type == "heal" and effects[1].type == "dieSidesBonus":
		var role := "攻击" if info.category == "attack" else "防御"
		return "%s时恢复 %d 点生命\n本轮%s骰上限 +%d" % [
			"攻击" if info.category == "attack" else "防守", effects[0].amount, role, effects[1].value]
	if effects.size() == 2 and effects[0].type == "dieSidesBonus" and effects[1].type == "postRoundSelfHpLoss":
		return "本次骰子上限 +%d\n轮末若战斗继续\n失去 %d 点生命" % [effects[0].value, effects[1].amount]
	if effects.size() == 2 and effects[0].type == "extraDice" and effects[1].type == "bonusDamageOnMaxRoll":
		return "攻击骰 +%d 颗\n任一攻击骰达到上限\n本次伤害 +%d（一次）" % [effects[0].count, effects[1].amount]
	if effects.size() == 2 and effects[0].type == "maxRoll" and effects[1].type == "flatBonus":
		return "攻击总值或\n防御总值 +%d\n%s取上限值" % [effects[1].value, Values.first_dice(effects[0].count)]
	if effects.size() == 1:
		var label := _single(effects[0], info, context, catalog)
		if not label.is_empty():
			return label
	return _fallback(info.get("description", ""))


static func _single(rule: Dictionary, info: Dictionary, context: Dictionary, catalog: Dictionary) -> String:
	match rule.type:
		"custom":
			match rule.resolve.handler:
				"scrolls.emptySlotBonus":
					if context.has("slotBonus"):
						return "%d 个空装备槽\n%s总值 +%d" % [context.emptySlots, "攻击" if info.category == "attack" else "防御", context.slotBonus]
				"scrolls.sunderArmor.effects.0.resolve": return "防御总值减半\n向下取整，不叠加"
				"scrolls.sacrificialSlash.effects.0.resolve": return "无视防御总值\n首击后自身受等量伤害\n同时倒下时落败"
				"scrolls.prophecy.effects.0.resolve": return "整组掷两遍\n选骰点总值较高的一组"
		"heal": return "恢复 %d 点生命" % rule.amount
		"rollTwice": return "每颗骰取高"
		"extraDice": return "多掷 %d 颗骰" % rule.count
		"minimumRoll": return "每颗骰保底 %d" % rule.value
		"fixedRoll": return "%s固定掷出 %d 点\n不超过骰子上限" % [Values.first_dice(rule.count), rule.value]
		"maxRoll": return "%s取上限值" % Values.first_dice(rule.count)
		"damageReduction": return "每段攻击减伤 %d" % rule.amount
		"directDamage": return "造成 %d 点伤害" % rule.amount
		"preRollDamage": return "造成 %d 点伤害，先扣除防御" % rule.amount
		"trueDamage": return "造成 %d 点【%s】" % [rule.amount, catalog.keywords.trueDamage.label]
		"weaponThrow":
			var hit: Dictionary = context.get("weapon", {})
			if hit.is_empty():
				return "需装备武器"
			return "%s · %s\n%d 点伤害，保留武器\n战斗继续才攻击" % [catalog.equipment[hit.kind].name, hit.rarity, hit.amount]
		"mutualHpLoss": return "双方各失去 %d 点生命" % rule.amount
		"dieSides": return "基础面数改为 %d" % rule.sides
		"targetPlayer":
			match rule.apply.type:
				"pushBack": return "自己或对手后退 %d 格，触发落点" % rule.apply.distance
				"forceDiscardScroll": return "对手自行选择并弃掉一张卷轴"
				"stealRandomScroll": return "随机拿走对手一张卷轴并公开展示"
				"swapPositions": return "与同区对手换位，仅自己结算落点"
				"startPvpBattle": return _fallback(info.description)
				"stealGold": return "最多拿走对手 %d 金币" % rule.apply.amount
	return ""


static func _fallback(description: String) -> String:
	# 目录通常已有句末标点。若两个独立效果仅以换行分隔，保留该分隔。
	var text := ""
	for line: String in description.replace("\r\n", "\n").split("\n", false):
		if not text.is_empty() and text[-1] not in "。！？；，、：":
			text += "\n"
		text += line
	return text.trim_suffix("。")
