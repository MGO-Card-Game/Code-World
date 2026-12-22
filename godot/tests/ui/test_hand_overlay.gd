extends "res://tests/support/client_scene_case.gd"

const HandPanel = preload("res://scripts/client/ui/overlays/hand_overlay.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const DECK := ["might", "guard", "breachDrum", "firstAidBandage", "precision", "leapForward", "headhuntOrder",
	"anywhereDoor", "plunder", "dodge", "guard", "frostNail", "frenzy", "remoteDice", "lastBastion",
	"somersault", "lightStrike", "shortRangeTeleportCharm", "battlefieldMedicine", "gameMeat"]
var panel: HandPanel
var game: Client.LocalGame


func run() -> void:
	var original := window.size
	var processing := main.is_processing()
	main.set_process(false)
	label_size = true
	settle_frames = 5
	panel = main.overlay_host.hand_overlay
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720)]:
		window.size = canvas
		main._process(0.0)
		await _settle()
		await _draw_full()
		await _batch()
		await _sales()
		await _camp()
	window.size = original
	main._process(0.0)
	main.set_process(processing)
	await _settle()


func _start() -> void:
	client.start_local_game(10)
	main._skip_playback()
	game = client._local_host._game


func _fill(hero: Dictionary, count: int) -> void:
	hero.scrolls.clear()
	for i in count:
		Resources.grant_scroll(game._state, hero, game._data, DECK[i])
	game._state.lastEvents.clear()


func _refresh() -> void:
	client._publish_local_room()
	main._skip_playback()
	await _settle()


func _click(button: Button) -> void:
	Pointer.click_button(button)
	main._skip_playback()
	await _settle()


func _fits(n: int) -> void:
	var frame := panel.get_global_rect()
	var inside: bool = main.get_global_rect().encloses(frame) and not frame.intersects(main.game_menu.get_global_rect())
	for control: Control in [panel.confirm, panel.back, panel.preview, panel.description, panel.summary]:
		inside = inside and frame.encloses(control.get_global_rect())
	var area := panel._viewport.get_global_rect()
	for card: Button in panel.buttons.values():
		inside = inside and area.encloses(card.face.get_global_rect())
	check.call(inside and panel.buttons.size() == n and not panel._viewport.get_v_scroll_bar().visible,
		"一屏容纳预览、操作和 %d 张卷轴 %s %s" % [n, frame, area])


func _draw_full() -> void:
	_start()
	var state := game._state
	var next: String = state.turnOrder[1]
	var hero: Dictionary = state.players[next]
	hero.hasCompletedTurn = true
	_fill(hero, 20)
	state.phase = {"kind":"turnComplete"}
	await _refresh()
	await _click(main.router.end_turn)
	check.call(client.room.seat == next and panel.is_visible_in_tree() and panel.confirm.disabled
		and client.room.state.phase.kind == "handOverflow", "补牌超限后交给收牌席")
	if not panel.is_visible_in_tree(): return
	_fits(21)
	await _shot("overflow")
	var other: String = state.activePlayerId
	panel.set_game_state(game.view_for(other), other, main.playback, [], false)
	await _settle()
	check.call(panel.waiting.is_visible_in_tree() and panel.buttons.is_empty() and not panel.preview.is_visible_in_tree()
		and not panel.back.is_visible_in_tree(), "观察席只有等候提示，不保留上个玩家的牌面和选择")
	await _shot("waiting")
	await _four_players()
	_refresh_same()
	await _settle()
	var new_id: String = client.room.state.phase.choice.cards[0].instanceId
	var old: String = hero.scrolls[3].instanceId
	await _click(panel.buttons[old])
	check.call(not panel.confirm.disabled and panel.buttons[old].button_pressed, "选中旧牌")
	main._on_decision_request_pending(true)
	check.call(panel.confirm.disabled and panel.back.disabled and panel.buttons[old].disabled, "等待服务器时锁住取舍和快速放弃")
	main._on_decision_request_pending(false)
	await _click(panel.minimize)
	check.call(main.router.restore.visible and not main.router.movement_die.visible, "取舍可暂时收起，不得越过取舍投骰")
	await _click(main.router.restore)
	_refresh_same()
	check.call(panel.buttons[old].button_pressed and panel._selected.size() == 1, "恢复和重复广播保留取舍")
	await _shot("discard")
	await _click(panel.confirm)
	var kept: Array = client.room.state.players[next].scrolls.map(func(c): return c.instanceId)
	check.call(kept.size() == 20 and old not in kept and new_id in kept and main.router.movement_die.visible,
		"保留抽到的卷轴并恢复正常投骰")
	check.call(main.roster.hand_count.text.contains("20 / 20") and main.roster.hand_count.get_theme_color("font_color") == panel.Palette.DANGER, "满手为红色")
	await _shot("hand-limit")
	main._on_leave_room()


