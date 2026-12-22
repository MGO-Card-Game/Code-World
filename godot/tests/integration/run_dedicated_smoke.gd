extends SceneTree

## Against a separate Godot process. No fixed seeds or privileged commands.
const Trading = preload("res://scripts/shared/rules/trading.gd")
const Client = preload("res://scripts/client/net/game_client.gd")
const Errors = preload("res://tests/support/engine_errors.gd")
var clients: Array[Client] = []
var profiles: DirAccess
var errors := Errors.new()
var failure := ""
var notices := {}
var closed := {}
var stage := ""


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	profiles = DirAccess.create_temp("dicebound_server_")
	for i in 5:
		var client := Client.new()
		client.identity_path = profiles.get_current_dir().path_join("seat-%d.cfg" % i)
		client.error_received.connect(func(reason: String) -> void: notices[client] = reason)
		client.room_closed.connect(func(reason: String) -> void: closed[client] = reason)
		root.add_child(client)
		clients.append(client)
	await _play()
	for client in clients:
		if client.status == "online": client.leave_room()
		client.disconnect_from_server()
		client.free()
	clients.clear()
	notices.clear()
	closed.clear()
	profiles = null
	await process_frame
	await process_frame
	OS.remove_logger(errors)
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var ok := failure.is_empty() and errors.count == 0 and orphans == 0
	print("Dedicated WS %s: %s, %d runtime errors, %d orphan nodes" % [
		"PASS" if ok else "FAIL", failure, errors.count, orphans])
	quit(0 if ok else 1)


func _wait(label: String, predicate: Callable) -> bool:
	stage = label
	var deadline := Time.get_ticks_msec() + 12000
	while not predicate.call() and errors.count == 0 and Time.get_ticks_msec() < deadline:
		await process_frame
	if not predicate.call():
		failure = "timeout at %s, errors=%s, closures=%s" % [label, notices.values(), closed.values()]
		return false
	return true


func _rejoin(client: Client, other: Client) -> bool:
	var seat: String = client.room.seat
	var game_id: String = client.room.gameId
	var name: String = client.room.code
	client._socket.close()
	if not await _wait("offline " + seat, func(): return other.room.get("state", {}).get("unavailablePlayerIds", []).has(seat)):
		return false
	if not await _wait("rejoin " + seat, func(): return client.status == "online" and client.room.get("resumed", false) \
			and other.room.state.unavailablePlayerIds.is_empty()): return false
	if client.room.seat != seat or client.room.code != name or client.room.gameId != game_id \
			or not client.room.state.lastEvents.is_empty():
		failure = "wrong resumed seat or repeated events"
		return false
	return true


func _play() -> void:
	var a := clients[0]
	var b := clients[1]
	var c := clients[2]
	var d := clients[3]
	var e := clients[4]
	a.create_room("甲", 2)
	if not await _wait("create", func(): return a.room.has("nextRequestId")): return
	var code: String = a.room.code
	if code.length() != 5 or a.room.status != "waiting":
		failure = "invalid waiting room"
		return
	b.join_room(code, "乙")
	if not await _wait("join", func(): return not b.room.is_empty() and a.room.members.size() == 2): return
	c.join_room(code, "丙")
	if not await _wait("full", func(): return notices.get(c, "") == "房间已满"): return
	notices.erase(c)
	c.create_room("丙", 4)
	if not await _wait("second room", func(): return not c.room.is_empty()): return
	d.join_room(c.room.code, "丁")
	e.join_room(c.room.code, "戊")
	if not await _wait("3 players", func(): return c.room.members.size() == 3 and not d.room.is_empty() and not e.room.is_empty()): return
	if c.room.code == code or c.room.capacity != 4 or a.room.members.size() != 2:
		failure = "cross-room membership"
		return
	b.start_game()
	if not await _wait("non-owner start", func(): return notices.get(b, "").contains("房主")): return
	notices.erase(b)
	a.start_game()
	c.start_game()
	if not await _wait("start two games", func(): return clients.all(func(p: Client): return p.room.get("state") is Dictionary)): return
	var other := c.room.duplicate(true)
	var original_id: String = a.room.gameId
	b._send({"type":"setPlaybackSpeed", "fastPlayback":true})
	if not await _wait("non-owner speed", func(): return notices.get(b, "").contains("房主")): return
	notices.erase(b)
	var original := b.room.duplicate(true)
	a.request_playback_speed(true)
	if not await _wait("room speed", func(): return a.room.fastPlayback and b.room.fastPlayback): return
	if b.room != original.merged({"fastPlayback":true}, true) or b.load_fast_playback() or not a.load_fast_playback():
		failure = "speed changed game state or wrong profile"
		return
	for client in clients:
		var state: Dictionary = client.room.state
		if state.has("rngSeed") or state.map.has("seed") or client.can_debug_local() or state.phase.kind != "awaitingRoll":
			failure = "unsafe state"
			return
	b.dispatch({"type":"restart"})
	if not await _wait("non-owner restart", func(): return notices.get(b, "").contains("房主")): return
	notices.erase(b)
	a.dispatch({"type":"restart", "seed":52})
	if not await _wait("forged seed", func(): return notices.has(a)): return
	notices.erase(a)
	var actor := a if a.room.state.activePlayerId == a.room.seat else b
	var wrong := b if actor == a else a
	wrong.dispatch({"type":"rollMovement"})
	if not await _wait("wrong turn", func(): return notices.has(wrong)): return
	notices.erase(wrong)
	var old_revision: int = a.room.revision
	actor.dispatch({"type":"rollMovement"})
	var first_frame := actor._pending_frame
	if not await _wait("roll", func(): return a.room.revision > old_revision and b.room.revision > old_revision): return
	var updated := actor.room
	if updated.gameId != original_id or int(updated.revision) != old_revision + 1 \
			or not updated.state.lastEvents.any(func(ev: Dictionary): return ev.type == "movementRolled"):
		failure = "roll not applied exactly once"
		return
	actor._send_frame(first_frame)
	if not await _wait("duplicate receipt", func(): return not is_same(actor.room, updated)): return
	if actor.room.revision != updated.revision or not actor.room.state.lastEvents.is_empty():
		failure = "duplicate roll advanced game"
		return
	if not await _rejoin(b, a): return
	if not await _rejoin(a, b): return
	a.dispatch({"type":"restart"})
	if not await _wait("owner restart", func(): return a.room.gameId != original_id and b.room.gameId == a.room.gameId): return
	if not a.room.fastPlayback or not b.room.fastPlayback or not a.can_change_room_speed() or b.can_change_room_speed():
		failure = "speed or control lost after reconnect and restart"
		return
	actor._send_frame(first_frame)
	if not await _wait("stale roll", func(): return notices.has(actor)): return
	notices.erase(actor)
	var starter := a if a.room.state.activePlayerId == a.room.seat else b
	starter.dispatch({"type":"rollMovement"})
	if not await _wait("new roll", func(): return a.room.state.phase.kind != "awaitingRoll" and b.room.state.phase.kind == a.room.state.phase.kind): return
	if c.room != other:
		failure = "second game changed"
		return
	if not await _trade([c, d, e]): return
	a.leave_room()
	if not await _wait("owner left", func(): return closed.has(b) and b.status == "idle"): return
	c.leave_room()
	if not await _wait("3 player room closed", func(): return closed.has(d) and closed.has(e)): return
	if not notices.is_empty() or not closed[b].contains("房主"):
		failure = "unexpected notices or room closure"
		return
	print("Verified: 5 clients, 2 concurrent rooms, authority, duplicate and stale requests, both reconnects, restart and first move")


