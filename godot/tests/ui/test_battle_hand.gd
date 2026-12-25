extends "res://tests/support/pve_case.gd"

func run() -> void:
	await _test_pointer_input()
	await _test_paged_hand()
	await _test_opening_names()


func _test_pointer_input() -> void:
	state.phase = {"kind": "battle", "battle": _battle()}
	state.viewerPlayableScrollIds = {"beforeAttackRoll": ["blade"], "beforeDefenseRoll": ["med", "shield"]}
	state.lastEvents = []
	_broadcast()
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	var previous_speed: bool = main.playback_speed.button_pressed
	Pointer.click_button(main.game_menu)
	check.call(panel.is_visible_in_tree() and main.playback_speed.button_pressed == previous_speed
		and main.room_leave.is_visible_in_tree(), "battle uses the game menu without toggling speed")
	var blade: Button = panel.hand.get_child(0)
	Pointer.click_button(blade)
	check.call(blade.button_pressed and panel.count_badge.visible and panel.count_badge.text == "1" and panel.confirm.accessibility_name == "出牌并提交", "pointer click selects the laid-out card")
	actions.clear()
	Pointer.click_button(main.playback_speed)
	check.call(main.playback_speed.button_pressed and blade.button_pressed and panel.has_selected_cards()
		and actions.is_empty(), "切换战斗倍速不清空选牌，也不提交")
	Pointer.click_button(main.playback_speed)
	Pointer.click_button(panel.confirm)
	check.call(actions == [{"type": "submitScrollChoice", "side": "a", "instanceIds": ["blade"]}], "pointer click submits through overlay")
	state.phase = {"kind": "turnComplete"}
	state.viewerPlayableScrollIds = {"map": ["med"]}
	_broadcast()
	await main.get_tree().process_frame
	actions.clear()
	Pointer.click_button(main.router.end_turn)
	check.call(actions == [{"type": "endTurn"}], "dismissed overlay releases pointer input to dock")


