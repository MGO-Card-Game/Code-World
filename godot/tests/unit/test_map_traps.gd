extends "res://tests/support/rules_case.gd"

const Traps = preload("res://scripts/shared/rules/traps.gd")
const Sim = preload("res://tests/support/room_simulation.gd")
const Trading = Game.EngineRules.Trading
const ROLL := {"type":"rollMovement"}
const SPRING := {"type":"rollSpring"}
const END := {"type":"endTurn"}
const TARGET := {"type":"chooseScrollTarget", "targetId":B}


func run() -> void:
	_placement()
	_walk()
	_life_loss()
	_movement_effects()
	_skipped_roll()
	_landings()
	_overflow()
	_encounter()
	_moonwalk_retreat()
	_room()
	_finished_owner()


func _game() -> Game:
	var game := Game.new(108)
	var s := game._state
	s.activePlayerId = A
	for player in s.players.values():
		player.scrolls.clear()
	for i in range(2, 9):
		s.map.tiles[i].type = "spring"
		s.map.tiles[i].erase("safeZone")
	return game


func _card(game: Game, kind: String, args := {}) -> Dictionary:
	var id := Game.State.make_instance_id(game._state, "scroll")
	game._state.players[A].scrolls.append({"instanceId":id, "kind":kind})
	return {"type":"useMapScroll","instanceId":id}.merged(args)


func _place(game: Game, kind: String, target: int) -> void:
	var action := _card(game, kind, {"targetPosition":target})
	var before := game._state
	var origin: int = before.players[A].position
	check.call(game.submit(A, action) and game._state.traps[str(target)] == {"ownerId":A,"kind":kind}
		and game._state.players[A].position == origin and game._state.phase.kind == before.phase.kind
		and game._state.players[A].scrolls.size() + 1 == before.players[A].scrolls.size()
		and not before.get("traps", {}).has(str(target))
		and game._state.get("usedMovementScroll") == before.get("usedMovementScroll"),
		"仅扣一张牌，旧快照、移动机会和位置不变 " + kind)


func _placement() -> void:
	var game := _game()
	var s := game._state
	s.players[A].position = 3
	s.players[B].position = 4
	var tiles: Array = s.map.tiles.duplicate(true)
	var card := _card(game, "pitfallTrap")
	for id in [null, -1, 0, 1, 32, 39, 96, 2.5, "3", true, [], {}]:
		_reject(game, A, card.merged({"targetPosition":id}), "拒绝跨区、营地、守关门和非法格号 " + str(id))
	_reject(game, B, card.merged({"targetPosition":2}))
	_reject(game, A, {"type":"useMapScroll","instanceId":"missing","targetPosition":2})
	_place(game, "explosiveTrap", 3)
	_place(game, "plague", 4)
	check.call(game._state.players[A].hp == 20 and game._state.players[B].scrolls.is_empty()
		and game._state.map.tiles == tiles, "脚下放置不触发，不改共享地图")
	_reject(game, A, card.merged({"targetPosition":3}), "不同陷阱不能覆盖")
	_reject(game, A, _card(game, "plague", {"targetPosition":4}), "同类陷阱不能叠放")
	game._state.activePlayerId = B
	game._state.players[B].scrolls = [{"kind":"explosiveTrap","instanceId":"b"}]
	_reject(game, B, {"type":"useMapScroll","instanceId":"b","targetPosition":3}, "他人不能覆盖")
	game._state.activePlayerId = A
	game._state.phase = {"kind":"turnComplete"}
	game._state.lastMovementRoll = 2
	Resources.grant_equipment(game._state, game._state.players[A], r, "houndstepBoots")
	_place(game, "paralysisTrap", 7)
	check.call(game._state.lastMovementRoll == 2 and Traps.targets(game._state, game._state.players[A]).size() == 27,
		"猎踪靴掷骰后仍可放置，排除营地、守关门和三处陷阱")
	game._state.players[A].position = 35
	check.call(Traps.targets(game._state, game._state.players[A]).size() == 30 and game._state.traps.size() == 3,
		"换区后独立选格，旧区陷阱保留")
	for spot: int in Traps.targets(game._state, game._state.players[A]):
		game._state.traps[str(spot)] = {"kind":"explosiveTrap","ownerId":B}
	check.call(Traps.targets(game._state, game._state.players[A]).is_empty()
		and card.instanceId not in game.view_for(A).viewerPlayableScrollIds.map, "区域放满后不再提供放置操作")
	_reject(game, A, card.merged({"targetPosition":35}), "满区的旧选点提交不耗牌")
	check.call(game.submit(A, {"type":"restart","seed":52}) and not game._state.has("traps"), "重开清空全部陷阱")


