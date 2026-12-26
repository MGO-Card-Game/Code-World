extends "res://tests/support/client_scene_case.gd"

const Quote = preload("res://scripts/client/ui/shop/forge_quote.gd")
const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")


func run() -> void:
	var running := main.is_processing()
	var fast: bool = main.playback_speed.button_pressed
	main.set_process(false)
	main.playback_speed.set_pressed_no_signal(false)
	main._set_playback_speed(false)
	var forge = main.overlay_host.forge_overlay
	# 种子 59 穿迅雷战靴仍从营地前进两格进店。准备同一局的多种材料，走窗口点击和本机房主。
	client.start_local_game(59)
	var game := client._local_host._game
	var hero: Dictionary = game._state.players[client.room.seat]
	hero.gold = 240
	hero.scrolls.clear()
	for kind in ["echoBlade", "ironRimShield", "stormstepBoots"]:
		Resources.grant_equipment(game._state, hero, game._data, kind)
	for kind in ["might", "precision", "frostNail", "heavyStrike", "guard"]:
		Resources.grant_scroll(game._state, hero, game._data, kind)
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	var tile: Button = main.board._tile_buttons[3]
	var landmark: TextureRect = tile.get_node("Art")
	check.call(landmark.size == Vector2(40, 40) and landmark.get_rect().end.y == 37,
		"铁匠铺裁去透明边后保留 20×20 原生轮廓和棋盘底线")
	check.call(tile.get_node("Art").texture == Sprites.landmark("forge")
		and tile.tooltip_text.contains("N 装备 · 强化 60 · 铭刻 N 卷轴 40 / R 卷轴 100 / SR 卷轴 180")
		and tile.tooltip_text.contains("PR 装备 · 强化 180 · 铭刻 N 卷轴 100 / R 卷轴 160 / SR 卷轴 240"),
		"铁匠铺地标显示各品质的锻造工费")
	Pointer.click_button(main.router.movement_die)
	check.call(game._state.phase.kind == "forge" and not forge.visible, "实际掷骰进入铁匠铺，落点前不遮挡棋盘")
	main._skip_playback()
	await _settle()
	check.call(forge.is_visible_in_tree() and forge.get_global_rect() == main.get_global_rect()
		and forge.BACKDROP.resource_path.ends_with("forge_workshop.png") and Art.portrait("mountainside").resource_path.ends_with("snow_trader.png")
		and Art.backdrop("mountainside").resource_path.ends_with("snow_market.png"), "原白胡子店主和炉火留给铁匠，山腰商栈使用独立素材")
	check.call(forge.submit.text.contains("140") and forge.balance.text.contains("100") and forge.preview.text == "攻击 +1",
		"SR 武器强化前预览价格、效果和余额")
	_check_layout(forge)
	await _shot("forge")
	var original := hero.duplicate(true)
	var weapon: Dictionary = forge._gear.weapon
	var test_hero := hero.duplicate(true)
	test_hero.scrolls = [{"kind":"prophecy", "instanceId":"p"}]
	test_hero.equipment[1].kind = "warcasterPauldron"
	for item in [weapon, test_hero.equipment[1]]:
		var offer := Quote.new(test_hero, item, true, 0, game._data)
		check.call(offer.cost == 220 and offer.preview.contains("预言") and offer.speech.contains("SR 级卷轴 180 金币")
			and not offer.speech.contains("用不了"), "预言可刻 SR 武器和防具，魔战肩仍可防守时出牌")
	var choice := Quote.new(hero, weapon, true, 2, game._data)
	check.call(choice.cards.size() == 4 and choice.cards[2].price == choice.cost and choice.cost == 140
		and choice.action == {"type":"forgeEquipment", "equipmentId":weapon.instanceId,
			"operation":"inscribe", "scrollId":hero.scrolls[2].instanceId} and hero == original,
		"铭刻材料、确认价和实例使用同一份报价，预览不扣款")
	Pointer.click_button(forge.inscribe)
	await _settle()
	check.call(forge.materials.is_visible_in_tree() and not forge._pickers[0].text.is_empty()
		and forge._pickers[0].get_node("Rarity").is_visible_in_tree(), "换席前展示本席材料和品质")
	var observer := game.view_for("player1")
	forge.set_game_state(observer, "player1", main.playback)
	check.call(not forge.submit.visible and not forge.inscribe.is_visible_in_tree() and not forge.leave.visible
		and not forge.recycle.visible and not forge.stage.visible and not forge.materials.visible
		and not forge.slots.get_children().any(func(b): return b.button_pressed)
		and forge._cards.is_empty(), "旁观者不能操作铁匠铺，也看不到选材")
	check.call(forge._action.is_empty() and forge.inscribe.text.is_empty() and forge.submit.text.is_empty()
		and forge._pickers.all(func(button: Button) -> bool:
		return button.text.is_empty() and button.tooltip_text.is_empty() and button.accessibility_description.is_empty() \
			and button.accessibility_name.is_empty() and button.icon == null and button.get_node("Rarity").texture == null)
		and forge.submit.accessibility_description.is_empty(),
		"换到旁观席清除上一席材料和待交动作")
	var limited := game.view_for(hero.id)
	limited.players[hero.id].gold = 139
	forge.set_game_state(limited, hero.id, main.playback)
	await _settle()
	check.call(forge.submit.disabled and forge.balance.text == "还差 1 金币", "余额不足时禁用确认并显示差额")
	await _shot("forge-short")
	Pointer.click_button(forge.inscribe)
	await _settle()
	Pointer.click_button(forge._pickers[2])
	check.call(forge.preview.text.contains("寒霜钉") and forge.submit.disabled and forge.balance.text == "还差 1 金币",
		"SR 武器铭刻 R 卷轴也计算装备附加费")
	Pointer.click_button(forge._pickers[0])
	check.call(not forge.submit.disabled and forge.balance.text == "加工后剩余 59 金币", "换成 N 卷轴立即恢复可提交状态")
	limited.players[hero.id].equipment.clear()
	forge.set_game_state(limited, hero.id, main.playback)
	check.call(not forge.submit.visible and not forge.leave.disabled and forge.preview.text.contains("还没有"), "空装备可直接离店")
	check.call(not forge.stage.visible and not forge.enhance.is_visible_in_tree() and forge.recycle.disabled, "空砧没有虚构装备或加工操作")
	await _shot("forge-empty")
	client._publish_local_room()
	await _settle()
	Pointer.click_button(forge.slots.get_child(2))
	check.call(forge.inscribe.disabled and forge.preview.text == "移动骰上限 +1" and forge.submit.text.contains("140"),
		"SR 鞋具仅可强化")
	Pointer.click_button(forge.slots.get_child(1))
	check.call(forge.submit.text.contains("60") and forge.balance.text.contains("180"), "切换到 N 防具立即更新强化报价")
	Pointer.click_button(forge.inscribe)
	await _settle()
	check.call(forge._cards.size() == 1 and forge._cards[0].kind == "guard" and forge.submit.text.contains("40")
		and forge._pickers[0].text.contains("40 金币"), "N 防具只显示合适的防守牌，材料与确认报价一致")
	Pointer.click_button(forge.slots.get_child(0))
	await _settle()
	Pointer.click_button(forge.following)
	check.call(forge._pickers[0].has_focus() and forge._pickers[0].accessibility_description.contains("伤害")
		and not forge._pickers[1].visible and forge._pickers[1].tooltip_text.is_empty()
		and forge._pickers[1].accessibility_description.is_empty(), "翻至末页聚焦当前材料，隐藏按钮清除旧说明")
	check.call(forge.preview.text.contains("痛击") and forge.submit.text.contains("140")
		and forge.speech.text.contains("加收 40 金币"), "材料换页显示 SR 武器铭刻 R 卷轴的工费")
	Pointer.click_button(forge.previous)
	await _settle()
	forge._pickers[1].grab_focus()
	Pointer.key(window, KEY_ENTER)
	await _settle()
	check.call(forge._pickers[1].has_focus() and forge.preview.text.contains("精准卷轴")
		and forge.detail.visible and not forge._description.visible, "键盘选材保留焦点并同步更新工单")
	Pointer.click_button(forge.inscribe)
	await _settle()
	check.call(forge.preview.text.contains("精准卷轴") and forge.inscribe.button_pressed, "再次点刻刀保留当前卷轴")
	await _resize_and_return(forge)
	Pointer.click_button(forge.minimize)
	await _settle()
	check.call(not forge.visible and main.router.restore.is_visible_in_tree() and main.router.restore.text == "回到铁匠铺", "铁匠铺可暂时收起")
	Pointer.click_button(main.router.restore)
	client._publish_local_room()
	await _settle()
	check.call(forge.preview.text.contains("精准卷轴") and forge.submit.text.contains("80") and forge.balance.text.contains("160"),
		"最小化和重复广播不改变材料或工费")
	await _shot("inscribe")
	main._on_decision_request_pending(true)
	check.call(forge.submit.disabled and forge.leave.disabled, "等待房主时锁定提交和离店")
	main._on_decision_request_pending(false)
	Pointer.click_button(forge.submit)
	main._process(0.3)
	await _settle()
	var anvil: Rect2 = forge.stage.get_global_rect()
	await _shot("strike")
	check.call(forge.stage.is_visible_in_tree() and forge.wallet.text.contains("240") and forge.leave.disabled
		and not forge.submit.visible and not main.roster.cast.visible, "落锤前不提前显示扣费，材料不会播放出牌演出")
	main._process(0.36)
	check.call(_cue_matches(main.playback.queue.current_event().id, &"forge", main.audio.event_audio.FORGE)
		and forge.wallet.text.contains("160") and forge.stage._inscription,
		"铭刻落锤时同步核对事件编号、拍点、声音或静默与扣费")
	client._publish_local_room()
	if capture.is_valid():
		main._process(0.46)
		await _shot("inscribed")
		main._process(1.14)
	else:
		main._process(1.60)
	await _settle()
	check.call(forge.stage.get_global_rect() == anvil and not forge.leave.disabled and forge.detail.text.contains("精准卷轴")
		and forge.balance.text == "已支付 80 金币" and game._state.players[hero.id].gold == 160
		and game._state.players[hero.id].scrolls.size() == 4,
		"收据出现时铁砧不跳动，同一材料只消耗一次")
	Pointer.click_button(forge.leave)
	await _settle()
	check.call(not forge.visible and main.router.end_turn.is_visible_in_tree(), "回到原本的回合结束阶段")
	# 再次到访，先看覆盖提示，再走双倍速强化。
	var state := game._state
	var item: Dictionary = state.players[hero.id].equipment.front()
	Tiles.resolve_tile(state, state.map.tiles[3], true, game._data)
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	Pointer.click_button(forge.inscribe)
	check.call(forge.submit.text.contains("覆盖") and forge.submit.text.contains("80")
		and forge.preview.text.contains("精准卷轴 → 力量卷轴"), "覆盖原铭刻按新材料与当前装备报价")
	check.call(forge.preview.text.contains("原铭刻消失") and forge.submit.accessibility_description.contains("精准卷轴 → 力量卷轴")
		and forge.submit.accessibility_description.contains("原铭刻消失"), "覆盖确认前可见且可读出损失")
	Pointer.click_button(forge.enhance)
	main.playback_speed.set_pressed_no_signal(true)
	main._set_playback_speed(true)
	Pointer.click_button(forge.submit)
	main._process(0.4)
	check.call(forge.stage.progress > 0.45 and forge.stage.progress < 0.50 and forge.wallet.text == "20 金币"
		and game._state.players[hero.id].gold == 20 and game._state.phase.forge.receipt.cost == 140,
		"双倍速强化时余额与 SR 装备工费一致")
	check.call(not forge.stage._inscription and not forge.stage.evolving, "普通强化不显示铭刻或觉醒特效")
	if capture.is_valid():
		main._process(0.16)
		await _shot("enhanced")
	main._skip_playback()
	Pointer.click_button(forge.leave)
	await _settle()
	Pointer.click_button(main.roster._cards[hero.id])
	await _settle()
	var inventory = main.inspect_overlay.inventory
	var slot = inventory.gear_buttons[item.instanceId]
	check.call(slot.info.get("forged", false) and slot.tooltip_text.contains("精准卷轴") and slot.tooltip_text.contains("强化 · 攻击 +1")
		and not Catalog.equipment_info("echoBlade").has("forged"), "装备档案同时保留强化、铭刻和基础效果")
	main._on_leave_room()
	await _carvers_knife()
	await _evolution()
	main.playback_speed.set_pressed_no_signal(fast)
	main._set_playback_speed(fast)
	main.set_process(running)
	await _settle()


