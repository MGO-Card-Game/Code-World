extends RefCounted

const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const MapUse = preload("res://scripts/client/ui/board/map_scroll_use.gd")
const EventOverlay = preload("res://scripts/client/ui/map_event/map_event_overlay.gd")
const Inspect = preload("res://scripts/client/ui/inspect/inspect_overlay.gd")
const Pointer = preload("res://tests/test_battle_pve.gd")
const A := "player1"
const B := "player2"
const EVENT_CHOICES := {
	"mapEventScrollChoice": {"eventKind": "twinSlayer", "candidateIds": ["s-2"]},
	"mapEventEquipmentChoice": {"eventKind": "weaponCollector", "candidateIds": ["armor"]},
	"mapEventTravelChoice": {"eventKind": "commerceOutpost", "targetTileIndex": 3, "price": 30},
	"mapEventHarmonyChoice": {"eventKind": "harmony", "amount": 1},
}

var check: Callable
var main: Node
var state: Dictionary
var hero: Dictionary
var event: EventOverlay
var inspect_ui: Inspect
var actions: Array[Dictionary] = []
var code := "MTHRC"


func _init(check_fn: Callable, scene: Node, fixture: Dictionary) -> void:
	check = check_fn
	main = scene
	state = fixture
	event = main.map_event_overlay
	inspect_ui = main.inspect_overlay
	hero = state.players[A]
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


func run() -> void:
	var capture := func(action: Dictionary) -> void: actions.append(action)
	main.router.dispatch_callable = capture
	main.roster.dispatch_callable = capture
	_test_events()
	await _test_event_items()
	_test_pickups()
	await _test_resources()
	await _test_combatant_profiles()
	await _test_enemy_readouts()
	_test_phases()
	await _test_tile_restore()
	await _test_restore_input()
	main.get_node("/root/GameClient").room_closed.emit("已关闭")


func _broadcast(viewer := A) -> void:
	var view := state.duplicate(true)
	for id: String in view.turnOrder:
		if id != viewer:
			view.players[id].scrolls = view.players[id].scrolls.map(func(card: Dictionary) -> Dictionary:
				return {"instanceId": card.instanceId, "hidden": true})
	if viewer != view.activePlayerId or view.phase.kind not in ["awaitingRoll", "turnComplete"]:
		view.erase("viewerPlayableScrollIds")
	match view.phase.kind:
		"bossGateChoice": view.bossGateKeyPrice = 100
		"casino": view.casinoSpinPrice = 100
		"pvpPenalty": view.pvpPenaltyAmounts = {"hp": 2, "gold": 14}
	if view.phase.kind == "battle":
		view.viewerPlayableScrollIds = {"beforeAttackRoll": [], "beforeDefenseRoll": []}
	if view.phase.kind == "mapEventNotice" and viewer != view.phase.notice.playerId:
		for line: Dictionary in view.phase.notice.lines:
			if line.has("secret"):
				line.text = line.secret.publicText
				line.erase("secret")
	main.get_node("/root/GameClient").room_changed.emit(JSON.parse_string(JSON.stringify({
		"code": code, "status": "playing", "seat": viewer, "hostSeat": A, "capacity": 2, "state": view,
		"members": [{"seat": A, "name": hero.name, "connected": true}, {"seat": B, "name": state.players[B].name, "connected": true}],
	})))


func _press(button: Button, expected: Dictionary) -> void:
	check.call(button.is_visible_in_tree() and not button.disabled, "enabled: " + button.text)
	actions.clear()
	button.pressed.emit()
	check.call(actions == [expected], "single exact action %s, got %s" % [expected, actions])


func _locked(button: Button) -> void:
	actions.clear()
	check.call(button.is_visible_in_tree() and button.disabled, "disabled: " + button.text)
	button.pressed.emit()
	check.call(actions.is_empty(), "disabled action ignored")


func _event_choice(kind: String) -> Dictionary:
	return {"kind": kind, "choice": EVENT_CHOICES[kind].merged({"playerId": A, "effectIndex": 0})}


func _notice() -> Dictionary:
	return {"kind": "mapEventNotice", "notice": {"playerId": A, "kind": "hotSpring",
		"lines": [{"text": "第一条"}, {"text": "秘密牌名", "secret": {"owner": A, "publicText": "获得了卷轴"}}]}}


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
					and caption.cost.text == "-30 金币", "车费与目的地在按钮及读屏文本中都可见")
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
		"lines": [{"text": "获得寒霜钉", "secret": {"owner": A, "publicText": "获得一张卷轴"}}]}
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
	var hidden := event.loot.get_child(0)
	var back := hidden.get_node("Stage/Art/Scroll") as ScrollCard
	check.call(not slot.is_inside_tree() and back.card_name == "一张卷轴" and back.art.texture == null and back.category_icon.texture == null
		and not event.title.text.contains("寒霜钉") and not hidden.accessibility_name.contains("寒霜钉") and hidden.tooltip_text.is_empty()
		and hidden.accessibility_description.is_empty() and event.options.buttons.is_empty(), "等待席不保留物品 ID 对应的私密内容")

	notice.kind = "requisition"
	notice.lines = [{"text": "白石向青岚交出一张卷轴。"}]
	state.lastEvents = [{"id": first + 4, "type": "scrollTransferred", "fromId": B, "toId": A, "kind": "guard", "instanceId": "given"}]
	_broadcast()
	main._skip_playback()
	check.call(event.loot.get_child(0).get_node("Stage/Art/Scroll").card_name == "护盾卷轴"
		and event.loot.get_child(0).get_node("Source").text.contains("来自白石"), "接收方看到来自其他旅者的卷轴")
	_broadcast(B)
	check.call(event.loot.get_child(0).get_node("Stage/Art/Scroll").art.texture == null, "非领奖席看到通用牌背")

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


