extends "res://tests/support/client_scene_case.gd"

const Pve = preload("res://scripts/shared/rules/pve.gd")
const View = preload("res://scripts/client/ui/overlays/pve_reward_view.gd")
const Sim = preload("res://tests/support/room_simulation.gd")
const A := "player1"
const B := "player2"
const HIT := {"type":"submitScrollChoice", "side":"a", "instanceIds":[]}

var view: View


func run() -> void:
	view = main.outcome_overlay.victory
	var old_size := window.size
	var old_mode := window.content_scale_mode
	var processing := main.is_processing()
	main.set_process(false)
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	label_size = true
	for canvas: Vector2i in [Vector2i(960,540), Vector2i(1280,720), Vector2i(1920,1080)]:
		window.size = canvas
		await _settle()
		await _elite()
		await _equipment()
		if canvas.x == 960:
			await _boss()
			await _full_hand()
			await _spectator()
			await _catalog_layout()
	window.size = old_size
	window.content_scale_mode = old_mode
	main.set_process(processing)
	await _settle()


func _capture(label: String) -> void:
	if not capture.is_valid():
		return
	await main.get_tree().create_timer(0.36).timeout
	await _shot(label)


func _click(button: Button) -> void:
	Pointer.click_button(button)
	await _settle()


## 使用最挤的四行总览高度和固定卡宽检查所有可抽物品，防止改文案后发生裁切。
func _catalog_layout() -> void:
	var samples := Control.new()
	samples.modulate.a = 0
	samples.position = Vector2(88, 151)
	samples.size = Vector2(784, 304)
	var tooltip := View.Tooltip.new(true)
	samples.add_child(tooltip)
	samples.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED
	main.add_child(samples)
	var pool: Dictionary = View.Rules.load_rules().pools
	for kind: String in pool.scrolls + pool.equipment:
		var row := View.Row.new()
		row.size = Vector2(View.Row.WIDTH, 76)
		samples.add_child(row)
		if kind in pool.scrolls:
			row.present_item(View.Sprites.scroll_thumbnail(kind), View.Catalog.scroll_info(kind), "已选定", View.Row.Mode.DETAILS)
			var card := View.Card.new(kind)
			samples.add_child(card)
			tooltip.bind(card, View.Catalog.scroll_info(kind))
		else:
			row.present_item(View.ShopArt.icon(kind), View.Catalog.equipment_info(kind), "待取舍", View.Row.Mode.PENDING)
	await _settle()
	Pointer.shift(window, true)
	for sample in samples.get_children():
		if sample is View.Card:
			sample.grab_focus()
			var info := View.Catalog.scroll_info(sample.kind)
			var annotated: bool = not info.keywords.is_empty() or not info.get("terms", []).is_empty()
			check.call(tooltip.visible == annotated and (not annotated or (tooltip.secondary.position.y >= 44
				and tooltip.secondary.end.y < samples.position.y and window.get_visible_rect().encloses(tooltip.secondary))),
				"最小画布展开释义不遮挡工具栏和候选牌 " + sample.kind)
			check.call(sample.effect.get_content_height() <= sample.effect.size.y and sample.effect.get_visible_line_count() == sample.effect.get_line_count()
				and sample.effect.get_rect().end.y < View.Card.HEIGHT - 8, "三选一卡面完整展示 " + sample.kind)
		elif sample is View.Row:
			check.call(sample.badge.get_rect().end.x <= sample.status.position.x
				and sample.note.get_visible_line_count() == sample.note.get_line_count()
				and sample.note.get_rect().end.y <= sample.size.y - 4, "奖励行文字无重叠和截断 " + sample.caption.text)
	Pointer.shift(window, false)
	samples.queue_free()
	await _settle()


