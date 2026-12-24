extends "res://tests/support/rules_case.gd"


func run() -> void:
	_event()
	_event_checks()
	_check_modifiers()
	_scroll_collector()
	_collector_reuse()
	_lake_draw()
	_lake_choices()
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


func _lake_draw() -> void:
	var game := Game.new(362)
	var pool: Array = r.pools.regions.foothill.events
	var original := pool.duplicate(true)
	var cursor := {"rngSeed":game._state.rngSeed}
	Game.State.roll_die(cursor, 6)
	var first := Game.EngineRules.MapEvents.Weighted.pick_weighted(cursor, pool)
	var armed_seed: int = cursor.rngSeed
	var alternatives := pool.filter(func(row): return row[0] != "lakeGoddess")
	var fallback := Game.EngineRules.MapEvents.Weighted.pick_weighted(cursor, alternatives)
	game._state.players[B].equipment = [{"kind":"shield","instanceId":"shield"}]
	check.call(first == "lakeGoddess" and game.submit(B, {"type":"rollMovement"})
		and game._state.phase.notice.kind == fallback and not game._state.phase.notice.has("lakeWeaponId")
		and game._state.rngSeed == cursor.rngSeed and pool == original and game._state.turn == 1
		and game._state.players[B].position == 7 and not str(game._state.lastEvents).contains("女神"),
		"空武器槽只补抽一次，按原权重选取其他事件，不揭晓女神、不改变原池或回合")
	var revealed: Array = game._state.lastEvents
	check.call(revealed.map(func(ev): return ev.type) == ["movementRolled", "playerMoved", "narration", "baseStatChanged", "narration"]
		and game._state.phase.notice.revealAfterEventId == revealed[2].id, "女神补抽后保留移动旁白边界，属性变更只出现一次")
	game = Game.new(362)
	game._state.players[B].equipment = [{"kind":"sword","instanceId":"w"}]
	check.call(game.submit(B, {"type":"rollMovement"}) and game._state.phase.notice.lakeWeaponId == "w"
		and game._state.rngSeed == armed_seed, "相同种子有武器正常揭晓，不再消耗随机数")
	check.call(game._state.lastEvents.map(func(ev): return ev.type) == ["movementRolled", "playerMoved", "narration"]
		and game._state.phase.notice.revealAfterEventId == game._state.lastEvents.back().id, "有武器时等待女神选择，不附带结果事件")
	var rules := r.duplicate(true)
	rules.pools.regions.foothill.events = [["lakeGoddess", 1], ["coinRain", 0]]
	var empty := Game.new(362, {}, [A, B], rules)
	_reject(empty, B, {"type":"rollMovement"}, "全部替代事件权重为零时整步回滚")
	rules.pools.regions.foothill.events = [["lakeGoddess", 1], ["coinRain", 0.01]]
	check.call(empty.submit(B, {"type":"rollMovement"}) and empty._state.phase.notice.rollPending
		and empty.submit(B, {"type":"rollCoinRain"}), "补抽到互动事件时可继续原流程")


