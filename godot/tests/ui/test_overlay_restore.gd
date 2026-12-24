extends "res://tests/support/map_phase_case.gd"

const OutcomeView = preload("res://scripts/client/ui/overlays/outcome_view.gd")
const Dock = preload("res://scripts/client/ui/overlays/dock_state.gd")


func run() -> void:
	_test_dock_permissions()
	_test_outcomes()
	_test_phases()
	_test_unknown_phase()
	_test_request_lock()
	await _test_tile_restore()
	await _test_restore_input()
	main.get_node("/root/GameClient").room_closed.emit("已关闭")


func _test_dock_permissions() -> void:
	var view := state.duplicate(true)
	view.phase = {"kind": "springRoll"}
	view.activePlayerId = A
	view.landingPlayerId = B
	check.call(Dock.new(view, B, false).can_roll and not Dock.new(view, A, false).can_roll
		and not Dock.new(view, B, true).can_roll, "泉水由落点席掷骰，演出期间不可操作")
	view.phase = {"kind": "scrollTargetChoice", "choice": {"playerId": A, "candidateIds": [B, A]}}
	var before := view.duplicate(true)
	var mine := Dock.new(view, A, false)
	var other := Dock.new(view, B, false)
	check.call(mine.actions == [{"type": "chooseScrollTarget", "targetId": B}, {"type": "chooseScrollTarget", "targetId": A}]
		and mine.labels == [view.players[B].name, "自己"] and other.actions.is_empty() and other.labels.is_empty(),
		"按候选顺序生成本席操作，旁观不提供目标")
	check.call(mine.key == other.key and view == before, "待办身份与本席权限分开，派生选择不改快照")


func _test_outcomes() -> void:
	var phases := _phase_fixtures()
	var view := {"phase":phases.pvpPenalty, "turn":7}
	var penalty := OutcomeView.new(view, A, false)
	check.call(penalty.key == ["pvpPenalty", 7, B, A, A] and penalty.mine and not penalty.reward_layout,
		"相遇战代价按胜方、败方和本席区分")
	view.phase.penalty.waived = true
	check.call(OutcomeView.new(view, A, false).key.is_empty(), "免除代价没有待办")
	view.phase = phases.pveReward
	view.phase.notice.revealAfterEventId = 17
	var reward := OutcomeView.new(view, B, false)
	check.call(reward.key == ["pveReward", 7, A, "山匪", 17, B] and not reward.mine and reward.reward_layout
		and is_same(reward.decision, view.phase.notice), "奖励直接引用本次通知，不复制造成两份进度")
	var transfer := {"type":"scrollTransferred", "toId":A, "kind":"guard"}
	check.call(OutcomeView.pickup_resource(view, B, transfer).is_empty(), "非公开交付不在旁观席亮牌")
	transfer.publicSource = "plunder"
	check.call(OutcomeView.pickup_resource(view, B, transfer) == "scroll", "公开搜刮沿用转移事件")
	transfer.reason = "trade"
	check.call(OutcomeView.pickup_resource(view, B, transfer).is_empty(), "交易交付不重复弹出拾取")


func _test_phases() -> void:
	var phases := _phase_fixtures()
	check.call(phases.size() == 28 and phases.size() == main.router.PHASE_GUIDANCE.size(), "all 28 distinct GamePhase fixtures")
	for kind: String in phases:
		state.phase = phases[kind]
		_broadcast()
		var label: String = main.router.PHASE_GUIDANCE.get(kind, "")
		check.call(not label.is_empty() and label != kind and main.router.guidance.text == label
			and not label.contains("仅展示") and not label.contains(kind), "explicit guidance: " + kind)
		if kind == "waitingForPlayers":
			check.call(not main.overlay_host.visible and not main.router.movement_die.visible and not main.router.end_turn.visible,
				"等待回座时没有可提交的操作")
			continue
		if kind in ["awaitingRoll", "springRoll", "turnComplete", "encounterChoice", "encounterDecision", "scrollTargetChoice"]:
			var action_visible: bool = (main.router.movement_die.is_visible_in_tree() or main.router.end_turn.is_visible_in_tree()
				or main.router.choices.is_visible_in_tree())
			check.call(action_visible and not main.overlay_host.visible and not main.router.restore.visible, "dock owns actions: " + kind)
			continue
		var modals: Array = main.overlay_host.get_children().filter(func(node: Control) -> bool: return (node is PanelContainer or node == main.battle_panel) and node.is_visible_in_tree())
		if kind == "pveReward":
			check.call(main.board.is_visible_in_tree() and not main.battle_panel.visible and main.outcome_overlay.is_visible_in_tree(), "PvE rewards open above the board")
		check.call(modals.size() == 1, "one phase modal: " + kind)
		if modals.size() == 1:
			if kind == "battle":
				check.call(modals[0] == main.battle_panel and not main.router.restore.visible, "battle owns the full screen")
			else:
				check.call(modals[0].minimize.visible == (kind != "gameOver"), "minimize policy: " + kind)
	state.phase = phases.battle
	_broadcast()
	state.lastEvents = [{"id": main.playback.queue.watermark() + 1, "type": "battleEnded", "battleKind": "pvp", "winnerSide": "a", "outcome": "pvpDecided"}]
	state.phase = phases.mapEventNotice
	_broadcast()
	check.call(main.battle_panel.visible and not event.visible, "lingering battle keeps event hidden")
	main._skip_playback()
	check.call(event.is_visible_in_tree(), "event revealed after battle")
	state.lastEvents = []


