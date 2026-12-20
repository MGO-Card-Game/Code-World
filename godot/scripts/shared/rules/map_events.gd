extends RefCounted

const BoardMap = preload("res://scripts/shared/rules/map.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const Movement = preload("res://scripts/shared/rules/movement.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const State = preload("res://scripts/shared/rules/state.gd")
const Weighted = preload("res://scripts/shared/rules/content/weighted.gd")

var state: Dictionary
var data: Dictionary


func _init(draft: Dictionary, rules: Dictionary) -> void:
	state = draft
	data = rules


func resolve_random_map_event(player: Dictionary, region: String) -> bool:
	var pool: Array = data.pools.regions[region].events
	if pool.is_empty():
		return Handlers.reject(state, Handlers.Registry.rejection("Empty map event pool: " + region))
	var kind := Weighted.pick_weighted(state, pool)
	if kind == "coinRain":
		# 先揭晓事件。点数和金币只在行动玩家提交掷骰时结算。
		var pending := {"playerId": player.id, "kind": kind, "lines": [], "rollPending": true}
		if not state.lastEvents.is_empty():
			pending.revealAfterEventId = state.lastEvents.back().id
		state.phase = {"kind": "mapEventNotice", "notice": pending}
		return true
	var effects: Array = data.events[kind].effects
	var start: int = state.lastEvents.size()
	var resume := {}
	state.phase = {"kind": "turnComplete"}
	for i in effects.size():
		var source := {"eventKind": kind, "effectIndex": i}
		var result: Variant = apply_map_event_effect(player, effects[i], source, region)
		if state.has("_ruleRejection"):
			return false
		if result is Dictionary:
			resume = {"kind": "resolveTile", "tileIndex": result.resolveTile, "checkEncounter": result.checkEncounter}
			break
		if result:
			resume = state.phase
			break
	if player.id in state.unavailablePlayerIds and resume.get("kind") != "resolveTile":
		return true # The effect already installed the phase that an acknowledgment would restore.
	var lines := []
	var public_transfers := []
	for i in range(start, state.lastEvents.size()):
		var event: Dictionary = state.lastEvents[i]
		if event.type == "narration":
			var line := {"text": event.text}
			if event.has("secret"):
				line.secret = event.secret
			lines.append(line)
		elif kind == "requisition" and event.type == "scrollTransferred" and event.toId == player.id:
			# 公开本次交出的牌面和来源，回座时无需回放，也不暴露手牌实例。
			public_transfers.append({"fromId": event.fromId, "kind": event.kind})
	var notice := {"playerId": player.id, "kind": kind, "lines": lines}
	if not public_transfers.is_empty():
		notice.publicTransfers = public_transfers
	if start > 0:
		notice.revealAfterEventId = state.lastEvents[start - 1].id
	if not resume.is_empty():
		notice.resume = resume
	state.phase = {"kind": "mapEventNotice", "notice": notice}
	return true


func _narrate(player: Dictionary, binding: Dictionary, details: Dictionary = {}, public_name: String = "") -> bool:
	var id: String = binding.get("handler", "")
	var context := details.merged({"playerName": player.name})
	var result := Handlers.registry.dispatch(id, [context], data)
	if not result.ok:
		return Handlers.reject(state, result)
	var secret := {}
	if not public_name.is_empty() and public_name != context.rewardName:
		context.rewardName = public_name
		var public_result := Handlers.registry.dispatch(id, [context], data)
		if not public_result.ok:
			return Handlers.reject(state, public_result)
		secret = Resources.reward_secret(player, result.value, public_result.value)
	State.add_history(state, result.value, secret, data.limits.history)
	return true


func _narrate_reward(player: Dictionary, binding: Dictionary, reward: Dictionary) -> bool:
	return not reward.is_empty() and _narrate(player, binding, {"rewardName": reward.name}, reward.publicName)


func _resolve_amount(amount: Variant) -> Dictionary:
	if amount is not Dictionary:
		return {"amount": amount}
	var roll := 0
	for i in int(amount.dice):
		roll += State.roll_die(state, amount.sides)
	return {"amount": roll * amount.get("multiplier", 1), "roll": roll}


func _grant_gold(player: Dictionary, effect: Dictionary, context: Dictionary) -> bool:
	context.amount = Economy.grant_gold(state, player, context.amount, "event", data)
	return _narrate(player, effect.narration, context)


func roll_coin_rain() -> bool:
	if state.phase.kind != "mapEventNotice":
		return false
	var notice: Dictionary = state.phase.notice
	if notice.kind != "coinRain" or not notice.get("rollPending", false) or notice.playerId != state.activePlayerId:
		return false
	var player: Dictionary = state.players[notice.playerId]
	var effect: Dictionary = data.events.coinRain.effects[0]
	var context := _resolve_amount(effect.amount)
	var before: int = player.gold
	State.emit(state, {"type": "coinRainRolled", "playerId": player.id, "value": context.roll, "sides": effect.amount.sides})
	notice.revealAfterEventId = state.lastEvents.back().id
	if not _grant_gold(player, effect, context):
		return false
	notice.erase("rollPending")
	notice.lines = [state.message]
	# 回座快照没有 lastEvents，保留实际入账前后的余额用于还原领奖画面。
	notice.goldChange = {"from": before, "to": player.gold}
	return true


func _change_hp(player: Dictionary, effect: Dictionary) -> void:
	var context := _resolve_amount(effect.amount)
	var before: int = player.hp
	var value := maxi(0, context.amount)
	if effect.type == "heal":
		player.hp = mini(player.maxHp, before + value)
		context.amount = player.hp - before
	else:
		var minimum := clampi(effect.get("minimumHp", 1), 0, before)
		player.hp = maxi(minimum, before - value)
		context.amount = before - player.hp
	if context.amount > 0:
		State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": before, "to": player.hp,
			"maxHp": player.maxHp, "reason": "event"})
	_narrate(player, effect.narration, context)


