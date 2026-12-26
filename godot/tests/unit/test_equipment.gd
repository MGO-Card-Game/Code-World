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
	_lucky_spear()
	_soft_armor()
	_oni_blade()
	_awakened_oni()
	_headwind_boots()
	_houndstep_boots()
	_opening()
	_opposed()
	_faces()
	_scrolls()
	_damage()
	_damage_types()
	_wicker_vest()
	_reworked_gear_trade()
	_lucky_cloak()
	_stone_ring()
	_kings_ring_faces()
	_kings_ring_damage()
	_kings_ring_transfer()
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
	var pools := {"weapon":[7, 8], "armor":[7, 9], "shoes":[5, 7], "accessory":[7, 6]}
	for slot: String in pools:
		for i in 2:
			var rarity: String = ["N", "R"][i]
			var ids: Array = r.pools.equipmentByCategory[slot].filter(func(id): return r.equipment[id].rarity == rarity)
			check.call(ids.size() >= pools[slot][i], "%s %s 商栈候选数量" % [slot, rarity])
	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	check.call(Pve.Economy.salvage_equipment(state, hero, {"kind":"headwindBoots"}, r) == 20
		and Pve.Economy.salvage_equipment(state, hero, {"kind":"houndstepBoots"}, r) == 40, "两双靴子按 R、SR 档自动回收")
	hero.blessings.append({"kind":"midasTouch"})
	check.call(Pve.Economy.salvage_equipment(state, hero, {"kind":"houndstepBoots"}, r) == 52, "猎踪靴折价后再计入点石成金")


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
		and Pve.Selectors.bonus(knife, "dieSides", "initiative", r) == 0 and knife.scrolls.is_empty(),
		"符匠刻刀不再降低先攻骰上限，未铭刻不发临时牌")
	var first := _roll(duel, "a", 1, 6)
	check.call(first.attackRolled.sides == 7 and first.attackRolled.flatBonus == 0, "破阵长柄斧未用卷轴时只加一面攻击骰")
	Resources.grant_scroll(duel.state, knife, r, "might")
	duel.battle.choiceB = {"status":"chosen", "instanceIds":[knife.scrolls[0].instanceId]}
	var reply := _roll(duel, "b", 1, 6)
	check.call(reply.attackRolled.sides == 6 and reply.attackRolled.base == knife.baseAttack - 1
		and reply.attackRolled.flatBonus == 3, "符匠刻刀攻击减一，力量卷轴加值不变")
	knife.baseAttack = 0
	check.call(Pve.Selectors.combat_stat(knife, "attack", r) == 0, "符匠刻刀不能让攻击变负")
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
	check.call(stats.attack == hero.baseAttack and stats.movementDiceCount == 2, "疾风之刃只增加攻击骰面数和移动骰数")
	var duel := _duel(["galeBlade"], ["heavyBulwark"])
	var hit := _roll(duel, "a", 8, 9)
	check.call(hit.attackRolled.sides == 8 and hit.attackRolled.die == 8 and hit.defenseRolled.sides == 9
		and hit.defenseRolled.die == 9 and Pve.Selectors.movement_dice(duel.players.b, r) == Vector2i(1, 5),
		"疾风之刃用 D8 攻击，沉重钢盾用 D9 防御、D5 移动")
	var low := r.duplicate(true)
	low.limits.movementDie = 2
	check.call(Pve.Selectors.movement_dice(duel.players.b, low).y == 2, "沉重钢盾仍受移动骰最低 D2 限制")
	Resources.grant_equipment(state, hero, r, "inkBambooBracelet")
	var cursor := {"rngSeed": state.rngSeed}
	var expected := []
	for i in 3:
		expected.append(Pve.State.roll_die(cursor, stats.movementSides))
	check.call(game.submit(hero.id, {"type":"rollMovement"}), "疾风之刃与墨竹手环一起移动")
	var event: Dictionary = game._state.lastEvents.front()
	check.call(event.dice == expected and event.value == expected[0] + expected[1] + expected[2],
		"三颗移动骰分别消耗随机数并求和")


