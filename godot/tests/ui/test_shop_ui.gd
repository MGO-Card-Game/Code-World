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
	var shelves := {}
	for region: String in ["foothill", "mountainside", "summit"]:
		var theme: Dictionary = Art.MARKETS[region]
		for key: String in ["room", "displays", "nav"]:
			var texture: Texture2D = theme[key]
			var expected: Vector2 = {"room": Vector2(480, 270), "displays": Vector2(288, 128), "nav": Vector2(78, 72)}[key]
			var signature := hash(texture.get_image().get_data())
			check.call(texture.get_size() == expected and not shelves.has(signature), "各地独立商栈素材 %s %s" % [region, key])
			shelves[signature] = true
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
		check.call(main.size == Vector2(960, 540), "实际画布 " + str(size))
		await _shelf(size.x == 960)
		for region: String in ["mountainside", "summit"]:
			await _mountain(region)
			if size.x == 960:
				await _offer_targets(region)
				await _shortage(region)
				await _full_slots(region)
				await _public_shelf(region)
		if size.x == 960:
			await _offer_targets()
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
	var market := shop.counter.market.is_visible_in_tree()
	if market:
		check.call(rect == main.get_global_rect() and not shop.counter.portrait.is_visible_in_tree()
			and shop.scenery.picture == Art.MARKETS[shop.counter.place].room and shop.scenery.picture.get_size() * 2 == main.size, "商栈使用整倍店景和全屏柜台")
		controls.append_array([menu, main.playback_speed])
	else:
		check.call(main.get_global_rect().encloses(rect) and not rect.intersects(main.playback_speed.get_global_rect())
			and not rect.intersects(menu.get_global_rect()), "面板不越界、不挡菜单或倍速 " + str(rect))
		check.call(shop.counter.portrait.size == shop.counter.portrait.texture.get_size() * 2, "原画整数倍显示")
	check.call(menu.is_visible_in_tree() and menu.get_global_rect() == Rect2(main.size.x - 98, 12, 32, 32)
		and menu.get_global_rect().end.x + 8 == main.playback_speed.global_position.x
		and menu.icon != null and menu.get_theme_stylebox("normal") is StyleBoxTexture
		and not main.overlay_host.has_node("DebugSeat"), "商店使用右上角统一菜单，顶部不显示席位")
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
	_fits(shop.options.get_children() + [shop.counter.market._purse, shop.counter.description, shop.counter.balance_hint,
		shop.counter.bag, shop.minimize, shop.leave_shop])
	check.call(shop.counter.market.merchant.is_visible_in_tree() and shop.counter.preview_name.text.contains("八面骰印") \
		and shop.counter.balance_hint.text.contains("160 金币") and not _button(0).disabled, "首张卷轴和余额预览")
	await _shot("foothill")
	var before := client.room.duplicate(true)
	var places := shop.options.get_children().map(func(b): return b.get_global_rect())
	var market := shop.counter.market
	check.call(not shop.counter.sell.is_visible_in_tree() and not shop.counter.recycle.is_visible_in_tree(),
		"山脚的出售与回收只在店主菜单中出现")
	if extended and DisplayServer.get_name() != "headless":
		var bubble := Rect2i(market._hint.get_global_rect().grow(8))
		await RenderingServer.frame_post_draw
		var idle := window.get_texture().get_image().get_region(bubble)
		Pointer.hover_at(window, market._hint.get_global_rect().get_center())
		await _settle()
		await RenderingServer.frame_post_draw
		var hovered := window.get_texture().get_image().get_region(bubble)
		check.call(market.merchant.is_hovered() and hovered.get_data() == idle.get_data(), "悬停店主气泡不额外画框")
	await _click(market.merchant)
	check.call(market.menu.is_visible_in_tree() and shop.counter.sell.has_focus() and shop.counter.recycle.disabled,
		"点击店主后可出售卷轴，空装备栏不能回收")
	await _shot("merchant")
	await _key(KEY_ESCAPE)
	check.call(market.merchant.has_focus() and not market.menu.visible and not main.local_menu.visible, "Esc 只收起店主菜单")
	await _key(KEY_ENTER)
	check.call(market.menu.visible, "键盘可以与店主交谈")
	await _click(_button(0))
	check.call(not market.menu.visible and before == client.room, "点击收购菜单外关闭，不误买下层商品")
	Pointer.click_at(window, market._hint.get_global_rect().get_center())
	await _settle()
	check.call(market.menu.visible, "店主的对话提示也能打开收购菜单")
	await _key(KEY_ESCAPE)
	if extended:
		Pointer.click_at(window, Vector2(294, 204))
		await _settle()
		check.call(market.menu.visible and before == client.room, "点卷轴左侧的手掌只与店主交谈")
		await _key(KEY_ESCAPE)
		await _resize_market("foothill")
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
	check.call(places == shop.options.get_children().map(func(b): return b.get_global_rect()), "售出后六件商品和价签保持原位")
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