func _open_hand(id: String) -> void:
	actions.clear()
	var button: Button = main.roster._buttons[id]
	check.call(button.is_visible_in_tree() and not button.disabled, "hand entry available: " + id)
	button.pressed.emit()
	check.call(inspect_ui.is_visible_in_tree() and actions.is_empty(), "inspect without dispatch: " + id)


func _test_movement_cards() -> void:
	var board = main.board
	var picker = board.movement_picker
	var hand = main.roster._buttons
	for kind: String in ["somersault", "leapForward", "townPortal", "retrace", "withinReach"]:
		var use := MapUse.new("fixed", Catalog.scroll_info(kind))
		var expected := {"type":"useMapScroll", "instanceId":"fixed"}
		if kind == "withinReach":
			expected.distance = 1
		check.call(use.mode == MapUse.Mode.DIRECT and use.action == expected, "固定落点直接使用 " + kind)
	for kind: String in ["remoteDice", "shortRangeTeleportCharm", "anywhereDoor"]:
		check.call(MapUse.new("pick", Catalog.scroll_info(kind)).mode == MapUse.Mode.PICK_TILE, "可选落点走棋盘 " + kind)
	var short_id := "shortRangeTeleportCharm"
	actions.clear()
	board.cycle_region(1)
	board.camera.zoom_at(2, Vector2(200, 160))
	await _click(hand[short_id])
	check.call(picker.visible and not main.overlay_host.visible and actions.is_empty()
		and not main.router.movement_die.visible and not board.is_preview() and board.camera.zoom == 1,
		"从预览或放大视图点传送牌，回到自己所在的环路选点")
	check.call(picker.targets.keys() == [63, 32, 33] and board._tile_buttons[2].disabled and not board._tile_buttons[0].disabled,
		"短程传送仅高亮前方三格，越过本层末端后从本层起点继续")
	await _click(board._tile_buttons[2])
	_broadcast()
	check.call(actions.is_empty() and picker.visible and hand[short_id]._selection_outline.visible, "点不可达格不出牌，重复快照保留选择")
	await _click(board._tile_buttons[0])
	check.call(actions == [{"type":"useMapScroll", "instanceId":short_id, "distance":2}] and not picker.visible
		and not inspect_ui.visible and main.router.movement_die.visible, "门格作为落点只派发一次相对距离，不打开首领情报")
	actions.clear()
	await _click(hand.anywhereDoor)
	check.call(picker.targets.size() == 32 and picker.targets.has(62) and not picker.targets.has(64), "任意门限本层，允许原地落点")
	await _click(board._tile_buttons[13])
	check.call(actions == [{"type":"useMapScroll", "instanceId":"anywhereDoor", "targetPosition":45}],
		"从手牌直接点路点提交绝对格号")
	actions.clear()
	main.overlay_host.open_resources(A, "anywhereDoor")
	await _click(inspect_ui.use_card)
	check.call(not inspect_ui.visible and picker.visible and actions.is_empty(), "档案内点地图选点直接回到棋盘")
	await _click(picker.cancel)
	check.call(not picker.visible and actions.is_empty() and not main.board_controls.region_title.disabled, "取消选点不出牌并恢复地图工具")
	for key_cancel in [true, false]:
		await _click(hand[short_id])
		var cancel: InputEvent
		if key_cancel:
			var esc := InputEventKey.new()
			esc.keycode = KEY_ESCAPE
			esc.pressed = true
			cancel = esc
		else:
			var right := InputEventMouseButton.new()
			right.button_index = MOUSE_BUTTON_RIGHT
			right.pressed = true
			cancel = right
		main.get_viewport().push_input(cancel, true)
		cancel.pressed = false
		main.get_viewport().push_input(cancel, true)
		check.call(not picker.visible and actions.is_empty() and not hand[short_id]._selection_outline.visible,
			"Esc 和右键均可取消选点并清除金框")
	await _click(hand.anywhereDoor)
	state.activePlayerId = B
	_broadcast()
	check.call(not picker.visible and actions.is_empty(), "回合变更自动取消旧选择")
	state.activePlayerId = A
	hero.scrolls.append({"instanceId":"reach", "kind":"withinReach"})
	state.viewerPlayableScrollIds.map.append("reach")
	_broadcast()
	await _click(hand.reach)
	var one_step := {"type":"useMapScroll", "instanceId":"reach", "distance":1}
	check.call(actions == [one_step] and not picker.visible and not inspect_ui.visible and hand.reach.tooltip_text == "立即使用",
		"触手可得点牌直接前进一格")
	main.overlay_host.open_resources(A, "reach")
	check.call(inspect_ui.use_card.text == "立即使用", "档案内触手可得使用同一操作分类")
	_press(inspect_ui.use_card, one_step)
	check.call(not picker.visible and not inspect_ui.visible, "档案中使用固定移动牌后直接回到棋盘")
	hero.scrolls.pop_back()
	state.viewerPlayableScrollIds.map.erase("reach")
	_broadcast()
	actions.clear()
	await _click(hand[short_id])
	var next: Button = board._tile_buttons[31]
	next.grab_focus()
	_broadcast()
	check.call(next.has_focus(), "重复房间快照保留键盘选点焦点")
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	main.get_viewport().push_input(enter, true)
	enter.pressed = false
	main.get_viewport().push_input(enter, true)
	check.call(actions == [{"type":"useMapScroll", "instanceId":short_id, "distance":1}] and not picker.visible,
		"键盘确认短程传送一格")


