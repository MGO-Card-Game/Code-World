class_name VisualState
extends RefCounted

## 地图和战斗共用的落骰进度，骰面、战报和音效在同一时点揭晓。
const ROLL_LAND_AT := 0.32
const MAP_ROLL_TYPES := ["movementRolled", "springRolled", "coinRainRolled", "mapEventRolled"]
const FORGE_STRIKE_AT := 0.36
const EVOLUTION_AT := 0.60
const WHEEL_STOP_AT := 0.82
## 真·巨龙打击借用原伤害事件的前 140 ms 探爪，落爪前保持旧血量和战报。
const CLAW_LAND_AT := 0.25
const REVEAL_EVENTS := [
	"scrollGranted", "equipmentGranted", "blessingGranted",
	"scrollTransferred", "equipmentTransferred",
]


## The first matching pending event holds the value until it becomes current.
static func _player_value(player: Dictionary, pending: Array, field: String, types: Array, stat := "") -> int:
	for event: Dictionary in pending:
		if event.get("type") in types and event.get("playerId") == player.get("id"):
			if stat.is_empty() or event.get("stat") == stat:
				return int(event.from)
	return int(player.get(field, -1 if field == "position" else 0))


static func visual_hp(player: Dictionary, pending: Array, battle: Dictionary = {}) -> int:
	# PvP 伤害只记在决斗内。战斗档案显示与场上相同的血量，地图仍读取旅者生命。
	if not battle.is_empty():
		for side: String in ["a", "b"]:
			if battle.get(side + "PlayerId", "") == player.get("id") and battle.has("hp" + side.to_upper()):
				return visual_battle_hp(battle, side, pending)
	return _player_value(player, pending, "hp", ["playerHpChanged"])


static func visual_max_hp(player: Dictionary, pending: Array) -> int:
	return _player_value(player, pending, "maxHp", ["maxHpChanged"])


static func visual_base_stat(player: Dictionary, stat: String, pending: Array) -> int:
	var field := "baseAttack" if stat == "attack" else "baseDefense"
	return _player_value(player, pending, field, ["baseStatChanged"], stat)


static func visual_gold(player: Dictionary, pending: Array) -> int:
	return _player_value(player, pending, "gold", ["goldChanged"])


static func visual_position(player: Dictionary, pending: Array) -> int:
	return _player_value(player, pending, "position", ["playerMoved", "playerRetreated"])


static func visual_battle_hp(battle: Dictionary, side: String, pending: Array) -> int:
	for event: Dictionary in pending:
		if event.get("type") in ["battleDamage", "battleHealed"] and event.get("targetSide") == side:
			return int(event.hpBefore)
	return int(battle.get("hpA" if side == "a" else "hpB", 0))


static func first_of_type(events: Array, type: String) -> Dictionary:
	for event: Dictionary in events:
		if event.get("type") == type:
			return event
	return {}


static func visual_battle_round(battle: Dictionary, pending: Array) -> int:
	return int(first_of_type(pending, "battleRoundAdvanced").get("fromRound", battle.get("round", 0)))


static func visual_attacker(battle: Dictionary, pending: Array) -> String:
	return first_of_type(pending, "battleRoundAdvanced").get("fromAttacker", battle.get("attacker", ""))


static func battle_timeline(seen: Array) -> Array[Dictionary]:
	var start := 0
	for index in range(seen.size() - 1, -1, -1):
		if seen[index].get("type") == "battleStarted":
			start = index
			break
	var events: Array[Dictionary] = []
	events.assign(seen.slice(start))
	return events


static func visual_roll(role: String, events: Array, pending: Array) -> Dictionary:
	var wanted := "attackRolled" if role == "attack" else "defenseRolled"
	var pending_ids := {}
	for event: Dictionary in pending:
		pending_ids[int(event.id)] = true
	for index in range(events.size() - 1, -1, -1):
		var event: Dictionary = events[index]
		if pending_ids.has(int(event.id)):
			continue
		if event.type == wanted:
			return event
		if event.has("enemyPhase") or event.type == "battleRoundAdvanced" or (role == "defense" and event.type == "attackRolled"):
			break
	return {}


static func is_battle_ending(current_event: Dictionary, pending: Array) -> bool:
	return current_event.get("type") == "battleEnded" or not first_of_type(pending, "battleEnded").is_empty()


static func battle_with_damage(battle: Dictionary, events: Array) -> Dictionary:
	var hp_a = battle.get("hpA")
	var hp_b = battle.get("hpB")
	for event: Dictionary in events:
		# 同一次提交中可以接连击倒两种形态，此时没有中间战斗快照。
		if event.has("enemyPhase"):
			battle = battle.merged({"enemyPhase":event.enemyPhase}, true)
		if event.get("type") in ["battleDamage", "battleHealed"]:
			if event.targetSide == "a":
				hp_a = event.hpAfter
			else:
				hp_b = event.hpAfter
	if hp_a == battle.get("hpA") and hp_b == battle.get("hpB"):
		return battle
	return battle.merged({"hpA": hp_a, "hpB": hp_b}, true)


## 快照已结算到最后一步。仅在演出中还原尚未发生的放置与触发。
static func visible_traps(state: Dictionary, pending: Array) -> Dictionary:
	var traps: Dictionary = state.get("traps", {}).duplicate()
	for i in range(pending.size() - 1, -1, -1):
		var event: Dictionary = pending[i]
		match event.get("type"):
			"trapPlaced":
				traps.erase(str(int(event.tileIndex)))
			"trapTriggered":
				traps[str(int(event.tileIndex))] = {"kind":event.kind, "ownerId":event.ownerId}
	return traps


static func is_revealed(instance_id: String, pending: Array) -> bool:
	for event: Dictionary in pending:
		if event.get("type") in REVEAL_EVENTS and event.get("instanceId") == instance_id:
			return false
	return true


static func is_dragon_strike(event: Dictionary) -> bool:
	return event.get("type") == "battleDamage" and event.get("abilitySource") == "dragon" and event.get("targetSide") == "a"


static func claw_approaching(event: Dictionary, progress: float) -> bool:
	return progress < CLAW_LAND_AT and is_dragon_strike(event)


static func active_damage(current_event: Dictionary) -> Dictionary:
	return current_event if current_event.get("type") == "battleDamage" else {}


static func active_healing(current_event: Dictionary) -> Dictionary:
	return current_event if current_event.get("type") == "battleHealed" else {}


static func presentation_ready(current_event: Dictionary, pending: Array, reveal_after_event_id: Variant) -> bool:
	if reveal_after_event_id == null:
		return true
	var boundary := int(reveal_after_event_id)
	if not current_event.is_empty() and int(current_event.id) <= boundary:
		return false
	for event: Dictionary in pending:
		if int(event.id) <= boundary:
			return false
	return true