func _lucky_spear() -> void:
	var duel := _duel(["luckySpear", "blackSunShard", "fateCoin", "rangerBoots"])
	var hero: Dictionary = duel.players.a
	hero.blessings = [{"kind":"favoredByFate","instanceId":"b"}]
	var mods := Round.new_roll_modifiers().merged({"extraDice":3, "sidesOverride":20, "dieSidesBonus":-5,
		"dieSidesCap":2, "rollAttempts":3, "rollSelection":"lowest", "minimumRoll":5, "fixedRollDice":2,
		"fixedRollValue":4, "maxRollDice":1, "extremeFaces":true}, true)
	check.call(Round.dice_spec(hero, duel.battle, r, "attack", mods) == Vector2i(2, 4), "幸运之枪锁定普攻 2D4")
	# 16 组种子覆盖所有有序点数组合。每次只消耗两次随机数。
	var seen := {}
	for start in [1,16,32,48,4128,4144,4096,4112,8192,8208,8224,8240,12320,12336,12288,12304]:
		var cursor := {"rngSeed":start}
		var x := Game.State.roll_die(cursor, 4)
		var y := Game.State.roll_die(cursor, 4)
		duel.state.rngSeed = start
		var rolled := duel.roll_for_side("a", "attack", mods)
		seen[Vector2i(x, y)] = true
		check.call(rolled.dice == [x, y] and rolled.sides == 4 and rolled.sum == (4 * x if x == y else maxi(x, y))
			and duel.state.rngSeed == cursor.rngSeed, "幸运之枪保留原骰面，异点取高、对子总和翻倍 " + str([x,y]))
	check.call(seen.size() == 16, "完整覆盖四组对子、十二组异点")
	duel.state.rngSeed = 16
	var hit := _roll(duel, "a", 6, 4, mods)
	check.call(hit.attackRolled.dice == [1,2] and hit.attackRolled.die == 2 and hit.attackRolled.total == 7,
		"装备和赐福的额外骰、改面、保底与定点不改幸运之枪")
	duel = _duel([], ["luckySpear"])
	Resources.grant_scroll(duel.state, duel.players.b, r, "might")
	duel.battle.choiceB = {"status":"chosen","instanceIds":[duel.players.b.scrolls[0].instanceId]}
	duel.state.rngSeed = 8224
	hit = _roll(duel, "b", 1, 4, {"bonusDamage":2})
	check.call(hit.attackRolled.dice == [3,3] and hit.attackRolled.die == 12 and hit.attackRolled.flatBonus == 3
		and hit.attackRolled.total == 20 and hit.battleDamage.amount == 16,
		"反击先翻倍骰点，攻击属性、力量、对方防御和额外伤害各结算一次")
	check.call(_roll(duel, "a", 3, 6).defenseRolled.sides == 6, "幸运之枪不锁定防御骰")
	duel = _duel(["luckySpear","softArmor"])
	duel.state.rngSeed = 1
	_roll(duel, "a", 6, 3, {"extraAttacks":1})
	var rolls: Array = duel.state.lastEvents.filter(func(e): return e.type == "attackRolled")
	var hits: Array = duel.state.lastEvents.filter(func(e): return e.type == "battleDamage")
	check.call(rolls.map(func(e): return e.dice) == [[1,1],[1,3],[1,1],[3,3]]
		and hits.map(func(e): return e.amount) == [3,2,3,11], "连击逐次判定对子，柔软铠甲每击只扣一点")
	var event := preload("res://scripts/shared/rules/event_checks.gd").roll(duel.state, duel.players.a,
		{"die":"attack","difficulty":6}, r)
	check.call(event.sides == 6 and event.dice.size() == 1, "地图攻击检定不触发幸运之枪")


func _soft_armor() -> void:
	var duel := _duel(["softArmor"])
	var hero: Dictionary = duel.players.a
	check.call(Pve.Selectors.combat_stat(hero, "defense", r) == 3
		and Pve.Selectors.bonus(hero, "dieSides", "initiative", r) == -2, "柔软铠甲增加防御属性，降低先攻骰面")
	for defense in [6, 4, 3, 2, 1]:
		var result := _roll(duel, "a", 1, defense)
		check.call(result.attackRolled.total == 6 and result.defenseRolled.total == 2 + defense
			and result.battleDamage.amount == maxi(0, 3 - defense), "普通攻击总值不变，输出减一并保底零")
	var incoming := _roll(duel, "b", 6, 1)
	check.call(incoming.defenseRolled.sides == 8 and incoming.defenseRolled.base == 3
		and incoming.battleDamage.amount == 7, "防守时使用 D8，不额外减免承伤")
	duel = _duel(["softArmor"], ["wickerVest"])
	duel.battle.attacker = "a"
	check.call(duel.resolve({"fixedRollDice":1,"fixedRollValue":1,"bonusDamage":1},
		{"fixedRollDice":1,"fixedRollValue":3,"damageReduction":1}) and duel.battle.hpB == 18,
		"普攻减至零后，藤编背心照常追加最终承伤")
	for kind in ["lightStrike", "heavyStrike"]:
		duel = _duel(["softArmor"])
		Resources.grant_scroll(duel.state, duel.players.a, r, kind)
		duel.battle.choiceA = {"status":"chosen","instanceIds":[duel.players.a.scrolls[0].instanceId]}
		_roll(duel, "a", 1, 4)
		var hits: Array = duel.state.lastEvents.filter(func(e): return e.type == "battleDamage")
		var direct := 5 if kind == "heavyStrike" else 3
		check.call(hits.map(func(e): return e.amount) == [direct, 0], "柔软铠甲不降低直接伤害 " + kind)


func _oni_blade() -> void:
	for level in 3:
		var duel := _duel(["oniBlade"])
		var hero: Dictionary = duel.players.a
		hero.equipment[0].enhanceLevel = level
		duel.players.b.baseDefense = 8
		for wins in [0, 1, 2, 5]:
			hero.stageProgress.foothill.eliteVictories = mini(1, wins)
			hero.stageProgress.mountainside.eliteVictories = maxi(0, wins - 1)
			var hit := _roll(duel, "a", 1, 1)
			check.call(hit.attackRolled.base == hero.baseAttack + level and hit.attackRolled.sides == 6
				and hit.defenseRolled.total == 9 and hit.battleDamage.amount == 0
				and not hit.battleDamage.has("effectiveDefense") and Pve.Selectors.bonus(hero, "dieSides", "initiative", r) == 1,
				"鬼切强化 %d 次、精英胜场 %d，不加攻击骰面、不减防、无保底伤害" % [level, wins])


func _awakened_duel(armor := []) -> Round:
	var duel := _duel([], armor)
	Resources.apply_equipment_stats(duel.state, duel.players.a,
		{"instanceId":"blade","kind":"oniBladeAwakened","enhanceLevel":3}, r)
	return duel