func _walk() -> void:
	var game := _game()
	_place(game, "explosiveTrap", 2)
	_place(game, "pitfallTrap", 3)
	var before := game._state
	check.call(game.submit(A, _card(game, "somersault")) and game._state.phase.kind == "springRoll"
		and game._state.players[A].hp == 18 and game._state.players[A].nextMovementRollPenalty == 2
		and game._state.traps.keys() == ["2"] and before.traps.size() == 2, "步行只踩落点，扣血和惩罚先于泉水")
	check.call(game.submit(A, SPRING) and game._state.phase.kind == "awaitingRoll", "掷骰前卷轴落点保留移动骰")
	_place(game, "pitfallTrap", 5)
	check.call(game.submit(A, _card(game, "somersault")) and game._state.players[A].nextMovementRollPenalty == 4
		and game.submit(A, SPRING), "移动卷轴不消耗惩罚，不同格落穴累加")
	var hero: Dictionary = game._state.players[A]
	Resources.grant_equipment(game._state, hero, r, "inkBambooBracelet")
	# 种子 7 的前两颗 D6 都是 1。保底后仍须扣减并保留 1 步。
	game._state.rngSeed = 7
	check.call(game.submit(A, ROLL) and game._state.lastMovementRoll == 1 and game._state.players[A].position == 6
		and not game._state.players[A].has("nextMovementRollPenalty"), "多骰总步数至少 1，掷后清除")
	check.call(game.submit(A, SPRING) and game.submit(A, _card(game, "anywhereDoor", {"targetPosition":2}))
		and game._state.players[A].hp == 14 and not game._state.has("traps") and game.submit(A, SPRING)
		and game._state.phase.kind == "turnComplete", "传送踩中爆裂，已用的骰权不恢复")
	_place(game, "plague", 2)
	check.call(game.submit(A, _card(game, "retrace")) and game._state.players[A].position == 6
		and game.submit(A, SPRING) and game.submit(A, _card(game, "retrace")) and not game._state.has("traps")
		and game.view_for(A).playerDerived[A].attack == 4, "触发后可原格重新放置，折返结算瘟疫")


func _life_loss() -> void:
	for kind: String in ["pitfallTrap", "explosiveTrap"]:
		for hp: int in [1,2,3,6,20]:
			var game := _game()
			var hero: Dictionary = game._state.players[A]
			for gear: String in ["stoneRing", "undyingKingPlate"]:
				Resources.grant_equipment(game._state, hero, r, gear)
			hero.hp = hp
			hero.forcedMovementRoll = 2
			_place(game, kind, 3)
			var loss := 2 if kind == "pitfallTrap" else 6
			check.call(game.submit(A, ROLL) and game._state.players[A].hp == maxi(1, hp - loss)
				and game._state.players[A].get("nextMovementRollPenalty", 0) == (2 if loss == 2 else 0)
				and not game._state.players[A].equipment[1].has("battleMemo")
				and not game._state.lastEvents.any(func(ev): return ev.type == "battleDamage"),
				"地图生命损失不走受击与保命，最低 1 点 " + kind + str(hp))


func _movement_effects() -> void:
	var game := _game()
	game._state.players[A].hasCompletedTurn = true
	_place(game, "paralysisTrap", 3)
	_place(game, "paralysisTrap", 5)
	for i in 2:
		check.call(game.submit(A, _card(game, "somersault")) and game.submit(A, SPRING)
			and game._state.phase.kind == "awaitingRoll", "麻痹不影响当前回合")
	game._state.players[A].forcedMovementRoll = 1
	check.call(game.submit(A, ROLL) and game.submit(A, SPRING) and game.submit(A, END), "麻痹后本回合照常掷骰")
	game._state.phase = {"kind":"turnComplete"}
	check.call(game.submit(B, END) and game._state.activePlayerId == A and game._state.phase.kind == "turnComplete"
		and not game._state.players[A].has("skipNextMovement") and game._state.players[A].scrolls.size() == 1,
		"下回合正常抽牌，麻痹只跳过一次移动骰")
	_reject(game, A, ROLL)
	check.call(game.submit(A, Trading.proposal(B, {"gold":1}, {})) and game.submit(B, {"type":"respondTrade","accept":true})
		and game.submit(A, _card(game,"somersault")) and game.submit(A, SPRING) and game._state.phase.kind == "turnComplete",
		"被麻痹仍可交易和移动出牌，行动后不恢复骰权")
	game.submit(A, END)
	game._state.phase = {"kind":"turnComplete"}
	check.call(game.submit(B, END) and game._state.phase.kind == "awaitingRoll", "重复麻痹不延长")
	game = _game()
	game._state.players[A].blessings = [{"kind":"steadyAdvance","instanceId":"steady"}]
	_place(game, "pitfallTrap", 3)
	check.call(game.submit(A, _card(game, "somersault")) and game.submit(A, SPRING)
		and game.view_for(A).phase.movementChoice == {"minSteps":1,"maxSteps":2}, "步步为营按落穴扣减选点范围")
	game._state.players[A].forcedMovementRoll = 1
	check.call(game.submit(A, ROLL.merged({"distance":1})) and not game._state.players[A].has("nextMovementRollPenalty"),
		"绊索固定 1 步时同时消耗落穴惩罚")


