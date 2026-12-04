extends "res://tests/run_local_rules.gd"

const Multi = preload("res://scripts/rules/multiplayer.gd")
const EngineRules = preload("res://scripts/rules/engine.gd")
const RulesData = preload("res://scripts/data/rules_data.gd")
const State = preload("res://scripts/rules/state.gd")
const BoardMap = preload("res://scripts/rules/map.gd")
const Movement = preload("res://scripts/rules/movement.gd")
const Result = preload("res://scripts/rules/action_result.gd")
const Handlers = preload("res://scripts/rules/handlers.gd")
const MapActions = preload("res://scripts/rules/map_actions.gd")
const Pve = preload("res://scripts/rules/pve.gd")
const BattleRound = preload("res://scripts/rules/battle_round.gd")
const Tiles = preload("res://scripts/rules/tiles.gd")
const Stages = preload("res://scripts/rules/stages.gd")
var checks := 0
var grants := 0
var view_count := 0
var inputs := 0


func _run() -> void:
	var directory := ""
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--fixtures="):
			directory = arg.trim_prefix("--fixtures=")
	var anchors = _read(directory, "anchors.json")
	var authority = _read(directory, "authority.json")
	var prefixes = _read(directory, "prefixes.json")
	var restart = _read(directory, "restart.json")
	var movement = _read(directory, "movement.json")
	var started := Time.get_ticks_msec()
	if anchors is not Array or anchors.size() != 7 or authority is not Dictionary or prefixes is not Array or restart is not Dictionary or movement is not Dictionary:
		failure = "Missing M1 fixture set; see WO10 M1 reproduction commands"
	else:
		for repetition in 2:
			checks = 0
			grants = 0
			view_count = 0
			inputs = 0
			for scenario: Dictionary in anchors:
				_replay(scenario)
				if not failure.is_empty(): break
			if failure.is_empty(): _authority(authority)
			if failure.is_empty(): _prefixes(prefixes)
			if failure.is_empty(): _restart(restart)
			if failure.is_empty(): _movement(movement)
			if failure.is_empty(): _handlers_and_rollback(prefixes)
			if failure.is_empty(): _affixes(prefixes)
			if failure.is_empty(): _enemy_skills()
			if not failure.is_empty(): break
			print("M1 pass %d: 7 anchors, %d witnesses, %d authorization checks (%d allowed), %d seat views, %d prefixes, %d inputs" %
				[repetition+1,authority.cases.size(),checks,grants,view_count,prefixes.size(),inputs])
	await process_frame
	await process_frame
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	OS.remove_logger(errors)
	var passed := failure.is_empty() and errors.count == 0 and orphans == 0
	print("M1 fast %s: %s; %d ms, %d runtime errors, %d orphan nodes" %
		["PASS" if passed else "FAIL",failure,Time.get_ticks_msec()-started,errors.count,orphans])
	quit(0 if passed else 1)


func _read(dir: String, file: String) -> Variant:
	var path := dir.path_join(file)
	return JSON.parse_string(FileAccess.get_file_as_string(path)) if FileAccess.file_exists(path) else null


func _authority(fixtures: Dictionary) -> void:
	var data := RulesData.load_rules()
	var phases := {}
	if Diff.digest(fixtures.codec) != fixtures.codecHash:
		failure = "TS/Godot canonical JSON differs on fractional numbers or escaped strings"
		return
	for sample: Dictionary in fixtures.cases:
		var state: Dictionary = sample.state
		var location := "%s seed %d seats %d accepted %d" % [sample.label,sample.origin.seed,sample.origin.count,sample.origin.step]
		phases[state.phase.kind] = true
		failure = Diff.difference(sample.actor, Multi.current_actor(state), location + ".currentActor")
		if not failure.is_empty(): return
		for seat: String in sample.seats:
			for i in fixtures.probes.size():
				var action: Dictionary = fixtures.probes[i]
				var allowed := Multi.can_act(state, action, seat)
				checks += 1
				grants += int(allowed)
				if allowed != sample.results[seat][i]:
					failure = "%s seat %s canAct(%s) expected %s, got %s" % [location,seat,JSON.stringify(action),sample.results[seat][i],allowed]
					return
			failure = Diff.compare(sample.views[seat], Multi.view_for(state, seat, data), location + ".views." + seat)
			if not failure.is_empty(): return
			view_count += 1
	if phases.size() != 25:
		failure = "M1 expected 25 observed phases, got %d" % phases.size()


