extends "res://tests/support/rules_case.gd"

const Draft = Pve.PveRewards
const Random = Pve.Random
const Hand = Resources.Hand


func run() -> void:
	_draw()
	_choices()
	_batch()
	_timeout()


func _draw() -> void:
	var none := {"N":100,"R":0,"SR":0,"PR":0}
	var premium := {"N":0,"R":0,"SR":0,"PR":100}
	var limited := r.duplicate(true)
	var pr: Array = r.pools.scrolls.filter(func(k): return r.scrolls[k].rarity == "PR").slice(0, 3)
	limited.pools.scrolls = pr + r.pools.scrolls.filter(func(k): return r.scrolls[k].rarity == "SR")
	var complete := Draft.draw_scrolls({"rngSeed":108}, premium, "SR", limited)
	_same_ids(complete, pr, "三张 PR 不重复，不替换已有 PR")
	var fixed := {}
	for s in range(1, 21):
		var cursor := {"rngSeed":s}
		var expected := cursor.duplicate()
		for i in 3: Random.unit(expected)
		var index := Random.index(expected, 3)
		fixed[index] = true
		for i in 3: Random.unit(expected)
		var cards := Draft.draw_scrolls(cursor, none, "SR", r)
		var grades := ["N", "N", "N"]
		grades[index] = "SR"
		check.call(cards.map(func(k): return r.scrolls[k].rarity) == grades and cursor == expected,
			"先抽三档，全低档仅随机补一个 SR，再抽牌 " + str(s))
		var plain := {"rngSeed":s}
		var floor_cursor := plain.duplicate()
		var weights: Dictionary = r.economy.stageRewards.mountainside.scrollChoices.boss
		check.call(Draft.draw_scrolls(plain, weights, "", r) == Draft.draw_scrolls(floor_cursor, weights, "SR", r)
			and plain == floor_cursor, "已有高品质时保底不消耗随机数")
	check.call(fixed.size() == 3, "三个位置均可得到保底")
	for count in [0, 1, 2]:
		limited.pools.scrolls = pr.slice(0, count)
		var invalid := {"rngSeed":1}
		check.call(Draft.draw_scrolls(invalid, premium, "", limited).is_empty() and invalid.rngSeed == 1
			and invalid._ruleRejection.reason.contains("PR"), "候选不足在抽取前报告缺少的品质 " + str(count))


func _win(count: int, full_slots: bool, boss := false) -> Game:
	var game := Game.new(108)
	var state := game._state
	state.activePlayerId = A
	var player: Dictionary = state.players[A]
	player.scrolls.clear()
	for i in count:
		player.scrolls.append({"kind":"guard","instanceId":"old-%d" % i})
	player.blessings = [{"kind":"warTycoon","instanceId":"blessing-1"}]
	if full_slots:
		for kind in ["sword","shield","stormstepBoots","blackSunShard","fateCrown"]:
			Resources.grant_equipment(state, player, r, kind)
	var fight := {"enemyId":"razorbackAlpha","kind":"pve","stageId":"foothill","enemyAffix":"honed"}
	if boss:
		fight = {"enemyId":"banditChief","kind":"boss","stageId":"foothill"}
	state.lastEvents.clear()
	check.call(Pve.finish_battle(state, player, fight, "a", r.enemies[fight.enemyId].name, r)
		and state.phase.kind == "pveReward", "准备领奖")
	return game


