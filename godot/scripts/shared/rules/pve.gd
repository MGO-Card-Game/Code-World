extends RefCounted

const Turns = preload("res://scripts/shared/rules/turns.gd")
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
const PveRewards = preload("res://scripts/shared/rules/pve_rewards.gd")
const Rewards = preload("res://scripts/shared/rules/rewards.gd")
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
	if State.finished(state, player.id) or (pvp and State.finished(state, opponent_id)):
		return false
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
	if battle.has("treasureLabel"):
		var line := "%s开启「%s」，%s现身！" % [player.name, battle.treasureLabel, other.name]
		battle.log.push_front(line)
		State.add_history(state, line, {}, data.limits.history)
	else:
		State.add_history(state, "%s与%s进入战斗！" % [player.name, other.name], {}, data.limits.history)
	return true


## 只有一方拥有先手赐福时直接决定首攻，不消耗随机数。双方都有时照常掷先攻骰。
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
			if timing not in ["onBattleStart", "beforeRoll", "afterRoll", "beforeDamage", "afterDamage", "afterAttack", "onDefeat"]:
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


static func retreat(state: Dictionary, data: Dictionary) -> bool:
	if state.phase.kind != "battle" or not Selectors.can_retreat(state.phase.battle):
		return false
	var battle: Dictionary = state.phase.battle
	var player: Dictionary = state.players[battle.aPlayerId]
	# PvE 伤害和治疗已同步到角色。撤退保留现场，不触发胜负结算或再次处理落点。
	_clear_battle_effects(state)
	State.emit(state, {"type":"battleEnded", "battleKind":battle.kind, "outcome":"playerRetreated"})
	state.phase = {"kind":battle.get("retreatResume", "turnComplete")}
	State.add_history(state, "%s主动撤退，留在原格，生命 %d/%d。" % [
		player.name, player.hp, player.maxHp], {}, data.limits.history)
	return true


static func _clear_battle_effects(state: Dictionary) -> void:
	for participant: Dictionary in state.players.values():
		participant.scrolls = participant.scrolls.filter(func(card: Dictionary) -> bool: return not card.get("temporary", false))
		for item: Dictionary in participant.equipment:
			item.erase("battleMemo")


static func finish_battle(state: Dictionary, player: Dictionary, battle: Dictionary, winner: String, enemy_name: String, data: Dictionary) -> bool:
	_clear_battle_effects(state)
	if battle.kind == "pvp":
		State.emit(state, {"type": "battleEnded", "battleKind": "pvp", "winnerSide": winner, "outcome": "pvpDecided"})
		return PvpPenalty.finish_pvp(state, battle, winner, data)
	var ended := {"type": "battleEnded", "battleKind": battle.kind, "winnerSide": winner,
		"outcome": "playerWon" if winner == "a" else "playerLost"}
	State.emit(state, ended)
	if winner == "a":
		if battle.has("stolenGold"):
			var returned := Economy.credit_gold(state, player, battle.stolenGold, "stolenGoldReturned")
			battle.erase("stolenGold")
			State.add_history(state, "%s取回了被%s偷走的 %d 金币。" % [player.name, enemy_name, returned], {}, data.limits.history)
		if battle.kind == "boss":
			return _boss_victory(state, player, battle, enemy_name, data)
		# 同归于尽获胜后以 1 点生命继续探索。首领战沿用过关休整或终局结算。
		if player.hp == 0 and battle.get("hpB") == 0:
			player.hp = 1
			State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": 0, "to": player.hp,
				"maxHp": player.maxHp, "reason": "mutualVictory"})
		if battle.has("treasureLabel"):
			return Rewards.grant_ambush_reward(state, player, battle, enemy_name, ended, data)
		return _reward(state, player, battle, enemy_name, data)
	_recover(state, player, data)
	return true


static func _boss_victory(state: Dictionary, player: Dictionary, battle: Dictionary, enemy_name: String, data: Dictionary) -> bool:
	var stage_id: String = battle.get("stageId", "")
	var following := Stages.next_stage(state.map, stage_id)
	if not stage_id.is_empty():
		Stages.record_boss_defeat(player, stage_id)
	if following.is_empty():
		_finish_summit(state, player, stage_id, data)
		return true
	var region: Dictionary = state.map.regions[Stages.stage_index(state.map, stage_id)]
	var origin: int = player.position
	player.position = following.entryIndex
	State.emit(state, {"type": "playerMoved", "playerId": player.id, "from": origin, "to": player.position})
	State.add_history(state, "%s击败%s，进入%s！" % [player.name, enemy_name, following.name], {}, data.limits.history)
	Stages.rest_at_stage_camp(state, player, following, data)
	return PveRewards.present(state, player, stage_id, enemy_name, "boss", data, region.get("bossEquipmentFloor", ""))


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
	var tier := "elite" if elite else "ordinary"
	if battle.has("enemyAffix"):
		tier = "affixedElite" if elite else "affixed"
	return PveRewards.present(state, player, battle.get("stageId", "foothill"), enemy_name, tier, data)


## 通关不移除座位。名次、奖励和战绩随快照保留，断线或退出也不会丢失。
static func _finish_summit(state: Dictionary, player: Dictionary, stage_id: String, data: Dictionary) -> void:
	var order: Array = state.finishOrder
	order.append(player.id)
	player.finishTurn = state.turn
	_final_blessing_rewards(state, player, stage_id, data)
	State.emit(state, {"type":"playerFinished", "playerId":player.id, "rank":order.size()})
	var line := "%s击败峰顶巨龙，夺得登峰之冠！" % player.name if order.size() == 1 \
		else "%s击败峰顶巨龙，第 %d 位登顶！" % [player.name, order.size()]
	State.add_history(state, line, {}, data.limits.history)
	if order.size() == state.players.size():
		state.phase = {"kind":"gameOver", "winnerId":order.front()}
		State.emit(state, {"type":"gameOver", "winnerId":order.front()})
	elif player.id == state.activePlayerId:
		Turns.start_next_turn(state, data)
	else:
		# 太空步让他人登顶时，ActionResult 按出牌前的骰权恢复原行动席。
		state.phase = {"kind":"turnComplete"}


## 巨龙不发基础战利品，赐福奖励记在本人名下。
static func _final_blessing_rewards(state: Dictionary, player: Dictionary, stage_id: String, data: Dictionary) -> void:
	var tier: String = Economy.stage_rewards(stage_id, data).battleScroll
	var names := PackedStringArray()
	for i in Blessings.bonus_pve_victory_scrolls(player, data):
		var reward := Resources.grant_scroll(state, player, data, "", tier)
		player.get_or_add("finishRewards", []).append(Resources.notice_item(reward, "blessing"))
		names.append(reward.name)
	if not names.is_empty():
		State.add_history(state, "%s因战争财阀额外获得%s。" % [player.name, "、".join(names)], {}, data.limits.history)
