extends RefCounted

const BoardMap = preload("res://scripts/shared/rules/map.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Checks = preload("res://scripts/shared/rules/event_checks.gd")
const Growth = preload("res://scripts/shared/rules/growth.gd")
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


func _weapon(player: Dictionary) -> Dictionary:
	for item: Dictionary in player.equipment:
		if data.equipment[item.kind].category == "weapon":
			return item
	return {}


func resolve_random_map_event(player: Dictionary, region: String) -> bool:
	var pool: Array = data.pools.regions[region].events
	if pool.is_empty():
		return Handlers.reject(state, Handlers.Registry.rejection("Empty map event pool: " + region))
	var kind := Weighted.pick_weighted(state, pool)
	var weapon := {}
	if kind == "lakeGoddess":
		weapon = _weapon(player)
		if weapon.is_empty():
			# 只在实际抽中女神后补抽一次，保留原地区池的顺序与相对权重。
			var alternatives := pool.filter(func(row): return row[0] != "lakeGoddess" and row[1] > 0)
			if alternatives.is_empty():
				return Handlers.reject(state, Handlers.Registry.rejection("No alternative lake event: " + region))
			kind = Weighted.pick_weighted(state, alternatives)
	if kind in ["coinRain", "scrollCollector", "lakeGoddess"] or data.events[kind].has("checks"):
		# 先揭晓事件。只有落地玩家提交选择后才能扣款、投骰或抽取替换牌。
		var pending := {"playerId": player.id, "kind": kind, "lines": []}
		match kind:
			"coinRain": pending.rollPending = true
			"scrollCollector": pending.exchangePending = true
			"lakeGoddess": pending.lakeWeaponId = weapon.instanceId
			_: pending.checkPending = true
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


func _narrate(player: Dictionary, binding: Dictionary, details: Dictionary = {}) -> bool:
	var id: String = binding.get("handler", "")
	var context := details.merged({"playerName": player.name})
	var result := Handlers.registry.dispatch(id, [context], data)
	if not result.ok:
		return Handlers.reject(state, result)
	State.add_history(state, result.value, {}, data.limits.history)
	return true


func _narrate_reward(player: Dictionary, binding: Dictionary, reward: Dictionary) -> bool:
	return not reward.is_empty() and _narrate(player, binding, {"rewardName": reward.name})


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
	if notice.kind != "coinRain" or not notice.get("rollPending", false) or notice.playerId != State.landing_player_id(state):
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


## 选择数量和勾选手牌都在本席完成。房主一次校验整批实例，只按提交顺序抽取。
func exchange_event_scrolls(ids: Variant) -> bool:
	if state.phase.kind != "mapEventNotice" or ids is not Array:
		return false
	var notice: Dictionary = state.phase.notice
	if notice.kind != "scrollCollector" or not notice.get("exchangePending", false) \
			or notice.playerId != State.landing_player_id(state) or ids.size() > data.events.scrollCollector.exchangeLimit:
		return false
	var player: Dictionary = state.players[notice.playerId]
	if ids.is_empty():
		State.add_history(state, "%s向卷轴收藏家道别，保留了手中的卷轴。" % player.name, {}, data.limits.history)
		state.phase = {"kind": "turnComplete"}
		return true
	var picked := Resources.Hand.selection(player.scrolls, ids)
	if picked.is_empty():
		return false
	var pools := Resources.Rarity.group_by_rarity(data.pools.scrolls, data.scrolls)
	for card: Dictionary in picked.values():
		if not pools.has(Resources.Hand.exchange_rarity(card.kind, data)):
			return Handlers.reject(state, Handlers.Registry.rejection("Missing exchange pool for " + card.kind))
	# 交付不算施放。先移出全部旧牌，满手时等量补回也不会触发弃牌。
	player.scrolls = player.scrolls.filter(func(card): return not picked.has(card.instanceId))
	var exchanges := []
	var summary := PackedStringArray()
	for id: String in ids:
		var offered: String = picked[id].kind
		var info: Dictionary = data.scrolls[offered]
		var pool: Array = pools[Resources.Hand.exchange_rarity(offered, data)]
		var received: String = pool[State.roll_die(state, pool.size()) - 1]
		Resources.grant_scroll(state, player, data, received)
		exchanges.append({"offered": offered, "received": received})
		summary.append("「%s」换「%s」" % [info.name, data.scrolls[received].name])
	# 结果页和回座快照保留逐张对应关系，重复牌分别展示。
	notice.erase("exchangePending")
	notice.exchanges = exchanges
	notice.lines = [{"text": "收藏家从木箱里摸出 %d 张卷轴推过来。“是赚是赔，全看你的手气。”" % exchanges.size()}]
	State.add_history(state, "%s在卷轴收藏家处用%s。" % [player.name, "、".join(summary)], {}, data.limits.history)
	return true


## 银色和诚实路线原地保留武器，避免重复触发穿脱效果。金色只发一笔事件金币。
func choose_lake_goddess(option: Variant) -> bool:
	if state.phase.kind != "mapEventNotice" or option not in ["gold", "silver", "honest"]:
		return false
	var notice: Dictionary = state.phase.notice
	if notice.kind != "lakeGoddess" or not notice.has("lakeWeaponId") or notice.playerId != State.landing_player_id(state):
		return false
	var player: Dictionary = state.players[notice.playerId]
	var weapon := _weapon(player)
	if weapon.is_empty() or weapon.instanceId != notice.lakeWeaponId:
		return false
	var event: Dictionary = data.events.lakeGoddess
	var result := {"option": option, "weaponKind": weapon.kind}
	var title: String = data.equipment[weapon.kind].name
	var summary: String
	match option:
		"gold":
			if Resources.remove_equipment_stats(state, player, weapon.instanceId, data).is_empty():
				return false
			result.goldBefore = player.gold
			result.gold = Economy.grant_gold(state, player, event.gold, "event", data)
			summary = "选择金色武器，失去「%s」，获得 %d 金币" % [title, result.gold]
		"silver":
			weapon.lakeAttackBonus = int(weapon.get("lakeAttackBonus", 0)) + int(event.weaponAttack)
			result.bonus = weapon.lakeAttackBonus
			summary = "选择银色武器，取回「%s」，武器攻击 +%d" % [title, event.weaponAttack]
		"honest":
			result.hpBefore = player.hp
			result.maxHpBefore = player.maxHp
			Growth.increase_max_hp(state, player, event.maxHp, event.heal, "event")
			result.hpAfter = player.hp
			summary = "诚实回答，取回「%s」，生命上限 +%d，回复 %d 点生命" % [title, event.maxHp, player.hp - result.hpBefore]
	notice.erase("lakeWeaponId")
	notice.lakeResult = result
	notice.lines = [{"text": event.outcomes[option]}]
	State.add_history(state, "%s遇见湖中女神，%s。" % [player.name, summary], {}, data.limits.history)
	return true


func choose_map_event_check(option: Variant) -> bool:
	if state.phase.kind != "mapEventNotice" or option is not String:
		return false
	var notice: Dictionary = state.phase.notice
	if not notice.get("checkPending", false) or notice.playerId != State.landing_player_id(state):
		return false
	var event: Dictionary = data.events[notice.kind]
	var choice: Dictionary = event.checks.get(option, {})
	if choice.is_empty():
		return false
	var player: Dictionary = state.players[notice.playerId]
	var price := int(choice.get("price", 0))
	if price > 0 and not Economy.spend_gold(state, player, price, "event"):
		return false
	var result := Checks.roll(state, player, choice, data)
	if result.is_empty():
		return false
	notice.revealAfterEventId = state.lastEvents.back().id
	var outcome: Dictionary = choice.success if result.passed else choice.failure
	var changes := PackedStringArray()
	if price > 0:
		changes.append("支付 %d 金币" % price)
	if outcome.has("hp"):
		var delta := _apply_hp(player, outcome.hp)
		changes.append("生命 %+d" % delta if delta else ("生命已满" if outcome.hp > 0 else "保留 1 点生命"))
	if outcome.has("gold"):
		var gold := Economy.grant_gold(state, player, outcome.gold, "event", data)
		changes.append("获得 %d 金币" % gold)
	# 回座没有 lastEvents。保留骰面、成败和实际收支，确认只关闭通知。
	result.option = option
	result.changes = "，".join(changes)
	notice.erase("checkPending")
	notice.check = result
	notice.lines = [{"text": outcome.text}]
	State.add_history(state, "%s在「%s」选择%s，%s，检定%s。%s。" % [
		player.name, event.name, choice.name, Checks.formula(result), "成功" if result.passed else "失败",
		result.changes], {}, data.limits.history)
	return true


func _apply_hp(player: Dictionary, delta: int, minimum_hp := 1) -> int:
	var before: int = player.hp
	player.hp = clampi(before + delta, clampi(minimum_hp, 0, before), player.maxHp)
	if player.hp != before:
		State.emit(state, {"type": "playerHpChanged", "playerId": player.id, "from": before, "to": player.hp,
			"maxHp": player.maxHp, "reason": "event"})
	return int(player.hp) - before


func _change_hp(player: Dictionary, effect: Dictionary) -> void:
	var context := _resolve_amount(effect.amount)
	var value := maxi(0, context.amount)
	context.amount = absi(_apply_hp(player, value if effect.type == "heal" else -value, effect.get("minimumHp", 1)))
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
		if donor_id == player.id or State.finished(state, donor_id) or donor.scrolls.is_empty():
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


## 权限校验和确认入口共用同一份待办判断，不能在选择前直接关闭事件。
static func notice_action(notice: Dictionary) -> String:
	if notice.get("rollPending", false): return "rollCoinRain"
	if notice.get("checkPending", false): return "chooseMapEventCheck"
	if notice.get("exchangePending", false): return "exchangeEventScrolls"
	if notice.has("lakeWeaponId"): return "chooseLakeGoddess"
	return "acknowledgeMapEvent"


func acknowledge_map_event() -> Variant:
	if state.phase.kind != "mapEventNotice" or notice_action(state.phase.notice) != "acknowledgeMapEvent":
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
