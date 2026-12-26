extends "res://tests/support/rules_case.gd"

const Sim = preload("res://tests/support/room_simulation.gd")
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")
const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const END := {"type":"endTurn"}
const ACK := {"type":"acknowledgeMapEvent"}
const SALE := {"type":"sellScrolls", "instanceIds":["old-0", "old-1", "old-2", "old-3"]}


func run() -> void:
	_draw()
	_requisition()
	_batch()
	_movement()
	_war_tycoon()
	_battle()
	_boss_hand()
	_casino()
	_penalty()
	_sales()
	_trades()
	_room()


func _fill(player: Dictionary, n: int, prefix := "old") -> void:
	player.scrolls.clear()
	for i in n:
		player.scrolls.append({"instanceId":"%s-%d" % [prefix, i], "kind":"guard"})


func _discard(ids: Variant) -> Dictionary:
	return {"type":"chooseHandDiscard", "instanceIds":ids}


func _draw() -> void:
	for count in [19, 20]:
		var game := Game.new(108)
		var s := game._state
		s.activePlayerId = B
		s.phase = {"kind":"turnComplete"}
		var hero: Dictionary = s.players[A]
		hero.hasCompletedTurn = true
		_fill(hero, count)
		check.call(game.submit(B, END) and Hand.count(game._state.players[A]) == 20, "补牌最多直接入手 20 张")
		if count == 19:
			check.call(game._state.phase.kind == "awaitingRoll" and not game._state.has("pendingHands"), "刚好第 20 张直接入手")
		else:
			check.call(game._state.phase.kind == "handOverflow" and game.current_actor() == A, "满手补牌归下个行动席")
			game.set_online(A, false)
			check.call(game.handle_disconnect_timeout(A) and game._state.players[A].scrolls == hero.scrolls
				and game._state.activePlayerId == B and game._state.turn == s.turn + 2, "满手掉线保留旧牌，轮到下一席")


func _event_game(kind: String) -> Game:
	var rules := r.duplicate(true)
	rules.pools.regions.foothill.events = [[kind, 1]]
	var game := Game.new(108, {}, [A, B, "player3", "player4"], rules)
	var s := game._state
	s.activePlayerId = A
	s.players[A].forcedMovementRoll = 2
	s.map.tiles[3].type = "event"
	_fill(s.players[A], 19)
	for id in [B, "player3", "player4"]:
		s.players[id].scrolls = [{"kind":"anywhereDoor", "instanceId":id + "-gift"}]
	return game


func _requisition() -> void:
	var watching := _event_game("requisition")
	watching._state.finishOrder = [B]
	watching._state.players[B].stageProgress.summit.bossDefeated = true
	var champion: Dictionary = watching._state.players[B].duplicate(true)
	check.call(watching.submit(A, {"type":"rollMovement"}) and watching._state.players[B] == champion
		and watching._state.phase.notice.publicTransfers.size() == 2, "拿来主义跳过已登顶席，其他对手各交一张")
	var game := _event_game("requisition")
	var players: Dictionary = game._state.players
	players[A].scrolls.clear()
	players[B].scrolls.append({"kind":"guard", "instanceId":"spare"})
	players.player3.scrolls.clear()
	players.player4.scrolls[0].kind = "might"
	check.call(game.submit(A, {"type":"rollMovement"}), "拿来主义跳过空手玩家")
	var taken: Dictionary = game._state.phase.notice
	var public_cards: Array = taken.get("publicTransfers", [])
	check.call(public_cards.size() == 2 and game._state.players[B].scrolls.size() == 1
		and game._state.players[A].scrolls.size() == 2, "每名有牌的对手只交出一张")
	for viewer: String in players:
		var view := game.view_for(viewer)
		check.call(view.phase.notice.publicTransfers == public_cards, "所有席位看到同一份公开牌面 " + viewer)
		for transfer: Dictionary in public_cards:
			var donor: Dictionary = players[transfer.fromId]
			var label := Catalog.scroll_name(transfer.kind)
			check.call(transfer.size() == 2 and transfer.fromId in [B, "player4"]
				and view.history.any(func(line): return line.text.contains(donor.name) and line.text.contains("「%s」" % label)),
				"手记标明拿走的牌和来源，公开清单不含实例编号 " + viewer)
		if viewer != B:
			check.call(view.players[B].scrolls == game._state.players[B].scrolls, "未被拿走的牌仍可在档案查看")
	check.call(game.submit(A, ACK) and game.view_for("player3").history.any(func(line): return line.text.contains("「力量卷轴」")),
		"确认后未交牌的旁观席仍能查到公开结果")


