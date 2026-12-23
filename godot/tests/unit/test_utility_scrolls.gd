extends "res://tests/support/rules_case.gd"

const Round = Pve.BattleRound
const Selectors = Pve.Selectors
const Hand = Resources.Hand
const Checks = preload("res://scripts/shared/rules/event_checks.gd")
const Trading = preload("res://scripts/shared/rules/trading.gd")


func run() -> void:
	_potions()
	_weapon_throw()
	_throw_mitigation()
	_weakness()
	_copy_ghost()
	_transfer()


func _fight(weapon := "", armor := "", enemy := "") -> Game:
	var game := Game.new(108)
	var state := game._state
	state.players[A].scrolls.clear()
	state.players[B].scrolls.clear()
	if not weapon.is_empty():
		Resources.apply_equipment_stats(state, state.players[A], {"kind":weapon, "instanceId":"weapon"}, r)
	if not armor.is_empty():
		Resources.grant_equipment(state, state.players[B], r, armor)
	if enemy.is_empty():
		Pve.start_battle(state, state.players[A], "pvp", B, r)
	else:
		Pve.start_battle(state, state.players[A], "pve", enemy, r)
	state.phase.battle.attacker = "a"
	state.lastEvents.clear()
	return game


func _choose(duel: Round, side: String, kinds: Array) -> void:
	var ids := []
	for kind in kinds:
		Resources.grant_scroll(duel.state, duel.players[side], r, kind)
		ids.append(duel.players[side].scrolls.back().instanceId)
	duel.battle["choice" + side.to_upper()] = {"status":"chosen", "instanceIds":ids}


func _events(duel: Round, type: String) -> Array:
	return duel.state.lastEvents.filter(func(ev): return ev.type == type)


func _potions() -> void:
	for kind in ["steelHeartPotion", "strengthPotion"]:
		var attacking: bool = kind == "strengthPotion"
		var correct := "beforeAttackRoll" if attacking else "beforeDefenseRoll"
		var other := "beforeDefenseRoll" if attacking else "beforeAttackRoll"
		var player: Dictionary = Game.new(108)._state.players[A]
		player.scrolls = [{"instanceId":"p", "kind":kind}]
		check.call(Selectors.playable_scrolls(player, correct, {}, r) == ["p"]
			and Selectors.playable_scrolls(player, other, {}, r).is_empty()
			and Selectors.playable_scrolls(player, "map", {}, r).is_empty(), kind + " 满血可用，仅对应战斗时机")
		for starting_hp: int in [10, 17, 20]:
			var duel := Round.new(_fight("", "", "golem")._state, r)
			duel.battle.attacker = "a" if attacking else "b"
			duel.battle.hpA = starting_hp
			duel.players.a.hp = starting_hp
			_choose(duel, "a", [kind])
			check.call(duel.resolve({}, {"flatBonus":100}) and duel.battle.hpA == mini(20, starting_hp + 5)
				and duel.players.a.hp == duel.battle.hpA and not duel.players.a.has("skipNextMovement"),
				kind + " PvE 治疗和上限 " + str(starting_hp))
			var mine := "attackRolled" if attacking else "defenseRolled"
			check.call(_events(duel, mine)[0].sides == 8, kind + " 满血也能增大骰面")
	var duel := Round.new(_fight()._state, r)
	duel.battle.hpA = 2
	duel.battle.hpB = 8
	_choose(duel, "a", ["strengthPotion", "strengthPotion"])
	_choose(duel, "b", ["steelHeartPotion"])
	check.call(duel.resolve({"extraAttacks":1, "extraDice":1}, {"flatBonus":100, "extraDice":1, "dieSidesBonus":1})
		and duel.battle.hpA == 12 and duel.battle.hpB == 13 and _events(duel, "battleHealed").size() == 3
		and duel.players.a.hp == 20 and duel.players.b.hp == 20, "PvP 仅治疗战斗生命，每张药剂只回复一次")
	for type: String in ["attackRolled", "defenseRolled"]:
		var rolls := _events(duel, type)
		var sides := 10 if type == "attackRolled" else 9
		check.call(rolls.size() > 1 and rolls.all(func(roll): return roll.sides == sides and roll.dice.size() == 2),
			"药剂的骰面加成覆盖全部额外攻击和额外骰 " + type)
	duel.state.lastEvents.clear()
	check.call(duel.resolve({}, {"flatBonus":100}) and _events(duel, "attackRolled")[0].sides == 6
		and _events(duel, "defenseRolled")[0].sides == 6, "下一攻击回合清除两种药剂的加成")
	duel = Round.new(_fight("luckySpear", "slimeSuit")._state, r)
	_choose(duel, "a", ["strengthPotion"])
	_choose(duel, "b", ["steelHeartPotion"])
	check.call(duel.resolve() and _events(duel, "attackRolled")[0].sides == 4
		and _events(duel, "defenseRolled")[0].sides == 4, "幸运之枪与粘液服优先于药剂")