func _check_layout(forge) -> void:
	var bounds: Rect2 = main.get_global_rect()
	var occupied: Array[Rect2] = []
	var targets := [forge.enhance, forge.inscribe, forge.minimize, forge.slots, forge.materials, forge._panel,
		forge.submit, forge.leave, main.game_menu, main.playback_speed, forge.speech, forge.stage]
	for control: Control in targets:
		if not control.is_visible_in_tree():
			continue
		var area := control.get_global_rect()
		if control == forge.stage:
			# 预览时只在砧面中间绘制装备和光点。两侧预留的进化特效不接收点击。
			check.call(control.mouse_filter == Control.MOUSE_FILTER_IGNORE and bounds.encloses(area), "演出层不拦截点击")
			area = Rect2(area.get_center().x - 96, area.end.y - 136, 192, 136)
		check.call(bounds.encloses(area) and not occupied.any(func(other): return other.intersects(area)),
			"铁匠铺布局 %s %s" % [control.name, area])
		occupied.append(area)


func _resize_and_return(forge) -> void:
	var original := window.size
	var snapshot := client.room.duplicate(true)
	var order: Dictionary = forge._action.duplicate()
	var anvil: Rect2 = forge.stage.get_global_rect()
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(2560, 1348), Vector2i(3440, 1440), original]:
		window.size = size
		await _settle()
		_check_layout(forge)
		check.call(forge.stage.get_global_rect() == anvil and forge._action == order and client.room == snapshot,
			"更改窗口不重排砧面或重选材料 " + str(size))
	Pointer.click_at(window, forge.speech.get_global_rect().get_center())
	await _settle()
	check.call(main.overlay_host.equipment_sale.is_visible_in_tree() and not forge.visible, "点气泡进入装备回收")
	Pointer.key(window, KEY_ESCAPE)
	await _settle()
	check.call(forge.is_visible_in_tree() and forge.recycle.has_focus() and forge._action == order
		and client.room == snapshot and forge._pickers[1].button_pressed, "取消回收保留当前卷轴、焦点与房间状态")


