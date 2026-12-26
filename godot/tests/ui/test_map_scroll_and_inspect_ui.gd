extends "res://tests/support/map_phase_case.gd"

const InspectCombat = preload("res://scripts/client/ui/inspect/inspect_combat.gd")


func run() -> void:
	await _test_resources()
	await _test_combatant_profiles()
	await _test_enemy_readouts()


func _open_hand(id: String) -> void:
	actions.clear()
	var button: Button = main.roster._buttons[id]
	check.call(button.is_visible_in_tree() and not button.disabled, "hand entry available: " + id)
	button.pressed.emit()
	check.call(inspect_ui.is_visible_in_tree() and actions.is_empty(), "inspect without dispatch: " + id)


func _test_movement_cards() -> void:
	var board = main.board
	var picker = board.movement_picker
	var hand = main.roster._buttons
	for kind: String in ["somersault", "leapForward", "townPortal", "retrace", "withinReach"]:
		var use := MapUse.new("fixed", Catalog.scroll_info(kind))
		var expected := {"type":"useMapScroll", "instanceId":"fixed"}
		if kind == "withinReach":
			expected.distance = 1
		check.call(use.mode == MapUse.Mode.DIRECT and use.action == expected, "固定落点直接使用 " + kind)
	for kind: String in ["remoteDice", "shortRangeTeleportCharm", "anywhereDoor"]:
		check.call(MapUse.new("pick", Catalog.scroll_info(kind)).mode == MapUse.Mode.PICK_TILE, "可选落点走棋盘 " + kind)
	var short_id := "shortRangeTeleportCharm"
	actions.clear()
	board.cycle_region(1)
	board.camera.zoom_at(2, Vector2(200, 160))
	await _click(hand[short_id])
	check.call(picker.visible and not main.overlay_host.visible and actions.is_empty()
		and not main.router.movement_die.visible and not board.is_preview() and board.camera.zoom == 1,
		"从预览或放大视图点传送牌，回到自己所在的环路选点")
	check.call(picker.targets.keys() == [63, 32, 33] and board._tile_buttons[2].disabled and not board._tile_buttons[0].disabled,
		"短程传送仅高亮前方三格，越过本层末端后从本层起点继续")
	await _click(board._tile_buttons[2])
	_broadcast()
	check.call(actions.is_empty() and picker.visible and hand[short_id]._selection_outline.visible, "点不可达格不出牌，重复快照保留选择")
	await _click(board._tile_buttons[0])
	check.call(actions == [{"type":"useMapScroll", "instanceId":short_id, "distance":2}] and not picker.visible
		and not inspect_ui.visible and main.router.movement_die.visible, "门格作为落点只派发一次相对距离，不打开首领情报")
	actions.clear()
	await _click(hand.anywhereDoor)
	check.call(picker.targets.size() == 32 and picker.targets.has(62) and not picker.targets.has(64), "任意门限本层，允许原地落点")
	await _click(board._tile_buttons[13])
	check.call(actions == [{"type":"useMapScroll", "instanceId":"anywhereDoor", "targetPosition":45}],
		"从手牌直接点路点提交绝对格号")
	actions.clear()
	main.overlay_host.open_resources(A, "anywhereDoor")
	await _click(inspect_ui.use_card)
	check.call(not inspect_ui.visible and picker.visible and actions.is_empty(), "档案内点地图选点直接回到棋盘")
	await _click(picker.cancel)
	check.call(not picker.visible and actions.is_empty() and not main.board_controls.region_title.disabled, "取消选点不出牌并恢复地图工具")
	for key_cancel in [true, false]:
		await _click(hand[short_id])
		var cancel: InputEvent
		if key_cancel:
			var esc := InputEventKey.new()
			esc.keycode = KEY_ESCAPE
			esc.pressed = true
			cancel = esc
		else:
			var right := InputEventMouseButton.new()
			right.button_index = MOUSE_BUTTON_RIGHT
			right.pressed = true
			cancel = right
		main.get_viewport().push_input(cancel, true)
		cancel.pressed = false
		main.get_viewport().push_input(cancel, true)
		check.call(not picker.visible and actions.is_empty() and not hand[short_id]._selection_outline.visible,
			"Esc 和右键均可取消选点并清除金框")
	await _click(hand.anywhereDoor)
	state.activePlayerId = B
	_broadcast()
	check.call(not picker.visible and actions.is_empty(), "回合变更自动取消旧选择")
	state.activePlayerId = A
	hero.scrolls.append({"instanceId":"reach", "kind":"withinReach"})
	state.viewerPlayableScrollIds.map.append("reach")
	_broadcast()
	await _click(hand.reach)
	var one_step := {"type":"useMapScroll", "instanceId":"reach", "distance":1}
	check.call(actions == [one_step] and not picker.visible and not inspect_ui.visible and hand.reach.accessibility_description.ends_with("立即使用"),
		"触手可得点牌直接前进一格")
	main.overlay_host.open_resources(A, "reach")
	check.call(inspect_ui.use_card.text == "立即使用", "档案内触手可得使用同一操作分类")
	_press(inspect_ui.use_card, one_step)
	check.call(not picker.visible and not inspect_ui.visible, "档案中使用固定移动牌后直接回到棋盘")
	hero.scrolls.pop_back()
	state.viewerPlayableScrollIds.map.erase("reach")
	_broadcast()
	actions.clear()
	await _click(hand[short_id])
	var next: Button = board._tile_buttons[31]
	next.grab_focus()
	_broadcast()
	check.call(next.has_focus(), "重复房间快照保留键盘选点焦点")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	main.get_viewport().push_input(enter, true)
	enter.pressed = false
	main.get_viewport().push_input(enter, true)
	check.call(actions == [{"type":"useMapScroll", "instanceId":short_id, "distance":1}] and not picker.visible,
		"键盘确认短程传送一格")


