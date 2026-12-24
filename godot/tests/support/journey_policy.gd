extends RefCounted

## 测试专用。决策使用独立随机序列，不改变游戏的骰子或掉落。
const Game = preload("res://scripts/shared/session/local_game.gd")
const Multi = Game.Multiplayer
const Trading = Game.EngineRules.Trading
const Selectors = Multi.Selectors
const Map = preload("res://scripts/shared/rules/map.gd")
const Forge = preload("res://scripts/shared/rules/forge.gd")
const Traps = preload("res://scripts/shared/rules/traps.gd")
# 本机 12 同时覆盖报价、还价、拒绝与成交。108 仍用于开局和首战演出检查。
const LOCAL_SEEDS = [52, 12, 1, 2, 3, 15, 24, 175, 564, 916, 815621826, 1829526068]
# 保留 2、3、4 人的 WebSocket 回放种子。双人种子 1 和四人种子 5 分别覆盖第二、第四席获胜，后者同时覆盖湖中女神的「都不是」。
const GAMES = [[2, 1], [2, 6], [3, 108], [3, 61], [4, 1829526068], [4, 5]]
const LIMIT := 22000
var rules := Game.RulesData.load_rules()
var _cursor: int
var _pool := []
var _frontier := 0
var _last_progress := 0


func _init(seed_value: int, count: int) -> void:
	_cursor = (seed_value ^ (count * 0x85ebca6b)) & 0xffffffff


func _random() -> float:
	_cursor = (_cursor * 1664525 + 1013904223) & 0xffffffff
	return float(_cursor) / 4294967296.0


func _selections(ids: Array) -> Array:
	var result := [[]]
	for id in ids:
		result.append([id])
	if ids.size() > 1:
		var i := floori(_random() * ids.size())
		var j := (i + 1 + floori(_random() * (ids.size() - 1))) % ids.size()
		result.append_array([[ids[i], ids[j]], [ids[j], ids[i]], ids, ids.filter(func(_id): return _random() < 0.5)])
	return result


func _offer(action: Dictionary, weight := 1.0) -> void:
	_pool.append({"action":action, "weight":weight})


func _map_turn(state: Dictionary, player: Dictionary, region: Dictionary, cost: int, advance: bool) -> void:
	var rolling: bool = state.phase.kind == "awaitingRoll"
	var move := {"type":"rollMovement" if rolling else "endTurn"}
	if rolling:
		var spec := Selectors.movement_roll_spec(player, Selectors.derived(player, rules), rules)
		if spec.has("choice"):
			var low: int = spec.choice.minSteps
			var high: int = spec.choice.maxSteps
			move.distance = high if advance else low + floori(_random() * (high - low + 1))
	_offer(move, 500 if advance else 18)
	if rolling and Multi.Stages.can_open_boss_gate(state, player) and player.gold >= cost:
		_offer({"type":"openBossGate"}, 5000)
	if not rolling and state.map.tiles[player.position].type in ["start", "gate"]:
		_offer({"type":"buyShopItem", "item":"healing"}, 60 if player.hp < player.maxHp and player.gold > cost else 0.01)
		_offer({"type":"buyShopItem", "item":"scroll"}, 6 if player.gold > cost + 100 and player.scrolls.size() < 8 else 0.01)
	for id: String in state.turnOrder:
		if not Trading.start_error(state, player.id, id).is_empty():
			continue
		var other: Dictionary = state.players[id]
		if player.gold >= 3:
			_offer(Trading.proposal(id, {"gold":3}, {}), 0.25)
		if not player.scrolls.is_empty() and not other.scrolls.is_empty():
			_offer(Trading.proposal(id, {"scrollIds":[player.scrolls[0].instanceId]}, {"scrollIds":[other.scrolls[0].instanceId]}), 0.6)
	var playable := Selectors.playable_map_scrolls(state, rules)
	for card: Dictionary in player.scrolls:
		if card.instanceId not in playable: continue
		var use := {"type":"useMapScroll", "instanceId":card.instanceId}
		var effects: Array = rules.scrolls[card.kind].effects
		if effects[0].type == "placeTrap":
			var targets := Traps.targets(state, player)
			for tile: int in targets:
				_offer(use.merged({"targetPosition":tile}), 6.0 / targets.size())
			continue
		var moves := effects.filter(func(e): return e.type in ["chooseMovement", "teleport", "teleportAnywhere"])
		if moves.is_empty():
			_offer(use, 8 if effects.any(func(e): return e.type == "targetPlayer") else 2)
		elif moves[0].type == "teleportAnywhere":
			for i in range(region.startIndex, region.endIndex + 1):
				_offer(use.merged({"targetPosition":i}), 8 if i == region.gateIndex else 0.1)
		else:
			var limit: int = moves[0].maxDistance if moves[0].type == "teleport" else Selectors.derived(player, rules).movementSides
			for d in range(1, limit + 1):
				_offer(use.merged({"distance":d}), float(d) / limit)


