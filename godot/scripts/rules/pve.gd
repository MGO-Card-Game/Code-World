extends RefCounted

const State = preload("res://scripts/rules/state.gd")
const Random = preload("res://scripts/rules/random.gd")
const Selectors = preload("res://scripts/rules/selectors.gd")
const BoardMap = preload("res://scripts/rules/map.gd")
const Weighted = preload("res://scripts/rules/content/weighted.gd")
const Rarity = preload("res://scripts/rules/content/rarity.gd")
const Handlers = preload("res://scripts/rules/handlers.gd")


static func encounter(state: Dictionary, player: Dictionary, tile: Dictionary, data: Dictionary) -> bool:
	var kind := Weighted.pick_weighted(state, data.pools.regions[tile.region].roaming)
	var enemy: Dictionary = data.enemies[kind]
	var opponent := {"enemyId": kind}
	if State.next_random(state) < float(data.pools.affixChance):
		opponent.enemyAffix = Rarity.pick_by_rarity(state, data.pools.affixes, data.affixes,
			data.rarity.order, data.rarity.tiers[data.rarity.defaultTier])
	if not _supports_opponents(state, player, opponent, data):
		return false
	var stats := Selectors.enemy_stats(opponent, data)
	State.emit(state, opponent.merged({"type": "battleStarted", "battleKind": "pve", "aPlayerId": player.id}))
	var initiative_a := 0
	var initiative_b := 0
	while initiative_a == initiative_b:
		initiative_a = State.roll_die(state, maxi(2, int(data.limits.baseDie) + Selectors.bonus(player, "dieSides", "initiative", data)))
		initiative_b = _initiative(state, enemy.get("initiative", {}), data.limits.baseDie)
	var attacker := "a" if initiative_a > initiative_b else "b"
	var first_name: String = player.name if attacker == "a" else stats.name
	var battle := opponent.merged({
		"kind": "pve", "aPlayerId": player.id, "stageId": tile.region, "tileIndex": tile.id,
		"hpA": player.hp, "hpB": stats.maxHp, "attacker": attacker,
		"initiativeA": initiative_a, "initiativeB": initiative_b, "round": 1,
		"log": ["先攻 %d : %d，%s先攻。" % [initiative_a, initiative_b, first_name]],
		"scrollsUsedA": 0, "scrollsUsedB": 0, "enemyAttacksPerformed": 0, "nextPlayerAttackPenalty": 0,
		"choiceA": {"status": "pending"}, "choiceB": {"status": "declined"},
	})
	state.phase = {"kind": "battle", "battle": battle}
	State.emit(state, {"type": "initiativeRolled", "rollA": initiative_a, "rollB": initiative_b, "firstAttacker": attacker})
	State.add_history(state, "%s与%s进入战斗！" % [player.name, stats.name], {}, data.limits.history)
	return true


static func _supports_opponents(state: Dictionary, player: Dictionary, battle: Dictionary, data: Dictionary) -> bool:
	var enemy: Dictionary = data.enemies.get(battle.get("enemyId", ""), {})
	if battle.get("kind", "pve") != "pve" or enemy.get("tier") != "roaming":
		return Handlers.reject(state, Handlers.Registry.rejection("Unsupported battle opponent"))
	if not enemy.get("effects", {}).is_empty():
		return Handlers.reject_effects(state, enemy.effects, data)
	for item: Dictionary in player.equipment:
		var effects: Dictionary = data.equipment[item.kind].get("effects", {})
		if not effects.is_empty():
			return Handlers.reject_effects(state, effects, data)
	for blessing: Dictionary in player.blessings:
		if not data.blessings[blessing.kind].get("effects", []).is_empty():
			return Handlers.reject(state, Handlers.Registry.rejection("Unsupported player blessing"))
	return true


static func _initiative(state: Dictionary, spec: Dictionary, base_die: int) -> int:
	match spec.get("type"):
		"fixed": return spec.value
		"range": return int(spec.min) + Random.index(state, int(spec.max) - int(spec.min) + 1)
		_: return State.roll_die(state, base_die)


static func _roll(state: Dictionary, battle: Dictionary, side: String, stat: String, player: Dictionary, data: Dictionary) -> Dictionary:
	var sides_bonus: int
	var count_bonus: int
	if side == "a":
		sides_bonus = Selectors.bonus(player, "dieSides", stat, data)
		count_bonus = Selectors.bonus(player, "diceCount", stat, data)
	else:
		sides_bonus = Selectors.enemy_die_sides_bonus(battle, stat, data)
		count_bonus = Selectors.enemy_dice_count_bonus(battle, stat, data)
	var sides := maxi(2, int(data.limits.baseDie) + sides_bonus)
	var count := maxi(1, 1 + count_bonus)
	var dice := []
	var sum := 0
	for i in count:
		var face := State.roll_die(state, sides)
		dice.append(face)
		sum += face
	return {"sides": sides, "dice": dice, "sum": sum}


