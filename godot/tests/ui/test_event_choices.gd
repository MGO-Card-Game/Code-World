extends "res://tests/support/map_phase_case.gd"

const EventView = preload("res://scripts/client/ui/map_event/map_event_view.gd")
const Results = preload("res://scripts/client/ui/map_event/map_event_results.gd")


func run() -> void:
	_test_event_identity()
	state.map.regions.append({"id": "summit", "name": "山巅", "startIndex": 64, "endIndex": 95,
		"entryIndex": 65, "gateIndex": 64, "bossEnemyId": "dragon", "requirements": []})
	state.map.tiles = []
	for index in 96:
		state.map.tiles.append({"id": index, "region": state.map.regions[floori(index / 32.0)].id,
			"type": "shop" if index == 3 else "event", "label": "商栈" if index == 3 else "山道%d" % index})
	hero.equipment = [{"instanceId": "armor", "kind": "bloodthirstyBattleplate"}]
	hero.blessings = [{"instanceId": "buff", "kind": "giantStrength"}]
	state.playerDerived[A].blessingCapacity = 2
	for kind: String in ["shortRangeTeleportCharm", "anywhereDoor", "gameMeat", "might", "retrace", "battlefieldMedicine"]:
		hero.scrolls.append({"instanceId": kind, "kind": kind})
		if "map" in Catalog.scroll_info(kind).timings:
			state.viewerPlayableScrollIds.map.append(kind)
	state.players[B].scrolls = [{"instanceId": "theirs", "kind": "guard"}]
	_test_events()
	await _test_event_items()
	_test_pickups()


func _test_event_identity() -> void:
	var snapshot := {"phase":_notice(), "turn":7}
	var notice: Dictionary = snapshot.phase.notice
	notice.kind = "commerceOutpost"
	notice.revealAfterEventId = 6
	var start := EventView.new(snapshot, A)
	check.call(start.key == ["mapEventNotice", 7, A, A, "commerceOutpost", 6], "同一事件按回合、本席、玩家和揭晓边界绑定")
	snapshot.phase = _event_choice("mapEventTravelChoice")
	var choice := EventView.new(snapshot, A)
	check.call(choice.continues(start.key) and choice.key == ["mapEventTravelChoice", 7, A, A, "commerceOutpost", 0, 3],
		"同一事件进入选择复用插画，保留效果序号与落点")
	check.call(not EventView.new(snapshot, B).continues(start.key), "换席不能复用上席的事件进度")
	snapshot.turn += 1
	check.call(not EventView.new(snapshot, A).continues(start.key), "跨回合相同事件重新揭晓")
	snapshot.phase = {"kind":"mapEventNotice", "notice":notice}
	for flag: String in ["rollPending", "checkPending", "exchangePending", "lakeWeaponId"]:
		notice[flag] = true
		var subview := EventView.new(snapshot, B)
		check.call(subview.notice and not subview.mine and subview.check_options({}).is_empty()
			and subview.key[0] == {"rollPending":"coinRainRoll", "checkPending":"mapEventCheck",
				"exchangePending":"scrollCollector", "lakeWeaponId":"lakeGoddess"}[flag], "子画面沿用通知揭晓权限 " + flag)
		notice.erase(flag)
	snapshot.lastEvents = [{"id":6, "type":"scrollGranted", "playerId":A, "kind":"guard"},
		{"id":7, "type":"scrollGranted", "playerId":B, "kind":"guard"},
		{"id":8, "type":"scrollGranted", "playerId":A, "kind":"might"}]
	var items := Results.rewards(notice, snapshot, A)
	check.call(items.size() == 1 and items[0].name == Catalog.scroll_name("might"), "只收集揭晓边界后的本事件受领人奖励")


