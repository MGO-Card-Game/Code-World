extends "res://tests/support/action_case.gd"

const Pointer = preload("res://tests/support/pointer.gd")

const Battle = preload("res://scripts/client/ui/battle/battle_panel.gd")
const ScrollCardNode = preload("res://scripts/client/ui/common/scroll_card.gd")
const Outcome = preload("res://scripts/client/ui/overlays/outcome_overlay.gd")

var panel: Battle
var outcome: Outcome
var room: Dictionary


func _init(check_fn: Callable, scene: Node, session: Dictionary) -> void:
	super(check_fn, scene, session.state)
	panel = main.battle_panel
	outcome = main.outcome_overlay
	room = session
	main.router.dispatch_callable = _capture


static func make_room(state: Dictionary) -> Dictionary:
	var room := {"code": "TEST3", "status": "playing", "seat": "player1", "hostSeat": "player1", "capacity": 3, "members": [], "state": state}
	state.players.player3 = state.players.player2.merged({"id": "player3", "name": "白云"}, true)
	state.turnOrder.append("player3")
	state.playerDerived.player3 = state.playerDerived.player2.duplicate()
	for id: String in state.turnOrder:
		room.members.append({"seat": id, "name": state.players[id].name, "connected": true})
	return room


func _broadcast() -> void:
	# Match the fresh objects and JSON numbers delivered by a real roomState.
	var view: Dictionary = JSON.parse_string(JSON.stringify(room))
	for id: String in state.turnOrder:
		if id != room.seat:
			view.state.players[id].scrolls = state.players[id].scrolls.map(func(card: Dictionary) -> Dictionary:
				return {"instanceId": card.instanceId, "hidden": true})
	main.get_node("/root/GameClient").room_changed.emit(view)


func _battle() -> Dictionary:
	return {
		"kind": "pve", "aPlayerId": "player1", "enemyId": "uncannyFlesh",
		"attacker": "a", "round": 1, "hpA": 16, "hpB": 5, "initiativeA": 6, "initiativeB": 3,
		"scrollsUsedA": 0, "scrollsUsedB": 0, "enemyAttacksPerformed": 0, "nextPlayerAttackPenalty": 0,
		"choiceA": {"status": "pending"}, "choiceB": {"status": "declined"},
		"log": ["遭遇诡异肉块", "青岚取得先攻"],
	}
