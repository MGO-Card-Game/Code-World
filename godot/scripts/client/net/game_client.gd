extends Node

## Presents a seat-scoped RoomView from the WebSocket server or the local host.

signal status_changed(status: String)
signal room_changed(room: Dictionary)
signal playback_speed_changed(fast: bool)
signal error_received(message: String)
signal room_closed(reason: String)
signal local_debug_edited(seat: String, command: String)
signal action_pending_changed(pending: bool)

const IDENTITY_PATH := "user://dicebound_identity.cfg"
const ACTION_TIMEOUT_SECONDS := 5.0
const RECONNECT_DELAY_SECONDS := 2.0
const LocalGame = preload("res://scripts/shared/session/local_game.gd")
const LocalHost = preload("res://scripts/client/session/local_host.gd")
const Wire = preload("res://scripts/shared/net/room_protocol.gd")
const RoomTLS = preload("res://scripts/shared/net/room_tls.gd")
const CONNECT_TIMEOUT_SECONDS := 12.0

var server_url: String = "ws://127.0.0.1:8787"
var trusted_cert := ""
var status: String = "idle"
var room: Dictionary = {}

var identity_path: String
var _socket: WebSocketPeer
var _leaving: WebSocketPeer
var _leave_remaining := 0.0
var _local_host: LocalHost
var _local_debug_game: Variant
var _local_peer := ""
# 正常对局每次取新种子。回放可以固定种子或依次提供一组种子。
var local_seed_source: Callable = func() -> int: return randi()
var _request_sequence := 0
var _pending_message: Dictionary = {}
var _last_join: Dictionary = {}
var _player_name := ""
var _reconnect_remaining := -1.0
var _in_flight_request := "":
	set(value):
		var was_pending := not _in_flight_request.is_empty()
		_in_flight_request = value
		if was_pending != has_pending_action():
			action_pending_changed.emit(has_pending_action())
var _action_timeout_remaining := -1.0
var _connect_timeout_remaining := -1.0
var _pending_frame := PackedByteArray()
var _retry_count := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if identity_path.is_empty():
		identity_path = resolve_identity_path(args, OS.get_environment("DICEBOUND_PROFILE"))
	var default_url := str(ProjectSettings.get_setting("network/dicebound/server_url", server_url))
	server_url = resolve_server_url(default_url, args, OS.get_environment("DICEBOUND_SERVER_URL"))
	trusted_cert = _option(args, "--trusted-cert=")
	if trusted_cert.is_empty() and server_url == ProjectSettings.get_setting("network/dicebound/pinned_url", ""):
		trusted_cert = RoomTLS.BUNDLED_CERT
	var local_seed := _option(args, "--local-seed=")
	if local_seed.is_valid_int():
		local_seed_source = func() -> int: return int(local_seed)
	_player_name = load_player_name()
	set_process(true)


static func _option(args: PackedStringArray, prefix: String) -> String:
	for arg in args:
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix).strip_edges()
	return ""


static func resolve_identity_path(cmdline_args: PackedStringArray, env_profile: String) -> String:
	var invalid := RegEx.create_from_string(r'[\x00-\x1f<>:"/\\|?*]')
	for value in [_option(cmdline_args, "--profile="), env_profile]:
		var profile := invalid.sub(value, "", true).strip_edges().lstrip(". ").rstrip(". ")
		if not profile.is_empty():
			return "user://dicebound_identity_%s.cfg" % profile
	return IDENTITY_PATH


static func resolve_server_url(default_url: String, cmdline_args: PackedStringArray, env_url: String) -> String:
	var url := _option(cmdline_args, "--server=")
	if not url.is_empty():
		return url
	return default_url if env_url.strip_edges().is_empty() else env_url.strip_edges()


func _process(delta: float) -> void:
	# Flush the final leave before closing TCP. In particular a TLS send may
	# still be queued when the UI has already returned to the lobby.
	if _leaving != null:
		_leaving.poll()
		_leave_remaining -= delta
		if _leave_remaining <= 0.0 or _leaving.get_ready_state() == WebSocketPeer.STATE_CLOSED \
				or _leaving.get_available_packet_count() > 0:
			_leaving.close()
			_leaving = null
	if _connect_timeout_remaining >= 0.0:
		_connect_timeout_remaining -= delta
		if _connect_timeout_remaining <= 0.0:
			_handle_socket_closed("等待房间服响应超时")
	if _action_timeout_remaining >= 0.0:
		_action_timeout_remaining -= delta
		if _action_timeout_remaining <= 0.0:
			if _pending_frame.is_empty():
				_clear_in_flight()
			elif _retry_count < 2 and _send_frame(_pending_frame):
				_retry_count += 1
				_action_timeout_remaining = ACTION_TIMEOUT_SECONDS
			else:
				_handle_socket_closed("操作确认超时")

	if _reconnect_remaining >= 0.0:
		_reconnect_remaining -= delta
		if _reconnect_remaining <= 0.0:
			_reconnect_remaining = -1.0
			_reconnect()

	if _socket == null:
		return

	_socket.poll()
	var ready_state := _socket.get_ready_state()
	if ready_state == WebSocketPeer.STATE_OPEN:
		_send_pending_message()
		_receive_packets()
	elif ready_state == WebSocketPeer.STATE_CLOSED:
		_handle_socket_closed(_socket.get_close_reason())


