extends "res://tests/support/rules_case.gd"

const Round = Pve.BattleRound
const Sim = preload("res://tests/support/room_simulation.gd")
const Selectors = Pve.Selectors
const PASS := {"type":"submitScrollChoice", "side":"b", "instanceIds":[]}


func run() -> void:
	_empty_slots()
	_sunder()
	_slash()
	_double_knockout()
	_per_die()
	_prophecy()
	_kings_ring_rolls()
	_kings_ring_costs()
	_kings_ring_room()
	_pve_replay()
	_room_choices()


func _duel(attack: Array, defense: Array = [], gear_a: Array = [], gear_b: Array = [], seed_value := 1) -> Round:
	var s := Game.new(108)._state
	for id in [A, B]:
		var player: Dictionary = s.players[id]
		player.scrolls.clear()
		player.hp = 100
		player.maxHp = 100
		for item in (gear_a if id == A else gear_b):
			Resources.apply_equipment_stats(s, player, {"kind":item, "instanceId":Pve.State.make_instance_id(s,"gear")}, r)
		for kind in (attack if id == A else defense):
			Resources.grant_scroll(s, player, r, kind)
	Pve.start_battle(s, s.players[A], "pvp", B, r)
	s.phase.battle.attacker = "a"
	s.rngSeed = seed_value
	s.lastEvents.clear()
	var duel := Round.new(s, r)
	for side: String in ["a", "b"]:
		var ids: Array = duel.players[side].scrolls.map(func(card): return card.instanceId)
		duel.battle["choice" + side.to_upper()] = {"status":"chosen", "instanceIds":ids}
	return duel


func _events(duel: Round, type: String) -> Array:
	return duel.state.lastEvents.filter(func(event): return event.type == type)


func _empty_slots() -> void:
	var gear := ["shield", "travelerBoots", "charm", "inkBambooBracelet", "longinusSpear"]
	for count in 6:
		var items := gear.slice(0, count)
		var fighter := _duel(["bomb", "bomb", "might"], ["catGrace", "guard"], items, items)
		var bonus := (5 - count) * 2
		check.call(Selectors.playable_scrolls(fighter.players.a, "beforeAttackRoll", fighter.battle, r).size() == 3
			and Selectors.playable_scrolls(fighter.players.b, "beforeDefenseRoll", fighter.battle, r).size() == 2
			and fighter.resolve(), "空槽卷轴含满装可用 " + str(count))
		var attack: Dictionary = _events(fighter, "attackRolled")[0]
		var defense: Dictionary = _events(fighter, "defenseRolled")[0]
		check.call(attack.flatBonus == 2 * bonus + 3 and defense.flatBonus == bonus + 3
			and attack.dice == [1] and defense.dice == [1] and attack.sides == 6 and defense.sides == 6
			and attack.base == (9 if count == 5 else 5), "含两个饰品槽，按张叠加，长枪只改攻击 " + str(count))
		check.call(Catalog.cast_summary("bomb", c.scrolls.bomb, {}, fighter.players.a.equipment).ends_with("攻击总值 +%d" % bonus),
			"亮牌显示当前空槽收益 " + str(count))
		if count < 5:
			var fist := _duel(["punchWind", "bomb"], [], items)
			check.call(Selectors.playable_scrolls(fist.players.a, "beforeAttackRoll", fist.battle, r).size() == 2
				and fist.resolve() and _events(fist, "attackRolled")[0].flatBonus == 8 + bonus, "空手拳风与炸弹叠加 " + str(count))
	var data := r.duplicate(true)
	data.slots.accessory = 3
	check.call(Round.Progress.empty_slots({"equipment":[{"kind":"charm"}]}, data) == 5, "空槽读取规则表的槽位数")