func _test_paged_hand() -> void:
	state.phase = {"kind": "battle", "battle": _battle()}
	state.players.player1.scrolls = []
	var allowed: Array[String] = []
	for index in 12:
		var id := "tactical-%d" % index
		state.players.player1.scrolls.append({"kind": "might", "instanceId": id})
		allowed.append(id)
	state.players.player1.scrolls[1].temporary = true
	var rail := panel.hand
	state.viewerPlayableScrollIds = {"beforeAttackRoll": allowed.slice(0, 10)}
	_broadcast()
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	check.call(rail.get_child_count() == 10 and not rail.next.visible and _all_full_size(rail)
		and rail.get_child(0).get_global_rect().intersects(rail.get_child(1).get_global_rect()), "ten unpaged cards overlap at their original size")
	state.viewerPlayableScrollIds.beforeAttackRoll = allowed
	_broadcast()
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	await _check_hand_layout()
	var first: ScrollCardNode = rail.get_child(0)
	var second: ScrollCardNode = rail.get_child(1)
	var third: ScrollCardNode = rail.get_child(2)
	var eighth: ScrollCardNode = rail.get_child(7)
	var ninth: ScrollCardNode = rail.get_child(8)
	check.call(second.temporary_badge.is_visible_in_tree() and second.accessibility_description.contains("不能交易或出售")
		and second.accessibility_description.contains("【临时】") and not first.temporary_badge.visible
		and not first.accessibility_description.contains("【临时】"), "同名临时卷轴带角标与时限，常驻卷轴不受影响")
	check.call(rail.next.is_visible_in_tree() and rail.previous.disabled and ninth.focus_mode == Control.FOCUS_NONE, "long battle hand shows eight focusable cards")
	check.call(first.name_label.get_rect() == Rect2(4, 70, 64, 18) and first._plate.get_rect() == first.name_label.get_rect()
		and first.name_label.get_global_rect().intersects(second.get_global_rect()), "战斗手牌叠放时牌名底板保持原宽")
	var hit_rect := first.get_global_rect()
	var overlap := hit_rect.intersection(second.get_global_rect())
	check.call(_all_full_size(rail) and overlap.size.x > 0 and overlap.size.x < hit_rect.size.x, "paged cards retain 72x92 faces with a shared horizontal strip")
	var viewport := first.get_viewport()
	var first_strip := Vector2((hit_rect.position.x + second.global_position.x) * 0.5, hit_rect.end.y - 9)
	var second_strip := Vector2((second.global_position.x + third.global_position.x) * 0.5, hit_rect.end.y - 9)
	Pointer.hover_at(viewport, first_strip)
	await main.get_tree().create_timer(0.2).timeout
	var tip := panel.tooltip
	check.call(tip.visible and not tip.rules.visible and first.tooltip_text.is_empty()
		and tip.body.get_parsed_text().contains("Shift 按住展示更多") and not tip.body.text.contains("[bgcolor")
		and tip.body.text.contains("]Shift[/color]"), "扩展提示仅给 Shift 文字着色，无按键底框或原生提示")
	Pointer.shift(viewport, true)
	check.call(tip.rules.visible and tip.rules.get_parsed_text().contains("攻击方骰点总值") and not tip.body.get_parsed_text().contains("Shift")
		and not tip.primary.intersects(panel.side_a.bar.get_global_rect()) and not tip.secondary.intersects(panel.side_b.bar.get_global_rect()),
		"战斗悬停与 Shift 扩展避开血条")
	Pointer.shift(viewport, false)
	var hover_y := first.face.position.y
	Pointer.click_at(viewport, first_strip)
	check.call(first.button_pressed and hover_y == -5 and first.face.position.y == -10 and first._selection_outline.is_visible_in_tree()
		and first._selection_outline.get_global_rect().encloses(first.face.get_global_rect())
		and rail.get_global_rect().encloses(first._selection_outline.get_global_rect()) and first.get_global_rect() == hit_rect, "selection lifts above hover with its entire outline visible and hit area fixed")
	# Under this visible edge, the next card also owns the same horizontal coordinates.
	Pointer.hover_at(viewport, second_strip)
	check.call(tip.source == second and not tip.rules.visible and tip.body.get_parsed_text().contains("Shift 按住展示更多"),
		"快速换牌先显示临时牌效果")
	Pointer.shift(viewport, true)
	check.call(tip.rules.is_visible_in_tree() and tip.rules.get_parsed_text().contains("不能交易或出售")
		and tip.rules.get_parsed_text().contains("攻击方骰点总值") and not tip.body.get_parsed_text().contains("松开"),
		"按住 Shift 同时展示临时关键词和攻击总值，不显示松开提示")
	Pointer.shift(viewport, false)
	check.call(viewport.gui_get_hovered_control() == second and not second.button_pressed, "neighbor's exposed strip takes hover without changing the draft")
	check.call(second.has_focus() and first.button_pressed and first.face.position.y == -10 and second.face.position.y == -5
		and first.get_global_rect() == hit_rect, "战斗连续悬停与键盘同指一张牌，不改变已选与点击区")
	_press_space()
	check.call(first.button_pressed and second.button_pressed and not third.button_pressed,
		"鼠标移到第二张后，空格只切换第二张")
	_press_space()
	check.call(first.button_pressed and not second.button_pressed, "再次空格恢复原草稿")
	var raised_top := Vector2(lerpf(overlap.position.x, overlap.end.x, 0.75), first.face.global_position.y + 4)
	check.call(raised_top.x > hit_rect.get_center().x and first.face.get_global_rect().has_point(raised_top)
		and second.get_global_rect().has_point(Vector2(raised_top.x, hit_rect.get_center().y)), "raised-edge click is over the next card's column")
	Pointer.click_at(viewport, raised_top)
	check.call(not hit_rect.has_point(raised_top) and not first.button_pressed and not second.button_pressed and not first._selection_outline.visible
		and first.face.position.y == hover_y and first.get_global_rect() == hit_rect, "clicking the raised top deselects the card without moving its hit area")
	Pointer.click_at(viewport, first_strip)
	Pointer.click_at(viewport, second_strip)
	check.call(first.button_pressed and second.button_pressed and not third.button_pressed and panel.count_badge.visible and panel.count_badge.text == "2" and panel.confirm.accessibility_name == "出牌并提交", "clicking adjacent exposed strips selects exactly those two cards")
	eighth.grab_focus()
	check.call(eighth.find_next_valid_focus() == rail.next, "keyboard can reach next page after its last card")
	rail.next.grab_focus()
	_press_space()
	check.call(rail.page == 1 and ninth.has_focus() and first.focus_mode == Control.FOCUS_NONE, "turning page focuses a visible card and skips parked cards")
	check.call(tip.source == ninth and tip.visible and tip.body.get_parsed_text().contains("本次攻击总值 +3") and not panel.journal_note.text.contains("本次攻击"), "keyboard focus reveals the full card effect")
	_press_space()
	_broadcast()
	check.call(rail.page == 1 and ninth.has_focus() and first.button_pressed and second.button_pressed and ninth.button_pressed and _all_full_size(rail), "rebroadcast preserves full-size cards, a multi-page draft and keyboard focus")
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "a", "instanceIds": ["tactical-0", "tactical-1", "tactical-8"]})
	room.seat = "player3"
	_broadcast()
	check.call(not rail.next.is_visible_in_tree() and rail.get_child_count() == 0 and not tip.visible and tip.body.text.is_empty() and not panel.journal_note.text.contains("本次攻击"), "handover clears card details and pager for spectators")
	room.seat = "player1"
	state.phase = {"kind": "turnComplete"}
	_broadcast()


