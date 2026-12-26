extends "res://tests/support/scene_smoke.gd"

const BattleControls = preload("res://tests/ui/test_battle_controls.gd")
const GiantBattles = preload("res://tests/ui/test_giant_battles.gd")
const PveRewardTests = preload("res://tests/ui/test_pve_rewards.gd")
const MapEvents = preload("res://tests/ui/test_map_events.gd")
const ShopUI = preload("res://tests/ui/test_shop_ui.gd")
const HandUI = preload("res://tests/ui/test_hand_overlay.gd")
const ScrollCastTests = preload("res://tests/ui/test_scroll_cast.gd")
const EventFeedback = preload("res://tests/ui/test_event_feedback.gd")
const ForgeTests = preload("res://tests/ui/test_forge_ui.gd")

## Real RoomView + main scene, input, event clock and audio mixer. --muted silences the
## music and cues. --captures=<directory> writes rendered checkpoints.
var muted := false
var double_speed := false
var peaks := {}
var music_peak := 0.0
var id_offset := 0


func _play() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--muted":
			muted = true
		if arg == "--double-speed":
			double_speed = true
	if "--window-fit" in OS.get_cmdline_user_args():
		await _window_fit()
		return
	if "--feedback" in OS.get_cmdline_user_args() or "--forge" in OS.get_cmdline_user_args():
		var forge := "--forge" in OS.get_cmdline_user_args()
		var suite = ForgeTests.new(_check, main, client) if forge else EventFeedback.new(_check, main, client)
		suite.capture = _snapshot
		await suite.run()
		print("%s: %d checks, %s" % ["Forge" if forge else "Event feedback", checks, "PASS" if failure.is_empty() else failure])
		return
	if "--pve-rewards" in OS.get_cmdline_user_args():
		var rewards := PveRewardTests.new(_check, main, client)
		rewards.capture = _snapshot
		await rewards.run()
		print("PvE rewards: %d checks, %s" % [checks, "PASS" if failure.is_empty() else failure])
		return
	if "--scroll-casts" in OS.get_cmdline_user_args():
		var casts := ScrollCastTests.new(_check, main, client)
		casts.capture = _snapshot
		await casts.run()
		print("Scroll casts: %d checks, %s" % [checks, "PASS" if failure.is_empty() else failure])
		return
	if "--hands" in OS.get_cmdline_user_args():
		var hands := HandUI.new(_check, main, client)
		hands.capture = _snapshot
		await hands.run()
		print("Hand UI: %d checks, %s" % [checks, "PASS" if failure.is_empty() else failure])
		return
	if "--shops" in OS.get_cmdline_user_args():
		var shops := ShopUI.new(_check, main, client)
		shops.capture = _snapshot
		await shops.run()
		print("Shop UI: %d checks, %s" % [checks, "PASS" if failure.is_empty() else failure])
		return
	if "--map-events" in OS.get_cmdline_user_args():
		var events := MapEvents.new(_check, main, client)
		events.capture = _snapshot
		await events.run()
		print("Map events: %d checks, %s" % [checks, "PASS" if failure.is_empty() else failure])
		return
	var giants := "--giant-battles" in OS.get_cmdline_user_args()
	if giants or "--battle-controls" in OS.get_cmdline_user_args():
		var suite: BattleControls = GiantBattles.new(_check, main, client) if giants else BattleControls.new(_check, main, client)
		if suite is GiantBattles:
			suite.double_speed = double_speed
		suite.capture = _snapshot
		await suite.run()
		print("Battle UI %s: %d checks, %s" % ["giants" if giants else "battle", checks, "PASS" if failure.is_empty() else failure])
		return
	if AudioServer.get_bus_index(&"Music") < 0 or AudioServer.get_bus_index(&"SFX") < 0:
		failure = "missing audio buses"
		return
	await _check_lobby_mix()
	if not failure.is_empty():
		return
	process_frame.connect(_measure)
	await _seed_1525()
	if failure.is_empty():
		print("Presentation speed: ", main.playback_speed.text)
		print("Seed 1525: movement 1/2/3, initiative 4:2, HP 8/2/0, block 20/20, reward hidden, inspected, restored and acknowledged; muted=", muted, ", audio peaks by event=", peaks)
		await _local_handoff()
		if failure.is_empty():
			await _tunnel()
	process_frame.disconnect(_measure)


func _measure() -> void:
	var peak := _bus_peak(&"Master" if muted else &"SFX")
	if main.audio.map_music.foothill.playing and main.audio.lobby_music.stream_paused:
		music_peak = maxf(music_peak, _bus_peak(&"Music"))
	var id := int(main.playback.queue.current_event().get("id", id_offset)) - id_offset
	peaks[id] = maxf(peak, peaks.get(id, 0.0))


