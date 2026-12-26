extends "res://tests/support/client_scene_case.gd"

## 本机主场景实机回放。所有事件都由投骰生成，只有边界测试预置物品或属性。
const Event = preload("res://scripts/client/ui/map_event/map_event_overlay.gd")
const Simulation = preload("res://tests/support/room_simulation.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const SEEDS := {
	"hotSpring": 1794, "roadsideRespite": 79, "fallingRocks": 14, "mire": 163,
	"doomPossession": 197, "impulseBuy": 5401, "lostPurse": 4, "coinRain": 24,
	"travelerGift": 9, "campfire": 41, "weaponInStone": 132, "fallenAdventurer": 154,
	"requisition": 441, "twinSlayer": 277, "weaponCollector": 103, "commerceOutpost": 128,
	"eliteHunter": 100, "guardianInscription": 123, "veteranGuidance": 151, "scrollCollector": 120,
	"harmony": 36, "casinoRoulette": 232, "banditRaid": 111, "shrineWager": 879, "lakeGoddess": 362,
}
const NEXT := {"casinoRoulette":"casino", "eliteHunter":"battle", "commerceOutpost":"mapEventTravelChoice",
	"harmony":"mapEventHarmonyChoice"}
const REWARDS := ["lostPurse", "coinRain", "travelerGift", "campfire", "weaponInStone", "fallenAdventurer"]

var event: Event


func _init(check_fn: Callable, scene: Node, game_client: Client) -> void:
	super(check_fn, scene, game_client)
	event = main.map_event_overlay
	settle_frames = 4
	label_size = true


func run() -> void:
	var old_size := window.size
	var old_processing := main.is_processing()
	main.set_process(false)
	_check_art()
	for size: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = size
		# 手动推进演出时已关闭 _process，同时手动执行其中的整数倍画布调整。
		main._process(0.0)
		await _settle()
		var canvas := Vector2i(960, 540) if size.x == 1920 else size
		check.call(Vector2i(main.size) == canvas, "实际画布与窗口整数倍相符 " + str(size))
		if size.x == 960:
			for id: String in SEEDS:
				if id not in ["banditRaid", "shrineWager", "scrollCollector", "lakeGoddess"]:
					await _notice(id)
			await _edges()
			await _impulse_full_slot()
			await _transfers()
			await _coin_rain_rejoin()
			await _check_rejoin()
			await _collector_leave()
			await _start("lakeGoddess")
			await _roll()
			check.call(event.art.id == "guardianInscription" and not event.options.buttons.has("gold"),
				"没有武器时只展示补抽的事件")
			main._on_leave_room()
		else:
			for id: String in ["fallingRocks", "impulseBuy", "campfire", "commerceOutpost", "coinRain"]:
				await _notice(id)
		await _harmony()
		await _check_event("banditRaid", "strike")
		await _check_event("shrineWager", "bet")
		await _collector()
		for answer in ["gold", "silver", "honest"]:
			await _lake_goddess(answer)
		await _lists()
	main._on_leave_room()
	window.size = old_size
	main._process(0.0)
	main.set_process(old_processing)
	await _settle()


func _check_art() -> void:
	var all: Dictionary = Event.Catalog.load_catalog().mapEvents
	var hashes := {}
	var art := Event.Art.new()
	for id: String in all:
		art.set_event(id, all[id].category)
		var picture := art.picture
		check.call(SEEDS.has(id) and picture != null and picture.get_size() == Vector2(144, 144),
			"事件目录、首掷种子和原生插画对应 " + id)
		if picture != null:
			hashes[hash(picture.get_image().get_data())] = true
	var files := Array(DirAccess.get_files_at("res://assets/events"))
	check.call(hashes.size() == all.size() and files.filter(func(f): return f.ends_with(".png")).size() == all.size(),
		"没有重复、缺失或未引用的事件图")
	art.set_event("missing", "hazard")
	check.call(art.picture == null and art.icon == Event.Sprites.scaled("skull", 24), "缺图回退到类别图标")


func _start(id: String, full_kit := false) -> void:
	# 疾风绑腿和墨竹手环将移动改为 2d7，满槽用例另选能到达同一事件的种子。
	var equipped := {"weaponInStone":110, "weaponCollector":27, "impulseBuy":26}
	client.start_local_game(equipped[id] if full_kit else SEEDS[id])
	main._skip_playback()
	if full_kit:
		check.call(client.edit_local_game(client.room.seat, "fill").is_empty(), "预置五件装备 " + id)
	await _settle()


func _roll() -> void:
	Pointer.click_button(main.router.movement_die)
	check.call(not event.is_visible_in_tree(), "移动期间不提前显示事件")
	main._skip_playback()
	await _settle()
	if event.art.id == "coinRain":
		await _coin_rain()
	check.call(event.is_visible_in_tree() and event.options.buttons.has("ack") and not event.options.buttons.ack.disabled,
		"落地和结算完毕才允许确认 " + event.art.id)