func _adjust_base_stat(player: Dictionary, stat: String, delta: int) -> int:
	var key := "baseAttack" if stat == "attack" else "baseDefense"
	var before: int = player[key]
	player[key] = maxi(0, before + delta)
	if player[key] != before:
		State.emit(state, {"type": "baseStatChanged", "playerId": player.id, "stat": stat, "from": before, "to": player[key]})
	return int(player[key]) - before


func _take_scrolls(player: Dictionary, effect: Dictionary) -> void:
	var collected := 0
	for donor_id: String in state.turnOrder:
		var donor: Dictionary = state.players[donor_id]
		if donor_id == player.id or donor.scrolls.is_empty():
			continue
		var item: Dictionary = donor.scrolls.pop_at(State.roll_die(state, donor.scrolls.size()) - 1)
		Resources.Hand.receive(state, player, item, data)
		State.emit(state, {"type": "scrollTransferred", "fromId": donor_id, "toId": player.id, "instanceId": item.instanceId, "kind": item.kind})
		if not _narrate(player, effect.narration, {"donorName": donor.name, "rewardName": data.scrolls[item.kind].name}):
			return
		collected += 1
	if collected == 0:
		_narrate(player, effect.emptyNarration)


func _next_tile_of_type(player: Dictionary, tile_type: String) -> Dictionary:
	var region := BoardMap.region_for_position(state.map, player.position)
	var size := int(region.endIndex) - int(region.startIndex) + 1
	var local := int(player.position) - int(region.startIndex)
	for distance in range(1, size):
		var tile: Dictionary = state.map.tiles[int(region.startIndex) + (local + distance) % size]
		if tile.type == tile_type:
			return tile
	return {}


func _land_at(player: Dictionary, target: Dictionary) -> void:
	var origin: int = player.position
	var region := BoardMap.region_for_position(state.map, origin)
	Movement.land_directly_at(state, player, region, target.id, data)
	State.emit(state, {"type": "playerMoved", "playerId": player.id, "from": origin, "to": player.position})