func _refresh_same() -> void:
	client.room_changed.emit(client.room)


func _four_players() -> void:
	var rules := game._data.duplicate(true)
	rules.pools.regions.foothill.events = [["requisition", 1]]
	var four := Client.LocalGame.new(108, {}, ["player1", "player2", "player3", "player4"], rules)
	var state := four._state
	var owner: String = state.activePlayerId
	var hero: Dictionary = state.players[owner]
	hero.scrolls.clear()
	for kind: String in DECK:
		Resources.grant_scroll(state, hero, rules, kind)
	hero.forcedMovementRoll = 2
	state.map.tiles[3].type = "event"
	if not four.submit(owner, {"type":"rollMovement"}) or not four.submit(owner, {"type":"acknowledgeMapEvent"}) \
			or four._state.phase.kind != "handOverflow":
		check.call(false, "四人征用超限")
		return
	panel.set_game_state(four.view_for(owner), owner, main.playback, [], false)
	await _settle()
	_fits(23)
	await _click(panel.buttons[panel._new_ids[0]])
	await _click(panel.buttons[hero.scrolls[2].instanceId])
	check.call(panel.confirm.disabled and panel.summary.text.contains("还需选择 1 张"), "未满足弃牌数量时不能提交")
	await _click(panel.buttons[hero.scrolls[5].instanceId])
	check.call(not panel.confirm.disabled and panel.summary.text.contains("保留 20 / 20"), "四人征用可混选新旧三张")
	await _shot("four")


func _batch() -> void:
	_start()
	var state := game._state
	var hero: Dictionary = state.players[client.room.seat]
	_fill(hero, 19)
	hero.forcedMovementRoll = 2
	state.map.tiles[3].type = "event"
	game._data = game._data.duplicate(true)
	game._data.pools.regions.foothill.events = [["campfire", 1]]
	await _refresh()
	check.call(main.roster.hand_count.get_theme_color("font_color") == panel.Palette.GOLD, "接近上限时手牌计数为金色")
	await _click(main.router.movement_die)
	var event = main.map_event_overlay
	check.call(event.visible and event.options.buttons.ack.text == "整理手牌" and not panel.visible,
		"篝火先显示领牌，提示下一步整理手牌")
	await _shot("campfire")
	await _click(event.options.buttons.ack)
	check.call(panel.visible and panel._new_ids.size() == 2 and panel.back.text.contains("2 张"), "一键放弃整批新牌")
	if panel.visible:
		_fits(21)
		await _click(panel.buttons[panel._new_ids[0]])
		await _shot("batch")
		await _click(panel.reset)
		check.call(panel.confirm.disabled and panel._selected.is_empty(), "清空不提交")
		await _click(panel.back)
		check.call(game._state.phase.kind == "turnComplete" and game._state.players[hero.id].scrolls == hero.scrolls,
			"放弃整批卷轴后保留原 19 张")
	main._on_leave_room()


