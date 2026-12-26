extends "res://tests/support/rules_case.gd"

const Round = Pve.BattleRound
const Sim = preload("res://tests/support/room_simulation.gd")
const ROLL := {"type":"rollMovement"}
const PASS := {"type":"submitScrollChoice", "side":"a"}
const CLAIM := {"type":"acknowledgeTreasureReward"}
const LEAVE := {"type":"retreatPve"}
const DROP := {"type":"chooseEquipment"}
const WIN := {"type":"submitScrollChoice","side":"a","instanceIds":["hit"]}


func run() -> void:
	_opening()
	_greed()
	_defeat()
	_double_knockout()
	_loot()
	_full_slots()
	_timeout()
	_room()


func _opening() -> void:
	# 自然首掷。伏击只消耗一次判定，直接进入先攻，不碰普通奖励表。
	var game := Game.new(317)
	var cursor := {"rngSeed":game._state.rngSeed}
	check.call(Pve.State.roll_die(cursor, 6) == 6 and Pve.State.next_random(cursor) < 0.08
		and game.submit(B, ROLL) and game._state.phase.kind == "battle", "种子 317 首掷落在 7 号宝箱遭遇伏击")
	var battle: Dictionary = game._state.phase.battle
	check.call(battle.kind == "pve" and battle.enemyId == "mimic" and battle.tileIndex == 7
		and battle.stageId == "foothill" and battle.hpB == 30 and not battle.has("enemyAffix")
		and battle.initiativeA == Pve.State.roll_die(cursor,6) and battle.initiativeB == Pve.State.roll_die(cursor,6)
		and game._state.rngSeed == cursor.rngSeed and battle.log[0].contains("宝箱怪现身")
		and game._state.players[B].gold == 50 and game._state.players[B].stageProgress.foothill.openedTreasureTileIds.is_empty(),
		"独立 D6 先攻、无词条，伏击不提前发奖或登记")
	var hero: Dictionary = game._state.players[B]
	hero.scrolls = [{"kind":"decapitationOrder","instanceId":"elite"},{"kind":"headhuntOrder","instanceId":"hunt"}]
	battle.attacker = "a"
	check.call(Pve.Selectors.playable_scrolls(hero, "beforeAttackRoll", battle, r).is_empty(), "宝箱怪不属于强敌")
	_reject(game, B, {"type":"submitScrollChoice","side":"a","instanceIds":["elite"]}, "不能对宝箱怪打出斩首命令")
	hero.hp = 7
	check.call(game.submit(B, LEAVE) and game._state.phase.kind == "turnComplete"
		and game._state.players[B].position == 7 and game._state.players[B].hp == 7
		and game._state.players[B].gold == 50 and game._state.rngSeed == cursor.rngSeed
		and game._state.players[B].stageProgress.foothill.openedTreasureTileIds.is_empty(), "撤退不重开箱或消耗首次资格")
	game = Game.new(317)
	game._state.players[B].blessings = [{"kind":"windrunner","instanceId":"wind"}]
	game._state.players[B].forcedMovementRoll = 6
	game._state.rngSeed = 1
	check.call(game.submit(B, ROLL) and game._state.phase.kind == "battle" and game._state.phase.battle.attacker == "a"
		and game._state.lastEvents.any(func(e): return e.type == "initiativeGranted"), "伏击仍尊重逐风者")


func _fight(gear: Array = []) -> Round:
	var game := Game.new(317)
	game.submit(B, ROLL)
	var s := game._state
	s.phase.battle.attacker = "a"
	for id: String in gear:
		Resources.apply_equipment_stats(s, s.players[B], {"instanceId":id, "kind":id}, r)
	s.lastEvents.clear()
	return Round.new(s, r)


func _strike(duel: Round, face: int, defense: int, changes := {}) -> Dictionary:
	check.call(duel.resolve({"fixedRollDice":1,"fixedRollValue":face}.merged(changes),
		{"fixedRollDice":1,"fixedRollValue":defense}), "伏击攻防结算")
	var result := {}
	for e in duel.state.lastEvents:
		result[e.type] = e
	return result


