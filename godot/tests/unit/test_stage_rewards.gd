extends "res://tests/support/catalog_fixture.gd"

const Game = preload("res://scripts/shared/session/local_game.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Shop = preload("res://scripts/shared/rules/shop.gd")
const MapEvents = preload("res://scripts/shared/rules/map_events.gd")
const PveRewards = Pve.PveRewards
const Movement = preload("res://scripts/shared/rules/movement.gd")
const Rarity = preload("res://scripts/shared/rules/content/rarity.gd")
const Random = preload("res://scripts/shared/rules/random.gd")


func run() -> void:
	_rarity_boundaries()
	_impulse_buy()
	_defeat()
	_retreat()
	_retreat_after_round()
	_gate_retreat()
	_gate_rematch()
	for i in r.map.regions.size():
		var region: Dictionary = r.map.regions[i]
		_gate_and_boss(region, i)
		_battles(region, i)
		_shop(region, i)
	# 无地区的旧战斗即使玩家已经到达峰顶，也使用原有金币和掉落档位。
	var state := Game.new(108)._state
	state.players.player1.position = r.map.regions[2].entryIndex
	_win(state, {"kind":"pve", "enemyId":"wolf", "enemyAffix":"honed"}, 124, [25, 10])
	check.call(r.equipment[state.players.player1.equipment[0].kind].rarity == "SR", "缺地区时沿用山脚档")


func _rarity_boundaries() -> void:
	# 每个百分位只取一个固定游标，在各档的起点、终点复用，避免随机抽样误差。
	var cursor := {"rngSeed":108}
	var seeds := {}
	for i in 2000:
		var before: int = cursor.rngSeed
		seeds[Random.index(cursor, 100)] = before
		if seeds.size() == 100: break
	var table := {}
	for grade in r.rarity.order:
		table[grade] = {"rarity":grade}
	for id in r.economy.stageRewards:
		var stage: Dictionary = r.economy.stageRewards[id]
		var tables: Dictionary = stage.scrollChoices.duplicate()
		for key in ["ordinaryEquipment", "affixEquipment", "eliteEquipment", "battleScroll", "shop"]:
			tables[key] = r.rarity.tiers[stage[key]]
		for key: String in tables:
			var weights: Dictionary = tables[key]
			var start := 0
			for grade in r.rarity.order:
				var end := start + int(weights[grade])
				if end == start: continue
				for ticket in [start, end - 1]:
					var drawn := Rarity.pick_by_rarity({"rngSeed":seeds[ticket]}, r.rarity.order, table, r.rarity.order, weights)
					check.call(drawn == grade, "%s %s 第 %d 百分位" % [id, key, ticket])
				start = end
	var single := Rarity.pick_by_rarity({"rngSeed":seeds[99]}, ["N"], table, r.rarity.order, r.rarity.tiers.standard)
	check.call(single == "N", "空档的权重由有候选的档位承接")


func _impulse_buy() -> void:
	var rules := r.duplicate(true)
	var base := Game.new(82)._state
	var limits := {"foothill":[85, 95], "mountainside":[60, 90], "summit":[40, 80]}
	# 首抽选事件，第二抽定品质。每个百分位只取一个种子验证真实结算。
	var seeds := {}
	for seed_value in range(1, 2001):
		var cursor := {"rngSeed":seed_value}
		Random.unit(cursor)
		seeds[Random.index(cursor, 100)] = seed_value
		if seeds.size() == 100: break
	check.call(seeds.size() == 100, "冲动消费覆盖全部品质百分位")
	for region: String in limits:
		rules.pools.regions[region].events = [["impulseBuy", 1]]
		var categories := {}
		for ticket: int in seeds:
			var state := base.duplicate(true)
			state.rngSeed = seeds[ticket]
			var hero: Dictionary = state.players.player1
			hero.gold = 199
			var attack: int = hero.baseAttack
			var expected := "N" if ticket < limits[region][0] else ("R" if ticket < limits[region][1] else "SR")
			check.call(MapEvents.new(state, rules).resolve_random_map_event(hero, region)
				and hero.gold == 140 and hero.baseAttack == attack and hero.equipment.size() == 1,
				region + " 冲动消费按余额向下取整，获得一件装备")
			if hero.equipment.is_empty(): continue
			var gear: Dictionary = r.equipment[hero.equipment[0].kind]
			categories[gear.category] = true
			check.call(gear.rarity == expected, "%s 冲动消费第 %d 百分位" % [region, ticket])
		_same_ids(categories.keys(), r.slots.keys(), region + " 冲动消费全装备池")


func _win(state: Dictionary, battle: Dictionary, cursor: int, expected: Array) -> void:
	var hero: Dictionary = state.players.player1
	var balance: int = hero.gold
	state.rngSeed = cursor
	check.call(Pve.finish_battle(state, hero, battle, "a", r.enemies[battle.enemyId].name, r), "战斗结算")
	var deposits: Array = state.lastEvents.filter(func(e): return e.type == "goldChanged")
	check.call(deposits.size() == expected.size(), "金币入账笔数 " + str(battle))
	for i in mini(deposits.size(), expected.size()):
		check.call(deposits[i].from == balance and deposits[i].to == balance + expected[i],
			"按来源分笔入账 %s 第 %d 笔" % [battle, i + 1])
		balance += expected[i]
	check.call(hero.gold == balance, "战后余额 " + str(battle))
	if expected.is_empty(): return
	var notice: Dictionary = state.phase.notice
	var tier := "boss" if battle.kind == "boss" else ("elite" if notice.elite else "ordinary")
	if battle.has("enemyAffix"):
		tier = "affixedElite" if notice.elite else "affixed"
	var unique := {}
	for kind: String in notice.scrollOptions:
		check.call(kind in r.pools.scrolls and not unique.has(kind), "候选从常规池无放回抽取 " + kind)
		unique[kind] = true
	check.call(unique.size() == 3 and notice.rewardTier == tier and not notice.has("selectedScroll")
		and not state.lastEvents.any(func(ev): return ev.type == "scrollGranted"), "战斗胜利只生成一次候选 " + tier)
	var labels := []
	for reward: Dictionary in notice.rewards:
		if reward.resourceType == "gold":
			labels.append(reward.name)
	check.call(labels == expected.map(func(n): return "%d 金币" % n)
		and labels.all(func(label): return state.history[0].text.contains(label)), "战利品、手记与入账一致")


func _battles(region: Dictionary, i: int) -> void:
	var pool: Dictionary = r.pools.regions[region.id]
	var normal := {"kind":"pve", "stageId":region.id, "enemyId":pool.roaming[0][0]}
	var affix := normal.merged({"enemyAffix":"honed"})
	var elite := {"kind":"pve", "stageId":region.id, "enemyId":pool.elite[0][0]}
	var base: int = [25, 35, 45][i]
	var bonus: int = [10, 15, 20][i]
	# 同一随机序列覆盖普通与词条的装备分支、峰顶 PR 及卷轴分支。
	for sample: Array in [[normal, 161, ["N","N","R"]], [affix, 161, ["N","R","R"]],
			[normal, 124, ["SR","SR","SR"]], [affix, 124, ["SR","SR","PR"]]]:
		var state := Game.new(108)._state
		_win(state, sample[0], sample[1], [base, bonus] if sample[0].has("enemyAffix") else [base])
		var gear: Array = state.players.player1.equipment
		check.call(gear.size() == 1 and r.equipment[gear[0].kind].rarity == sample[2][i], region.id + " 战斗装备")
	var cards := Game.new(108)._state
	var hero: Dictionary = cards.players.player1
	hero.blessings = [{"kind":"warTycoon"}]
	hero.scrolls.clear()
	_win(cards, normal, 8944, [base])
	var gift: Dictionary = cards.phase.notice.rewards.back()
	check.call(hero.equipment.is_empty() and hero.scrolls.is_empty() and gift.source == "blessing"
		and r.scrolls[gift.kind].rarity == ["R","SR","SR"][i], region.id + " 未掉装备，战争财阀按原阶段档预抽")
	var without := Game.new(108)._state
	_win(without, affix, 8944, [base, bonus])
	check.call(without.players.player1.equipment.is_empty() and not without.phase.notice.elite
		and without.players.player1.stageProgress[region.id].eliteVictories == 0, region.id + " 词条普通怪无装备也提供三选一")
	var enhanced := Game.new(108)._state
	hero = enhanced.players.player1
	hero.scrolls.clear()
	_win(enhanced, elite.merged({"enemyAffix":"honed"}), 15045, [base, base, bonus])
	check.call(enhanced.phase.notice.elite and hero.stageProgress[region.id].eliteVictories == 1
		and hero.scrolls.is_empty() and hero.equipment.size() == 1
		and enhanced.phase.notice.scrollOptions.any(func(kind): return r.scrolls[kind].rarity in ["SR","PR"])
		and r.equipment[hero.equipment[0].kind].rarity == ["SR","SR","PR"][i],
		region.id + " 词条精英保留精英掉落，胜场只记一次，另发词条金币")
	var full := Game.new(108)._state
	hero = full.players.player1
	hero.blessings = [{"kind":"midasTouch"}]
	for kind: String in ["sword","shield","stormstepBoots","blackSunShard","fateCrown"]:
		Pve.Resources.grant_equipment(full, hero, r, kind)
	var coins: int = [32, 45, 58][i]
	_win(full, elite, 15045, [coins, coins])
	var notice: Dictionary = full.phase.notice
	var choice: Dictionary = notice.equipmentChoice
	var options: Array = notice.scrollOptions.duplicate()
	check.call(r.equipment[choice.offered.kind].rarity == ["SR","SR","PR"][i], region.id + " 精英装备按本层档位生成")
	var category: String = r.equipment[choice.offered.kind].category
	var old: Dictionary = hero.equipment.filter(func(item): return r.equipment[item.kind].category == category).front()
	check.call(PveRewards.respond(full, {"type":"choosePveEquipment", "rewardId":notice.revealAfterEventId,
			"replaceInstanceId":old.instanceId}, r) and not full.phase.notice.has("equipmentChoice")
		and full.phase.notice.scrollOptions == options and choice.offered in hero.equipment,
		region.id + " 满槽替换后仍可选牌，保留原候选")


func _defeat() -> void:
	for kind in ["pve", "boss"]:
		for revive in [false, true]:
			var state := Game.new(108)._state
			var hero: Dictionary = state.players.player1
			hero.blessings = [{"kind":"warTycoon"}]
			if revive:
				hero.blessings.append({"kind":"unyieldingWill"})
			hero.position = 32 if kind == "boss" else 37
			var origin: int = hero.position
			hero.maxHp = 31
			hero.hp = 0
			var before: int = hero.scrolls.size()
			check.call(Pve.finish_battle(state, hero, {"kind":kind}, "b", "", r)
				and hero.position == (origin if revive else r.map.regions[1].entryIndex)
				and hero.hp == (31 if revive else 16) and hero.scrolls.size() == before
				and state.history[0].text.contains("满血" if revive else "半血"),
				"%s 战败按赐福决定复活位置和血量，战争财阀不发牌" % kind)


func _retreat() -> void:
	const RETREAT := {"type":"retreatPve"}
	for kind in ["wolf", "golem", "dragon"]:
		for revive in [true, false]:
			var game := Game.new(108)
			var state := game._state
			var p: Dictionary = state.players.player1
			p.position = 64 if kind == "dragon" else 72
			p.maxHp = 21
			p.hp = 1 if revive else 17
			p.stageProgress.summit.bossKeyPurchased = true
			if revive:
				p.blessings = [{"kind":"unyieldingWill", "instanceId":"will"}]
			var before := p.duplicate(true)
			var mode := "boss" if kind == "dragon" else "pve"
			Pve.start_battle(state, p, mode, kind, r, {"stageId":"summit"})
			state.phase.battle.attacker = "b" if revive else "a"
			p.scrolls.append({"kind":"might", "instanceId":"temp", "temporary":true})
			var seed_before: int = state.rngSeed
			check.call(not game.submit("player2", RETREAT) and game.submit("player1", RETREAT),
				"从首轮攻防起仅参战玩家可主动撤退 " + kind)
			var after: Dictionary = game._state.players.player1
			check.call(game._state.phase.kind == "turnComplete" and game._state.rngSeed == seed_before
				and after == before and game._state.finishOrder.is_empty(),
				"原地保留生命、钥匙和常驻牌，清临时牌，无战利品和复活 " + kind)
			var ended: Dictionary = game._state.lastEvents[0]
			check.call(game._state.lastEvents.map(func(e): return e.type) == ["battleEnded", "narration"]
				and ended.outcome == "playerRetreated" and not ended.has("winnerSide")
				and game._state.history[0].text.contains("主动撤退") and not game.submit("player1", RETREAT),
				"撤退不判胜负，不产生移动或生命变化，不能重复提交")
	var game := Game.new(108)
	var s := game._state
	Pve.start_battle(s, s.players.player1, "pvp", "player2", r)
	var before := game.snapshot()
	check.call(not game.submit("player1", RETREAT) and not game.submit("player2", RETREAT)
		and not Pve.retreat(s, r) and before == game.snapshot(), "相遇战双方都不可撤退")


func _retreat_after_round() -> void:
	for attacking in [true, false]:
		var game := Game.new(108)
		var actor := game.current_actor()
		var hero: Dictionary = game._state.players[actor]
		hero.position = 5
		hero.hp = 12 if attacking else 20
		hero.baseDefense = 0
		hero.scrolls = [{"kind":"battlefieldMedicine" if attacking else "guard", "instanceId":"spent"},
			{"kind":"weakness","instanceId":"held"}]
		Pve.start_battle(game._state, hero, "boss", "dragon", r)
		game._state.phase.battle.attacker = "a" if attacking else "b"
		check.call(game.submit(actor, {"type":"submitScrollChoice","side":"a","instanceIds":["spent"]})
			and game._state.phase.kind == "battle", "先完成一轮真实攻防再撤退")
		var current: Dictionary = game._state.players[actor].duplicate(true)
		check.call(current.hp == game._state.phase.battle.hpA and current.scrolls.size() == 1
			and current.scrolls[0].instanceId == "held" and (current.hp == 17 if attacking else current.hp < 20)
			and current.has("skipNextMovement") == attacking, "战地药剂的治疗和代价、受到的伤害已生效")
		check.call(game.submit(actor, {"type":"retreatPve"}) and game._state.players[actor] == current
			and game._state.phase.kind == "turnComplete", "撤退保留当下的伤害、治疗、手牌和移动状态")


func _gate_retreat() -> void:
	for phase in ["awaitingRoll", "turnComplete"]:
		var game := Game.new(108)
		var actor := game.current_actor()
		var hero: Dictionary = game._state.players[actor]
		hero.position = 0
		hero.hp = 7
		hero.stageProgress.foothill.laps = 1
		hero.stageProgress.foothill.bossKeyPurchased = true
		game._state.phase = {"kind":phase}
		var open := {"type":"openBossGate"}
		var fight := {"type":"chooseBossChallenge", "challenge":true}
		check.call(game.submit(actor, open) and game.submit(actor, fight)
			and game.submit(actor, {"type":"retreatPve"}) and game._state.phase.kind == phase
			and game._state.players[actor] == hero, "守关门撤退保留原有移动骰机会和钥匙 " + phase)
		check.call(game.submit(actor, open) and game.submit(actor, fight) and game._state.phase.battle.hpA == 7
			and game._state.phase.battle.hpB == 32, "门前可直接重试，玩家保持原血量，首领重新开战")


func _gate_rematch() -> void:
	var game := Game.new(108)
	var actor := game.current_actor()
	var other := Game.State.next_player_id(game._state)
	var hero: Dictionary = game._state.players[actor]
	var open := {"type":"openBossGate"}
	var decline := {"type":"chooseBossChallenge", "challenge":false}
	var fight := {"type":"chooseBossChallenge", "challenge":true}
	var heal := {"type":"buyShopItem", "item":"healing"}
	hero.hp = 1
	hero.baseDefense = 0
	hero.gold = 140
	hero.blessings = [{"kind":"unyieldingWill"}]
	check.call(not game.submit(actor, heal) and not game.submit(actor, open), "普通营地掷骰前不开放旅商或首领入口")
	hero.position = 0
	check.call(game.view_for(actor).get("canUseCampShop", false) and not game.submit(actor, open),
		"未完成任务可在门前补给，不能越过挑战条件")
	hero.position = 31
	hero.forcedMovementRoll = 1
	check.call(game.submit(actor, {"type":"rollMovement"}) and not game.submit(actor, heal)
		and game.submit(actor, decline) and game.view_for(actor).get("canOpenBossGate", false)
		and not game.submit(other, open) and not game.submit(other, heal), "掷骰抵达后暂不买钥匙，只有行动席可在门口整备")
	check.call(game.submit(actor, heal) and game.submit(actor, open) and not game.submit(actor, fight)
		and game.submit(actor, {"type":"buyBossKey"}) and game.submit(actor, decline)
		and game._state.phase.kind == "turnComplete" and not game.submit(actor, {"type":"rollMovement"}),
		"补给再购钥匙，暂不挑战不返还移动骰")
	check.call(game.submit(actor, open) and game.submit(actor, fight) and game._state.phase.battle.hpA == 6,
		"重开入口时保留钥匙和补给后的生命值")
	for i in 30:
		if game._state.phase.kind != "battle":
			break
		game.submit(actor, {"type":"submitScrollChoice", "side":"a", "instanceIds":[]})
	var revived: Dictionary = game._state.players[actor]
	check.call(revived.hp == revived.maxHp and revived.position == 0 and game._state.phase.kind == "turnComplete"
		and game.view_for(actor).get("canUseCampShop", false), "不屈意志原地满血复活，本回合可补给")
	check.call(game.submit(actor, open) and game.submit(actor, fight) and game._state.phase.battle.hpB == 32
		and game._state.turn == 1 and game._state.players[actor].gold == 0
		and game._state.players[actor].stageProgress.foothill.laps == 1, "同回合再战不重买钥匙、不重复计圈，首领满血")


func _gate_and_boss(region: Dictionary, i: int) -> void:
	var state := Game.new(108)._state
	var hero: Dictionary = state.players.player1
	var crossings: int = [1, 2, 1][i]
	for lap in crossings:
		hero.position = region.endIndex
		var travel := Movement.advance_along_loop(state, hero, 2)
		var stop := lap + 1 == crossings
		check.call(travel.interceptedAtGate == stop and hero.position == (region.gateIndex if stop else region.entryIndex),
			region.id + " 第 %d 圈守关门拦停" % (lap + 1))
	check.call(Pve.start_battle(state, hero, "boss", region.bossEnemyId, r, {"stageId":region.id})
		and state.phase.battle.hpB == [32, 60, 90][i], region.id + " 首领以本关满生命值开战")
	var blessed := state.duplicate(true)
	var owner: Dictionary = blessed.players.player1
	owner.blessings = [{"kind":"warTycoon"}]
	owner.scrolls.clear()
	_win(blessed, blessed.phase.battle, 89, [[75], [100], []][i])
	var rewards: Array = owner.finishRewards if i == 2 else blessed.phase.notice.rewards
	if i < 2:
		var notice: Dictionary = blessed.phase.notice
		check.call(owner.scrolls.is_empty() and notice.scrollOptions.all(func(kind): return r.scrolls[kind].rarity in ["SR", "PR"])
			and PveRewards.respond(blessed, {"type":"choosePveScroll", "rewardId":notice.revealAfterEventId, "option":notice.scrollOptions[0]}, r)
			and PveRewards.respond(blessed, {"type":"acknowledgePveReward", "rewardId":notice.revealAfterEventId}, r)
			and blessed.phase.kind == "statGrowthChoice", "首领三张均为 SR 或 PR，奖励后成长")
	check.call(owner.scrolls.size() == (1 if i == 2 else 2)
		and rewards.filter(func(item): return item.source == "blessing").size() == 1
		and rewards.back().name == r.scrolls[owner.scrolls.back().kind].name
		and blessed.history.any(func(entry): return entry.text.contains("战争财阀")),
		region.id + " 首领胜利额外发一张战争财阀卷轴，奖励与手记一致")
	_win(state, state.phase.battle, 89, [[75], [100], []][i])
	if i == 2:
		check.call(state.finishOrder == [hero.id] and state.phase.kind != "gameOver" and state.rngSeed == 89, "巨龙胜利只记录本人通关，不抽基础战利品")
	else:
		check.call(hero.position == r.map.regions[i + 1].entryIndex and state.phase.notice.statGrowth
			and r.equipment[hero.equipment[0].kind].rarity in ["SR","PR"], region.id + " 跨层保留首领保底和成长")


func _shop(region: Dictionary, i: int) -> void:
	var state := Game.new(108)._state
	var hero: Dictionary = state.players.player1
	hero.position = state.map.tiles.filter(func(t): return t.type == "shop" and t.region == region.id).front().id
	state.rngSeed = 20510
	var offers: Array = Shop.roll_shop_stock(state, hero, r).offers
	var grades := [r.scrolls[offers[0].stock.kind].rarity]
	for slot in r.shop.categories.size():
		var gear: Dictionary = r.equipment[offers[slot + 1].stock.kind]
		check.call(gear.category == r.shop.categories[slot], "商栈货位 " + gear.category)
		grades.append(gear.rarity)
	check.call(grades == [["N","N","R","R","SR"], ["N","R","R","SR","SR"], ["R","R","SR","SR","PR"]][i]
		and offers[5].stock.type == "statGrowth" and offers[5].price == 250, region.id + " 五个分层货位和固定成长价")
