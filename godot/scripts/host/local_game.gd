extends RefCounted

const State = preload("res://scripts/rules/state.gd")
const EngineRules = preload("res://scripts/rules/engine.gd")
const Multiplayer = preload("res://scripts/rules/multiplayer.gd")
const RulesData = preload("res://scripts/data/rules_data.gd")

var _state: Dictionary
var _seats: Array
var _data: Dictionary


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


func current_actor() -> String:
	return "" if _state.is_empty() else Multiplayer.current_actor(_state)


func view_for(seat: String) -> Dictionary:
	return Multiplayer.view_for(_state, seat, _data) if has_seat(seat) else {}


func submit(seat: String, action: Dictionary) -> bool:
	if not has_seat(seat) or not Multiplayer.can_act(_state, action, seat):
		return false
	var clock_seed := 0
	if action.get("type") == "restart" and not action.has("seed"):
		clock_seed = floori(Time.get_unix_time_from_system() * 1000)
	var next := EngineRules.game_reducer(_state, action, _data, clock_seed)
	if is_same(next, _state):
		return false
	_state = next
	return true
