extends "res://tests/support/catalog_fixture.gd"

const Game = preload("res://scripts/shared/session/local_game.gd")
const Sim = preload("res://tests/support/room_simulation.gd")
const Board = preload("res://scripts/shared/rules/map.gd")
const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const Selectors = preload("res://scripts/shared/rules/selectors.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const A := "player1"
const B := "player2"
const LEAVE := {"type":"leaveForge"}
const SWORD := {"type":"forgeEquipment", "equipmentId":"w", "operation":"enhance"}
const MARK := {"type":"forgeEquipment", "equipmentId":"w", "operation":"inscribe", "scrollId":"p"}


func run() -> void:
	_layout()
	_recipes()
	_costs()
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
			check.call(card.rarity in ["N", "R"] and kind in r.pools.scrolls and card.timings == [timing]
				and r.forge.inscriptionPrices[card.rarity] == (60 if card.rarity == "N" else 120), "常规卷轴匹配部位与工费 " + kind)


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


func _reject(game: Game, seat: String, action: Dictionary) -> void:
	var before := game.snapshot()
	check.call(not game.submit(seat, action) and game.snapshot() == before, "拒绝无效锻造，完整状态不变 " + str(action))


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
	game._state.players[A].gold = 59
	_reject(game, A, MARK)
	_reject(game, A, SWORD)
	game._state.players[A].gold = 60
	var seed_before: int = game._state.rngSeed
	check.call(game.submit(A, MARK) and game._state.players[A].gold == 0 and game._state.rngSeed == seed_before
		and game._state.players[A].scrolls[0].instanceId == "p2" and game._state.players[A].equipment[0].inscription == "precision",
		"只用选中的一张卷轴，刚好扣清，不消耗随机数")
	_reject(game, A, MARK)
	game._state.players[A].gold = 420
	_reject(game, A, SWORD)
	check.call(game.submit(A, LEAVE) and game._state.phase.kind == "turnComplete", "锻造后离开")
	_visit(game)
	_reject(game, A, MARK.merged({"scrollId":"p2"}, true))
	check.call(game.submit(A, SWORD) and game.submit(A, LEAVE), "重访后强化已铭刻装备")
	_visit(game)
	_reject(game, A, SWORD)
	check.call(game.submit(A, MARK.merged({"scrollId":"f"}, true)) and game._state.phase.forge.receipt.replaced == "precision"
		and game._state.players[A].equipment[0].inscription == "frostNail" and game._state.players[A].gold == 200, "R 级覆盖原铭刻且保留强化")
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
		check.call(game.view_for(B).players[A].scrolls.all(func(card): return card.hidden and not card.has("kind")),
			"开战后其他玩家仍只能看到卡背")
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
	s.phase = {"kind":"tradeOffer", "trade":{"aPlayerId":A, "bPlayerId":B, "tileIndex":1,
		"offerA":{"status":"pending"}, "offerB":{"status":"pending"}}}
	var sell := {"type":"submitTradeOffer","side":"a","gold":0,"scrollInstanceIds":[],"equipmentInstanceIds":["w"]}
	var buy := {"type":"submitTradeOffer","side":"b","gold":1,"scrollInstanceIds":[],"equipmentInstanceIds":[]}
	var accept := {"type":"confirmTrade","accept":true}
	check.call(game.submit(A, sell) and game.submit(B, buy) and game.submit(A, accept.merged({"side":"a"}))
		and game.submit(B, accept.merged({"side":"b"})) and game._state.players[B].equipment[0] == item
		and game.view_for(A).playerDerived[A].attack == 5 and game.view_for(B).playerDerived[B].attack == 7,
		"交易转移原装备与效果，卖方失去加成")
	s = game._state
	s.players[A].equipment.append({"kind":"sword","instanceId":"old"})
	s.phase = {"kind":"pvpPenalty","penalty":{"winnerId":A,"loserId":B,"tileIndex":1,"resume":"turnComplete"}}
	check.call(game.submit(B, {"type":"choosePvpPenalty","choice":"resource","resourceType":"equipment","instanceId":"w"})
		and game._state.phase.kind == "equipmentChoice" and game._state.phase.choice.offered == item
		and game.submit(A, {"type":"chooseEquipment","replaceInstanceId":"old"}) and item in game._state.players[A].equipment
		and game.view_for(A).playerDerived[A].attack == 7 and game.view_for(B).playerDerived[B].attack == 5,
		"对战交付与满槽替换保留铭刻和强化")


func _network() -> void:
	var sim := Sim.new([108])
	sim.open(3)
	var game := sim.host._game
	var position := _setup(game, B)
	var player: Dictionary = game._state.players[B]
	player.position = 1
	player.scrolls.append({"kind":"anywhereDoor","instanceId":"door"})
	sim.host._broadcast()
	check.call(sim.act("b", {"type":"useMapScroll","instanceId":"door","targetPosition":position}).is_empty()
		and sim.rooms.a.state.phase.kind == "forge" and not sim.act("a", MARK).is_empty(), "任意门到店，非本席不能加工")
	check.call(sim.reconnect("b", "again").is_empty() and not sim.rooms.again.state.phase.forge.has("receipt"),
		"进店回座不自动扣费")
	var request := sim.request("again", MARK)
	check.call(sim.host.receive("again", request).is_empty() and sim.rooms.c.state.phase.forge.has("receipt")
		and sim.rooms.c.state.players[B].equipment[0].inscription == "precision"
		and sim.rooms.c.state.players[B].scrolls.all(func(card): return card.hidden and not card.has("kind")),
		"铭刻结果公开但剩余手牌保密")
	var paid := game.snapshot()
	sim.host.receive("again", request)
	check.call(game.snapshot() == paid and sim.reconnect("again", "back").is_empty()
		and not sim.act("back", SWORD).is_empty() and game._state.players[B].gold == 440, "重连、重发不能重复扣费")
	check.call(sim.act("back", LEAVE).is_empty() and game._state.phase.kind == "awaitingRoll", "卷轴落点离店恢复原骰权")
	_visit(game)
	game.set_online(B, false)
	check.call(game.handle_disconnect_timeout(B) and game._state.activePlayerId != B
		and game._state.players[B].gold == 440, "未锻造超时直接离店换席")