func _bus_peak(bus: StringName) -> float:
	var index := AudioServer.get_bus_index(bus)
	return db_to_linear(maxf(AudioServer.get_bus_peak_volume_left_db(index, 0), AudioServer.get_bus_peak_volume_right_db(index, 0)))


func _check_lobby_mix() -> void:
	var music := 0.0
	var fire := 0.0
	var end := Time.get_ticks_msec() + 1100
	while Time.get_ticks_msec() < end:
		await process_frame
		music = maxf(music, _bus_peak(&"Music"))
		fire = maxf(fire, _bus_peak(&"SFX"))
	print("大厅音乐峰值 ", music, "，篝火峰值 ", fire)
	if muted:
		_check(maxf(music, fire) < 0.0001, "静音启动时大厅两路都应安静")
	else:
		_check(music > 0.01 and fire > 0.001 and main.audio.map_music.values().all(func(track): return not track.playing), "大厅音乐和篝火同时有声")


func _at(id: int, progress: float) -> bool:
	var deadline := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < deadline and failure.is_empty():
		var event: Dictionary = main.playback.queue.current_event()
		if int(event.get("id", -1)) == id + id_offset and main.playback.queue.progress() >= progress:
			return true
		await process_frame
	if failure.is_empty():
		failure = "missing beat %d at %.2f" % [id, progress]
	return false


func _idle() -> void:
	var deadline := Time.get_ticks_msec() + 7000
	while main.playback.is_playing() and Time.get_ticks_msec() < deadline:
		await process_frame
	if main.playback.is_playing():
		failure = "queue failed to finish"


func _window_fit() -> void:
	if DisplayServer.get_name() == "headless" or root.mode != Window.MODE_WINDOWED:
		failure = "窗口测试需要从桌面窗口模式启动"
		return
	var original := root.size
	for strict in [false, true]:
		main._on_setting_changed("integer_scale", strict)
		for size: Vector2i in [Vector2i(960, 540), Vector2i(800, 500), Vector2i(1024, 768), Vector2i(1280, 720),
				Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1000), Vector2i(1919, 1079),
				Vector2i(1920, 1080), Vector2i(2560, 1348), Vector2i(2560, 1440), Vector2i(2880, 1620),
				Vector2i(3440, 1440), Vector2i(3840, 2080), Vector2i(3840, 2160)]:
			root.size = size
			await Pointer.settle(main)
			_check_display(strict)
			if size == Vector2i(3440, 1440):
				# 输入客户区像素，先点左侧留边，再点缩放后的设置按钮。
				var center: Vector2 = root.get_final_transform() * main.lobby_settings.get_global_rect().get_center()
				_window_click(Vector2(12, center.y))
				_check(not main.settings.visible, "留边不接收按钮点击")
				_window_click(center.round())
				_check(main.settings.visible, "窗口坐标命中设置")
				Pointer.key(root, KEY_ESCAPE)
	root.size = original
	main._on_setting_changed("integer_scale", false)
	await Pointer.settle(main)
	for mode in [Window.MODE_FULLSCREEN, Window.MODE_WINDOWED]:
		for pressed in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_F11
			key.pressed = pressed
			root.push_input(key, true)
		await process_frame
		await process_frame
		_check_display(false)
		if root.mode != mode:
			failure = "F11 切换后窗口模式不匹配"
			return
		if main.settings.switches.fullscreen.button_pressed != (mode == Window.MODE_FULLSCREEN) \
				or client.load_settings().fullscreen != (mode == Window.MODE_FULLSCREEN):
			failure = "F11 没有同步到设置面板和本机偏好"
			return
		print("F11 mode=%d window=%s canvas=%s" % [mode, root.size, root.content_scale_size])
	Pointer.click_button(main.lobby_settings)
	await Pointer.settle(main)
	Pointer.click_button(main.settings.switches.fullscreen)
	await Pointer.settle(main)
	if root.mode != Window.MODE_FULLSCREEN or not client.load_settings().fullscreen:
		failure = "设置开关未进入全屏或保存偏好"
		return
	Pointer.key(root, KEY_F11)
	await Pointer.settle(main)
	if not main.settings.visible or root.mode != Window.MODE_WINDOWED or main.settings.switches.fullscreen.button_pressed:
		failure = "设置界面内按 F11 没有还原窗口"
	Pointer.click_button(main.settings.switches.integer_scale)
	await Pointer.settle(main)
	_check(client.load_settings().integer_scale and main.get_global_rect().encloses(main.settings.frame.get_global_rect()),
		"整倍偏好写入本机，设置页完整显示")
	await _snapshot("integer-scaling")
	Pointer.click_button(main.settings.switches.integer_scale)
	Pointer.click_button(main.settings.done)
	root.size = Vector2i(1280, 540)
	client.start_local_game(52)
	main._skip_playback()
	await Pointer.settle(main)
	var toggle: Button = main.board_controls.view_toggle
	_window_click(root.get_final_transform() * toggle.get_global_rect().get_center())
	_check(main.board_controls.view_tools.visible, "宽屏可打开棋盘视角菜单")
	_window_click(Vector2(8, 220))
	_check(main.board_controls.view_tools.visible, "点左侧留边不收起棋盘视角菜单")
	_window_click(Vector2(1240, 220))
	_check(main.board_controls.view_tools.visible, "点右侧留边不收起棋盘视角菜单")
	_window_click(Vector2(620, 250))
	_check(not main.board_controls.view_tools.visible, "点画面内部空白仍可收起菜单")
	main._on_leave_room()
	root.size = original
	print("Window: %d checks" % checks)