func _test_chosen_movement() -> void:
	var board = main.board
	var picker = board.movement_picker
	var hand = main.roster._buttons
	var region: Dictionary = state.map.regions[1]
	var requirements: Array = region.requirements
	actions.clear()
	await _click(hand["s-2"])
	check.call(picker.visible and not inspect_ui.visible and actions.is_empty()
		and picker.targets.keys() == [63, 32] and board._tile_buttons[1].disabled, "已达标时灵活行动只亮到守关门，同一格保留最小点数")
	await _click(board._tile_buttons[0])
	check.call(actions == [{"type":"useMapScroll", "instanceId":"s-2", "distance":2}], "点守关门发送原始骰点")
	region.requirements = [{"type":"laps","target":2,"label":"山腰环数"}]
	_broadcast()
	var before: Dictionary = main._current_room.state.players[A].stageProgress.duplicate(true)
	actions.clear()
	main.overlay_host.open_resources(A, "s-2")
	await _click(inspect_ui.use_card)
	check.call(picker.targets.keys() == [63,32,33,34,35,36,37,38,39] and not main.overlay_host.visible,
		"未达标可继续前进，双骰仍按单颗 D9 的范围选点")
	_broadcast()
	await _click(board._tile_buttons[3])
	check.call(actions == [{"type":"useMapScroll", "instanceId":"s-2", "distance":5}], "跨环落点反推五点")
	check.call(main._current_room.state.players[A].stageProgress == before, "预览不会累加圈数")
	hero.blessings.append({"instanceId":"wind", "kind":"windrunner"})
	_broadcast()
	actions.clear()
	await _click(hand["s-2"])
	check.call(not picker.targets.has(63) and picker.targets.has(40), "逐风者使实际可达位置前移一格")
	await _click(board._tile_buttons[3])
	check.call(actions == [{"type":"useMapScroll", "instanceId":"s-2", "distance":4}], "逐风者前进五格只提交四点")
	hero.stageProgress.mountainside.laps = 1
	_broadcast()
	actions.clear()
	await _click(hand["s-2"])
	check.call(picker.targets.keys() == [32] and picker.targets[32].args.distance == 1, "过门时刚好达标也会被截停")
	await _click(picker.cancel)
	hero.stageProgress.mountainside.laps = 0
	hero.blessings.pop_back()
	region.requirements = requirements
	_broadcast()


