extends RefCounted

const Client = preload("res://scripts/client/net/game_client.gd")
var check: Callable


class PendingClient extends Client:
	# 由测试决定在握手阶段断开，或交付服务器的入队答复。
	func _connect_to_server() -> void:
		_socket = WebSocketPeer.new()
		_set_status("connecting")


func run(check_fn: Callable, client: Client) -> void:
	check = check_fn
	_test_config()
	_test_first_join(client.identity_path)
	check.call(not client.load_muted() and not client.load_music_muted(), "旧身份档案默认开启音乐和音效")
	var old_audio := ConfigFile.new()
	old_audio.load(client.identity_path)
	old_audio.set_value("audio", "muted", true)
	old_audio.save(client.identity_path)
	check.call(client.load_music_muted(), "没有独立音乐偏好时继承原静音设置")
	_test_speed_preference(client)


func _test_config() -> void:
	var base := "user://dicebound_identity"
	check.call(Client.resolve_identity_path([], "") == base + ".cfg", "default identity")
	check.call(Client.resolve_identity_path([], "local") == base + "_local.cfg", "environment profile")
	check.call(Client.resolve_identity_path(["--profile=p2"], "p1") == base + "_p2.cfg", "CLI profile precedence")
	check.call(Client.resolve_identity_path(["--profile=../p:2*?"], "") == base + "_p2.cfg", "clean profile")
	check.call(Client.resolve_identity_path([], "远征.二队") == base + "_远征.二队.cfg", "valid profile characters preserved")
	check.call(Client.resolve_identity_path(["--profile=/..:"], "") == base + ".cfg", "empty sanitized profile")
	check.call(Client.resolve_server_url("ws://local", [], "") == "ws://local", "default server")
	check.call(Client.resolve_server_url("ws://local", [], " ws://env ") == "ws://env", "environment server")
	check.call(Client.resolve_server_url("ws://local", ["--server=wss://cli"], "ws://env") == "wss://cli", "CLI server precedence")


func _test_speed_preference(client: Client) -> void:
	check.call(not client.load_fast_playback(), "未设置倍速时默认 1×")
	var old := ConfigFile.new()
	old.load(client.identity_path)
	old.set_value("presentation", "fast_battle", true)
	old.save(client.identity_path)
	check.call(client.load_fast_playback(), "旧战斗倍速作为全局倍速初始值")
	client.save_fast_playback(false)
	check.call(not client.load_fast_playback() and client.load_muted(), "新选择优先于旧战斗设置，保留原音效偏好")


func _test_first_join(path: String) -> void:
	var client := PendingClient.new()
	client.identity_path = path
	var errors: Array[String] = []
	client.error_received.connect(func(reason: String) -> void: errors.append(reason))
	client.join_room("ABCDE", "青岚")
	client._handle_socket_closed()
	client._process(Client.RECONNECT_DELAY_SECONDS + 1.0)
	check.call(errors == ["无法连接房间服，请确认服务已启动后重试。"] and client.status == "idle"
		and client._socket == null and client._pending_message.is_empty(), "首次连接失败只报错一次并可手动重试")
	client.create_room("青岚", 2)
	client._pending_message.clear() # 建队请求已发送，还没有收到座位。
	client._handle_socket_closed()
	check.call(errors.size() == 2 and client.status == "idle" and client._reconnect_remaining < 0.0, "建队等候入座时断线也会报错")
	client.join_room("ABCDE", "青岚")
	client._handle_message({"type": "error", "message": "房间不存在"})
	check.call(errors.size() == 3 and errors.back() == "房间不存在" and client.status == "idle"
		and client._last_join.is_empty(), "房间服拒绝首次入队时保留原因并回到空闲")
	client.free()
