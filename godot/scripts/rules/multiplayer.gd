extends RefCounted

const BoardMap = preload("res://scripts/rules/map.gd")
const Stages = preload("res://scripts/rules/stages.gd")
const Selectors = preload("res://scripts/rules/selectors.gd")


static func current_actor(state: Dictionary) -> String:
	var phase: Dictionary = state.phase
	match phase.kind:
		"encounterChoice": return phase.choice.challengerId
		"scrollDiscardChoice": return phase.choice.targetPlayerId
		"scrollTargetChoice", "mapEventScrollChoice", "mapEventEquipmentChoice", "mapEventTravelChoice", \
		"mapEventHarmonyChoice", "bossGateChoice", "equipmentChoice", "statGrowthChoice":
			return phase.choice.playerId
		"encounterDecision":
			return phase.encounter.aPlayerId if phase.encounter.choiceA.status == "pending" else phase.encounter.bPlayerId
		"tradeOffer":
			return phase.trade.aPlayerId if phase.trade.offerA.status == "pending" else phase.trade.bPlayerId
		"tradeConfirmation":
			return phase.trade.aPlayerId if phase.trade.confirmationA == "pending" else phase.trade.bPlayerId
		"blessingChoice": return phase.choice.winnerId
		"pvpPenalty": return phase.penalty.loserId
		"pveReward", "treasureReward", "blessingReward", "mapEventNotice": return phase.notice.playerId
		"shop": return phase.shop.playerId
		"casino": return phase.casino.playerId
		"battle":
			var b: Dictionary = phase.battle
			for side: String in [b.attacker, "b" if b.attacker == "a" else "a"]:
				var owner: String = b.get(side + "PlayerId", "")
				if not owner.is_empty() and b["choice" + side.to_upper()].status == "pending":
					return owner
			return b.aPlayerId
		_: return state.activePlayerId


static func can_act(state: Dictionary, action: Dictionary, actor: String) -> bool:
	var phase: Dictionary = state.phase
	var active: bool = state.activePlayerId == actor
	var side := "a" if action.get("side") == "a" else "b"
	match action.get("type"):
		"restart": return true
		"rollMovement", "openBossGate": return active and phase.kind == "awaitingRoll"
		"useMapScroll": return active and phase.kind in ["awaitingRoll", "turnComplete"]
		"endTurn", "buyShopItem": return active and phase.kind == "turnComplete"
		"chooseEncounterOpponent": return phase.kind == "encounterChoice" and phase.choice.challengerId == actor
		"chooseScrollTarget": return phase.kind == "scrollTargetChoice" and phase.choice.playerId == actor
		"chooseScrollDiscard": return phase.kind == "scrollDiscardChoice" and phase.choice.targetPlayerId == actor
		"chooseMapEventScroll": return phase.kind == "mapEventScrollChoice" and phase.choice.playerId == actor
		"chooseMapEventEquipment": return phase.kind == "mapEventEquipmentChoice" and phase.choice.playerId == actor
		"chooseMapEventTravel": return phase.kind == "mapEventTravelChoice" and phase.choice.playerId == actor
		"chooseMapEventHarmony": return phase.kind == "mapEventHarmonyChoice" and phase.choice.playerId == actor
		"chooseEncounterIntent": return phase.kind == "encounterDecision" and _pending(phase.encounter, side, actor, "choice")
		"submitTradeOffer": return phase.kind == "tradeOffer" and _pending(phase.trade, side, actor, "offer")
		"cancelTrade": return phase.kind == "tradeOffer" and phase.trade[side + "PlayerId"] == actor
		"confirmTrade": return phase.kind == "tradeConfirmation" and phase.trade[side + "PlayerId"] == actor and phase.trade["confirmation" + side.to_upper()] == "pending"
		"buyBossKey", "chooseBossChallenge": return phase.kind == "bossGateChoice" and phase.choice.playerId == actor
		"chooseBlessing": return phase.kind == "blessingChoice" and phase.choice.winnerId == actor
		"acknowledgePveReward": return phase.kind == "pveReward" and phase.notice.playerId == actor
		"acknowledgeTreasureReward": return phase.kind == "treasureReward" and phase.notice.playerId == actor
		"acknowledgeBlessingReward": return phase.kind == "blessingReward" and phase.notice.playerId == actor
		"acknowledgeMapEvent": return phase.kind == "mapEventNotice" and phase.notice.playerId == actor
		"buyShopOffer", "leaveShop": return phase.kind == "shop" and phase.shop.playerId == actor
		"spinCasino", "leaveCasino": return phase.kind == "casino" and phase.casino.playerId == actor and phase.casino.get("result") == null
		"acknowledgeCasinoResult": return phase.kind == "casino" and phase.casino.playerId == actor and phase.casino.get("result") != null
		"choosePvpPenalty": return phase.kind == "pvpPenalty" and not phase.penalty.get("waived", false) and phase.penalty.loserId == actor
		"chooseEquipment": return phase.kind == "equipmentChoice" and phase.choice.playerId == actor
		"chooseStatGrowth": return phase.kind == "statGrowthChoice" and phase.choice.playerId == actor
		"submitScrollChoice": return phase.kind == "battle" and _pending(phase.battle, side, actor, "choice")
		_: return false