func _bounds(label: String) -> void:
	var area: Rect2 = main.outcome_overlay.body_scroll.get_global_rect()
	var footer := view.footer.get_global_rect()
	var in_view := area.encloses(view.get_global_rect()) and Rect2(Vector2.ZERO, window.size).encloses(footer)
	check.call(in_view and not area.intersects(footer) and not main.outcome_overlay.body_scroll.get_v_scroll_bar().visible,
		label + " 物品、卡面、固定操作区完整可见 " + str(window.size))
	if view.cards.visible:
		for card: View.Card in view.cards.get_children():
			check.call(card.face.get_global_rect().encloses(card.effect.get_global_rect())
				and card.effect.get_visible_line_count() == card.effect.get_line_count()
				and card.effect.get_parsed_text().replace("\u2060", "") == View.Catalog.scroll_info(card.kind).description,
				label + " 卡面展示完整效果 " + card.kind)
	else:
		var center := view.get_viewport_rect().get_center().x
		for control: Control in [main.outcome_overlay.kicker, main.outcome_overlay.title, view.overview, view.confirm]:
			check.call(absf(control.get_global_rect().get_center().x - center) <= 1, label + " 战利品总览居中 " + str(control))
		for row: View.Row in view.overview.get_children():
			if row.visible:
				check.call(absf(row.get_global_rect().get_center().x - center) <= 1
					and row.get_global_rect().encloses(row.note.get_global_rect())
					and row.note.get_visible_line_count() == row.note.get_line_count(), label + " 完整说明 " + row.caption.text)


