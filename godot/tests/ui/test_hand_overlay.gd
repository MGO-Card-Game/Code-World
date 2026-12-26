extends "res://tests/support/client_scene_case.gd"

const HandPanel = preload("res://scripts/client/ui/overlays/hand_overlay.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const DECK := ["might", "guard", "breachDrum", "firstAidBandage", "precision", "leapForward", "headhuntOrder",
	"anywhereDoor", "plunder", "dodge", "guard", "frostNail", "frenzy", "remoteDice", "lastBastion",
	"somersault", "lightStrike", "shortRangeTeleportCharm", "battlefieldMedicine", "gameMeat"]
var panel: HandPanel
var game: Client.LocalGame


func run() -> void:
	_test_hand_input()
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
		await _expanded_hand()
		await _batch()
		await _sales()
		await _camp()
		for place in ["shop", "start", "forge"]:
			await _equipment_sale(place)
		if canvas.x == 960:
			for region: String in ["mountainside", "summit"]:
				await _sales(region)
				await _equipment_sale("shop", region)
	window.size = original
	main._process(0.0)
	main.set_process(processing)
	await _settle()


func _test_hand_input() -> void:
	var player := {"name":"甲", "gold":15, "scrolls":[
		{"instanceId":"old", "kind":"might"}, {"instanceId":"other", "kind":"might"},
		{"instanceId":"secret", "hidden":true}, {"instanceId":"temp", "temporary":true}]}
	var snapshot := {"turn":4, "players":{"a":player}, "phase":{"kind":"handOverflow",
		"choice":{"playerId":"a", "cards":[{"instanceId":"new", "kind":"might"}]}}}
	var copy := snapshot.duplicate(true)
	var hand := HandPanel.HandInput.new(snapshot, "a", 0)
	check.call(hand.cards.keys() == ["new", "old", "other"] and hand.new_ids == ["new"]
		and hand.key == ["handOverflow", 4, "a", "a", 20, false, ["new", "old", "other"]], "新旧同名牌按实例排序，临时牌和牌背不进入选牌")
	check.call(not hand.can_confirm(1, 1) and hand.can_confirm(2, 1), "取舍须满足容量")
	var waiting := HandPanel.HandInput.new(snapshot, "b", 0)
	check.call(not waiting.mine and waiting.cards.is_empty() and waiting.new_ids.is_empty()
		and not waiting.can_confirm(1, 20) and snapshot == copy, "旁观输入不留牌或新牌 ID，不改原快照")
	snapshot.phase = {"kind":"mapEventNotice"}
	var exchange := HandPanel.HandInput.new(snapshot, "a", 1)
	check.call(exchange.capped("other", {"old":true}) and not exchange.capped("old", {"old":true})
		and exchange.can_confirm(1, 20) and not exchange.can_confirm(2, 20), "置换满额只可取消已选牌，数量必须相等")
	snapshot.phase = {"kind":"shop"}
	var sale := HandPanel.HandInput.new(snapshot, "a", 0)
	check.call(sale.key != exchange.key and sale.can_confirm(1, 0) and not sale.can_confirm(0, 20),
		"出售不借用置换草稿或限额，也不允许空选")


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
		and not panel.back.is_visible_in_tree() and panel.back.accessibility_description.is_empty()
		and panel.confirm.accessibility_description.is_empty() and panel.summary.text.is_empty(), "观察席只有等候提示，不保留上个玩家的牌面和选择")
	await _shot("waiting")
	await _four_players()
	_refresh_same()
	await _settle()
	var new_id: String = client.room.state.phase.choice.cards[0].instanceId
	var old: String = hero.scrolls[3].instanceId
	await _click(panel.buttons[old])
	check.call(not panel.confirm.disabled and panel.buttons[old].button_pressed, "选中旧牌")
	check.call(panel.back.accessibility_description.contains(panel.buttons[new_id].card_name)
		and panel.confirm.accessibility_description.contains(panel.buttons[old].card_name),
		"放弃新牌与确认弃牌分别读出对应实例名")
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


