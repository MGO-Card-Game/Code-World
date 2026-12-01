extends RefCounted

const BoardMap = preload("res://scripts/rules/map_generator.gd")
const Random = preload("res://scripts/rules/random.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")
const DEFAULTS := {
	"player1": ["赤焰旅者", "#ff7a4d"], "player2": ["苍潮旅者", "#55bde8"],
	"player3": ["岚风旅者", "#8fc58a"], "player4": ["星辉旅者", "#c89bff"],
}


static func create(seed_value: int, names: Dictionary, seats: Array) -> Dictionary:
	if seats.size() < 2 or seats.size() > DEFAULTS.size():
		return {}
	var board := BoardMap.generate(seed_value)
	var players := {}
	for seat in seats:
		if not DEFAULTS.has(seat) or players.has(seat):
			return {}
		var stages := {}
		for region: Dictionary in board.regions:
			stages[region.id] = {"laps": 0, "eliteVictories": 0, "bossKeyPurchased": false,
				"openedTreasureTileIds": [], "bossDefeated": false}
		players[seat] = {
			"id": seat, "name": names.get(seat, DEFAULTS[seat][0]), "color": DEFAULTS[seat][1],
			"hp": 20, "maxHp": 20, "baseAttack": 5, "baseDefense": 2, "gold": 50, "statPurchases": 0,
			"position": board.regions[0].entryIndex, "stageProgress": stages,
			"scrolls": [], "equipment": [], "blessings": [],
		}
	var state := {
		"players": players, "map": board, "unavailablePlayerIds": [], "turn": 1,
		"phase": {"kind": "awaitingRoll"}, "rngSeed": Random.normalize(seed_value),
		"nextInstanceId": 1, "nextEventId": 1, "history": [], "lastEvents": [],
	}
	var rolls := {}
	while true:
		var seen := {}
		for seat: String in seats:
			rolls[seat] = Random.die(state)
			seen[rolls[seat]] = true
		if seen.size() == seats.size():
			break
	var order := seats.duplicate()
	order.sort_custom(func(a: String, b: String) -> bool: return rolls[a] > rolls[b])
	state.turnOrder = order
	state.activePlayerId = order[0]
	state.startingPlayerId = order[0]
	emit(state, {"type": "gameStarted", "starterId": order[0], "rolls": rolls, "turnOrder": order.duplicate()})
	var scores := PackedStringArray()
	for seat: String in order:
		scores.append("%s %d" % [players[seat].name, rolls[seat]])
	narrate(state, "先攻投骰 %s；%s先行动。" % ["、".join(scores), players[order[0]].name])
	return state


static func emit(state: Dictionary, event: Dictionary) -> void:
	event.id = state.nextEventId
	state.nextEventId += 1
	state.lastEvents.append(event)


static func narrate(state: Dictionary, line: String, secret: Dictionary = {}) -> void:
	var entry := {"text": line}
	if not secret.is_empty():
		entry.secret = secret
	state.message = entry
	state.history.push_front(entry)
	if state.history.size() > 12:
		state.history.pop_back()
	emit(state, entry.merged({"type": "narration"}))


static func region_at(board: Dictionary, position: int) -> Dictionary:
	for region: Dictionary in board.regions:
		if region.id == board.tiles[position].region:
			return region
	return {}


static func boss_unlocked(player: Dictionary, region: Dictionary) -> bool:
	for requirement: Dictionary in region.requirements:
		if player.stageProgress[region.id][requirement.type] < requirement.target:
			return false
	return true


static func bonus(player: Dictionary, type: String, target := "") -> int:
	var total := 0
	for item: Dictionary in player.equipment:
		for modifier: Dictionary in Catalog.equipment_info(item.kind).modifiers:
			if modifier.type == type and modifier.get("stat", modifier.get("die", "")) == target:
				total += int(modifier.value)
	return total


static func derived(player: Dictionary) -> Dictionary:
	var capacity := 1
	for stage: Dictionary in player.stageProgress.values():
		capacity += int(stage.bossDefeated)
	return {
		"attack": maxi(0, int(player.baseAttack) + bonus(player, "statBonus", "attack")),
		"defense": maxi(0, int(player.baseDefense) + bonus(player, "statBonus", "defense")),
		"blessingCapacity": capacity,
		"movementSides": maxi(2, 6 + bonus(player, "dieSides", "movement")),
		"movementDiceCount": maxi(1, 1 + bonus(player, "diceCount", "movement")),
	}
