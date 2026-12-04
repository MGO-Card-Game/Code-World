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
	var has_affix := State.next_random(state) < float(data.pools.affixChance)
	if not enemy.get("effects", {}).is_empty():
		return Handlers.reject_effects(state, enemy.effects, data)
	if has_affix:
		return Handlers.reject(state, Handlers.Registry.rejection("Unsupported enemy affix"))
	State.emit(state, {"type": "battleStarted", "battleKind": "pve", "aPlayerId": player.id, "enemyId": kind})
	var initiative_a := 0
	var initiative_b := 0
	while initiative_a == initiative_b:
		initiative_a = State.roll_die(state, maxi(2, int(data.limits.baseDie) + Selectors.bonus(player, "dieSides", "initiative", data)))
		initiative_b = _initiative(state, enemy.get("initiative", {}), data.limits.baseDie)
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
	State.add_history(state, "%s与%s进入战斗！" % [player.name, enemy.name], {}, data.limits.history)
	return true


static func _initiative(state: Dictionary, spec: Dictionary, base_die: int) -> int:
	match spec.get("type"):
		"fixed": return spec.value
		"range": return int(spec.min) + Random.index(state, int(spec.max) - int(spec.min) + 1)
		_: return State.roll_die(state, base_die)


static func _roll(state: Dictionary, side: String, stat: String, player: Dictionary, enemy: Dictionary, data: Dictionary) -> int:
	var sides: int = enemy[stat + "Sides"]
	var count: int = enemy[stat + "Dice"]
	var base: int = enemy[stat]
	if side == "a":
		sides = maxi(2, int(data.limits.baseDie) + Selectors.bonus(player, "dieSides", stat, data))
		count = maxi(1, 1 + Selectors.bonus(player, "diceCount", stat, data))
		base = Selectors.derived(player, data)[stat]
	var dice := []
	var sum := 0
	for i in count:
		var face := State.roll_die(state, sides)
		dice.append(face)
		sum += face
	State.emit(state, {"type": stat + "Rolled", "side": side, "dice": dice, "die": sum,
		"sides": sides, "base": base, "flatBonus": 0, "total": base + sum})
	return base + sum


static func resolve_round(state: Dictionary, data: Dictionary) -> bool:
	var battle: Dictionary = state.phase.battle
	var player: Dictionary = state.players[battle.aPlayerId]
	var enemy: Dictionary = data.enemies[battle.enemyId]
	if not enemy.get("effects", {}).is_empty():
		return Handlers.reject_effects(state, enemy.effects, data)
	var attacker: String = battle.attacker
	var defender := "b" if attacker == "a" else "a"
	var names := {"a": player.name, "b": enemy.name}
	var attack := _roll(state, attacker, "attack", player, enemy, data)
	var defense := _roll(state, defender, "defense", player, enemy, data)
	var damage := maxi(0, attack - defense)
	var hp_key := "hp" + defender.to_upper()
	var before: int = battle[hp_key]
	battle[hp_key] = maxi(0, before - damage)
	player.hp = battle.hpA
	State.emit(state, {"type": "battleDamage", "targetSide": defender, "amount": damage,
		"hpBefore": before, "hpAfter": battle[hp_key], "hpMax": player.maxHp if defender == "a" else enemy.maxHp})
	battle.log.push_front("%s 攻击 %d 对 防御 %d，%s受到 %d 点伤害。" % [names[attacker], attack, defense, names[defender], damage])
	if battle.log.size() > data.limits.battleLog:
		battle.log.pop_back()
	if battle[hp_key] == 0:
		State.emit(state, {"type": "battleEnded", "battleKind": "pve", "winnerSide": attacker,
			"outcome": "playerWon" if attacker == "a" else "playerLost"})
		if attacker == "a":
			return _reward(state, player, enemy.name, data)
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


static func _reward(state: Dictionary, player: Dictionary, enemy_name: String, data: Dictionary) -> bool:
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
	state.phase = {"kind": "pveReward", "notice": {"playerId": player.id, "enemyName": enemy_name, "elite": false,
		"revealAfterEventId": reveal_id, "rewards": [
			{"source": "battle", "resourceType": resource, "name": name, "publicName": visible_name},
			{"source": "battle", "resourceType": "gold", "name": gold_name, "publicName": gold_name},
		]}}
	var line := "%s击败%s，获得%s，并获得%s。"
	var secret := {}
	if is_scroll:
		secret = {"owner": player.id, "publicText": line % [player.name, enemy_name, visible_name, gold_name]}
	State.add_history(state, line % [player.name, enemy_name, name, gold_name], secret, data.limits.history)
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
