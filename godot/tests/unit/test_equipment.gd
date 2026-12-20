extends "res://tests/support/catalog_fixture.gd"

const Game = preload("res://scripts/shared/session/local_game.gd")
const Pve = preload("res://scripts/shared/rules/pve.gd")
const Round = Pve.BattleRound
const Resources = Pve.Resources
const A := "player1"
const B := "player2"


func run() -> void:
	_pool()
	_passives()
	_scroll_weapon()
	_movement()
	_gale_blade()
	_opening()
	_opposed()
	_faces()
	_scrolls()
	_damage()
	_lucky_cloak()
	_stone_ring()
	_rejection()


func _pool() -> void:
	var seen := {}
	for id: String in r.pools.equipment:
		var item: Dictionary = r.equipment[id]
		if item.has("effects"): continue
		# 同槽常驻属性的排列顺序和装备名称不影响实际效果。
		var mods: Array = item.modifiers.map(func(mod): return JSON.stringify(mod))
		mods.sort()
		var key: String = item.category + str(mods)
		check.call(not seen.has(key), "%s 与 %s 同槽且常驻效果重复" % [id, seen.get(key, "")])
		seen[key] = id
	var pools := {"weapon":[7, 8], "armor":[7, 9], "shoes":[7, 6], "accessory":[7, 6]}
	for slot: String in pools:
		for i in 2:
			var rarity: String = ["N", "R"][i]
			var ids: Array = r.pools.equipmentByCategory[slot].filter(func(id): return r.equipment[id].rarity == rarity)
			check.call(ids.size() >= pools[slot][i], "%s %s 商栈候选数量" % [slot, rarity])


func _duel(gear: Array, other: Array = []) -> Round:
	var state := Game.new(108)._state
	for seat: String in [A, B]:
		var player: Dictionary = state.players[seat]
		player.scrolls.clear()
		for kind: String in (gear if seat == A else other):
			Resources.grant_equipment(state, player, r, kind)
	Pve.start_battle(state, state.players[A], "pvp", B, r)
	return Round.new(state, r)


func _roll(fight: Round, attacker: String, attack: int, defense: int, extra := {}) -> Dictionary:
	fight.battle.attacker = attacker
	fight.state.lastEvents.clear()
	check.call(fight.resolve({"fixedRollDice":1, "fixedRollValue":attack}.merged(extra),
		{"fixedRollDice":1, "fixedRollValue":defense}), "攻防结算")
	var result := {}
	for event in fight.state.lastEvents:
		result[event.type] = event
	return result


func _passives() -> void:
	var duel := _duel(["ironRimShield", "brassCompass", "huntersPointer"], ["shield"])
	var a: Dictionary = duel.players.a
	var b: Dictionary = duel.players.b
	check.call(duel._stat("a", "defense") == 2 and duel._stat("b", "defense") == 3
		and Pve.Selectors.bonus(a, "dieSides", "initiative", r) == 2
		and Pve.Selectors.bonus(b, "dieSides", "initiative", r) == 0, "包铁圆盾抢先手，木盾加固定防御")
	check.call(Pve.Selectors.derived(a, r).movementSides == 8
		and _roll(duel, "a", 3, 3).attackRolled.sides == 7
		and _roll(duel, "b", 3, 3).defenseRolled.sides == 8, "罗盘和指针同戴，移动叠加，攻防骰各加一面")
	duel = _duel(["borderLeather"], ["spikedPauldron"])
	var rolls := _roll(duel, "b", 2, 6)
	check.call(duel.players.a.maxHp == 22 and duel.players.b.maxHp == 21
		and rolls.attackRolled.sides == 7 and rolls.defenseRolled.sides == 7, "边境皮甲护身，铁刺护肩偏进攻")
	duel = _duel(["bloodOathRing"])
	for hp in [10, 9]:
		duel.battle.hpA = hp
		var sides := 6 if hp == 10 else 8
		check.call(_roll(duel, "a", 2, 6).attackRolled.sides == sides
			and _roll(duel, "b", 2, 6).defenseRolled.sides == sides, "血誓指环严格低于半血才提高攻防骰")