func _check_display(strict: bool) -> void:
	var base := Vector2(960, 540)
	var factor := minf(root.size.x / base.x, root.size.y / base.y)
	if strict and factor >= 1:
		factor = floorf(factor)
	var rect := root.get_final_transform() * Rect2(Vector2.ZERO, base)
	var delta := (rect.size - base * factor).abs()
	var gap := (Vector2(root.size) - rect.end - rect.position).abs()
	_check(main.size == base and root.content_scale_size == Vector2i(base) and delta.x <= 1 and delta.y <= 1
		and gap.x <= 1.01 and gap.y <= 1.01, "缩放或居中错误 %s %s %s" % [root.size, strict, rect])


func _window_click(point: Vector2) -> void:
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = down
		root.push_input(event, false)


## 用真实时间对照音乐游标，往返切速后保持本次回放原有的倍率。
func _check_music_speed(music: AudioStreamPlayer) -> void:
	var track := music.get_stream_playback()
	for fast: bool in [not double_speed, double_speed]:
		var before := music.get_playback_position()
		var start := Time.get_ticks_usec()
		Pointer.click_button(main.playback_speed)
		Pointer.hover_at(root, Vector2(4, 4))
		await create_timer(0.75, true, false, true).timeout
		var elapsed := (Time.get_ticks_usec() - start) / 1000000.0
		var advanced := music.get_playback_position() - before
		print("演出 %s，实际 %.3f 秒，音乐前进 %.3f 秒" % [main.playback_speed.text, elapsed, advanced])
		# 混音按缓冲区更新，允许读数相差几个音频块。
		if main.playback_speed.button_pressed != fast or music.get_stream_playback() != track \
				or music.pitch_scale != 1.0 or AudioServer.playback_speed_scale != 1.0 or absf(advanced - elapsed) > 0.2:
			failure = "切换演出倍速时音乐应按原速连续播放"
			return