func _carvers_knife() -> void:
	client.start_local_game(59)
	var game := client._local_host._game
	var s := game._state
	var hero: Dictionary = s.players[client.room.seat]
	hero.gold = 120
	hero.scrolls.clear()
	Resources.grant_equipment(s, hero, game._data, "sigilCarversKnife")
	Resources.grant_scroll(s, hero, game._data, "frostNail")
	hero.position = 3
	Tiles.resolve_tile(s, s.map.tiles[3], true, game._data)
	client._publish_local_room()
	main._skip_playback()
	await _settle()
	var forge = main.overlay_host.forge_overlay
	check.call(forge.enhance.disabled and not forge.submit.visible and forge.preview.text.contains("不可强化")
		and not forge.inscribe.disabled, "符匠刻刀禁用强化，仍能选择铭刻")
	Pointer.click_button(forge.inscribe)
	await _settle()
	check.call(forge.preview.text.contains("消耗 1 张") and forge.preview.text.contains("2 张临时副本")
		and forge.submit.text.contains("120") and not forge.submit.disabled, "刻刀铭刻预览显示材料、数量和工费")
	Pointer.click_button(forge.submit)
	main._skip_playback()
	await _settle()
	var item: Dictionary = game._state.players[hero.id].equipment.front()
	check.call(forge.detail.text.contains("2 张") and forge.detail.text.contains("寒霜钉")
		and Catalog.equipped_info(item).description.contains("2 张「寒霜钉」的临时副本"), "收据与装备详情显示相同的铭刻副本")
	main._on_leave_room()