func _batch() -> void:
	var game := _event_game("requisition")
	check.call(game.submit(A, {"type":"rollMovement"}) and game._state.phase.kind == "mapEventNotice"
		and game.view_for(A).phase.get("handPending", false) and not game.view_for(B).has("pendingHands")
		and not game.view_for(B).phase.has("handPending") and game.view_for(B).phase.notice.publicTransfers.size() == 3,
		"19 + 3 先公开三张征用结果，待选牌仅主机保存")
	_reject(game, A, _discard(["old-0", "old-1"]))
	check.call(game.submit(A, ACK) and game._state.phase.kind == "handOverflow", "确认后一次取舍整批新牌")
	if game._state.phase.kind != "handOverflow": return
	var s := game._state
	var cards: Array = s.phase.choice.cards
	check.call(cards.size() == 3 and s.players[A].scrolls.size() == 19 and not s.has("pendingHands")
		and game.view_for(B).phase.choice == {"playerId":A} and not game.view_for(A).phase.choice.has("resume"),
		"19 张原牌、3 张新牌分开，观察席只知道谁在整理")
	if cards.size() != 3: return
	var ids := [cards[0].instanceId, "old-2"]
	_reject(game, B, _discard(ids))
	_reject(game, A, END)
	for bad in [null, "", [], ["old-0"], ["old-0", "old-0"], [42, "old-0"], ["old-0", "foreign"]]:
		_reject(game, A, _discard(bad))
	check.call(game.submit(A, _discard(ids)) and game._state.phase.kind == "turnComplete"
		and game._state.players[A].scrolls.size() == 20 and game._state.players[A].scrolls.slice(18) == cards.slice(1)
		and game._state.players[A].gold == s.players[A].gold and game._state.rngSeed == s.rngSeed
		and not game._state.lastEvents.any(func(e): return e.type == "scrollConsumed"), "混弃新旧牌，按顺序保留，既不施放也不折金")
	_reject(game, A, _discard(ids))
	for after_ack in [false, true]:
		game = _event_game("requisition")
		game.submit(A, {"type":"rollMovement"})
		if after_ack: game.submit(A, ACK)
		game.set_online(A, false)
		check.call(game.handle_disconnect_timeout(A) and game._state.players[A].scrolls == s.players[A].scrolls + [cards[0]]
			and not game._state.has("pendingHands") and game._state.activePlayerId != A, "事件确认前后掉线均按顺序收下可装入的首张")


func _movement() -> void:
	var game := _event_game("campfire")
	game._state.players[A].scrolls.append({"instanceId":"walk", "kind":"somersault"})
	check.call(game.submit(A, {"type":"useMapScroll", "instanceId":"walk"}) and game.submit(A, ACK)
		and game._state.phase.kind == "handOverflow" and game._state.phase.choice.cards.size() == 2,
		"先消耗移动卷轴，再处理两张篝火奖励")
	check.call(game.submit(A, _discard(["old-1", "old-3"])) and game._state.players[A].scrolls.size() == 19
		and game._state.phase.kind == "awaitingRoll" and game._state.players[A].forcedMovementRoll == 2
		and not game._state.has("resumeRollAfterScroll"), "可额外丢弃多张，恢复未掷的移动骰")