func _sunder() -> void:
	for total: int in [0, 1, 7, 8, 15]:
		var duel := _duel(["sunderArmor", "sunderArmor"], ["guard"], ["shadowlessSword"])
		check.call(duel.resolve({}, {"flatBonus":total - 6}), "两张卸甲 " + str(total))
		var guard: Dictionary = _events(duel, "defenseRolled")[0]
		var half := floori(total / 2.0)
		var expected := 6 - half + 5 if 6 > half else 0
		check.call(guard.beforeSunder == total and guard.total == half and guard.base == 2 and guard.dice == [1]
			and duel.battle.scrollsUsedA == 2 and duel.players.a.scrolls.is_empty() and duel.players.b.baseDefense == 2
			and _events(duel, "battleDamage")[0].amount == expected, "防御总值减半仅一次，比较装备与抵扣取相同值 " + str(total))
	var cloak := _duel(["sunderArmor"], [], [], ["luckyCloak"])
	check.call(cloak.resolve({}, {"fixedRollDice":1,"fixedRollValue":7})
		and _events(cloak, "defenseRolled")[0].total == 4 and _events(cloak, "battleDamage")[0].amount == 6,
		"幸运披风按减半后的总值判定")
	var oni := _duel(["sunderArmor"], [], ["oniBladeAwakened"])
	check.call(oni.resolve({}, {"flatBonus":12}) and _events(oni, "defenseRolled")[0].total == 7
		and _events(oni, "battleDamage")[0].effectiveDefense == 2, "卸甲先减半，里·鬼切再算实际抵扣")


func _slash() -> void:
	var duel := _duel(["sacrificialSlash", "sunderArmor", "sacrificialSlash"], ["guard"], ["oniBladeAwakened","stoneRing"])
	check.call(duel.resolve({"extraAttacks":1, "bonusDamage":2}, {"flatBonus":9, "damageReduction":1}), "舍身斩多段攻击")
	var hits := _events(duel, "battleDamage")
	var guards := _events(duel, "defenseRolled")
	check.call(hits.size() == r.limits.maxAttacksPerRound + 1 and hits[0].amount == 10 and hits[0].effectiveDefense == 0
		and hits[1].targetSide == "a" and hits[1].amount == 7 and hits[1].sacrificialSlash
		and guards.all(func(e): return e.total == floori(e.beforeSunder / 2.0))
		and hits.slice(2).all(func(e): return e.targetSide == "b" and e.effectiveDefense == 0),
		"舍身斩优先于里·鬼切，仅按首击减半后的防御承伤一次，进攻时石之戒指无效")
	for pair in [["blacksmithsApron",6], ["slimeSuit",3], ["wickerVest",9], ["stoneRing",7]]:
		duel = _duel(["sacrificialSlash"], [], [pair[0]], ["slimeSuit"])
		check.call(duel.resolve({}, {"flatBonus":4}) and _events(duel, "battleDamage").map(func(e): return e.amount) == [3, pair[1]],
			"舍身斩双方各走受击流程 " + pair[0])
	duel = _duel(["sacrificialSlash"], ["lastBastion"])
	check.call(duel.resolve({}, {"flatBonus":-3}) and _events(duel, "battleDamage").map(func(e): return e.amount) == [1,0],
		"防御为零也结算受击，最终防线仍限制对手伤害")
	duel = _duel(["sacrificialSlash"], [], ["undyingKingPlate"])
	duel.battle.hpA = 2
	duel.battle.hpB = 1
	check.call(duel.resolve() and duel.winner == "a" and duel.battle.hpA == 50, "先处理不灭王铠再判胜负")
	duel = _duel(["sacrificialSlash","lightStrike"])
	duel.battle.hpB = 1
	check.call(duel.resolve() and duel.winner == "a" and _events(duel,"battleDamage").size() == 1,
		"掷骰前已经决胜，不产生舍身斩的首击代价")


func _double_knockout() -> void:
	for enemy in ["wolf", B]:
		var game := Game.new(108)
		var s := game._state
		var pvp: bool = enemy == B
		s.players[A].scrolls = [{"kind":"sacrificialSlash", "instanceId":"slash"}]
		Pve.start_battle(s, s.players[A], "pvp" if pvp else "pve", enemy, r, {"stageId":"foothill"})
		s.phase.battle.attacker = "a"
		s.phase.battle.hpA = 1
		s.phase.battle.hpB = 1
		if pvp:
			check.call(game.submit(B, PASS), "防守席先提交")
		check.call(game.submit(A, {"type":"submitScrollChoice","side":"a","instanceIds":["slash"]})
			and game._state.lastEvents.any(func(e): return e.type == "battleEnded" and e.winnerSide == "b"),
			"舍身斩双方同时倒下，出牌者落败 " + enemy)
		if pvp:
			check.call(game._state.phase.penalty.winnerId == B, "防守方选择战利品")
		else:
			check.call(game._state.phase.kind != "pveReward" and game._state.players[A].hp == 10, "双倒按战败恢复，不领奖")


