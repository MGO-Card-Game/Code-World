extends RefCounted

const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Round = preload("res://scripts/shared/rules/battle_round.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")


static func dice(spec: Vector2i) -> String:
	return ("D%d" % spec.y) if spec.x == 1 else "%dD%d" % [spec.x, spec.y]


## 背包展示常驻骰面。限首击、指定对手或出牌后生效的修正仍在物品说明里。
static func traveler(player: Dictionary, role: String, value: int, pending: Array) -> Dictionary:
	var rules := Rules.load_rules()
	var base: int = player.baseAttack if role == "attack" else player.baseDefense
	var label := "攻击" if role == "attack" else "防御"
	var parts := PackedStringArray(["基础%s %d" % [label, base]])
	var visible := player.duplicate()
	var total := base
	for group: String in ["equipment", "blessings"]:
		visible[group] = []
		for item: Dictionary in player[group]:
			if not Visual.is_revealed(item.instanceId, pending) or not rules[group].has(item.kind):
				continue
			visible[group].append(item)
			var source := player.merged({"equipment": [], "blessings": [], "timedStatPenalties": []}, true)
			source[group].append(item)
			var changes := PackedStringArray()
			for type: String in ["statBonus", "dieSides", "diceCount"]:
				var delta := Selectors.bonus(source, type, role, rules)
				if delta:
					if type == "statBonus":
						total += delta
					var name: String = {"statBonus":label, "dieSides":"骰面", "diceCount":"骰数"}[type]
					changes.append("%s %+d" % [name, delta])
			if not changes.is_empty():
				parts.append("%s  %s" % [rules[group][item.kind].name, " · ".join(changes)])
	var spec := Round.dice_spec(visible, {}, rules, role, Round.new_roll_modifiers())
	if role == "defense" and visible.equipment.any(func(item): return item.kind == "slimeSuit"):
		var handler: String = rules.equipment.slimeSuit.effects.beforeRoll.handler
		spec.y = mini(spec.y, int(rules.handlers[handler].parameters.defenseSidesCap))
	if total != value:
		parts.append("其他修正 %+d" % (value - total))
	parts.append("常驻%s骰 %s，临时效果在投骰时结算" % [label, dice(spec)])
	return {"die": dice(spec), "hint": "\n".join(parts)}


## 只对当前已展示的血量做试算。复制交战者和战斗记录，避免减伤、保命装备写回持有者。
static func enemy(info: Dictionary, battle: Dictionary, player: Dictionary, pending: Array) -> Dictionary:
	var result := info.duplicate()
	var rules := Rules.load_rules()
	var id: String = battle.get("enemyId", "")
	if id.is_empty() or not rules.enemies.has(id) or player.is_empty():
		return result
	var duel := battle.duplicate(true)
	duel.merge({"hpA": player.hp, "hpB": info.maxHp, "enemyAttacksPerformed": 0,
		"round": 1, "scrollsUsedA": 0, "scrollsUsedB": 0, "log": []})
	duel.hpA = Visual.visual_battle_hp(duel, "a", pending)
	duel.hpB = Visual.visual_battle_hp(duel, "b", pending)
	duel.round = Visual.visual_battle_round(duel, pending)
	# 房间快照已结算整次交锋，头目的首击和熊的卷轴计数需等对应演出播到。
	for event: Dictionary in pending:
		if event.type == "attackRolled" and event.get("side") == "b":
			duel.enemyAttacksPerformed = maxi(0, duel.enemyAttacksPerformed - 1)
		if event.type == "scrollConsumed" and event.get("playerId") == duel.aPlayerId:
			duel.scrollsUsedA = maxi(0, duel.scrollsUsedA - 1)
	var draft := {"phase": {"battle": duel}, "players": {duel.aPlayerId: player.duplicate(true)},
		"lastEvents": [], "nextEventId": 1}
	var preview := Round.new(draft, rules)
	preview.enemy_stats.maxHp = info.maxHp
	result.hp = duel.hpB
	result.round = duel.round
	result.attacks = duel.enemyAttacksPerformed
	# 先算防御，避免巨龙的掷骰前伤害影响另一侧的预览。
	for role: String in ["defense", "attack"]:
		var mods := Round.new_roll_modifiers()
		var context := {"dieKind": role, "modifiers": mods, "dealDamage": preview._ability_damage}
		preview._enemy_hooks("beforeRoll", context)
		var spec := Round.dice_spec({}, duel, rules, role, mods)
		result[role] = int(info[role]) + int(mods.flatBonus)
		result[role + "Sides"] = spec.y
		result[role + "Dice"] = spec.x
	for event: Dictionary in draft.lastEvents:
		if event.type == "battleDamage" and event.has("abilitySource"):
			result.strike = event.amount
			result.target_defense = Selectors.combat_stat(player, "defense", rules)
	return result