func _test_events() -> void:
	state.phase = _notice()
	state.phase.notice.revealAfterEventId = 1
	state.lastEvents = [{"id": 1, "type": "narration", "text": "前置"}, {"id": 2, "type": "narration", "text": "结果"}]
	_broadcast()
	check.call(not event.visible, "notice waits for its boundary")
	main._process(0.420)
	check.call(event.is_visible_in_tree() and event.kicker.text == "休整" and event.title.text == "山涧温泉", "notice opens during result playback")
	check.call(event.details.text.begins_with("石缝间") and event.details.text.ends_with("第一条\n秘密牌名"),
		"没有结构化记录时，场景短句与本席有权看到的旁白均按原顺序显示")
	_locked(event.options.buttons.ack)
	check.call(event.options.buttons.ack.text == "事件结算中……", "notice labels playing state")
	main._skip_playback()
	state.lastEvents = []
	var ack: Button = event.options.buttons.ack
	var resumes := _phase_fixtures()
	resumes.resolveTile = {"kind": "resolveTile", "tileIndex": 1, "checkEncounter": true}
	var labels := {"casino": "走进赌场", "equipmentChoice": "处理装备", "mapEventScrollChoice": "选择卷轴",
		"mapEventEquipmentChoice": "决定是否交易", "mapEventTravelChoice": "决定是否启程",
		"mapEventHarmonyChoice": "选择调和方向", "resolveTile": "追踪精英"}
	check.call(ack.text == "继续前行", "default continuation")
	for kind: String in labels:
		state.phase.notice.resume = resumes[kind]
		_broadcast()
		check.call(event.options.buttons.ack == ack and ack.text == labels[kind], "same button, continuation " + kind)
	_press(ack, {"type": "acknowledgeMapEvent"})
	_broadcast(B)
	check.call(event.waiting.text == "等待青岚确认……" and event.options.buttons.is_empty()
		and event.details.text.ends_with("获得了卷轴") and not event.details.text.contains("秘密牌名"), "redacted event notice")

	for kind: String in EVENT_CHOICES:
		state.phase = _event_choice(kind)
		var id: int = main.playback.queue.watermark() + 1
		state.lastEvents = [{"id": id, "type": "narration", "text": "演出中"}]
		_broadcast()
		check.call(not event.visible, "choice waits for playback: " + kind)
		main._skip_playback()
		state.lastEvents = []
		check.call(event.is_visible_in_tree() and event.minimize.visible, "active event choice: " + kind)
		var nodes := event.options.get_children()
		_broadcast()
		check.call(event.options.get_children() == nodes, "event buttons reused: " + kind)
		match kind:
			"mapEventScrollChoice":
				check.call(nodes.size() == 1 and nodes[0].text.contains("灵活行动")
					and nodes[0].icon == EventOverlay.Sprites.scroll_thumbnail("remoteDice"), "only eligible scroll and its thumbnail")
				_press(nodes[0], {"type": "chooseMapEventScroll", "instanceId": "s-2"})
			"mapEventEquipmentChoice":
				check.call(nodes.size() == 1 and event.refuse.is_visible_in_tree()
					and not event.body_scroll.is_ancestor_of(event.refuse), "拒绝交易固定在候选列表之外")
				_press(nodes[0], {"type": "chooseMapEventEquipment", "instanceId": "armor"})
				_press(event.refuse.buttons.decline, {"type": "chooseMapEventEquipment"})
			"mapEventTravelChoice":
				var caption := nodes[0].get_node("Caption") as EventOverlay.OptionText
				check.call(nodes[0].text == "支付 30 金币 · 前往商栈" and caption.verb.text == "前往商栈"
					and caption.cost.text == "−30 金币", "车费与目的地在按钮及读屏文本中都可见")
				_press(nodes[0], {"type": "chooseMapEventTravel", "accept": true})
				_press(nodes[1], {"type": "chooseMapEventTravel", "accept": false})
				hero.gold = 29
				_broadcast()
				_locked(nodes[0])
				check.call(event.results.find_children("*", "Label", true, false).any(func(label: Label) -> bool:
					return label.text == "还差 1 金币"), "无需悬停即可看到车费缺口")
				hero.gold = 70
			"mapEventHarmonyChoice":
				for i in 3:
					_press(nodes[i], {"type": "chooseMapEventHarmony", "option": ["attackToDefense", "defenseToAttack", "decline"][i]})
				hero.baseAttack = 0
				hero.baseDefense = 0
				_broadcast()
				_locked(nodes[0])
				_locked(nodes[1])
				check.call(nodes[0].text.contains("基础攻击不足") and nodes[1].text.contains("基础防御不足")
					and not nodes[2].disabled, "两种转换均标出原因，仍可放弃调和")
				hero.baseAttack = 4
				hero.baseDefense = 2
		_broadcast(B)
		check.call(event.waiting.is_visible_in_tree() and event.waiting.text.contains(hero.name)
			and event.options.buttons.is_empty(), "other seat only waits: " + kind)


