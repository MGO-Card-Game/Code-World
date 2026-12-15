extends SceneTree

const Client = preload("res://scripts/client/net/game_client.gd")
const EngineErrors = preload("res://tests/engine_errors.gd")
const Pointer = preload("res://tests/test_battle_pve.gd")

var client: Client
var main: Node
var identities: DirAccess
var errors := EngineErrors.new()
var failure := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	OS.add_logger(errors)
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
	await process_frame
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