## False continues the effect list, true hands off to the installed phase,
## and a tile debt waits for acknowledgment. Handlers.reject marks failures on the draft.
func apply_map_event_effect(player: Dictionary, effect: Dictionary, source: Dictionary, region: String) -> Variant:
	match effect.type:
		"heal", "damage":
			_change_hp(player, effect)
		"grantResource":
			var reward := Resources.grant_map_event_resource(state, player, effect.resource, data)
			return _narrate_reward(player, effect.narration, reward) and reward.get("pendingEquipmentChoice", false)
		"grantScroll":
			for i in maxi(1, int(effect.get("count", 1))):
				var reward := Resources.grant_scroll(state, player, data, effect.kind)
				if not _narrate_reward(player, effect.narration, reward):
					return false
		"skipNextMovement":
			player.skipNextMovement = {"reason": effect.reason}
			_narrate(player, effect.narration)
		"adjustBaseStat":
			var amount := _adjust_base_stat(player, effect.stat, effect.amount)
			_narrate(player, effect.narration, {"stat": effect.stat, "amount": amount})
		"grantGold":
			_grant_gold(player, effect, _resolve_amount(effect.amount))
		"loseGold":
			var charged := floori(player.gold * maxf(0, effect.percent) / 100.0)
			charged = mini(charged, effect.get("maxAmount", charged))
			var paid := charged if Economy.spend_gold(state, player, charged, "event") else 0
			_narrate(player, effect.narration, {"amount": paid})
		"takeScrollFromEachOpponent":
			_take_scrolls(player, effect)
		"applyTimedStatPenalty":
			var current: Array = player.get("timedStatPenalties", [])
			player.timedStatPenalties = current.filter(func(p: Dictionary) -> bool: return p.kind != effect.kind)
			player.timedStatPenalties.append({"kind": effect.kind, "attack": maxi(0, effect.attack), "defense": maxi(0, effect.defense),
				"remainingTurns": maxi(1, int(effect.turns)), "appliedOnTurn": state.turn})
			_narrate(player, effect.narration)
		"duplicateOwnedScroll", "exchangeEquipmentForDefense":
			var copy_scroll: bool = effect.type == "duplicateOwnedScroll"
			var items: Array = player.scrolls if copy_scroll else player.equipment
			if items.is_empty():
				_narrate(player, effect.emptyNarration)
				return false
			var ids := items.map(func(item: Dictionary) -> String: return item.instanceId)
			state.phase = {"kind": "mapEventScrollChoice" if copy_scroll else "mapEventEquipmentChoice",
				"choice": source.merged({"playerId": player.id, "candidateIds": ids})}
			return _narrate(player, effect.narration)
		"teleportToNextTile", "offerPaidTravelToNextTile":
			var target := _next_tile_of_type(player, effect.tileType)
			if target.is_empty():
				_narrate(player, effect.emptyNarration)
				return false
			if effect.type == "offerPaidTravelToNextTile":
				var price := maxi(0, int(effect.price))
				state.phase = {"kind": "mapEventTravelChoice",
					"choice": source.merged({"playerId": player.id, "targetTileIndex": target.id, "price": price})}
				return _narrate(player, effect.narration, {"tileLabel": target.label, "price": price})
			_land_at(player, target)
			if not _narrate(player, effect.narration, {"tileLabel": target.label}):
				return false
			return {"resolveTile": target.id, "checkEncounter": true}
		"offerBaseStatConversion":
			state.phase = {"kind": "mapEventHarmonyChoice",
				"choice": source.merged({"playerId": player.id, "amount": maxi(1, int(effect.amount))})}
			return _narrate(player, effect.narration)
		"grantEquipment":
			var tier: String = effect.get("quality", data.rarity.sources.eventDefault)
			if effect.has("stageTier"):
				tier = Economy.stage_rewards(region, data)[effect.stageTier]
			var kind := Resources.pick_equipment(state, data, tier, "", effect.get("category", ""))
			var reward := Resources.grant_equipment(state, player, data, kind)
			var pending: bool = reward.get("pendingEquipmentChoice", false)
			if pending and not effect.get("salvageOnDecline", true):
				state.phase.choice.salvageOnDecline = false
			return _narrate_reward(player, effect.narration, reward) and pending
		"enterCasino":
			state.phase = {"kind": "casino", "casino": {"playerId": player.id, "tileIndex": player.position, "spins": 0}}
			return _narrate(player, effect.narration)
		_:
			return Handlers.reject(state, Handlers.Registry.rejection("Unsupported map event effect: " + str(effect.type)))
	return false


func acknowledge_map_event() -> Variant:
	if state.phase.kind != "mapEventNotice" or state.phase.notice.get("rollPending", false):
		return false
	var resume: Dictionary = state.phase.notice.get("resume", {"kind": "turnComplete"})
	match resume.kind:
		"resolveTile":
			state.phase = {"kind": "turnComplete"}
			return {"resolveTile": resume.tileIndex, "checkEncounter": resume.checkEncounter}
		"turnComplete", "casino", "equipmentChoice", "mapEventScrollChoice", "mapEventEquipmentChoice", "mapEventTravelChoice", "mapEventHarmonyChoice":
			state.phase = resume
			return true
		_:
			return Handlers.reject(state, Handlers.Registry.rejection("Unsupported map event resume: " + str(resume.kind)))


