extends RefCounted

## 只观察已送达本席的演出事件。拍点和声音素材分离，未配音的动作也有确定的揭晓时机。
signal reached(event_id: int, cue: StringName, step: int)

const Queue = preload("res://scripts/client/playback/event_queue.gd")
const RollSequence = preload("res://scripts/client/playback/roll_sequence.gd")
const Result = preload("res://scripts/client/playback/battle_result.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")

const MAX_OVERRUN_MS := 120.0

var _id := -1
var _through := -1.0
var _step := 0
var _steps := 0
var _ending := {}
var _local_action := 0


## 每份动作回执只标记首次公开的成交或奖励。快照和网络事件保持原样。
static func with_receipts(events: Array, phase: Dictionary) -> Array:
	var result := events
	var trade := false
	var rewarded := false
	var final := not Visual.first_of_type(events, "gameOver").is_empty()
	var chest := -1
	if phase.get("kind") == "treasureReward":
		# 直接打开宝箱时可能没有前置动作。空快照仍没有可触发的事件。
		chest = int(phase.get("notice", {}).get("revealAfterEventId", 0))
	for i in events.size():
		var event: Dictionary = events[i]
		if event.get("hidden", false):
			continue
		var reason: String = event.get("reason", "")
		var receipt := &""
		if reason == "trade" and event.type in ["goldChanged", "scrollTransferred", "equipmentTransferred"]:
			if not trade:
				receipt = &"trade"
				trade = true
		elif final and event.type == "battleEnded" and event.get("outcome") == "playerWon":
			receipt = &"finalBattle"
		elif chest >= 0 and int(event.id) > chest:
			receipt = &"chest"
			chest = -1
			rewarded = true
		elif not rewarded and event.type == "blessingGranted":
			receipt = &"blessing"
			rewarded = true
		elif not rewarded and event.type == "goldChanged" and event.has("to") and event.has("from") and not event.has("wheelPrize"):
			if reason == "shop" and event.to < event.from:
				receipt = &"buy"
			elif reason in ["scrollSale", "equipmentSale"] and event.to > event.from:
				receipt = &"sell"
			elif event.to > event.from:
				receipt = &"coin"
			rewarded = not receipt.is_empty()
		if receipt.is_empty():
			continue
		if is_same(result, events):
			result = events.duplicate()
		result[i] = event.merged({"publicReceipt": receipt})
	return result


## 本地确认不占用房间的正事件编号。只从已经生效的本地操作进入。
func confirm_local() -> void:
	_local_action += 1
	reached.emit(0, &"confirm", _local_action)


func reset() -> void:
	_local_action = 0
	_id = -1
	_through = -1.0
	_step = 0
	_steps = 0
	_ending = {}


## 自然过帧最多带入一个刚刚结束的动作。跳过、重开和换席均不经过此入口。
func completed(event: Dictionary, overrun_ms: float) -> void:
	if overrun_ms > MAX_OVERRUN_MS:
		return
	if int(event.id) == _id or event.type == "trapPlaced" or event.get("publicReceipt") == &"trade":
		_ending = event


func present(queue: Queue, viewer: String, side: String, movement := Vector2i.ZERO) -> void:
	if not _ending.is_empty():
		_sample(queue, _ending, 1.0, viewer, side, Vector2i(_steps, _steps))
		_ending = {}
	if queue.is_playing():
		_sample(queue, queue.current_event(), queue.progress(), viewer, side, movement)


func _sample(queue: Queue, event: Dictionary, progress: float, viewer: String, side: String, movement: Vector2i) -> void:
	var id := int(event.id)
	if id < _id or event.get("hidden", false):
		return
	if id != _id:
		_id = id
		_through = -1.0
		_step = 0
		_steps = 0
	# 每个动作只在首次跨过其时点时触发。重发和暂停不能重新打开已走过的区间。
	var before := _through
	if progress <= before:
		return
	_through = progress
	if event.type == "playerMoved":
		_steps = movement.y
		if movement.x > _step:
			_step = movement.x
			reached.emit(id, &"step", _step)
		return
	if RollSequence.active(event):
		var landed := RollSequence.new(event, progress).landing_step()
		if landed > _step:
			_step = landed
			reached.emit(id, &"land", _step)
		return
	var cue := _crossed(queue, event, before, progress, viewer, side)
	if not cue.is_empty():
		reached.emit(id, cue, 0)


static func _crossed(queue: Queue, event: Dictionary, before: float, now: float, viewer: String, side: String) -> StringName:
	var first := before < 0.0
	var receipt: StringName = event.get("publicReceipt", &"")
	if not receipt.is_empty():
		return receipt if first and receipt != &"finalBattle" else &""
	match event.type:
		"movementRolled", "springRolled", "coinRainRolled", "mapEventRolled", "initiativeRolled", "attackRolled", "defenseRolled":
			if event.type in ["attackRolled", "defenseRolled"] and event.get("dice") == []:
				return &""
			if before < Visual.ROLL_LAND_AT and now >= Visual.ROLL_LAND_AT:
				return &"land"
			if first and event.type == "movementRolled":
				return &"roll"
		"battleDamage":
			var dragon := Visual.is_dragon_strike(event)
			if dragon and now < Visual.CLAW_LAND_AT:
				return &"claw" if first else &""
			if first or (dragon and before < Visual.CLAW_LAND_AT):
				var hit := Result.from_history(event, queue.seen_events())
				return &"clawHit" if dragon and hit.amount > 0 else hit.kind
		"goldChanged":
			if event.has("wheelPrize") and before < Visual.WHEEL_STOP_AT and now >= Visual.WHEEL_STOP_AT:
				return &"wheel"
			if event.get("reason") == "forge":
				if event.get("evolution", false) and before < Visual.EVOLUTION_AT and now >= Visual.EVOLUTION_AT:
					return &"awaken"
				if before < Visual.FORGE_STRIKE_AT and now >= Visual.FORGE_STRIKE_AT:
					return &"forge"
	if not first:
		return &""
	match event.type:
		"gameStarted", "turnStarted":
			if not viewer.is_empty() and event.get("starterId" if event.type == "gameStarted" else "playerId") == viewer:
				return &"turn"
		"scrollConsumed":
			if not event.get("kind", "").is_empty() and event.get("castCards", []).size() == 1:
				return &"cast"
		"trapPlaced", "trapTriggered":
			if event.has("kind"):
				return &"trapSet" if event.type == "trapPlaced" else &"trapSnap"
		"battleHealed":
			if event.get("hpAfter", 0) > event.get("hpBefore", 0):
				return &"heal"
		"playerHpChanged":
			# 购买治疗和战败恢复分别沿用买入声、战败声。
			if event.get("reason") not in ["shop", "defeatRecovery"] and event.get("to", 0) > event.get("from", 0):
				return &"heal"
		"battleEnded":
			match event.get("outcome"):
				"playerWon": return &"victory"
				"playerLost": return &"defeat"
				"playerRetreated": return &"retreat"
				"pvpDecided":
					if not viewer.is_empty() and side in ["a", "b"] and event.get("winnerSide") in ["a", "b"]:
						return &"victory" if side == event.winnerSide else &"defeat"
		"gameOver":
			return &"finale"
	return &""
