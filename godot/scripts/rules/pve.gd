extends RefCounted

const State = preload("res://scripts/rules/state.gd")
const Random = preload("res://scripts/rules/random.gd")
const Selectors = preload("res://scripts/rules/selectors.gd")
const BoardMap = preload("res://scripts/rules/map.gd")
const Weighted = preload("res://scripts/rules/content/weighted.gd")
const Rarity = preload("res://scripts/rules/content/rarity.gd")
const Handlers = preload("res://scripts/rules/handlers.gd")
const BattleRound = preload("res://scripts/rules/battle_round.gd")
const Stages = preload("res://scripts/rules/stages.gd")
const Blessings = preload("res://scripts/rules/blessings.gd")
const Economy = preload("res://scripts/rules/economy.gd")


static func encounter(state: Dictionary, player: Dictionary, tile: Dictionary, data: Dictionary) -> bool:
	if tile.type == "boss":
		return start_battle(state, player, "boss", tile.enemyId, data)
	var is_elite: bool = tile.type == "elite"
	var pools: Dictionary = data.pools.regions[tile.region]
	var kind := Weighted.pick_weighted(state, pools.elite if is_elite else pools.roaming)
	var affix := ""
	if not is_elite and State.next_random(state) < float(data.pools.affixChance):
		affix = Rarity.pick_by_rarity(state, data.pools.affixes, data.affixes,
			data.rarity.order, data.rarity.tiers[data.rarity.defaultTier])
	return start_battle(state, player, "pve", kind, data, {"stageId": tile.region, "tileIndex": tile.id}, affix)


static func start_battle(state: Dictionary, player: Dictionary, battle_kind: String, enemy_id: String,
		data: Dictionary, context: Dictionary = {}, affix: String = "") -> bool:
	var opponent := {"enemyId": enemy_id}
	if not affix.is_empty():
		opponent.enemyAffix = affix
	var battle := opponent.merged(context)
	battle.kind = battle_kind
	if not _supports_opponents(state, player, battle, data):
		return false
	var enemy: Dictionary = data.enemies[enemy_id]
	var stats := Selectors.enemy_stats(battle, data)
	State.emit(state, opponent.merged({"type": "battleStarted", "battleKind": battle_kind, "aPlayerId": player.id}))
	var initiative_a := 0
	var initiative_b := 0
	while initiative_a == initiative_b:
		initiative_a = State.roll_die(state, maxi(2, int(data.limits.baseDie) + Selectors.bonus(player, "dieSides", "initiative", data)))
		initiative_b = _initiative(state, enemy.get("initiative", {}), data.limits.baseDie)
	var attacker := "a" if initiative_a > initiative_b else "b"
	var first_name: String = player.name if attacker == "a" else stats.name
	battle.merge({
		"aPlayerId": player.id,
		"hpA": player.hp, "hpB": stats.maxHp, "attacker": attacker,
		"initiativeA": initiative_a, "initiativeB": initiative_b, "round": 1,
		"log": ["先攻 %d : %d，%s先攻。" % [initiative_a, initiative_b, first_name]],
		"scrollsUsedA": 0, "scrollsUsedB": 0, "enemyAttacksPerformed": 0, "nextPlayerAttackPenalty": 0,
		"choiceA": {"status": "pending"}, "choiceB": {"status": "declined"},
	})
	state.phase = {"kind": "battle", "battle": battle}
	State.emit(state, {"type": "initiativeRolled", "rollA": initiative_a, "rollB": initiative_b, "firstAttacker": attacker})
	if not BattleRound.new(state, data).apply_equipment_battle_start():
		return false
	State.add_history(state, "%s与%s进入战斗！" % [player.name, stats.name], {}, data.limits.history)
	return true