func _lake_choices() -> void:
	var game := Game.new(362)
	var ack := {"type":"acknowledgeMapEvent"}
	var silver := {"type":"chooseLakeGoddess","option":"silver"}
	var sword := {"kind":"sword","instanceId":"w","enhanced":true,"inscription":"might"}
	game._state.players[B].equipment = [{"kind":"shield","instanceId":"shield"}, sword]
	game._state.players[B].baseAttack = 31
	game._state.players[B].hp = 1
	_reject(game, B, silver)
	check.call(game.submit(B, {"type":"rollMovement"}) and game._state.phase.notice.lakeWeaponId == "w",
		"按槽位识别原武器，满强化和高攻击也能触发")
	var before := game.snapshot()
	_reject(game, A, silver, "旁观者不能代选")
	_reject(game, B, ack, "未回答不能关闭")
	_reject(game, B, {"type":"chooseLakeGoddess","option":"decline"})
	_reject(game, B, {"type":"chooseLakeGoddess"})
	game._state.players[B].equipment[1].instanceId = "other"
	_reject(game, B, silver, "不能把加成转给另一把同名武器")
	for option: String in ["gold","silver","honest"]:
		game._state = before.duplicate(true)
		var action := {"type":"chooseLakeGoddess","option":option}
		check.call(game.submit(B, action), "女神回答 " + option)
		var state := game._state
		var player: Dictionary = state.players[B]
		check.call(state.rngSeed == before.rngSeed and state.nextInstanceId == before.nextInstanceId
			and state.phase.notice.lakeResult.option == option and not state.phase.notice.has("lakeWeaponId")
			and state.phase.notice.lines[0].text == r.events.lakeGoddess.outcomes[option]
			and player.baseAttack == 31 and player.equipment[0] == before.players[B].equipment[0],
			"不检定，不重新创建武器，不影响基础属性和其他装备 " + option)
		match option:
			"gold":
				check.call(player.equipment.size() == 1 and player.gold == 130 and game.view_for(A).playerDerived[B].attack == 31
					and state.lastEvents.filter(func(e): return e.type == "goldChanged").size() == 1,
					"金色移除原武器所有效果，只发 80 金币")
			"silver":
				check.call(player.equipment[1] == sword.merged({"lakeAttackBonus":1}) and player.gold == 50
					and game.view_for(A).playerDerived[B].attack == 34, "银色叠加在强化之上并保留铭刻")
			"honest":
				check.call(player.equipment[1] == sword and player.hp == 6 and player.maxHp == 23
					and player.statPurchases == 0 and player.gold == 50, "诚实加上限并补血，不增加商栈成长次数")
		_reject(game, B, silver, "女神结算后禁止重选")
		check.call(game.submit(B, ack) and game._state.players[B] == player, "确认不重复发奖")
		if option == "gold":
			continue
		var repeat_rules := r.duplicate(true)
		repeat_rules.pools.regions.foothill.events = [["lakeGoddess", 1]]
		var again := Game.EngineRules.MapEvents.new(game._state, repeat_rules)
		check.call(again.resolve_random_map_event(game._state.players[B], "foothill") and game.submit(B, action),
			"同一玩家可以再次遇到女神")
		var after: Dictionary = game._state.players[B]
		if option == "silver":
			check.call(after.equipment[1].lakeAttackBonus == 2 and game.view_for(A).playerDerived[B].attack == 35,
				"同一武器再次选择银色叠加攻击")
		else:
			check.call(after.maxHp == 26 and after.hp == 11, "每次诚实回答增加 3 点上限并回复 5 点生命")
	for hp in [19, 20]:
		game._state = before.duplicate(true)
		game._state.players[B].hp = hp
		check.call(game.submit(B, {"type":"chooseLakeGoddess","option":"honest"})
			and game._state.players[B].hp == 23 and game._state.phase.notice.lakeResult.hpAfter == 23
			and game._state.message.text.contains("回复 %d 点生命" % (23 - hp)), "按新上限封顶并记录实际回复量")
	game._state = before.duplicate(true)
	game._state.players[B].blessings = [{"kind":"midasTouch","instanceId":"gold"}]
	check.call(game.submit(B, {"type":"chooseLakeGoddess","option":"gold"})
		and game._state.players[B].gold == 154 and game._state.phase.notice.lakeResult.gold == 104,
		"点石成金只对女神的 80 基础金币加成一次")


func _exchange(ids: Array) -> Dictionary:
	return {"type":"exchangeEventScrolls", "instanceIds":ids}