func _weapon_throw() -> void:
	var game := _fight()
	var hero: Dictionary = game._state.players[A]
	hero.scrolls.append({"kind":"bruteThrow", "instanceId":"throw"})
	var action := {"type":"submitScrollChoice", "side":"a", "instanceIds":["throw"]}
	_reject(game, A, action, "空手不能投掷")
	Resources.grant_equipment(game._state, hero, r, "sword")
	check.call(game.view_for(A).viewerPlayableScrollIds.beforeAttackRoll == ["throw"], "装备后可投掷")
	var weapon: Dictionary = hero.equipment[0]
	Resources.remove_equipment_stats(game._state, hero, weapon.instanceId, r)
	_reject(game, A, action, "卸下武器立即失去使用资格")
	for level in 4:
		var amount := 3 + 2 * level
		for evolving in [false, true]:
			var kind: String = ["sword", "luckySpear", "shadowlessSword", "dragonFang"][level]
			if evolving:
				kind = "oniBladeAwakened" if level == 3 else "oniBlade"
			var duel := Round.new(_fight(kind)._state, r)
			var item: Dictionary = duel.players.a.equipment[0]
			if evolving:
				item.enhanceLevel = level
			else:
				item.enhanced = true
			item.inscription = "might"
			var original := item.duplicate(true)
			duel.players.b.baseDefense = 100
			_choose(duel, "a", ["bruteThrow"])
			check.call(duel.resolve({"flatBonus":5, "bonusDamage":1, "extraAttacks":1}, {"damageReduction":20}),
				"按装备实例投掷 " + kind)
			var hits := _events(duel, "battleDamage")
			check.call(hits[0].amount == amount and hits[0].weaponThrow.kind == kind and hits[0].weaponThrow.rarity == r.rarity.order[level]
				and hits.filter(func(e): return e.has("weaponThrow")).size() == 1 and _events(duel, "attackRolled").size() > 1
				and duel.battle.hpB == 20 - amount, "投掷只结算一次，无视防御和本次攻防修正 " + kind + str(level))
			check.call(duel.players.a.equipment[0] == original and "\n".join(duel.battle.log).contains(r.equipment[kind].name),
				"武器保留实例、强化与铭刻，日志记下收回的武器 " + kind)
	game = _fight("sword", "", "wolf")
	game._state.phase.battle.hpB = 3
	game._state.players[A].scrolls = [{"kind":"bruteThrow", "instanceId":"throw"}]
	check.call(game.submit(A, action) and game._state.phase.kind == "pveReward"
		and not game._state.lastEvents.any(func(ev): return ev.type in ["attackRolled", "defenseRolled"]),
		"投掷击败敌人后直接结算胜利")


func _throw_mitigation() -> void:
	for pair in [["blacksmithsApron", 8], ["slimeSuit", 3], ["wickerVest", 11], ["stoneRing", 5]]:
		var duel := Round.new(_fight("dragonFang", pair[0])._state, r)
		_choose(duel, "a", ["bruteThrow"])
		check.call(duel.resolve({"flatBonus":10}) and _events(duel, "battleDamage")[0].amount == pair[1],
			"投掷仍受装备影响 " + pair[0])
		if pair[0] == "stoneRing":
			check.call(duel.battle.hpB == 15, "投掷与普攻共用石之戒指累计上限")
	var duel := Round.new(_fight("sword", "undyingKingPlate")._state, r)
	duel.battle.hpB = 6
	_choose(duel, "a", ["bruteThrow", "bruteThrow"])
	check.call(duel.resolve({}, {"flatBonus":100}) and duel.battle.hpB == 10
		and _events(duel, "battleDamage").size() == 3, "连续投掷分别结算，致命时触发不灭王铠并继续普攻")


