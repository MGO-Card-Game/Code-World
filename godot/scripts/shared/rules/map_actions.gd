extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const BoardMap = preload("res://scripts/shared/rules/map.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Economy = preload("res://scripts/shared/rules/economy.gd")
const Movement = preload("res://scripts/shared/rules/movement.gd")
const Stages = preload("res://scripts/shared/rules/stages.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Handlers = preload("res://scripts/shared/rules/handlers.gd")
const Random = preload("res://scripts/shared/rules/random.gd")

var draft: Dictionary
var rules: Dictionary


func _init(state: Dictionary, data: Dictionary) -> void:
	draft = state
	rules = data


## 写入这次行动原有的手记，避免额外的旁白事件。达标后继续绕行不重复报进度。
static func _movement_ending(player: Dictionary, region: Dictionary, before: int) -> String:
	var laps: int = player.stageProgress[region.id].laps
	for req: Dictionary in region.requirements:
		if req.type == "laps" and before < req.target and laps > before:
			var note := "。%s绕场进度 %d/%d" % [region.name, mini(laps, req.target), req.target]
			return note + ("，已满足首领挑战条件。" if Stages.stage_boss_unlocked(player, region) else "。")
	return "。"


static func roll_movement(state: Dictionary, data: Dictionary, action: Dictionary) -> bool:
	if state.phase.kind != "awaitingRoll":
		return false
	var player: Dictionary = state.players[state.activePlayerId]
	if Selectors.movement_roll_blocked(state, data):
		return false
	var stats := Selectors.derived(player, data)
	var spec := Selectors.movement_roll_spec(player, stats, data)
	if not spec.ok:
		return Handlers.reject(state, spec)
	var chosen := spec.has("choice")
	if chosen != action.has("distance"):
		return false
	var roll: int
	if chosen:
		# 选点提交的是扣减后的步数。按当前装备重新校验，不相信客户端的落点。
		if not _integer_between(action.distance, spec.choice.minSteps, spec.choice.maxSteps):
			return false
		roll = int(action.distance)
	else:
		var dice := []
		var raw := 0
		if player.has("forcedMovementRoll"):
			raw = player.forcedMovementRoll
			dice.append(raw)
		else:
			for i in int(stats.movementDiceCount):
				var face := maxi(spec.minimumRoll, State.roll_die(state, stats.movementSides))
				dice.append(face)
				raw += face
		roll = maxi(1, raw - spec.penalty)
		State.emit(state, {"type": "movementRolled", "playerId": player.id, "value": roll, "sides": stats.movementSides, "dice": dice})
	player.erase("forcedMovementRoll")
	player.erase("nextMovementRollPenalty")
	var origin: int = player.position
	state.lastMovementRoll = roll
	state.movementOrigin = origin
	var travel := Movement.advance_along_loop(state, player, roll)
	var moved := {"type": "playerMoved", "playerId": player.id, "from": origin, "to": player.position}
	if chosen or travel.steps != roll:
		moved.steps = travel.steps
	State.emit(state, moved)
	var line := "%s掷出 %d，抵达「%s」" % [player.name, roll, travel.targetTile.label]
	if chosen:
		line = "%s发动「%s」，选择 %d 步，前进 %d 格抵达「%s」" % [
			player.name, data.blessings.steadyAdvance.name, roll, travel.steps, travel.targetTile.label]
	State.add_history(state, line + _movement_ending(player, travel.region, travel.lapsBefore), {}, data.limits.history)
	if travel.passedCamp:
		Stages.rest_at_stage_camp(state, player, travel.region, data)
	return _settle_movement_destination(state, player, travel, data)


static func _settle_movement_destination(state: Dictionary, player: Dictionary, travel: Dictionary, data: Dictionary, check_encounter := true) -> bool:
	if travel.interceptedAtGate:
		_present_boss_gate(state, player, travel.region, "arrival")
		return true
	return Tiles.resolve_tile(state, travel.targetTile, check_encounter, data)


static func _present_boss_gate(state: Dictionary, player: Dictionary, region: Dictionary, source: String) -> void:
	# 主动查看后回到原阶段。抵达时先结算移动，卷轴保留的骰权由 ActionResult 恢复。
	var resume: String = state.phase.kind if source == "standing" else "turnComplete"
	state.phase = {"kind": "bossGateChoice", "choice": {"playerId": player.id, "stageId": region.id,
		"gateTileIndex": region.gateIndex, "bossEnemyId": region.bossEnemyId, "source": source, "resume": resume}}


static func open_boss_gate(state: Dictionary, data: Dictionary) -> bool:
	var player: Dictionary = state.players.get(state.activePlayerId, {})
	if player.is_empty() or not Stages.can_open_boss_gate(state, player):
		return false
	var region := BoardMap.region_for_position(state.map, player.position)
	_present_boss_gate(state, player, region, "standing")
	State.add_history(state, "%s在「%s」守关门前查看首领入口。" % [player.name, region.name], {}, data.limits.history)
	return true


static func _gate_region(state: Dictionary, player: Dictionary, choice: Dictionary) -> Dictionary:
	if player.is_empty() or player.position != choice.gateTileIndex:
		return {}
	var index := Stages.stage_index(state.map, choice.stageId)
	return state.map.regions[index] if index >= 0 else {}


static func buy_boss_key(state: Dictionary, data: Dictionary) -> bool:
	if state.phase.kind != "bossGateChoice":
		return false
	var choice: Dictionary = state.phase.choice
	var player: Dictionary = state.players.get(choice.playerId, {})
	var region := _gate_region(state, player, choice)
	if region.is_empty() or not Stages.stage_boss_unlocked(player, region):
		return false
	var progress: Dictionary = player.stageProgress[region.id]
	var price := Economy.boss_key_price(state.map, region.id, data)
	if progress.bossKeyPurchased or not Economy.spend_gold(state, player, price, "bossKey"):
		return false
	progress.bossKeyPurchased = true
	State.add_history(state, "%s花费 %d 金币购买了%s的首领钥匙。" % [player.name, price, region.name], {}, data.limits.history)
	return true


static func choose_boss_challenge(state: Dictionary, challenge: Variant, data: Dictionary) -> bool:
	if state.phase.kind != "bossGateChoice" or challenge is not bool:
		return false
	var choice: Dictionary = state.phase.choice
	var player: Dictionary = state.players.get(choice.playerId, {})
	var region := _gate_region(state, player, choice)
	if region.is_empty():
		return false
	if not challenge:
		state.phase = {"kind": choice.resume}
		State.add_history(state, "%s暂不挑战%s首领，继续整备。" % [player.name, region.name], {}, data.limits.history)
		return true
	if not Stages.stage_boss_unlocked(player, region) or not player.stageProgress[region.id].bossKeyPurchased:
		return false
	return Pve.start_battle(state, player, "boss", choice.bossEnemyId, data,
		{"stageId": region.id, "tileIndex": choice.gateTileIndex})


func _log(line: String) -> void:
	State.add_history(draft, line, {}, rules.limits.history)


func use_map_scroll(action: Dictionary) -> bool:
	if draft.phase.kind not in ["awaitingRoll", "turnComplete"]:
		return false
	var player: Dictionary = draft.players[draft.activePlayerId]
	for card: Dictionary in player.scrolls:
		if card.instanceId == action.get("instanceId"):
			var definition: Dictionary = rules.scrolls[card.kind]
			if "map" not in definition.timings:
				return false
			if Catalog.is_movement_scroll(card.kind):
				if Selectors.movement_scroll_blocked(draft, rules):
					return false
				draft.usedMovementScroll = true
			return _play_map_card(player, card, definition, action) and _equipment_scroll_use(player, card.kind)
	return false


func _play_map_card(player: Dictionary, card: Dictionary, definition: Dictionary, action: Dictionary) -> bool:
	for index in definition.effects.size():
		var effect: Dictionary = definition.effects[index]
		match effect.type:
			"chooseMovement", "advanceTiles":
				return _walk(player, card, effect, action.get("distance"))
			"teleport", "teleportAnywhere", "returnToCamp", "returnToPreviousPosition":
				return _teleport(player, card, effect, action)
			"targetPlayer":
				return _start_target_choice(player, card, effect, index)
	return _play_healing_card(player, card, definition)


static func _integer_between(value: Variant, lower: int, upper: int) -> bool:
	return typeof(value) in [TYPE_INT, TYPE_FLOAT] and value >= lower and value <= upper and value == floor(value)


func _settle_scroll_destination(player: Dictionary, travel: Dictionary, check_encounter := true) -> bool:
	# 落点可能先进入相遇、商栈或战斗，等全部结算完再恢复原来的掷骰机会。
	if draft.phase.kind == "awaitingRoll":
		draft.resumeRollAfterScroll = true
	if player.id != draft.activePlayerId:
		draft.landingPlayerId = player.id
	return _settle_movement_destination(draft, player, travel, rules, check_encounter)


func _walk(player: Dictionary, card: Dictionary, effect: Dictionary, distance: Variant) -> bool:
	var chosen: bool = effect.type == "chooseMovement"
	var steps: int
	if chosen:
		var sides := Selectors.movement_dice(player, rules).y
		if not _integer_between(distance, 1, sides):
			return false
		steps = int(distance)
	else:
		steps = maxi(1, floori(effect.distance))
	Resources.consume_scroll(draft, player, card.instanceId)
	var origin: int = player.position
	var travel := Movement.advance_along_loop(draft, player, steps)
	State.emit(draft, {"type": "playerMoved", "playerId": player.id, "from": origin, "to": player.position, "steps": travel.steps})
	var detail := "指定 %d 步，前进 %d 格抵达" % [distance, travel.steps] if chosen else "前进 %d 格抵达" % travel.steps
	_log("%s使用%s，%s「%s」%s" % [player.name, rules.scrolls[card.kind].name, detail, travel.targetTile.label,
		_movement_ending(player, travel.region, travel.lapsBefore)])
	if travel.passedCamp:
		Stages.rest_at_stage_camp(draft, player, travel.region, rules)
	return _settle_scroll_destination(player, travel)


func _teleport(player: Dictionary, card: Dictionary, effect: Dictionary, action: Dictionary) -> bool:
	var origin: int = player.position
	var region := BoardMap.region_for_position(draft.map, origin)
	var target: int
	var message: String
	match effect.type:
		"teleport":
			if not _integer_between(action.get("distance"), 1, effect.maxDistance):
				return false
			target = Movement.relative_position(region, origin, action.distance)
			message = "，跃至「%s」"
		"teleportAnywhere":
			if not _integer_between(action.get("targetPosition"), region.startIndex, region.endIndex):
				return false
			target = int(action.targetPosition)
			message = "，传送至「%s」"
		"returnToCamp":
			target = region.entryIndex
			message = "传送回「%s」"
		"returnToPreviousPosition":
			if not _integer_between(player.get("previousStopPosition"), region.startIndex, region.endIndex) or player.previousStopPosition == origin:
				return false
			target = player.previousStopPosition
			message = "回到「%s」，重新触发落点"
		_:
			return false
	Resources.consume_scroll(draft, player, card.instanceId)
	var laps_before: int = player.stageProgress[region.id].laps
	if effect.type == "returnToCamp":
		player.stageProgress[region.id].laps += 1
	var travel := Movement.land_directly_at(draft, player, region, target, rules)
	travel.region = region
	State.emit(draft, {"type": "playerMoved", "playerId": player.id, "from": origin, "to": target})
	var line := "%s使用%s" % [player.name, rules.scrolls[card.kind].name] + message % travel.targetTile.label
	_log(line + _movement_ending(player, region, laps_before))
	return _settle_scroll_destination(player, travel)


func _equipment_scroll_use(player: Dictionary, kind: String) -> bool:
	var lose_hp := func(amount: int, line: String) -> void:
		var before: int = player.hp
		player.hp = maxi(1, before - maxi(0, amount))
		if player.hp != before:
			State.emit(draft, {"type": "playerHpChanged", "playerId": player.id, "from": before, "to": player.hp,
				"maxHp": player.maxHp, "reason": "equipment"})
			_log(line)
	for item: Dictionary in player.equipment.duplicate():
		var hooks: Dictionary = rules.equipment[item.kind].get("effects", {})
		if hooks.has("onScrollUsed"):
			var context := {"state": draft, "player": player, "item": item, "scroll": kind, "loseHp": lose_hp}
			var result := Handlers.dispatch_effect(hooks.onScrollUsed, context, rules)
			if not result.ok:
				return Handlers.reject(draft, result)
	return true


func _play_healing_card(player: Dictionary, card: Dictionary, definition: Dictionary) -> bool:
	var forfeit := false
	for effect: Dictionary in definition.effects:
		match effect.type:
			"heal":
				if effect.amount > 0 and player.hp >= player.maxHp:
					return false
			"forfeitMovement":
				if not _spend_movement():
					return false
				forfeit = true
			_:
				return Handlers.reject(draft, Handlers.Registry.rejection("Unsupported map scroll effect: " + str(effect.type)))
	Resources.consume_scroll(draft, player, card.instanceId)
	var initial_hp: int = player.hp
	for effect: Dictionary in definition.effects:
		if effect.type == "heal":
			var before: int = player.hp
			player.hp = mini(player.maxHp, before + maxi(0, effect.amount))
			if player.hp > before:
				State.emit(draft, {"type": "playerHpChanged", "playerId": player.id, "from": before,
					"to": player.hp, "maxHp": player.maxHp, "reason": "scroll"})
	if forfeit:
		draft.phase = {"kind": "turnComplete"}
	_log("%s使用%s，恢复 %d 点生命%s。" % [player.name, definition.name, int(player.hp) - initial_hp, "，放弃本回合的移动骰" if forfeit else ""])
	return true


## 猎踪靴只禁止投掷。仍未用掉的机会可以由其他卷轴放弃或代替，之后换鞋也不再补回。
func _spend_movement() -> bool:
	if draft.phase.kind != "awaitingRoll" and not draft.has("resumeRollAfterScroll"):
		return false
	draft.erase("resumeRollAfterScroll")
	return true


func _start_target_choice(player: Dictionary, card: Dictionary, effect: Dictionary, index: int) -> bool:
	var apply: Dictionary = effect.apply
	var resume: String = draft.phase.kind
	if apply.type in ["swapPositions", "startPvpBattle"] and not _spend_movement():
		return false
	var candidates := []
	for id: String in draft.turnOrder:
		if id == player.id and not effect.get("allowSelf", false):
			continue
		var other: Dictionary = draft.players[id]
		match apply.type:
			"startPvpBattle":
				if id in draft.unavailablePlayerIds: continue
			"stealRandomScroll", "forceDiscardScroll":
				if other.scrolls.is_empty(): continue
			"swapPositions":
				if draft.map.tiles[other.position].region != draft.map.tiles[player.position].region: continue
		candidates.append(id)
	if candidates.is_empty():
		return false
	Resources.consume_scroll(draft, player, card.instanceId)
	draft.phase = {"kind": "scrollTargetChoice", "choice": {"playerId": player.id, "candidateIds": candidates,
		"scrollKind": card.kind, "effectIndex": index, "resume": resume}}
	_log("%s打出%s，正在选择目标。" % [player.name, rules.scrolls[card.kind].name])
	return true


func choose_scroll_target(target_id: Variant) -> bool:
	if draft.phase.kind != "scrollTargetChoice":
		return false
	var choice: Dictionary = draft.phase.choice
	if target_id not in choice.candidateIds:
		return false
	var player: Dictionary = draft.players.get(choice.playerId, {})
	var target: Dictionary = draft.players.get(target_id, {})
	var definition: Dictionary = rules.scrolls[choice.scrollKind]
	if player.is_empty() or target.is_empty() or not _integer_between(choice.effectIndex, 0, definition.effects.size() - 1):
		return false
	var effect: Dictionary = definition.effects[choice.effectIndex]
	if effect.type != "targetPlayer" or (target_id == player.id and not effect.get("allowSelf", false)):
		return false
	# 亮牌时还没有目标。选人通过校验后，先公布双方和已打出的卷轴，再结算移动、决斗或弃牌。
	State.emit(draft, {"type": "scrollTargeted", "playerId": player.id, "targetId": target.id, "kind": choice.scrollKind})
	draft.phase = {"kind": choice.resume}
	return _apply_target_effect(player, target, effect.apply, definition.name, choice.resume)


func _apply_target_effect(player: Dictionary, target: Dictionary, apply: Dictionary, title: String, resume: String) -> bool:
	match apply.type:
		"stealGold":
			var amount := Economy.transfer_gold(draft, target, player, apply.amount, "event")
			if amount > 0:
				_log("%s用%s从%s身上勒索到 %d 金币。" % [player.name, title, target.name, amount])
			else:
				_log("%s掏不出一枚金币，%s落了空。" % [target.name, title])
		"forceMovementRoll":
			target.forcedMovementRoll = apply.value
			_log("%s被%s的%s缠住，下一次掷骰移动只能走 %d 格。" % [target.name, player.name, title, apply.value])
		"penalizeMovementRoll":
			target.nextMovementRollPenalty = int(target.get("nextMovementRollPenalty", 0)) + int(apply.amount)
			_log("%s中了%s的%s，下一次掷骰移动结果 -%d。" % [target.name, player.name, title, apply.amount])
		"pushBack":
			# 沿环路倒退，只结算实际落点。相遇战败退仍使用不触发落点的 Movement.push_back。
			var origin: int = target.position
			var region := BoardMap.region_for_position(draft.map, origin)
			var laps_before: int = target.stageProgress[region.id].laps
			var steps := -int(apply.distance)
			var tile := Movement.relative_position(region, origin, steps)
			State.emit(draft, {"type": "playerMoved", "playerId": target.id, "from": origin, "to": tile, "steps": steps})
			var travel := Movement.land_directly_at(draft, target, region, tile, rules)
			travel.region = region
			var who: String = "自己" if target.id == player.id else target.name
			_log("%s使用%s，让%s后退 %d 格，抵达「%s」%s" % [player.name, title, who, apply.distance, travel.targetTile.label,
				_movement_ending(target, region, laps_before)])
			return _settle_scroll_destination(target, travel, false)
		"swapPositions":
			var origin: int = player.position
			draft.movementOrigin = origin
			player.position = target.position
			target.position = origin
			State.emit(draft, {"type": "playerMoved", "playerId": player.id, "from": origin, "to": player.position})
			State.emit(draft, {"type": "playerMoved", "playerId": target.id, "from": player.position, "to": origin})
			var tile: Dictionary = draft.map.tiles[player.position]
			_log("%s用%s与%s交换了位置，落在「%s」。" % [player.name, title, target.name, tile.label])
			return Tiles.resolve_tile(draft, tile, true, rules)
		"startPvpBattle":
			_log("%s以%s向%s发起决斗，双方原地进入战斗。" % [player.name, title, target.name])
			return Pve.start_battle(draft, player, "pvp", target.id, rules, {"pvpResume": "turnComplete"})
		"stealRandomScroll", "forceDiscardScroll":
			if target.scrolls.is_empty():
				_log("%s已经没有卷轴，%s的%s落了空。" % [target.name, player.name, title])
			elif apply.type == "stealRandomScroll":
				var index := Random.index(draft, target.scrolls.size())
				var scroll := Resources.transfer_public_scroll(draft, target, player, index, "plunder", rules)
				_log("%s用%s从%s手中随机抽走了「%s」。" % [player.name, title, target.name, scroll])
			else:
				var ids: Array = target.scrolls.map(func(card: Dictionary) -> String: return card.instanceId)
				draft.phase = {"kind": "scrollDiscardChoice", "choice": {"sourcePlayerId": player.id, "targetPlayerId": target.id,
					"candidateIds": ids, "scrollName": title, "resume": resume}}
				_log("%s受到%s的%s影响，必须弃掉一张卷轴。" % [target.name, player.name, title])
		_:
			return Handlers.reject(draft, Handlers.Registry.rejection("Unsupported targeted scroll effect: " + str(apply.type)))
	return true


func choose_scroll_discard(id: Variant) -> bool:
	if draft.phase.kind != "scrollDiscardChoice" or id is not String:
		return false
	var choice: Dictionary = draft.phase.choice
	var target: Dictionary = draft.players.get(choice.targetPlayerId, {})
	if id not in choice.candidateIds or target.is_empty():
		return false
	var kind := Resources.consume_scroll(draft, target, id)
	if kind.is_empty():
		return false
	draft.phase = {"kind": choice.resume}
	_log("%s因%s弃掉了%s。" % [target.name, choice.scrollName, rules.scrolls[kind].name])
	return true