func _trade(state: Dictionary, trade: Dictionary) -> void:
	_offer({"type":"respondTrade", "accept":true}, 5)
	_offer({"type":"respondTrade", "accept":false}, 2)
	if trade.counterCount < Trading.MAX_COUNTERS:
		var price := 5 + int(trade.counterCount)
		if state.players[trade.fromId].gold >= price:
			_offer(Trading.proposal(trade.fromId, {"gold":1}, {"gold":price}, true), 3)


func _equipment(state: Dictionary, choice: Dictionary, action: Dictionary) -> void:
	_offer(action, 3)
	var offered: Dictionary = rules.equipment[choice.offered.kind]
	for item in state.players[choice.playerId].equipment:
		var old: Dictionary = rules.equipment[item.kind]
		if old.category == offered.category:
			_offer(action.merged({"replaceInstanceId":item.instanceId}),
				12 if rules.rarity.order.find(offered.rarity) >= rules.rarity.order.find(old.rarity) else 0.1)


func _pve_reward(state: Dictionary, notice: Dictionary) -> void:
	var id: int = notice.revealAfterEventId
	if notice.has("equipmentChoice"):
		_equipment(state, notice.equipmentChoice, {"type":"choosePveEquipment", "rewardId":id})
	if not notice.has("selectedScroll"):
		for kind: String in notice.scrollOptions:
			_offer({"type":"choosePveScroll", "rewardId":id, "option":kind}, 1 + rules.rarity.order.find(rules.scrolls[kind].rarity))
		_offer({"type":"skipPveScroll", "rewardId":id}, 2 if state.players[notice.playerId].scrolls.size() >= 19 else 0.35)
	elif not notice.has("equipmentChoice"):
		_offer({"type":"acknowledgePveReward", "rewardId":id})


