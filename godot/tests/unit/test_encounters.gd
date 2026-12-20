extends "res://tests/support/rules_case.gd"


func run() -> void:
	_trade()
	_pvp_retreat()
	_penalty()


func _trade() -> void:
	var game := Game.new(108)
	var state := game._state
	state.phase = {"kind":"tradeOffer", "trade":{"aPlayerId":A, "bPlayerId":B, "tileIndex":1,
		"offerA":{"status":"pending"}, "offerB":{"status":"pending"}}}
	var item: String = state.players[A].scrolls[0].instanceId
	var offer := {"type":"submitTradeOffer", "side":"a", "gold":1, "scrollInstanceIds":[item], "equipmentInstanceIds":[]}
	_reject(game, B, offer, "禁止代报价")
	_reject(game, A, offer.merged({"scrollInstanceIds":[item, item]}, true), "禁止重复报价同一卷轴")
	_reject(game, A, offer.merged({"gold":-1}, true), "禁止负数报价")
	Resources.grant_equipment(state, state.players[A], r, "sword")
	Resources.grant_equipment(state, state.players[B], r, "militiaSabre")
	var other := {"type":"submitTradeOffer", "side":"b", "gold":0, "scrollInstanceIds":[],
		"equipmentInstanceIds":[state.players[B].equipment[0].instanceId]}
	check.call(game.submit(A, offer) and game.submit(B, other) and game._state.phase.trade.has("error")
		and game._state.phase.trade.offerA.status == "pending" and game._state.phase.trade.offerB.status == "pending"
		and game._state.players == state.players, "满槽交易要求重新报价且双方资产不变")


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
		winner.blessings = [{"kind":"giantStrength", "instanceId":"win"}]
		loser.blessings = [{"kind":"unyieldingWill", "instanceId":"lose"}]
		s.map.tiles[34].type = "spring"
		s.map.tiles[61].type = "battle"
		var progress: Dictionary = loser.stageProgress.duplicate(true)
		Pve.start_battle(s, s.players[A], "pvp", B, r)
		check.call(Pve.finish_battle(s, s.players[A], s.phase.battle, winner_side, "", r)
			and s.phase.kind == "pvpPenalty" and s.phase.penalty.retreatSteps == 5
			and loser.blessings.front().instanceId == "lose" and winner.blessings.front().instanceId == "win"
			and loser.position == 61 and winner.position == 34 and loser.hp == 9 and loser.stageProgress == progress,
			"相遇战保留双方赐福，败方在山腰环内后退五格，经过营地与关门不回血、不计圈")
		var moves: Array = s.lastEvents.filter(func(e): return e.type == "playerMoved")
		check.call(moves.size() == 1 and moves[0].playerId == loser.id and moves[0].from == 34
			and moves[0].to == 61 and moves[0].steps == -5, "仅败方播放一次逆向走格")
		check.call(game.submit(loser.id, {"type":"choosePvpPenalty", "choice":"gold"})
			and game._state.players[loser.id].gold == 80 and game._state.players[loser.id].position == 61
			and game._state.phase.kind == ("springRoll" if winner.id == A else "turnComplete"),
			"交付不重复后退，行动席获胜才结算原格泉水，后退落点不触发战斗")

	# 行动席无资源可交、胜者满血，直接跳过交付。用实际出牌路径检查胜负结算。
	var game := Game.new(108)
	var s := game._state
	s.activePlayerId = A
	s.players[A].position = 13
	s.players[B].position = 13
	s.map.tiles[13].type = "spring"
	s.map.tiles[8].type = "treasure"
	s.players[A].gold = 0
	s.players[A].scrolls.clear()
	s.players[A].blessings = [{"kind":"dragonScale", "instanceId":"kept"}]
	s.players[B].scrolls = [{"kind":"mutualDestruction", "instanceId":"hit"}]
	Pve.start_battle(s, s.players[A], "pvp", B, r)
	s.phase.battle.attacker = "b"
	check.call(game.submit(A, {"type":"submitScrollChoice", "side":"a"})
		and game.submit(B, {"type":"submitScrollChoice", "side":"b", "instanceIds":["hit"]})
		and game._state.phase.kind == "turnComplete" and game._state.players[A].position == 8
		and game._state.players[A].blessings == s.players[A].blessings and game._state.players[B].blessings.is_empty(),
		"无法支付时仍要后退，胜者有空槽也不夺赐福，跳过原格和后退落点")


func _penalty() -> void:
	var game := Game.new(108)
	var state := game._state
	state.activePlayerId = A
	state.players[A].position = 10
	state.players[B].position = 21
	state.map.tiles[10].type = "spring"
	Pve.start_battle(state, state.players[A], "pvp", B, r, {"pvpResume":"turnComplete"})
	Pve.finish_battle(state, state.players[A], state.phase.battle, "a", "", r)
	var pay := {"type":"choosePvpPenalty", "choice":"resource", "resourceType":"scroll"}
	_reject(game, A, {"type":"choosePvpPenalty", "choice":"gold"}, "胜者不能替败者支付")
	_reject(game, B, pay.merged({"instanceId":"missing"}), "处罚不能转移不存在的资源")
	_reject(game, B, {"type":"choosePvpPenalty", "choice":"hp"}, "胜者满血不转移生命")
	var card: Dictionary = state.players[B].scrolls[0]
	check.call(game.submit(B, pay.merged({"instanceId":card.instanceId})) and game._state.phase.kind == "turnComplete"
		and card in game._state.players[A].scrolls and card not in game._state.players[B].scrolls,
		"决斗契约胜者收取卷轴后不触发所在格")
	check.call(game._state.players[A].position == 10 and game._state.players[B].position == 16,
		"异地决斗没有赐福也从败方自己的位置后退五格")
	_reject(game, B, {"type":"choosePvpPenalty", "choice":"gold"}, "同一场代价只能支付一次")
