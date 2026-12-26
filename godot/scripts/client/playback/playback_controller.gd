class_name PlaybackController
extends RefCounted

const Beats = preload("res://scripts/client/playback/event_beats.gd")
const Queue = preload("res://scripts/client/playback/event_queue.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")

var queue := Queue.new()
var _caption := ""
var _live_battle := false
var _remembered_battle: Dictionary = {}
var _remembered_battle_enemy: Dictionary = {}
var _settled_map := {}
var battle_instance := 0

var lingering_battle: Dictionary:
	get:
		if not _remembered_battle.is_empty() and not Visual.first_of_type(queue.pending_events(), "battleStarted").is_empty():
			return {}
		var battle := _remembered_battle
		if not _live_battle:
			if battle.is_empty() or not Visual.is_battle_ending(queue.current_event(), queue.pending_events()):
				return {}
			battle = Visual.battle_with_damage(battle, Visual.battle_timeline(queue.seen_events()))
		# 房主已处理完整轮次。复活事件播放前仍使用第一阶段的名称、血条与立绘。
		if battle.has("enemyPhase") and queue.pending_events().any(func(e): return e.has("enemyPhase")):
			battle = battle.duplicate()
			battle.erase("enemyPhase")
			battle.erase("dragonStrikeUsed")
		return battle

var lingering_battle_enemy: Dictionary:
	get:
		var battle := lingering_battle
		if battle.is_empty():
			return {}
		for event: Dictionary in queue.pending_events():
			if event.has("enemyBefore"):
				return event.enemyBefore
		return _remembered_battle_enemy


func _init() -> void:
	queue.event_started.connect(_on_event_started)
	queue.restarted.connect(_clear_presentation)


func sync_state(state: Dictionary) -> void:
	var events: Array = state.get("lastEvents", [])
	var previous_id := queue.watermark()
	if not queue.is_playing() and not events.is_empty() and int(events.back().id) > previous_id:
		_caption = ""
	var phase: Dictionary = state.get("phase", {})
	var presented := _with_casts(_with_receipt(events, phase), state)
	queue.enqueue(Beats.with_receipts(presented, phase))
	if phase.get("kind") == "battle":
		if not _live_battle or events.any(func(e: Dictionary) -> bool: return e.type == "battleStarted" and int(e.id) > previous_id):
			battle_instance += 1
		_live_battle = true
		_remembered_battle = phase.get("battle", {}).duplicate(true)
		_remembered_battle_enemy = state.get("battleEnemy", {}).duplicate(true)
	else:
		_live_battle = false
		for event: Dictionary in events:
			if event.has("enemyAfter"):
				_remembered_battle_enemy = event.enemyAfter
		_release_finished_battle()


## 只在播放副本上把同一人连续打出的牌分组。当前事件只引用已经亮出的牌。
func _with_casts(events: Array, state: Dictionary) -> Array:
	var result := events
	var in_battle: bool = _live_battle or state.get("phase", {}).get("kind") == "battle" or not Visual.first_of_type(events, "battleEnded").is_empty()
	var index := 0
	while index < events.size():
		var event: Dictionary = events[index]
		# 踩中时单独展示地上的陷阱，不消耗落地者的手牌，也不与移动卷轴并组。
		if event.type == "trapTriggered":
			if is_same(result, events):
				result = events.duplicate()
			result[index] = event.merged({"castCards":[event], "castCount":1})
			index += 1
			continue
		# 地图上的缴械也会消耗目标的牌。只有当前行动者能主动使用地图卷轴。
		if event.type != "scrollConsumed" or not event.has("kind") or not event.has("playerId") \
				or (not in_battle and event.playerId != state.get("activePlayerId")):
			index += 1
			continue
		if is_same(result, events):
			result = events.duplicate()
		var end := index + 1
		while end < mini(events.size(), index + Queue.CAST_BATCH):
			var other: Dictionary = events[end]
			if other.type != "scrollConsumed" or not other.has("kind") or other.get("playerId") != event.playerId:
				break
			end += 1
		for i in range(index, end):
			result[i] = events[i].merged({"castCards": events.slice(index, i + 1), "castCount": end - index})
		index = end
	return result


