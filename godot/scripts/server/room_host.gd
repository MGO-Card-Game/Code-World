extends RefCounted

## One authoritative room. The adapter supplies an authenticated identity for
## each live connection, or "" if it does not belong to this room. Never take
## an identity or seat from a client message. Only packet_ready leaves the host.
signal packet_ready(peer: String, packet: PackedByteArray)

const Game = preload("res://scripts/shared/session/local_game.gd")
const Protocol = preload("res://scripts/shared/net/room_protocol.gd")
const GRACE_MS := 30_000
const SEATS := ["player1", "player2", "player3", "player4"]


class Member:
	var identity: String
	var peer: String
	var seat: String
	var name: String
	var deadline := -1
	var next_request := 1
	var last_request := {}
	var last_error := ""

	func _init(id: String, connection: String, slot: String, display_name: String) -> void:
		identity = id
		peer = connection
		seat = slot
		name = display_name.strip_edges().left(16)
		if name.is_empty():
			name = "无名旅者"

	func online() -> bool:
		return not peer.is_empty()


var _identity_for: Callable
var _clock: Callable
var _seed_source: Callable
var _capacity := 0
var _members: Array[Member] = []
var _game: Game
var _code := ""
var _game_id := ""
var _fast_playback := false
var _revision := 0
var _paired_action := ""
var _closed := false
var _replay := {}


func _init(identity_for: Callable, clock := Time.get_ticks_msec, seed_source: Callable = Callable()) -> void:
	_identity_for = identity_for
	_clock = clock
	_seed_source = seed_source if seed_source.is_valid() else func() -> int: return randi()


func create(peer: String, player_name: String, capacity: int, server_code := "") -> String:
	if _closed or not _members.is_empty(): return "房间已创建或关闭"
	if capacity < 2 or capacity > 4: return "房间人数必须为 2–4 人"
	var identity := _identity(peer)
	if identity.is_empty(): return "未确认房主身份"
	var error := Protocol.version_error(Protocol.versions())
	if not error.is_empty(): return error
	_capacity = capacity
	_code = server_code if not server_code.is_empty() else Crypto.new().generate_random_bytes(3).hex_encode().left(5).to_upper()
	_members.append(Member.new(identity, peer, SEATS[0], player_name))
	_broadcast()
	return ""


func join(peer: String, player_name: String, versions: Dictionary, resuming := false) -> String:
	poll()
	if _closed or _members.is_empty(): return _reject(peer, "房间已关闭")
	var identity := _identity(peer)
	if identity.is_empty(): return _reject(peer, "你不是该房间的成员")
	var error := Protocol.version_error(versions)
	if not error.is_empty(): return _reject(peer, error)
	for member in _members:
		if member.identity != identity:
			continue
		if member.online():
			if member.peer != peer: return _reject(peer, "该账号已在房间中")
			_send_view(member, false, false)
			return ""
		member.peer = peer
		member.deadline = -1
		_set_online(member, true)
		_broadcast(false, peer)
		return ""
	if resuming: return _reject(peer, "原席位已释放，请重新入座")
	if _game != null: return _reject(peer, "对局已经开始，只能由原成员回座")
	if _members.size() >= _capacity: return _reject(peer, "房间已满")
	for seat: String in SEATS:
		if not _members.any(func(m: Member) -> bool: return m.seat == seat):
			_members.append(Member.new(identity, peer, seat, player_name))
			break
	_broadcast()
	return ""


func start(peer: String, fast_playback: Variant = false) -> String:
	poll()
	if _closed or _members.is_empty() or _members[0].peer != peer: return _reject(peer, "只有房主可以开始游戏")
	if _game != null: return _reject(peer, "对局已经开始")
	if fast_playback is not bool: return _reject(peer, "演出倍速无效")
	if _members.size() < 2: return _reject(peer, "至少需要两名玩家")
	if not _all_online(): return _reject(peer, "请等待所有玩家重新连接")
	var names := {}
	for member in _members:
		names[member.seat] = member.name
	var seed_value := int(_seed_source.call())
	var game := Game.new(seed_value, names, names.keys())
	if not game.has_seat(SEATS[0]): return _reject(peer, "无法创建对局，请检查规则数据")
	_game = game
	_fast_playback = fast_playback
	_replay = {"seed": seed_value, "names": names, "seats": names.keys(), "steps": []}
	_game_id = Crypto.new().generate_random_bytes(16).hex_encode()
	_broadcast(true)
	return ""