func _test_resources() -> void:
	state.phase = {"kind": "awaitingRoll"}
	hero.position = 62
	hero.color = "#55bde8"
	state.playerDerived[A].attack = 13
	state.playerDerived[A].defense = 7
	state.playerDerived[A].movementDiceCount = 2
	state.playerDerived[A].movementSides = 9
	_broadcast()
	await _test_chosen_movement()
	await _test_movement_cards()
	_press(main.roster._buttons.gameMeat, {"type": "useMapScroll", "instanceId": "gameMeat"})
	main.roster._cards[A].pressed.emit()
	main.roster.info_card.pressed.emit()
	var bag := inspect_ui.inventory
	check.call(inspect_ui.get_node("%BlessingHeading").text.contains("1/2")
		and _labels(inspect_ui.get_node("%Blessings")).contains(Catalog.blessing_info("giantStrength").description)
		and inspect_ui.get_node("%Blessings").find_children("*", "TextureRect", true, false)[0].texture == Inspect.Sprites.reward_icon("giantStrength"),
		"blessing slots, unique icon and description")
	check.call(inspect_ui.get_node("%Blessings").get_child(0) is PanelContainer and _labels(inspect_ui.get_node("%Blessings")).contains("空赐福槽 · 1"), "blessing card and empty slot")
	check.call(inspect_ui._attack.text == "攻击 13" and inspect_ui._defense.text == "防御 7"
		and inspect_ui._attack.tooltip_text.contains("基础攻击 4") and inspect_ui._defense.tooltip_text.contains("基础防御 2")
		and inspect_ui._defense_die.text == "D7" and inspect_ui._defense_die.tooltip_text.contains("嗜血战甲")
		and inspect_ui._movement.text == "移动 2D9", "profile uses effective stats and movement dice from the inspected seat")
	check.call(inspect_ui.get_node("%Location").text == "62  山道62" and inspect_ui._gold.text == "金币 %d" % hero.gold
		and inspect_ui.get_node("%HP").text == "%d/%d" % [hero.hp, hero.maxHp], "profile location, HP and gold")
	check.call(inspect_ui.portrait.texture.get_image().get_data() == load("res://assets/battle/travelers/seat_1.png").get_image().get_data(), "inspected seat uses its original portrait texture")
	bag.scroll_buttons.gameMeat.pressed.emit()
	_press(inspect_ui.use_card, {"type": "useMapScroll", "instanceId": "gameMeat"})
	bag.gear_buttons.armor.pressed.emit()
	var rule: String = Catalog.keyword_info("ignoreDefense").rule
	check.call(inspect_ui.get_node("%DetailType").text == "防具 · SR" and inspect_ui.details.text.contains(rule)
		and inspect_ui.details.text.contains(Catalog.equipment_info("bloodthirstyBattleplate").description), "equipment rarity, category, effect and full keyword rule")
	check.call(inspect_ui.title.text == hero.name and bag.scroll_buttons.gameMeat.is_visible_in_tree()
		and bag.gear_buttons.armor.button_pressed and not inspect_ui.use_card.visible, "equipment inspection preserves the player's resources and highlights the equipped item")
	await _test_inventory_sizes()
	bag.scroll_buttons.anywhereDoor.pressed.emit()
	inspect_ui.sync(state, B, main.playback, false)
	check.call(bag.scroll_buttons.is_empty() and bag.back_face.visible and not inspect_ui.has_scroll_selection()
		and not inspect_ui.use_card.visible and not _labels(inspect_ui).contains(Catalog.scroll_name("anywhereDoor")), "changing viewer removes previous faces, parameter, preview and rules immediately")
	inspect_ui.close_button.pressed.emit()
	main.roster._cards[B].pressed.emit()
	main.roster.info_card.pressed.emit()
	check.call(inspect_ui.get_node("%ScrollHeading").text.contains("1 张暗牌") and bag.scroll_buttons.is_empty()
		and not inspect_ui.use_card.visible, "opponent hand is count-only")
	check.call(bag.back_face.is_visible_in_tree() and bag.back_face.disabled and bag.back_face.back_mark.visible
		and bag.back_face.category_icon.texture == null and bag.back_face.art.texture == null
		and bag.back_face.tooltip_text.is_empty() and bag.hand_hint.is_visible_in_tree(), "anonymous card back has no identifying tooltip or input")
	# Even an unredacted input and an explicitly requested opponent instance cannot identify it.
	inspect_ui.sync(state, A, main.playback, false)
	inspect_ui.open_resources(B, "theirs")
	check.call(bag.scroll_buttons.is_empty() and bag.back_face.card_name == "未知卷轴" and not inspect_ui.has_scroll_selection()
		and inspect_ui.get_node("%DetailType").text.is_empty() and not _labels(inspect_ui).contains(Catalog.scroll_name("guard")), "opponent identity is never bound to the hand or detail")
	check.call(inspect_ui._movement.text == "移动 1D6" and inspect_ui._attack.text == "攻击 4"
		and inspect_ui._gold.text == "金币 %d" % state.players[B].gold, "opponent profile uses opponent derived values")
	inspect_ui.close_button.pressed.emit()

	hero.hp = hero.maxHp
	_broadcast()
	_check_reason("gameMeat", "生命已满")
	_check_reason("might", "只能在战斗中使用")
	_check_reason("retrace", "还没有可折返的上一次停留位置")
	hero.previousStopPosition = hero.position
	_broadcast()
	_check_reason("retrace", "还没有可折返的上一次停留位置")
	hero.previousStopPosition = 50
	_broadcast()
	_press(main.roster._buttons.retrace, {"type": "useMapScroll", "instanceId": "retrace"})
	hero.hp -= 1
	state.phase = {"kind": "turnComplete"}
	_broadcast()
	_check_reason("s-2", "本回合已经移动")
	_check_reason("shortRangeTeleportCharm", "本回合已经移动")
	_check_reason("battlefieldMedicine", "不能再放弃移动")
	state.viewerPlayableScrollIds.map.erase("s-1")
	_broadcast()
	_check_reason("s-1", "当前无法使用")
	state.viewerPlayableScrollIds.map.append("s-1")
	state.activePlayerId = B
	_broadcast()
	_check_reason("s-1", "现在不是你的地图阶段")
	state.activePlayerId = A

	var id: int = main.playback.queue.watermark() + 1
	state.lastEvents = [{"id": id, "type": "narration", "text": "途中"},
		{"id": id + 1, "type": "scrollGranted", "instanceId": "s-1", "kind": "plunder", "playerId": A},
		{"id": id + 2, "type": "playerHpChanged", "playerId": A, "from": 11, "to": hero.hp},
		{"id": id + 3, "type": "maxHpChanged", "playerId": A, "from": 16, "to": hero.maxHp},
		{"id": id + 4, "type": "goldChanged", "playerId": A, "from": 40, "to": hero.gold}]
	_broadcast()
	main.roster._cards[A].pressed.emit()
	main.roster.info_card.pressed.emit()
	check.call(not bag.scroll_buttons.has("s-1"), "resource hand waits for reveal")
	check.call(inspect_ui.get_node("%HP").text == "11/16" and inspect_ui.get_node("%HPBar").value == 11
		and inspect_ui._gold.text == "金币 40", "profile holds health and gold until their presentation events")
	bag.scroll_buttons.gameMeat.pressed.emit()
	_locked(inspect_ui.use_card)
	main._skip_playback()
	check.call(bag.scroll_buttons.has("s-1") and not inspect_ui.use_card.disabled, "open resource hand updates after playback")
	check.call(inspect_ui.get_node("%HP").text == "%d/%d" % [hero.hp, hero.maxHp] and inspect_ui._gold.text == "金币 %d" % hero.gold, "open profile settles HP, maximum HP and gold on skip")
	state.lastEvents = []
	state.phase = _phase_fixtures().scrollTargetChoice
	_broadcast()
	check.call(not inspect_ui.visible and main.router.choices.is_visible_in_tree(), "scroll target closes inspect and releases dock")
	main.roster._cards[A].pressed.emit()
	main.board._tile_buttons[0].pressed.emit()
	check.call(not inspect_ui.visible and main.roster._cards[A].disabled and main.roster._buttons["s-1"].disabled
		and not main.roster.info_card.visible and main.board._tile_buttons[0].disabled, "target choice keeps picker accessible")


func _check_reason(id: String, reason: String) -> void:
	_open_hand(id)
	check.call(inspect_ui.get_node("%Reason").is_visible_in_tree() and inspect_ui.get_node("%Reason").text.contains(reason) and not main.board.movement_picker.visible, "readable reason: " + reason)
	_locked(inspect_ui.use_card)
	inspect_ui.close_button.pressed.emit()


static func _labels(parent: Control) -> String:
	var lines := PackedStringArray()
	for label: Label in parent.find_children("*", "Label", true, false):
		if label.is_visible_in_tree():
			lines.append(label.text)
	return "\n".join(lines)


func _settle_layout() -> void:
	await main.get_tree().process_frame
	await main.get_tree().process_frame


