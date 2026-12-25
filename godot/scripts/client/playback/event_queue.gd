class_name EventQueue
extends RefCounted

signal event_started(event: Dictionary)
signal event_completed(event: Dictionary, overrun_ms: float)
signal restarted

const RollSequence = preload("res://scripts/client/playback/roll_sequence.gd")
const DEFAULT_DURATIONS := {
	"narration": 420,
	"gameStarted": 900,
	"turnStarted": 320,
	"movementRolled": 700,
	"springRolled": 700,
	"coinRainRolled": 700,
	"mapEventRolled": 700,
	"playerMoved": 520,
	"playerRetreated": 620,
	"playerHpChanged": 480,
	"maxHpChanged": 380,
	"baseStatChanged": 380,
	"goldChanged": 380,
	"scrollGranted": 560,
	"scrollConsumed": 440,
	"scrollTargeted": 1400,
	"scrollTransferred": 620,
	"equipmentGranted": 620,
	"equipmentTransferred": 620,
	"blessingGranted": 620,
	"battleStarted": 700,
	"initiativeGranted": 700,
	"initiativeRolled": 760,
	"attackRolled": 640,
	"defenseRolled": 640,
	"battleDamage": 560,
	"battleHealed": 560,
	"battleRoundAdvanced": 300,
	"battleEnded": 700,
	"gameOver": 600,
}
const SEEN_LIMIT := 200
const DEAL_MS := 1800
const TURN_DRAW_MS := 820
const CAST_MS := 900
const CAST_STAGGER_MS := 100
const CAST_BATCH := 3

var _current: Dictionary = {}
var _elapsed := 0.0
var _pending: Array[Dictionary] = []
var _seen: Array[Dictionary] = []
var _watermark := 0


func enqueue(events: Array, speed: float = 1.0) -> bool:
	if events.is_empty():
		return false
	var highest := int(events[-1].get("id", 0))
	var first: Dictionary = events.front()
	var new_game: bool = first.get("type") == "gameStarted" and int(first.id) > _watermark
	var is_restart := highest < _watermark or (_watermark > 0 and new_game)
	if is_restart:
		reset()
		restarted.emit()

	var added := false
	# 先攻结果显示完后，利用开局旁白的时间发牌。只扩展本地计时，保留原事件和编号。
	var opening: bool = first.get("type") == "gameStarted" and events.size() > 1 and events[1].type == "narration"
	for event: Dictionary in events:
		if not is_restart and int(event.get("id", 0)) <= _watermark:
			continue
		var base := int(DEFAULT_DURATIONS.get(event.get("type"), 0))
		var steps := 0
		var previous: Dictionary = {} if _seen.is_empty() else _seen.back()
		var opening_deal: bool = opening and event.id == events[1].id
		# 只为紧接交接事件、发给新行动席的牌播放单抽。战利品等其他来源保持原演出。
		var turn_draw: bool = event.get("type") == "scrollGranted" and previous.get("type") == "turnStarted" \
			and previous.playerId == event.playerId and int(previous.id) + 1 == int(event.id)
		if opening_deal:
			base = DEAL_MS
		elif RollSequence.active(event):
			base = RollSequence.duration_ms(event)
		elif turn_draw:
			base = TURN_DRAW_MS
		elif event.get("reason") == "pveReward" and event.type == "scrollGranted":
			# 已在战利品总览确认牌面，入手时不再逐张弹出。
			base = 0
		elif event.get("reason") == "trade" and event.type in ["scrollTransferred", "equipmentTransferred"]:
			# 报价里已列出整批物品，成交时同时移交，避免满手交易逐张播放。
			base = 0
		elif event.has("castCards"):
			# 每张牌仍按原 ID 进入队列。最后一张负责整组的停留和收牌。
			base = CAST_STAGGER_MS if event.castCards.size() < event.castCount else CAST_MS
		elif event.has("wheelPrize"):
			base = 2200
		elif event.get("type") == "goldChanged" and event.get("reason") == "forge":
			base = 2500 if event.get("evolution", false) else 1700
		elif event.get("type") == "playerMoved":
			steps = int(event.get("steps", 0))
			if not event.has("steps") and previous.get("type") == "movementRolled" and previous.get("playerId") == event.get("playerId") and int(previous.id) + 1 == int(event.id):
				steps = int(previous.get("value", 0))
			base = maxi(base, absi(steps) * 190 + 320)
		var duration := maxi(0, roundi(float(base) / speed)) if speed > 0.0 else 0
		_pending.append({"event": event, "duration": duration, "steps": steps, "deal": opening_deal or turn_draw})
		_seen.append(event)
		added = true
	if not added:
		return false
	if _seen.size() > SEEN_LIMIT:
		_seen = _seen.slice(-SEEN_LIMIT)
	_watermark = highest
	if _current.is_empty():
		_promote()
	return true


func _promote() -> void:
	_elapsed = 0.0
	if _pending.is_empty():
		_current = {}
	else:
		_current = _pending.pop_front()
		event_started.emit(_current.event)


## True for either elapsed time or an event transition (including zero-duration events).
func advance(delta_ms: float) -> bool:
	var remaining := maxf(0.0, delta_ms)
	var changed := false
	while not _current.is_empty():
		var left := float(_current.duration) - _elapsed
		if remaining < left:
			_elapsed += remaining
			return changed or remaining > 0.0
		remaining -= left
		event_completed.emit(_current.event, remaining)
		_promote()
		changed = true
	return changed


func drain() -> bool:
	var changed := is_playing()
	_current = {}
	_elapsed = 0.0
	_pending.clear()
	return changed


func reset() -> void:
	change_viewer()
	_watermark = 0


func change_viewer(events: Array = []) -> void:
	_seen.clear()
	_pending.clear()
	var active := current_event()
	if active.get("type") == "narration" and not is_dealing():
		for event: Dictionary in events:
			if event.get("type") == "narration" and int(event.id) == int(active.id):
				# Keep the input lock for the rest of this line, using the incoming seat's text.
				_current.event = event
				_seen.append(event)
				event_started.emit(event)
				return
	drain()


func is_playing() -> bool:
	return not _current.is_empty()


func current_event() -> Dictionary:
	return _current.get("event", {})


## 只衔接紧邻的演出。回座、换席或漏过事件时不沿用早先的结果。
func previous_event() -> Dictionary:
	var preceding := int(current_event().get("id", 0)) - 1
	for event in _seen:
		if int(event.id) == preceding:
			return event
	return {}


func is_dealing() -> bool:
	return _current.get("deal", false)


func preparing_deal() -> bool:
	return current_event().get("type") == "gameStarted" and not _pending.is_empty() and _pending.front().deal


func movement_steps() -> int:
	return _current.get("steps", 0)


func pending_events() -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for queued in _pending:
		events.append(queued.event)
	return events


func seen_events() -> Array[Dictionary]:
	return _seen.duplicate()


func remaining_ms() -> Variant:
	return null if _current.is_empty() else maxf(0.0, float(_current.duration) - _elapsed)


func progress() -> float:
	if _current.is_empty() or _current.duration == 0:
		return 1.0
	return clampf(_elapsed / float(_current.duration), 0.0, 1.0)


func queue_length() -> int:
	return _pending.size() + int(is_playing())


func watermark() -> int:
	return _watermark
