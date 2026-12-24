extends "res://tests/support/action_case.gd"

const Pointer = preload("res://tests/support/pointer.gd")
const Trade = preload("res://scripts/client/ui/trade/trade_overlay.gd")
const Outcome = preload("res://scripts/client/ui/overlays/outcome_overlay.gd")
const Preview = preload("res://scripts/client/ui/overlays/equipment_preview.gd")
const Multi = preload("res://scripts/shared/rules/multiplayer.gd")
const A := "player1"
const B := "player2"
const C := "player3"
const OFFER_A := {"gold": 9, "scrolls": [{"instanceId": "s-1", "kind": "plunder"}],
	"equipment": [{"instanceId": "e-1", "kind": "sword"}]}
const OFFER_B := {"gold": 12, "scrolls": [{"instanceId": "s-3", "kind": "guard"}],
	"equipment": [{"instanceId": "e-3", "kind": "coldIronSpear"}]}

var trade: Trade
var outcome: Outcome
var room: Dictionary


func _init(check_fn: Callable, scene: Node, fixture: Dictionary) -> void:
	super(check_fn, scene, fixture)
	trade = main.overlay_host.trade_overlay
	outcome = main.outcome_overlay
	state.players[C] = state.players[B].merged({"id": C, "name": "白云"}, true)
	state.turnOrder.append(C)
	state.playerDerived[C] = state.playerDerived[B].duplicate()
	state.players[A].position = 1
	state.players[A].equipment = [OFFER_A.equipment[0], {"instanceId": "e-2", "kind": "shield"}]
	state.playerDerived[A].merge({"attack": 5, "defense": 3}, true)
	state.players[B].scrolls = OFFER_B.scrolls.duplicate(true)
	state.players[B].equipment = OFFER_B.equipment.duplicate(true)
	var members := []
	for id: String in state.turnOrder:
		members.append({"seat": id, "name": state.players[id].name, "connected": true})
	room = {"code": "MTHRA", "capacity": 3, "status": "playing", "members": members, "hostSeat": B}


func run() -> void:
	main.router.dispatch_callable = _capture
	_test_draft()
	_test_review()
	_test_gear_gift()
	_test_oni_preview()
	_test_discard()
	_test_growth()
	_test_game_over()


func _broadcast(viewer: String) -> void:
	var view := _seat_view(viewer)
	if viewer != state.activePlayerId or state.phase.kind not in ["awaitingRoll", "turnComplete"]:
		view.erase("viewerPlayableScrollIds")
	view.phase = Multi.redact_phase(state.phase, viewer)
	room.seat = viewer
	room.state = view
	_send_room(room)


func _narration() -> void:
	var id: int = state.nextEventId
	state.lastEvents = [{"id": id, "type": "narration", "text": "旅者行动中"}]
	state.nextEventId = id + 1


func _buttons(parent: Node) -> Array:
	return parent.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree())


func _visible_text(parent: Node) -> String:
	var lines := PackedStringArray()
	for control: Control in parent.find_children("*", "Control", true, false):
		if control.is_visible_in_tree():
			lines.append(control.tooltip_text)
			if control is Button or control is Label:
				lines.append(control.text)
	return "\n".join(lines)