func _awakened_oni() -> void:
	var blocked_by_total := {3:1, 4:1, 5:2, 8:3, 10:4, 11:4}
	for total: int in blocked_by_total:
		var fight := _awakened_duel()
		fight.players.b.baseDefense = total - 3
		var hit := _roll(fight, "a", 3, 3)
		check.call(hit.attackRolled.base == 8 and hit.attackRolled.sides == 6 and hit.attackRolled.flatBonus == 0
			and hit.defenseRolled.base == total - 3 and hit.defenseRolled.dice == [3] and hit.defenseRolled.total == total
			and hit.battleDamage.effectiveDefense == blocked_by_total[total]
			and hit.battleDamage.amount == 11 - blocked_by_total[total], "里·鬼切按防御总值 %d 的 40%% 向下取整抵扣" % total)
		var reply := _roll(fight, "b", 3, 3)
		check.call(reply.battleDamage.amount == 3 and not reply.battleDamage.has("effectiveDefense"), "持有者防守时不减防")

	var duel := _awakened_duel()
	duel.players.b.baseDefense = 5
	Resources.grant_scroll(duel.state, duel.players.b, r, "guard")
	duel.battle.choiceB = {"status":"chosen", "instanceIds":[duel.players.b.scrolls.front().instanceId]}
	var guarded := _roll(duel, "a", 3, 6)
	check.call(guarded.defenseRolled.flatBonus == 3 and guarded.defenseRolled.total == 14
		and guarded.battleDamage.effectiveDefense == 5 and guarded.battleDamage.amount == 6,
		"防御 5、骰点 6、护盾卷轴 3 合计 14，实际抵扣 5，攻击 11 造成 6 点伤害")
	duel = _awakened_duel()
	duel.battle.attacker = "a"
	check.call(duel.resolve({"fixedRollDice":1,"fixedRollValue":3},
		{"extraDice":1,"fixedRollDice":2,"fixedRollValue":3}) and duel.battle.hpB == 12,
		"防御 2 加两颗 3 点防御骰，合计 8 抵扣 3")
	duel = _awakened_duel(["shield"])
	duel.players.b.baseDefense = 3
	duel.players.b.equipment[0].enhanced = true
	duel.players.b.maxHp = 100
	duel.battle.hpB = 100
	duel.battle.attacker = "a"
	check.call(duel.resolve({"fixedRollDice":1,"fixedRollValue":3,"extraAttacks":1},
		{"fixedRollDice":1,"fixedRollValue":3,"flatBonus":1}), "每击追加一次攻击，直至本轮攻击次数上限")
	var hits: Array = duel.state.lastEvents.filter(func(e): return e.type == "battleDamage")
	var guards: Array = duel.state.lastEvents.filter(func(e): return e.type == "defenseRolled")
	check.call(hits.size() == r.limits.maxAttacksPerRound and hits.all(func(e): return e.effectiveDefense == 3 and e.amount == 8)
		and guards.size() == hits.size() and guards.all(func(e): return e.base == 5 and e.flatBonus == 1 and e.total == 9)
		and Pve.Selectors.derived(duel.players.b, r).defense == 5, "强化木盾计入属性，原防御 9 每段各抵扣 3，无永久减益")
	duel = _awakened_duel(["luckyCloak"])
	duel.players.b.baseDefense = 5
	check.call(_roll(duel, "a", 1, 4).battleDamage.amount == 6, "幸运披风原始攻防相等，9 点防御总值仍抵扣 3 点")
	check.call(_roll(duel, "a", 1, 3).battleDamage.amount == 9, "幸运披风原始防御不足时仍承受完整攻击")
	duel = _awakened_duel(["steadfastCloak"])
	var cloaked := _roll(duel, "a", 1, 4)
	check.call(cloaked.defenseRolled.total == 6 and cloaked.battleDamage.effectiveDefense == 2
		and cloaked.battleDamage.amount == 5, "里·鬼切使 6 点防御总值抵扣 2 点，坚毅披风再将 7 点伤害减至 5 点")
	duel = _awakened_duel(["riposteKiteShield"])
	var parried := _roll(duel, "a", 1, 5)
	check.call(parried.battleDamage.amount == 7 and not duel.players.b.equipment[0].has("battleMemo"),
		"防御骰更高但防御总值更低，回锋鸢盾不触发")
	duel.players.b.baseDefense = 5
	parried = _roll(duel, "a", 1, 5)
	check.call(parried.battleDamage.amount == 5 and duel.players.b.equipment[0].has("battleMemo"),
		"防御总值 10 高于攻击总值 9，触发回锋鸢盾后里·鬼切仍按 4 抵扣")
	duel = _awakened_duel()
	duel.players.b.baseDefense = 5
	for kind in ["heavyStrike", "lightStrike"]:
		Resources.grant_scroll(duel.state, duel.players.a, r, kind)
	duel.battle.choiceA = {"status":"chosen", "instanceIds":duel.players.a.scrolls.map(func(card): return card.instanceId)}
	_roll(duel, "a", 3, 3)
	hits = duel.state.lastEvents.filter(func(e): return e.type == "battleDamage")
	check.call(hits.map(func(e): return e.amount) == [5, 3, 8] and not hits[0].has("effectiveDefense")
		and not hits[1].has("effectiveDefense"), "痛击与轻击单独造成的伤害不受里·鬼切影响")
	duel = _awakened_duel(["stoneRing"])
	check.call(_roll(duel, "a", 6, 1, {"bonusDamage":3}).battleDamage.amount == 5, "减防和额外伤害仍受石之戒指上限限制")
	duel = _awakened_duel(["undyingKingPlate"])
	duel.battle.hpB = 8
	_roll(duel, "a", 3, 2)
	check.call(duel.battle.hpB == 10, "减防后的致命伤可触发不灭王铠")

	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	Resources.apply_equipment_stats(state, hero, {"instanceId":"blade","kind":"oniBladeAwakened","enhanceLevel":3}, r)
	Pve.start_battle(state, hero, "boss", "banditChief", r)
	var boss_hit := _roll(Round.new(state, r), "a", 3, 3)
	check.call(boss_hit.defenseRolled.base == 3 and boss_hit.defenseRolled.total == 6
		and boss_hit.battleDamage.effectiveDefense == 2 and boss_hit.battleDamage.amount == 9,
		"PvE 首领防御 3 加骰点 3，合计 6 抵扣 2")


