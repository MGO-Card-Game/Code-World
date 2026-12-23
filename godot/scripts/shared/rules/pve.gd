extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const Random = preload("res://scripts/shared/rules/random.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const BoardMap = preload("res://scripts/shared/rules/map.gd")
const Weighted = preload("res://scripts/shared/rules/content/weighted.gd")
const Rarity = preload("res://scripts/shared/rules/content/rarity.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const BattleRound = preload("res://scripts/shared/rules/battle_round.gd")
const Stages = preload("res://scripts/shared/rules/stages.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const PvpPenalty = preload("res://scripts/shared/rules/pvp_penalty.gd")


static func encounter(state: Dictionary, player: Dictionary, tile: Dictionary, data: Dictionary) -> bool:
	if tile.type == "boss":
		return start_battle(state, player, "boss", tile.enemyId, data, {"stageId": tile.get("region", "")})
	var is_elite: bool = tile.type == "elite"
	var pools: Dictionary = data.pools.regions[tile.region]
	var kind := Weighted.pick_weighted(state, pools.elite if is_elite else pools.roaming)
	var affix_chance: float = data.pools.eliteAffixChance if is_elite else data.pools.affixChance
	var affix := ""
	if State.next_random(state) < affix_chance:
		affix = Rarity.pick_by_rarity(state, data.pools.affixes, data.affixes,
			data.rarity.order, data.rarity.tiers[data.rarity.defaultTier])
	return start_battle(state, player, "pve", kind, data, {"stageId": tile.region, "tileIndex": tile.id}, affix)


static func start_battle(state: Dictionary, player: Dictionary, battle_kind: String, opponent_id: String,
		data: Dictionary, context: Dictionary = {}, affix: String = "") -> bool:
	var pvp := battle_kind == "pvp"
	var opponent := {"bPlayerId": opponent_id} if pvp else {"enemyId": opponent_id}
	if not affix.is_empty():
		opponent.enemyAffix = affix
	var battle := opponent.merged(context)
	battle.kind = battle_kind
	if not _supports_opponents(state, player, battle, data):
		return false
	var other: Dictionary = state.players[opponent_id] if pvp else Selectors.enemy_stats(battle, data)
	State.emit(state, opponent.merged({"type": "battleStarted", "battleKind": battle_kind, "aPlayerId": player.id}))
	var opening := _resolve_initiative(state, player, other, battle, data)
	battle.merge({
		"aPlayerId": player.id,
		"hpA": player.hp, "hpB": other.hp if pvp else other.maxHp, "attacker": opening.firstAttacker,
		"round": 1,
		"scrollsUsedA": 0, "scrollsUsedB": 0, "enemyAttacksPerformed": 0, "nextPlayerAttackPenalty": 0,
		"choiceA": {"status": "pending"}, "choiceB": {"status": "pending" if pvp else "declined"},
	})
	state.phase = {"kind": "battle", "battle": battle}
	State.emit(state, opening)
	if not BattleRound.new(state, data).start_battle():
		return false
	State.add_history(state, "%s与%s进入战斗！" % [player.name, other.name], {}, data.limits.history)
	return true


## 只有一方拥有先手赐福时直接决定首攻，不消耗随机数。双方都有时恢复正常比点。
static func _resolve_initiative(state: Dictionary, player: Dictionary, other: Dictionary, battle: Dictionary, data: Dictionary) -> Dictionary:
	var pvp: bool = battle.kind == "pvp"
	var first_a := Blessings.guaranteed_initiative(player, data)
	var first_b := pvp and Blessings.guaranteed_initiative(other, data)
	if first_a != first_b:
		var name: String = player.name if first_a else other.name
		var note := "%s凭「逐风者」取得先攻。" % name
		battle.log = [note]
		return {"type": "initiativeGranted", "firstAttacker": "a" if first_a else "b", "note": note}
	var a := 0
	var b := 0
	while a == b:
		a = _player_initiative(state, player, data)
		if pvp:
			b = _player_initiative(state, other, data)
		else:
			b = _initiative(state, data.enemies[battle.enemyId].get("initiative", {}), data.limits.baseDie)
	battle.initiativeA = a
	battle.initiativeB = b
	battle.log = ["先攻 %d : %d，%s先攻。" % [a, b, player.name if a > b else other.name]]
	return {"type": "initiativeRolled", "rollA": a, "rollB": b, "firstAttacker": "a" if a > b else "b"}


static func _supports_opponents(state: Dictionary, player: Dictionary, battle: Dictionary, data: Dictionary) -> bool:
	var participants := [player]
	var sources := []
	if battle.kind == "pvp":
		var other: Dictionary = state.players.get(battle.get("bPlayerId"), {})
		if other.is_empty() or other.id == player.id:
			return Handlers.reject(state, Handlers.Registry.rejection("Invalid PvP opponent"))
		participants.append(other)
	else:
		var enemy: Dictionary = data.enemies.get(battle.get("enemyId", ""), {})
		if battle.kind not in ["pve", "boss"] or enemy.is_empty():
			return Handlers.reject(state, Handlers.Registry.rejection("Unsupported battle opponent"))
		sources.append(enemy.get("effects", {}))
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
	for participant: Dictionary in participants:
		for item: Dictionary in participant.equipment:
			if not Handlers.supports_equipment_effects(state, data.equipment[item.kind].get("effects", {}), data):
				return false
	return true


static func _player_initiative(state: Dictionary, player: Dictionary, data: Dictionary) -> int:
	return State.roll_die(state, maxi(2, int(data.limits.baseDie) + Selectors.bonus(player, "dieSides", "initiative", data)))


static func _initiative(state: Dictionary, spec: Dictionary, base_die: int) -> int:
	match spec.get("type"):
		"fixed": return spec.value
		"range": return int(spec.min) + Random.index(state, int(spec.max) - int(spec.min) + 1)
		_: return State.roll_die(state, base_die)


static func submit_scroll_choice(state: Dictionary, side: Variant, cards: Variant, data: Dictionary) -> bool:
	if state.phase.kind != "battle" or side not in ["a", "b"] or cards is not Array:
		return false
	var battle: Dictionary = state.phase.battle
	var key: String = "choice" + side.to_upper()
	var player: Dictionary = state.players.get(battle.get(side + "PlayerId"), {})
	if player.is_empty() or battle[key].status != "pending":
		return false
	if cards.is_empty():
		battle[key] = {"status": "declined"}
	else:
		var timing := "beforeAttackRoll" if battle.attacker == side else "beforeDefenseRoll"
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
		battle[key] = {"status": "chosen", "instanceIds": cards.duplicate()}
	if battle.choiceA.status == "pending" or battle.choiceB.status == "pending":
		return true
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
	for participant: Dictionary in state.players.values():
		participant.scrolls = participant.scrolls.filter(func(card: Dictionary) -> bool: return not card.get("temporary", false))
		for item: Dictionary in participant.equipment:
			item.erase("battleMemo")
	if battle.kind == "pvp":
		State.emit(state, {"type": "battleEnded", "battleKind": "pvp", "winnerSide": winner, "outcome": "pvpDecided"})
		return PvpPenalty.finish_pvp(state, battle, winner, data)
	State.emit(state, {"type": "battleEnded", "battleKind": battle.kind, "winnerSide": winner,
		"outcome": "playerWon" if winner == "a" else "playerLost"})
	if winner == "a":
		if battle.kind == "boss":
			return _boss_victory(state, player, battle, enemy_name, data)
		# 同归于尽获胜后以 1 点生命继续探索。首领战沿用过关休整或终局结算。
		if player.hp == 0 and battle.get("hpB") == 0:
			player.hp = 1
			State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": 0, "to": player.hp,
				"maxHp": player.maxHp, "reason": "mutualVictory"})
		return _reward(state, player, battle, enemy_name, data)
	_recover(state, player, data)
	return true


static func _boss_victory(state: Dictionary, player: Dictionary, battle: Dictionary, enemy_name: String, data: Dictionary) -> bool:
	var stage_id: String = battle.get("stageId", "")
	var following := Stages.next_stage(state.map, stage_id)
	if not stage_id.is_empty():
		Stages.record_boss_defeat(player, stage_id)
	var stage := Economy.stage_rewards(stage_id, data)
	if following.is_empty():
		state.phase = {"kind": "gameOver", "winnerId": player.id}
		var final_rewards := _blessing_rewards(state, player, stage.battleScroll, data)
		if not final_rewards.is_empty():
			state.phase.rewards = final_rewards
			_announce_rewards(state, final_rewards, "%s因战争财阀额外获得" % player.name, data)
		State.emit(state, {"type": "gameOver", "winnerId": player.id})
		State.add_history(state, "%s击败峰顶巨龙，夺得登峰之冠！" % player.name, {}, data.limits.history)
		return true
	var region: Dictionary = state.map.regions[Stages.stage_index(state.map, stage_id)]
	var origin: int = player.position
	player.position = following.entryIndex
	State.emit(state, {"type": "playerMoved", "playerId": player.id, "from": origin, "to": player.position})
	State.add_history(state, "%s击败%s，进入%s！" % [player.name, enemy_name, following.name], {}, data.limits.history)
	Stages.rest_at_stage_camp(state, player, following, data)
	var reveal_id: int = state.lastEvents.back().id
	var gold := Economy.grant_gold(state, player, stage.bossGold, "pveReward", data)
	var scroll := Resources.grant_scroll(state, player, data)
	var kind := Resources.pick_equipment(state, data, data.rarity.sources.bossEquipment, region.get("bossEquipmentFloor", ""))
	var gear := Resources.grant_equipment(state, player, data, kind)
	if gear.is_empty():
		return false
	var rewards := [_gold_reward(gold, "boss"), Resources.notice_item(scroll, "boss"), Resources.notice_item(gear, "boss")]
	rewards.append_array(_blessing_rewards(state, player, stage.battleScroll, data))
	present_reward_notice(state, {"playerId": player.id, "enemyName": enemy_name, "elite": false, "rewards": rewards,
		"statGrowth": true, "revealAfterEventId": reveal_id}, gear)
	_announce_rewards(state, rewards, "%s在%s清点首领的战利品，获得" % [player.name, following.name], data)
	return true


static func _recover(state: Dictionary, player: Dictionary, data: Dictionary) -> void:
	var from: int = player.position
	var before: int = player.hp
	var in_place := Blessings.respawns_in_place_on_defeat(player, data)
	player.hp = player.maxHp if in_place else ceili(float(player.maxHp) / float(data.limits.defeatDivisor))
	if not in_place:
		player.position = BoardMap.region_for_position(state.map, from).entryIndex
	State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": before, "to": player.hp,
		"maxHp": player.maxHp, "reason": "defeatRecovery"})
	if not in_place:
		State.emit(state, {"type": "playerRetreated", "playerId": player.id, "from": from, "to": player.position})
	state.phase = {"kind": "turnComplete"}
	var line := "%s战败，不屈意志生效，原地满血复活。" if in_place else "%s战败，恢复至半血并退回阶段营地。"
	State.add_history(state, line % player.name, {}, data.limits.history)