## 在第二个房间使用真实起手牌。三席对照发单、回座、还价、成交和单向赠送。
func _trade(peers: Array[Client]) -> bool:
	var active: String = peers[0].room.state.activePlayerId
	var sender: Client = peers.filter(func(p: Client): return p.room.seat == active).front()
	var recipients := peers.filter(func(p: Client): return p != sender)
	var target: Client = recipients.back()
	var witness: Client = recipients.front()
	var other: String = target.room.seat
	var before: Dictionary = sender.room.state.players
	var give: String = before[active].scrolls[0].instanceId
	var want: String = before[other].scrolls[0].instanceId
	for client in peers:
		if client.room.state.players != before or not client.room.state.players[active].scrolls.all(func(card): return card.has("kind")):
			failure = "opening hands differ"
			return false
	var original := Trading.proposal(other, {"gold":7,"scrollIds":[give]}, {"scrollIds":[want]})
	sender.dispatch(original)
	if not await _wait("trade offer", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "tradeOffer")):
		return false
	var offer: Dictionary = sender.room.state.phase.trade
	for client in peers:
		if client.room.state.phase.trade != offer or client.room.state.players != before or offer.give.scrolls != [before[active].scrolls[0]] \
				or offer.want.scrolls != [before[other].scrolls[0]]:
			failure = "inconsistent or prematurely settled trade"
			return false
	var accept := {"type":"respondTrade", "accept":true}
	witness.dispatch(accept)
	if not await _wait("observer blocked", func(): return notices.has(witness)): return false
	notices.erase(witness)
	if not await _rejoin(target, sender): return false
	if target.room.state.phase.trade != offer or target.room.state.tradeTargets != [other]:
		failure = "trade lost on reconnect"
		return false
	target.dispatch(Trading.proposal(active, {"scrollIds":[want]}, {"gold":9,"scrollIds":[give]}, true))
	if not await _wait("counter", func(): return peers.all(func(p: Client): return p.room.state.phase.trade.counterCount == 1)):
		return false
	sender.dispatch(accept)
	var frame := sender._pending_frame
	if not await _wait("trade accepted", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "awaitingRoll")):
		return false
	var result: Dictionary = sender.room.state.players
	if result[active].scrolls.back().instanceId != want or result[other].scrolls.back().instanceId != give \
			or result[active].gold != before[active].gold - 9 or result[other].gold != before[other].gold + 9 \
			or not peers.all(func(p: Client): return p.room.state.players == result and p.room.state.activePlayerId == active):
		failure = "incorrect trade result"
		return false
	var receipt := sender.room
	sender._send_frame(frame)
	if not await _wait("duplicate trade receipt", func(): return not is_same(sender.room, receipt)): return false
	if sender.room.revision != receipt.revision or sender.room.state.players != result or not sender.room.state.lastEvents.is_empty():
		failure = "duplicate acceptance repeated the exchange"
		return false
	sender.dispatch(Trading.proposal(witness.room.seat, {}, {"gold":3}))
	if not await _wait("request gift", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "tradeOffer")):
		return false
	witness.dispatch(accept)
	if not await _wait("gift accepted", func(): return peers.all(func(p: Client): return p.room.state.phase.kind == "awaitingRoll")):
		return false
	for client in peers:
		var state: Dictionary = client.room.state
		if state.players[active].gold != result[active].gold + 3 or state.players[witness.room.seat].gold != result[witness.room.seat].gold - 3 \
				or state.tradeTargets != [other, witness.room.seat]:
			failure = "gift transfer or per-target quota mismatch"
			return false
	print("Verified public hands, offer, observer, reconnect, counter, acceptance, duplicate receipt and gift across three clients")
	return true
