extends "res://tests/support/room_fixture.gd"

const Pve = preload("res://scripts/shared/rules/pve.gd")
const C := "player3"
const ROLL := {"type": "rollMovement"}
const RESTART := {"type": "restart"}
const YES := {"type":"respondTrade", "accept":true}
const NO := {"type":"respondTrade", "accept":false}
const WITHDRAW := {"type":"withdrawTrade"}


func run() -> void:
	_lobby()
	_opening_hands()
	_requests()
	_deadlines()
	_overlapping_timeouts()
	_encounter_intents()
	_trade_timeout()
	_trade()
	_battle()
	_spear_and_armor()
	_pve_rewards()
	_shop()
	_coin_rain()
	_event_checks()
	_scroll_collector()
	_lake_goddess()
	_targeted_scrolls()
	_pvp_scroll_payment()
	_discard_after_timeout()


func _lake_goddess() -> void:
	for answered in [false, true]:
		var sim := Sim.new([117597])
		sim.open(2)
		sim.act("b", ROLL)
		sim.act("b", {"type":"acknowledgeMapEvent"})
		var cards: Array = sim.rooms.b.state.players[B].scrolls
		var charm: Dictionary = cards.filter(func(card): return card.kind == "shortRangeTeleportCharm").front()
		var silver := {"type":"chooseLakeGoddess","option":"silver"}
		check.call(sim.act("b", {"type":"useMapScroll","instanceId":charm.instanceId,"distance":2}).is_empty()
			and sim.rooms.b.state.phase.notice.has("lakeWeaponId") and not sim.act("a", silver).is_empty()
			and sim.reconnect("b","back").is_empty() and sim.rooms.back.state.phase.notice.has("lakeWeaponId"),
			"女神待选择时旁观者不能代选，回座仍有选择权")
		if answered:
			var packet := sim.request("back", silver)
			check.call(sim.host.receive("back", packet).is_empty(), "银色武器提交")
			var paid := sim.host.snapshot()
			sim.host.receive("back", packet)
			check.call(sim.host.snapshot() == paid and not sim.act("back", silver).is_empty(), "重传不能重复增加武器攻击")
		sim.host.disconnect_peer("back")
		sim.advance(Sim.Host.GRACE_MS)
		var state := sim.host.snapshot()
		var player: Dictionary = state.players[B]
		var hp := 20 if answered else 23
		check.call(state.activePlayerId == A and player.maxHp == hp and player.hp == hp and player.gold == 50
			and player.equipment[0].get("lakeAttackBonus", 0) == int(answered) and sim.replay_matches(),
			"未回答超时默认诚实，已选银色超时只确认，整局可重放")


func _scroll_collector() -> void:
	for committed in [false, true]:
		var sim := Sim.new([120])
		check.call(sim.open(2).is_empty() and sim.act("b", ROLL).is_empty()
			and sim.rooms.b.state.phase.notice.exchangePending, "抵达卷轴收藏家")
		var original: Array = sim.rooms.b.state.players[B].scrolls
		var ids := original.slice(0, 3).map(func(card): return card.instanceId)
		var action := {"type":"exchangeEventScrolls", "instanceIds":ids}
		check.call(not sim.act("a", action).is_empty() and sim.reconnect("b", "back").is_empty()
			and sim.rooms.back.state.phase.notice.exchangePending and sim.rooms.back.state.players[B].scrolls == original,
			"旁观席不能代换，未提交回座保留手牌")
		var peer := "back"
		if committed:
			var packet := sim.request(peer, action)
			check.call(sim.host.receive(peer, packet).is_empty(), "行动席提交三张卷轴")
			var paid := sim.host.snapshot()
			sim.host.receive(peer, packet)
			check.call(sim.host.snapshot() == paid and sim.reconnect(peer, "again").is_empty()
				and sim.rooms.again.state.phase.notice.exchanges == sim.rooms.a.state.phase.notice.exchanges,
				"重发请求和回座后保留同一批置换结果")
			peer = "again"
			check.call(not sim.act(peer, action).is_empty(), "已结算不能再提交置换")
		var hand: Array = sim.host.snapshot().players[B].scrolls
		sim.host.disconnect_peer(peer)
		sim.advance(Sim.Host.GRACE_MS)
		var state := sim.host.snapshot()
		check.call(state.activePlayerId == A and state.players[B].scrolls == hand
			and state.history.filter(func(line): return line.text.contains("卷轴收藏家")).size() == 1
			and sim.replay_matches(), "置换前超时保留原牌，置换后超时保留新牌，均只结算一次且可重放")