func _test_draft() -> void:
	state.phase = {"kind":"awaitingRoll"}
	state.players[B].scrolls.append({"kind":"might", "instanceId":"temp", "temporary":true})
	_broadcast(A)
	main.overlay_host._open_trade(B)
	check.call(trade.is_visible_in_tree() and trade.phase_key[0] == "tradeDraft" and not trade.minimize.visible
		and trade.left.scrolls._buttons.size() == 2 and trade.right.scrolls._buttons.keys() == ["s-3"]
		and trade.left.status.text == "我愿意支付" and trade.right.status.text == "我希望获得", "本地编辑双方资源，排除临时卷轴")
	_locked(trade.primary)
	var sword := trade.left.equipment._buttons["e-1"]
	var guard := trade.right.scrolls._buttons["s-3"]
	guard.mouse_entered.emit()
	check.call(guard.icon != null and trade._description.text.contains("护盾卷轴") and trade._description.text.contains(guard.accessibility_description),
		"可预览对方卷轴图标和效果")
	guard.pressed.emit()
	check.call(not trade.primary.disabled and trade.primary.text == "请求赠送" and trade.notice.text.contains("需对方同意"), "可以请求对方赠送")
	guard.pressed.emit()
	sword.pressed.emit()
	check.call(trade.primary.disabled and trade.notice.text.contains("槽位不足"), "对方已有武器，不能单向送出另一件武器")
	trade.right.equipment._buttons["e-3"].pressed.emit()
	trade.left.gold.value = 9
	trade.right.gold.value = 12
	trade.left.scrolls._buttons["s-1"].pressed.emit()
	guard.pressed.emit()
	_broadcast(A)
	check.call(trade.left.equipment._buttons["e-1"] == sword and sword.button_pressed and guard.button_pressed
		and trade.left.gold.value == 9 and trade.right.gold.value == 12 and trade.left.balance.text == "70 → 73"
		and trade.right.balance.text == "50 → 47" and trade.left.quantities.text.contains("卷轴 × 1"),
		"重复快照不重建选择，实时预览交易后余额和数量")
	main.overlay_host.set_request_pending(room, true)
	_locked(trade.primary)
	_locked(trade.cancel)
	_locked(sword)
	check.call(not trade.left.gold.editable and guard.disabled and sword.button_pressed, "发送过程中锁定两栏，不重复发单")
	Pointer.key(main.get_viewport(), KEY_ESCAPE)
	check.call(trade.is_visible_in_tree() and trade._editing and trade.primary.accessibility_description.contains("正在发送")
		and not main.local_menu.visible and actions.is_empty(), "等待回执时 Esc 由原草稿处理，不透传或重发")
	main.overlay_host.set_request_pending(room, false)
	_press(trade.primary, {"type":"proposeTrade", "targetId":B, "gold":9, "scrollInstanceIds":["s-1"], "equipmentInstanceIds":["e-1"],
		"requestGold":12, "requestScrollInstanceIds":["s-3"], "requestEquipmentInstanceIds":["e-3"]})
	actions.clear()
	trade.cancel.pressed.emit()
	check.call(not trade.visible and not main.overlay_host.visible and actions.is_empty() and not state.has("tradeTargets"), "关闭本地草稿不发送动作，不占用报价次数")
	main.overlay_host._open_trade(B, "e-3")
	check.call(trade.right.equipment.selected_ids == ["e-3"] and trade.left.scrolls.selected_ids.is_empty()
		and trade.left.gold.value == 0 and trade.right.gold.value == 0, "从档案预选装备，旧草稿不串入新报价")
	trade.cancel.pressed.emit()
	main.overlay_host._open_trade(B, "temp")
	check.call(trade.right.scrolls.selected_ids.is_empty() and trade.primary.disabled, "档案中的临时卷轴不带入交易")
	state.players[B].scrolls.pop_back()
	_broadcast(A)
	check.call(not trade.visible and not main.overlay_host.visible, "对方物品发生变动时旧草稿失效")
	main.overlay_host._open_trade(B)
	_broadcast(B)
	check.call(not trade.visible and not trade.open_draft(state, B, A), "换席清除草稿，非行动者不能主动发起")
	state.tradeTargets = [B]
	_broadcast(A)
	check.call(not trade.open_draft(state, A, B) and not trade.open_draft(state, A, A), "已报价目标和自己都不可选")
	state.erase("tradeTargets")


