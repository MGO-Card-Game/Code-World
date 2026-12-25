extends "res://tests/support/client_scene_case.gd"

## 实机输入和布局检查。用本机房主准备手牌与对手，再走正常的选择、结算和按席位回包。
const PanelUI = preload("res://scripts/client/ui/battle/battle_panel.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Round = preload("res://scripts/shared/rules/battle_round.gd")
const A := "player1"
const B := "player2"
const HAND := ["might", "fate", "heavyStrike", "battlefieldMedicine", "frenzy", "firstAidBandage", "lightStrike", "crackedDieFaceLock",
	"might", "fate", "frenzy", "heavyStrike", "might", "guard", "steadfast", "thickArmor"]

var panel: PanelUI


func _init(check_fn: Callable, scene: Node, game_client: Client) -> void:
	super(check_fn, scene, game_client)
	panel = main.battle_panel
	label_size = true


func run() -> void:
	var old_size := window.size
	var old_mode := window.content_scale_mode
	var playing := main.is_processing()
	main.set_process(false)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = canvas
		await _settle()
		await _test_choices(str(canvas))
		await _test_retreat(str(canvas))
		if canvas.x == 960:
			await _test_damage()
		await _test_boss("frostFang", str(canvas))
		await _test_boss("dragon", str(canvas))
	window.size = old_size
	window.content_scale_mode = old_mode
	main.set_process(playing)
	await _settle()


func _start(opponent: String, deal := false, wounded := false) -> void:
	client.start_local_game(1)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	state.lastEvents = []
	state.turn = 39
	if wounded:
		state.players[A].position = 64
		state.players[A].hp = 7
	if deal:
		for player: Dictionary in state.players.values():
			player.scrolls.clear()
			for index in HAND.size():
				player.scrolls.append({"instanceId": "%s-card-%d" % [player.id, index], "kind": HAND[index]})
	var kind := "pvp" if opponent == B else "boss"
	check.call(Pve.start_battle(state, state.players[A], kind, opponent, game._data), "准备战斗 " + opponent)
	client._publish_local_room()
	await _settle()


func _test_choices(resolution: String) -> void:
	await _start(B, true)
	var attacker: String = client.room.seat
	var defender := B if attacker == A else A
	var intro := panel.opening
	check.call(intro.is_visible_in_tree() and intro.name_a.position.x < intro.versus.position.x and intro.versus.position.x < intro.name_b.position.x
		and not main.overlay_host.has_node("DebugSeat") and not panel.confirm.visible and not panel.hand.visible
		and not panel.minimize.visible, "同屏对战开场隐藏席位行、观战按钮与未公开的出牌时机 " + resolution)
	main._process(0.3)
	await _shot("versus")
	main._process(0.45)
	check.call(not intro.visible and not panel.side_a.attack_ring_visible and not panel.side_b.attack_ring_visible and panel.initiative.visible,
		"先攻骰落定前没有金圈 " + resolution)
	main._process(0.35)
	await _settle()
	check.call(panel.side_a.attack_ring_visible == (attacker == A) and panel.side_b.attack_ring_visible == (attacker == B), "只标记先攻方 " + resolution)
	await _shot("pvp-initiative")
	main._process(1.5)
	await _settle()
	var hand := panel.hand
	var action := panel.confirm
	check.call(not panel.retreat.visible, "PvP 隐藏撤退 " + resolution)
	var area := action.get_global_rect()
	var icon := action.icon
	var action_row: Array[Control] = [main.playback_speed, main.game_menu, panel.log_button]
	var tools_ok := true
	for tool in action_row:
		tools_ok = tools_ok and tool.is_visible_in_tree() and tool.icon != null and tool.size.y == 32 and tool.global_position.y == 12
		tools_ok = tools_ok and not tool.accessibility_name.is_empty() and not tool.tooltip_text.is_empty()
		for neighbor in action_row:
			if neighbor != tool:
				tools_ok = tools_ok and not tool.get_global_rect().intersects(neighbor.get_global_rect())
	check.call(tools_ok and not panel.has_node("Stage/Round") and panel.log_text.text.begins_with("第 1 轮\n")
		and main.game_panel.visible and not main.overlay_host.has_node("DebugSeat"),
		"棋盘第 39 回合不影响战斗日志从第 1 轮开始，场上无回合牌，右上按钮对齐且可读屏 " + resolution)
	var badge: Label = main.speed_badge
	var speed: Button = main.playback_speed
	Pointer.click_at(window, badge.get_global_rect().get_center())
	check.call(badge.is_visible_in_tree() and badge.text == "2×" and speed.get_global_rect().encloses(badge.get_global_rect())
		and badge.get_rect().get_center().y == speed.size.y * 0.5
		and badge.position.x == speed.get_theme_stylebox("pressed").get_margin(SIDE_LEFT) + speed.icon.get_width()
		and not panel.log_button.button_pressed, "倍率文字紧邻双箭头居中，点击文字切换倍速 " + resolution)
	Pointer.click_button(speed)
	check.call(action.is_visible_in_tree() and action.text.is_empty() and area.size == Vector2(76, 76) and icon != null
		and action.accessibility_name == "直接掷骰" and not panel.count_badge.visible, "直接掷骰的固定方形按钮 " + resolution)
	check.call(hand.next.is_visible_in_tree() and not area.intersects(hand.get_global_rect()) and panel.get_global_rect().encloses(area),
		"多页手牌及翻页箭头避开右下操作 " + resolution)
	if hand.get_child_count() <= 8:
		main._on_leave_room()
		return
	var first: Button = hand.get_child(0)
	var third: Button = hand.get_child(2)
	var ninth: Button = hand.get_child(8)
	action.grab_focus()
	check.call(panel.journal_note.text.contains("直接掷骰"), "聚焦时显示掷骰说明 " + resolution)
	Pointer.click_button(first)
	Pointer.click_button(third)
	third.release_focus()
	Pointer.hover_at(window, Vector2(4, 4))
	await _settle()
	check.call(first.button_pressed and third.button_pressed and action.icon != icon and panel.count_badge.text == "2" and panel.count_badge.visible
		and action.get_global_rect() == area and action.tooltip_text.contains("2 张"), "两张牌共用卷轴叠骰子图标，角标对齐 " + resolution)
	await _shot("cards")
	Pointer.click_button(third)
	Pointer.click_button(first)
	check.call(action.icon == icon and not panel.count_badge.visible and action.get_global_rect() == area, "全部取消后恢复骰子图标 " + resolution)
	Pointer.click_button(first)
	Pointer.click_button(hand.next)
	await _settle()
	Pointer.click_button(ninth)
	check.call(hand.page == 1 and panel.count_badge.text == "2" and panel.count_badge.is_visible_in_tree()
		and action.get_global_rect() == area and not area.intersects(hand.next.get_global_rect()), "跨页选牌区域与提交位置保持不变 " + resolution)
	Pointer.click_button(panel.log_button)
	await _settle()
	var journal := panel.get_node("%Journal") as Control
	check.call(journal.visible and panel.log_text.text.contains("先攻") and not panel.log_preview.visible
		and not journal.get_global_rect().intersects(hand.get_global_rect()) and not area.intersects(journal.get_global_rect()),
		"展开记录不挡操作区 " + resolution)
	await _shot("cards-journal")
	_key(KEY_ESCAPE)
	check.call(not journal.visible and not main.local_menu.visible and hand.page == 1 and action.get_global_rect() == area,
		"Esc 先收起记录，原选牌和页码保留 " + resolution)
	Pointer.click_button(action)
	await _settle()
	var recipient: String = client.room.state.players[defender].name
	var previous: String = "choiceA" if attacker == A else "choiceB"
	check.call(client.room.seat == defender and client.room.state.phase.battle[previous] == {"status": "submitted"}
		and panel._selected.is_empty() and not panel.count_badge.visible and not main.overlay_host.has_node("DebugSeat") and hand.page == 0,
		"提交一次后按席位隐藏攻方选择 " + resolution)
	check.call(panel.journal_note.is_visible_in_tree() and not action.has_focus() and panel.journal_note.text == "请%s接手 · 防守" % recipient
		and panel.journal_note.get_global_rect().end.y <= hand.global_position.y and not panel.log_text.text.contains("力量卷轴"),
		"交接只在底部提示防守方，战斗记录不泄露选牌 " + resolution)
	await _shot("handoff")
	panel._process(panel.HANDOFF_SECONDS)
	client._publish_local_room()
	check.call(not panel.journal_note.text.contains("接手") and panel.journal_note.text == "对方已提交", "重复广播不重播交接 " + resolution)
	Pointer.click_button(action)
	main._process(12.0)
	await _settle()
	check.call(panel.log_text.text.begins_with("第 2 轮\n第 1 轮\n") and panel.log_preview.visible and panel.log_preview.text.contains("生命")
		and not panel.log_preview.text.contains("\n") and panel.log_text.text.contains("攻击总值") and panel.log_text.text.contains("防御总值")
		and panel.log_text.text.contains("骰点总值") and not panel.log_text.text.contains("基础 "), "正常提交后仅预览最近结算 " + resolution)
	await _test_scrolling(resolution)
	main._on_leave_room()
	await _settle()


func _test_retreat(resolution: String) -> void:
	await _start("dragon", true, true)
	main._skip_playback()
	await _settle()
	check.call(panel.retreat.is_visible_in_tree() and not panel.retreat.disabled
		and not panel.retreat.get_global_rect().intersects(panel.hand.get_global_rect()), "首领战首轮可撤退，不遮挡手牌 " + resolution)
	Pointer.click_button(panel.hand.get_child(0))
	var draft := panel._selected.duplicate()
	var cards: Array = client.room.state.players[A].scrolls.duplicate(true)
	Pointer.click_button(panel.retreat)
	await _settle()
	check.call(panel.retreat_review.is_visible_in_tree() and not panel.confirm.is_visible_in_tree()
		and panel.get_node("%KeepFighting").has_focus() and panel.get_node("%RetreatNote").text.contains("留在原格，生命保持 7/20"),
		"撤退提示原格与当前生命，默认聚焦继续战斗 " + resolution)
	await _shot("retreat")
	_key(KEY_ESCAPE)
	await _settle()
	check.call(not panel.retreat_review.visible and draft.size() == 1 and draft == panel._selected
		and panel.hand.get_child(0).button_pressed, "取消撤退保留选牌 " + resolution)
	Pointer.click_button(panel.retreat)
	await _settle()
	Pointer.click_button(panel.get_node("%ConfirmRetreat"))
	main._process(0.05)
	check.call(panel.duel.text == "主动撤退" and panel.log_text.text.contains("主动撤退"),
		"主动撤退使用独立的战斗提示与记录 " + resolution)
	main._skip_playback()
	await _settle()
	check.call(client.room.state.phase.kind == "turnComplete" and client.room.state.players[A].hp == 7
		and client.room.state.players[A].position == 64
		and client.room.state.players[A].scrolls == cards and not panel.is_visible_in_tree(),
		"确认后原地保持 7 点生命，不消费预选手牌 " + resolution)
	main._on_leave_room()
	await _settle()


func _test_scrolling(resolution: String) -> void:
	var prior := panel.log_preview.text
	var battle: Dictionary = client._local_host._game._state.phase.battle
	for index in 44:
		battle.log.append("记录 %d · 此前结算的装备效果" % (index + 1))
	client._publish_local_room()
	panel.log_button.grab_focus()
	var tip := panel.get_node("%ToolHint") as Label
	check.call(tip.is_visible_in_tree() and tip.text.contains("战斗记录") and panel.log_button.accessibility_name == "战斗记录",
		"键盘聚焦卷轴图标时提示战斗记录 " + resolution)
	_key(KEY_ENTER)
	await _settle()
	var scroll := panel.get_node("%LogScroll") as ScrollContainer
	var journal := panel.get_node("%Journal") as Control
	check.call(scroll.is_visible_in_tree() and scroll.scroll_vertical == 0 and journal.get_global_rect().end.y < panel.hand.global_position.y
		and not panel.log_preview.visible and panel.log_text.text.contains("记录 44"), "长记录限制在战场内部 " + resolution)
	_key(KEY_PAGEDOWN)
	check.call(scroll.scroll_vertical > 0, "键盘向后翻战斗记录 " + resolution)
	_key(KEY_PAGEUP)
	check.call(scroll.scroll_vertical == 0, "键盘回到最新结算 " + resolution)
	Pointer.click_at(window, Vector2(16, 64))
	check.call(not journal.visible and panel.log_preview.visible and panel.log_preview.text == prior,
		"点外部收回战斗记录，恢复单条预览 " + resolution)


func _test_damage() -> void:
	var sound = main.audio.event_audio
	var streams := {&"guard":sound.GUARD, &"absorb":sound.ABSORB, &"impact":sound.IMPACT}
	# 固定攻防骰并运行真实的修正、装备效果及伤害结算。低生命上限用于验证保留 1 点生命的边界。
	var cases := [
		[2, 6, "", 20, "防御成功", "格挡", "攻击总值 2 对 防御总值 6 · 伤害 0", "", "block"],
		[6, 6, "", 20, "防御成功", "格挡", "攻击总值 6 对 防御总值 6 · 伤害 0", "", "tie"],
		[8, 6, "stoneheartArmor", 20, "伤害抵消", "0", "攻击总值 8 对 防御总值 6 · 实际伤害 0", "本次伤害减少 3", "cancelled"],
		[3, 6, "blackIronGreatsword", 20, "命中", "−2", "攻击总值 3 对 防御总值 6 · 实际伤害 2", "本次伤害 +2", "bonus"],
		[8, 2, "waningMoonCuirass", 20, "命中", "−3", "攻击总值 8 对 防御总值 2 · 实际伤害 3", "伤害减半至 3", "reduced"],
		[8, 2, "undyingKingPlate", 2, "命中", "−1", "生命 2 → 1", "保留 1 点生命", "survive"],
	]
	for sample: Array in cases:
		await _start(B)
		main._skip_playback()
		var game := client._local_host._game
		var state := game._state
		var battle: Dictionary = state.phase.battle
		var target := "b" if battle.attacker == "a" else "a"
		var defender: Dictionary = state.players[battle[target + "PlayerId"]]
		battle["hp" + target.to_upper()] = sample[3]
		defender.maxHp = sample[3]
		if sample[2] != "":
			var equipped: Dictionary = state.players[battle[battle.attacker + "PlayerId"]] if sample[2] == "blackIronGreatsword" else defender
			equipped.equipment = [{"kind": sample[2], "instanceId": "test-item"}]
		var combat := Round.new(state, game._data)
		var offense := {"fixedRollDice": 1, "fixedRollValue": 2, "flatBonus": int(sample[0]) - 2 - combat._stat(battle.attacker, "attack")}
		var face := 1 if sample[2] == "stoneheartArmor" else 2
		var guard := {"fixedRollDice": 1, "fixedRollValue": face, "flatBonus": int(sample[1]) - face - combat._stat(target, "defense")}
		state.lastEvents = []
		check.call(combat.resolve(offense, guard), "装备与骰子完成实际结算 " + sample[8])
		client._publish_local_room()
		for i in 12:
			if not main.playback.is_playing() or main.playback.queue.current_event().type == "battleDamage":
				break
			main._process(main.playback.queue.remaining_ms() / 1000.0)
		main._process(0.13)
		await _settle()
		var fighter := panel.side_a if target == "a" else panel.side_b
		check.call(panel.duel.text == sample[4] and fighter.change.text == sample[5] and panel.log_preview.text.contains(sample[6])
			and panel.log_text.text.count(sample[6]) == 1 and not panel.log_text.text.contains("暴击"),
			"中央、飘字和明细一致 " + sample[8] + "  " + panel.log_preview.text)
		var cue: StringName = {"block":&"guard", "tie":&"guard", "cancelled":&"absorb"}.get(sample[8], &"impact")
		check.call(fighter.impact.is_visible_in_tree() and fighter.impact.kind == cue
			and (fighter.impact.strength > 0) == (cue == &"impact"), "视觉与实际裁决一致 " + sample[8])
		check.call(_cue_matches(panel.journal.hit.id, cue, streams[cue]),
			"实际声部与当次战报的格挡、抵消或正伤一致 " + sample[8])
		await _shot(sample[8])
		main._process(3.0)
		if sample[7] != "":
			check.call(panel.log_text.text.contains(sample[7]), "记录保留装备说明 " + sample[8])
		main._on_leave_room()
	var unknown := panel.Journal.damage_result({"targetSide": "b", "amount": 0, "hpBefore": 10, "hpAfter": 10}, {}, {})
	check.call(unknown.verdict == "未受伤害" and unknown.floating == "0", "无攻防依据时不猜测伤害来源")


func _test_boss(enemy: String, resolution: String) -> void:
	await _start(enemy, true)
	main._process(0.35)
	await _settle()
	var top := panel.opening.name_b.get_global_rect()
	var bottom := panel.opening.name_a.get_global_rect()
	var vs := panel.opening.versus.get_global_rect()
	var vertical := enemy == "frostFang"
	var names_fit := top.end.y < vs.position.y and vs.end.y < bottom.position.y if vertical else bottom.end.x < vs.position.x and vs.end.x < top.position.x
	check.call(panel.opening.visible and names_fit and (not top.intersects(panel.side_b.inspect_button.get_global_rect()) if vertical
		else not bottom.intersects(panel.side_a.portrait.get_global_rect())), "入场名与首领站位一致 " + enemy + resolution)
	await _shot(enemy + "-opening")
	main._process(0.76)
	await _settle()
	var upper := panel.side_b._dice_stack.get_global_rect()
	var lower := panel.side_a._dice_stack.get_global_rect()
	var hint := panel.initiative.get_global_rect()
	var aligned := upper.end.y < hint.position.y and hint.end.y < lower.position.y and upper.get_center().x == lower.get_center().x
	if not vertical:
		aligned = lower.end.x < upper.position.x and lower.get_center().y == upper.get_center().y and hint.end.y < upper.position.y
	check.call(panel.initiative.visible and aligned and panel.opening.get_global_rect().encloses(lower),
		"首领先攻骰与提示各自可读 " + enemy + resolution)
	await _shot(enemy + "-initiative")
	main._process(2.0)
	await _settle()
	check.call(panel.log_text.text.begins_with("第 1 轮\n") and panel.hand.is_visible_in_tree()
		and not panel.hand.get_global_rect().intersects(panel.side_a._hud.get_global_rect()), "首领战日志标明回合，手牌和血量互不遮挡 " + enemy + resolution)
	await _shot(enemy + "-hand")
	main._on_leave_room()
	await _settle()
