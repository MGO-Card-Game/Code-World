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
	_test_profile_switch()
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


func _test_profile_switch() -> void:
	var folder := DirAccess.create_temp("dicebound_profile_")
	if folder == null:
		check.call(false, "创建隔离档案目录")
		return
	var client := PendingClient.new()
	var first := folder.get_current_dir().path_join("first.cfg")
	var second := folder.get_current_dir().path_join("second.cfg")
	client.identity_path = first
	client.join_room(" abcde ", "  青岚  ")
	var token: String = client._pending_message.playerToken
	check.call(client._pending_message.roomCode == "ABCDE" and client._pending_message.playerName == "青岚"
		and not token.is_empty() and not client._pending_message.resume, "首次加入按原格式规范昵称和房间码")
	client.save_muted(true, false)
	client.save_fast_playback(true)
	var config := ConfigFile.new()
	config.load(first)
	config.set_value("extension", "keep", 42)
	config.set_value("audio", "music", 0)
	config.set_value("audio", "master", 101)
	config.set_value("audio", "sfx", "invalid")
	config.save(first)
	var settings := client.load_settings()
	check.call(settings.master == 100 and settings.music == 1 and settings.sfx == 100
		and settings.muted and not settings.music_muted, "每次读取重新加载既有偏好并保留音量边界")
	settings.fullscreen = true
	check.call(client.save_settings(settings) == OK, "正常写入显示与音频偏好")
	client.identity_path = second
	check.call(client.load_player_name().is_empty() and not client.load_muted() and not client.load_fast_playback()
		and not client.load_settings().fullscreen, "切档不沿用上一席昵称或设置")
	client.create_room("   ", 2)
	check.call(client._pending_message.playerName == "无名旅者" and client._pending_message.playerToken != token,
		"新档案独立产生身份，空昵称沿用默认值")
	client.identity_path = first
	client.join_room("abcde", "  12345678901234567  ")
	config.load(first)
	check.call(client._pending_message.playerToken == token and client.load_player_name() == "1234567890123456"
		and client.load_fast_playback() and client.load_settings().fullscreen and config.get_value("extension", "keep") == 42,
		"换回首档后复用身份并保留其他字段，昵称仍最多 16 字")
	client.free()
	check.call(folder.remove("first.cfg") == OK and folder.remove("second.cfg") == OK, "清理两份隔离档案")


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
