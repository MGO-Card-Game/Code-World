extends SceneTree

const Errors = preload("res://tests/support/engine_errors.gd")
const Journey = preload("res://tests/support/journey_policy.gd")
const RoomTests = preload("res://tests/unit/test_room_host.gd")
const Sim = preload("res://tests/support/room_simulation.gd")
const Timeout = Journey.Game.DisconnectPolicy
var checks := 0
var errors := Errors.new()
var failure := ""
var samples := {}
var trades := {}
var winners := {}
var saw_cunning := false
var equipment_sales := 0
var exchange_counts := {}
var moonwalk_targets := {}
var lake_choices := {}
var reward_actions := {}
var trap_counts := {"trapPlaced":{}, "trapTriggered":{}}
var report := {"mode":"simulation", "platform":OS.get_name(), "godot":Engine.get_version_info().string,
	"versions":Sim.Protocol.versions(), "graceMs":Sim.Host.GRACE_MS, "games":[], "rewards":{},
	"timeouts":{"changed":0, "unchanged":0}}


func _initialize() -> void:
	OS.add_logger(errors)
	_run.call_deferred()


func _run() -> void:
	var folder := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--output="): folder = arg.trim_prefix("--output=")
	RoomTests.new(_check).run()
	report.hostChecks = checks
	print("Multiplayer host: %d checks" % checks)
	for pair in Journey.GAMES:
		if not failure.is_empty(): break
		_game(pair[0], pair[1], folder)
	if failure.is_empty():
		_check(winners.size() == 4 and trades.size() == 3, "缺少胜席或交易报价 " + str([winners, trades]))
		_check(saw_cunning, "缺少狡黠免伤后的联机快照")
		_check(equipment_sales > 0, "缺少主动回收装备的联机回放")
		report.equipmentSales = equipment_sales
		_check(exchange_counts.size() == 4, "卷轴收藏家未覆盖 0～3 张置换 " + str(exchange_counts))
		_check(moonwalk_targets.size() == 2, "太空步缺少自己或其他玩家作为目标的对局")
		report.exchangeCounts = exchange_counts
		_check(lake_choices.size() == 3, "湖中女神三种选择未全部覆盖 " + str(lake_choices))
		report.lakeChoices = lake_choices
		_check(reward_actions.size() == 4, "战利品缺少选牌、跳过、装备或继续操作 " + str(reward_actions))
		report.rewardActions = reward_actions
		for kind in ["pitfallTrap", "plague", "explosiveTrap", "paralysisTrap"]:
			_check(trap_counts.trapPlaced.has(kind) and trap_counts.trapTriggered.has(kind), "缺少放置和触发陷阱的联机回放 " + kind)
		report.traps = trap_counts
		_check(samples.size() == 27 and samples.has("tradeOffer") and samples.has("springRoll") and samples.has("forge") and samples.has("handOverflow") and report.timeouts.changed > 0 and report.timeouts.unchanged > 0,
			"断线样本缺失 " + str(samples))
		report.timeouts.phases = samples.size()
		print("Multiplayer timeouts: %d phases, %d changed, %d unchanged" % [samples.size(), report.timeouts.changed, report.timeouts.unchanged])
	await process_frame
	await process_frame
	OS.remove_logger(errors)
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var passed: bool = failure.is_empty() and errors.count == 0 and orphans == 0 and report.games.size() == Journey.GAMES.size()
	if passed:
		report.runtimeErrors = errors.count
		report.orphanNodes = orphans
		print("Multiplayer report ", JSON.stringify(report))
	print("Multiplayer simulation %s: %s, %d runtime errors, %d orphan nodes" % [
		"PASS" if passed else "FAIL", failure, errors.count, orphans])
	quit(0 if passed else 1)


func _check(ok: bool, description: String) -> void:
	checks += 1
	if not ok and failure.is_empty():
		failure = description
		printerr("FAIL: ", description)


