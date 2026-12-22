extends "res://tests/support/rules_case.gd"

const Sim = preload("res://tests/support/room_simulation.gd")
const Tiles = preload("res://scripts/shared/rules/tiles.gd")
const SALE := {"type":"sellEquipment", "equipmentId":"second", "accept":true}
const FORGE := {"type":"forgeEquipment", "equipmentId":"blade", "operation":"enhance"}
const BOUNDS := {"N":[18,22,23,27], "R":[36,44,45,55], "SR":[72,88,90,110], "PR":[108,132,135,165]}


func run() -> void:
	_auto_salvage()
	for place in ["shop", "start", "gate", "forge"]:
		_prices(place)
		_sell(place)
	_forge()
	_room()


func _auto_salvage() -> void:
	for replace in [false, true]:
		var game := Game.new(108)
		var state := game._state
		state.activePlayerId = A
		var hero: Dictionary = state.players[A]
		Resources.grant_equipment(state, hero, r, "sword")
		var first: String = hero.equipment[0].instanceId
		Resources.grant_equipment(state, hero, r, "sword")
		var action := {"type":"chooseEquipment"}
		if replace:
			action.replaceInstanceId = first
		var before: int = hero.gold
		check.call(game.submit(A, action) and game._state.players[A].gold == before + 10
			and (game._state.players[A].equipment[0].instanceId != first) == replace,
			"同名同品质装备换下或放弃的自动回收收益相同 " + str(replace))


func _enter(game: Game, place: String, seat := A) -> void:
	var state := game._state
	state.activePlayerId = seat
	var hero: Dictionary = state.players[seat]
	var tile: Dictionary = state.map.tiles.filter(func(t): return t.type == place).front()
	hero.position = tile.id
	hero.gold = 500
	hero.blessings = [{"kind":"midasTouch", "instanceId":"gold"}]
	for id in ["first", "second"]:
		Resources.apply_equipment_stats(state, hero, {"kind":"charm", "instanceId":id}, r)
	Resources.apply_equipment_stats(state, hero, {"kind":"oniBlade", "instanceId":"blade", "enhanceLevel":2, "inscription":"might"}, r)
	Tiles.resolve_tile(state, tile, false, r)


func _prices(place: String) -> void:
	var game := Game.new(108)
	_enter(game, place)
	var s := game._state
	var start: int = s.rngSeed
	var seen := {}
	var offset := 2 if place == "forge" else 0
	var bounded := true
	for turn in range(1, 101):
		s.turn = turn
		var prices := Pve.Economy.equipment_resale_prices(s, s.players[A], r)
		for tier: String in BOUNDS:
			var amount: int = prices[tier]
			bounded = bounded and amount >= BOUNDS[tier][offset] and amount <= BOUNDS[tier][offset + 1]
			seen.get_or_add(tier, {})[amount] = true
	check.call(bounded and seen.values().all(func(values): return values.size() > 1) and start == s.rngSeed,
		place + " 四档报价在各自闭区间内浮动，不消耗对局随机数")
	var prices: Dictionary = game.view_for(A).equipmentResale
	if place in ["forge", "shop"]:
		Tiles.resolve_tile(s, s.map.tiles[s.players[A].position], false, r)
	else:
		s.turn += 1
	check.call(prices != game.view_for(A).equipmentResale, place + " 新一次到访可重新报价")