static func _emit_roll(state: Dictionary, stat: String, side: String, roll: Dictionary, base: int, modifiers: Dictionary) -> int:
	var total := base + int(roll.sum) + int(modifiers.flatBonus)
	State.emit(state, {"type": stat + "Rolled", "side": side, "dice": roll.dice, "die": roll.sum,
		"sides": roll.sides, "base": base, "flatBonus": modifiers.flatBonus, "total": total})
	return total


static func _affix_hook(state: Dictionary, effects: Dictionary, timing: String, context: Dictionary, data: Dictionary) -> bool:
	if not effects.has(timing):
		return true
	var id: String = effects[timing].handler
	var parameters: Dictionary = data.handlers.get(id, {}).get("parameters", {})
	var result := Handlers.registry.dispatch(id, [context, parameters], data)
	return true if result.ok else Handlers.reject(state, result)


static func _battle_log(battle: Dictionary, limit: int, line: String) -> void:
	battle.log.push_front(line)
	battle.log.resize(mini(battle.log.size(), limit))


static func resolve_round(state: Dictionary, data: Dictionary) -> bool:
	var battle: Dictionary = state.phase.battle
	var player: Dictionary = state.players[battle.aPlayerId]
	if not _supports_opponents(state, player, battle, data):
		return false
	var enemy := Selectors.enemy_stats(battle, data)
	var attacker: String = battle.attacker
	var defender := "b" if attacker == "a" else "a"
	var names := {"a": player.name, "b": enemy.name}
	var stats := {"a": Selectors.derived(player, data), "b": enemy}
	var attack_modifiers := {"flatBonus": 0, "bonusDamage": 0}
	var defense_modifiers := {"flatBonus": 0, "bonusDamage": 0}
	var effects: Dictionary = data.affixes.get(battle.get("enemyAffix", ""), {}).get("effects", {})
	var add_log := func(line: String) -> void: _battle_log(battle, data.limits.battleLog, line)
	var context := {"dieKind": "attack" if attacker == "b" else "defense", "ownHp": battle.hpB,
		"ownMaxHp": enemy.maxHp, "modifiers": attack_modifiers if attacker == "b" else defense_modifiers,
		"addBattleLog": add_log}
	if not _affix_hook(state, effects, "beforeRoll", context, data):
		return false
	var attack_roll := _roll(state, battle, attacker, "attack", player, data)
	var defense_roll := _roll(state, battle, defender, "defense", player, data)
	context.roll = attack_roll if attacker == "b" else defense_roll
	if not _affix_hook(state, effects, "afterRoll", context, data):
		return false
	var attack := _emit_roll(state, "attack", attacker, attack_roll, stats[attacker].attack, attack_modifiers)
	var defense := _emit_roll(state, "defense", defender, defense_roll, stats[defender].defense, defense_modifiers)
	var damage := maxi(0, attack - defense) + int(attack_modifiers.bonusDamage)
	var hp_key := "hp" + defender.to_upper()
	var before: int = battle[hp_key]
	battle[hp_key] = maxi(0, before - damage)
	player.hp = battle.hpA
	State.emit(state, {"type": "battleDamage", "targetSide": defender, "amount": damage,
		"hpBefore": before, "hpAfter": battle[hp_key], "hpMax": player.maxHp if defender == "a" else enemy.maxHp})
	_battle_log(battle, data.limits.battleLog, "%s 攻击 %d 对 防御 %d，%s受到 %d 点伤害。" % [names[attacker], attack, defense, names[defender], damage])
	if battle[hp_key] == 0:
		State.emit(state, {"type": "battleEnded", "battleKind": "pve", "winnerSide": attacker,
			"outcome": "playerWon" if attacker == "a" else "playerLost"})
		if attacker == "a":
			return _reward(state, player, enemy.name, battle.has("enemyAffix"), data)
		_recover(state, player, data)
		return true
	if attacker == "b":
		battle.enemyAttacksPerformed += 1
	battle.attacker = defender
	battle.round += 1
	State.emit(state, {"type": "battleRoundAdvanced", "round": battle.round, "attacker": defender,
		"fromRound": battle.round - 1, "fromAttacker": attacker})
	state.message = {"text": "战斗第 %d 轮：轮到%s攻击。" % [battle.round, names[defender]]}
	return true


