extends SceneTree

const Client = preload("res://scripts/client/net/game_client.gd")
const EngineErrors = preload("res://tests/support/engine_errors.gd")
const Pointer = preload("res://tests/support/pointer.gd")

var client: Client
var main: Node
var identities: DirAccess
var errors := EngineErrors.new()
var failure := ""
var captures := ""
var checks := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	OS.add_logger(errors)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures="):
			captures = arg.trim_prefix("--captures=")
	if not captures.is_empty() and DirAccess.make_dir_recursive_absolute(captures) != OK:
		printerr("无法创建截图目录 ", captures)
		quit(1)
		return
	identities = DirAccess.create_temp("dicebound_scene_")
	client = root.get_node("GameClient")
	client.identity_path = identities.get_current_dir().path_join("solo.cfg")
	if "--muted" in OS.get_cmdline_user_args():
		client.save_muted(true, true)
	client.error_received.connect(func(reason: String) -> void: failure = reason)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	await _play()
	main.free()
	client.leave_room()
	if FileAccess.file_exists(client.identity_path):
		DirAccess.remove_absolute(client.identity_path)
	identities = null
	await process_frame
	# 与 run_tests.gd 一致，给音频线程时间释放最后一批大厅和地图循环音轨。
	await create_timer(0.2).timeout
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	OS.remove_logger(errors)
	var passed := failure.is_empty() and errors.count == 0 and orphans == 0
	print("Scene smoke %s: %s, %d runtime errors, %d orphan nodes" % [
		"PASS" if passed else "FAIL", failure, errors.count, orphans])
	quit(0 if passed else 1)


func _play() -> void:
	failure = "Missing scene test"


func _update(send: Callable, expected_phase: String) -> bool:
	var before := client.room
	send.call()
	var deadline := Time.get_ticks_msec() + 4000
	while is_same(before, client.room) and failure.is_empty() and Time.get_ticks_msec() < deadline:
		await process_frame
	if failure.is_empty():
		if is_same(before, client.room):
			failure = "timed out waiting for " + expected_phase
		elif client.room.state.phase.kind != expected_phase:
			failure = "expected %s, received %s" % [expected_phase, client.room.state.phase.kind]
	return failure.is_empty()


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		print("FAIL: ", label)
		if failure.is_empty():
			failure = label


func _snapshot(label: String) -> void:
	if captures.is_empty():
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame == null or frame.save_png(captures.path_join(label + ".png")) != OK:
		failure = "could not capture " + label