func _scroll_weapon() -> void:
	var duel := _duel(["formationBreakerAxe"], ["sigilCarversKnife"])
	var axe: Dictionary = duel.players.a
	var knife: Dictionary = duel.players.b
	check.call(Pve.Selectors.bonus(axe, "dieSides", "initiative", r) == 0
		and Pve.Selectors.bonus(knife, "dieSides", "initiative", r) == -1, "只有符匠刻刀降低先攻骰上限")
	var first := _roll(duel, "a", 1, 6)
	check.call(first.attackRolled.sides == 7 and first.attackRolled.flatBonus == 0, "破阵长柄斧未用卷轴时只加一面攻击骰")
	Resources.grant_scroll(duel.state, knife, r, "might")
	duel.battle.choiceB = {"status":"chosen", "instanceIds":[knife.scrolls[0].instanceId]}
	var reply := _roll(duel, "b", 1, 6)
	check.call(reply.attackRolled.sides == 8 and reply.attackRolled.flatBonus == 3, "符匠刻刀使用力量卷轴只获得卷轴自身加值")
	Resources.grant_scroll(duel.state, axe, r, "might")
	duel.battle.choiceA = {"status":"chosen", "instanceIds":[axe.scrolls[0].instanceId]}
	check.call(_roll(duel, "a", 1, 6).attackRolled.flatBonus == 4
		and duel.battle.log.any(func(line): return line.contains("破阵长柄斧")), "长柄斧计入本次用牌，不计对方卷轴")
	for i in 2:
		Resources.grant_scroll(duel.state, axe, r, "guard")
	duel.battle.choiceA = {"status":"chosen", "instanceIds":axe.scrolls.map(func(card): return card.instanceId)}
	check.call(_roll(duel, "b", 1, 6).defenseRolled.flatBonus == 6
		and _roll(duel, "a", 1, 6).attackRolled.flatBonus == 2, "长柄斧计入防守卷轴，只加攻击，最多 +2")


func _movement() -> void:
	for forced in [false, true]:
		var game := Game.new(108)
		var state := game._state
		var hero: Dictionary = state.players[state.activePlayerId]
		Resources.grant_equipment(state, hero, r, "travelerBoots")
		Resources.grant_equipment(state, hero, r, "inkBambooBracelet")
		# 游标 1 的前两颗 D7 均为 1。先逐颗保底，再扣总步数。
		state.rngSeed = 1
		if forced:
			hero.forcedMovementRoll = 1
		else:
			hero.nextMovementRollPenalty = 2
		check.call(game.submit(hero.id, {"type":"rollMovement"}), "旅行者短靴掷骰")
		var event: Dictionary = game._state.lastEvents.front()
		check.call(event.dice == ([1] if forced else [2, 2]) and event.value == (1 if forced else 2),
			"旅行者短靴与墨竹手环叠加，不覆盖绊索和绊马索")


func _gale_blade() -> void:
	var game := Game.new(108)
	var state := game._state
	var hero: Dictionary = state.players[state.activePlayerId]
	Resources.grant_equipment(state, hero, r, "galeBlade")
	var stats := Pve.Selectors.derived(hero, r)
	check.call(stats.attack == hero.baseAttack + 2 and stats.movementDiceCount == 2, "疾风之刃增加攻击和移动骰数")
	Resources.grant_equipment(state, hero, r, "inkBambooBracelet")
	var cursor := {"rngSeed": state.rngSeed}
	var expected := []
	for i in 3:
		expected.append(Pve.State.roll_die(cursor, stats.movementSides))
	check.call(game.submit(hero.id, {"type":"rollMovement"}), "疾风之刃与墨竹手环一起移动")
	var event: Dictionary = game._state.lastEvents.front()
	check.call(event.dice == expected and event.value == expected[0] + expected[1] + expected[2],
		"三颗移动骰分别消耗随机数并求和")


