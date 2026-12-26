extends "res://tests/support/rules_case.gd"

## 装备穿脱、属性计算和商店扣款的边界条件。
const BattleRound = Pve.BattleRound
const Shop = preload("res://scripts/shared/rules/shop.gd")


func run() -> void:
	_equipment()
	_armor()
	_oathkeeper_cloak()
	_ultimate_wall()
	_black_sun_shard()
	_combat_equipment()
	_knife_and_vest_shop()
	_spear_and_armor_shop()
	_kings_ring_shop()
	_commerce()


func _equipment() -> void:
	var game := Game.new(108)
	var state := game._state
	var player: Dictionary = state.players[A]
	Resources.grant_equipment(state, player, r, "sword")
	Resources.grant_equipment(state, player, r, "shield")
	var old: String = player.equipment[0].instanceId
	var armor: String = player.equipment[1].instanceId
	Resources.grant_equipment(state, player, r, "militiaSabre")
	check.call(state.phase.kind == "equipmentChoice", "满槽进入换装")
	var swap := {"type":"chooseEquipment", "replaceInstanceId":old}
	_reject(game, B, swap, "禁止替其他席换装")
	_reject(game, A, {"type":"chooseEquipment", "replaceInstanceId":armor}, "禁止跨槽替换")
	var resume: Dictionary = state.phase.choice.resume
	state.phase.choice.resume = {"kind":"invalid"}
	_reject(game, A, swap, "装备结算后续阶段无效时回滚换装与折价")
	state.phase.choice.resume = resume
	check.call(game.submit(A, swap) and game._state.phase.kind == "turnComplete"
		and game._state.players[A].equipment.map(func(item): return item.kind) == ["shield", "militiaSabre"]
		and game._state.players[A].gold > player.gold, "同槽替换并折价一次")


func _armor() -> void:
	check.call(r.equipment.blacksmithsApron.rarity == "R", "铁匠围裙进入 R 级奖励和商栈")
	var sides := {"blacksmithsApron": 7, "dragonHeart": 8, "slimeSuit": 4}
	var damage := {"blacksmithsApron": [3, 3, 6], "dragonHeart": [3, 4, 7], "slimeSuit": [3, 3, 3]}
	for kind: String in sides:
		var state := Game.new(108)._state
		var player: Dictionary = state.players[A]
		var initial: int = player.maxHp
		var bonus := 0 if kind == "blacksmithsApron" else 4
		Resources.grant_equipment(state, player, r, kind)
		check.call(player.maxHp == initial + bonus and player.hp == player.maxHp, kind + " 装备时增加生命上限并等量回血")
		Pve.start_battle(state, player, "pve", "wolf", r)
		var battle: Dictionary = state.phase.battle
		var combat := BattleRound.new(state, r)
		for i in 3:
			var hp: int = battle.hpA
			combat.deal_battle_damage("b", "a", [3, 4, 7][i], func(n): return str(n))
			check.call(hp - battle.hpA == damage[kind][i], kind + " 单次伤害结算 " + str(i))
		battle.attacker = "b"
		check.call(combat.resolve(), kind + " 防御结算成功")
		var rolls: Array = state.lastEvents.filter(func(e): return e.type == "defenseRolled")
		check.call(rolls.size() == 1 and rolls[0].sides == sides[kind], kind + " 防御骰面数")
		player.hp = player.maxHp
		Resources.remove_equipment_stats(state, player, player.equipment[0].instanceId, r)
		check.call(player.maxHp == initial and player.hp == initial, kind + " 卸下后恢复生命上限")


