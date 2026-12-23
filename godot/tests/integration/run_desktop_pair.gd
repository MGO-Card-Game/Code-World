extends SceneTree

## Two independent main scenes, one process and one temporary identity per seat.
## This script can be loaded externally against the exact exported client PCK.
var client: Node
var main: Control
var exchange := ""
var owner := false
var failure := ""
var profiles: DirAccess


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--exchange="):
			exchange = arg.trim_prefix("--exchange=")
		if arg == "--owner":
			owner = true
	if exchange.is_empty() or not DirAccess.dir_exists_absolute(exchange):
		printerr("Missing temporary exchange directory")
		quit(1)
		return
	profiles = DirAccess.create_temp("dicebound_pair_")
	client = root.get_node("GameClient")
	client.identity_path = profiles.get_current_dir().path_join("identity.cfg")
	client.save_fast_playback(owner)
	client.error_received.connect(func(message: String): failure = message)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await _play()
	if client.status == "online":
		main._on_leave_room()
	await create_timer(0.6).timeout
	main.queue_free()
	await process_frame
	await process_frame
	profiles = null
	print("Desktop pair %s %s %s" % ["PASS" if failure.is_empty() else "FAIL", "owner" if owner else "guest", failure])
	quit(0 if failure.is_empty() else 1)


func _wait(label: String, check: Callable) -> bool:
	var end := Time.get_ticks_msec() + 15000
	while not check.call() and failure.is_empty() and Time.get_ticks_msec() < end:
		await process_frame
	if failure.is_empty() and not check.call():
		failure = "timeout at " + label
	return failure.is_empty()


func _signal_file(key: String, value: String) -> void:
	var file := FileAccess.open(exchange.path_join(key + ".tmp"), FileAccess.WRITE)
	file.store_string(value)
	file.close()
	if DirAccess.rename_absolute(exchange.path_join(key + ".tmp"), exchange.path_join(key)) != OK:
		failure = "cannot publish " + key


func _click(button: Button) -> bool:
	await process_frame
	await process_frame
	if not button.is_visible_in_tree() or button.disabled:
		failure = "button unavailable: " + button.name
		return false
	var point := button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	root.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
	return true


func _play() -> void:
	var lobby: Control = main.lobby_panel
	if not await _click(lobby.edit_button): return
	main.lobby_panel.player_name.text = "房主测试" if owner else "加入测试"
	if owner and not await _click(lobby._capacity_buttons[0]): return
	if not await _click(lobby.done_button): return
	var invite := exchange.path_join("invite")
	if owner:
		if not await _click(main.lobby_panel.create_button): return
		if not await _wait("create", func(): return main.room_panel.visible and client.room.get("capacity") == 2): return
		_signal_file("invite", main.room_panel.code_label.text)
	else:
		if not await _wait("invite", func(): return FileAccess.file_exists(invite)): return
		if not await _click(lobby.invite_toggle): return
		main.lobby_panel.room_code_input.text = FileAccess.get_file_as_string(invite).to_lower()
		main.lobby_panel.room_code_input.text_changed.emit(main.lobby_panel.room_code_input.text)
		if not await _click(main.lobby_panel.join_button): return
	if not await _wait("waiting room", func(): return main.room_panel.visible and client.room.get("members", []).size() == 2): return
	if main.room_panel.code_label.text != FileAccess.get_file_as_string(invite) or main.room_panel.start_button.visible != owner:
		failure = "invite or start permission mismatch"
		return
	if owner:
		if not await _wait("guest in lobby", func(): return FileAccess.file_exists(exchange.path_join("joined"))): return
		if not await _click(main.room_panel.start_button): return
	else:
		_signal_file("joined", "ready")
	if not await _wait("game", func(): return main.game_panel.visible): return
	var speed: Button = main.playback_speed
	if not speed.button_pressed or speed.disabled == owner or client.load_fast_playback() != owner:
		failure = "opening speed, host permission or profile mismatch"
		return
	if owner:
		if not await _wait("guest at 2x", func(): return FileAccess.file_exists(exchange.path_join("fast"))): return
		if not await _click(speed): return
	else:
		_signal_file("fast", "ready")
	if not await _wait("room at 1x", func(): return speed.text == "1×" and not client.room.fastPlayback): return
	if client.load_fast_playback() or main._presentation_rate != 1.0:
		failure = "room speed did not update"
		return
	var actor: bool = client.room.seat == client.room.state.activePlayerId
	if actor:
		var die: Button = main.router.movement_die
		if not await _wait("movement die", func(): return die.is_visible_in_tree() and not die.disabled): return
		if not await _click(die): return
	if not await _wait("first roll", func(): return client.room.get("state", {}).get("lastEvents", []).any(
			func(event: Dictionary): return event.type == "movementRolled")): return
	if speed.button_pressed or speed.disabled == owner:
		failure = "roll reset room speed or permission"
		return
	print("Room playback speed: 2× -> ", speed.text)
	var event: Dictionary = client.room.state.lastEvents.filter(func(item: Dictionary): return item.type == "movementRolled")[0]
	var result := JSON.stringify([client.room.gameId, client.room.revision, event]).sha256_text()
	if owner:
		var observation := exchange.path_join("observation")
		if not await _wait("other roll", func(): return FileAccess.file_exists(observation)): return
		if FileAccess.get_file_as_string(observation) != result:
			failure = "different first moves"
			return
		# 首掷动画可能还在播。走窗口的离房流程，同时清理房间快照和演出队列。
		# 对照旧发行包时没有全局菜单，仍使用其主场景的离房入口。
		if main.has_node("GameMenu"):
			if not await _click(main.get_node("GameMenu")): return
			if not await _click(main.room_leave): return
		else:
			main._on_leave_room()
		if not await _wait("owner returns to lobby", func(): return client.status == "idle" and lobby.visible): return
		if main.playback.is_playing() or not client.room.is_empty():
			failure = "owner left while playback or room was still active"
			return
	else:
		_signal_file("observation", result)
		if not await _wait("owner leaves without ending game", func(): return client.status == "online" and not client.room.members[0].connected and not speed.disabled): return
		main._on_leave_room()
		if not await _wait("return to lobby", func(): return client.status == "idle" and lobby.visible): return
	print("Verified lobby clicks, 2 seats, owner-only start, matching first roll, exit. Actor: ", actor)