func _event_checks() -> void:
	var bet := {"type":"chooseMapEventCheck", "option":"bet"}
	var sim := Sim.new([879])
	check.call(sim.open(2).is_empty() and sim.act("b", ROLL).is_empty()
		and sim.rooms.a.state.phase.notice.checkPending and not sim.act("a", bet).is_empty(),
		"古祠赌局旁观席无法代选")
	check.call(sim.reconnect("b", "back").is_empty() and sim.rooms.back.state.phase.notice.checkPending
		and sim.rooms.back.state.players[B].gold == 50, "尚未选择路线时回座不扣款")
	var packet := sim.request("back", bet)
	check.call(sim.host.receive("back", packet).is_empty() and sim.rooms.a.state.phase.notice.check.passed
		and sim.rooms.a.state.players[B].gold == 110, "两席同步预扣和奖金")
	var paid := sim.host.snapshot()
	var result: Dictionary = sim.rooms.a.state.phase.notice.check
	sim.host.receive("back", packet)
	check.call(sim.host.snapshot() == paid, "重传同一请求不重复下注")
	check.call(sim.reconnect("back", "again").is_empty() and sim.rooms.again.state.phase.notice.check == result,
		"再次回座保留原骰面和收支")
	check.call(not sim.act("again", bet).is_empty() and sim.replay_matches(), "回座后禁止再次下注，整段可重放")
	for sample: Array in [[111, "", "并肩守仓", 50, 16], [879, "", "帮忙补屋顶", 70, 20], [879, "bet", "押注碰运气", 110, 20]]:
		sim = Sim.new([sample[0]])
		sim.open(2)
		sim.act("b", ROLL)
		if not sample[1].is_empty():
			sim.act("b", bet)
		sim.host.disconnect_peer("b")
		sim.advance(Sim.Host.GRACE_MS)
		var state := sim.host.snapshot()
		check.call(state.activePlayerId == A and state.players[B].gold == sample[3] and state.players[B].hp == sample[4]
			and state.history.filter(func(line): return line.text.contains("检定")).size() == 1
			and state.history.any(func(line): return line.text.contains(sample[2])),
			"超时只代选免费路线，已有结果不再掷骰 " + sample[2])


func _coin_rain() -> void:
	var roll := {"type":"rollCoinRain"}
	var sim := Sim.new([24])
	check.call(sim.open(2).is_empty() and sim.act("b", ROLL).is_empty()
		and sim.rooms.a.state.phase.notice.rollPending and not sim.act("a", roll).is_empty(),
		"金钱雨只允许触发者掷骰")
	check.call(sim.reconnect("b", "back").is_empty() and sim.rooms.back.state.phase.notice.rollPending
		and sim.rooms.back.state.players[B].gold == 50, "掷骰前回座仍可操作")
	var packet := sim.request("back", roll)
	check.call(sim.host.receive("back", packet).is_empty() and sim.rooms.a.state.lastEvents[0].type == "coinRainRolled"
		and sim.rooms.a.state.players[B].gold == 300, "各席同步金钱雨的点数和余额")
	var paid := sim.host.snapshot()
	sim.host.receive("back", packet)
	check.call(sim.host.snapshot() == paid and sim.reconnect("back", "again").is_empty()
		and sim.rooms.again.state.phase.notice.goldChange.from == 50 and sim.rooms.again.state.phase.notice.goldChange.to == 300
		and not sim.act("again", roll).is_empty(), "重复请求与再次回座均保留原奖励，不重复收钱")
	for already_paid in [false, true]:
		sim = Sim.new([24])
		sim.open(2)
		sim.act("b", ROLL)
		if already_paid:
			sim.act("b", roll)
		sim.host.disconnect_peer("b")
		sim.advance(Sim.Host.GRACE_MS)
		var state := sim.host.snapshot()
		check.call(state.activePlayerId == A and state.players[B].gold == 300
			and state.history.filter(func(line): return line.text.contains("天降金钱雨")).size() == 1,
			"断线超时只结算一次并交接，断线前已掷骰 %s" % already_paid)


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
				check.call(hand == player.scrolls, "全桌都收到完整起手牌 " + seat)
		check.call(state.nextInstanceId == count * 5 + 1 and state.lastEvents.size() == 2
			and state.lastEvents[0].type == "gameStarted" and state.lastEvents[1].type == "narration", "起手牌不触发逐张领奖")
		check.call(sim.reconnect("b", "returned").is_empty() and sim.rooms.returned.state.players[B].scrolls == state.players[B].scrolls,
			"回座不重复发牌")
		check.call(not sim.act("a", RESTART).is_empty() and sim.host.snapshot().players == state.players, "房主不能重置已开始的联机对局")


