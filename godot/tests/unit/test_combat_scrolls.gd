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
	_attack_pool()
	_hand_thresholds()
	_opening()
	_handover()
	_private_draw()
	_rejected_actions()


func _bless(player: Dictionary, kind: String) -> void:
	player.blessings.append({"instanceId":player.id + kind, "kind":kind})


func _attack_count(player: Dictionary) -> int:
	return Round.dice_spec(player, {}, r, "attack", Round.new_roll_modifiers()).x


func _attack_pool() -> void:
	var hero: Dictionary = Game.new(108)._state.players[A]
	_bless(hero, "unlimitedBlades")
	var pool: Array = r.pools.scrolls.filter(func(id): return "beforeAttackRoll" in r.scrolls[id].timings)
	var cursor := {"rngSeed":108}
	var control := cursor.duplicate()
	var cards := []
	var expected := []
	for i in 256:
		Pve.Blessings.grant_attack_scrolls(cursor, hero, r, cards.append)
		expected.append(pool[floori(Pve.State.next_random(control) * pool.size())])
	check.call(cards == expected and cursor == control and pool.all(func(id): return id in cards),
		"无限剑制逐次等概率取常规攻击池，允许重复，每张牌仅消耗一次随机数")


func _hand_thresholds() -> void:
	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	_bless(hero, "scrollArsenal")
	hero.scrolls = [{"instanceId":"map", "kind":"anywhereDoor"}]
	for count in 21:
		if count > 0:
			var kind := "firstAidBandage" if count == 9 else "guard"
			hero.scrolls.append({"instanceId":str(count), "kind":kind, "temporary":count == 10})
		var expected := 4 if count == 20 else (3 if count >= 15 else (2 if count >= 10 else 1))
		check.call(_attack_count(hero) == expected, "积卷成锋按战斗卷轴实例计数，地图牌不计：%d" % count)
	check.call(Pve.Selectors.bonus(hero, "diceCount", "defense", r) == 0 and Hand.count(hero) == 20,
		"临时牌参与加骰，不计入常驻上限，也不影响防御骰")
	Pve.Resources.grant_equipment(state, hero, r, "warcasterPauldron")
	check.call(_attack_count(hero) == 5 and Pve.Selectors.playable_scrolls(hero, "beforeAttackRoll", {}, r).is_empty(),
		"魔战肩与赐福的骰数相加，禁用攻击卷轴不影响库存计数")
	Pve.Blessings.detach_blessing(state, hero, r)
	check.call(_attack_count(hero) == 2, "移交赐福后立即移除额外攻击骰")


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
	check.call(Pve.submit_scroll_choice(state, "a", [card.instanceId], r)
		and state.lastEvents.any(func(e): return e.type == "attackRolled" and e.dice.size() == 1)
		and hero.scrolls.size() == 9 and battle.attacker == "b", "用掉第 10 张后本次攻击重算骰数，敌方回合不发牌")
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
	check.call(duel.resolve({"extraAttacks":1}) and duel.battle.attacker == "b" and a.scrolls.is_empty()
		and b.scrolls.size() == 2, "多段攻击只发一次牌，跳过的攻击回合不发，连续进攻正常发牌")
	duel.battle.hpB = 15
	check.call(duel.resolve({}, {"flatBonus":50}) and a.scrolls.size() == 1
		and duel.resolve({}, {"flatBonus":50}) and b.scrolls.size() == 2, "双方各自检查半血，恢复后停止发牌")
	Pve.finish_battle(state, a, duel.battle, "a", b.name, r)
	check.call(a.scrolls.is_empty() and b.scrolls.is_empty(), "相遇战胜负双方均在处理代价前回收临时卷轴")


func _private_draw() -> void:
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
		check.call(other.scrolls.all(func(card): return card.hidden and not card.has("kind"))
			and grants.size() == 2 and grants.all(func(e): return not e.has("kind"))
			and _attack_count(other) == 1, "对手和旁观者不从暗牌、发牌事件或档案取得种类与战斗牌数")
	check.call(mine == game.view_for(A), "重复查看不重复发牌或消耗随机数")
	state.phase.battle.hpB = 100
	check.call(game.submit(A, {"type":"submitScrollChoice", "side":"a", "instanceIds":[temp.back().instanceId]})
		and game.submit(B, {"type":"submitScrollChoice", "side":"b", "instanceIds":[]}), "实际提交本轮刚发的巨龙打击")
	var after: Dictionary = game._state.players[A]
	check.call(after.scrolls.size() == 21 and normal in after.scrolls and temp.back() not in after.scrolls
		and game._state.lastEvents.any(func(e): return e.type == "attackRolled" and e.dice.size() == 4),
		"PvP 消耗所选临时实例，同名常驻牌保留，余下 21 张战斗卷轴仍提供 3 颗攻击骰")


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