func _restart(sample: Dictionary) -> void:
	var data := RulesData.load_rules()
	var state := EngineRules.game_reducer(sample.state, sample.action, data, sample.clockSeed)
	var observation := {"actor":Multi.current_actor(state), "state":state, "views":{}}
	for seat: String in sample.initial.seats:
		observation.views[seat] = Multi.view_for(state, seat, data)
	failure = Diff.compare(sample.expected, observation, "directed restart " + JSON.stringify(sample.origin))
	if not failure.is_empty(): return
	var initial: Dictionary = sample.initial
	var game := Game.new(initial.seed, initial.playerNames, initial.seats)
	var host := Host.new(game)
	for seat: String in initial.seats:
		host.bind_peer(seat, seat)
	for i in sample.prelude.size():
		var input: Dictionary = sample.prelude[i]
		if not host.submit(input.seat, str(i), input.action):
			failure = "rejected real prelude to midgame restart at " + str(i)
			return
	var seeded := {"type":"restart", "seed":sample.clockSeed}
	if host.submit(initial.seats[1], "restart", seeded):
		failure = "a non-host peer restarted the game"
		return
	if not host.submit(initial.seats[0], "restart", seeded) or not host.submit(initial.seats[0], "restart", seeded):
		failure = "host restart or retry was rejected"
		return
	failure = Diff.compare(sample.expected.state, game.snapshot(), "host restart and retry")


func _prefixes(fixtures: Array) -> void:
	for fixture: Dictionary in fixtures:
		var initial: Dictionary = fixture.initial
		var game := Game.new(initial.seed,initial.playerNames,initial.seats)
		for i in fixture.steps.size():
			var step: Dictionary = fixture.steps[i]
			var location := "seed %d seats %d input %d %s" % [initial.seed,initial.seats.size(),i,JSON.stringify(step.input)]
			if step.input != null:
				var request: Dictionary = step.input
				var authorized := Multi.can_act(game.snapshot(), request.action, request.seat)
				var accepted := game.submit(request.seat, request.action)
				if accepted != request.accepted or authorized != request.authorized:
					failure = location + " expected/actual authorization or acceptance differs: " + str([authorized,accepted])
					return
				inputs += 1
			var obs := {"actor":game.current_actor(), "state":game.snapshot(), "views":{}}
			for seat: String in initial.seats:
				obs.views[seat] = game.view_for(seat)
			failure = Diff.compare(step.expected, obs, location, step.sha256)
			if not failure.is_empty(): return


func _movement(sample: Dictionary) -> void:
	var data := RulesData.load_rules()
	for expected: Dictionary in sample.landings:
		var draft := State.clone_game_state(sample.state)
		var player: Dictionary = draft.players[draft.activePlayerId]
		var region := BoardMap.region_for_position(draft.map, player.position)
		var result := Movement.land_directly_at(draft, player, region, expected.position, data)
		failure = Diff.compare(expected, {"position": expected.position, "landing": result, "state": draft}, "seed 175 direct landing")
		if not failure.is_empty(): return
	var next := State.clone_game_state(sample.state)
	next.lastEvents = []
	if not is_same(Result.settle_action_result(next, sample.state, false, data), sample.state):
		failure = "rejected ActionResult replaced the original state"
		return
	var settled := Result.settle_action_result(next, sample.state, sample.debt, data)
	failure = Diff.compare(sample.settled, settled, "seed 175 deferred tile")


