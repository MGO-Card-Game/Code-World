extends "res://tests/support/rules_case.gd"

const Random = preload("res://scripts/shared/rules/random.gd")
const TradeRules = Game.EngineRules.Trading


func run() -> void:
	_trade()
	_trade_capacity()
	_trade_health()
	_pvp_retreat()
	_duel_at_camp()
	_penalty()
	_loot_timeout()


func _trade() -> void:
	var game := Game.new(108, {}, [A, B, "player3"])
	var s := game._state
	s.activePlayerId = A
	s.players[B].position = 70
	var mine: String = s.players[A].scrolls[0].instanceId
	var theirs: String = s.players[B].scrolls[0].instanceId
	var swap := TradeRules.proposal(B, {"gold":5, "scrollIds":[mine]}, {"scrollIds":[theirs]})
	_reject(game, B, swap, "只有行动席可以发起")
	_reject(game, A, TradeRules.proposal(A, {"gold":1}, {}), "不能给自己报价")
	_reject(game, A, TradeRules.proposal("no-seat", {}, {"gold":1}))
	_reject(game, A, TradeRules.proposal(B, {}, {}), "双方都为空")
	_reject(game, A, TradeRules.proposal(B, {"gold":1}, {"gold":1}), "纯金币等额空转")
	for bad in [-1, 0.5, 10000, "1", true]:
		_reject(game, A, swap.merged({"gold":bad}, true), "交出的金币数不合法")
		_reject(game, A, swap.merged({"requestGold":bad}, true), "索取的金币数不合法")
	for ids in [[theirs], [mine, mine], ["missing"], [1]]:
		_reject(game, A, swap.merged({"scrollInstanceIds":ids}, true), "不得代用他人、重复或不存在的牌")
	for ids in [[mine], [theirs, theirs], ["missing"], [1]]:
		_reject(game, A, swap.merged({"requestScrollInstanceIds":ids}, true), "对方的牌同样逐项校验")
	game.set_online(B, false)
	_reject(game, A, swap, "不能向离线玩家报价")
	game.set_online(B, true)
	s.players[B].scrolls.append({"instanceId":"temp", "kind":"guard", "temporary":true})
	_reject(game, A, TradeRules.proposal(B, {}, {"scrollIds":["temp"]}), "战斗临时牌不能作为索取项")
	s.players[B].scrolls.pop_back()
	for phase in ["battle", "shop", "encounterDecision", "handOverflow", "springRoll"]:
		s.phase = {"kind":phase}
		_reject(game, A, swap, "专属操作期间不能交易 " + phase)
	s.phase = {"kind":"awaitingRoll"}
	check.call(game.submit(A, swap) and game.current_actor() == B and game._state.players == s.players
		and game._state.tradeTargets == [B], "跨地区发送报价时双方资源保持原样")
	_reject(game, A, {"type":"respondTrade", "accept":true}, "发起者不能自行成交")
	_reject(game, B, {"type":"respondTrade", "accept":1}, "必须明确接受或拒绝")
	_reject(game, A, {"type":"rollMovement"}, "有待答报价时不能移动")
	_reject(game, B, TradeRules.proposal("player3", {"gold":2}, {}, true), "还价不能偷偷换人")
	_reject(game, B, TradeRules.proposal(A, {"scrollIds":[theirs]}, {"gold":5, "scrollIds":[mine]}, true), "还价必须变更条件")
	var counter := TradeRules.proposal(A, {"scrollIds":[theirs]}, {"gold":8, "scrollIds":[mine]}, true)
	check.call(game.submit(B, counter) and game.current_actor() == A and game._state.phase.trade.counterCount == 1
		and game._state.players == s.players, "还价换向并保留双方资源")
	check.call(game.submit(A, swap.merged({"type":"counterTrade", "gold":6}, true))
		and game._state.phase.trade.counterCount == 2 and game.current_actor() == B, "发起方仍可再还价一次")
	_reject(game, B, counter, "单笔交易最多还价两次")
	var accept := {"type":"respondTrade", "accept":true}
	check.call(game.submit(B, accept) and game._state.phase.kind == "awaitingRoll" and game._state.activePlayerId == A
		and game._state.players[A].gold == s.players[A].gold - 6 and game._state.players[B].gold == s.players[B].gold + 6
		and game._state.players[A].scrolls.back().instanceId == theirs and game._state.players[B].scrolls.back().instanceId == mine
		and game._state.rngSeed == s.rngSeed, "接受最后一版即成交，回到原行动席且不改变骰权")
	_reject(game, B, accept, "同一报价不能重复结算")
	_reject(game, A, swap, "同一回合不能再次向相同玩家报价")
	_gifts(game)