func _greed() -> void:
	for d in range(1,21):
		var hit := _strike(_fight(), 5, d)
		check.call(hit.defenseRolled.sides == 20 and hit.defenseRolled.total == d and hit.defenseRolled.base == 0
			and hit.battleDamage.amount == (10 if d <= 10 else 0)
			and hit.battleDamage.get("attackNote","").contains("贪婪") == (d <= 10), "贪婪逐面核对 D20 掷出 %d" % d)
	var attack := _fight()
	attack.battle.attacker = "b"
	var enemy := _strike(attack, 6, 6)
	check.call(enemy.attackRolled.sides == 6 and enemy.attackRolled.total == 11 and enemy.battleDamage.amount == 3,
		"宝箱怪攻击为 5 加一颗 D6，贪婪不影响进攻")
	check.call(_strike(_fight(["shadowlessSword"]), 3, 10, {"flatBonus":2}).battleDamage.amount == 10,
		"总值修正计入贪婪，平手不触发无影剑")
	check.call(_strike(_fight(["shieldbreakerMace"]), 5, 11).battleDamage.amount == 2, "正常抵扣后仍处理破盾钉锤")
	check.call(_strike(_fight(["kingsRing"]), 3, 1, {"bonusDamage":6}).battleDamage.amount == 0
		and _strike(_fight(["kingsRing"]), 4, 20).battleDamage.amount == 9, "戒指低点压过贪婪，高点无视高防")
	check.call(_strike(_fight(["oniBladeAwakened"]), 5, 13).battleDamage.amount == 13
		and _strike(_fight(["oniBladeAwakened"]), 5, 15).battleDamage.amount == 7, "先判贪婪，再处理里·鬼切")
	var slash := _fight()
	var sundered := _strike(slash, 5, 20, {"halveDefenseTotal":true,"ignoreDefensePercent":100,"takeDefenseDamage":true})
	check.call(sundered.defenseRolled.total == 10 and slash.battle.hpA == 10 and slash.battle.hpB == 20
		and _strike(_fight(),5,20,{"halveDefenseTotal":true}).battleDamage.amount == 10,
		"卸甲先于贪婪和舍身斩代价")
	var chain := _fight()
	chain.state.rngSeed = 56
	chain.battle.hpB = 100
	check.call(chain.resolve({"extraAttacks":1,"fixedRollDice":1,"fixedRollValue":5}), "伏击多段出手")
	var guards: Array = chain.state.lastEvents.filter(func(e): return e.type == "defenseRolled")
	var hits: Array = chain.state.lastEvents.filter(func(e): return e.type == "battleDamage")
	check.call(guards.size() == r.limits.maxAttacksPerRound and hits.size() == guards.size()
		and hits.map(func(e): return e.amount) == guards.map(func(e): return 10 if e.total <= 10 else 0),
		"每段独立比较本段防御总值")


func _defeat() -> void:
	for revive in [false,true]:
		var game := Game.new(317)
		if revive:
			game._state.players[B].blessings = [{"kind":"unyieldingWill","instanceId":"revive"}]
		game.submit(B, ROLL)
		game._state.phase.battle.hpA = 1
		game._state.phase.battle.attacker = "b"
		game._state.rngSeed = 1
		check.call(game.submit(B,PASS), "伏击战败")
		var hero: Dictionary = game._state.players[B]
		check.call(game._state.phase.kind == "turnComplete" and hero.gold == 50 and hero.equipment.is_empty()
			and hero.hp == (20 if revive else 10) and hero.position == (7 if revive else 1)
			and hero.stageProgress.foothill.openedTreasureTileIds.is_empty(), "战败不消耗首次档，不屈意志原地复活")


func _double_knockout() -> void:
	for kind in ["mutualDestruction","sacrificialSlash"]:
		var game := Game.new(317)
		game.submit(B, ROLL)
		_prepare(game._state)
		game._state.players[B].scrolls[0].kind = kind
		game._state.players[B].hp = 1
		game._state.phase.battle.hpA = 1
		check.call(game.submit(B,WIN), "双方同时倒下 " + kind)
		var won: bool = kind == "mutualDestruction"
		var hero: Dictionary = game._state.players[B]
		check.call(hero.hp == (1 if won else 10) and hero.gold == (200 if won else 50)
			and game._state.phase.kind == ("treasureReward" if won else "turnComplete")
			and hero.stageProgress.foothill.openedTreasureTileIds == ([7] if won else []),
			"同归于尽保留 1 血领奖，舍身斩双方倒下按战败处理")


func _prepare(s: Dictionary, full := false) -> void:
	var hero: Dictionary = s.players[B]
	s.phase.battle.attacker = "a"
	s.phase.battle.hpB = 1
	hero.scrolls = [{"kind":"lightStrike","instanceId":"hit"}]
	if full:
		hero.blessings = [{"kind":"treasureHunter","instanceId":"hunter"},{"kind":"warTycoon","instanceId":"war"}]
		Resources.grant_equipment(s, hero, r, "luckyCloak")
		for i in 24:
			Resources.grant_scroll(s,hero,r,"might")
		# 第四个随机数 0.717。首次档抽到 SR 暮钟板甲，重复档为 R。
		s.rngSeed = 22