func _evolution() -> void:
	main.playback_speed.set_pressed_no_signal(false)
	main._set_playback_speed(false)
	client.start_local_game(59)
	var game := client._local_host._game
	var seat: String = client.room.seat
	var hero: Dictionary = game._state.players[seat]
	hero.gold = 300
	hero.scrolls.clear()
	Resources.grant_equipment(game._state, hero, game._data, "oniBlade")
	Resources.grant_scroll(game._state, hero, game._data, "might")
	var blade: Dictionary = hero.equipment.front()
	blade.inscription = "precision"
	var forge = main.overlay_host.forge_overlay
	for level in 4:
		var s := game._state
		s.players[seat].position = 3
		Tiles.resolve_tile(s, s.map.tiles[3], true, game._data)
		client._publish_local_room()
		main._skip_playback()
		await _settle()
		var tier: String = ["N", "R", "SR", "PR"][level]
		check.call(forge.slots.get_child(0).accessibility_name.ends_with(tier), "锻造装备位读出当前档位 " + tier)
		Pointer.click_button(forge.inscribe)
		await _settle()
		check.call(forge.submit.text.contains(str(40 + level * 20)) and forge.speech.text.contains(tier + " 级装备"),
			"铭刻报价和铁匠台词都使用当前稀有度 " + tier)
		Pointer.click_button(forge.enhance)
		await _settle()
		if level == 3:
			var view := game.view_for(seat)
			var gear: Dictionary = view.players[seat].equipment.front()
			gear.lakeAttackBonus = 1
			forge.set_game_state(view, seat, main.playback)
			await _settle()
			var desc: Label = forge._description
			check.call(desc.is_visible_in_tree() and desc.get_line_count() >= 2 and desc.get_visible_line_count() == desc.get_line_count()
				and desc.accessibility_name == Catalog.equipped_info(gear).description
				and desc.accessibility_name.contains("铭刻") and desc.accessibility_name.contains("湖中女神")
				and forge._panel.get_global_rect().encloses(desc.get_global_rect())
				and main.get_global_rect().encloses(forge._panel.get_global_rect())
				and main.get_global_rect().encloses(forge.get_global_rect()), "里·鬼切的三次强化、铭刻和女神加成完整显示")
			await _shot("forge-notes")
			client._publish_local_room()
			await _settle()
			check.call(not forge.submit.visible and forge.preview.text.contains("已满级"), "进化后不能再强化")
		else:
			var transition: String = ["N → R", "R → SR", "SR → PR"][level]
			check.call(forge.preview.text.contains(transition) and forge.submit.text.contains(str(60 + level * 40))
				and forge.submit.text.contains("确认进化") == (level == 2), "锻造前展示目标档位及价格 " + transition)
			if level == 2:
				check.call(forge.detail.text.contains("无视对方 60% 的防御总值，剩余部分向下取整"), "进化预览说明无视防御的比例和取整方式")
			Pointer.click_button(forge.submit)
			await _settle()
			if level == 2:
				check.call(forge.stage.evolving and not forge.submit.visible and forge.leave.disabled
					and forge.wallet.text == "140 金币" and not forge.preview.text.contains("里·鬼切"), "落锤前保留原刀与余额")
				var strikes := []
				var clock = main.audio.event_audio.beats
				var observe := func(_id: int, key: StringName, _index: int) -> void: strikes.append(key)
				clock.reached.connect(observe)
				main._process(1.26)
				await _settle()
				var elapsed: float = forge.stage.progress
				check.call(elapsed > 0.49 and elapsed < 0.51 and forge.wallet.text == "0 金币", "鬼面出现时已扣费")
				await _shot("oni-mask")
				client._publish_local_room()
				await _settle()
				check.call(is_equal_approx(forge.stage.progress, elapsed), "重复快照不重新播放进化")
				main._process(0.80)
				await _settle()
				clock.reached.disconnect(observe)
				check.call(strikes == [&"forge", &"awaken"], "同一次进化先落锤再揭晓，重复广播不补拍")
				check.call(forge.preview.text.contains("里·鬼切") and forge.detail.text.contains("无视对方 60% 的防御总值，剩余部分向下取整"), "斩开鬼面后显示进化效果")
				await _shot("oni-awakened")
			else:
				check.call(not forge.stage.evolving, "前两次强化沿用普通落锤 " + tier)
			main._skip_playback()
			await _settle()
			check.call(forge.preview.text.contains(transition) and forge.detail.text.contains("攻击 +%d" % (level + 1))
				and not forge.leave.disabled, "收据展示升档及累计加成 " + transition)
		Pointer.click_button(forge.leave)
		await _settle()
	Pointer.click_button(main.roster._cards[seat])
	await _settle()
	var slot = main.inspect_overlay.inventory.gear_buttons[blade.instanceId]
	check.call(slot.info.name == "里·鬼切" and slot.info.rarity == "PR" and slot.art == Art.icon("oniBladeAwakened")
		and slot.tooltip_text.contains("攻击 +3") and slot.tooltip_text.contains("精准卷轴"), "原实例在背包显示新图标、满级攻击和铭刻")
	main._on_leave_room()
	await _settle()