func _restore_notice(panel: PanelContainer, screen: String, label: String) -> void:
	var phase: Dictionary = client.room.state.phase.duplicate(true)
	var key: Array = panel.phase_key.duplicate(true)
	check.call(phase.kind == "mapEventNotice" and key[0] == screen and not main.router.PHASE_GUIDANCE.has(screen)
		and main.router.guidance.text == "旅途见闻" and not main.router.guidance.is_visible_in_tree(),
		"子画面保留真实阶段，底栏不叠在弹层上 " + screen)
	Pointer.click_button(panel.minimize)
	await _settle()
	check.call(not panel.visible and not event.visible and main.router.restore.is_visible_in_tree()
		and main.router.restore.text == label and main.router.restore.has_focus() and not main.router.movement_die.visible, "只显示对应恢复入口 " + screen)
	Pointer.click_button(main.router.restore)
	await _settle()
	check.call(panel.is_visible_in_tree() and panel.phase_key == key and panel.minimize.has_focus() and not main.router.restore.visible
		and client.room.state.phase == phase, "恢复原待办，不代为选择或结算 " + screen)


func _coin_rain() -> void:
	var seat: String = client.room.seat
	var card = main.roster._cards[seat]
	var die: Button = event.options.buttons.roll
	check.call(event.is_visible_in_tree() and event.title.text == "金钱雨" and die.is_visible_in_tree()
		and not event.showing_rewards() and not event.options.buttons.has("ack") and event.details.text.contains("× 50")
		and client.room.state.players[seat].gold == 50, "金钱雨初次只显示插画、规则和掷骰入口")
	_fit("coinRain-before")
	await _shot("coinRain-before")
	await _restore_notice(event, "coinRainRoll", "回到金钱雨")
	main._on_decision_request_pending(true)
	check.call(die.disabled and client.room.state.phase.notice.rollPending, "隐藏、恢复和等待回执不代掷")
	main._on_decision_request_pending(false)
	Pointer.click_button(die)
	main._process(0.1 / main._presentation_rate)
	var dice = main.board.travel.dice
	check.call(main.playback.queue.current_event().type == "coinRainRolled" and dice.is_visible_in_tree()
		and dice.get_child(0)._lift > 0 and not event.visible and card.gold_value.text == "50",
		"金钱雨沿用地图骰动画，翻滚时隐藏金币和领奖结果")
	main._process(0.17 / main._presentation_rate)
	check.call(dice.get_child(0)._face == 5 and not dice.get_child(0).uses_d20 and not event.visible
		and card.gold_value.text == "50" and _cue_matches(main.playback.queue.current_event().id, &"land", main.audio.event_audio.LAND),
		"金钱雨 D6 落定与落地音效同步")
	client._publish_local_room()
	main._process(0.45 / main._presentation_rate)
	check.call(event.visible and event.showing_rewards() and event.options.buttons.ack.disabled
		and card.gold_value.text == "300" and event.title.text.contains("掷出 5 点")
		and event.loot.get_child(0).get_node("Stage/Art/CardName").text == "+250 金币"
		and event.loot.get_child(0).get_node("Note").text == "50 → 300", "掷骰后按点数只入账一次，确认等待演出")
	check.call(_cue_matches(main.playback.queue.current_event().id, &"coin", main.audio.event_audio.COIN),
		"金钱雨从落骰切到实际入账时播放金币声")
	main._skip_playback()
	await _settle()


func _confirm() -> void:
	Pointer.click_button(event.options.buttons.ack)
	main._skip_playback()
	await _settle()


func _fit(id: String) -> void:
	var bounds := event.get_global_rect()
	var viewport := event.get_viewport_rect()
	check.call(viewport.encloses(bounds) and bounds.encloses(event.title.get_global_rect())
		and bounds.encloses(event.minimize.get_global_rect()) and not event.title.get_global_rect().intersects(event.minimize.get_global_rect()),
		"标题、隐藏按钮在可视范围内且互不重叠 " + id + str(window.size))
	if event.showing_rewards():
		var hide_rect := event.minimize.get_global_rect()
		check.call(main.game_menu.is_visible_in_tree() and hide_rect.end.x + 8 == main.game_menu.global_position.x
			and hide_rect.position.y == main.game_menu.global_position.y, "领奖工具与菜单同排 " + id + str(window.size))
	if not event.showing_rewards():
		check.call(event.title.global_position.x >= bounds.position.x + Event.Art.INSET + Event.Art.SIDE
			and not event.title.get_global_rect().intersects(event.details.get_global_rect()), "插画与正文分栏 " + id)


