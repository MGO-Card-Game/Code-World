extends RefCounted

## One polling loop owns all streams and game state. Never block on a slow
## client, and defer removal until after a room has finished broadcasting.
const Registry = preload("res://scripts/server/room_registry.gd")
const Wire = preload("res://scripts/shared/net/room_protocol.gd")
const MAX_CONNECTIONS := 256
const HANDSHAKE_MS := 10000
const ADMISSION_MS := 20000
const CLOSE_FLUSH_MS := 2000
const BURST := 32
const PER_SECOND := 12

class Connection:
	var tcp: StreamPeerTCP
	var tls: StreamPeerTLS
	var ws: WebSocketPeer
	var opened: int
	var flush_until := 0
	var rate_since: int
	var tokens := float(BURST)
	var failed := false

var _listener := TCPServer.new()
var _tls: TLSOptions
var _connections := {}
var _serial := 0
var _next_tick := 0
var rooms: Registry


func _init(registry := Registry.new()) -> void:
	rooms = registry
	rooms.outgoing.connect(_send)


func listen(port: int, address: String, options: TLSOptions = null) -> Error:
	_tls = options
	return _listener.listen(port, address)


func port() -> int:
	return _listener.get_local_port()


func _accept(now: int) -> void:
	var tcp := _listener.take_connection()
	if tcp == null: return
	if _connections.size() >= MAX_CONNECTIONS:
		tcp.disconnect_from_host()
		return
	tcp.set_no_delay(true)
	var connection := Connection.new()
	connection.tcp = tcp
	connection.opened = now
	connection.rate_since = now
	if _tls != null:
		connection.tls = StreamPeerTLS.new()
		if connection.tls.accept_stream(tcp, _tls) != OK:
			tcp.disconnect_from_host()
			return
	_serial += 1
	_connections[str(_serial)] = connection


func _handshake(connection: Connection) -> bool:
	var stream: StreamPeer = connection.tcp
	if connection.tls != null:
		connection.tls.poll()
		match connection.tls.get_status():
			StreamPeerTLS.STATUS_HANDSHAKING: return true
			StreamPeerTLS.STATUS_CONNECTED: stream = connection.tls
			_: return false
	var ws := WebSocketPeer.new()
	ws.inbound_buffer_size = Wire.MAX_REQUEST_BYTES * 2
	ws.outbound_buffer_size = 512 * 1024
	ws.max_queued_packets = 64
	ws.heartbeat_interval = 5.0
	if ws.accept_stream(stream) != OK: return false
	connection.ws = ws
	return true


func _send(peer: String, bytes: PackedByteArray) -> void:
	var connection: Connection = _connections.get(peer)
	if connection == null or connection.failed: return
	if connection.ws.send(bytes, WebSocketPeer.WRITE_MODE_TEXT) != OK:
		connection.failed = true


func _poll_peer(peer: String, connection: Connection, now: int) -> bool:
	if connection.failed: return false
	if rooms.is_seated(peer):
		connection.flush_until = now + CLOSE_FLUSH_MS
	elif now - connection.opened > ADMISSION_MS:
		# Removing a room queues the standings or roomClosed before releasing seats. Let TLS
		# flush that final frame without accepting more requests from the peer.
		if now >= connection.flush_until: return false
		connection.ws.poll()
		return connection.ws.get_ready_state() == WebSocketPeer.STATE_OPEN
	if connection.ws == null:
		if now - connection.opened > HANDSHAKE_MS: return false
		return _handshake(connection)
	var ws := connection.ws
	ws.poll()
	match ws.get_ready_state():
		WebSocketPeer.STATE_CONNECTING:
			return now - connection.opened <= HANDSHAKE_MS
		WebSocketPeer.STATE_CLOSED, WebSocketPeer.STATE_CLOSING:
			return false
	if ws.get_available_packet_count() == 0: return true
	connection.tokens = minf(BURST, connection.tokens + (now - connection.rate_since) * PER_SECOND / 1000.0)
	connection.rate_since = now
	for i in mini(8, ws.get_available_packet_count()):
		var bytes := ws.get_packet()
		if not ws.was_string_packet() or connection.tokens < 1 or bytes.size() > Wire.MAX_REQUEST_BYTES:
			return false
		connection.tokens -= 1
		rooms.receive(peer, bytes)
		if connection.failed: return false
	return true


func poll() -> void:
	var now := Time.get_ticks_msec()
	for i in 16:
		if not _listener.is_connection_available(): break
		_accept(now)
	for peer: String in _connections.keys():
		var connection: Connection = _connections[peer]
		if not _poll_peer(peer, connection, now):
			_connections.erase(peer)
			rooms.disconnect_peer(peer)
			connection.tcp.disconnect_from_host()
	if now >= _next_tick:
		rooms.poll()
		_next_tick = now + 100


func stop() -> void:
	_listener.stop()
	for connection: Connection in _connections.values():
		if connection.ws != null: connection.ws.close(1001, "Server shutdown")
		connection.tcp.disconnect_from_host()
	_connections.clear()
