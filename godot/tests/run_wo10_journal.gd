extends SceneTree

const Game = preload("res://scripts/host/local_game.gd")
const Host = preload("res://scripts/host/local_host.gd")
const Multi = preload("res://scripts/rules/multiplayer.gd")
const Diff = preload("res://tests/rule_diff.gd")
const Errors = preload("res://tests/engine_errors.gd")
var errors := Errors.new()


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var file := ""
	var dump := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--journal="): file = arg.trim_prefix("--journal=")
		if arg.begins_with("--dump="): dump = arg.trim_prefix("--dump=")
	var started := Time.get_ticks_msec()
	var result := _replay(file, dump)
	await process_frame
	await process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	OS.remove_logger(errors)
	var passed := result.is_empty() and errors.count == 0 and orphans == 0
	print("WO10 journal %s: %s; %d ms, %d runtime errors, %d orphan nodes" %
		["PASS" if passed else "FAIL",result,Time.get_ticks_msec()-started,errors.count,orphans])
	quit(0 if passed else 1)


func _replay(path: String, dump: String) -> String:
	if not FileAccess.file_exists(path):
		return "Missing --journal=<file>"
	var stream := FileAccess.open(path, FileAccess.READ)
	if stream == null:
		return "Cannot read " + path
	var header = JSON.parse_string(stream.get_line())
	if header is not Dictionary or header.get("version") != 1 or not header.has("initial"):
		return "Invalid trace header"
	var initial: Dictionary = header.initial
	var game := Game.new(initial.seed, initial.playerNames, initial.seats)
	var host := Host.new(game)
	for seat: String in initial.seats:
		if not host.bind_peer("peer/" + seat, seat):
			return "Invalid initial seats"
	var step := 0
	var victory := false
	var restart_step := -1
	var moved_after_restart := false
	while stream.get_position() < stream.get_length():
		var row = JSON.parse_string(stream.get_line())
		if row is Dictionary and row.get("end") == true:
			if row.steps != step - 1 or stream.get_position() != stream.get_length():
				return "Wrong input count or data after trailer"
			if row.get("complete", false) and not (victory and moved_after_restart):
				return "Full game must win, restart, and accept the next move"
			print("WO10 inputs matched: ", row.steps)
			return ""
		if row is not Array or row.size() != 2 or (step == 0) != (row[0] == null):
			return "Malformed row at input %d" % step
		var input = row[0]
		var authorized := true
		var accepted := true
		if input != null:
			var previous := game.snapshot()
			authorized = Multi.can_act(previous, input.action, input.seat)
			accepted = host.submit("peer/" + str(input.seat), str(step), input.action)
			if accepted and input.action.type == "restart":
				if previous.phase.kind != "gameOver" or restart_step >= 0: return "Unexpected restart"
				restart_step = step
			elif accepted and restart_step >= 0:
				moved_after_restart = true
		var actual := {"state":game.snapshot(), "actor":game.current_actor(), "views":{}}
		victory = victory or actual.state.phase.kind == "gameOver"
		for seat: String in initial.seats:
			actual.views[seat] = host.room_for_peer("peer/" + seat).state
		var wrong_decision: bool = input != null and (authorized != input.authorized or accepted != input.accepted)
		if wrong_decision or Diff.digest(actual) != row[1]:
			var failure := "seed %d seats %d input %d %s authorized=%s accepted=%s" % [
				initial.seed,initial.seats.size(),step,JSON.stringify(input),authorized,accepted]
			if not dump.is_empty():
				var output := FileAccess.open(dump, FileAccess.WRITE)
				if output == null: return failure + "; could not write diagnostic"
				output.store_string(JSON.stringify({"seed":initial.seed,"count":initial.seats.size(),"step":step,
					"input":input,"actual":actual,"authorized":authorized,"accepted":accepted}, "", true, true))
			return failure
		step += 1
	return "Truncated trace (missing trailer)"