func _oathkeeper_cloak() -> void:
	for gap: int in [-1, 0, 1]:
		var state := Game.new(108)._state
		var hero: Dictionary = state.players[A]
		var foe: Dictionary = state.players[B]
		hero.baseDefense = foe.baseAttack - gap
		Resources.grant_equipment(state, hero, r, "oathkeeperCloak")
		Resources.grant_equipment(state, foe, r, "sword")
		Pve.start_battle(state, hero, "pvp", B, r)
		var combat := BattleRound.new(state, r)
		combat.battle.attacker = "b"
		check.call(combat.resolve(), "缄誓披风防御结算成功")
		var rolls: Array = state.lastEvents.filter(func(e): return e.type == "defenseRolled" and e.side == "a")
		check.call(rolls.size() == 1 and rolls[0].sides == 7 and rolls[0].flatBonus == (3 if gap > 0 else 0),
			"缄誓披风常驻 D7，仅对方基础攻击更高时防御 +3，忽略铁剑加成，基础攻防差 %d" % gap)


func _ultimate_wall() -> void:
	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	Resources.grant_equipment(state, hero, r, "ultimateWall")
	var id: String = hero.equipment[0].instanceId
	for stage in state.map.regions.size():
		var region: Dictionary = state.map.regions[stage]
		for position: int in [region.startIndex, region.entryIndex, region.endIndex]:
			hero.position = position
			var stats := Pve.Selectors.derived(hero, r)
			check.call(stats.attack == hero.baseAttack and stats.defense == 3 + stage, "终极壁垒分阶段加防且不扣攻击 " + str(position))
	var other: Dictionary = state.players[B]
	var wall := Resources.remove_equipment_stats(state, hero, id, r)
	Resources.apply_equipment_stats(state, other, wall, r, false)
	check.call(Pve.Selectors.combat_stat(other, "defense", r) == 3 and Pve.Selectors.combat_stat(other, "attack", r) == other.baseAttack,
		"峰顶取得的终极壁垒转给山脚玩家后只加 1 防，不扣攻击")
	hero.position = state.map.regions[1].entryIndex
	Resources.apply_equipment_stats(state, hero, Resources.remove_equipment_stats(state, other, id, r), r, false)
	hero.baseAttack = 10
	Resources.grant_equipment(state, hero, r, "sword")
	Pve.start_battle(state, hero, "pvp", B, r)
	var combat := BattleRound.new(state, r)
	combat.battle.attacker = "a"
	check.call(combat.resolve() and combat.resolve(), "终极壁垒结算完整攻防")
	var attacks: Array = state.lastEvents.filter(func(e): return e.type == "attackRolled" and e.side == "a")
	var defenses: Array = state.lastEvents.filter(func(e): return e.type == "defenseRolled" and e.side == "a")
	check.call(attacks.size() == 1 and attacks[0].base == 11 and attacks[0].sides == 6, "终极壁垒完整保留攻击成长和铁剑加值")
	check.call(defenses.size() == 1 and defenses[0].base == 4 and defenses[0].sides == 8 and defenses[0].dice.size() == 1,
		"终极壁垒防御不随攻击成长变化，单颗防御骰升为 D8")
	Resources.remove_equipment_stats(state, hero, id, r)
	var restored := Pve.Selectors.derived(hero, r)
	var dice := BattleRound.dice_spec(hero, {}, r, "defense", BattleRound.new_roll_modifiers())
	check.call(restored.attack == 11 and restored.defense == 2 and dice == Vector2i(1, 6), "卸下终极壁垒恢复原属性和防御骰")


func _black_sun_shard() -> void:
	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	var before := Pve.Selectors.derived(hero, r)
	Resources.grant_equipment(state, hero, r, "blackSunShard")
	var after := Pve.Selectors.derived(hero, r)
	check.call(after.movementSides == before.movementSides and after.movementDiceCount == before.movementDiceCount,
		"黑日碎片不改变移动骰面数和数量")
	Pve.start_battle(state, hero, "pvp", B, r)
	var combat := BattleRound.new(state, r)
	var attack := combat.roll_for_side("a", "attack", BattleRound.new_roll_modifiers())
	var defense := combat.roll_for_side("a", "defense", BattleRound.new_roll_modifiers())
	check.call(attack.dice.size() == 2 and attack.sides == 6, "黑日碎片额外掷一颗攻击骰，面数不变")
	check.call(defense.dice.size() == 1 and defense.sides == 6, "黑日碎片不改变防御骰")


