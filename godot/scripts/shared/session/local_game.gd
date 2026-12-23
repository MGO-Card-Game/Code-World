extends RefCounted

const State = preload("res://scripts/shared/rules/state.gd")
const EngineRules = preload("res://scripts/shared/rules/engine.gd")
const Multiplayer = preload("res://scripts/shared/rules/multiplayer.gd")
const DisconnectPolicy = preload("res://scripts/shared/rules/disconnect_policy.gd")
const RulesData = preload("res://scripts/shared/data/rules_data.gd")

var _state: Dictionary
var _seats: Array
var _data: Dictionary
var _enemy_kills := {}


func _init(seed_value: int, names: Dictionary = {}, seats: Array = ["player1", "player2"], rules: Dictionary = {}) -> void:
	_data = RulesData.load_rules() if rules.is_empty() else rules
	_seats = seats.duplicate()
	_state = State.create_initial_game(seed_value, names, _seats, _data) if not _data.is_empty() else {}


func member_seats() -> Array:
	return _seats.duplicate()


func snapshot() -> Dictionary:
	return _state.duplicate(true)


func has_seat(seat: String) -> bool:
	return not _state.is_empty() and _state.players.has(seat)


func is_online(seat: String) -> bool:
	return has_seat(seat) and seat not in _state.unavailablePlayerIds


func finished(seat: String) -> bool:
	return State.finished(_state, seat)


func is_over() -> bool:
	return _state.phase.kind == "gameOver"


func set_online(seat: String, online: bool) -> void:
	if not has_seat(seat) or online == is_online(seat):
		return
	if online:
		_state.unavailablePlayerIds.erase(seat)
		if _state.phase.kind == "waitingForPlayers" and not finished(seat):
			var draft := EngineRules.Result.begin_action(_state)
			EngineRules.Turns.start_next_turn(draft, _data)
			_accept(EngineRules.Result.settle_action_result(draft, _state, true, _data))
	else:
		_state.unavailablePlayerIds.append(seat)


func handle_disconnect_timeout(seat: String) -> bool:
	if not has_seat(seat):
		return false
	var next := DisconnectPolicy.handle_disconnect_timeout(_state, seat, _data)
	if is_same(next, _state):
		return false
	_accept(next)
	return true


## 仅统计已接受的结算。和规则快照分开，回放时由相同的动作重新累计。
func _accept(next: Dictionary) -> void:
	for event: Dictionary in next.lastEvents:
		if event.type == "gameStarted":
			_enemy_kills.clear()
		elif event.type == "battleEnded" and event.outcome == "playerWon":
			var seat: String = _state.phase.battle.aPlayerId
			_enemy_kills[seat] = int(_enemy_kills.get(seat, 0)) + 1
	_state = next


func add_final_scores(room: Dictionary) -> void:
	if not _state.finishOrder.is_empty() or is_over():
		room.enemyKills = {}
		for seat: String in _seats:
			room.enemyKills[seat] = _enemy_kills.get(seat, 0)


func current_actor() -> String:
	return "" if _state.is_empty() else Multiplayer.current_actor(_state)


func waiting_for(seat: String) -> bool:
	var phase: Dictionary = _state.phase
	match phase.kind:
		"gameOver", "waitingForPlayers": return false
		"battle": return seat in [phase.battle.aPlayerId, phase.battle.get("bPlayerId")]
		"tradeOffer": return seat in [phase.trade.fromId, phase.trade.toId]
		"encounterDecision":
			return seat == phase.encounter.aPlayerId or (seat == phase.encounter.bPlayerId and phase.encounter.choiceB.status == "pending")
		"encounterChoice": return seat == phase.choice.challengerId or seat in phase.choice.opponentIds
		_: return current_actor() == seat


func view_for(seat: String) -> Dictionary:
	return Multiplayer.view_for(_state, seat, _data) if has_seat(seat) else {}


## The first half of a simultaneous decision must not invalidate an answer
## already sent by its counterpart. A new round has two pending sides.
func parallel_action(action: Dictionary) -> String:
	var phase: Dictionary = _state.phase
	var other := "B" if action.get("side") == "a" else "A"
	var own := "A" if other == "B" else "B"
	match action.type:
		"chooseEncounterIntent":
			if phase.kind == "encounterDecision" and phase.encounter["choice" + other].status == "pending":
				return action.type
		"submitScrollChoice":
			if phase.kind == "battle" and phase.battle["choice" + own].status != "pending" \
					and phase.battle["choice" + other].status == "pending":
				return action.type
	return ""


func submit(seat: String, action: Dictionary) -> bool:
	if not is_online(seat) or not Multiplayer.can_act(_state, action, seat):
		return false
	if action.get("type") == "restart" and (seat != _seats.front() or not _state.unavailablePlayerIds.is_empty()):
		return false
	var clock_seed := 0
	if action.get("type") == "restart" and not action.has("seed"):
		clock_seed = floori(Time.get_unix_time_from_system() * 1000)
	var next := EngineRules.game_reducer(_state, action, _data, clock_seed)
	if is_same(next, _state):
		return false
	_accept(next)
	return true