func _seed_1525() -> void:
	client.local_seed_source = func() -> int: return 1525
	if not await _update(Pointer.click_button.bind(main.lobby_panel.local_button), "awaitingRoll"):
		return
	if client.status != "local" or client._socket != null or client.room.seat != "player2":
		failure = "local lobby button did not start the native two-seat game"
		return
	id_offset = int(client.room.state.lastEvents.front().id) - 1
	peaks.clear()
	if double_speed:
		Pointer.click_button(main.playback_speed)
		Pointer.hover_at(root, Vector2(4, 4))
		if not client.load_fast_playback():
			failure = "map control did not save 2×"
			return
	await _idle()
	if not muted and (not main.audio.lobby_music.stream_paused or not main.audio.campfire.stream_paused):
		failure = "大厅音乐或篝火仍在棋盘播放"
		return
	var foothill: AudioStreamPlayer = main.audio.map_music.foothill
	if not muted and (music_peak < 0.01 or foothill.pitch_scale != 1.0):
		failure = "no audible foothill music at normal pitch"
		return
	if not muted:
		await _check_map_playlist(foothill, "山脚")
		if not failure.is_empty():
			return
	var map_track = foothill.get_stream_playback() if not muted else null
	var panel = main.battle_panel
	var board = main.board
	if not await _update(Pointer.click_button.bind(main.router.movement_die), "battle"):
		return
	if not await _at(3, 0.55):
		return
	if (main.overlay_host.visible or not board.travel.dice.is_visible_in_tree() or board.travel.dice.get_child(0)._face != 2
			or board.travel.lines.visible or board.summary.visible or main.router.info.visible or board._positions.player2 != 1
			or not main.board_controls.region_title.is_visible_in_tree() or not main.roster.players_list.is_visible_in_tree()
			or not main.roster.hand_list.is_visible_in_tree() or not board._tile_buttons[0].is_visible_in_tree()):
		failure = "movement roll must keep the starting pawn and surrounding HUD visible with only dice in the center"
		return
	if not await _at(4, 0.43):
		return
	if board._positions.player2 != 2 or not board.travel.route.text.contains("3 岩坡兽影"):
		failure = "missing intermediate tile or destination"
		return
	await _snapshot("01-walk")
	if not await _at(4, 0.8):
		return
	if board._positions.player2 != 3 or not board.travel.title.text.contains("战斗格") or panel.visible:
		failure = "missing landing before battle"
		return
	if main.audio.battle_music.playing:
		failure = "落格时不应抢先播放战斗音乐"
		return
	await _snapshot("02-land")
	if not await _at(6, 0.40):
		return
	var music: AudioStreamPlayer = main.audio.battle_music
	var battle_track := music.get_stream_playback() if not muted else null
	if (muted and music.playing) or (not muted and battle_track == null):
		failure = "战斗开场的音乐开关异常"
		return
	if (not panel.opening.is_visible_in_tree() or panel.opening.name_a.text != "苍潮旅者" or panel.opening.name_b.text != "史莱姆"
			or panel.has_node("Stage/Round") or panel.side_a.attack_ring_visible or panel.side_b.attack_ring_visible or main.overlay_host.has_node("DebugSeat")):
		failure = "the opening must show both names without the seat, round or initiative"
		return
	if not captures.is_empty():
		await _capture_battle_sizes("opening")
	if not await _at(7, 0.55):
		return
	if main.playback_speed.button_pressed != double_speed or not main.playback_speed.is_visible_in_tree():
		failure = "speed did not carry over from the map to initiative"
		return
	if not panel.visible or panel.side_a.roll.text != "先攻骰" or panel.side_a.total.text != "4" or panel.side_b.total.text != "2" or panel.initiative.text != "苍潮旅者先攻":
		failure = "initiative not readable"
		return
	if panel.opening.visible or not panel.side_a.attack_ring_visible or panel.side_b.attack_ring_visible:
		failure = "initiative should replace the opening and mark only its winner"
		return
	await _snapshot("03-initiative")
	if not captures.is_empty():
		await _capture_battle_sizes("initiative")
	for round_index in 3:
		await _idle()
		if not muted and not foothill.stream_paused:
			failure = "map music did not pause for the battle"
			return
		if not muted and (music.get_stream_playback() != battle_track or music.stream_paused \
				or music.pitch_scale != 1.0 or _bus_peak(&"Music") < 0.001):
			failure = "战斗曲应在选牌和换回合时按原速持续播放"
			return
		if panel.log_text.text.get_slice("\n", 0) != "第 %d 轮" % (round_index + 1) or panel.initiative.visible or panel.opening.visible:
			failure = "wrong battle round or persistent intro"
			return
		if round_index == 0 and not captures.is_empty():
			await _capture_battle_sizes("choice")
		if round_index == 2:
			Pointer.click_button(panel.log_button)
			if not panel.log_text.is_visible_in_tree() or panel.log_preview.visible or not panel.log_text.text.contains("先攻 4 : 2"):
				failure = "full journal should retain the initiative result"
				return
			if not captures.is_empty():
				await _capture_battle_sizes("journal")
			Pointer.click_button(panel.log_button)
		var phase := "pveReward" if round_index == 2 else "battle"
		if not await _update(Pointer.click_button.bind(panel.confirm), phase):
			return
		var hit := 11 + round_index * 4
		if not await _at(hit - 1, 0.45):
			return
		var exchanges := ["11 » 5", "5 « 4", "10 » 6"]
		if panel.duel.text != exchanges[round_index] or not panel.duel.is_visible_in_tree():
			failure = "missing revealed attack and defense in round %d" % round_index
			return
		if panel.opening.visible or panel.initiative.visible or not panel.side_b.inspect_button.tooltip_text.contains("史莱姆"):
			failure = "duel must retain the opponent's name on the portrait"
			return
		var target = panel.side_a if round_index == 1 else panel.side_b
		var attack = panel.side_b if round_index == 1 else panel.side_a
		if not attack.attack_ring_visible or target.attack_ring_visible:
			failure = "attacker ring disagrees with the revealed duel in round %d" % (round_index + 1)
			return
		if round_index == 0 and not captures.is_empty():
			await _capture_battle_sizes("duel")
		await _snapshot("duel-%d" % (round_index + 1))
		if not await _at(hit, 0.22):
			return
		var totals := [11, 4, 10]
		var guards := [5, 5, 6]
		var changes := ["−6", "格挡", "−4"]
		var hp := ["2 / 8", "20 / 20", "0 / 8"]
		var verdicts := ["命中", "防御成功", "击倒"]
		if attack.roll.text != "攻击骰 D6" or target.roll.text != "防御骰 D6" or attack.total.text != str(totals[round_index]) or target.total.text != str(guards[round_index]):
			failure = "round %d should show the roll roles and totals in the arena" % round_index
			return
		# 只核对本轮，不能用第一轮相同的防御结果替代第三轮。
		var attacks := ["攻击总值 11 = 攻击 5 + 骰点总值 6 · D6（6）", "攻击总值 4 = 攻击 1 + 骰点总值 3 · D6（3）",
			"攻击总值 10 = 攻击 5 + 骰点总值 5 · D6（5）"]
		var guards_log := ["防御总值 5 = 防御 0 + 骰点总值 5 · D6（5）", "防御总值 5 = 防御 2 + 骰点总值 3 · D6（3）",
			"防御总值 6 = 防御 0 + 骰点总值 6 · D6（6）"]
		var damage_lines := ["攻击总值 11 − 防御总值 5 = 6 · 生命 8 → 2", "攻击总值 4 对 防御总值 5 · 伤害 0 · 生命 20 → 20",
			"攻击总值 10 − 防御总值 6 = 4 · 造成 4 点伤害 · 生命 2 → 0"]
		var log_lines: PackedStringArray = panel.log_text.text.split("\n")
		if log_lines.size() < 4 or not log_lines[1].ends_with(damage_lines[round_index]) \
				or not log_lines[2].ends_with(guards_log[round_index]) or not log_lines[3].ends_with(attacks[round_index]) \
				or panel.log_preview.text != log_lines[1]:
			failure = "round %d missing roll or damage calculation in the journal" % round_index
			return
		if panel.duel.text != verdicts[round_index] or target.change.text != changes[round_index] or not target.health.text.contains(hp[round_index]) or main.outcome_overlay.visible:
			failure = "round %d early reward or wrong damage/health" % round_index
			return
		if round_index == 2 and (target.actual_loss.text != "实扣 2" or not target.actual_loss.is_visible_in_tree()):
			failure = "overkill did not distinguish attack damage from HP lost"
			return
		if (target.portrait.position.x == 0) != (round_index == 1):
			failure = "target recoil does not match the blow"
			return
		await _snapshot("0%d-hit" % (4 + round_index))
	if not await _at(20, 0.45):
		return
	if panel.duel.text != "战斗胜利" or main.outcome_overlay.visible:
		failure = "victory did not precede reward"
		return
	await _idle()
	var reward = main.outcome_overlay
	if not muted and not music.stream_paused:
		failure = "领奖时战斗曲未淡出"
		return
	if not muted and (foothill.stream_paused or foothill.get_stream_playback() != map_track):
		failure = "map music did not resume after battle"
		return
	if main.playback_speed.button_pressed != double_speed or not main.playback_speed.is_visible_in_tree():
		failure = "speed did not carry over to the pending reward"
		return
	if not _check_seed_1525_loot("首战"):
		return
	await _snapshot("07-reward")
	if not await _inspect_pending_reward():
		return
	var winner_id: String = client.room.state.phase.notice.playerId
	var winner: Dictionary = client.room.state.players[winner_id]
	var gold_before := int(winner.gold)
	var scrolls_before: Array = winner.scrolls.duplicate(true)
	var view: PveRewardTests.View = reward.victory
	Pointer.click_button(view.scroll)
	await Pointer.settle(main)
	Pointer.click_button(view.cards.get_child(1))
	if not await _update(Pointer.click_button.bind(view.confirm), "pveReward"):
		return
	await Pointer.settle(main)
	if not view.overview.visible or client.room.state.phase.notice.selectedScroll != "catGrace":
		failure = "选定猫之轻灵后未回到总览"
		return
	if not await _update(Pointer.click_button.bind(view.confirm), "turnComplete"):
		return
	await _idle()
	winner = client.room.state.players[winner_id]
	if int(winner.gold) != gold_before or winner.scrolls.slice(0,-1) != scrolls_before or winner.scrolls.back().kind != "catGrace":
		failure = "继续后只应增加选择的卷轴，金币不能重复发放"
		return
	if main.overlay_host.visible or main.router.restore.is_visible_in_tree() or main.router.end_turn.disabled:
		failure = "acknowledgement did not restore board input"
		return
	if muted:
		for peak: float in peaks.values():
			if peak > 0.0001:
				failure = "muted output produced audio"
	else:
		for id: int in [3, 7, 9, 10, 11, 13, 14, 15, 17, 18, 19, 20]:
			if float(peaks.get(id, 0)) < 0.01:
				failure = "no mixed audio during event %d" % id
				return