func _loot() -> void:
	for region in r.map.regions:
		var game := Game.new(317)
		var tile: Dictionary = game._state.map.tiles.filter(func(t): return t.type == "treasure" and t.region == region.id).front()
		for visit in 2:
			var s := game._state
			var hero: Dictionary = s.players[B]
			hero.position = tile.id
			s.rngSeed = 1
			if visit == 1:
				hero.blessings = [{"kind":"midasTouch","instanceId":"midas"}]
			check.call(Game.EngineRules.Tiles.resolve_tile(s,tile,false,r) and s.phase.kind == "battle",
				"三地区和已开奖宝箱均可伏击 " + region.id)
			_prepare(s)
			s.rngSeed = 12000 + tile.id + visit
			check.call(game.submit(B,WIN), "击败宝箱怪")
			if visit == 1:
				check.call(game._state.phase.kind == "equipmentChoice" and game.submit(B,DROP), "已有披风仍可放弃新披风")
			s = game._state
			var notice: Dictionary = s.phase.notice
			var prog: Dictionary = s.players[B].stageProgress[region.id]
			var card: String = s.players[B].scrolls[0].kind
			check.call(s.phase.kind == "treasureReward" and notice.enemyName == "宝箱怪" and not notice.has("scrollOptions")
				and notice.rewards.size() == 3 and notice.rewards[0].name == ("150 金币" if visit == 0 else "195 金币")
				and s.players[B].gold == (200 if visit == 0 else 421) and s.players[B].equipment[0].kind == "luckyCloak"
				and s.players[B].scrolls.size() == 1 and card in r.pools.scrolls and r.scrolls[card].rarity == "SR"
				and prog.openedTreasureTileIds == [tile.id] and prog.eliteVictories == 0 and not prog.bossDefeated
				and s.players[A].stageProgress[region.id].openedTreasureTileIds.is_empty(), "固定三项、个人开箱记录和回收倍率")
			_reject(game,A,CLAIM)
			check.call(game.submit(B,CLAIM) and game._state.phase.kind == "turnComplete", "确认固定奖励")
			_reject(game,B,CLAIM)


func _full_slots() -> void:
	var game := Game.new(317)
	game.submit(B,ROLL)
	_prepare(game._state,true)
	check.call(game.submit(B,WIN) and game._state.phase.choice.offered.kind == "luckyCloak"
		and game._state.pendingHands[B].size() == 2, "先选披风，SR 与战争财阀一次入手并共同整理")
	var old: String = game._state.players[B].equipment[0].instanceId
	check.call(game.submit(B,{"type":"chooseEquipment","replaceInstanceId":old})
		and game._state.phase.choice.offered.kind == "duskBellPlate", "宝物猎人沿用首次档并在固定装备后取舍")
	check.call(game.submit(B,DROP) and game._state.phase.notice.rewards.size() == 5
		and not game._state.phase.notice.rewards[3].declined and game._state.phase.notice.rewards[3].salvageGold == 20
		and game._state.phase.notice.rewards[4].declined and game._state.phase.notice.rewards[4].salvageGold == 40
		and game._state.players[B].gold == 260 and game._state.players[B].equipment[0].instanceId != old,
		"两次取舍后列出五项，回收原披风及新板甲")
	check.call(game.submit(B,CLAIM) and game._state.phase.kind == "handOverflow"
		and game.submit(B,{"type":"chooseHandDiscard","instanceIds":[game._state.players[B].scrolls[0].instanceId]})
		and game._state.players[B].scrolls.size() == 25 and game._state.phase.kind == "turnComplete", "领奖后一次整理并恢复行动")


func _timeout() -> void:
	var game := Game.new(317)
	game.submit(B, ROLL)
	_prepare(game._state, true)
	var old: String = game._state.players[B].equipment[0].instanceId
	check.call(game.submit(B,WIN), "掉线前已击败宝箱怪")
	game.set_online(B, false)
	var after := Game.DisconnectPolicy.handle_disconnect_timeout(game._state, B, r)
	check.call(after.phase.kind == "awaitingRoll" and after.activePlayerId == A and not after.has("pendingHands")
		and after.players[B].equipment[0].instanceId == old and after.players[B].gold == 260
		and after.players[B].scrolls.size() == 25 and after.players[B].stageProgress.foothill.openedTreasureTileIds == [7],
		"双装备、手牌溢出时超时放弃新品，保留旧装备并交接回合")


func _room() -> void:
	for count in [2,3,4]:
		var sim := Sim.new([317])
		sim.open(count)
		var game := sim.host._game
		var s := game._state
		s.activePlayerId = B
		var tile: Dictionary = s.map.tiles.filter(func(t): return t.type == "treasure").front()
		s.players[B].position = tile.id
		s.rngSeed = 1
		Game.EngineRules.Tiles.resolve_tile(s,tile,false,r)
		_prepare(s)
		sim.host._broadcast()
		check.call(sim.act("b",WIN).is_empty() and sim.rooms.b.state.phase.kind == "treasureReward", "房主结算固定战利品")
		for room: Dictionary in sim.rooms.values():
			check.call(room.state.phase.notice == sim.rooms.b.state.phase.notice and room.state.players[B].scrolls.size() == 1
				and room.state.phase.notice.rewards[1].name == r.scrolls[room.state.players[B].scrolls[0].kind].name,
				"%d 席同步具体 SR 名称及其余奖励" % count)
		var before := game.snapshot()
		check.call(not sim.act("a",CLAIM).is_empty() and sim.reconnect("b","back").is_empty()
			and sim.rooms.back.state.lastEvents.is_empty() and game.snapshot() == before
			and sim.act("back",CLAIM).is_empty() and game._state.players[B].gold == 200, "旁观者不能代领，回座不重复发奖")
