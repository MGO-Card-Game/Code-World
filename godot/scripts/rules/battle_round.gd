extends RefCounted

const State = preload("res://scripts/rules/state.gd")
const Selectors = preload("res://scripts/rules/selectors.gd")
const Handlers = preload("res://scripts/rules/handlers.gd")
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
	# Enemy abilities target the player. Equipment beforeDamage hooks are gated at entry.
	var amount := maxi(0, raw - int(stats.a.defense))
	if _lose_hp("a", amount, "%s发动%s，%s受到 %d 点伤害。" % [names.b, ability, names.a, amount]):
		winner = "b"
	return winner == "b"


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
	var enemy_roll := {"dieKind": "attack" if enemy_attacks else "defense",
		"modifiers": attack if enemy_attacks else defense}
	if not _enemy_hooks("beforeRoll", enemy_roll.merged({"dealDamage": _ability_damage})):
		return -1
	if not winner.is_empty():
		return 0
	if attacker == "a" and battle.nextPlayerAttackPenalty > 0:
		var penalty: int = battle.nextPlayerAttackPenalty
		battle.nextPlayerAttackPenalty = 0
		attack.flatBonus -= penalty
		_log("霜冻侵蚀武器，本次攻击 -%d。" % penalty)
	var attack_roll := roll_for_side(attacker, "attack", attack)
	var defense_roll := roll_for_side(defender, "defense", defense)
	if not _enemy_hooks("afterRoll", enemy_roll.merged({"roll": attack_roll if enemy_attacks else defense_roll})):
		return -1
	var attack_total := _emit_roll("attack", attacker, attack_roll, attack)
	var defense_total := _emit_roll("defense", defender, defense_roll, defense)
	var amount := maxi(0, maxi(0, attack_total - defense_total) + int(attack.bonusDamage) - int(defense.damageReduction))
	amount = mini(defense.damageCap, maxi(attack.minimumDamage, amount))
	var remaining := {"damage": maxi(0, amount)}
	if defender == "b":
		var cap := func(limit: int) -> void: remaining.damage = mini(remaining.damage, maxi(0, limit))
		var reduce := func(by: int) -> void: remaining.damage = maxi(0, int(remaining.damage) - maxi(0, by))
		if not _enemy_hooks("beforeDamage", {"sourceSide": attacker, "incoming": remaining.damage,
			"capDamage": cap, "reduceDamage": reduce}):
			return -1
	var hp_key := "hp" + defender.to_upper()
	var hp_before: int = battle[hp_key]
	var line := "%s 攻击 %d 对 防御 %d，%s受到 %d 点伤害。" % [names[attacker], attack_total, defense_total, names[defender], remaining.damage]
	if _lose_hp(defender, remaining.damage, line):
		winner = attacker
		return 0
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