func _test_inventory_sizes() -> void:
	var original_gear: Array = hero.equipment.duplicate()
	for kind: String in ["oldKnightSword", "oldLeatherBoots", "fateCrown", "huntersPointer"]:
		hero.equipment.append({"instanceId": kind, "kind": kind})
	hero.scrolls.append({"instanceId": "hunt", "kind": "headhuntOrder"})
	_broadcast()
	var window := inspect_ui.get_window()
	var original_size := window.size
	var original_mode := window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var bag := inspect_ui.inventory
	var hand: ScrollContainer = inspect_ui.get_node("%HandScroll")
	var frame: PanelContainer = inspect_ui.get_node("%DetailFrame")
	var profile: VBoxContainer = inspect_ui.get_node("%Profile")
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = canvas
		await _settle_layout()
		var upper := hand.get_global_rect()
		var lower := frame.get_global_rect()
		var face := bag.scroll_buttons.anywhereDoor.face.get_global_rect()
		check.call(Rect2(Vector2.ZERO, canvas).encloses(inspect_ui.get_global_rect())
			and inspect_ui.get_global_rect().encloses(bag.get_global_rect()) and not profile.get_global_rect().intersects(bag.get_global_rect())
			and profile.size.x / (bag.size.x + profile.size.x) > 0.33 and profile.size.x / (bag.size.x + profile.size.x) < 0.39,
			"viewport and two-column proportions at %s" % canvas)
		check.call(inspect_ui.get_node("%PortraitFrame").get_global_rect().encloses(inspect_ui.portrait.get_global_rect())
			and inspect_ui.portrait.size == Vector2(160, 160)
			and bag.scroll_buttons.anywhereDoor.art.texture == main.roster._buttons.anywhereDoor.art.texture
			and bag.scroll_buttons.anywhereDoor.category_icon.texture == bag.Sprites.scaled("scroll", 12), "2x traveler art and pixel card face at %s" % canvas)
		var gear_area: Rect2 = inspect_ui.get_node("%Equipment").get_global_rect()
		check.call(bag.gear_buttons.size() == 5 and bag.gear_buttons.values().all(func(item: Button) -> bool: return gear_area.encloses(item.get_global_rect()))
			and bag.gear_buttons.oldLeatherBoots.accessibility_name.contains("鞋履") and bag.gear_buttons.armor.get_index() == 1
			and bag.gear_buttons.armor.art == bag.ShopArt.icon("bloodthirstyBattleplate") and bag.gear_buttons.armor.info.rarity == "SR"
			and bag.gear_buttons.fateCrown.art != bag.gear_buttons.huntersPointer.art,
			"five complete equipment cells, category art and rarity edge at %s" % canvas)
		bag.scroll_buttons.anywhereDoor.pressed.emit()
		await _settle_layout()
		var info := Catalog.scroll_info("anywhereDoor")
		var full_effect := inspect_ui.details.text.contains(info.description)
		for keyword: String in info.keywords:
			full_effect = full_effect and inspect_ui.details.text.contains(Catalog.keyword_info(keyword).rule)
		check.call(full_effect and inspect_ui.get_node("%DetailType").text == "通用牌 · PR" and bag.scroll_buttons.anywhereDoor.button_pressed
			and not bag.gear_buttons.armor.button_pressed, "selected scroll shows every rule at %s" % canvas)
		check.call(hand.get_global_rect() == upper and frame.get_global_rect() == lower and not lower.intersects(upper)
			and bag.scroll_buttons.anywhereDoor.face.get_global_rect() == face and upper.encloses(face), "switching from gear to scroll keeps hand and detail in place at %s" % canvas)
		check.call(inspect_ui.use_card.is_visible_in_tree() and inspect_ui.use_card.text == "地图选点"
			and lower.encloses(inspect_ui.use_card.get_global_rect()), "任意门用地图选点替代格号输入且按钮完整显示 %s" % canvas)
		bag.scroll_buttons.anywhereDoor.pressed.emit()
		await _settle_layout()
		check.call(not inspect_ui.use_card.visible and inspect_ui.details.text.contains("选择装备或卷轴")
			and hand.get_global_rect() == upper and frame.get_global_rect() == lower, "deselect keeps fixed detail and hand geometry at %s" % canvas)
		var last := bag.scroll_buttons["hunt"]
		check.call(not last.visible and bag.get_node("%Pages").text == "1 / 2"
			and bag.scroll_buttons.values().filter(func(c): return c.visible).size() == 6, "每页只显示六张手牌")
		await _click(bag.get_node("%Next"))
		check.call(last.visible and bag.page == 1, "点击箭头查看下一页")
		last.grab_focus()
		await _settle_layout()
		check.call(hand.get_global_rect().encloses(last.face.get_global_rect())
			and inspect_ui.get_global_rect().encloses(inspect_ui.close_button.get_global_rect()), "keyboard can reveal the last card in full and close remains accessible at %s" % canvas)
		Pointer.click_button(last)
		await _settle_layout()
		check.call(inspect_ui.use_card.disabled and inspect_ui.get_node("%DetailScroll").size.y >= inspect_ui.details.size.y
			and inspect_ui.details.text.contains(Catalog.keyword_info("eliteOnly").rule) and frame.get_global_rect() == lower,
			"restricted scroll fits both full keyword rules above its disabled action at %s" % canvas)
		await _click(bag.get_node("%Prev"))
		check.call(bag.page == 0 and not inspect_ui.has_scroll_selection() and not inspect_ui.use_card.visible, "翻页清理已隐藏的选牌和参数")
		bag.scroll_buttons["s-1"].grab_focus()
		bag.gear_buttons.armor.pressed.emit()
	window.size = original_size
	window.content_scale_mode = original_mode
	inspect_ui.open_resources(A, "hunt")
	check.call(bag.page == 1 and bag.scroll_buttons.hunt.visible and bag.scroll_buttons.hunt.button_pressed, "直接打开末页卷轴会定位到选中页")
	var key := InputEventKey.new()
	key.keycode = KEY_PAGEUP
	key.pressed = true
	window.push_input(key, true)
	key.pressed = false
	window.push_input(key, true)
	check.call(bag.page == 0 and bag.scroll_buttons.anywhereDoor.visible and not inspect_ui.use_card.visible,
		"键盘翻页后不保留上一页的用牌入口")
	hero.equipment = original_gear
	hero.scrolls.pop_back()
	_broadcast()
	await _settle_layout()