func _test_chosen_movement() -> void:
	var board = main.board
	var picker = board.movement_picker
	var hand = main.roster._buttons
	var region: Dictionary = state.map.regions[1]
	var requirements: Array = region.requirements
	actions.clear()
	await _click(hand["s-2"])
	check.call(picker.visible and not inspect_ui.visible and actions.is_empty()
		and picker.targets.keys() == [63, 32] and board._tile_buttons[1].disabled, "已达标时灵活行动只亮到守关门，同一格保留最小点数")
	await _click(board._tile_buttons[0])
	check.call(actions == [{"type":"useMapScroll", "instanceId":"s-2", "distance":2}], "点守关门发送原始骰点")
	region.requirements = [{"type":"laps","target":2,"label":"山腰环数"}]
	_broadcast()
	var before: Dictionary = main._current_room.state.players[A].stageProgress.duplicate(true)
	actions.clear()
	main.overlay_host.open_resources(A, "s-2")
	await _click(inspect_ui.use_card)
	check.call(picker.targets.keys() == [63,32,33,34,35,36,37,38,39] and not main.overlay_host.visible,
		"未达标可继续前进，双骰仍按单颗 D9 的范围选点")
	_broadcast()
	await _click(board._tile_buttons[3])
	check.call(actions == [{"type":"useMapScroll", "instanceId":"s-2", "distance":5}], "跨环落点反推五点")
	check.call(main._current_room.state.players[A].stageProgress == before, "预览不会累加圈数")
	hero.blessings.append({"instanceId":"steady", "kind":"steadyAdvance"})
	state.playerDerived[A].movementSides = 4
	state.playerDerived[A].movementDiceCount = 1
	state.phase.movementChoice = {"minSteps":1, "maxSteps":4}
	_broadcast()
	actions.clear()
	await _click(hand["s-2"])
	check.call(picker.targets.keys() == [63,32,33,34] and picker.roll_choice.is_empty(),
		"持有步步为营时灵活行动按单骰 D4 走 1～4 步")
	await _click(board._tile_buttons[2])
	check.call(actions == [{"type":"useMapScroll", "instanceId":"s-2", "distance":4}], "卷轴按 D4 上限提交")
	actions.clear()
	var die: Button = main.router.movement_die
	check.call(main.router.spring_hint.is_visible_in_tree() and die.accessibility_name.contains("步步为营")
		and main.router.spring_hint.text.contains("1～4"), "步步为营在移动骰上方标明本次可选步数")
	await _click(die)
	check.call(picker.visible and not die.visible and actions.is_empty() and picker.targets.keys() == [63,32,33,34]
		and picker.targets[63].args.distance == 1 and picker.targets[34].args.distance == 4
		and picker._icon.is_visible_in_tree() and picker._icon.texture == Inspect.Sprites.reward_icon("steadyAdvance")
		and picker._title.text == "步步为营" and not hand["s-2"]._selection_outline.visible,
		"步步为营显示专属图标和四个落点，不掷骰也不选中手牌")
	await _click(picker.cancel)
	check.call(not picker.visible and die.visible and actions.is_empty(), "取消步步为营后仍能移动")
	await _click(die)
	_broadcast()
	await _click(board._tile_buttons[2])
	check.call(actions == [{"type":"rollMovement", "distance":4}] and not picker.visible
		and main._current_room.state.players[A].stageProgress == before, "重复快照保留选点，确认只提交一次移动步数")
	hero.stageProgress.mountainside.laps = 1
	_broadcast()
	actions.clear()
	await _click(die)
	check.call(picker.targets.keys() == [63,32] and picker.targets[32].args.distance == 2, "过门时刚好达标也会被截停")
	state.phase.movementChoice = {"minSteps":1, "maxSteps":1}
	_broadcast()
	check.call(not picker.visible and die.visible and actions.is_empty(), "步数范围变化时取消失效的步步为营选点")
	await _click(die)
	check.call(picker.targets.keys() == [63], "强制一步只亮起下一格")
	await _click(board._tile_buttons[31])
	check.call(actions == [{"type":"rollMovement", "distance":1}], "固定步数也消耗移动机会")
	# 通用选点器的跨圈测试。用模拟的长距离范围验证同一落点的多条路径。
	hero.blessings.pop_back()
	hero.position = 33
	hero.stageProgress.mountainside.laps = 0
	state.playerDerived[A].movementSides = 9
	state.playerDerived[A].movementDiceCount = 4
	state.phase.movementChoice = {"minSteps":4, "maxSteps":36}
	actions.clear()
	_broadcast()
	await _click(die)
	await _click(board._tile_buttons[5])
	check.call(actions.is_empty() and picker.routes.visible and picker.routes.get_child_count() == 2
		and picker.targets[37].routes == [4, 36], "跨整圈的同一落点先选择要走的步数")
	await _click(picker.routes.get_child(1))
	check.call(actions == [{"type":"rollMovement", "distance":36}] and not picker.visible, "允许选择绕行整圈的路线")
	hero.position = 62
	state.playerDerived[A].movementDiceCount = 2
	state.phase.erase("movementChoice")
	region.requirements = requirements
	_broadcast()


