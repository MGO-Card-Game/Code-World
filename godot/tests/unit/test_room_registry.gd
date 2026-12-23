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
	check.call(replies.a.type == "roomState" and registry.health().players == 1 and registry.health().rooms == 1
		and _request("b2", _seat("B", code)).room.resumed, "开局后主动离开保留对局，凭原身份继续")
	_advance(Registry.IDLE_TTL_MS - 1)
	_request("probe", {"type":"health"})
	_advance(1)
	check.call(replies.a.type == "roomClosed" and registry.health().rooms == 0, "健康检查不会延长空闲房间寿命")
	_all_finish()
	# 测试时钟捕获了本用例，释放目录以解除循环引用。
	registry = null


## 经真实协议从四席开局推进到关房。仅在测试中布置站位、钥匙和巨龙血量。
func _dragon(code: String, peer: String) -> PackedByteArray:
	var host: Registry.Host = registry._rooms[code].host
	var game := host._game
	var state := game._state
	var seat: String = replies[peer].room.seat
	var player: Dictionary = state.players[seat]
	player.position = state.map.regions.back().gateIndex
	player.stageProgress.summit.bossKeyPurchased = true
	player.baseAttack = 100
	host._broadcast()
	registry.receive(peer, Wire.request(replies[peer].room, {"type":"openBossGate"}))
	registry.receive(peer, Wire.request(replies[peer].room, {"type":"chooseBossChallenge", "challenge":true}))
	game._state.phase.battle.attacker = "a"
	game._state.phase.battle.hpB = 1
	var frame := Wire.request(replies[peer].room, {"type":"submitScrollChoice", "side":"a", "instanceIds":[]})
	registry.receive(peer, frame)
	return frame


func _all_finish() -> void:
	var code: String = _request("a", _seat("A").merged({"capacity":4}, true)).room.code
	for peer in ["b", "c", "d"]:
		_request(peer, _seat(peer, code))
	_request("a", {"type":"startGame"})
	var host: Registry.Host = registry._rooms[code].host
	var game := host._game
	game._state.activePlayerId = "player1"
	game._state.turnOrder = ["player1", "player2", "player3", "player4"]
	var first := _dragon(code, "a")
	var won := game.snapshot()
	check.call(not host.is_closed() and won.finishOrder == ["player1"] and won.activePlayerId == "player2"
		and won.turn == 2 and replies.a.room.hostSeat == "player2", "房主首通后观战，二席接管倍速并开始下一回合")
	registry.receive("a", first)
	check.call(game.snapshot() == won and replies.a.room.enemyKills.player1 == 1
		and replies.a.room.state.lastEvents.is_empty(), "重复击龙回执不重复登记名次、击杀或补牌")
	_request("a", {"type":"leaveRoom"})
	check.call(registry.health().players == 3 and registry.health().rooms == 1
		and replies.b.room.state.finishOrder == ["player1"], "房主离开不解散房间")
	_request("c", {"type":"leaveRoom"})
	registry.disconnect_peer("d")
	_dragon(code, "b")
	var paused := game.snapshot()
	check.call(paused.phase.kind == "waitingForPlayers" and paused.turn == 2
		and paused.finishOrder == ["player1", "player2"], "最后一位在线玩家登顶，离线的两个席位不算完成")
	_advance(60000)
	check.call(game.snapshot() == paused and registry.health().rooms == 1, "没有可操作席时停止计时推进")
	var observer: Dictionary = _request("a2", _seat("A", code, true)).room
	check.call(observer.resumed and observer.state.phase.kind == "waitingForPlayers"
		and observer.state.finishOrder == paused.finishOrder, "冠军回座只能观战")
	var active: Dictionary = _request("d2", _seat("d", code, true)).room
	check.call(active.state.activePlayerId == "player4" and active.state.turn == 3
		and active.state.phase.kind == "awaitingRoll", "未通关玩家回座只启动一次回合")
	_request("b", {"type":"leaveRoom"})
	_dragon(code, "d2")
	check.call(game._state.phase.kind == "waitingForPlayers" and not host.is_closed(), "最后一席离线时仍不结算")
	_request("c2", _seat("c", code, true))
	game._state.phase = {"kind":"turnComplete"}
	host._broadcast()
	var cards: int = game._state.players.player3.scrolls.size()
	registry.receive("c2", Wire.request(replies.c2.room, {"type":"endTurn"}))
	check.call(game._state.turn == 5 and game._state.activePlayerId == "player3"
		and game._state.players.player3.scrolls.size() == cards + 1 and game._state.players.player1 == won.players.player1,
		"只剩一个人时正常补牌并连续行动，冠军的牌和战绩冻结")
	registry.disconnect_peer("c2")
	var held := game.snapshot()
	_advance(60000)
	check.call(game.snapshot() == held and _request("c3", _seat("c", code, true)).room.state.turn == 5,
		"仅观战者在线时不跳过最后一人的回合")
	var last := _dragon(code, "c3")
	for peer: String in ["a2", "c3", "d2"]:
		var result: Dictionary = replies[peer].room
		check.call(result.status == "finished" and result.state.phase.winnerId == "player1"
			and result.state.finishOrder == ["player1", "player2", "player4", "player3"]
			and result.enemyKills.player2 == 1 and result.enemyKills.player3 == 1,
			"每个在线席都保留冠军、离开者和正确名次 " + peer)
	check.call(host.is_closed() and registry.health().rooms == 0 and registry.health().players == 0
		and _request("x", _seat("A", code, true)).type == "error", "最后一人登顶立即释放邀请码和所有连接绑定")
	var final := game.snapshot()
	registry.receive("c3", last)
	check.call(game.snapshot() == final and replies.c3.type == "error", "终局重发不能复活房间")