func _check_hand_layout() -> void:
	var window := panel.get_window()
	var original_size := window.size
	var original_mode := window.content_scale_mode
	var original_name: String = state.players.player1.name
	state.players.player1.name = "踏雪穿林渡过北境山谷的远征队旅者"
	_broadcast()
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = canvas
		await main.get_tree().process_frame
		await main.get_tree().process_frame
		var controls: Array[Control] = [panel.side_a.bar, panel.side_b.bar, panel.duel, panel.hand, panel.confirm,
			panel.log_button, main.game_menu, main.playback_speed]
		var clear := Vector2i(panel.size) == canvas and panel.hand.get_parent_control().get_global_rect().encloses(panel.hand.get_global_rect())
		for i in controls.size():
			clear = clear and panel.get_global_rect().encloses(controls[i].get_global_rect())
			for j in range(i + 1, controls.size()):
				clear = clear and not controls[i].get_global_rect().intersects(controls[j].get_global_rect())
		check.call(clear and panel.side_a.inspect_button.tooltip_text.begins_with(state.players.player1.name), "long name, health, duel area and playable hand fit %s" % canvas)
		var field_bottom := panel.side_a.get_parent_control().get_global_rect().end.y
		for fighter: Battle.Combatant in [panel.side_a, panel.side_b]:
			check.call(fighter._actor_slot.get_global_rect().end.y + 7 <= field_bottom, "front edge of the attack ring fits above the footer at %s" % canvas)
			var hud := fighter._hud.get_global_rect()
			check.call(absf(hud.get_center().x - fighter._actor_slot.get_global_rect().get_center().x) <= 0.5
				and hud.size.x < 220
				and fighter.get_global_rect().encloses(hud) and not hud.intersects(panel.hand.get_global_rect()), "compact HP and status row stays centered away from edges and hand at %s" % canvas)
			check.call(hud.position.y >= fighter._actor_slot.get_global_rect().end.y + 7 and hud.end.y <= field_bottom
				and hud.encloses(fighter.bar.get_global_rect()), "HP row clears the ring and the footer at %s" % canvas)
	window.size = original_size
	window.content_scale_mode = original_mode
	state.players.player1.name = original_name
	_broadcast()
	await main.get_tree().process_frame
	await main.get_tree().process_frame