func _combat_equipment() -> void:
	var state := Game.new(108)._state
	var player: Dictionary = state.players[A]
	Resources.grant_equipment(state, player, r, "veteransMarchBoots")
	Resources.grant_equipment(state, player, r, "fateCoin")
	Pve.start_battle(state, player, "pve", "wolf", r)
	var combat := BattleRound.new(state, r)
	for role: String in ["attack", "defense"]:
		for round_number in [2, 3, 4, 5]:
			combat.battle.round = round_number
			var mods := BattleRound.new_roll_modifiers()
			combat._equipment_hooks("a", "beforeRoll", {"dieKind": role, "modifiers": mods})
			var expected := 1 if round_number in [3, 4] else 0
			check.call(mods.flatBonus == expected, "士兵行军靴第 %d 轮 %s 加值" % [round_number, role])
			var roll := combat.roll_for_side("a", role, mods)
			check.call(mods.extremeFaces and roll.sides == 10 and roll.dice[0] in [1, 10],
				"命运硬币将 %s 改成只出 1 或 10 的 D10" % role)

	for face in [5, 6]:
		var duel := Game.new(108)._state
		var attacker: Dictionary = duel.players[A]
		Resources.grant_equipment(duel, attacker, r, "shadowlessSword")
		Pve.start_battle(duel, attacker, "pve", "wolf", r)
		var battle: Dictionary = duel.phase.battle
		battle.attacker = "a"
		var round_logic := BattleRound.new(duel, r)
		var hp: int = battle.hpB
		# 抵消双方属性差，只让骰点决定基础伤害。
		var offset := round_logic._stat("b", "defense") - round_logic._stat("a", "attack")
		round_logic.resolve({"fixedRollDice": 1, "fixedRollValue": face, "flatBonus": offset},
			{"fixedRollDice": 1, "fixedRollValue": 5})
		check.call(hp - battle.hpB == (6 if face == 6 else 0), "无影剑能掷出 6，严格胜出才追加 5 伤害")


func _knife_and_vest_shop() -> void:
	var game := Game.new(108)
	var s := game._state
	var buyer: Dictionary = s.players[s.activePlayerId]
	s.rngSeed = 1263
	var offers: Array = Shop.roll_shop_stock(s, buyer, r).offers
	check.call(offers[1].stock.kind == "sigilCarversKnife" and offers[1].price == 140
		and offers[2].stock.kind == "wickerVest" and offers[2].price == 60, "同一商栈按 R 档出售刻刀，按 N 档出售背心")
	check.call(Pve.Economy.salvage_equipment(s, buyer, offers[1].stock, r) == 20
		and Pve.Economy.salvage_equipment(s, buyer, offers[2].stock, r) == 10, "自动回收按对应品质基价折半")


func _kings_ring_shop() -> void:
	var game := Game.new(108)
	var s := game._state
	var buyer: Dictionary = s.players[s.activePlayerId]
	buyer.gold = 300
	s.rngSeed = 8
	s.phase = {"kind":"shop","shop":Shop.roll_shop_stock(s, buyer, r)}
	var offer: Dictionary = s.phase.shop.offers[4]
	check.call(offer.stock.kind == "kingsRing" and offer.price == 270
		and game.submit(buyer.id, {"type":"buyShopOffer","offerId":offer.id}), "商栈饰品货位按 SR 档报价并购买王者之戒")
	buyer = game._state.players[buyer.id]
	check.call(buyer.gold == 30 and buyer.equipment[0].kind == "kingsRing"
		and game.submit(buyer.id, {"type":"sellEquipment","equipmentId":buyer.equipment[0].instanceId,"accept":true})
		and game._state.players[buyer.id].equipment.is_empty() and game._state.players[buyer.id].gold in range(102,119),
		"空槽自动穿戴，商栈按 SR 档回收王者之戒")


