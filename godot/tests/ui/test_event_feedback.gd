extends "res://tests/support/client_scene_case.gd"

## 使用测试房主产生公开快照。主场景照常走队列，只手动推进到指定的逻辑帧。
const State = preload("res://scripts/shared/rules/state.gd")
const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const A := "player1"
const B := "player2"


func run() -> void:
	var old_size := window.size
	var mode := window.content_scale_mode
	var processing := main.is_processing()
	var fast: bool = main.playback_speed.button_pressed
	main.set_process(false)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	label_size = true
	for canvas: Vector2i in [Vector2i(960,540), Vector2i(1280,720), Vector2i(1920,1080)]:
		window.size = canvas
		await _settle()
		client.start_local_game(108)
		main._skip_playback()
		if "--double-speed" in OS.get_cmdline_user_args():
			main.playback_speed.set_pressed_no_signal(true)
			main._set_playback_speed(true)
			check.call(main._presentation_rate == 2.0, "反馈专项按双倍速采样")
		await _settle()
		var game := client._local_host._game
		await _map_receipts(game._state)
		await _rewards(game._state, game._data)
		await _combat(game._state, game._data)
		main._on_leave_room()
		await _settle()
	window.size = old_size
	window.content_scale_mode = mode
	main.playback_speed.set_pressed_no_signal(fast)
	main._set_playback_speed(fast)
	main.set_process(processing)
	await _settle()


func _beat(fraction: float) -> void:
	var remaining = main.playback.queue.remaining_ms()
	check.call(remaining != null, "有可采样的演出事件")
	if remaining != null:
		main._process(remaining * fraction / 1000.0 / main._presentation_rate)


func _map_receipts(state: Dictionary) -> void:
	var roster = main.roster
	for kind in ["scrollConsumed", "scrollTargeted"]:
		state.lastEvents = []
		State.emit(state, {"type":kind, "playerId":state.activePlayerId, "targetId":A, "kind":"caltrop", "hidden":true})
		client._publish_local_room()
		_beat(0.45)
		check.call(not roster.target_cast.visible and not roster.cast.visible and roster.cast._ornaments.is_empty(),
			"带有牌名的隐藏事件也不显示目标或纹章 " + kind)
		main._skip_playback()
	for kind in ["scrollTransferred", "equipmentTransferred", "goldChanged"]:
		state.lastEvents = []
		if kind == "goldChanged":
			State.emit(state, {"type":kind, "reason":"trade", "playerId":A, "from":state.players[A].gold + 1, "to":state.players[A].gold})
			State.emit(state, {"type":kind, "reason":"trade", "playerId":B, "from":state.players[B].gold - 1, "to":state.players[B].gold})
		else:
			State.emit(state, {"type":kind, "reason":"trade", "fromId":A, "toId":B,
				"kind":"might" if kind == "scrollTransferred" else "sword", "instanceId":"receipt-test"})
		State.emit(state, {"type":"narration", "text":"双方已确认交易。"})
		client._publish_local_room()
		for i in 3:
			if main.playback.queue.current_event().get("type") == "narration":
				break
			_beat(1.0001)
		_beat(0.5)
		check.call(_cue_matches(state.lastEvents[0].id, &"trade", main.audio.event_audio.TRADE_DONE),
			"首次转移时播放成交声，包含零时长的物品交接 " + kind)
		check.call(roster._traders.has(A) and roster._traders.has(B)
			and roster._cards[A].hp_bar._receipt == &"trade" and roster._cards[B].hp_bar._receipt == &"trade",
			"成交只标记双方头像 " + kind)
		if kind == "scrollTransferred":
			await _settle()
			await _shot("trade")
		main._skip_playback()
		check.call(roster._traders.is_empty() and roster._cards[A].hp_bar._receipt == &"", "跳过成交清空头像光效")
	state.lastEvents = []
	State.emit(state, {"type":"narration", "text":"回到山路。"})
	State.emit(state, {"type":"playerHpChanged", "playerId":B, "from":14, "to":20})
	client._publish_local_room()
	check.call(roster._traders.is_empty(), "之后的旁白不再播放成交")
	_beat(1.0001)
	_beat(0.4)
	check.call(roster._cards[B].hp_bar._receipt == &"heal" and roster._cards[B].hp_bar.healing > 0.8,
		"治疗十字与生命环同拍")
	await _settle()
	await _shot("healing")
	main._skip_playback()