func _test_resources() -> void:
	var weakened := hero.merged({"equipment":[], "blessings":[], "baseAttack":5,
		"scrolls":[{"kind":"weakness", "instanceId":"weakness"}],
		"timedStatPenalties":[{"kind":"doomPossession", "attack":1, "defense":1, "remainingTurns":4}]}, true)
	var summary := InspectCombat.traveler(weakened, "attack", 3, [])
	check.call(summary.hint == "基础攻击 5 · 净修正 −2 → 攻击 3\n虚弱  攻击 −1\n厄运附体  攻击 −1（剩余 4 回合）\n常驻攻击骰 D6，临时效果在投骰时结算",
		"旅者档案区分持牌与暂时扣值，并保留负号和回合数")
	var wearer := hero.merged({"equipment": [{"instanceId":"suit", "kind":"slimeSuit"}]}, true)
	check.call(InspectCombat.traveler(wearer, "defense", wearer.baseDefense, []).die == "D4",
		"粘液服的档案防御骰显示 D4")
	wearer = hero.merged({"equipment":[{"kind":"luckySpear","instanceId":"spear"},
		{"kind":"blackSunShard","instanceId":"shard"}, {"kind":"softArmor","instanceId":"armor"}]}, true)
	var fixed := InspectCombat.traveler(wearer, "attack", wearer.baseAttack, [])
	check.call(fixed.die == "2D4" and fixed.spec == Vector2i(2, 4)
		and fixed.hint.contains("异点取高，同点总和 × 2") and not fixed.hint.contains("黑日碎片")
		and InspectCombat.traveler(wearer, "defense", wearer.baseDefense + 1, []).die == "D8",
		"档案标明普攻锁定和实际防御骰，不计入被覆盖的额外骰")
	wearer = hero.merged({"equipment":[{"instanceId":"boots", "kind":"headwindBoots"}], "blessings":[],
		"hp":20, "maxHp":20}, true)
	var duel := {"kind":"pvp", "bPlayerId":A, "hpB":10}
	var hit := {"type":"battleDamage", "targetSide":"b", "hpBefore":11, "hpAfter":10}
	var stats := InspectCombat.traveler(wearer, "attack", wearer.baseAttack, [], duel)
	check.call(stats.value == wearer.baseAttack + 2 and stats.hint.contains("逆风长靴")
		and InspectCombat.traveler(wearer, "attack", wearer.baseAttack, [hit], duel).value == wearer.baseAttack,
		"相遇战档案按已播到的战斗生命显示逆风长靴加攻")
	state.phase = {"kind": "awaitingRoll"}
	hero.position = 62
	hero.color = "#55bde8"
	state.playerDerived[A].attack = 13
	state.playerDerived[A].defense = 7
	state.playerDerived[A].movementDiceCount = 2
	state.playerDerived[A].movementSides = 9
	_broadcast()
	await _test_chosen_movement()
	await _test_movement_cards()
	_press(main.roster._buttons.gameMeat, {"type": "useMapScroll", "instanceId": "gameMeat"})
	main.roster._cards[A].pressed.emit()
	var bag := inspect_ui.inventory
	check.call(bag._order.slice(0, 6) == ["s-2", "shortRangeTeleportCharm", "anywhereDoor", "retrace", "gameMeat", "battlefieldMedicine"]
		and bag._order.map(func(id): return main.roster._buttons[id]) == main.roster.hand_list.get_children(),
		"地图档案和底栏顺序一致，先四张移动牌再两张回复牌")
	check.call(inspect_ui.get_node("%BlessingHeading").text.contains("1/2")
		and _labels(inspect_ui.get_node("%Blessings")).contains(Catalog.blessing_info("giantStrength").description)
		and inspect_ui.get_node("%Blessings").find_children("*", "TextureRect", true, false)[0].texture == Inspect.Sprites.reward_icon("giantStrength"),
		"blessing slots, unique icon and description")
	check.call(inspect_ui.get_node("%Blessings").get_child(0) is PanelContainer and _labels(inspect_ui.get_node("%Blessings")).contains("空赐福槽 · 1"), "blessing card and empty slot")
	check.call(inspect_ui._attack.text == "攻击 13" and inspect_ui._defense.text == "防御 7"
		and inspect_ui._attack.tooltip_text.contains("基础攻击 4") and inspect_ui._defense.tooltip_text.contains("基础防御 2")
		and inspect_ui._defense_die.text == "D7" and inspect_ui._defense_die.tooltip_text.contains("嗜血战甲")
		and inspect_ui._movement.text == "移动 2D9", "profile uses effective stats and movement dice from the inspected seat")
	check.call(inspect_ui._defense_die.spec == Vector2i(1, 7) and inspect_ui._movement.die.spec == Vector2i(2, 9)
		and inspect_ui._defense_die.accessibility_name == "防御骰 D7"
		and inspect_ui._movement.accessibility_name == "移动 2D9"
		and inspect_ui._defense_die.tooltip_text == inspect_ui._defense.tooltip_text,
		"六边形按真实骰面与颗数显示，读屏和属性来源提示保留完整骰式")
	check.call(not inspect_ui.get_node("%Badge").visible and inspect_ui._gold.text == "金币 %d" % hero.gold
		and inspect_ui.get_node("%HP").text == "%d/%d" % [hero.hp, hero.maxHp], "人物立绘不显示位置牌，保留生命与金币")
	check.call(inspect_ui.portrait.texture.get_image().get_data() == load("res://assets/battle/travelers/seat_1.png").get_image().get_data(), "inspected seat uses its original portrait texture")
	bag.scroll_buttons.gameMeat.pressed.emit()
	_press(inspect_ui.use_card, {"type": "useMapScroll", "instanceId": "gameMeat"})
	bag.gear_buttons.armor.pressed.emit()
	var rule: String = Catalog.rule_term_info("damage").rule
	check.call(inspect_ui.get_node("%DetailType").text == "防具 · SR" and inspect_ui.details.text.contains(rule)
		and inspect_ui.details.text.contains(Catalog.equipment_info("bloodthirstyBattleplate").description), "equipment rarity, category, effect and full keyword rule")
	check.call(inspect_ui.title.text == hero.name and bag.scroll_buttons.gameMeat.is_visible_in_tree()
		and bag.gear_buttons.armor.button_pressed and not inspect_ui.use_card.visible, "equipment inspection preserves the player's resources and highlights the equipped item")
	await _test_inventory_sizes()
	bag.scroll_buttons.anywhereDoor.pressed.emit()
	inspect_ui.sync(state, B, main.playback, false)
	check.call(bag.scroll_buttons.has("anywhereDoor") and inspect_ui.has_scroll_selection()
		and not inspect_ui.use_card.visible and inspect_ui._map_use == null and not inspect_ui.trade.visible,
		"换席后仍能看牌，不能代为用牌或在别人的回合报价")
	inspect_ui.close_button.pressed.emit()
	main.roster._cards[B].pressed.emit()
	main.roster.info_card.pressed.emit()
	check.call(not inspect_ui.kicker.visible and not inspect_ui.get_node("%Context").visible, "对方档案不显示档案和阶段标签")
	check.call(inspect_ui.get_node("%ScrollHeading").text.contains("1 / 20") and bag.scroll_buttons.size() == 1
		and inspect_ui.trade.is_visible_in_tree() and not inspect_ui.trade.disabled and not inspect_ui.use_card.visible, "对方档案可查手牌并发起交易")
	var card := bag.scroll_buttons["theirs"]
	check.call(card.is_visible_in_tree() and not card.disabled and not card.back_mark.visible
		and card.art.texture != null and card.category_icon.texture != null and card.card_name == Catalog.scroll_name("guard")
		and card.tooltip_text.contains(Catalog.scroll_info("guard").description), "其他旅者的卷轴可查卡图、名称和说明")
	card.pressed.emit()
	check.call(inspect_ui.has_scroll_selection() and inspect_ui.details.text.contains(Catalog.scroll_info("guard").description)
		and not inspect_ui.use_card.visible and inspect_ui.trade.tooltip_text.contains("希望获得"), "选中对方卷轴后可带入报价，不能主动使用")
	inspect_ui.sync(state, A, main.playback, false)
	inspect_ui.open_resources(B, "theirs")
	check.call(inspect_ui.has_scroll_selection() and not inspect_ui.get_node("%DetailType").text.is_empty()
		and inspect_ui.get_node("%DetailTitle").text == Catalog.scroll_name("guard"), "指定对方卷轴实例可直接查看详情")
	check.call(inspect_ui._movement.text == "移动 D6" and inspect_ui._attack.text == "攻击 4"
		and inspect_ui._gold.text == "金币 %d" % state.players[B].gold, "opponent profile uses opponent derived values")
	await _test_blessing_detail()
	inspect_ui.close_button.pressed.emit()

	hero.hp = hero.maxHp
	_broadcast()
	_check_reason("gameMeat", "生命已满")
	_check_reason("might", "只能在战斗中使用")
	_check_reason("retrace", "还没有可折返的上一次停留位置")
	hero.previousStopPosition = hero.position
	_broadcast()
	_check_reason("retrace", "还没有可折返的上一次停留位置")
	hero.previousStopPosition = 5
	_broadcast()
	_check_reason("retrace", "还没有可折返的上一次停留位置")
	hero.previousStopPosition = 50
	_broadcast()
	_press(main.roster._buttons.retrace, {"type": "useMapScroll", "instanceId": "retrace"})
	hero.hp -= 1
	state.phase = {"kind": "turnComplete"}
	_broadcast()
	actions.clear()
	await _click(main.roster._buttons["s-2"])
	check.call(main.board.movement_picker.visible and not main.router.end_turn.visible, "掷骰后手牌可选点，期间不能误点结束回合")
	await _click(main.board.movement_picker.cancel)
	check.call(actions.is_empty() and main.router.end_turn.visible, "取消选点恢复结束回合，不消耗卷轴")
	main.overlay_host.open_resources(A, "shortRangeTeleportCharm")
	await _click(inspect_ui.use_card)
	await _click(main.board._tile_buttons[31])
	check.call(actions == [{"type":"useMapScroll", "instanceId":"shortRangeTeleportCharm", "distance":1}]
		and not main.board.movement_picker.visible and main.router.end_turn.visible, "掷骰后从背包选点只提交一次")
	_press(main.roster._buttons.retrace, {"type":"useMapScroll", "instanceId":"retrace"})
	_check_reason("battlefieldMedicine", "已无移动骰可跳过")
	state.phase.movementScrollBlocked = true
	state.viewerPlayableScrollIds.map.erase("s-2")
	_broadcast()
	_check_reason("s-2", "猎踪靴")
	state.viewerPlayableScrollIds.map.append("s-2")
	state.phase = {"kind":"turnComplete", "movementRollBlocked":true}
	_broadcast()
	check.call(main.router.guidance.text.contains("猎踪靴") and main.router.end_turn.visible
		and main.router.movement_die.disabled and not main.router.movement_die.visible, "猎踪靴使用卷轴后可结束回合，不能掷骰")
	_press(main.roster._buttons.retrace, {"type":"useMapScroll", "instanceId":"retrace"})
	state.phase = {"kind":"turnComplete"}
	state.viewerPlayableScrollIds.map.erase("s-1")
	_broadcast()
	_check_reason("s-1", "当前无法使用")
	state.viewerPlayableScrollIds.map.append("s-1")
	state.activePlayerId = B
	_broadcast()
	_check_reason("s-1", "现在不是你的地图阶段")
	state.activePlayerId = A

	var id: int = main.playback.queue.watermark() + 1
	state.lastEvents = [{"id": id, "type": "narration", "text": "途中"},
		{"id": id + 1, "type": "scrollGranted", "instanceId": "s-1", "kind": "plunder", "playerId": A},
		{"id": id + 2, "type": "playerHpChanged", "playerId": A, "from": 11, "to": hero.hp},
		{"id": id + 3, "type": "maxHpChanged", "playerId": A, "from": 16, "to": hero.maxHp},
		{"id": id + 4, "type": "goldChanged", "playerId": A, "from": 40, "to": hero.gold}]
	_broadcast()
	main.roster._cards[A].pressed.emit()
	check.call(not bag.scroll_buttons.has("s-1"), "resource hand waits for reveal")
	check.call(inspect_ui.get_node("%HP").text == "11/16" and inspect_ui.get_node("%HPBar").value == 11
		and inspect_ui._gold.text == "金币 40", "profile holds health and gold until their presentation events")
	bag.scroll_buttons.gameMeat.pressed.emit()
	_locked(inspect_ui.use_card)
	main._skip_playback()
	check.call(bag.scroll_buttons.has("s-1") and not inspect_ui.use_card.disabled, "open resource hand updates after playback")
	check.call(inspect_ui.get_node("%HP").text == "%d/%d" % [hero.hp, hero.maxHp] and inspect_ui._gold.text == "金币 %d" % hero.gold, "open profile settles HP, maximum HP and gold on skip")
	state.lastEvents = []
	state.phase = _phase_fixtures().scrollTargetChoice
	_broadcast()
	check.call(not inspect_ui.visible and main.router.choices.is_visible_in_tree(), "scroll target closes inspect and releases dock")
	main.roster._cards[A].pressed.emit()
	main.board._tile_buttons[0].pressed.emit()
	check.call(not inspect_ui.visible and main.roster._cards[A].disabled and main.roster._buttons["s-1"].disabled
		and not main.roster.info_card.visible and main.board._tile_buttons[0].disabled, "target choice keeps picker accessible")