func _candidates(state: Dictionary, advance: bool) -> void:
	_pool.clear()
	var player: Dictionary = state.players[Game.State.landing_player_id(state)]
	var region := Map.region_for_position(state.map, player.position)
	var cost := 0 if player.stageProgress[region.id].bossKeyPurchased else Multi.Economy.boss_key_price(state.map, region.id, rules)
	var p: Dictionary = state.phase
	# 原策略只在接近满手时卖 N 牌，会无限囤积无法打出的虚弱。走正式出售流程。
	if p.kind == "shop" or Multi.Economy.can_use_shop(state, player):
		var impaired := []
		for card: Dictionary in player.scrolls:
			if rules.scrolls[card.kind].get("heldAttackPenalty", 0) > 0 and not card.get("temporary", false):
				impaired.append(card.instanceId)
		if not impaired.is_empty():
			_offer({"type":"sellScrolls", "instanceIds":impaired})
			return
	# 自动旅程也尝试回收会限制移动的装备，覆盖装备从穿戴到主动卸下的完整流程。
	if p.kind in ["shop", "forge"]:
		for item: Dictionary in player.equipment:
			if item.kind in ["heavyBulwark", "turtleShell", "houndstepBoots"]:
				_offer({"type":"sellEquipment", "equipmentId":item.instanceId, "accept":true}, 5)
	match p.kind:
		"awaitingRoll", "turnComplete": _map_turn(state, player, region, cost, advance)
		"springRoll": _offer({"type": "rollSpring"})
		"forge":
			_offer({"type": "leaveForge"})
			if not p.forge.has("receipt"):
				for item: Dictionary in player.equipment:
					var action := {"type": "forgeEquipment", "equipmentId": item.instanceId}
					var enhance_cost := Forge.enhance_price(item, rules)
					if enhance_cost > 0 and player.gold >= enhance_cost:
						_offer(action.merged({"operation": "enhance"}), 3)
					for card: Dictionary in player.scrolls:
						var price := Forge.inscription_price(item, card, rules)
						if price > 0 and player.gold >= price:
							_offer(action.merged({"operation": "inscribe", "scrollId": card.instanceId}), 4)
		"battle":
			# 自动旅程在过长的 PvE 中选择撤退。真实玩家从第一回合起就能撤退。
			if p.battle.round >= 100 and Selectors.can_retreat(p.battle):
				_offer({"type":"retreatPve"})
				return
			for side: String in ["a", "b"]:
				var id: String = p.battle.get(side + "PlayerId", "")
				if id.is_empty(): continue
				var timing := "beforeAttackRoll" if p.battle.attacker == side else "beforeDefenseRoll"
				for chosen: Array in _selections(Selectors.playable_scrolls(state.players[id], timing, p.battle, rules)):
					var weight := 10 + chosen.size() * 4 if p.battle.kind == "boss" else 2
					_offer({"type":"submitScrollChoice", "side":side, "instanceIds":chosen}, 6 if chosen.is_empty() else weight)
		"bossGateChoice":
			_offer({"type":"buyBossKey"}, 1000)
			_offer({"type":"chooseBossChallenge", "challenge":true}, 1000)
			_offer({"type":"chooseBossChallenge", "challenge":false}, 0.01)
		"encounterChoice":
			for id in p.choice.opponentIds: _offer({"type":"chooseEncounterOpponent", "opponentId":id})
		"encounterDecision":
			for side in ["a", "b"]:
				_offer({"type":"chooseEncounterIntent", "side":side, "intent":"greet"}, 100 if advance else 7)
				_offer({"type":"chooseEncounterIntent", "side":side, "intent":"battle"})
		"tradeOffer": _trade(state, p.trade)
		"pvpPenalty":
			var loser: Dictionary = state.players[p.penalty.loserId]
			for kind: String in ["scroll", "equipment"]:
				for item in (loser.scrolls if kind == "scroll" else loser.equipment):
					_offer({"type":"choosePvpPenalty", "choice":"resource", "resourceType":kind, "instanceId":item.instanceId})
			_offer({"type":"choosePvpPenalty", "choice":"gold"})
			_offer({"type":"choosePvpPenalty", "choice":"hp"})
		"equipmentChoice": _equipment(state, p.choice, {"type":"chooseEquipment"})
		"blessingChoice":
			_offer({"type":"chooseBlessing", "replace":false})
			for item in state.players[p.choice.winnerId].blessings:
				_offer({"type":"chooseBlessing", "replace":true, "replaceInstanceId":item.instanceId})
		"shop":
			if player.scrolls.size() >= int(rules.limits.scrollHand) - 2:
				var cheap := []
				for card: Dictionary in player.scrolls:
					if rules.scrolls[card.kind].rarity == "N":
						cheap.append(card.instanceId)
					if cheap.size() == 5: break
				if not cheap.is_empty():
					_offer({"type":"sellScrolls", "instanceIds":cheap}, 100)
			for entry in p.shop.offers:
				var weight := 75 if entry.stock.type == "statGrowth" else 12
				_offer({"type":"buyShopOffer", "offerId":entry.id}, 0.01 if entry.get("sold", false) else (weight if player.gold - entry.price >= cost else 0.1))
			_offer({"type":"leaveShop"}, 5)
		"casino":
			_offer({"type":"acknowledgeCasinoResult"})
			_offer({"type":"spinCasino"}, 5 if player.gold > cost + 100 and p.casino.spins < 2 else 0.05)
			_offer({"type":"leaveCasino"}, 2)
		"scrollTargetChoice":
			for id in p.choice.candidateIds: _offer({"type":"chooseScrollTarget", "targetId":id})
		"scrollDiscardChoice":
			for id in p.choice.candidateIds: _offer({"type":"chooseScrollDiscard", "instanceId":id})
		"handOverflow":
			var owner: Dictionary = state.players[p.choice.playerId]
			var candidates: Array = owner.scrolls + p.choice.cards
			var excess := candidates.size() - int(rules.limits.scrollHand)
			for cards: Array in [candidates.slice(0, excess), candidates.slice(-excess)]:
				_offer({"type":"chooseHandDiscard", "instanceIds":cards.map(func(card): return card.instanceId)})
		"mapEventScrollChoice":
			for id in p.choice.candidateIds: _offer({"type":"chooseMapEventScroll", "instanceId":id})
		"mapEventEquipmentChoice":
			_offer({"type":"chooseMapEventEquipment"})
			for id in p.choice.candidateIds: _offer({"type":"chooseMapEventEquipment", "instanceId":id})
		"mapEventTravelChoice":
			for accept in [false, true]: _offer({"type":"chooseMapEventTravel", "accept":accept})
		"mapEventHarmonyChoice":
			for option in ["attackToDefense", "defenseToAttack", "decline"]: _offer({"type":"chooseMapEventHarmony", "option":option})
		"statGrowthChoice":
			for option in ["attack", "defense", "maxHp"]: _offer({"type":"chooseStatGrowth", "option":option}, 12 if option == "attack" else 1)
		"pveReward": _pve_reward(state, p.notice)
		"treasureReward": _offer({"type":"acknowledgeTreasureReward"})
		"blessingReward": _offer({"type":"acknowledgeBlessingReward"})
		"mapEventNotice":
			if p.notice.has("lakeWeaponId"):
				for option: String in ["gold", "silver", "honest"]:
					_offer({"type":"chooseLakeGoddess", "option":option})
			elif p.notice.get("exchangePending", false):
				var ids := []
				_offer({"type":"exchangeEventScrolls", "instanceIds":[]})
				for card: Dictionary in player.scrolls:
					if card.get("temporary", false): continue
					ids.append(card.instanceId)
					_offer({"type":"exchangeEventScrolls", "instanceIds":ids.duplicate()})
					if ids.size() == rules.events.scrollCollector.exchangeLimit: break
			elif p.notice.get("checkPending", false):
				var checks: Dictionary = rules.events[p.notice.kind].checks
				for option: String in checks:
					if player.gold >= checks[option].get("price", 0):
						_offer({"type":"chooseMapEventCheck", "option":option})
			else:
				_offer({"type":"rollCoinRain" if p.notice.get("rollPending", false) else "acknowledgeMapEvent"})