func _skipped_roll() -> void:
	var game := _game()
	_place(game, "paralysisTrap", 3)
	_place(game, "pitfallTrap", 5)
	game._state.players[A].forcedMovementRoll = 2
	check.call(game.submit(A, ROLL) and game.submit(A, SPRING)
		and game.submit(A, _card(game, "somersault")) and game.submit(A, SPRING)
		and game.submit(A, END), "掷骰踩麻痹后仍能用卷轴移动并踩落穴")
	game._state.players[B].scrolls = [{"kind":"caltrop","instanceId":"slower"}]
	check.call(game.submit(B, {"type":"useMapScroll","instanceId":"slower"})
		and game.submit(B, {"type":"chooseScrollTarget","targetId":A})
		and game._state.players[A].nextMovementRollPenalty == 4, "绊马索与落穴作用在同一次移动骰")
	for i in 2:
		game._state.players[B].forcedMovementRoll = 1
		check.call(game.submit(B, ROLL) and game.submit(B, SPRING) and game.submit(B, END)
			and game._state.players[A].nextMovementRollPenalty == 4, "麻痹跳过的骰子不消耗累计减速")
		if i == 0:
			_reject(game, A, ROLL)
			check.call(game.submit(A, END), "跳过移动后可以结束回合")
	Resources.grant_equipment(game._state, game._state.players[A], r, "inkBambooBracelet")
	game._state.rngSeed = 32
	check.call(game.submit(A, ROLL) and game._state.lastEvents[0].dice == [1, 4]
		and game._state.lastMovementRoll == 1 and game._state.players[A].position == 6
		and not game._state.players[A].has("nextMovementRollPenalty"), "下次实掷 1 + 4，两项减速合计扣 4 步后清除")


func _landings() -> void:
	var game := _game()
	game._state.players[A].position = 2
	game._state.players[B].position = 4
	_place(game, "pitfallTrap", 2)
	_place(game, "explosiveTrap", 4)
	check.call(game.submit(A, _card(game, "bodySwap")) and game.submit(A, TARGET) and game._state.players[A].hp == 14
		and game._state.players[B].hp == 20 and game._state.traps.keys() == ["2"], "移形换影只结算出牌者落点")
	game = _game()
	for tile in game._state.map.tiles:
		if tile.type == "tunnel":
			tile.type = "spring"
	for pos in [3, 6]:
		game._state.map.tiles[pos].type = "tunnel"
		_place(game, "pitfallTrap", pos)
	check.call(game.submit(A, _card(game, "somersault")) and game._state.players[A].position == 6
		and game._state.players[A].hp == 18 and game._state.traps.keys() == ["6"], "隧道只触发入口")
	game = _game()
	_place(game, "plague", 4)
	game._state.map.tiles[3].type = "event"
	game._state.map.tiles[4].type = "elite"
	game._data = r.duplicate(true)
	game._data.pools.regions.foothill.events = [["eliteHunter", 1]]
	check.call(game.submit(A, _card(game, "somersault")) and game._state.phase.kind == "mapEventNotice"
		and game.submit(A, {"type":"acknowledgeMapEvent"}) and game._state.phase.kind == "battle"
		and game.view_for(A).playerDerived[A].attack == 4 and game._state.players[A].scrolls[0].kind == "weakness",
		"事件传送在进入精英战前发放虚弱")


func _fill(player: Dictionary) -> void:
	player.scrolls.clear()
	for i in 20:
		player.scrolls.append({"kind":"guard", "instanceId":"old-%d" % i})