func _opening() -> void:
	var duel := _duel(["scoutShortbow", "vanguardBoots"])
	check.call(_roll(duel, "a", 1, 6).attackRolled.flatBonus == 4
		and _roll(duel, "a", 1, 6).attackRolled.flatBonus == 0, "先手短弓与马靴叠加，后续攻击均不触发")
	duel = _duel(["scoutShortbow", "vanguardBoots"])
	_roll(duel, "b", 1, 6)
	check.call(_roll(duel, "a", 1, 6).attackRolled.flatBonus == 2, "后手首次攻击只触发短弓")
	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	hero.hp = 17
	for i in 2:
		Resources.grant_equipment(state, hero, r, "herbPouch")
	Pve.start_battle(state, hero, "pve", "wolf", r)
	var healed: Array = state.lastEvents.filter(func(e): return e.type == "battleHealed")
	check.call(healed.map(func(e): return e.amount) == [2, 1] and hero.hp == 20 and state.phase.battle.hpA == 20,
		"两只草药囊开战时逐件恢复，不超过生命上限")
	state = Game.new(108)._state
	var other: Dictionary = state.players[B]
	other.hp = 10
	Resources.grant_equipment(state, other, r, "herbPouch")
	Pve.start_battle(state, state.players[A], "pvp", B, r)
	check.call(state.phase.battle.hpB == 12 and other.hp == 10, "相遇战的草药囊只恢复临时战斗生命")


func _opposed() -> void:
	var duel := _duel(["shieldbreakerMace"], ["riposteKiteShield"])
	var tie := _roll(duel, "a", 4, 4)
	check.call(tie.battleDamage.amount == 3 and _roll(duel, "b", 1, 6).attackRolled.flatBonus == 0,
		"破盾钉锤和回锋鸢盾平点都不触发")
	duel.battle.attacker = "a"
	duel.resolve({"extraDice":1, "fixedRollDice":2, "fixedRollValue":3}, {"fixedRollDice":1, "fixedRollValue":5})
	check.call(duel.battle.hpB == 13 and not duel.players.b.equipment[0].has("battleMemo"),
		"攻击骰 3 + 3 胜过防御骰 5，钉锤和鸢盾均不触发")
	var lost := _roll(duel, "a", 1, 6)
	check.call(lost.battleDamage.amount == 2, "比点落败，即使攻防差为负仍追加伤害")
	var again := _roll(duel, "a", 2, 3, {"flatBonus":2})
	check.call(again.battleDamage.amount == 6 and _roll(duel, "b", 1, 6).attackRolled.flatBonus == 2
		and _roll(duel, "b", 1, 6).attackRolled.flatBonus == 0, "固定加值不改变比点，连续胜出只反击一次")
	_roll(duel, "a", 1, 6)
	var shield: Dictionary = duel.players.b.equipment[0]
	check.call(shield.has("battleMemo") and Pve.finish_battle(duel.state, duel.players.a, duel.battle, "b", "", r)
		and not shield.has("battleMemo"), "战斗结束清除尚未释放的反击")


func _faces() -> void:
	var duel := _duel(["wolfFangPendant", "twinJadePendant"], ["wickerVest"])
	var odd := _roll(duel, "a", 3, 4)
	check.call(odd.attackRolled.flatBonus == 1 and odd.defenseRolled.flatBonus == 1, "狼牙坠看奇数，藤编背心看偶数")
	var multi := _roll(duel, "a", 2, 5, {"extraDice":2})
	check.call(multi.attackRolled.flatBonus == 2 and multi.defenseRolled.flatBonus == 0,
		"首颗攻击骰为偶数时狼牙坠不生效，三骰只触发一次双环玉佩")
	var defense := _roll(duel, "b", 2, 5)
	check.call(defense.attackRolled.flatBonus == 0 and defense.defenseRolled.flatBonus == 0, "攻防交换后不触发对方效果")
	duel = _duel(["iceClawBoots", "twinJadePendant"])
	duel.battle.attacker = "b"
	duel.state.rngSeed = 4 # 双防御骰原始点数分别为 1 和 2。
	duel.state.lastEvents.clear()
	duel.resolve({}, {"extraDice":1})
	var roll: Dictionary = duel.state.lastEvents.filter(func(e): return e.type == "defenseRolled").front()
	check.call(roll.dice == [3, 3] and roll.flatBonus == 2, "冰爪靴逐颗保底后再算双环玉佩")