func _test_enemy_sizes(id: String) -> void:
	var window := inspect_ui.get_window()
	var original_size := window.size
	var original_mode := window.content_scale_mode
	window.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	var texture := load("res://assets/battle/enemies/%s.png" % id) as Texture2D
	for canvas: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1920, 1080)]:
		window.size = canvas
		await _settle_layout()
		var image := inspect_ui.portrait.get_global_rect()
		var mat: Rect2 = inspect_ui.get_node("%Landscape").get_global_rect()
		var intel: Rect2 = inspect_ui.get_node("%IntelFrame").get_global_rect()
		check.call(Rect2(Vector2.ZERO, canvas).encloses(inspect_ui.get_global_rect()) and inspect_ui.get_global_rect().encloses(intel)
			and not mat.intersects(intel) and mat.encloses(image) and mat.get_center().distance_to(image.get_center()) < 1.0
			and image.size == texture.get_size() * 2 and inspect_ui.portrait.texture.get_image().get_data() == texture.get_image().get_data(),
			"doubled %s portrait is centered beside the intel at %s" % [id, canvas])
	window.size = original_size
	window.content_scale_mode = original_mode
	await _settle_layout()


func _test_combatant_profiles() -> void:
	var battle: Dictionary = _phase_fixtures().battle.battle
	battle.erase("bPlayerId")
	battle.merge({"kind": "pve", "enemyId": "watcherWyvern", "stageId": "summit", "tileIndex": 80, "hpB": 20}, true)
	state.phase = {"kind": "battle", "battle": battle}
	state.battleEnemy = {"name": "看守者飞龙", "maxHp": 30, "attack": 5, "defense": 4}
	_broadcast()
	var before: Dictionary = main._current_room.state.phase.duplicate(true)
	await _click(main.battle_panel.side_a.inspect_button)
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.title.text == hero.name and inspect_ui.inventory.visible
		and inspect_ui.portrait.texture.get_size() == Vector2(80, 80), "left combatant opens the traveler profile")
	await _click(inspect_ui.close_button)
	await _click(main.battle_panel.side_b.inspect_button)
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.title.text == "看守者飞龙" and inspect_ui.kicker.text == "精英敌人"
		and inspect_ui.get_node("%Location").text == "山巅" and inspect_ui.get_node("%EnemyStats").accessibility_name.contains("20/30")
		and _labels(inspect_ui.get_node("%EnemyEntries")).contains("负伤狂怒"), "right combatant opens this elite's terrain, live HP, and ability")
	await _test_enemy_sizes("watcherWyvern")
	await _click(inspect_ui.close_button)
	check.call(not inspect_ui.visible and main.battle_panel.is_visible_in_tree() and main._current_room.state.phase == before, "both portrait inspections preserve the battle decision")
	state.erase("battleEnemy")


func _test_enemy_readouts() -> void:
	var battle: Dictionary = _phase_fixtures().battle.battle
	battle.erase("bPlayerId")
	battle.merge({"kind":"pve", "enemyId":"slime", "stageId":"foothill", "tileIndex":1, "hpB":8}, true)
	state.phase = {"kind":"battle", "battle":battle}
	state.battleEnemy = Catalog.enemy_info("slime")
	_broadcast()
	await _click(main.battle_panel.side_b.inspect_button)
	await _settle_layout()
	check.call(inspect_ui.size == Vector2(580, 256) and inspect_ui.portrait.size == Vector2(128, 112)
		and _labels(inspect_ui.get_node("%EnemyEntries")).contains("无特殊能力"), "史莱姆显示紧凑档案和双倍立绘")
	await _click(inspect_ui.close_button)

	var player := hero.duplicate(true)
	player.baseDefense = 2
	player.equipment = [{"kind":"ashenIronCuirass", "instanceId":"test-armor"}]
	player.blessings = []
	player.timedStatPenalties = []
	var original := player.duplicate(true)
	var info := Catalog.enemy_info("dragon")
	battle.merge({"kind":"boss", "enemyId":"dragon", "stageId":"summit", "hpA":16}, true)
	for expected: Array in [[70, 8, 6, 6, 8], [69, 10, 4, 8, 6], [40, 10, 4, 8, 6], [39, 12, 4, 8, 6]]:
		battle.hpB = expected[0]
		var stats := Inspect.Combat.enemy(info, battle, player, [])
		check.call([stats.hp, stats.attack, stats.defense, stats.attackSides, stats.defenseSides] == expected
			and stats.has("strike") == (battle.hpB < 40), "巨龙按严格血量阈值显示攻防、骰面和预警 " + str(battle.hpB))
	var pending := [{"type":"battleDamage", "targetSide":"b", "hpBefore":42}]
	check.call(not Inspect.Combat.enemy(info, battle, player, pending).has("strike"), "伤害播到之前不提前切换巨龙阶段")
	var snapshot := battle.duplicate(true)
	var preview := Inspect.Combat.enemy(info, battle, player, [])
	check.call(preview.strike == 7 and preview.target_defense == 2 and player == original and battle == snapshot,
		"巨龙预估扣除当前防御与首击减伤，不消耗装备或修改战斗")
	state.battleEnemy = info
	_broadcast()
	await _click(main.battle_panel.side_b.inspect_button)
	await _settle_layout()
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.get_node("%Threat").visible
		and inspect_ui._stats.info.attack == 12 and inspect_ui._stats.thresholds == [40, 70]
		and inspect_ui.get_node("%Estimate").text.contains("预计") and not _labels(inspect_ui).contains("挑战条件")
		and inspect_ui.get_viewport_rect().encloses(inspect_ui.get_global_rect()),
		"交战时显示阶段、预计伤害和阈值，隐藏战前解锁说明")
	battle.hpB = 40
	_broadcast()
	check.call(inspect_ui._stats.info.attack == 10 and inspect_ui.get_node("%Warning").text.contains("再失去 1 点生命"),
		"已打开的档案随血量刷新预警")
	await _click(inspect_ui.close_button)
	state.erase("battleEnemy")