func _overflow() -> void:
	for choice in ["keep", "discard", "timeout"]:
		var game := _game()
		_place(game, "plague", 3)
		_fill(game._state.players[A])
		game._state.players[A].forcedMovementRoll = 2
		game._state.players[B].position = 3
		check.call(game.submit(A, ROLL) and game._state.phase.kind == "handOverflow" and not game._state.has("traps")
			and game.view_for(A).playerDerived[A].attack == 5 and not game.view_for(B).phase.choice.has("cards")
			and not game.view_for(A).phase.choice.has("resume"), "瘟疫先整理再相遇，待收牌不影响攻击")
		var fresh: Dictionary = game._state.phase.choice.cards.front()
		var drop := {"type":"chooseHandDiscard", "instanceIds":["old-1" if choice == "keep" else fresh.instanceId]}
		_reject(game, B, drop)
		if choice == "timeout":
			game.set_online(A, false)
			check.call(game.handle_disconnect_timeout(A), "整理手牌时离线按原顺序保留旧牌")
		else:
			check.call(game.submit(A, drop), "由落地者整理 " + choice)
		check.call(game._state.phase.kind == "encounterDecision" and game._state.players[A].scrolls.size() == 20
			and game.view_for(B).playerDerived[A].attack == (4 if choice == "keep" else 5)
			and not game._state.lastEvents.any(func(ev): return ev.type in ["trapTriggered", "scrollGranted"]),
			"恢复相遇且不重复触发，攻击按最终手牌 " + choice)
		if choice == "timeout":
			continue
		for side in ["a","b"]:
			game.submit(A if side == "a" else B, {"type":"chooseEncounterIntent","side":side,"intent":"greet"})
		check.call(game._state.phase.kind == "springRoll" and game.submit(A, SPRING)
			and game._state.phase.kind == "turnComplete", "打招呼后只结算一次泉水")
	var game := _game()
	_place(game, "plague", 3)
	_fill(game._state.players[B])
	game._state.players[B].position = 5
	game._state.players[A].position = 3
	check.call(game.submit(A, _card(game, "moonwalk")) and game.submit(A, TARGET) and game._state.phase.kind == "handOverflow"
		and game.current_actor() == B and game.submit(B, {"type":"chooseHandDiscard","instanceIds":["old-0"]})
		and game._state.phase.kind == "springRoll" and game.view_for(A).playerDerived[B].attack == 4,
		"太空步中瘟疫由目标整理，继续跳过相遇")
	check.call(game.submit(B, SPRING) and game._state.phase.kind == "awaitingRoll"
		and game.current_actor() == A and not game._state.has("landingPlayerId"), "太空步处理完毕归还出牌人的骰权")


func _encounter() -> void:
	for win in [true, false]:
		var game := _game()
		_place(game, "explosiveTrap", 8)
		_place(game, "pitfallTrap", 3)
		game._state.players[B].position = 8
		game._state.players[A].forcedMovementRoll = 7
		check.call(game.submit(A, ROLL) and game._state.phase.kind == "encounterDecision"
			and game.submit(A, {"type":"chooseEncounterIntent", "side":"a", "intent":"battle"})
			and game._state.phase.battle.hpA == 14, "爆裂扣血先于 PvP 开场")
		var s := game._state
		Pve.finish_battle(s, s.players[A], s.phase.battle, "a" if win else "b", "", r)
		check.call(game.submit(B if win else A, {"type":"choosePvpPenalty","choice":"gold"})
			and game._state.players[A].hp == 14 and game._state.traps.keys() == ["3"]
			and game._state.phase.kind == ("springRoll" if win else "turnComplete"),
			"败退不触发陷阱，回溯不恢复陷阱扣血，仅落地者胜利时继续原格")
	var game := _game()
	_place(game, "explosiveTrap", 3)
	game._state.players[A].position = 3
	check.call(game.submit(A, _card(game, "duelContract")) and game.submit(A, TARGET)
		and game._state.phase.battle.hpA == 20 and game._state.traps.has("3"), "原地决斗不触发落点")
	game = _game()
	_place(game, "plague", 3)
	game._state.players[A].forcedMovementRoll = 2
	game._state.map.tiles[3].type = "unsupported"
	_reject(game, A, ROLL, "原格失败完整回滚，不吞陷阱和卷轴")