func _elite() -> void:
	client.start_local_game(312)
	main._skip_playback()
	await _settle()
	Pointer.click_button(main.router.movement_die)
	main._skip_playback()
	for i in 40:
		if client.room.state.phase.kind != "battle": break
		client.dispatch(HIT)
		main._skip_playback()
	await _settle()
	check.call(client.room.seat == B and view.overview.is_visible_in_tree() and view.coins.caption.text == "+60 金币"
		and view.coins.note.text.contains("词条 +10") and view.gear.visible and not view.blessing.visible
		and view.scroll.note.text.contains("至少一张 SR") and view.confirm.disabled, "本机换席后展示精英战利品与保底")
	var phase: Dictionary = client.room.state.phase.duplicate(true)
	if phase.kind != "pveReward":
		main._on_leave_room()
		return
	var before: int = client.room.state.players[B].scrolls.size()
	check.call(view.confirm.text == "继续" and view.scroll.status.text == "待选择"
		and view.confirm.accessibility_description == "先选择或跳过卷轴", "总览保留后续动作，说明未完成的步骤")
	_bounds("精英总览")
	await _capture("elite")
	await _click(view.scroll)
	_bounds("精英选牌")
	check.call(view.cards.visible and view.confirm.disabled and view.cards.get_children().map(func(c): return c.kind) == phase.notice.scrollOptions,
		"三张候选与房主顺序相同，未选择不能确认")
	if view.cards.get_child_count() != 3:
		main._on_leave_room()
		return
	check.call(view.cards.get_child(0).has_focus() and view.confirm.text == "请先选一张卷轴"
		and view.skip.text == "跳过卷轴" and view.skip.accessibility_description.contains("保留其他奖励"),
		"三选一先聚焦第一张，跳过明确只放弃卷轴")
	await _capture("cards")
	var card: View.Card = view.cards.get_child(1)
	await _click(card)
	check.call(card.selected and not view.confirm.disabled and client.room.state.phase == phase, "点击只预选，不发牌")
	await _click(view.bag)
	check.call(main.inspect_overlay.is_visible_in_tree() and not view.is_visible_in_tree()
		and main.inspect_overlay.inventory.scroll_buttons.size() == before, "行囊显示原手牌")
	_key(KEY_ESCAPE)
	await _settle()
	check.call(view.cards.is_visible_in_tree() and card.selected and not main.inspect_overlay.visible and view.bag.has_focus(),
		"关闭行囊恢复预选与行囊入口焦点")
	await _click(main.outcome_overlay.minimize)
	check.call(not main.overlay_host.visible and main.router.restore.visible, "最小化保留选牌入口")
	await _click(main.router.restore)
	client._publish_local_room()
	check.call(view.cards.is_visible_in_tree() and card == view.cards.get_child(1) and card.selected, "恢复及重复广播保留同一组三张")
	_key(KEY_ESCAPE)
	await _settle()
	check.call(view.overview.is_visible_in_tree() and client.room.state.phase == phase and not main.local_menu.visible, "Esc 返回，不跳过")
	check.call(view.scroll.has_focus(), "Esc 只返回奖励总览的原条目")
	_key(KEY_ENTER)
	await _settle()
	check.call(card.has_focus() and card.selected and client.room.state.phase == phase, "键盘再次展开时聚焦原预选")
	_key(KEY_RIGHT)
	_key(KEY_ENTER)
	await _settle()
	var focused := view.cards.get_child(2)
	Pointer.shift(window, true)
	check.call(view.tooltip.visible and view.tooltip.source == focused
		and view.tooltip.rules.get_parsed_text().contains("防守方骰点总值"), "键盘聚焦卸甲，Shift 展开防御总值")
	Pointer.shift(window, false)
	check.call(view.tooltip.rules.get_parsed_text() == "Shift 按住展示更多", "松开 Shift 后还原查看规则提示")
	check.call(view.cards.get_child(2).has_focus() and view.confirm.accessibility_description.contains(
		View.Catalog.scroll_name(phase.notice.scrollOptions[2])) and client.room.state.phase == phase,
		"方向键和回车只更新预选，确认前不发牌")
	await _click(view.cards.get_child(2))
	check.call(not card.selected and view.cards.get_child(2).selected, "只能预选一张")
	await _capture("selected")
	client._in_flight_request = "37"
	check.call(not view.tooltip.visible and view.confirm.disabled and view.skip.disabled and card.disabled, "回包前锁定选牌")
	_key(KEY_ESCAPE)
	check.call(view.cards.is_visible_in_tree() and not main.local_menu.visible and client.room.state.phase == phase
		and view.confirm.accessibility_description.contains("结算中"),
		"等待回执时 Esc 不切走选牌，也不触发跳过")
	client._clear_in_flight()
	await _click(view.confirm)
	var kind: String = phase.notice.scrollOptions[2]
	check.call(view.overview.is_visible_in_tree() and not view.confirm.disabled and view.scroll.caption.text == View.Catalog.scroll_name(kind)
		and client.room.state.players[B].scrolls.size() == before and client.room.state.phase.notice.selectedScroll == kind,
		"确认后显示所选卡，继续前不发牌")
	await _capture("ready")
	await _click(view.confirm)
	main._skip_playback()
	check.call(client.room.state.phase.kind == "turnComplete" and client.room.state.players[B].scrolls.size() == before + 1
		and client.room.state.players[B].scrolls.back().kind == kind and not view.visible, "只领取选中的一张，恢复棋盘")
	main._on_leave_room()
	await _settle()