func _handlers_and_rollback(prefixes: Array) -> void:
	var data := RulesData.load_rules()
	var registry := Handlers.Registry.new()
	var condition := "scrolls.headhuntOrder.usableAgainst"
	var false_condition := func() -> bool: return false
	var registered := registry.register_handler(condition, false_condition, data)
	if not registered.ok or registry.dispatch(condition, [], data) != {"ok": true, "value": false}:
		failure = "A registered condition returning false was rejected"
		return
	var missing := "events.campfire.effects.0.narration"
	for id: String in ["unknown.test.hook", missing]:
		var result := registry.dispatch(id, [], data)
		var reason := "Unimplemented handler: " if id == missing else "Unknown handler: "
		if result != {"ok": false, "reason": reason + id, "handlerId": id}:
			failure = "Incorrect handler diagnostic for " + id
			return

	for fixture: Dictionary in prefixes:
		if fixture.initial.seed != 108 or fixture.initial.seats.size() != 2:
			continue
		for i in range(1, fixture.steps.size()):
			var step: Dictionary = fixture.steps[i]
			if step.input.accepted and step.input.action.type == "rollMovement":
				_check_rejected_roll(fixture.steps[i - 1].expected, step, data, missing)
				return
	failure = "Missing seed 108 two-seat TS movement baseline"


func _check_rejected_roll(before: Dictionary, step: Dictionary, data: Dictionary, missing: String) -> void:
	var state: Dictionary = before.state.duplicate(true)
	var action: Dictionary = step.input.action
	# The real prefix encounters a slime. Only the rejection probe attaches an unported hook.
	var probe := data.duplicate(true)
	probe.enemies.slime.effects = {"beforeDamage": {"handler": missing}}
	var draft := state.duplicate(true)
	draft.lastEvents = []
	if MapActions.roll_movement(draft, probe) or draft.rngSeed == state.rngSeed or draft.nextEventId <= state.nextEventId or draft.lastEvents.is_empty():
		failure = "Rollback witness must consume RNG and emit events before rejection"
		return
	var rejection := {}
	var rejected := EngineRules.game_reducer(state, action, probe, 0, rejection)
	if not is_same(rejected, state) or rejection.get("handlerId") != missing or not str(rejection.get("reason")).contains(missing):
		failure = "Reducer lost the original state or the rejected handler ID: " + str(rejection)
		return
	failure = Diff.compare(before, _observe_state(state, data), "handler rollback against TS")
	if not failure.is_empty(): return
	var accepted := EngineRules.game_reducer(state, action, data, 0, rejection)
	if is_same(accepted, state) or not rejection.is_empty():
		failure = "A legal retry inherited the previous rejection"
		return
	failure = Diff.compare(step.expected, _observe_state(accepted, data), "TS movement after handler rejection", step.sha256)


func _observe_state(state: Dictionary, data: Dictionary) -> Dictionary:
	var views := {}
	for seat: String in state.players:
		views[seat] = Multi.view_for(state, seat, data)
	return {"state": state, "actor": Multi.current_actor(state), "views": views}