func _headwind_boots() -> void:
	for extra in [false, true]:
		var game := Game.new(108)
		var state := game._state
		var hero: Dictionary = state.players[state.activePlayerId]
		Resources.grant_equipment(state, hero, r, "headwindBoots")
		if extra:
			Resources.grant_equipment(state, hero, r, "galeBlade")
		var cursor := {"rngSeed": state.rngSeed}
		var dice := []
		for i in (3 if extra else 2):
			dice.append(Pve.State.roll_die(cursor, 6))
		check.call(game.submit(hero.id, {"type":"rollMovement"}), "逆风长靴正常移动")
		var event: Dictionary = game._state.lastEvents.front()
		check.call(event.sides == 6 and event.dice == dice and event.value == dice.reduce(func(x, y): return x + y),
			"逆风长靴独立掷 2D6，叠加疾风之刃后掷 3D6")
	var duel := _duel(["headwindBoots", "sword"], ["headwindBoots"])
	var a: Dictionary = duel.players.a
	for maximum in [20, 21]:
		a.maxHp = maximum
		for hp in [maximum, 11, 10, 9, 11]:
			a.hp = hp
			var stats := Pve.Selectors.derived(a, r)
			check.call(stats.attack == a.baseAttack + 1 + (2 if hp <= 10 else 0) and stats.defense == a.baseDefense,
				"逆风长靴随生命重算，只叠加铁剑攻击 %d/%d" % [hp, maximum])
	# 地图上 A 满血、B 残血，在相遇战中正好相反。
	a.maxHp = 20
	a.hp = 20
	duel.players.b.hp = 9
	duel.battle.hpA = 10
	var hit := _roll(duel, "a", 3, 3)
	check.call(hit.attackRolled.base == a.baseAttack + 3 and hit.attackRolled.flatBonus == 0
		and hit.battleDamage.amount == hit.attackRolled.total - hit.defenseRolled.total
		and hit.attackRolled.sides == 6 and hit.defenseRolled.sides == 6 and a.hp == 20,
		"相遇战正好半血的 +2 计入基础攻击及伤害，首轮不减骰面")
	var reply := _roll(duel, "b", 1, 6)
	check.call(reply.attackRolled.base == duel.players.b.baseAttack and reply.defenseRolled.base == a.baseDefense,
		"相遇战 B 方不读地图残血，A 方不加防御")
	duel._heal("a", 1, "回血")
	var healed := _roll(duel, "a", 1, 6)
	check.call(healed.attackRolled.base == a.baseAttack + 1 and healed.attackRolled.sides == 6
		and healed.defenseRolled.sides == 6, "相遇战回到半血以上立即失效，第三轮不加骰面")
	var state := Game.new(108)._state
	var hero: Dictionary = state.players[A]
	Resources.grant_equipment(state, hero, r, "headwindBoots")
	hero.hp = 11
	Pve.start_battle(state, hero, "pve", "wolf", r)
	duel = Round.new(state, r)
	duel._lose_hp("a", 1, "掉血")
	check.call(_roll(duel, "a", 1, 6).attackRolled.base == hero.baseAttack + 2 and hero.hp == 10,
		"PvE 掉到半血，下一次读攻击立即生效")
	Resources.remove_equipment_stats(state, hero, hero.equipment.front().instanceId, r)
	var restored := Pve.Selectors.derived(hero, r)
	check.call(restored.attack == hero.baseAttack and restored.movementDiceCount == 1, "卸下逆风长靴移除两项加成")