func _capture_battle_sizes(beat: String) -> void:
	var battle = main.battle_panel
	main.set_process(false)
	var original_size := root.size
	var original_mode := root.content_scale_mode
	root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = canvas
		await process_frame
		await process_frame
		if Vector2i(main.battle_panel.size) != canvas:
			failure = "battle panel did not fill %s" % canvas
			break
		var controls: Array[Control] = []
		for control: Control in [battle.log_button, main.game_menu, main.playback_speed,
				battle.side_a.inspect_button, battle.side_b.inspect_button, battle.side_a.bar, battle.side_b.bar,
				battle.get_node("%Cards"), battle.confirm, battle.get_node("%Journal"), battle.log_preview,
				battle.opening.name_a, battle.opening.versus, battle.opening.name_b, battle.initiative, battle.duel]:
			if not control.is_visible_in_tree():
				continue
			if not battle.get_global_rect().encloses(control.get_global_rect()):
				failure = "%s %s outside battle canvas %s" % [control.name, control.get_global_rect(), canvas]
				break
			controls.append(control)
		for centered: Control in [battle.duel, battle.initiative]:
			if centered.visible and absf(centered.get_global_rect().get_center().x - canvas.x * 0.5) > 1:
				failure = "%s not centered at %s" % [centered.name, canvas]
				break
		for i in controls.size():
			for j in range(i + 1, controls.size()):
				if controls[i].get_global_rect().intersects(controls[j].get_global_rect()):
					failure = "%s %s %s intersects %s %s at %s" % [beat, controls[i].name, controls[i].get_global_rect(), controls[j].name, controls[j].get_global_rect(), canvas]
		await _snapshot("%s-%dx%d" % [beat, canvas.x, canvas.y])
	root.size = original_size
	root.content_scale_mode = original_mode
	await process_frame
	await process_frame
	main.set_process(true)