func _text() -> String:
	var parts := PackedStringArray()
	for node in event.results.find_children("*", "Control", true, false):
		if node is Label:
			parts.append(node.text)
		elif node is Event.Results.RarityMark and node.visible and node.texture != null:
			parts.append(node.accessibility_name)
	return " ".join(parts)


func _notice(id: String) -> void:
	await _start(id)
	if id == "commerceOutpost":
		client._local_host._game._state.players[client.room.seat].gold = 49
		client._publish_local_room()
	# 这两条通知专测无人有牌时的分支，有牌分支在 _transfers 和 _lists 中覆盖。
	if id in ["requisition", "twinSlayer"]:
		for seat: String in client.room.state.players:
			client.edit_local_game(seat, "clear")
	await _roll()
	var info := Event.Catalog.map_event_info(id)
	var reward := id in REWARDS
	check.call(client.room.state.phase.notice.kind == id and event.art.id == id and event.showing_rewards() == reward
		and event.kicker.text == (info.name if reward else Event.CATEGORIES[info.category])
		and not event.body_scroll.get_v_scroll_bar().is_visible_in_tree(), "首掷标题、插画和布局 " + id)
	_fit(id)
	match id:
		"fallingRocks":
			check.call(_text().contains("生命 −2 20 → 18") and not event.details.text.contains("损失"), "生命只结算一次")
		"impulseBuy":
			var buyer: Dictionary = client.room.state.players[client.room.seat]
			check.call(_text().contains("金币 −15 50 → 35 生命 −2 20 → 18 寒铁长枪 R 已装备")
				and buyer.baseAttack == 5 and buyer.equipment.size() == 1 and buyer.equipment[0].kind == "coldIronSpear",
				"冲动消费按顺序展示扣费、受伤和实际装备，不增加基础攻击")
		"hotSpring":
			check.call(_text().contains("生命已满") and event.details.text.contains("掷出 3 点"), "满血仍保留温泉骰点")
		"campfire":
			check.call(event.loot.get_child_count() == 2 and event.title.text.count("野味") == 1, "篝火两张牌，说明只读一次")
		"mire":
			check.call(_text().contains("下个地图回合跳过移动骰"), "沼泽效果")
		"doomPossession":
			check.call(_text().contains("持续 5 回合") and _text().contains("攻击 −1") and _text().contains("防御 −1"), "厄运扣值与回合数")
	await _shot(id)
	await _confirm()
	check.call(client.room.state.phase.kind == NEXT.get(id, "turnComplete"), "确认后进入预期阶段 " + id)
	if id == "commerceOutpost":
		check.call(event.options.buttons.accept.disabled and _text().contains("还差 1 金币"), "商队车费不足")
		await _shot("commerceOutpost-choice")
		Pointer.click_button(event.options.buttons.decline)
		check.call(client.room.state.phase.kind == "turnComplete", "放弃行程")
	main._on_leave_room()


func _harmony() -> void:
	await _start("harmony")
	await _roll()
	var picture := event.art.picture
	var pos := event.global_position
	await _confirm()
	_fit("harmony")
	check.call(event.global_position == pos and event.art.picture == picture and event._arrival == null
		and not event.body_scroll.visible, "通知切换到调和时不挪动或重播插画")
	var first := event.options.buttons.attack
	var second := event.options.buttons.defense
	Pointer.hover_at(window, second.get_global_rect().get_center())
	var summary := event.details.text
	Pointer.hover_at(window, Vector2(4, 4))
	check.call(summary.contains("5 → 6") and summary.contains("2 → 1") and event.details.text != summary, "悬停预览后还原")
	first.grab_focus()
	check.call(event.details.text.contains("5 → 4") and event.details.text.contains("2 → 3"), "键盘预览强化防御")
	_key(KEY_TAB)
	check.call(second.has_focus() and event.details.text == summary, "键盘与指针的强化攻击预览一致")
	Pointer.hover_at(window, first.get_global_rect().get_center())
	check.call(first.has_focus() and event.details.text.contains("5 → 4"), "悬停另一项后，回车目标与调和预览一致")
	Pointer.hover_at(window, second.get_global_rect().get_center())
	check.call(second.has_focus() and event.details.text == summary, "移回原选项不代为提交")
	await _shot("harmony-choice")
	Pointer.click_button(event.minimize)
	await _settle()
	check.call(not event.visible and main.router.restore.is_visible_in_tree(), "暂时隐藏调和不提交选择")
	Pointer.click_button(main.router.restore)
	await _settle()
	check.call(event.is_visible_in_tree() and event.art.picture == picture and event.options.buttons.defense == second,
		"从棋盘恢复同一次调和与选项")
	second.grab_focus()
	_key(KEY_ENTER)
	var player: Dictionary = client.room.state.players[client.room.seat]
	check.call(client.room.state.phase.kind == "turnComplete" and player.baseAttack == 6 and player.baseDefense == 1, "键盘确认只转换一次")
	main._on_leave_room()