## 每次确认只计一组。主动出售按商栈所在层统计，包含所有来源的常驻卷轴。
func _track_reward(state: Dictionary, action: Dictionary, next: Dictionary, seat: String, rules: Dictionary) -> void:
	var selling: bool = action.type == "sellScrolls"
	if not selling and state.phase.kind != "pveReward":
		return
	var region: String = state.map.tiles[state.players[seat].position].region if selling else state.phase.notice.stageId
	var row: Dictionary = report.rewards.get_or_add(region, {"picked":0, "skipped":0, "offeredSR":0, "offeredPR":0,
		"pickedSR":0, "pickedPR":0, "overflow":0, "saleGold":0, "ordinary":0, "ordinaryPicked":0, "equipmentDrops":0})
	if selling:
		row.saleGold += next.players[seat].gold - state.players[seat].gold
		return
	reward_actions[action.type] = reward_actions.get(action.type, 0) + 1
	_check(next.rngSeed == state.rngSeed, "处理已生成的战利品不再抽取 " + str(action.type))
	if action.type != "acknowledgePveReward": return
	var n: Dictionary = state.phase.notice
	var grades: Array = n.scrollOptions.map(func(kind): return rules.scrolls[kind].rarity)
	if n.rewardTier in ["ordinary", "affixed"]:
		row.ordinary += 1
		row.ordinaryPicked += int(not n.selectedScroll.is_empty())
		row.equipmentDrops += int(n.rewards.any(func(item): return item.resourceType == "equipment"))
	if n.rewardTier == "affixedElite":
		_check("SR" in grades or "PR" in grades, "词条精英候选必须含高品质卷轴")
	if n.rewardTier == "boss":
		_check(grades.all(func(grade): return grade in ["SR", "PR"]), "阶段首领三张卷轴全部高品质")
	var selected: String = "" if n.selectedScroll.is_empty() else rules.scrolls[n.selectedScroll].rarity
	row.skipped += int(selected.is_empty())
	row.picked += int(not selected.is_empty())
	for grade in ["SR", "PR"]:
		row["offered" + grade] += int(grade in grades)
		row["picked" + grade] += int(selected == grade)
	row.overflow += int(next.phase.kind == "handOverflow")
	var cards: Array = n.rewards.filter(func(item): return item.source == "blessing").map(func(item): return item.kind)
	if not selected.is_empty(): cards.push_front(n.selectedScroll)
	var grants: Array = next.lastEvents.filter(func(e): return e.type == "scrollGranted")
	_check(grants.map(func(e): return e.kind) == cards, "所选牌与赐福按顺序各发一次")


## 逐席模拟掉线。双边操作允许任一方超时，其他阶段只能接管当前决策者。
func _timeouts(state: Dictionary, data: Dictionary) -> void:
	var p: Dictionary = state.phase
	if samples.get(p.kind, 0) >= 30: return
	samples[p.kind] = samples.get(p.kind, 0) + 1
	var affected := [Journey.Multi.current_actor(state)]
	match p.kind:
		"gameOver": affected.clear()
		"battle": affected = [p.battle.aPlayerId, p.battle.get("bPlayerId")]
		"encounterChoice": affected = [p.choice.challengerId] + p.choice.opponentIds
		"encounterDecision": affected = [p.encounter.aPlayerId, p.encounter.bPlayerId]
		"tradeOffer": affected = [p.trade.fromId, p.trade.toId]
	for seat in state.turnOrder:
		var label := "%s %s" % [p.kind, seat]
		var draft := state.duplicate(true)
		draft.unavailablePlayerIds.append(seat)
		var before := draft.duplicate(true)
		var after := Timeout.handle_disconnect_timeout(draft, seat, data)
		var changed := not is_same(draft, after)
		_check(draft == before and changed == (seat in affected), "超时修改原状态或接管了错误席位 " + label)
		if changed:
			report.timeouts.changed += 1
			_check(after != before and after.unavailablePlayerIds == [seat] and after.nextEventId >= before.nextEventId,
				"超时结算未推进或遗失离线标记 " + label)
			if p.kind in ["awaitingRoll", "springRoll", "turnComplete", "shop", "forge", "casino", "statGrowthChoice", "bossGateChoice"]:
				if before.has("landingPlayerId"):
					_check(after.turn == before.turn and after.activePlayerId == before.activePlayerId
						and not after.has("landingPlayerId"), "太空步的落地席超时应交回原行动席 " + label)
				else:
					_check((after.turn > before.turn and after.activePlayerId != seat) or (after.phase.kind == "waitingForPlayers" and after.turn == before.turn), "超时未交接或等待 " + label)
		else:
			report.timeouts.unchanged += 1
		_check(is_same(Timeout.handle_disconnect_timeout(state, seat, data), state), "在线席被接管 " + label)