func _test_blessing_detail() -> void:
	var view := state.duplicate(true)
	var other: Dictionary = view.players[B]
	other.blessings = [{"instanceId":"arsenal", "kind":"scrollArsenal"}]
	var cards := [{"instanceId":"map", "kind":"anywhereDoor"}]
	for i in 20:
		cards.append({"instanceId":"c%d" % i, "kind":"guard", "temporary":i == 9})
	for sample: Array in [[9, 0], [10, 1], [15, 1], [19, 1], [20, 2], [19, 1], [9, 0]]:
		var extra: int = sample[1]
		other.scrolls = cards.slice(0, 1 + sample[0])
		inspect_ui.sync(view, A, main.playback, false)
		var heading := "积卷成锋 · 攻击骰 +%d 颗" % extra
		check.call(_labels(inspect_ui.get_node("%Blessings")).contains(heading)
			and inspect_ui._attack_die.text == ("D6" if extra == 0 else "%dD6" % (extra + 1))
			and inspect_ui._attack_die.spec == Vector2i(extra + 1, 6)
			and inspect_ui._attack.get_global_rect().encloses(inspect_ui._attack_die.get_global_rect()),
			"已打开的对手档案按其战斗卷轴刷新加骰，计入临时牌并排除地图牌 " + heading)
		if extra == 2:
			var temporary: Button = inspect_ui.inventory.scroll_buttons["c9"]
			check.call(temporary.accessibility_description == Catalog.held_scroll_info(cards[10]).description
				and temporary.accessibility_description.count("【临时】") == 1, "公开临时手牌的读屏包含一次限定标签")
			await _settle_layout()
			var labels := inspect_ui.get_node("%Blessings").find_children("*", "Label", true, false)
			check.call(labels[0].get_line_count() == 1, "积卷成锋的加骰与名称同一行")
	inspect_ui.open_boss("foothill")
	var outcome := _labels(inspect_ui.get_node("%EnemyEntries"))
	check.call(outcome.contains("战败后恢复至生命上限的 50%（向上取整），返回本阶段营地。") and outcome.contains("主动撤退时留在原格"), "首领情报区分战败与主动撤退")
	view.players[A].blessings = [{"instanceId":"will", "kind":"unyieldingWill"}]
	inspect_ui.sync(view, A, main.playback, false)
	var defeat := _labels(inspect_ui.get_node("%EnemyEntries"))
	check.call(defeat.contains("原地满血复活") and defeat.contains("反复挑战"), "首领情报按查看者的赐福提示复活和再战")


