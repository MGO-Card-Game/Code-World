extends RefCounted

## 计时、连接和重连归房间管理。
## 只在草稿上操作，未轮到该席或结算失败时保留原状态、事件和随机游标。
const State = preload("res://scripts/shared/rules/state.gd")
const Turns = preload("res://scripts/shared/rules/turns.gd")
const Multi = preload("res://scripts/shared/rules/multiplayer.gd")
const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const MapActions = preload("res://scripts/shared/rules/map_actions.gd")
const MapEvents = preload("res://scripts/shared/rules/map_events.gd")
const Trading = preload("res://scripts/shared/rules/trading.gd")
const Encounters = preload("res://scripts/shared/rules/encounters.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Penalty = preload("res://scripts/shared/rules/pvp_penalty.gd")
const Rewards = preload("res://scripts/shared/rules/rewards.gd")
const Shop = preload("res://scripts/shared/rules/shop.gd")
const Forge = preload("res://scripts/shared/rules/forge.gd")
const Casino = preload("res://scripts/shared/rules/casino.gd")
const Result = preload("res://scripts/shared/rules/action_result.gd")
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")


static func handle_disconnect_timeout(state: Dictionary, seat: String, data: Dictionary) -> Dictionary:
	if seat not in state.unavailablePlayerIds or not state.players.has(seat) or State.finished(state, seat):
		return state
	var draft := Result.begin_action(state)
	var resolved := _resolve(draft, seat, data)
	return Result.settle_action_result(draft, state, resolved, data)


static func _skip(draft: Dictionary, seat: String, line: String, data: Dictionary) -> bool:
	draft.phase = {"kind": "turnComplete"}
	State.add_history(draft, draft.players[seat].name + "掉线超时，" + line, {}, data.limits.history)
	return _finish_turn(draft, seat, data)


static func _finish_turn(draft: Dictionary, seat: String, data: Dictionary) -> bool:
	if draft.phase.kind == "turnComplete" and draft.activePlayerId == seat and not draft.has("landingPlayerId"):
		Turns.advance_completed_turn(draft, data)
	return true


static func _settle(draft: Dictionary, result: Variant, data: Dictionary) -> bool:
	return result == true if result is bool else Tiles.settle_tile_debt(draft, result, data)


static func _resolve(draft: Dictionary, seat: String, data: Dictionary) -> bool:
	var phase: Dictionary = draft.phase
	# 多人阶段不能只检查 current_actor，另一方可能已经秘密提交。
	match phase.kind:
		"gameOver": return false
		"battle": return _forfeit(draft, seat, data)
		"encounterChoice":
			var choice: Dictionary = phase.choice
			if choice.challengerId == seat:
				return _skip(draft, seat, "放弃本次相遇战与格子结算。", data)
			if seat not in choice.opponentIds:
				return false
			choice.opponentIds = choice.opponentIds.filter(func(id: String) -> bool: return id not in draft.unavailablePlayerIds)
			if not choice.opponentIds.is_empty():
				return true
			State.add_history(draft, "同格对手均已掉线，跳过相遇战。", {}, data.limits.history)
			return Tiles.resolve_tile(draft, draft.map.tiles[choice.tileIndex], false, data)
		"encounterDecision":
			var encounter: Dictionary = phase.encounter
			if encounter.aPlayerId == seat:
				return _skip(draft, seat, "放弃本次相遇与格子结算。", data)
			if encounter.bPlayerId != seat:
				return false
			encounter.choiceB = {"status": "pending"}
			var greet := {"type": "chooseEncounterIntent", "side": "b", "intent": "greet"}
			return _settle(draft, Encounters.choose_encounter_intent(draft, greet, data), data)
		"tradeOffer":
			if seat not in [phase.trade.fromId, phase.trade.toId]:
				return false
			var reason: String = draft.players[seat].name + "掉线超时，交易取消。"
			if seat == draft.activePlayerId:
				return _skip(draft, seat, "交易取消，本回合结束。", data)
			return Trading.new(draft, data).cancel(reason)

	if Multi.current_actor(draft) != seat:
		return false
	if draft.get("pendingHands", {}).has(seat):
		Hand.timeout(draft, seat, data)
	match phase.kind:
		"handOverflow":
			Hand.timeout(draft, seat, data)
			if draft.phase.kind == "resolveTile":
				return Tiles.resolve_tile(draft, draft.map.tiles[draft.phase.tileIndex], draft.phase.get("checkEncounter", false), data)
			if Multi.current_actor(draft) != seat:
				return true
			return _resolve(draft, seat, data)
		"awaitingRoll": return _skip(draft, seat, "本回合跳过。", data)
		"turnComplete": return _skip(draft, seat, "自动结束回合。", data)
		"springRoll":
			if not Tiles.roll_spring(draft, data): return false
		"scrollTargetChoice": return _skip(draft, seat, "放弃本次针对。", data)
		"mapEventScrollChoice": return _skip(draft, seat, "放弃复制卷轴。", data)
		"scrollDiscardChoice":
			var target: Dictionary = draft.players[seat]
			for id: String in phase.choice.candidateIds:
				if target.scrolls.any(func(card: Dictionary) -> bool: return card.instanceId == id):
					return MapActions.new(draft, data).choose_scroll_discard(id)
			draft.phase = {"kind": phase.choice.resume}
			State.add_history(draft, target.name + "掉线超时且已无卷轴可弃，缴械结算结束。", {}, data.limits.history)
			return true
		"mapEventEquipmentChoice":
			if not MapEvents.new(draft, data).choose_map_event_equipment(null): return false
		"mapEventTravelChoice":
			if not MapEvents.new(draft, data).choose_map_event_travel(false): return false
		"mapEventHarmonyChoice":
			if not MapEvents.new(draft, data).choose_map_event_harmony("decline"): return false
		"bossGateChoice":
			if not MapActions.choose_boss_challenge(draft, false, data): return false
			# 行动席超时直接结束回合，卷轴带来的其他玩家只退出入口。
			if draft.activePlayerId == seat:
				Turns.advance_completed_turn(draft, data)
			return true
		"pvpPenalty":
			if not Penalty.new(draft, data, Tiles.resolve_tile).settle_unavailable_pvp_penalty(): return false
		"blessingChoice":
			if not Rewards.choose_blessing(draft, false, null, data): return false
		"mapEventNotice":
			var events := MapEvents.new(draft, data)
			if phase.notice.get("exchangePending", false):
				return events.exchange_event_scrolls([]) and _finish_turn(draft, seat, data)
			if phase.notice.get("rollPending", false) and not events.roll_coin_rain(): return false
			if phase.notice.has("lakeWeaponId") and not events.choose_lake_goddess("honest"): return false
			if phase.notice.get("checkPending", false):
				var option: String = data.events[phase.notice.kind].defaultOption
				if not events.choose_map_event_check(option): return false
			if not _settle(draft, events.acknowledge_map_event(), data): return false
			if draft.phase.kind != "turnComplete":
				return _continue(draft, seat, data)
		"equipmentChoice":
			if not _settle(draft, Rewards.choose_equipment(draft, null, data), data): return false
			if draft.phase.kind == "equipmentChoice" and draft.phase.choice.playerId == seat:
				return _continue(draft, seat, data)
			if draft.phase.kind in ["pveReward", "treasureReward", "shop", "casino"] and Multi.current_actor(draft) == seat:
				return _resolve(draft, seat, data)
		"pveReward":
			if not Pve.PveRewards.timeout(draft, data): return false
			if draft.get("pendingHands", {}).has(seat):
				Hand.timeout(draft, seat, data)
			if draft.phase.kind == "statGrowthChoice" and not Rewards.choose_stat_growth(draft, "maxHp", data):
				return false
		"treasureReward":
			if not Rewards.acknowledge_treasure_reward(draft): return false
		"blessingReward":
			if not Rewards.acknowledge_blessing_reward(draft): return false
		"statGrowthChoice":
			if not Rewards.choose_stat_growth(draft, "maxHp", data): return false
		"shop":
			if not Shop.leave_shop(draft, data): return false
		"forge":
			if not Forge.leave(draft): return false
		"casino":
			if phase.casino.has("result") and not Casino.acknowledge_casino_result(draft): return false
			if not Casino.leave_casino(draft, data): return false
		_: return false
	return _finish_turn(draft, seat, data)


## 连续处理同一席的待办时，只保留最后一段待播事件，保留全部历史。
static func _continue(draft: Dictionary, seat: String, data: Dictionary) -> bool:
	var events: Array = draft.lastEvents
	draft.lastEvents = []
	if not _resolve(draft, seat, data):
		draft.lastEvents = events
	return not draft.has("_ruleRejection")


static func _forfeit(draft: Dictionary, seat: String, data: Dictionary) -> bool:
	var battle: Dictionary = draft.phase.battle
	if seat != battle.aPlayerId and seat != battle.get("bPlayerId"):
		return false
	var winner := "b" if seat == battle.aPlayerId else "a"
	# PvE 超时只会战败，PvP 使用玩家名称，两条路径均不需要敌人名。
	if not Pve.finish_battle(draft, draft.players[battle.aPlayerId], battle, winner, "", data):
		return false
	# 战斗中超时的是败方。胜方仍有自己的选择和回座时间。
	if draft.phase.kind == "pvpPenalty" and draft.phase.penalty.get("waived", false):
		if not Penalty.new(draft, data, Tiles.resolve_tile).settle_waived_pvp_penalty():
			return false
	return _finish_turn(draft, seat, data)