func _lake_goddess(answer: String) -> void:
	await _start("lakeGoddess")
	var seat: String = client.room.seat
	check.call(client.edit_local_game(seat, "fill", "weapon").is_empty(), "预置铁剑")
	if answer == "honest":
		client.edit_local_game(seat, "one")
	Pointer.click_button(main.router.movement_die)
	main._skip_playback()
	await _settle()
	_fit("lakeGoddess")
	check.call(event.art.id == "lakeGoddess" and event.details.text.contains("铁剑")
		and event.options.buttons.keys() == ["gold","silver","honest"], "女神展示原武器和三种回答")
	for option: String in Event.LAKE_OPTIONS:
		var button := event.options.buttons[option]
		check.call(event.get_global_rect().encloses(button.get_global_rect()) and button.text == Event.LAKE_OPTIONS[option]
			and button.tooltip_text.is_empty() and not button.has_node("Caption"), "选择前只显示回答 " + button.text)
	if answer == "silver":
		await _shot("lakeGoddess")
		await _restore_notice(event, "lakeGoddess", "回到湖中女神")
		main._on_decision_request_pending(true)
		check.call(event.options.buttons.values().all(func(b): return b.disabled), "提交时锁定全部选项")
		main._on_decision_request_pending(false)
	Pointer.click_button(event.options.buttons[answer])
	main._skip_playback()
	await _settle()
	_fit("lake-" + answer)
	check.call(event.options.buttons.keys() == ["ack"] and event.visible and not event.body_scroll.visible,
		"回答后只保留确认入口")
	var player: Dictionary = client.room.state.players[seat]
	match answer:
		"gold":
			check.call(player.equipment.is_empty() and _text().contains("失去「铁剑」") and _text().contains("50 → 130"),
				"金色显示失去的武器和实际余额")
		"silver":
			check.call(Event.Catalog.equipped_info(player.equipment[0]).description.contains("湖中女神 · 武器攻击 +1")
				and client.room.state.playerDerived[seat].attack == 7 and _text().contains("女神加成累计 +1"),
				"武器卡面、面板攻击和女神加成一致")
		"honest":
			check.call(_text().contains("1 / 20 → 6 / 23") and _text().contains("生命上限 +3")
				and player.hp == 6 and player.maxHp == 23, "诚实增加 3 点上限并回复 5 点生命")
	await _shot("lake-" + answer)
	await _confirm()
	check.call(client.room.state.phase.kind == "turnComplete" and client.room.state.players[seat] == player, "确认不重复授予")
	main._on_leave_room()


func _meet_collector(held := 5) -> void:
	await _start("scrollCollector")
	var game := client._local_host._game
	var hero: Dictionary = game._state.players[client.room.seat]
	if held >= 5:
		hero.scrolls[2].kind = "weakness"
	if held < 5:
		hero.scrolls.resize(held)
	elif held > 5:
		for i in (held - 5):
			Resources.grant_scroll(game._state, hero, game._data, ["dragonStrike", "anywhereDoor", "guard"][i % 3])
		game._state.lastEvents.clear()
	client._publish_local_room()
	Pointer.click_button(main.router.movement_die)
	main._skip_playback()
	await _settle()
	check.call(event.visible and event.art.id == "scrollCollector" and event.options.buttons.keys() == ["leave"]
		and (held == 0 or event.details.text.contains("鬼牌换 N 牌"))
		and event.exchange_amounts.visible and not event.showing_rewards(), "卷轴收藏家直接选择数量")


func _collector_leave() -> void:
	for held in [0, 1, 2]:
		await _meet_collector(held)
		var game := client._local_host._game
		var original := game.snapshot()
		for button: Button in event.exchange_amounts.get_children():
			check.call(button.disabled == (button.get_index() >= held), "不足张数的选项禁用")
		Pointer.click_button(event.options.buttons.leave)
		main._skip_playback()
		check.call(game._state.phase.kind == "turnComplete" and game._state.players == original.players
			and game._state.rngSeed == original.rngSeed, "零张直接离开，无手牌时也可继续")
		main._on_leave_room()