func _test_review() -> void:
	var offer := {"fromId":A, "toId":B, "give":OFFER_A.duplicate(true), "want":OFFER_B.duplicate(true),
		"counterCount":0, "resume":"awaitingRoll"}
	state.phase = {"kind":"tradeOffer", "trade":offer}
	_narration()
	_broadcast(A)
	check.call(not trade.visible, "公开报价等待旁白播放")
	_step()
	check.call(trade.is_visible_in_tree() and trade.title.text == "交易报价" and trade.cancel.text == "撤回报价"
		and not trade.primary.visible and not trade.counter.visible and trade.minimize.visible, "报价方可以撤回，不能自行接受")
	_press(trade.cancel, {"type":"withdrawTrade"})
	for viewer: String in [A, B, C]:
		_broadcast(viewer)
		var a := trade.right if viewer == B else trade.left
		var b := trade.left if viewer == B else trade.right
		check.call(a.player_name.text.contains("青岚") and a.coins.text == "9 金币"
			and _visible_text(a.items).contains("搜刮") and _visible_text(a.items).contains("铁剑"), "各席查看发件方完整清单 " + viewer)
		check.call(b.player_name.text.contains("白石") and b.coins.text == "12 金币"
			and _visible_text(b.items).contains("护盾卷轴") and _visible_text(b.items).contains("寒铁长枪"), "各席查看收件方完整清单 " + viewer)
		check.call(a.balance.text == "70 → 73" and b.balance.text == "50 → 47" and a.attack.text == "5 → 4"
			and b.attack.text == "4 → 5" and a.defense.text == "3 → 3" and a.changes.is_visible_in_tree(),
			"双方属性同时结算，保留未交易的防具")
		check.call(room.state.players[A].equipment == state.players[A].equipment and room.state.players[B].equipment == state.players[B].equipment,
			"预览不改写双方装备")
	check.call(trade.title.text == "旁观交易" and not trade.cancel.visible and not trade.primary.visible and not trade.counter.visible,
		"第三席只能查看清单")
	actions.clear()
	trade.cancel.pressed.emit()
	trade.primary.pressed.emit()
	trade.counter.pressed.emit()
	check.call(actions.is_empty() and not trade._editing, "隐藏按钮不能代替对方回应")
	_broadcast(B)
	main.overlay_host.set_request_pending(room, true)
	_locked(trade.primary)
	_locked(trade.cancel)
	_locked(trade.counter)
	main.overlay_host.set_request_pending(room, false)
	_press(trade.primary, {"type":"respondTrade", "accept":true})
	_press(trade.cancel, {"type":"respondTrade", "accept":false})
	actions.clear()
	trade.counter.pressed.emit()
	check.call(actions.is_empty() and trade.left.gold.value == 12 and trade.right.gold.value == 9
		and trade.left.scrolls.selected_ids == ["s-3"] and trade.right.equipment.selected_ids == ["e-1"]
		and trade.notice.text.contains("至少修改一项"), "还价从回应方视角载入原单")
	_locked(trade.primary)
	trade.right.gold.value = 16
	_broadcast(B)
	_press(trade.primary, {"type":"counterTrade", "targetId":A, "gold":12, "scrollInstanceIds":["s-3"], "equipmentInstanceIds":["e-3"],
		"requestGold":16, "requestScrollInstanceIds":["s-1"], "requestEquipmentInstanceIds":["e-1"]})
	actions.clear()
	trade.cancel.pressed.emit()
	check.call(not trade._editing and trade.right.coins.text == "9 金币" and actions.is_empty(), "放弃本地还价不会拒绝或改写原单")
	trade.counter.pressed.emit()
	trade.right.gold.value = 14
	Pointer.key(main.get_viewport(), KEY_ESCAPE)
	check.call(not trade._editing and trade.counter.has_focus() and trade.right.coins.text == "9 金币"
		and trade._description.text.is_empty() and trade._description.tooltip_text.is_empty() and actions.is_empty(),
		"Esc 只从还价返回原报价，焦点回到还价按钮，隐藏草稿不保留旧说明")
	state.unavailablePlayerIds = [A]
	_broadcast(B)
	_locked(trade.primary)
	_locked(trade.counter)
	_press(trade.cancel, {"type":"respondTrade", "accept":false})
	check.call(trade.primary.accessibility_description.contains("离线") and trade.counter.accessibility_description.contains("离线"),
		"掉线等待原因也能从接受和还价按钮读出")
	state.unavailablePlayerIds = []
	offer.counterCount = 2
	_broadcast(B)
	check.call(not trade.counter.visible and trade.details.text.contains("上限") and not trade.primary.disabled, "两次还价后只可接受或拒绝")
	offer.want = {"gold":0, "scrolls":[], "equipment":[]}
	offer.give = {"gold":10, "scrolls":[], "equipment":[]}
	_broadcast(B)
	check.call(trade.primary.text == "收下赠礼" and _visible_text(trade.left.items).contains("无需支付")
		and trade.right.coins.text == "10 金币", "单向获赠清楚显示支付为零")
	offer.want.gold = 15
	offer.give.gold = 0
	_broadcast(B)
	check.call(trade.primary.text == "同意赠送" and trade.notice.text.contains("不会获得回报")
		and trade.primary.accessibility_description == trade.notice.text, "同意单方面支付前有明确提示")
	state.phase = {"kind":"turnComplete"}
	_broadcast(A)
	check.call(not trade.visible and not main.overlay_host.visible and trade.left.items.get_child_count() == 0, "交易结束清理清单和弹窗")


