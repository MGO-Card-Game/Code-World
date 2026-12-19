extends "res://tests/support/catalog_fixture.gd"

const Game = preload("res://scripts/shared/session/local_game.gd")
const Sim = preload("res://tests/support/room_simulation.gd")
const A := "player1"
const B := "player2"
const ROLL := {"type":"rollMovement"}
const SPRING := {"type":"rollSpring"}


func run() -> void:
	_chain()
	_gate()
	_delayed_landing()
	_spring_reconnect()
	_after_roll()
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
		and sim.rooms.back.state.phase.kind == "pveReward" and sim.act("back", {"type":"acknowledgePveReward"}).is_empty()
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
		and game._state.players[B].position == 4 and game._state.phase.kind == "turnComplete",
		"太空步按牌面后退两格，目标不会进店")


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
