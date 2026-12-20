extends "res://tests/support/rules_case.gd"

const BattleRound = Pve.BattleRound
const FIXED_ONE := {"fixedRollDice":1, "fixedRollValue":1}


func run() -> void:
	_rock_armor()
	_cunning()
	_flesh_attacks()
	_bear_rage()


func _monster(kind: String, affix := "") -> BattleRound:
	var state := Game.new(108)._state
	check.call(Pve.start_battle(state, state.players[A], "pve", kind, r, {}, affix), "开战 " + affix + kind)
	state.phase.battle.attacker = "a"
	return BattleRound.new(state, r)


func _rock_armor() -> void:
	var duel := _monster("golem")
	check.call(duel.battle.hpB == 22 and duel.enemy_stats.attack == 3 and duel.enemy_stats.defense == 2, "石像守卫只提高生命")
	for pair in [[5,22], [10,22], [11,11]]:
		duel.deal_battle_damage("a", "b", pair[0], str)
		check.call(duel.battle.hpB == pair[1], "岩甲单次阈值，受到 %d 后剩余 %d" % pair)
	check.call(duel._resolve_scroll_effects(["lightStrike", "dragonStrike"], "a", "b", BattleRound.new_roll_modifiers())
		and duel.battle.hpB == 11, "轻击和巨龙打击分别免除，不合并为 14 点")
	duel = _monster("golem")
	duel.players.a.baseAttack = 8
	check.call(duel.resolve(FIXED_ONE.merged({"extraAttacks":1}), FIXED_ONE) and duel.battle.hpB == 22
		and duel.state.lastEvents.filter(func(e): return e.type == "battleDamage" and e.amount == 0).size() == r.limits.maxAttacksPerRound,
		"连击每段差值 6，岩甲每次独立生效")
	for pair in [[0, 11], [1, 22]]:
		duel = _monster("golem")
		duel.players.a.baseAttack = 12
		check.call(duel.resolve(FIXED_ONE.merged({"bonusDamage":1}), FIXED_ONE.merged({"damageReduction":pair[0]}))
			and duel.battle.hpB == pair[1], "岩甲按攻防差值 10 加额外伤害再减伤后的数值判断")
	duel = _monster("golem")
	duel.players.a.baseAttack = 20
	check.call(duel.resolve(FIXED_ONE, FIXED_ONE.merged({"damageCap":10})) and duel.battle.hpB == 22,
		"岩甲在本次伤害上限之后判断")


func _cunning() -> void:
	var duel := _monster("golem", "cunning")
	for amount in [0, 10]:
		duel.deal_battle_damage("a", "b", amount, str)
		check.call(duel.battle.hpB == 24 and not duel.battle.get("cunningUsed", false), "零伤害和岩甲免伤均保留狡黠")
	duel.deal_battle_damage("a", "b", 11, str)
	check.call(duel.battle.hpB == 24 and duel.battle.get("cunningUsed", false)
		and duel.battle.log.any(func(line): return line.contains("狡黠的")), "首次穿透岩甲时触发狡黠并写入战斗记录")
	var restored := BattleRound.new(duel.state.duplicate(true), r)
	restored.deal_battle_damage("a", "b", 11, str)
	check.call(restored.battle.hpB == 13 and duel.battle.hpB == 24, "快照恢复后不重复免伤")
	check.call(Pve.start_battle(restored.state, restored.players.a, "pve", "wolf", r, {}, "cunning"),
		"同一玩家再遇狡黠词条")
	duel = BattleRound.new(restored.state, r)
	check.call(duel._resolve_scroll_effects(["lightStrike", "lightStrike"], "a", "b", BattleRound.new_roll_modifiers())
		and duel.battle.hpB == 8 and duel.battle.get("cunningUsed", false), "新战斗重置免伤，两张轻击只挡第一张")
	duel = _monster("ragingBear", "cunning")
	duel.players.a.baseAttack = 8
	check.call(duel.resolve(FIXED_ONE.merged({"extraAttacks":1}), FIXED_ONE)
		and duel.battle.hpB == 32 - 2 * (r.limits.maxAttacksPerRound - 1), "普通攻击与额外攻击共用首次免伤")


func _flesh_attacks() -> void:
	for first in ["a", "b"]:
		for hp in [21, 22]:
			var duel := _monster("uncannyFlesh")
			duel.battle.attacker = first
			duel.players.a.maxHp = 22
			duel.players.a.hp = hp
			duel.battle.hpA = hp
			for i in 6:
				if not duel.winner.is_empty():
					break
				check.call(duel.resolve(FIXED_ONE, FIXED_ONE), "诡异肉块轮流攻击")
			var rolls: Array = duel.state.lastEvents.filter(func(e): return e.type == "attackRolled" and e.side == "b")
			var guards: Array = duel.state.lastEvents.filter(func(e): return e.type == "defenseRolled" and e.side == "b")
			check.call(rolls.size() == 3 and rolls.map(func(e): return e.flatBonus) == [0,1,2]
				and rolls.map(func(e): return e.total) == [9,10,11]
				and rolls.all(func(e): return e.base == 8 and e.dice == [1] and e.sides == 6)
				and guards.all(func(e): return e.base == 0 and e.total == 1 and e.sides == 6),
				"%s 先攻时膨胀只改自身三次攻击，固定骰点 1，防御保持 0" % first)
			check.call((duel.winner == "b" and duel.battle.hpA == 0 and duel.battle.hpB > 0) if hp == 21
				else (duel.winner == "a" and duel.battle.hpA == 1 and duel.battle.hpB == 0),
				"第三击先判玩家战败，存活时才崩解")
	var stacked := _monster("uncannyFlesh", "cornered")
	stacked.battle.hpB = 30
	stacked.battle.attacker = "b"
	stacked.battle.enemyAttacksPerformed = 1
	check.call(stacked.resolve(FIXED_ONE, FIXED_ONE) and stacked.battle.hpA == 10,
		"第二击的膨胀与濒死反扑叠加，攻击 9 + 3 对防御 2")


func _bear_rage() -> void:
	var duel := _monster("ragingBear")
	duel.battle.attacker = "b"
	duel.players.a.scrolls = [{"kind":"guard", "instanceId":"one"}, {"kind":"guard", "instanceId":"two"}]
	duel.battle.choiceA = {"status":"chosen", "instanceIds":["one","two"]}
	check.call(duel.battle.hpB == 30 and duel.enemy_stats.attack == 5 and duel.enemy_stats.defense == 6
		and duel.resolve(FIXED_ONE, FIXED_ONE), "愤怒的熊新基础属性，玩家使用两张防御卷轴")
	var attacks: Array = duel.state.lastEvents.filter(func(e): return e.type == "attackRolled")
	check.call(attacks.size() == 1 and attacks[0].base == 5 and attacks[0].flatBonus == 2 and attacks[0].total == 8
		and attacks[0].sides == 6, "激怒只叠加一次已用卷轴数量，基础 5 加激怒 2 加骰点 1")