func _collector() -> void:
	var panel = main.overlay_host.hand_overlay
	var held := 20 if window.size.x == 1280 else 5
	await _meet_collector(held)
	_fit("scrollCollector")
	await _shot("scrollCollector")
	await _restore_notice(event, "scrollCollector", "回到卷轴收藏家")
	var game := client._local_host._game
	var original := game.snapshot()
	var cards: Array = original.players[client.room.seat].scrolls
	var ids := cards.map(func(card): return card.instanceId)
	var amount: Button = event.exchange_amounts.get_child(2)
	Pointer.click_button(amount)
	await _settle()
	check.call(panel.visible and not event.visible and panel.confirm.disabled and panel.buttons.size() == held
		and not panel._viewport.get_v_scroll_bar().visible, "置换面板容纳全部手牌 " + str(held))
	Pointer.click_button(panel.buttons[ids[1]])
	_key(KEY_ESCAPE)
	await _settle()
	check.call(event.visible and not panel.visible and amount.has_focus() and game.snapshot() == original,
		"取消勾选返回数量页，不提交不扣牌")
	_key(KEY_ENTER)
	await _settle()
	Pointer.click_button(panel.buttons[ids[2]])
	Pointer.click_button(panel.buttons[ids[1]])
	check.call(panel.buttons[ids[2]].button_pressed and panel.buttons[ids[1]].button_pressed and panel.confirm.disabled,
		"鬼牌与普通卷轴可一起勾选，选不足不能提交")
	Pointer.click_button(panel.reset)
	check.call(panel.confirm.disabled and not panel.buttons[ids[2]].button_pressed, "清空选择保留目标数量")
	for i in [0,1,2]:
		Pointer.click_button(panel.buttons[ids[i]])
	await _settle()
	check.call(not panel.confirm.disabled and panel.buttons[ids[3]].disabled and panel.summary.text.contains("换回 R + N + N")
		and panel._hint.text.contains("鬼牌换 N 牌") and panel.preview.category_icon.texture == Event.Sprites.scaled("skull", 24),
		"选够三张后限制超选，鬼牌与常规牌均按换回稀有度预览")
	await _shot("collector-hand")
	await _restore_notice(panel, "exchangeHand", "继续置换卷轴")
	main._on_decision_request_pending(true)
	check.call(panel.confirm.disabled and panel.back.disabled and panel.reset.disabled and panel.buttons[ids[0]].disabled,
		"等待服务器时锁定选牌、重选、取消与确认")
	main._on_decision_request_pending(false)
	check.call(panel.visible and panel.buttons[ids[0]].button_pressed and game.snapshot() == original,
		"恢复后保留本席选择，尚未改变游戏状态")
	Pointer.click_button(panel.confirm)
	main._skip_playback()
	await _settle()
	check.call(not panel.visible and event.showing_rewards() and event.loot.get_child_count() == 3
		and game._data.scrolls[game._state.phase.notice.exchanges[2].received].rarity == "N"
		and game._state.players[client.room.seat].scrolls.size() == held and not game._state.has("pendingHands"),
		"等量置换并显示三张换回的卡面，满手不触发弃牌")
	for i in 3:
		var slot := event.loot.get_child(i)
		check.call(slot.get_node("Source").text.contains(Event.Catalog.scroll_name(cards[i].kind))
			and slot.get_node("Stage/Art/Scroll").card_name == Event.Catalog.scroll_name(game._state.phase.notice.exchanges[i].received),
			"置换结果逐张显示交出和获得的卷轴")
	_fit("collector-result")
	await _shot("collector-result")
	var seat: String = client.room.seat
	var received: Array = game._state.players[seat].scrolls.duplicate(true)
	await _confirm()
	check.call(game._state.phase.kind == "turnComplete", "置换确认后可以继续回合")
	Pointer.click_button(main.router.end_turn)
	main._skip_playback()
	await _settle()
	check.call(client.room.seat != seat and not panel.exchanging() and panel.buttons.is_empty()
		and not event.visible and game._state.players[seat].scrolls == received, "本机换席清空选牌，保留原置换结果")
	main._on_leave_room()


func _check_event(id: String, option: String) -> void:
	await _start(id)
	Pointer.click_button(main.router.movement_die)
	main._skip_playback()
	await _settle()
	_fit(id)
	var bet := option == "bet"
	var seat: String = client.room.seat
	var button: Button = event.options.buttons[option]
	var caption := button.get_node("Caption") as Event.OptionText
	check.call(event.art.id == id and event.options.buttons.size() == 2 and not event.options.buttons.has("ack")
		and button.text.contains("普通骰 D6 ≥ 5" if bet else "攻击 5 + 骰点 ≥ 10")
		and event.get_global_rect().encloses(button.get_global_rect()) and caption.verb.text != ""
		and button.get_global_rect().encloses(caption.cost.get_global_rect())
		and not caption.verb.get_global_rect().intersects(caption.requirement.get_global_rect()),
		"两条路线与难度 " + id)
	await _shot(id)
	await _restore_notice(event, "mapEventCheck", "继续选择路线")
	check.call(client.room.state.phase.notice.checkPending, "隐藏不代选")
	main._on_decision_request_pending(true)
	check.call(button.disabled, "等待回执期间不能重复选路线")
	main._on_decision_request_pending(false)
	Pointer.click_button(button)
	if bet:
		check.call(main.playback.queue.current_event().type == "goldChanged", "先播放扣款")
		main._process(main.playback.queue.remaining_ms() / 1000.0 / main._presentation_rate)
	main._process(0.1 / main._presentation_rate)
	check.call(main.playback.queue.current_event().type == "mapEventRolled" and main.board.travel.dice.is_visible_in_tree()
		and not event.visible, "检定掷骰时不提前显示结果 " + id)
	main._skip_playback()
	await _settle()
	_fit(id + "-result")
	var player: Dictionary = client.room.state.players[seat]
	check.call(event.visible and event.options.buttons.keys() == ["ack"] and not event.options.buttons.ack.disabled
		and event.kicker.text.contains("检定成功" if bet else "检定失败")
		and _text().contains("普通骰 5 ≥ 5" if bet else "攻击 5 + 1 = 6 < 10")
		and _text().contains("支付 20 金币，获得 80 金币" if bet else "生命 −6")
		and (player.gold == 110 if bet else player.hp == 14)
		and (bet or client.room.state.phase.notice.check.changes == "生命 -6"), "实际骰点、结果与收支 " + id)
	await _shot(id + "-result")
	await _confirm()
	check.call(client.room.state.phase.kind == "turnComplete", "确认检定结果后交还操作权")
	main._on_leave_room()