func _scrolls() -> void:
	var duel := _duel(["rangerBoots", "resonanceBell"], ["resonanceBell"])
	var first := _roll(duel, "a", 1, 6)
	check.call(first.attackRolled.sides == 7 and first.attackRolled.flatBonus == 0, "未出卷轴时只有游林靴生效")
	for i in 2:
		Resources.grant_scroll(duel.state, duel.players.a, r, "might")
	Resources.grant_scroll(duel.state, duel.players.b, r, "guard")
	duel.battle.choiceA = {"status":"chosen", "instanceIds":duel.players.a.scrolls.map(func(card): return card.instanceId)}
	duel.battle.choiceB = {"status":"chosen", "instanceIds":[duel.players.b.scrolls[0].instanceId]}
	var played := _roll(duel, "a", 1, 6)
	check.call(played.attackRolled.sides == 6 and played.attackRolled.flatBonus == 8 and played.defenseRolled.flatBonus == 5,
		"游林靴当次失效，共鸣铃攻防各自结算，连用两张也只加一次")
	var later := _roll(duel, "a", 1, 6)
	check.call(later.attackRolled.sides == 6 and later.attackRolled.flatBonus == 0
		and later.defenseRolled.flatBonus == 0, "铃只影响本次，游林靴本场不再生效")


func _damage() -> void:
	var duel := _duel(["wornIronArmor"], ["blacksmithsApron"])
	for amount in [0, 1, 3, 4, 5]:
		var a: int = duel.battle.hpA
		var b: int = duel.battle.hpB
		duel.deal_battle_damage("b", "a", amount, func(n): return str(n))
		duel.deal_battle_damage("a", "b", amount, func(n): return str(n))
		check.call(a - duel.battle.hpA == amount - int(amount in [1, 3])
			and b - duel.battle.hpB == amount - int(amount >= 4), "磨损铁甲挡小伤，铁匠围裙挡重击 %d" % amount)


func _lucky_cloak() -> void:
	var duel := _duel(["luckyCloak"])
	var tied := _roll(duel, "b", 3, 6)
	check.call(tied.defenseRolled.sides == 21 and tied.attackRolled.total == tied.defenseRolled.total
		and tied.battleDamage.amount == 0, "幸运披风增加 15 面，双方总值相等仍能挡住")
	check.call(_roll(duel, "b", 3, 7).battleDamage.amount == 0, "防御总值较高时正常格挡")
	var failed := _roll(duel, "b", 3, 5)
	check.call(failed.defenseRolled.die > failed.attackRolled.die and failed.battleDamage.amount == 8,
		"幸运披风比较含基础属性的总值，防御低 1 点时承受全额攻击")
	duel = _duel(["luckyCloak", "brassCompass"])
	duel.battle.attacker = "b"
	check.call(duel.resolve({"fixedRollDice":1, "fixedRollValue":2, "flatBonus":2, "bonusDamage":2},
		{"fixedRollDice":1, "fixedRollValue":6, "damageReduction":3})
		and duel.battle.hpA == 12, "攻击 9、防御 8，先取全额再加 2 减 3")
	check.call(duel.state.lastEvents.any(func(e): return e.type == "defenseRolled" and e.sides == 22),
		"披风与黄铜罗盘的防御骰面数叠加")
	duel.battle.attacker = "b"
	check.call(duel.resolve({"flatBonus":20,"minimumDamage":4}, {"damageCap":1})
		and duel.battle.hpA == 11, "全额伤害仍按原顺序应用伤害下限和上限")
	Resources.grant_scroll(duel.state, duel.players.b, r, "dragonStrike")
	duel.battle.choiceB = {"status":"chosen", "instanceIds":[duel.players.b.scrolls[0].instanceId]}
	check.call(_roll(duel, "b", 1, 10).battleDamage.amount == 0 and duel.battle.hpA == 1,
		"巨龙打击无视防御造成 10 点直接伤害，幸运披风仍按骰值格挡后续普攻")