func _gifts(game: Game) -> void:
	var s := game._state
	s.phase = {"kind":"turnComplete"}
	s.lastMovementRoll = 4
	s.map.tiles[s.players[A].position].type = "treasure"
	var third := "player3"
	var id: String = s.players[A].scrolls[0].instanceId
	var gift := TradeRules.proposal(third, {"gold":3, "scrollIds":[id]}, {})
	var accept := {"type":"respondTrade", "accept":true}
	_reject(game, A, TradeRules.proposal(B, {"gold":1}, {}), "掷骰前后的次数合并计算")
	check.call(game.submit(A, gift) and game.submit(third, accept) and game._state.phase.kind == "turnComplete"
		and game._state.lastMovementRoll == 4 and game._state.players[third].gold == s.players[third].gold + 3
		and game._state.players[third].scrolls.back().instanceId == id and game._state.message.text.contains("赠送")
		and game._state.rngSeed == s.rngSeed, "同回合可赠送给另一人，成交不触发脚下的宝箱")
	check.call(game.submit(A, {"type":"endTurn"}) and not game._state.has("tradeTargets"), "回合交接清空报价额度")
	var request := TradeRules.proposal(A, {}, {"gold":2})
	var next := game.current_actor()
	var balance: int = game._state.players[A].gold
	check.call(game.submit(next, request) and game._state.players[A].gold == balance and game.submit(A, accept)
		and game._state.players[A].gold == balance - 2, "主动索取赠送也必须等实际出资方接受")


func _trade_capacity() -> void:
	var game := Game.new(108)
	var state := game._state
	state.activePlayerId = A
	Resources.grant_equipment(state, state.players[A], r, "sword")
	Resources.grant_equipment(state, state.players[B], r, "militiaSabre")
	var a := {"equipmentIds":[state.players[A].equipment[0].instanceId]}
	var b := {"equipmentIds":[state.players[B].equipment[0].instanceId]}
	_reject(game, A, TradeRules.proposal(B, a, {}), "对方武器槽已满")
	_reject(game, A, TradeRules.proposal(B, {}, b), "自己武器槽已满")
	check.call(game.submit(A, TradeRules.proposal(B, a, b)), "满槽双方可交换同类装备")
	var before: Dictionary = game._state.players.duplicate(true)
	game._state.players[B].equipment[0].enhanceLevel = 1
	before[B].equipment[0].enhanceLevel = 1
	check.call(game.submit(B, {"type":"respondTrade","accept":true}) and game._state.players == before
		and game._state.phase.kind == "awaitingRoll" and game._state.message.text.contains("取消"), "成交时校验装备状态，失效时双方都不扣资源")


func _trade_health() -> void:
	for swap in [false, true]:
		var game := Game.new(108)
		var s := game._state
		s.activePlayerId = A
		var a: Dictionary = s.players[A]
		var b: Dictionary = s.players[B]
		var base: int = a.maxHp
		Resources.grant_equipment(s, a, r, "charm")
		if swap:
			Resources.grant_equipment(s, b, r, "charm")
		b.hp = 7
		var give := {"equipmentIds":[a.equipment[0].instanceId]}
		var want := {"equipmentIds":[b.equipment[0].instanceId]} if swap else {}
		check.call(game.submit(A, TradeRules.proposal(B, give, want)) and game.submit(B, {"type":"respondTrade","accept":true}),
			"赠出或互换生命护符")
		var result: Dictionary = game._state.players
		check.call(result[A].hp == result[A].maxHp and result[A].maxHp == base + (4 if swap else 0)
			and result[B].hp == 7 and result[B].maxHp == base + 4, "成交按最终上限截断生命，同类交换不损血，获赠不回血")


