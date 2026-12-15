extends Node

const Server = preload("res://scripts/server/websocket_server.gd")
const Protocol = preload("res://scripts/shared/net/room_protocol.gd")
const RoomTLS = preload("res://scripts/shared/net/room_tls.gd")
var _server: Server
var _probe: WebSocketPeer
var _sent := false
var _deadline := 0


func _option(name: String, fallback := "") -> String:
	var prefix := "--%s=" % name
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.trim_prefix(prefix)
	return fallback


func _fail(reason: String) -> void:
	printerr("Dicebound server: " + reason)
	set_process(false)
	get_tree().quit(1)


func _ready() -> void:
	Engine.max_fps = 60
	var bind_address := _option("bind", "127.0.0.1")
	var port_text := _option("port", "8787")
	if not port_text.is_valid_int() or int(port_text) < 1 or int(port_text) > 65535:
		_fail("invalid port")
		return
	var cert_path := _option("cert")
	if "--check" in OS.get_cmdline_user_args():
		_check(int(port_text), cert_path)
		return
	var key_path := _option("key")
	var options: TLSOptions
	if not key_path.is_empty() or not cert_path.is_empty():
		var key := CryptoKey.new()
		var cert := X509Certificate.new()
		if key.load(key_path) != OK or cert.load(cert_path) != OK:
			_fail("could not load server TLS key or certificate")
			return
		options = TLSOptions.server(key, cert)
	if Protocol.versions().is_empty() or Protocol.Rules.load_rules().is_empty() or Protocol.Catalog.load_catalog().is_empty():
		_fail("invalid content or rules")
		return
	_server = Server.new()
	var result := _server.listen(int(port_text), bind_address, options)
	if result != OK:
		_fail("listen failed: " + error_string(result))
		return
	print("Dicebound ready on %s://%s:%d (protocol %d)" % [
		"ws" if options == null else "wss", bind_address, _server.port(), Protocol.VERSION])


## Exercise the actual local WebSocket listener. Never load or print player data.
func _check(port: int, cert_path: String) -> void:
	var options: TLSOptions
	if not cert_path.is_empty():
		options = RoomTLS.trusted_client(cert_path)
		if options == null:
			_fail("cannot load public certificate")
			return
	_probe = WebSocketPeer.new()
	_deadline = Time.get_ticks_msec() + 8000
	var url := "%s://127.0.0.1:%d" % ["ws" if options == null else "wss", port]
	if _probe.connect_to_url(url, options) != OK:
		_fail("health connection failed")


func _process(_delta: float) -> void:
	if _server != null:
		_server.poll()
		return
	_probe.poll()
	if Time.get_ticks_msec() > _deadline or _probe.get_ready_state() == WebSocketPeer.STATE_CLOSED:
		_fail("health check failed")
		return
	if _probe.get_ready_state() != WebSocketPeer.STATE_OPEN: return
	if not _sent:
		_sent = _probe.send_text('{"type":"health"}') == OK
	if _probe.get_available_packet_count() > 0:
		var raw := _probe.get_packet().get_string_from_utf8()
		var result: Variant = JSON.parse_string(raw)
		if result is not Dictionary or result.get("type") != "health" or not result.get("ok") \
				or result.get("versions") is not Dictionary or not Protocol.version_error(result.versions).is_empty():
			_fail("health check version mismatch")
			return
		print("Dicebound health " + raw)
		_probe.close()
		get_tree().quit()


func _exit_tree() -> void:
	if _server != null:
		_server.stop()