static func _supports_opponents(state: Dictionary, player: Dictionary, battle: Dictionary, data: Dictionary) -> bool:
	var enemy: Dictionary = data.enemies.get(battle.get("enemyId", ""), {})
	if battle.get("kind") not in ["pve", "boss"] or enemy.is_empty():
		return Handlers.reject(state, Handlers.Registry.rejection("Unsupported battle opponent"))
	var sources := [enemy.get("effects", {})]
	if battle.has("enemyAffix"):
		if not data.affixes.has(battle.enemyAffix):
			return Handlers.reject(state, Handlers.Registry.rejection("Unknown enemy affix: " + str(battle.enemyAffix)))
		sources.append(data.affixes[battle.enemyAffix].get("effects", {}))
	for source: Dictionary in sources:
		for timing: String in source:
			var id: String = source[timing].handler
			var binding := Handlers.registry.lookup(id, data)
			if not binding.ok:
				return Handlers.reject(state, binding)
			if timing not in ["beforeRoll", "afterRoll", "beforeDamage", "afterAttack"]:
				return Handlers.reject(state, Handlers.Registry.rejection("Unsupported enemy timing: " + timing, id))
	for item: Dictionary in player.equipment:
		if not Handlers.supports_equipment_effects(state, data.equipment[item.kind].get("effects", {}), data):
			return false
	return true


static func _initiative(state: Dictionary, spec: Dictionary, base_die: int) -> int:
	match spec.get("type"):
		"fixed": return spec.value
		"range": return int(spec.min) + Random.index(state, int(spec.max) - int(spec.min) + 1)
		_: return State.roll_die(state, base_die)


static func submit_scroll_choice(state: Dictionary, side: Variant, cards: Variant, data: Dictionary) -> bool:
	if state.phase.kind != "battle" or side != "a" or cards is not Array:
		return false
	var battle: Dictionary = state.phase.battle
	if battle.kind == "pvp":
		return Handlers.reject(state, Handlers.Registry.rejection("Unsupported PvP battle"))
	if battle.choiceA.status != "pending":
		return false
	if cards.is_empty():
		battle.choiceA = {"status": "declined"}
	else:
		var player: Dictionary = state.players[battle.aPlayerId]
		var timing := "beforeAttackRoll" if battle.attacker == "a" else "beforeDefenseRoll"
		var rejections := {}
		var playable := Selectors.playable_scrolls(player, timing, battle, data, rejections)
		var seen := {}
		for id: Variant in cards:
			if id is not String or seen.has(id):
				return false
			if rejections.has(id):
				return Handlers.reject(state, rejections[id])
			if id not in playable:
				return false
			seen[id] = true
		battle.choiceA = {"status": "chosen", "instanceIds": cards.duplicate()}
	return resolve_round(state, data)


static func resolve_round(state: Dictionary, data: Dictionary) -> bool:
	var battle: Dictionary = state.phase.battle
	var player: Dictionary = state.players[battle.aPlayerId]
	if not _supports_opponents(state, player, battle, data):
		return false
	var combat := BattleRound.new(state, data)
	if not combat.resolve():
		return false
	if combat.winner.is_empty():
		return true
	return finish_battle(state, player, battle, combat.winner, combat.names.b, data)


static func finish_battle(state: Dictionary, player: Dictionary, battle: Dictionary, winner: String, enemy_name: String, data: Dictionary) -> bool:
	if winner == "a" and battle.kind == "boss":
		var next_phase := "gameOver"
		for i in range(state.map.regions.size() - 1):
			if state.map.regions[i].id == battle.get("stageId"):
				next_phase = "statGrowth"
				break
		return Handlers.reject(state, Handlers.Registry.rejection("Unsupported boss victory: " + next_phase))
	for participant: Dictionary in state.players.values():
		participant.scrolls = participant.scrolls.filter(func(card: Dictionary) -> bool: return not card.get("temporary", false))
		for item: Dictionary in participant.equipment:
			item.erase("battleMemo")
	State.emit(state, {"type": "battleEnded", "battleKind": battle.kind, "winnerSide": winner,
		"outcome": "playerWon" if winner == "a" else "playerLost"})
	if winner == "a":
		return _reward(state, player, battle, enemy_name, data)
	_recover(state, player, data)
	return true


static func _recover(state: Dictionary, player: Dictionary, data: Dictionary) -> void:
	var from: int = player.position
	var before: int = player.hp
	player.hp = ceili(float(player.maxHp) / float(data.limits.defeatDivisor))
	var in_place := Blessings.respawns_in_place_on_defeat(player, data)
	if not in_place:
		player.position = BoardMap.region_for_position(state.map, from).entryIndex
	State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": before, "to": player.hp,
		"maxHp": player.maxHp, "reason": "defeatRecovery"})
	if not in_place:
		State.emit(state, {"type": "playerRetreated", "playerId": player.id, "from": from, "to": player.position})
	state.phase = {"kind": "turnComplete"}
	var line := "%s战败，不屈意志生效，原地恢复至半血。" if in_place else "%s战败，恢复至半血并退回阶段营地。"
	State.add_history(state, line % player.name, {}, data.limits.history)