func _affixes(prefixes: Array) -> void:
	var before: Dictionary = {}
	for fixture: Dictionary in prefixes:
		if fixture.initial.seed == 108 and fixture.initial.seats.size() == 2 and fixture.steps.size() > 14:
			before = fixture.steps[14].expected.state
			break
	if before.is_empty():
		failure = "Missing seed 108 two-seat TS state before input 15"
		return
	var data := RulesData.load_rules()
	var blessed := State.clone_game_state(before)
	var player: Dictionary = blessed.players[blessed.activePlayerId]
	player.blessings.append({"kind": "dragonScale", "instanceId": "blessing-1"})
	var action := {"type": "rollMovement"}
	if EngineRules.game_reducer(blessed, action, data, 0).phase.kind != "battle":
		failure = "A modifier-only blessing blocked the affix encounter"
		return
	player.blessings.append({"kind": "favoredByFate", "instanceId": "blessing-2"})
	var snapshot := blessed.duplicate(true)
	var rejection := {}
	var rejected := EngineRules.game_reducer(blessed, action, data, 0, rejection)
	if not is_same(rejected, blessed) or rejection != Handlers.Registry.rejection("Unsupported player blessing"):
		failure = "Expected player blessing rejection, got " + str(rejection)
		return
	failure = Diff.difference(snapshot, rejected, "player blessing encounter rollback")
	if not failure.is_empty(): return
	var directed := data.duplicate(true)
	for id: String in ["agile", "frenzied", "ironclad", "honed", "vigorous", "venomous", "cornered"]:
		# Input 15 draws agile naturally. For the other witnesses change only the affix pool.
		directed.pools.affixes = [id]
		var rules := data if id == "agile" else directed
		var started := EngineRules.game_reducer(before, {"type": "rollMovement"}, rules, 0)
		if started.phase.kind != "battle" or started.phase.battle.get("enemyAffix") != id or started.phase.battle.enemyId != "slime":
			failure = "Seed 108 input 15 failed to start the " + id + " slime battle"
			return
		var battle: Dictionary = started.phase.battle
		var stats := {"name": str(data.affixes[id].name) + str(data.enemies.slime.name),
			"maxHp": int(data.enemies.slime.maxHp) + 2 + (5 if id == "vigorous" else 0),
			"attack": int(data.enemies.slime.attack) + (2 if id == "frenzied" else 0),
			"defense": int(data.enemies.slime.defense) + (2 if id == "ironclad" else 0)}
		var start_events: Array = started.lastEvents.filter(func(e: Dictionary) -> bool: return e.type == "battleStarted")
		var view := Multi.view_for(started, battle.aPlayerId, rules)
		if start_events.size() != 1 or start_events[0].get("enemyAffix") != id or battle.hpB != stats.maxHp:
			failure = id + " battleStarted or starting HP differs"
			return
		failure = Diff.compare(stats, view.battleEnemy, id + " enemy stats")
		if not failure.is_empty(): return
		_affix_round(started, rules, id, stats, "a", stats.maxHp)
		if not failure.is_empty(): return
		_affix_round(started, rules, id, stats, "b", stats.maxHp)
		if not failure.is_empty(): return
		if id == "venomous":
			# A defensive bonusDamage would be discarded by damage settlement. Inspect it directly too.
			var hook: String = data.affixes.venomous.effects.afterRoll.handler
			for die_kind: String in ["attack", "defense"]:
				var modifiers := {"bonusDamage": 2}
				var messages: Array = []
				var add_log := func(line: String) -> void: messages.append(line)
				var context := {"dieKind": die_kind, "modifiers": modifiers, "addBattleLog": add_log}
				var result := Handlers.registry.dispatch(hook, [context, data.handlers[hook].parameters], data)
				if not result.ok or modifiers.bonusDamage != (3 if die_kind == "attack" else 2) or messages.size() != int(die_kind == "attack"):
					failure = "Venomous bonusDamage delta differs on " + die_kind
					return
		if id == "cornered":
			var half := floori(float(stats.maxHp) / 2.0)
			_affix_round(started, rules, id, stats, "b", half)
			if not failure.is_empty(): return
			_affix_round(started, rules, id, stats, "b", half - 1)
			if not failure.is_empty(): return