func _equipment() -> void:
	client.start_local_game(108)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	state.activePlayerId = A
	var hero: Dictionary = state.players[A]
	hero.blessings = [{"kind":"warTycoon", "instanceId":"blessing-1"}]
	for kind in ["sword","shield","stormstepBoots","blackSunShard","fateCrown"]:
		Pve.Resources.grant_equipment(state, hero, game._data, kind)
	state.lastEvents = []
	state.rngSeed = 15045
	var battle := {"enemyId":"golem", "stageId":"mountainside", "enemyAffix":"cunning", "kind":"pve"}
	Pve.finish_battle(state, hero, battle, "a", "狡黠的石像守卫", game._data)
	# 让分段效果、长说明和自损关键词同屏，使用真实可抽取的牌。
	state.phase.notice.scrollOptions = ["moonwalk","battlefieldMedicine","limitBreak"]
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	var notice: Dictionary = state.phase.notice
	check.call(view.gear.status.text == "待取舍" and view.blessing.visible and view.coins.caption.text == "+85 金币"
		and view.capacity.text.contains("/ 25"),
		"满槽时先看到装备、赐福、三选一和三笔金币")
	_bounds("四项奖励")
	await _capture("full")
	await _click(view.gear)
	check.call(view.comparison.is_visible_in_tree() and not view.overview.visible, "进入装备取舍")
	var choices := view.comparison.buttons
	var replace: Button = choices.values()[0]
	var skip: Button = choices.decline
	replace.grab_focus()
	Pointer.hover_at(window, skip.get_global_rect().get_center())
	check.call(skip.has_focus() and view.comparison.hint.text == skip.accessibility_description,
		"从换装移到放弃时，回车目标与损失预览一致")
	Pointer.hover_at(window, replace.get_global_rect().get_center())
	check.call(replace.has_focus() and view.comparison.hint.text == replace.accessibility_description
		and not view.comparison.hint.text.contains("放弃"), "返回已有装备时不保留放弃提示")
	await _capture("equipment")
	await _click(view.close_equipment)
	check.call(view.overview.visible and not view.close_equipment.visible and view.gear.actionable, "点击返回保留装备待办")
	await _click(view.gear)
	_key(KEY_ESCAPE)
	await _settle()
	check.call(view.overview.visible and view.gear.actionable, "未决定时可退出装备取舍")
	await _click(view.scroll)
	_bounds("长说明")
	var medicine := view.cards.get_child(1)
	Pointer.hover_at(window, medicine.get_global_rect().get_center())
	await main.get_tree().create_timer(0.2).timeout
	var tip := view.tooltip
	check.call(tip.visible and tip.rules.get_parsed_text() == "Shift 按住展示更多", "只有关键词的候选牌也等 Shift 展开")
	Pointer.shift(window, true)
	check.call(tip.visible and tip.source == medicine and not tip.body.visible and tip.rules.get_parsed_text().contains("跳过本回合的移动骰")
		and not tip.rules.get_parsed_text().contains("恢复") and not tip.secondary.intersects(view.cards.get_global_rect())
		and window.get_visible_rect().encloses(tip.secondary) and view.confirm.disabled and not notice.has("selectedScroll"),
		"候选牌只补充关键词，悬停不改预选或提交 " + str(window.size))
	Pointer.shift(window, false)
	Pointer.hover_at(window, view.cards.get_child(0).get_global_rect().get_center())
	check.call(not tip.visible and view.cards.get_child(0).has_focus(), "无额外释义的牌不重复展示效果，回车跟随悬停牌")
	Pointer.hover_at(window, Vector2(4, 4))
	await _capture("long")
	await _click(view.skip)
	check.call(view.scroll.caption.text == "已跳过卷轴" and view.confirm.disabled and view.blessing.visible, "跳过保留赠牌，装备尚未处理")
	await _click(view.gear)
	await _click(view.comparison.buttons.decline)
	main._skip_playback()
	await _settle()
	check.call(not view.confirm.disabled and view.gear.status.text.contains("已回收") and not view.gear.actionable
		and client.room.state.phase.notice.scrollOptions == notice.scrollOptions, "回收返回总览，未重抽")
	await _click(view.confirm)
	main._skip_playback()
	check.call(client.room.state.players[A].scrolls.size() == hero.scrolls.size() + 1
		and client.room.state.players[A].scrolls.back().kind == notice.rewards.back().kind, "跳过后仅领战争财阀")
	main._on_leave_room()
	await _settle()