func _rewards(state: Dictionary, rules: Dictionary) -> void:
	var panel = main.outcome_overlay
	state.lastEvents = []
	state.phase = {"kind":"treasureReward", "notice":{"playerId":B, "tileLabel":"旧木宝箱", "empty":false,
		"revealAfterEventId":state.nextEventId - 1, "rewards":[{"resourceType":"gold", "source":"treasure", "name":"25 金币"}]}}
	State.emit(state, {"type":"goldChanged", "reason":"treasure", "playerId":B, "from":state.players[B].gold - 25, "to":state.players[B].gold})
	State.emit(state, {"type":"narration", "text":"宝箱已开启。"})
	client._publish_local_room()
	_beat(0.46)
	panel.loot.finish_reveal()
	var at: float = panel._reveal
	check.call(panel.is_visible_in_tree() and panel._receipt == &"chest" and is_equal_approx(at, 0.46), "开箱按首份公开奖励揭晓")
	check.call(_cue_matches(main.playback.queue.current_event().id, &"chest", main.audio.event_audio.CHEST),
		"金币宝箱揭晓时使用开箱声")
	await _settle()
	await _shot("chest")
	main._set_local_menu(true)
	main._process(1.0)
	main._set_local_menu(false)
	client._publish_local_room()
	check.call(is_equal_approx(panel._reveal, at), "暂停和重复广播不重置开箱")
	_beat(1.0001)
	check.call(panel._receipt == &"" and panel._reveal == 1, "开箱后的旁白不补播")
	main._skip_playback()
	state.lastEvents = []
	Tiles._resolve_blessing(state, state.players[B], {"label":"山巅祭坛"}, rules)
	client._publish_local_room()
	_beat(0.5)
	panel.loot.finish_reveal()
	check.call(panel.visible and panel._receipt == &"blessing" and is_equal_approx(panel._reveal, 0.5), "赐福与公开回执同步")
	check.call(_cue_matches(main.playback.queue.current_event().id, &"blessing", main.audio.event_audio.BLESSING),
		"赐福揭晓时响起风铃")
	await _settle()
	await _shot("blessing")
	main._skip_playback()
	check.call(panel._receipt == &"" and panel._reveal == 1.0, "跳过不重播赐福")


func _combat(state: Dictionary, rules: Dictionary) -> void:
	state.lastEvents = []
	Pve.start_battle(state, state.players[B], "boss", "banditChief", rules, {"stageId":"foothill"})
	var battle: Dictionary = state.phase.battle
	battle.attacker = "a"
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	var panel = main.battle_panel
	state.lastEvents = []
	State.emit(state, {"type":"scrollConsumed", "kind":"might", "playerId":B, "hidden":true})
	State.emit(state, {"type":"attackRolled", "side":"a", "sides":24, "dice":[10,18,23], "die":51, "total":51})
	State.emit(state, {"type":"defenseRolled", "side":"b", "sides":4, "dice":[1,2,4], "die":7, "total":7})
	client._publish_local_room()
	check.call(not panel.side_a.cast.visible and not panel.cast.visible, "战斗暗牌不会显示侧栏牌名")
	_beat(1.0001)
	check.call(panel.cast.badges.is_empty() and not panel.cast.visible, "历史缩略图不残留隐藏牌")
	_beat(1.0001)
	_beat(0.62)
	await _settle()
	var high: Array = panel.side_a.dice_grid.get_children()
	var low: Array = panel.side_b.dice_grid.get_children()
	check.call(high.size() == 3 and high.all(func(die): return die.uses_d20)
		and low.size() == 3 and low.all(func(die): return not die.uses_d20), "两种造型同时保留高低面数")
	check.call(not panel.side_a.dice_grid.get_global_rect().intersects(panel.side_b.dice_grid.get_global_rect()),
		"两组三骰的数值区不重叠")
	await _shot("dice")
	main._skip_playback()
	state.lastEvents = []
	battle.hpA = 17
	state.players[B].hp = battle.hpA
	State.emit(state, {"type":"battleHealed", "targetSide":"a", "hpBefore":14, "hpAfter":17, "amount":3})
	client._publish_local_room()
	_beat(0.45)
	await _settle()
	check.call(panel.side_a.impact.kind == &"heal" and panel.side_a.impact.visible and not panel.side_b.impact.visible,
		"战场治疗只在目标侧上浮")
	check.call(panel.side_a.health.text.begins_with("17 /") and panel.side_a.change.text == "+3", "恢复量与生命结果一致")
	check.call(_cue_matches(main.playback.queue.current_event().id, &"heal", main.audio.event_audio.HEAL),
		"战斗治疗声与实际回血同步")
	await _shot("battle-heal")
	main._skip_playback()
	check.call(not panel.side_a.impact.visible and not panel.side_b.impact.visible, "跳过后双侧无旧效果")