func create_room(player_name: String, capacity: int) -> void:
	if _local_host != null:
		disconnect_from_server()
	_player_name = _normalized_name(player_name)
	_save_identity(_player_name)
	_last_join.clear()
	_pending_message = {
		"type": "createRoom",
		"capacity": clampi(capacity, 2, 4),
		"requestId": _next_request_id(),
		"playerName": _player_name,
		"playerToken": _load_or_create_token(),
		"versions": Wire.versions(),
	}
	_connect_to_server()


func join_room(room_code: String, player_name: String) -> void:
	if _local_host != null:
		disconnect_from_server()
	_player_name = _normalized_name(player_name)
	_save_identity(_player_name)
	_last_join.clear()
	_queue_join(room_code.strip_edges().to_upper(), _player_name)
	_connect_to_server()


func start_game() -> void:
	_send({"type": "startGame", "requestId": _next_request_id(), "fastPlayback": load_fast_playback()})


func can_change_room_speed() -> bool:
	return status == "online" and room.has("fastPlayback") and room.seat == room.hostSeat


func request_playback_speed(fast: bool) -> void:
	if can_change_room_speed() and not _send({"type":"setPlaybackSpeed", "fastPlayback":fast}):
		_handle_socket_closed("发送演出倍速失败")


func is_local_game() -> bool:
	return _local_host != null


func start_local_game(seed_value: Variant = null) -> void:
	disconnect_from_server()
	var seed_number := int(local_seed_source.call()) if seed_value == null else int(seed_value)
	var game: LocalGame
	if OS.is_debug_build():
		# 只在此处创建可编辑的游戏。Steam 房主和 WebSocket 客户端都没有这个实例。
		_local_debug_game = load("res://scripts/debug/local_debug_game.gd").new(seed_number)
		game = _local_debug_game
	else:
		game = LocalGame.new(seed_number)
	_local_host = LocalHost.new(game)
	for seat: String in ["player1", "player2"]:
		_local_host.bind_peer("local/" + seat, seat)
	_set_status("local")
	_publish_local_room()


func can_debug_local() -> bool:
	return OS.is_debug_build() and status == "local" and _socket == null and _local_host != null and _local_debug_game != null


func local_debug_reason(seat: String, command: String, value: Variant = null) -> String:
	if not can_debug_local():
		return "仅开发版的本机双人对局可用"
	return _local_debug_game.edit_reason(seat, command, value)


## 本机专用调用。没有网络消息、请求号或正式动作类型。
func edit_local_game(seat: String, command: String, value: Variant = null) -> String:
	if not can_debug_local():
		return "仅开发版的本机双人对局可用"
	var reason: String = _local_debug_game.edit(seat, command, value)
	if reason.is_empty():
		local_debug_edited.emit(seat, command)
		_publish_local_room()
	return reason


func _publish_local_room() -> void:
	_local_peer = "local/" + _local_host.current_actor()
	room = _local_host.room_for_peer(_local_peer)
	room_changed.emit(room)


func dispatch(action: Dictionary) -> void:
	if _local_host != null:
		# 同屏设备持有房主连接。只有整局重开由房主发起，其他操作仍由当前待办席提交。
		var peer := _local_peer
		if action.get("type") == "restart":
			peer = "local/" + room.hostSeat
			if not action.has("seed"):
				action = action.merged({"seed":int(local_seed_source.call())})
		if _local_host.submit(peer, _next_request_id(), action):
			_publish_local_room()
		else:
			error_received.emit("当前本机规则无法结算这项操作。")
		return
	if not _in_flight_request.is_empty():
		return
	if status != "online" or room.get("state") == null or not room.has("nextRequestId"):
		return
	var frame := Wire.request(room, action)
	if _send_frame(frame):
		_pending_frame = frame
		_in_flight_request = str(int(room.nextRequestId))
		_action_timeout_remaining = ACTION_TIMEOUT_SECONDS
	else:
		_handle_socket_closed("发送操作失败")


func leave_room() -> void:
	if _local_host == null and _send({"type": "leaveRoom", "requestId": _next_request_id()}):
		_leaving = _socket
		_socket = null
		_leave_remaining = 2.0
		_leaving.poll()
	disconnect_from_server()