func _test_unknown_phase() -> void:
	state.phase = {"kind":"futurePhase"}
	for viewer: String in [A, B]:
		if viewer == B:
			state.phase.movementRollBlocked = true
		_broadcast(viewer)
		var router: PhaseOverlayRouter = main.router
		check.call(router.guidance.is_visible_in_tree() and router.guidance.text == "当前阶段暂不可操作"
			and router.guidance.tooltip_text.is_empty() and not router.guidance.accessibility_name.contains("futurePhase")
			and not router.choices.visible and not router.restore.visible and not router.movement_die.visible
			and not router.end_turn.visible and not router.tile_actions.visible, "未知阶段只显示中文，不沿用旧操作 " + viewer)
	state.lastEvents = [{"id":main.playback.queue.watermark() + 1, "type":"turnStarted", "playerId":A}]
	_broadcast()
	check.call(main.router.guidance.text == "交接回合", "未知阶段也保留当前已公开的演出提示")
	main._skip_playback()
	check.call(main.router.guidance.text == "当前阶段暂不可操作", "演出结束重新显示中文等待提示")
	state.lastEvents = []


func _test_request_lock() -> void:
	state.phase = _notice()
	_broadcast()
	var before := state.duplicate(true)
	var key := event.phase_key.duplicate(true)
	var confirm: Button = event.options.buttons.ack
	for pending in [true, true, false]:
		main.overlay_host.set_request_pending(main._current_room, pending)
		check.call(event.phase_key == key and event.options.buttons.ack == confirm and confirm.disabled == pending,
			"事件请求锁变化只更新当前入口，复用待办与按钮")
		if pending:
			_locked(confirm)
	_press(confirm, {"type": "acknowledgeMapEvent"})
	check.call(state == before, "请求锁与按钮派发不改写收到的状态")
	actions.clear()


func _test_tile_restore() -> void:
	var phases := _phase_fixtures()
	var panel: PanelContainer = main.shop_casino_overlay
	var restore: Button = main.router.restore
	for kind: String in ["shop", "casino"]:
		hero.position = phases[kind][kind].tileIndex
		state.phase = phases[kind]
		_broadcast()
		await _click(panel.minimize)
		main.board.region_tabs.get_child(0).pressed.emit()
		await main.get_tree().process_frame
		check.call(restore.is_visible_in_tree() and restore.get_global_rect().get_center().x == main.board.size.x * 0.5
			and restore.global_position.y > main.board.summary.get_global_rect().end.y,
			"收起后可从格名下方恢复 " + kind)
		await _click(main.board_controls.journal)
		await main.get_tree().process_frame
		restore.grab_focus()
		_broadcast()
		check.call(restore.has_focus() and main.roster.journal.visible and not restore.get_global_rect().intersects(
			main.roster.journal.get_global_rect()), "阅读手记时重复广播保留恢复按钮焦点 " + kind)
		await _click(main.board_controls.journal)
		await _click(restore)
		check.call(panel.is_visible_in_tree() and not restore.visible, "中央恢复按钮只返回当前功能格 " + kind)