func _choices() -> void:
	var game := _win(5, true)
	var state := game.snapshot()
	var n: Dictionary = state.phase.notice
	var id: int = n.revealAfterEventId
	var pick := {"type":"choosePveScroll","rewardId":id,"option":n.scrollOptions[0]}
	var skip := {"type":"skipPveScroll","rewardId":id}
	var equip := {"type":"choosePveEquipment","rewardId":id}
	var ack := {"type":"acknowledgePveReward","rewardId":id}
	for action: Dictionary in [pick, skip, equip, ack]:
		_reject(game, B, action, "非领奖席不能代操作")
		_reject(game, A, action.merged({"rewardId":id - 1}, true), "拒绝旧奖励请求")
		_reject(game, A, action.merged({"rewardId":str(id)}, true), "奖励编号类型错误")
		_reject(game, A, {"type":action.type}, "缺少奖励编号")
	for kind in ["", "gameMeat", "unknown", null, 0, n.scrollOptions]:
		_reject(game, A, pick.merged({"option":kind}, true), "只能选本组三张之一")
	_reject(game, A, pick.merged({"instanceId":"untrusted"}))
	_reject(game, A, equip.merged({"replaceInstanceId":"missing"}))
	_reject(game, A, {"type":"chooseEquipment"})
	_reject(game, A, ack)
	check.call(game.submit(A, pick) and game._state.rngSeed == state.rngSeed and game._state.players == state.players
		and game._state.nextInstanceId == state.nextInstanceId and game._state.lastEvents.is_empty(),
		"选择锁定但不入手，不消耗随机数或创建实例")
	_reject(game, A, ack, "尚未处理装备")
	_reject(game, A, pick)
	_reject(game, A, skip)
	check.call(game.submit(A, equip) and game._state.phase.notice.selectedScroll == pick.option
		and game._state.phase.notice.scrollOptions == n.scrollOptions and game._state.phase.notice.equipmentDeclined,
		"先选卷轴后回收装备，保留结果")
	_reject(game, A, equip)
	_reject(game, A, ack.merged({"rewardId":id - 1}, true))
	check.call(game.submit(A, ack) and game._state.phase.kind == "turnComplete"
		and game._state.players[A].scrolls.slice(-2).map(func(c): return c.kind) == [pick.option, n.rewards.back().kind]
		and game._state.lastEvents.filter(func(e): return e.type == "scrollGranted").size() == 2
		and game._state.rngSeed == state.rngSeed, "继续只发所选与赐福，不重抽")
	_reject(game, A, ack)


func _batch() -> void:
	for count in [24, 25]:
		for take in [false, true]:
			for boss in [false, true]:
				var game := _win(count, true, boss)
				var notice: Dictionary = game._state.phase.notice
				var id: int = notice.revealAfterEventId
				var action := {"type":"skipPveScroll","rewardId":id}
				var kinds := [notice.rewards.back().kind]
				if take:
					action = {"type":"choosePveScroll","rewardId":id,"option":notice.scrollOptions[2]}
					kinds.push_front(action.option)
				var next := "statGrowthChoice" if boss else "turnComplete"
				check.call(game.submit(A, {"type":"choosePveEquipment","rewardId":id}) and game.submit(A, action)
					and not game._state.has("pendingHands") and game.submit(A, {"type":"acknowledgePveReward","rewardId":id}),
					"满槽装备和预抽卷轴完成后才判断手牌上限")
				if count + kinds.size() > 25:
					var phase: Dictionary = game._state.phase
					check.call(phase.kind == "handOverflow" and phase.choice.cards.map(func(c): return c.kind) == kinds
						and not game.view_for(B).phase.choice.has("cards") and not game.view_for(B).phase.choice.has("resume"),
						"只整理已领取的新牌，未选中候选不占容量")
					var discard := ["old-0","old-1"].slice(0, count + kinds.size() - 25)
					check.call(game.submit(A, {"type":"chooseHandDiscard","instanceIds":discard}), "批量取舍")
				check.call(game._state.phase.kind == next and Hand.count(game._state.players[A]) == 25
					and game._state.players[A].scrolls.slice(-kinds.size()).map(func(c): return c.kind) == kinds,
					"只整理一次，保留未跳过的卷轴，恢复原流程")


func _timeout() -> void:
	for count in [24, 25]:
		for take in [false, true]:
			var game := _win(count, true, true)
			var n: Dictionary = game._state.phase.notice
			if take:
				game.submit(A, {"type":"choosePveScroll","rewardId":n.revealAfterEventId,"option":n.scrollOptions[0]})
			var expected: String = n.scrollOptions[0] if take else n.rewards.back().kind
			var hp: int = game._state.players[A].maxHp
			game.set_online(A, false)
			check.call(game.handle_disconnect_timeout(A) and game._state.activePlayerId == B
				and not game._state.has("pendingHands") and game._state.players[A].maxHp > hp
				and Hand.count(game._state.players[A]) == 25 and (count == 25 or game._state.players[A].scrolls.back().kind == expected),
				"断线托管按顺序保留装得下的牌，处理满槽和首领成长后交接")