func _weakness() -> void:
	var expanded := r.duplicate(true)
	expanded.scrolls.anotherGhost = {"rarity":"鬼牌"}
	check.call(Hand.exchange_rarity("anotherGhost", expanded) == "N"
		and Hand.sale_price({"kind":"anotherGhost"}, expanded) == 1, "新增鬼牌自动沿用本档兑换与回收规则")
	var game := _fight()
	var state := game._state
	var hero: Dictionary = state.players[A]
	for i in 8:
		check.call(Selectors.combat_stat(hero, "attack", r) == maxi(0, 5 - i)
			and Selectors.combat_stat(hero, "defense", r) == 2 and Hand.count(hero) == i
			and hero.baseAttack == 5, "虚弱按入手张数扣攻击，属性保底零 " + str(i))
		Resources.grant_scroll(state, hero, r, "weakness")
	hero.scrolls.resize(2)
	var id: String = hero.scrolls[0].instanceId
	var view := game.view_for(A)
	check.call(view.playerDerived[A].attack == 3 and view.viewerPlayableScrollIds.beforeAttackRoll.is_empty()
		and view.viewerPlayableScrollIds.beforeDefenseRoll.is_empty() and not c.scrolls.weakness.drawable
		and "weakness" not in r.pools.scrolls, "虚弱不入随机池和战斗候选，公开面板反映减值")
	_reject(game, A, {"type":"submitScrollChoice","side":"a","instanceIds":[id]}, "战斗拒绝主动打出虚弱")
	var duel := Round.new(state, r)
	check.call(duel.resolve({"fixedRollDice":1, "fixedRollValue":4, "bonusDamage":2}, {"fixedRollDice":1,"fixedRollValue":2})
		and _events(duel, "attackRolled")[0].total == 7 and duel.battle.hpB == 15, "只扣攻击属性，不削减骰点与额外伤害")
	var result := Checks.roll(state, hero, {"die":"attack", "difficulty":8}, r)
	check.call(result.base == 3 and result.sides == 6 and result.dice.size() == 1, "攻击检定同样计算虚弱")
	for place in ["shop", "gate", "start"]:
		game = Game.new(108)
		state = game._state
		state.activePlayerId = A
		hero = state.players[A]
		hero.scrolls = [{"kind":"weakness","instanceId":"x"}, {"kind":"weakness","instanceId":"y"},
			{"kind":"strengthPotion","instanceId":"p"}]
		hero.blessings = [{"kind":"midasTouch"}]
		var tile: Dictionary = state.map.tiles.filter(func(t): return t.type == place).front()
		hero.position = tile.id
		Game.EngineRules.Tiles.resolve_tile(state, tile, false, r)
		_reject(game, A, {"type":"useMapScroll","instanceId":"x"}, "地图禁止使用虚弱")
		var before: int = hero.gold
		check.call(game.submit(A, {"type":"sellScrolls", "instanceIds":["x"]}) and game._state.players[A].gold == before + 1
			and game.view_for(B).playerDerived[A].attack == 4, "虚弱单卖到账 1 并解除一层 " + place)
		check.call(game.submit(A, {"type":"sellScrolls", "instanceIds":["y", "p"]}) and game._state.players[A].gold == before + 17
			and game.view_for(A).playerDerived[A].attack == 5, "虚弱与常规 R 合卖到账 16 " + place)