static func _pending(context: Dictionary, side: String, actor: String, field: String) -> bool:
	return context.get(side + "PlayerId") == actor and context[field + side.to_upper()].status == "pending"


static func _log_entry(entry: Dictionary, viewer: String) -> Dictionary:
	var secret: Dictionary = entry.get("secret", {})
	if not secret.is_empty() and viewer != secret.owner and viewer != secret.get("counterparty"):
		return {"text": secret.publicText}
	return {"text": entry.text}


static func _hidden_scrolls(cards: Array) -> Array:
	return cards.map(func(card: Dictionary) -> Dictionary:
		return {"instanceId": card.instanceId, "hidden": true})


static func _redact_choices(record: Dictionary, field: String, viewer: String) -> void:
	for side: String in ["a", "b"]:
		var key := field + side.to_upper()
		var owner = record.get(side + "PlayerId")
		if owner != null and owner != viewer and record[key].status != "pending":
			record[key] = {"status":"submitted"}


static func _redact_notice(notice: Dictionary, viewer: String) -> void:
	if notice.playerId != viewer:
		for reward: Dictionary in notice.rewards:
			reward.name = reward.publicName


static func redact_phase(source: Dictionary, viewer: String) -> Dictionary:
	var phase := source.duplicate(true)
	match phase.kind:
		"battle": _redact_choices(phase.battle, "choice", viewer)
		"encounterDecision": _redact_choices(phase.encounter, "choice", viewer)
		"tradeOffer": _redact_choices(phase.trade, "offer", viewer)
		"tradeConfirmation":
			var trade: Dictionary = phase.trade
			if viewer != trade.aPlayerId and viewer != trade.bPlayerId:
				trade.offerA.scrolls = _hidden_scrolls(trade.offerA.scrolls)
				trade.offerB.scrolls = _hidden_scrolls(trade.offerB.scrolls)
		"pveReward", "treasureReward": _redact_notice(phase.notice, viewer)
		"mapEventNotice":
			phase.notice.lines = phase.notice.lines.map(func(line: Dictionary) -> Dictionary: return _log_entry(line, viewer))
		"equipmentChoice":
			var resume: Dictionary = phase.choice.resume
			if resume.kind in ["showPveReward", "showTreasureReward", "continueTreasureReward"]:
				_redact_notice(resume.notice, viewer)
		"shop":
			if phase.shop.playerId != viewer:
				for offer: Dictionary in phase.shop.offers:
					if offer.stock.type == "scroll":
						offer.stock = {"type":"scroll"}
		"casino":
			if phase.casino.playerId != viewer and phase.casino.get("result", {}).get("kind") == "scroll":
				phase.casino.result.name = phase.casino.result.publicName
	return phase