func _lobby() -> void:
	var sim := Sim.new()
	var host := sim.host
	var versions := Protocol.versions()
	check.call(versions.content.length() == 64 and versions.protocol == 6, "内容指纹与全员登顶协议版本")
	check.call(not host.create("a", "房主", 5).is_empty() and host.create("a", "房主", 4).is_empty(), "房间只接纳两至四席")
	check.call(not host.start("a").is_empty(), "一人不能开局")
	check.call(host.join("x", "路人", versions).contains("成员") and not sim.rooms.has("x"), "拒绝未经验证的来客")
	check.call(host.join("b", "客人", versions.merged({"protocol":5}, true)).contains("协议") and not sim.rooms.has("b"),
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
	check.call(not host.is_closed() and sim.rooms.b.hostSeat == B and not host.start("a").is_empty(), "房主掉线后保留对局并转交调速")
	sim = Sim.new()
	sim.open(2)
	sim.host.leave("a")
	check.call(not sim.host.is_closed() and sim.rooms.b.state.unavailablePlayerIds == [A], "房主中途离开保留座位")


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
	var restart := sim.request("a", RESTART)
	check.call(not host.receive("a", restart).is_empty() and sim.seeds == [108], "禁止联机中途重开，不消耗随机种子")
	check.call(not host.receive("a", restart).is_empty() and host.snapshot() == first, "重发同一重开请求仍拒绝")
	var delayed := Protocol.request(sim.rooms.b.merged({"gameId":"previous"}, true), ROLL)
	check.call(not host.receive("b", delayed).is_empty() and host.snapshot() == first, "拒绝上一局未送达的请求")
	var actual := sim.request("b", ROLL)
	var conflict := sim.request("b", {"type":"endTurn"})
	check.call(host.receive("b", actual).is_empty(), "当前局相同编号正常执行")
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
	check.call(sim.replay_matches(), "房主回放包括换连接与操作，结果完全一致")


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
		and not sim.act("a", RESTART).is_empty() and sim.replay_matches(), "超时回座后仍禁止重开，超时能重放")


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
	check.call(sim.host.snapshot() == settled, "两人先后超时不重复领取战利品")
	sim.reconnect("c", "c2")
	sim.reconnect("b", "b2")
	check.call(sim.rooms.c2.state.lastEvents.is_empty() and sim.rooms.b2.state.lastEvents.is_empty()
		and sim.rooms.a.state.unavailablePlayerIds.is_empty(), "两人先后回座没有旧战斗和领奖演出")


