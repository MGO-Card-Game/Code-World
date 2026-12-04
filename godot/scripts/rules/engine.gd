extends RefCounted

const State = preload("res://scripts/rules/state.gd")
const Turns = preload("res://scripts/rules/turns.gd")
const MapActions = preload("res://scripts/rules/map_actions.gd")
const Result = preload("res://scripts/rules/action_result.gd")
const Pve = preload("res://scripts/rules/pve.gd")
const Handlers = preload("res://scripts/rules/handlers.gd")


## Same rejection contract as gameReducer. The host supplies the clock only for an unseeded restart.
static func game_reducer(state: Dictionary, action: Dictionary, data: Dictionary, clock_seed: int, last_rejection: Dictionary = {}) -> Dictionary:
	last_rejection.clear()
	if action.get("type") == "restart":
		var names := {}
		for player: Dictionary in state.players.values():
			names[player.id] = player.name
		var next := State.create_initial_game(int(action.get("seed", clock_seed)), names, state.players.keys(), data)
		return Turns.rebase_event_ids(next, state.nextEventId)
	var draft := State.clone_game_state(state)
	draft.lastEvents = []
	match action.get("type"):
		"rollMovement":
			return Result.settle_action_result(draft, state, MapActions.roll_movement(draft, data), data, last_rejection)
		"submitScrollChoice":
			if draft.phase.kind != "battle" or action.get("side") != "a" or draft.phase.battle.choiceA.status != "pending":
				return state
			var cards = action.get("instanceIds", [])
			if cards is not Array:
				return state
			if not cards.is_empty():
				var refused := Handlers.reject(draft, Handlers.Registry.rejection("Unsupported combat scroll"))
				return Result.settle_action_result(draft, state, refused, data, last_rejection)
			return Result.settle_action_result(draft, state, Pve.resolve_round(draft, data), data, last_rejection)
		"acknowledgePveReward":
			if draft.phase.kind != "pveReward" or draft.phase.notice.get("statGrowth", false):
				return state
			draft.phase = {"kind":"turnComplete"}
		"endTurn":
			if draft.phase.kind != "turnComplete":
				return state
			Turns.advance_completed_turn(draft, data)
		_:
			return state
	return draft
