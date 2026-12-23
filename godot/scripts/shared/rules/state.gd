extends RefCounted

const BoardMap = preload("res://scripts/shared/rules/map.gd")
const Random = preload("res://scripts/shared/rules/random.gd")
const Rarity = preload("res://scripts/shared/rules/content/rarity.gd")


static func deal_cursor(seed_value: int, data: Dictionary, turn := 0) -> Dictionary:
	var seeds: Dictionary = data.initial.dealSeeds
	var mixed := Random.normalize(seed_value) ^ ((turn * int(seeds.turnStep)) & 0xffffffff)
	return {"rngSeed": Random.normalize(mixed * int(seeds.factor))}


static func create_initial_game(seed_value: int, names: Dictionary, seats: Array, data: Dictionary) -> Dictionary:
	var defaults: Dictionary = data.initial.defaults
	if seats.size() < 2 or seats.size() > defaults.size():
		return {}
	var board := BoardMap.generate_map(seed_value, data.map)
	var players := {}
	for seat in seats:
		if not defaults.has(seat) or players.has(seat):
			return {}
		var player: Dictionary = data.initial.player.duplicate(true)
		player.merge({"id": seat, "name": names.get(seat, defaults[seat].name),
			"color": defaults[seat].color, "position": board.regions[0].entryIndex})
		players[seat] = player
	var state := {
		"players": players, "map": board, "unavailablePlayerIds": [], "finishOrder": [], "turn": 1,
		"phase": {"kind": "awaitingRoll"}, "rngSeed": Random.normalize(seed_value),
		"nextInstanceId": 1, "nextEventId": 1, "history": [], "lastEvents": [],
	}
	var rolls := {}
	while true:
		var seen := {}
		for seat: String in seats:
			rolls[seat] = roll_die(state, data.limits.baseDie)
			seen[rolls[seat]] = true
		if seen.size() == seats.size():
			break
	var order := seats.duplicate()
	order.sort_custom(func(a: String, b: String) -> bool: return rolls[a] > rolls[b])
	state.turnOrder = order
	state.activePlayerId = order[0]
	state.startingPlayerId = order[0]
	# 起手牌是初始资源，随各席快照发放。单独的随机序列不挤占先攻、移动和后续奖励。
	var hand: Dictionary = data.initial.openingHand
	var deal := deal_cursor(seed_value, data)
	for seat: String in seats:
		for i in int(hand.count):
			var kind := Rarity.pick_by_rarity(deal, data.pools.scrolls, data.scrolls, data.rarity.order, hand.weights)
			players[seat].scrolls.append({"instanceId": make_instance_id(state, "scroll"), "kind": kind})
	emit(state, {"type": "gameStarted", "starterId": order[0], "rolls": rolls, "turnOrder": order.duplicate()})
	var scores := PackedStringArray()
	for seat: String in order:
		scores.append("%s %d" % [players[seat].name, rolls[seat]])
	add_history(state, "先攻投骰 %s；%s先行动。" % ["、".join(scores), players[order[0]].name], {}, data.limits.history)
	return state


static func emit(state: Dictionary, event: Dictionary) -> void:
	event.id = state.nextEventId
	state.nextEventId += 1
	state.lastEvents.append(event)


static func add_history(state: Dictionary, line: String, secret: Dictionary, history_limit: int) -> void:
	var entry := {"text": line}
	if not secret.is_empty():
		entry.secret = secret
	state.message = entry
	state.history.push_front(entry)
	if state.history.size() > history_limit:
		state.history.pop_back()
	emit(state, entry.merged({"type": "narration"}))


static func next_random(state: Dictionary) -> float:
	return Random.unit(state)


static func roll_die(state: Dictionary, sides: int) -> int:
	return Random.index(state, sides) + 1


static func clone_game_state(state: Dictionary) -> Dictionary:
	var dynamic := state.duplicate()
	dynamic.erase("map")
	var result := dynamic.duplicate(true)
	result.map = state.map
	return result


static func make_instance_id(state: Dictionary, prefix: String) -> String:
	var id := "%s-%d" % [prefix, state.nextInstanceId]
	state.nextInstanceId += 1
	return id


## 太空步可以让其他玩家结算落点。期间回合归属、掷骰记录和交易额度仍属于出牌者。
static func landing_player_id(state: Dictionary) -> String:
	return state.get("landingPlayerId", state.activePlayerId)


static func finished(state: Dictionary, seat: String) -> bool:
	return seat in state.get("finishOrder", [])


static func next_player_id(state: Dictionary) -> String:
	var order: Array = state.turnOrder
	var index := order.find(state.activePlayerId)
	for offset in range(1, order.size() + 1):
		var candidate: String = order[(index + offset) % order.size()]
		if not finished(state, candidate) and candidate not in state.get("unavailablePlayerIds", []):
			return candidate
	return ""
