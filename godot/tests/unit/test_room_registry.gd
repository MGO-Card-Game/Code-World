extends RefCounted

## Dedicated-server lifetime is independent of the first player's connection.
const Registry = preload("res://scripts/server/room_registry.gd")
const Wire = preload("res://scripts/shared/net/room_protocol.gd")
var check: Callable
var registry: Registry
var replies := {}
var now := 0


func _init(check_fn: Callable) -> void:
	check = check_fn
	registry = Registry.new(func() -> int: return now, func() -> int: return 108)
	registry.outgoing.connect(_outgoing)


func _outgoing(peer: String, bytes: PackedByteArray) -> void:
	replies[peer] = JSON.parse_string(bytes.get_string_from_utf8())


func _request(peer: String, message: Dictionary) -> Dictionary:
	replies.erase(peer)
	registry.receive(peer, Wire.encode(message))
	return replies.get(peer, {})


func _seat(id: String, code := "", resume := false) -> Dictionary:
	var request := {"playerName":id, "playerToken":id.sha256_text(), "versions":Wire.versions()}
	if code.is_empty():
		return request.merged({"type":"createRoom", "capacity":2})
	return request.merged({"type":"joinRoom", "roomCode":code, "resume":resume})


func _advance(ms: int) -> void:
	now += ms
	registry.poll()


func run() -> void:
	var hello := _request("probe", {"type":"health"})
	check.call(hello.ok and hello.rooms == 0 and hello.players == 0 and not registry.is_seated("probe"),
		"独立服健康检查不会占座")
	var old := _seat("old")
	old.versions.protocol = 3
	check.call(hello.versions.protocol == Wire.VERSION and _request("old", old).type == "error"
		and registry.health().rooms == 0, "不支持房间倍速的旧客户端不能建房")
	old.erase("versions")
	check.call(_request("old", old).type == "error" and _request("old", {"type":"createSoloDebug"}).type == "error"
		and registry.health().rooms == 0, "独立服拒绝旧客户端和联机调试入口")
	var room: Dictionary = _request("a", _seat("A")).room
	var code: String = room.code
	check.call(code.length() == 5 and _request("b", _seat("B", code.to_lower())).room.seat == "player2"
		and registry.health().players == 2, "五位小写邀请码正常入座")
	check.call(_request("copy", _seat("A", code)).type == "error" and not registry.is_seated("copy")
		and registry.health().players == 2, "重复身份被拒绝后不留连接记录")
	registry.disconnect_peer("a")
	_advance(29999)
	check.call(not replies.b.room.members[0].connected and registry.health().players == 1,
		"独立服等待室保留断线房主 30 秒")
	var back: Dictionary = _request("a2", _seat("A", code, true)).room
	check.call(back.resumed and back.seat == back.hostSeat and replies.b.room.members[0].connected,
		"等待室房主跨连接回座")
	registry.disconnect_peer("b")
	_advance(30000)
	check.call(replies.a2.room.members.size() == 1 and _request("b2", _seat("B", code, true)).type == "error",
		"等待室释放超时来客，自动重连不能冒充新成员")
	_request("b3", _seat("B", code))
	registry.disconnect_peer("a2")
	_advance(30000)
	check.call(replies.b3.type == "roomClosed" and registry.health().rooms == 0 and registry.health().players == 0,
		"等待室房主超时通知来客并清理占位")
	code = _request("a", _seat("A")).room.code
	_request("b", _seat("B", code))
	var slow := {"type":"setPlaybackSpeed", "fastPlayback":false}
	check.call(_request("a", slow).type == "error"
		and _request("a", {"type":"startGame", "fastPlayback":2}).type == "error", "开局前不能调速，开局只接收布尔倍速")
	_request("a", {"type":"startGame", "fastPlayback":true})
	var id: String = replies.b.room.gameId
	check.call(replies.a.room.fastPlayback and replies.b.room.fastPlayback, "开局按房主选择的双倍速发牌")
	check.call(_request("b", slow.merged({"seat":"player1"})).message.contains("房主")
		and replies.a.room.fastPlayback, "来客声明房主席位也不能调速")
	check.call(_request("a", {"type":"setPlaybackSpeed"}).type == "error"
		and _request("a", {"type":"setPlaybackSpeed", "fastPlayback":"true"}).type == "error", "拒绝缺失或无效的倍率")
	check.call(_request("a", slow) == {"type":"playbackSpeed", "fastPlayback":false}
		and replies.a == replies.b, "房主切回原速只广播倍速")
	registry.disconnect_peer("a")
	_advance(30000)
	check.call(registry.health().rooms == 1 and replies.b.room.state.unavailablePlayerIds.has("player1")
		and _request("a2", _seat("A", code, true)).room.gameId == id and not replies.a2.room.fastPlayback,
		"开局后房主超时不会销毁对局或重置倍速")
	registry.disconnect_peer("a2")
	registry.disconnect_peer("b")
	_advance(Registry.EMPTY_TTL_MS - 1)
	check.call(registry.health().rooms == 1 and registry.health().players == 0, "全员断线期间等待原成员")
	_advance(1)
	check.call(registry.health().rooms == 0 and _request("b2", _seat("B", code, true)).type == "error",
		"全员离线十分钟后清理对局")
	code = _request("a", _seat("A")).room.code
	_request("b", _seat("B", code))
	_request("a", {"type":"startGame"})
	_request("b", {"type":"leaveRoom"})
	check.call(replies.a.type == "roomClosed" and registry.health().players == 0 and registry.health().rooms == 0,
		"来客在开局后主动离开会关闭对局")
	_request("a", _seat("A"))
	_advance(Registry.IDLE_TTL_MS - 1)
	_request("probe", {"type":"health"})
	_advance(1)
	check.call(replies.a.type == "roomClosed" and registry.health().rooms == 0, "健康检查不会延长空闲房间寿命")
	# 测试时钟捕获了本用例，释放目录以解除循环引用。
	registry = null
