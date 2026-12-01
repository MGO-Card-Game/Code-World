extends RefCounted

const State = preload("res://scripts/rules/game_state.gd")
const Random = preload("res://scripts/rules/random.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")


static func encounter(state: Dictionary, player: Dictionary, tile: Dictionary) -> bool:
	var rules: Dictionary = Catalog.load_catalog().localRules
	var kind := Random.weighted(state, rules.roamingPools[tile.region])
	var enemy := Catalog.enemy_info(kind)
	# Affixes and scripted enemy abilities belong to the next slice. The host
	# discards this draft if an encounter needs one of those rules.
	if Random.unit(state) < rules.affixChance or enemy.hasRuleHooks:
		return false
	State.emit(state, {"type": "battleStarted", "battleKind": "pve", "aPlayerId": player.id, "enemyId": kind})
	var initiative_a := 0
	var initiative_b := 0
	while initiative_a == initiative_b:
		initiative_a = Random.die(state, maxi(2, 6 + State.bonus(player, "dieSides", "initiative")))
		initiative_b = _initiative(state, enemy.get("initiative", {}))
	var attacker := "a" if initiative_a > initiative_b else "b"
	var first_name: String = player.name if attacker == "a" else enemy.name
	var battle := {
		"kind": "pve", "aPlayerId": player.id, "enemyId": kind, "stageId": tile.region, "tileIndex": tile.id,
		"hpA": player.hp, "hpB": enemy.maxHp, "attacker": attacker,
		"initiativeA": initiative_a, "initiativeB": initiative_b, "round": 1,
		"log": ["先攻 %d : %d，%s先攻。" % [initiative_a, initiative_b, first_name]],
		"scrollsUsedA": 0, "scrollsUsedB": 0, "enemyAttacksPerformed": 0, "nextPlayerAttackPenalty": 0,
		"choiceA": {"status": "pending"}, "choiceB": {"status": "declined"},
	}
	state.phase = {"kind": "battle", "battle": battle}
	State.emit(state, {"type": "initiativeRolled", "rollA": initiative_a, "rollB": initiative_b, "firstAttacker": attacker})
	State.narrate(state, "%s与%s进入战斗！" % [player.name, enemy.name])
	return true


static func _initiative(state: Dictionary, spec: Dictionary) -> int:
	match spec.get("type"):
		"fixed": return spec.value
		"range": return int(spec.min) + Random.index(state, int(spec.max) - int(spec.min) + 1)
		_: return Random.die(state)


static func _roll(state: Dictionary, side: String, stat: String, player: Dictionary, enemy: Dictionary) -> int:
	var sides: int = enemy[stat + "Sides"]
	var count: int = enemy[stat + "Dice"]
	var base: int = enemy[stat]
	if side == "a":
		sides = maxi(2, 6 + State.bonus(player, "dieSides", stat))
		count = maxi(1, 1 + State.bonus(player, "diceCount", stat))
		base = State.derived(player)[stat]
	var dice := []
	var sum := 0
	for i in count:
		var face := Random.die(state, sides)
		dice.append(face)
		sum += face
	State.emit(state, {"type": stat + "Rolled", "side": side, "dice": dice, "die": sum,
		"sides": sides, "base": base, "flatBonus": 0, "total": base + sum})
	return base + sum


