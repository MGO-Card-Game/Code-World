extends "res://tests/support/catalog_fixture.gd"

const Game = preload("res://scripts/shared/session/local_game.gd")
const Sim = preload("res://tests/support/room_simulation.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Blessings = preload("res://scripts/shared/rules/blessings.gd")
const A := "player1"
const B := "player2"
const ROLL := {"type":"rollMovement"}
const SPRING := {"type":"rollSpring"}


func run() -> void:
	_windrunner()
	_steady_advance()
	_steady_advance_limit()
	_steady_advance_route()
	_steady_advance_room()
	_chain()
	_gate()
	_gate_event_order()
	_delayed_landing()
	_spring_reconnect()
	_after_roll()
	_moonwalk()
	_moonwalk_other()
	_moonwalk_summit()
	_moonwalk_events()
	_moonwalk_room()
	_houndstep_scrolls()
	_houndstep_trade()
	_houndstep_reconnect()
	_timeout()


func _game() -> Game:
	var game := Game.new(108)
	game._state.activePlayerId = A
	game._state.players[A].scrolls.clear()
	return game


func _give(game: Game, kind: String, args := {}) -> Dictionary:
	var id := Game.State.make_instance_id(game._state, "scroll")
	game._state.players[game._state.activePlayerId].scrolls.append({"instanceId":id, "kind":kind})
	return {"type":"useMapScroll", "instanceId":id}.merged(args)


func _windrunner() -> void:
	var game := _game()
	var s := game._state
	var hero: Dictionary = s.players[A]
	Blessings.apply_blessing(s, hero, {"kind":"windrunner", "instanceId":"wind"}, r)
	var view := game.view_for(A)
	check.call(view.playerDerived[A].movementSides == 8 and not view.phase.has("movementChoice")
		and not game.submit(A, ROLL.merged({"distance":4})), "逐风者将移动骰升至 D8，仍须正常掷骰")
	Resources.grant_equipment(s, hero, r, "postRoadBoots")
	Resources.grant_equipment(s, hero, r, "inkBambooBracelet")
	hero.stageProgress.foothill.bossDefeated = true
	Blessings.apply_blessing(s, hero, {"kind":"steadyAdvance", "instanceId":"steady"}, r)
	view = game.view_for(A)
	check.call(view.playerDerived[A].movementSides == 4 and view.playerDerived[A].movementDiceCount == 1
		and view.phase.movementChoice == {"minSteps":1, "maxSteps":4},
		"步步为营锁定 1D4，覆盖逐风者、驿路长靴和墨竹手环的移动加成")
	Blessings.detach_blessing(s, hero, r, "steady")
	check.call(game.submit(A, ROLL) and game._state.lastEvents.any(func(e):
		return e.type == "movementRolled" and e.sides == 10 and e.dice.size() == 2),
		"移除步步为营后，逐风者与驿路长靴、墨竹手环叠加为 2D10")


func _steady_advance() -> void:
	# 装备、减步、实际可选范围。每个整数都用相同起点逐一验证。
	for sample: Array in [
		[[], 0, 1, 4], [["inkBambooBracelet"], 0, 1, 4], [["inkBambooBracelet", "galeBlade"], 0, 1, 4],
		[["galeBlade", "headwindBoots", "inkBambooBracelet", "inkBambooBracelet"], 0, 1, 4],
		[["heavyBulwark"], 0, 1, 4], [["turtleShell"], 0, 1, 4], [["postRoadBoots"], 0, 1, 4],
		[["travelerBoots", "inkBambooBracelet"], 0, 2, 4],
		[["travelerBoots", "inkBambooBracelet"], 2, 1, 2], [[], 2, 1, 2], [[], 8, 1, 1],
	]:
		var game := _game()
		var initial := game._state
		var player: Dictionary = initial.players[A]
		var low: int = sample[2]
		var high: int = sample[3]
		for kind: String in sample[0]:
			Resources.grant_equipment(initial, player, r, kind)
		if sample[0].size() == 4:
			check.call(game.view_for(A).playerDerived[A].movementDiceCount == 5, "武器、鞋具和两个手环原本可叠至 5 颗移动骰")
		check.call(not game.submit(A, ROLL.merged({"distance":low})), "无赐福不能自选步数")
		player.blessings = [{"kind":"steadyAdvance", "instanceId":"steady"}]
		player.nextMovementRollPenalty = sample[1]
		var before := game.snapshot()
		var view := game.view_for(A)
		check.call(view.playerDerived[A].movementSides == 4 and view.playerDerived[A].movementDiceCount == 1
			and view.phase.movementChoice == {"minSteps":low, "maxSteps":high}
			and not game.view_for(B).phase.has("movementChoice") and not game.submit(A, ROLL),
			"步步为营只向行动席开放有效范围，不能改掷随机骰 " + str(sample))
		for bad in [low - 1, high + 1, 1.5, "3", true, null]:
			check.call(not game.submit(A, ROLL.merged({"distance":bad})) and game.snapshot() == before,
				"步步为营拒绝无效步数，不提前扣减 " + str(bad))
		for distance in range(low, high + 1):
			game._state = initial
			initial.map.tiles[1 + distance].type = "spring"
			var move := ROLL.merged({"distance":distance})
			check.call(game.submit(A, move), "步步为营接受合法步数 " + str(distance))
			var s := game._state
			check.call(s.phase.kind == "springRoll" and s.players[A].position == 1 + distance
				and s.movementOrigin == 1 and s.lastMovementRoll == distance and s.rngSeed == before.rngSeed
				and not s.players[A].has("nextMovementRollPenalty") and s.lastEvents[0].type == "playerMoved"
				and s.lastEvents[0].steps == distance and s.history[0].text.contains("步步为营")
				and game.submit(A, SPRING) and game._state.phase.kind == "turnComplete" and not game.submit(A, move),
				"自选步数不掷骰，泉水独立结算并消费本回合骰权 " + str(sample))


func _steady_advance_limit() -> void:
	var game := _game()
	var hero: Dictionary = game._state.players[A]
	Resources.grant_equipment(game._state, hero, r, "postRoadBoots")
	hero.equipment[0].enhanced = true
	var blessing := {"kind":"steadyAdvance", "instanceId":"steady"}
	hero.blessings = [blessing]
	var too_far := _give(game, "remoteDice", {"distance":5})
	var before := game.snapshot()
	check.call(game.view_for(B).playerDerived[A].movementSides == 4
		and not game.submit(A, too_far) and before == game.snapshot(),
		"强化驿路长靴仍为 D4，旁观视图一致，灵活行动不能越界也不消耗卡牌")
	game._state.map.tiles[5].type = "spring"
	check.call(game.submit(A, too_far.merged({"distance":4}, true)) and game.submit(A, SPRING)
		and game.view_for(A).phase.movementChoice.maxSteps == 4, "灵活行动可走 4 步且保留步步为营")
	hero = game._state.players[A]
	Blessings.detach_blessing(game._state, hero, r, "steady")
	check.call(game.view_for(A).playerDerived[A].movementSides == 9 and not game.view_for(A).phase.has("movementChoice")
		and not game.submit(A, ROLL.merged({"distance":4})) and game.submit(A, ROLL),
		"移除步步为营后立即恢复原装备上限和正常掷骰")
	# 构造原本低于 D4 的情况，区分固定上限和只限制最大值。
	var rules := r.duplicate(true)
	rules.limits.movementDie = 4
	var reduced := Game.new(108, {}, [A, B], rules)
	hero = reduced._state.players[reduced._state.activePlayerId]
	Resources.grant_equipment(reduced._state, hero, rules, "turtleShell")
	check.call(reduced.view_for(hero.id).playerDerived[hero.id].movementSides == 2, "龟壳生效时移动骰可低于 D4")
	Blessings.apply_blessing(reduced._state, hero, blessing, rules)
	check.call(reduced.view_for(hero.id).playerDerived[hero.id].movementSides == 4
		and reduced.view_for(hero.id).phase.movementChoice.maxSteps == 4, "步步为营也覆盖低于 4 的移动骰上限")


func _steady_advance_route() -> void:
	var game := _game()
	var hero: Dictionary = game._state.players[A]
	hero.blessings = [{"kind":"steadyAdvance", "instanceId":"steady"}]
	hero.position = 63
	hero.hp = 2
	hero.forcedMovementRoll = 1
	hero.nextMovementRollPenalty = 2
	game._state.map.tiles[34].type = "spring"
	check.call(game.submit(A, _give(game, "remoteDice", {"distance":3})) and game._state.players[A].position == 34
		and game._state.players[A].hp == hero.maxHp and game._state.players[A].stageProgress.mountainside.laps == 1
		and game.submit(A, SPRING), "灵活行动不再加一步，跨营地计圈并保留正常移动机会")
	game._state.map.tiles[35].type = "spring"
	check.call(game.view_for(A).phase.movementChoice == {"minSteps":1, "maxSteps":1}
		and not game.submit(A, ROLL.merged({"distance":2})) and game.submit(A, ROLL.merged({"distance":1}))
		and not game._state.players[A].has("forcedMovementRoll") and not game._state.players[A].has("nextMovementRollPenalty"),
		"绊索和绊马索只限制步步为营的此次移动，最低 1 步")
	game = _game()
	hero = game._state.players[A]
	hero.blessings = [{"kind":"steadyAdvance", "instanceId":"steady"}]
	Resources.grant_equipment(game._state, hero, r, "inkBambooBracelet")
	hero.position = 31
	check.call(game.submit(A, ROLL.merged({"distance":2})) and game._state.phase.kind == "bossGateChoice"
		and game._state.players[A].position == 0 and game._state.lastEvents[0].steps == 1
		and game.submit(A, {"type":"chooseBossChallenge", "challenge":false}) and game._state.phase.kind == "turnComplete",
		"选择两步后守关门可在第一步拦停，放弃挑战后不恢复骰权")


func _steady_advance_room() -> void:
	var sim := Sim.new([108])
	sim.open(3)
	var game := sim.host._game
	game._state.activePlayerId = B
	var hero: Dictionary = game._state.players[B]
	hero.blessings = [{"kind":"steadyAdvance", "instanceId":"steady"}]
	Resources.grant_equipment(game._state, hero, r, "inkBambooBracelet")
	hero.position = 63
	hero.hp = 1
	game._state.map.tiles[34].type = "spring"
	sim.host._broadcast()
	var move := ROLL.merged({"distance":3})
	check.call(not sim.act("a", move).is_empty() and not sim.act("b", ROLL.merged({"distance":0})).is_empty()
		and not sim.act("b", ROLL.merged({"distance":5})).is_empty(), "房主拒绝其他席位和超出 1～4 步的移动")
	check.call(sim.reconnect("b", "back").is_empty(), "步步为营行动席可以重连")
	var bounds: Dictionary = sim.rooms.back.state.phase.movementChoice
	check.call(bounds.minSteps == 1 and bounds.maxSteps == 4 and sim.rooms.c.state.playerDerived[B].movementDiceCount == 1,
		"重连后选点范围和旁观席档案均按 1D4 计算")
	check.call(sim.act("back", move).is_empty() and sim.rooms.c.state.players[B].position == 34
		and sim.rooms.c.state.players[B].hp == hero.maxHp and game._state.players[B].stageProgress.mountainside.laps == 1,
		"步步为营重连后仍可选点，跨圈经过营地照常回血")


func _chain() -> void:
	var game := _game()
	for id: String in c.scrolls:
		if c.scrolls[id].group == "movement":
			check.call(not c.scrolls[id].replacesMovement and "freeMovement" in r.scrolls[id].keywords,
				"移动牌的规则和牌面都保留掷骰机会 " + id)
	for i in range(2, 31):
		game._state.map.tiles[i].type = "spring"
	var player: Dictionary = game._state.players[A]
	player.hp = 1
	player.forcedMovementRoll = 5
	player.nextMovementRollPenalty = 2
	for phase in ["awaitingRoll", "turnComplete"]:
		var start: int = game._state.players[A].position
		for row: Array in [
			["somersault", {}, start + 2], ["leapForward", {}, start + 6],
			["remoteDice", {"distance":2}, start + 8], ["shortRangeTeleportCharm", {"distance":3}, start + 11],
			["retrace", {}, start + 8], ["withinReach", {"distance":1}, start + 9],
			["anywhereDoor", {"targetPosition":20}, 20], ["townPortal", {}, 1],
		]:
			var kind: String = row[0]
			var action := _give(game, kind, row[1])
			var seed_before: int = game._state.rngSeed
			check.call(game.submit(A, action), phase + " 使用 " + kind)
			var s := game._state
			check.call(s.players[A].position == row[2] and s.players[A].scrolls.is_empty()
				and not s.lastEvents.any(func(e): return e.type == "movementRolled") and s.rngSeed == seed_before,
				kind + " 只移动并消耗一张，保留随机序列")
			if kind != "townPortal":
				check.call(s.phase.kind == "springRoll" and game.submit(A, SPRING), kind + " 停留在泉水后独立掷骰")
			s = game._state
			player = s.players[A]
			check.call(s.phase.kind == phase, kind + " 落点结算后保留原有骰权")
			if phase == "awaitingRoll":
				check.call(not s.has("lastMovementRoll") and player.forcedMovementRoll == 5
					and player.nextMovementRollPenalty == 2, kind + " 不消耗固定点数和减步")
			else:
				check.call(s.lastMovementRoll == 3 and s.movementOrigin == 1 and not game.submit(A, ROLL),
					kind + " 不覆盖掷骰记录或再发一次骰子")
			if kind == "somersault" and phase == "awaitingRoll":
				check.call(player.hp == 1 + 4 + s.lastEvents.front().value, "步行只结算落点泉水一次")
		if phase == "awaitingRoll":
			check.call(game.submit(A, ROLL) and game._state.players[A].position == 4
				and game.submit(A, SPRING) and game._state.phase.kind == "turnComplete", "连出八张后正常掷骰，应用固定点数和减步")
	check.call(game._state.players[A].stageProgress.foothill.laps == 2 and game.submit(A, {"type":"endTurn"})
		and game._state.activePlayerId == B, "两次回城各加一圈，按原顺序换手")


func _gate_event_order() -> void:
	var game := _game()
	var hero: Dictionary = game._state.players[A]
	hero.position = 30
	hero.forcedMovementRoll = 6
	hero.nextMovementRollPenalty = 2
	var before: int = game._state.rngSeed
	check.call(game.submit(A, ROLL) and game._state.phase.kind == "bossGateChoice"
		and game._state.rngSeed == before, "固定骰遇到减步与门前拦停不消耗随机数")
	var events: Array = game._state.lastEvents
	check.call(events.map(func(ev): return ev.type) == ["movementRolled", "playerMoved", "narration"]
		and events[0].dice == [6] and events[0].value == 4 and events[1].steps == 2
		and events[1].from == 30 and events[1].to == 0, "按骰面、扣减后步数和实际行程分开发送")
	hero = game._state.players[A]
	check.call(not hero.has("forcedMovementRoll") and not hero.has("nextMovementRollPenalty")
		and game._state.lastMovementRoll == 4 and game._state.movementOrigin == 30, "一次性限制只清理一次，回溯记录保留实际起点和掷骰结果")


func _gate() -> void:
	var game := _game()
	var player: Dictionary = game._state.players[A]
	player.position = 31
	player.hp = 3
	var jump := _give(game, "shortRangeTeleportCharm", {"distance":3})
	game._state.map.tiles[2].type = "spring"
	check.call(game.submit(A, jump) and game._state.players[A].stageProgress.foothill.laps == 0
		and game._state.players[A].hp == 3 and game.submit(A, SPRING)
		and game._state.players[A].hp == 7 + game._state.lastEvents.front().value, "传送跳过守关门和营地，仍结算泉水")
	game._state.players[A].position = 31
	var walk := _give(game, "leapForward")
	check.call(game.submit(A, walk) and game._state.phase.kind == "bossGateChoice"
		and game._state.players[A].position == 0, "正常前进途中会被守关门拦停")
	check.call(game.submit(A, {"type":"chooseBossChallenge", "challenge":false})
		and game._state.phase.kind == "awaitingRoll", "卷轴过门后放弃挑战仍能掷骰")
	var medicine := _give(game, "battlefieldMedicine")
	var home := _give(game, "townPortal")
	check.call(game.submit(A, medicine) and game.submit(A, home) and not game.submit(A, ROLL)
		and game._state.players[A].hp == game._state.players[A].maxHp, "主动放弃移动骰后仍可回城，但不会补骰")


func _delayed_landing() -> void:
	var sim := Sim.new([108])
	sim.open(3)
	var game := sim.host._game
	game._state.activePlayerId = B
	var shop := _give(game, "anywhereDoor", {"targetPosition":6})
	var fight := _give(game, "withinReach", {"distance":1})
	game._state.map.tiles[6].type = "shop"
	game._state.map.tiles[7].type = "battle"
	game._state.players[B].baseAttack = 100
	sim.host._broadcast()
	check.call(sim.act("b", shop).is_empty() and sim.rooms.b.state.phase.kind == "shop"
		and not sim.act("b", fight).is_empty() and not sim.act("b", ROLL).is_empty(), "落点商栈结算中不能插入移动")
	check.call(sim.reconnect("b", "back").is_empty() and sim.act("back", {"type":"leaveShop"}).is_empty()
		and sim.rooms.back.state.phase.kind == "awaitingRoll", "进店后断线回座，离店恢复原骰权")
	check.call(sim.act("back", fight).is_empty() and sim.rooms.c.state.phase.kind == "battle", "连续出牌落在战斗格")
	game._state.phase.battle.attacker = "a"
	game._state.phase.battle.hpB = 1
	check.call(sim.act("back", {"type":"submitScrollChoice", "side":"a", "instanceIds":[]}).is_empty()
		and sim.rooms.back.state.phase.kind == "pveReward"
		and sim.act("back", {"type":"skipPveScroll", "rewardId":sim.rooms.back.state.phase.notice.revealAfterEventId}).is_empty()
		and sim.act("back", {"type":"acknowledgePveReward", "rewardId":sim.rooms.back.state.phase.notice.revealAfterEventId}).is_empty()
		and sim.rooms.c.state.phase.kind == "awaitingRoll" and sim.act("back", ROLL).is_empty(),
		"战斗领奖后本席可掷骰，旁观席同步")


func _spring_reconnect() -> void:
	var sim := Sim.new([108])
	sim.open(3)
	var game := sim.host._game
	game._state.activePlayerId = B
	game._state.players[B].hp = 2
	game._state.map.tiles[3].type = "spring"
	var walk := _give(game, "somersault")
	sim.host._broadcast()
	check.call(sim.act("b", walk).is_empty() and sim.rooms.c.state.phase.kind == "springRoll"
		and not sim.act("a", SPRING).is_empty(), "旁观者可见泉水阶段但不能代掷")
	check.call(sim.reconnect("b", "back").is_empty() and sim.rooms.back.state.players[B].hp == 2
		and sim.act("back", SPRING).is_empty(), "重连后由行动者掷泉水骰")
	var result: Dictionary = sim.rooms.back.state
	check.call(result.phase.kind == "awaitingRoll" and result.lastEvents == sim.rooms.c.state.lastEvents
		and result.players[B].hp == 6 + result.lastEvents.front().value, "各席看到相同点数和回血，原移动骰仍可用")
	check.call(sim.reconnect("back", "again").is_empty() and not sim.act("again", SPRING).is_empty()
		and sim.rooms.again.state.players[B].hp == result.players[B].hp, "结算后回座不能再掷或重复回血")


func _after_roll() -> void:
	var rules := r.duplicate(true)
	rules.pools.regions.foothill.events = [["commerceOutpost", 1]]
	var game := Game.new(108, {}, [A, B], rules)
	var state := game._state
	state.activePlayerId = A
	state.players[A].forcedMovementRoll = 1
	state.players[A].gold = 200
	state.players[B].position = 6
	state.map.tiles[2].type = "spring"
	state.map.tiles[3].type = "event"
	state.map.tiles[4].type = "shop"
	var jump := _give(game, "withinReach", {"distance":1})
	var push := _give(game, "moonwalk")
	check.call(game.submit(A, ROLL) and game.submit(A, SPRING) and game.submit(A, jump) and game._state.phase.kind == "mapEventNotice"
		and game.submit(A, {"type":"acknowledgeMapEvent"}) and game.submit(A, {"type":"chooseMapEventTravel", "accept":true})
		and game._state.phase.kind == "shop" and game.submit(A, {"type":"leaveShop"})
		and game._state.phase.kind == "turnComplete" and not game.submit(A, ROLL), "掷骰后传送触发驿站和商栈，离开不补骰")
	check.call(game.submit(A, push) and game.submit(A, {"type":"chooseScrollTarget", "targetId":B})
		and game._state.players[B].position == 4 and game._state.phase.kind == "shop"
		and game._state.phase.shop.playerId == B and game.current_actor() == B
		and not game.submit(A, {"type":"leaveShop"}) and game.submit(B, {"type":"leaveShop"})
		and game.current_actor() == A and game._state.phase.kind == "turnComplete" and not game.submit(A, ROLL),
		"掷骰后太空步让目标进入商栈，离店交还原行动席，不补骰")


func _cast_moonwalk(game: Game, target: String) -> bool:
	var card := _give(game, "moonwalk")
	return game.submit(A, card) and game.submit(A, {"type":"chooseScrollTarget", "targetId":target})


func _moonwalk() -> void:
	var game := _game()
	var s := game._state
	s.players[A].position = 6
	s.players[A].hp = 1
	s.players[B].position = 4
	s.map.tiles[4].type = "spring"
	s.map.tiles[4].safeZone = false
	check.call(_cast_moonwalk(game, A) and game._state.players[A].scrolls.is_empty()
		and game._state.players[A].position == 4 and game._state.players[A].previousStopPosition == 6
		and game._state.phase.kind == "springRoll" and game._state.lastEvents[0].targetId == A
		and game._state.lastEvents[1].steps == -2, "太空步可选择自己，后退两格只触发泉水，不额外触发相遇")
	check.call(game.submit(A, SPRING) and game._state.players[A].hp >= 6 and game._state.phase.kind == "awaitingRoll"
		and not game.submit(A, SPRING) and not game._state.has("landingPlayerId"), "自己只结算一次落点，保留掷骰机会")
	game._state.players[A].position = 3
	check.call(_cast_moonwalk(game, A) and game._state.players[A].hp == game._state.players[A].maxHp
		and game._state.players[A].position == 1 and game._state.phase.kind == "awaitingRoll", "正好退到营地会休整")
	game._state.players[A].hp = 1
	game._state.map.tiles[31].type = "spring"
	check.call(_cast_moonwalk(game, A) and game._state.players[A].position == 31 and game._state.players[A].hp == 1
		and game._state.players[A].stageProgress.foothill.laps == 0 and game.submit(A, SPRING),
		"跨环退到末格，经过守关门不计圈")
	game._state.players[B].position = 2
	game._state.players[B].hp = 1
	check.call(_cast_moonwalk(game, B) and game._state.players[B].stageProgress.foothill.laps == 1
		and game._state.players[B].hp == 1 and game._state.phase.kind == "bossGateChoice"
		and game.current_actor() == B and game.submit(B, {"type":"chooseBossChallenge", "challenge":false})
		and game.current_actor() == A and game.submit(A, ROLL), "退到守关门按落点计圈，经过营地不回血，目标处理入口后交回行动席")


func _moonwalk_other() -> void:
	var game := _game()
	var s := game._state
	s.players[B].position = 8
	s.players[B].baseAttack = 100
	s.map.tiles[6].type = "battle"
	s.tradeTargets = [B]
	var initial: Dictionary = s.players[A].duplicate(true)
	var hit := {"type":"submitScrollChoice", "side":"a", "instanceIds":[]}
	check.call(_cast_moonwalk(game, B) and game._state.phase.kind == "battle" and game._state.phase.battle.aPlayerId == B
		and game._state.activePlayerId == A and not game.submit(A, hit) and not game.submit(A, ROLL), "太空步的目标进入战斗，出牌者不能代选或抢先移动")
	game._state.phase.battle.attacker = "a"
	game._state.phase.battle.hpB = 1
	check.call(game.submit(B, hit) and game._state.phase.kind == "pveReward" and game.current_actor() == B
		and game.submit(B, {"type":"choosePveScroll", "rewardId":game._state.phase.notice.revealAfterEventId,
			"option":game._state.phase.notice.scrollOptions[0]})
		and game.submit(B, {"type":"acknowledgePveReward", "rewardId":game._state.phase.notice.revealAfterEventId})
		and game._state.players[A] == initial
		and game._state.phase.kind == "awaitingRoll" and game._state.tradeTargets == [B]
		and not game._state.has("landingPlayerId"), "战斗及奖励归落地者，原回合的资源、报价次数和骰权保留")
	game = _game()
	s = game._state
	s.players[B].position = 8
	s.players[B].gold = 500
	s.map.tiles[6].type = "forge"
	Resources.grant_equipment(s, s.players[B], r, "sword")
	var weapon: String = s.players[B].equipment[0].instanceId
	var craft := {"type":"forgeEquipment", "operation":"enhance", "equipmentId":weapon}
	check.call(_cast_moonwalk(game, B) and not game.submit(A, craft) and game.submit(B, craft)
		and game._state.players[B].gold < 500 and game.view_for(B).has("equipmentResale")
		and not game.view_for(A).has("equipmentResale") and game.submit(B, {"type":"leaveForge"})
		and game.current_actor() == A and game._state.turn == 1, "目标独立使用铁匠铺，离开不切换回合")


func _moonwalk_summit() -> void:
	for phase: String in ["awaitingRoll", "turnComplete"]:
		var game := _game()
		var s := game._state
		s.phase.kind = phase
		s.players[B].position = s.map.regions.back().gateIndex + 2
		s.players[B].stageProgress.summit.bossKeyPurchased = true
		s.players[B].baseAttack = 100
		check.call(_cast_moonwalk(game, B) and game.current_actor() == B and game._state.activePlayerId == A
			and game.submit(B, {"type":"chooseBossChallenge", "challenge":true}), "太空步允许其他席位在原回合挑战巨龙")
		game._state.phase.battle.attacker = "a"
		game._state.phase.battle.hpB = 1
		check.call(game.submit(B, {"type":"submitScrollChoice", "side":"a", "instanceIds":[]})
			and game._state.finishOrder == [B] and game.current_actor() == A and game._state.turn == 1
			and not game._state.has("landingPlayerId") and not game._state.has("resumeRollAfterScroll")
			and game._state.phase.kind == phase, "登顶交还原操作，保留出牌前的骰权 " + phase)
		var champion: Dictionary = game._state.players[B].duplicate(true)
		check.call(not game.submit(B, ROLL) and not game.submit(A, Game.EngineRules.Trading.proposal(B, {"gold":1}, {})),
			"冠军不能行动或成为交易对象")
		game._state.players[A].position = champion.position
		for kind: String in ["bodySwap", "caltrop", "disarm", "duelContract", "extortion", "plunder", "tripwire"]:
			var action := _give(game, kind)
			check.call(action.instanceId not in game.view_for(A).viewerPlayableScrollIds.map and not game.submit(A, action),
				"只剩已登顶对手时不能使用 " + kind)
		check.call(game.submit(A, _give(game, "moonwalk")) and game._state.phase.choice.candidateIds == [A]
			and not game.submit(A, {"type":"chooseScrollTarget", "targetId":B}) and game._state.players[B] == champion,
			"太空步只能选择自己，冠军不能再被推离峰顶")


func _moonwalk_events() -> void:
	for kind: String in ["coinRain", "commerceOutpost", "lakeGoddess"]:
		var rules := r.duplicate(true)
		rules.pools.regions.foothill.events = [[kind, 1]]
		var game := Game.new(108, {}, [A, B], rules)
		var s := game._state
		s.activePlayerId = A
		s.players[B].position = 8
		s.players[B].gold = 500
		s.map.tiles[6].type = "event"
		s.map.tiles[7].type = "shop"
		if kind == "lakeGoddess":
			s.players[B].equipment = [{"kind":"sword","instanceId":"sword-b"}]
		check.call(_cast_moonwalk(game, B) and game._state.phase.kind == "mapEventNotice"
			and game.current_actor() == B and not game.submit(A, {"type":"acknowledgeMapEvent"}), "事件选择归后退者 " + kind)
		if kind == "coinRain":
			check.call(game.submit(B, {"type":"rollCoinRain"}) and game._state.players[B].gold > 500
				and game.submit(B, {"type":"acknowledgeMapEvent"}), "金钱雨的骰子和金币交给后退者")
		elif kind == "lakeGoddess":
			var answer := {"type":"chooseLakeGoddess","option":"silver"}
			check.call(not game.submit(A, answer) and game.submit(B, answer)
				and game._state.players[B].equipment[0].lakeAttackBonus == 1 and game._state.players[A].equipment.is_empty()
				and game.submit(B, {"type":"acknowledgeMapEvent"}), "太空步按落地者判断武器、选择并获得加成")
		else:
			check.call(game.submit(B, {"type":"acknowledgeMapEvent"})
				and game.submit(B, {"type":"chooseMapEventTravel", "accept":true})
				and game._state.phase.shop.playerId == B and game._state.players[B].position == 7
				and game.submit(B, {"type":"leaveShop"}), "太空步触发驿站后，后续商栈仍归实际落地者")
		check.call(game._state.activePlayerId == A and game._state.phase.kind == "awaitingRoll"
			and game._state.players[A].position == 1 and not game._state.has("landingPlayerId"), "事件链结束后原行动者继续 " + kind)


func _moonwalk_room() -> void:
	var sim := Sim.new([108])
	sim.open(3)
	var game := sim.host._game
	var s := game._state
	s.activePlayerId = A
	s.players[B].position = 36
	s.players[B].hp = 1
	s.map.tiles[34].type = "spring"
	s.map.tiles[36].type = "spring"
	var push := _give(game, "moonwalk")
	var target := {"type":"chooseScrollTarget", "targetId":B}
	sim.host._broadcast()
	check.call(sim.act("a", push).is_empty() and sim.act("a", target).is_empty()
		and sim.rooms.c.state.activePlayerId == A and sim.rooms.c.state.landingPlayerId == B
		and sim.rooms.c.state.players[B].position == 34 and not sim.act("a", SPRING).is_empty()
		and not sim.act("c", SPRING).is_empty(), "跨地区退到泉水，行动席和旁观席都不能代掷")
	check.call(sim.reconnect("b", "back").is_empty() and sim.rooms.back.state.landingPlayerId == B
		and sim.act("back", SPRING).is_empty() and sim.rooms.a.state.phase.kind == "awaitingRoll"
		and not sim.rooms.a.state.has("landingPlayerId") and sim.rooms.a.state.players[B].hp >= 6, "回座继续结算目标的泉水")
	game._state.players[B].position = 38
	push = _give(game, "moonwalk")
	sim.host._broadcast()
	check.call(sim.act("a", push).is_empty() and sim.act("a", target).is_empty(), "再次跨地区退到泉水")
	sim.host.disconnect_peer("back")
	sim.advance(Sim.Host.GRACE_MS + 1)
	check.call(sim.rooms.a.state.phase.kind == "awaitingRoll" and sim.rooms.a.state.turn == 1
		and game.current_actor() == A and not game._state.has("landingPlayerId") and sim.act("a", ROLL).is_empty(),
		"落地者掉线超时自动结算泉水，不跳过原回合")


func _houndstep_game() -> Game:
	var game := _game()
	var hero: Dictionary = game._state.players[A]
	Resources.grant_equipment(game._state, hero, r, "houndstepBoots")
	hero.previousStopPosition = 4
	for i in range(2, 12):
		game._state.map.tiles[i].type = "spring"
	return game


func _houndstep_scrolls() -> void:
	var targets := {"somersault":{}, "leapForward":{}, "remoteDice":{"distance":2},
		"shortRangeTeleportCharm":{"distance":3}, "retrace":{}, "withinReach":{"distance":1},
		"anywhereDoor":{"targetPosition":5}, "townPortal":{}}
	_same_ids(targets.keys(), c.scrolls.keys().filter(func(id): return c.scrolls[id].group == "movement"), "猎踪靴覆盖全部移动卷轴")
	for kind: String in targets:
		var game := _houndstep_game()
		var first := _give(game, kind, targets[kind])
		var second := _give(game, "townPortal")
		check.call(game.submit(A, first) and (kind == "townPortal" or game.submit(A, SPRING)),
			"猎踪靴可先使用 " + kind)
		if kind == "remoteDice":
			check.call(game._state.players[A].position == 3, "灵活行动仍按自选的两步移动")
		var before := game.snapshot()
		check.call(before.phase.kind == "turnComplete" and not game.submit(A, ROLL) and before == game.snapshot()
			and game.view_for(A).phase.movementRollBlocked, kind + " 落点结束后不能掷骰，拒绝不改变状态")
		check.call(second.instanceId in game.view_for(A).viewerPlayableScrollIds.map and game.submit(A, second)
			and not game.submit(A, ROLL) and game.submit(A, {"type":"endTurn"}) and game.submit(B, ROLL),
			kind + " 之后还能回城、结束回合，下一席正常掷骰")
		game = _houndstep_game()
		var after := _give(game, kind, targets[kind])
		check.call(game.submit(A, ROLL) and game.submit(A, SPRING), "猎踪靴掷出 6 并结算泉水")
		before = game.snapshot()
		var view := game.view_for(A)
		check.call(view.phase.movementScrollBlocked and after.instanceId not in view.viewerPlayableScrollIds.map
			and not game.submit(A, after) and game.snapshot() == before, "先掷骰后界面和规则同时禁用 " + kind)
		var boots: Dictionary = game._state.players[A].equipment.front()
		Resources.remove_equipment_stats(game._state, game._state.players[A], boots.instanceId, r)
		check.call(after.instanceId in game.view_for(A).viewerPlayableScrollIds.map and game.submit(A, after),
			"卸下后可正常使用 " + kind)
	var game := _houndstep_game()
	game._state.players[A].forcedMovementRoll = 1
	game._state.players[A].hp = 1
	var bad := _give(game, "remoteDice", {"distance":7})
	var bandage := _give(game, "firstAidBandage")
	var theft := _give(game, "extortion")
	check.call(not game.submit(A, bad) and game.submit(A, bandage) and game.submit(A, ROLL)
		and game._state.lastEvents.front().dice == [1] and game.submit(A, SPRING),
		"无效出牌和急救绷带不锁骰，绊索仍固定 1 步")
	check.call(game.submit(A, theft) and game.submit(A, {"type":"chooseScrollTarget", "targetId":B})
		and not game.submit(A, _give(game, "townPortal")), "强制移动仍算掷骰，之后可偷金币，不能回城")
	game = _houndstep_game()
	game._state.players[A].hp = 1
	check.call(game.submit(A, _give(game, "battlefieldMedicine")) and game.submit(A, _give(game, "townPortal"))
		and not game.submit(A, ROLL), "主动放弃不算掷骰，仍可用移动卷轴")
	for kind in ["bodySwap", "duelContract", "battlefieldMedicine"]:
		game = _houndstep_game()
		game._state.players[A].hp = 1
		check.call(game.submit(A, _give(game, "somersault")) and game.submit(A, SPRING)
			and game.submit(A, _give(game, kind)) and not game._state.has("resumeRollAfterScroll"),
			"猎踪靴不阻止其他牌代替或放弃尚未用掉的移动骰 " + kind)
		if kind != "battlefieldMedicine":
			check.call(game.submit(A, {"type":"chooseScrollTarget", "targetId":B}), "干扰卷轴选择目标 " + kind)
		check.call(not game.submit(A, ROLL), "代替或放弃后不再补骰 " + kind)


func _houndstep_trade() -> void:
	var game := _houndstep_game()
	game._state.players[B].position = 3
	game._state.players[B].gold = 10
	game._state.map.tiles[3].safeZone = false
	var id: String = game._state.players[A].equipment.front().instanceId
	check.call(game.submit(A, _give(game, "townPortal")) and game.submit(A, _give(game, "somersault"))
		and game.submit(A, {"type":"chooseEncounterIntent", "side":"a", "intent":"greet"})
		and game.submit(B, {"type":"chooseEncounterIntent", "side":"b", "intent":"greet"})
		and game.submit(A, SPRING) and game._state.phase.kind == "turnComplete", "连续出牌后先招呼并结算泉水，猎踪靴限制掷骰")
	var offer := Game.EngineRules.Trading.proposal(B, {"equipmentIds":[id]}, {"gold":1})
	check.call(game.submit(A, offer) and game.submit(B, {"type":"respondTrade", "accept":true})
		and game._state.phase.kind == "awaitingRoll" and game.submit(A, ROLL), "交易走猎踪靴后恢复尚未使用的移动骰")


func _houndstep_reconnect() -> void:
	var sim := Sim.new([108])
	sim.open(3)
	var game := sim.host._game
	game._state.activePlayerId = B
	Resources.grant_equipment(game._state, game._state.players[B], r, "houndstepBoots")
	game._state.map.tiles[6].type = "shop"
	var jump := _give(game, "anywhereDoor", {"targetPosition":6})
	var home := _give(game, "townPortal")
	sim.host._broadcast()
	check.call(sim.act("b", jump).is_empty() and sim.reconnect("b", "back").is_empty()
		and sim.act("back", {"type":"leaveShop"}).is_empty(), "猎踪靴卷轴进店后断线回座并离店")
	check.call(sim.rooms.back.state.phase.get("movementRollBlocked", false) and not sim.act("back", ROLL).is_empty()
		and not sim.rooms.c.state.has("viewerPlayableScrollIds") and sim.act("back", home).is_empty()
		and sim.act("back", {"type":"endTurn"}).is_empty(), "重连保留互斥，可继续用牌或结束，旁观席无操作")
	sim = Sim.new([108])
	sim.open(3)
	game = sim.host._game
	game._state.activePlayerId = B
	Resources.grant_equipment(game._state, game._state.players[B], r, "houndstepBoots")
	game._state.map.tiles[7].type = "spring"
	home = _give(game, "townPortal")
	sim.host._broadcast()
	check.call(sim.act("b", ROLL).is_empty(), "猎踪靴联机掷移动骰")
	var rolled: Dictionary = sim.rooms.c.state.lastEvents.front()
	check.call(rolled.type == "movementRolled" and rolled.dice.size() == 1 and rolled.dice[0] == 6
		and rolled == sim.rooms.b.state.lastEvents.front(), "联机各席看到相同的最高面")
	check.call(sim.act("b", SPRING).is_empty() and sim.reconnect("b", "back").is_empty(), "独立结算泉水后重连")
	var view: Dictionary = sim.rooms.back.state
	check.call(view.phase.get("movementScrollBlocked", false) and home.instanceId not in view.viewerPlayableScrollIds.map
		and not sim.act("back", home).is_empty() and sim.act("back", {"type":"endTurn"}).is_empty(),
		"先掷骰后重连，房间仍拒绝直接提交移动卷轴")


func _timeout() -> void:
	var game := _game()
	game._state.map.tiles[3] = {"id":3, "type":"spring", "label":"泉水", "region":"foothill"}
	game._state.players[B].position = 3
	var walk := _give(game, "somersault")
	check.call(game.submit(A, walk) and game.submit(A, {"type":"chooseEncounterIntent", "side":"a", "intent":"greet"}),
		"卷轴落点先处理玩家相遇")
	game.set_online(B, false)
	check.call(game.handle_disconnect_timeout(B) and game._state.phase.kind == "springRoll" and game.submit(A, SPRING)
		and game._state.phase.kind == "awaitingRoll", "对手超时后结算泉水，保留行动者的移动骰")
	game.set_online(B, true)
	game._state.players[B].skipNextMovement = {"reason":"沼泽"}
	game._state.map.tiles[5].type = "shop"
	var shop := _give(game, "somersault")
	check.call(game.submit(A, shop), "再次出牌进入商栈")
	game.set_online(A, false)
	check.call(game.handle_disconnect_timeout(A) and game._state.activePlayerId == B
		and game._state.phase.kind == "turnComplete" and not game.submit(B, ROLL), "行动者超时后骰权不能转给被跳过的下一席")