## 首位在线且未登顶的旅者负责调速，座位和先攻顺序保持不变。
func _speed_owner() -> Member:
	if _game == null: return _members[0]
	for member in _members:
		if member.online() and not _game.finished(member.seat):
			return member
	return null


## 单独广播，避免改变行动版本或打断双方同时选牌。
func set_playback_speed(peer: String, fast: Variant) -> String:
	poll()
	if _closed or _game == null: return _reject(peer, "对局尚未开始")
	var owner := _speed_owner()
	if owner == null or _member(peer) != owner: return _reject(peer, "只有当前房主可以调整演出倍速")
	if fast is not bool: return _reject(peer, "演出倍速无效")
	if _fast_playback == fast: return ""
	_fast_playback = fast
	var packet := Protocol.encode({"type":"playbackSpeed", "fastPlayback":_fast_playback})
	for member in _members:
		if member.online():
			packet_ready.emit(member.peer, packet)
	return ""


func _identity(peer: String) -> String:
	return "" if peer.is_empty() else _identity_for.call(peer)


func _member(peer: String) -> Member:
	if not _closed and not peer.is_empty():
		for member in _members:
			if member.peer == peer:
				return member
	return null


func _all_online() -> bool:
	return _members.all(func(m: Member) -> bool: return m.online())


func is_closed() -> bool:
	return _closed


func has_online_member() -> bool:
	return _members.any(func(m: Member) -> bool: return m.online())


## Monotonic IDs per member and game. Cache one receipt, since a peer sends
## one request at a time. Older IDs remain invalid after the receipt expires.
func receive(peer: String, packet: PackedByteArray) -> String:
	poll()
	var member := _member(peer)
	if member == null: return _reject(peer, "连接未入座或已失效")
	if _game == null: return _reject(peer, "对局尚未开始")
	var frame := Protocol.decode_request(packet)
	if frame.is_empty(): return _reject(peer, "操作格式无效")
	if frame == member.last_request:
		if not member.last_error.is_empty():
			return _reject(peer, member.last_error, member)
		_send_view(member, false, false)
		return ""
	if frame.gameId != _game_id: return _reject(peer, "对局已更换，请同步新局", member)
	if frame.requestId != member.next_request: return _reject(peer, "请求编号已使用或不连续", member)
	member.next_request += 1
	member.last_error = _apply(member, frame)
	member.last_request = frame
	if not member.last_error.is_empty():
		return _reject(peer, member.last_error, member)
	_broadcast(true, "", _game.parallel_action(frame.action))
	_resolve_absent_players()
	return ""


func _apply(member: Member, frame: Dictionary) -> String:
	var action: Dictionary = frame.action
	# Two participants may have decided at the same revision. Only the other
	# still-pending side of that exact decision can use the previous revision.
	if frame.revision != _revision and not (frame.revision == _revision - 1 \
			and not _paired_action.is_empty() and action.type == _paired_action):
		return "待办已变化，请按最新画面操作"
	if action.type == "restart":
		return "联机对局不能中途重开"
	if not _game.submit(member.seat, action):
		return "当前席位不能执行这项操作"
	_replay.steps.append({"seat": member.seat, "action": action})
	return ""


func _set_online(member: Member, online: bool) -> void:
	if _game != null:
		_game.set_online(member.seat, online)
		_replay.steps.append({"seat": member.seat, "online": online})


func disconnect_peer(peer: String) -> void:
	var member := _member(peer)
	if member == null: return
	member.peer = ""
	member.deadline = -1 if _game != null and _game.finished(member.seat) else int(_clock.call()) + GRACE_MS
	_set_online(member, false)
	_broadcast()