static func _gold_reward(coins: int, source: String) -> Dictionary:
	var label := "%d 金币" % coins
	return {"source": source, "resourceType": "gold", "name": label}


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
	var stage := Economy.stage_rewards(battle.get("stageId", ""), data)
	var bonus_scroll := {}
	var main: Dictionary
	if elite:
		bonus_scroll = Resources.grant_scroll(state, player, data, "", stage.battleScroll)
		main = Resources.grant_equipment(state, player, data, Resources.pick_equipment(state, data, stage.eliteEquipment))
	else:
		var tier: String = stage.affixEquipment if battle.has("enemyAffix") else stage.ordinaryEquipment
		main = Resources.grant_random_resource_reward(state, player, data, tier, {"kind": "turnComplete"}, stage.battleScroll)
	if main.is_empty():
		return false
	var base_gold := Economy.grant_gold(state, player, stage.pveGold, "pveReward", data)
	var rewards := [Resources.notice_item(main, "battle"), _gold_reward(base_gold, "battle")]
	if elite:
		rewards.append(Resources.notice_item(bonus_scroll, "elite"))
		var elite_gold := Economy.grant_gold(state, player, stage.eliteBonusGold, "pveReward", data)
		if elite_gold > 0:
			rewards.append(_gold_reward(elite_gold, "elite"))
	if battle.has("enemyAffix"):
		var affix_gold := Economy.grant_gold(state, player, stage.affixBonusGold, "pveReward", data)
		if affix_gold > 0:
			rewards.append(_gold_reward(affix_gold, "affix"))
	rewards.append_array(_blessing_rewards(state, player, stage.battleScroll, data))
	present_reward_notice(state, {"playerId": player.id, "enemyName": enemy_name, "elite": elite,
		"revealAfterEventId": reveal_id, "rewards": rewards}, main)
	_announce_rewards(state, rewards, "%s击败%s，获得" % [player.name, enemy_name], data)
	return true


static func _blessing_rewards(state: Dictionary, player: Dictionary, tier: String, data: Dictionary) -> Array:
	var rewards := []
	for i in Blessings.bonus_pve_victory_scrolls(player, data):
		rewards.append(Resources.notice_item(Resources.grant_scroll(state, player, data, "", tier), "blessing"))
	return rewards


static func present_reward_notice(state: Dictionary, notice: Dictionary, reward: Dictionary) -> void:
	if reward.get("pendingEquipmentChoice", false):
		state.phase.choice.resume = {"kind": "showPveReward", "notice": notice}
	else:
		state.phase = {"kind": "pveReward", "notice": notice}


static func _announce_rewards(state: Dictionary, rewards: Array, prefix: String, data: Dictionary) -> void:
	var connectors := {"battle": "并获得", "boss": "并获得", "elite": "并因击败精英额外获得",
		"affix": "并因击败词条敌人额外获得", "blessing": "并因战争财阀额外获得"}
	var parts := PackedStringArray()
	for i in rewards.size():
		var reward: Dictionary = rewards[i]
		parts.append(reward.name if i == 0 else str(connectors[reward.source]) + reward.name)
	State.add_history(state, prefix + "，".join(parts) + "。", {}, data.limits.history)