func _phase_fixtures() -> Dictionary:
	var offered := {"instanceId": "new-armor", "kind": "bloodthirstyBattleplate"}
	var blessing := {"instanceId": "new-blessing", "kind": "dragonScale"}
	var pair := {"tileIndex": 1, "aPlayerId": A, "bPlayerId": B}
	var pending := {"status": "pending"}
	var offer := {"gold": 2, "scrolls": [], "equipment": []}
	var phases := {
		"awaitingRoll": {}, "turnComplete": {},
		"encounterChoice": {"choice": {"challengerId": A, "opponentIds": [B], "tileIndex": 1}},
		"scrollTargetChoice": {"choice": {"playerId": A, "candidateIds": [B], "scrollKind": "plunder",
			"effectIndex": 0, "resume": "awaitingRoll"}},
		"scrollDiscardChoice": {"choice": {"sourcePlayerId": B, "targetPlayerId": A, "candidateIds": ["s-1"],
			"scrollName": "缴械", "resume": "awaitingRoll"}},
		"encounterDecision": {"encounter": pair.merged({"choiceA": pending, "choiceB": pending})},
		"tradeOffer": {"trade": pair.merged({"offerA": pending, "offerB": pending})},
		"tradeConfirmation": {"trade": pair.merged({"offerA": offer, "offerB": offer, "confirmationA": "pending", "confirmationB": "pending"})},
		"bossGateChoice": {"choice": {"playerId": A, "stageId": "foothill", "gateTileIndex": 0, "bossEnemyId": "banditChief", "source": "standing"}},
		"battle": {"battle": pair.merged({"kind": "pvp", "attacker": "a", "round": 1, "hpA": 16, "hpB": 15,
			"initiativeA": 6, "initiativeB": 3, "choiceA": pending, "choiceB": {"status": "submitted"},
			"scrollsUsedA": 0, "scrollsUsedB": 0, "log": []})},
		"blessingChoice": {"choice": {"source": "tile", "winnerId": A, "offered": blessing, "tileIndex": 1, "tileLabel": "祭坛"}},
		"pvpPenalty": {"penalty": {"winnerId": B, "loserId": A, "tileIndex": 1}},
		"equipmentChoice": {"choice": {"playerId": A, "offered": offered, "source": "reward", "resume": {"kind": "turnComplete"}}},
		"pveReward": {"notice": {"playerId": A, "enemyName": "山匪", "elite": false, "rewards": []}},
		"treasureReward": {"notice": {"playerId": A, "tileLabel": "宝箱", "empty": true, "rewards": []}},
		"blessingReward": {"notice": {"playerId": A, "tileLabel": "祭坛", "blessing": blessing}},
		"mapEventNotice": _notice(),
		"statGrowthChoice": {"choice": {"playerId": A, "stageId": "foothill"}},
		"shop": {"shop": {"playerId": A, "tileIndex": 3, "offers": []}},
		"casino": {"casino": {"playerId": A, "tileIndex": 4, "spins": 0}},
		"gameOver": {"winnerId": A},
	}
	for kind: String in EVENT_CHOICES:
		phases[kind] = _event_choice(kind)
	for kind: String in phases:
		phases[kind].kind = kind
	return phases


func _test_phases() -> void:
	var phases := _phase_fixtures()
	check.call(phases.size() == 25 and phases.size() == main.router.PHASE_GUIDANCE.size(), "all 25 distinct GamePhase fixtures")
	for kind: String in phases:
		state.phase = phases[kind]
		_broadcast()
		check.call(not main.router.guidance.text.contains("仅展示") and main.router.PHASE_GUIDANCE.has(kind), "explicit guidance: " + kind)
		if kind in ["awaitingRoll", "turnComplete", "encounterChoice", "encounterDecision", "scrollTargetChoice"]:
			var action_visible: bool = (main.router.movement_die.is_visible_in_tree() or main.router.end_turn.is_visible_in_tree()
				or main.router.choices.is_visible_in_tree())
			check.call(action_visible and not main.overlay_host.visible and not main.router.restore.visible, "dock owns actions: " + kind)
			continue
		var modals: Array = main.overlay_host.get_children().filter(func(node: Control) -> bool: return (node is PanelContainer or node == main.battle_panel) and node.is_visible_in_tree())
		if kind == "pveReward":
			check.call(main.board.is_visible_in_tree() and not main.battle_panel.visible and main.outcome_overlay.is_visible_in_tree(), "PvE rewards open above the board")
		check.call(modals.size() == 1, "one phase modal: " + kind)
		if modals.size() == 1:
			if kind == "battle":
				check.call(modals[0] == main.battle_panel and not main.router.restore.visible, "battle owns the full screen")
			else:
				check.call(modals[0].minimize.visible == (kind not in ["tradeOffer", "gameOver"]), "minimize policy: " + kind)
	state.phase = phases.battle
	_broadcast()
	state.lastEvents = [{"id": main.playback.queue.watermark() + 1, "type": "battleEnded", "battleKind": "pvp", "winnerSide": "a", "outcome": "pvpDecided"}]
	state.phase = phases.mapEventNotice
	_broadcast()
	check.call(main.battle_panel.visible and not event.visible, "lingering battle keeps event hidden")
	main._skip_playback()
	check.call(event.is_visible_in_tree(), "event revealed after battle")
	state.lastEvents = []