func _encounter_intents() -> void:
	var sim := _encounter()
	var greet := {"type":"chooseEncounterIntent", "side":"a", "intent":"greet"}
	var before := sim.host.snapshot()
	check.call(not sim.act("a", greet.merged({"intent":"trade"}, true)).is_empty() and sim.host.snapshot() == before,
		"相遇不再接受交易意向")
	var simultaneous := sim.request("b", greet.merged({"side":"b"}, true))
	check.call(sim.act("a", greet).is_empty() and sim.rooms.b.state.phase.encounter.choiceA == {"status":"submitted"}
		and sim.rooms.c.state.phase.encounter.choiceA == {"status":"submitted"}, "相遇意向提交前后都不暴露给对手和旁观者")
	check.call(sim.host.receive("b", simultaneous).is_empty() and sim.host.snapshot().phase.kind == "turnComplete",
		"同一版面双方友好招呼后直接结算原格")
	sim = _encounter()
	sim.act("a", greet)
	check.call(sim.act("b", {"type":"chooseEncounterIntent","side":"b","intent":"battle"}).is_empty()
		and sim.host.snapshot().phase.kind == "battle", "对方可以在招呼后发起战斗")


func _trade_timeout() -> void:
	for counter in [false, true]:
		var sim := _market()
		var gift := Trading.proposal(B, {"gold":3}, {})
		check.call(sim.act("a", gift).is_empty(), "发出单方面赠送")
		if counter:
			check.call(sim.act("b", Trading.proposal(A, {}, {"gold":5}, true)).is_empty(), "收件人还价变为发件人")
		var before := sim.host.snapshot()
		sim.host.disconnect_peer("b")
		sim.advance(Sim.Host.GRACE_MS - 1)
		check.call(sim.host.snapshot().phase == before.phase, "掉线宽限期保留最新报价")
		if counter:
			check.call(not sim.act("a", YES).is_empty(), "等待离线的还价方回座，不提前划转")
		sim.advance(1)
		var done := sim.host.snapshot()
		check.call(done.phase.kind == "awaitingRoll" and done.activePlayerId == A and done.players == before.players
			and done.tradeTargets == [B] and done.message.text.contains("交易取消"), "非行动席超时无论谁发价都取消，保留骰权")
		check.call(sim.reconnect("b", "late").is_empty() and not sim.act("late", YES).is_empty()
			and not sim.act("a", gift).is_empty(), "超时后不能接受旧单或对同一人重复报价")
	var sim := _market()
	var s := sim.host._game._state
	s.activePlayerId = B
	s.turnOrder = [B,A,C]
	s.phase = {"kind":"turnComplete"}
	sim.host._broadcast()
	sim.act("b", Trading.proposal(A, {}, {"gold":5}))
	sim.host.disconnect_peer("b")
	sim.advance(Sim.Host.GRACE_MS)
	var after := sim.host.snapshot()
	check.call(after.activePlayerId == A and after.turn == 2 and after.phase.kind == "awaitingRoll"
		and not after.has("tradeTargets") and after.players[B].gold == 100, "行动席掉线超时取消交易并且只轮转一次")