func _sales() -> void:
	_start()
	var state := game._state
	var hero: Dictionary = state.players[client.room.seat]
	hero.gold = 180
	_fill(hero, 20)
	var ids: Array = hero.scrolls.map(func(c): return c.instanceId)
	await _refresh()
	await _click(main.router.movement_die)
	var shop = main.shop_casino_overlay
	check.call(shop.counter.sell.is_visible_in_tree() and shop.options.buttons["offer-0"].disabled
		and shop.counter.balance_hint.text.contains("手牌已满"), "商栈满手时只拦截卷轴购买")
	await _shot("shelf")
	await _click(shop.counter.sell)
	if not panel.is_visible_in_tree():
		check.call(false, "未打开出售面板")
		return
	_fits(20)
	check.call(panel.confirm.disabled and not shop.visible and shop.scenery.visible, "出售沿用商栈背景，不能空选")
	await _click(panel.buttons[ids[0]])
	await _click(panel.buttons[ids[2]])
	await _click(panel.buttons[ids[6]])
	await _click(panel.buttons[ids[7]])
	_refresh_same()
	await _settle()
	check.call(panel.summary.text.contains("85 金币") and panel._hint.text.contains("265") and panel.buttons[ids[2]].button_pressed,
		"四档回收合计与到账预览，刷新保留选择")
	await _shot("sale")
	var first_button := panel.confirm.get_global_rect()
	await _click(panel.confirm)
	check.call(panel._review and panel.back.has_focus() and panel.summary.text.contains("SR ×1、PR ×1")
		and panel.confirm.text.contains("+85 金币")
		and not first_button.intersects(panel.confirm.get_global_rect()) and game._state.players[hero.id].gold == 180,
		"稀有牌列明张数，二次确认按钮避开原点击位置，默认聚焦返回")
	await _shot("confirm")
	_key(KEY_ESCAPE)
	await _settle()
	check.call(panel.visible and not panel._review and panel._selected.size() == 4, "取消稀有确认保留草稿")
	await _click(panel.confirm)
	main._on_decision_request_pending(true)
	check.call(panel.confirm.disabled and panel.back.disabled and panel._review, "出售结果未到时不能再次点击")
	main._on_decision_request_pending(false)
	Pointer.click_button(panel.confirm)
	main._process(0.12 / main._presentation_rate)
	await _settle()
	check.call(shop.scenery.playing() and shop.scenery.amount.text.contains("+85 金币")
		and shop.scenery.note.text == "180  →  265", "出售到账显示正值和原余额")
	await _shot("paid")
	main._skip_playback()
	await _settle()
	var after: Dictionary = game._state.players[hero.id]
	check.call(not panel.visible and shop.visible and after.gold == 265 and after.scrolls.size() == 16
		and not shop.options.buttons["offer-0"].disabled and not game._state.phase.shop.offers[0].get("sold", false),
		"批量到账一次，货架原样恢复，空出位置后可购买")
	await _click(shop.counter.sell)
	await _click(panel.buttons[ids[1]])
	_key(KEY_ESCAPE)
	await _settle()
	check.call(not panel.visible and shop.visible and game._state.players[hero.id].gold == 265, "取消出售不改变手牌和余额")
	await _click(shop.leave_shop)
	main._on_leave_room()


func _camp() -> void:
	_start()
	var state := game._state
	var hero: Dictionary = state.players[client.room.seat]
	hero.gold = 150 + game._data.economy.shop.scroll.price
	hero.name = "旅者".repeat(8)
	state.phase = {"kind":"turnComplete"}
	_fill(hero, 19)
	await _refresh()
	await _click(main.router.camp_shop)
	var shop = main.shop_casino_overlay
	if not shop.visible:
		check.call(false, "营地旅商未打开")
		main._on_leave_room()
		return
	check.call(shop.counter.status.text.begins_with("手牌 19/20") and shop.counter.status.size.x > 85
		and not shop.counter.status.get_global_rect().intersects(shop.counter.sell.get_global_rect()), "最长昵称仍保留容量提示和出售按钮")
	await _shot("camp-long")
	hero.name = "苍湖旅者"
	await _refresh()
	await _click(shop.options.buttons.scroll)
	check.call(shop.showing_rewards() and shop.options.buttons.scroll.disabled and shop.receipt_sell.is_visible_in_tree()
		and main.get_global_rect().encloses(shop.receipt_sell.get_global_rect()), "旅商购入第 20 张后可在回执直接出售")
	await _shot("receipt")
	await _click(shop.receipt_sell)
	if panel.visible:
		await _click(panel.buttons[hero.scrolls[0].instanceId])
		await _click(panel.confirm)
	var after: Dictionary = game._state.players[hero.id]
	check.call(after.gold == 155 and after.scrolls.size() == 19 and shop.counter.sell.is_visible_in_tree()
		and not shop.options.buttons.scroll.disabled and not shop.showing_rewards(), "出售后回到旅商柜台，恢复购买")
	await _shot("camp-shop")
	after.scrolls.resize(5)
	await _refresh()
	await _click(shop.counter.sell)
	check.call(panel.visible and panel.buttons.size() == 5, "少量手牌仍可按实例多选")
	if panel.visible:
		await _click(panel.buttons[after.scrolls[1].instanceId])
		_fits(5)
		await _shot("few")
		for i in [0, 2, 3, 4]:
			await _click(panel.buttons[after.scrolls[i].instanceId])
		await _click(panel.confirm)
	check.call(shop.counter.sell.disabled and shop.visible and game._state.players[hero.id].scrolls.is_empty()
		and game._state.players[hero.id].gold == 200, "一次卖完低级牌，空手牌禁止重复出售")
	main._on_leave_room()