func leave(peer: String) -> void:
	var member := _member(peer)
	if member == null: return
	if _game != null:
		# 已登顶者可直接离开。其他人暂离仍保留原进度，不能以离房代替登顶。
		disconnect_peer(peer)
	elif member == _members[0]:
		_close("房主已离开，房间已关闭")
	else:
		_members.erase(member)
		_broadcast()


## Call even while idle. Delayed disconnect events for a replaced connection
## have no matching peer. Process elapsed deadlines before a rejoining packet.
func poll() -> void:
	if _closed: return
	var now := int(_clock.call())
	var due: Array[Member] = []
	for member in _members:
		if member.online() and _identity(member.peer) != member.identity:
			disconnect_peer(member.peer)
			if _closed: return
		if member.deadline >= 0 and member.deadline <= now:
			due.append(member)
	# If both sides of a duel timed out between polls, the earlier deadline
	# determines the forfeit, regardless of their order in the lobby.
	due.sort_custom(func(a: Member, b: Member) -> bool:
		return a.deadline < b.deadline if a.deadline != b.deadline else a.seat < b.seat)
	for member in due:
		# 只剩观战者时暂停，不能把最后一人的战斗判负或重复跳回合。
		if _game != null and _speed_owner() == null:
			return
		member.deadline = -1
		if _game == null:
			if member == _members[0]:
				_close("房主未能在 30 秒内回座，等待室已关闭")
				return
			_members.erase(member)
			_broadcast()
		elif _timeout(member):
			_resolve_absent_players()


func _timeout(member: Member) -> bool:
	if not _game.handle_disconnect_timeout(member.seat):
		return false
	_replay.steps.append({"seat": member.seat, "timeout": true})
	_broadcast(true)
	return true


## A decision can arrive after the timer already fired, e.g. a player
## targets a disconnected hand for discard. Do not wait for a second timer.
func _resolve_absent_players() -> void:
	if _speed_owner() == null: return
	for step in _members.size():
		var advanced := false
		for member in _members:
			if not member.online() and member.deadline < 0 and _game.waiting_for(member.seat):
				advanced = _timeout(member) or advanced
		if not advanced: return


func close_room(reason: String) -> void:
	if not _closed:
		_close(reason)


func _close(reason: String) -> void:
	_closed = true
	for member in _members:
		if member.online():
			packet_ready.emit(member.peer, Protocol.encode({"type": "roomClosed", "reason": reason}))


func _reject(peer: String, reason: String, member: Member = null) -> String:
	var error := {"type": "error", "message": reason}
	if member != null:
		error.nextRequestId = member.next_request
	if not peer.is_empty():
		packet_ready.emit(peer, Protocol.encode(error))
	return reason


func _broadcast(events := false, resumed_peer := "", paired_action := "") -> void:
	_revision += 1
	_paired_action = paired_action
	for member in _members:
		if member.online():
			_send_view(member, events, member.peer == resumed_peer)
	# 终局快照就是最后一帧。目录立即释放房间，不再广播会清空战绩的 roomClosed。
	if _game != null and _game.is_over():
		_closed = true


func _send_view(member: Member, events: bool, resumed: bool) -> void:
	if _identity(member.peer) != member.identity:
		return
	var members := []
	for m in _members:
		members.append({"seat": m.seat, "name": m.name, "connected": m.online()})
	var owner := _speed_owner()
	var room := {"code": _code, "status": "waiting" if _game == null else "playing",
		"hostSeat": owner.seat if owner != null else "", "seat": member.seat, "capacity": _capacity, "members": members,
		"gameId": _game_id, "revision": _revision, "nextRequestId": member.next_request, "state": null}
	if _game != null:
		if _game.is_over(): room.status = "finished"
		room.fastPlayback = _fast_playback
		room.state = Protocol.public_state(_game, member.seat, events)
		_game.add_final_scores(room)
	if resumed:
		room.resumed = true
	packet_ready.emit(member.peer, Protocol.encode({"type": "roomState", "room": room}))


## Host-local evidence. These copies contain private hands and random data.
func snapshot() -> Dictionary:
	return {} if _game == null else _game.snapshot()


func replay() -> Dictionary:
	return _replay.duplicate(true)