func _test_gear_gift() -> void:
	var charm := {"instanceId":"charm", "kind":"charm"}
	var holder: Dictionary = state.players[A]
	holder.equipment.append(charm)
	holder.hp = 21
	holder.maxHp = 22
	_broadcast(A)
	main.overlay_host._open_trade(B)
	trade.left.equipment._buttons.charm.pressed.emit()
	check.call(trade.left.health.text == "生命  21/22 → 18/18" and trade.right.health.text == "生命  15/18 → 15/22"
		and holder.hp == 21 and holder.equipment.has(charm) and state.players[B].maxHp == 18, "赠送生命装备的预览与实际佩戴规则一致，不提前扣血")
	check.call(trade.primary.text == "发送赠礼" and trade._description.text.contains("生命护符"), "草稿汇总包含已选装备")
	trade.cancel.pressed.emit()
	holder.equipment.pop_back()
	holder.hp = 16
	holder.maxHp = 18


func _test_oni_preview() -> void:
	var blade := {"kind":"oniBlade","instanceId":"blade","enhanceLevel":2}
	var evolved := {"kind":"oniBladeAwakened","instanceId":"rare","enhanceLevel":3}
	var holder: Dictionary = state.players[A].merged({"equipment":[blade],"blessings":[],"baseAttack":5}, true)
	var replace := Preview.describe(holder, blade, evolved)
	var decline := Preview.describe(holder, {}, evolved)
	check.call(replace.contains("回收 +40 金币") and replace.contains("攻击 7 → 8") and decline.contains("回收 +60 金币")
		and holder.equipment == [blade], "回收预览区分已穿戴的 SR 鬼切和新收到的 PR 里·鬼切")


func _test_discard() -> void:
	state.activePlayerId = B
	state.players[A].scrolls.append({"instanceId": "s-4", "kind": "might"})
	state.phase = {"kind": "scrollDiscardChoice", "choice": {"sourcePlayerId": B, "targetPlayerId": A,
		"candidateIds": ["s-1", "s-4"], "scrollName": "缴械", "resume": "awaitingRoll"}}
	_narration()
	_broadcast(A)
	check.call(not outcome.visible and not main.overlay_host.visible, "discard hidden during playback")
	_step()
	check.call(outcome.is_visible_in_tree() and outcome.kicker.text == "缴械" and outcome.title.text == "青岚选择要弃掉的卷轴", "discard revealed at playback end")
	var cards := _buttons(outcome.loss.scrolls)
	check.call(cards.size() == 2 and cards[0].text.contains("搜刮") and cards[1].accessibility_description.contains("本次攻击总值 +3") and not _visible_text(outcome).contains("灵活行动"), "discard shows only candidate cards with descriptions")
	_broadcast(A)
	check.call(_buttons(outcome.loss.scrolls) == cards, "discard buttons survive identical roomState")
	actions.clear()
	check.call(outcome.loss.confirm.disabled, "未选择时不能确认弃牌")
	cards[0].pressed.emit()
	_broadcast(A)
	check.call(cards[0].button_pressed and not outcome.loss.confirm.disabled and actions.is_empty(), "刷新保留选择且不自动弃牌")
	cards[1].pressed.emit()
	check.call(not cards[0].button_pressed and cards[1].button_pressed and actions.is_empty(), "选择另一张卷轴替换原选择")
	_press(outcome.loss.confirm, {"type": "chooseScrollDiscard", "instanceId": "s-4"})
	cards[0].pressed.emit()
	_press(outcome.loss.confirm, {"type": "chooseScrollDiscard", "instanceId": "s-1"})
	for viewer: String in [B, C]:
		_broadcast(viewer)
		var shown := _visible_text(outcome)
		check.call(not outcome.loss.visible and outcome.loss.scrolls._buttons.is_empty() and outcome.waiting.text == "等待青岚选择弃牌……", "discard waits for target on " + viewer)
		check.call(not shown.contains("力量卷轴") and not shown.contains("搜刮"), "等待席没有可操作的弃牌候选项 " + viewer)