func _check_reason(id: String, reason: String) -> void:
	_open_hand(id)
	check.call(inspect_ui.get_node("%Reason").is_visible_in_tree() and inspect_ui.get_node("%Reason").text.contains(reason) and not main.board.movement_picker.visible, "readable reason: " + reason)
	_locked(inspect_ui.use_card)
	inspect_ui.close_button.pressed.emit()


func _test_inventory_sizes() -> void:
	var original_gear: Array = hero.equipment.duplicate()
	var old_name: String = hero.name
	hero.name = "雪岭远征队在风暴山脊等待最后一人"
	for kind: String in ["oldKnightSword", "oldLeatherBoots", "fateCrown", "huntersPointer"]:
		hero.equipment.append({"instanceId": kind, "kind": kind})
	hero.scrolls.append({"instanceId": "hunt", "kind": "headhuntOrder"})
	_broadcast()
	var window := inspect_ui.get_window()
	var original_size := window.size
	var original_mode := window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var bag := inspect_ui.inventory
	var hand: ScrollContainer = inspect_ui.get_node("%HandScroll")
	var frame: PanelContainer = inspect_ui.get_node("%DetailFrame")
	var profile: VBoxContainer = inspect_ui.get_node("%Profile")
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = canvas
		await _settle_layout()
		var attrs: GridContainer = inspect_ui.get_node("%Attrs")
		check.call(attrs.columns == 2 and attrs.get_child_count() == 4
			and attrs.find_children("*", "PanelContainer", true, false).is_empty()
			and attrs.find_children("*", "TextureRect", true, false).is_empty()
			and inspect_ui._attack.position.y == inspect_ui._defense.position.y
			and inspect_ui._attack.position.x == inspect_ui._movement.position.x
			and inspect_ui._defense.position.x == inspect_ui._gold.position.x
			and inspect_ui.get_node("%ProfileStats").get_global_rect().encloses(attrs.get_global_rect()),
			"无内框的四项属性在血槽下方对齐，无战斗骰贴图 %s" % canvas)
		check.call(inspect_ui.title.accessibility_name == hero.name and inspect_ui.title.tooltip_text == hero.name
			and not inspect_ui.title.get_global_rect().intersects(inspect_ui.close_button.get_global_rect()),
			"长昵称完整可读且不遮住关闭按钮 %s" % canvas)
		var upper := hand.get_global_rect()
		var lower := frame.get_global_rect()
		var face := bag.scroll_buttons.anywhereDoor.face.get_global_rect()
		check.call(Rect2(Vector2.ZERO, canvas).encloses(inspect_ui.get_global_rect())
			and inspect_ui.get_global_rect().encloses(bag.get_global_rect()) and not profile.get_global_rect().intersects(bag.get_global_rect())
			and profile.size.x / (bag.size.x + profile.size.x) > 0.33 and profile.size.x / (bag.size.x + profile.size.x) < 0.39,
			"viewport and two-column proportions at %s" % canvas)
		check.call(inspect_ui.get_node("%PortraitFrame").get_global_rect().encloses(inspect_ui.portrait.get_global_rect())
			and inspect_ui.portrait.size == Vector2(160, 160)
			and bag.scroll_buttons.anywhereDoor.art.texture == main.roster._buttons.anywhereDoor.art.texture
			and bag.scroll_buttons.anywhereDoor.category_icon.texture == bag.Sprites.scaled("scroll", 12), "2x traveler art and pixel card face at %s" % canvas)
		var gear_area: Rect2 = inspect_ui.get_node("%Equipment").get_global_rect()
		check.call(bag.gear_buttons.size() == 5 and bag.gear_buttons.values().all(func(item: Button) -> bool: return gear_area.encloses(item.get_global_rect()))
			and bag.gear_buttons.oldLeatherBoots.accessibility_name.contains("鞋履") and bag.gear_buttons.armor.get_index() == 1
			and bag.gear_buttons.armor.art == bag.ShopArt.icon("bloodthirstyBattleplate") and bag.gear_buttons.armor.info.rarity == "SR"
			and bag.gear_buttons.fateCrown.art != bag.gear_buttons.huntersPointer.art,
			"five complete equipment cells, category art and rarity edge at %s" % canvas)
		bag.scroll_buttons.anywhereDoor.pressed.emit()
		await _settle_layout()
		var info := Catalog.scroll_info("anywhereDoor")
		var full_effect := inspect_ui.details.text.contains(info.description)
		for keyword: String in info.keywords:
			full_effect = full_effect and inspect_ui.details.text.contains(Catalog.keyword_info(keyword).rule)
		check.call(full_effect and inspect_ui.get_node("%DetailType").text == "通用牌 · PR" and bag.scroll_buttons.anywhereDoor.button_pressed
			and not bag.gear_buttons.armor.button_pressed, "selected scroll shows every rule at %s" % canvas)
		check.call(hand.get_global_rect() == upper and frame.get_global_rect() == lower and not lower.intersects(upper)
			and bag.scroll_buttons.anywhereDoor.face.get_global_rect() == face and upper.encloses(face), "switching from gear to scroll keeps hand and detail in place at %s" % canvas)
		check.call(inspect_ui.use_card.is_visible_in_tree() and inspect_ui.use_card.text == "地图选点"
			and lower.encloses(inspect_ui.use_card.get_global_rect()), "任意门用地图选点替代格号输入且按钮完整显示 %s" % canvas)
		bag.scroll_buttons.anywhereDoor.pressed.emit()
		await _settle_layout()
		check.call(not inspect_ui.use_card.visible and inspect_ui.details.text.contains("选择装备或卷轴")
			and hand.get_global_rect() == upper and frame.get_global_rect() == lower, "deselect keeps fixed detail and hand geometry at %s" % canvas)
		var last := bag.scroll_buttons["hunt"]
		check.call(not last.visible and bag.get_node("%Pages").text == "1 / 2"
			and bag.scroll_buttons.values().filter(func(c): return c.visible).size() == 6, "每页只显示六张手牌")
		await _click(bag.get_node("%Next"))
		check.call(last.visible and bag.page == 1, "点击箭头查看下一页")
		last.grab_focus()
		await _settle_layout()
		check.call(hand.get_global_rect().encloses(last.face.get_global_rect())
			and inspect_ui.get_global_rect().encloses(inspect_ui.close_button.get_global_rect()), "keyboard can reveal the last card in full and close remains accessible at %s" % canvas)
		Pointer.click_button(last)
		await _settle_layout()
		check.call(inspect_ui.use_card.disabled and inspect_ui.get_node("%DetailScroll").size.y >= inspect_ui.details.size.y
			and inspect_ui.details.text.contains(Catalog.keyword_info("eliteOnly").rule) and frame.get_global_rect() == lower,
			"restricted scroll fits both full keyword rules above its disabled action at %s" % canvas)
		await _click(bag.get_node("%Prev"))
		check.call(bag.page == 0 and not inspect_ui.has_scroll_selection() and not inspect_ui.use_card.visible, "翻页清理已隐藏的选牌和参数")
		bag.scroll_buttons["s-1"].grab_focus()
		bag.gear_buttons.armor.pressed.emit()
	window.size = original_size
	window.content_scale_mode = original_mode
	inspect_ui.open_resources(A, "hunt")
	check.call(bag.page == 1 and bag.scroll_buttons.hunt.visible and bag.scroll_buttons.hunt.button_pressed, "直接打开末页卷轴会定位到选中页")
	var key := InputEventKey.new()
	key.keycode = KEY_PAGEUP
	key.pressed = true
	window.push_input(key, true)
	key.pressed = false
	window.push_input(key, true)
	check.call(bag.page == 0 and bag.scroll_buttons.anywhereDoor.visible and not inspect_ui.use_card.visible,
		"键盘翻页后不保留上一页的用牌入口")
	hero.equipment = original_gear
	hero.name = old_name
	hero.scrolls.pop_back()
	_broadcast()
	await _settle_layout()