func _click(button: Button) -> void:
	await main.get_tree().process_frame
	await main.get_tree().process_frame
	Pointer.click_button(button)


func _test_tile_restore() -> void:
	var phases := _phase_fixtures()
	var panel: PanelContainer = main.shop_casino_overlay
	var restore: Button = main.router.restore
	for kind: String in ["shop", "casino"]:
		hero.position = phases[kind][kind].tileIndex
		state.phase = phases[kind]
		_broadcast()
		await _click(panel.minimize)
		main.board.region_tabs.get_child(0).pressed.emit()
		await main.get_tree().process_frame
		check.call(restore.is_visible_in_tree() and restore.get_global_rect().get_center().x == main.board.size.x * 0.5
			and restore.global_position.y > main.board.summary.get_global_rect().end.y,
			"收起后可从格名下方恢复 " + kind)
		await _click(main.board_controls.journal)
		await main.get_tree().process_frame
		restore.grab_focus()
		_broadcast()
		check.call(restore.has_focus() and main.roster.journal.visible and not restore.get_global_rect().intersects(
			main.roster.journal.get_global_rect()), "阅读手记时重复广播保留恢复按钮焦点 " + kind)
		await _click(main.board_controls.journal)
		await _click(restore)
		check.call(panel.is_visible_in_tree() and not restore.visible, "中央恢复按钮只返回当前功能格 " + kind)


func _test_restore_input() -> void:
	state.phase = _notice()
	_broadcast()
	await _click(event.minimize)
	check.call(not main.overlay_host.visible and main.router.restore.is_visible_in_tree()
		and main.router.restore.text == "查看事件结果", "minimize releases board and shows restore")
	_broadcast()
	check.call(not event.visible, "unchanged broadcast preserves minimized decision")
	await _click(main.router.restore)
	check.call(event.is_visible_in_tree() and not main.router.restore.visible, "dock pointer restores decision")
	await _click(event.minimize)
	await _click(main.roster._cards[A])
	await _click(main.roster.info_card)
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.restore.is_visible_in_tree() and inspect_ui.close_button.is_visible_in_tree()
		and inspect_ui.find_children("*", "Button", true, false).all(func(b: Button) -> bool: return b.text != "暂时隐藏"), "released player card opens inspect with restore and no second minimize")
	await _click(inspect_ui.restore)
	check.call(event.is_visible_in_tree() and not inspect_ui.visible and not main.router.restore.visible, "real click restores directly from detail")
	await _click(event.minimize)
	main.board.region_tabs.get_child(0).pressed.emit()
	await _click(main.board._tile_buttons[0])
	var rule: String = Catalog.keyword_info("ignoreDefense").rule
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.title.text == "山匪头目" and inspect_ui.get_node("%Context").text.contains("山脚"), "board boss opens displayed region")
	var intel := _labels(inspect_ui.get_node("%IntelFrame"))
	check.call(inspect_ui._stats.info.attackSides == 6 and inspect_ui._stats.info.defenseSides == 6 and inspect_ui._stats.info.maxHp == 28
		and intel.contains("重斧") and intel.contains(rule)
		and intel.find("挑战条件") < intel.find("特殊能力") and intel.contains("山脚环数") and intel.contains("半血") and intel.contains("钥匙"), "boss stats, ability rules, requirements and defeat rules")
	await _click(inspect_ui.close_button)
	main.board.region_tabs.get_child(1).pressed.emit()
	await _click(main.board._tile_buttons[0])
	check.call(inspect_ui.is_visible_in_tree() and inspect_ui.title.text == "霜牙巨兽" and inspect_ui.get_node("%Context").text.contains("山腰"),
		"clicking the gate in another region opens that region's boss intel")
	await _click(inspect_ui.close_button)
	main.board.region_tabs.get_child(2).pressed.emit()
	await _click(main.board._tile_buttons[0])
	check.call(inspect_ui.portrait.size == Vector2(240, 208), "summit gate opens the full dragon at 2x")
	intel = _labels(inspect_ui.get_node("%IntelFrame"))
	check.call(inspect_ui.title.text == "峰顶巨龙" and inspect_ui._stats.info.defenseSides == 8
		and intel.contains("胜利即赢得本局"), "selected summit tab uses its boss dice and victory condition")
	await _test_enemy_sizes("dragon")
	state.phase.notice.kind = "coinRain"
	_broadcast()
	check.call(event.is_visible_in_tree() and not inspect_ui.visible and not main.router.restore.visible, "new instance of same phase preempts inspection")
	event.minimize.pressed.emit()
	code = "MTHRD"
	_broadcast()
	check.call(event.visible and not main.router.restore.visible, "same decision in new room opens")
	event.minimize.pressed.emit()
	main._on_leave_room()
	_broadcast()
	check.call(event.visible and not main.router.restore.visible, "leave and rejoin clears minimized key")
	event.minimize.pressed.emit()
	main.get_node("/root/GameClient").room_closed.emit("已关闭")
	_broadcast()
	check.call(event.visible and not main.router.restore.visible, "closed room clears minimized key")
