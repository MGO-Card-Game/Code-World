extends RefCounted

## 本机主场景实机回放。所有事件都由投骰生成，只有边界测试预置物品或属性。
const Client = preload("res://scripts/client/net/game_client.gd")
const Pointer = preload("res://tests/test_battle_pve.gd")
const Event = preload("res://scripts/client/ui/map_event/map_event_overlay.gd")
const Simulation = preload("res://tests/room_simulation.gd")
const SEEDS := {
	"hotSpring": 68, "roadsideRespite": 16, "fallingRocks": 14, "mire": 285,
	"doomPossession": 51, "impulseBuy": 82, "lostPurse": 4, "coinRain": 24,
	"travelerGift": 9, "campfire": 41, "weaponInStone": 38, "fallenAdventurer": 132,
	"requisition": 139, "twinSlayer": 89, "weaponCollector": 103, "commerceOutpost": 100,
	"eliteHunter": 21, "guardianInscription": 123, "veteranGuidance": 151,
	"harmony": 27, "casinoRoulette": 232,
}
const NEXT := {"casinoRoulette":"casino", "eliteHunter":"battle", "commerceOutpost":"mapEventTravelChoice",
	"harmony":"mapEventHarmonyChoice"}
const REWARDS := ["lostPurse", "coinRain", "travelerGift", "campfire", "weaponInStone", "fallenAdventurer"]

var check: Callable
var capture: Callable
var main: Node
var client: Client
var event: Event
var window: Window


func _init(check_fn: Callable, scene: Node, game_client: Client) -> void:
	check = check_fn
	main = scene
	client = game_client
	event = main.map_event_overlay
	window = main.get_window()


func _settle() -> void:
	for frame in 4:
		await main.get_tree().process_frame


func _shot(label: String) -> void:
	if capture.is_valid():
		Pointer._hover_at(window, Vector2(4, 4))
		await capture.call("%s-%dx%d" % [label, window.size.x, window.size.y])


func _key(code: Key) -> void:
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.pressed = pressed
		window.push_input(key, true)


func run() -> void:
	var old_size := window.size
	var old_processing := main.is_processing()
	main.set_process(false)
	_check_art()
	for size: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = size
		# 手动推进演出时已关闭 _process，同时手动执行其中的整数倍画布调整。
		main._fill_window()
		await _settle()
		var canvas := Vector2i(960, 540) if size.x == 1920 else size
		check.call(Vector2i(main.size) == canvas, "实际画布与窗口整数倍相符 " + str(size))
		if size.x == 960:
			for id: String in SEEDS:
				await _notice(id)
			await _edges()
			await _transfers()
		else:
			for id: String in ["fallingRocks", "impulseBuy", "campfire", "commerceOutpost"]:
				await _notice(id)
		await _harmony()
		await _lists()
	main._on_leave_room()
	window.size = old_size
	main._fill_window()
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
	var equipped := {"weaponInStone":110, "weaponCollector":27}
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
	check.call(event.is_visible_in_tree() and event.options.buttons.has("ack") and not event.options.buttons.ack.disabled,
		"落地和结算完毕才允许确认 " + event.art.id)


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
	var labels := event.results.find_children("*", "Label", true, false)
	return " ".join(labels.map(func(label: Label): return label.text))