func _affix_round(started: Dictionary, data: Dictionary, id: String, stats: Dictionary, attacker: String, hp: int) -> void:
	var state := State.clone_game_state(started)
	var battle: Dictionary = state.phase.battle
	battle.attacker = attacker
	battle.hpB = hp
	var player: Dictionary = state.players[battle.aPlayerId]
	player.baseAttack = 0 # Keep the defender alive so its post-round log is observable.
	if id == "venomous":
		player.baseDefense = 20 # An enemy attack must still deal exactly one poison damage.
	var next := EngineRules.game_reducer(state, {"type": "submitScrollChoice", "side": "a"}, data, 0)
	var label := "%s attacker=%s hp=%d" % [id, attacker, hp]
	var events: Array = next.lastEvents
	if next.phase.kind != "battle" or events.map(func(e: Dictionary) -> String: return e.type) != [
		"attackRolled", "defenseRolled", "battleDamage", "battleRoundAdvanced"]:
		failure = label + " round event order differs"
		return
	var attack: Dictionary = events[0]
	var defense: Dictionary = events[1]
	var damage: Dictionary = events[2]
	var enemy_attacks := attacker == "b"
	var enemy_roll := attack if enemy_attacks else defense
	var sides_bonus := 2 if (id == "honed" and enemy_attacks) or (id == "agile" and not enemy_attacks) else 0
	var cornered := id == "cornered" and enemy_attacks and hp * 2 < int(stats.maxHp)
	var poisoned := id == "venomous" and enemy_attacks
	var amount := maxi(0, int(attack.total) - int(defense.total)) + int(poisoned)
	var target_hp: int = battle.hpA if enemy_attacks else hp
	var actual_hp: int = next.phase.battle.hpA if enemy_attacks else next.phase.battle.hpB
	var log_lines: Array = next.phase.battle.log
	if enemy_roll.side != "b" or enemy_roll.base != stats["attack" if enemy_attacks else "defense"] or enemy_roll.sides != data.limits.baseDie + sides_bonus:
		failure = label + " enemy base stat or die sides differ"
		return
	if attack.flatBonus != (3 if cornered else 0) or defense.flatBonus != 0 or attack.total != attack.base + attack.die + attack.flatBonus or defense.total != defense.base + defense.die:
		failure = label + " roll bonus or total differs"
		return
	if damage.amount != amount or damage.hpBefore != target_hp or damage.hpAfter != target_hp - amount or actual_hp != damage.hpAfter:
		failure = label + " damage event or resulting HP differs"
		return
	if log_lines.has("毒液渗入伤口，额外造成 1 点伤害。") != poisoned or log_lines.has("负伤的野兽发起反扑，本次攻击 +3。") != cornered:
		failure = label + " affix battle log differs"


