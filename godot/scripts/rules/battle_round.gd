extends RefCounted

const State = preload("res://scripts/rules/state.gd")
const Selectors = preload("res://scripts/rules/selectors.gd")
const Handlers = preload("res://scripts/rules/handlers.gd")
const Blessings = preload("res://scripts/rules/blessings.gd")
const MAX_SAFE_INTEGER := 9007199254740991

var state: Dictionary
var battle: Dictionary
var player: Dictionary
var data: Dictionary
var stats: Dictionary
var names: Dictionary
var effects: Array
var winner := ""


func _init(draft: Dictionary, rules: Dictionary) -> void:
	state = draft
	data = rules
	battle = state.phase.battle
	player = state.players[battle.aPlayerId]
	stats = {"a": Selectors.derived(player, data), "b": Selectors.enemy_stats(battle, data)}
	names = {"a": player.name, "b": stats.b.name}
	effects = [data.enemies[battle.enemyId].get("effects", {})]
	if battle.has("enemyAffix"):
		effects.append(data.affixes[battle.enemyAffix].get("effects", {}))


static func new_roll_modifiers() -> Dictionary:
	return {"flatBonus": 0, "dieSidesBonus": 0, "dieSidesCap": MAX_SAFE_INTEGER, "extraDice": 0,
		"rollAttempts": 1, "rollSelection": "highest", "extremeFaces": false, "minimumRoll": 1,
		"maxRollDice": 0, "fixedRollDice": 0, "fixedRollValue": 0, "bonusDamage": 0,
		"minimumDamage": 0, "extraAttacks": 0, "damageReduction": 0, "damageCap": MAX_SAFE_INTEGER,
		"postRoundSelfHpLoss": 0}


func roll_for_side(side: String, die_kind: String, modifiers: Dictionary) -> Dictionary:
	var sides_bonus: int
	var count_bonus: int
	if side == "a":
		sides_bonus = Selectors.bonus(player, "dieSides", die_kind, data)
		count_bonus = Selectors.bonus(player, "diceCount", die_kind, data)
	else:
		sides_bonus = Selectors.enemy_die_sides_bonus(battle, die_kind, data)
		count_bonus = Selectors.enemy_dice_count_bonus(battle, die_kind, data)
	var base: int = data.limits.baseDie if modifiers.get("sidesOverride") == null else modifiers.sidesOverride
	var sides := maxi(1, mini(modifiers.dieSidesCap, maxi(2, base + sides_bonus + int(modifiers.dieSidesBonus))))
	var count := maxi(1, 1 + count_bonus + int(modifiers.extraDice))
	var dice := []
	var sum := 0
	for index in count:
		var lowest: bool = modifiers.rollSelection == "lowest"
		var selected := sides if lowest else 1
		for attempt in maxi(1, modifiers.rollAttempts):
			var face: int
			if modifiers.extremeFaces:
				face = 1 if State.roll_die(state, 2) == 1 else sides
			else:
				face = State.roll_die(state, sides)
			selected = mini(selected, face) if lowest else maxi(selected, face)
		var value := mini(sides, maxi(modifiers.minimumRoll, selected))
		if index < modifiers.maxRollDice:
			value = sides
		elif index < modifiers.maxRollDice + modifiers.fixedRollDice:
			value = mini(sides, modifiers.fixedRollValue)
		dice.append(value)
		sum += value
	return {"sides": sides, "dice": dice, "sum": sum}


func _log(line: String) -> void:
	battle.log.push_front(line)
	battle.log.resize(mini(battle.log.size(), data.limits.battleLog))


func _equipment_hooks(timing: String, extra: Dictionary = {}) -> bool:
	var enemy: Dictionary = data.enemies[battle.enemyId]
	for item: Dictionary in player.equipment.duplicate():
		var hooks: Dictionary = data.equipment[item.kind].get("effects", {})
		if not hooks.has(timing):
			continue
		var heal_player := func(amount: int, title: String) -> void: _heal("a", amount, title)
		var context := {"state": state, "battle": battle, "side": "a", "opponentSide": "b",
			"player": player, "item": item, "ownHp": battle.hpA, "ownMaxHp": player.maxHp,
			"opponentHp": battle.hpB, "opponentMaxHp": stats.b.maxHp,
			"ownBaseAttack": player.baseAttack, "ownBaseDefense": player.baseDefense,
			"opponentBaseAttack": enemy.attack, "opponentBaseDefense": enemy.defense,
			"ownScrollsUsed": battle.scrollsUsedA, "opponentScrollsUsed": battle.scrollsUsedB,
			"addBattleLog": _log, "heal": heal_player, "random": State.next_random.bind(state)}
		context.merge(extra)
		var result := Handlers.dispatch_effect(hooks[timing], context, data)
		if not result.ok:
			return Handlers.reject(state, result)
	return true


