extends "res://tests/support/rules_case.gd"


func run() -> void:
	_event()
	_treasure()
	_treasure_hunter()
	_coin_rain()
	_spring()


func _event() -> void:
	var rules := r.duplicate(true)
	rules.pools.regions.foothill.events = [["campfire", 1]]
	var game := Game.new(108, {}, [A, B], rules)
	var state := game._state
	state.players[B].forcedMovementRoll = 2
	state.map.tiles[3].type = "event"
	var narration: Dictionary = rules.events.campfire.effects[0].narration
	var id: String = narration.handler
	narration.handler = "missing"
	var roll := {"type":"rollMovement"}
	_reject(game, B, roll, "事件文案处理器缺失时撤销移动和发牌")
	narration.handler = id
	check.call(game.submit(B, roll) and game._state.phase.kind == "mapEventNotice"
		and game._state.players[B].scrolls.size() == state.players[B].scrolls.size() + 2,
		"处理器恢复后同一投骰触发篝火")
	var ack := {"type":"acknowledgeMapEvent"}
	_reject(game, A, ack, "只有当事席能确认事件")
	check.call(game.submit(B, ack) and game._state.phase.kind == "turnComplete", "事件确认恢复到回合结束")
	_reject(game, B, ack, "重复确认不再次发牌")


func _treasure() -> void:
	# 二席首掷自然到达宝箱，覆盖四个普通档和组合档的两种物品。
	for sample in [[12, ["gold"]], [45, ["scroll"]], [57, ["equipment"]],
			[52, ["gold","scroll"]], [8, ["gold","equipment"]]]:
		var game := Game.new(sample[0])
		check.call(game.submit(B, {"type":"rollMovement"}) and game._state.phase.kind == "treasureReward",
			"首掷打开宝箱，种子 %d" % sample[0])
		var notice: Dictionary = game._state.phase.notice
		check.call(not notice.empty and notice.rewards.map(func(item): return item.resourceType) == sample[1]
			and game._state.players[B].gold == (100 if "gold" in sample[1] else 50)
			and game._state.players[B].stageProgress.foothill.openedTreasureTileIds == [game._state.players[B].position],
			"宝箱普通档与组合档每次记一次已开，种子 %d" % sample[0])

	# 种子 1502 首掷 5，从营地到 6 号宝箱，下一次抽取命中 300 金币。
	for midas in [false, true]:
		var game := Game.new(1502)
		var before: Dictionary = game._state.players[B]
		if midas:
			before.blessings = [{"kind":"midasTouch","instanceId":"midas"}]
		var amount := 360 if midas else 300
		var coins := "%d 金币" % amount
		var cursor := {"rngSeed":game._state.rngSeed}
		Pve.State.next_random(cursor)
		Pve.State.next_random(cursor)
		check.call(game.submit(B, {"type":"rollMovement"}) and game._state.phase.kind == "treasureReward", "首掷开出大奖")
		var s := game._state
		var hero: Dictionary = s.players[B]
		var changes: Array = s.lastEvents.filter(func(e): return e.type == "goldChanged")
		check.call(changes.size() == 1 and changes[0].reason == "treasure" and changes[0].playerId == B
			and changes[0].from == before.gold and changes[0].to == hero.gold and hero.gold == before.gold + amount
			and hero.scrolls == before.scrolls and hero.equipment == before.equipment and s.rngSeed == cursor.rngSeed,
			"大奖只入账一笔，不额外抽取物品或普通金币 " + coins)
		check.call(not s.phase.notice.empty and s.phase.notice.rewards == [
			{"source":"treasure","resourceType":"gold","name":coins,"publicName":coins}]
			and s.history.front().text.contains(coins) and hero.stageProgress.foothill.openedTreasureTileIds == [6]
			and s.players[A].stageProgress.foothill.openedTreasureTileIds.is_empty(),
			"按实际到账额通知、写手记并消耗本席首次资格 " + coins)
		var ack := {"type":"acknowledgeTreasureReward"}
		_reject(game, A, ack, "旁观席不能代领大奖")
		check.call(game.submit(B, ack) and game._state.players[B].gold == hero.gold, "确认大奖不重复入账")
		_reject(game, B, ack, "不能重复确认大奖")