func _notice(id: String) -> void:
	await _start(id)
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
			check.call(_text().contains("生命 -2 20 → 18") and not event.details.text.contains("损失"), "生命只结算一次")
		"impulseBuy":
			check.call(_text().contains("金币 -15 50 → 35 基础攻击 +1 5 → 6    永久 生命 -3 20 → 17"), "三项得失按结算顺序出现")
		"hotSpring":
			check.call(_text().contains("生命已满") and event.details.text.contains("掷出 3 点"), "满血仍保留温泉骰点")
		"campfire":
			check.call(event.loot.get_child_count() == 2 and event.title.text.count("野味") == 1, "篝火两张牌，说明只读一次")
		"mire":
			check.call(_text().contains("下一回合无法移动"), "沼泽效果")
		"doomPossession":
			check.call(_text().contains("持续 5 回合"), "厄运回合数")
	await _shot(id)
	await _confirm()
	check.call(client.room.state.phase.kind == NEXT.get(id, "turnComplete"), "确认后进入预期阶段 " + id)
	if id == "commerceOutpost":
		check.call(event.options.buttons.accept.disabled and _text().contains("还差 50 金币"), "商队车费不足")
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
	Pointer._hover_at(window, second.get_global_rect().get_center())
	var summary := event.details.text
	Pointer._hover_at(window, Vector2(4, 4))
	check.call(summary.contains("5 → 6") and summary.contains("2 → 1") and event.details.text != summary, "悬停预览后还原")
	first.grab_focus()
	check.call(event.details.text.contains("5 → 4") and event.details.text.contains("2 → 3"), "键盘预览强化防御")
	_key(KEY_TAB)
	check.call(second.has_focus() and event.details.text == summary, "键盘与指针的强化攻击预览一致")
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


func _transfers() -> void:
	var sim := Simulation.new([58])
	var names := {"player1":"沿着山脚荒径追寻远古宝藏的赤焰旅者",
		"player2":"走过云雾山腰的苍潮旅者", "player3":"岚风", "player4":"星辉旅者"}
	check.call(sim.open(4, names).is_empty(), "四人房间使用长昵称")
	var state := sim.host._game._state
	for id: String in ["player1", "player2", "player3"]:
		state.players[id].scrolls = [{"kind":"guard", "instanceId":"from-" + id}]
	sim.host._broadcast()
	check.call(sim.act("d", {"type":"rollMovement"}).is_empty(), "四席触发拿来主义")
	for peer: String in ["d", "a"]:
		client._handle_message({"type":"roomState", "room":sim.rooms[peer]})
		main._skip_playback()
		await _settle()
		_fit("requisition")
		var donors := []
		for slot in event.loot.get_children():
			var card: ScrollCard = slot.get_node("Stage/Art/Scroll")
			var source: Label = slot.get_node("Source")
			donors.append(source.text.get_slice("\n", 0))
			check.call(card.card_name == ("护盾卷轴" if peer == "d" else "一张卷轴")
				and event.body_scroll.get_global_rect().encloses(source.get_global_rect()), "长昵称与各席可见的牌面 " + peer)
		check.call(donors.size() == 3 and event.title.text == "星辉旅者共收到 3 张卷轴。"
			and event.options.buttons.is_empty() == (peer != "d")
			and ["player1", "player2", "player3"].all(func(id): return "来自" + state.players[id].name in donors),
			"三张同种卷轴按不同来源保留，只有收牌席能确认")
		await _shot("requisition-" + peer)
	main._on_leave_room()


func _edges() -> void:
	await _start("fallingRocks")
	client.edit_local_game(client.room.seat, "one")
	await _roll()
	check.call(_text().contains("保留 1 点生命") and not _text().contains("-2") and not event.details.text.contains("损失"),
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
	client._local_host._game._state.players[client.room.seat].gold = 100
	client._publish_local_room()
	await _roll()
	await _confirm()
	check.call(not event.options.buttons.accept.disabled and _text().contains("支付后剩余 0 金币"), "车费刚好足够")
	Pointer.click_button(event.options.buttons.accept)
	main._skip_playback()
	check.call(client.room.state.phase.kind == "shop" and client.room.state.players[client.room.seat].gold == 0, "付费一次并进入商店")
	main._on_leave_room()

	await _start("impulseBuy")
	Pointer.click_button(main.router.movement_die)
	while main.playback.is_playing() and not event.visible:
		main._process(main.playback.queue.remaining_ms() / 1000.0)
	check.call(_text().contains("金币 -15") and not _text().contains("基础攻击") and event.options.buttons.ack.disabled,
		"先播扣费，未播出的属性变化仍隐藏")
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
	check.call(event.modulate.a == 1.0 and not event.options.buttons.ack.disabled and _text().contains("生命 -3"),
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
	check.call(_text().contains("基础攻击 +1") and not _text().contains("生命 -3")
		and _text().contains("及时收手"), "没有掉血时保留原旁白，不虚报伤害")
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