func _copy_ghost() -> void:
	var game := Game.new(108)
	game._data = r.duplicate(true)
	game._data.pools.regions.foothill.events = [["twinSlayer", 1]]
	game._state.activePlayerId = A
	game._state.players[A].scrolls = [{"kind":"weakness","instanceId":"original"}]
	game._state.players[A].forcedMovementRoll = 2
	game._state.map.tiles[3].type = "event"
	check.call(game.submit(A, {"type":"rollMovement"}) and game.submit(A, {"type":"acknowledgeMapEvent"})
		and game.submit(A, {"type":"chooseMapEventScroll","instanceId":"original"}), "双子杀手可以选择已有的鬼牌")
	var cards: Array = game._state.players[A].scrolls
	check.call(cards.size() == 2 and cards[1].kind == "weakness" and cards[1].instanceId != "original"
		and game.view_for(A).playerDerived[A].attack == 3, "复制生成独立常驻实例，虚弱叠加")
	game._state.phase = {"kind":"mapEventNotice","notice":{"playerId":A,"kind":"scrollCollector","exchangePending":true}}
	check.call(game.submit(A, {"type":"exchangeEventScrolls","instanceIds":[cards[1].instanceId]})
		and game._state.players[A].scrolls[0].instanceId == "original"
		and r.scrolls[game._state.players[A].scrolls[1].kind].rarity == "N"
		and game.view_for(B).playerDerived[A].attack == 4, "只置换副本时保留原鬼牌及其一层减值")


func _transfer() -> void:
	var card := {"kind":"weakness","instanceId":"x"}
	for method in ["trade", "plunder", "disarm", "collector", "requisition", "penalty", "overflow"]:
		var game := Game.new(108)
		var state := game._state
		state.activePlayerId = B
		state.players[A].scrolls = [card]
		state.players[B].scrolls.clear()
		match method:
			"trade":
				check.call(game.submit(B, Trading.proposal(A, {}, {"scrollIds":["x"]}))
					and game.submit(A, {"type":"respondTrade","accept":true}), "交易可转移虚弱")
			"plunder", "disarm":
				state.players[B].scrolls = [{"kind":method,"instanceId":"cast"}]
				check.call(game.submit(B, {"type":"useMapScroll", "instanceId":"cast"})
					and game.submit(B, {"type":"chooseScrollTarget", "targetId":A}), "可指定持有虚弱的对手 " + method)
				if method == "disarm":
					check.call(game.submit(A, {"type":"chooseScrollDiscard", "instanceId":"x"}), "可被缴械弃掉")
			"collector":
				state.activePlayerId = A
				state.phase = {"kind":"mapEventNotice","notice":{"playerId":A,"kind":"scrollCollector","exchangePending":true}}
				check.call(game.submit(A, {"type":"exchangeEventScrolls","instanceIds":["x"]}), "收藏家允许交出虚弱")
				var got: Dictionary = game._state.players[A].scrolls[0]
				check.call(got.kind in r.pools.scrolls and r.scrolls[got.kind].rarity == "N"
					and got.instanceId != "x", "鬼牌换回常规 N 牌")
			"requisition":
				var rules := r.duplicate(true)
				rules.pools.regions.foothill.events = [["requisition", 1]]
				game._data = rules
				state.players[B].forcedMovementRoll = 2
				state.map.tiles[3].type = "event"
				check.call(game.submit(B, {"type":"rollMovement"}), "拿来主义可以转移已有的虚弱实例")
			"penalty", "overflow":
				state.activePlayerId = A
				if method == "overflow":
					for i in 20:
						Resources.grant_scroll(state, state.players[B], r, "guard")
				Pve.start_battle(state, state.players[A], "pvp", B, r)
				Pve.finish_battle(state, state.players[A], state.phase.battle, "b", "", r)
				check.call(game.submit(A, {"type":"choosePvpPenalty", "choice":"resource", "resourceType":"scroll", "instanceId":"x"}),
					"PvP 败者可以交付虚弱")
				if method == "overflow":
					var id: String = state.players[B].scrolls.front().instanceId
					check.call(game._state.phase.kind == "handOverflow" and game.view_for(A).playerDerived[B].attack == 5
						and game.submit(B, {"type":"chooseHandDiscard","instanceIds":[id]}), "胜者整理后才受虚弱影响")
		var received: bool = method not in ["collector","disarm"]
		var stats: Dictionary = game.view_for(A).playerDerived
		check.call(card not in game._state.players[A].scrolls and stats[A].attack == 5
			and game._state.players[B].scrolls.count(card) == int(received)
			and stats[B].attack == (4 if received else 5), "原实例归属与双方属性同步 " + method)
