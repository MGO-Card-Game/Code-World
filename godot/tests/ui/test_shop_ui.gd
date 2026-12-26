extends "res://tests/support/client_scene_case.gd"

## 商店使用实际房主生成货架和处理购买。首掷种子 10 自然到达山脚商栈。
const Store = preload("res://scripts/client/ui/shop/shop_casino_overlay.gd")
const Art = preload("res://scripts/client/ui/art/shop_art.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Sim = preload("res://tests/support/room_simulation.gd")

var shop: Store


func _init(check_fn: Callable, scene: Node, game_client: Client) -> void:
	super(check_fn, scene, game_client)
	shop = main.shop_casino_overlay
	settle_frames = 5


func _shot(label: String) -> void:
	if capture.is_valid():
		await capture.call("%s-%dx%d" % [label, window.size.x, window.size.y])


func _click(button: Button) -> void:
	Pointer.click_button(button)
	main._skip_playback()
	await _settle()


func _key(code: Key) -> void:
	Pointer.key(window, code)
	await _settle()


func _player() -> Dictionary:
	return client.room.state.players[client.room.seat]


func _button(index: int) -> Button:
	return shop.options.buttons["offer-%d" % index]


func _check_assets() -> void:
	for id: String in Art.PORTRAITS:
		var portrait := Art.portrait(id)
		check.call(portrait != null and portrait.get_size() == Vector2(160, 160 if id == "camp" else 212), "店主图片大小 " + id)
		var room := Art.backdrop(id)
		check.call(room != null and room.get_size() == Vector2(480, 270), "店铺背景大小 " + id)
	var hashes := {}
	var ids: Array = Catalog.load_catalog().equipment.keys() + Catalog.load_catalog().statGrowth.keys() + ["mystery", "healing", "purse"]
	for id: String in ids:
		var art := Art.icon(id)
		check.call(art != null and art.get_size() == Vector2(32, 32) and art.get_image().get_used_rect().has_area(), "货架图标 " + id)
		if art != null:
			hashes[hash(art.get_image().get_data())] = true
	check.call(hashes.size() == ids.size() and Art._tiles.size() == ids.size(), "目录与图标一一对应，不重图")
	check.call(Art.icon("unknown") == null and Art.portrait("unknown") == null, "未知素材使用后备路径")
	var sword := Art.icon("sword")
	check.call(sword != null and Art.equipment_icon("sword") == sword, "装备优先使用专属图标")
	Art._tiles.erase("sword")
	var fallback := Art.equipment_icon("sword")
	Art._tiles["sword"] = sword
	check.call(fallback == Art.Sprites.equipment_icon("weapon"), "装备缺图时使用所属类别图标")
	check.call(Art.equipment_icon("unknown") == Art.Sprites.scaled("bag", 24), "未知装备回退到背包图标")


func run() -> void:
	var original := window.size
	var processing := main.is_processing()
	main.set_process(false)
	_check_assets()
	for size: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = size
		main._process(0.0)
		await _settle()
		check.call(main.size == Vector2(size if size.x != 1920 else Vector2i(960, 540)), "实际画布 " + str(size))
		await _shelf(size.x == 960)
		if size.x == 960:
			await _mountain("mountainside")
			await _mountain("summit")
			await _full_slots()
			await _long_text()
			await _public_shelf()
		await _camp(size.x == 960)
	main._on_leave_room()
	window.size = original
	main._process(0.0)
	main.set_process(processing)
	await _settle()


func _fits(controls: Array) -> void:
	var rect := shop.get_global_rect()
	var menu: Button = main.game_menu
	check.call(main.get_global_rect().encloses(rect) and not rect.intersects(main.playback_speed.get_global_rect())
		and not rect.intersects(menu.get_global_rect()), "面板不越界、不挡菜单或倍速 " + str(rect))
	check.call(menu.is_visible_in_tree() and menu.get_global_rect() == Rect2(main.size.x - 98, 12, 32, 32)
		and menu.get_global_rect().end.x + 8 == main.playback_speed.global_position.x
		and menu.icon != null and menu.get_theme_stylebox("normal") is StyleBoxTexture
		and not main.overlay_host.has_node("DebugSeat"), "商店使用右上角统一菜单，顶部不显示席位")
	check.call(shop.counter.portrait.size == shop.counter.portrait.texture.get_size() * 2, "原画整数倍显示")
	check.call(shop.scenery.is_visible_in_tree() and shop.scenery.size == main.size and shop.scenery.place == shop.counter.place,
		"店内背景覆盖画布")
	var used := []
	for control: Control in controls:
		var area := control.get_global_rect()
		check.call(control.is_visible_in_tree() and rect.encloses(area) and not used.any(
			func(other: Rect2): return other.intersects(area)), "独立操作区 %s %s" % [control.name, area])
		used.append(area)


func _bag() -> void:
	var before := client.room.duplicate(true)
	var selected := shop.counter.selected
	await _click(shop.counter.bag)
	var inspect: InspectOverlay = main.inspect_overlay
	check.call(inspect.is_visible_in_tree() and not shop.visible and inspect.title.text == _player().name
		and not main.game_menu.visible and not main.playback_speed.visible, "打开本席背包时收起菜单与倍速")
	client.room_changed.emit(client.room)
	await _settle()
	check.call(inspect.is_visible_in_tree() and not shop.visible, "重复广播时保留背包")
	check.call(main.game_panel.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED
		and not main.overlay_host.get_node("InspectShade").visible, "商栈背包阻止棋盘抢焦点，不叠加战斗遮罩")
	await _click(inspect.close_button)
	check.call(not inspect.visible and shop.is_visible_in_tree() and shop.counter.bag.has_focus() \
		and shop.counter.selected == selected and before == client.room, "关背包后回到同一件商品，房主状态不变")


func _enter(seed_value: int, gold := 50, region := "foothill") -> void:
	client.start_local_game(seed_value)
	main._skip_playback()
	var state: Dictionary = client._local_host._game._state
	var hero: Dictionary = state.players[client.room.seat]
	hero.gold = gold
	if region != "foothill":
		for i in state.map.tiles.size():
			var tile: Dictionary = state.map.tiles[i]
			if tile.type == "shop" and tile.region == region:
				hero.position = i - 1
				hero.forcedMovementRoll = 1
				main.board.reset_selection()
				break
	client._publish_local_room()
	await _settle()
	Pointer.click_button(main.router.movement_die)
	check.call(not shop.visible, "投骰和移动阶段不提前显示货架")
	main._skip_playback()
	Pointer.hover_at(window, Vector2(4, 4))
	await _settle()
	check.call(shop.is_visible_in_tree() and shop.counter.place == region and shop.options.buttons.size() == 6,
		"进入六件商品的商栈 " + region)


func _shelf(extended: bool) -> void:
	await _enter(10, 200)
	var note := shop.counter.description
	var original := note.text
	var data := Catalog.load_catalog()
	for info: Dictionary in data.equipment.values() + data.scrolls.values():
		note.text = info.description.replace("\n", "")
		check.call(note.get_line_count() <= 2, "%s 商栈预览超过两行 %s" % [info.name, window.size])
	note.text = original
	_fits(shop.options.get_children() + [shop.counter.portrait, shop.counter.description, shop.counter.balance_hint,
		shop.counter.bag, shop.minimize, shop.leave_shop])
	check.call(shop.options.columns == 3 and shop.counter.preview_name.text.contains("八面骰印") \
		and shop.counter.balance_hint.text.contains("160 金币") and not _button(0).disabled, "首张卷轴和余额预览")
	await _shot("foothill")
	var before := client.room.duplicate(true)
	Pointer.click_button(main.game_menu)
	await _settle()
	check.call(main.local_menu.resume.has_focus() and main.local_menu.is_visible_in_tree() and not main.game_menu.visible,
		"商栈菜单打开本机暂停，焦点留在继续游戏")
	Pointer.click_button(main.local_menu.resume)
	await _settle()
	check.call(shop.is_visible_in_tree() and main.game_menu.has_focus() and before == client.room,
		"继续游戏返回货架和同一菜单按钮，不触发购买")
	Pointer.hover_at(window, _button(3).get_global_rect().get_center())
	await _settle()
	check.call(shop.counter.preview_name.text.contains("逐日靴") and shop.counter.balance_hint.text.contains("还差 290") \
		and _button(3).disabled and _button(3).accessibility_name.contains("还差 290") and _button(3).get_node("Goods").art == Art.icon("sunchaserBoots"), "缺钱仍可查看商品说明")
	await _click(_button(3))
	check.call(before == client.room, "禁用商品不扣款")
	_button(0).grab_focus()
	await _key(KEY_TAB)
	var weapon: String = before.state.phase.shop.offers[1].stock.kind
	var info := Catalog.equipment_info(weapon)
	check.call(_button(1).has_focus() and info.category == "weapon" and shop.counter.preview_name.text.contains(info.name) \
		and shop.counter.description.text == info.description.replace("\n", "") \
		and shop.counter.balance_hint.text.contains("90 金币"), "键盘焦点更新预览")
	var chosen := _button(1)
	var goods := chosen.get_node("Goods")
	var hint := shop.counter.balance_hint.text
	client.room_changed.emit(client.room)
	check.call(_button(1) == chosen and chosen.has_focus() and chosen.get_node("Goods") == goods
		and shop.counter.selected == "offer-1" and shop.counter.balance_hint.text == hint and client.room == before,
		"重复广播保持货架节点、键盘焦点、详情和余额，不触发购买")
	Pointer.hover_at(window, _button(0).get_global_rect().get_center())
	await _settle()
	check.call(_button(0).has_focus() and shop.counter.selected == "offer-0", "从键盘转鼠标时焦点与预览一致")
	Pointer.hover_at(window, _button(2).get_global_rect().get_center())
	await _key(KEY_ENTER)
	check.call(client.room == before and shop.counter.selected == "offer-2", "查看禁用商品时 Enter 不会购买之前聚焦的商品")
	_button(1).grab_focus()
	await _bag()
	await _click(shop.minimize)
	check.call(not shop.visible and not shop.scenery.visible and main.router.restore.is_visible_in_tree(), "收起商栈后显示恢复入口")
	await _click(main.router.restore)
	check.call(shop.is_visible_in_tree() and client.room == before and shop.counter.selected == "offer-1", "恢复保留货架")
	var hand_size: int = _player().scrolls.size()
	_button(0).grab_focus()
	await _key(KEY_ENTER)
	check.call(client.room.state.phase.shop.offers[0].get("sold", false) and _player().gold == 160 \
		and _player().scrolls.size() == hand_size + 1, "Enter 购买卷轴，扣款一次")
	main._skip_playback()
	await _settle()
	check.call(shop.is_visible_in_tree() and _button(0).disabled and _button(0).get_node("Goods").sold
		and _button(0).accessibility_name.contains("已售罄"), "购买后原处售罄")
	if extended:
		await _shot("sold")
		await _click(_button(0))
		check.call(_player().gold == 160 and _player().scrolls.size() == hand_size + 1, "售罄商品不能再次购买")
		Pointer.click_button(_button(1))
		main._process(0.16 / main._presentation_rate)
		await _settle()
		check.call(main.playback.queue.current_event().type == "goldChanged" and shop.scenery.playing() \
			and shop.scenery.amount.text == "支付 110 金币" and shop.scenery.note.text == "160  →  50", "付款事件显示扣款额")
		check.call(_cue_matches(main.playback.queue.current_event().id, &"buy", main.audio.event_audio.BUY),
			"商栈扣款时播放买入声")
		await _shot("payment")
		var progress: float = main.playback.queue.progress()
		var speed: bool = main.playback_speed.button_pressed
		main._set_local_menu(true)
		main._process(0.65)
		check.call(main.playback.queue.progress() == progress and shop.counter.presentation_rate == 0.0, "菜单暂停扣款动画")
		main._set_local_menu(false)
		main.playback_speed.button_pressed = not speed
		check.call(main.playback.queue.progress() == progress and shop.counter.presentation_rate == (1.0 if speed else 2.0), "切速不中断付款")
		main._process(0.24 / main._presentation_rate)
		await _settle()
		var pickup = main.outcome_overlay
		check.call(pickup.showing_rewards() and not shop.scenery.playing() and shop.scenery.visible \
			and pickup.loot.get_child(0).get_node("Stage/Art/Icon").texture == Art.icon(weapon), "装备入包沿用场景与货架图片")
		pickup.loot.finish_reveal()
		await _shot("gear-receipt")
		await _key(KEY_ESCAPE)
		main.playback_speed.button_pressed = speed
		check.call(_player().gold == 50 and _player().equipment[0].kind == weapon and _button(1).disabled,
			"连续购买装备后返回原货架")
	await _click(shop.leave_shop)
	check.call(client.room.state.phase.kind == "turnComplete" and not shop.visible and shop.counter.selected.is_empty(), "离开商栈清空预览")
	main._on_leave_room()


func _mountain(id: String) -> void:
	await _enter(10, 850, id)
	if client.room.state.phase.kind != "shop":
		main._on_leave_room()
		return
	await _shot(id)
	var growth: Dictionary = client.room.state.phase.shop.offers[5]
	var property: String = {"attack":"baseAttack", "defense":"baseDefense", "maxHp":"maxHp"}[growth.stock.option]
	var initial: int = _player()[property]
	await _click(_button(5))
	check.call(_player()[property] == initial + Catalog.stat_growth_info(growth.stock.option).value and _player().gold == 850 - growth.price \
		and _button(5).disabled, "永久成长只扣款一次，实际增量与目录一致")
	main._on_leave_room()


func _full_slots() -> void:
	await _enter(10, 750)
	check.call(client.edit_local_game(client.room.seat, "fill").is_empty(), "预置满槽装备")
	await _settle()
	for index in [1, 4]:
		Pointer.hover_at(window, _button(index).get_global_rect().get_center())
		await _settle()
		var comparison := shop.counter._comparison
		var owned := PackedStringArray()
		for line: Label in comparison.get_children():
			owned.append(line.text)
		check.call(comparison.is_visible_in_tree() and shop.counter.portrait.get_global_rect().encloses(comparison.get_global_rect()) \
			and owned[0].contains("需取舍") and owned.size() == (5 if index == 4 else 3), "当前装备完整对比 " + str(owned))
		await _shot("compare-%d" % index)
	Pointer.hover_at(window, _button(0).get_global_rect().get_center())
	await _settle()
	check.call(shop.counter.shop_name.is_visible_in_tree() and shop.counter.speech.get_global_rect().end.y \
		> shop.counter.portrait.get_global_rect().end.y - 42, "从双饰品切回卷轴，店主对话收回左下角")
	var accessory: String = client.room.state.phase.shop.offers[4].stock.kind
	var accessories: Array = _player().equipment.filter(func(item): return Catalog.equipment_info(item.kind).category == "accessory")
	await _click(_button(4))
	var outcome = main.outcome_overlay
	var comparison = outcome.comparison
	check.call(client.room.state.phase.kind == "equipmentChoice" and comparison.buttons.size() == 3 \
		and comparison.offer.find_child("Icon", true, false).texture == Art.icon(accessory), "买满槽饰品进入取舍")
	check.call(comparison.offer.get_global_rect().end.x < comparison.owned.global_position.x
		and comparison.footer.global_position.y >= comparison.owned.get_global_rect().end.y
		and comparison.buttons.decline.global_position.x > comparison.owned.global_position.x
		and not outcome.body_scroll.get_v_scroll_bar().visible, "饰品新品居左，旧物纵排，放弃固定在右下角")
	await _shot("swap")
	check.call(not main.game_menu.get_global_rect().intersects(outcome.minimize.get_global_rect())
		and outcome.minimize.get_global_rect().end.x + 8 <= main.game_menu.global_position.x, "装备取舍的隐藏与菜单互不遮挡")
	await _click(comparison.buttons[accessories[0].instanceId])
	check.call(shop.is_visible_in_tree() and _player().equipment.any(func(item): return item.kind == accessory) \
		and _button(4).disabled and shop.options.get_child_count() == 6, "替换后重回原货架")
	main._on_leave_room()


func _long_text() -> void:
	await _enter(10, 1500)
	var state: Dictionary = client._local_host._game._state
	var hero: Dictionary = state.players[client.room.seat]
	hero.name = "十六个汉字的昵称用于校验长名称啊"
	hero.equipment = [{"kind":"blackSunShard", "instanceId":"sun"}, {"kind":"reverseHourglass", "instanceId":"sand"}]
	var offers: Array = state.phase.shop.offers
	for i in 5:
		offers[i].stock.kind = ["bodySwap", "oniBlade", "namelessKnightArmor", "stormstepBoots", "warDrumEarring"][i]
	client._publish_local_room()
	await _settle()
	check.call(not main.overlay_host.has_node("DebugSeat") and shop.counter.status.text.contains(hero.name),
		"长昵称只保留在货架下方，不在顶端重复显示席位")
	for i in 6:
		_button(i).grab_focus()
		await _settle()
		var note := shop.counter.description
		check.call(note.get_line_count() <= 2 and note.get_line_count() == note.get_visible_line_count() \
			and shop.counter.portrait.size == Vector2(320, 424) and shop.size == Store.Counter.PANEL_MARKET,
			"长商品说明不截断 %d 行数 %d/%d 店主 %s 画框 %s" % [i, note.get_visible_line_count(), note.get_line_count(), shop.counter.portrait.size, shop.size])
		if i == 1:
			check.call(_button(i).tooltip_text.contains("第三次进化为里·鬼切")
				and _button(i).accessibility_name.contains("N"), "购买前标明鬼切基础品质与进化条件")
		if i in [0, 1, 4]:
			await _shot("long-%d" % i)
	await _click(_button(5))
	check.call(_player().statPurchases == 1 and _button(5).disabled, "预置长文后仍可购买")
	main._on_leave_room()


func _public_shelf() -> void:
	var sim := Sim.new([10])
	sim.open(4)
	var state := sim.host._game._state
	var actor: String = state.activePlayerId
	var buyer := sim.peer_for(actor)
	var observer := "a" if buyer != "a" else "b"
	state.players[actor].name = "十六个汉字的昵称用于校验长名称啊"
	for i in state.map.tiles.size():
		if state.map.tiles[i].type == "shop":
			state.players[actor].position = i - 1
			state.players[actor].forcedMovementRoll = 1
			break
	sim.act(buyer, {"type":"rollMovement"})
	client._handle_message({"type":"roomState", "room":sim.rooms[buyer]})
	main._skip_playback()
	await _settle()
	var face := _button(0)
	var card := face.get_node("Goods") as Store.Card
	var caption := card.caption
	var art := card.art
	var rarity := card.rarity
	var effect := card.effect
	var tooltip := face.tooltip_text
	check.call(art != null and not rarity.is_empty() and not tooltip.is_empty() and shop.leave_shop.is_visible_in_tree(),
		"四人房选购席能看卷轴和离店")
	client._handle_message({"type":"roomState", "room":sim.rooms[observer]})
	main._skip_playback()
	await _settle()
	var offer := _button(0)
	var shown := offer.get_node("Goods") as Store.Card
	Pointer.hover_at(window, _button(1).get_global_rect().get_center())
	await _settle()
	Pointer.hover_at(window, offer.get_global_rect().get_center())
	await _settle()
	check.call(not is_instance_valid(face) and shown.caption == caption and shown.art == art and shown.rarity == rarity
		and offer.accessibility_name.contains(caption) and offer.accessibility_description == tooltip and offer.tooltip_text == tooltip
		and shop.counter.preview_name.text.contains(caption) and shop.counter.description.text == effect.replace("\n", ""),
		"切到旁观席后未售卷轴的牌名、插图、稀有度、悬停说明与读屏信息一致")
	check.call(not shop.leave_shop.visible and not shop.counter.sell.visible and not shop.counter.recycle.visible
		and shop.options.get_children().all(func(button): return button.disabled)
		and shop.counter.balance_hint.text.is_empty() and not shop.counter._comparison.visible,
		"旁观席只能查看商品，不显示买卖操作、余额差额或装备对比")
	_fits(shop.options.get_children() + [shop.waiting, shop.counter.bag, shop.minimize])
	await _shot("waiting")
	var before := client.room.duplicate(true)
	Pointer.click_button(main.game_menu)
	await _settle()
	check.call(main.room_leave.is_visible_in_tree() and not main.local_menu.visible and shop.visible,
		"旁观席可打开联机菜单，保留货架")
	await _shot("online-menu")
	await _key(KEY_ESCAPE)
	check.call(not main.room_actions.visible and main.game_menu.has_focus() and before == client.room,
		"Esc 关闭房间菜单，不退出房间也不改变选购")
	Pointer.click_button(main.game_menu)
	Pointer.click_button(main.game_menu)
	check.call(not main.room_actions.visible and before == client.room, "再次点击菜单收起房间菜单")
	Pointer.click_button(main.game_menu)
	Pointer.click_at(window, Vector2(4, 4))
	check.call(not main.room_actions.visible and shop.visible and before == client.room, "点击菜单外部不离开房间")
	main._on_leave_room()


func _camp(extended: bool) -> void:
	client.start_local_game(4)
	main._skip_playback()
	var state: Dictionary = client._local_host._game._state
	var hero: Dictionary = state.players[client.room.seat]
	hero.position = 31
	hero.forcedMovementRoll = 1
	hero.gold = 100
	client._publish_local_room()
	await _settle()
	await _click(main.router.movement_die)
	await _click(main.outcome_overlay.options.buttons.decline)
	await _click(main.router.camp_shop)
	Pointer.hover_at(window, Vector2(4, 4))
	await _settle()
	check.call(shop.camp_shop_open and shop.counter.place == "camp" and not shop.minimize.visible, "守关门旅商")
	_fits(shop.options.get_children() + [shop.counter.bag, shop.counter.health, shop.leave_camp, shop.counter.portrait])
	var healing := shop.options.buttons.healing
	var scroll := shop.options.buttons.scroll
	check.call(healing.disabled and healing.text.contains("生命已满"), "满血禁止治疗并标注原因")
	await _shot("camp")
	Pointer.click_button(main.game_menu)
	await _settle()
	check.call(main.local_menu.visible and not main.game_menu.visible, "旅商入口共用本机菜单")
	await _key(KEY_ESCAPE)
	check.call(not main.local_menu.visible and main.game_menu.has_focus() and shop.camp_shop_open, "Esc 返回旅商")
	await _bag()
	# 走到安全区时通常满血，预置差两点，验证治疗预览与实际结算。
	var current: Dictionary = client._local_host._game._state.players[client.room.seat]
	current.hp -= 2
	client._publish_local_room()
	await _settle()
	check.call(not healing.disabled and healing.text.contains("恢复 2 点"), "实际恢复量受生命上限限制")
	await _shot("camp-hurt")
	var hand_size: int = _player().scrolls.size()
	await _click(scroll)
	check.call(shop.showing_rewards() and shop.loot.get_child_count() == 1 and _player().gold == 50 \
		and _player().scrolls.size() == hand_size + 1 and healing.is_visible_in_tree() and not healing.disabled, "卷轴购买后可继续治疗")
	await _shot("camp-scroll")
	_fits_receipt()
	if extended:
		Pointer.click_button(healing)
		main._process(0.48 / main._presentation_rate)
		await _settle()
		check.call(shop.scenery.playing() and shop.scenery.amount.text == "恢复 2 点生命" and shop.scenery.note.text == "18  →  20",
			"治疗反馈与预览一致")
		await _shot("healing")
		await _key(KEY_ESCAPE)
		check.call(_player().hp == _player().maxHp and _player().gold == 10 and not shop.showing_rewards() \
			and shop.counter.visible and healing.disabled and scroll.disabled and scroll.text.contains("还差 40"), "治疗后留在旅商，刷新金币和血量")
		await _shot("camp-healed")
	else:
		await _click(scroll)
		check.call(_player().gold == 0 and _player().scrolls.size() == hand_size + 2 and scroll.disabled and healing.disabled \
			and shop.loot.get_child_count() == 1, "回执连续买两张，扣到零金币")
	await _click(shop.leave_camp)
	check.call(not shop.visible and not shop.camp_shop_open and main.router.camp_shop.is_visible_in_tree() \
		and main.router.end_turn.is_visible_in_tree(), "离开旅商不结束回合")
	await _click(main.router.boss_gate)
	check.call(main.outcome_overlay.is_visible_in_tree() and client.room.state.phase.kind == "bossGateChoice",
		"掷骰过门后从旅商返回可重开首领入口")
	await _click(main.outcome_overlay.options.buttons.decline)
	check.call(main.router.boss_gate.is_visible_in_tree() and main.router.camp_shop.is_visible_in_tree()
		and not main.router.movement_die.visible and main.router.end_turn.visible, "再次退出保留两项操作，不再发骰")
	await _click(main.router.end_turn)
	check.call(not shop.visible and shop.loot.get_child_count() == 0 and shop.options.buttons.is_empty(), "换手清除所有旅商内容")
	main._on_leave_room()


func _fits_receipt() -> void:
	var buttons := shop.options.get_children()
	check.call(buttons.size() == 3 and buttons.all(func(button): return button.is_visible_in_tree() \
		and main.get_global_rect().encloses(button.get_global_rect())) and not shop.body_scroll.get_v_scroll_bar().visible,
		"回执不滚动，保留两个购买动作与离开")