static func view_for(state: Dictionary, viewer: String, data: Dictionary) -> Dictionary:
	if not state.players.has(viewer):
		return {}
	var view := state.duplicate(true)
	view.playerDerived = {}
	for player: Dictionary in view.players.values():
		view.playerDerived[player.id] = Selectors.derived(player, data)
		if player.id != viewer:
			player.scrolls = _hidden_scrolls(player.scrolls)
	var player: Dictionary = state.players[viewer]
	var phase: Dictionary = state.phase
	match phase.kind:
		"battle":
			var battle: Dictionary = phase.battle
			if battle.has("enemyId"):
				view.battleEnemy = Selectors.enemy_stats(battle, data)
			if viewer in [battle.aPlayerId, battle.get("bPlayerId")]:
				view.viewerPlayableScrollIds = {"beforeAttackRoll": _playable(player, "beforeAttackRoll", battle, data),
					"beforeDefenseRoll": _playable(player, "beforeDefenseRoll", battle, data)}
		"pvpPenalty":
			if not phase.penalty.get("waived", false):
				var winner: Dictionary = state.players[phase.penalty.winnerId]
				var loser: Dictionary = state.players[phase.penalty.loserId]
				view.pvpPenaltyAmounts = {"gold": floori(maxi(0, loser.gold) * float(data.economy.pvpTransferPercent) / 100),
					"hp": maxi(0, mini(int(data.limits.hpTransfer), mini(winner.maxHp - winner.hp, loser.hp - 1)))}
		"awaitingRoll", "turnComplete":
			if viewer == state.activePlayerId:
				view.viewerPlayableScrollIds = {"map": _playable(player, "map", {}, data)}
				var tile: Dictionary = state.map.tiles[player.position]
				if phase.kind == "turnComplete" and tile.type in ["gate", "start"]:
					view.canUseCampShop = true
				if phase.kind == "awaitingRoll" and tile.type == "gate" and Stages.stage_boss_unlocked(player, BoardMap.region_for_position(state.map, player.position)):
					view.canOpenBossGate = true
		"bossGateChoice":
			for i in state.map.regions.size():
				if state.map.regions[i].id == phase.choice.stageId:
					view.bossGateKeyPrice = (i + 1) * int(data.economy.bossKeyPerStage)
		"casino":
			var price: float = data.casino.prices.base * pow(data.casino.prices.multiplier, maxi(0, phase.casino.spins))
			var scale: int = data.economy.goldScale
			view.casinoSpinPrice = floori(price / scale + 0.5) * scale
	view.phase = redact_phase(phase, viewer)
	view.message = _log_entry(view.message, viewer)
	view.history = view.history.map(func(entry: Dictionary) -> Dictionary: return _log_entry(entry, viewer))
	for event: Dictionary in view.lastEvents:
		match event.type:
			"narration":
				event.text = _log_entry(event, viewer).text
				event.erase("secret")
			"scrollGranted":
				if event.playerId != viewer:
					event.erase("kind")
			"scrollTransferred":
				if viewer != event.fromId and viewer != event.toId:
					event.erase("kind")
	return view


static func _playable(player: Dictionary, timing: String, battle: Dictionary, data: Dictionary) -> Array:
	var result := []
	for item: Dictionary in player.equipment:
		if timing in data.equipment[item.kind].get("effects", {}).get("blockedScrollTimings", []):
			return result
	for card: Dictionary in player.scrolls:
		var info: Dictionary = data.scrolls[card.kind]
		if timing not in info.timings:
			continue
		if info.has("usableAgainst") and not battle.is_empty():
			if battle.kind != "boss" and not battle.has("enemyAffix") and data.enemies.get(battle.get("enemyId", ""), {}).get("tier") != "elite":
				continue
		result.append(card.instanceId)
	return result