func _per_die() -> void:
	for low in [false, true]:
		var gear := ["blackIronGreatsword"] if low else []
		var duel := _duel(["frenzy", "breachDrum"], ["composure"], gear, [], 56)
		check.call(duel.resolve(), "攻防各投两次")
		var attack: Dictionary = _events(duel, "attackRolled")[0]
		var guard: Dictionary = _events(duel, "defenseRolled")[0]
		var cursor := {"rngSeed":56}
		for i in 6:
			Pve.State.roll_die(cursor, 6)
		check.call(attack.perDie.attempts == [[1,6],[6,4]] and attack.perDie.selected == ([0,1] if low else [1,0])
			and attack.perDie.mode == ("lowest" if low else "highest") and attack.dice == ([1,4] if low else [6,6])
			and guard.perDie.attempts == [[4],[1]] and guard.perDie.selected == [0] and guard.dice == [4]
			and duel.state.rngSeed == cursor.rngSeed and _events(duel, "battleDamage").size() == 1,
			"按列取值，取低优先，保留原随机顺序且只结算一次")
	var fixed := _duel(["frenzy"], ["composure"], [], [], 56)
	check.call(fixed.resolve({"fixedRollDice":1, "fixedRollValue":3})
		and _events(fixed,"attackRolled")[0].perDie.selected == [1] and _events(fixed,"attackRolled")[0].dice == [3],
		"先展示逐颗选择，再按定点修正结算")
	var tied := _duel([], ["composure"], [], [], 56)
	check.call(tied.resolve() and not _events(tied,"attackRolled")[0].has("perDie")
		and _events(tied,"defenseRolled")[0].perDie == {"attempts":[[6],[6]],"selected":[0],"mode":"highest"},
		"单掷不带比较信息，平点保留初掷")


func _prophecy() -> void:
	var nested := _duel(["prophecy","frenzy","breachDrum"], [], [], [], 56)
	check.call(nested.resolve(), "预言叠加狂暴")
	var roll: Dictionary = _events(nested, "attackRolled")[0]
	check.call(not roll.has("perDie") and roll.prophecy.attempts[0].perDie.attempts == [[1,6],[6,4]]
		and roll.prophecy.attempts[1].perDie.attempts == [[4,5],[1,1]] and roll.prophecy.selected == 0
		and roll.dice == [6,6], "两组独立保留逐颗取值过程，最终只选一组")
	var duel := _duel(["prophecy","breachDrum","prophecy","might"], ["prophecy","guard"], [], [], 56)
	check.call(duel.resolve(), "攻防同时预言")
	var attack: Dictionary = _events(duel,"attackRolled")[0]
	var defense: Dictionary = _events(duel,"defenseRolled")[0]
	var cursor := {"rngSeed":56}
	for i in 6:
		Pve.State.roll_die(cursor, 6)
	check.call(attack.prophecy.attempts[0].dice == [1,6] and attack.prophecy.attempts[1].dice == [6,4]
		and attack.prophecy.selected == 1 and attack.dice == [6,4] and attack.total == 18
		and defense.dice == [4] and defense.total == 9 and duel.battle.scrollsUsedA == 4 and duel.state.rngSeed == cursor.rngSeed,
		"整组取 10 而非逐颗取 12，加值后结算，重复预言不增加随机数")
	duel = _duel(["prophecy","frenzy","loadedDicePool","rewriteFate","crackedDieFaceLock","precision"], [], ["blackIronGreatsword"], [], 56)
	check.call(duel.resolve() and _events(duel,"attackRolled")[0].prophecy.attempts.all(func(e): return e.dice == [6,4,4])
		and _events(duel,"attackRolled")[0].prophecy.selected == 0, "取低优先、保底、上限与定点均在每组生效，平点取第一组")
	duel = _duel(["prophecy","frenzy","octahedralDieSeal"], ["prophecy","composure"], [], [], 7)
	check.call(duel.resolve({"extraAttacks":1}, {"flatBonus":100})
		and _events(duel,"attackRolled").all(func(e): return e.sides == 8 and e.prophecy.attempts.size() == 2)
		and _events(duel,"defenseRolled").size() == r.limits.maxAttacksPerRound, "每段按最终骰面重新选择整组")
	cursor.rngSeed = 7
	for i in int(r.limits.maxAttacksPerRound) * 8:
		Pve.State.next_random(cursor)
	check.call(duel.state.rngSeed == cursor.rngSeed, "两侧逐颗取高后各掷两组，逐段消耗随机数")
	duel = _duel(["prophecy","reverseScale"], [], [], [], 7)
	check.call(duel.resolve() and _events(duel,"attackRolled")[0].dice == [5,4,3]
		and _events(duel,"battleDamage")[0].amount == 14, "未选中的 [1,1,6] 不触发逆鳞")
	duel = _duel(["prophecy"], ["prophecy"], ["luckySpear"])
	check.call(duel.resolve() and not _events(duel,"attackRolled")[0].has("prophecy")
		and _events(duel,"defenseRolled")[0].has("prophecy"), "幸运之枪锁定攻击骰，防守方的预言照常生效")