func _expanded_hand() -> void:
	_start()
	var state := game._state
	var seat: String = state.activePlayerId
	var player: Dictionary = state.players[seat]
	player.blessings = [{"kind":"warTycoon", "instanceId":"tycoon"}]
	_fill(player, 20)
	for i in 5:
		Resources.grant_scroll(state, player, game._data, "might")
	state.lastEvents.clear()
	await _refresh()
	check.call(main.roster.hand_count.text.contains("25 / 25")
		and main.roster.hand_count.get_theme_color("font_color") == panel.Palette.DANGER, "战争财阀满手为 25 张")
	state.phase = {"kind":"handOverflow", "choice":{"playerId":seat, "resume":{"kind":"turnComplete"},
		"cards":[{"kind":"might","instanceId":"new1"}, {"kind":"guard","instanceId":"new2"}]}}
	await _refresh()
	_fits(27)
	check.call(panel._count.text.contains("25 / 25") and panel._hint.text.contains("至少弃掉 2 张"), "扩容后两张奖励共同取舍")
	await _shot("war-tycoon-full")
	await _click(panel.back)
	var current := game._state
	current.phase = {"kind":"blessingChoice", "choice":{"source":"tile", "winnerId":seat, "tileLabel":"圣坛",
		"offered":{"kind":"midasTouch","instanceId":"newBlessing"}}}
	await _refresh()
	var comparison = main.outcome_overlay.comparison
	var replace: Button = comparison.buttons["tycoon"]
	replace.grab_focus()
	await _settle()
	check.call(comparison.hint.text.contains("手牌上限 25 → 20") and comparison.hint.text.contains("需弃掉 5 张卷轴"),
		"换下战争财阀前显示上限变化和需要弃掉的数量")
	await _shot("war-tycoon-preview")
	await _click(replace)
	_fits(25)
	check.call(panel.visible and not panel.back.visible and panel._new_ids.is_empty()
		and panel._hint.text.contains("至少弃掉 5 张"), "换下赐福后按原手牌显示，不能误放弃新牌")
	await _shot("war-tycoon-discard")
	for i in 5:
		await _click(panel.buttons[player.scrolls[i].instanceId])
	check.call(not panel.confirm.disabled and panel.summary.text.contains("20 / 20"), "选足五张恢复原上限")
	await _click(panel.confirm)
	check.call(not panel.visible and main.roster.hand_count.text.contains("20 / 20"), "取舍后恢复原上限与棋盘")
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


func _sales(region := "foothill") -> void:
	_start()
	var prefix := "" if region == "foothill" else region + "-"
	var state := game._state
	var hero: Dictionary = state.players[client.room.seat]
	var initial := 180 if region == "foothill" else 400
	hero.gold = initial
	_fill(hero, 20)
	if region != "foothill":
		var tile: Dictionary = state.map.tiles.filter(func(t): return t.type == "shop" and t.region == region).front()
		hero.position = tile.id - 1
		hero.forcedMovementRoll = 1
		main.board.reset_selection()
	var ids: Array = hero.scrolls.map(func(c): return c.instanceId)
	await _refresh()
	await _click(main.router.movement_die)
	var shop = main.shop_casino_overlay
	check.call(shop.counter.place == region and shop.counter.market.merchant.is_visible_in_tree() and shop.options.buttons["offer-0"].disabled
		and shop.counter.balance_hint.text.contains("手牌已满"), "商栈满手时只拦截卷轴购买")
	await _shot(prefix + "shelf")
	await _click(shop.counter.market.merchant)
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
	check.call(panel.summary.text.contains("85 金币") and panel._hint.text.contains(str(initial + 85)) and panel.buttons[ids[2]].button_pressed,
		"四档回收合计与到账预览，刷新保留选择")
	await _shot(prefix + "sale")
	var first_button := panel.confirm.get_global_rect()
	await _click(panel.confirm)
	check.call(panel._review and panel.back.has_focus() and panel.summary.text.contains("SR × 1、PR × 1")
		and panel.confirm.text.contains("+85 金币")
		and panel.confirm.accessibility_description.contains("无法撤销")
		and panel.confirm.accessibility_description.contains(panel.buttons[ids[7]].card_name)
		and not first_button.intersects(panel.confirm.get_global_rect()) and game._state.players[hero.id].gold == initial,
		"稀有牌列明张数，二次确认按钮避开原点击位置，默认聚焦返回")
	await _shot(prefix + "confirm")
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
		and shop.scenery.note.text == "%d  →  %d" % [initial, initial + 85]
		and shop.scenery.place == region, "出售到账显示正值和原余额 " + region)
	check.call(_cue_matches(main.playback.queue.current_event().id, &"sell", main.audio.event_audio.SELL),
		"批量卖出卷轴时使用卖出声")
	await _shot(prefix + "paid")
	main._skip_playback()
	await _settle()
	var after: Dictionary = game._state.players[hero.id]
	check.call(not panel.visible and shop.visible and not shop.counter.market.menu.visible and after.gold == initial + 85 and after.scrolls.size() == 16
		and not shop.options.buttons["offer-0"].disabled and not game._state.phase.shop.offers[0].get("sold", false),
		"批量到账一次，货架原样恢复，空出位置后可购买")
	await _click(shop.counter.market.merchant)
	await _click(shop.counter.sell)
	await _click(panel.buttons[ids[1]])
	_key(KEY_ESCAPE)
	await _settle()
	check.call(not panel.visible and shop.visible and game._state.players[hero.id].gold == initial + 85, "取消出售不改变手牌和余额")
	check.call(shop.counter.sell.has_focus(), "取消出售后回到店主菜单")
	_key(KEY_ESCAPE)
	await _settle()
	await _click(shop.leave_shop)
	main._on_leave_room()