func _enemy_skills() -> void:
	var data := RulesData.load_rules()
	var initial := State.create_initial_game(108, {}, ["player1", "player2"], data)
	_elite_victory(initial, data)
	if not failure.is_empty(): return
	_boss_victory_rollback(initial, data)
	if not failure.is_empty(): return

	for id: String in ["bioSlug", "obsidianSentinel"]:
		var limit := 3 if id == "bioSlug" else 5
		var cap_log := "生化蛞蝓的凝胶质吸收了冲击，本次伤害被压到 3 点。" if id == "bioSlug" else "黑曜躯壳化解冲击，本次伤害被压到 5 点。"
		for incoming: int in [limit - 1, limit, limit + 1]:
			var setup := {"attacker": "a", "playerAttack": int(data.enemies[id].defense) + incoming}
			var dealt := mini(incoming, limit)
			_skill_case(initial, data, id, setup, {"damage": [dealt], "hpB": int(data.enemies[id].maxHp) - dealt}, cap_log, incoming > limit)
			if not failure.is_empty(): return

	for id: String in ["banditChief", "mireHexer", "mistSpider", "thunderRoc"]:
		var bonus := 1 if id == "mistSpider" else 2
		_skill_case(initial, data, id, {"previous": 1, "attackFace": 6}, {"bonusDamage": [bonus]})
		_skill_case(initial, data, id, {"previous": 1, "attackFace": 5}, {"bonusDamage": [0]})
		_skill_case(initial, data, id, {"attacker": "a", "defenseFace": 6}, {"bonusDamage": [0]})
		if not failure.is_empty(): return
	_skill_case(initial, data, "banditChief", {"attackFace": 6}, {"attacks": 2, "performed": 2, "bonusDamage": [2, 2],
		"events": ["attackRolled", "defenseRolled", "battleDamage", "attackRolled", "defenseRolled", "battleDamage", "battleRoundAdvanced"]},
		"山匪头目动作如潮，开场这一击连挥两次。")
	_skill_case(initial, data, "banditChief", {"previous": 1}, {"attacks": 1, "performed": 2},
		"山匪头目动作如潮，开场这一击连挥两次。", false)
	_skill_case(initial, data, "ragingBear", {"scrolls": 3}, {"attackFlat": 3})
	_skill_case(initial, data, "ragingBear", {"scrolls": 0}, {"attackFlat": 0})
	_skill_case(initial, data, "ragingBear", {"attacker": "a", "scrolls": 3}, {"defenseFlat": 0})
	_skill_case(initial, data, "razorbackAlpha", {"hpB": 18}, {"attackFlat": 2})
	_skill_case(initial, data, "razorbackAlpha", {"hpB": 17}, {"attackFlat": 0})
	_skill_case(initial, data, "frostWraith", {"attacker": "a", "hpB": 11}, {"defenseFlat": 2})
	_skill_case(initial, data, "frostWraith", {"attacker": "a", "hpB": 12}, {"defenseFlat": 0})
	_skill_case(initial, data, "watcherWyvern", {"hpB": 14}, {"attackFlat": 2})
	_skill_case(initial, data, "watcherWyvern", {"hpB": 15}, {"attackFlat": 0})
	_skill_case(initial, data, "frostFang", {"hpB": 21, "followUp": true},
		{"attackFlat": 2, "penalty": 2, "nextFlat": -2, "nextPenalty": 0})
	_skill_case(initial, data, "frostFang", {"hpB": 20, "playerDefense": 40}, {"attackFlat": 0, "damage": [0], "penalty": 0})
	_skill_case(initial, data, "uncannyFlesh", {"previous": 1}, {"performed": 2, "hpB": 100, "winner": ""})
	_skill_case(initial, data, "uncannyFlesh", {"previous": 2}, {"performed": 3, "hpB": 0, "winner": "a", "damage": [1, 100]},
		"诡异肉块在第三次攻击后彻底崩解，生命归零。")
	_skill_case(initial, data, "uncannyFlesh", {"previous": 3}, {"performed": 4, "hpB": 100, "winner": ""})
	_skill_case(initial, data, "dragon", {"hpB": 70}, {"attackFlat": 0, "attackSides": 6, "damage": [6]})
	_skill_case(initial, data, "dragon", {"hpB": 69}, {"attackFlat": 2, "attackSides": 8, "damage": [8]})
	_skill_case(initial, data, "dragon", {"hpB": 40}, {"attackFlat": 2, "attackSides": 8, "damage": [8]})
	_skill_case(initial, data, "dragon", {"hpB": 39}, {"attackFlat": 4, "attackSides": 8, "damage": [8, 10]})
	_skill_case(initial, data, "dragon", {"hpB": 70, "attacker": "a"}, {"defenseFlat": 0, "defenseSides": 8})
	_skill_case(initial, data, "dragon", {"hpB": 69, "attacker": "a"}, {"defenseFlat": -2, "defenseSides": 6})
	_skill_case(initial, data, "dragon", {"hpB": 39, "hpA": 8},
		{"events": ["battleDamage"], "damage": [8], "hpA": 0, "winner": "b", "rngAdvanced": false},
		"峰顶巨龙发动真·巨龙打击，%s受到 8 点伤害。" % initial.players[initial.activePlayerId].name)