func _test_event_items() -> void:
	var first: int = main.playback.queue.watermark() + 1
	var notice := {"playerId": A, "kind": "travelerGift", "revealAfterEventId": first + 1,
		"lines": [{"text": "获得寒霜钉"}]}
	state.phase = {"kind": "mapEventNotice", "notice": notice}
	state.lastEvents = [
		{"id": first, "type": "scrollGranted", "playerId": A, "kind": "might", "instanceId": "old"},
		{"id": first + 1, "type": "narration", "text": "抵达"},
		{"id": first + 2, "type": "scrollGranted", "playerId": A, "kind": "frostNail", "instanceId": "new"},
		{"id": first + 3, "type": "narration", "text": "获得寒霜钉"}]
	var events: Array = state.lastEvents
	_broadcast()
	check.call(not event.is_visible_in_tree() and event.loot.get_child_count() == 0, "落地前不创建事件奖励卡")
	state.lastEvents = []
	_broadcast()
	_step_during_notice()
	_step_during_notice()
	check.call(event.is_visible_in_tree() and event.get_theme_stylebox("panel") is StyleBoxEmpty
		and event.kicker.text == "旅人馈赠" and event.loot.get_child_count() == 1, "新广播无事件时仍显示本次发放，排除边界之前的物品")
	var slot := event.loot.get_child(0)
	var face := slot.get_node("Stage/Art/Scroll") as ScrollCard
	check.call(face.card_name == "寒霜钉" and face.art.texture == EventOverlay.Sprites.scroll_art("frostNail", "attack")
		and slot.get_node("Note").text == Catalog.scroll_info("frostNail").description, "随机事件发放实体卡面和文字效果")
	_locked(event.options.buttons.ack)
	var arrival := event.loot._arrival
	arrival.custom_step(0.05)
	var alpha: float = slot.modulate.a
	main.playback_speed.button_pressed = true
	_broadcast()
	check.call(event.loot._arrival == arrival and slot.modulate.a == alpha and alpha > 0.0 and alpha < 1.0,
		"奖励进场途中换速和重复广播不重建动画")
	arrival.custom_step(0.05)
	check.call(is_equal_approx(arrival.get_total_elapsed_time(), 0.15) and slot.modulate.a > alpha
		and event.options.buttons.ack.disabled and actions.is_empty(), "后 50 毫秒按 2× 播放，领取仍需确认")
	main.playback_speed.button_pressed = false
	var escape := InputEventAction.new()
	escape.action = "ui_cancel"
	escape.pressed = true
	main._unhandled_key_input(escape)
	var ack := event.options.buttons.ack
	check.call(not main.playback.is_playing() and not ack.disabled and ack.text == "收下奖励"
		and slot.modulate.a == 1.0, "Esc 只结束演出，等待本席领取")
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	event.minimize.pressed.emit()
	check.call(not main.overlay_host.visible and main.router.restore.is_visible_in_tree(), "领奖可暂时收起")
	main.router.restore.pressed.emit()
	check.call(event.loot.get_child(0) == slot and event.options.buttons.ack == ack and not main.router.info.is_visible_in_tree(),
		"返回事件结果时完整保留同一奖励")
	_press(ack, {"type": "acknowledgeMapEvent"})
	state.lastEvents = events
	_broadcast(B)
	var shown := event.loot.get_child(0)
	var public_face := shown.get_node("Stage/Art/Scroll") as ScrollCard
	check.call(public_face.card_name == "寒霜钉" and public_face.art.texture == EventOverlay.Sprites.scroll_art("frostNail", "attack")
		and public_face.category_icon.texture != null and shown.accessibility_name.contains("寒霜钉")
		and shown.get_node("Note").text == Catalog.scroll_info("frostNail").description and event.options.buttons.is_empty(),
		"旅人馈赠向等待席展示实际卷轴及效果，只有获赠者可确认")

	notice.kind = "requisition"
	notice.lines = [{"text": "青岚从白石手中拿走了「护盾卷轴」。"}]
	notice.publicTransfers = [{"fromId":B, "kind":"guard"}]
	state.lastEvents = [{"id": first + 4, "type": "scrollTransferred", "fromId": B, "toId": A, "kind": "guard", "instanceId": "given"}]
	_broadcast()
	main._skip_playback()
	check.call(event.loot.get_child(0).get_node("Stage/Art/Scroll").card_name == "护盾卷轴"
		and event.loot.get_child(0).get_node("Source").text.contains("来自白石"), "接收方看到来自其他旅者的卷轴")
	_broadcast(B)
	var taken := event.loot.get_child(0)
	check.call(taken.get_node("Stage/Art/Scroll").art.texture != null and taken.get_node("Source").text.contains("来自你")
		and taken.accessibility_name.contains("护盾卷轴") and event.title.text.contains("拿走了你的「护盾卷轴」")
		and event.options.buttons.is_empty(), "拿来主义向交牌席展示自己的牌名、卡面与来源")

	notice.erase("publicTransfers")
	notice.kind = "coinRain"
	notice.lines = [{"text": "天降金钱雨，青岚掷出 2 点，捡到 100 金币。"}]
	state.lastEvents = [
		{"id": first + 5, "type": "goldChanged", "playerId": A, "reason": "event", "from": 55, "to": 50},
		{"id": first + 6, "type": "goldChanged", "playerId": A, "reason": "salvage", "from": 50, "to": 70},
		{"id": first + 7, "type": "goldChanged", "playerId": A, "reason": "event", "from": 70, "to": 170}]
	_broadcast()
	main._skip_playback()
	check.call(event.loot.get_child_count() == 1 and event.title.text.contains("掷出 2 点")
		and event.loot.get_child(0).get_node("Stage/Art/CardName").text == "+100 金币"
		and event.loot.get_child(0).get_node("Note").text == "70 → 170", "金币只取本次事件奖励，不叠加扣费和折算金额")

	notice.kind = "weaponInStone"
	notice.lines = [{"text": "青岚拔出了铁剑。"}]
	state.lastEvents = []
	notice.resume = {"kind": "equipmentChoice", "choice": {"playerId": A, "offered": {"kind": "sword", "instanceId": "offered"}}}
	_broadcast()
	check.call(event.loot.get_child(0).get_node("Source").text.contains("待选择") and event.options.buttons.ack.text == "处理装备",
		"尚须替换的装备不标记为已领取")
	check.call(event.loot.get_child(0).get_node("Stage/Art/Icon").texture == OutcomeOverlay.ShopArt.icon("sword"),
		"事件满槽时使用待选装备的独立图标")
	_press(event.options.buttons.ack, {"type": "acknowledgeMapEvent"})
	state.phase = _notice()
	_broadcast()
	check.call(event.get_theme_stylebox("panel") is StyleBoxTexture and not event.loot.visible
		and event.loot.get_child_count() == 0 and event.details.is_visible_in_tree() and event.options.buttons.ack.text == "继续前行",
		"无物品的普通事件恢复原始交互和叙述")