func _war_tycoon() -> void:
	var game := Game.new(108)
	var s := game._state
	s.activePlayerId = A
	var hero: Dictionary = s.players[A]
	var other: Dictionary = s.players[B]
	hero.blessings = [{"kind":"warTycoon", "instanceId":"tycoon"}]
	_fill(hero, 24)
	_fill(other, 20, "other")
	check.call(Hand.limit(hero, r) == 25 and not Hand.full(hero, r) and Hand.limit(other, r) == 20 and Hand.full(other, r),
		"战争财阀只为持有者增加 5 张常驻手牌容量")
	var trade := Game.EngineRules.Trading
	var none := {"gold":0, "scrolls":[], "equipment":[]}
	var give := none.merged({"scrolls":[hero.scrolls[0]]}, true)
	var take := none.merged({"scrolls":[other.scrolls[0]]}, true)
	check.call(trade.offer_error(hero, other, none, take, r).is_empty()
		and trade.offer_error(hero, other, give, none, r).contains("20 张"), "两席交易分别检查接收方上限")
	Resources.grant_scroll(s, hero, r, "guard")
	check.call(Hand.count(hero) == 25 and Hand.full(hero, r) and not s.has("pendingHands")
		and trade.offer_error(other, hero, take, none, r).contains("25 张"), "第 25 张直接入手，满手交易不能再增加")
	s.phase = {"kind":"blessingChoice", "choice":{"source":"tile", "tileLabel":"圣坛", "winnerId":A,
		"offered":{"kind":"midasTouch", "instanceId":"midas"}}}
	var replace := {"type":"chooseBlessing", "replace":true, "replaceInstanceId":"tycoon"}
	var timeout := Game.new(108)
	timeout._state = s.duplicate(true)
	check.call(game.submit(A, replace) and game._state.phase.kind == "handOverflow"
		and game._state.phase.choice.limitReduced and game._state.phase.choice.cards.size() == 5
		and not game.view_for(B).phase.choice.has("cards") and Hand.limit(game._state.players[A], r) == 20,
		"换下战争财阀，超出的五张牌暂存，原玩家可取舍整手牌")
	_reject(game, A, _discard(["old-0","old-1","old-2","old-3"]), "换下扩容赐福后少弃一张不能确认")
	check.call(game.submit(A, _discard(["old-0","old-1","old-2","old-3","old-20"]))
		and game._state.phase.kind == "turnComplete" and Hand.count(game._state.players[A]) == 20
		and game._state.players[A].scrolls[0].instanceId == "old-4" and game._state.players[A].scrolls.back() == hero.scrolls.back(),
		"允许从原手牌和超出的卷轴中任选，保留其余实例与顺序")
	check.call(timeout.submit(A, replace), "准备换下赐福后断线")
	timeout.set_online(A, false)
	check.call(timeout.handle_disconnect_timeout(A) and timeout._state.players[A].scrolls == hero.scrolls.slice(0, 20)
		and timeout._state.activePlayerId == B, "换下赐福后整理超时，保留原顺序的前 20 张并交接回合")


func _battle() -> void:
	var game := Game.new(108)
	var s := game._state
	s.activePlayerId = A
	var hero: Dictionary = s.players[A]
	_fill(hero, 24)
	hero.blessings = [{"kind":"warTycoon"}]
	hero.baseAttack = 100
	for kind: String in ["throneBreaker", "shield", "stormstepBoots", "blackSunShard", "fateCrown"]:
		Pve.Resources.grant_equipment(s, hero, r, kind)
	hero.equipment[0].inscription = "might"
	check.call(Pve.start_battle(s, hero, "pve", "razorbackAlpha", r, {"stageId":"foothill"})
		and hero.scrolls.size() > 25 and Hand.count(hero) == 24 and not Hand.full(hero, r), "装备牌与铭刻牌不占常驻牌容量")
	s.phase.battle.attacker = "a"
	s.phase.battle.hpB = 1
	check.call(game.submit(A, {"type":"submitScrollChoice", "side":"a", "instanceIds":[]})
		and game._state.phase.kind == "pveReward" and game._state.players[A].scrolls.size() == 24,
		"精英战后移除临时牌，先展示完整战利品")
	var notice: Dictionary = game._state.phase.notice
	var id: int = notice.revealAfterEventId
	check.call(game.submit(A, {"type":"choosePveEquipment", "rewardId":id})
		and game.submit(A, {"type":"choosePveScroll", "rewardId":id, "option":notice.scrollOptions[1]})
		and game.submit(A, {"type":"acknowledgePveReward", "rewardId":id}) and game._state.phase.kind == "handOverflow"
		and game._state.phase.choice.cards.map(func(card): return card.kind) == [notice.scrollOptions[1], notice.rewards.back().kind],
		"装备取舍后按选牌、战争财阀的顺序同批整理")
	check.call(game.submit(A, _discard(["old-0"])) and game._state.phase.kind == "turnComplete"
		and game._state.players[A].scrolls.size() == 25, "战利品取舍后继续回合")


