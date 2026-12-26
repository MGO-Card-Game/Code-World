extends "res://tests/support/client_scene_case.gd"

## 同一组用例供主场景回归和带截图的独立验收运行。
const Trading = preload("res://scripts/shared/rules/trading.gd")
const Encounters = preload("res://scripts/shared/rules/encounters.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const A := "player1"
const B := "player2"


func _start(seed_value: int) -> void:
	client.start_local_game(seed_value)
	main._skip_playback()
	await _settle()


func _act(action: Dictionary) -> void:
	client.dispatch(action)
	main._skip_playback()
	await _settle()


func _edit(seat: String, command: String, value: Variant = null) -> void:
	var reason := client.edit_local_game(seat, command, value)
	check.call(reason.is_empty(), "调试操作 %s %s %s %s" % [seat, command, value, reason])


func _reject(seat: String, command: String, value: Variant = null) -> void:
	var before := client._local_host._game.snapshot()
	var view := client.room
	check.call(not client.edit_local_game(seat, command, value).is_empty()
		and client._local_host._game.snapshot() == before and is_same(view, client.room),
		"拒绝无效修改并保留原视图 %s %s %s" % [seat, command, value])


func run() -> void:
	_test_isolation()
	var old_size := window.size
	var old_mode := window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	window.size = Vector2i(960, 540)
	await _settle()
	await _test_panel()
	await _test_full_hand()
	await _test_equipment()
	await _test_movement()
	await _test_choices()
	await _test_reset()
	window.size = old_size
	window.content_scale_mode = old_mode
	await _settle()


func _test_isolation() -> void:
	_key(KEY_F3)
	check.call(not client.can_debug_local() and not client.edit_local_game(A, "one").is_empty()
		and not main.local_menu.visible and main.local_menu.debug_button == null, "大厅没有本机调试入口")
	var game := Client.LocalGame.new(108)
	var host := Client.LocalHost.new(game)
	var before := game.snapshot()
	check.call(host.bind_peer("owner", A) and host.bind_peer("guest", B) and not game.has_method("edit")
		and not host.submit("owner", "request", {"type":"stock"}) and game.snapshot() == before,
		"普通房主和正式动作无调试入口")
	# 即使复用本机房主并拥有两席，也需要 start_local_game 创建的独立开发局。
	var other := Client.new()
	other._local_host = host
	other.room = host.room_for_peer("owner")
	other.status = "local"
	check.call(not other.can_debug_local() and not other.edit_local_game(A, "one").is_empty()
		and game.snapshot() == before, "普通双人房主不能凭状态或 LOCAL 房间码开启修改")
	other.free()


func _test_panel() -> void:
	client.start_local_game(108)
	_key(KEY_F3)
	await _settle()
	var panel = main.local_menu.debug_panel
	check.call(client.can_debug_local() and panel != null and panel.is_visible_in_tree()
		and panel.target == B and panel.stats.scroll.text == "手牌 5", "开局 F3 默认选择当前操作席")
	if panel == null:
		return
	check.call(main.playback.is_playing(), "开局事件仍在播放")
	Pointer.click_button(panel.seats[A])
	var before := client.room
	for key: String in ["might", "guard", "fate", "dragonStrike"]:
		Pointer.click_button(panel.commands[key])
	var state := client._local_host._game.snapshot()
	var hand: Array = state.players[A].scrolls
	check.call(hand.slice(5).map(func(c: Dictionary) -> String: return c.kind) == ["might", "guard", "fate", "dragonStrike"]
		and panel.stats.scroll.text == "手牌 9", "四种快捷卷轴按顺序发往目标席")
	check.call(client.room.seat == B and client.room.state.activePlayerId == B and state.players[B].scrolls.size() == 5
		and main.roster._cards[B].hp_bar.large and main.roster._hand_owner == B
		and client.room.state.players[A].scrolls.all(_public_card) and before.state.players[A].scrolls.size() == 5,
		"切换目标不切观察席或行动者，对方手牌公开，旧视图不被原地改写")
	check.call(not main.playback.is_playing() and main.playback.queue.current_event().is_empty()
		and main.playback.queue.pending_events().is_empty() and state.lastEvents.is_empty()
		and before.state.nextEventId == state.nextEventId, "清空旧事件和当前演出，保留正式事件编号")
	_reject("player3", "one")
	_reject(A, "rollMovement")
	_reject(A, "grant", "unknown")
	_reject(A, "fill", "hat")
	_reject(A, "move", -1)
	_reject(A, "move", 96)
	_reject(A, "move", 3.5)
	check.call(not client._local_host.submit("local/player2", "fake", {"type":"stock"})
		and client._local_host._game.snapshot() == state, "开发局也不接受伪造的正式调试动作")
	Pointer.click_button(panel.scroll_select)
	await _settle()
	check.call(panel.picker.results.item_count == Catalog.load_catalog().scrolls.size() and panel.picker.search.has_focus(), "可搜索全部卷轴")
	await _shot("scrolls")
	_filter(panel, "不存在的名称")
	check.call(panel.picker.results.item_count == 0, "无匹配不选择")
	_filter(panel, "任意门")
	_key(KEY_ENTER)
	await _settle()
	check.call(not panel.picker.visible and panel.scroll_select.text.contains("任意门")
		and client._local_host._game.snapshot() == state, "按名选择卷轴后尚未发牌")
	Pointer.click_button(panel.commands.grant)
	check.call(client._local_host._game._state.players[A].scrolls.back().kind == panel.scroll_kind
		and panel.stats.scroll.text == "手牌 10", "发放选定的特殊卷轴")
	Pointer.click_button(panel.commands.clear)
	check.call(panel.commands.clear.disabled and panel.stats.scroll.text == "手牌 0", "清空后禁止重复清空")
	_key(KEY_F3)
	await _settle()
	Pointer.click_button(main.game_menu)
	await _settle()
	check.call(main.local_menu.debug_button.is_visible_in_tree(), "本机菜单提供调试入口")
	await _shot("menu")
	Pointer.click_button(main.local_menu.debug_button)
	await _settle()
	check.call(panel.target == A and panel.is_visible_in_tree(), "收起再展开保留调试目标")
	Pointer.click_button(panel.seats[B])
	Pointer.click_button(panel.close_button)
	check.call(not main.local_menu.visible, "点击收起回到棋盘")


static func _public_card(card: Dictionary) -> bool:
	return card.has("kind") and card.has("instanceId") and not card.has("hidden")


func _filter(panel: Control, query: String) -> void:
	panel.picker.search.text = query
	panel.picker.search.text_changed.emit(query)


func _test_full_hand() -> void:
	await _start(108)
	_edit(B, "clear")
	_key(KEY_F3)
	await _settle()
	var panel = main.local_menu.debug_panel
	Pointer.click_button(panel.commands.stock)
	var hand: Array = client.room.state.players[B].scrolls
	var kinds := {}
	var ids := {}
	for card: Dictionary in hand:
		kinds[card.kind] = kinds.get(card.kind, 0) + 1
		ids[card.instanceId] = true
	check.call(hand.size() == kinds.size() * 3 and ids.size() == hand.size() and kinds.size() == Catalog.load_catalog().scrolls.size()
		and kinds.values().all(func(n: int) -> bool: return n == 3), "空手一次获得全部卷轴各三张，实例编号不同")
	await _shot("panel")
	_key(KEY_ESCAPE)
	await _settle()
	var rail = main.roster.hand_list
	var last_page := floori((hand.size() - 1) / 8.0)
	check.call(rail.page == 0 and rail.next.is_visible_in_tree() and rail.previous.disabled
		and main.roster._buttons.size() == hand.size(), "地图手牌第一页显示 8 张，全部卷轴都有按钮")
	for page in last_page:
		Pointer.click_button(rail.next)
	check.call(rail.page == last_page and rail.next.disabled and not rail.previous.disabled
		and rail.get_child(last_page * 8).focus_mode == Control.FOCUS_ALL, "大手牌可翻到末页并聚焦第一张")
	Pointer.click_button(rail.previous)
	check.call(rail.page == last_page - 1, "可回到上一页")
	await _shot("hand")
	await _act({"type":"rollMovement"})
	var battle = main.battle_panel
	check.call(client.room.state.phase.kind == "battle" and battle._buttons.size() == 93
		and battle.hand.next.is_visible_in_tree() and battle._submission_note.contains("需要装备武器"),
		"种子 108 史莱姆首战筛出 93 张可用卷轴，空手提示无法投掷")
	Pointer.click_button(battle.hand.next)
	var card: Button = battle.hand.get_child(8)
	var point := card.global_position + Vector2(8, 46)
	Pointer.click_at(window, point)
	var draft: Array = battle._selected.duplicate()
	check.call(battle.hand.page == 1 and draft.size() == 1 and card.button_pressed, "战斗翻页后点选第九张牌")
	await _shot("battle")
	_key(KEY_F3)
	await _settle()
	check.call(panel.commands.clear.disabled and panel.warning.text.contains("已选")
		and panel.commands.move.disabled and not panel.commands.heal.disabled, "禁止清空未提交选牌并显示原因")
	await _shot("selection-lock")
	Pointer.click_button(panel.commands.one)
	Pointer.click_button(panel.commands.fill)
	check.call(client.room.state.players[B].hp == 7 and client.room.state.phase.battle.hpA == 7
		and battle.side_a.bar.value == 7 and battle.side_a.bar.max_value == 26
		and panel.stats.heart.text == "生命 7/26", "战斗生命设为 1 后补装，角色和战斗均为 7/26")
	Pointer.click_button(panel.commands.heal)
	Pointer.click_button(panel.commands.might)
	_key(KEY_F3)
	await _settle()
	check.call(battle.side_a.bar.value == 26 and client.room.state.phase.battle.hpA == 26
		and client.room.state.players[B].hp == 26 and battle._selected == draft and battle.hand.page == 1
		and card.button_pressed, "回血和发牌保留战斗页码及未提交选择")
	check.call(battle._submission_note.contains("拳风仅在未装备武器时可用")
		and hand.filter(func(c): return c.kind == "punchWind").all(func(c): return not battle._buttons.has(c.instanceId))
		and hand.filter(func(c): return c.kind == "bruteThrow").all(func(c): return battle._buttons.has(c.instanceId)),
		"补齐武器后拳风不可用且显示原因，蛮力投掷恢复可用")
	Pointer.click_at(window, card.global_position + Vector2(8, 46))
	_key(KEY_F3)
	await _settle()
	check.call(not panel.commands.clear.disabled, "取消选牌后允许清空")
	Pointer.click_button(panel.commands.clear)
	_key(KEY_F3)
	await _settle()
	check.call(battle._buttons.is_empty() and battle._selected.is_empty() and battle.confirm.accessibility_name == "直接掷骰" and not battle.count_badge.visible
		and main.roster._buttons.is_empty(), "清空后同步移除地图及战斗手牌，仍可直接掷骰")
	Pointer.click_button(battle.side_a.inspect_button)
	await _settle()
	var archive = main.inspect_overlay
	check.call(archive.is_visible_in_tree() and archive.get_node("%HP").text == "26/26"
		and archive._attack.text.begins_with("攻击 6") and archive._defense.text.begins_with("防御 3")
		and archive._movement.text == "移动 2D7", "旅者档案与战斗血条、属性和移动骰一致")
	await _shot("profile")
	_key(KEY_ESCAPE)
	await _settle()
	Pointer.click_button(battle.confirm)
	check.call(client.room.state.lastEvents.any(func(e: Dictionary) -> bool: return e.type == "attackRolled"),
		"清空后仍能按正式战斗规则投骰")


func _test_equipment() -> void:
	await _start(181)
	await _act({"type":"rollMovement"})
	var original: Dictionary = client.room.state.players[B].equipment.front().duplicate(true)
	check.call(original.kind == "luckySpear", "从冒险者遗骸取得幸运之枪")
	_edit(B, "fill")
	var gear: Array = client.room.state.players[B].equipment
	check.call(gear.size() == 5 and gear.front() == original and gear.back().instanceId != original.instanceId,
		"补齐其他四槽，原武器种类和实例号原样保留")
	_reject(B, "fill")
	_reject(B, "fill", "weapon")
	_key(KEY_F3)
	await _settle()
	var panel = main.local_menu.debug_panel
	Pointer.click_button(panel.seats[A])
	for slot in ["weapon", "armor", "shoes", "accessory"]:
		Pointer.click_button(panel.commands[slot])
		check.call(panel.commands[slot].disabled, "补满后此类别禁用 " + slot)
	var player: Dictionary = client.room.state.players[A]
	var derived: Dictionary = client.room.state.playerDerived[A]
	var ids := {}
	for item: Dictionary in gear + player.equipment:
		ids[item.instanceId] = true
	check.call(player.equipment.size() == 5 and ids.size() == 10 and player.maxHp == 26 and player.hp == 26
		and derived.attack == 6 and derived.defense == 3 and derived.movementDiceCount == 2
		and derived.movementSides == 7 and panel.commands.fill.disabled, "两席十个实例唯一，一席补齐五槽及属性")
	Pointer.click_button(panel.commands.one)
	check.call(client.room.state.players[A].hp == 1 and client.room.state.players[B].hp == 26,
		"设置另一席生命不影响操作席")
	Pointer.click_button(panel.commands.heal)
	check.call(client.room.state.players[A].hp == 26, "一席回满到当前上限")
	await _shot("equipment")
	_key(KEY_F3)


func _test_movement() -> void:
	await _start(108)
	_key(KEY_F3)
	await _settle()
	var panel = main.local_menu.debug_panel
	Pointer.click_button(panel.tile_select)
	await _settle()
	var results: ItemList = panel.picker.results
	check.call(results.item_count == 96 and results.get_item_metadata(0) == 0 and results.get_item_metadata(95) == 95
		and results.get_v_scroll_bar().value == 0, "地图列表首屏从 00 开始，全图 96 格齐全")
	await _shot("tiles")
	_filter(panel, "云雾山腰")
	check.call(results.item_count == 32 and results.get_item_metadata(0) == 32, "可按地区筛选 32 格")
	_key(KEY_ESCAPE)
	await _settle()
	check.call(not panel.picker.visible and panel.is_visible_in_tree() and panel.tile_id == 1, "Esc 先取消地图选择")
	for pair: Array in [["00", 0], ["旧木宝箱", 6], ["34", 34], ["95", 95]]:
		var id: int = pair[1]
		var expected := client._local_host._game.snapshot()
		Pointer.click_button(panel.tile_select)
		_filter(panel, pair[0])
		await _settle()
		Pointer.click_at(window, results.global_position + results.get_item_rect(0).get_center())
		await _settle()
		check.call(not panel.picker.visible and panel.tile_id == id and client._local_host._game.snapshot() == expected,
			"点选地图只填参数 %s" % pair[0])
		Pointer.click_button(panel.commands.move)
		await _settle()
		expected.players[B].position = id
		expected.lastEvents = []
		check.call(client._local_host._game.snapshot() == expected and client.room.state.players[B].position == id
			and main.board._region_id == expected.map.tiles[id].region and not main.playback.is_playing()
			and panel.commands.move.disabled, "仅修改坐标，跳过落点、奖励、历史及随机数 %02d" % id)
	await _shot("teleport")
	_key(KEY_F3)
	await _settle()
	await _shot("summit")
	_edit(A, "move", 6)
	check.call(main.board._region_id == "summit" and client.room.seat == B and client.room.state.activePlayerId == B,
		"移动非操作席不拉走镜头或交接席位")
	_edit(B, "move", 34)
	await _act({"type":"rollMovement"})
	check.call(client.room.state.lastEvents.any(func(e: Dictionary) -> bool: return e.type == "playerMoved" and e.from == 34),
		"定位后从新地点继续按正式规则投骰移动")


func _test_choices() -> void:
	await _start(12)
	_edit(B, "clear")
	_edit(B, "stock")
	await _act({"type":"rollMovement"})
	_reject(B, "clear")
	_edit(B, "one")
	check.call(main.outcome_overlay.loot.get_child(0).get_node("Note").text == "50 → 100"
		and client.room.state.players[B].gold == 100 and client.room.state.lastEvents.is_empty(),
		"调整生命不抹掉金币收据的前后余额，也不重发奖励")
	_key(KEY_F3)
	await _settle()
	Pointer.click_button(main.local_menu.debug_panel.tile_select)
	_key(KEY_F3)
	await _settle()
	Pointer.click_button(main.game_menu)
	_key(KEY_ESCAPE)
	check.call(not main.local_menu.visible and main.outcome_overlay.is_visible_in_tree(),
		"在选择器中按 F3 收起后，隐藏的列表不拦截普通菜单的 Esc")
	await _act({"type":"acknowledgeTreasureReward"})
	var total: int = Catalog.load_catalog().scrolls.size() * 3 + 1
	check.call(client.room.state.phase.kind == "handOverflow" and main.overlay_host.hand_overlay.buttons.size() == total,
		"全套调试手牌加正式宝箱 1 张，全部可参与取舍")
	_reject(B, "clear")
	var drop: Array = client.room.state.players[B].scrolls.slice(0, total - 20).map(func(card): return card.instanceId)
	await _act({"type":"chooseHandDiscard", "instanceIds":drop})
	await _act({"type":"endTurn"})
	check.call(client.room.seat == A and client.room.state.players[B].scrolls.size() == 20
		and client.room.state.players[B].scrolls.all(_public_card) and main.roster._buttons.size() == 5,
		"超量调试手牌整理至 20 张，换席后全部为明牌")
	await _start(1)
	_edit(A, "clear")
	_edit(B, "clear")
	_edit(A, "grant", "disarm")
	_edit(B, "grant", "guard")
	_edit(B, "grant", "might")
	var id: String = client.room.state.players[A].scrolls.front().instanceId
	main.overlay_host.open_resources(A, id)
	_key(KEY_F3)
	await _settle()
	var panel = main.local_menu.debug_panel
	check.call(panel.commands.clear.disabled and panel.warning.text.contains("查看的卷轴"), "背包正在查看卷轴时禁止清空")
	_key(KEY_F3)
	main.inspect_overlay.close_requested.emit()
	await _act({"type":"useMapScroll", "instanceId":id})
	_reject(B, "clear")
	await _act({"type":"chooseScrollTarget", "targetId":B})
	_reject(B, "stock")
	_reject(B, "move", 6)
	_key(KEY_F3)
	await _settle()
	check.call(client.room.seat == B and client.room.state.activePlayerId == A and panel.commands.clear.disabled
		and panel.warning.text.contains("卷轴选择"), "缴械弃牌中锁定手牌，保留目标席及原行动者")
	_key(KEY_F3)
	var discard: String = client.room.state.players[B].scrolls.front().instanceId
	Pointer.click_button(main.outcome_overlay.loss.scrolls._buttons[discard])
	Pointer.click_button(main.outcome_overlay.loss.confirm)
	main._skip_playback()
	check.call(client.room.seat == A and client.room.state.players[B].scrolls.size() == 1
		and client.room.state.players[B].scrolls.all(_public_card), "受保护的选择仍能正常提交")
	await _start(1)
	var active: String = client.room.seat
	var target: String = A if active == B else B
	var gift_id: String = client.room.state.players[active].scrolls.front().instanceId
	await _act(Trading.proposal(target, {"scrollIds":[gift_id]}, {}))
	check.call(client.room.state.phase.kind == "tradeOffer" and client.room.seat == target, "赠礼等待收件人回应")
	_reject(A, "clear")
	_reject(B, "fill")
	await _test_encounter()
	var attacker: String = client.room.seat
	var battle = main.battle_panel
	Pointer.click_button(battle.hand.get_child(0))
	Pointer.click_button(battle.confirm)
	main._skip_playback()
	await _settle()
	check.call(client.room.seat != attacker and client.local_debug_reason(attacker, "clear").contains("已提交"),
		"攻方提交后交接防守席，已提交选择受到保护")
	_reject(attacker, "clear")
	Pointer.click_button(battle.confirm)
	check.call(client.room.state.lastEvents.any(func(e: Dictionary) -> bool: return e.type == "defenseRolled"),
		"保护已提交卷轴后攻防仍能完整结算")
	main._skip_playback()
	await _settle()
	check.call(client.room.state.phase.battle.hpB == 14 and client.room.state.players[B].hp == 20,
		"决斗内受伤 6 点保留独立的地图生命")
	_key(KEY_F3)
	await _settle()
	panel = main.local_menu.debug_panel
	Pointer.click_button(panel.commands.fill)
	check.call(panel.target == B and panel.stats.heart.text == "生命 20/26" and battle.side_b.bar.value == 20
		and battle.side_b.bar.max_value == 26 and client.room.state.players[B].hp == 26,
		"决斗二席补齐装备只增加上限差额，保留战斗损伤")
	_key(KEY_F3)
	await _settle()
	Pointer.click_button(battle.side_b.inspect_button)
	await _settle()
	check.call(main.inspect_overlay.visible and main.inspect_overlay.get_node("%HP").text == "20/26",
		"决斗档案与二席实际战斗血条一致")
	_edit(B, "one")
	check.call(main.inspect_overlay.get_node("%HP").text == "1/26" and battle.side_b.bar.value == 1
		and client.room.state.players[B].hp == 1, "二席濒死设置同步决斗、档案和地图生命")
	_edit(B, "heal")
	check.call(main.inspect_overlay.get_node("%HP").text == "26/26" and battle.side_b.bar.value == 26,
		"二席回满同步档案和决斗血条")
	_key(KEY_ESCAPE)


func _test_encounter() -> void:
	await _start(1)
	for seat: String in [A, B]:
		_edit(seat, "clear")
		_edit(seat, "move", 2)
		_edit(seat, "grant", "might")
	var game := client._local_host._game
	var state := game._state
	Encounters.start_encounter_decision(state, state.players[A], state.players[B], 2, game._data)
	client._publish_local_room()
	main._skip_playback()
	await _act({"type":"chooseEncounterIntent", "side":"a", "intent":"battle"})


func _test_reset() -> void:
	await _start(108)
	var opening: Array = client.room.state.players[A].scrolls.duplicate(true)
	_edit(A, "stock")
	_edit(B, "fill")
	_key(KEY_F3)
	await _settle()
	Pointer.click_button(main.local_menu.debug_panel.seats[A])
	Pointer.click_button(main.local_menu.debug_panel.scroll_select)
	await _act({"type":"restart", "seed":108})
	check.call(not main.local_menu.visible and main.local_menu.debug_panel == null
		and client.room.state.players[A].scrolls == opening and client.room.state.players[B].maxHp == 20,
		"同种子重开清除调试目标、选择器与所有改动")
	for size in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = size
		await _settle()
		_key(KEY_F3)
		await _settle()
		var panel = main.local_menu.debug_panel
		check.call(panel.target == B and panel.scroll_kind == "might" and panel.tile_id == 1
			and not panel.picker.visible and main.local_menu.get_global_rect().encloses(panel.get_global_rect())
			and panel.get_global_rect().encloses(panel.warning.get_global_rect()), "重开后面板重置且完整可见 %s" % size)
		Pointer.click_button(panel.close_button)
		check.call(not main.local_menu.visible, "不同画布可正常收起 %s" % size)
	_key(KEY_F3)
	main._on_leave_room()
	await _settle()
	check.call(not client.can_debug_local() and not client.edit_local_game(B, "heal").is_empty()
		and main.local_menu.debug_panel == null and main.local_menu.debug_button == null and not main.local_menu.visible,
		"离开释放面板和调试会话")
