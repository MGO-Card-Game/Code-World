extends RefCounted

## Real encoded room messages, simulated authenticated connections and clock.
const Host = preload("res://scripts/server/room_host.gd")
const Protocol = preload("res://scripts/shared/net/room_protocol.gd")
const Game = preload("res://scripts/shared/session/local_game.gd")
var identities := {"a": "account-A", "b": "account-B", "c": "account-C", "d": "account-D", "e": "account-E"}
var now := 0
var host: Host
var rooms := {}
var packets := {}
var errors := {}
var closed := {}
var deliveries := 0
var seeds: Array
var max_size := 0


func _init(seed_sequence: Array = [108, 52, 108]) -> void:
	seeds = seed_sequence.duplicate()
	host = Host.new(_identity, _time, _next_seed)
	host.packet_ready.connect(_received)


func _identity(peer: String) -> String:
	return identities.get(peer, "")


func _time() -> int:
	return now


func _next_seed() -> int:
	return seeds.pop_front()


func _received(peer: String, bytes: PackedByteArray) -> void:
	var message: Dictionary = JSON.parse_string(bytes.get_string_from_utf8())
	packets[peer] = bytes
	match message.type:
		"roomState":
			deliveries += 1
			max_size = maxi(max_size, bytes.size())
			rooms[peer] = message.room
			errors.erase(peer)
		"playbackSpeed":
			rooms[peer].fastPlayback = message.fastPlayback
		"error":
			errors[peer] = message.message
			if message.has("nextRequestId") and rooms.has(peer):
				rooms[peer].nextRequestId = message.nextRequestId
		"roomClosed":
			closed[peer] = message.reason
			rooms.erase(peer)


func open(count: int, names: Dictionary = {}) -> String:
	var error := host.create("a", names.get("player1", "山风"), count)
	if not error.is_empty(): return error
	for i in range(1, count):
		error = host.join("abcd"[i], names.get(Host.SEATS[i], "旅者%d" % (i + 1)), Protocol.versions())
		if not error.is_empty(): return error
	return host.start("a")


func reconnect(peer: String, new_peer: String) -> String:
	host.disconnect_peer(peer)
	identities[new_peer] = identities[peer]
	identities.erase(peer)
	return host.join(new_peer, "回座", Protocol.versions())


func advance(ms: int) -> void:
	now += ms
	host.poll()


func request(peer: String, action: Dictionary) -> PackedByteArray:
	return Protocol.request(rooms[peer], action)


func act(peer: String, action: Dictionary) -> String:
	return host.receive(peer, request(peer, action))


func peer_for(seat: String) -> String:
	for peer: String in identities:
		if rooms.has(peer) and rooms[peer].seat == seat:
			return peer
	return ""


func replay_matches() -> bool:
	var record := host.replay()
	var game := Game.new(record.seed, record.names, record.seats)
	for step: Dictionary in record.steps:
		if step.has("online"):
			game.set_online(step.seat, step.online)
		elif step.has("timeout"):
			if not game.handle_disconnect_timeout(step.seat): return false
		elif not game.submit(step.seat, step.action):
			return false
	return game.snapshot() == host.snapshot()