func disconnect_from_server() -> void:
	_local_host = null
	_local_debug_game = null
	_local_peer = ""
	_last_join.clear()
	_pending_message.clear()
	_reconnect_remaining = -1.0
	_connect_timeout_remaining = -1.0
	_clear_in_flight()
	room.clear()
	if _socket != null:
		_socket.close()
	_socket = null
	_set_status("idle")


func load_player_name() -> String:
	var config := ConfigFile.new()
	if config.load(identity_path) != OK:
		return ""
	return str(config.get_value("identity", "player_name", ""))


func save_player_name(value: String) -> void:
	_save_identity(_normalized_name(value))


func load_muted() -> bool:
	return load_settings().muted


func load_music_muted() -> bool:
	return load_settings().music_muted


func save_muted(muted: bool, music_muted: bool) -> void:
	var config := ConfigFile.new()
	config.load(identity_path)
	config.set_value("audio", "muted", muted)
	config.set_value("audio", "music_muted", music_muted)
	config.save(identity_path)


## 音乐和音效保留上一次非零音量，沿用大厅的静音开关和旧档案。
func load_settings() -> Dictionary:
	var config := ConfigFile.new()
	config.load(identity_path)
	var muted := bool(config.get_value("audio", "muted", false))
	var settings := {
		"muted": muted, "music_muted": bool(config.get_value("audio", "music_muted", muted)),
		"mute_unfocused": bool(config.get_value("audio", "mute_unfocused", false)),
		"fullscreen": bool(config.get_value("display", "fullscreen", false)),
	}
	for key: String in ["master", "music", "sfx"]:
		var value: Variant = config.get_value("audio", key, 100)
		settings[key] = clampi(int(value), 0 if key == "master" else 1, 100) if value is int or value is float else 100
	return settings


func save_settings(settings: Dictionary) -> Error:
	var config := ConfigFile.new()
	var status_code := config.load(identity_path)
	if status_code != OK and status_code != ERR_FILE_NOT_FOUND:
		return status_code
	for key: String in ["master", "music", "sfx", "muted", "music_muted", "mute_unfocused"]:
		config.set_value("audio", key, settings[key])
	config.set_value("display", "fullscreen", settings.fullscreen)
	return config.save(identity_path)


func load_fast_playback() -> bool:
	var config := ConfigFile.new()
	if config.load(identity_path) != OK:
		return false
	# 老档案只有战斗倍速。首次切换后统一保存为演出倍速。
	return bool(config.get_value("presentation", "fast_playback", config.get_value("presentation", "fast_battle", false)))


func save_fast_playback(fast: bool) -> void:
	var config := ConfigFile.new()
	config.load(identity_path)
	config.set_value("presentation", "fast_playback", fast)
	config.save(identity_path)


func _connect_to_server() -> void:
	_reconnect_remaining = -1.0
	_connect_timeout_remaining = CONNECT_TIMEOUT_SECONDS
	_set_status("connecting")
	if _socket != null and _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_send_pending_message()
		return

	_socket = WebSocketPeer.new()
	_socket.inbound_buffer_size = 512 * 1024
	_socket.heartbeat_interval = 5.0
	var tls: TLSOptions
	if server_url.begins_with("wss://") and not trusted_cert.is_empty():
		tls = RoomTLS.trusted_client(trusted_cert)
		if tls == null:
			_handle_socket_closed("无法加载服务器证书，请检查客户端版本")
			return
	var error := _socket.connect_to_url(server_url, tls)
	if error != OK:
		_handle_socket_closed(error_string(error))


func _queue_join(room_code: String, player_name: String) -> void:
	_pending_message = {
		"type": "joinRoom",
		"requestId": _next_request_id(),
		"roomCode": room_code,
		"playerName": player_name,
		"playerToken": _load_or_create_token(),
		"versions": Wire.versions(),
		"resume": not _last_join.is_empty(),
	}


func _reconnect() -> void:
	if _last_join.is_empty():
		return
	_queue_join(str(_last_join.get("roomCode", "")), str(_last_join.get("playerName", "")))
	_connect_to_server()


func _send_pending_message() -> void:
	if _pending_message.is_empty():
		return
	if _send(_pending_message):
		_pending_message.clear()
	else:
		_handle_socket_closed()


func _send(payload: Dictionary) -> bool:
	return _send_frame(Wire.encode(payload))


func _send_frame(bytes: PackedByteArray) -> bool:
	if _socket == null or _socket.get_ready_state() != WebSocketPeer.STATE_OPEN:
		return false
	return _socket.send(bytes, WebSocketPeer.WRITE_MODE_TEXT) == OK


func _receive_packets() -> void:
	while _socket != null and _socket.get_available_packet_count() > 0:
		var raw := _socket.get_packet().get_string_from_utf8()
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is not Dictionary:
			continue
		_handle_message(parsed as Dictionary)