func _test_restore_input() -> void:
	state.phase = _notice()
	_broadcast()
	await _click(event.minimize)
	check.call(not main.overlay_host.visible and main.router.restore.is_visible_in_tree()
		and main.router.restore.text == "查看事件结果", "minimize releases board and shows restore")
	_broadcast()
	check.call(not event.visible, "unchanged broadcast preserves minimized decision")
	await _click(main.router.restore)
	check.call(event.is_visible_in_tree() and not main.router.restore.visible, "dock pointer restores decision")
	var before := state.duplicate(true)
	for i in 2:
		Pointer.key(main.get_viewport(), KEY_ENTER)
		await _settle_layout()
		check.call(main.router.restore.has_focus() and not event.visible, "键盘收起后可直接返回")
		Pointer.key(main.get_viewport(), KEY_ENTER)
		await _settle_layout()
		check.call(event.minimize.has_focus() and event.is_visible_in_tree() and state == before and actions.is_empty(),
			"连续键盘收起与恢复只切换同一待办，不代为结算")
	await _click(event.minimize)
	await _click(main.roster._cards[A])
	await _click(main.roster.info_card)
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.restore.is_visible_in_tree() and inspect_ui.close_button.is_visible_in_tree()
		and inspect_ui.find_children("*", "Button", true, false).all(func(b: Button) -> bool: return b.text != "暂时隐藏"), "released player card opens inspect with restore and no second minimize")
	await _click(inspect_ui.restore)
	check.call(event.is_visible_in_tree() and not inspect_ui.visible and not main.router.restore.visible, "real click restores directly from detail")
	await _click(event.minimize)
	main.board.region_tabs.get_child(0).pressed.emit()
	await _click(main.board._tile_buttons[0])
	var rule: String = Catalog.rule_term_info("damage").rule
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.title.text == "山匪头目" and inspect_ui.get_node("%Context").text.contains("山脚"), "board boss opens displayed region")
	var intel := _labels(inspect_ui.get_node("%IntelFrame"))
	check.call(inspect_ui._stats.info.attackSides == 6 and inspect_ui._stats.info.defenseSides == 6 and inspect_ui._stats.info.maxHp == 32
		and intel.contains("重斧") and intel.contains(rule)
		and intel.find("挑战条件") < intel.find("特殊能力") and intel.contains("山脚环数")
		and intel.contains("战败后恢复至生命上限的 50%（向上取整），返回本阶段营地。") and intel.contains("钥匙"), "boss stats, ability rules, requirements and defeat rules")
	await _click(inspect_ui.close_button)
	main.board.region_tabs.get_child(1).pressed.emit()
	await _click(main.board._tile_buttons[0])
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.title.text == "霜牙巨兽" and inspect_ui.get_node("%Context").text.contains("山腰"),
		"clicking the gate in another region opens that region's boss intel")
	check.call(inspect_ui._stats.info.maxHp == 60 and inspect_ui._stats.thresholds == [30], "霜牙巨兽显示 60 点生命并标出半血位置")
	await _click(inspect_ui.close_button)
	main.board.region_tabs.get_child(2).pressed.emit()
	await _click(main.board._tile_buttons[0])
	check.call(inspect_ui.portrait.size == Vector2(240, 208), "summit gate opens the full dragon at 2x")
	intel = _labels(inspect_ui.get_node("%IntelFrame"))
	check.call(inspect_ui.title.text == "峰顶巨龙" and inspect_ui._stats.info.maxHp == 90 and inspect_ui._stats.info.defenseSides == 8
		and intel.contains("首位登顶者夺冠"), "selected summit tab uses its boss dice and victory condition")
	await _test_enemy_sizes("dragon")
	state.phase.notice.kind = "coinRain"
	_broadcast()
	check.call(event.is_visible_in_tree() and not inspect_ui.visible and not main.router.restore.visible, "new instance of same phase preempts inspection")
	event.minimize.pressed.emit()
	code = "MTHRD"
	_broadcast()
	check.call(event.visible and not main.router.restore.visible, "same decision in new room opens")
	event.minimize.pressed.emit()
	main._on_leave_room()
	_broadcast()
	check.call(event.visible and not main.router.restore.visible, "leave and rejoin clears minimized key")
	event.minimize.pressed.emit()
	main.get_node("/root/GameClient").room_closed.emit("已关闭")
	_broadcast()
	check.call(event.visible and not main.router.restore.visible, "closed room clears minimized key")