func _trade() -> void:
	var sim := _market()
	var host := sim.host
	var send := Trading.proposal(B, {"gold":7,"scrollIds":["scroll-1"]}, {"scrollIds":["scroll-2"]})
	var before := host.snapshot()
	for bad in [send.merged({"requestGold":-1}, true), send.merged({"requestScrollInstanceIds":[1]}, true),
			send.merged({"requestEquipmentInstanceIds":"x"}, true), send.merged({"requestBlessingIds":["blessing"]}),
			{"type":"submitTradeOffer","side":"a"}]:
		check.call(not sim.act("a", bad).is_empty() and host.snapshot() == before, "拒绝畸形报价、赐福和旧动作")
	var first := sim.request("a", send)
	check.call(host.receive("a", first).is_empty() and host.snapshot().players == before.players,
		"网络报价只创建待办，跨地图不结算所在格")
	var pending := host.snapshot()
	var published: Dictionary = JSON.parse_string(Protocol.encode(pending.phase).get_string_from_utf8())
	for peer: String in sim.rooms:
		var view: Dictionary = sim.rooms[peer].state
		check.call(view.phase == published and view.players[A].scrolls == before.players[A].scrolls
			and view.players[B].scrolls == before.players[B].scrolls and view.tradeTargets == [B], "各席看到同一份明牌报价 " + peer)
	check.call(host.receive("a", first).is_empty() and host.snapshot() == pending and not sim.act("c", YES).is_empty()
		and not sim.act("b", WITHDRAW).is_empty() and not sim.act("a", YES).is_empty(), "重发不重复占用次数，旁观席、发价方不能代为接受")
	var counter := Trading.proposal(A, {"scrollIds":["scroll-2"]}, {"gold":13,"scrollIds":["scroll-1"]}, true)
	var stale := sim.request("a", WITHDRAW)
	check.call(sim.act("b", counter).is_empty() and not host.receive("a", stale).is_empty(), "旧版本撤回不影响已生效的还价")
	check.call(sim.reconnect("b", "buyer").is_empty() and sim.rooms.buyer.state.phase.trade.want.gold == 13
		and sim.rooms.buyer.state.lastEvents.is_empty() and sim.rooms.buyer.state.phase.trade.counterCount == 1,
		"回座保留最新还价和已用次数，不重播")
	var accept := sim.request("a", YES)
	check.call(host.receive("a", accept).is_empty() and host.receive("a", accept).is_empty(), "成交请求重试安全")
	var done := host.snapshot()
	check.call(done.phase.kind == "awaitingRoll" and done.players[A].gold == 87 and done.players[B].gold == 113
		and done.players[A].scrolls[0].kind == "guard" and done.players[B].scrolls[0].kind == "might"
		and done.players[B].position == 70 and done.players[A].position == 1, "只执行还价一次，不移动任何人")
	var observer: Dictionary = sim.rooms.c.state
	check.call(observer.message.text.contains("力量卷轴") and observer.message.text.contains("护盾卷轴")
		and observer.lastEvents.filter(func(e): return e.type == "scrollTransferred" and e.has("kind")).size() == 2,
		"成交结果和手记对全桌公开")
	check.call(sim.act("a", Trading.proposal(C, {"gold":1}, {})).is_empty() and sim.act("a", WITHDRAW).is_empty()
		and not sim.act("c", YES).is_empty() and host.snapshot().players == done.players, "主动撤回不扣资源，迟到的同意无效")
	# 从真实开局起逐步记录，不以测试手牌替换权威状态，验证重放。
	sim = Sim.new([4])
	sim.open(4)
	var initial := sim.host.snapshot()
	var sender := sim.peer_for(initial.activePlayerId)
	var target: String = initial.turnOrder[1]
	var recipient := sim.peer_for(target)
	check.call(sim.act(sender, Trading.proposal(target, {}, {"gold":3})).is_empty() and sim.act(recipient, NO).is_empty()
		and sim.host.snapshot().players == initial.players and sim.replay_matches(), "拒绝索赠不转移资源，整段可重放")