func _scroll_collector() -> void:
	var game := Game.new(120)
	var ack := {"type":"acknowledgeMapEvent"}
	_reject(game, B, _exchange([]))
	check.call(game.submit(B, {"type":"rollMovement"}) and game._state.phase.notice.exchangePending,
		"卷轴收藏家等待行动席，不提前抽牌")
	var player: Dictionary = game._state.players[B]
	player.scrolls = [{"kind":"guard","instanceId":"n1"}, {"kind":"guard","instanceId":"n2"},
		{"kind":"dragonStrike","instanceId":"sr"}, {"kind":"rewriteFate","instanceId":"pr"},
		{"kind":"gameMeat","instanceId":"meat"}, {"kind":"heavyStrike","instanceId":"r"},
		{"kind":"guard","instanceId":"temp","temporary":true}]
	_reject(game, A, _exchange([]), "不能替其他席离开")
	_reject(game, B, ack, "尚未选择不能确认结果")
	_reject(game, B, {"type":"exchangeEventScrolls"}, "漏传实例列表不能当作离开")
	_reject(game, B, {"type":"exchangeEventScrolls", "instanceIds":"n1"})
	for invalid: Array in [["n1","n2","sr","pr"], ["n1","n1"], ["n1","temp"], ["sr","missing"],
			[game._state.players[A].scrolls[0].instanceId], [1]]:
		_reject(game, B, _exchange(invalid), "必须选至多三张不同的自有常驻卷轴")
	var before := game.snapshot()
	check.call(game.submit(B, _exchange([])) and game._state.phase.kind == "turnComplete"
		and game._state.players == before.players and game._state.rngSeed == before.rngSeed
		and game._state.nextInstanceId == before.nextInstanceId, "放弃不扣牌、不抽牌")
	for ids: Array in [["pr"], ["r","meat"], ["n2","sr","n1"]]:
		game._state = before.duplicate(true)
		var cursor := {"rngSeed":before.rngSeed}
		var expected := []
		for id: String in ids:
			var original: Dictionary = player.scrolls.filter(func(card): return card.instanceId == id).front()
			var pool: Array = r.pools.scrolls.filter(func(kind): return r.scrolls[kind].rarity == r.scrolls[original.kind].rarity)
			expected.append({"offered":original.kind, "received":pool[Game.State.roll_die(cursor, pool.size()) - 1]})
		check.call(game.submit(B, _exchange(ids)), "按选择顺序置换 " + str(ids))
		var state := game._state
		var hand: Array = state.players[B].scrolls
		var kept: Array = player.scrolls.filter(func(card): return card.instanceId not in ids)
		check.call(state.phase.notice.exchanges == expected and state.rngSeed == cursor.rngSeed
			and hand.slice(0, kept.size()) == kept and hand.size() == player.scrolls.size()
			and state.players[B].gold == player.gold and state.players[B].hp == player.hp
			and state.nextInstanceId == before.nextInstanceId + ids.size()
			and state.lastEvents.all(func(e): return e.type in ["scrollGranted","narration"]),
			"常规池按原稀有度逐张独立抽取，未选牌不变，无费用、施放或检定")
		for i in ids.size():
			var card: Dictionary = hand[kept.size() + i]
			check.call(card.kind == expected[i].received and card.instanceId not in ids
				and card.instanceId == state.lastEvents[i].instanceId, "置换生成新实例")
		_reject(game, B, _exchange([]), "结算后不可再次提交")
		check.call(game.submit(B, ack) and game._state.players == state.players, "领取只关闭结果")