func _sell(place: String) -> void:
	var game := Game.new(108)
	_enter(game, place)
	var s := game._state
	var hero: Dictionary = s.players[A]
	var snapshot := game.snapshot()
	var prices: Dictionary = game.view_for(A).equipmentResale
	check.call(game.view_for(A).equipmentResale == prices and not game.view_for(B).has("equipmentResale")
		and game.snapshot() == snapshot, place + " 查看价格不改变状态，仅行动席可见")
	_reject(game, B, SALE)
	for bad in [null, false, 1]:
		_reject(game, A, SALE.merged({"accept":bad}, true))
	for id in [null, 1, "", "missing"]:
		_reject(game, A, SALE.merged({"equipmentId":id}, true))
	var position: int = hero.position
	hero.position = s.map.tiles.filter(func(t): return t.type == "spring").front().id
	_reject(game, A, SALE)
	hero.position = position
	var amount := floori(prices.R * 1.3)
	check.call(game.submit(A, SALE), place + " 可以主动回收第二件同名饰品")
	var after: Dictionary = game._state.players[A]
	check.call(after.gold == hero.gold + amount and after.hp == hero.hp - 4 and after.maxHp == hero.maxHp - 4
		and after.equipment == [hero.equipment[0], hero.equipment[2]] and game._state.phase == s.phase
		and game._state.rngSeed == s.rngSeed and game.view_for(A).equipmentResale == prices
		and game._state.lastEvents.any(func(e): return e.type == "goldChanged" and e.reason == "equipmentSale" and e.to - e.from == amount),
		place + " 点石成金按单件取整，生命随上限收缩，保留货架、报价和另一件同名饰品")
	_reject(game, A, SALE)
	check.call(game.submit(A, SALE.merged({"equipmentId":"first"}, true))
		and game._state.players[A].gold == hero.gold + 2 * amount, place + " 同品质第二次回收同价")
	check.call(game.submit(A, SALE.merged({"equipmentId":"blade"}, true))
		and game._state.players[A].gold == hero.gold + 2 * amount + floori(prices.SR * 1.3)
		and game._state.players[A].scrolls == hero.scrolls and not game.view_for(A).has("equipmentResale")
		and game.view_for(A).playerDerived[A].attack == hero.baseAttack, place + " 鬼切按当前 SR 结算，强化和铭刻不返还")


func _forge() -> void:
	var game := Game.new(108)
	_enter(game, "forge")
	var prices: Dictionary = game.view_for(A).equipmentResale
	check.call(game.submit(A, SALE) and game.submit(A, FORGE) and game._state.phase.forge.has("receipt")
		and game.view_for(A).equipmentResale == prices, "先回收仍可强化，落锤不刷新报价")
	var gold: int = game._state.players[A].gold
	check.call(game.submit(A, SALE.merged({"equipmentId":"blade"}, true))
		and game._state.players[A].gold == gold + floori(prices.PR * 1.3)
		and game._state.phase.forge.has("receipt"), "加工后回收里·鬼切使用 PR 报价，保留加工记录")
	Resources.grant_equipment(game._state, game._state.players[A], r, "shield")
	_reject(game, A, FORGE.merged({"equipmentId":game._state.players[A].equipment.back().instanceId}, true))
	check.call(game.submit(A, {"type":"leaveForge"}), "回收后可正常离开铁匠铺")
	_reject(game, A, SALE.merged({"equipmentId":"first"}, true))


func _room() -> void:
	var sim := Sim.new([108])
	sim.open(3)
	_enter(sim.host._game, "shop", B)
	sim.host._broadcast()
	var prices: Dictionary = sim.rooms.b.state.equipmentResale
	check.call(not sim.rooms.a.state.has("equipmentResale") and not sim.act("a", SALE).is_empty()
		and sim.reconnect("b", "back").is_empty() and sim.rooms.back.state.equipmentResale == prices,
		"其他席不能代卖，重连仍是原报价")
	var packet := sim.request("back", SALE)
	check.call(sim.host.receive("back", packet).is_empty(), "回座后可按原报价成交")
	var snapshot := sim.host._game.snapshot()
	sim.host.receive("back", packet)
	check.call(sim.host._game.snapshot() == snapshot and sim.rooms.c.state.players[B].equipment.size() == 2
		and sim.rooms.c.state.players[B].gold == 500 + floori(prices.R * 1.3), "重复请求不二次入账，旁观席同步卸装与金币")