func _offer_targets(region := "foothill") -> void:
	# 六个按钮的顺序仍是房主报价顺序，画面位置由底座决定。
	for tag in [false, true]:
		await _enter(10, 15000, region)
		var placements := [1, 3, 0, 2, 4, 5]
		for i in placements.size():
			var button := _button(i)
			var rect := button.get_global_rect()
			var point := rect.position + Vector2(128 if tag and i == 1 else 96, 108 if tag else 48)
			var offer: Dictionary = client.room.state.phase.shop.offers[i]
			var gold: int = _player().gold
			Pointer.hover_at(window, point)
			await _settle()
			check.call(shop.counter.selected == "offer-%d" % i and button.get_node("Goods").display == placements[i],
				"实物与价签预览同一件商品 %d" % i)
			Pointer.click_at(window, point)
			main._skip_playback()
			await _settle()
			check.call(client.room.state.phase.shop.offers[i].get("sold", false)
				and _player().gold == gold - offer.price and button.get_global_rect() == rect,
				"按报价原位买入一次 %d，点击价签 %s" % [i, tag])
		await _click(shop.leave_shop)
		main._on_leave_room()
	if region != "foothill":
		return
	await _enter(10, 750)
	var state: Dictionary = client._local_host._game._state
	var offers: Array = state.phase.shop.offers
	offers[5].stock = offers[1].stock.duplicate(true)
	offers.reverse()
	client._publish_local_room()
	await _settle()
	check.call(_button(1).get_node("Goods").display == _button(5).get_node("Goods").display
		and not _button(1).get_global_rect().intersects(_button(5).get_global_rect()), "同款装备仍有独立的陈列位置")
	await _click(_button(5))
	check.call(offers[0].id == 5 and _button(5).disabled and not _button(1).disabled
		and _player().gold == 500, "重复品类和反序广播按原报价 ID 购买")
	main._on_leave_room()


func _mountain(id: String) -> void:
	await _enter(10, 850, id)
	if client.room.state.phase.kind != "shop":
		main._on_leave_room()
		return
	var market := shop.counter.market
	var shop_title := "云海商栈" if id == "mountainside" else "星月遗迹"
	var region_name := "云雾山腰" if id == "mountainside" else "雷鸣峰顶"
	var offers: Array = client.room.state.phase.shop.offers
	_fits(shop.options.get_children() + [market._purse, shop.counter._detail, shop.counter.bag, shop.minimize, shop.leave_shop])
	check.call(market.is_visible_in_tree() and market.accessibility_name.contains(region_name)
		and market.merchant.accessibility_name.contains(shop_title) and not shop.counter.shop_name.is_visible_in_tree()
		and market._signs.all(func(sign): return sign.atlas == Art.MARKETS[id].nav), "店景、无障碍店名、背包和路牌 " + id)
	for i in offers.size():
		var card := _button(i).get_node("Goods") as Store.Card
		check.call(card.region == id and card.cost == offers[i].price
			and _button(i).accessibility_name.contains(str(card.cost) + " 金币"), "按本层报价显示价签 %s %s" % [id, i])
	await _shot(id)
	var hotspot := Vector2(193, 90) if id == "mountainside" else Vector2(308, 70)
	var before := client.room.duplicate(true)
	Pointer.click_at(window, hotspot * 2)
	await _settle()
	check.call(market.menu.is_visible_in_tree() and shop.counter.sell.has_focus() and shop.counter.recycle.disabled,
		"点击指南针或浮晶打开本地店主收购菜单 " + id)
	await _shot(id + "-merchant")
	await _click(_button(0))
	check.call(not market.menu.visible and before == client.room, "关闭菜单时不会误购 " + id)
	if window.size == Vector2i(960, 540):
		await _resize_market(id)
	await _bag()
	await _click(shop.minimize)
	check.call(not shop.visible and not shop.scenery.visible, "暂时隐藏店景 " + id)
	await _click(main.router.restore)
	check.call(shop.scenery.picture == Art.MARKETS[id].room and before == client.room, "恢复本层商店、余额和报价 " + id)
	var shelf := shop.options.get_children().map(func(b): return b.get_global_rect())
	var growth: Dictionary = client.room.state.phase.shop.offers[5]
	var property: String = {"attack":"baseAttack", "defense":"baseDefense", "maxHp":"maxHp"}[growth.stock.option]
	var initial: int = _player()[property]
	await _click(_button(5))
	check.call(_player()[property] == initial + Catalog.stat_growth_info(growth.stock.option).value and _player().gold == 850 - growth.price \
		and _button(5).disabled and _button(5).get_node("Goods").sold
		and shelf == shop.options.get_children().map(func(b): return b.get_global_rect()), "永久成长只扣款一次，售罄不移位 " + id)
	await _shot(id + "-sold")
	await _click(_button(5))
	check.call(_player().gold == 850 - growth.price, "售罄后不可重复购买 " + id)
	await _click(shop.leave_shop)
	check.call(client.room.state.phase.kind == "turnComplete" and not market.visible, "离开后清理柜台 " + id)
	main._on_leave_room()