func _treasure_hunter() -> void:
	var game := Game.new(1502)
	var initial_seed: int = game._state.rngSeed
	check.call(game.submit(B, {"type":"rollMovement"}) and game.submit(B, {"type":"acknowledgeTreasureReward"}),
		"二席首次获得纯金币大奖")
	# 重放相同的移动与抽取序列，装备品质随机数约 0.741，在普通档为 R，首次档为 SR。
	for seat in [B, A]:
		var s := game._state
		s.phase = {"kind":"awaitingRoll"}
		s.activePlayerId = seat
		s.players[B].position = 1
		s.rngSeed = initial_seed
		var hero: Dictionary = s.players[seat]
		hero.blessings = [{"kind":"treasureHunter","instanceId":"hunter-" + seat}]
		check.call(game.submit(seat, {"type":"rollMovement"}) and game._state.phase.kind == "treasureReward",
			"宝物猎人开出大奖")
		var after: Dictionary = game._state.players[seat]
		var rewards: Array = game._state.phase.notice.rewards
		check.call(after.gold == hero.gold + 300 and after.equipment.size() == 1 and rewards.size() == 2
			and rewards[0].source == "treasure" and rewards[0].name == "300 金币"
			and rewards[1].source == "blessing" and rewards[1].resourceType == "equipment"
			and r.equipment[after.equipment[0].kind].rarity == ("R" if seat == B else "SR")
			and after.stageProgress.foothill.openedTreasureTileIds == [6],
			"宝物猎人独立发装备，同箱二席重开降档，一席仍享首次品质")

	for replace in [false, true]:
		var full := Game.new(1502)
		var player: Dictionary = full._state.players[B]
		player.blessings = [{"kind":"treasureHunter","instanceId":"hunter"}]
		Resources.grant_equipment(full._state, player, r, "wornIronArmor")
		var old: String = player.equipment[0].instanceId
		check.call(full.submit(B, {"type":"rollMovement"}) and full._state.phase.kind == "equipmentChoice"
			and full._state.players[B].gold == 350, "大奖先入账，宝物猎人同槽满时等待取舍")
		check.call(full.submit(B, {"type":"chooseEquipment","replaceInstanceId":old if replace else null})
			and full._state.phase.kind == "treasureReward" and full._state.phase.notice.rewards.size() == 2
			and full._state.phase.notice.rewards[0].name == "300 金币"
			and (full._state.players[B].equipment[0].instanceId != old) == replace,
			"替换或放弃额外装备后恢复原大奖通知")


func _coin_rain() -> void:
	var game := Game.new(24)
	var roll := {"type":"rollCoinRain"}
	var ack := {"type":"acknowledgeMapEvent"}
	_reject(game, B, roll, "未触发金钱雨不能掷骰")
	check.call(game.submit(B, {"type":"rollMovement"}) and game._state.phase.notice.kind == "coinRain"
		and game._state.phase.notice.rollPending and game._state.players[B].gold == 50
		and game._state.phase.notice.lines.is_empty()
		and not game._state.lastEvents.any(func(e): return e.type in ["goldChanged", "coinRainRolled"]),
		"进入金钱雨时不抽奖励点数、不发金币")
	_reject(game, A, roll, "其他玩家不能代掷")
	_reject(game, B, ack, "掷骰前不能直接收下奖励")
	_reject(game, B, {"type":"endTurn"}, "掷骰前不能跳过事件")
	var pending := game.snapshot()
	var cursors := [1, 3000, 6000, 9000, 12000, 15000]
	for i in cursors.size():
		game._state = pending.duplicate(true)
		game._state.rngSeed = cursors[i]
		var face := i + 1
		var after := 50 + 50 * face
		var expected := {"rngSeed": cursors[i]}
		Game.State.roll_die(expected, 6)
		check.call(game.submit(B, roll), "允许本席主动掷骰")
		var s := game._state
		check.call(s.lastEvents.map(func(e): return e.type) == ["coinRainRolled", "goldChanged", "narration"]
			and s.lastEvents[0].sides == 6 and s.lastEvents[0].value == face and s.rngSeed == expected.rngSeed
			and s.phase.notice.revealAfterEventId == s.lastEvents[0].id and s.players[B].gold == after
			and s.lastMovementRoll == 3 and s.players[B].position == 4, "金钱雨独立掷一次 D6 再入账，点数 %d" % face)
		_reject(game, B, roll, "不能重掷金钱雨")
		check.call(game.submit(B, ack) and game._state.phase.kind == "turnComplete"
			and game._state.players[B].gold == after, "确认只关闭领奖界面")
	game._state = pending
	game._state.players[B].blessings = [{"kind":"midasTouch", "instanceId":"midas"}]
	check.call(game.submit(B, roll) and game._state.players[B].gold == 350
		and game._state.phase.notice.lines[0].text.contains("掷出 5 点，捡到 300 金币"), "沿用点石成金加成和实际到账旁白")

	var rules := r.duplicate(true)
	rules.pools.regions.foothill.events = [["coinRain", 1]]
	game = Game.new(24, {}, [A, B], rules)
	var player: Dictionary = game._state.players[B]
	player.scrolls.append({"kind":"anywhereDoor", "instanceId":"door"})
	player.forcedMovementRoll = 2
	check.call(game.submit(B, {"type":"useMapScroll", "instanceId":"door", "targetPosition":4})
		and game.submit(B, roll) and game.submit(B, ack) and game._state.phase.kind == "awaitingRoll"
		and game._state.players[B].forcedMovementRoll == 2, "卷轴触发金钱雨后恢复原移动骰和固定点数")


