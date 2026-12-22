extends RefCounted

## The transport supplies a fresh peer handle for every connection. A seat
## belongs to the token presented at admission, never to an action field.
signal outgoing(peer: String, bytes: PackedByteArray)

const Host = preload("res://scripts/server/room_host.gd")
const Wire = preload("res://scripts/shared/net/room_protocol.gd")
const ALPHABET := "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"
const EMPTY_TTL_MS := 10 * 60 * 1000
const IDLE_TTL_MS := 2 * 60 * 60 * 1000
const MAX_ROOMS := 64

class Room:
	var host: Host
	var last_activity: int

var _rooms := {}
var _peers := {}
var _clock: Callable
var _seed_source: Callable
var _crypto := Crypto.new()


func _init(clock := Time.get_ticks_msec, seed_source: Callable = Callable()) -> void:
	_clock = clock
	_seed_source = seed_source


func health() -> Dictionary:
	return {"type":"health", "ok":true, "engine":"godot", "rooms":_rooms.size(),
		"players":_peers.size(), "versions":Wire.versions()}


func _identity(peer: String) -> String:
	return _peers[peer].identity if _peers.has(peer) else ""


func _allocate_code() -> String:
	for attempt in 32:
		var code := ""
		for byte in _crypto.generate_random_bytes(5):
			code += ALPHABET[byte % ALPHABET.length()]
		if not _rooms.has(code):
			return code
	return ""


func _error(peer: String, message: String) -> void:
	outgoing.emit(peer, Wire.encode({"type":"error", "message":message}))


func _admit(peer: String, message: Dictionary) -> void:
	var versions: Variant = message.get("versions")
	if versions is not Dictionary:
		_error(peer, "请更新骰境登峰客户端后再连接")
		return
	var reason := Wire.version_error(versions)
	if not reason.is_empty():
		_error(peer, reason)
		return
	var token: Variant = message.get("playerToken")
	var display_name: Variant = message.get("playerName", "")
	if token is not String or token.length() < 32 or token.length() > 128 or display_name is not String:
		_error(peer, "缺少有效的玩家身份或名称")
		return
	var creating: bool = message.type == "createRoom"
	var code := ""
	var room: Room
	if creating:
		var capacity: Variant = message.get("capacity")
		if (capacity is not float and capacity is not int) or not is_finite(capacity) \
				or capacity < 2 or capacity > 4 or capacity != floor(capacity):
			_error(peer, "房间人数必须为 2–4 人")
			return
		code = _allocate_code()
		if _rooms.size() >= MAX_ROOMS or code.is_empty():
			_error(peer, "当前房间已满，请稍后再建队")
			return
		room = Room.new()
		room.host = Host.new(_identity, _clock, _seed_source)
		room.host.packet_ready.connect(outgoing.emit)
		_rooms[code] = room
	else:
		if message.get("roomCode") is String:
			code = message.roomCode.strip_edges().to_upper()
		if not _rooms.has(code):
			_error(peer, "房间不存在或已关闭")
			return
		room = _rooms[code]
	_peers[peer] = {"code":code, "identity":token.sha256_text()}
	if creating:
		reason = room.host.create(peer, display_name, int(message.capacity), code)
		if not reason.is_empty():
			_rooms.erase(code)
			_error(peer, reason)
	else:
		reason = room.host.join(peer, display_name, versions, message.get("resume", false) == true)
	if reason.is_empty():
		room.last_activity = _clock.call()
	else:
		_peers.erase(peer)


func receive(peer: String, bytes: PackedByteArray) -> void:
	if bytes.is_empty() or bytes.size() > Wire.MAX_REQUEST_BYTES:
		_error(peer, "请求长度无效")
		return
	var json := JSON.new()
	if json.parse(bytes.get_string_from_utf8()) != OK or json.data is not Dictionary:
		_error(peer, "无法解析请求")
		return
	var message: Dictionary = json.data
	if not _peers.has(peer):
		match message.get("type"):
			"health": outgoing.emit(peer, Wire.encode(health()))
			"createRoom", "joinRoom": _admit(peer, message)
			_: _error(peer, "请先创建或加入房间")
		return
	var code: String = _peers[peer].code
	var room: Room = _rooms[code]
	match message.get("type"):
		"startGame":
			if not room.host.start(peer, message.get("fastPlayback", false)).is_empty(): return
		"setPlaybackSpeed":
			if not room.host.set_playback_speed(peer, message.get("fastPlayback")).is_empty(): return
		"leaveRoom":
			room.host.leave(peer)
			_peers.erase(peer)
		_:
			# RoomHost validates the entire versioned action envelope.
			if not room.host.receive(peer, bytes).is_empty(): return
	room.last_activity = _clock.call()
	if room.host.is_closed():
		_forget(code)


func disconnect_peer(peer: String) -> void:
	if not _peers.has(peer): return
	var code: String = _peers[peer].code
	var room: Room = _rooms[code]
	_peers.erase(peer)
	room.host.disconnect_peer(peer)
	room.last_activity = _clock.call()


func is_seated(peer: String) -> bool:
	return _peers.has(peer)


func _forget(code: String) -> void:
	for peer: String in _peers.keys():
		if _peers[peer].code == code:
			_peers.erase(peer)
	_rooms.erase(code)


func poll() -> void:
	var now := int(_clock.call())
	for code: String in _rooms.keys():
		var room: Room = _rooms[code]
		room.host.poll()
		var limit := IDLE_TTL_MS if room.host.has_online_member() else EMPTY_TTL_MS
		if now - room.last_activity >= limit:
			room.host.close_room("房间长时间没有操作，已关闭")
		if room.host.is_closed():
			_forget(code)