func _check_seed_1525_loot(step: String) -> bool:
	var view: PveRewardTests.View = main.outcome_overlay.victory
	if not main.outcome_overlay.visible or not view.overview.is_visible_in_tree() \
			or view.coins.caption.text != "+25 金币" or view.gear.caption.text != "粘液服":
		failure = step + "奖励总览应展示粘液服和 25 金币"
		return false
	const EXPECTED := ["caltrop", "catGrace", "octahedralDieSeal"]
	var options: Array = client.room.state.phase.notice.scrollOptions
	var cards := view.cards.get_children().map(func(card): return card.kind)
	if options != EXPECTED or cards != EXPECTED:
		failure = "%s候选卷轴顺序不符，期望 %s，通知 %s，卡片 %s" % [step, EXPECTED, options, cards]
		return false
	return true


func _inspect_pending_reward() -> bool:
	var pending: Dictionary = client.room.state.phase.duplicate(true)
	var seat: String = client.room.seat
	var reward = main.outcome_overlay
	if not reward.minimize.is_visible_in_tree():
		failure = "victory reward cannot be temporarily hidden"
		return false
	Pointer.click_button(reward.minimize)
	await process_frame
	if client.room.state.phase != pending or main.overlay_host.visible or not main.board.is_visible_in_tree():
		failure = "hiding the reward did not expose the map with the same pending decision"
		return false
	if not main.router.restore.is_visible_in_tree() or main.router.restore.text != "查看战斗奖励":
		failure = "map has no way back to the pending reward"
		return false
	await _snapshot("07a-reward-hidden-map")
	Pointer.click_button(main.roster._cards[seat])
	await process_frame
	var inspect_ui = main.inspect_overlay
	if main.roster.info_card.visible or client.room.state.phase != pending \
			or not inspect_ui.is_visible_in_tree() or inspect_ui.title.text != client.room.state.players[seat].name:
		failure = "winner's player card did not open their resources during the pending reward"
		return false
	var cards: Array = inspect_ui.inventory.scroll_buttons.values()
	if not inspect_ui.restore.is_visible_in_tree() or inspect_ui.restore.text != "返回战斗奖励" or cards.size() != 5 or not cards.back().is_visible_in_tree():
		failure = "选择前行囊应只有原来的五张手牌，且可以返回战斗奖励"
		return false
	Pointer.click_button(cards.back())
	await process_frame
	if inspect_ui.get_node("%DetailTitle").text != cards.back().card_name or not inspect_ui.use_card.disabled or inspect_ui.portrait.texture.get_size() != Vector2(80, 80):
		failure = "reward inspection did not present the native traveler and the selected battle scroll"
		return false
	await _snapshot("07b-reward-inventory")
	Pointer.click_button(inspect_ui.restore)
	await process_frame
	if client.room.state.phase != pending or inspect_ui.visible or not reward.is_visible_in_tree() or main.battle_panel.visible or not main.board.is_visible_in_tree():
		failure = "returning from resources did not reopen the same pending reward"
		return false
	if not _check_seed_1525_loot("恢复后"):
		return false
	if not reward.victory.scroll.is_visible_in_tree() or reward.victory.scroll.disabled or not reward.victory.confirm.disabled:
		failure = "恢复奖励后必须先选择或跳过才能继续"
		return false
	return true