func _check_rejoin() -> void:
	var sim := Simulation.new([SEEDS.shrineWager])
	sim.open(2)
	sim.host._game._state.players.player2.gold = 19
	sim.act("b", {"type":"rollMovement"})
	client._handle_message({"type":"roomState", "room":sim.rooms.a})
	main._skip_playback()
	await _settle()
	check.call(event.waiting.text.contains("选择路线") and event.options.buttons.is_empty(), "旁观席不能代选")
	client._handle_message({"type":"roomState", "room":sim.rooms.b})
	main._skip_playback()
	await _settle()
	check.call(event.options.buttons.bet.disabled and event.options.buttons.bet.text.contains("还差 1 金币")
		and not event.options.buttons.repair.disabled, "金币不足只禁用押注")
	check.call(sim.act("b", {"type":"chooseMapEventCheck", "option":"repair"}).is_empty()
		and sim.reconnect("b", "back").is_empty(), "修屋顶后回座")
	var snapshot: Dictionary = sim.rooms.back
	snapshot.state.lastEvents = []
	client._handle_message({"type":"roomState", "room":snapshot})
	await _settle()
	check.call(event.visible and event.options.buttons.keys() == ["ack"] and _text().contains("防御 2 + 5 = 7 ≥ 6")
		and _text().contains("生命已满，获得 20 金币") and not main.playback.is_playing(), "无演出记录也能恢复检定结果")
	main._on_leave_room()


func _coin_rain_rejoin() -> void:
	var sim := Simulation.new([24])
	check.call(sim.open(2).is_empty() and sim.act("b", {"type":"rollMovement"}).is_empty(), "金钱雨联机开局")
	client._handle_message({"type":"roomState", "room":sim.rooms.a})
	main._skip_playback()
	await _settle()
	check.call(event.is_visible_in_tree() and event.waiting.text.contains("掷骰") and event.options.buttons.is_empty()
		and not event.showing_rewards(), "旁观席等待掷骰，不能代掷或提前看结果")
	check.call(sim.act("b", {"type":"rollCoinRain"}).is_empty() and sim.reconnect("b", "back").is_empty(),
		"金钱雨掷出后回座")
	var snapshot: Dictionary = sim.rooms.back
	snapshot.state.lastEvents = []
	client._handle_message({"type":"roomState", "room":snapshot})
	await _settle()
	check.call(event.showing_rewards() and event.options.buttons.has("ack") and not event.options.buttons.has("roll")
		and event.loot.get_child(0).get_node("Note").text == "50 → 300" and not main.playback.is_playing(),
		"回座快照没有播放记录时仍能看原领奖页，无需重掷")
	main._on_leave_room()