## Fix both dice via the production roll modifiers. All hooks, counters, damage and logs run normally.
func _skill_case(initial: Dictionary, data: Dictionary, id: String, setup: Dictionary, expected: Dictionary,
		log_line: String = "", logged: bool = true) -> void:
	if not failure.is_empty(): return
	var state := State.clone_game_state(initial)
	var player: Dictionary = state.players[state.activePlayerId]
	player.maxHp = 100
	player.hp = setup.get("hpA", 100)
	player.baseAttack = setup.get("playerAttack", 0)
	player.baseDefense = setup.get("playerDefense", 2)
	var kind := "boss" if data.enemies[id].tier == "boss" else "pve"
	var label := id + " " + JSON.stringify(setup)
	if not Pve.start_battle(state, player, kind, id, data):
		failure = label + " start rejected"
		return
	var battle: Dictionary = state.phase.battle
	battle.attacker = setup.get("attacker", "b")
	battle.hpB = setup.get("hpB", battle.hpB)
	battle.enemyAttacksPerformed = setup.get("previous", 0)
	battle.scrollsUsedA = setup.get("scrolls", 0)
	state.lastEvents = []
	var cursor: int = state.rngSeed
	var combat := BattleRound.new(state, data)
	if not combat.resolve({"fixedRollDice": 1, "fixedRollValue": setup.get("attackFace", 1)},
			{"fixedRollDice": 1, "fixedRollValue": setup.get("defenseFace", 1)}):
		failure = label + " settlement rejected"
		return
	var attacks: Array = state.lastEvents.filter(func(e: Dictionary) -> bool: return e.type == "attackRolled")
	var defenses: Array = state.lastEvents.filter(func(e: Dictionary) -> bool: return e.type == "defenseRolled")
	var hits: Array = state.lastEvents.filter(func(e: Dictionary) -> bool: return e.type == "battleDamage")
	var actual := {"attacks": attacks.size(), "performed": battle.enemyAttacksPerformed, "winner": combat.winner,
		"hpA": battle.hpA, "hpB": battle.hpB, "penalty": battle.nextPlayerAttackPenalty, "rngAdvanced": state.rngSeed != cursor,
		"damage": hits.map(func(e: Dictionary) -> int: return e.amount),
		"events": state.lastEvents.map(func(e: Dictionary) -> String: return e.type)}
	if not attacks.is_empty() and not defenses.is_empty():
		actual.merge({"attackFlat": attacks[0].flatBonus, "attackSides": attacks[0].sides,
			"defenseFlat": defenses[0].flatBonus, "defenseSides": defenses[0].sides})
	if expected.has("bonusDamage"):
		if hits.size() != attacks.size() or defenses.size() != attacks.size():
			failure = label + " missing opposed rolls or damage"
			return
		var bonuses := []
		for i in attacks.size():
			bonuses.append(int(hits[i].amount) - maxi(0, int(attacks[i].total) - int(defenses[i].total)))
		actual.bonusDamage = bonuses
	if not log_line.is_empty() and battle.log.has(log_line) != logged:
		failure = label + " unexpected battle log for " + log_line
		return
	if setup.get("followUp", false):
		var next := EngineRules.game_reducer(state, {"type": "submitScrollChoice", "side": "a"}, data, 0)
		if is_same(next, state) or next.phase.kind != "battle" or next.lastEvents[0].type != "attackRolled" or next.lastEvents[0].side != "a":
			failure = label + " next player attack missing"
			return
		actual.nextFlat = next.lastEvents[0].flatBonus
		actual.nextPenalty = next.phase.battle.nextPlayerAttackPenalty
		if not next.phase.battle.log.has("霜冻侵蚀武器，本次攻击 -2。"):
			failure = label + " next-attack penalty log missing"
			return
	for key: String in expected:
		failure = Diff.compare(expected[key], actual.get(key), label + "." + key)
		if not failure.is_empty(): return