func _choice_effect(phase_kind: String, effect_type: String) -> Dictionary:
	if state.phase.kind != phase_kind:
		return {}
	var choice: Dictionary = state.phase.choice
	var effects: Array = data.events.get(choice.eventKind, {}).get("effects", [])
	var i: int = choice.effectIndex
	if i < 0 or i >= effects.size() or effects[i].type != effect_type:
		return {}
	return effects[i]


func choose_map_event_scroll(instance_id: Variant) -> bool:
	var effect := _choice_effect("mapEventScrollChoice", "duplicateOwnedScroll")
	if effect.is_empty() or instance_id not in state.phase.choice.candidateIds:
		return false
	var player: Dictionary = state.players[state.phase.choice.playerId]
	for original: Dictionary in player.scrolls:
		if original.instanceId == instance_id:
			var reward := Resources.grant_scroll(state, player, data, original.kind)
			if not _narrate_reward(player, effect.selectedNarration, reward):
				return false
			state.phase = {"kind": "turnComplete"}
			return true
	return false


func choose_map_event_equipment(instance_id: Variant) -> bool:
	var effect := _choice_effect("mapEventEquipmentChoice", "exchangeEquipmentForDefense")
	if effect.is_empty():
		return false
	var choice: Dictionary = state.phase.choice
	var player: Dictionary = state.players[choice.playerId]
	if instance_id == null or instance_id == "":
		if not _narrate(player, effect.declinedNarration):
			return false
	else:
		if instance_id not in choice.candidateIds:
			return false
		var removed := Resources.remove_equipment_stats(state, player, instance_id, data)
		if removed.is_empty():
			return false
		var amount := _adjust_base_stat(player, "defense", maxi(0, int(effect.defenseBonus)))
		if not _narrate(player, effect.acceptedNarration, {"equipmentName": data.equipment[removed.kind].name, "amount": amount}):
			return false
	state.phase = {"kind": "turnComplete"}
	return true


func choose_map_event_travel(accept: Variant) -> Variant:
	var effect := _choice_effect("mapEventTravelChoice", "offerPaidTravelToNextTile")
	if effect.is_empty() or accept is not bool:
		return false
	var choice: Dictionary = state.phase.choice
	var player: Dictionary = state.players[choice.playerId]
	var index: int = choice.targetTileIndex
	if index < 0 or index >= state.map.tiles.size():
		return false
	var target: Dictionary = state.map.tiles[index]
	if target.region != state.map.tiles[player.position].region or target.type != effect.tileType:
		return false
	var price := maxi(0, int(effect.price))
	var context := {"tileLabel": target.label, "price": price}
	if not accept:
		if not _narrate(player, effect.declinedNarration, context):
			return false
		state.phase = {"kind": "turnComplete"}
		return true
	if not Economy.spend_gold(state, player, price, "event"):
		return false
	_land_at(player, target)
	if not _narrate(player, effect.acceptedNarration, context):
		return false
	state.phase = {"kind": "turnComplete"}
	return {"resolveTile": target.id}


func choose_map_event_harmony(option: Variant) -> bool:
	var effect := _choice_effect("mapEventHarmonyChoice", "offerBaseStatConversion")
	if effect.is_empty() or option not in ["attackToDefense", "defenseToAttack", "decline"]:
		return false
	var player: Dictionary = state.players[state.phase.choice.playerId]
	if option == "decline":
		if not _narrate(player, effect.declinedNarration):
			return false
	else:
		var amount := maxi(1, int(effect.amount))
		var from_attack: bool = option == "attackToDefense"
		var from_stat := "attack" if from_attack else "defense"
		var to_stat := "defense" if from_attack else "attack"
		if player["baseAttack" if from_attack else "baseDefense"] < amount:
			return false
		_adjust_base_stat(player, from_stat, -amount)
		_adjust_base_stat(player, to_stat, amount)
		if not _narrate(player, effect.convertedNarration, {"amount": amount, "fromStat": from_stat, "toStat": to_stat}):
			return false
	state.phase = {"kind": "turnComplete"}
	return true