func _transfers() -> void:
	var sim := Simulation.new([1546])
	var names := {"player1":"沿着山脚荒径追寻远古宝藏的赤焰旅者",
		"player2":"走过云雾山腰的苍潮旅者", "player3":"岚风", "player4":"星辉旅者"}
	check.call(sim.open(4, names).is_empty(), "四人房间使用长昵称")
	var state := sim.host._game._state
	var cards := {"player1":"guard", "player2":"dragonStrike", "player3":"guard"}
	for id: String in cards:
		state.players[id].scrolls = [{"kind":cards[id], "instanceId":"from-" + id}]
	sim.host._broadcast()
	check.call(sim.act("d", {"type":"rollMovement"}).is_empty(), "四席触发拿来主义")
	for peer: String in ["d", "a", "b", "c", "back"]:
		if peer == "back":
			check.call(sim.reconnect("b", "back").is_empty() and sim.rooms.back.state.lastEvents.is_empty(),
				"交牌者回座不重播转移事件")
		var viewer: String = sim.rooms[peer].seat
		client._handle_message({"type":"roomState", "room":sim.rooms[peer]})
		main._skip_playback()
		await _settle()
		_fit("requisition")
		var shown := {}
		for slot in event.loot.get_children():
			var card: ScrollCard = slot.get_node("Stage/Art/Scroll")
			var source: Label = slot.get_node("Source")
			shown[source.text.get_slice("\n", 0)] = card.card_name
			check.call(card.art.texture != null and event.body_scroll.get_global_rect().encloses(source.get_global_rect()),
				"长昵称与各席可见的牌面 " + peer)
		for id: String in cards:
			var label := "来自你" if viewer == id else "来自" + str(state.players[id].name)
			check.call(shown.get(label) == Event.Catalog.scroll_name(cards[id]), "每张牌与交牌者一一对应 " + peer + id)
		var expected := "星辉旅者共收到 3 张卷轴。" if peer == "d" else "星辉旅者拿走了你的「%s」。" % Event.Catalog.scroll_name(cards[viewer])
		check.call(shown.size() == 3 and event.title.text == expected and event.options.buttons.is_empty() == (peer != "d"),
			"同名卷轴不合并，交牌者看到自己的损失，只有收牌席能确认 " + peer)
		await _shot("requisition-" + peer)
	main._on_leave_room()


func _edges() -> void:
	await _start("fallingRocks")
	client.edit_local_game(client.room.seat, "one")
	await _roll()
	check.call(_text().contains("保留 1 点生命") and not _text().contains("-2") and not _text().contains("−2") and not event.details.text.contains("损失"),
		"实际没有失血时只提示保底")
	await _shot("survive")
	main._on_leave_room()

	await _start("weaponInStone", true)
	await _roll()
	check.call(event.showing_rewards() and event.options.buttons.ack.text == "处理装备", "装备满槽显示取舍入口")
	await _confirm()
	check.call(client.room.state.phase.kind == "equipmentChoice" and main.outcome_overlay.visible and not event.visible,
		"装备取舍交接")
	main._on_leave_room()

	await _start("commerceOutpost")
	await _roll()
	await _confirm()
	check.call(client.room.state.phase.choice.price == 50 and not event.options.buttons.accept.disabled
		and _text().contains("支付后剩余 0 金币"), "初始 50 金币刚好足够支付车费")
	Pointer.click_button(event.options.buttons.accept)
	main._skip_playback()
	check.call(client.room.state.phase.kind == "shop" and client.room.state.players[client.room.seat].gold == 0, "付费一次并进入商店")
	main._on_leave_room()

	await _start("impulseBuy")
	Pointer.click_button(main.router.movement_die)
	while main.playback.is_playing() and not event.visible:
		main._process(main.playback.queue.remaining_ms() / 1000.0)
	check.call(_text().contains("金币 −15") and not _text().contains("生命") and not _text().contains("寒铁长枪")
		and event.options.buttons.ack.disabled, "先播扣费，未播出的受伤和装备仍隐藏")
	var arrival := event._arrival
	arrival.custom_step(0.03)
	var alpha := event.modulate.a
	main._set_local_menu(true)
	arrival.custom_step(0.05)
	check.call(event.modulate.a == alpha, "本机菜单暂停事件淡入")
	main._set_local_menu(false)
	main.playback_speed.button_pressed = true
	arrival.custom_step(0.04)
	check.call(is_equal_approx(arrival.get_total_elapsed_time(), 0.11), "事件淡入中途切换 2×")
	main.playback_speed.button_pressed = false
	_key(KEY_ESCAPE)
	check.call(event.modulate.a == 1.0 and not event.options.buttons.ack.disabled and _text().contains("生命 −2")
		and _text().contains("寒铁长枪 R 已装备"),
		"Esc 结束入场、呈现完整结算并保留确认")
	_key(KEY_ESCAPE)
	check.call(main.local_menu.visible and client.room.state.phase.kind == "mapEventNotice",
		"静止后 Esc 仍可打开本机菜单，不自动确认")
	main._set_local_menu(false)
	main._on_leave_room()

	await _start("hotSpring")
	client._local_host._game._state.players[client.room.seat].hp = 18
	client._publish_local_room()
	await _roll()
	check.call(_text().contains("生命 +2 18 → 20") and event.details.text.contains("掷出 3 点"),
		"温泉骰点与达到上限后的实际恢复量分别保留")
	main._on_leave_room()

	await _start("impulseBuy")
	var player: Dictionary = client._local_host._game._state.players[client.room.seat]
	player.gold = 0
	player.hp = 1
	client._publish_local_room()
	await _roll()
	check.call(_text().contains("0 金币") and _text().contains("及时收手") and _text().contains("寒铁长枪 R 已装备")
		and not _text().contains("生命 -") and not _text().contains("生命 −")
		and client.room.state.players[client.room.seat].hp == 1,
		"零金币且只剩一点生命时不虚报扣费或伤害，仍能拿到装备")
	main._on_leave_room()


