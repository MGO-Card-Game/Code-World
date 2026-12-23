extends SceneTree

## Optional Godot journey replay over real TCP. The deterministic seed is
## injected in this test only, never accepted by a deployed server.
const Client = preload("res://scripts/client/net/game_client.gd")
const Server = preload("res://scripts/server/websocket_server.gd")
const Journey = preload("res://tests/support/journey_policy.gd")
const Errors = preload("res://tests/support/engine_errors.gd")
var _errors := Errors.new()
var _profiles: DirAccess
var _server: Server
var _clients := {}
var _rejected := false
var _step := 0


func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()


func _process(_delta: float) -> bool:
	if _server != null: _server.poll()
	return false


func _run() -> void:
	var path := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--journey="): path = arg.trim_prefix("--journey=")
	_profiles = DirAccess.create_temp("room_replay_")
	var failure := await _replay(path)
	for client: Client in _clients.values():
		client.disconnect_from_server()
		client.free()
	_clients.clear()
	if _server != null: _server.stop()
	_profiles = null
	await process_frame
	await process_frame
	OS.remove_logger(_errors)
	var passed := _errors.count == 0 and failure.is_empty()
	print("Dedicated replay %s at %d: %s, %d runtime errors" % ["PASS" if passed else "FAIL", _step, failure, _errors.count])
	quit(0 if passed else 1)


func _synchronized(revision: int, count: int) -> bool:
	for client: Client in _clients.values():
		if client.room.is_empty() or client.room.revision <= revision or client.room.members.size() != count:
			return false
	return true


func _wait(revision: int, count: int) -> bool:
	var deadline := Time.get_ticks_msec() + 5000
	while not _rejected and not _synchronized(revision, count):
		if Time.get_ticks_msec() > deadline or _errors.count > 0: return false
		await process_frame
	return true


func _replay(path: String) -> String:
	var stream := FileAccess.open(path, FileAccess.READ)
	if stream == null: return "supply --journey=<game-count-seed.jsonl> from check-multiplayer"
	var header: Dictionary = JSON.parse_string(stream.get_line())
	var seeds := [int(header.seed)]
	var rooms := Server.Registry.new(Time.get_ticks_msec, func() -> int: return seeds.pop_front())
	_server = Server.new(rooms)
	if _server.listen(0, "127.0.0.1") != OK: return "listen failed"
	var code := ""
	var count: int = header.seats.size()
	for seat: String in header.seats:
		var client := Client.new()
		client.identity_path = _profiles.get_current_dir().path_join(seat + ".cfg")
		client.error_received.connect(func(_reason: String) -> void: _rejected = true)
		root.add_child(client)
		client.server_url = "ws://127.0.0.1:%d" % _server.port()
		_clients[seat] = client
		if code.is_empty():
			client.create_room(header.names[seat], count)
		else:
			client.join_room(code, header.names[seat])
		if not await _wait(0, _clients.size()) or _rejected: return "admission failed"
		code = client.room.code
	var owner: Client = _clients[header.seats[0]]
	var revision := int(owner.room.revision)
	owner.start_game()
	if not await _wait(revision, count) or _rejected: return "start failed"
	var winner := ""
	var accepted := 0
	var host: Journey.Game = rooms._rooms[code].host._game
	var last_sent := {}
	var reward_sync := {}
	while stream.get_position() < stream.get_length():
		var row: Dictionary = JSON.parse_string(stream.get_line())
		if row.get("end", false):
			if winner.is_empty() or row.steps != _step - 1 or row.accepted != accepted: return "missing final standings"
			if rooms.health().rooms != 0 or rooms.health().players != 0: return "room not released"
			for end_client: Client in _clients.values():
				if end_client.status != "finished" or end_client.room.state.finishOrder.size() != count \
						or end_client.room.state.finishOrder[0] != winner or end_client.has_pending_action():
					return "client lost final standings"
			print("%d seats, %d accepted, %s won, everyone finished, room released" % [count, accepted, winner])
			print("PvE reward sync (local WebSocket, milliseconds): ", JSON.stringify(reward_sync))
			return ""
		if _step > 0:
			# Exercise the same limits as a public server, including in long battles.
			while Time.get_ticks_msec() - int(last_sent.get(row.seat, -1000)) < 85:
				await process_frame
			last_sent[row.seat] = Time.get_ticks_msec()
			_rejected = false
			revision = int(owner.room.revision)
			var phase: Dictionary = owner.room.state.phase
			var started := Time.get_ticks_msec()
			_clients[row.seat].dispatch(row.action)
			if not await _wait(revision, count) or _rejected == row.accepted: return "wrong receipt " + row.action.type
			if not _rejected:
				if phase.kind == "pveReward":
					var timing: Dictionary = reward_sync.get_or_add(phase.notice.stageId, {"requests":0,"totalMs":0})
					timing.requests += 1
					timing.totalMs += Time.get_ticks_msec() - started
				accepted += 1
		var complete := host.snapshot()
		if complete.phase.kind == "gameOver": winner = complete.phase.winnerId
		var views := {}
		for seat: String in _clients: views[seat] = _clients[seat].room.state
		if Journey.digest(complete, views) != row.hash: return "state or view mismatch"
		_step += 1
	return "truncated input"