static func resolve_round(state: Dictionary) -> bool:
	var battle: Dictionary = state.phase.battle
	var player: Dictionary = state.players[battle.aPlayerId]
	var enemy := Catalog.enemy_info(battle.enemyId)
	var attacker: String = battle.attacker
	var defender := "b" if attacker == "a" else "a"
	var names := {"a": player.name, "b": enemy.name}
	var attack := _roll(state, attacker, "attack", player, enemy)
	var defense := _roll(state, defender, "defense", player, enemy)
	var damage := maxi(0, attack - defense)
	var hp_key := "hp" + defender.to_upper()
	var before: int = battle[hp_key]
	battle[hp_key] = maxi(0, before - damage)
	player.hp = battle.hpA
	State.emit(state, {"type": "battleDamage", "targetSide": defender, "amount": damage,
		"hpBefore": before, "hpAfter": battle[hp_key], "hpMax": player.maxHp if defender == "a" else enemy.maxHp})
	battle.log.push_front("%s 攻击 %d 对 防御 %d，%s受到 %d 点伤害。" % [names[attacker], attack, defense, names[defender], damage])
	if battle.log.size() > 8:
		battle.log.pop_back()
	if battle[hp_key] == 0:
		State.emit(state, {"type": "battleEnded", "battleKind": "pve", "winnerSide": attacker,
			"outcome": "playerWon" if attacker == "a" else "playerLost"})
		if attacker == "a":
			return _reward(state, player, enemy.name)
		_recover(state, player)
		return true
	if attacker == "b":
		battle.enemyAttacksPerformed += 1
	battle.attacker = defender
	battle.round += 1
	State.emit(state, {"type": "battleRoundAdvanced", "round": battle.round, "attacker": defender,
		"fromRound": battle.round - 1, "fromAttacker": attacker})
	state.message = {"text": "战斗第 %d 轮：轮到%s攻击。" % [battle.round, names[defender]]}
	return true


static func _recover(state: Dictionary, player: Dictionary) -> void:
	var from: int = player.position
	var before: int = player.hp
	player.hp = ceili(float(player.maxHp) / 2)
	player.position = State.region_at(state.map, from).entryIndex
	State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": before, "to": player.hp,
		"maxHp": player.maxHp, "reason": "defeatRecovery"})
	State.emit(state, {"type": "playerRetreated", "playerId": player.id, "from": from, "to": player.position})
	state.phase = {"kind": "turnComplete"}
	State.narrate(state, "%s战败，恢复至半血并退回阶段营地。" % player.name)


static func _reward(state: Dictionary, player: Dictionary, enemy_name: String) -> bool:
	var catalog := Catalog.load_catalog()
	var rules: Dictionary = catalog.localRules
	var reveal_id: int = state.lastEvents.back().id
	var is_scroll := Random.die(state, 2) == 1
	var resource := "scroll" if is_scroll else "equipment"
	var table: Dictionary = catalog.scrolls if is_scroll else catalog.equipment
	var kind := Random.draw_item(state, rules[resource + "Pool"], table, catalog.rarities, rules[resource + "Weights"])
	var item := {"instanceId": "%s-%d" % [resource, state.nextInstanceId], "kind": kind}
	state.nextInstanceId += 1
	State.emit(state, item.merged({"type": resource + "Granted", "playerId": player.id}))
	if is_scroll:
		player.scrolls.append(item)
	elif not _equip(state, player, item, table[kind]):
		return false
	var coins: int = rules.pveGold
	var before: int = player.gold
	player.gold += coins
	State.emit(state, {"type": "goldChanged", "playerId": player.id, "from": before, "to": player.gold, "reason": "pveReward"})
	var name: String = table[kind].name
	var visible_name := "一张卷轴" if is_scroll else name
	var gold_name := "%d 金币" % coins
	state.phase = {"kind": "pveReward", "notice": {"playerId": player.id, "enemyName": enemy_name, "elite": false,
		"revealAfterEventId": reveal_id, "rewards": [
			{"source": "battle", "resourceType": resource, "name": name, "publicName": visible_name},
			{"source": "battle", "resourceType": "gold", "name": gold_name, "publicName": gold_name},
		]}}
	var line := "%s击败%s，获得%s，并获得%s。"
	var secret := {}
	if is_scroll:
		secret = {"owner": player.id, "publicText": line % [player.name, enemy_name, visible_name, gold_name]}
	State.narrate(state, line % [player.name, enemy_name, name, gold_name], secret)
	return true


static func _equip(state: Dictionary, player: Dictionary, item: Dictionary, info: Dictionary) -> bool:
	var used := 0
	for owned: Dictionary in player.equipment:
		used += int(Catalog.equipment_info(owned.kind).category == info.category)
	if info.hasRuleHooks or used >= Catalog.load_catalog().equipmentCategories.slotLimits[info.category]:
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