func _spear_and_armor() -> void:
	var sim := _encounter()
	var game := sim.host._game
	var s := game._state
	for kind in ["luckySpear","softArmor"]:
		Resources.grant_equipment(s, s.players[A], game._data, kind)
	Pve.start_battle(s, s.players[A], "pvp", B, game._data, {"pvpResume":"turnComplete"})
	s.phase.battle.attacker = "a"
	s.rngSeed = 8224
	sim.host._broadcast(true)
	check.call(sim.act("a", {"type":"submitScrollChoice","side":"a","instanceIds":["scroll-1"]}).is_empty()
		and sim.act("b", {"type":"submitScrollChoice","side":"b"}).is_empty(), "房主结算幸运之枪与力量卷轴")
	for peer in ["a", "b", "c"]:
		var view: Dictionary = sim.rooms[peer].state
		var attack: Dictionary = view.lastEvents.filter(func(e): return e.type == "attackRolled").front()
		var guard: Dictionary = view.lastEvents.filter(func(e): return e.type == "defenseRolled").front()
		check.call(attack.dice.size() == 2 and attack.dice[0] == 3 and attack.dice[1] == 3 and attack.pairMultiplier == 2
			and attack.die == 12 and attack.total == 20 and guard.total == 3 and view.phase.battle.hpB == 4, "联机各席看到相同原骰、倍率和扣血 " + peer)
	var hp: int = game._state.phase.battle.hpB
	check.call(sim.reconnect("b", "again").is_empty() and sim.rooms.again.state.lastEvents.is_empty()
		and sim.rooms.again.state.phase.battle.hpB == hp, "回座保留普攻结算，不重复播放幸运之枪")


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
	check.call(sim.host.snapshot().phase.kind == "pvpPenalty" and game.current_actor() == A
		and sim.host.snapshot().players[B].gold == 100 and sim.host.snapshot().players[B].position == 27,
		"败方超时后退五格，在线胜者仍可选择战利品")
	check.call(sim.act("a", {"type":"choosePvpPenalty","choice":"gold"}).is_empty()
		and sim.host.snapshot().phase.kind == "turnComplete" and sim.host.snapshot().players[B].gold == 80,
		"胜者确认后才转移金币")
	sim = _encounter()
	sim.act("a", {"type":"chooseEncounterIntent", "side":"a", "intent":"battle"})
	var other := sim.request("b", {"type":"submitScrollChoice", "side":"b"})
	sim.act("a", {"type":"submitScrollChoice", "side":"a"})
	var revision: int = sim.rooms.b.revision
	var replay := sim.host.replay()
	check.call(sim.host.set_playback_speed("a", true).is_empty() and sim.rooms.b.revision == revision
		and sim.rooms.values().all(func(view: Dictionary): return view.fastPlayback) and sim.host.replay() == replay,
		"选牌期间全房同步倍速，保留行动版本与回放")
	check.call(sim.host.receive("b", other).is_empty() and sim.host.snapshot().phase.battle.round == 2,
		"切速不影响双端按同一版本提交的选牌")
	var stale: Dictionary = JSON.parse_string(other.get_string_from_utf8())
	stale.requestId = sim.rooms.b.nextRequestId
	check.call(not sim.host.receive("b", Protocol.encode(stale)).is_empty() and sim.host.snapshot().phase.battle.choiceB.status == "pending",
		"上一轮从未收到的战斗请求不能代替新一轮选择")