func _resize_market(region: String) -> void:
	var first := _button(0)
	var before := client.room.duplicate(true)
	var layout := shop.options.get_children().map(func(b): return b.get_global_rect())
	for canvas: Vector2i in [Vector2i(2560, 1348), Vector2i(1281, 719), Vector2i(1600, 900), Vector2i(1280, 540), Vector2i(960, 540)]:
		window.size = canvas
		main._process(0.0)
		Pointer.hover_at(window, Vector2(4, 4))
		await _settle()
		var market := shop.counter.market
		_fits(shop.options.get_children() + [market._purse, shop.counter._detail, shop.counter.bag, shop.minimize, shop.leave_shop])
		check.call(main.size == Vector2(960, 540) and _button(0) == first and before == client.room
			and layout == shop.options.get_children().map(func(b): return b.get_global_rect()),
			"窗口缩放保持店景和全部货位、报价与节点 " + region + str(canvas))
		for control: Control in [shop.counter._detail, shop.counter.bag, shop.leave_shop]:
			check.call(main.size.y - control.get_global_rect().end.y == 8,
				"柜台底部留白固定 %s %s %s" % [region, canvas, control.name])
		if canvas == Vector2i(2560, 1348) and DisplayServer.get_name() != "headless":
			# 说明栏下方的柜面保留纵向纹理，不能用底图最后一行拉满。
			await RenderingServer.frame_post_draw
			var image := window.get_texture().get_image()
			var upper := image.get_region(Rect2i(0, image.get_height() - 4, image.get_width(), 2))
			var lower := image.get_region(Rect2i(0, image.get_height() - 2, image.get_width(), 2))
			check.call(upper.get_data() != lower.get_data(), "柜台正面没有拉伸竖纹 " + region)
		if canvas.x != 960:
			await _shot(region + "-resize")
		await _click(market.merchant)
		check.call(market.menu.visible and before == client.room, "窗口变化后点击店主不误购 " + region)
		await _key(KEY_ESCAPE)


func _shortage(region: String) -> void:
	await _enter(10, 100, region)
	var before := client.room.duplicate(true)
	var cost: int = before.state.phase.shop.offers[5].price
	var hint := "还差 %d" % (cost - _player().gold)
	_button(1).grab_focus()
	Pointer.hover_at(window, _button(5).get_global_rect().get_center())
	await _key(KEY_ENTER)
	check.call(_button(5).disabled and _button(5).accessibility_name.contains(hint)
		and shop.counter.balance_hint.text.contains(hint) and before == client.room, "提示准确差额且回车不误购 " + region)
	await _shot(region + "-short")
	await _click(_button(5))
	check.call(before == client.room, "缺钱时点击无扣款 " + region)
	main._on_leave_room()


func _full_slots(region := "foothill") -> void:
	var prefix := "" if region == "foothill" else region + "-"
	await _enter(10, 750, region)
	check.call(client.edit_local_game(client.room.seat, "fill").is_empty(), "预置满槽装备")
	await _settle()
	for index in [1, 4]:
		Pointer.hover_at(window, _button(index).get_global_rect().get_center())
		await _settle()
		var comparison := shop.counter._comparison
		var owned := PackedStringArray()
		for line: Label in comparison.get_children():
			owned.append(line.text)
		check.call(comparison.is_visible_in_tree() and shop.counter.market.comparison.get_global_rect().encloses(comparison.get_global_rect()) \
			and owned[0].contains("需取舍") and owned.size() == (5 if index == 4 else 3), "当前装备完整对比 " + str(owned))
		_fits(shop.options.get_children() + [shop.counter.market.comparison, shop.counter._detail, shop.minimize])
		await _shot(prefix + "compare-%d" % index)
	Pointer.hover_at(window, _button(0).get_global_rect().get_center())
	await _settle()
	check.call(not shop.counter.market.comparison.visible and not shop.counter.shop_name.is_visible_in_tree()
		and shop.counter.market.merchant.is_visible_in_tree(), "切回卷轴时收起装备对比，保留店主且无招牌")
	var accessory: String = client.room.state.phase.shop.offers[4].stock.kind
	var paid_balance: int = _player().gold - client.room.state.phase.shop.offers[4].price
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
	check.call(shop.scenery.place == region and shop.scenery.picture == Art.MARKETS[region].room, "取舍保留正确的商栈背景 " + region)
	await _shot(prefix + "swap")
	check.call(not main.game_menu.get_global_rect().intersects(outcome.minimize.get_global_rect())
		and outcome.minimize.get_global_rect().end.x + 8 <= main.game_menu.global_position.x, "装备取舍的隐藏与菜单互不遮挡")
	var swap: Button = comparison.buttons[accessories[0].instanceId]
	var quote := swap.text
	check.call(_player().gold == paid_balance, "进入装备取舍前只扣标价 " + region)
	await _click(swap)
	var salvage: int = _player().gold - paid_balance
	check.call(salvage > 0 and quote.contains("+%d 金币" % salvage), "换下原饰品后余额增加值与预览一致 " + region)
	check.call(shop.is_visible_in_tree() and _player().equipment.any(func(item): return item.kind == accessory) \
		and _button(4).disabled and shop.options.get_child_count() == 6 and shop.counter.place == region, "替换后重回原货架 " + region)
	main._on_leave_room()


