extends "res://tests/support/rules_case.gd"

const BattleRound = Pve.BattleRound
const FIXED_ONE := {"fixedRollDice":1, "fixedRollValue":1}


func run() -> void:
	_affix_chances()
	_golem_encounter()
	_elite_affix()
	_rock_armor()
	_cunning()
	_flesh_attacks()
	_bear_rage()
	_thresholds()
	_dragon_strike()


func _monster(kind: String, affix := "") -> BattleRound:
	var state := Game.new(108)._state
	check.call(Pve.start_battle(state, state.players[A], "pve", kind, r, {}, affix), "开战 " + affix + kind)
	state.phase.battle.attacker = "a"
	return BattleRound.new(state, r)


func _affix_chances() -> void:
	# 抽怪后的第二个随机数分别约为 34.62%、35.11%、19.82%、20.07%。
	for sample: Array in [["battle", 1054, true], ["battle", 4279, false], ["elite", 2269, true], ["elite", 4591, false]]:
		var state := Game.new(108)._state
		state.rngSeed = sample[1]
		var tile := {"type":sample[0], "region":"foothill", "id":2}
		check.call(Pve.encounter(state, state.players[A], tile, r)
			and state.phase.battle.has("enemyAffix") == sample[2], "漫游怪 35%、精英怪 20% 的词条判定 " + str(sample))
	var boss := Game.new(108)._state
	boss.rngSeed = 1
	check.call(Pve.encounter(boss, boss.players[A], {"type":"boss", "region":"summit", "enemyId":"dragon"}, r)
		and not boss.phase.battle.has("enemyAffix"), "首领仍不参与词条判定")


func _golem_encounter() -> void:
	for region in ["mountainside", "summit"]:
		var state := Game.new(108)._state
		var player: Dictionary = state.players[A]
		player.scrolls.clear()
		player.baseDefense = 8
		state.rngSeed = 15000
		check.call(Pve.encounter(state, player, {"type":"elite", "region":region, "id":0}, r)
			and state.phase.battle.enemyId == "golem" and not state.phase.battle.has("enemyAffix"),
			region + " 精英格可遇到无词条的石像守卫")
		for i in 100:
			if state.phase.kind != "battle" or not Pve.submit_scroll_choice(state, "a", [], r):
				break
		check.call(state.phase.kind == "pveReward" and state.phase.notice.elite
			and player.stageProgress[region].eliteVictories == 1
			and player.equipment.size() == 1 and player.scrolls.is_empty() and state.phase.notice.scrollOptions.size() == 3,
			region + " 初始攻击无卷轴可击败石像守卫，计入精英胜场并获得装备及三选一")


func _elite_affix() -> void:
	var state := Game.new(108)._state
	var player: Dictionary = state.players[A]
	state.rngSeed = 13871
	check.call(Pve.encounter(state, player, {"type":"elite", "region":"summit", "id":0}, r)
		and state.phase.battle.enemyId == "golem" and state.phase.battle.get("enemyAffix") == "cunning",
		"精英格从本区精英池抽出石像守卫，再抽中狡黠")
	var duel := BattleRound.new(state, r)
	check.call(duel.battle.hpB == 30 and duel.enemy_stats.name == "狡黠的石像守卫", "词条精英增加 2 点生命并显示词条名")
	duel.deal_battle_damage("a", "b", 10, str)
	check.call(duel.battle.hpB == 30 and duel.battle.get("cunningUsed", false), "岩甲减伤后狡黠免除首次伤害")
	duel.deal_battle_damage("a", "b", 10, str)
	check.call(duel.battle.hpB == 25, "狡黠消耗后岩甲继续减伤")


func _rock_armor() -> void:
	var duel := _monster("golem")
	check.call(duel.battle.hpB == 28 and duel.enemy_stats.attack == 3 and duel.enemy_stats.defense == 2, "石像守卫的生命与攻防")
	for pair in [[0,28], [1,27], [5,24], [10,19], [11,8]]:
		duel.deal_battle_damage("a", "b", pair[0], str)
		check.call(duel.battle.hpB == pair[1], "岩甲单次阈值，受到 %d 后剩余 %d" % pair)
	duel = _monster("golem")
	check.call(duel._resolve_scroll_effects(["lightStrike", "heavyStrike", "dragonStrike"], "a", "b", BattleRound.new_roll_modifiers())
		and duel.battle.hpB == 19, "轻击、痛击和巨龙打击经岩甲分别减半并向上取整为 2、3、4 点")
	duel = _monster("golem")
	duel.players.a.baseAttack = 8
	check.call(duel.resolve(FIXED_ONE.merged({"extraAttacks":1}), FIXED_ONE) and duel.battle.hpB == 28 - 3 * r.limits.maxAttacksPerRound
		and duel.state.lastEvents.filter(func(e): return e.type == "battleDamage" and e.amount == 3).size() == r.limits.maxAttacksPerRound,
		"连击每段差值 6，岩甲每次减半至 3")
	for pair in [[0, 17], [1, 23]]:
		duel = _monster("golem")
		duel.players.a.baseAttack = 12
		check.call(duel.resolve(FIXED_ONE.merged({"bonusDamage":1}), FIXED_ONE.merged({"damageReduction":pair[0]}))
			and duel.battle.hpB == pair[1], "岩甲按攻防差值 10 加额外伤害再减伤后的数值判断")
	duel = _monster("golem")
	duel.players.a.baseAttack = 20
	check.call(duel.resolve(FIXED_ONE, FIXED_ONE.merged({"damageCap":10})) and duel.battle.hpB == 23,
		"岩甲在本次伤害上限之后判断")