func _houndstep_boots() -> void:
	for sides in [4, 6, 7]:
		var game := Game.new(108)
		var state := game._state
		var hero: Dictionary = state.players[state.activePlayerId]
		Resources.grant_equipment(state, hero, r, "houndstepBoots")
		if sides == 4:
			Resources.grant_equipment(state, hero, r, "turtleShell")
		if sides == 7:
			hero.equipment[0].enhanced = true
			Resources.grant_equipment(state, hero, r, "inkBambooBracelet")
		hero.nextMovementRollPenalty = 2
		var dice := [7, 7] if sides == 7 else [sides]
		var value: int = dice.size() * sides - 2
		state.map.tiles[hero.position + value].type = "spring"
		var cursor := {"rngSeed": 1}
		state.rngSeed = cursor.rngSeed
		for i in dice.size():
			Pve.State.roll_die(cursor, sides)
		check.call(game.submit(hero.id, {"type":"rollMovement"}), "猎踪靴正常移动")
		var event: Dictionary = game._state.lastEvents.front()
		check.call(event.sides == sides and event.dice == dice and event.value == value and game._state.rngSeed == cursor.rngSeed,
			"猎踪靴让每颗 D%d 移动骰达到上限，照常消耗随机数，总步数再扣惩罚" % sides)
		hero.blessings.append({"kind":"steadyAdvance", "instanceId":"steady"})
		game._state = state
		var fixed_steps := 4 - 2
		state.map.tiles[hero.position + fixed_steps].type = "spring"
		var bounds: Dictionary = game.view_for(hero.id).phase.movementChoice
		check.call(bounds.minSteps == fixed_steps and bounds.maxSteps == fixed_steps
			and game.submit(hero.id, {"type":"rollMovement", "distance":fixed_steps})
			and game._state.rngSeed == 1 and game._state.lastMovementRoll == fixed_steps
			and not game._state.lastEvents.any(func(e): return e.type == "movementRolled"),
			"步步为营配猎踪靴固定取 4，忽略额外骰和鞋子强化，总步数仍扣惩罚")
	var duel := _duel(["houndstepBoots"])
	check.call(_roll(duel, "b", 1, 6).defenseRolled.sides == 6
		and _roll(duel, "a", 1, 6).attackRolled.sides == 6, "猎踪靴不改变攻防骰面")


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
	var clash := _duel(["shadowlessSword"], ["steadfastCloak"])
	Resources.grant_scroll(clash.state, clash.players.a, r, "lightStrike")
	clash.battle.choiceA = {"status":"chosen", "instanceIds":[clash.players.a.scrolls[0].instanceId]}
	var hit := _roll(clash, "a", 2, 4)
	var hits: Array = clash.state.lastEvents.filter(func(e): return e.type == "battleDamage")
	check.call(hits.map(func(e): return e.amount) == [3, 4] and hits[0].id < hit.attackRolled.id
		and hit.defenseRolled.id < hits[1].id, "轻击在掷骰前扣 3 点，坚毅披风只将随后的攻击从 6 点减到 4 点")
	check.call(hit.attackRolled.total == 7 and hit.defenseRolled.total == 6 and hit.defenseRolled.flatBonus == 0
		and clash.battle.log.any(func(s): return s.contains("攻击总值 7 高于防御总值 6"))
		and clash.battle.log.count("坚毅披风触发，防御总值 6 低于攻击总值 7，本次受到的伤害 −2。") == 1,
		"骰点 2 对 4，总值 7 对 6。攻防差和无影剑加成合并后只减伤一次，披风不改变防御总值")
	hit = _roll(clash, "a", 1, 4, {"bonusDamage":2})
	check.call(hit.defenseRolled.flatBonus == 0 and hit.battleDamage.amount == 2, "总值相等，无影剑和坚毅披风均不触发")
	var mace := _duel(["shieldbreakerMace"], ["steadfastCloak"])
	check.call(_roll(mace, "a", 1, 6).battleDamage.amount == 2, "防御总值更高，坚毅披风不减免破盾钉锤的 2 点伤害")
	clash = _duel(["shieldbreakerMace", "bloodthirstyBattleplate"], ["riposteKiteShield"])
	Resources.grant_scroll(clash.state, clash.players.b, r, "guard")
	clash.battle.choiceB = {"status":"chosen", "instanceIds":[clash.players.b.scrolls[0].instanceId]}
	hit = _roll(clash, "a", 3, 4)
	check.call(hit.attackRolled.total == 8 and hit.defenseRolled.total == 9 and hit.battleDamage.amount == 2
		and clash.players.b.equipment[0].has("battleMemo"), "护盾卷轴计入防御总值，钉锤和鸢盾触发，嗜血战甲不触发")
	Resources.grant_scroll(clash.state, clash.players.a, r, "might")
	clash.battle.choiceA = {"status":"chosen", "instanceIds":[clash.players.a.scrolls[0].instanceId]}
	hit = _roll(clash, "a", 1, 6)
	check.call(hit.attackRolled.total == 9 and hit.defenseRolled.total == 8 and hit.battleDamage.amount in [2, 3]
		and clash.battle.log.front().contains("受到") and clash.battle.log.any(func(s): return s.contains("嗜血战甲触发")),
		"力量卷轴令攻击总值反超，嗜血战甲生效，钉锤不触发")
	var duel := _duel(["shieldbreakerMace"], ["riposteKiteShield"])
	var tie := _roll(duel, "a", 1, 4)
	check.call(tie.battleDamage.amount == 0 and _roll(duel, "b", 1, 6).attackRolled.flatBonus == 0,
		"骰点不同但总值相等，破盾钉锤和回锋鸢盾都不触发")
	duel.battle.attacker = "a"
	duel.resolve({"extraDice":1, "fixedRollDice":2, "fixedRollValue":3}, {"fixedRollDice":1, "fixedRollValue":5})
	check.call(duel.battle.hpB == 16 and not duel.players.b.equipment[0].has("battleMemo"),
		"多骰相加，攻击总值 11 高于防御总值 7，钉锤和鸢盾均不触发")
	var lost := _roll(duel, "a", 1, 6)
	check.call(lost.battleDamage.amount == 2, "攻击总值更低，即使攻防差为 0 仍追加伤害")
	var again := _roll(duel, "a", 2, 6, {"flatBonus":2})
	check.call(again.battleDamage.amount == 1 and _roll(duel, "b", 1, 6).attackRolled.flatBonus == 2
		and _roll(duel, "b", 1, 6).attackRolled.flatBonus == 0, "总值修正使钉锤不触发，已获得的反击只用一次")
	_roll(duel, "a", 1, 6)
	_roll(duel, "a", 1, 6)
	check.call(_roll(duel, "b", 1, 6).attackRolled.flatBonus == 2, "连续防御总值更高，回锋鸢盾加成不叠加")
	_roll(duel, "a", 1, 6)
	var shield: Dictionary = duel.players.b.equipment[0]
	check.call(shield.has("battleMemo") and Pve.finish_battle(duel.state, duel.players.a, duel.battle, "b", "", r)
		and not shield.has("battleMemo"), "战斗结束清除尚未释放的反击")


