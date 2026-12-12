class_name EventQueue
extends RefCounted

signal event_started(event: Dictionary)
signal restarted

const DEFAULT_DURATIONS := {
	"narration": 420,
	"gameStarted": 900,
	"turnStarted": 320,
	"movementRolled": 700,
	"playerMoved": 520,
	"playerRetreated": 620,
	"playerHpChanged": 480,
	"maxHpChanged": 380,
	"baseStatChanged": 380,
	"goldChanged": 380,
	"scrollGranted": 560,
	"scrollConsumed": 440,
	"scrollTransferred": 620,
	"equipmentGranted": 620,
	"equipmentTransferred": 620,
	"blessingGranted": 620,
	"blessingTransferred": 620,
	"battleStarted": 700,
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
	for event: Dictionary in events:
		if not is_restart and int(event.get("id", 0)) <= _watermark:
			continue
		var base := int(DEFAULT_DURATIONS.get(event.get("type"), 0))
		var steps := 0
		if event.has("wheelPrize"):
			base = 2200
		elif event.get("type") == "playerMoved":
			var previous: Dictionary = {} if _seen.is_empty() else _seen.back()
			steps = int(event.get("steps", 0))
			if not event.has("steps") and previous.get("type") == "movementRolled" and previous.get("playerId") == event.get("playerId") and int(previous.id) + 1 == int(event.id):
				steps = int(previous.get("value", 0))
			base = maxi(base, absi(steps) * 190 + 320)
		var duration := maxi(0, roundi(float(base) / speed)) if speed > 0.0 else 0
		_pending.append({"event": event, "duration": duration, "steps": steps})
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
	if active.get("type") == "narration":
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