func _test_combatant_profiles() -> void:
	var battle: Dictionary = _phase_fixtures().battle.battle
	battle.erase("bPlayerId")
	battle.merge({"kind": "pve", "enemyId": "watcherWyvern", "stageId": "summit", "tileIndex": 80, "hpB": 20}, true)
	state.phase = {"kind": "battle", "battle": battle}
	state.battleEnemy = {"name": "看守者飞龙", "maxHp": 30, "attack": 5, "defense": 4}
	_broadcast()
	var before: Dictionary = main._current_room.state.phase.duplicate(true)
	await _click(main.battle_panel.side_a.inspect_button)
	check.call(inspect_ui.inventory._order == hero.scrolls.map(func(card): return card.instanceId),
		"战斗档案仍按原手牌顺序展示")
	check.call(not inspect_ui.kicker.visible and not inspect_ui.get_node("%Context").visible, "战斗中自己的档案也不显示档案和阶段标签")
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.title.text == hero.name and inspect_ui.inventory.visible
		and inspect_ui.portrait.texture.get_size() == Vector2(80, 80), "left combatant opens the traveler profile")
	await _click(inspect_ui.close_button)
	check.call(main.battle_panel.side_a.inspect_button.has_focus(), "关闭档案回到参战旅者")
	await _click(main.battle_panel.side_b.inspect_button)
	check.call(inspect_ui.kicker.is_visible_in_tree() and inspect_ui.get_node("%Context").is_visible_in_tree(),
		"切换到敌人情报后仍显示敌人类型和地区标签")
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.title.text == "看守者飞龙" and inspect_ui.kicker.text == "精英敌人"
		and inspect_ui.get_node("%Location").text == "山巅" and inspect_ui.get_node("%EnemyStats").accessibility_name.contains("20/30")
		and _labels(inspect_ui.get_node("%EnemyEntries")).contains("负伤狂怒"), "right combatant opens this elite's terrain, live HP, and ability")
	await _test_enemy_sizes("watcherWyvern")
	await _click(inspect_ui.close_button)
	check.call(not inspect_ui.visible and main.battle_panel.is_visible_in_tree() and main._current_room.state.phase == before
		and main.battle_panel.side_b.inspect_button.has_focus(), "关闭情报回到原敌人，两次查看都保留战斗选择")
	state.erase("battleEnemy")