func _pve_rewards() -> void:
	# 二席首掷遇到狡黠的腐沼巫兽。走完真实战斗，回座与回放不依赖写入房主的测试数据。
	for finish in ["claim", "timeout", "skip", "pending"]:
		var sim := Sim.new([312])
		check.call(sim.open(2).is_empty() and sim.act("b", ROLL).is_empty(), "开局进入词条精英战")
		for i in 40:
			if sim.rooms.b.state.phase.kind != "battle": break
			check.call(sim.act("b", {"type":"submitScrollChoice","side":"a","instanceIds":[]}).is_empty(), "正常出手")
		var phase: Dictionary = sim.rooms.b.state.phase
		check.call(phase.kind == "pveReward" and phase == sim.rooms.a.state.phase, "所有席位看到相同的奖励总览")
		if phase.kind != "pveReward": return
		var id: int = phase.notice.revealAfterEventId
		var pick := {"type":"choosePveScroll", "rewardId":id, "option":phase.notice.scrollOptions[1]}
		var skip := {"type":"skipPveScroll", "rewardId":id}
		var claim := {"type":"acknowledgePveReward", "rewardId":id}
		var before: Array = sim.rooms.b.state.players[B].scrolls
		check.call(phase.notice.rewardTier == "affixedElite" and not sim.act("a", pick).is_empty()
			and not sim.act("b", claim).is_empty() and sim.reconnect("b", "back").is_empty()
			and sim.rooms.back.state.phase == phase, "越权和提前继续无效，回座后三张牌和顺序不变")
		if finish != "pending":
			var packet := sim.request("back", skip if finish == "skip" else pick)
			check.call(sim.host.receive("back", packet).is_empty(), "提交卷轴决定")
			var chosen := sim.host.snapshot()
			sim.host.receive("back", packet)
			check.call(not sim.act("back", pick).is_empty() and not sim.act("back", skip).is_empty()
				and chosen == sim.host.snapshot() and sim.reconnect("back", "back2").is_empty()
				and sim.rooms.a.state.phase == sim.rooms.back2.state.phase and sim.rooms.a.state.players[B].scrolls == before
				and sim.rooms.a.state.phase.notice.selectedScroll == ("" if finish == "skip" else pick.option),
				"重复提交和重传不改选择，已选或已跳过结果回座后公开且尚未发牌")
		if finish in ["pending", "timeout"]:
			sim.host.disconnect_peer("back" if finish == "pending" else "back2")
			sim.advance(Sim.Host.GRACE_MS)
		else:
			check.call(sim.act("back2", claim).is_empty() and not sim.act("back2", claim).is_empty(), "整批确认只生效一次")
		var after := sim.host.snapshot()
		var cards: Array = after.players[B].scrolls
		var taken: bool = finish in ["claim","timeout"]
		check.call(cards.size() == before.size() + int(taken) and (not taken or cards.back().kind == pick.option)
			and after.players[B].gold == 110 and after.players[B].equipment.size() == 1
			and after.players[B].stageProgress.foothill.eliteVictories == 1 and sim.replay_matches(),
			"选牌、跳过及断线托管各发一次应得奖励，完整回放一致 " + finish)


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
	var shelf: Array = sim.rooms[owner].state.phase.shop.offers
	check.call(shelf[0].stock.has("kind") and sim.rooms.values().all(func(room): return room.state.phase.shop.offers == shelf),
		"商栈开门时所有席位收到同一份货架，含未售卷轴的牌面和价格")
	var before := sim.host.snapshot()
	check.call(not sim.act(viewer, {"type":"buyShopOffer", "offerId":0}).is_empty()
		and not sim.act(viewer, {"type":"leaveShop"}).is_empty() and sim.host.snapshot() == before,
		"旁观者不能代购或代为离店")
	var buy := sim.request(owner, {"type":"buyShopOffer", "offerId":0})
	sim.host.receive(owner, buy)
	var bought := sim.host.snapshot()
	check.call(sim.host.receive(owner, buy).is_empty() and sim.host.snapshot() == bought, "商店重试不重扣金币或重复发牌")
	sim.act(owner, {"type":"buyShopOffer", "offerId":1})
	var card: Dictionary = bought.players[buyer].scrolls.back()
	var stock: Dictionary = sim.rooms[owner].state.phase.choice.resume.shop.offers[0].stock
	check.call(card.kind == stock.kind and sim.rooms[viewer].state.players[buyer].scrolls.back() == card
		and not sim.rooms[viewer].state.phase.choice.has("resume"), "购入的卷轴公开，只有选购席收到换装后的恢复信息")
	for peer: String in sim.rooms:
		var frame: String = sim.packets[peer].get_string_from_utf8()
		check.call(not frame.contains('"seed"') and not frame.contains('"rngSeed"') and not frame.contains('"nextInstanceId"')
			and not frame.contains('"nextEventId"') and not frame.contains('"secret"') and not frame.contains("account-"),
			"出站帧不带种子、随机游标、身份或秘密日志 " + peer)