func _faces() -> void:
	var duel := _duel(["wolfFangPendant", "twinJadePendant"], ["wickerVest"])
	var odd := _roll(duel, "a", 3, 4)
	check.call(odd.attackRolled.flatBonus == 1 and odd.defenseRolled.flatBonus == 0
		and odd.defenseRolled.sides == 11, "狼牙坠看奇数，藤编背心使用 D11，偶数不再增加防御")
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
	duel = _duel([], ["undyingKingPlate"])
	duel.battle.hpB = 5
	check.call(duel._resolve_scroll_effects(["heavyStrike"], "a", "b", Round.new_roll_modifiers())
		and duel.battle.hpB == 10 and duel.winner.is_empty(), "痛击造成致命伤时不灭王铠仍可救回目标")


func _damage_types() -> void:
	var duel := _duel([], ["slimeSuit"])
	check.call(_roll(duel, "a", 6, 1, {"bonusDamage":5}).battleDamage.amount == 3, "伤害加成并入普攻，共用粘液服的单次上限")
	duel = _duel([], ["slimeSuit"])
	Resources.grant_scroll(duel.state, duel.players.a, r, "heavyStrike")
	duel.battle.choiceA = {"status":"chosen", "instanceIds":[duel.players.a.scrolls[0].instanceId]}
	_roll(duel, "a", 6, 1)
	check.call(duel.battle.hpB == 18, "痛击和后续攻击分别受粘液服限制，24 点生命分两次各扣 3 点")
	var effect := {"type":"trueDamage", "amount":7}
	for armor: String in ["slimeSuit", "wickerVest", "waningMoonCuirass"]:
		duel = _duel([], [armor, "stoneRing"])
		duel.battle.attacker = "a"
		var hp: int = duel.battle.hpB
		check.call(duel._apply_scroll_effect("a", "b", "测试", effect, Round.new_roll_modifiers())
			and duel.battle.hpB == hp - 7 and duel.state.lastEvents.back().get("trueDamage", false)
			and not duel.players.b.equipment[0].has("battleMemo"), "真伤跳过上限、加伤和首次受击 " + armor)
		duel.deal_battle_damage("a", "b", 10, str)
		var expected := {"slimeSuit":3, "wickerVest":7, "waningMoonCuirass":5}
		check.call(duel.battle.hpB == hp - 7 - expected[armor], "真伤未占用石之戒指额度 " + armor)
	duel = _duel([], ["undyingKingPlate"])
	duel.battle.hpB = 3
	check.call(not duel.deal_true_damage("b", 7, str) and duel.battle.hpB == 10
		and duel.deal_true_damage("b", 10, str) and duel.battle.hpB == 0, "真实伤害可触发一次保命，第二次致命")


func _wicker_vest() -> void:
	var duel := _duel(["wickerVest"])
	check.call(_roll(duel, "b", 1, 11).battleDamage.amount == 2, "D11 完全挡住攻击仍承受 2 点")
	check.call(_roll(duel, "a", 6, 1).battleDamage.amount == 8, "藤编背心不提高自己的输出")
	duel.battle.attacker = "b"
	check.call(duel.resolve({"flatBonus":20}, {"damageCap":1}) and duel.battle.hpA == 15,
		"单次伤害上限先压到 1，背心再加 2")
	duel.battle.attacker = "b"
	check.call(duel.resolve({}, {"damageReduction":30}) and duel.battle.hpA == 13,
		"普攻被完全抵消后，背心仍生效")
	for kind in ["lightStrike", "heavyStrike", "dragonStrike"]:
		duel = _duel(["stoneRing", "wickerVest"])
		Resources.grant_scroll(duel.state, duel.players.b, r, kind)
		duel.battle.choiceB = {"status":"chosen", "instanceIds":[duel.players.b.scrolls[0].instanceId]}
		_roll(duel, "b", 6, 1)
		var hits: Array = duel.state.lastEvents.filter(func(e): return e.type == "battleDamage")
		var first_hit := 5 if kind == "lightStrike" else 7
		check.call(hits.map(func(e): return e.amount) == [first_hit, 2] and duel.battle.hpA == 20 - first_hit - 2,
			"石之戒指先限制伤害，藤编背心再对卷轴和攻击各加 2 " + kind)
	duel = _duel(["wickerVest"])
	for kind in ["recklessGamble", "limitBreak"]:
		Resources.grant_scroll(duel.state, duel.players.a, r, kind)
	duel.battle.choiceA = {"status":"chosen", "instanceIds":duel.players.a.scrolls.map(func(card): return card.instanceId)}
	_roll(duel, "a", 1, 6)
	check.call(duel.battle.hpA == 16, "背心不增加卷轴自损或回合结束时的代价")
	# 两件防具无法同时穿戴，用同一件测试防具组合受击与保命钩子。
	duel = _duel(["wickerVest"])
	duel.data = r.duplicate(true)
	duel.data.equipment.wickerVest.effects.beforeLethalDamage = r.equipment.undyingKingPlate.effects.beforeLethalDamage
	duel.battle.hpA = 2
	_roll(duel, "b", 1, 11)
	check.call(duel.battle.hpA == 10 and duel.winner.is_empty(), "背心追加的致命伤仍会触发保命效果")


