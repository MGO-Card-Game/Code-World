extends SceneTree

## Real-time grace-period check on a running dedicated server. Deliberately
## disconnect the player whose roll is pending, then reclaim that seat.
const Trading = preload("res://scripts/shared/rules/trading.gd")
const Client = preload("res://scripts/client/net/game_client.gd")
const Errors = preload("res://tests/support/engine_errors.gd")
var errors := Errors.new()
var failure := ""
var a := Client.new()
var b := Client.new()
var closed := false


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var profiles := DirAccess.create_temp("dicebound_timeout_")
	for client: Client in [a, b]:
		client.identity_path = profiles.get_current_dir().path_join("a.cfg" if client == a else "b.cfg")
		root.add_child(client)
		client.error_received.connect(func(reason: String) -> void: failure = reason)
	b.room_closed.connect(func(reason: String) -> void: closed = reason.contains("房主"))
	await _exercise()
	for client: Client in [a, b]:
		client.disconnect_from_server()
		client.free()
	profiles = null
	await process_frame
	await process_frame
	OS.remove_logger(errors)
	var ok := failure.is_empty() and errors.count == 0
	print("Dedicated timeout %s: %s, errors=%d" % ["PASS" if ok else "FAIL", failure, errors.count])
	quit(0 if ok else 1)


func _wait(predicate: Callable, ms := 12000) -> bool:
	var end := Time.get_ticks_msec() + ms
	while not predicate.call() and errors.count == 0 and failure.is_empty():
		if Time.get_ticks_msec() > end:
			failure = "timeout waiting for server"
			return false
		await process_frame
	return errors.count == 0 and failure.is_empty()


func _exercise() -> void:
	a.create_room("房主", 2)
	if not await _wait(func(): return a.room.has("nextRequestId")): return
	var code: String = a.room.code
	b.join_room(code, "来客")
	if not await _wait(func(): return a.room.members.size() == 2): return
	a.start_game()
	if not await _wait(func(): return a.room.get("state") != null and b.room.get("state") != null): return
	var seat: String = a.room.state.activePlayerId
	var gone := a if a.room.seat == seat else b
	var live := b if gone == a else a
	var start := Time.get_ticks_msec()
	gone.disconnect_from_server()
	if not await _wait(func(): return live.room.get("state", {}).get("unavailablePlayerIds", []).has(seat)): return
	if not await _wait(func(): return live.room.state.turn > 1, 36000): return
	var elapsed := Time.get_ticks_msec() - start
	if elapsed < 30000 or live.room.state.turn != 2 or live.room.state.activePlayerId != live.room.seat:
		failure = "turn not advanced exactly once after grace period"
		return
	gone.join_room(code, "回座")
	if not await _wait(func(): return gone.status == "online" and live.room.state.unavailablePlayerIds.is_empty()): return
	if gone.room.seat != seat or not gone.room.resumed or not gone.room.state.lastEvents.is_empty() or gone.room.state.turn != 2:
		failure = "stale or incorrect seat on rejoin"
		return
	# 回座后再掉线，等待方必须回到原地图操作，不能自动送出金币或丢掉骰权。
	var before: Dictionary = live.room.state.players
	live.dispatch(Trading.proposal(seat, {"gold":1}, {}))
	if not await _wait(func(): return gone.room.state.phase.kind == "tradeOffer" and live.room.state.phase.kind == "tradeOffer"): return
	var offer_start := Time.get_ticks_msec()
	gone.disconnect_from_server()
	if not await _wait(func(): return live.room.state.unavailablePlayerIds.has(seat)): return
	if not await _wait(func(): return live.room.state.phase.kind == "awaitingRoll", 36000): return
	var offer_elapsed := Time.get_ticks_msec() - offer_start
	if offer_elapsed < 30000 or live.room.state.turn != 2 or live.room.state.activePlayerId != live.room.seat \
			or live.room.state.players != before or live.room.state.tradeTargets != [seat]:
		failure = "gift timeout altered resources, turn or quota"
		return
	gone.join_room(code, "回座")
	if not await _wait(func(): return gone.status == "online" and live.room.state.unavailablePlayerIds.is_empty()): return
	if gone.room.state.players != before or gone.room.state.phase.kind != "awaitingRoll":
		failure = "cancelled gift reappeared after reconnect"
		return
	print("Trade disconnect: offer cancelled after %d ms, original turn and resources preserved" % offer_elapsed)
	a.leave_room()
	if not await _wait(func(): return closed): return
	print("Real disconnect: %s skipped after %d ms, reclaimed same seat on turn 2, owner closed room" % [seat, elapsed])