func _test_growth() -> void:
	state.activePlayerId = A
	state.phase = {"kind": "statGrowthChoice", "choice": {"playerId": A, "stageId": "mountainside"}}
	_narration()
	_broadcast(B)
	check.call(outcome.is_visible_in_tree() and _buttons(outcome.body).is_empty() and outcome.waiting.text == "等待青岚分配成长……", "non-owner waits throughout growth narration")
	_broadcast(A)
	var buttons := outcome.options.get_children()
	check.call(outcome.is_visible_in_tree() and outcome.kicker.text == "山腰·登顶之证" and outcome.title.text == "青岚的永久成长", "growth uses region name while narration plays")
	actions.clear()
	for button: Button in buttons:
		check.call(button.disabled, "growth locked during narration")
		button.pressed.emit()
	check.call(actions.is_empty(), "disabled growth actions cannot dispatch")
	_step()
	_broadcast(A)
	check.call(buttons.size() == 3 and outcome.options.get_children() == buttons, "growth options survive playback and broadcast")
	var labels := ["基础攻击 +1", "基础防御 +1", "生命上限 +5"]
	var values := ["当前基础 4", "当前基础 2", "当前 16/18"]
	var options := ["attack", "defense", "maxHp"]
	for i in options.size():
		check.call(buttons[i].text.begins_with(labels[i]) and buttons[i].text.ends_with(values[i]), "growth shows base value for " + options[i])
		_press(buttons[i], {"type": "chooseStatGrowth", "option": options[i]})
	_broadcast(B)
	check.call(_buttons(outcome.body).is_empty() and outcome.waiting.text == "等待青岚分配成长……", "host cannot allocate another player's growth")


func _test_game_over() -> void:
	state.phase = {"kind": "battle", "battle": {"kind": "boss", "stageId": "summit", "enemyId": "dragon", "aPlayerId": A,
		"hpA": 16, "hpB": 1, "attacker": "a", "round": 3, "initiativeA": 5, "initiativeB": 1, "log": [],
		"scrollsUsedA": 0, "scrollsUsedB": 0, "enemyAttacksPerformed": 2, "nextPlayerAttackPenalty": 0,
		"choiceA": {"status": "pending"}, "choiceB": {"status": "declined"}}}
	state.battleEnemy = {"name": "峰顶巨龙", "attack": 8, "defense": 6, "maxHp": 90}
	state.lastEvents = []
	_broadcast(B)
	var id: int = state.nextEventId
	state.lastEvents = [
		{"id": id, "type": "battleDamage", "targetSide": "b", "amount": 1, "hpBefore": 1, "hpAfter": 0, "hpMax": state.battleEnemy.maxHp},
		{"id": id + 1, "type": "battleEnded", "battleKind": "boss", "winnerSide": "a", "outcome": "playerWon"},
		{"id": id + 2, "type": "gameOver", "winnerId": A},
	]
	state.nextEventId += 3
	state.phase = {"kind": "gameOver", "winnerId": A}
	state.finishOrder = [A, C, B]
	state.erase("battleEnemy")
	_broadcast(B)
	for event: String in ["battleDamage", "battleEnded"]:
		check.call(main.playback.queue.current_event().type == event and main.battle_panel.is_visible_in_tree() and not outcome.visible, "victory waits throughout " + event)
		_step()
	check.call(main.playback.is_playing() and outcome.is_visible_in_tree() and not main.battle_panel.visible, "victory opens immediately after battleEnded")
	check.call(outcome.kicker.text == "登峰之冠" and outcome.title.text == "青岚获胜" and outcome.details.text.contains("房间已解散"), "榜单以首通者为冠军")
	var back: Button = outcome.options.get_child(0)
	state.players[B].finishRewards = [{"source":"blessing", "resourceType":"scroll", "name":"护盾卷轴"}]
	_broadcast(B)
	check.call(outcome.details.text.contains("战争财阀") and outcome.details.text.contains("护盾卷轴"), "自己的登顶奖励随战绩展示")
	check.call(outcome.options.get_child(0) == back and back.text == "返回大厅", "联机终局复用返回大厅按钮")
	for viewer: String in [A, C]:
		_broadcast(viewer)
		check.call(outcome.options.buttons.has("returnLobby") and not outcome.options.buttons.has("restart")
			and not outcome.waiting.visible and not outcome.details.text.contains("护盾卷轴"), "所有人都可独立返回大厅，奖励按席位展示")
	main.get_node("/root/GameClient").room_closed.emit("房间已关闭")
	check.call(not main.overlay_host.visible and not trade.visible and not outcome.visible, "room reset closes both modals")