static func _recover(state: Dictionary, player: Dictionary, data: Dictionary) -> void:
	var from: int = player.position
	var before: int = player.hp
	player.hp = ceili(float(player.maxHp) / float(data.limits.defeatDivisor))
	player.position = BoardMap.region_for_position(state.map, from).entryIndex
	State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": before, "to": player.hp,
		"maxHp": player.maxHp, "reason": "defeatRecovery"})
	State.emit(state, {"type": "playerRetreated", "playerId": player.id, "from": from, "to": player.position})
	state.phase = {"kind": "turnComplete"}
	State.add_history(state, "%s战败，恢复至半血并退回阶段营地。" % player.name, {}, data.limits.history)


static func _reward(state: Dictionary, player: Dictionary, enemy_name: String, affixed: bool, data: Dictionary) -> bool:
	var reveal_id: int = state.lastEvents.back().id
	var is_scroll: bool = State.roll_die(state, data.limits.resourceDie) == data.limits.scrollFace
	var resource := "scroll" if is_scroll else "equipment"
	var table: Dictionary = data.scrolls if is_scroll else data.equipment
	var tier: String = data.rarity.sources.battleScroll if is_scroll else data.rarity.sources.ordinaryEquipment
	var pool: Array = data.pools.scrolls if is_scroll else data.pools.equipment
	var kind := Rarity.pick_by_rarity(state, pool, table, data.rarity.order, data.rarity.tiers[tier])
	var item := {"instanceId": State.make_instance_id(state, resource), "kind": kind}
	State.emit(state, item.merged({"type": resource + "Granted", "playerId": player.id}))
	if is_scroll:
		player.scrolls.append(item)
	elif not _equip(state, player, item, table[kind], data):
		return false
	var coins: int = data.economy.pveGold
	var before: int = player.gold
	player.gold += coins
	State.emit(state, {"type": "goldChanged", "playerId": player.id, "from": before, "to": player.gold, "reason": "pveReward"})
	var name: String = table[kind].name
	var visible_name := "一张卷轴" if is_scroll else name
	var gold_name := "%d 金币" % coins
	var rewards: Array = [
		{"source": "battle", "resourceType": resource, "name": name, "publicName": visible_name},
		{"source": "battle", "resourceType": "gold", "name": gold_name, "publicName": gold_name},
	]
	if affixed:
		var affix_coins: int = data.economy.affixBonusGold
		var affix_before: int = player.gold
		player.gold += affix_coins
		State.emit(state, {"type": "goldChanged", "playerId": player.id, "from": affix_before, "to": player.gold, "reason": "pveReward"})
		var affix_name := "%d 金币" % affix_coins
		rewards.append({"source": "affix", "resourceType": "gold", "name": affix_name, "publicName": affix_name})
	state.phase = {"kind": "pveReward", "notice": {"playerId": player.id, "enemyName": enemy_name, "elite": false,
		"revealAfterEventId": reveal_id, "rewards": rewards}}
	var connectors := {"battle": "并获得", "boss": "并获得", "elite": "并因击败精英额外获得",
		"affix": "并因击败词条敌人额外获得", "blessing": "并因战争财阀额外获得"}
	var describe := func(public_view: bool) -> String:
		var parts := PackedStringArray()
		for i in rewards.size():
			var reward_item: Dictionary = rewards[i]
			var label: String = reward_item.publicName if public_view else reward_item.name
			parts.append(label if i == 0 else str(connectors[reward_item.source]) + label)
		return "，".join(parts)
	var line := "%s击败%s，获得%s。"
	var full_what: String = describe.call(false)
	var public_what: String = describe.call(true)
	var secret := {}
	if full_what != public_what:
		secret = {"owner": player.id, "publicText": line % [player.name, enemy_name, public_what]}
	State.add_history(state, line % [player.name, enemy_name, full_what], secret, data.limits.history)
	return true


static func _equip(state: Dictionary, player: Dictionary, item: Dictionary, info: Dictionary, data: Dictionary) -> bool:
	var used := 0
	for owned: Dictionary in player.equipment:
		used += int(data.equipment[owned.kind].category == info.category)
	if not info.get("effects", {}).is_empty():
		return Handlers.reject_effects(state, info.effects, data)
	if used >= data.slots[info.category]:
		return false
	player.equipment.append(item)
	var hp_bonus := 0
	for modifier: Dictionary in info.modifiers:
		if modifier.type == "maxHp":
			hp_bonus += int(modifier.value)
	if hp_bonus != 0:
		var hp: int = player.hp
		var maximum: int = player.maxHp
		player.maxHp += hp_bonus
		player.hp = mini(player.maxHp, hp + hp_bonus)
		State.emit(state, {"type": "maxHpChanged", "playerId": player.id, "from": maximum, "to": player.maxHp})
		if hp != player.hp:
			State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": hp, "to": player.hp,
				"maxHp": player.maxHp, "reason": "equipment"})
	return true