func _boss() -> void:
	client.start_local_game(108)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	state.activePlayerId = A
	state.lastEvents = []
	var fight := {"kind":"boss", "enemyId":"frostFang", "stageId":"mountainside"}
	Pve.finish_battle(state, state.players[A], fight, "a", "霜牙巨兽", game._data)
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	check.call(view.scroll.note.text.contains("三张均为 SR") and view.coins.caption.text == "+100 金币", "首领奖励按战斗阶段")
	await _click(view.scroll)
	check.call(view.cards.get_children().all(func(c): return c.rarity in ["SR", "PR"]), "首领全部高品质")
	await _capture("boss")
	await _click(view.back)
	await _click(view.scroll)
	await _click(view.skip)
	await _click(view.confirm)
	main._skip_playback()
	check.call(client.room.state.phase.kind == "statGrowthChoice" and not view.visible, "跳过后仍进入成长")
	main._on_leave_room()
	await _settle()


func _full_hand() -> void:
	client.start_local_game(108)
	main._skip_playback()
	var game := client._local_host._game
	var state := game._state
	state.activePlayerId = A
	var hero: Dictionary = state.players[A]
	hero.scrolls.clear()
	for i in 20:
		Pve.Resources.grant_scroll(state, hero, game._data, game._data.pools.scrolls[i])
	state.lastEvents.clear()
	state.rngSeed = 8944
	Pve.finish_battle(state, hero, {"kind":"pve","enemyId":"slime","stageId":"foothill"}, "a", "史莱姆", game._data)
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	check.call(main.outcome_overlay.kicker.text == "战斗胜利" and view.coins.caption.text == "+25 金币" and not view.gear.visible and not view.blessing.visible
		and view.capacity.text.contains("选牌后需弃 1 张"), "普通战无装备，满手在选牌前提示超限")
	_bounds("普通战")
	await _capture("ordinary")
	await _click(view.scroll)
	await _click(view.cards.get_child(0))
	await _click(view.confirm)
	check.call(view.capacity.text.contains("领取后需弃 1 张") and view.confirm.text == "整理手牌", "即将进入手牌整理")
	await _click(view.confirm)
	main._skip_playback()
	await _settle()
	var panel = main.overlay_host.hand_overlay
	check.call(panel.is_visible_in_tree() and panel.buttons.size() == 21 and not view.visible, "领取后仅整理选中的一张与原手牌")
	if panel.is_visible_in_tree():
		await _click(panel.buttons[hero.scrolls[0].instanceId])
		await _click(panel.confirm)
		main._skip_playback()
		check.call(client.room.state.phase.kind == "turnComplete" and client.room.state.players[A].scrolls.size() == 20
			and client.room.state.players[A].scrolls.back().kind == state.phase.notice.scrollOptions[0], "整理后结束领奖并入手所选牌")
	main._on_leave_room()
	await _settle()


func _spectator() -> void:
	var sim := Sim.new([312])
	sim.open(2)
	sim.act("b", {"type":"rollMovement"})
	for i in 40:
		if sim.rooms.b.state.phase.kind != "battle": break
		sim.act("b", HIT)
	client.room_changed.emit(sim.rooms.a)
	main._skip_playback()
	await _settle()
	await _click(view.scroll)
	check.call(view.cards.is_visible_in_tree() and view.waiting.visible and not view.capacity.visible and not view.confirm.visible and not view.skip.visible
		and view.cards.get_children().all(func(c): return c.disabled), "旁观席可以看牌，不能领取或跳过")
	Pointer.hover_at(window, view.cards.get_child(2).get_global_rect().get_center())
	Pointer.shift(window, true)
	await main.get_tree().create_timer(0.2).timeout
	check.call(view.tooltip.visible and view.tooltip.rules.get_parsed_text().contains("防守方骰点总值"), "旁观席也能查看公开奖励释义")
	Pointer.shift(window, false)
	var n: Dictionary = sim.rooms.b.state.phase.notice
	sim.act("b", {"type":"choosePveScroll","rewardId":n.revealAfterEventId,"option":n.scrollOptions[0]})
	client.room_changed.emit(sim.rooms.a)
	await _settle()
	check.call(view.overview.visible and view.scroll.caption.text == View.Catalog.scroll_name(n.scrollOptions[0])
		and view.waiting.visible, "选定结果向旁观席公开")
	main._on_room_closed("关闭")
	await _settle()