func _kings_ring_rolls() -> void:
	var cases := [
		[["precision","loadedDicePool"], [], 1, [4,4,4], 17],
		[["crackedDieFaceLock"], [], 1, [4], 9],
		[["crackedDieFaceLock","octahedralDieSeal"], [], 1, [4], 0],
		[["frenzy"], [], 56, [6], 11],
		[["frenzy"], ["blackIronGreatsword"], 56, [1], 0],
		[["prophecy","breachDrum"], [], 13430, [6,3], 0],
		[["prophecy","breachDrum"], ["twinJadePendant"], 56, [6,4], 17],
		[["prophecy","precision"], ["luckySpear"], 56, [1,4], 0],
		[["precision"], ["luckySpear"], 8672, [3,3], 17],
		[[], ["fateCoin"], 1, [1], 0],
		[[], ["fateCoin"], 8672, [10], 15],
		[["reverseScale","rewriteFate"], [], 1, [6,1,4], 0],
	]
	for args in cases:
		var duel := _duel(args[0], [], ["kingsRing"] + args[1], [], args[2])
		check.call(duel.resolve() and _events(duel,"attackRolled")[0].dice == args[3]
			and _events(duel,"battleDamage")[0].amount == args[4], "戒指只判定生效的逐颗骰点 " + str(args))
	var chain := _duel([], [], ["kingsRing"], [], 1)
	var control := _duel([], [], [], [], 1)
	check.call(chain.resolve({"extraAttacks":1}) and control.resolve({"extraAttacks":1})
		and _events(chain,"battleDamage").map(func(e): return e.amount) == [0,9,9,0]
		and chain.state.rngSeed == control.state.rngSeed, "每段独立判定，低点不中断后续攻击，也不多耗随机数")


func _kings_ring_costs() -> void:
	var duel := _duel(["lightStrike","sacrificialSlash","sunderArmor"], ["guard"], ["kingsRing"], [], 1)
	check.call(duel.resolve({"extraAttacks":1})
		and _events(duel,"battleDamage").map(func(e): return e.amount) == [3,0,3,9,9,0]
		and duel.battle.hpA == 97 and duel.battle.hpB == 79 and duel.battle.scrollsUsedA == 3,
		"低点保留轻击，舍身斩按卸甲后防御总值受击一次，后续攻击重新判定")
	duel = _duel(["sacrificialSlash"], [], ["kingsRing"])
	duel.battle.hpA = 1
	check.call(duel.resolve() and duel.winner == "b" and duel.battle.hpB == 100, "首击低点仍可因舍身斩代价落败")
	duel = _duel(["lightStrike","precision"], [], ["kingsRing"], ["stoneRing"])
	check.call(duel.resolve() and _events(duel,"battleDamage").map(func(e): return e.amount) == [3,2],
		"全高点与先前轻击共用防守方累计上限")
	var s := Game.new(108)._state
	Resources.grant_equipment(s, s.players[A], r, "kingsRing")
	Pve.start_battle(s, s.players[A], "pve", "wolf", r, {}, "cunning")
	var fight := Round.new(s, r)
	fight.battle.attacker = "a"
	s.rngSeed = 1
	check.call(fight.resolve() and not fight.battle.has("cunningUsed"), "PvE 低点不消耗狡黠免伤")
	fight.battle.attacker = "a"
	check.call(fight.resolve({"minimumRoll":4}) and fight.battle.cunningUsed and fight.battle.hpB == fight.enemy_stats.maxHp,
		"PvE 全高点仍会被狡黠免伤")


