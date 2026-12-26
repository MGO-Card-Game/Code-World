extends "res://tests/support/catalog_fixture.gd"

const Game = preload("res://scripts/shared/session/local_game.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Hand = preload("res://scripts/shared/rules/scroll_hand.gd")
const Trading = preload("res://scripts/shared/rules/trading.gd")
const Round = Pve.BattleRound
const A := "player1"
const B := "player2"
const C := "player3"


func run() -> void:
	_dice_scrolls()
	_direct_damage()
	_mutual_pvp()
	_mutual_pve()
	_attack_pool()
	_hand_thresholds()
	_windrunner()
	_opening()
	_handover()
	_public_draw()
	_rejected_actions()


## 高防御抵消全部攻防差，便于单独核对攻击骰达到上限时触发的额外伤害。
func _dice_duel(attack: Array, defense: Array, seed: int, weapon := "") -> Dictionary:
	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	var rival: Dictionary = state.players[B]
	rival.baseDefense = 200
	hero.scrolls.clear()
	rival.scrolls.clear()
	if not weapon.is_empty():
		Pve.Resources.grant_equipment(state, hero, r, weapon)
	for kind: String in attack:
		Pve.Resources.grant_scroll(state, hero, r, kind)
	for kind: String in defense:
		Pve.Resources.grant_scroll(state, rival, r, kind)
	Pve.start_battle(state, hero, "pvp", B, r)
	state.phase.battle.attacker = "a"
	state.rngSeed = seed
	state.lastEvents.clear()
	var ids := func(card: Dictionary) -> String: return card.instanceId
	check.call(Pve.submit_scroll_choice(state, "a", hero.scrolls.map(ids), r)
		and Pve.submit_scroll_choice(state, "b", rival.scrolls.map(ids), r), "攻防卷轴结算 " + str([attack, defense]))
	var result := {"log": "\n".join(state.phase.battle.log), "events":state.lastEvents, "rng":state.rngSeed}
	for event: Dictionary in state.lastEvents:
		result[event.type] = event
	return result


func _dice_scrolls() -> void:
	check.call(c.scrolls.rewriteFate.description == "本次攻击总值或防御总值 +5，首颗骰取上限值。"
		and c.scrolls.reverseScale.description.contains("本次伤害 +6")
		and r.scrolls.reverseScale.timings == ["beforeAttackRoll"], "突破与逆鳞的卡面和出牌时机")
	var pool := _dice_duel(["loadedDicePool"], ["loadedDicePool"], 1)
	check.call(pool.attackRolled.dice == [1, 1, 4] and pool.defenseRolled.dice == [1, 4, 2]
		and pool.attackRolled.flatBonus == 0 and pool.defenseRolled.flatBonus == 0, "满载骰池攻防仍各多掷两颗")
	var order: Array = pool.events.map(func(ev): return ev.type)
	check.call(order == ["scrollConsumed", "scrollConsumed", "attackRolled", "defenseRolled", "battleDamage", "battleRoundAdvanced"]
		and pool.events[0].playerId == A and pool.events[1].playerId == B and pool.attackRolled.side == "a"
		and pool.defenseRolled.side == "b" and pool.battleRoundAdvanced.attacker == "b", "先攻后守消耗，再依次掷骰、伤害与换手")
	var cursor := {"rngSeed":1}
	for i in 6:
		Game.State.roll_die(cursor, 6)
	check.call(pool.rng == cursor.rngSeed, "双方各三骰恰好推进六次随机序列")
	var stable := _dice_duel(["rewriteFate"], ["rewriteFate", "fate"], 1)
	check.call(stable.attackRolled.dice == [6] and stable.attackRolled.flatBonus == 5
		and stable.defenseRolled.dice == [20] and stable.defenseRolled.flatBonus == 5,
		"突破不加骰数，按最终面数锁定首骰，并为当前攻防加 5")
	cursor.rngSeed = 1
	Game.State.roll_die(cursor, 6)
	Game.State.roll_die(cursor, 20)
	check.call(stable.rng == cursor.rngSeed and stable.events[0].kind == "rewriteFate" and stable.events[1].kind == "rewriteFate"
		and stable.events[2].kind == "fate", "取上限值仍消耗双方骰子，按提交顺序消耗防守牌")
	var miss := _dice_duel(["reverseScale"], [], 1)
	check.call(miss.attackRolled.dice == [1, 1, 4] and miss.battleDamage.amount == 0
		and not miss.log.contains("逆鳞触发"), "逆鳞只检查单颗骰是否达到上限，合计为 6 不算触发")
	var hit := _dice_duel(["reverseScale"], [], 7)
	check.call(hit.attackRolled.dice == [1, 1, 6] and hit.battleDamage.amount == 6
		and hit.attackRolled.flatBonus == 0, "末颗骰达到上限也触发逆鳞，额外伤害不加到攻击总值")
	for guard in ["dodge", "thickArmor"]:
		var reduced := _dice_duel([], [guard], 1)
		check.call(reduced.battleDamage.amount == 0, guard + " 减伤不产生负伤害")
	var multiple := _dice_duel(["reverseScale"], ["dodge"], 56)
	check.call(multiple.attackRolled.dice == [1, 6, 6] and multiple.battleDamage.amount == 3
		and multiple.log.count("逆鳞触发") == 1, "多颗骰达到上限只加一次，仍被闪避减免")
	for pair in [["reverseScale", "rewriteFate"], ["rewriteFate", "reverseScale"]]:
		var combo := _dice_duel(pair + ["fate"], [], 1)
		check.call(combo.attackRolled.dice == [20, 1, 13] and combo.attackRolled.flatBonus == 5
			and combo.battleDamage.amount == 6, "突破锁定 D20 触发逆鳞，与出牌顺序无关")
	check.call(c.scrolls.lastBastion.name == "最终防线" and c.scrolls.lastBastion.rarity == "PR"
		and c.scrolls.lastBastion.description == "本轮每次受到攻击时，最多受到 1 点伤害。", "最终防线的品质和卡面")
	var crown := _dice_duel(["reverseScale"], ["lastBastion"], 1, "fateCrown")
	check.call(crown.attackRolled.dice == [6, 1, 4] and crown.log.contains("逆鳞触发")
		and crown.battleDamage.amount == 1, "命运王冠可触发逆鳞，最终防线仍限制伤害")
	check.call(crown.battleRoundAdvanced.round == 2 and crown.battleRoundAdvanced.attacker == "b",
		"打出最终防线后，下一轮正常转为攻击方")
	var stacked := _dice_duel(["reverseScale", "reverseScale"], [], 56)
	check.call(stacked.attackRolled.dice.size() == 5 and stacked.battleDamage.amount == 12,
		"两张逆鳞的骰数和伤害分别叠加，每张只触发一次")
	var spear := _dice_duel(["rewriteFate", "reverseScale"], [], 8224, "luckySpear")
	check.call(spear.attackRolled.dice == [3, 3] and spear.attackRolled.flatBonus == 5 and spear.battleDamage.amount == 0,
		"幸运之枪仍锁定原始 2D4，保留突破的固定加值，双骰翻倍不算单颗骰达到上限")


func _direct_damage() -> void:
	for kind: String in ["lightStrike", "dragonStrike", "heavyStrike"]:
		var info: Dictionary = c.scrolls[kind]
		var amount: int = {"lightStrike":3, "dragonStrike":8, "heavyStrike":5}[kind]
		check.call(info.description == "向对方造成 %d 点伤害。" % amount, "独立结算的伤害使用通用术语 " + kind)
		for timing: String in r.scrolls[kind].timings:
			var state := Game.new(108)._state
			var hero: Dictionary = state.players[A]
			var target: Dictionary = state.players[B]
			target.baseDefense = 20
			Pve.Resources.grant_equipment(state, target, r, "shield")
			hero.scrolls = [{"kind":kind, "instanceId":"hit"}]
			Pve.start_battle(state, hero, "pvp", B, r)
			state.phase.battle.attacker = "a" if timing == "beforeAttackRoll" else "b"
			check.call(Pve.submit_scroll_choice(state, "a", ["hit"], r) and Pve.submit_scroll_choice(state, "b", [], r),
				"按允许的时机打出 " + kind + timing)
			var hits: Array = state.lastEvents.filter(func(e): return e.type == "battleDamage")
			check.call(hits.size() == 2 and hits[0].targetSide == "b" and hits[0].amount == amount,
				"直接伤害无视高防御，双方存活继续攻防 " + kind + timing)
	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	hero.scrolls = [{"kind":"dragonStrike", "instanceId":"fang", "temporary":true}]
	var temp := Catalog.held_scroll_info(hero.scrolls.front())
	check.call(temp.description.contains("8 点伤害") and Catalog.detail_text(temp).contains(Catalog.rule_term_info("damage").rule),
		"临时巨龙打击沿用常驻牌的伤害术语及释义")
	Pve.start_battle(state, hero, "pve", "wolf", r)
	state.phase.battle.attacker = "a"
	var healthy := state.duplicate(true)
	check.call(Pve.submit_scroll_choice(healthy, "a", ["fang"], r)
		and healthy.lastEvents.any(func(e): return e.type == "battleDamage" and e.targetSide == "b" and e.hpBefore == 10 and e.hpAfter == 2)
		and healthy.lastEvents.any(func(e): return e.type == "attackRolled"),
		"临时巨龙打击将满血山狼打到 2 点生命，继续掷骰")
	state.phase.battle.hpB = 8
	check.call(Pve.submit_scroll_choice(state, "a", ["fang"], r) and state.phase.kind == "pveReward"
		and not state.lastEvents.any(func(e): return e.type in ["attackRolled", "defenseRolled"]),
		"巨龙打击击败剩余 8 点生命的山狼，不再掷攻防骰")


func _mutual_pvp() -> void:
	var info: Dictionary = c.scrolls.mutualDestruction
	check.call(info.description.contains("双方各失去 20 点生命") and info.description.contains("出牌者获胜")
		and not info.description.contains("掷骰前伤害"), "同归于尽卡面说明固定扣血与同时倒下的胜负")
	# 两席均可作为出牌者，防御方先提交也不影响结果。
	for side in ["a", "b"]:
		var other := "b" if side == "a" else "a"
		var caster := A if side == "a" else B
		var rival := B if side == "a" else A
		for pair in [[20,20], [1,9], [21,20], [20,21], [25,25]]:
			var game := Game.new(108)
			var state := game._state
			var source: Dictionary = state.players[caster]
			var target: Dictionary = state.players[rival]
			for player: Dictionary in [source, target]:
				player.maxHp = 25
				player.baseDefense = 30
				player.scrolls.clear()
				Pve.Resources.grant_equipment(state, player, r, "undyingKingPlate")
				Pve.Resources.grant_equipment(state, player, r, "stoneRing")
			source.hp = pair[0]
			target.hp = pair[1]
			Pve.Resources.grant_scroll(state, source, r, "mutualDestruction")
			Pve.start_battle(state, state.players[A], "pvp", B, r)
			state.phase.battle.attacker = side
			var label := "同归于尽 %s %s" % [side, pair]
			check.call(game.submit(rival, {"type":"submitScrollChoice","side":other,"instanceIds":[]})
				and game.submit(caster, {"type":"submitScrollChoice","side":side,"instanceIds":[source.scrolls[0].instanceId]}), label)
			state = game._state
			var hits: Array = state.lastEvents.filter(func(e): return e.type == "battleDamage")
			check.call(hits.size() >= 2 and hits[0].targetSide == side and hits[1].targetSide == other
				and hits[0].hpAfter == maxi(0, pair[0] - 20) and hits[1].hpAfter == maxi(0, pair[1] - 20)
				and state.players[caster].hp == pair[0] and state.players[rival].hp == pair[1]
				and state.players[caster].scrolls.is_empty(), label + " 双方各扣 20，不受防御、石之戒指或不灭王铠影响，地图生命不变")
			var rolled: bool = state.lastEvents.any(func(e): return e.type == "attackRolled")
			if pair[0] > 20 and pair[1] > 20:
				check.call(rolled and state.phase.kind == "battle" and state.phase.battle.round == 2,
					label + " 双方存活继续攻防")
				continue
			var won: bool = pair[1] <= 20
			check.call(not rolled and hits.size() == 2 and state.phase.kind == "pvpPenalty"
				and state.phase.penalty.winnerId == (caster if won else rival)
				and state.phase.penalty.loserId == (rival if won else caster)
				and state.lastEvents.any(func(e): return e.type == "battleEnded" and e.winnerSide == (side if won else other)),
				label + " 双方同时倒下时出牌方获胜，只有自己倒下时对方获胜")


func _mutual_pve() -> void:
	for enemy in ["wolf", "banditChief", "dragon"]:
		var state := Game.new(108)._state
		var hero: Dictionary = state.players[A]
		hero.scrolls = [{"instanceId":"mutual", "kind":"mutualDestruction"}]
		var stage := "summit" if enemy == "dragon" else "foothill"
		Pve.start_battle(state, hero, "pve" if enemy == "wolf" else "boss", enemy, r, {"stageId":stage})
		var battle: Dictionary = state.phase.battle
		battle.attacker = "a"
		battle.hpB = mini(20, battle.hpB)
		check.call(Pve.submit_scroll_choice(state, "a", ["mutual"], r) and battle.hpA == 0 and battle.hpB == 0
			and state.lastEvents.any(func(e): return e.type == "battleEnded" and e.outcome == "playerWon")
			and not state.lastEvents.any(func(e): return e.type in ["playerRetreated", "attackRolled"]),
			enemy + " 同时倒下仍按胜利结算")
		match enemy:
			"wolf":
				check.call(state.phase.kind == "pveReward" and hero.hp == 1 and hero.gold == 75,
					"打怪双倒后保留 1 点地图生命并正常领取战利品")
			"banditChief":
				check.call(state.phase.kind == "pveReward" and hero.hp == hero.maxHp
					and hero.position == state.map.regions[1].entryIndex, "首领战双倒后正常升层休整")
			"dragon":
				check.call(state.finishOrder == [A] and state.phase.kind != "gameOver", "与巨龙同时倒下仍可登顶，另一席继续")


func _bless(player: Dictionary, kind: String) -> void:
	player.blessings.append({"instanceId":player.id + kind, "kind":kind})


func _windrunner() -> void:
	for sample in [["pve","wolf",A], ["boss","dragon",A], ["pvp",B,A], ["pvp",B,B]]:
		var s := Game.new(108)._state
		var hero: Dictionary = s.players[sample[2]]
		var first := "a" if hero.id == A else "b"
		_bless(hero, "windrunner")
		if sample[0] == "boss":
			_bless(hero, "steadyAdvance")
			Pve.Resources.grant_equipment(s, hero, r, "stormstepBoots")
		var before: int = s.rngSeed
		s.lastEvents.clear()
		Pve.start_battle(s, s.players[A], sample[0], sample[1], r)
		var battle: Dictionary = s.phase.battle
		check.call(battle.attacker == first and s.rngSeed == before and battle.log[0].contains("逐风者")
			and not s.lastEvents.any(func(e): return e.type == "initiativeRolled")
			and s.lastEvents.any(func(e): return e.type == "initiativeGranted" and e.firstAttacker == first),
			"仅一方有逐风者时直接先手，不消耗先攻随机数 " + str(sample))
		if sample[0] == "boss":
			check.call(Pve.submit_scroll_choice(s, "a", [], r) and battle.attacker == "b"
				and s.lastEvents.any(func(e): return e.type == "attackRolled" and e.dice.size() == 2),
				"同时持有步步为营仍能先手，触发迅雷战靴后照常换手")
	var normal := Game.new(108)._state
	Pve.Resources.grant_equipment(normal, normal.players[B], r, "oldLeatherBoots")
	var both := normal.duplicate(true)
	_bless(both.players[A], "windrunner")
	_bless(both.players[B], "windrunner")
	for state: Dictionary in [normal, both]:
		state.lastEvents.clear()
		Pve.start_battle(state, state.players[A], "pvp", B, r)
	check.call(both.phase.battle == normal.phase.battle and both.rngSeed == normal.rngSeed
		and both.lastEvents == normal.lastEvents and both.lastEvents.any(func(e): return e.type == "initiativeRolled"),
		"双方都有逐风者时照常带装备修正掷先攻骰")


func _attack_count(player: Dictionary) -> int:
	return Round.dice_spec(player, {}, r, "attack", Round.new_roll_modifiers()).x


func _attack_pool() -> void:
	var hero: Dictionary = Game.new(108)._state.players[A]
	_bless(hero, "unlimitedBlades")
	var pool: Array = r.pools.scrolls.filter(func(id): return c.scrolls[id].category == "attack" and id != "strengthPotion")
	var cursor := {"rngSeed":108}
	var control := cursor.duplicate()
	var cards := []
	var expected := []
	for i in 256:
		Pve.Blessings.grant_attack_scrolls(cursor, hero, r, cards.append)
		expected.append(pool[floori(Pve.State.next_random(control) * pool.size())])
	check.call(cards == expected and cursor == control and pool.all(func(id): return id in cards),
		"无限剑制逐次等概率取常规攻击池，允许重复，每张牌仅消耗一次随机数")
	check.call(cards.all(func(id): return c.scrolls[id].category == "attack" and not r.scrolls[id].effects.any(
		func(effect): return effect.type == "heal")), "无限剑制不发通用牌、防守牌、疗牌或带治疗效果的攻击牌")


func _hand_thresholds() -> void:
	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	_bless(hero, "scrollArsenal")
	hero.scrolls = [{"instanceId":"map", "kind":"anywhereDoor"}]
	for count in 21:
		if count > 0:
			var kind := "firstAidBandage" if count == 9 else "guard"
			hero.scrolls.append({"instanceId":str(count), "kind":kind, "temporary":count == 10})
		var expected := 3 if count == 20 else (2 if count >= 10 else 1)
		check.call(_attack_count(hero) == expected, "积卷成锋按战斗卷轴实例计数，地图牌不计：%d" % count)
	check.call(Pve.Selectors.bonus(hero, "diceCount", "defense", r) == 0 and Hand.count(hero) == 20,
		"临时牌参与加骰，不计入常驻上限，也不影响防御骰")
	Pve.Resources.grant_equipment(state, hero, r, "warcasterPauldron")
	check.call(_attack_count(hero) == 4 and Pve.Selectors.playable_scrolls(hero, "beforeAttackRoll", {}, r).is_empty(),
		"魔战肩与赐福的骰数相加，禁用攻击卷轴不影响库存计数")
	Pve.Blessings.detach_blessing(state, hero, r)
	check.call(_attack_count(hero) == 2, "移交赐福后立即移除额外攻击骰")
	var stocked: Dictionary = Game.new(108)._state.players[A]
	stocked.stageProgress.foothill.bossDefeated = true
	_bless(stocked, "warTycoon")
	_bless(stocked, "scrollArsenal")
	stocked.scrolls.clear()
	for i in 25:
		stocked.scrolls.append({"kind":"guard", "instanceId":str(i)})
	check.call(Hand.full(stocked, r) and _attack_count(stocked) == 3, "战争财阀满手 25 张战斗卷轴，积卷成锋仍只加两颗")


func _opening() -> void:
	var game := Game.new(108)
	var state := game._state
	var hero: Dictionary = state.players[A]
	hero.stageProgress.foothill.bossDefeated = true
	_bless(hero, "unlimitedBlades")
	_bless(hero, "scrollArsenal")
	hero.scrolls.clear()
	for i in 9:
		Pve.Resources.grant_scroll(state, hero, r, "guard")
	Pve.start_battle(state, hero, "pve", "wolf", r)
	var battle: Dictionary = state.phase.battle
	var card: Dictionary = hero.scrolls.back()
	check.call(battle.attacker == "a" and battle.choiceA.status == "pending" and card.get("temporary", false)
		and _attack_count(hero) == 2 and card.instanceId in game.view_for(A).viewerPlayableScrollIds.beforeAttackRoll,
		"PvE 先攻选牌前临时牌已可用，9 张增至 10 张获得 1 颗攻击骰")
	battle.hpB = 100
	check.call(card.kind == "reverseScale" and Pve.submit_scroll_choice(state, "a", [card.instanceId], r)
		and _attack_count(hero) == 1 and state.lastEvents.any(func(e): return e.type == "attackRolled" and e.dice.size() == 3)
		and hero.scrolls.size() == 9 and battle.attacker == "b", "用掉第 10 张后积卷成锋失效，仅逆鳞加两颗，敌方回合不发牌")
	check.call(Pve.submit_scroll_choice(state, "a", [], r) and hero.scrolls.size() == 10
		and hero.scrolls.back().instanceId != card.instanceId, "下次主动攻击再次发牌")
	check.call(Pve.finish_battle(state, hero, battle, "b", "狼", r)
		and hero.scrolls.size() == 9 and _attack_count(hero) == 1, "战败回收未使用的临时牌")


func _handover() -> void:
	var state := Game.new(108)._state
	var a: Dictionary = state.players[A]
	var b: Dictionary = state.players[B]
	for hero: Dictionary in [a, b]:
		hero.scrolls.clear()
		Pve.Resources.grant_equipment(state, hero, r, "dragonFang")
	a.hp = 10
	b.hp = 20
	Pve.start_battle(state, a, "pvp", B, r)
	var duel := Round.new(state, r)
	check.call(duel.battle.attacker == "a" and a.scrolls.is_empty() and duel._stat("a","attack") == a.baseAttack + 3,
		"巨龙之牙常驻攻击 +3，恰好半血不发牌")
	duel.battle.hpB = 10
	check.call(duel.resolve({"fixedRollDice":1,"fixedRollValue":1}, {"fixedRollDice":1,"fixedRollValue":6})
		and duel.battle.hpB == 9 and b.hp == 20 and b.scrolls.size() == 1 and b.scrolls[0].kind == "dragonStrike"
		and b.scrolls[0].temporary, "PvP 后手以战斗内生命判定，换手时立即获得临时巨龙打击")
	duel.battle.hpA = 9
	Pve.Resources.grant_scroll(state, a, r, "lastBastion")
	duel.battle.choiceA = {"status":"chosen", "instanceIds":[a.scrolls[0].instanceId]}
	check.call(duel.resolve({"extraAttacks":1, "flatBonus":50}) and duel.battle.hpA == 9 - r.limits.maxAttacksPerRound
		and duel.battle.attacker == "a" and a.scrolls.size() == 1 and a.scrolls[0].kind == "dragonStrike"
		and b.scrolls.size() == 1, "最终防线逐段限伤，换手后仅使用者获得一次临时巨龙打击")
	duel.battle.hpB = 15
	check.call(duel.resolve({}, {"flatBonus":50}) and b.scrolls.size() == 1
		and duel.resolve({}, {"flatBonus":50}) and a.scrolls.size() == 2, "双方各自检查半血，恢复后停止发牌")
	Pve.finish_battle(state, a, duel.battle, "a", b.name, r)
	check.call(a.scrolls.is_empty() and b.scrolls.is_empty(), "相遇战胜负双方均在选择战利品前回收临时卷轴")


func _public_draw() -> void:
	var game := Game.new(109, {}, [A,B,C])
	var state := game._state
	var hero: Dictionary = state.players[A]
	hero.hp = 9
	hero.stageProgress.foothill.bossDefeated = true
	hero.scrolls.clear()
	for i in 20:
		Pve.Resources.grant_scroll(state, hero, r, "dragonStrike")
	_bless(hero, "unlimitedBlades")
	_bless(hero, "scrollArsenal")
	Pve.Resources.grant_equipment(state, hero, r, "dragonFang")
	state.lastEvents.clear()
	Pve.start_battle(state, hero, "pvp", B, r)
	var mine := game.view_for(A)
	var temp: Array = hero.scrolls.filter(func(card): return card.get("temporary", false))
	check.call(mine.phase.kind == "battle" and temp.size() == 2 and Hand.count(hero) == 20 and hero.scrolls.size() == 22
		and temp.all(func(card): return card.instanceId in mine.viewerPlayableScrollIds.beforeAttackRoll),
		"满手牌时赐福和武器可同时发放临时卷轴，无需取舍")
	var normal: Dictionary = hero.scrolls.front()
	var valid := {"gold":0,"scrollInstanceIds":[normal.instanceId],"equipmentInstanceIds":[]}
	check.call(not Trading.create_trade_offer(hero, valid).is_empty() and Hand.sale_price(normal, r) > 0,
		"常驻巨龙打击可交易和出售")
	for card: Dictionary in temp:
		var offer := {"gold":0,"scrollInstanceIds":[card.instanceId],"equipmentInstanceIds":[]}
		check.call(Trading.create_trade_offer(hero, offer).is_empty() and Hand.sale_price(card, r) == 0,
			"临时卷轴不能报价或出售，即使同名常驻牌可以交易")
	for seat: String in [B,C]:
		var view := game.view_for(seat)
		var other: Dictionary = view.players[A]
		var grants: Array = view.lastEvents.filter(func(e): return e.type == "scrollGranted")
		check.call(other.scrolls == hero.scrolls and grants.size() == 2 and grants.all(func(e): return e.has("kind"))
			and _attack_count(other) == _attack_count(hero), "完整手牌、临时牌和战斗牌加成对所有人可见")
	check.call(mine == game.view_for(A), "重复查看不重复发牌或消耗随机数")
	state.phase.battle.hpB = 100
	check.call(game.submit(A, {"type":"submitScrollChoice", "side":"a", "instanceIds":[temp.back().instanceId]})
		and game.submit(B, {"type":"submitScrollChoice", "side":"b", "instanceIds":[]}), "实际提交本轮刚发的巨龙打击")
	var after: Dictionary = game._state.players[A]
	check.call(after.scrolls.size() == 21 and normal in after.scrolls and temp.back() not in after.scrolls
		and game._state.lastEvents.any(func(e): return e.type == "attackRolled" and e.dice.size() == 3),
		"PvP 消耗所选临时实例，同名常驻牌保留，余下 21 张战斗卷轴额外提供 2 颗攻击骰")


func _rejected_actions() -> void:
	for kind: String in ["dragonFang", "luckyCloak", "stoneRing"]:
		var rules := r.duplicate(true)
		var game := Game.new(108, {}, [A,B], rules)
		var state := game._state
		var hero: Dictionary = state.players[A]
		_bless(hero, "unlimitedBlades")
		Pve.Resources.grant_equipment(state, hero, rules, kind)
		Pve.start_battle(state, hero, "pve", "wolf", rules)
		var before := game.snapshot()
		rules.equipment[kind].effects.values()[0].handler = "missing"
		check.call(not game.submit(A, {"type":"submitScrollChoice","side":"a"}) and game.snapshot() == before,
			kind + " 处理器缺失时撤销选牌，不消耗临时卷轴和随机数")
