extends RefCounted

const Sim = preload("res://tests/room_simulation.gd")
const Client = preload("res://scripts/client/net/game_client.gd")
const Protocol = preload("res://scripts/shared/net/room_protocol.gd")
const Encounters = preload("res://scripts/shared/rules/encounters.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Pointer = preload("res://tests/test_battle_pve.gd")
const A := "player1"
const B := "player2"
const C := "player3"
const ROLL := {"type": "rollMovement"}
const RESTART := {"type": "restart"}
const CONFIRM_A := {"type": "confirmTrade", "side": "a", "accept": true}
const CONFIRM_B := {"type": "confirmTrade", "side": "b", "accept": true}
var check: Callable


func _init(check_fn: Callable) -> void:
	check = check_fn


func run() -> void:
	_lobby()
	_opening_hands()
	_requests()
	_deadlines()
	_overlapping_timeouts()
	_trade()
	_battle()
	_shop()
	_discard_after_timeout()


func _opening_hands() -> void:
	for count in [2, 3, 4]:
		var sim := Sim.new([108, 108])
		check.call(sim.open(count).is_empty(), "开局发牌 %d 席" % count)
		var state := sim.host.snapshot()
		var data := sim.host._game._data
		var ids := {}
		for seat: String in state.players:
			var player: Dictionary = state.players[seat]
			check.call(player.gold == 50 and player.scrolls.size() == 5, "每席 50 金币和 5 张卷轴 " + seat)
			for card: Dictionary in player.scrolls:
				check.call(card.kind in data.pools.scrolls and data.scrolls[card.kind].rarity in ["N", "R"]
					and not ids.has(card.instanceId), "起手牌可抽取、稀有度不超过 R、实例唯一")
				ids[card.instanceId] = true
			for room: Dictionary in sim.rooms.values():
				var hand: Array = room.state.players[seat].scrolls
				check.call(hand == player.scrolls if room.seat == seat else hand.size() == 5 and hand.all(
					func(c): return c.get("hidden", false) and not c.has("kind") and not ids.has(c.instanceId)),
					"仅持有席收到起手牌面 " + seat)
		check.call(state.nextInstanceId == count * 5 + 1 and state.lastEvents.size() == 2
			and state.lastEvents[0].type == "gameStarted" and state.lastEvents[1].type == "narration", "起手牌不触发逐张领奖")
		check.call(sim.reconnect("b", "returned").is_empty() and sim.rooms.returned.state.players[B].scrolls == state.players[B].scrolls,
			"回座不重复发牌")
		check.call(sim.act("a", RESTART).is_empty() and sim.host.snapshot().players == state.players, "同种子重开重新发放相同起手牌")


func _lobby() -> void:
	var sim := Sim.new()
	var host := sim.host
	var versions := Protocol.versions()
	check.call(versions.content.length() == 64 and versions.protocol == 1, "内容指纹与协议版本")
	check.call(not host.create("a", "房主", 5).is_empty() and host.create("a", "房主", 4).is_empty(), "房间只接纳两至四席")
	check.call(not host.start("a").is_empty(), "一人不能开局")
	check.call(host.join("x", "路人", versions).contains("成员") and not sim.rooms.has("x"), "拒绝未经验证的来客")
	check.call(host.join("b", "客人", versions.merged({"protocol":2}, true)).contains("协议") and not sim.rooms.has("b"),
		"协议版本不兼容，不发视图")
	check.call(host.join("b", "客人", versions.merged({"content":"old"}, true)).contains("内容") and not sim.rooms.has("b"),
		"内容版本不兼容，不发视图")
	host.join("b", "客人", versions)
	host.join("b", "重复加入", versions)
	sim.identities.duplicate_b = sim.identities.b
	check.call(not host.join("duplicate_b", "分身", versions).is_empty() and sim.rooms.a.members.size() == 2
		and sim.rooms.b.seat == B and not sim.rooms.has("duplicate_b"), "同一人不能重复入座")
	check.call(not host.start("b").is_empty(), "只有房主可以开始游戏")
	host.disconnect_peer("b")
	check.call(not sim.rooms.a.members[1].connected and not host.start("a").is_empty(), "等待中有离线玩家不能开局")
	sim.advance(29999)
	check.call(host.join("duplicate_b", "回座", versions).is_empty() and sim.rooms.duplicate_b.seat == B
		and sim.rooms.a.members[1].name == "客人", "身份绑定，跨连接保留席位和名称")
	host.disconnect_peer("b")
	sim.advance(1)
	check.call(sim.rooms.a.members[1].connected, "旧连接关闭和过期计时不影响新连接")
	host.leave("duplicate_b")
	check.call(sim.rooms.a.members.size() == 1, "未开局时主动离开立即腾出席位")
	host.join("b", "客人", versions)
	host.join("c", "三席", versions)
	host.join("d", "四席", versions)
	check.call(sim.rooms.a.members.size() == 4 and host.join("e", "晚到", versions).contains("已满"), "四席容量上限")
	host.disconnect_peer("d")
	sim.advance(30000)
	check.call(sim.rooms.a.members.size() == 3 and host.start("a").is_empty()
		and sim.rooms.a.capacity == 4 and sim.rooms.a.state.players.size() == 3, "等待超时释放空位，三人可以开四人容量的房间")
	check.call(host.join("e", "晚到", versions).contains("已经开始") and not sim.rooms.has("e"), "对局进行中拒绝新增旅者")
	sim.identities.erase("c")
	host.poll()
	check.call(not sim.rooms.a.members[2].connected and not host.receive("c", sim.request("c", ROLL)).is_empty(),
		"已失去成员资格的连接不能继续操作")
	host.disconnect_peer("a")
	check.call(sim.closed.get("b", "").contains("房主") and not host.start("a").is_empty(), "房主中断时结束房间")
	sim = Sim.new()
	sim.open(2)
	sim.host.leave("a")
	check.call(sim.closed.b.contains("房主") and sim.rooms.is_empty(), "房主主动离开时通知所有连接")


func _requests() -> void:
	var sim := Sim.new([108, 108])
	check.call(sim.open(2).is_empty(), "两人开局")
	var host := sim.host
	var first := host.snapshot()
	check.call(first.activePlayerId == B and not host._game.has_method("edit"), "普通房主不装载本机调试游戏")
	check.call(not sim.act("a", ROLL).is_empty() and not sim.act("b", RESTART).is_empty(), "拒绝错席投骰和来客重开")
	for bad: Dictionary in [{"type":"stock"}, {"type":"restart", "seed":12},
			{"type":"rollMovement", "seat":A}, {"type":"edit", "command":"clear"}]:
		check.call(not sim.act("b", bad).is_empty() and host.snapshot() == first, "不接受正式动作以外的字段和调试操作")
	var wrong := Protocol.encode({"requestId":1,"gameId":sim.rooms.a.gameId,"revision":1,"action":ROLL,"actor":B})
	check.call(not host.receive("a", wrong).is_empty() and not host.receive("b", "[]".to_utf8_buffer()).is_empty()
		and host.snapshot() == first, "拒绝伪造操作者和无效请求")
	var delayed := sim.request("b", ROLL)
	var restart := sim.request("a", RESTART)
	check.call(host.receive("a", restart).is_empty() and sim.seeds.is_empty(), "由房主选择新局种子")
	var second := host.snapshot()
	check.call(host.receive("a", restart).is_empty() and host.snapshot() == second, "丢失重开回执后重试只结算一次")
	check.call(second.activePlayerId == B and not host.receive("b", delayed).is_empty()
		and host.snapshot() == second, "新局先攻相同，拒绝上一局未送达的请求")
	var actual := sim.request("b", ROLL)
	var conflict := sim.request("b", {"type":"endTurn"})
	check.call(host.receive("b", actual).is_empty(), "新局相同编号正常执行")
	var moved := host.snapshot()
	var steps: Array = host.replay().steps
	var count := sim.deliveries
	check.call(host.receive("b", actual).is_empty() and host.snapshot() == moved and sim.deliveries == count + 1
		and sim.rooms.b.state.lastEvents.is_empty() and host.replay().steps == steps, "重试投骰不推进随机数、不重复广播")
	check.call(not host.receive("b", conflict).is_empty() and host.snapshot() == moved, "相同编号不同内容不能覆盖")
	sim.reconnect("b", "back")
	var rejoined: Dictionary = sim.rooms.back
	check.call(rejoined.resumed and rejoined.seat == B and rejoined.state.phase.kind == "battle"
		and rejoined.state.lastEvents.is_empty(), "回座只同步现状，不重新播放移动和战斗开场")
	check.call(host.receive("back", actual).is_empty() and host.snapshot() == moved
		and not host.receive("b", actual).is_empty(), "同一身份重连后继续去重，原连接失效")
	check.call(sim.replay_matches(), "房主回放包括重开、换连接与操作，结果完全一致")


func _deadlines() -> void:
	var sim := Sim.new([52, 108])
	sim.open(2)
	var host := sim.host
	var peer := sim.peer_for(host.snapshot().activePlayerId)
	check.call(peer == "b" and sim.act(peer, ROLL).is_empty() and sim.rooms.b.state.phase.kind == "treasureReward",
		"二席开箱后等待收下奖励")
	var acquired := host.snapshot()
	host.disconnect_peer("b")
	var notified := host.snapshot()
	check.call(notified.unavailablePlayerIds == [B] and not sim.rooms.a.members[1].connected
		and not sim.act("a", RESTART).is_empty() and host.snapshot() == notified and sim.seeds.size() == 1,
		"离线期间禁止重开且不取新种子")
	sim.advance(29999)
	check.call(host.snapshot() == notified, "29.999 秒时仍等待原席确认")
	sim.reconnect("b", "back")
	check.call(host.snapshot() == acquired and sim.rooms.back.state.lastEvents.is_empty()
		and sim.rooms.back.state.phase.kind == "treasureReward", "宽限期内回座还原领奖待办")
	host.disconnect_peer("back")
	sim.advance(1)
	check.call(host.snapshot().phase.kind == "treasureReward", "上次的截止时间不会提前结算")
	sim.advance(29999)
	var next := host.snapshot()
	check.call(next.activePlayerId == A and next.turn == 2 and next.players[B].scrolls == acquired.players[B].scrolls
		and next.rngSeed == acquired.rngSeed, "超时自动收下并轮转，无重复发牌")
	sim.advance(60000)
	check.call(host.snapshot() == next, "反复轮询不会重复超时")
	sim.reconnect("back", "again")
	check.call(sim.rooms.again.seat == B and sim.rooms.again.state.turn == 2 and sim.rooms.again.state.lastEvents.is_empty()
		and sim.act("a", RESTART).is_empty() and sim.replay_matches(), "超时回座后房主可重开，超时能重放")


func _encounter() -> Sim:
	var sim := Sim.new([1])
	sim.open(3)
	var game := sim.host._game
	var s := game._state
	s.activePlayerId = A
	s.lastEvents = []
	# 交易、决斗用例指定双方各一张牌，旁观者空手。
	for player: Dictionary in s.players.values():
		player.scrolls.clear()
	s.nextInstanceId = 1
	for seat: String in [A, B]:
		s.players[seat].position = 0
		s.players[seat].gold = 100
		Resources.grant_scroll(s, s.players[seat], game._data, "might" if seat == A else "guard")
	Encounters.start_encounter_decision(s, s.players[A], s.players[B], 0, game._data)
	sim.host._broadcast(true)
	return sim


func _overlapping_timeouts() -> void:
	var sim := Sim.new([1])
	sim.open(3)
	var game := sim.host._game
	var state := game._state
	state.activePlayerId = B
	state.players[B].gold = 100
	state.players[C].gold = 100
	Pve.start_battle(state, state.players[B], "pvp", C, game._data, {"pvpResume":"turnComplete"})
	sim.host.disconnect_peer("c")
	sim.advance(250)
	sim.host.disconnect_peer("b")
	# Simulate a delayed poll that sees both deadlines at once. C timed out
	# first even though B joined first and started the duel.
	sim.advance(30000)
	var settled := sim.host.snapshot()
	check.call(settled.players[B].gold == 120 and settled.players[C].gold == 80 and settled.activePlayerId == A
		and settled.phase.kind == "awaitingRoll", "多人同时超时按实际截止顺序判负和交接")
	sim.advance(30000)
	check.call(sim.host.snapshot() == settled, "两人先后超时不重复支付代价")
	sim.reconnect("c", "c2")
	sim.reconnect("b", "b2")
	check.call(sim.rooms.c2.state.lastEvents.is_empty() and sim.rooms.b2.state.lastEvents.is_empty()
		and sim.rooms.a.state.unavailablePlayerIds.is_empty(), "两人先后回座没有旧战斗和支付演出")


func _trade() -> void:
	var sim := _encounter()
	var host := sim.host
	var intent := sim.request("b", {"type":"chooseEncounterIntent", "side":"b", "intent":"trade"})
	sim.act("a", {"type":"chooseEncounterIntent", "side":"a", "intent":"trade"})
	check.call(sim.rooms.c.state.phase.encounter.choiceA == {"status":"submitted"}
		and host.receive("b", intent).is_empty(), "同一版面并发提交相遇选择只公开已提交状态")
	var bid := {"type":"submitTradeOffer", "side":"a", "gold":7, "scrollInstanceIds":["scroll-1"], "equipmentInstanceIds":[]}
	var other_bid := bid.merged({"side":"b", "gold":13, "scrollInstanceIds":["scroll-2"]}, true)
	var other := sim.request("b", other_bid)
	sim.act("a", bid)
	check.call(sim.rooms.a.state.phase.trade.offerA.offer.gold == 7
		and sim.rooms.b.state.phase.trade.offerA == {"status":"submitted"}
		and sim.rooms.c.state.phase.trade.offerA == {"status":"submitted"}, "报价阶段对手和第三席都看不到报价")
	check.call(host.receive("b", other).is_empty(), "并发提交第二份报价")
	var public_offer: Dictionary = sim.rooms.c.state.phase.trade.offerA
	check.call(public_offer.gold == 7 and public_offer.scrolls[0].hidden and not public_offer.scrolls[0].has("kind")
		and public_offer.scrolls[0].instanceId != "scroll-1" and sim.rooms.b.state.phase.trade.offerA.scrolls[0].kind == "might",
		"确认阶段第三席只能看到公开金额、装备和卷轴数量")
	var confirm := sim.request("b", CONFIRM_B)
	sim.act("a", CONFIRM_A)
	sim.reconnect("c", "viewer")
	check.call(sim.rooms.viewer.state.phase.trade.offerA == public_offer and sim.rooms.viewer.state.lastEvents.is_empty(),
		"第三席回座看不到交易暗牌")
	host.disconnect_peer("b")
	sim.advance(29999)
	sim.reconnect("b", "buyer")
	check.call(sim.rooms.buyer.state.phase.trade.confirmationA == "accepted" and sim.rooms.buyer.state.phase.trade.confirmationB == "pending",
		"确认期间回座保留双方提交状态")
	var before := host.snapshot()
	check.call(not host.receive("buyer", confirm).is_empty() and host.snapshot() == before, "换连接前的旧确认无效")
	var fresh := sim.request("buyer", CONFIRM_B)
	check.call(host.receive("buyer", fresh).is_empty() and host.receive("buyer", fresh).is_empty()
		and host.snapshot().players[A].gold == 106 and host.snapshot().players[B].gold == 94, "交易确认重试只转账一次")
	var seen: String = sim.packets.viewer.get_string_from_utf8()
	check.call(not seen.contains("力量卷轴") and not seen.contains("scroll-1") and not seen.contains("scroll-2")
		and not seen.contains('"secret"') and not seen.contains('"kind":"might"'), "实际出站交易事件和旁白不泄露手牌")
	sim = _encounter()
	sim.act("a", {"type":"chooseEncounterIntent", "side":"a", "intent":"trade"})
	sim.act("b", {"type":"chooseEncounterIntent", "side":"b", "intent":"trade"})
	sim.act("a", bid)
	sim.act("b", other_bid)
	sim.act("a", CONFIRM_A)
	sim.host.disconnect_peer("b")
	sim.advance(30000)
	var cancelled := sim.host.snapshot()
	check.call(cancelled.phase.kind == "turnComplete" and cancelled.players[A].gold == 100 and cancelled.players[B].gold == 100
		and cancelled.players[A].scrolls[0].kind == "might", "确认期间来客超时，取消交易且不转移资源")


func _battle() -> void:
	var sim := _encounter()
	var game := sim.host._game
	var state := game._state
	Pve.start_battle(state, state.players[A], "pvp", B, game._data, {"pvpResume":"turnComplete"})
	state.phase.battle.attacker = "a"
	sim.host._broadcast(true)
	var attack := {"type":"submitScrollChoice", "side":"a", "instanceIds":["scroll-1"]}
	var guard := {"type":"submitScrollChoice", "side":"b", "instanceIds":["scroll-2"]}
	var simultaneous := sim.request("b", guard)
	check.call(sim.act("a", attack).is_empty() and sim.rooms.b.state.phase.battle.choiceA == {"status":"submitted"}
		and sim.rooms.c.state.phase.battle.choiceA == {"status":"submitted"}, "秘密选牌裁剪对手与旁观席")
	sim.host.disconnect_peer("b")
	sim.advance(29999)
	sim.reconnect("b", "back")
	check.call(sim.rooms.back.state.phase.battle.choiceA == {"status":"submitted"}
		and sim.rooms.back.state.phase.battle.choiceB.status == "pending" and sim.rooms.back.state.lastEvents.is_empty(),
		"秘密选牌期间回座未泄露已提交选择")
	check.call(not sim.host.receive("back", simultaneous).is_empty() and sim.act("back", guard).is_empty(),
		"旧连接的选择已过期，回座后能重新选牌")
	sim.host.disconnect_peer("back")
	sim.advance(30000)
	check.call(sim.host.snapshot().phase.kind == "turnComplete" and sim.host.snapshot().players[B].gold == 80,
		"PvP 超时按败方支付一次代价")
	sim = _encounter()
	sim.act("a", {"type":"chooseEncounterIntent", "side":"a", "intent":"battle"})
	var other := sim.request("b", {"type":"submitScrollChoice", "side":"b"})
	sim.act("a", {"type":"submitScrollChoice", "side":"a"})
	check.call(sim.host.receive("b", other).is_empty() and sim.host.snapshot().phase.battle.round == 2,
		"双端同轮选择按同一版本提交可结算")
	var stale: Dictionary = JSON.parse_string(other.get_string_from_utf8())
	stale.requestId = sim.rooms.b.nextRequestId
	check.call(not sim.host.receive("b", Protocol.encode(stale)).is_empty() and sim.host.snapshot().phase.battle.choiceB.status == "pending",
		"上一轮从未收到的战斗请求不能代替新一轮选择")


func _shop() -> void:
	var sim := Sim.new([3])
	sim.open(3)
	var game := sim.host._game
	var buyer: String = game._state.activePlayerId
	var owner := sim.peer_for(buyer)
	var viewer := "a" if owner == "c" else "c"
	game._state.players[buyer].gold = 1000
	Resources.grant_equipment(game._state, game._state.players[buyer], game._data, "sword")
	sim.act(owner, ROLL)
	var buy := sim.request(owner, {"type":"buyShopOffer", "offerId":0})
	sim.host.receive(owner, buy)
	var bought := sim.host.snapshot()
	check.call(sim.host.receive(owner, buy).is_empty() and sim.host.snapshot() == bought, "商店重试不重扣金币或重复发牌")
	sim.act(owner, {"type":"buyShopOffer", "offerId":1})
	var card: Dictionary = bought.players[buyer].scrolls.back()
	var stock: Dictionary = sim.rooms[owner].state.phase.choice.resume.shop.offers[0].stock
	var raw: String = sim.packets[viewer].get_string_from_utf8()
	check.call(card.kind == stock.kind and not raw.contains(card.kind) and not raw.contains(card.instanceId)
		and not sim.rooms[viewer].state.phase.choice.has("resume"), "满槽购买操作不会借暂停的商店泄露已售暗牌")
	for peer: String in sim.rooms:
		var frame: String = sim.packets[peer].get_string_from_utf8()
		check.call(not frame.contains('"seed"') and not frame.contains('"rngSeed"') and not frame.contains('"nextInstanceId"')
			and not frame.contains('"nextEventId"') and not frame.contains('"secret"') and not frame.contains("account-"),
			"出站帧不带种子、随机游标、身份或秘密日志 " + peer)


func _discard_after_timeout() -> void:
	var sim := Sim.new([1])
	sim.open(3)
	var game := sim.host._game
	game._state.activePlayerId = A
	game._state.players[B].scrolls.clear()
	Resources.grant_scroll(game._state, game._state.players[A], game._data, "disarm")
	Resources.grant_scroll(game._state, game._state.players[B], game._data, "guard")
	sim.act("a", {"type":"useMapScroll", "instanceId":game._state.players[A].scrolls.back().instanceId})
	sim.host.disconnect_peer("b")
	sim.advance(30000)
	check.call(sim.host.snapshot().phase.kind == "scrollTargetChoice", "等待出牌者时不替他选人")
	sim.act("a", {"type":"chooseScrollTarget", "targetId":B})
	check.call(sim.host.snapshot().phase.kind == "awaitingRoll" and sim.host.snapshot().players[B].scrolls.is_empty(),
		"已超时席位之后才收到的弃牌待办也能处理")


func _deliver(main: Node, client: Client, sim: Sim, peer: String) -> void:
	client._handle_message(JSON.parse_string(sim.packets[peer].get_string_from_utf8()))
	main._skip_playback()
	for frame in 3:
		await main.get_tree().process_frame


func _press_f3(main: Node) -> void:
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_F3
		key.pressed = down
		main.get_window().push_input(key, true)


func _capture(main: Node, label: String) -> void:
	for arg in OS.get_cmdline_user_args():
		if not arg.begins_with("--wo16-captures="): continue
		var path := arg.trim_prefix("--wo16-captures=")
		if path.is_empty() or DisplayServer.get_name() == "headless":
			check.call(false, "请指定桌面截图目录")
			return
		Pointer._hover_at(main.get_window(), Vector2(4, 4))
		await RenderingServer.frame_post_draw
		var image := main.get_viewport().get_texture().get_image()
		check.call(image != null and image.save_png(path.path_join(label + ".png")) == OK, "保存模拟截图 " + label)


func _check_trade_list(main: Node) -> void:
	var panel = main.overlay_host.trade_overlay
	var submit: Rect2 = panel.primary.get_global_rect()
	var gold: Rect2 = panel.gold.get_global_rect()
	var last: Button = panel.equipment._buttons.values().back()
	Pointer._hover_at(main.get_window(), Vector2(4, 4))
	last.grab_focus()
	for i in 3:
		await main.get_tree().process_frame
	check.call(panel.body_scroll.scroll_vertical > 0 and panel._description.text.contains(last.accessibility_name)
		and panel.gold.get_global_rect() == gold and panel.primary.get_global_rect() == submit,
		"长清单可聚焦末件装备，金币和操作区保持原位")
	panel.body_scroll.scroll_vertical = 0
	for i in 3:
		await main.get_tree().process_frame
	check.call(not last.has_focus() and not panel._description.text.contains(last.accessibility_name),
		"滚回顶部时清除屏外装备的焦点和详情")


## Use the real room UI and its action callback. Only the path from a peer
## to the authoritative room is simulated, with no WebSocket or platform.
func run_scene(main: Node, client: Client) -> void:
	var original: Callable = main.router.dispatch_callable
	var sim := Sim.new([52])
	sim.host.create("a", "房主", 3)
	client.start_local_game(1)
	_press_f3(main)
	check.call(not OS.is_debug_build() or main.local_menu.visible, "切换前本机开发面板可打开")
	client.disconnect_from_server()
	await _deliver(main, client, sim, "a")
	check.call(main.room_panel.is_visible_in_tree() and main.room_panel.start_button.disabled and not client.can_debug_local(),
		"房主等待页不继承本机调试状态")
	sim.host.join("b", "旅伴", Protocol.versions())
	await _deliver(main, client, sim, "a")
	check.call(not main.room_panel.start_button.disabled and main.room_panel.start_button.is_visible_in_tree(), "入座后房主可开局")
	await _deliver(main, client, sim, "b")
	check.call(not main.room_panel.start_button.visible, "来客没有开局按钮")
	sim.host.join("c", "第三席", Protocol.versions())
	sim.host.leave("b")
	await _deliver(main, client, sim, "a")
	check.call(main.room_panel.members_row.get_child(1).badge_label.text == "空席"
		and main.room_panel.members_row.get_child(2).name_label.text == "第三席", "等待中间席离开后其他成员仍显示原席号")
	sim.host.leave("c")
	sim.host.join("b", "旅伴", Protocol.versions())
	sim.host.start("a")
	for peer: String in ["a", "b"]:
		await _deliver(main, client, sim, peer)
		var before := sim.host.snapshot()
		_press_f3(main)
		check.call(not main.local_menu.visible and main.local_menu.debug_button == null and not client.can_debug_local()
			and not client.edit_local_game(A, "stock").is_empty() and sim.host.snapshot() == before,
			"主场景联机席位不能用菜单、F3 或直接调用修改对局 " + peer)
	main.router.dispatch_callable = func(action: Dictionary) -> void: sim.act("b", action)
	Pointer.click_button(main.router.movement_die)
	await _deliver(main, client, sim, "b")
	check.call(main.outcome_overlay.is_visible_in_tree() and client.room.state.phase.kind == "treasureReward", "来客实际投骰并开箱")
	main.outcome_overlay.minimize_requested.emit()
	check.call(main.router.restore.visible, "回座前曾收起领奖弹窗")
	var watermark: int = main.playback.queue.watermark()
	sim.reconnect("b", "reward")
	client._handle_message(JSON.parse_string(sim.packets.reward.get_string_from_utf8()))
	check.call(main.outcome_overlay.is_visible_in_tree() and not main.router.restore.visible
		and not main.playback.is_playing() and main.playback.queue.seen_events().is_empty(), "回座还原待领奖励并清掉过期演出")
	check.call(watermark > 0 and main.playback.queue.watermark() == watermark, "同房回座保留已收事件的编号")
	sim.host._game._state.phase = {"kind":"gameOver", "winnerId":B}
	sim.host.disconnect_peer("reward")
	await _deliver(main, client, sim, "a")
	check.call(main.outcome_overlay.options.buttons.restart.disabled, "终局存在掉线席时停用重开")
	sim.reconnect("reward", "reward2")
	await _deliver(main, client, sim, "a")
	check.call(not main.outcome_overlay.options.buttons.restart.disabled, "终局全员回座后恢复房主重开")
	main._on_leave_room()

	var trade := _encounter()
	var trade_game := trade.host._game
	var buyer: Dictionary = trade_game._state.players[B]
	for i in 12:
		Resources.grant_scroll(trade_game._state, buyer, trade_game._data, "plunder")
	Resources.grant_equipment(trade_game._state, buyer, trade_game._data, "shield")
	trade.act("a", {"type":"chooseEncounterIntent", "side":"a", "intent":"trade"})
	trade.act("b", {"type":"chooseEncounterIntent", "side":"b", "intent":"trade"})
	trade.act("a", {"type":"submitTradeOffer", "side":"a", "gold":7, "scrollInstanceIds":["scroll-1"], "equipmentInstanceIds":[]})
	await _deliver(main, client, trade, "b")
	var panel = main.overlay_host.trade_overlay
	await _check_trade_list(main)
	Pointer.click_button(panel.scrolls._buttons["scroll-2"])
	check.call(not panel.primary.disabled and not panel.scrolls._buttons.has("scroll-1"), "己方可挑选暗牌，无法查看另一侧报价")
	trade.reconnect("b", "returned")
	await _deliver(main, client, trade, "returned")
	check.call(panel.scrolls.selected_ids.is_empty() and panel.primary.disabled and panel.gold.value == 0,
		"同回合同阶段重连清除未提交报价草稿")
	main.router.dispatch_callable = func(action: Dictionary) -> void: trade.act("returned", action)
	Pointer.click_button(panel.scrolls._buttons["scroll-2"])
	for card: Button in panel.scrolls._buttons.values().slice(1, 5):
		card.pressed.emit()
	panel.gold.value = 13
	Pointer.click_button(panel.primary)
	await _deliver(main, client, trade, "returned")
	check.call(panel.left.items.get_child(0).accessibility_name.contains("护盾卷轴") and panel.left.coins.text == "13 金币"
		and panel.right.items.get_child(0).accessibility_name.contains("力量卷轴") and panel.primary.visible,
		"交易方看到双方牌面并可确认")
	var confirm: Rect2 = panel.primary.get_global_rect()
	var preview: Rect2 = panel.left.changes.get_global_rect()
	panel.left.items.get_child(-1).grab_focus()
	for i in 3:
		await main.get_tree().process_frame
	check.call(panel.left.receipt.scroll_vertical > 0 and panel.right.receipt.scroll_vertical == 0
		and panel.left.changes.get_global_rect() == preview and panel.primary.get_global_rect() == confirm
		and panel.get_global_rect().encloses(confirm), "双方报价独立滚动，交易后属性和确认键始终可见")
	panel.left.receipt.scroll_vertical = 0
	await _capture(main, "trade-participant")
	await _deliver(main, client, trade, "c")
	check.call(panel.details.text.contains("旁观交易") and panel.left.items.get_child(0).accessibility_name == "卷轴 × 1"
		and panel.right.items.get_child_count() == 1 and panel.right.items.get_child(0).accessibility_name == "卷轴 × 5"
		and panel.right.coins.text == "13 金币" and not panel.primary.visible
		and not panel.cancel.visible and panel.scrolls.selected_ids.is_empty(),
		"第三席实际界面只显示卷轴数量，没有确认入口")
	await _capture(main, "trade-observer")
	trade.host.disconnect_peer("a")
	await _deliver(main, client, trade, "c")
	check.call(main.lobby_panel.visible and not main.overlay_host.visible and main.notice.text.contains("房主"),
		"房主中断后收起交易并返回大厅")

	var duel := _encounter()
	var game := duel.host._game
	Pve.start_battle(game._state, game._state.players[A], "pvp", B, game._data)
	game._state.phase.battle.attacker = "a"
	duel.act("a", {"type":"submitScrollChoice", "side":"a", "instanceIds":["scroll-1"]})
	await _deliver(main, client, duel, "b")
	var battle = main.battle_panel
	Pointer.click_button(battle._buttons["scroll-2"])
	check.call(battle.has_selected_cards() and not battle._buttons.has("scroll-1"), "防守席不能看到攻方选择")
	client._in_flight_request = str(client.room.nextRequestId)
	check.call(battle.confirm.disabled and battle._buttons["scroll-2"].disabled, "请求发送后锁定确认与选牌")
	client._clear_in_flight()
	check.call(not battle.confirm.disabled and battle.has_selected_cards() and not battle._buttons["scroll-2"].disabled,
		"请求解除后可保留草稿重试")
	Pointer.click_button(battle.log_button)
	duel.reconnect("b", "defender")
	client._handle_message(JSON.parse_string(duel.packets.defender.get_string_from_utf8()))
	check.call(not main.playback.is_playing() and not battle.opening.visible and not battle.initiative.visible
		and battle.round_label.visible and not battle.log_button.button_pressed, "回座时直接恢复战斗回合，不重播开场或先攻")
	check.call(not battle.has_selected_cards() and battle.confirm.is_visible_in_tree()
		and client.room.state.phase.battle.choiceA == {"status":"submitted"}, "同轮重连只恢复提交状态，清空未提交的选牌")
	main.router.dispatch_callable = original
	main._on_leave_room()