func _collector_reuse() -> void:
	var rules := r.duplicate(true)
	rules.pools.regions.foothill.events = [["scrollCollector", 1]]
	var game := Game.new(24, {}, [A, B], rules)
	var player: Dictionary = game._state.players[B]
	player.hp = 10
	player.scrolls = [{"instanceId":"door","kind":"anywhereDoor"}, {"instanceId":"first","kind":"firstAidBandage"},
		{"instanceId":"second","kind":"guard"}, {"instanceId":"third","kind":"lightStrike"}]
	check.call(game.submit(B, {"type":"useMapScroll","instanceId":"door","targetPosition":4})
		and game._state.phase.notice.exchangePending, "移动卷轴可触发收藏家")
	rules.pools.scrolls = ["heavyStrike"]
	_reject(game, B, _exchange(["first","second"]), "缺少对应稀有度时拒绝整批，不吞牌")
	rules.pools.scrolls = ["firstAidBandage"]
	var ack := {"type":"acknowledgeMapEvent"}
	check.call(game.submit(B, _exchange(["first","second","third"])) and game.submit(B, ack)
		and game._state.phase.kind == "awaitingRoll", "换牌保留移动骰机会")
	var cards: Array = game._state.players[B].scrolls
	check.call(cards.all(func(card): return card.kind == "firstAidBandage")
		and cards[0].instanceId != "first" and cards[0].instanceId != cards[1].instanceId, "允许换回同名牌及同批重复")
	check.call(game.submit(B, {"type":"useMapScroll","instanceId":cards[0].instanceId})
		and game._state.players[B].hp == 13, "新实例可立即使用")
	var gift := Game.EngineRules.Trading.proposal(A, {"scrollIds":[cards[1].instanceId]}, {})
	check.call(game.submit(B, gift) and game.submit(A, {"type":"respondTrade","accept":true})
		and game._state.players[A].scrolls.has(cards[1]), "新实例可交易")
	game._state.players[B].forcedMovementRoll = 1
	game._state.map.tiles[5].type = "event"
	check.call(game.submit(B, {"type":"rollMovement"}) and game.submit(B, _exchange([cards[2].instanceId]))
		and game._state.players[B].scrolls[0].instanceId != cards[2].instanceId, "新实例可参加下一次置换")


func _check_action(option: String) -> Dictionary:
	return {"type":"chooseMapEventCheck", "option":option}


func _pending_check(event: String, cursor: int) -> Game:
	var game := Game.new(111 if event == "banditRaid" else 879)
	check.call(game.submit(B, {"type":"rollMovement"}) and game._state.phase.notice.kind == event
		and game._state.phase.notice.checkPending and not game._state.phase.notice.has("check")
		and game._state.players[B].gold == 50, "揭晓时不检定、不预扣 " + event)
	game._state.rngSeed = cursor
	return game


func _event_checks() -> void:
	var ack := {"type":"acknowledgeMapEvent"}
	# 初始属性下，成功用刚好达标的点数，失败用低一点的点数。
	for sample: Array in [["banditRaid","strike",5,0,60,-6], ["banditRaid","guard",4,5,20,-4],
			["shrineWager","bet",5,0,80,0], ["shrineWager","repair",4,6,20,-3]]:
		var action := _check_action(sample[1])
		var price := 20 if sample[1] == "bet" else 0
		for passed: bool in [true, false]:
			var face: int = sample[2] if passed else sample[2] - 1
			var game := _pending_check(sample[0], (face - 1) * 3000)
			game._state.players[B].hp = 10
			game._state.players[B].gold = 20
			_reject(game, A, action, "旁观席不能掷骰")
			_reject(game, B, ack, "不能略过检定")
			_reject(game, B, {"type":"rollCoinRain"})
			_reject(game, B, _check_action("unknown"))
			var before := game.snapshot()
			var expected := {"rngSeed": before.rngSeed}
			Game.State.roll_die(expected, 6)
			check.call(game.submit(B, action), "可提交路线 " + sample[1])
			var state := game._state
			var notice: Dictionary = state.phase.notice
			var result: Dictionary = notice.check
			var player: Dictionary = state.players[B]
			var outcome: Dictionary = r.events[sample[0]].checks[sample[1]]["success" if passed else "failure"]
			check.call(result.passed == passed and result.dice == [face] and result.option == sample[1]
				and result.total == result.difficulty - int(not passed) and notice.lines[0].text == outcome.text
				and player.hp == 10 + (sample[3] if passed else sample[5])
				and player.gold == 20 - price + (sample[4] if passed else 0)
				and state.rngSeed == expected.rngSeed and state.lastMovementRoll == before.lastMovementRoll
				and state.lastEvents[int(price > 0)].type == "mapEventRolled"
				and (price == 0 or (state.lastEvents[0].type == "goldChanged" and state.lastEvents[0].to == 0)),
				"检定结果、旁白、预扣顺序与随机消耗 " + str([sample[1], passed]))
			_reject(game, B, action, "同次事件不得重掷")
			game._state = before
			check.call(game.submit(B, action) and game._state == state, "检定可以确定性重放")
			check.call(game.submit(B, ack) and game._state.phase.kind == "turnComplete"
				and game._state.players[B] == player, "确认不重复结算")
	var poor := _pending_check("shrineWager", 9000)
	poor._state.players[B].gold = 19
	poor._state.players[B].hp = 19
	_reject(poor, B, _check_action("bet"), "金币不足不消耗随机数")
	check.call(poor.submit(B, _check_action("repair")) and poor._state.players[B].hp == 20
		and poor._state.phase.notice.check.changes.contains("生命 +1"), "穷困时可修屋顶，只展示实际治疗")
	for option: String in ["strike", "guard", "repair"]:
		var low := _pending_check("shrineWager" if option == "repair" else "banditRaid", 1)
		low._state.players[B].hp = 1
		check.call(low.submit(B, _check_action(option)) and low._state.players[B].hp == 1
			and low._state.phase.notice.check.changes == "保留 1 点生命", "检定伤害保底 " + option)
	var rules := r.duplicate(true)
	rules.pools.regions.foothill.events = [["banditRaid", 1]]
	var door := Game.new(24, {}, [A, B], rules)
	door._state.players[B].scrolls.append({"kind":"anywhereDoor", "instanceId":"door"})
	door._state.players[B].forcedMovementRoll = 2
	check.call(door.submit(B, {"type":"useMapScroll", "instanceId":"door", "targetPosition":4})
		and door.submit(B, _check_action("guard")) and door.submit(B, ack)
		and door._state.phase.kind == "awaitingRoll" and door._state.players[B].forcedMovementRoll == 2,
		"移动卷轴触发检定不占用原有的移动骰")