func _impulse_full_slot() -> void:
	for replace in [false, true]:
		await _start("impulseBuy", true)
		var seat: String = client.room.seat
		var buyer: Dictionary = client._local_host._game._state.players[seat]
		buyer.gold = 400
		buyer.hp = 2
		var shield_id: String = buyer.equipment[1].instanceId
		client._publish_local_room()
		await _roll()
		check.call(_text().contains("金币 −60 400 → 340 生命 −1 2 → 1 铁刺护肩 N 待取舍")
			and event.options.buttons.ack.text == "处理装备", "满槽时先完成扣款和伤害，显示待取舍的装备")
		await _confirm()
		var overlay = main.outcome_overlay
		var buttons: Dictionary = overlay.comparison.buttons
		check.call(overlay.visible and overlay.title.text.contains("放弃新品不返金")
			and buttons.decline.text.contains("不返金") and buttons.decline.accessibility_description.contains("不返还金币")
			and buttons[shield_id].text.contains("+10 金币"), "只回收换下的旧装备")
		if not replace:
			await _shot("impulseBuy-choice")
		Pointer.click_button(buttons[shield_id] if replace else buttons.decline)
		main._skip_playback()
		await _settle()
		buyer = client.room.state.players[seat]
		check.call(client.room.state.phase.kind == "turnComplete" and buyer.gold == (350 if replace else 340)
			and buyer.equipment.size() == 5 and buyer.equipment.any(func(item): return item.kind == "spikedPauldron") == replace,
			"冲动消费满槽后替换照常回收，放弃新品不退款 " + str(replace))
		main._on_leave_room()


func _lists() -> void:
	await _start("twinSlayer")
	var seat: String = client.room.seat
	client.edit_local_game(seat, "clear")
	for i in 12:
		client.edit_local_game(seat, "grant", "guard" if i % 2 == 0 else "might")
	await _roll()
	await _confirm()
	_fit("twinSlayer")
	var cards := event.options.get_children()
	var title := event.title.global_position
	cards.front().grab_focus()
	for i in 11:
		_key(KEY_TAB)
	await _settle()
	check.call(cards.size() == 12 and cards.back().has_focus() and event.body_scroll.scroll_vertical > 0
		and event.body_scroll.get_global_rect().encloses(cards.back().get_global_rect())
		and event.title.global_position == title and not event.refuse.visible, "同名卷轴可逐张聚焦，只有候选区滚动")
	await _shot("scroll-list")
	_key(KEY_ENTER)
	var hand: Array = client.room.state.players[seat].scrolls
	check.call(hand.size() == 13 and hand.back().kind == "might" and client.room.state.phase.kind == "turnComplete", "复制选中的实例且保留原牌")
	main._on_leave_room()

	await _start("weaponCollector", true)
	await _roll()
	await _confirm()
	_fit("weaponCollector")
	var player: Dictionary = client.room.state.players[client.room.seat]
	var shield := event.options.buttons[player.equipment[1].instanceId]
	shield.grab_focus()
	check.call(event.details.text.contains("基础防御 2 → 3") and event.details.text.contains("实际防御 3 → 3")
		and player.baseDefense == 2 and player.equipment.size() == 5, "预览交出木盾会抵消基础防御增益，不修改现有装备")
	await _settle()
	await _shot("collector-preview")
	var decline := event.refuse.buttons.decline
	var fixed := decline.global_position
	event.body_scroll.scroll_vertical = 9999
	await _settle()
	check.call(event.body_scroll.scroll_vertical > 0 and decline.global_position == fixed
		and event.get_global_rect().encloses(decline.get_global_rect()) and not shield.has_focus()
		and not event.details.text.contains("实际防御"), "滚到底部后清除已滚出视野的预览，仍能拒绝交易")
	await _shot("equipment-list")
	if window.size.x == 960:
		Pointer.click_button(decline)
		check.call(client.room.state.phase.kind == "turnComplete" and client.room.state.players[client.room.seat].equipment.size() == 5,
			"拒绝后装备保留")
	else:
		event.body_scroll.scroll_vertical = 0
		await _settle()
		Pointer.click_button(shield)
		var after: Dictionary = client.room.state.players[client.room.seat]
		check.call(client.room.state.phase.kind == "turnComplete" and after.baseDefense == 3
			and client.room.state.playerDerived[client.room.seat].defense == 3 and after.equipment.size() == 4,
			"交出木盾的实际结算与预览相同")
	main._on_leave_room()