func _step_during_notice() -> void:
	main._process(main.playback.queue.remaining_ms() / 1000.0)


func _test_pickups() -> void:
	var first: int = main.playback.queue.watermark() + 1
	var receipt: OutcomeOverlay = main.outcome_overlay
	state.phase = {"kind": "shop", "shop": {"playerId": A, "tileIndex": 3, "offers": []}}
	state.lastEvents = [{"id": first, "type": "scrollGranted", "playerId": A, "kind": "guard", "instanceId": "buy"},
		{"id": first + 1, "type": "narration", "text": "青岚在商栈购买了护盾卷轴。"}]
	_broadcast()
	var slot := receipt.loot.get_child(0)
	check.call(receipt.is_visible_in_tree() and main.playback.is_playing() and not receipt.header.visible and not receipt.options.visible and not receipt.minimize.visible
		and slot.get_node("Stage/Art/Scroll").card_name == "护盾卷轴", "商栈发牌演出展示卡面，无需新操作")
	_step_during_notice()
	check.call(receipt.loot.get_child(0) == slot and receipt.title.text.contains("商栈"), "后续旁白不重播同一物品")
	_step_during_notice()
	check.call(not receipt.visible and main.shop_casino_overlay.is_visible_in_tree() and not receipt.loot.visible, "购买演出结束自动回到商栈")
	_broadcast()
	check.call(not receipt.visible, "商栈重复广播不再显示购买结果")
	state.phase = {"kind": "turnComplete"}
	state.lastEvents = [{"id": first + 2, "type": "scrollGranted", "playerId": A, "kind": "guard", "instanceId": "copy"}]
	_broadcast()
	check.call(receipt.is_visible_in_tree() and receipt.loot.get_child_count() == 1, "事件复制卷轴时展示获得的副本")
	main._skip_playback()
	check.call(not main.overlay_host.visible and main.router.end_turn.is_visible_in_tree(), "跳过副本展示后可直接结束回合")
	state.lastEvents = [{"id": first + 3, "type": "scrollTransferred", "fromId": A, "toId": B,
		"kind": "plunder", "instanceId": "to-other"}]
	_broadcast()
	check.call(not receipt.visible and receipt.loot.get_child_count() == 0, "转交给其他席位的卷轴不弹出本席领奖")
	main._skip_playback()
	state.lastEvents = [{"id": first + 4, "type": "equipmentTransferred", "fromId": B, "toId": A,
		"kind": "dawnHalberd", "instanceId": "to-me"}]
	_broadcast()
	check.call(receipt.is_visible_in_tree() and receipt.loot.get_child(0).get_node("Stage/Art/Icon").texture == OutcomeOverlay.ShopArt.icon("dawnHalberd"),
		"收到转交装备时使用对应的独立图标")
	main._skip_playback()
	state.lastEvents = []