func _local_handoff() -> void:
	if not await _update(Pointer.click_button.bind(main.router.end_turn), "awaitingRoll"):
		return
	await _idle()
	var state: Dictionary = client.room.state
	if (client.room.seat != "player1" or state.turn != 2 or main.game_room_code.visible
			or not main.roster._cards.player1.hp_bar.large or main.router.guidance.text.contains("首战")
			or not main.roster.journal.texts().front().begins_with("第 2 回合 · ")):
		failure = "local handoff did not switch the visible seat"
		return
	if not main.router.movement_die.is_visible_in_tree() or main.router.movement_die.disabled:
		failure = "next seat did not regain the movement control"
		return
	if main.playback_speed.button_pressed != double_speed or client.load_fast_playback() != double_speed:
		failure = "local handoff forgot playback speed"
		return
	if state.players.player2.scrolls.size() != 6 or not state.players.player2.scrolls.all(
			func(card: Dictionary): return card.has("kind")) or state.players.player2.scrolls.back().kind != "catGrace":
		failure = "public reward missing after handing the window to seat one"
		return
	await _snapshot("08-handoff")
	Pointer.click_button(main.game_menu)
	await process_frame
	await process_frame
	Pointer.click_button(main.local_menu.leave)
	if not main.lobby_panel.visible or main.playback_speed.visible or not client.room.is_empty() or client.status != "idle":
		failure = "local leave did not restore the lobby"
		return
	if not await _update(Pointer.click_button.bind(main.lobby_panel.local_button), "awaitingRoll"):
		return
	if client.room.state.nextEventId != 3 or client.room.state.players.player2.scrolls.size() != 5:
		failure = "new local session retained events or cards"
		return
	if main.playback_speed.button_pressed != double_speed:
		failure = "new local session forgot playback speed"
		return
	print("Local desktop PASS: turn 2, seat one, reward visible; left and reopened a fresh game")
	await _check_mountainside_music()
	if failure.is_empty():
		await _check_summit_music()


## 同屏两席分处山脚和山腰。即使轮到山脚旅者，换手时也要连续播放领先者的曲子。
func _check_mountainside_music() -> void:
	main._skip_playback()
	var state := client._local_host._game._state
	state.lastEvents = []
	state.players.player1.position = state.map.regions[1].entryIndex
	state.phase = {"kind":"turnComplete"}
	client._publish_local_room()
	await create_timer(0.6).timeout
	var trail: AudioStreamPlayer = main.audio.map_music.foothill
	var mist: AudioStreamPlayer = main.audio.map_music.mountainside
	if client.room.seat != "player2" or main.board.music_region(true) != "mountainside":
		failure = "本机双人应按领先旅者的阶段选曲"
		return
	if muted:
		_check(not mist.playing and _bus_peak(&"Master") < 0.0001, "静音设置在山腰仍生效")
		return
	if not trail.stream_paused or not mist.playing or mist.stream_paused or _bus_peak(&"Music") < 0.001:
		failure = "同屏进入山腰后未正确切换音乐"
		return
	# 测试曲目交界时 seek 会重建播放实例，先完成跳转再记录换手前的实例。
	await _check_map_playlist(mist, "山腰")
	var first := mist.get_stream_playback()
	if not await _update(client.dispatch.bind({"type":"endTurn"}), "awaitingRoll"):
		return
	await create_timer(0.75).timeout
	_check(client.room.seat == "player1" and trail.stream_paused and not mist.stream_paused
		and mist.get_stream_playback() == first, "换到领先者时不重播山腰曲")
	state = client._local_host._game._state
	state.phase = {"kind":"turnComplete"}
	state.lastEvents = []
	client._publish_local_room()
	if not await _update(client.dispatch.bind({"type":"endTurn"}), "awaitingRoll"):
		return
	await create_timer(0.75).timeout
	_check(client.room.seat == "player2" and trail.stream_paused and not mist.stream_paused
		and mist.get_stream_playback() == first, "换回山脚旅者后仍然连续播放山腰曲")