## 选取可提交的下一手。本机窗口只能代当前席操作，联机可以先收到另一席的决定。
func choose(state: Dictionary, step: int, hotseat := false) -> Dictionary:
	for player in state.players.values():
		var id: String = state.map.tiles[player.position].region
		var stage: Dictionary = player.stageProgress[id]
		var progress := Multi.Stages.stage_index(state.map, id) * 100 + mini(stage.laps, 10) * 2 + int(stage.bossKeyPurchased)
		if progress > _frontier:
			_frontier = progress
			_last_progress = step
	_candidates(state, step >= 500 if hotseat else step - _last_progress > 400)
	var seats: Array = [Multi.current_actor(state)] if hotseat else state.turnOrder
	var options := []
	var total := 0.0
	for item in _pool:
		for seat in seats:
			if Multi.can_act(state, item.action, seat):
				options.append(item.merged({"seat":seat}))
				total += item.weight
	while not options.is_empty():
		# 金钱雨多了一次固定点击，保持其余自动决策的随机序列。
		var ticket := 0.0 if options[0].action.type == "rollCoinRain" else _random() * total
		var i := 0
		while i < options.size() - 1 and ticket >= options[i].weight:
			ticket -= options[i].weight
			i += 1
		var candidate: Dictionary = options.pop_at(i)
		total -= candidate.weight
		# 联机动作经过 JSON 解码，数值会变为浮点；本机保留原值。
		if not hotseat:
			candidate.action = JSON.parse_string(JSON.stringify(candidate.action))
		var next := Game.EngineRules.game_reducer(state, candidate.action, rules, 0)
		if not is_same(next, state):
			return {"seat":candidate.seat, "action":candidate.action, "next":next}
	return {}


static func digest(state: Dictionary, views: Dictionary) -> String:
	return JSON.stringify([state, views], "", true, true).sha256_text()