func _test_opening_names() -> void:
	var battle := _battle()
	battle.kind = "boss"
	state.phase = {"kind": "battle", "battle": battle}
	var a := panel.side_a
	var b := panel.side_b
	var was_processing := main.is_processing()
	main.set_process(false)
	var original_name: String = state.players.player1.name
	state.players.player1.name = "踏雪穿林渡过北境山谷的远征队旅者"
	for pass_index in 3:
		var id := 120 + 2 * pass_index
		battle.enemyId = ["banditChief", "frostFang", "dragon"][pass_index]
		state.battleEnemy = panel.Catalog.enemy_info(battle.enemyId)
		state.lastEvents = [
			{"id": id, "type": "battleStarted"},
			{"id": id + 1, "type": "initiativeRolled", "rollA": 8, "rollB": 3, "firstAttacker": "a"},
		]
		main.playback_speed.button_pressed = pass_index == 0
		var rate := 2.0 if pass_index == 0 else 1.0
		var music = main.audio.battle_music
		var before: int = music._random.state
		_broadcast()
		var tune: AudioStreamPlayback = music.get_stream_playback()
		check.call(music._random.state != before and tune != null and music.stream in music.BOSS_TRACKS
			and music.stream not in music.TRACKS and music.stream.loop, "开场从首领专属曲库随机选曲 " + battle.enemyId)
		await main.get_tree().process_frame
		await main.get_tree().process_frame
		var intro := panel.opening
		check.call(intro.is_visible_in_tree() and intro.name_a.text == a.actor_name and intro.name_b.text == b.actor_name
			and intro.versus.text == "VS" and not panel.initiative.visible and not panel.has_node("Stage/Round")
			and not a.attack_ring_visible and not b.attack_ring_visible and not panel.confirm.visible,
			"开场只用一组对阵名，隐藏回合、先攻和操作")
		for name_label: Label in [intro.name_a, intro.name_b]:
			var rect := name_label.get_global_rect()
			check.call(intro.get_global_rect().encloses(rect) and not rect.intersects(intro.versus.get_global_rect())
				and name_label.get_visible_line_count() == name_label.get_line_count(), "长名不裁切、不与 VS 相交")
		check.call((intro.name_b.position.y < intro.name_a.position.y) == (pass_index == 1), "山匪与巨龙横排对阵名，霜牙上敌下我")
		main._process(0.6 / rate)
		var alpha := intro.modulate.a
		_broadcast()
		check.call(music.get_stream_playback() == tune and music.pitch_scale == 1.0,
			"首领战重复广播保持曲目和原速 " + battle.enemyId)
		check.call(alpha > 0 and alpha < 1 and intro.modulate.a == alpha, "重复广播不重播淡出")
		main._process(0.1 / rate)
		check.call(not intro.visible and panel.initiative.visible and not a.total.visible and not b.total.visible
			and not a.attack_ring_visible and not b.attack_ring_visible and panel.log_text.text == "第 1 轮",
			"700ms 后先攻骰同时滚动，落定前不透露胜方和修正结果")
		main._process(0.35 / rate)
		check.call(a.total.text == "8" and b.total.text == "3" and a.attack_ring_visible and not b.attack_ring_visible
			and panel.log_text.text.count("先攻 8 : 3") == 1, "先攻含修正并在落定后显示金圈")
		check.call((b._dice_stack.global_position.y < a._dice_stack.global_position.y) == (pass_index == 1), "先攻骰位置与对阵名一致")
		main._process(0.33 / rate)
		check.call(panel.initiative.modulate.a > 0.0 and panel.initiative.modulate.a < 1.0
			and panel.initiative.modulate.a == a._dice_stack.modulate.a and b._dice_stack.modulate.a == a._dice_stack.modulate.a,
			"落定后提示、骰面和总点数一起淡出")
		match pass_index:
			0: main._process(0.081 / rate)
			1: main._skip_playback()
			2:
				room.seat = "player3"
				_broadcast()
		main.playback_speed.button_pressed = false
		_broadcast()
		check.call(not intro.visible and not panel.initiative.visible and not a._dice_stack.visible and not b._dice_stack.visible
			and not main.playback.is_playing() and panel.log_text.text.count("第 1 轮") == 1
			and a.attack_ring_visible, "自然结束、内部收尾或切席后保留金圈，日志只记一次回合")
		b.inspect_button.grab_focus()
		check.call(b.status_hint.is_visible_in_tree() and b.status_hint.text == b.actor_name + " · 防守方"
			and b.inspect_button.accessibility_description == b.status_hint.text, "键盘聚焦和读屏提示完整姓名和攻守方")
		b.inspect_button.release_focus()
	state.players.player1.name = original_name
	var note := "%s凭「逐风者」取得先攻。" % original_name
	battle.log = [note]
	state.lastEvents = [
		{"id": 126, "type": "battleStarted"},
		{"id": 127, "type": "initiativeGranted", "firstAttacker": "a", "note": note},
	]
	_broadcast()
	main._process(0.71)
	check.call(panel.initiative.visible and panel.initiative.text.contains("逐风者")
		and a.attack_ring_visible and not b.attack_ring_visible and not a._dice_stack.visible and not b._dice_stack.visible,
		"逐风者开场直接亮起先手金圈，不展示先攻骰")
	main._skip_playback()
	check.call(panel.log_text.text.count(note) == 1, "跳过动画后只记录一次逐风者先手")
	main.set_process(was_processing)


func _all_full_size(rail: Container) -> bool:
	return rail.get_children().all(func(card: ScrollCardNode) -> bool:
		return card.size == Vector2(72, 92) and card.face.size == Vector2(72, 92))


func _press_space() -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_SPACE
		key.pressed = down
		main.get_viewport().push_input(key, true)