func _spear_and_armor_shop() -> void:
	var game := Game.new(108)
	var s := game._state
	var buyer: Dictionary = s.players[B]
	buyer.gold = 260
	s.rngSeed = 1523
	s.phase = {"kind":"shop","shop":Shop.roll_shop_stock(s, buyer, r)}
	check.call(game.submit(B, {"type":"buyShopOffer","offerId":1}) and game.submit(B, {"type":"buyShopOffer","offerId":2})
		and game._state.players[B].gold == 0 and game.submit(B, {"type":"leaveShop"}), "在山脚商栈购买幸运之枪和柔软铠甲")
	s = game._state
	buyer = s.players[B]
	check.call(buyer.equipment.map(func(item): return item.kind) == ["luckySpear","softArmor"]
		and buyer.equipment.all(func(item): return Game.EngineRules.Forge.enhance_price(item, r) == 100),
		"新装备按武器、防具入槽并按 R 档强化")
	var ids: Array = buyer.equipment.map(func(item): return item.instanceId)
	check.call(game.submit(B, Game.EngineRules.Trading.proposal(A, {"equipmentIds":ids}, {}))
		and game.submit(A, {"type":"respondTrade","accept":true}), "交易移交两件新装备")
	s = game._state
	for seat in [A, B]:
		var player: Dictionary = s.players[seat]
		check.call(Pve.start_battle(s, player, "pve", "wolf", r), "换装后发起普通战斗")
		var round_logic := BattleRound.new(s, r)
		round_logic.battle.attacker = "a"
		s.lastEvents.clear()
		s.rngSeed = 8224
		check.call(round_logic.resolve({}, {"fixedRollDice":1,"fixedRollValue":1}), "玩家对山狼攻击")
		var roll: Dictionary = s.lastEvents.filter(func(e): return e.type == "attackRolled").front()
		var damage: Dictionary = s.lastEvents.filter(func(e): return e.type == "battleDamage").front()
		check.call(roll.sides == (4 if seat == A else 6) and roll.dice.size() == (2 if seat == A else 1)
			and damage.amount == roll.total - int(r.enemies.wolf.defense) - 1 - int(seat == A)
			and Pve.Selectors.combat_stat(player, "defense", r) == player.baseDefense + int(seat == A),
			"只有新持有者掷 2D4、普攻伤害减一并获得防御属性")
		Pve.finish_battle(s, player, s.phase.battle, "b", "山狼", r)


func _commerce() -> void:
	var game := Game.new(108)
	var state := game._state
	var player: Dictionary = state.players[B]
	var shop := Shop.roll_shop_stock(state, player, r)
	state.phase = {"kind":"shop", "shop":shop}
	var buy := {"type":"buyShopOffer", "offerId":0}
	player.gold = shop.offers[0].price - 1
	_reject(game, B, buy, "商栈余额不足")
	player.gold += 1
	_reject(game, A, buy, "旁观者购买")
	check.call(game.submit(B, buy) and game._state.players[B].gold == 0 and game._state.phase.shop.offers[0].sold,
		"商栈刚好付清并售罄")
	_reject(game, B, buy, "重复购买已售罄货物")
	state = game._state
	state.phase = {"kind":"casino", "casino":{"playerId":B, "tileIndex":player.position, "spins":0}}
	var spin := {"type":"spinCasino"}
	_reject(game, B, spin, "余额不足不能转动轮盘")
	state.players[B].gold = 1000
	check.call(game.submit(B, spin) and game._state.phase.casino.spins == 1, "轮盘只扣一次费")
	_reject(game, B, spin, "未查看结果前不能重复付费")
	_reject(game, B, {"type":"leaveCasino"}, "未确认结果不能离开")
	check.call(game.submit(B, {"type":"acknowledgeCasinoResult"}) and game.submit(B, {"type":"leaveCasino"})
		and game._state.phase.kind == "turnComplete", "确认轮盘结果后离开")