func _pvp_retreat() -> void:
	for winner_side in ["a", "b"]:
		var game := Game.new(108)
		var s := game._state
		s.activePlayerId = A
		var winner: Dictionary = s.players[A if winner_side == "a" else B]
		var loser: Dictionary = s.players[B if winner_side == "a" else A]
		winner.position = 34
		loser.position = 34
		loser.hp = 9
		loser.gold = 100
		winner.blessings = [{"kind":"warTycoon", "instanceId":"win"}]
		var cards: int = winner.scrolls.size()
		loser.blessings = [{"kind":"unyieldingWill", "instanceId":"lose"}]
		s.map.tiles[34].type = "spring"
		var progress: Dictionary = loser.stageProgress.duplicate(true)
		Pve.start_battle(s, s.players[A], "pvp", B, r)
		check.call(Pve.finish_battle(s, s.players[A], s.phase.battle, winner_side, "", r)
			and s.phase.kind == "pvpPenalty" and s.phase.penalty.retreatSteps == 1
			and loser.blessings.front().instanceId == "lose" and winner.blessings.front().instanceId == "win"
			and winner.scrolls.size() == cards
			and loser.position == 33 and winner.position == 34 and loser.hp == 9 and loser.stageProgress == progress
			and s.message.text.contains("后退 1 格"), "相遇战保留双方赐福，败方退到山腰营地即停，不回血、不计圈")
		var moves: Array = s.lastEvents.filter(func(e): return e.type == "playerMoved")
		check.call(moves.size() == 1 and moves[0].playerId == loser.id and moves[0].from == 34
			and moves[0].to == 33 and moves[0].steps == -1, "仅败方播放实际退回的一格")
		check.call(game.submit(winner.id, {"type":"choosePvpPenalty", "choice":"gold"})
			and game._state.players[loser.id].gold == 80 and game._state.players[loser.id].position == 33
			and game._state.phase.kind == ("springRoll" if winner.id == A else "turnComplete"),
			"领取不重复后退，行动席获胜才结算原格泉水")

	# 行动席只有装备和赐福、胜者满血，直接跳过战利品。用实际出牌路径检查胜负结算。
	var game := Game.new(108)
	var s := game._state
	s.activePlayerId = A
	s.players[A].position = 13
	s.players[B].position = 13
	s.map.tiles[13].type = "spring"
	s.map.tiles[8].type = "treasure"
	s.players[A].gold = 4
	s.players[A].equipment = [{"instanceId":"kept-shield","kind":"shield"}]
	s.players[A].scrolls.clear()
	s.players[A].blessings = [{"kind":"dragonScale", "instanceId":"kept"}]
	s.players[B].scrolls = [{"kind":"mutualDestruction", "instanceId":"hit"}]
	Pve.start_battle(s, s.players[A], "pvp", B, r)
	s.phase.battle.attacker = "b"
	check.call(game.submit(A, {"type":"submitScrollChoice", "side":"a"})
		and game.submit(B, {"type":"submitScrollChoice", "side":"b", "instanceIds":["hit"]})
		and game._state.phase.kind == "turnComplete" and game._state.players[A].position == 8
		and game._state.players[A].equipment == s.players[A].equipment
		and game._state.players[A].blessings == s.players[A].blessings and game._state.players[B].blessings.is_empty(),
		"没有战利品时仍后退，装备和赐福保留，跳过原格和后退落点")


func _duel_at_camp() -> void:
	var game := Game.new(108)
	game._state.activePlayerId = A
	game._state.players[A].scrolls = [{"kind":"duelContract", "instanceId":"duel"}]
	game._state.players[B].position = 65
	game._state.players[B].hp = 9
	game._state.players[B].gold = 100
	check.call(game.submit(A, {"type":"useMapScroll", "instanceId":"duel"})
		and game.submit(A, {"type":"chooseScrollTarget", "targetId":B}), "可向峰顶营地中的玩家发起决斗")
	var s := game._state
	check.call(Pve.finish_battle(s, s.players[A], s.phase.battle, "a", "", r)
		and s.phase.kind == "pvpPenalty" and s.phase.penalty.retreatSteps == 0
		and s.players[B].position == 65 and s.players[B].hp == 9 and s.message.text.contains("留在")
		and not s.lastEvents.any(func(e): return e.type == "playerMoved"), "营地战败不移动、不回血，也不产生走格动画")
	check.call(game.submit(A, {"type":"choosePvpPenalty", "choice":"gold"})
		and game._state.players[B].gold == 80 and game._state.players[B].position == 65
		and game._state.phase.kind == "turnComplete", "决斗获胜后照常掠夺金币")