func _reworked_gear_trade() -> void:
	var game := Game.new(108)
	var s := game._state
	s.activePlayerId = A
	s.players[A].equipment = [{"kind":"galeBlade","instanceId":"g"}, {"kind":"heavyBulwark","instanceId":"h"}]
	s.players[B].equipment = [{"kind":"sigilCarversKnife","instanceId":"k","inscription":"might"},
		{"kind":"wickerVest","instanceId":"v"}]
	var trade := Game.EngineRules.Trading.proposal(B, {"equipmentIds":["g","h"]}, {"equipmentIds":["k","v"]})
	check.call(game.submit(A, trade) and game.submit(B, {"type":"respondTrade","accept":true}), "交换两套武器和防具")
	s = game._state
	var a: Dictionary = s.players[A]
	var b: Dictionary = s.players[B]
	check.call(Pve.Selectors.movement_dice(a, r) == Vector2i(1, 6) and Pve.Selectors.movement_dice(b, r) == Vector2i(2, 5),
		"交易后只有疾风之刃与沉重钢盾的新持有者移动时掷 2D5")
	for hero: Dictionary in [a, b]:
		hero.scrolls.clear()
		Pve.start_battle(s, hero, "pve", "wolf", r)
		var fight := Round.new(s, r)
		var marked: bool = hero.id == A
		check.call(hero.scrolls.size() == (2 if marked else 0) and hero.scrolls.all(func(card): return card.kind == "might"),
			"铭刻副本随交易转移 " + hero.id)
		var strike := _roll(fight, "a", 1, 6)
		check.call(strike.attackRolled.base == hero.baseAttack - int(marked)
			and strike.attackRolled.sides == (6 if marked else 8), "交易后 PvE 攻击使用新武器")
		var guard := _roll(fight, "b", 1, 11)
		check.call(guard.defenseRolled.sides == (11 if marked else 9) and guard.battleDamage.amount == (2 if marked else 0),
			"交易后 PvE 受击使用新防具")
		Pve.finish_battle(s, hero, s.phase.battle, "b", "山狼", r)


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
	check.call(_roll(duel, "b", 1, 10).battleDamage.amount == 0 and duel.battle.hpA == 3,
		"巨龙打击造成 8 点伤害，幸运披风仍按骰值格挡后续攻击")


func _stone_ring() -> void:
	var duel := _duel(["stoneRing", "stoneRing"])
	Resources.grant_scroll(duel.state, duel.players.b, r, "lightStrike")
	Resources.grant_scroll(duel.state, duel.players.a, r, "limitBreak")
	for side: String in ["a","b"]:
		duel.battle["choice" + side.to_upper()] = {"status":"chosen", "instanceIds":[duel.players[side].scrolls[0].instanceId]}
	_roll(duel, "b", 6, 1)
	var damage: Array = duel.state.lastEvents.filter(func(e): return e.type == "battleDamage")
	check.call(damage.map(func(e): return e.amount) == [3, 2, 2] and duel.battle.hpA == 13,
		"双戒仍为 5 点，轻击先用 3 点，攻击剩 2 点，极限突破的生命代价另付")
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


func _kings_ring_faces() -> void:
	var first_high := {2:2, 4:3, 5:4, 6:4, 7:5, 8:5, 9:6, 10:6, 11:7, 20:11}
	for sides: int in first_high:
		var duel := _duel(["kingsRing", "kingsRing"])
		duel.players.b.maxHp = 100
		for face in range(1, sides + 1):
			duel.battle.hpB = 100
			var hit := _roll(duel, "a", face, 6, {"sidesOverride":sides, "flatBonus":10})
			var damage: Dictionary = hit.battleDamage
			var high: bool = face >= first_high[sides]
			check.call(hit.attackRolled.sides == sides and hit.attackRolled.dice == [face]
				and damage.get("preventAttackDamage", false) == (not high)
				and damage.get("effectiveDefense", -1) == (0 if high else -1)
				and damage.amount == (15 + face if high else 0)
				and damage.get("attackNote", "").count("王者之戒") == 1,
				"双戒逐面判定一次 D%d 掷出 %d" % [sides, face])
	var mixed := _duel(["kingsRing"])
	for count in [2, 3, 4]:
		for low in range(-1, count):
			var faces := []
			faces.resize(count)
			faces.fill(4)
			if low >= 0:
				faces[low] = 3
			var mods := Round.new_roll_modifiers()
			check.call(mixed._equipment_hooks("a", "afterRoll", {"dieKind":"attack", "modifiers":mods,
				"roll":{"sides":6,"dice":faces}}) and mods.preventAttackDamage == (low >= 0)
				and mods.ignoreDefensePercent == (100 if low < 0 else 0), "任意位置低点均阻止伤害 " + str(faces))
	var defending := _roll(mixed, "b", 1, 1)
	check.call(defending.battleDamage.amount == 3 and not defending.battleDamage.has("attackNote"), "防守时不判戒指")