static func _grant_item(state: Dictionary, player: Dictionary, resource: String, tier: String, source: String, data: Dictionary) -> Dictionary:
	var is_scroll := resource == "scroll"
	var table: Dictionary = data.scrolls if is_scroll else data.equipment
	var pool: Array = data.pools.scrolls if is_scroll else data.pools.equipment
	var kind := Rarity.pick_by_rarity(state, pool, table, data.rarity.order, data.rarity.tiers[tier])
	var item := {"instanceId": State.make_instance_id(state, resource), "kind": kind}
	if is_scroll:
		player.scrolls.append(item)
		State.emit(state, item.merged({"type": "scrollGranted", "playerId": player.id}))
	elif not _equip(state, player, item, table[kind], data):
		return {}
	var title: String = table[kind].name
	return {"source": source, "resourceType": resource, "name": title, "publicName": "一张卷轴" if is_scroll else title}


static func _gold_reward(coins: int, source: String) -> Dictionary:
	var label := "%d 金币" % coins
	return {"source": source, "resourceType": "gold", "name": label, "publicName": label}


static func _reward(state: Dictionary, player: Dictionary, battle: Dictionary, enemy_name: String, data: Dictionary) -> bool:
	var elite := Selectors.battle_has_elite_enemy(battle, data)
	if elite and battle.has("stageId"):
		for region: Dictionary in state.map.regions:
			if region.id == battle.stageId:
				var was_unlocked := Stages.stage_boss_unlocked(player, region)
				Stages.record_elite_victory(player, region.id)
				if not was_unlocked and Stages.stage_boss_unlocked(player, region):
					State.add_history(state, "%s已满足%s的首领挑战条件！" % [player.name, region.name], {}, data.limits.history)
				break
	var reveal_id: int = state.lastEvents.back().id
	var tiers: Dictionary = data.rarity.sources
	var bonus_scroll := {}
	var main: Dictionary
	if elite:
		bonus_scroll = _grant_item(state, player, "scroll", tiers.battleScroll, "elite", data)
		main = _grant_item(state, player, "equipment", tiers.eliteEquipment, "battle", data)
	elif State.roll_die(state, data.limits.resourceDie) == data.limits.scrollFace:
		main = _grant_item(state, player, "scroll", tiers.battleScroll, "battle", data)
	else:
		main = _grant_item(state, player, "equipment", tiers.ordinaryEquipment, "battle", data)
	if main.is_empty():
		return false
	var base_gold := Economy.grant_gold(state, player, data.economy.pveGold, "pveReward", data)
	var rewards := [main, _gold_reward(base_gold, "battle")]
	if elite:
		rewards.append(bonus_scroll)
		var elite_gold := Economy.grant_gold(state, player, data.economy.eliteBonusGold, "pveReward", data)
		if elite_gold > 0:
			rewards.append(_gold_reward(elite_gold, "elite"))
	if battle.has("enemyAffix"):
		var affix_gold := Economy.grant_gold(state, player, data.economy.affixBonusGold, "pveReward", data)
		if affix_gold > 0:
			rewards.append(_gold_reward(affix_gold, "affix"))
	for i in Blessings.bonus_pve_victory_scrolls(player, data):
		rewards.append(_grant_item(state, player, "scroll", tiers.battleScroll, "blessing", data))
	state.phase = {"kind": "pveReward", "notice": {"playerId": player.id, "enemyName": enemy_name, "elite": elite,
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
	if used >= data.slots[info.category]:
		return Handlers.reject(state, Handlers.Registry.rejection("Unsupported equipment replacement: " + str(info.category)))
	var effects: Dictionary = info.get("effects", {})
	if not Handlers.supports_equipment_effects(state, effects, data):
		return false
	State.emit(state, item.merged({"type": "equipmentGranted", "playerId": player.id}))
	player.equipment.append(item)
	if effects.has("onEquip"):
		var result := Handlers.dispatch_effect(effects.onEquip, {"state": state, "player": player, "item": item}, data)
		if not result.ok:
			return Handlers.reject(state, result)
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