func _boss_hand() -> void:
	for region: Dictionary in r.map.regions:
		var game := Game.new(108)
		var s := game._state
		s.activePlayerId = A
		var hero: Dictionary = s.players[A]
		var final: bool = region.id == "summit"
		_fill(hero, 25 if final else 24)
		hero.blessings = [{"kind":"warTycoon","instanceId":"bonus"}]
		hero.baseAttack = 100
		hero.position = region.gateIndex
		Pve.start_battle(s, hero, "boss", region.bossEnemyId, r, {"stageId":region.id})
		s.phase.battle.attacker = "a"
		s.phase.battle.hpB = 1
		check.call(game.submit(A, {"type":"submitScrollChoice", "side":"a", "instanceIds":[]}), "战争财阀首领战胜利")
		if final:
			check.call(game._state.phase.kind == "awaitingRoll" and game._state.finishOrder == [A] and game.current_actor() == B
				and game._state.players[A].finishRewards[0].source == "blessing" and not game._state.has("pendingHands")
				and Hand.count(game._state.players[A]) == 25, "巨龙终局满手仍结算赐福奖励，不触发弃牌也不突破上限")
		else:
			var notice: Dictionary = game._state.phase.notice
			check.call(game._state.phase.kind == "pveReward" and notice.rewards.size() == 3
				and game.submit(A, {"type":"choosePveScroll", "rewardId":notice.revealAfterEventId, "option":notice.scrollOptions[2]})
				and game.submit(A, {"type":"acknowledgePveReward", "rewardId":notice.revealAfterEventId}) and game._state.phase.kind == "handOverflow"
				and game._state.phase.choice.cards.size() == 2 and game.submit(A, _discard(["old-0"]))
				and game._state.phase.kind == "statGrowthChoice", "首领战利品和战争财阀一起取舍，之后继续成长")


func _casino() -> void:
	var rules := r.duplicate(true)
	rules.casino.outcomes = [["scroll", 1]]
	var game := Game.new(108, {}, [A, B], rules)
	var s := game._state
	s.activePlayerId = A
	s.phase = {"kind":"casino", "casino":{"playerId":A, "tileIndex":1, "spins":0}}
	s.players[A].gold = 500
	_fill(s.players[A], 20)
	check.call(game.submit(A, {"type":"spinCasino"}) and game._state.phase.kind == "casino"
		and game.view_for(A).phase.get("handPending", false), "转盘先展示已支付的结果")
	var paid: int = game._state.players[A].gold
	check.call(game.submit(A, {"type":"acknowledgeCasinoResult"}) and game.submit(A, _discard(["old-0"]))
		and game._state.phase.kind == "casino" and game._state.phase.casino.spins == 1
		and game._state.players[A].gold == paid and not game._state.phase.casino.has("result"), "取舍后返回原转盘，保留次数，不重复扣费")