func _stone_ring() -> void:
	var duel := _duel(["stoneRing", "stoneRing"])
	Resources.grant_scroll(duel.state, duel.players.b, r, "lightStrike")
	Resources.grant_scroll(duel.state, duel.players.a, r, "limitBreak")
	for side: String in ["a","b"]:
		duel.battle["choice" + side.to_upper()] = {"status":"chosen", "instanceIds":[duel.players[side].scrolls[0].instanceId]}
	_roll(duel, "b", 6, 1)
	var damage: Array = duel.state.lastEvents.filter(func(e): return e.type == "battleDamage")
	check.call(damage.map(func(e): return e.amount) == [4, 1, 2] and duel.battle.hpA == 13,
		"双戒仍为 5 点，轻击先用 4 点，普攻剩 1 点，极限突破自损另付")
	check.call(_roll(duel, "b", 6, 1).battleDamage.amount == 5, "新的防御回合独立计算上限")
	Resources.grant_scroll(duel.state, duel.players.b, r, "dragonStrike")
	duel.battle.choiceB = {"status":"chosen", "instanceIds":[duel.players.b.scrolls[0].instanceId]}
	_roll(duel, "a", 1, 6)
	check.call(duel.battle.hpA == 0, "主动攻击时石之戒指不限制防守方的反击卷轴")

	for gear: Array in [["stoneRing","slimeSuit"], ["slimeSuit","stoneRing"]]:
		duel = _duel(gear)
		duel.battle.attacker = "b"
		for hit in [3, 2, 0]:
			var hp: int = duel.battle.hpA
			duel.deal_battle_damage("b", "a", 10, str)
			check.call(hp - duel.battle.hpA == hit, "粘液服先限单次，石之戒指累计实际受伤")
	for gear: Array in [["stoneRing","blacksmithsApron"], ["blacksmithsApron","stoneRing"]]:
		duel = _duel(gear)
		check.call(_roll(duel, "b", 6, 1).battleDamage.amount == 5, "先减免再限制伤害，与装备顺序无关")
	duel = _duel(["undyingKingPlate","stoneRing"])
	duel.battle.hpA = 6
	check.call(_roll(duel, "b", 6, 1).battleDamage.amount == 5 and duel.battle.hpA == 1
		and not duel.players.a.equipment[0].has("battleMemo"), "戒指已挡下致命伤时不消耗王铠")
	_roll(duel, "b", 6, 1)
	check.call(duel.battle.hpA == 10 and duel.players.a.equipment[0].has("battleMemo"), "仍然致命时王铠正常保命")

	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	Resources.grant_equipment(state, hero, r, "stoneRing")
	Pve.start_battle(state, hero, "boss", "banditChief", r)
	duel = Round.new(state, r)
	_roll(duel, "b", 6, 1)
	damage = state.lastEvents.filter(func(e): return e.type == "battleDamage")
	check.call(damage.map(func(e): return e.amount) == [5, 0] and hero.hp == hero.maxHp - 5,
		"山匪头目开场连击共享 5 点上限，第二击仍结算")


func _rejection() -> void:
	var rules := r.duplicate(true)
	var game := Game.new(108, {}, [A, B], rules)
	var hero: Dictionary = game._state.players[game._state.activePlayerId]
	Resources.grant_equipment(game._state, hero, rules, "travelerBoots")
	var before := game.snapshot()
	rules.equipment.travelerBoots.effects.beforeMovementRoll.handler = "missing"
	check.call(not game.submit(hero.id, {"type":"rollMovement"}) and game.snapshot() == before,
		"移动处理器缺失时不改变位置或随机序列")
	game = Game.new(108, {}, [A, B], rules)
	hero = game._state.players[game._state.activePlayerId]
	Resources.grant_equipment(game._state, hero, rules, "scoutShortbow")
	Pve.start_battle(game._state, hero, "pve", "wolf", rules)
	before = game.snapshot()
	rules.equipment.scoutShortbow.effects.beforeRoll.handler = "missing"
	check.call(not game.submit(hero.id, {"type":"submitScrollChoice", "side":"a"}) and game.snapshot() == before,
		"短弓处理器缺失时撤销出牌决定，不消耗首击")
