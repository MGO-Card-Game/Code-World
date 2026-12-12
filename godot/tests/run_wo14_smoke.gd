extends "res://tests/run_solo_debug_smoke.gd"

## 只使用本机房主。传入 --captures=<目录> 可保存三种画布尺寸的实机操作记录。
const CameraTests = preload("res://tests/test_board_controls.gd")
const Diff = preload("res://tests/rule_diff.gd")
var captures := ""
var checks := 0


func _play() -> void:
	var journeys := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures="):
			captures = arg.trim_prefix("--captures=")
		if arg.begins_with("--journeys="):
			journeys = arg.trim_prefix("--journeys=")
	main.lobby_panel.show_dev_tools = false
	var suite := CameraTests.new(_check, main, client)
	if not captures.is_empty():
		if DirAccess.make_dir_recursive_absolute(captures) != OK:
			failure = "无法创建截图目录"
			return
		suite.capture = _snapshot
		await _snapshot("lobby")
	# 走格时间由用例推进，截图耗时不改变当前事件。
	main.set_process(false)
	await suite.run()
	print("WO14 local board: %d checks, %s" % [checks, "PASS" if failure.is_empty() else failure])
	if failure.is_empty() and not journeys.is_empty():
		await _run_journeys(journeys)
	main.set_process(true)


func _run_journeys(path: String) -> void:
	var games = JSON.parse_string(FileAccess.get_file_as_string(path))
	if games is not Array or games.is_empty():
		failure = "缺少本机双人对照数据"
		return
	var wins := {"player1":0, "player2":0}
	var inputs := 0
	for game: Dictionary in games:
		await _journey(game, wins[game.winner] == 0 and not captures.is_empty())
		if not failure.is_empty():
			return
		wins[game.winner] += 1
		inputs += game.steps.size()
	if wins.player1 == 0 or wins.player2 == 0:
		failure = "必须覆盖一席和二席获胜"
	print("WO14 journeys: ", wins, ", inputs before restart=", inputs)


func _settle() -> void:
	for frame in 3:
		await process_frame


## 从大厅到终局和新局第一手。每个动作都使用当前窗口的座位，禁止直接操作本机房主。
func _journey(game: Dictionary, take_photos: bool) -> void:
	var seeds := [game.seed, game.nextSeed]
	client.local_seed_source = func() -> int: return int(seeds.pop_front())
	await _settle()
	Pointer.click_button(main.local_button)
	main._skip_playback()
	var handoffs := 0
	for i in game.steps.size():
		var actor: String = client.room.seat
		var step: Array = game.steps[i]
		client.dispatch(step[0])
		main._skip_playback()
		if not failure.is_empty() or _digest() != step[1]:
			failure = "本机种子 %d 第 %d 手与参考结果不同 %s" % [game.seed, i + 1, failure]
			return
		if client.room.seat != actor:
			handoffs += 1
		if i % 30 == 0:
			await process_frame
	await _settle()
	var final: Dictionary = client.room.state
	if final.phase.kind != "gameOver" or final.phase.winnerId != game.winner or not main.outcome_overlay.visible:
		failure = "没有显示预期胜者"
		return
	if take_photos:
		await _snapshot(game.winner + "-victory")
	Pointer.click_button(main.outcome_overlay.options.buttons.restart)
	main._skip_playback()
	await _settle()
	if not seeds.is_empty() or _digest() != game.restart or not main.router.movement_die.is_visible_in_tree():
		failure = "胜利后无法开始新局 " + game.winner
		return
	if take_photos:
		await _snapshot(game.winner + "-restarted")
	Pointer.click_button(main.router.movement_die)
	if _digest() != game.roll:
		failure = "重开后投骰结果不匹配 " + game.winner
		return
	print("WO14 journey PASS seed=%d winner=%s turn=%d steps=%d handoffs=%d" % [
		game.seed, game.winner, final.turn, game.steps.size(), handoffs])
	main._on_leave_room()


func _digest() -> String:
	var host := client._local_host
	var views := {}
	for seat: String in ["player1", "player2"]:
		views[seat] = client.room.state if seat == client.room.seat else host.room_for_peer("local/" + seat).state
	return Diff.digest({"state":host._game.snapshot(), "actor":client.room.seat, "views":views})


func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failure = description
		printerr("FAIL: ", description)


func _snapshot(label: String) -> void:
	await create_timer(0.25).timeout
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame == null or frame.save_png(captures.path_join(label + ".png")) != OK:
		failure = "无法保存截图 " + label