func apply_equipment_battle_start() -> bool:
	var grant := func(kind: String) -> void:
		var card := {"instanceId": State.make_instance_id(state, "battle-scroll"), "kind": kind, "temporary": true}
		player.scrolls.append(card)
		State.emit(state, {"type": "scrollGranted", "playerId": player.id, "instanceId": card.instanceId, "kind": kind})
	return _equipment_hooks("onBattleStart", {"grantBattleScroll": grant})


func _equipment_scroll_use(side: String, kinds: Array) -> bool:
	if side != "a" or kinds.is_empty():
		return true
	var cost := func(amount: int, line: String) -> void:
		if _lose_hp("a", amount, line):
			winner = "b"
	for kind: String in kinds:
		if not _equipment_hooks("onScrollUsed", {"scroll": kind, "loseHp": cost}):
			return false
	return true


func _enemy_hooks(timing: String, extra: Dictionary) -> bool:
	for source: Dictionary in effects:
		if not source.has(timing):
			continue
		var id: String = source[timing].handler
		var body: Dictionary = data.enemies[battle.enemyId]
		var context := {"state": state, "battle": battle, "side": "b", "opponentSide": "a",
			"ownHp": battle.hpB, "ownMaxHp": stats.b.maxHp, "opponentHp": battle.hpA,
			"opponentMaxHp": player.maxHp, "ownBaseAttack": body.attack, "ownBaseDefense": body.defense,
			"opponentBaseAttack": player.baseAttack, "opponentBaseDefense": player.baseDefense,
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


func _emit_roll(kind: String, side: String, roll: Dictionary, modifiers: Dictionary) -> int:
	var base: int = stats[side][kind]
	var total := base + int(roll.sum) + int(modifiers.flatBonus)
	State.emit(state, {"type": kind + "Rolled", "side": side, "dice": roll.dice, "die": roll.sum,
		"sides": roll.sides, "base": base, "flatBonus": modifiers.flatBonus, "total": total})
	return total


func _lose_hp(side: String, amount: int, line: String) -> bool:
	var key := "hp" + side.to_upper()
	var before: int = battle[key]
	var loss := maxi(0, amount)
	battle[key] = maxi(0, before - loss)
	State.emit(state, {"type": "battleDamage", "targetSide": side, "amount": loss, "hpBefore": before,
		"hpAfter": battle[key], "hpMax": player.maxHp if side == "a" else stats.b.maxHp})
	_log(line)
	player.hp = battle.hpA
	return battle[key] == 0


func _ability_damage(raw: int, ability: String) -> bool:
	var amount := maxi(0, raw - int(stats.a.defense))
	var line := func(dealt: int) -> String: return "%s发动%s，%s受到 %d 点伤害。" % [names.b, ability, names.a, dealt]
	if deal_battle_damage("b", "a", amount, line):
		winner = "b"
	return winner == "b"


func deal_battle_damage(source: String, target: String, amount: int, line: Callable) -> bool:
	var incoming := maxi(0, amount)
	var remaining := {"damage": incoming, "minimumHpAfter": 0}
	var cap := func(limit: int) -> void: remaining.damage = mini(remaining.damage, maxi(0, limit))
	var reduce := func(by: int) -> void: remaining.damage = maxi(0, int(remaining.damage) - maxi(0, by))
	var damage_context := {"sourceSide": source, "incoming": incoming, "capDamage": cap, "reduceDamage": reduce}
	if target == "b":
		if not _enemy_hooks("beforeDamage", damage_context):
			return false
	else:
		var own_hp: int = battle.hpA
		var keep_at_least := func(hp: int) -> void:
			var hp_floor := clampi(hp, 0, player.maxHp)
			remaining.minimumHpAfter = maxi(remaining.minimumHpAfter, hp_floor)
			cap.call(own_hp - hp_floor)
		damage_context.keepAtLeast = keep_at_least
		if not _equipment_hooks("beforeDamage", damage_context):
			return false
	var defeated := _lose_hp(target, remaining.damage, line.call(remaining.damage))
	if target == "a" and remaining.minimumHpAfter > battle.hpA:
		_heal("a", int(remaining.minimumHpAfter) - int(battle.hpA), "不灭王铠")
	return defeated and (battle.hpA == 0 if target == "a" else battle.hpB == 0)


func _direct_scroll_damage(source: String, target: String, raw: int, title: String) -> bool:
	var amount := maxi(0, raw - int(stats[target].defense))
	var line := func(dealt: int) -> String: return "%s使用%s，%s受到 %d 点伤害。" % [names[source], title, names[target], dealt]
	return deal_battle_damage(source, target, amount, line)


func _heal(side: String, amount: int, title: String) -> void:
	var key := "hp" + side.to_upper()
	var before: int = battle[key]
	var maximum: int = player.maxHp if side == "a" else stats.b.maxHp
	var after := mini(maximum, before + maxi(0, amount))
	battle[key] = after
	if after > before:
		State.emit(state, {"type": "battleHealed", "targetSide": side, "amount": after - before,
			"hpBefore": before, "hpAfter": after, "hpMax": maximum})
	_log("%s使用%s，恢复 %d 点生命。" % [names[side], title, after - before])
	player.hp = battle.hpA


func _consume_scrolls(side: String) -> Array:
	var kinds := []
	if side != "a" or battle.choiceA.status != "chosen":
		return kinds
	for id: String in battle.choiceA.instanceIds:
		for index in player.scrolls.size():
			var card: Dictionary = player.scrolls[index]
			if card.instanceId != id:
				continue
			player.scrolls.remove_at(index)
			kinds.append(card.kind)
			State.emit(state, {"type": "scrollConsumed", "playerId": player.id, "instanceId": id, "kind": card.kind})
			break
	battle.scrollsUsedA += kinds.size()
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
		"fixedRoll":
			modifiers.fixedRollDice += int(effect.count)
			modifiers.fixedRollValue = maxi(modifiers.fixedRollValue, effect.value)
		"directDamage":
			if _direct_scroll_damage(source, target, effect.amount, title):
				winner = source
		"damageReduction":
			modifiers.damageReduction += maxi(0, effect.amount)
		"damageCap":
			modifiers.damageCap = mini(modifiers.damageCap, maxi(0, effect.amount))
		"selfHpLoss":
			var line := "%s使用%s，损失 %d 点生命。" % [names[source], title, effect.amount]
			if _lose_hp(source, effect.amount, line):
				winner = target
		"postRoundSelfHpLoss":
			modifiers.postRoundSelfHpLoss += maxi(0, effect.amount)
		"mutualDirectDamage":
			var target_defeated := _direct_scroll_damage(source, target, effect.amount, title)
			if state.has("_ruleRejection"):
				return false
			if _direct_scroll_damage(target, source, effect.amount, title):
				winner = target
			elif target_defeated:
				winner = source
		"skipNextAttack":
			battle["skipNextAttack" + source.to_upper()] = true
		"penalizeNextAttackDieSides", "penalizeNextAttackRoll":
			var stem := "nextAttackDieSidesPenalty" if effect.type == "penalizeNextAttackDieSides" else "nextAttackRollPenalty"
			var key := stem + target.to_upper()
			battle[key] = int(battle.get(key, 0)) + maxi(0, effect.amount)
		"heal":
			_heal(source, effect.amount, title)
		"forfeitMovement":
			if source == "a":
				player.skipNextMovement = {"reason": "战地药剂"}
			_log("%s将在下一次地图行动中无法移动。" % names[source])
		"custom":
			var id: String = effect.resolve.handler
			var outcome := {"targetDefeated": false}
			var deal := func(raw: int) -> bool:
				outcome.targetDefeated = _direct_scroll_damage(source, target, raw, title)
				return outcome.targetDefeated
			var context := {"state": state, "battle": battle, "sourceSide": source, "targetSide": target,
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


func _settle_attack(attacker: String, defender: String, attack: Dictionary, defense: Dictionary) -> int:
	var enemy_attacks := attacker == "b"
	var player_roll := {"dieKind": "defense" if enemy_attacks else "attack",
		"modifiers": defense if enemy_attacks else attack}
	var enemy_roll := {"dieKind": "attack" if enemy_attacks else "defense",
		"modifiers": attack if enemy_attacks else defense}
	if not _equipment_hooks("beforeRoll", player_roll):
		return -1
	if not _enemy_hooks("beforeRoll", enemy_roll.merged({"dealDamage": _ability_damage})):
		return -1
	if state.has("_ruleRejection"):
		return -1
	if not winner.is_empty():
		return 0
	Blessings.apply_blessing_combat_roll(player, player_roll.modifiers, data)
	if attacker == "a" and battle.nextPlayerAttackPenalty > 0:
		var penalty: int = battle.nextPlayerAttackPenalty
		battle.nextPlayerAttackPenalty = 0
		attack.flatBonus -= penalty
		_log("霜冻侵蚀武器，本次攻击 -%d。" % penalty)
	var attack_roll := roll_for_side(attacker, "attack", attack)
	var defense_roll := roll_for_side(defender, "defense", defense)
	if not _equipment_hooks("afterRoll", player_roll.merged({"roll": defense_roll if enemy_attacks else attack_roll})):
		return -1
	if not _enemy_hooks("afterRoll", enemy_roll.merged({"roll": attack_roll if enemy_attacks else defense_roll})):
		return -1
	var opposed_hook := "afterDefensiveOpposedRoll" if enemy_attacks else "afterOpposedRoll"
	if not _equipment_hooks(opposed_hook, player_roll.merged({"attackRoll": attack_roll, "defenseRoll": defense_roll})):
		return -1
	var attack_total := _emit_roll("attack", attacker, attack_roll, attack)
	var defense_total := _emit_roll("defense", defender, defense_roll, defense)
	var amount := maxi(0, maxi(0, attack_total - defense_total) + int(attack.bonusDamage) - int(defense.damageReduction))
	amount = mini(defense.damageCap, maxi(attack.minimumDamage, amount))
	var hp_key := "hp" + defender.to_upper()
	var hp_before: int = battle[hp_key]
	var line := func(dealt: int) -> String:
		return "%s 攻击 %d 对 防御 %d，%s受到 %d 点伤害。" % [names[attacker], attack_total, defense_total, names[defender], dealt]
	if deal_battle_damage(attacker, defender, amount, line):
		winner = attacker
		return 0
	if state.has("_ruleRejection"):
		return -1
	if enemy_attacks:
		battle.enemyAttacksPerformed += 1
		if not _enemy_hooks("afterAttack", {"damageDealt": maxi(0, hp_before - int(battle[hp_key])),
			"loseHp": _enemy_hp_loss, "penalizeNextPlayerAttack": _penalize_player}):
			return -1
	return maxi(0, attack.extraAttacks)


func resolve(attack_changes: Dictionary = {}, defense_changes: Dictionary = {}) -> bool:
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
		_log("%s受到寒霜钉干扰，本次攻击骰上限 -%d。" % [names[attacker], sides_penalty])
	var roll_penalty: int = battle.get("nextAttackRollPenalty" + suffix, 0)
	battle.erase("nextAttackRollPenalty" + suffix)
	if roll_penalty > 0:
		attack.flatBonus -= roll_penalty
		_log("%s受到诱敌号角干扰，本次攻击骰结果 -%d。" % [names[attacker], roll_penalty])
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
		var extra := _settle_attack(attacker, defender, attack.duplicate(), defense.duplicate())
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
	var next_attacker := defender
	battle.round += 1
	var skip_key := "skipNextAttack" + defender.to_upper()
	if battle.get(skip_key, false):
		_log("%s受最后壁垒影响，跳过下一次主动攻击。" % names[defender])
		next_attacker = attacker
		battle.round += 1
	battle.erase(skip_key)
	battle.attacker = next_attacker
	battle.choiceA = {"status": "pending"}
	battle.choiceB = {"status": "declined"}
	State.emit(state, {"type": "battleRoundAdvanced", "round": battle.round, "attacker": next_attacker,
		"fromRound": previous_round, "fromAttacker": attacker})
	state.message = {"text": "战斗第 %d 轮：轮到%s攻击。" % [battle.round, names[next_attacker]]}
	return true


func _pay_round_cost(side: String, amount: int) -> bool:
	return amount > 0 and _lose_hp(side, amount, "%s为极限突破支付代价，损失 %d 点生命。" % [names[side], amount])