func _penalty() -> void:
	for scenario in ["loserMoved", "winnerOffline", "winnerMoved"]:
		var game := Game.new(108)
		var s := game._state
		var mover := B if scenario == "winnerMoved" else A
		s.activePlayerId = mover
		s.map.tiles[2].type = "spring"
		s.players[A].position = 2
		s.players[B].position = 2
		_fill(s.players[B], 20)
		s.players[A].scrolls = [s.players[A].scrolls.front()]
		Pve.start_battle(s, s.players[mover], "pvp", A if mover == B else B, r)
		Pve.finish_battle(s, s.players[mover], s.phase.battle, "a" if mover == B else "b", "", r)
		var gift: Dictionary = s.players[A].scrolls.front()
		check.call(game.submit(B, {"type":"choosePvpPenalty", "choice":"scroll"})
			and game.current_actor() == B and game._state.phase.kind == "handOverflow"
			and gift not in game._state.players[A].scrolls, "胜者夺牌后先整理手牌")
		_reject(game, A, _discard(["old-2"]))
		if scenario == "winnerOffline":
			game.set_online(B, false)
			check.call(game.handle_disconnect_timeout(B) and game._state.players[B].scrolls == s.players[B].scrolls, "胜者掉线，保留原手牌")
		else:
			check.call(game.submit(B, _discard(["old-2"])) and gift in game._state.players[B].scrolls, "胜者保留原实例")
		if mover == B:
			check.call(game.current_actor() == B and game._state.phase.kind == "springRoll"
				and game.submit(B, {"type":"rollSpring"}) and game._state.phase.kind == "turnComplete",
				"行动席获胜，整理手牌后原格泉水仅结算一次")
		else:
			check.call(game.current_actor() == A and game._state.phase.kind == "turnComplete"
				and game._state.players[A].position == 1, "胜者整理完毕，行动席已退至营地，不再结算原格泉水")


func _stock(game: Game, place: String) -> void:
	var s := game._state
	s.activePlayerId = A
	var hero: Dictionary = s.players[A]
	hero.gold = 450
	hero.blessings = [{"kind":"midasTouch"}]
	_fill(hero, 20)
	for i in 4:
		hero.scrolls[i].kind = ["might", "breachDrum", "headhuntOrder", "anywhereDoor"][i]
	var tile: Dictionary = s.map.tiles.filter(func(t): return t.type == place).front()
	hero.position = tile.id
	Tiles.resolve_tile(s, tile, false, game._data)


func _sales() -> void:
	var prices := [5, 15, 25, 40]
	for place in ["shop", "start", "gate"]:
		var game := Game.new(108)
		_stock(game, place)
		var s := game._state
		var hero: Dictionary = s.players[A]
		for i in prices.size():
			check.call(Hand.sale_price(hero.scrolls[i], game._data) == prices[i],
				place + " 卷轴回收单价 " + hero.scrolls[i].kind)
		var buy := {"type":"buyShopOffer", "offerId":0} if place == "shop" else {"type":"buyShopItem", "item":"scroll"}
		_reject(game, A, buy)
		_reject(game, B, SALE.merged({"accept":true}))
		_reject(game, A, SALE)
		_reject(game, A, SALE.merged({"accept":false}))
		_reject(game, A, SALE.merged({"accept":1}))
		hero.scrolls.append({"kind":"might", "instanceId":"temp", "temporary":true})
		for bad in [null, [], "old-0", ["old-1", "old-1"], ["old-2"], ["old-3"], ["temp"], ["old-0", "forged"]]:
			_reject(game, A, {"type":"sellScrolls", "instanceIds":bad})
		hero.scrolls.pop_back()
		check.call(game.submit(A, SALE.merged({"accept":true})) and game._state.players[A].gold == 535
			and game._state.players[A].scrolls == hero.scrolls.slice(4) and game._state.rngSeed == s.rngSeed
			and game._state.phase == s.phase and game._state.lastEvents.filter(func(e): return e.type == "goldChanged").size() == 1,
			place + " 原地一次性回收四档卷轴，固定 +85，无赐福、浮动或重抽")
		_reject(game, A, SALE.merged({"accept":true}))
		check.call(game.submit(A, {"type":"sellScrolls", "instanceIds":["old-5", "old-8"]})
			and game._state.players[A].gold == 545 and game._state.players[A].scrolls[1].instanceId == "old-6",
			"同名牌按实例出售，普通牌无需二次确认")
		check.call(game.submit(A, buy) and Hand.count(game._state.players[A]) == 15, "卖牌腾位后正常购买")
	var outside := Game.new(108)
	_stock(outside, "start")
	outside._state.phase = {"kind":"awaitingRoll"}
	_reject(outside, A, SALE.merged({"accept":true}))
	outside._state.phase = {"kind":"turnComplete"}
	outside._state.players[A].position = 2
	outside._state.map.tiles[2].type = "spring"
	_reject(outside, A, SALE.merged({"accept":true}))