func _handle_message(message: Dictionary) -> void:
	match str(message.get("type", "")):
		"roomState":
			var next_room: Variant = message.get("room", {})
			if next_room is not Dictionary or not next_room.get("code") or not next_room.get("seat"):
				return
			_connect_timeout_remaining = -1.0
			# A broadcast from another seat can arrive before our own receipt.
			if _pending_frame.is_empty() or next_room.get("gameId") != room.get("gameId") \
					or int(next_room.get("nextRequestId", 0)) > int(_in_flight_request):
				_clear_in_flight()
			room = (next_room as Dictionary).duplicate(true)
			if status == "connecting" and not _last_join.is_empty() and room.get("state") is Dictionary:
				# A reconnect is a snapshot. Keep the pending choice, not a second
				# playback of the action that granted the reward.
				room.resumed = true
				room.state.lastEvents = []
			if room.get("status") == "finished":
				# 最终快照留给演出和榜单。房间码已释放，不再重连或重发操作。
				_last_join.clear()
				_reconnect_remaining = -1.0
				_clear_in_flight()
				if _socket != null:
					_socket.close()
					_socket = null
				_set_status("finished")
				room_changed.emit(room)
				return
			# 只有房间服已确认的座位才可用于断线重连。
			_last_join = {
				"roomCode": str(room.get("code", "")),
				"playerName": _player_name,
			}
			_set_status("online")
			room_changed.emit(room)
		"playbackSpeed":
			# 调速与行动回执独立，保留尚未确认的请求和当前演出。
			if status != "online" or not room.has("fastPlayback") or message.get("fastPlayback") is not bool:
				return
			room.fastPlayback = message.fastPlayback
			if can_change_room_speed():
				save_fast_playback(room.fastPlayback)
			playback_speed_changed.emit(room.fastPlayback)
		"error":
			_clear_in_flight()
			if message.has("nextRequestId") and room.has("nextRequestId"):
				room.nextRequestId = message.nextRequestId
			var reason := str(message.get("message", "服务器拒绝了请求"))
			if status == "connecting":
				var was_rejoining := not _last_join.is_empty()
				disconnect_from_server()
				if was_rejoining:
					room_closed.emit(reason)
					return
			error_received.emit(reason)
		"roomClosed":
			disconnect_from_server()
			room_closed.emit(str(message.get("reason", "房间已关闭")))
		"ack":
			pass


func _handle_socket_closed(reason := "") -> void:
	if _socket == null:
		return
	if _socket.get_ready_state() == WebSocketPeer.STATE_OPEN:
		_socket.close()
	_socket = null
	_connect_timeout_remaining = -1.0
	_pending_message.clear()
	_clear_in_flight()
	if not _last_join.is_empty():
		_reconnect_remaining = RECONNECT_DELAY_SECONDS
		_set_status("offline")
	else:
		_set_status("idle")
		error_received.emit("无法连接房间服，请确认服务已启动后重试。" if reason.is_empty() else "连接失败：%s" % reason)


func _next_request_id() -> String:
	_request_sequence += 1
	return "g%d" % _request_sequence


func _set_status(next_status: String) -> void:
	if status == next_status:
		return
	status = next_status
	status_changed.emit(status)


func has_pending_action() -> bool:
	return not _in_flight_request.is_empty()


func _clear_in_flight() -> void:
	_in_flight_request = ""
	_action_timeout_remaining = -1.0
	_pending_frame = PackedByteArray()
	_retry_count = 0


func _normalized_name(value: String) -> String:
	var normalized := value.strip_edges().substr(0, 16)
	return normalized if not normalized.is_empty() else "无名旅者"


func _save_identity(player_name: String) -> void:
	var config := ConfigFile.new()
	config.load(identity_path)
	config.set_value("identity", "player_name", player_name)
	if str(config.get_value("identity", "player_token", "")).is_empty():
		config.set_value("identity", "player_token", _generate_token())
	config.save(identity_path)


func _load_or_create_token() -> String:
	var config := ConfigFile.new()
	config.load(identity_path)
	var token := str(config.get_value("identity", "player_token", ""))
	if not token.is_empty():
		return token
	token = _generate_token()
	config.set_value("identity", "player_token", token)
	config.set_value("identity", "player_name", _player_name)
	config.save(identity_path)
	return token


func _generate_token() -> String:
	var bytes := Crypto.new().generate_random_bytes(16)
	var hex := ""
	for value in bytes:
		hex += "%02x" % value
	return "%s-%s-%s-%s-%s" % [
		hex.substr(0, 8),
		hex.substr(8, 4),
		hex.substr(12, 4),
		hex.substr(16, 4),
		hex.substr(20, 12),
	]