func _spring() -> void:
	var roll := {"type": "rollSpring"}
	var game := Game.new(108)
	var state := game._state
	state.activePlayerId = A
	state.players[A].hp = 1
	state.players[A].forcedMovementRoll = 1
	state.map.tiles[2].type = "spring"
	_reject(game, A, roll, "未到泉水不能掷恢复骰")
	check.call(game.submit(A, {"type": "rollMovement"}) and game._state.phase.kind == "springRoll"
		and game._state.players[A].hp == 1 and game._state.rngSeed == state.rngSeed, "抵达泉水后等玩家掷骰，不预先回血或抽点数")
	_reject(game, B, roll, "禁止替其他席掷泉水骰")
	_reject(game, A, {"type": "endTurn"}, "掷泉水骰前不能结束回合")
	_reject(game, A, {"type": "rollMovement"}, "泉水骰不能当作移动骰")
	var pending := game.snapshot()
	# 这六个随机游标依次掷出 1～6，检验原始骰面和实际恢复量。
	var cursors := [1, 3000, 6000, 9000, 12000, 15000]
	for index in cursors.size():
		game._state = pending.duplicate(true)
		game._state.rngSeed = cursors[index]
		var face := index + 1
		check.call(game.submit(A, roll), "行动者掷泉水骰")
		var after := game._state
		var events: Array = after.lastEvents
		check.call(events.map(func(e): return e.type) == ["springRolled", "playerHpChanged", "narration"]
			and events[0].value == face and events[0].sides == 6 and events[1].reason == "spring"
			and events[1].from == 1 and events[1].to == 1 + face + 4 and after.players[A].hp == events[1].to,
			"泉水先显示骰面，再恢复对应生命 %d" % face)
		check.call(after.phase.kind == "turnComplete" and after.players[A].position == 2
			and after.lastMovementRoll == 1 and after.movementOrigin == 1, "泉水骰不改变位置和移动记录")
		_reject(game, A, roll, "同一次停留只掷一次")
	for missing in [2, 0]:
		game._state = pending.duplicate(true)
		var player: Dictionary = game._state.players[A]
		player.hp = player.maxHp - missing
		check.call(game.submit(A, roll) and game._state.players[A].hp == player.maxHp
			and game._state.lastEvents.front().type == "springRolled"
			and game._state.lastEvents.size() == (3 if missing else 2)
			and game._state.message.text.contains("恢复了 2 点生命" if missing else "生命已满"), "只报告实际恢复量，满血仍掷骰")
	game._state = pending
	game.set_online(A, false)
	check.call(game.handle_disconnect_timeout(A) and game._state.activePlayerId == B
		and game._state.players[A].hp == 1 + 4 + game._state.lastEvents.front().value
		and not game.handle_disconnect_timeout(A), "泉水等待超时后代掷一次并换席")
