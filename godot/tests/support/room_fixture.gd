extends RefCounted

const Sim = preload("res://tests/support/room_simulation.gd")
const Protocol = preload("res://scripts/shared/net/room_protocol.gd")
const Encounters = preload("res://scripts/shared/rules/encounters.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Trading = Sim.Game.EngineRules.Trading
const A := "player1"
const B := "player2"
var check: Callable


func _init(check_fn: Callable) -> void:
	check = check_fn


func _encounter() -> Sim:
	var sim := Sim.new([1])
	sim.open(3)
	var game := sim.host._game
	var s := game._state
	s.activePlayerId = A
	s.lastEvents = []
	# 决斗用例指定双方各一张牌，旁观者空手。
	for player: Dictionary in s.players.values():
		player.scrolls.clear()
	s.nextInstanceId = 1
	for seat: String in [A, B]:
		s.players[seat].position = 0
		s.players[seat].gold = 100
		Resources.grant_scroll(s, s.players[seat], game._data, "might" if seat == A else "guard")
	Encounters.start_encounter_decision(s, s.players[A], s.players[B], 0, game._data)
	sim.host._broadcast(true)
	return sim


func _market() -> Sim:
	var sim := Sim.new([1])
	sim.open(3)
	var s := sim.host._game._state
	s.activePlayerId = A
	s.players[A].gold = 100
	s.players[B].gold = 100
	s.players[B].position = 70
	s.players[A].scrolls = [{"instanceId":"scroll-1","kind":"might"}]
	s.players[B].scrolls = [{"instanceId":"scroll-2","kind":"guard"}]
	s.players.player3.scrolls.clear()
	s.nextInstanceId = 3
	s.lastEvents.clear()
	sim.host._broadcast()
	return sim
