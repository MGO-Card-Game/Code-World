extends "res://tests/scene_smoke.gd"

## 只使用本机房主。传入 --captures=<目录> 可保存三种画布尺寸的实机操作记录。
const CameraTests = preload("res://tests/test_board_controls.gd")
const Journey = preload("res://tests/journey_policy.gd")
var captures := ""
var checks := 0


func _play() -> void:
	var journeys := "--journeys" in OS.get_cmdline_user_args()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--captures="):
			captures = arg.trim_prefix("--captures=")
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
	if failure.is_empty() and journeys:
		await _run_journeys()
	main.set_process(true)


func _run_journeys() -> void:
	var wins := {"player1":0, "player2":0}
	for seed_value in Journey.LOCAL_SEEDS:
		await _journey(seed_value, wins)
		if not failure.is_empty(): return
	if wins.player1 == 0 or wins.player2 == 0:
		failure = "必须覆盖一席和二席获胜"
	print("WO14 journeys: ", wins)


func _settle() -> void:
	for frame in 3:
		await process_frame


func _matches(expected: Dictionary, data: Dictionary) -> bool:
	var host := client._local_host
	if host == null or not failure.is_empty() or host._game.snapshot() != expected \
			or client.room.seat != Journey.Multi.current_actor(expected):
		return false
	for seat: String in ["player1", "player2"]:
		var view: Dictionary = client.room.state if seat == client.room.seat else host.room_for_peer("local/" + seat).state
		if view != Journey.Multi.view_for(expected, seat, data): return false
	return true


## 大厅、热座换手、重开均走主场景。独立推进的规则状态用于逐手检查房主和两席视图。
func _journey(seed_value: int, wins: Dictionary) -> void:
	var seeds := [seed_value, seed_value + 1]
	var driver := Journey.new(seed_value, 2)
	var state := Journey.Game.new(seed_value).snapshot()
	client.local_seed_source = func() -> int: return seeds.pop_front()
	await _settle()
	Pointer.click_button(main.lobby_panel.local_button)
	main._skip_playback()
	var handoffs := 0
	var steps := 0
	while state.phase.kind != "gameOver":
		var step := driver.choose(state, steps, true)
		if step.is_empty() or steps >= Journey.LIMIT or step.seat != client.room.seat:
			failure = "本机种子 %d 第 %d 手无法推进 %s" % [seed_value, steps, state.phase.kind]
			return
		client.dispatch(step.action)
		main._skip_playback()
		state = step.next
		steps += 1
		if not _matches(state, driver.rules):
			failure = "本机种子 %d 第 %d 手状态或视图不同 %s" % [seed_value, steps, failure]
			return
		if client.room.seat != step.seat: handoffs += 1
		if steps % 30 == 0: await process_frame
	await _settle()
	var winner: String = state.phase.winnerId
	if not main.outcome_overlay.visible or handoffs == 0:
		failure = "缺少换手或胜利画面"
		return
	var take_photos: bool = wins[winner] == 0 and not captures.is_empty()
	wins[winner] += 1
	if take_photos: await _snapshot(winner + "-victory")
	Pointer.click_button(main.outcome_overlay.options.buttons.restart)
	main._skip_playback()
	await _settle()
	var fresh := Journey.Game.EngineRules.game_reducer(state, {"type":"restart"}, driver.rules, seed_value + 1)
	if not seeds.is_empty() or not _matches(fresh, driver.rules) or not main.router.movement_die.is_visible_in_tree():
		failure = "胜利后无法开始新局 " + winner
		return
	if take_photos: await _snapshot(winner + "-restarted")
	Pointer.click_button(main.router.movement_die)
	var rolled := Journey.Game.EngineRules.game_reducer(fresh, {"type":"rollMovement"}, driver.rules, 0)
	if is_same(fresh, rolled) or not _matches(rolled, driver.rules):
		failure = "重开后投骰结果不匹配 " + winner
		return
	print("WO14 journey PASS seed=%d winner=%s turn=%d steps=%d handoffs=%d" % [
		seed_value, winner, state.turn, steps, handoffs])
	main._on_leave_room()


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
