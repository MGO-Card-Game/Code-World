class_name PlaybackController
extends RefCounted

const Queue = preload("res://scripts/anim/event_queue.gd")
const Visual = preload("res://scripts/anim/visual_state.gd")

var queue := Queue.new()
var _caption := ""
var _live_battle := false
var _remembered_battle: Dictionary = {}
var _remembered_battle_enemy: Dictionary = {}
var _settled_progress := {}
var battle_instance := 0

var lingering_battle: Dictionary:
	get:
		if not _remembered_battle.is_empty() and not Visual.first_of_type(queue.pending_events(), "battleStarted").is_empty():
			return {}
		if _live_battle:
			return _remembered_battle
		if _remembered_battle.is_empty() or not Visual.is_battle_ending(queue.current_event(), queue.pending_events()):
			return {}
		return Visual.battle_with_damage(_remembered_battle, Visual.battle_timeline(queue.seen_events()))

var lingering_battle_enemy: Dictionary:
	get:
		return {} if lingering_battle.is_empty() else _remembered_battle_enemy


func _init() -> void:
	queue.event_started.connect(_on_event_started)
	queue.restarted.connect(_clear_presentation)


func sync_state(state: Dictionary) -> void:
	var events: Array = state.get("lastEvents", [])
	var previous_id := queue.watermark()
	if not queue.is_playing() and not events.is_empty() and int(events.back().id) > previous_id:
		_caption = ""
	var phase: Dictionary = state.get("phase", {})
	queue.enqueue(_with_spin(events, phase))
	if phase.get("kind") == "battle":
		if not _live_battle or events.any(func(e: Dictionary) -> bool: return e.type == "battleStarted" and int(e.id) > previous_id):
			battle_instance += 1
		_live_battle = true
		_remembered_battle = phase.get("battle", {}).duplicate(true)
		_remembered_battle_enemy = state.get("battleEnemy", {}).duplicate(true)
	else:
		_live_battle = false
		_release_finished_battle()


## 只在扣费事件的演出副本记录奖项类别。满槽装备先经过取舍，恢复领奖时不会再转一次。
func _with_spin(events: Array, phase: Dictionary) -> Array:
	if phase.get("kind") == "equipmentChoice":
		phase = phase.choice.get("resume", {})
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
	if queue.current_event().get("type") in ["movementRolled", "playerMoved", "playerRetreated",
			"playerHpChanged", "maxHpChanged", "baseStatChanged", "goldChanged"]:
		return ""
	return state.get("message", {}).get("text", "")


func is_playing() -> bool:
	return queue.is_playing()


func waiting_for_landing() -> bool:
	const MOTION := ["movementRolled", "playerMoved", "playerRetreated"]
	if queue.current_event().get("type") in MOTION:
		return true
	for event: Dictionary in queue.pending_events():
		if event.type in MOTION:
			return true
	return false


## 圈数和钥匙没有独立的变更事件。用上一份已落地的进度，避免骰面未定时先亮起过门标记。
func map_view(state: Dictionary) -> Dictionary:
	var players: Dictionary = state.players
	if not waiting_for_landing():
		_settled_progress.clear()
		for id: String in players:
			_settled_progress[id] = players[id].get("stageProgress", {}).duplicate(true)
		return state
	var shown := players.duplicate()
	for id: String in players:
		if _settled_progress.has(id):
			shown[id] = players[id].merged({"stageProgress": _settled_progress[id]}, true)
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
	_settled_progress.clear()
	queue.change_viewer(events)


func _clear_presentation() -> void:
	_caption = ""
	_settled_progress.clear()
	_live_battle = false
	_remembered_battle = {}
	_remembered_battle_enemy = {}