func _test_enemy_readouts() -> void:
	var battle: Dictionary = _phase_fixtures().battle.battle
	battle.erase("bPlayerId")
	battle.merge({"kind":"pve", "enemyId":"slime", "stageId":"foothill", "tileIndex":1, "hpB":8}, true)
	state.phase = {"kind":"battle", "battle":battle}
	state.battleEnemy = Catalog.enemy_info("slime")
	_broadcast()
	await _click(main.battle_panel.side_b.inspect_button)
	await _settle_layout()
	check.call(inspect_ui.size == Vector2(580, 256) and inspect_ui.portrait.size == Vector2(128, 112)
		and _labels(inspect_ui.get_node("%EnemyEntries")).contains("无特殊能力"), "史莱姆显示紧凑档案和双倍立绘")
	await _click(inspect_ui.close_button)

	var player := hero.duplicate(true)
	player.baseDefense = 2
	player.equipment = [{"kind":"ashenIronCuirass", "instanceId":"test-armor"}]
	player.blessings = []
	player.timedStatPenalties = []
	var original := player.duplicate(true)
	battle.merge({"kind":"boss", "enemyId":"frostFang", "stageId":"mountainside", "hpA":16}, true)
	state.battleEnemy = Catalog.enemy_info("frostFang")
	battle.hpB = 31
	_broadcast()
	await _click(main.battle_panel.side_b.inspect_button)
	await _settle_layout()
	check.call(inspect_ui._stats.info.attack == 8 and inspect_ui._stats.info.attackBonus == 2 and inspect_ui._stats.thresholds == [30]
		and inspect_ui.get_node("%Warning").text == "每次对玩家造成伤害时，玩家下次攻击总值 −2。"
		and _labels(inspect_ui.get_node("%EnemyEntries")).contains("高于 30") and not inspect_ui.get_node("%Estimate").visible,
		"霜牙巨兽在 31 血时享受攻击加成，显示半血标记和单行命中预警")
	battle.hpB = 30
	_broadcast()
	check.call(inspect_ui._stats.info.attack == 8 and inspect_ui._stats.info.attackBonus == 0 and _labels(inspect_ui.get_node("%EnemyEntries")).contains("已失效"),
		"霜牙巨兽降到 30 血时霜锋之牙失效")
	await _click(inspect_ui.close_button)

	var info := Catalog.enemy_info("dragon")
	battle.merge({"enemyId":"dragon", "stageId":"summit"}, true)
	for expected: Array in [[70, 8, 6, 6, 8], [69, 10, 4, 8, 6], [40, 10, 4, 8, 6], [39, 12, 4, 8, 6]]:
		battle.hpB = expected[0]
		var stats := Inspect.Combat.enemy(info, battle, player, [])
		var skills := Inspect.Combat.BossSkills.new("dragon", stats, false, 0)
		check.call(skills.phases[0].active == (battle.hpB >= 70) and skills.phases[1].active == (battle.hpB < 70)
			and skills.phases[2].active == (battle.hpB < 40) and skills.warning.explanation.contains("参战旅者") == (battle.hpB < 40)
			and skills.phases[1].effect == "攻击总值 +2，攻击骰改为 D8。防御总值 −2，防御骰恢复为 D6。"
			and skills.phases[2].effect == "攻击总值再 +2。掷骰前造成 10 点伤害，先扣除目标防御。",
			"巨龙阶段行及旁观预警使用同一展示血量 " + str(battle.hpB))
		check.call(stats.attack == 8 and stats.defense == 6
			and [stats.hp, stats.attack + stats.attackBonus, stats.defense + stats.defenseBonus, stats.attackSides, stats.defenseSides] == expected
			and stats.has("strike") == (battle.hpB < 40), "巨龙按严格血量阈值显示攻防、骰面和预警 " + str(battle.hpB))
	var pending := [{"type":"battleDamage", "targetSide":"b", "hpBefore":42}]
	check.call(not Inspect.Combat.enemy(info, battle, player, pending).has("strike"), "伤害播到之前不提前切换巨龙阶段")
	var snapshot := battle.duplicate(true)
	var preview := Inspect.Combat.enemy(info, battle, player, [])
	var warning := Inspect.Combat.BossSkills.new("dragon", preview, true, 0).warning
	check.call(warning.explanation.contains("你的防御为 2") and warning.explanation.contains("7 点伤害"), "参战者看到自己的预估防御和实扣")
	check.call(preview.strike == 7 and preview.target_defense == 2 and player == original and battle == snapshot,
		"巨龙预估扣除当前防御与首击减伤，不消耗装备或修改战斗")
	var with_ring := player.duplicate(true)
	with_ring.equipment.append({"kind":"stoneRing", "instanceId":"test-ring"})
	var my_turn := battle.merged({"attacker":"a"}, true)
	check.call(Inspect.Combat.enemy(info, my_turn, with_ring, []).strike == 5 and my_turn.attacker == "a",
		"在己方攻击回合查看巨龙预警，试算下次防御时石之戒指的伤害上限")
	state.battleEnemy = info
	_broadcast()
	await _click(main.battle_panel.side_b.inspect_button)
	await _settle_layout()
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.get_node("%Threat").visible
		and inspect_ui._stats.info.attack == 8 and inspect_ui._stats.info.attackBonus == 4 and inspect_ui._stats.thresholds == [40, 70]
		and inspect_ui.get_node("%Estimate").text.contains("预计") and not _labels(inspect_ui).contains("挑战条件")
		and inspect_ui.get_viewport_rect().encloses(inspect_ui.get_global_rect()),
		"交战时显示阶段、预计伤害和阈值，隐藏战前解锁说明")
	check.call(inspect_ui._stats._pool("attack") == Vector2i(1, 8) and inspect_ui._stats._pool("defense") == Vector2i(1, 6)
		and inspect_ui._stats.accessibility_name.contains("攻击 8 · 攻击骰 D8 · 攻击总值 +4")
		and inspect_ui._stats.accessibility_name.contains("防御 6 · 防御骰 D6 · 防御总值 −2"),
		"首领按行区分攻防属性、骰面和总值修正，阶段加成不重复计入属性")
	battle.hpB = 40
	_broadcast()
	check.call(inspect_ui._stats.info.attack == 8 and inspect_ui._stats.info.attackBonus == 2 and inspect_ui.get_node("%Warning").text.contains("再失去 1 点生命"),
		"已打开的档案随血量刷新预警")
	await _click(inspect_ui.close_button)
	state.erase("battleEnemy")