func _kings_ring_damage() -> void:
	for armor in ["wickerVest", "parryShield", "undyingKingPlate"]:
		var duel := _duel(["kingsRing", "shadowlessSword"], [armor])
		duel.battle.hpB = 1
		var hit := _roll(duel, "a", 3, 1, {"flatBonus":20, "minimumDamage":12, "bonusDamage":4})
		check.call(hit.battleDamage.amount == 0 and duel.battle.hpB == 1 and duel.winner.is_empty()
			and not duel.players.b.equipment[0].has("battleMemo") and duel.battle.round == 2,
			"低点压过加伤与保底，不触发受击或保命 " + armor)
	var riposte := _duel(["kingsRing"], ["riposteKiteShield"])
	check.call(_roll(riposte, "a", 1, 6).battleDamage.amount == 0
		and _roll(riposte, "b", 1, 1).attackRolled.flatBonus == 2, "低点仍比较总值，回锋鸢盾的反击加成保留")
	for pair in [["wickerVest",11], ["stoneRing",5], ["slimeSuit",3], ["ashenIronCuirass",8]]:
		var duel := _duel(["kingsRing"], [pair[0]])
		check.call(_roll(duel, "a", 4, 6).battleDamage.amount == pair[1], "无视防御后照常结算 " + pair[0])
	var king := _duel(["kingsRing"], ["undyingKingPlate"])
	king.battle.hpB = 3
	check.call(_roll(king, "a", 6, 6).battleDamage.amount == 0 and king.battle.hpB == 10, "全高点仍可触发王铠保命")
	for bonus in [0, 1, 2]:
		var duel := _duel(["kingsRing", "shadowlessSword"], ["riposteKiteShield"])
		duel.players.b.baseDefense += bonus
		var hit := _roll(duel, "a", 4, 6)
		check.call(hit.attackRolled.total == 9 and hit.defenseRolled.total == 8 + bonus
			and hit.battleDamage.amount == (14 if bonus == 0 else 9)
			and duel.players.b.equipment[0].has("battleMemo") == (bonus == 2), "王者之戒不改变双方总值比较 " + str(bonus))
	var capped := _awakened_duel()
	Resources.grant_equipment(capped.state, capped.players.a, r, "kingsRing")
	Resources.grant_equipment(capped.state, capped.players.a, r, "softArmor")
	check.call(_roll(capped, "a", 6, 6, {"bonusDamage":2}).battleDamage.amount == 15,
		"全高点优先于里·鬼切，仍有伤害加成和柔软铠甲代价")
	capped.battle.hpB = 20
	capped.battle.attacker = "a"
	check.call(capped.resolve({"minimumRoll":6, "bonusDamage":2, "minimumDamage":16},
		{"flatBonus":30, "damageReduction":2, "damageCap":13}) and capped.battle.hpB == 7,
		"全高点照常处理减伤、下限与上限")


func _kings_ring_transfer() -> void:
	var game := Game.new(108)
	var s := game._state
	s.activePlayerId = A
	Resources.grant_equipment(s, s.players[A], r, "kingsRing")
	var id: String = s.players[A].equipment[0].instanceId
	var trade := Game.EngineRules.Trading.proposal(B, {"equipmentIds":[id]}, {"gold":1})
	check.call(game.submit(A, trade) and game.submit(B, {"type":"respondTrade","accept":true}), "交易新获得的王者之戒")
	s = game._state
	Pve.start_battle(s, s.players[A], "pvp", B, r)
	var duel := Round.new(s, r)
	check.call(_roll(duel, "a", 1, 1).battleDamage.amount == 3 and _roll(duel, "b", 1, 1).battleDamage.amount == 0,
		"交付后只判定新持有者的攻击")
	check.call(not Resources.remove_equipment_stats(s, s.players[B], id, r).is_empty()
		and _roll(duel, "b", 1, 1).battleDamage.amount == 3, "移除实例后不保留低点效果")
	game = Game.new(108)
	s = game._state
	s.activePlayerId = A
	for kind in ["kingsRing", "stoneRing", "inkBambooBracelet"]:
		Resources.grant_equipment(s, s.players[A], r, kind)
	var replace := {"type":"chooseEquipment", "replaceInstanceId":s.players[A].equipment[0].instanceId}
	var gold: int = s.players[A].gold
	check.call(game.submit(A, replace) and game._state.players[A].gold == gold + 40
		and game._state.players[A].equipment.map(func(e): return e.kind) == ["stoneRing","inkBambooBracelet"],
		"满槽替换只回收选中的王者之戒，按 SR 档自动折价")


func _rejection() -> void:
	var rules := r.duplicate(true)
	for kind: String in ["travelerBoots", "houndstepBoots"]:
		var game := Game.new(108, {}, [A, B], rules)
		var hero: Dictionary = game._state.players[game._state.activePlayerId]
		Resources.grant_equipment(game._state, hero, rules, kind)
		var before := game.snapshot()
		rules.equipment[kind].effects.beforeMovementRoll.handler = "missing"
		check.call(not game.submit(hero.id, {"type":"rollMovement"}) and game.snapshot() == before,
			kind + " 移动处理器缺失时不改变位置或随机序列")
	var hooks := {"scoutShortbow":"beforeRoll", "headwindBoots":"modifiers", "kingsRing":"afterRoll"}
	for kind: String in hooks:
		var game := Game.new(108, {}, [A, B], rules)
		var hero: Dictionary = game._state.players[game._state.activePlayerId]
		Resources.grant_equipment(game._state, hero, rules, kind)
		Pve.start_battle(game._state, hero, "pve", "wolf", rules)
		var before := game.snapshot()
		rules.equipment[kind].effects[hooks[kind]].handler = "missing"
		check.call(not game.submit(hero.id, {"type":"submitScrollChoice", "side":"a"}) and game.snapshot() == before,
			kind + " 战斗处理器缺失时撤销出牌决定，保留原战斗状态")
