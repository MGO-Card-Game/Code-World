extends RefCounted

## Local hotseat and deterministic rule replay only. Seat views here include
## the test cursors. Networked games use RoomHost for their wire format.
const Game = preload("res://scripts/shared/session/local_game.gd")

var _game: Game
var _peers := {}


func _init(game: Game) -> void:
	_game = game


func bind_peer(peer: String, seat: String) -> bool:
	if peer.is_empty() or not _game.has_seat(seat):
		return false
	if _peers.has(peer):
		return _peers[peer].seat == seat
	for bound: Dictionary in _peers.values():
		if bound.seat == seat:
			return false
	_peers[peer] = {"seat": seat, "requests": {}}
	return true


func current_actor() -> String:
	return _game.current_actor()


func room_for_peer(peer: String) -> Dictionary:
	if not _peers.has(peer):
		return {}
	var seat: String = _peers[peer].seat
	var view := _game.view_for(seat)
	var members := []
	for member: String in _game.member_seats():
		var player: Dictionary = view.players[member]
		members.append({"seat": player.id, "name": player.name, "connected": _game.is_online(member)})
	var room := {"code": "LOCAL", "status": "playing", "seat": seat, "hostSeat": members[0].seat,
		"capacity": members.size(), "members": members, "state": view}
	_game.add_final_scores(room)
	return room


func submit(peer: String, request_id: String, action: Dictionary) -> bool:
	if not _peers.has(peer) or request_id.is_empty():
		return false
	var bound: Dictionary = _peers[peer]
	var requests: Dictionary = bound.requests
	if requests.has(request_id):
		var prior: Dictionary = requests[request_id]
		return prior.accepted and prior.action == action
	var allowed := true
	if action.get("type") == "restart":
		var seats := _game.member_seats()
		allowed = bound.seat == seats.front() and _peers.size() == seats.size()
	var accepted := allowed and _game.submit(bound.seat, action)
	requests[request_id] = {"accepted": accepted, "action": action.duplicate(true)}
	return accepted
