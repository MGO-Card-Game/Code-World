extends "res://tests/support/client_scene_case.gd"

## 走主场景、客户端和本机房主。只在准备终局、相遇和起始手牌时直接设置局面。
const Encounters = preload("res://scripts/shared/rules/encounters.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const State = preload("res://scripts/shared/rules/state.gd")
const A := "player1"
const B := "player2"


func run() -> void:
	check.call(main.router.dispatch_callable == client.dispatch, "本机回归使用真实 GameClient 派发")
	check.call(main.roster.dispatch_callable == client.dispatch, "手牌和弹层由主场景注入同一个动作派发入口")
	await _test_opening_deal()
	await _test_turn_draw()
	await _test_traveler_stats()
	await _test_spring()
	var original := client.local_seed_source
	var seeds := [108, 1, 1, 108]
	client.local_seed_source = func() -> int: return seeds.pop_front()
	for winner: String in [A, B]:
		await _test_victory(winner)
	check.call(seeds.is_empty(), "每次进大厅开局和终局重开各消费一个种子")
	await _test_restart_from_preview()
	_test_restart_as_second_seat()
	await _test_menu()
	await _test_greetings()
	await _test_moonwalk()
	await _test_trade()
	await _test_pvp()
	await _test_discard()
	main._on_leave_room()
	client.local_seed_source = original
	await _settle()


func _check_presentation_rate(expected: float) -> void:
	for view in [main.roster, main.battle_panel, main.outcome_overlay.loot, main.outcome_overlay.victory,
			main.map_event_overlay.loot, main.shop_casino_overlay.loot, main.shop_casino_overlay.counter]:
		check.call(view.presentation_rate == expected, "%s 同步演出倍率 %s" % [view.name, expected])


func _test_opening_deal() -> void:
	var running := main.is_processing()
	var fast: bool = main.playback_speed.button_pressed
	main.set_process(false)
	main.playback_speed.set_pressed_no_signal(false)
	main._set_playback_speed(false)
	client.start_local_game(108)
	await _settle()
	var rates: Array[float] = []
	var record := func(rate: float) -> void: rates.append(rate)
	main.presentation_rate_changed.connect(record)
	_check_presentation_rate(1.0)
	var deal = main.roster.deal
	var sounds = main.audio.event_audio
	var played := []
	var observe := func(id: int, key: StringName, index: int, voice: AudioStreamPlayer) -> void:
		if key in [&"slide", &"chime"]:
			played.append([id, key, index, voice.pitch_scale, voice.volume_db])
	sounds.started.connect(observe)
	var cards: Array = main.roster.hand_list.get_children()
	var original := client._local_host._game.snapshot()
	check.call(deal.visible and cards.size() == 5 and main.router.info.visible
		and cards.all(func(card): return card.disabled and not card.face.visible), "先攻期间保留五张牌的落点，牌面不可见且不能操作")
	check.call(played.is_empty(), "先攻和牌背准备阶段不能提前提示稀有度")
	main._process(1.7)
	var deal_id := int(main.playback.queue.current_event().id)
	var revealed: bool = cards[0].rarity in ["R", "SR", "PR"]
	check.call(played.size() == (2 if revealed else 1) and played[0].slice(0, 3) == [deal_id, &"slide", 3]
		and is_equal_approx(played[0][3], 1.045) and is_equal_approx(played[0][4], -12.0)
		and (not revealed or played[1].slice(0, 3) == [deal_id, &"chime", 0]),
		"长帧只发第四张滑牌，首张若为稀有牌只在正面揭晓时提示")
	var count := played.size()
	check.call(main.playback.queue.is_dealing() and is_equal_approx(deal._time, 800.0)
		and not main.router.info.visible and not main.board.summary.visible and not main.router.movement_die.visible,
		"发牌时棋盘中央不叠加地名、先攻文字或移动骰")
	check.call(cards[0].face.visible and cards[0].face.scale.x > 0.0 and cards[0].face.scale.x < 1.0
		and not cards[1].face.visible, "首张牌正在翻面，第二张仍为牌背")
	client._publish_local_room()
	check.call(is_equal_approx(deal._time, 800.0) and cards[0].face.visible, "重复快照不重发起手牌")
	main._set_local_menu(true)
	_check_presentation_rate(0.0)
	main._process(0.5)
	check.call(is_equal_approx(deal._time, 800.0) and played.size() == count and sounds.paused
		and sounds.latest.stream_paused, "本机菜单暂停发牌和正在播放的尾音，重复快照不补拍")
	main._set_local_menu(false)
	main.playback_speed.set_pressed_no_signal(true)
	main._set_playback_speed(true)
	main._set_playback_speed(true)
	_check_presentation_rate(2.0)
	main.presentation_rate_changed.disconnect(record)
	check.call(rates == [0.0, 1.0, 2.0], "暂停、恢复、变速各通知一次，重复广播不重复派发")
	main._process(0.1)
	check.call(not sounds.paused and played.size() == count + 1 and cards[1].rarity == "N"
		and played[count].slice(0, 3) == [deal_id, &"slide", 4] and is_equal_approx(played[count][3], 1.08),
		"切速后第五张滑出，按排序后的牌面判断第二张无需稀有提示")
	check.call(is_equal_approx(deal._time, 1000.0) and cards[1].face.visible and not cards[2].face.visible,
		"发牌途中切到双倍速，翻面顺序不变")
	main._process(0.05)
	check.call(played.size() == count + 2 and cards[2].rarity == "R" and cards[2].face.visible
		and played.back().slice(0, 3) == [deal_id, &"chime", 2] and is_equal_approx(played.back()[3], 1.0)
		and is_equal_approx(played.back()[4], -17.0), "第三张稀有牌翻面时播放对应音高和音量")
	main._process(0.36)
	check.call(not deal.visible and main.router.movement_die.visible and cards.all(func(card):
		return card.face.visible and card.face.scale == Vector2.ONE and not card.disabled)
		and client._local_host._game.snapshot() == original, "发牌完成后交还操作，手牌和规则事件不变")
	client.dispatch({"type":"restart", "seed":108})
	main._process(0.85)
	check.call(deal.visible and not cards.back().face.visible, "同种子重开重新演出")
	main._skip_playback()
	check.call(not deal.visible and not sounds.playing() and sounds.latest == null
		and cards.all(func(card): return card.face.visible and card.face.scale == Vector2.ONE),
		"跳过发牌立即复原五张手牌并停止音效")
	client.dispatch({"type":"restart", "seed":108})
	main._process(0.85)
	var resumed := client.room.duplicate(true)
	resumed.resumed = true
	resumed.state.lastEvents = []
	count = played.size()
	main._on_room_changed(resumed)
	sounds.started.disconnect(observe)
	check.call(played.size() == count and not sounds.playing() and not deal.visible and not main.playback.is_playing() and main.router.movement_die.visible
		and cards.all(func(card): return card.face.visible and not card.disabled), "回座快照不播放发牌，清理断线前的演出")
	main._on_leave_room()
	main.playback_speed.set_pressed_no_signal(fast)
	main._set_playback_speed(fast)
	main.set_process(running)
	await _settle()


func _test_turn_draw() -> void:
	var running := main.is_processing()
	main.set_process(false)
	var old_size := window.size
	var old_mode := window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.size = Vector2i(1280, 720)
	client.start_local_game(92)
	main._skip_playback()
	var host = client._local_host
	var game = host._game
	var player: Dictionary = game._state.players[B]
	player.position = game._state.map.regions[2].entryIndex
	for i in 5:
		Resources.grant_scroll(game._state, player, game._data, "guard")
	game._state.phase = {"kind":"turnComplete"}
	client.dispatch({"type":"endTurn"})
	var sound = main.audio.event_audio
	var cues := []
	var observe := func(_id: int, cue: StringName, _index: int, voice: AudioStreamPlayer) -> void:
		if cue in [&"slide", &"chime"]:
			cues.append([cue, voice.stream, voice.pitch_scale])
	sound.started.connect(observe)
	check.call(sound.playing() and sound.latest.stream == sound.YOUR_TURN, "本机换手时提醒接手的旅者")
	check.call(client.room.seat == A and client.room.state.players[A].scrolls.size() == 5
		and not client.room.state.lastEvents.any(func(e): return e.type == "scrollGranted"), "后手的第一次行动仍只有起手牌")
	main._skip_playback()
	game._state.phase = {"kind":"turnComplete"}
	client.dispatch({"type":"endTurn"})
	check.call(sound.playing() and sound.latest.stream == sound.YOUR_TURN, "换回先手席时在补牌前再次提醒")
	await _settle()
	var hand: Array = client.room.state.players[B].scrolls
	var id: String = hand.back().instanceId
	var roster = main.roster
	var deal = roster.deal
	check.call(hand.size() == 11 and hand.back().kind == "rewriteFate" and not roster._buttons.has(id),
		"峰顶第二回合获得一张 PR，交接期间先隐藏新牌")
	main._process(0.55 / main._presentation_rate)
	main._process(0.17 / main._presentation_rate)
	check.call(cues.size() == 1 and cues[0][0] == &"slide" and cues[0][1] == sound.SLIDE,
		"本席单抽先滑牌，不因内部已有稀有度提前亮牌")
	var rail: HandRail = roster.hand_list
	check.call(not rail.next.visible and rail.page == 0 and rail.get_global_rect().encloses(roster._buttons[id].get_global_rect()),
		"宽画布补第十一张牌时仍在同一页")
	window.size = Vector2i(960, 540)
	await _settle()
	check.call(deal.visible and deal._cards.size() == 1 and deal._cards[0] == roster._buttons[id]
		and not main.overlay_host.visible and rail.is_visible_in_tree() and rail.page == 1
		and rail.get_global_rect().encloses(roster._buttons[id].get_global_rect())
		and not roster._buttons[id].face.visible and roster._buttons[hand[8].instanceId].face.visible,
		"发牌中缩窄窗口后自动定位到第二页，仅翻新牌，普通领奖界面不遮挡手牌")
	client._publish_local_room()
	main._process(0.18 / main._presentation_rate)
	main._process(0.08 / main._presentation_rate)
	check.call(cues.size() == 2 and cues[1][0] == &"chime" and cues[1][1] == sound.CHIME
		and is_equal_approx(cues[1][2], 1.25), "重复快照后 PR 只在翻面时提示一次")
	check.call(roster._buttons[id].face.visible and roster._buttons[id].rarity == "PR"
		and roster._buttons[id].disabled and not main.outcome_overlay.visible, "重复广播不复位，金色牌面落位后等待演出结束")
	main._skip_playback()
	check.call(not deal.visible and not roster._buttons[id].disabled and roster.hand_list.page == 1
		and main.router.movement_die.visible, "跳过补牌后保留新牌所在页并可移动")
	var observer: Dictionary = host.room_for_peer("local/" + A)
	main._reset_presentation()
	cues.clear()
	main._on_room_changed(observer)
	main._process(0.50 / main._presentation_rate)
	check.call(cues.is_empty() and not deal._drawn.is_visible_in_tree(), "旁观时未公开牌面不提示稀有度")
	main._process(0.10 / main._presentation_rate)
	check.call(cues.size() == 2 and cues[0][0] == &"slide" and cues[1][0] == &"chime" and is_equal_approx(cues[1][2], 1.25),
		"旁观席只在牌面公开的同一拍听到补牌提示")
	main._process(0.12 / main._presentation_rate)
	sound.started.disconnect(observe)
	check.call(deal.visible and deal._cards.is_empty() and deal._recipient == roster._cards[B].hp_bar
		and deal._drawn.is_visible_in_tree() and deal._drawn.rarity == "PR" and deal._drawn.art.texture != null
		and observer.state.lastEvents[1].kind == "rewriteFate" and observer.state.players[B].scrolls.back().kind == "rewriteFate",
		"旁观者也能看到回合新牌的正面和稀有度")
	main._on_leave_room()
	check.call(not deal.visible and deal._recipient == null and not sound.playing(), "离房清除飞牌、头像引用和尾音")
	# 种子 9 在山脚第二回合补到短程传送符。原始手牌末尾在第二页，移动牌在首页。
	client.start_local_game(9)
	main._skip_playback()
	game = client._local_host._game
	for i in 5:
		Resources.grant_scroll(game._state, game._state.players[B], game._data, "guard")
	for i in 2:
		game._state.phase = {"kind":"turnComplete"}
		client.dispatch({"type":"endTurn"})
		if i == 0: main._skip_playback()
	await _settle()
	var drawn: Dictionary = client.room.state.players[B].scrolls.back()
	main._process(0.72 / main._presentation_rate)
	var target: Button = roster._buttons[drawn.instanceId]
	check.call(drawn.kind == "shortRangeTeleportCharm" and rail.next.visible and rail.page == 0
		and deal._cards == [target] and rail.get_global_rect().encloses(target.get_global_rect()),
		"移动新牌飞到排序后的实际位置，底层仍按发牌顺序保存")
	main._skip_playback()
	check.call(rail.page == 0 and not target.disabled, "补牌结束停留在移动牌所在页")
	main._on_leave_room()
	window.size = old_size
	window.content_scale_mode = old_mode
	main.set_process(running)
	await _settle()


func _test_traveler_stats() -> void:
	var running := main.is_processing()
	main.set_process(false)
	client.start_local_game(52)
	main._skip_playback()
	var state := client._local_host._game._state
	var player: Dictionary = state.players[B]
	state.lastEvents = []
	player.equipment = [{"kind":"sword", "instanceId":"blade"}, {"kind":"shield", "instanceId":"block"}]
	player.blessings = [{"kind":"giantStrength", "instanceId":"giant"}]
	client._publish_local_room()
	await _settle()
	var card = main.roster._cards[B]
	var info = main.roster.info_card
	var detail = main.inspect_overlay
	var origin: int = player.position
	player.position += 1
	player.timedStatPenalties = [{"kind":"doomPossession", "attack":1, "defense":1, "remainingTurns":3, "appliedOnTurn":state.turn}]
	State.emit(state, {"type":"playerMoved", "playerId":B, "from":origin, "to":player.position, "steps":1})
	client._publish_local_room()
	check.call(card.attack_value.text == "8" and card.defense_value.text == "3" and not card.tooltip_text.contains("厄运附体")
		and client.room.state.playerDerived[B].attack == 7, "移动期间不提前显示落点减益，也不改写房间快照")
	main._skip_playback()
	state.lastEvents = []
	await _settle()
	var attack_point: Vector2 = card.attack_value.get_global_rect().get_center()
	var hint: String = card.get_tooltip(attack_point - card.global_position)
	check.call(card.attack_value.text == "7" and card.defense_value.text == "2" and card.tooltip_text.contains("净修正 +2")
		and hint.contains("基础攻击 5") and hint.contains("修正 +2") and hint.contains("铁剑") and hint.contains("巨人之力")
		and hint.contains("厄运附体") and hint.contains("剩余 3 回合") and not hint.contains("木盾"),
		"头像按实际攻防显示，悬停攻击只列攻击来源和减益回合")
	var defense_point: Vector2 = card.defense_value.get_global_rect().get_center()
	var defense_hint: String = card.get_tooltip(defense_point - card.global_position)
	check.call(defense_hint.contains("木盾") and defense_hint.contains("修正 0") and defense_hint.contains("厄运附体"),
		"本席防御提示在加减抵消时仍保留两项来源")
	Pointer.click_at(window, defense_point)
	await _settle()
	check.call(detail.visible and not info.visible and detail._attack.text == "攻击 7" and detail._defense.text == "防御 2"
		and detail._attack.tooltip_text.begins_with(hint) and detail._defense.tooltip_text.begins_with(defense_hint),
		"点击本席防御数字直接进入档案，明细与头像一致")
	main.overlay_host.close_inspect()
	Pointer.click_button(main.roster._cards[A])
	check.call(info.visible and info.attack.text == "5" and not info.attack.tooltip_text.contains("铁剑"),
		"切换到其他旅者时不沿用上一席的装备和提示")
	main.roster.close_info()

	# 攻击成长和赐福分别生效，终极壁垒的防御只随穿戴者所在阶段变化。
	player.erase("timedStatPenalties")
	player.equipment = [{"kind":"ultimateWall", "instanceId":"wall"}]
	player.baseAttack = 7
	State.emit(state, {"type":"narration", "text":"获得成长"})
	State.emit(state, {"type":"baseStatChanged", "playerId":B, "stat":"attack", "from":5, "to":7})
	State.emit(state, {"type":"blessingGranted", "playerId":B, "kind":"giantStrength", "instanceId":"giant"})
	client._publish_local_room()
	await _settle()
	Pointer.click_at(window, card.hp_bar.get_global_rect().get_center())
	check.call(not info.visible and card.attack_value.text == "5" and card.defense_value.text == "3" and not card.tooltip_text.contains("巨人之力"),
		"山脚穿戴终极壁垒后攻击不变，防御 +1")
	check.call(detail.visible and detail._attack.text == "攻击 5" and detail._defense.text == "防御 3"
		and detail._defense_die.text == "D8" and detail._defense_die.tooltip_text.contains("终极壁垒")
		and detail._attack.tooltip_text.contains("基础攻击 5") and not detail._attack.tooltip_text.contains("其他修正"),
		"详细档案不会提前泄露尚未获得的加成")
	main._process((main.playback.queue.remaining_ms() + 1) / 1000.0 / main._presentation_rate)
	check.call(card.attack_value.text == "7" and card.defense_value.text == "3" and detail._attack.text == "攻击 7"
		and detail._defense.text == "防御 3" and not detail._attack.tooltip_text.contains("巨人之力"),
		"攻击成长完整保留，山脚的防御加成保持不变")
	main._skip_playback()
	check.call(card.attack_value.text == "9" and detail._attack.text == "攻击 9"
		and detail._attack.tooltip_text.contains("巨人之力") and not detail._attack.tooltip_text.contains("终极壁垒"),
		"跳过后头像和档案保留成长与赐福，攻击明细不再列出终极壁垒")
	state.lastEvents = []
	var from: int = player.position
	player.position = state.map.regions[1].entryIndex
	State.emit(state, {"type":"narration", "text":"进入山腰"})
	State.emit(state, {"type":"playerMoved", "playerId":B, "from":from, "to":player.position})
	client._publish_local_room()
	check.call(client.room.state.playerDerived[B].defense == 4 and card.defense_value.text == "3"
		and detail._defense.text == "防御 3", "移动播出前不提前显示山腰的防御加成")
	main._skip_playback()
	check.call(card.defense_value.text == "4" and detail._defense.text == "防御 4" and detail._defense_die.text == "D8",
		"进入山腰后头像和档案同步更新，防御骰上限不变")
	main._on_leave_room()
	main.set_process(running)
	await _settle()


func _test_spring() -> void:
	var running := main.is_processing()
	main.set_process(false)
	# 种子 39 的二席从营地掷出 3，抵达 4 号林间清泉，下一颗 D6 为 4。
	client.start_local_game(39)
	client._local_host._game._state.players[B].hp = 7
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	var die: Button = main.router.movement_die
	var travel = main.board.travel
	var card = main.roster._cards[B]
	check.call(main.board._tile_buttons[4].tooltip_text.contains("5～10"), "掷骰前能查看泉水恢复范围")
	Pointer.click_button(die)
	check.call(client.room.state.phase.kind == "springRoll" and not die.visible, "移动演出期间不能提前掷泉水骰")
	main._skip_playback()
	await _settle()
	check.call(die.is_visible_in_tree() and main.router.spring_hint.is_visible_in_tree()
		and main.router.spring_hint.text.contains("5～10") and not main.router.end_turn.visible
		and card.hp_text.text == "7/20", "停在泉水，显示范围和可点击的泉水骰，生命未变")
	Pointer.click_button(die)
	main._process(0.10 / main._presentation_rate)
	check.call(main.playback.rolling_map_die() and travel.dice.is_visible_in_tree() and not die.visible
		and travel.dice.get_child(0)._lift > 0 and card.hp_text.text == "7/20"
		and not main.router.info.visible, "泉水复用中央骰子翻滚，掷骰时保留原生命")
	main._process(0.17 / main._presentation_rate)
	check.call(travel.dice.get_child(0)._face == 4 and not travel.dice.get_child(0).uses_d20
		and main.audio.event_audio.latest.stream == main.audio.event_audio.LAND
		and main.audio.event_audio.playing() and card.hp_text.text == "7/20", "泉水 D6 落定与音效同步")
	main._process(0.44 / main._presentation_rate)
	check.call(not travel.visible and card.hp_text.text == "15/20" and main.router.guidance.text.contains("+8")
		and not main.router.end_turn.visible, "掷骰动画结束后再更新血条并显示实际恢复量")
	check.call(_cue_matches(main.playback.queue.current_event().id, &"heal", main.audio.event_audio.HEAL),
		"泉水实际回血时播放治疗声")
	main._process(0.50 / main._presentation_rate)
	check.call(main.router.guidance.text.contains("+8") and main.router.message.text.contains("掷出 4"),
		"泉水旁白显示掷出的点数和实际恢复量")
	main._skip_playback()
	check.call(main.router.end_turn.is_visible_in_tree() and client.room.state.lastMovementRoll == 3
		and client.room.state.players[B].position == 4, "泉水骰不移动，完成后可结束回合")
	client.dispatch({"type": "restart", "seed": 39})
	main._skip_playback()
	await _settle()
	Pointer.click_button(die)
	main._skip_playback()
	await _settle()
	check.call(main.router.spring_hint.is_visible_in_tree() and main.router.spring_hint.text.contains("生命已满"),
		"满血停留泉水仍提示掷骰")
	var fast: bool = main.playback_speed.button_pressed
	main.playback_speed.set_pressed_no_signal(true)
	main._set_playback_speed(true)
	Pointer.click_button(die)
	main._process(0.15)
	check.call(travel.dice.is_visible_in_tree() and travel.dice.get_child(0)._face == 4,
		"双倍速下仍能看到落定的泉水骰")
	main._process(0.21)
	check.call(not travel.visible and main.router.guidance.text.contains("生命已满") and main.roster._cards[B].hp_text.text == "20/20",
		"双倍速下满血掷骰后直接提示生命已满")
	check.call(main.audio.event_audio.latest.stream == main.audio.event_audio.LAND, "满血泉水只响落骰声")
	main.playback_speed.set_pressed_no_signal(fast)
	main._set_playback_speed(fast)
	main._on_leave_room()
	main.set_process(running)
	await _settle()


func _test_victory(winner: String) -> void:
	main.lobby_panel._select_capacity(3 if winner == A else 4)
	await _settle()
	Pointer.click_button(main.lobby_panel.local_button)
	check.call(client.is_local_game() and client._socket == null and client.room.capacity == 2
		and client.room.members.size() == 2 and client.room.state.map.seed == (108 if winner == A else 1),
		"本机双人独立开局，忽略联机人数 %d" % main.lobby_panel.selected_capacity())
	main._skip_playback()
	var state: Dictionary = client._local_host._game._state
	state.turn = 442 if winner == A else 609
	state.activePlayerId = winner
	state.phase = {"kind":"gameOver", "winnerId":winner}
	state.history = [{"text":"旧局手记"}]
	state.players[winner].scrolls = [{"kind":"might", "instanceId":"scroll-1"}]
	state.lastEvents = [{"type":"gameOver", "winnerId":winner, "id":state.nextEventId}]
	state.nextEventId += 1
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	var restart: Button = main.outcome_overlay.options.get_child(0)
	check.call(client.room.seat == winner and restart.text == "再来一局" and restart.is_visible_in_tree()
		and not restart.disabled and main.roster.journal.texts().has("旧局手记"), "终局显示实际胜者和重开按钮 " + winner)
	Pointer.click_button(restart)
	var next: Dictionary = client.room.state
	check.call(next.phase.kind == "awaitingRoll" and next.turn == 1 and not main.notice.visible
		and next.map.seed == (1 if winner == A else 108)
		and next.activePlayerId == client.room.seat and client.room.seat == next.startingPlayerId,
		"任一席获胜均可重开并交给新局先攻 " + winner)
	if next.phase.kind == "awaitingRoll":
		check.call(main.roster.journal.texts().is_empty() and not main.overlay_host.visible
			and main.roster._buttons.size() == 5 and main.playback.queue.current_event().type == "gameStarted"
			and main.playback.queue.seen_events() == next.lastEvents, "重开立即换成五张新手牌，清除手记、结算和旧队列 " + winner)
		main._skip_playback()
		await _settle()
		var actor: String = client.room.seat
		Pointer.click_button(main.router.movement_die)
		check.call(client.room.state.lastEvents.any(func(event: Dictionary) -> bool:
			return event.type == "movementRolled" and event.playerId == actor), "新局先攻投出第一手 " + winner)
	main._on_leave_room()


func _test_restart_from_preview() -> void:
	# 1 和 3 都是一席先攻，回合和房间号也完全相同。
	client.start_local_game(1)
	main._skip_playback()
	await _settle()
	Pointer.click_button(main.board_controls.region_next)
	check.call(main.board.is_preview() and not main.router.movement_die.visible, "开局前预览云雾山腰")
	client.dispatch({"type":"restart", "seed":3})
	check.call(main.roster.journal.texts().is_empty(), "同一席重开时先清除手记再播新局")
	main._skip_playback()
	await _settle()
	check.call(client.room.state.map.seed == 3 and not main.board.is_preview() and main.router.movement_die.is_visible_in_tree(),
		"第一回合同席重开回到山脚，可以立即投骰")


func _test_restart_as_second_seat() -> void:
	client.dispatch({"type":"restart", "seed":108})
	client.dispatch({"type":"rollMovement"})
	check.call(client.room.state.lastEvents.front().type == "movementRolled"
		and client.room.state.lastEvents.front().playerId == B, "二席先攻的普通动作仍按二席提交")


func _test_menu() -> void:
	main._on_leave_room()
	var seeds := [52, 108, 3]
	client.local_seed_source = func() -> int: return seeds.pop_front()
	await _settle()
	Pointer.click_button(main.lobby_panel.local_button)
	main._skip_playback()
	await _settle()
	Pointer.click_button(main.router.movement_die)
	main._skip_playback()
	await _settle()
	var old: Dictionary = client.room.state.duplicate(true)
	check.call(old.map.seed == 52 and old.phase.kind == "treasureReward" and main.game_menu.is_visible_in_tree(),
		"宝箱领奖中也能打开本机菜单")
	Pointer.click_button(main.game_menu)
	await _settle()
	check.call(main.local_menu.resume.has_focus() and main.local_menu.restart.is_visible_in_tree()
		and main.local_menu.leave.is_visible_in_tree(), "本机菜单默认聚焦继续游戏")
	Pointer.click_button(main.local_menu.resume)
	check.call(not main.local_menu.visible and client.room.state == old and main.outcome_overlay.is_visible_in_tree(),
		"继续游戏恢复相同待领奖励，不结算或重发")
	Pointer.click_button(main.game_menu)
	Pointer.click_button(main.local_menu.restart)
	check.call(client.room.state.map.seed == 108 and client.room.seat == B and client.room.state.turn == 1
		and not main.local_menu.visible and not main.overlay_host.visible and not main.router.restore.visible
		and main.outcome_overlay.phase_key.is_empty() and main.roster._buttons.size() == 5, "领奖时重开，清除待办并发放新手牌")
	main._skip_playback()
	await _settle()
	Pointer.click_button(main.router.movement_die)
	main._skip_playback()
	await _settle()
	check.call(client.room.state.phase.kind == "battle" and client.room.state.phase.battle.enemyId == "wolf",
		"山脚漫游池总权重为 8，种子 108 重开后首战山狼")
	Pointer.click_button(main.game_menu)
	Pointer.click_button(main.local_menu.restart)
	main._skip_playback()
	await _settle()
	check.call(client.room.state.map.seed == 3 and client.room.seat == A and seeds.is_empty()
		and not main.battle_panel.visible and not main.overlay_host.visible, "二席战斗中重开，按新局先攻回到一席")
	Pointer.click_button(main.game_menu)
	Pointer.click_button(main.local_menu.leave)
	check.call(main.lobby_panel.is_visible_in_tree() and client.room.is_empty() and not client.is_local_game()
		and not main.local_menu.visible, "从棋盘菜单返回大厅并释放离线对局")


func _deal(encounter: bool) -> void:
	client.start_local_game(1)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	state.lastEvents = []
	state.players[A].scrolls = [{"kind":"might", "instanceId":"a-attack"}, {"kind":"guard", "instanceId":"a-block"}]
	state.players[B].scrolls = [{"kind":"heavyStrike", "instanceId":"b-attack"}, {"kind":"steadfast", "instanceId":"b-block"}]
	state.history.push_front({"text":"一席的私密记录", "secret":{"owner":A, "publicText":"一席获得卷轴"}})
	if encounter:
		state.players[A].position = 2
		state.players[B].position = 2
		Encounters.start_encounter_decision(state, state.players[A], state.players[B], 2, game._data)
	else:
		state.players[A].scrolls.append({"kind":"disarm", "instanceId":"effect"})
	client._publish_local_room()
	main._skip_playback()
	await _settle()


func _check_seating(reason: String) -> void:
	var viewer := str(client.room.seat)
	var active := str(client.room.state.activePlayerId)
	var local: Button = main.roster._cards[viewer]
	var other: Button = main.roster._cards[A if viewer == B else B]
	check.call(main.roster._hand_owner == viewer and local.hp_bar.large and not other.hp_bar.large
		and local.get_rect().end.y == main.game_panel.size.y - 8 and other.position == Vector2(12, 4)
		and local.accessibility_name.begins_with("本席") and not other.accessibility_name.begins_with("本席")
		and main.roster._cards[active].hp_bar.active, "左下角与操作席手牌一致，金圈跟随行动者 · " + reason)


func _test_greetings() -> void:
	await _deal(true)
	var game := client._local_host._game
	game._state.map.tiles[2].type = "spring"
	check.call(main.router.choices.get_child_count() == 2 and main.router.choices.get_child(0).text == "友好招呼"
		and main.router.choices.get_child(1).text == "发起战斗", "相遇只留招呼和战斗")
	Pointer.click_button(main.router.choices.get_child(0))
	main._skip_playback()
	await _settle()
	check.call(client.room.seat == B and client.room.state.phase.encounter.choiceA == {"status":"submitted"}
		and not main.roster.journal.texts().has("一席的私密记录"), "二席接手相遇，隐藏对方意向和私密手记")
	Pointer.click_button(main.router.choices.get_child(0))
	main._skip_playback()
	await _settle()
	check.call(client.room.state.phase.kind == "springRoll" and client.room.seat == A and not main.overlay_host.trade_overlay.visible
		and main.router.movement_die.is_visible_in_tree(), "双方招呼后继续结算原格泉水")


func _test_moonwalk() -> void:
	await _deal(false)
	var state := client._local_host._game._state
	state.players[A].scrolls = [{"kind":"moonwalk", "instanceId":"self"}, {"kind":"moonwalk", "instanceId":"other"}]
	state.players[A].position = 6
	state.players[B].position = 36
	state.players[A].hp = 1
	state.players[B].hp = 1
	state.map.tiles[4].type = "spring"
	state.map.tiles[34].type = "spring"
	client._publish_local_room()
	await _settle()
	for target: String in [A, B]:
		var mine := target == A
		Pointer.click_button(main.roster._buttons["self" if mine else "other"])
		main._skip_playback()
		await _settle()
		var choices: HBoxContainer = main.router.choices
		check.call(choices.is_visible_in_tree() and choices.get_child_count() == 2
			and choices.get_child(client.room.state.turnOrder.find(A)).text == "自己", "太空步可明确选择自己或对手")
		for id: String in [A, B]:
			var button: Button = choices.get_child(client.room.state.turnOrder.find(id))
			check.call(button.icon == Sprites.traveler(Color(state.players[id].color), 16)
				and button.tooltip_text.contains(state.players[id].name), "太空步按目标席位显示棋子和全名 " + id)
		Pointer.click_button(choices.get_child(client.room.state.turnOrder.find(target)))
		var cast = main.roster.target_cast
		check.call(cast.is_visible_in_tree() and cast.card_name.text == "太空步"
			and cast.target_name.text == state.players[target].name and cast._target_role.text.contains("自己") == mine,
			"太空步亮牌显示正确的受影响玩家")
		main._skip_playback()
		await _settle()
		check.call(client.room.seat == target and client.room.state.activePlayerId == A and not main.board.is_preview()
			and main.router.movement_die.is_visible_in_tree() and main.router.spring_hint.is_visible_in_tree(),
			"落地者可操作自己的泉水骰，即使与出牌人不在同一地区")
		Pointer.click_button(main.router.movement_die)
		main._skip_playback()
		await _settle()
		check.call(client.room.seat == A and client.room.state.phase.kind == "awaitingRoll" and client.room.state.players[target].hp >= 6
			and not main.board.is_preview() and main.router.movement_die.is_visible_in_tree() and not main.router.spring_hint.visible,
			"泉水结算完成自动返回出牌者的地区和移动骰")
	for skip in [true, false]:
		var current := client._local_host._game._state
		current.lastEvents = []
		current.players[B].position = 35
		current.players[B].hp = 1
		current.players[A].scrolls = [{"kind":"moonwalk", "instanceId":"camp"}]
		client._publish_local_room()
		await _settle()
		Pointer.click_button(main.roster._buttons["camp"])
		main._skip_playback()
		await _settle()
		Pointer.click_button(main.router.choices.get_child(current.turnOrder.find(B)))
		if skip:
			main._skip_playback()
		else:
			main._process(1.5 / main._presentation_rate)
			main._process(5.0 / main._presentation_rate)
		await _settle()
		var other: Dictionary = client.room.state.players[B]
		check.call(other.position == 33 and other.hp == other.maxHp and client.room.seat == A
			and not main.board.is_preview() and main.router.movement_die.is_visible_in_tree(),
			"跨地区即时结算完成或跳过演出均回到出牌人的地区")


func _test_trade() -> void:
	await _deal(false)
	var game := client._local_host._game
	game._state.players[B].position = 70
	client._publish_local_room()
	await _settle()
	var trade = main.overlay_host.trade_overlay
	var info = main.inspect_overlay
	var original: Dictionary = game.snapshot()
	Pointer.click_button(main.roster._cards[B])
	await _settle()
	check.call(main.roster.trade_button.is_visible_in_tree() and not main.roster.trade_button.disabled, "跨区域头像可直接报价")
	Pointer.click_button(main.roster.trade_button)
	await _settle()
	check.call(trade.left.editor.is_visible_in_tree() and trade.primary.disabled and not main.roster.info_card.visible, "快捷交易显示空白草稿")
	trade.left.gold.value = 3
	_key(KEY_ESCAPE)
	await _settle()
	check.call(not main.overlay_host.visible and game.snapshot() == original, "Esc 取消未发送草稿不改变回合或额度")
	Pointer.click_button(main.roster._cards[B])
	await _settle()
	Pointer.click_button(main.roster.info_card)
	await _settle()
	check.call(info.trade.is_visible_in_tree() and info.inventory.scroll_buttons.size() == 2
		and info.inventory.scroll_buttons["b-block"].card_name == "坚守卷轴", "另一地区的档案显示实际手牌")
	Pointer.click_button(info.inventory.scroll_buttons["b-block"])
	Pointer.click_button(info.trade)
	await _settle()
	check.call(not info.visible and trade.right.scrolls.selected_ids == ["b-block"] and trade.primary.text == "请求赠送"
		and trade.left.gold.value == 0, "将所选卷轴放入希望获得一栏")
	Pointer.click_button(trade.left.scrolls._buttons["a-attack"])
	trade.left.gold.value = 7
	Pointer.click_button(trade.primary)
	main._skip_playback()
	await _settle()
	check.call(client.room.seat == B and client.room.state.activePlayerId == A and client.room.state.phase.kind == "tradeOffer"
		and trade.left.items.get_child(0).accessibility_name.contains("坚守卷轴") and trade.right.items.get_child(0).accessibility_name.contains("力量卷轴")
		and trade.right.coins.text == "7 金币" and trade.primary.is_visible_in_tree(), "二席看到我交出和我获得，行动者仍是一席")
	_check_seating("二席查看报价")
	var before := game.snapshot()
	client.dispatch({"type":"withdrawTrade"})
	check.call(game.snapshot() == before and main.notice.visible, "二席不能替一席撤回交易")
	Pointer.click_button(trade.counter)
	await _settle()
	check.call(trade.left.scrolls.selected_ids == ["b-block"] and trade.right.scrolls.selected_ids == ["a-attack"]
		and trade.right.gold.value == 7 and trade.primary.disabled, "还价自动载入原有条件")
	trade.right.gold.value = 10
	Pointer.click_button(trade.primary)
	main._skip_playback()
	await _settle()
	check.call(client.room.seat == A and trade.left.coins.text == "10 金币" and trade.primary.is_visible_in_tree()
		and not main.notice.visible, "还价交回一席决定")
	Pointer.click_button(trade.primary)
	main._skip_playback()
	await _settle()
	var s: Dictionary = client.room.state
	check.call(s.phase.kind == "awaitingRoll" and client.room.seat == A and s.players[A].gold == original.players[A].gold - 10
		and s.players[B].gold == original.players[B].gold + 10 and s.players[A].scrolls.back().instanceId == "b-block"
		and s.players[B].scrolls.back().instanceId == "a-attack" and s.players[B].position == 70
		and not trade.visible and main.router.movement_die.is_visible_in_tree(), "接受立即交换金币和对应卷轴，回到原本的掷骰前阶段")
	Pointer.click_button(main.roster._cards[B])
	await _settle()
	check.call(main.roster.trade_button.disabled and main.roster.trade_button.text.contains("已报价"), "同回合不能重复骚扰同一目标")
	Pointer.click_button(main.roster.info_card)
	await _settle()
	check.call(info.inventory.scroll_buttons.has("a-attack") and not info.inventory.scroll_buttons.has("b-block") and info.trade.disabled,
		"成交后档案和额度同步更新")
	Pointer.click_button(info.close_button)
	await _deal(false)
	Pointer.click_button(main.roster._cards[B])
	await _settle()
	Pointer.click_button(main.roster.trade_button)
	await _settle()
	trade.left.gold.value = 5
	check.call(trade.primary.text == "发送赠礼", "单向赠送使用专用按钮")
	Pointer.click_button(trade.primary)
	main._skip_playback()
	await _settle()
	check.call(client.room.seat == B and trade.primary.text == "收下赠礼", "赠送也须接收方同意")
	var previous_gold: int = client.room.state.players[B].gold
	Pointer.click_button(trade.cancel)
	main._skip_playback()
	await _settle()
	check.call(client.room.seat == A and client.room.state.players[B].gold == previous_gold and client.room.state.tradeTargets == [B]
		and main.router.movement_die.is_visible_in_tree(), "拒绝赠送不扣款，回到一席且本回合已报价")


func _test_pvp() -> void:
	await _deal(true)
	client.dispatch({"type":"chooseEncounterIntent", "side":"a", "intent":"battle"})
	main._skip_playback()
	await _settle()
	var panel = main.battle_panel
	var attacker: String = client.room.state.phase.battle.attacker
	var defender := "b" if attacker == "a" else "a"
	var attack_id := attacker + "-attack"
	var defend_id := defender + "-block"
	check.call(panel._buttons.has(attack_id) and panel.viewer_side == attacker, "PvP 先交给攻方选牌")
	_check_seating("PvP 进攻")
	var card: Button = panel._buttons[attack_id]
	Pointer.hover_at(window, card.get_global_rect().get_center())
	await main.get_tree().create_timer(0.2).timeout
	var hint: String = panel.tooltip.body.text
	Pointer.click_button(card)
	Pointer.click_button(panel.confirm)
	main._skip_playback()
	await _settle()
	var submitted: Dictionary = client.room.state.phase.battle["choice" + attacker.to_upper()]
	check.call(not hint.is_empty() and submitted == {"status":"submitted"} and panel.viewer_side == defender
		and panel._buttons.has(defend_id) and not panel._buttons.has(attack_id) and panel._selected.is_empty()
		and panel.tooltip.body.text != hint and panel.confirm.accessibility_name == "直接掷骰" and not panel.count_badge.visible, "防守席看不到攻方选牌、卡图和悬停提示")
	_check_seating("PvP 防守")
	Pointer.click_button(panel.confirm)
	check.call(client.room.state.lastEvents.any(func(event: Dictionary) -> bool: return event.type == "defenseRolled"),
		"防守席可直接掷骰，结算本回合")


func _test_discard() -> void:
	await _deal(false)
	var old_card: Button = main.roster._buttons["a-attack"]
	Pointer.hover_at(window, old_card.get_global_rect().get_center())
	await main.get_tree().create_timer(0.2).timeout
	check.call(not main.roster.tooltip.body.text.is_empty() and main.roster.journal.texts().has("一席的私密记录"),
		"一席可查看自己手牌与私密手记")
	client.dispatch({"type":"useMapScroll", "instanceId":"effect"})
	check.call(main.roster.cast.is_visible_in_tree() and main.roster.cast.cards[0].card_name == "缴械"
		and not main.router.choices.visible, "先亮出缴械，随后再选目标")
	main._skip_playback()
	client.dispatch({"type":"chooseScrollTarget", "targetId":B})
	var targeting = main.roster.target_cast
	check.call(targeting.is_visible_in_tree() and targeting.card_name.text == "缴械" and client.room.seat == B
		and targeting.source_name.text == client.room.state.players[A].name and targeting.target_name.text == client.room.state.players[B].name
		and not main.outcome_overlay.visible, "同屏切到目标席后先显示缴械双方，再选择弃牌")
	main._skip_playback()
	await _settle()
	check.call(not targeting.visible and client.room.seat == B and client.room.state.activePlayerId == A and client.room.state.phase.kind == "scrollDiscardChoice"
		and main.outcome_overlay.loss.scrolls._buttons.has("b-attack"), "缴械由目标席操作，保留原回合行动者")
	_check_seating("缴械弃牌")
	check.call(client.room.state.players[A].scrolls == [{"instanceId":"a-attack","kind":"might"},{"instanceId":"a-block","kind":"guard"}]
		and not is_instance_valid(old_card) and main.roster.tooltip.body.text.is_empty() and main.roster.tooltip.source == null
		and not main.roster.journal.texts().has("一席的私密记录"), "交接保留公开手牌，清除上席操作按钮、焦点和私密手记")
	Pointer.click_button(main.outcome_overlay.loss.scrolls._buttons["b-attack"])
	check.call(client.room.state.phase.kind == "scrollDiscardChoice" and not main.outcome_overlay.loss.confirm.disabled, "选择后等待弃牌确认")
	Pointer.click_button(main.outcome_overlay.loss.confirm)
	check.call(not main.roster.cast.visible and not main.playback.queue.current_event().has("castCards"),
		"目标弃掉的卷轴不能被当作主动使用")
	main._skip_playback()
	check.call(client.room.seat == A and client.room.state.phase.kind == "awaitingRoll"
		and client.room.state.players[B].scrolls == [{"instanceId":"b-block","kind":"steadfast"}]
		and main.router.movement_die.is_visible_in_tree(), "目标席弃牌后回到原行动者，仍可查看剩余卷轴")
	_check_seating("弃牌后交回")