func _equipment_sale(place: String, region := "foothill") -> void:
	_start()
	var label := place if region == "foothill" else region
	var state := game._state
	var hero: Dictionary = state.players[client.room.seat]
	hero.gold = 180
	hero.blessings = [{"kind":"midasTouch", "instanceId":"gold"}]
	for kind in ["oniBladeAwakened", "turtleShell", "headwindBoots", "charm", "charm"]:
		var item := {"kind":kind, "instanceId":str(hero.equipment.size())}
		if kind == "oniBladeAwakened":
			item.inscription = "might"
		Resources.apply_equipment_stats(state, hero, item, game._data)
	var tile: Dictionary = state.map.tiles.filter(func(t): return t.type == place and (place != "shop" or t.region == region)).front()
	hero.position = tile.id
	Tiles.resolve_tile(state, tile, false, game._data)
	await _refresh()
	var shop = main.shop_casino_overlay
	var forge = main.overlay_host.forge_overlay
	var sale = main.overlay_host.equipment_sale
	var entry: Button = forge.recycle if place == "forge" else shop.counter.recycle
	if place == "start":
		await _click(main.router.camp_shop)
	elif place == "shop":
		await _click(shop.counter.market.merchant)
	check.call(entry.is_visible_in_tree() and not entry.disabled and main.get_global_rect().encloses(entry.get_global_rect()),
		place + " 可从柜台打开装备回收")
	await _shot("equipment-" + label)
	await _click(entry)
	if not sale.is_visible_in_tree():
		check.call(false, place + " 回收面板未打开")
		main._on_leave_room()
		return
	var second: Button = sale.slots.get_child(4)
	var price: int = second.amount
	check.call(sale.confirm.disabled and price == sale.slots.get_child(3).amount
		and main.get_global_rect().encloses(sale.get_global_rect()) and not sale.body_scroll.get_v_scroll_bar().visible,
		place + " 初始不选中装备，同名饰品同价")
	await _click(sale.slots.get_child(0))
	check.call(sale.warning.text.contains("铭刻") and sale.wallet.text.contains("点石成金")
		and sale.description.text.contains("里·鬼切") and not sale.body_scroll.get_v_scroll_bar().visible, "铭刻装备回收前展示提醒和实收")
	check.call(sale.confirm.text.contains("里·鬼切") and sale.confirm.accessibility_description.contains("铭刻「力量卷轴」")
		and sale.confirm.accessibility_description.contains("强化") and sale.confirm.accessibility_description.contains("无法撤销")
		and not sale.confirm.accessibility_description.contains("湖中女神"), "确认回收前只读出当前装备会失去的加成")
	await _shot("equipment-quote-" + label)
	await _click(sale.slots.get_child(1))
	check.call(sale.delta.text.contains("移动 2D4 → 2D6"), "回收龟壳后可恢复移动骰面")
	check.call(not sale.confirm.accessibility_description.contains("强化") and not sale.confirm.text.contains("里·鬼切"),
		"切换到普通装备时清除上一件的铭刻和强化警告")
	_key(KEY_ESCAPE)
	await _settle()
	check.call(not sale.visible and entry.is_visible_in_tree() and hero.gold == 180 and hero.equipment.size() == 5, "取消回收不卸装备")
	check.call(entry.has_focus() and sale.confirm.accessibility_description.is_empty() and sale.description.accessibility_name.is_empty()
		and second.tooltip_text.is_empty(), "取消时恢复回收入口焦点并清除旧报价")
	await _click(entry)
	await _click(second)
	_refresh_same()
	await _settle()
	check.call(second.amount == price and second.button_pressed and sale.delta.text.contains("28/28 → 24/24")
		and sale.confirm.text.contains("+%d 金币" % price), "重开和重复广播保持报价，预览扣除生命上限")
	await _shot("equipment-remove-" + label)
	main._on_decision_request_pending(true)
	check.call(sale.confirm.disabled and sale.back.disabled and second.disabled, "等待房主确认时锁定选择")
	_key(KEY_ESCAPE)
	check.call(sale.is_visible_in_tree() and second.button_pressed and not main.local_menu.visible
		and hero.gold == 180 and hero.equipment.size() == 5, "回收等待期间 Esc 不撤单也不打开下层菜单")
	main._on_decision_request_pending(false)
	Pointer.click_button(sale.confirm)
	check.call(shop.scenery.is_visible_in_tree() and not sale.visible and shop.scenery.amount.text.contains("生命上限"),
		"卸下生命装备时保留店内背景，先显示生命上限变化")
	for step in 15:
		if shop.scenery.playing() and shop.scenery.amount.text.contains("回收装备"):
			break
		main._process(0.08 / main._presentation_rate)
	check.call(shop.scenery.playing() and shop.scenery.amount.text == "回收装备  +%d 金币" % price
		and shop.scenery.note.text == "180  →  %d" % (180 + price), "播放回收实收金额和余额")
	check.call(_cue_matches(main.playback.queue.current_event().id, &"sell", main.audio.event_audio.SELL),
		"回收装备在实际到账时使用卖出声")
	main._skip_playback()
	await _settle()
	var after: Dictionary = game._state.players[hero.id]
	var returned := entry.is_visible_in_tree()
	if place == "shop":
		returned = shop.counter.market.merchant.is_visible_in_tree() and not shop.counter.market.menu.visible \
			and shop.scenery.place == region and shop.counter.place == region
	check.call(returned and not sale.visible and after.gold == 180 + price and after.equipment.size() == 4
		and after.hp == 24 and after.equipment.back().instanceId == "3", place + " 回收后返回原柜台，实收与预览一致")
	if place == "forge":
		await _click(forge.slots.get_child(1))
		await _click(forge.submit)
		check.call(game._state.phase.forge.has("receipt") and forge.recycle.is_visible_in_tree(), "回收后仍可加工，加工后也能回收")
		await _click(entry)
		await _click(sale.slots.get_child(1))
		await _click(sale.confirm)
		check.call(forge.preview.text.contains("已回收") and not forge.submit.visible and not forge.stage.visible,
			"回收刚加工的装备后不再显示旧装备，不能二次加工")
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
	after.scrolls[1].kind = "weakness"
	await _refresh()
	await _click(shop.counter.sell)
	check.call(panel.visible and panel.buttons.size() == 5, "少量手牌仍可按实例多选")
	if panel.visible:
		await _click(panel.buttons[after.scrolls[1].instanceId])
		check.call(panel.preview.category_icon.texture == HandPanel.Sprites.scaled("skull", 24) and panel._type.text.contains("鬼牌")
			and panel._type.text.contains("1 金币") and panel._price_strip.visible and panel.summary.text.contains("共 1 金币"),
			"鬼牌回收价、勾选金额与预览一致")
		_fits(5)
		await _shot("few")
		for i in [0, 2, 3, 4]:
			await _click(panel.buttons[after.scrolls[i].instanceId])
		await _click(panel.confirm)
	check.call(shop.counter.sell.disabled and shop.visible and game._state.players[hero.id].scrolls.is_empty()
		and game._state.players[hero.id].gold == 186, "鬼牌与低级牌一起售出，空手牌禁止重复出售")
	main._on_leave_room()