func _game(count: int, seed_value: int, folder: String) -> void:
	var driver := Journey.new(seed_value, count)
	var sim := Sim.new([seed_value])
	failure = sim.open(count)
	if not failure.is_empty(): return
	var start := sim.host.replay()
	var state := Sim.Game.new(seed_value, start.names, start.seats).snapshot()
	var output: FileAccess
	if not folder.is_empty():
		output = FileAccess.open(folder.path_join("game-%d-%d.jsonl" % [count, seed_value]), FileAccess.WRITE)
		if output == null:
			failure = "Cannot write replays in " + folder
			return
		output.store_line(JSON.stringify({"seed":seed_value, "names":start.names, "seats":start.seats}))
	var winner := ""
	var steps := 0
	var accepted := 0
	var seen := {}
	var row := {}
	while failure.is_empty():
		var label := "%d seats seed=%d step=%d %s" % [count, seed_value, steps, state.phase.kind]
		_check(sim.host.snapshot() == state, "房主状态不同 " + label)
		var views := {}
		for room: Dictionary in sim.rooms.values():
			views[room.seat] = room.state
			_check(room.state.get("traps", {}) == state.get("traps", {}), "公开陷阱与房主状态不同 " + label)
			if state.phase.kind == "battle" and state.phase.battle.get("enemyAffix") == "cunning":
				var used: bool = state.phase.battle.get("cunningUsed", false)
				saw_cunning = saw_cunning or used
				_check(room.state.phase.battle.get("cunningUsed", false) == used, "免伤消耗状态不同步 " + label)
			if state.phase.kind == "handOverflow":
				_check(room.state.phase.choice.has("cards") == (room.seat == state.phase.choice.playerId)
					and not room.state.phase.choice.has("resume"), "溢出卷轴只能由收牌席查看 " + label)
			var owner: Dictionary = state.players[room.seat]
			_check(Journey.Game.EngineRules.Hand.count(owner) <= Journey.Game.EngineRules.Hand.limit(owner, driver.rules),
				"常驻手牌未超限 " + label)
			_check(room.state.turn == state.turn and room.state.phase.kind == state.phase.kind
				and room.state.players[room.seat].scrolls == state.players[room.seat].scrolls, "本人视图不同 " + label)
			for id in state.turnOrder:
				if id == room.seat: continue
				_check(room.state.players[id].scrolls == state.players[id].scrolls, "公开手牌或实例编号不一致 " + label)
			if state.phase.kind in ["battle", "encounterDecision"]:
				var decision: Dictionary = room.state.phase.get("battle", room.state.phase.get("encounter", {}))
				for side: String in ["a", "b"]:
					if decision.has(side + "PlayerId") and decision[side + "PlayerId"] != room.seat:
						var choice: Dictionary = decision["choice" + side.to_upper()]
						_check(choice.size() == 1 and choice.status in ["pending", "submitted"], "对方未揭晓的选择泄露 " + label)
		if output:
			row.hash = Journey.digest(state, views)
			output.store_line(JSON.stringify(row))
		if not failure.is_empty(): break
		if steps > Journey.LIMIT:
			failure = "整局步数超限 " + label
			return
		_timeouts(state, driver.rules)
		var kind: String = state.phase.kind
		if kind == "tradeOffer": trades[count] = true
		var action: Dictionary
		var seat: String
		var next := state
		if kind == "gameOver":
			winner = state.phase.winnerId
			winners[winner] = true
			var order: Array = state.finishOrder
			_check(order.size() == count and order.front() == winner and sim.host.is_closed(), "末席通关才关房 " + label)
			for id in state.turnOrder:
				_check(order.count(id) == 1 and state.players[id].stageProgress.summit.bossDefeated,
					"每席仅登顶一次 " + label)
			for room: Dictionary in sim.rooms.values():
				_check(room.status == "finished" and room.state.finishOrder == order and room.has("enemyKills"),
					"关房前各席收到完整战绩 " + label)
			break
		_check(not sim.host.is_closed() and state.activePlayerId not in state.finishOrder,
			"仍有玩家登山时房间和当前行动席有效 " + label)
		if not seen.has(kind):
			seen[kind] = true
			seat = Journey.Multi.current_actor(state)
			action = {"type":"rollMovement" if kind == "turnComplete" else "endTurn"}
		else:
			var choice := driver.choose(state, accepted)
			if choice.is_empty():
				failure = "找不到下一手 " + label
				return
			seat = choice.seat
			action = choice.action
			next = choice.next
		var before := sim.deliveries
		var expected := not is_same(next, state)
		if expected:
			_track_reward(state, action, next, seat, driver.rules)
			for id in state.finishOrder:
				_check(next.players[id] == state.players[id], "登顶后战绩冻结 " + label)
			for event: Dictionary in next.lastEvents:
				if trap_counts.has(event.type):
					var counts: Dictionary = trap_counts[event.type]
					counts[event.kind] = counts.get(event.kind, 0) + 1
		if expected and kind == "scrollTargetChoice" and state.phase.choice.scrollKind == "moonwalk":
			moonwalk_targets[action.targetId == seat] = true
			_check(next.turn == state.turn and next.activePlayerId == seat, "太空步不转交回合 " + label)
			var moved: bool = next.lastEvents.any(func(e: Dictionary) -> bool:
				return e.type == "playerMoved" and e.playerId == action.targetId and e.get("steps") == -2)
			_check(moved, "太空步目标沿环路后退两格 " + label)
		if expected and action.type == "chooseLakeGoddess":
			lake_choices[action.option] = lake_choices.get(action.option, 0) + 1
			_check(next.rngSeed == state.rngSeed and next.phase.notice.lakeResult.option == action.option,
				"湖中女神不检定，结果与选择一致 " + label)
		if expected and action.type == "sellEquipment":
			equipment_sales += 1
			_check(next.players[seat].equipment.size() == state.players[seat].equipment.size() - 1
				and next.players[seat].gold > state.players[seat].gold and next.rngSeed == state.rngSeed, "回收装备结算错误 " + label)
		if expected and action.type == "exchangeEventScrolls":
			var count_key := str(action.instanceIds.size())
			exchange_counts[count_key] = exchange_counts.get(count_key, 0) + 1
			_check(next.players[seat].scrolls.size() == state.players[seat].scrolls.size()
				and next.players[seat].gold == state.players[seat].gold, "置换不改变手牌数量和金币 " + label)
		var error := sim.act(sim.peer_for(seat), action)
		_check(error.is_empty() == expected and sim.deliveries - before == (count if expected else 0),
			"操作回执或广播数不符 " + label + str(action) + error)
		steps += 1
		if expected: accepted += 1
		state = next
		row = {"seat":seat, "action":action, "accepted":expected}
	if not failure.is_empty(): return
	_check(sim.host.is_closed() and sim.seeds.is_empty() and sim.replay_matches(), "重放结果不一致 seed=%d" % seed_value)
	if output:
		output.store_line(JSON.stringify({"end":true, "steps":steps, "accepted":accepted}))
		output.close()
	report.games.append({"seats":count, "seed":seed_value, "requests":steps, "accepted":accepted,
		"winner":winner, "finishOrder":state.finishOrder, "roomClosed":sim.host.is_closed(), "maxPacketBytes":sim.max_size, "replayMatches":true})
	print("Multiplayer game: %d seats, seed %d, %d requests (%d accepted), %s won, all finished + room closed, max packet %d bytes" % [
		count, seed_value, steps, accepted, winner, sim.max_size])