func _cunning() -> void:
	var duel := _monster("bioSlug", "cunning")
	check.call(not duel.deal_true_damage("b", 6, str) and duel.battle.hpB == 8 and duel.players.a.hp == duel.battle.hpA
		and not duel.battle.get("cunningUsed", false), "真实伤害跳过凝胶质和狡黠，免伤次数保留")
	duel = _monster("bioSlug", "cunning")
	duel.deal_battle_damage("a", "b", 0, str)
	check.call(duel.battle.hpB == 14 and not duel.battle.get("cunningUsed", false), "零伤害保留狡黠")
	duel.deal_battle_damage("a", "b", 11, str)
	check.call(duel.battle.hpB == 14 and duel.battle.get("cunningUsed", false)
		and duel.battle.log.any(func(line): return line.contains("狡黠的")), "凝胶质结算后触发狡黠并写入战斗记录")
	var restored := BattleRound.new(duel.state.duplicate(true), r)
	restored.deal_battle_damage("a", "b", 11, str)
	check.call(restored.battle.hpB == 11 and duel.battle.hpB == 14, "快照恢复后只触发凝胶质，不重复免伤")
	check.call(Pve.start_battle(restored.state, restored.players.a, "pve", "wolf", r, {}, "cunning"),
		"同一玩家再遇狡黠词条")
	duel = BattleRound.new(restored.state, r)
	check.call(duel._resolve_scroll_effects(["lightStrike", "lightStrike"], "a", "b", BattleRound.new_roll_modifiers())
		and duel.battle.hpB == 9 and duel.battle.get("cunningUsed", false), "新战斗重置免伤，两张轻击只挡第一张")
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


func _thresholds() -> void:
	for sample: Array in [["wolf", "cornered", "attack", 3], ["frostWraith", "", "defense", 2],
			["watcherWyvern", "", "attack", 2], ["frostFang", "", "attack", 2]]:
		var duel := _monster(sample[0], sample[1])
		duel.enemy_stats.maxHp = 60
		for hp in [29, 30, 31]:
			duel.battle.hpB = hp
			var mods := BattleRound.new_roll_modifiers()
			var active: bool = hp > 30 if sample[0] == "frostFang" else hp < 30
			check.call(duel._enemy_hooks("beforeRoll", {"dieKind":sample[2], "modifiers":mods})
				and mods.flatBonus == (sample[3] if active else 0), "半血等号不触发 " + sample[0] + " " + str(hp))


func _dragon_strike() -> void:
	for hp: int in [70, 69, 40, 39]:
		for defense: int in [3, 12]:
			var state := Game.new(108)._state
			var hero: Dictionary = state.players[A]
			hero.baseDefense = defense
			Pve.Resources.grant_equipment(state, hero, r, "ashenIronCuirass")
			check.call(Pve.start_battle(state, hero, "boss", "dragon", r), "巨龙阶段对照开战")
			var duel := BattleRound.new(state, r)
			duel.battle.hpB = hp
			duel.battle.attacker = "b"
			state.lastEvents.clear()
			check.call(duel.resolve(FIXED_ONE, FIXED_ONE.merged({"damageReduction":99})), "巨龙阶段结算")
			var attack: Dictionary = state.lastEvents.filter(func(e): return e.type == "attackRolled").front()
			var skills: Array = state.lastEvents.filter(func(e): return e.has("abilitySource"))
			check.call(attack.flatBonus == (4 if hp < 40 else (2 if hp < 70 else 0))
				and attack.sides == (8 if hp < 70 else 6) and skills.size() == int(hp < 40),
				"暴怒与龙击分别严格低于 70 和 40 点 " + str(hp))
			if hp < 40:
				check.call(state.lastEvents.find(skills[0]) < state.lastEvents.find(attack)
					and skills[0].amount == (6 if defense == 3 else 0),
					"掷骰前先减当前防御且最低为零，再减灰铁胸甲，忽略攻防减伤")
			var mods := BattleRound.new_roll_modifiers()
			check.call(duel._enemy_hooks("beforeRoll", {"dieKind":"defense", "modifiers":mods})
				and mods.flatBonus == (-2 if hp < 70 else 0)
				and BattleRound.dice_spec({}, duel.battle, r, "defense", mods).y == (6 if hp < 70 else 8),
				"暴怒调整防御，龙鳞依然生效")
