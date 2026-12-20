extends RefCounted

const Economy = preload("res://scripts/shared/rules/economy.gd")
const Casino = preload("res://scripts/shared/rules/casino.gd")
const Stages = preload("res://scripts/shared/rules/stages.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")


static func current_actor(state: Dictionary) -> String:
	var phase: Dictionary = state.phase
	match phase.kind:
		"encounterChoice": return phase.choice.challengerId
		"scrollDiscardChoice": return phase.choice.targetPlayerId
		"scrollTargetChoice", "mapEventScrollChoice", "mapEventEquipmentChoice", "mapEventTravelChoice", \
		"mapEventHarmonyChoice", "bossGateChoice", "equipmentChoice", "statGrowthChoice", "handOverflow":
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
		"forge": return phase.forge.playerId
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
		"rollSpring": return active and phase.kind == "springRoll"
		"useMapScroll": return active and phase.kind in ["awaitingRoll", "turnComplete"]
		"endTurn", "buyShopItem": return active and phase.kind == "turnComplete"
		"chooseEncounterOpponent": return phase.kind == "encounterChoice" and phase.choice.challengerId == actor
		"chooseScrollTarget": return phase.kind == "scrollTargetChoice" and phase.choice.playerId == actor
		"chooseScrollDiscard": return phase.kind == "scrollDiscardChoice" and phase.choice.targetPlayerId == actor
		"chooseHandDiscard": return phase.kind == "handOverflow" and phase.choice.playerId == actor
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
		"rollCoinRain", "acknowledgeMapEvent":
			return phase.kind == "mapEventNotice" and phase.notice.playerId == actor \
				and phase.notice.get("rollPending", false) == (action.type == "rollCoinRain")
		"buyShopOffer", "leaveShop": return phase.kind == "shop" and phase.shop.playerId == actor
		"sellScrolls": return (phase.kind == "shop" and phase.shop.playerId == actor) or (active and Economy.can_use_shop(state, state.players[actor]))
		"forgeEquipment", "leaveForge":
			return phase.kind == "forge" and active and phase.forge.playerId == actor \
				and (action.type == "leaveForge" or not phase.forge.has("receipt"))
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
	_redact_phase(phase, viewer)
	return phase


## A suspended shop still contains the sold scroll. Apply the same visibility
## rules to continuations as to the phase currently shown on screen.
static func _redact_phase(phase: Dictionary, viewer: String) -> void:
	match phase.kind:
		"battle": _redact_choices(phase.battle, "choice", viewer)
		"encounterDecision": _redact_choices(phase.encounter, "choice", viewer)
		"tradeOffer": _redact_choices(phase.trade, "offer", viewer)
		"tradeConfirmation":
			var trade: Dictionary = phase.trade
			if viewer != trade.aPlayerId and viewer != trade.bPlayerId:
				trade.offerA.scrolls = _hidden_scrolls(trade.offerA.scrolls)
				trade.offerB.scrolls = _hidden_scrolls(trade.offerB.scrolls)
		"pveReward", "treasureReward", "showPveReward", "showTreasureReward", "continueTreasureReward":
			_redact_notice(phase.notice, viewer)
		"mapEventNotice":
			phase.notice.lines = phase.notice.lines.map(func(line: Dictionary) -> Dictionary: return _log_entry(line, viewer))
			if phase.notice.has("resume"):
				_redact_phase(phase.notice.resume, viewer)
		"equipmentChoice":
			_redact_phase(phase.choice.resume, viewer)
		"handOverflow":
			phase.choice.erase("resume")
			if phase.choice.playerId != viewer:
				phase.choice.erase("cards")
		"shop":
			if phase.shop.playerId != viewer:
				for offer: Dictionary in phase.shop.offers:
					if offer.stock.type == "scroll":
						offer.stock = {"type":"scroll"}
		"casino":
			if phase.casino.playerId != viewer and phase.casino.get("result", {}).get("kind") == "scroll":
				phase.casino.result.name = phase.casino.result.publicName


static func view_for(state: Dictionary, viewer: String, data: Dictionary) -> Dictionary:
	if not state.players.has(viewer):
		return {}
	var view := state.duplicate(true)
	if view.get("pendingHands", {}).has(viewer):
		view.phase.handPending = true
	view.erase("pendingHands")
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
				view.viewerPlayableScrollIds = {"beforeAttackRoll": Selectors.playable_scrolls(player, "beforeAttackRoll", battle, data),
					"beforeDefenseRoll": Selectors.playable_scrolls(player, "beforeDefenseRoll", battle, data)}
		"pvpPenalty":
			if not phase.penalty.get("waived", false):
				var winner: Dictionary = state.players[phase.penalty.winnerId]
				var loser: Dictionary = state.players[phase.penalty.loserId]
				view.pvpPenaltyAmounts = {"gold": Economy.pvp_gold_transfer_amount(loser, data),
					"hp": Selectors.pvp_hp_transfer_amount(winner, loser, data)}
		"awaitingRoll", "turnComplete":
			if viewer == state.activePlayerId:
				view.viewerPlayableScrollIds = {"map": Selectors.playable_map_scrolls(state, data)}
				if state.has("resumeRollAfterScroll") and Selectors.movement_roll_blocked(state, data):
					view.phase.movementRollBlocked = true
				if Selectors.movement_scroll_blocked(state, data):
					view.phase.movementScrollBlocked = true
				if Economy.can_use_shop(state, player):
					view.canUseCampShop = true
				if Stages.can_open_boss_gate(state, player):
					view.canOpenBossGate = true
		"bossGateChoice":
			view.bossGateKeyPrice = Economy.boss_key_price(state.map, phase.choice.stageId, data)
		"casino":
			view.casinoSpinPrice = Casino.casino_spin_price(phase.casino.spins, data)
	_redact_phase(view.phase, viewer)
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
