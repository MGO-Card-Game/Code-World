extends RefCounted

## 从本席快照派生底栏的可用操作。键标识待办，动作随本席提交状态变化。
const INTENTS := {"greet": "友好招呼", "battle": "发起战斗"}

var phase: Dictionary
var kind: String
var players: Dictionary
var active: String
var playing: bool
var own_turn: bool
var can_roll: bool
var can_end: bool
var can_open_gate: bool
var can_visit_camp: bool
var key: String
var actions: Array[Dictionary] = []
var labels: Array[String] = []
var suffix := ""


func _init(state: Dictionary, viewer: String, in_playback: bool) -> void:
	phase = state.get("phase", {})
	kind = phase.get("kind", "")
	players = state.get("players", {})
	active = state.get("activePlayerId", "")
	if kind == "springRoll":
		active = state.get("landingPlayerId", active)
	playing = in_playback
	own_turn = viewer == active
	var can_act := not playing and own_turn
	can_roll = can_act and kind in ["awaitingRoll", "springRoll"] and not phase.get("movementRollBlocked", false)
	can_end = can_act and kind == "turnComplete"
	var can_use_tile := can_act and kind in ["awaitingRoll", "turnComplete"]
	can_open_gate = can_use_tile and state.get("canOpenBossGate", false)
	can_visit_camp = can_use_tile and state.get("canUseCampShop", false)
	_build_choices(int(state.get("turn", 0)), viewer)


func _build_choices(turn: int, viewer: String) -> void:
	var choice: Dictionary = phase.get("choice", {})
	var parts: Array = [kind]
	match kind:
		"awaitingRoll", "turnComplete":
			parts.append_array([turn, active])
		"scrollTargetChoice":
			var ids: Array = choice.get("candidateIds", [])
			parts.append_array([turn, choice.get("playerId"), choice.get("scrollKind"), choice.get("effectIndex"), choice.get("resume"), ids])
			if choice.get("playerId") == viewer:
				for id: String in ids:
					actions.append({"type": "chooseScrollTarget", "targetId": id})
					labels.append("自己" if id == viewer else players.get(id, {}).get("name", id))
			else:
				suffix = " · 等待出牌者选择"
		"encounterChoice":
			var ids: Array = choice.get("opponentIds", [])
			parts.append_array([turn, choice.get("tileIndex"), choice.get("challengerId"), ids])
			if choice.get("challengerId") == viewer:
				for id: String in ids:
					actions.append({"type": "chooseEncounterOpponent", "opponentId": id})
					labels.append("接近 %s" % players.get(id, {}).get("name", id))
			else:
				suffix = " · 等待行动者选择"
		"encounterDecision":
			var encounter: Dictionary = phase.get("encounter", {})
			parts.append_array([turn, encounter.get("tileIndex"), encounter.get("aPlayerId"), encounter.get("bPlayerId")])
			var side := ""
			if encounter.get("aPlayerId") == viewer:
				side = "a"
			elif encounter.get("bPlayerId") == viewer:
				side = "b"
			var own_choice: Dictionary = encounter.get("choice" + side.to_upper(), {})
			if not side.is_empty() and own_choice.get("status") == "pending":
				for intent: String in INTENTS:
					actions.append({"type": "chooseEncounterIntent", "side": side, "intent": intent})
					labels.append(INTENTS[intent])
			else:
				suffix = " · 等待相遇双方决定"

	key = JSON.stringify(parts)