func _trades() -> void:
	var game := _event_game("campfire")
	var s := game._state
	_fill(s.players[A], 20)
	_fill(s.players[B], 20, "other")
	var a := {"scrollIds":["old-0"]}
	var b := {"scrollIds":["other-1"]}
	_reject(game, A, Game.EngineRules.Trading.proposal(B, {}, b), "不能索取会使自己超限的牌")
	_reject(game, A, Game.EngineRules.Trading.proposal(B, a, {}), "不能向已满手的玩家送牌")
	var offer := Game.EngineRules.Trading.proposal(B, a, b)
	check.call(game.submit(A, offer) and game.submit(B, {"type":"respondTrade","accept":true})
		and game._state.phase.kind == "awaitingRoll", "满手等量交换，保留行动骰")
	check.call(game.submit(A, {"type":"rollMovement"}) and game._state.phase.kind == "mapEventNotice"
		and game.submit(A, ACK) and game._state.phase.kind == "handOverflow", "交易后移动才能触发篝火发牌")
	if game._state.phase.kind != "handOverflow": return
	var gifts: Array = game._state.phase.choice.cards.map(func(card): return card.instanceId)
	check.call(gifts.size() == 2 and game.submit(A, _discard(gifts)) and game._state.players[A].scrolls.size() == 20
		and game._state.players[A].scrolls.back().instanceId == "other-1" and game._state.players[B].scrolls.back().instanceId == "old-0",
		"紧接交易的落点只把篝火奖励计为新牌，放弃新牌不会丢掉已成交的卷轴")


func _room() -> void:
	var sim := Sim.new()
	check.call(sim.open(3).is_empty(), "建三人房测试收牌与出售")
	var game := sim.host._game
	var s := game._state
	s.activePlayerId = A
	s.turnOrder = [A, B, "player3"]
	s.players[B].hasCompletedTurn = true
	_fill(s.players[B], 20)
	s.phase = {"kind":"turnComplete"}
	sim.host._broadcast()
	check.call(sim.act("a", END).is_empty() and sim.rooms.b.state.phase.kind == "handOverflow"
		and sim.rooms.c.state.phase.choice == {"playerId":B}, "房间广播不发送新牌或后继阶段给旁观者")
	if game._state.phase.kind != "handOverflow": return
	var arrivals: Array = sim.rooms.b.state.phase.choice.cards
	var decline := _discard([arrivals[0].instanceId])
	check.call(not sim.act("c", decline).is_empty() and sim.reconnect("b", "back").is_empty()
		and sim.rooms.back.state.phase.choice.cards == arrivals and sim.act("back", decline).is_empty()
		and sim.rooms.back.state.players[B].scrolls == s.players[B].scrolls, "断线回座看到同一批新牌，可以完整放弃")
	_stock(game, "shop")
	sim.host._broadcast()
	var request := sim.request("a", SALE.merged({"accept":true}))
	check.call(sim.host.receive("a", request).is_empty() and sim.rooms.a.state.players[A].gold == 535, "联机批量出售")
	var snapshot := game.snapshot()
	sim.host.receive("a", request)
	check.call(game.snapshot() == snapshot and sim.rooms.c.state.players[A].scrolls.size() == 16
		and not JSON.stringify(sim.rooms.c.state).contains("anywhereDoor")
		and not JSON.stringify(sim.rooms.c.state.lastEvents).contains("old-") and sim.rooms.c.state.players[A].gold == 535,
		"重发只入账一次，旁观席仅见张数与金币")
