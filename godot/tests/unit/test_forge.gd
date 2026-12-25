extends "res://tests/support/rules_case.gd"

const Sim = preload("res://tests/support/room_simulation.gd")
const Board = preload("res://scripts/shared/rules/map.gd")
const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const Forge = preload("res://scripts/shared/rules/forge.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const LEAVE := {"type":"leaveForge"}
const SWORD := {"type":"forgeEquipment", "equipmentId":"w", "operation":"enhance"}
const MARK := {"type":"forgeEquipment", "equipmentId":"w", "operation":"inscribe", "scrollId":"p"}


func run() -> void:
	_layout()
	_recipes()
	_battle_scrolls()
	_price_tiers()
	_carvers_knife()
	_costs()
	_evolution()
	_evolution_transfer()
	_lake_transfer()
	_evolution_network()
	_combat()
	_transfer()
	_network()


func _layout() -> void:
	var with_tunnel := 0
	for seed_value in range(1, 101):
		var board := Board.generate_map(seed_value * 7919, r.map)
		var ok: bool = board.tiles.size() == 96 and board == Board.generate_map(seed_value * 7919, r.map)
		var tunnels := 0
		for region: Dictionary in board.regions:
			var counts := {}
			var streak := 0
			for i in range(region.startIndex, region.endIndex + 1):
				var tile: Dictionary = board.tiles[i]
				counts[tile.type] = counts.get(tile.type, 0) + 1
				streak = streak + 1 if tile.type in r.map.combatTypes else 0
				ok = ok and streak <= 2 and (tile.type != "forge" or tile.safeZone)
			var pair := int(counts.get("tunnel", 0))
			tunnels += pair
			ok = ok and pair in [0, 2] and counts.get("forge") == 1 and counts.shop == 2
			var battles: int = counts.battle + pair
			ok = ok and battles >= 9 and battles <= 11 and counts.elite in [2, 3] and counts.event in [7, 8, 9]
		with_tunnel += int(tunnels == 2)
		check.call(ok and tunnels in [0, 2], "每层一座安全铁匠铺，替换一场普通战斗，保留隧道与间隔 %d" % seed_value)
	check.call(with_tunnel > 0 and with_tunnel < 100, "覆盖有无隧道的地图")


func _recipes() -> void:
	for category: String in r.forge.inscriptions:
		var timing := "beforeAttackRoll" if category == "weapon" else "beforeDefenseRoll"
		for kind: String in r.forge.inscriptions[category]:
			var card: Dictionary = r.scrolls[kind]
			var expected := ["beforeAttackRoll", "beforeDefenseRoll"] if kind == "prophecy" else [timing]
			check.call(card.rarity in ["N", "R", "SR"] and kind in r.pools.scrolls and card.timings == expected,
				"常规卷轴匹配部位 " + kind)


func _battle_scrolls() -> void:
	var weapons := ["bomb","sunderArmor","sacrificialSlash","punchWind","prophecy"]
	var armor := ["catGrace","prophecy"]
	for kind: String in weapons + ["catGrace"]:
		check.call((kind in r.forge.inscriptions.weapon) == (kind in weapons)
			and (kind in r.forge.inscriptions.armor) == (kind in armor), "新铭刻部位 " + kind)
	for slot in [0, 1]:
		for kind: String in (weapons if slot == 0 else armor):
			var game := Game.new(39)
			_setup(game)
			var hero: Dictionary = game._state.players[A]
			var gear: Dictionary = hero.equipment[slot]
			gear.kind = "longinusSpear" if slot == 0 else "warcasterPauldron"
			gear.inscription = "might" if slot == 0 else "guard"
			hero.scrolls = [{"instanceId":"p", "kind":kind}]
			_visit(game)
			var price := 140 if kind in ["bomb","catGrace"] else 220
			var action := MARK.merged({"equipmentId":gear.instanceId}, true)
			hero.gold = price - 1
			_reject(game, A, action)
			hero.gold = price
			check.call(game.submit(A, action) and game._state.phase.forge.receipt.cost == price
				and game._state.phase.forge.receipt.replaced == gear.inscription and game._state.players[A].gold == 0
				and game._state.players[A].scrolls.is_empty() and game.submit(A, LEAVE), "覆盖按新材料扣费且不返还 " + kind)
			if slot == 0:
				_visit(game)
				game._state.players[A].gold = 140
				check.call(game.submit(A, SWORD) and game.submit(A, LEAVE) and Selectors.derived(game._state.players[A], r).attack == 10
					and Forge.enhance_price(game._state.players[A].equipment[0], r) == 0, "朗基努斯之枪攻击 +4，强化一次变为 +5")
			hero = game._state.players[A]
			Pve.start_battle(game._state, hero, "pve", "wolf", r)
			check.call(hero.scrolls.size() == 1 and hero.scrolls[0].temporary and hero.scrolls[0].kind == kind,
				"保留铭刻并发放一张临时副本 " + kind)
			check.call(Pve.retreat(game._state, r) and hero.scrolls.is_empty(), "撤退清理临时副本 " + kind)
	check.call(Forge.inscription_price({"kind":"sword"}, {"kind":"reverseScale"}, r) == 0
		and Forge.inscription_price({"kind":"sword"}, {"kind":"dragonStrike"}, r) == 0, "旧 SR 与 PR 卷轴仍按名单限制")


func _price_tiers() -> void:
	# 每行依次为强化、铭刻 N、R、SR 卷轴。
	var prices := {"N":[60, 40, 100, 180], "R":[100, 60, 120, 200], "SR":[140, 80, 140, 220], "PR":[180, 100, 160, 240]}
	for kind: String in r.pools.equipment:
		var info: Dictionary = r.equipment[kind]
		var item := {"kind":kind}
		var row: Array = prices[info.rarity]
		check.call(Forge.enhance_price(item, r) == (0 if info.category == "accessory" or kind == "sigilCarversKnife" else row[0]), "强化报价 " + kind)
		for scroll: String in r.forge.inscriptions.get(info.category, []):
			var expected: int = row[1 + ["N", "R", "SR"].find(r.scrolls[scroll].rarity)]
			check.call(Forge.inscription_price(item, {"kind":scroll}, r) == expected, "铭刻报价 " + kind + " " + scroll)
	var actions := [SWORD, MARK, MARK.merged({"scrollId":"f"}, true)]
	for weapon: String in ["sword", "blackIronGreatsword", "echoBlade", "throneBreaker"]:
		for i in actions.size():
			var game := Game.new(39)
			_setup(game)
			_visit(game)
			var hero: Dictionary = game._state.players[A]
			hero.equipment[0].kind = weapon
			var cost: int = prices[r.equipment[weapon].rarity][i]
			hero.gold = cost - 1
			_reject(game, A, actions[i])
			hero.gold = cost
			check.call(game.submit(A, actions[i]) and game._state.phase.forge.receipt.cost == cost
				and game._state.players[A].gold == 0, "%s 第 %d 档工费与实际扣款一致" % [weapon, i])


func _setup(game: Game, seat := A) -> int:
	var state := game._state
	state.activePlayerId = seat
	var player: Dictionary = state.players[seat]
	player.gold = 500
	player.equipment = [{"kind":"sword","instanceId":"w"}, {"kind":"shield","instanceId":"a"},
		{"kind":"travelerBoots","instanceId":"s"}, {"kind":"charm","instanceId":"x"}]
	player.scrolls = [{"kind":"precision","instanceId":"p"}, {"kind":"precision","instanceId":"p2"},
		{"kind":"frostNail","instanceId":"f"}, {"kind":"dodge","instanceId":"d"},
		{"kind":"recklessGamble","instanceId":"sr"}, {"kind":"might","instanceId":"temp","temporary":true},
		{"kind":"octahedralDieSeal","instanceId":"any"}, {"kind":"scavengersSatchelGuard","instanceId":"special"}]
	var tile: Dictionary = state.map.tiles.filter(func(t): return t.type == "forge").front()
	player.position = tile.id
	state.players[B if seat == A else A].position = tile.id
	return tile.id


func _visit(game: Game) -> void:
	var s := game._state
	var tile: Dictionary = s.map.tiles[s.players[s.activePlayerId].position]
	check.call(Tiles.resolve_tile(s, tile, true, r) and s.phase.kind == "forge", "同格安全进店")


func _costs() -> void:
	var game := Game.new(39)
	_setup(game)
	_reject(game, A, SWORD)
	_visit(game)
	_reject(game, B, MARK)
	_reject(game, B, LEAVE)
	_reject(game, A, {"type":"endTurn"})
	_reject(game, A, SWORD.merged({"equipmentId":"x"}, true))
	_reject(game, A, SWORD.merged({"operation":"unknown"}, true))
	for bad_id in ["sr", "any", "d", "temp", "missing"]:
		_reject(game, A, MARK.merged({"scrollId":bad_id}, true))
	for id in ["a", "s", "x", "missing"]:
		_reject(game, A, MARK.merged({"equipmentId":id}, true))
	_reject(game, A, MARK.merged({"equipmentId":"a", "scrollId":"special"}, true))
	game._state.players[A].gold = 39
	_reject(game, A, MARK)
	_reject(game, A, SWORD)
	game._state.players[A].gold = 40
	var seed_before: int = game._state.rngSeed
	check.call(game.submit(A, MARK) and game._state.players[A].gold == 0 and game._state.rngSeed == seed_before
		and game._state.players[A].scrolls[0].instanceId == "p2" and game._state.players[A].equipment[0].inscription == "precision",
		"只用选中的一张卷轴，刚好扣清，不消耗随机数")
	_reject(game, A, MARK)
	game._state.players[A].gold = 280
	_reject(game, A, SWORD)
	check.call(game.submit(A, LEAVE) and game._state.phase.kind == "turnComplete", "锻造后离开")
	_visit(game)
	_reject(game, A, MARK.merged({"scrollId":"p2"}, true))
	check.call(game.submit(A, SWORD) and game.submit(A, LEAVE), "重访后强化已铭刻装备")
	_visit(game)
	_reject(game, A, SWORD)
	check.call(game.submit(A, MARK.merged({"scrollId":"f"}, true)) and game._state.phase.forge.receipt.replaced == "precision"
		and game._state.players[A].equipment[0].inscription == "frostNail" and game._state.players[A].gold == 120, "R 级覆盖原铭刻且保留强化")
	for id in ["a", "s"]:
		game.submit(A, LEAVE)
		_visit(game)
		check.call(game.submit(A, SWORD.merged({"equipmentId":id}, true)), "强化槽位 " + id)
	var player: Dictionary = game._state.players[A]
	var derived := Selectors.derived(player, r)
	check.call(derived.attack == 7 and derived.defense == 4 and derived.movementSides == 8 and player.gold == 0
		and player.baseAttack == 5 and player.baseDefense == 2, "三种强化只修改装备贡献，不改基础属性")
	check.call(Catalog.equipped_info(player.equipment[0]).description.contains("寒霜钉")
		and not Catalog.equipment_info("sword").description.contains("铭刻"), "强化和铭刻不会污染同名装备目录")


func _evolution() -> void:
	var game := Game.new(39)
	_setup(game)
	var hero: Dictionary = game._state.players[A]
	hero.equipment[0].kind = "oniBlade"
	hero.gold = 340
	_visit(game)
	check.call(game.submit(A, MARK) and game.submit(A, LEAVE), "基础鬼切可先铭刻，普通铭刻不升档")
	var original := game.snapshot()
	var tiers := ["N", "R", "SR", "PR"]
	for level in 4:
		_visit(game)
		var state := game._state
		hero = state.players[A]
		var blade: Dictionary = hero.equipment.front()
		var tier: String = tiers[level]
		var info := Catalog.equipped_info(blade)
		var cost: int = [60, 100, 140, 0][level]
		check.call(info.rarity == tier and Forge.Progress.level(blade, r) == level
			and blade.kind == ("oniBladeAwakened" if level == 3 else "oniBlade")
			and blade.instanceId == "w" and blade.inscription == "precision" and info.description.contains("精准卷轴")
			and hero.scrolls == original.players[A].scrolls and state.rngSeed == original.rngSeed,
			"鬼切原地升档，不动铭刻、手牌或随机游标 " + tier)
		check.call(Selectors.derived(hero, r).attack == hero.baseAttack + level
			and Selectors.bonus(hero, "dieSides", "initiative", r) == 1
			and Selectors.bonus(hero, "dieSides", "attack", r) == 0 and (level == 0 or info.description.contains("攻击 +%d" % level)),
			"每次只加一点攻击，始终先攻骰 +1 " + tier)
		check.call(Forge.enhance_price(blade, r) == cost and Forge.inscription_price(blade, {"kind":"might"}, r) == 40 + level * 20
			and Forge.inscription_price(blade, {"kind":"frostNail"}, r) == 100 + level * 20, "按当前档位报价 " + tier)
		var scrap := game.snapshot()
		check.call(Pve.Economy.salvage_equipment(scrap, scrap.players[A], blade, r) == [10, 20, 40, 60][level],
			"自动回收按实例当前品质的商栈基价打五折 " + tier)
		if level == 3:
			_reject(game, A, SWORD)
			break
		var gold: int = hero.gold
		hero.gold = cost - 1
		_reject(game, A, SWORD)
		hero.gold = gold
		_reject(game, B, SWORD)
		check.call(game.submit(A, SWORD), "鬼切强化 " + tier)
		var receipt: Dictionary = game._state.phase.forge.receipt
		check.call(receipt.fromRarity == tier and receipt.toRarity == tiers[level + 1] and receipt.cost == cost
			and receipt.has("evolvedFrom") == (level == 2) and game._state.players[A].gold == gold - cost,
			"升档前计费且只有第三次触发进化 " + tier)
		_reject(game, A, SWORD)
		check.call(game.submit(A, LEAVE), "同一家铁匠铺下次到访可继续加工")
	check.call(hero.gold == 0 and Catalog.equipment_info("oniBlade").rarity == "N", "总强化费 300，基础目录仍为 N")
	hero.gold = 160
	check.call(game.submit(A, MARK.merged({"scrollId":"f"}, true)) and game._state.players[A].gold == 0
		and game._state.players[A].equipment[0].kind == "oniBladeAwakened"
		and game._state.players[A].equipment[0].inscription == "frostNail"
		and not game._state.phase.forge.receipt.has("evolvedFrom"), "进化后按 PR 价覆盖铭刻，不重播进化")
	var fresh := Game.new(39)._state
	check.call(Pve.Resources.grant_equipment(fresh, fresh.players[A], r, "oniBladeAwakened").is_empty()
		and fresh.players[A].equipment.is_empty(), "不能直接发放进化形态")


func _lake_transfer() -> void:
	var game := Game.new(362)
	var blade := {"kind":"oniBlade","instanceId":"w","enhanceLevel":2,"inscription":"might"}
	var other := {"kind":"oniBlade","instanceId":"other"}
	game._state.players[B].equipment = [blade]
	game._state.players[A].equipment = [other]
	check.call(game.submit(B, {"type":"rollMovement"}) and game.submit(B, {"type":"chooseLakeGoddess","option":"silver"})
		and game.submit(B, {"type":"acknowledgeMapEvent"}), "一把鬼切获得湖中女神加成")
	var trade := Game.EngineRules.Trading.proposal(A, {"equipmentIds":["w"]}, {"equipmentIds":["other"]})
	check.call(game.submit(B, trade) and game.submit(A, {"type":"respondTrade","accept":true})
		and game.view_for(B).playerDerived[A].attack == 8 and game.view_for(B).playerDerived[B].attack == 5,
		"交易同名武器时女神加成和强化一起转移")
	var tile: Dictionary = game._state.map.tiles.filter(func(t): return t.type == "forge").front()
	game._state.players[A].gold = 140
	game._state.players[A].position = tile.id
	game._state.activePlayerId = A
	_visit(game)
	check.call(game.submit(A, SWORD) and game.submit(A, LEAVE), "银色加成不改变强化价格或上限")
	var evolved: Dictionary = game._state.players[A].equipment[0]
	var info := Catalog.equipped_info(evolved)
	check.call(evolved.kind == "oniBladeAwakened" and evolved.instanceId == "w" and evolved.inscription == "might"
		and evolved.lakeAttackBonus == 1 and game.view_for(B).playerDerived[A].attack == 9
		and info.description.contains("湖中女神 · 武器攻击 +1") and info.description.contains("强化 3 次")
		and not Catalog.equipment_info(evolved.kind).description.contains("湖中女神"), "进化后加成与铭刻保留，目录不变")
	game._state.phase = {"kind":"pvpPenalty","penalty":{"winnerId":B,"loserId":A,"tileIndex":1,"resume":"turnComplete"}}
	_reject(game, B, {"type":"choosePvpPenalty","choice":"resource","resourceType":"equipment","instanceId":"w"})
	check.call(game.submit(B, {"type":"choosePvpPenalty","choice":"scroll"})
		and game.view_for(A).playerDerived[A].attack == 9 and game.view_for(A).playerDerived[B].attack == 5,
		"战败后女神加成、强化和铭刻仍归原持有者")
	_visit(game)
	check.call(game.submit(A, {"type":"sellEquipment","equipmentId":"w","accept":true})
		and game._state.players[A].equipment.is_empty() and game.view_for(A).playerDerived[A].attack == 5,
		"回收后武器的全部攻击修正失效")
	var plain := {"kind":"sword","instanceId":"plain","lakeAttackBonus":1}
	check.call(not Catalog.equipped_info(plain).forged and not Forge.enhancement_offer(plain, r).is_empty(),
		"单独的湖中女神加成不算锻造，仍可强化")


func _evolution_transfer() -> void:
	var game := Game.new(108)
	_setup(game)
	var s := game._state
	var sr := {"instanceId":"w","kind":"oniBlade","enhanceLevel":2,"inscription":"might"}
	var fresh := {"instanceId":"other","kind":"oniBlade"}
	s.players[A].equipment = [sr]
	s.players[B].equipment = [fresh]
	s.phase = {"kind":"awaitingRoll"}
	var offer := Game.EngineRules.Trading.proposal(B, {"equipmentIds":["w"]}, {"equipmentIds":["other"]})
	check.call(game.submit(A, offer) and game.submit(B, {"type":"respondTrade","accept":true})
		and game._state.players[A].equipment == [fresh] and game._state.players[B].equipment == [sr]
		and game.view_for(A).playerDerived[A].attack == 5 and game.view_for(A).playerDerived[B].attack == 7,
		"交换同名鬼切时等级、攻击与铭刻随各自实例转移")
	game._state.activePlayerId = B
	game._state.players[B].gold = 140
	_visit(game)
	check.call(game.submit(B, SWORD) and game.submit(B, LEAVE), "新持有者只需再强化一次")
	var evolved: Dictionary = game._state.players[B].equipment[0]
	check.call(evolved.kind == "oniBladeAwakened" and evolved.inscription == "might"
		and game.view_for(A).playerDerived[B].attack == 8, "交易后进化保留强化和铭刻")
	game._state.phase = {"kind":"pvpPenalty","penalty":{"winnerId":A,"loserId":B,"tileIndex":1,"resume":"turnComplete"}}
	_reject(game, A, {"type":"choosePvpPenalty","choice":"equipment","instanceId":"w"})


func _evolution_network() -> void:
	var sim := Sim.new([108])
	sim.open(3)
	var game := sim.host._game
	_setup(game, B)
	game._state.players[B].equipment[0] = {"kind":"oniBlade","instanceId":"w","enhanceLevel":2,"inscription":"might"}
	_visit(game)
	sim.host._broadcast()
	check.call(not sim.act("a", SWORD).is_empty(), "旁观者不能代为进化")
	var request := sim.request("b", SWORD)
	check.call(sim.host.receive("b", request).is_empty(), "联机进化成功")
	var paid := game.snapshot()
	sim.host.receive("b", request)
	check.call(game.snapshot() == paid and sim.reconnect("b", "back").is_empty() and not sim.act("back", SWORD).is_empty(),
		"重发请求或重连不重复扣费或进化")
	for peer: String in ["a", "back", "c"]:
		var view: Dictionary = sim.rooms[peer].state
		var item: Dictionary = view.players[B].equipment[0]
		check.call(item.instanceId == "w" and item.kind == "oniBladeAwakened" and item.inscription == "might"
			and Catalog.equipped_info(item).rarity == "PR" and view.playerDerived[B].attack == 8 and view.players[B].gold == 360
			and view.phase.forge.receipt.evolvedFrom == "oniBlade" and view.phase.forge.receipt.toRarity == "PR",
			"所有席位收到同一把进化武器与收据 " + peer)
	check.call(sim.rooms.c.state.players[B].scrolls == game._state.players[B].scrolls
		and sim.rooms.back.state.lastEvents.is_empty(), "旁观者看见完整手牌，回座不重播落锤")


func _carvers_knife() -> void:
	var sim := Sim.new([108])
	sim.open(3)
	var game := sim.host._game
	_setup(game, B)
	var hero: Dictionary = game._state.players[B]
	hero.equipment[0].kind = "sigilCarversKnife"
	hero.scrolls = hero.scrolls.slice(0, 3)
	_visit(game)
	sim.host._broadcast()
	var before := game.snapshot()
	check.call(not sim.act("b", SWORD).is_empty() and game.snapshot() == before, "房主拒绝强化符匠刻刀，不扣费或消耗加工机会")
	check.call(sim.act("b", MARK).is_empty() and sim.rooms.a.state.phase.forge.receipt.cost == 60
		and game._state.players[B].scrolls.size() == 2 and sim.act("b", LEAVE).is_empty(), "R 刻刀铭刻 N 卷轴只消耗一张材料")
	_visit(game)
	check.call(game.submit(B, MARK.merged({"scrollId":"f"}, true)) and game._state.phase.forge.receipt.replaced == "precision"
		and game._state.players[B].gold == 320 and game.submit(B, LEAVE), "刻刀覆盖 R 卷轴按 R 档扣 120 金币")
	var s := game._state
	hero = s.players[B]
	for kind in ["pve", "pvp"]:
		check.call(Pve.start_battle(s, hero, kind, "wolf" if kind == "pve" else A, r), "携带铭刻刻刀开战")
		var copies: Array = hero.scrolls.filter(func(card): return card.get("temporary", false))
		check.call(copies.size() == 2 and copies[0].instanceId != copies[1].instanceId
			and copies.all(func(card): return card.kind == "frostNail")
			and game.view_for(A).players[B].scrolls == hero.scrolls, "每场获得两个独立的新铭刻副本，双方可见 " + kind)
		Pve.finish_battle(s, hero, s.phase.battle, "b", "山狼", r)
		check.call(hero.scrolls.size() == 1 and hero.scrolls[0].instanceId == "p2", "战斗结束只保留常驻牌 " + kind)
	hero.equipment[0].enhanced = true
	check.call(Selectors.derived(hero, r).attack == hero.baseAttack and Forge.enhance_price(hero.equipment[0], r) == 0,
		"旧刻刀原有强化属性仍有效，禁止再次强化")


func _combat() -> void:
	var game := Game.new(39)
	_setup(game)
	_visit(game)
	check.call(game.submit(A, MARK) and game.submit(A, LEAVE), "铭刻攻击牌")
	_visit(game)
	check.call(game.submit(A, MARK.merged({"equipmentId":"a", "scrollId":"d"}, true)) and game.submit(A, LEAVE), "铭刻防守牌")
	var s := game._state
	var hero: Dictionary = s.players[A]
	hero.scrolls = [{"kind":"precision","instanceId":"original"}]
	for round_index in 2:
		check.call(Pve.start_battle(s, hero, "pve", "wolf", r), "铭刻每场发牌 %d" % round_index)
		var temporary: Array = hero.scrolls.filter(func(card): return card.get("temporary",false))
		check.call(temporary.map(func(card): return card.kind) == ["precision", "dodge"] and
			temporary[0].instanceId in Selectors.playable_scrolls(hero, "beforeAttackRoll", s.phase.battle, r)
			and temporary[1].instanceId in Selectors.playable_scrolls(hero, "beforeDefenseRoll", s.phase.battle, r),
			"临时副本与普通牌遵守相同的出牌时机")
		check.call(game.view_for(B).players[A].scrolls == hero.scrolls,
			"开战后其他玩家也能查看临时牌")
		Pve.finish_battle(s, hero, s.phase.battle, "b", "山狼", r)
		check.call(hero.scrolls.size() == 1 and hero.scrolls.front().instanceId == "original", "战后只清除临时副本")
	hero.equipment[0].kind = "throneBreaker"
	hero.equipment[1].kind = "warcasterPauldron"
	check.call(Pve.start_battle(s, hero, "pvp", B, r) and hero.scrolls.size() == 4
		and Selectors.playable_scrolls(hero, "beforeAttackRoll", s.phase.battle, r).is_empty(), "自带牌与铭刻均发放，魔战肩仍禁止攻击出牌")


func _transfer() -> void:
	var game := Game.new(108)
	_setup(game)
	var s := game._state
	var item: Dictionary = s.players[A].equipment[0]
	item.enhanced = true
	item.inscription = "might"
	s.phase = {"kind":"turnComplete"}
	var sell := Game.EngineRules.Trading.proposal(B, {"equipmentIds":["w"]}, {"gold":1})
	check.call(game.submit(A, sell) and game.submit(B, {"type":"respondTrade","accept":true})
		and game._state.players[B].equipment[0] == item
		and game.view_for(A).playerDerived[A].attack == 5 and game.view_for(B).playerDerived[B].attack == 7,
		"交易转移原装备与效果，卖方失去加成")
	s = game._state
	s.phase = {"kind":"pvpPenalty","penalty":{"winnerId":A,"loserId":B,"tileIndex":1,"resume":"turnComplete"}}
	_reject(game, B, {"type":"choosePvpPenalty","choice":"resource","resourceType":"equipment","instanceId":"w"})
	_reject(game, A, {"type":"choosePvpPenalty","choice":"resource","resourceType":"equipment","instanceId":"w"})


func _network() -> void:
	var sim := Sim.new([108])
	sim.open(3)
	var game := sim.host._game
	var position := _setup(game, B)
	var player: Dictionary = game._state.players[B]
	player.equipment[0].kind = "throneBreaker"
	player.position = 1
	player.scrolls.append({"kind":"anywhereDoor","instanceId":"door"})
	sim.host._broadcast()
	check.call(sim.act("b", {"type":"useMapScroll","instanceId":"door","targetPosition":position}).is_empty()
		and sim.rooms.a.state.phase.kind == "forge" and not sim.act("a", MARK).is_empty(), "任意门到店，非本席不能加工")
	check.call(sim.reconnect("b", "again").is_empty() and not sim.rooms.again.state.phase.forge.has("receipt"),
		"进店回座不自动扣费")
	var request := sim.request("again", MARK)
	check.call(sim.host.receive("again", request).is_empty() and sim.rooms.c.state.phase.forge.receipt.cost == 100
		and sim.rooms.c.state.players[B].equipment[0].inscription == "precision"
		and sim.rooms.c.state.players[B].scrolls == game._state.players[B].scrolls,
		"铭刻结果和剩余手牌均公开")
	var paid := game.snapshot()
	sim.host.receive("again", request)
	check.call(game.snapshot() == paid and sim.reconnect("again", "back").is_empty()
		and not sim.act("back", SWORD).is_empty() and game._state.players[B].gold == 400, "PR 武器铭刻 N 卷轴，重连、重发不能重复扣费")
	check.call(sim.act("back", LEAVE).is_empty() and game._state.phase.kind == "awaitingRoll", "卷轴落点离店恢复原骰权")
	_visit(game)
	game.set_online(B, false)
	check.call(game.handle_disconnect_timeout(B) and game._state.activePlayerId != B
		and game._state.players[B].gold == 400, "未锻造超时直接离店换席")