func _penalty() -> void:
	var game := Game.new(108)
	var state := game._state
	state.activePlayerId = A
	state.players[A].position = 10
	state.players[B].position = 21
	state.map.tiles[10].type = "spring"
	Pve.start_battle(state, state.players[A], "pvp", B, r, {"pvpResume":"turnComplete"})
	Pve.finish_battle(state, state.players[A], state.phase.battle, "a", "", r)
	var loot := {"type":"choosePvpPenalty", "choice":"scroll"}
	check.call(game.current_actor() == A and game.waiting_for(A) and not game.waiting_for(B), "只有胜方等待选择战利品")
	_reject(game, B, {"type":"choosePvpPenalty", "choice":"gold"}, "败者无权选择")
	_reject(game, A, loot.merged({"instanceId":state.players[B].scrolls[0].instanceId}), "胜者不能指定卷轴")
	_reject(game, A, {"type":"choosePvpPenalty", "choice":"hp"}, "胜者满血不转移生命")
	state.rngSeed = 12345
	var cursor := {"rngSeed":state.rngSeed}
	var index := Random.index(cursor, state.players[B].scrolls.size())
	var card: Dictionary = state.players[B].scrolls[index]
	check.call(index > 0 and game.submit(A, loot) and game._state.phase.kind == "turnComplete"
		and game._state.rngSeed == cursor.rngSeed and card in game._state.players[A].scrolls and card not in game._state.players[B].scrolls,
		"胜者确认后仅抽一次，转移原卷轴实例，决斗契约不触发所在格")
	check.call(game._state.players[A].position == 10 and game._state.players[B].position == 16,
		"异地决斗从败方自己的位置后退五格")
	_reject(game, A, {"type":"choosePvpPenalty", "choice":"gold"}, "同一场战利品只能领取一次")

	for sample in [[10, 10, 5], [15, 6, 5], [16, 10, 4], [19, 10, 1], [10, 3, 2], [10, 1, 0]]:
		game = Game.new(108)
		state = game._state
		state.activePlayerId = A
		state.players[A].hp = sample[0]
		state.players[B].hp = sample[1]
		state.players[B].gold = 104
		state.players[B].scrolls = [{"kind":"guard","instanceId":"temp","temporary":true}]
		Pve.start_battle(state, state.players[A], "pvp", B, r, {"pvpResume":"turnComplete"})
		state.phase.battle.hpA = 1
		state.phase.battle.hpB = 0
		Pve.finish_battle(state, state.players[A], state.phase.battle, "a", "", r)
		check.call(game.view_for(A).pvpPenaltyAmounts == {"gold":20, "hp":sample[2], "scroll":0},
			"按战前生命显示可汲取量，金币向下取整，清除临时牌 " + str(sample))
		_reject(game, A, loot, "无常驻手牌不能夺取")
		var drain := {"type":"choosePvpPenalty","choice":"hp"}
		if sample[2] == 0:
			_reject(game, A, drain, "败方保留最后 1 点生命")
		else:
			check.call(game.submit(A, drain) and game._state.players[A].hp == sample[0] + sample[2]
				and game._state.players[B].hp == sample[1] - sample[2] and game._state.rngSeed == state.rngSeed,
				"只转移实际恢复量，双方生命守恒且不消耗随机数 " + str(sample))


func _loot_timeout() -> void:
	for reward in ["gold", "hp", "scroll"]:
		var game := Game.new(108)
		var s := game._state
		s.activePlayerId = A
		var loser: Dictionary = s.players[A]
		var winner: Dictionary = s.players[B]
		loser.gold = 50 if reward == "gold" else 0
		winner.hp = winner.maxHp if reward == "scroll" else 10
		loser.scrolls = [{"kind":"guard", "instanceId":"prize"}]
		Pve.start_battle(s, loser, "pvp", B, r)
		Pve.finish_battle(s, loser, s.phase.battle, "b", "", r)
		game.set_online(B, false)
		check.call(game.handle_disconnect_timeout(B) and game._state.phase.kind == "turnComplete"
			and game.current_actor() == A, "胜者超时后交还行动席 " + reward)
		var after: Dictionary = game._state.players[B]
		check.call(after.gold == winner.gold + (10 if reward == "gold" else 0)
			and after.hp == winner.hp + (5 if reward == "hp" else 0)
			and (loser.scrolls[0] in after.scrolls) == (reward == "scroll")
			and not game.handle_disconnect_timeout(B), "超时按金币、生命、卷轴顺序只领取一项 " + reward)