func _elite_victory(initial: Dictionary, data: Dictionary) -> void:
	# The stock foothill gate requires laps. Add a one-victory requirement to
	# exercise the unlock transition, and pin the pool to a hook-free reward.
	var state := initial.duplicate(true)
	var rules := data.duplicate(true)
	var region: Dictionary = state.map.regions[0]
	region.requirements = [{"type": "eliteVictories", "target": 1}]
	rules.pools.regions[region.id].elite = [["razorbackAlpha", 1]]
	rules.pools.affixChance = 1.0
	rules.pools.equipment = ["travelerBoots"]
	var player: Dictionary = state.players[state.activePlayerId]
	var landing: Dictionary = {}
	for tile: Dictionary in state.map.tiles:
		if tile.region == region.id and tile.type == "elite":
			landing = tile
			break
	if landing.is_empty() or Stages.stage_boss_unlocked(player, region):
		failure = "Elite witness needs a real elite tile and a locked gate"
		return
	player.position = landing.id
	player.baseAttack = 100
	state.lastEvents = []
	if not Tiles.resolve_tile(state, landing, false, rules) or state.phase.kind != "battle":
		failure = "Elite tile did not start a battle"
		return
	var battle: Dictionary = state.phase.battle
	var started: Dictionary = state.lastEvents[0]
	if battle.kind != "pve" or battle.enemyId != "razorbackAlpha" or battle.has("enemyAffix") or battle.stageId != region.id or battle.tileIndex != landing.id or started.type != "battleStarted" or started.enemyId != battle.enemyId or started.has("enemyAffix"):
		failure = "Elite encounter did not use the elite pool and tile context"
		return
	battle.attacker = "a"
	var next := EngineRules.game_reducer(state, {"type": "submitScrollChoice", "side": "a"}, rules, 0)
	if next.phase.kind != "pveReward" or not next.phase.notice.elite:
		failure = "Elite victory did not enter the elite reward phase"
		return
	var winner: Dictionary = next.players[player.id]
	if winner.stageProgress[region.id].eliteVictories != player.stageProgress[region.id].eliteVictories + 1 or not Stages.stage_boss_unlocked(winner, region):
		failure = "Elite victory did not advance stage progress and unlock the gate"
		return
	var unlock := "%s已满足%s的首领挑战条件！" % [player.name, region.name]
	var expected_types := ["attackRolled", "defenseRolled", "battleDamage", "battleEnded",
		"narration", "scrollGranted", "equipmentGranted", "goldChanged", "goldChanged", "narration"]
	var events: Array = next.lastEvents
	failure = Diff.compare(expected_types, events.map(func(event: Dictionary) -> String: return event.type), "Elite victory event order")
	if not failure.is_empty(): return
	var base_gold: int = rules.economy.pveGold
	var bonus_gold: int = rules.economy.eliteBonusGold
	if events[4].text != unlock or next.history[1].text != unlock or next.phase.notice.revealAfterEventId != events[4].id:
		failure = "Elite gate unlock narration or reward reveal event differs"
		return
	if winner.scrolls.back().instanceId != events[5].instanceId or winner.equipment.back().instanceId != events[6].instanceId or events[6].kind != "travelerBoots":
		failure = "Elite reward events do not match the scroll and equipment granted"
		return
	if events[7].to - events[7].from != base_gold or events[8].to - events[8].from != bonus_gold or winner.gold != player.gold + base_gold + bonus_gold:
		failure = "Elite victory base gold and bonus gold differ"
		return
	var reward_types := ["equipment", "gold", "scroll", "gold"]
	failure = Diff.compare(reward_types, next.phase.notice.rewards.map(func(item: Dictionary) -> String: return item.resourceType), "Elite reward notice")


func _boss_victory_rollback(initial: Dictionary, data: Dictionary) -> void:
	for index: int in [0, initial.map.regions.size() - 1]:
		var state := State.clone_game_state(initial)
		var region: Dictionary = state.map.regions[index]
		var player: Dictionary = state.players[state.activePlayerId]
		player.position = region.gateIndex
		player.baseAttack = 100
		if not Pve.start_battle(state, player, "boss", region.bossEnemyId, data, {"stageId": region.id}):
			failure = "Boss rollback witness failed to start " + str(region.bossEnemyId)
			return
		state.phase.battle.attacker = "a"
		var before := Diff.digest(_observe_state(state, data))
		var rejection := {}
		var next := EngineRules.game_reducer(state, {"type": "submitScrollChoice", "side": "a"}, data, 0, rejection)
		var boundary := "statGrowth" if index == 0 else "gameOver"
		if not is_same(next, state) or rejection.get("reason") != "Unsupported boss victory: " + boundary or Diff.digest(_observe_state(next, data)) != before:
			failure = "Boss victory did not fully roll back at " + boundary
			return
