extends RefCounted

## 有意构造难以靠整局覆盖的错误输入，检查拒绝后不扣费、不消耗随机数、不丢失待办。
const Game = preload("res://scripts/shared/session/local_game.gd")
const Resources = preload("res://scripts/shared/rules/resources.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const BattleRound = preload("res://scripts/shared/rules/battle_round.gd")
const Shop = preload("res://scripts/shared/rules/shop.gd")
const A = "player1"
const B = "player2"
const FIXED_ONE := {"fixedRollDice":1, "fixedRollValue":1}
var check: Callable
var data := Game.RulesData.load_rules()


func _init(check_fn: Callable) -> void:
	check = check_fn


func run() -> void:
	_equipment()
	_armor()
	_ultimate_wall()
	_combat_equipment()
	_rock_armor()
	_cunning()
	_flesh_attacks()
	_bear_rage()
	_commerce()
	_trade()
	_pvp_retreat()
	_penalty()
	_event()
	_treasure()
	_treasure_hunter()
	_coin_rain()
	_spring()


func _reject(game: Game, seat: String, action: Dictionary, label: String) -> void:
	var before := game.snapshot()
	check.call(not game.submit(seat, action) and game.snapshot() == before, label + "，完整状态不变")


func _equipment() -> void:
	var game := Game.new(108)
	var state := game._state
	var player: Dictionary = state.players[A]
	Resources.grant_equipment(state, player, data, "sword")
	Resources.grant_equipment(state, player, data, "shield")
	var old: String = player.equipment[0].instanceId
	var armor: String = player.equipment[1].instanceId
	Resources.grant_equipment(state, player, data, "militiaSabre")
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
	check.call(data.equipment.blacksmithsApron.rarity == "R", "铁匠围裙进入 R 级奖励和商栈")
	var sides := {"blacksmithsApron": 7, "dragonHeart": 8, "slimeSuit": 4}
	var damage := {"blacksmithsApron": [3, 3, 6], "dragonHeart": [3, 4, 7], "slimeSuit": [3, 3, 3]}
	for kind: String in sides:
		var state := Game.new(108)._state
		var player: Dictionary = state.players[A]
		var initial: int = player.maxHp
		var bonus := 0 if kind == "blacksmithsApron" else 4
		Resources.grant_equipment(state, player, data, kind)
		check.call(player.maxHp == initial + bonus and player.hp == player.maxHp, kind + " 装备时增加生命上限并等量回血")
		Pve.start_battle(state, player, "pve", "wolf", data)
		var battle: Dictionary = state.phase.battle
		var combat := BattleRound.new(state, data)
		for i in 3:
			var hp: int = battle.hpA
			combat.deal_battle_damage("b", "a", [3, 4, 7][i], func(n): return str(n))
			check.call(hp - battle.hpA == damage[kind][i], kind + " 单次伤害结算 " + str(i))
		battle.attacker = "b"
		check.call(combat.resolve(), kind + " 防御结算成功")
		var rolls: Array = state.lastEvents.filter(func(e): return e.type == "defenseRolled")
		check.call(rolls.size() == 1 and rolls[0].sides == sides[kind], kind + " 防御骰面数")
		player.hp = player.maxHp
		Resources.remove_equipment_stats(state, player, player.equipment[0].instanceId, data)
		check.call(player.maxHp == initial and player.hp == initial, kind + " 卸下后恢复生命上限")


func _ultimate_wall() -> void:
	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	Resources.grant_equipment(state, hero, data, "ultimateWall")
	var id: String = hero.equipment[0].instanceId
	for stage in state.map.regions.size():
		var region: Dictionary = state.map.regions[stage]
		for position: int in [region.startIndex, region.entryIndex, region.endIndex]:
			hero.position = position
			var stats := Pve.Selectors.derived(hero, data)
			check.call(stats.attack == 3 and stats.defense == 3 + stage, "终极壁垒按穿戴者所在区域生效 " + str(position))
	var other: Dictionary = state.players[B]
	var wall := Resources.remove_equipment_stats(state, hero, id, data)
	Resources.apply_equipment_stats(state, other, wall, data, false)
	check.call(Pve.Selectors.combat_stat(other, "defense", data) == 3, "峰顶取得的终极壁垒转给山脚玩家后只加 1 防")
	hero.position = state.map.regions[1].entryIndex
	Resources.apply_equipment_stats(state, hero, Resources.remove_equipment_stats(state, other, id, data), data, false)
	hero.baseAttack = 10
	Resources.grant_equipment(state, hero, data, "sword")
	Pve.start_battle(state, hero, "pvp", B, data)
	var combat := BattleRound.new(state, data)
	combat.battle.attacker = "a"
	check.call(combat.resolve() and combat.resolve(), "终极壁垒结算完整攻防")
	var attacks: Array = state.lastEvents.filter(func(e): return e.type == "attackRolled" and e.side == "a")
	var defenses: Array = state.lastEvents.filter(func(e): return e.type == "defenseRolled" and e.side == "a")
	check.call(attacks.size() == 1 and attacks[0].base == 9 and attacks[0].sides == 6, "只扣 2 点攻击，保留成长和铁剑加值")
	check.call(defenses.size() == 1 and defenses[0].base == 4 and defenses[0].sides == 8 and defenses[0].dice.size() == 1,
		"终极壁垒防御不随攻击成长变化，单颗防御骰升为 D8")
	Resources.remove_equipment_stats(state, hero, id, data)
	var restored := Pve.Selectors.derived(hero, data)
	var dice := BattleRound.dice_spec(hero, {}, data, "defense", BattleRound.new_roll_modifiers())
	check.call(restored.attack == 11 and restored.defense == 2 and dice == Vector2i(1, 6), "卸下终极壁垒恢复原属性和防御骰")


func _combat_equipment() -> void:
	var state := Game.new(108)._state
	var player: Dictionary = state.players[A]
	Resources.grant_equipment(state, player, data, "veteransMarchBoots")
	Resources.grant_equipment(state, player, data, "fateCoin")
	Pve.start_battle(state, player, "pve", "wolf", data)
	var combat := BattleRound.new(state, data)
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
		Resources.grant_equipment(duel, attacker, data, "shadowlessSword")
		Pve.start_battle(duel, attacker, "pve", "wolf", data)
		var battle: Dictionary = duel.phase.battle
		battle.attacker = "a"
		var round_logic := BattleRound.new(duel, data)
		var hp: int = battle.hpB
		# 抵消双方属性差，只让骰点决定基础伤害。
		var offset := round_logic._stat("b", "defense") - round_logic._stat("a", "attack")
		round_logic.resolve({"fixedRollDice": 1, "fixedRollValue": face, "flatBonus": offset},
			{"fixedRollDice": 1, "fixedRollValue": 5})
		check.call(hp - battle.hpB == (6 if face == 6 else 0), "无影剑能掷出 6，严格胜出才追加 5 伤害")


func _monster(kind: String, affix := "") -> BattleRound:
	var state := Game.new(108)._state
	check.call(Pve.start_battle(state, state.players[A], "pve", kind, data, {}, affix), "开战 " + affix + kind)
	state.phase.battle.attacker = "a"
	return BattleRound.new(state, data)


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
		and duel.state.lastEvents.filter(func(e): return e.type == "battleDamage" and e.amount == 0).size() == data.limits.maxAttacksPerRound,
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
	var restored := BattleRound.new(duel.state.duplicate(true), data)
	restored.deal_battle_damage("a", "b", 11, str)
	check.call(restored.battle.hpB == 13 and duel.battle.hpB == 24, "快照恢复后不重复免伤")
	check.call(Pve.start_battle(restored.state, restored.players.a, "pve", "wolf", data, {}, "cunning"),
		"同一玩家再遇狡黠词条")
	duel = BattleRound.new(restored.state, data)
	check.call(duel._resolve_scroll_effects(["lightStrike", "lightStrike"], "a", "b", BattleRound.new_roll_modifiers())
		and duel.battle.hpB == 8 and duel.battle.get("cunningUsed", false), "新战斗重置免伤，两张轻击只挡第一张")
	duel = _monster("ragingBear", "cunning")
	duel.players.a.baseAttack = 8
	check.call(duel.resolve(FIXED_ONE.merged({"extraAttacks":1}), FIXED_ONE)
		and duel.battle.hpB == 32 - 2 * (data.limits.maxAttacksPerRound - 1), "普通攻击与额外攻击共用首次免伤")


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


func _commerce() -> void:
	var game := Game.new(108)
	var state := game._state
	var player: Dictionary = state.players[B]
	var shop := Shop.roll_shop_stock(state, player, data)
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


func _trade() -> void:
	var game := Game.new(108)
	var state := game._state
	state.phase = {"kind":"tradeOffer", "trade":{"aPlayerId":A, "bPlayerId":B, "tileIndex":1,
		"offerA":{"status":"pending"}, "offerB":{"status":"pending"}}}
	var item: String = state.players[A].scrolls[0].instanceId
	var offer := {"type":"submitTradeOffer", "side":"a", "gold":1, "scrollInstanceIds":[item], "equipmentInstanceIds":[]}
	_reject(game, B, offer, "禁止代报价")
	_reject(game, A, offer.merged({"scrollInstanceIds":[item, item]}, true), "禁止重复报价同一卷轴")
	_reject(game, A, offer.merged({"gold":-1}, true), "禁止负数报价")
	Resources.grant_equipment(state, state.players[A], data, "sword")
	Resources.grant_equipment(state, state.players[B], data, "militiaSabre")
	var other := {"type":"submitTradeOffer", "side":"b", "gold":0, "scrollInstanceIds":[],
		"equipmentInstanceIds":[state.players[B].equipment[0].instanceId]}
	check.call(game.submit(A, offer) and game.submit(B, other) and game._state.phase.trade.has("error")
		and game._state.phase.trade.offerA.status == "pending" and game._state.phase.trade.offerB.status == "pending"
		and game._state.players == state.players, "满槽交易要求重新报价且双方资产不变")


func _pvp_retreat() -> void:
	for winner_side in ["a", "b"]:
		var game := Game.new(108)
		var s := game._state
		s.activePlayerId = A
		var winner: Dictionary = s.players[A if winner_side == "a" else B]
		var loser: Dictionary = s.players[B if winner_side == "a" else A]
		winner.position = 34
		loser.position = 34
		loser.hp = 9
		loser.gold = 100
		winner.blessings = [{"kind":"giantStrength", "instanceId":"win"}]
		loser.blessings = [{"kind":"unyieldingWill", "instanceId":"lose"}]
		s.map.tiles[34].type = "spring"
		s.map.tiles[61].type = "battle"
		var progress: Dictionary = loser.stageProgress.duplicate(true)
		Pve.start_battle(s, s.players[A], "pvp", B, data)
		check.call(Pve.finish_battle(s, s.players[A], s.phase.battle, winner_side, "", data)
			and s.phase.kind == "pvpPenalty" and s.phase.penalty.retreatSteps == 5
			and loser.blessings.front().instanceId == "lose" and winner.blessings.front().instanceId == "win"
			and loser.position == 61 and winner.position == 34 and loser.hp == 9 and loser.stageProgress == progress,
			"相遇战保留双方赐福，败方在山腰环内后退五格，经过营地与关门不回血、不计圈")
		var moves: Array = s.lastEvents.filter(func(e): return e.type == "playerMoved")
		check.call(moves.size() == 1 and moves[0].playerId == loser.id and moves[0].from == 34
			and moves[0].to == 61 and moves[0].steps == -5, "仅败方播放一次逆向走格")
		check.call(game.submit(loser.id, {"type":"choosePvpPenalty", "choice":"gold"})
			and game._state.players[loser.id].gold == 80 and game._state.players[loser.id].position == 61
			and game._state.phase.kind == ("springRoll" if winner.id == A else "turnComplete"),
			"交付不重复后退，行动席获胜才结算原格泉水，后退落点不触发战斗")

	# 行动席无资源可交、胜者满血，直接跳过交付。用实际出牌路径检查胜负结算。
	var game := Game.new(108)
	var s := game._state
	s.activePlayerId = A
	s.players[A].position = 13
	s.players[B].position = 13
	s.map.tiles[13].type = "spring"
	s.map.tiles[8].type = "treasure"
	s.players[A].gold = 0
	s.players[A].scrolls.clear()
	s.players[A].blessings = [{"kind":"dragonScale", "instanceId":"kept"}]
	s.players[B].scrolls = [{"kind":"mutualDestruction", "instanceId":"hit"}]
	Pve.start_battle(s, s.players[A], "pvp", B, data)
	s.phase.battle.attacker = "b"
	check.call(game.submit(A, {"type":"submitScrollChoice", "side":"a"})
		and game.submit(B, {"type":"submitScrollChoice", "side":"b", "instanceIds":["hit"]})
		and game._state.phase.kind == "turnComplete" and game._state.players[A].position == 8
		and game._state.players[A].blessings == s.players[A].blessings and game._state.players[B].blessings.is_empty(),
		"无法支付时仍要后退，胜者有空槽也不夺赐福，跳过原格和后退落点")


func _penalty() -> void:
	var game := Game.new(108)
	var state := game._state
	state.activePlayerId = A
	state.players[A].position = 10
	state.players[B].position = 21
	state.map.tiles[10].type = "spring"
	Pve.start_battle(state, state.players[A], "pvp", B, data, {"pvpResume":"turnComplete"})
	Pve.finish_battle(state, state.players[A], state.phase.battle, "a", "", data)
	var pay := {"type":"choosePvpPenalty", "choice":"resource", "resourceType":"scroll"}
	_reject(game, A, {"type":"choosePvpPenalty", "choice":"gold"}, "胜者不能替败者支付")
	_reject(game, B, pay.merged({"instanceId":"missing"}), "处罚不能转移不存在的资源")
	_reject(game, B, {"type":"choosePvpPenalty", "choice":"hp"}, "胜者满血不转移生命")
	var card: Dictionary = state.players[B].scrolls[0]
	check.call(game.submit(B, pay.merged({"instanceId":card.instanceId})) and game._state.phase.kind == "turnComplete"
		and card in game._state.players[A].scrolls and card not in game._state.players[B].scrolls,
		"决斗契约胜者收取卷轴后不触发所在格")
	check.call(game._state.players[A].position == 10 and game._state.players[B].position == 16,
		"异地决斗没有赐福也从败方自己的位置后退五格")
	_reject(game, B, {"type":"choosePvpPenalty", "choice":"gold"}, "同一场代价只能支付一次")


func _event() -> void:
	var rules := data.duplicate(true)
	rules.pools.regions.foothill.events = [["campfire", 1]]
	var game := Game.new(108, {}, [A, B], rules)
	var state := game._state
	state.players[B].forcedMovementRoll = 2
	state.map.tiles[3].type = "event"
	var narration: Dictionary = rules.events.campfire.effects[0].narration
	var id: String = narration.handler
	narration.handler = "missing"
	var roll := {"type":"rollMovement"}
	_reject(game, B, roll, "事件文案处理器缺失时撤销移动和发牌")
	narration.handler = id
	check.call(game.submit(B, roll) and game._state.phase.kind == "mapEventNotice"
		and game._state.players[B].scrolls.size() == state.players[B].scrolls.size() + 2,
		"处理器恢复后同一投骰触发篝火")
	var ack := {"type":"acknowledgeMapEvent"}
	_reject(game, A, ack, "只有当事席能确认事件")
	check.call(game.submit(B, ack) and game._state.phase.kind == "turnComplete", "事件确认恢复到回合结束")
	_reject(game, B, ack, "重复确认不再次发牌")


func _treasure() -> void:
	# 二席首掷自然到达宝箱，覆盖四个普通档和组合档的两种物品。
	for sample in [[12, ["gold"]], [45, ["scroll"]], [57, ["equipment"]],
			[52, ["gold","scroll"]], [8, ["gold","equipment"]]]:
		var game := Game.new(sample[0])
		check.call(game.submit(B, {"type":"rollMovement"}) and game._state.phase.kind == "treasureReward",
			"首掷打开宝箱，种子 %d" % sample[0])
		var notice: Dictionary = game._state.phase.notice
		check.call(not notice.empty and notice.rewards.map(func(item): return item.resourceType) == sample[1]
			and game._state.players[B].gold == (100 if "gold" in sample[1] else 50)
			and game._state.players[B].stageProgress.foothill.openedTreasureTileIds == [game._state.players[B].position],
			"宝箱普通档与组合档每次记一次已开，种子 %d" % sample[0])

	# 种子 1502 首掷 5，从营地到 6 号宝箱，下一次抽取命中 300 金币。
	for midas in [false, true]:
		var game := Game.new(1502)
		var before: Dictionary = game._state.players[B]
		if midas:
			before.blessings = [{"kind":"midasTouch","instanceId":"midas"}]
		var amount := 360 if midas else 300
		var coins := "%d 金币" % amount
		var cursor := {"rngSeed":game._state.rngSeed}
		Pve.State.next_random(cursor)
		Pve.State.next_random(cursor)
		check.call(game.submit(B, {"type":"rollMovement"}) and game._state.phase.kind == "treasureReward", "首掷开出大奖")
		var s := game._state
		var hero: Dictionary = s.players[B]
		var changes: Array = s.lastEvents.filter(func(e): return e.type == "goldChanged")
		check.call(changes.size() == 1 and changes[0].reason == "treasure" and changes[0].playerId == B
			and changes[0].from == before.gold and changes[0].to == hero.gold and hero.gold == before.gold + amount
			and hero.scrolls == before.scrolls and hero.equipment == before.equipment and s.rngSeed == cursor.rngSeed,
			"大奖只入账一笔，不额外抽取物品或普通金币 " + coins)
		check.call(not s.phase.notice.empty and s.phase.notice.rewards == [
			{"source":"treasure","resourceType":"gold","name":coins,"publicName":coins}]
			and s.history.front().text.contains(coins) and hero.stageProgress.foothill.openedTreasureTileIds == [6]
			and s.players[A].stageProgress.foothill.openedTreasureTileIds.is_empty(),
			"按实际到账额通知、写手记并消耗本席首次资格 " + coins)
		var ack := {"type":"acknowledgeTreasureReward"}
		_reject(game, A, ack, "旁观席不能代领大奖")
		check.call(game.submit(B, ack) and game._state.players[B].gold == hero.gold, "确认大奖不重复入账")
		_reject(game, B, ack, "不能重复确认大奖")


func _treasure_hunter() -> void:
	var game := Game.new(1502)
	var initial_seed: int = game._state.rngSeed
	check.call(game.submit(B, {"type":"rollMovement"}) and game.submit(B, {"type":"acknowledgeTreasureReward"}),
		"二席首次获得纯金币大奖")
	# 重放相同的移动与抽取序列，装备品质随机数约 0.741，在普通档为 R，首次档为 SR。
	for seat in [B, A]:
		var s := game._state
		s.phase = {"kind":"awaitingRoll"}
		s.activePlayerId = seat
		s.players[B].position = 1
		s.rngSeed = initial_seed
		var hero: Dictionary = s.players[seat]
		hero.blessings = [{"kind":"treasureHunter","instanceId":"hunter-" + seat}]
		check.call(game.submit(seat, {"type":"rollMovement"}) and game._state.phase.kind == "treasureReward",
			"宝物猎人开出大奖")
		var after: Dictionary = game._state.players[seat]
		var rewards: Array = game._state.phase.notice.rewards
		check.call(after.gold == hero.gold + 300 and after.equipment.size() == 1 and rewards.size() == 2
			and rewards[0].source == "treasure" and rewards[0].name == "300 金币"
			and rewards[1].source == "blessing" and rewards[1].resourceType == "equipment"
			and data.equipment[after.equipment[0].kind].rarity == ("R" if seat == B else "SR")
			and after.stageProgress.foothill.openedTreasureTileIds == [6],
			"宝物猎人独立发装备，同箱二席重开降档，一席仍享首次品质")

	for replace in [false, true]:
		var full := Game.new(1502)
		var player: Dictionary = full._state.players[B]
		player.blessings = [{"kind":"treasureHunter","instanceId":"hunter"}]
		Resources.grant_equipment(full._state, player, data, "wornIronArmor")
		var old: String = player.equipment[0].instanceId
		check.call(full.submit(B, {"type":"rollMovement"}) and full._state.phase.kind == "equipmentChoice"
			and full._state.players[B].gold == 350, "大奖先入账，宝物猎人同槽满时等待取舍")
		check.call(full.submit(B, {"type":"chooseEquipment","replaceInstanceId":old if replace else null})
			and full._state.phase.kind == "treasureReward" and full._state.phase.notice.rewards.size() == 2
			and full._state.phase.notice.rewards[0].name == "300 金币"
			and (full._state.players[B].equipment[0].instanceId != old) == replace,
			"替换或放弃额外装备后恢复原大奖通知")


func _coin_rain() -> void:
	var game := Game.new(24)
	var roll := {"type":"rollCoinRain"}
	var ack := {"type":"acknowledgeMapEvent"}
	_reject(game, B, roll, "未触发金钱雨不能掷骰")
	check.call(game.submit(B, {"type":"rollMovement"}) and game._state.phase.notice.kind == "coinRain"
		and game._state.phase.notice.rollPending and game._state.players[B].gold == 50
		and game._state.phase.notice.lines.is_empty()
		and not game._state.lastEvents.any(func(e): return e.type in ["goldChanged", "coinRainRolled"]),
		"进入金钱雨时不抽奖励点数、不发金币")
	_reject(game, A, roll, "其他玩家不能代掷")
	_reject(game, B, ack, "掷骰前不能直接收下奖励")
	_reject(game, B, {"type":"endTurn"}, "掷骰前不能跳过事件")
	var pending := game.snapshot()
	var cursors := [1, 3000, 6000, 9000, 12000, 15000]
	for i in cursors.size():
		game._state = pending.duplicate(true)
		game._state.rngSeed = cursors[i]
		var face := i + 1
		var after := 50 + 50 * face
		var expected := {"rngSeed": cursors[i]}
		Game.State.roll_die(expected, 6)
		check.call(game.submit(B, roll), "允许本席主动掷骰")
		var s := game._state
		check.call(s.lastEvents.map(func(e): return e.type) == ["coinRainRolled", "goldChanged", "narration"]
			and s.lastEvents[0].sides == 6 and s.lastEvents[0].value == face and s.rngSeed == expected.rngSeed
			and s.phase.notice.revealAfterEventId == s.lastEvents[0].id and s.players[B].gold == after
			and s.lastMovementRoll == 3 and s.players[B].position == 4, "金钱雨独立掷一次 D6 再入账，点数 %d" % face)
		_reject(game, B, roll, "不能重掷金钱雨")
		check.call(game.submit(B, ack) and game._state.phase.kind == "turnComplete"
			and game._state.players[B].gold == after, "确认只关闭领奖界面")
	game._state = pending
	game._state.players[B].blessings = [{"kind":"midasTouch", "instanceId":"midas"}]
	check.call(game.submit(B, roll) and game._state.players[B].gold == 350
		and game._state.phase.notice.lines[0].text.contains("掷出 5 点，捡到 300 金币"), "沿用点石成金加成和实际到账旁白")

	var rules := data.duplicate(true)
	rules.pools.regions.foothill.events = [["coinRain", 1]]
	game = Game.new(24, {}, [A, B], rules)
	var player: Dictionary = game._state.players[B]
	player.scrolls.append({"kind":"anywhereDoor", "instanceId":"door"})
	player.forcedMovementRoll = 2
	check.call(game.submit(B, {"type":"useMapScroll", "instanceId":"door", "targetPosition":4})
		and game.submit(B, roll) and game.submit(B, ack) and game._state.phase.kind == "awaitingRoll"
		and game._state.players[B].forcedMovementRoll == 2, "卷轴触发金钱雨后恢复原移动骰和固定点数")


func _spring() -> void:
	var roll := {"type": "rollSpring"}
	var game := Game.new(108)
	var state := game._state
	state.activePlayerId = A
	state.players[A].hp = 1
	state.players[A].forcedMovementRoll = 1
	state.map.tiles[2].type = "spring"
	_reject(game, A, roll, "未到泉水不能掷恢复骰")
	check.call(game.submit(A, {"type": "rollMovement"}) and game._state.phase.kind == "springRoll"
		and game._state.players[A].hp == 1 and game._state.rngSeed == state.rngSeed, "抵达泉水后等玩家掷骰，不预先回血或抽点数")
	_reject(game, B, roll, "禁止替其他席掷泉水骰")
	_reject(game, A, {"type": "endTurn"}, "掷泉水骰前不能结束回合")
	_reject(game, A, {"type": "rollMovement"}, "泉水骰不能当作移动骰")
	var pending := game.snapshot()
	# 这六个随机游标依次掷出 1～6，检验原始骰面和实际恢复量。
	var cursors := [1, 3000, 6000, 9000, 12000, 15000]
	for index in cursors.size():
		game._state = pending.duplicate(true)
		game._state.rngSeed = cursors[index]
		var face := index + 1
		check.call(game.submit(A, roll), "行动者掷泉水骰")
		var after := game._state
		var events: Array = after.lastEvents
		check.call(events.map(func(e): return e.type) == ["springRolled", "playerHpChanged", "narration"]
			and events[0].value == face and events[0].sides == 6 and events[1].reason == "spring"
			and events[1].from == 1 and events[1].to == 1 + face + 4 and after.players[A].hp == events[1].to,
			"泉水先显示骰面，再恢复对应生命 %d" % face)
		check.call(after.phase.kind == "turnComplete" and after.players[A].position == 2
			and after.lastMovementRoll == 1 and after.movementOrigin == 1, "泉水骰不改变位置和移动记录")
		_reject(game, A, roll, "同一次停留只掷一次")
	for missing in [2, 0]:
		game._state = pending.duplicate(true)
		var player: Dictionary = game._state.players[A]
		player.hp = player.maxHp - missing
		check.call(game.submit(A, roll) and game._state.players[A].hp == player.maxHp
			and game._state.lastEvents.front().type == "springRolled"
			and game._state.lastEvents.size() == (3 if missing else 2)
			and game._state.message.text.contains("恢复了 2 点生命" if missing else "生命已满"), "只报告实际恢复量，满血仍掷骰")
	game._state = pending
	game.set_online(A, false)
	check.call(game.handle_disconnect_timeout(A) and game._state.activePlayerId == B
		and game._state.players[A].hp == 1 + 4 + game._state.lastEvents.front().value
		and not game.handle_disconnect_timeout(A), "泉水等待超时后代掷一次并换席")