func _kings_ring_room() -> void:
	for seats in [2, 3, 4]:
		var sim := Sim.new([108])
		sim.open(seats)
		var s := sim.host._game._state
		Resources.grant_equipment(s, s.players[A], r, "kingsRing")
		s.players[A].scrolls = [{"kind":"precision","instanceId":"precise"}]
		Pve.start_battle(s, s.players[A], "pvp", B, r)
		s.phase.battle.attacker = "a"
		s.rngSeed = 1
		sim.host._broadcast()
		var ids := [] if seats == 3 else ["precise"]
		check.call(sim.act("a", {"type":"submitScrollChoice","side":"a","instanceIds":ids}).is_empty()
			and sim.rooms.b.state.phase.battle.choiceA == {"status":"submitted"}
			and sim.act("b", PASS).is_empty(), "房主等双方确认后判王者之戒")
		var hits: Array = sim.host._game._state.lastEvents.filter(func(e): return e.type == "battleDamage")
		check.call(hits.size() == 1 and hits[0].amount == (0 if ids.is_empty() else 9), "房主按最终骰点判定")
		for room: Dictionary in sim.rooms.values():
			var events: Array = room.state.lastEvents.filter(func(e): return e.type == "battleDamage")
			check.call(events.size() == 1 and events[0].attackNote == hits[0].attackNote
				and events[0].amount == hits[0].amount and room.state.players[A].equipment[0].kind == "kingsRing",
				"%d 席参战者和旁观者使用相同公开结果" % seats)
		check.call(sim.reconnect("a","back").is_empty() and sim.rooms.back.state.lastEvents.is_empty()
			and sim.rooms.back.state.phase.battle.log[0].contains(hits[0].attackNote), "回座保留判定理由，不重播扣血")


func _pve_replay() -> void:
	var previous := {}
	for run in 2:
		var game := Game.new(52)
		var s := game._state
		s.players[B].scrolls.clear()
		var ids := []
		for kind in ["sunderArmor", "sacrificialSlash", "prophecy"]:
			Resources.grant_scroll(s, s.players[B], r, kind)
			ids.append(s.players[B].scrolls.back().instanceId)
		Pve.start_battle(s, s.players[B], "pve", "golem", r)
		s.phase.battle.attacker = "a"
		s.rngSeed = 56
		check.call(game.submit(B, {"type":"submitScrollChoice", "side":"a", "instanceIds":ids}), "PvE 三连出牌")
		var battle: Dictionary = game._state.phase.battle
		check.call(battle.hpA == 16 and battle.hpB == 17 and battle.prophecyRolls[0].prophecy.selected == 1
			and battle.prophecyRolls[0].total == 11, "预言选 6，石像守卫防御 8 减到 4，舍身斩造成 11 并承受 4")
		if run == 1:
			check.call(game.snapshot() == previous, "相同种子和行动完整重现两个尝试、随机游标、事件与生命")
		previous = game.snapshot()
		check.call(game.submit(B, {"type":"submitScrollChoice","side":"a","instanceIds":[]})
			and not game._state.phase.battle.has("prophecyRolls")
			and not _attack_event(game._state).has("prophecy"), "换手后清除上一轮的整组重掷记录")


func _room_choices() -> void:
	for seats in [2,3,4]:
		var sim := Sim.new([108])
		sim.open(seats)
		var game := sim.host._game
		var s := game._state
		s.players[A].equipment = [{"kind":"longinusSpear","instanceId":"w","inscription":"punchWind"}]
		s.players[A].scrolls = [{"kind":"prophecy","instanceId":"p"}]
		Pve.start_battle(s, s.players[A], "pvp", B, r)
		s.phase.battle.attacker = "a"
		sim.host._broadcast()
		var copy: Dictionary = s.players[A].scrolls.back()
		var action := {"type":"submitScrollChoice","side":"a","instanceIds":[copy.instanceId]}
		var before := game.snapshot()
		check.call(copy.temporary and copy.kind == "punchWind" and sim.rooms.a.state.viewerPlayableScrollIds.beforeAttackRoll == ["p"]
			and not sim.act("a", action).is_empty() and game.snapshot() == before, "持武器提交拳风副本被房主拒绝，无消耗")
		action.instanceIds = ["p"]
		check.call(sim.act("a", action).is_empty() and sim.rooms.b.state.phase.battle.choiceA == {"status":"submitted"}
			and sim.act("b", PASS).is_empty(), "提交预言后只公开提交状态，等防守方确认后揭晓")
		var event: Dictionary = _attack_event(sim.rooms.a.state)
		check.call(event.has("prophecy") and _attack_event(sim.rooms.b.state) == event and sim.reconnect("a","back").is_empty()
			and sim.rooms.back.state.lastEvents.is_empty() and sim.rooms.back.state.phase.battle.prophecyRolls == [event],
			"%d 席收到相同两组骰点，回座保留已公开的结果且不重播" % seats)


func _attack_event(state: Dictionary) -> Dictionary:
	for event: Dictionary in state.lastEvents:
		if event.type == "attackRolled":
			return event
	return {}
