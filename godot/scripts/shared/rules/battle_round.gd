extends RefCounted

const Progress = preload("res://scripts/shared/data/equipment_progress.gd")
const State = preload("res://scripts/shared/rules/state.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const MAX_SAFE_INTEGER := 9007199254740991

var state: Dictionary
var battle: Dictionary
var data: Dictionary
var players: Dictionary
var enemy: Dictionary
var enemy_stats: Dictionary
var names: Dictionary
var effects: Array
var winner := ""
var _defense_damage_taken := 0


func _init(draft: Dictionary, rules: Dictionary) -> void:
	state = draft
	data = rules
	battle = state.phase.battle
	players = {"a": state.players[battle.aPlayerId]}
	names = {"a": players.a.name}
	if battle.has("bPlayerId"):
		players.b = state.players[battle.bPlayerId]
		names.b = players.b.name
	else:
		_bind_enemy()
		effects = [data.enemies[battle.enemyId].get("effects", {})]
		if battle.has("enemyAffix"):
			effects.append(data.affixes[battle.enemyAffix].get("effects", {}))


func _bind_enemy() -> void:
	enemy = data.enemies[battle.enemyId]
	if battle.get("enemyPhase", 1) == 2:
		enemy = enemy.revival
	enemy_stats = Selectors.enemy_stats(battle, data)
	names.b = enemy_stats.name


func _max_hp(side: String) -> int:
	return players[side].maxHp if players.has(side) else enemy_stats.maxHp


func _stat(side: String, kind: String) -> int:
	if not players.has(side):
		return enemy_stats[kind]
	# 相遇战的生命只记在本场战斗里，不能从地图角色读取。
	var current := Selectors.combat_stat(players[side], kind, data, battle["hp" + side.to_upper()])
	if side == "a" and battle.has("petrifiedStats") and battle.round == 1:
		return maxi(0, current - int(battle.petrifiedStats[kind]))
	return current


func _sync_pve_hp() -> void:
	if battle.kind != "pvp":
		players.a.hp = battle.hpA


static func new_roll_modifiers() -> Dictionary:
	return {"flatBonus": 0, "dieSidesBonus": 0, "dieSidesCap": MAX_SAFE_INTEGER, "extraDice": 0,
		"rollAttempts": 1, "rollSelection": "highest", "extremeFaces": false, "minimumRoll": 1,
		"maxRollDice": 0, "fixedRollDice": 0, "fixedRollValue": 0, "bonusDamage": 0, "bonusDamageOnMaxRoll": 0,
		"attackDamagePenalty": 0, "minimumDamage": 0, "extraAttacks": 0, "preventAttackDamage": false,
		"damageReduction": 0, "damageCap": MAX_SAFE_INTEGER,
		"fullDamageOnFailedDefense": false, "ignoreDefensePercent": 0, "postRoundSelfHpLoss": 0,
		"rollGroupTwice": false, "halveDefenseTotal": false, "takeDefenseDamage": false}


## 特殊攻击骰只用于战斗，地图检定仍使用常规骰子。
static func attack_roll_effect(player: Dictionary, rules: Dictionary) -> Dictionary:
	for item: Dictionary in player.get("equipment", []):
		var effects: Dictionary = rules.equipment[item.kind].get("effects", {})
		if effects.has("attackRoll"):
			return effects.attackRoll
	return {}


## 档案与实际投骰共用骰数和面数。查询规格不消耗随机数。
static func dice_spec(player: Dictionary, encounter: Dictionary, rules: Dictionary, die_kind: String, modifiers: Dictionary) -> Vector2i:
	if die_kind == "attack":
		var effect := attack_roll_effect(player, rules)
		if not effect.is_empty():
			return Vector2i(2, int(rules.handlers[effect.handler].parameters.sides))
	return standard_dice_spec(player, encounter, rules, die_kind, modifiers)


static func standard_dice_spec(player: Dictionary, encounter: Dictionary, rules: Dictionary, die_kind: String, modifiers: Dictionary) -> Vector2i:
	var sides_bonus: int
	var count_bonus: int
	if not player.is_empty():
		sides_bonus = Selectors.bonus(player, "dieSides", die_kind, rules)
		count_bonus = Selectors.bonus(player, "diceCount", die_kind, rules)
	else:
		if modifiers.has("fixedTotal") or rules.enemies[encounter.enemyId].get(die_kind + "Dice", 1) == 0:
			return Vector2i.ZERO
		sides_bonus = Selectors.enemy_die_sides_bonus(encounter, die_kind, rules)
		count_bonus = Selectors.enemy_dice_count_bonus(encounter, die_kind, rules)
	var base: int = rules.limits.baseDie if modifiers.get("sidesOverride") == null else modifiers.sidesOverride
	var sides := maxi(1, mini(modifiers.dieSidesCap, maxi(2, base + sides_bonus + int(modifiers.dieSidesBonus))))
	var count := maxi(1, 1 + count_bonus + int(modifiers.extraDice))
	return Vector2i(count, sides)


func roll_for_side(side: String, die_kind: String, modifiers: Dictionary) -> Dictionary:
	var player: Dictionary = players.get(side, {})
	if die_kind == "attack":
		var effect := attack_roll_effect(player, data)
		if not effect.is_empty():
			var result := Handlers.dispatch_effect(effect, {"state":state}, data)
			if not result.ok:
				Handlers.reject(state, result)
				return {}
			return result.value
	# 固定攻击骰（幸运之枪）已在上方结算，按原规则免疫重掷。
	var spec := standard_dice_spec(player, battle, data, die_kind, modifiers)
	if die_kind == "defense" and side == "a" and battle.has("nextDefenseDieSidesPenaltyA"):
		# 按装备封顶后的实际骰面扣减。同一次防御的所有骰子与重掷共用规格。
		spec.y = maxi(2, spec.y - int(battle.nextDefenseDieSidesPenaltyA))
		battle.erase("nextDefenseDieSidesPenaltyA")
		_log("冻伤生效，%s本次使用 D%d 防御骰。" % [names[side], spec.y])
	var first := roll_dice(state, spec, modifiers)
	if not modifiers.get("rollGroupTwice", false):
		return first
	# 两组共用最终规格。平点保留第一组，选定后才执行一次掷骰后钩子。
	var second := roll_dice(state, spec, modifiers)
	var selected := 1 if second.sum > first.sum else 0
	var chosen: Dictionary = [first, second][selected].duplicate()
	chosen.prophecy = {"attempts": [first, second], "selected": selected}
	return chosen


## 战斗与地图检定共用逐颗投骰规则。调用方各自选择可生效的修正。
static func roll_dice(cursor: Dictionary, spec: Vector2i, modifiers: Dictionary) -> Dictionary:
	var count := spec.x
	var sides := spec.y
	var dice := []
	var sum := 0
	# 保持逐颗连续取随机数的顺序，按投掷轮次记录修正前的骰面。
	var attempts := [[], []] if modifiers.rollAttempts == 2 else []
	var picks := []
	var lowest: bool = modifiers.rollSelection == "lowest"
	for index in count:
		var selected := sides if lowest else 1
		for attempt in maxi(1, modifiers.rollAttempts):
			var face: int
			if modifiers.extremeFaces:
				face = 1 if State.roll_die(cursor, 2) == 1 else sides
			else:
				face = State.roll_die(cursor, sides)
			if not attempts.is_empty():
				attempts[attempt].append(face)
			selected = mini(selected, face) if lowest else maxi(selected, face)
		if not attempts.is_empty():
			picks.append(0 if selected == attempts[0][index] else 1)
		var value := mini(sides, maxi(modifiers.minimumRoll, selected))
		if index < modifiers.maxRollDice:
			value = sides
		elif index < modifiers.maxRollDice + modifiers.fixedRollDice:
			value = mini(sides, modifiers.fixedRollValue)
		dice.append(value)
		sum += value
	var roll := {"sides": sides, "dice": dice, "sum": sum}
	if not attempts.is_empty():
		roll.perDie = {"attempts": attempts, "selected": picks, "mode": modifiers.rollSelection}
	return roll


func _log(line: String) -> void:
	battle.log.push_front(line)
	battle.log.resize(mini(battle.log.size(), data.limits.battleLog))


func _equipment_hooks(side: String, timing: String, extra: Dictionary = {}) -> bool:
	if not players.has(side):
		return true
	var player: Dictionary = players[side]
	var opponent := "b" if side == "a" else "a"
	var other: Dictionary = players.get(opponent, {})
	for item: Dictionary in player.equipment.duplicate():
		var hooks: Dictionary = data.equipment[item.kind].get("effects", {})
		if not hooks.has(timing):
			continue
		var heal_player := func(amount: int, title: String) -> void: _heal(side, amount, title)
		var context := {"state": state, "battle": battle, "side": side, "opponentSide": opponent,
			"player": player, "item": item, "ownHp": battle["hp" + side.to_upper()], "ownMaxHp": player.maxHp,
			"opponentHp": battle["hp" + opponent.to_upper()], "opponentMaxHp": _max_hp(opponent),
			"ownBaseAttack": player.baseAttack, "ownBaseDefense": player.baseDefense,
			"opponentBaseAttack": enemy.attack if other.is_empty() else other.baseAttack,
			"opponentBaseDefense": enemy.defense if other.is_empty() else other.baseDefense,
			"ownScrollsUsed": battle["scrollsUsed" + side.to_upper()], "opponentScrollsUsed": battle["scrollsUsed" + opponent.to_upper()],
			"addBattleLog": _log, "heal": heal_player, "random": State.next_random.bind(state)}
		context.merge(extra)
		var result := Handlers.dispatch_effect(hooks[timing], context, data)
		if not result.ok:
			return Handlers.reject(state, result)
	return true


func start_battle() -> bool:
	if not _enemy_hooks("onBattleStart", {"playerStat": _entry_stat}):
		return false
	for side: String in players:
		if not _equipment_hooks(side, "onBattleStart", {"grantBattleScroll": _grant_battle_scroll.bind(players[side])}):
			return false
		for item: Dictionary in players[side].equipment:
			if item.has("inscription"):
				for i in Progress.inscription_copies(item, data):
					_grant_battle_scroll(item.inscription, players[side])
	return _start_attack_round()


func _entry_stat(kind: String) -> int:
	return _stat("a", kind)


## 先攻与换手共用同一个发牌时机。多段攻击和跳过的回合都不会重复发牌。
func _start_attack_round() -> bool:
	var side: String = battle.attacker
	if not players.has(side):
		return true
	var grant := _grant_battle_scroll.bind(players[side])
	Blessings.grant_attack_scrolls(state, players[side], data, grant)
	return _equipment_hooks(side, "onAttackRoundStart", {"grantBattleScroll": grant})


func _grant_battle_scroll(kind: String, player: Dictionary) -> void:
	var card := {"instanceId": State.make_instance_id(state, "battle-scroll"), "kind": kind, "temporary": true}
	player.scrolls.append(card)
	State.emit(state, {"type": "scrollGranted", "playerId": player.id, "instanceId": card.instanceId, "kind": kind})


func _equipment_scroll_use(side: String, kinds: Array) -> bool:
	var cost := func(amount: int, line: String) -> void:
		if _lose_hp(side, amount, line):
			winner = "b" if side == "a" else "a"
	for kind: String in kinds:
		if not _equipment_hooks(side, "onScrollUsed", {"scroll": kind, "loseHp": cost}):
			return false
	return true


func _enemy_hooks(timing: String, extra: Dictionary) -> bool:
	for source: Dictionary in effects:
		# 固定总值不再叠加词条总值修正。冬眠攻击连额外伤害也一起跳过。
		if timing == "beforeRoll" and extra.modifiers.has("fixedTotal"):
			break
		if timing == "afterRoll" and extra.modifiers.has("fixedTotal") and extra.modifiers.preventAttackDamage:
			break
		if not source.has(timing):
			continue
		var id: String = source[timing].handler
		var context := {"state": state, "battle": battle, "side": "b", "opponentSide": "a",
			"ownHp": battle.hpB, "ownMaxHp": enemy_stats.maxHp, "opponentHp": battle.hpA,
			"opponentMaxHp": players.a.maxHp, "ownBaseAttack": enemy.attack, "ownBaseDefense": enemy.defense,
			"opponentBaseAttack": players.a.baseAttack, "opponentBaseDefense": players.a.baseDefense,
			"attacksPerformed": battle.enemyAttacksPerformed, "ownScrollsUsed": battle.scrollsUsedB,
			"opponentScrollsUsed": battle.scrollsUsedA, "addBattleLog": _log}
		context.merge(extra)
		var parameters: Dictionary = data.handlers.get(id, {}).get("parameters", {})
		var result := Handlers.registry.dispatch(id, [context, parameters], data)
		if not result.ok:
			return Handlers.reject(state, result)
		if timing == "beforeRoll" and not winner.is_empty():
			break
	return true


static func _roll_total(attribute: int, roll: Dictionary, modifiers: Dictionary) -> int:
	return attribute + int(roll.sum) + int(modifiers.flatBonus)


func _emit_roll(kind: String, side: String, base: int, roll: Dictionary, modifiers: Dictionary, total: int) -> void:
	var event := {"type": kind + "Rolled", "side": side, "dice": roll.dice, "die": roll.sum,
		"sides": roll.sides, "base": base, "flatBonus": modifiers.flatBonus, "total": total}
	if roll.has("pairMultiplier"):
		event.pairMultiplier = roll.pairMultiplier
	if roll.has("prophecy"):
		event.prophecy = roll.prophecy
	elif roll.has("perDie"):
		event.perDie = roll.perDie
	if roll.has("beforeSunder"):
		event.beforeSunder = roll.beforeSunder
	State.emit(state, event)
	if roll.has("prophecy"):
		# 回座不会重新下发 lastEvents。只保存上一轮已揭晓的预言，供战报恢复。
		battle.get_or_add("prophecyRolls", []).append(event)


func _lose_hp(side: String, amount: int, line: String, details: Dictionary = {}) -> bool:
	var key := "hp" + side.to_upper()
	var before: int = battle[key]
	var loss := maxi(0, amount)
	battle[key] = maxi(0, before - loss)
	var event := {"type": "battleDamage", "targetSide": side, "amount": loss, "hpBefore": before,
		"hpAfter": battle[key], "hpMax": _max_hp(side)}
	event.merge(details)
	State.emit(state, event)
	_log(line)
	_sync_pve_hp()
	if side == "b" and battle.hpB == 0 and not players.has("b"):
		_enemy_hooks("onDefeat", {"revive": _revive_enemy})
	return battle[key] == 0


## 每段伤害在这里完成换形，后续独立伤害仍在原战斗中结算。
func _revive_enemy(ability: String) -> void:
	var previous := enemy_stats
	battle.enemyPhase = 2
	_bind_enemy()
	battle.hpB = enemy_stats.maxHp
	var note := "%s触发%s，化为%s，生命恢复至 %d 点。" % [previous.name, ability, names.b, battle.hpB]
	_log(note)
	State.emit(state, {"type":"battleHealed", "targetSide":"b", "amount":battle.hpB, "hpBefore":0,
		"hpAfter":battle.hpB, "hpMax":battle.hpB, "enemyPhase":2, "enemyBefore":previous, "enemyAfter":enemy_stats, "note":note})


func _steal_gold(limit: int) -> int:
	var stolen := mini(limit, players.a.gold)
	if not Economy.spend_gold(state, players.a, stolen, "banditTheft"):
		return 0
	battle.stolenGold = int(battle.get("stolenGold", 0)) + stolen
	return stolen


func _pre_roll_damage(target: String, raw: int) -> int:
	return maxi(0, raw - _stat(target, "defense"))


func _ability_damage(raw: int, ability: String) -> bool:
	var amount := _pre_roll_damage("a", raw)
	var line := func(dealt: int) -> String: return "%s发动%s，%s受到 %d 点伤害。" % [names.b, ability, names.a, dealt]
	if deal_battle_damage("b", "a", amount, line, {"abilitySource": battle.enemyId}):
		winner = "b"
	return winner == "b"


func deal_battle_damage(source: String, target: String, amount: int, line: Callable, details: Dictionary = {}) -> bool:
	var incoming := maxi(0, amount)
	# 单次减免与伤害上限分开收集，结算结果不依赖装备穿戴顺序。
	var remaining := {"damage": incoming, "cap": incoming, "finalBonus": 0}
	var cap := func(limit: int) -> void: remaining.cap = mini(remaining.cap, maxi(0, limit))
	var reduce := func(by: int) -> void: remaining.damage = maxi(0, int(remaining.damage) - maxi(0, by))
	var damage_context := {"sourceSide": source, "incoming": incoming, "capDamage": cap, "reduceDamage": reduce}
	if not players.has(target):
		# 先处理怪物特性，后续词条按此时的实际伤害决定是否消耗免伤。
		damage_context.pendingDamage = func() -> int: return mini(remaining.damage, remaining.cap)
		if not _enemy_hooks("beforeDamage", damage_context):
			return false
	else:
		damage_context.defenseDamageTaken = _defense_damage_taken
		damage_context.addFinalDamage = func(by: int) -> void: remaining.finalBonus += by
		if not _equipment_hooks(target, "beforeDamage", damage_context):
			return false
	# 即使格挡或累计上限把本次伤害降到零，也先加最终承伤，再判断是否致命。
	var resolved := mini(remaining.damage, remaining.cap) + int(remaining.finalBonus)
	var hp_before: int = battle.hpA
	var defeated := _finish_damage(target, resolved, line, details, true)
	if source == "b" and target == "a" and not players.has("b") and battle.hpA < hp_before:
		_enemy_hooks("afterDamage", {"damageDealt":hp_before - battle.hpA, "stealGold":_steal_gold})
	return defeated


## 真伤跳过受击处理，也不占石之戒指的当轮额度。两种伤害共享保命判定，失去生命则直接扣血。
func deal_true_damage(target: String, amount: int, line: Callable) -> bool:
	return _finish_damage(target, maxi(0, amount), line, {"trueDamage": true}, false)


func _finish_damage(target: String, amount: int, line: Callable, details: Dictionary, count_for_cap: bool) -> bool:
	var remaining := {"damage": amount, "minimumHpAfter": 0}
	var hp_key := "hp" + target.to_upper()
	var own_hp: int = battle[hp_key]
	if players.has(target) and remaining.damage >= own_hp:
		var keep_at_least := func(hp: int) -> void:
			var hp_floor := clampi(hp, 0, _max_hp(target))
			remaining.minimumHpAfter = maxi(remaining.minimumHpAfter, hp_floor)
			remaining.damage = mini(remaining.damage, maxi(0, own_hp - hp_floor))
		if not _equipment_hooks(target, "beforeLethalDamage", {"incoming": remaining.damage, "keepAtLeast": keep_at_least}):
			return false
	if count_for_cap and target != battle.attacker:
		_defense_damage_taken += int(remaining.damage)
	var defeated := _lose_hp(target, remaining.damage, line.call(remaining.damage), details)
	if remaining.minimumHpAfter > battle[hp_key]:
		_heal(target, int(remaining.minimumHpAfter) - int(battle[hp_key]), "不灭王铠")
	return defeated and battle[hp_key] == 0


func _scroll_damage(source: String, target: String, amount: int, title: String) -> bool:
	var line := func(dealt: int) -> String: return "%s使用%s，%s受到 %d 点伤害。" % [names[source], title, names[target], dealt]
	return deal_battle_damage(source, target, amount, line)


func _heal(side: String, amount: int, title: String) -> void:
	var key := "hp" + side.to_upper()
	var before: int = battle[key]
	var maximum := _max_hp(side)
	var after := mini(maximum, before + maxi(0, amount))
	battle[key] = after
	if after > before:
		State.emit(state, {"type": "battleHealed", "targetSide": side, "amount": after - before,
			"hpBefore": before, "hpAfter": after, "hpMax": maximum})
	_log("%s使用%s，恢复 %d 点生命。" % [names[side], title, after - before])
	_sync_pve_hp()


func _consume_scrolls(side: String) -> Array:
	var suffix := side.to_upper()
	var choice: Dictionary = battle["choice" + suffix]
	if not players.has(side) or choice.status != "chosen":
		return []
	var kinds := Resources.consume_scrolls(state, players[side], choice.instanceIds)
	battle["scrollsUsed" + suffix] += kinds.size()
	return kinds


func _resolve_scroll_effects(kinds: Array, source: String, target: String, modifiers: Dictionary) -> bool:
	for kind: String in kinds:
		var definition: Dictionary = data.scrolls[kind]
		for effect: Dictionary in definition.effects:
			if not _apply_scroll_effect(source, target, definition.name, effect, modifiers):
				return false
			if not winner.is_empty():
				return true
	return true


func _apply_scroll_effect(source: String, target: String, title: String, effect: Dictionary, modifiers: Dictionary) -> bool:
	match effect.type:
		"flatBonus", "statBonus":
			modifiers.flatBonus += int(effect.value)
		"dieSides":
			modifiers.sidesOverride = maxi(modifiers.get("sidesOverride", 0), effect.sides)
		"dieSidesBonus":
			modifiers.dieSidesBonus += int(effect.value)
		"extraDice":
			modifiers.extraDice += int(effect.count)
		"rollTwice":
			modifiers.rollAttempts = maxi(modifiers.rollAttempts, 2)
		"minimumRoll":
			modifiers.minimumRoll = maxi(modifiers.minimumRoll, effect.value)
		"maxRoll":
			modifiers.maxRollDice += int(effect.count)
		"bonusDamageOnMaxRoll":
			modifiers.bonusDamageOnMaxRoll += int(effect.amount)
		"fixedRoll":
			modifiers.fixedRollDice += int(effect.count)
			modifiers.fixedRollValue = maxi(modifiers.fixedRollValue, effect.value)
		"directDamage", "preRollDamage":
			# 两种独立结算都处理受击效果，只有 preRollDamage 先抵扣防御。
			var amount: int = effect.amount if effect.type == "directDamage" else _pre_roll_damage(target, effect.amount)
			if _scroll_damage(source, target, amount, title):
				winner = source
		"trueDamage":
			var line := func(dealt: int) -> String: return "%s使用%s，%s受到 %d 点真实伤害。" % [names[source], title, names[target], dealt]
			if deal_true_damage(target, effect.amount, line):
				winner = source
		"weaponThrow":
			var hit := Progress.weapon_throw(players[source], effect, data)
			if hit.is_empty():
				return Handlers.reject(state, Handlers.Registry.rejection("投掷需要装备武器"))
			var line := func(dealt: int) -> String:
				return "%s使用%s，投出并收回「%s」(%s)，%s受到 %d 点伤害。" % [
					names[source], title, data.equipment[hit.kind].name, hit.rarity, names[target], dealt]
			if deal_battle_damage(source, target, hit.amount, line, {"weaponThrow":hit}):
				winner = source
		"damageReduction":
			modifiers.damageReduction += maxi(0, effect.amount)
		"damageCap":
			modifiers.damageCap = mini(modifiers.damageCap, maxi(0, effect.amount))
		"selfHpLoss":
			var line := "%s使用%s，失去 %d 点生命。" % [names[source], title, effect.amount]
			if _lose_hp(source, effect.amount, line):
				winner = target
		"postRoundSelfHpLoss":
			modifiers.postRoundSelfHpLoss += maxi(0, effect.amount)
		"mutualHpLoss":
			# 双方先扣完生命再判胜负。直接失去生命，不触发防御和受击装备。
			var source_fell := _lose_hp(source, effect.amount, "%s使用%s，失去 %d 点生命。" % [names[source], title, effect.amount])
			var target_fell := _lose_hp(target, effect.amount, "%s同时失去 %d 点生命。" % [names[target], effect.amount])
			if target_fell:
				winner = source
			elif source_fell:
				winner = target
		"penalizeNextAttackDieSides", "penalizeNextAttackRoll":
			var stem := "nextAttackDieSidesPenalty" if effect.type == "penalizeNextAttackDieSides" else "nextAttackRollPenalty"
			var key := stem + target.to_upper()
			battle[key] = int(battle.get(key, 0)) + maxi(0, effect.amount)
		"heal":
			_heal(source, effect.amount, title)
		"forfeitMovement":
			if players.has(source):
				players[source].skipNextMovement = {"reason": "战地药剂"}
			_log("%s将在下一次地图行动中无法移动。" % names[source])
		"custom":
			var id: String = effect.resolve.handler
			var outcome := {"targetDefeated": false}
			var deal := func(raw: int) -> bool:
				outcome.targetDefeated = _scroll_damage(source, target, _pre_roll_damage(target, raw), title)
				return outcome.targetDefeated
			var context := {"state": state, "battle": battle, "sourceSide": source, "targetSide": target,
				"player": players[source], "rules": data, "title": title,
				"modifiers": modifiers, "dealDamage": deal, "addBattleLog": _log}
			var parameters: Dictionary = data.handlers.get(id, {}).get("parameters", {})
			var result := Handlers.registry.dispatch(id, [context, parameters], data)
			if not result.ok:
				return Handlers.reject(state, result)
			if outcome.targetDefeated or (result.value is Dictionary and result.value.get("targetDefeated") == true):
				winner = source
		_:
			return Handlers.reject(state, Handlers.Registry.rejection("Unsupported combat scroll effect: " + str(effect.type)))
	return not state.has("_ruleRejection")


func _enemy_hp_loss(amount: int, line: String) -> bool:
	if _lose_hp("b", amount, line):
		winner = "a"
	return winner == "a"


func _penalize_player(amount: int, line: String) -> void:
	if amount > 0:
		battle.nextPlayerAttackPenalty = maxi(battle.nextPlayerAttackPenalty, amount)
		_log(line)


func _settle_attack(attacker: String, defender: String, attack: Dictionary, defense: Dictionary, first_hit: bool) -> int:
	var enemy_attacks := not players.has(attacker)
	var attack_context := {"dieKind": "attack", "modifiers": attack}
	var defense_context := {"dieKind": "defense", "modifiers": defense}
	if not _equipment_hooks(attacker, "beforeRoll", attack_context) or not _equipment_hooks(defender, "beforeRoll", defense_context):
		return -1
	var enemy_context := attack_context if enemy_attacks else defense_context
	if not _enemy_hooks("beforeRoll", enemy_context.merged({"dealDamage": _ability_damage, "firstHit": first_hit})):
		return -1
	if state.has("_ruleRejection"):
		return -1
	if not winner.is_empty():
		return 0
	if players.has(attacker):
		Blessings.apply_blessing_combat_roll(players[attacker], attack, data)
	if players.has(defender):
		Blessings.apply_blessing_combat_roll(players[defender], defense, data)
	if players.has(attacker) and battle.nextPlayerAttackPenalty > 0:
		var penalty: int = battle.nextPlayerAttackPenalty
		battle.nextPlayerAttackPenalty = 0
		attack.flatBonus -= penalty
		_log("霜冻侵蚀武器，本次攻击总值 −%d。" % penalty)
	var attack_roll := roll_for_side(attacker, "attack", attack)
	if attack_roll.is_empty():
		return -1
	var defense_roll := roll_for_side(defender, "defense", defense)
	attack_context.roll = attack_roll
	defense_context.roll = defense_roll
	if not _equipment_hooks(attacker, "afterRoll", attack_context) or not _equipment_hooks(defender, "afterRoll", defense_context):
		return -1
	if not _enemy_hooks("afterRoll", enemy_context):
		return -1
	# 逐段检查保底和固定点数处理后的骰点。多张卷轴的加值已合并，多颗骰达到上限也只触发一次。
	if attack.bonusDamageOnMaxRoll > 0 and attack_roll.sides in attack_roll.dice:
		attack.bonusDamage += attack.bonusDamageOnMaxRoll
		_log("逆鳞触发，攻击骰达到上限（%d 点），本次伤害 +%d。" % [attack_roll.sides, attack.bonusDamageOnMaxRoll])
	# 每段攻击只比较一次。双方共用同一组总值，随后再计算实际抵扣。
	var attack_stat := _stat(attacker, "attack")
	var defense_stat := _stat(defender, "defense")
	if attack.has("fixedTotal"):
		attack_stat = 0
		attack.flatBonus = attack.fixedTotal
	if defense.has("fixedTotal"):
		defense_stat = 0
		defense.flatBonus = defense.fixedTotal
	var attack_total := _roll_total(attack_stat, attack_roll, attack)
	var defense_total := _roll_total(defense_stat, defense_roll, defense)
	if attack.halveDefenseTotal:
		defense_roll.beforeSunder = defense_total
		defense_total = maxi(0, floori(defense_total / 2.0))
		_log("卸甲使防御总值从 %d 降至 %d。" % [defense_roll.beforeSunder, defense_total])
	var totals := {"attackTotal": attack_total, "defenseTotal": defense_total}
	if not _equipment_hooks(attacker, "afterOpposedRoll", attack_context.merged(totals)):
		return -1
	if not _equipment_hooks(defender, "afterDefensiveOpposedRoll", defense_context.merged(totals)):
		return -1
	_emit_roll("attack", attacker, attack_stat, attack_roll, attack, attack_total)
	_emit_roll("defense", defender, defense_stat, defense_roll, defense, defense_total)
	var details := {}
	if attack.has("attackNotes"):
		details.attackNote = "、".join(attack.attackNotes.values())
	var hp_key := "hp" + defender.to_upper()
	var hp_before: int = battle[hp_key]
	var line := func(dealt: int) -> String:
		var prefix: String = details.attackNote + "。" if details.has("attackNote") else ""
		return prefix + "%s 攻击总值 %d 对 防御总值 %d，%s受到 %d 点伤害。" % [names[attacker], attack_total, defense_total, names[defender], dealt]
	var defender_fell := false
	if attack.preventAttackDamage:
		# 保留本段出手及零伤事件，跳过防守方受击。舍身斩代价和后续攻击仍照常结算。
		details.preventAttackDamage = true
		_lose_hp(defender, 0, line.call(0), details)
	else:
		var amount := _attack_damage(attack, defense, attack_total, defense_total, details)
		defender_fell = deal_battle_damage(attacker, defender, amount, line, details)
	if state.has("_ruleRejection"):
		return -1
	# 即使首击致命，也要结算舍身斩的受击和保命。双方倒下时使用者负。
	if first_hit and attack.takeDefenseDamage:
		var cost := func(dealt: int) -> String:
			return "%s使用舍身斩，自己受到 %d 点伤害。" % [names[attacker], dealt]
		var attacker_fell := deal_battle_damage(attacker, attacker, defense_total, cost,
			{"sacrificialSlash": true, "opponentDefeated": defender_fell})
		if state.has("_ruleRejection"):
			return -1
		if attacker_fell:
			winner = defender
			if defender_fell:
				_log("舍身斩使双方同时倒下，%s落败。" % names[attacker])
			return 0
	if defender_fell:
		winner = attacker
		return 0
	if enemy_attacks:
		battle.enemyAttacksPerformed += 1
		if not _enemy_hooks("afterAttack", {"damageDealt": maxi(0, hp_before - int(battle[hp_key])),
			"loseHp": _enemy_hp_loss, "penalizeNextPlayerAttack": _penalize_player}):
			return -1
	return maxi(0, attack.extraAttacks)


func _attack_damage(attack: Dictionary, defense: Dictionary, attack_total: int, defense_total: int, details: Dictionary) -> int:
	var blocked := defense_total
	# 无视防御只改变抵扣。舍身斩的代价仍取卸甲后的防御总值。
	if attack.ignoreDefensePercent == 100:
		blocked = 0
		details.effectiveDefense = 0
		details.ignoreDefensePercent = 100
	elif defense.fullDamageOnFailedDefense and (defense_total < attack_total \
			or (defense_total == attack_total and defense.get("fullDamageOnTie", false))):
		blocked = 0
		if defense.has("failedDefenseNote"):
			details.attackNote = defense.failedDefenseNote
			details.effectiveDefense = 0
	elif attack.ignoreDefensePercent > 0:
		blocked = floori(defense_total * (100 - attack.ignoreDefensePercent) / 100.0)
		details.effectiveDefense = blocked
		_log("里·鬼切触发，防御总值 %d，本次实际抵扣 %d。" % [defense_total, blocked])
	var amount := maxi(0, maxi(0, attack_total - blocked) + int(attack.bonusDamage) - int(defense.damageReduction))
	if attack.attackDamagePenalty > 0 and amount > 0:
		var lost := mini(amount, attack.attackDamagePenalty)
		amount -= lost
		_log("柔软铠甲使本次伤害 −%d。" % lost)
	return mini(defense.damageCap, maxi(attack.minimumDamage, amount))


func resolve(attack_changes: Dictionary = {}, defense_changes: Dictionary = {}) -> bool:
	_defense_damage_taken = 0
	battle.erase("prophecyRolls")
	var attacker: String = battle.attacker
	var defender := "b" if attacker == "a" else "a"
	var attack := new_roll_modifiers().merged(attack_changes, true)
	var defense := new_roll_modifiers().merged(defense_changes, true)
	var attack_scrolls := _consume_scrolls(attacker)
	var suffix := attacker.to_upper()
	var sides_penalty: int = battle.get("nextAttackDieSidesPenalty" + suffix, 0)
	battle.erase("nextAttackDieSidesPenalty" + suffix)
	if sides_penalty > 0:
		attack.dieSidesBonus -= sides_penalty
		_log("%s受到寒霜钉干扰，本次攻击骰上限 −%d。" % [names[attacker], sides_penalty])
	var roll_penalty: int = battle.get("nextAttackRollPenalty" + suffix, 0)
	battle.erase("nextAttackRollPenalty" + suffix)
	if roll_penalty > 0:
		attack.flatBonus -= roll_penalty
		_log("%s受到诱敌号角干扰，本次攻击总值 −%d。" % [names[attacker], roll_penalty])
	if not _resolve_scroll_effects(attack_scrolls, attacker, defender, attack):
		return false
	if not winner.is_empty():
		return true
	if not _equipment_scroll_use(attacker, attack_scrolls):
		return false
	if not winner.is_empty():
		return true
	var defense_scrolls := _consume_scrolls(defender)
	if not _resolve_scroll_effects(defense_scrolls, defender, attacker, defense):
		return false
	if not winner.is_empty():
		return true
	if not _equipment_scroll_use(defender, defense_scrolls):
		return false
	if not winner.is_empty():
		return true
	var pending := 1
	for settlement in int(data.limits.maxAttacksPerRound):
		var extra := _settle_attack(attacker, defender, attack.duplicate(), defense.duplicate(), settlement == 0)
		if extra < 0:
			return false
		if not winner.is_empty():
			return true
		pending += extra - 1
		if pending == 0:
			break
	var attacker_fell := _pay_round_cost(attacker, attack.postRoundSelfHpLoss)
	var defender_fell := _pay_round_cost(defender, defense.postRoundSelfHpLoss)
	if attacker_fell or defender_fell:
		winner = defender if attacker_fell else attacker
		return true
	var previous_round: int = battle.round
	battle.erase("petrifiedStats")
	battle.round += 1
	battle.attacker = defender
	battle.choiceA = {"status": "pending"}
	battle.choiceB = {"status": "pending" if players.has("b") else "declined"}
	State.emit(state, {"type": "battleRoundAdvanced", "round": battle.round, "attacker": defender,
		"fromRound": previous_round, "fromAttacker": attacker})
	state.message = {"text": "战斗第 %d 轮：轮到%s攻击。" % [battle.round, names[defender]]}
	return _start_attack_round()


func _pay_round_cost(side: String, amount: int) -> bool:
	return amount > 0 and _lose_hp(side, amount, "%s为极限突破支付代价，失去 %d 点生命。" % [names[side], amount])