func _moonwalk_retreat() -> void:
	var sim := Sim.new([108])
	sim.open(3)
	var game := sim.host._game
	game._state.activePlayerId = A
	game._state.players[B].position = 5
	game._state.players[B].hp = 7
	game._state.map.tiles[3].type = "battle"
	var push := _card(game, "moonwalk")
	var trap := _card(game, "paralysisTrap", {"targetPosition":3})
	sim.host._broadcast()
	check.call(sim.act("a", trap).is_empty() and sim.act("a", push).is_empty() and sim.act("a", TARGET).is_empty()
		and sim.rooms.b.state.phase.kind == "battle" and sim.rooms.b.state.players[B].has("skipNextMovement"),
		"太空步触发麻痹并由目标进入战斗")
	var retreat := {"type":"retreatPve"}
	check.call(not sim.act("a", retreat).is_empty() and not sim.act("c", retreat).is_empty()
		and sim.reconnect("b","back").is_empty() and sim.act("back", retreat).is_empty(),
		"出牌席和旁观者不能代撤退，参战者重连后可以")
	check.call(sim.rooms.c.state.activePlayerId == A and sim.rooms.c.state.phase.kind == "awaitingRoll"
		and sim.rooms.c.state.players[B].hp == 7 and sim.rooms.c.state.players[B].position == 3
		and not sim.rooms.c.state.has("traps") and sim.rooms.c.state.players[B].has("skipNextMovement"),
		"撤退者留在落点，保留生命和麻痹，归还出牌者回合和骰权")
	check.call(sim.reconnect("back", "again").is_empty() and sim.rooms.again.state.players[B].hp == 7
		and sim.rooms.again.state.players[B].position == 3 and sim.rooms.again.state.phase.kind == "awaitingRoll",
		"撤退后重连不回营，也不重新触发落点战斗")


func _room() -> void:
	for count in [2, 3, 4]:
		var sim := Sim.new([108])
		check.call(sim.open(count).is_empty(), "创建 %d 席陷阱对局" % count)
		var game := sim.host._game
		var s := game._state
		s.activePlayerId = A
		s.players[A].scrolls.clear()
		s.players[B].position = 5
		s.map.tiles[3].type = "spring"
		_fill(s.players[B])
		var place := _card(game, "plague", {"targetPosition":3})
		var push := _card(game, "moonwalk")
		sim.host._broadcast()
		check.call(not sim.act("b", place).is_empty() and sim.act("a", place).is_empty(), "规则端校验行动席与选格")
		for room: Dictionary in sim.rooms.values():
			check.call(room.state.traps == {"3":{"kind":"plague","ownerId":A}}, "全席公开放置者、种类和格号")
		check.call(sim.reconnect("b","b0").is_empty() and sim.rooms.b0.state.traps == game._state.traps
			and sim.act("a", push).is_empty() and sim.act("a", TARGET).is_empty(), "放置后重连，太空步触发瘟疫")
		check.call(sim.rooms.b0.state.phase.kind == "handOverflow" and not sim.rooms.a.state.phase.choice.has("cards")
			and not sim.rooms.b0.state.has("traps") and sim.reconnect("b0", "b1").is_empty()
			and sim.rooms.b1.state.phase.choice.cards.size() == 1, "满手重连只收到一张待整理牌")
		check.call(sim.act("b1", {"type":"chooseHandDiscard","instanceIds":["old-0"]}).is_empty()
			and sim.rooms.a.state.phase.kind == "springRoll" and sim.act("b1", SPRING).is_empty()
			and sim.reconnect("b1","b2").is_empty() and not sim.rooms.b2.state.has("traps")
			and sim.rooms.a.state.playerDerived[B].attack == 4 and sim.rooms.b2.state.phase.kind == "awaitingRoll",
			"触发后重连保持虚弱、原回合和骰权，不恢复陷阱")


func _finished_owner() -> void:
	var game := _game()
	_place(game, "explosiveTrap", 3)
	var s := game._state
	s.players[A].position = 64
	Pve.start_battle(s, s.players[A], "boss", "dragon", r, {"stageId":"summit"})
	Pve.finish_battle(s, s.players[A], s.phase.battle, "a", "峰顶巨龙", r)
	var champion: Dictionary = s.players[A].duplicate(true)
	s.players[B].forcedMovementRoll = 2
	check.call(s.finishOrder == [A] and game.current_actor() == B and game.view_for(A).traps.has("3"),
		"放置者登顶后仍能看见旧区的陷阱")
	_reject(game, A, ROLL, "登顶玩家不能代替他人行动")
	check.call(game.submit(B, ROLL) and game._state.players[B].hp == 14 and not game._state.has("traps")
		and game._state.players[A] == champion and game._state.finishOrder == [A],
		"其余旅者踩中生效，首通名次与终局数据不变")
