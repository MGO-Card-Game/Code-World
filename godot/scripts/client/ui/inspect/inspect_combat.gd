extends RefCounted

const Rules = preload("res://scripts/shared/data/rules_data.gd")
const Round = preload("res://scripts/shared/rules/battle_round.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const TravelerStats = preload("res://scripts/client/ui/board/traveler_stats.gd")


static func dice(spec: Vector2i) -> String:
	return ("D%d" % spec.y) if spec.x == 1 else "%dD%d" % [spec.x, spec.y]


## 详细档案在地图攻防明细下补充常驻骰数和骰面。
static func traveler(player: Dictionary, role: String, value: int, pending: Array, battle: Dictionary = {}) -> Dictionary:
	var rules := Rules.load_rules()
	var stats := TravelerStats.new(player, pending, battle)
	var locked := role == "attack" and not Round.attack_roll_effect(stats.visible, rules).is_empty()
	var result := stats.describe(role, value, not locked)
	var spec := Round.dice_spec(stats.visible, {}, rules, role, Round.new_roll_modifiers())
	if role == "defense" and stats.visible.equipment.any(func(item): return item.kind == "slimeSuit"):
		var handler: String = rules.equipment.slimeSuit.effects.beforeRoll.handler
		spec.y = mini(spec.y, int(rules.handlers[handler].parameters.defenseSidesCap))
	result.die = dice(spec)
	var label := "攻击" if role == "attack" else "防御"
	if locked:
		result.hint += "\n普攻固定 %s，异点取高，同点总和翻倍" % result.die
	else:
		result.hint += "\n常驻%s骰 %s，临时效果在投骰时结算" % [label, result.die]
	return result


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
	result.attacks = duel.enemyAttacksPerformed
	# 先算防御，避免巨龙的掷骰前伤害影响另一侧的预览。
	for role: String in ["defense", "attack"]:
		# 预警试算的是怪物进攻时的伤害，即使查看时还轮到玩家攻击。
		duel.attacker = "b" if role == "attack" else "a"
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