## 靠近两个曲尾开始实机播放，验证 A 接 B 和 B 回 A。
func _check_summit_music() -> void:
	var state := client._local_host._game._state
	state.lastEvents = []
	state.players.player1.position = state.map.regions[2].entryIndex
	client._publish_local_room()
	await create_timer(0.65).timeout
	var peak: AudioStreamPlayer = main.audio.map_music.summit
	if muted:
		_check(not peak.playing and _bus_peak(&"Master") < 0.0001, "静音设置在峰顶仍生效")
		return
	if not peak.playing or not main.audio.map_music.mountainside.stream_paused:
		failure = "本机双人领先者到达峰顶后应切换到峰顶列表"
		return
	_check(peak.get_playback_position() < 2.0, "首次到达峰顶从 A 开始")
	await _check_map_playlist(peak, "峰顶")


func _check_map_playlist(music: AudioStreamPlayer, region: String) -> void:
	var playlist := music.stream as AudioStreamPlaylist
	if playlist == null or playlist.stream_count != 2:
		failure = region + "缺少双曲播放列表"
		return
	var boundary := playlist.get_list_stream(0).get_length()
	# 跳转后部分引擎版本从零开始计播放时间。另用同一列表从头混音，核验两个实际分界。
	var playback := playlist.instantiate_playback()
	playback.start()
	for end in [boundary, playlist.get_length()]:
		var frames := roundi((end + 0.5) * AudioServer.get_mix_rate())
		if end != boundary: frames -= roundi((boundary + 0.5) * AudioServer.get_mix_rate())
		while frames > 0:
			var block := mini(frames, 1024)
			if playback.mix_audio(1.0, block).size() != block:
				failure = region + "播放列表提前结束"
				playback.stop()
				return
			frames -= block
		if end == boundary:
			_check(playback.get_playback_position() > boundary and playback.get_loop_count() == 0, region + " A 接 B")
		else:
			_check(playback.get_loop_count() == 1 and playback.get_playback_position() < 2.0, region + " B 接 A")
	playback.stop()
	music.seek(boundary - 0.45)
	await create_timer(0.95).timeout
	_check(music.playing and music.get_stream_playback().get_loop_count() == 0 and _bus_peak(&"Music") > 0.001, region + " A 播完后接 B")
	await _check_music_speed(music)
	music.seek(playlist.get_length() - 0.45)
	await create_timer(0.95).timeout
	_check(music.playing and music.get_stream_playback().get_loop_count() == 1 and music.get_playback_position() < 2.0 and _bus_peak(&"Music") > 0.001, region + " B 播完后回到 A")


func _tunnel() -> void:
	if not await _update(client.dispatch.bind({"type": "restart", "seed": 175}), "awaitingRoll"):
		return
	id_offset = int(client.room.state.lastEvents.front().id) - 1
	await _idle()
	if not await _update(Pointer.click_button.bind(main.router.movement_die), "turnComplete"):
		return
	var board = main.board
	if not await _at(4, 0.8):
		return
	if board._positions.player2 != 6 or not board.travel.title.text.contains("地道"):
		failure = "tunnel entrance not shown"
		return
	if not await _at(6, 0.16):
		return
	if board._positions.player2 != 6 or not board.travel.title.text.contains("穿越地道") \
			or not board.trail.trace.is_empty() or board.trail.marker != board._points[6]:
		failure = "tunnel must pulse at its entrance without drawing a walking path"
		return
	await _snapshot("08-tunnel")
	if not await _at(6, 0.8):
		return
	if board._positions.player2 != 3 or not board.travel.route.text.contains("3 神秘隧道") \
			or not board.trail.trace.is_empty() or board.trail.marker != board._points[3]:
		failure = "wrong tunnel exit"
		return
	await _idle()
	if main.router.end_turn.disabled:
		failure = "board input remained locked after leaving tunnel"
		return
	_check(client.room.state.players.player2.position == 3 and main.playback_speed.button_pressed == double_speed,
		"本机穿越地道后的位置和倍速")
	print("Seed 175: walk 1 to 6, tunnel 6 to 3, controls restored")