## 只在扣费事件的演出副本标记进化或转盘结果。回座只读收据，不重播。
func _with_receipt(events: Array, phase: Dictionary) -> Array:
	if phase.get("kind") == "equipmentChoice":
		phase = phase.choice.get("resume", {})
	if phase.get("kind") == "forge" and phase.forge.get("receipt", {}).has("evolvedFrom"):
		for i in events.size():
			var event: Dictionary = events[i]
			if event.type == "goldChanged" and event.get("reason") == "forge" and event.playerId == phase.forge.playerId:
				var evolved := events.duplicate()
				evolved[i] = event.merged({"evolution": true})
				return evolved
		return events
	if phase.get("kind") != "casino" or not phase.casino.has("result"):
		return events
	var casino: Dictionary = phase.casino
	for i in events.size():
		var ev: Dictionary = events[i]
		if ev.type == "goldChanged" and ev.get("reason") == "event" and ev.playerId == casino.playerId and ev.from > ev.to:
			var copy := events.duplicate()
			copy[i] = ev.merged({"wheelPrize": casino.result.kind, "spinNumber": casino.spins})
			return copy
	return events


func _release_finished_battle() -> void:
	if not _live_battle and not _remembered_battle.is_empty() and not Visual.is_battle_ending(queue.current_event(), queue.pending_events()):
		_remembered_battle = {}
		_remembered_battle_enemy = {}


func _on_event_started(event: Dictionary) -> void:
	if event.get("type") == "narration":
		_caption = event.get("text", "")


func dock_message(state: Dictionary) -> String:
	if is_playing() and not _caption.is_empty():
		return _caption
	if rolling_map_die() or queue.current_event().get("type") in ["playerMoved", "playerRetreated",
			"playerHpChanged", "maxHpChanged", "baseStatChanged", "goldChanged"]:
		return ""
	return state.get("message", {}).get("text", "")


func is_playing() -> bool:
	return queue.is_playing()


func rolling_map_die() -> bool:
	return queue.current_event().get("type") in Visual.MAP_ROLL_TYPES


func waiting_for_landing() -> bool:
	const MOTION := ["movementRolled", "playerMoved", "playerRetreated"]
	if queue.current_event().get("type") in MOTION:
		return true
	for event: Dictionary in queue.pending_events():
		if event.type in MOTION:
			return true
	return false


## 圈数、钥匙和限时减益没有独立的变更事件。走格时保留上次落地的进度和减益，
## 避免头像和档案提前显示落点的结果。
func map_view(state: Dictionary) -> Dictionary:
	var players: Dictionary = state.players
	if not waiting_for_landing():
		_settled_map.clear()
		for id: String in players:
			_settled_map[id] = {
				"stageProgress": players[id].get("stageProgress", {}).duplicate(true),
				"timedStatPenalties": players[id].get("timedStatPenalties", []).duplicate(true),
			}
		return state
	var shown := players.duplicate()
	for id: String in players:
		if _settled_map.has(id):
			shown[id] = players[id].merged(_settled_map[id], true)
			if shown[id].timedStatPenalties != players[id].get("timedStatPenalties", []):
				shown[id].pendingStatPenalty = true
	return state.merged({"players": shown}, true)


## A single refresh covers every event crossed this frame.
func advance(delta_ms: float) -> bool:
	var previous_length := queue.queue_length()
	var approaching := Visual.claw_approaching(queue.current_event(), queue.progress())
	queue.advance(delta_ms)
	if queue.queue_length() == previous_length:
		# 命中时刷新一次战场，沿用同一个事件 ID，切速和暂停都不会另起计时器。
		return approaching and queue.progress() >= Visual.CLAW_LAND_AT
	_release_finished_battle()
	return true


func drain() -> bool:
	var changed := queue.drain()
	_release_finished_battle()
	return changed


func reset() -> void:
	queue.reset()
	_clear_presentation()


## Reconnecting to the same room should discard stale captions and animation,
## while keeping the highest event ID already delivered to that device.
func resume_from_snapshot() -> void:
	queue.change_viewer()
	_clear_presentation()


## The next seat receives its own redacted events. Keep the battle for its ending animation.
func change_viewer(events: Array = []) -> void:
	_caption = ""
	_settled_map.clear()
	queue.change_viewer(events)


func _clear_presentation() -> void:
	_caption = ""
	_settled_map.clear()
	_live_battle = false
	_remembered_battle = {}
	_remembered_battle_enemy = {}