func _targeted_scrolls() -> void:
	for kind in ["caltrop", "tripwire", "moonwalk", "extortion", "bodySwap", "duelContract", "plunder", "disarm"]:
		var sim := Sim.new([4])
		sim.open(4)
		var state := sim.host._game._state
		state.activePlayerId = B
		state.players[B].scrolls = [{"instanceId":"cast", "kind":kind}]
		state.players[A].scrolls = [{"instanceId":"secret", "kind":"dragonStrike"}]
		if kind == "plunder":
			state.players[A].scrolls.append({"instanceId":"spare", "kind":"guard"})
		sim.act("b", {"type":"useMapScroll", "instanceId":"cast"})
		var before := sim.host.snapshot()
		var invalid_target := "missing" if kind == "moonwalk" else B
		check.call(before.phase.kind == "scrollTargetChoice"
			and (B in before.phase.choice.candidateIds) == (kind == "moonwalk")
			and not before.lastEvents.any(func(e): return e.type == "scrollTargeted")
			and not sim.act("b", {"type":"chooseScrollTarget", "targetId":invalid_target}).is_empty()
			and sim.host.snapshot() == before, "未选定或目标无效时不播放指向 " + kind)
		check.call(sim.act("b", {"type":"chooseScrollTarget", "targetId":A}).is_empty(), "接受指定目标 " + kind)
		for peer in sim.rooms:
			var events: Array = sim.rooms[peer].state.lastEvents
			var hits := events.filter(func(e): return e.type == "scrollTargeted")
			check.call(hits.size() == 1 and hits[0] == events[0] and hits[0].playerId == B and hits[0].targetId == A
				and hits[0].kind == kind and not hits[0].has("instanceId"), "各席先看到同一组出牌人、目标和卷轴 " + kind)
		if kind == "plunder":
			_check_public_transfer(sim, kind, sim.host.snapshot().players[B].scrolls[0])
		elif kind == "disarm":
			check.call(sim.rooms.c.state.players[A].scrolls == state.players[A].scrolls
				and sim.rooms.c.state.phase.choice.candidateIds.is_empty(), "手牌公开，旁观者拿不到缴械操作清单")


func _pvp_scroll_payment() -> void:
	var sim := Sim.new([4])
	sim.open(4)
	var state := sim.host._game._state
	state.activePlayerId = B
	state.phase = {"kind":"pvpPenalty", "penalty":{"winnerId":B, "loserId":A, "tileIndex":1, "resume":"turnComplete"}}
	var payment := {"instanceId":"payment", "kind":"guard"}
	state.players[A].scrolls = [payment]
	while not Resources.Hand.full(state.players[B], sim.host._game._data):
		Resources.grant_scroll(state, state.players[B], sim.host._game._data, "might")
	sim.host._broadcast()
	check.call(sim.rooms.c.state.players[A].scrolls == state.players[A].scrolls
		and not sim.act("c", {"type":"choosePvpPenalty","choice":"scroll"}).is_empty()
		and not sim.act("a", {"type":"choosePvpPenalty","choice":"scroll"}).is_empty(),
		"败方与旁观者不能代替胜者夺牌")
	check.call(sim.act("b", {"type":"choosePvpPenalty","choice":"scroll"}).is_empty(), "胜者选择随机夺牌")
	_check_public_transfer(sim, "pvpPenalty", payment)
	check.call(sim.rooms.b.state.phase.kind == "handOverflow" and sim.rooms.b.state.phase.choice.cards == [payment]
		and not sim.rooms.c.state.phase.choice.has("cards"), "交付结果公开，满手取舍只交给胜者")


func _check_public_transfer(sim: Sim, source: String, card: Dictionary) -> void:
	var state := sim.host.snapshot()
	var label: String = sim.host._game._data.scrolls[card.kind].name
	for peer: String in sim.rooms:
		var view: Dictionary = sim.rooms[peer].state
		var transfers: Array = view.lastEvents.filter(func(e): return e.type == "scrollTransferred")
		check.call(transfers.size() == 1 and transfers[0].get("publicSource") == source and transfers[0].get("kind") == card.kind
			and transfers[0].fromId == A and transfers[0].toId == B, "全桌只看到本次转移的卷轴和双方 " + source + peer)
		var line: String = view.history.front().text
		check.call(line.contains("「%s」" % label) and line.contains(state.players[A].name) and line.contains(state.players[B].name)
			and view.lastEvents.back().text == line, "旁白与手记保留交牌双方和牌名 " + source + peer)
		check.call(view.players[A].scrolls == state.players[A].scrolls and view.players[B].scrolls == state.players[B].scrolls,
			"交牌双方的手牌即时同步 " + source + peer)
	check.call(sim.reconnect("c", "back").is_empty() and sim.rooms.back.state.lastEvents.is_empty()
		and sim.rooms.back.state.history.front().text.contains("「%s」" % label), "回座可查牌名，不重复播放交牌 " + source)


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