func _long_text() -> void:
	await _enter(10, 15000)
	var state: Dictionary = client._local_host._game._state
	var hero: Dictionary = state.players[client.room.seat]
	hero.name = "十六个汉字的昵称用于校验长名称啊"
	hero.equipment = [{"kind":"blackSunShard", "instanceId":"sun"}, {"kind":"reverseHourglass", "instanceId":"sand"}]
	var offers: Array = state.phase.shop.offers
	for i in 5:
		offers[i].stock.kind = ["bodySwap", "oniBlade", "namelessKnightArmor", "stormstepBoots", "warDrumEarring"][i]
	client._publish_local_room()
	await _settle()
	check.call(not main.overlay_host.has_node("DebugSeat") and shop.counter.status.text.contains(hero.name)
		and shop.counter.market._purse.get_global_rect().encloses(shop.details.get_global_rect()), "保留长昵称，五位数余额不越界")
	for i in 6:
		_button(i).grab_focus()
		await _settle()
		var note := shop.counter.description
		check.call(note.get_line_count() <= 2 and note.get_line_count() == note.get_visible_line_count() \
			and shop.get_global_rect().encloses(note.get_global_rect()), "长商品说明不截断 %d" % i)
		if i == 1:
			check.call(_button(i).tooltip_text.contains("第三次进化为里·鬼切")
				and _button(i).accessibility_name.contains("N"), "购买前标明鬼切基础品质与进化条件")
		if i in [0, 1, 4]:
			await _shot("long-%d" % i)
	await _click(_button(5))
	check.call(_player().statPurchases == 1 and _button(5).disabled, "预置长文后仍可购买")
	main._on_leave_room()


func _public_shelf(region := "foothill") -> void:
	var prefix := "" if region == "foothill" else region + "-"
	var sim := Sim.new([10])
	sim.open(4)
	var state := sim.host._game._state
	var actor: String = state.activePlayerId
	var buyer := sim.peer_for(actor)
	var observer := "a" if buyer != "a" else "b"
	state.players[actor].name = "十六个汉字的昵称用于校验长名称啊"
	for i in state.map.tiles.size():
		if state.map.tiles[i].type == "shop" and state.map.tiles[i].region == region:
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
	await _click(shop.counter.market.merchant)
	check.call(shop.counter.market.menu.visible, "选购席打开店主菜单 " + region)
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
	check.call(shown.region == region and not shop.leave_shop.visible and not shop.counter.sell.visible and not shop.counter.recycle.visible
		and not shop.counter.market.merchant.is_visible_in_tree() and not shop.counter.market.menu.visible
		and shop.options.get_children().all(func(button): return button.disabled)
		and shop.counter.balance_hint.text.is_empty() and not shop.counter._comparison.visible,
		"旁观席只能查看商品，不显示买卖操作、余额差额或装备对比")
	_fits(shop.options.get_children() + [shop.waiting, shop.counter.bag, shop.minimize])
	await _shot(prefix + "waiting")
	var before := client.room.duplicate(true)
	Pointer.click_at(window, main.size * Vector2(0.5, 0.18))
	await _click(offer)
	check.call(before == client.room and not shop.counter.market.menu.visible, "旁观席不能代为买卖 " + region)
	Pointer.click_button(main.game_menu)
	await _settle()
	check.call(main.room_leave.is_visible_in_tree() and not main.local_menu.visible and shop.visible,
		"旁观席可打开联机菜单，保留货架")
	await _shot(prefix + "online-menu")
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