func _check_modifiers() -> void:
	var game := _pending_check("banditRaid", 1)
	var player: Dictionary = game._state.players[B]
	player.equipment = [{"kind":"scoutShortbow", "instanceId":"bow", "enhanced":true},
		{"kind":"blackSunShard", "instanceId":"shard"}, {"kind":"twinJadePendant", "instanceId":"jade"}]
	player.blessings = [{"kind":"favoredByFate", "instanceId":"blessing"}]
	player.timedStatPenalties = [{"attack":2,"defense":0,"kind":"doomPossession","remainingTurns":1}]
	check.call(game.submit(B, _check_action("strike")), "携带装备进行攻击检定")
	var result: Dictionary = game._state.phase.notice.check
	check.call(result.base == 4 and result.sides == 7 and result.dice == [3,3] and result.flatBonus == 2
		and result.total == 12 and game._state.players[B].equipment == player.equipment,
		"强化、减益、骰面、额外骰、赐福保底和双环玉佩生效，不触发短弓首击")
	game = _pending_check("banditRaid", 1)
	game._state.players[B].equipment = [{"kind":"iceClawBoots", "instanceId":"boots"}, {"kind":"slimeSuit","instanceId":"suit"}]
	check.call(game.submit(B, _check_action("guard")) and game._state.phase.notice.check.sides == 4
		and game._state.phase.notice.check.dice == [3] and game._state.players[B].hp == 16, "防御骰上限和保底生效，战斗减伤不参与")
	for cursor in [1, 12000]:
		game = _pending_check("shrineWager", cursor)
		game._state.players[B].equipment = player.equipment
		game._state.players[B].blessings = player.blessings + [{"kind":"midasTouch", "instanceId":"gold"}]
		check.call(game.submit(B, _check_action("bet")) and game._state.phase.notice.check.dice == [1 if cursor == 1 else 5]
			and game._state.phase.notice.check.base == 0 and game._state.phase.notice.check.sides == 6
			and game._state.players[B].gold == (30 if cursor == 1 else 134), "普通骰独立，点石成金只加成奖金")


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
		var amount := 390 if midas else 300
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
			{"source":"treasure","resourceType":"gold","name":coins}]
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
	check.call(game.submit(B, roll) and game._state.players[B].gold == 375
		and game._state.phase.notice.lines[0].text.contains("掷出 5 点，捡到 325 金币"), "沿用点石成金加成和实际到账旁白")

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
