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
const MapEvents = preload("res://scripts/rules/map_events.gd")
const Pve = preload("res://scripts/rules/pve.gd")
const BattleRound = preload("res://scripts/rules/battle_round.gd")
const Tiles = preload("res://scripts/rules/tiles.gd")
const Trading = preload("res://scripts/rules/trading.gd")
const Stages = preload("res://scripts/rules/stages.gd")
const Selectors = preload("res://scripts/rules/selectors.gd")
var checks := 0
var grants := 0
var view_count := 0
var inputs := 0
var accepted_actions := {}
var played_map_scrolls := {}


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
	var boss_fixtures = _read(directory, "bosses.json")
	var reward_fixtures = _read(directory, "rewards.json")
	var commerce_fixtures = _read(directory, "commerce.json")
	var event_fixtures = _read(directory, "map-events.json")
	var pvp_fixtures = _read(directory, "pvp.json")
	var trade_fixtures = _read(directory, "trading.json")
	var scroll_fixtures = _read(directory, "map-scrolls.json")
	var started := Time.get_ticks_msec()
	if anchors is not Array or anchors.size() != 7 or authority is not Dictionary or prefixes is not Array or restart is not Dictionary or movement is not Dictionary:
		failure = "Missing M1 fixture set; see WO10 M1 reproduction commands"
	else:
		for repetition in 2:
			checks = 0
			grants = 0
			view_count = 0
			inputs = 0
			accepted_actions.clear()
			played_map_scrolls.clear()
			for scenario: Dictionary in anchors:
				_replay(scenario)
				if not failure.is_empty(): break
			if failure.is_empty(): _authority(authority)
			if failure.is_empty(): _prefixes(prefixes)
			if failure.is_empty(): _restart(restart)
			if failure.is_empty(): _movement(movement)
			if failure.is_empty(): _handlers_and_rollback(prefixes)
			if failure.is_empty(): _affixes(anchors)
			if failure.is_empty(): _enemy_skills()
			if failure.is_empty(): _combat_scrolls()
			if failure.is_empty(): _equipment_and_combat_blessings()
			if failure.is_empty(): _directed_sequences(reward_fixtures)
			if failure.is_empty(): _unsupported_reward_resume(reward_fixtures)
			if failure.is_empty(): _invalid_growth()
			if failure.is_empty(): _directed_sequences(boss_fixtures)
			if failure.is_empty(): _boss_restart_at_host(boss_fixtures)
			if failure.is_empty(): _directed_sequences(commerce_fixtures)
			if failure.is_empty(): _map_event_sequences(event_fixtures)
			if failure.is_empty(): _map_event_rollback(event_fixtures.sequences)
			if failure.is_empty(): _directed_sequences(pvp_fixtures)
			if failure.is_empty(): _sequences_at_host(pvp_fixtures, "PvP")
			if failure.is_empty(): _directed_sequences(trade_fixtures)
			if failure.is_empty(): _sequences_at_host(trade_fixtures, "trade")
			if failure.is_empty(): _directed_sequences(scroll_fixtures)
			if failure.is_empty(): _sequences_at_host(scroll_fixtures, "map scroll")
			if failure.is_empty(): _map_scroll_hook_rollback(scroll_fixtures)
			if failure.is_empty(): _check_rule_coverage(authority.probes)
			if not failure.is_empty(): break
			print("WO10 M3 pass %d: %d shop and casino, %d encounter and PvP, %d trade, %d map scroll sequences matched TS state and all seat views" %
				[repetition + 1, commerce_fixtures.size(), pvp_fixtures.size(), trade_fixtures.size(), scroll_fixtures.size()])
			print("M2b pass %d: %d reward sequences, %d gate and boss sequences matched TS state and seat views" %
				[repetition + 1, reward_fixtures.size(), boss_fixtures.size()])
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
	var missing := "test.unbound.beforeDamage"
	var probe := data.duplicate(true)
	probe.handlers[missing] = {}
	probe.enemies.slime.effects = {"beforeDamage": {"handler": missing}}
	for id: String in ["unknown.test.hook", missing]:
		var result := registry.dispatch(id, [], probe)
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
				_check_rejected_roll(fixture.steps[i - 1].expected, step.input.action, step.expected, data, probe, missing)
				return
	failure = "Missing seed 108 two-seat TS movement baseline"


func _check_rejected_roll(before: Dictionary, action: Dictionary, expected: Dictionary, data: Dictionary, probe: Dictionary, missing: String) -> void:
	var state: Dictionary = before.state.duplicate(true)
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
	failure = Diff.compare(expected, _observe_state(accepted, data), "TS movement after handler rejection")


func _map_event_sequences(fixtures: Variant) -> void:
	if fixtures is not Dictionary or fixtures.get("effects", []).is_empty():
		failure = "Missing map event fixtures"
		return
	var data := RulesData.load_rules()
	var original := Handlers.registry
	var traced := Handlers.Registry.new()
	var seen := {}
	var narrations := []
	for id: String in data.handlers:
		var binding := original.lookup(id, data)
		if not binding.ok:
			failure = "Missing declared handler: " + id
			return
		if id.begins_with("events."):
			narrations.append(id)
			traced.register_handler(id, _record_narration.bind(id, binding.callback, seen), data)
	Handlers.registry = traced
	_directed_sequences(fixtures.get("sequences"))
	Handlers.registry = original
	if not failure.is_empty(): return
	for id: String in narrations:
		if not seen.has(id):
			failure = "No TS-matched event sequence invoked " + id
			return
	for sample: Dictionary in fixtures.effects:
		var state := State.clone_game_state(sample.initial)
		var effect: Dictionary = sample.declaration.merged({"narration": data.events[sample.kind].effects[0].narration})
		var source := {"eventKind": sample.kind, "effectIndex": 0}
		var player: Dictionary = state.players[state.activePlayerId]
		var result: Variant = MapEvents.new(state, data).apply_map_event_effect(player, effect, source)
		if result != sample.result or state.has("_ruleRejection"):
			failure = "Unexpected map event effect result: " + str(sample.declaration)
			return
		failure = Diff.compare(sample.expected, _observe_state(state, data), "event effect " + str(sample.declaration))
		if not failure.is_empty(): return
	print("WO10 map events: %d TS sequences, %d effect variants, %d narration handlers invoked, %d declared handlers bound" %
		[fixtures.sequences.size(), fixtures.effects.size(), seen.size(), data.handlers.size()])


func _record_narration(context: Dictionary, id: String, callback: Callable, seen: Dictionary) -> String:
	seen[id] = true
	return callback.call(context)


func _map_event_rollback(fixtures: Array) -> void:
	var data := RulesData.load_rules()
	for fixture: Dictionary in fixtures:
		var first: Dictionary = fixture.steps[0]
		var after: Dictionary = first.expected.state
		if after.phase.kind == "mapEventNotice" and after.phase.notice.kind == "campfire":
			var missing := "test.unbound.eventNarration"
			var probe := data.duplicate(true)
			probe.handlers[missing] = {}
			probe.events.campfire.effects[0].narration = {"handler": missing}
			_check_rejected_roll(_observe_state(fixture.initial, data), first.action, first.expected, data, probe, missing)
			return
	failure = "Missing campfire narration rollback witness"


func _directed_sequences(fixtures: Variant) -> void:
	if fixtures is not Array or fixtures.is_empty():
		failure = "Missing directed reducer sequences"
		return
	var data := RulesData.load_rules()
	for fixture: Dictionary in fixtures:
		var state: Dictionary = fixture.initial
		for step: Dictionary in fixture.steps:
			var next := EngineRules.game_reducer(state, step.action, data, 0)
			var label := "%s / %s" % [fixture.label, step.action.type]
			if is_same(next, state) == step.accepted:
				failure = "Unexpected reducer acceptance at " + label
				return
			failure = Diff.compare(step.expected, _observe_state(next, data), label)
			if not failure.is_empty(): return
			if step.accepted:
				accepted_actions[step.action.type] = true
				if step.action.type == "useMapScroll":
					for event: Dictionary in next.lastEvents:
						if event.type == "scrollConsumed" and event.instanceId == step.action.instanceId:
							played_map_scrolls[event.kind] = true
			state = next


func _check_rule_coverage(probes: Array) -> void:
	for probe: Dictionary in probes:
		if not accepted_actions.has(probe.type):
			failure = "Missing TS-matched reducer action: " + probe.type
			return
	var data := RulesData.load_rules()
	for kind: String in data.scrolls:
		if "map" in data.scrolls[kind].timings and not played_map_scrolls.has(kind):
			failure = "No TS-matched map play for " + kind
			return
	print("WO10 reducer: %d actions accepted and %d map scroll kinds played against TS" % [accepted_actions.size(), played_map_scrolls.size()])


func _map_scroll_hook_rollback(fixtures: Array) -> void:
	var data := RulesData.load_rules()
	for fixture: Dictionary in fixtures:
		if not fixture.has("hookProbe"):
			continue
		var i: int = fixture.hookProbe
		var before: Dictionary = fixture.steps[i - 1].expected
		var state := State.clone_game_state(before.state)
		var action: Dictionary = fixture.steps[i].action
		var probe := data.duplicate(true)
		var missing := "test.unbound.mapScrollUse"
		probe.handlers[missing] = {}
		probe.equipment.blackSunShard.effects.onScrollUsed = {"handler": missing}
		var rejection := {}
		var rejected := EngineRules.game_reducer(state, action, probe, 0, rejection)
		if not is_same(state, rejected) or rejection.get("handlerId") != missing:
			failure = "Late map scroll hook failure lost state identity or diagnostic"
			return
		failure = Diff.compare(before, _observe_state(rejected, data), "map scroll hook rollback")
		if not failure.is_empty(): return
		var retry := EngineRules.game_reducer(rejected, action, data, 0)
		failure = Diff.compare(fixture.steps[i].expected, _observe_state(retry, data), "map scroll hook retry")
		return
	failure = "Missing map scroll equipment rollback case"


func _unsupported_reward_resume(fixtures: Array) -> void:
	var data := RulesData.load_rules()
	var state := {}
	for fixture: Dictionary in fixtures:
		if fixture.initial.phase.kind == "equipmentChoice":
			state = State.clone_game_state(fixture.initial)
			break
	if state.is_empty():
		failure = "Missing pending equipment choice for rollback probe"
		return
	var resume: Dictionary = state.phase.choice.resume
	state.phase.choice.resume = {"kind": "unknown"}
	var before := Diff.digest(_observe_state(state, data))
	var rejection := {}
	var action := {"type": "chooseEquipment"}
	var next := EngineRules.game_reducer(state, action, data, 0, rejection)
	if not is_same(next, state) or rejection.get("reason") != "Unsupported equipment resume: unknown" or Diff.digest(_observe_state(next, data)) != before:
		failure = "Unknown equipment resume kept draft salvage or lost its rejection"
		return
	state.phase.choice.resume = resume
	if is_same(EngineRules.game_reducer(state, action, data, 0, rejection), state) or not rejection.is_empty():
		failure = "Legal equipment resume failed after the rejected salvage"


func _invalid_growth() -> void:
	var data := RulesData.load_rules()
	var state := State.create_initial_game(108, {}, ["player1", "player2"], data)
	state.phase = {"kind": "statGrowthChoice", "choice": {"playerId": state.activePlayerId, "stageId": "mountainside"}}
	var before := Diff.digest(state)
	for option: Variant in ["speed", null]:
		var next := EngineRules.game_reducer(state, {"type": "chooseStatGrowth", "option": option}, data, 0)
		if not is_same(next, state) or Diff.digest(next) != before:
			failure = "Invalid growth changed the state"
			return


func _sequences_at_host(fixtures: Array, suite: String) -> void:
	var data := RulesData.load_rules()
	var counts := {}
	for fixture: Dictionary in fixtures:
		if not fixture.has("host"):
			continue
		var seats: Array = fixture.initial.players.keys()
		counts[seats.size()] = int(counts.get(seats.size(), 0)) + 1
		var game := Game.new(108, {}, seats, data)
		game._state = State.clone_game_state(fixture.initial)
		var host := Host.new(game)
		for seat: String in seats:
			if not host.bind_peer(seat, seat):
				failure = "Could not bind peer " + seat
				return
		for i in fixture.steps.size():
			var step: Dictionary = fixture.steps[i]
			var request: Dictionary = fixture.host[i]
			var label := "%s / input %d" % [fixture.label, i]
			var before := game.snapshot()
			for seat: String in seats:
				var allowed: bool = seat in request.allowed
				if Multi.can_act(before, step.action, seat) != allowed:
					failure = label + " / wrong canAct for " + seat
					return
				if not allowed and seat != request.seat and host.submit(seat, str(i), step.action):
					failure = label + " / unauthorized peer accepted: " + seat
					return
			if fixture.has("receipt") and i == fixture.receipt.step:
				_check_trade_receipt(before, step.action, fixture.receipt, data)
				if not failure.is_empty(): return
			if before != game.snapshot():
				failure = label + " / rejected host requests changed the state"
				return
			for attempt in 2:
				if host.submit(request.seat, str(i), step.action) != step.accepted:
					failure = "%s / receipt %d" % [label, attempt]
					return
				var observed := {"state": game.snapshot(), "actor": host.current_actor(), "views": {}}
				for seat: String in seats:
					observed.views[seat] = host.room_for_peer(seat).state
				failure = Diff.compare(step.expected, observed, label + " / peer views and retry")
				if not failure.is_empty(): return
	if not counts.has(3) or not counts.has(4):
		failure = "Missing three/four-seat host witnesses for " + suite
		return
	print("WO10 %s host: %d three-seat and %d four-seat sequences matched authorization, receipts and peer views" % [suite, counts[3], counts[4]])


func _check_trade_receipt(before: Dictionary, action: Dictionary, receipt: Dictionary, data: Dictionary) -> void:
	# Tile resolution replaces message. Compare the private and public sale text before that happens.
	var draft := State.clone_game_state(before)
	draft.lastEvents = []
	var result: Variant = Trading.new(draft, data).confirm_trade(action)
	failure = Diff.compare(receipt.result, result, "trade confirmation landing")
	if not failure.is_empty(): return
	failure = Diff.compare(receipt.expected, _observe_state(draft, data), "trade receipt before landing")


func _observe_state(state: Dictionary, data: Dictionary) -> Dictionary:
	var views := {}
	for seat: String in state.players:
		views[seat] = Multi.view_for(state, seat, data)
	return {"state": state, "actor": Multi.current_actor(state), "views": views}


func _affixes(anchors: Array) -> void:
	var before: Dictionary = {}
	for fixture: Dictionary in anchors:
		if fixture.initial.seed == 108 and fixture.initial.seats.size() == 2:
			# Use the recorded first turn so policy choices with opening cards cannot change the encounter.
			before = fixture.steps.back().state
			break
	if before.is_empty():
		failure = "Missing seed 108 two-seat TS state before turn 2"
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
	var blessed_battle := EngineRules.game_reducer(blessed, action, data, 0)
	if blessed_battle.phase.kind != "battle":
		failure = "Favored by Fate blocked the affix encounter"
		return
	var settled := _play_combat_cards(blessed_battle, [], data)
	if is_same(settled, blessed_battle) or _scroll_events(settled, "battleDamage").size() != 1:
		failure = "Favored by Fate blocked settlement of the affix encounter"
		return
	var directed := data.duplicate(true)
	for id: String in ["agile", "frenzied", "ironclad", "honed", "vigorous", "venomous", "cornered"]:
		# Turn 2 draws agile naturally. For the other witnesses change only the affix pool.
		directed.pools.affixes = [id]
		var rules := data if id == "agile" else directed
		var started := EngineRules.game_reducer(before, {"type": "rollMovement"}, rules, 0)
		if started.phase.kind != "battle" or started.phase.battle.get("enemyAffix") != id or started.phase.battle.enemyId != "slime":
			failure = "Seed 108 turn 2 failed to start the " + id + " slime battle"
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
	_skill_case(initial, data, "dragon", {"hpB": 40}, {"attackFlat": 2, "attackSides": 8, "damage": [8], "abilities": [""]})
	_skill_case(initial, data, "dragon", {"hpB": 39}, {"attackFlat": 4, "attackSides": 8, "damage": [8, 10], "abilities": ["dragon", ""]})
	_skill_case(initial, data, "dragon", {"hpB": 70, "attacker": "a"}, {"defenseFlat": 0, "defenseSides": 8})
	_skill_case(initial, data, "dragon", {"hpB": 69, "attacker": "a"}, {"defenseFlat": -2, "defenseSides": 6})
	_skill_case(initial, data, "dragon", {"hpB": 39, "hpA": 8},
		{"events": ["battleDamage"], "damage": [8], "abilities": ["dragon"], "hpA": 0, "winner": "b", "rngAdvanced": false},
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
		"abilities": hits.map(func(e: Dictionary) -> String: return e.get("abilitySource", "")),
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


func _boss_restart_at_host(fixtures: Array) -> void:
	var data := RulesData.load_rules()
	for fixture: Dictionary in fixtures:
		var restarts: Array = fixture.steps.filter(func(step: Dictionary) -> bool: return step.action.type == "restart")
		if restarts.is_empty():
			continue
		var seats: Array = fixture.initial.players.keys()
		var game := Game.new(108, {}, seats, data)
		# Start at the directed gate so every action through the win, restart and next roll goes through a bound peer.
		game._state = State.clone_game_state(fixture.initial)
		var host := Host.new(game)
		for seat: String in seats:
			host.bind_peer(seat, seat)
		for i in fixture.steps.size():
			var step: Dictionary = fixture.steps[i]
			var seat := game.current_actor()
			var request := "boss-" + str(i)
			if step.action.type == "restart":
				var before := game.snapshot()
				if before.phase.kind != "gameOver" or host.submit(seats[1], request, step.action) or before != game.snapshot():
					failure = "Non-host restart at the dragon victory changed state"
					return
				seat = seats[0]
			if host.submit(seat, request, step.action) != step.accepted:
				failure = "Host acceptance differs at " + request
				return
			failure = Diff.compare(step.expected, _observe_state(game.snapshot(), data), "boss host " + request)
			if not failure.is_empty(): return
		return
	failure = "Missing dragon victory and restart sequence"


func _combat_scrolls() -> void:
	var data := RulesData.load_rules().duplicate(true)
	data.pools.equipment = ["travelerBoots"]
	_scroll_availability(data)
	if not failure.is_empty(): return
	_scroll_rolls(data)
	if not failure.is_empty(): return
	_scroll_damage(data)
	if not failure.is_empty(): return
	_scroll_defense_and_recovery(data)


func _scroll_battle(data: Dictionary, enemy: String, cards: Array, setup: Dictionary = {}) -> Dictionary:
	var state := State.create_initial_game(108, {}, ["player1", "player2"], data)
	var player: Dictionary = state.players[state.activePlayerId]
	player.scrolls.clear()
	player.baseAttack = 0
	player.baseDefense = setup.get("defense", 2)
	player.hp = setup.get("hp", player.hp)
	for kind: String in cards:
		player.scrolls.append({"instanceId": kind, "kind": kind})
	var battle_kind := "boss" if data.enemies[enemy].tier == "boss" else "pve"
	if not Pve.start_battle(state, player, battle_kind, enemy, data, {}, setup.get("affix", "")):
		failure = "Could not start combat scroll witness: " + enemy
		return {}
	var battle: Dictionary = state.phase.battle
	battle.attacker = setup.get("attacker", "a")
	battle.hpB = setup.get("enemyHp", battle.hpB)
	return state


func _play_combat_cards(state: Dictionary, cards: Array, data: Dictionary) -> Dictionary:
	return EngineRules.game_reducer(state, {"type": "submitScrollChoice", "side": "a", "instanceIds": cards}, data, 0)


func _scroll_events(state: Dictionary, type: String) -> Array:
	return state.lastEvents.filter(func(event: Dictionary) -> bool: return event.type == type)


func _scroll_availability(data: Dictionary) -> void:
	var orders := ["decapitationOrder", "headhuntOrder"]
	var state := _scroll_battle(data, "golem", orders + ["might", "dodge"])
	if not failure.is_empty(): return
	var player_id: String = state.activePlayerId
	var view := Multi.view_for(state, player_id, data)
	failure = Diff.compare({"beforeAttackRoll": ["might"], "beforeDefenseRoll": ["dodge"]}, view.viewerPlayableScrollIds, "Ordinary enemy scroll availability")
	if not failure.is_empty(): return
	var opponent: Dictionary = state.players[State.next_player_id(state)]
	opponent.scrolls.append({"instanceId": "opponent-card", "kind": "might"})
	var before := Diff.digest(_observe_state(state, data))
	for cards: Array in [["decapitationOrder"], ["headhuntOrder"], ["might", "might"], ["opponent-card"], ["dodge"]]:
		if not is_same(_play_combat_cards(state, cards, data), state) or Diff.digest(_observe_state(state, data)) != before:
			failure = "Combat scroll rejection changed state for " + str(cards)
			return
	state.phase.battle.attacker = "b"
	before = Diff.digest(_observe_state(state, data))
	if not is_same(_play_combat_cards(state, ["might"], data), state) or Diff.digest(_observe_state(state, data)) != before:
		failure = "Defense accepted an attack-only scroll"
		return
	for target: Array in [["golem", "agile"], ["razorbackAlpha", ""], ["banditChief", ""]]:
		for i in orders.size():
			var kind: String = orders[i]
			state = _scroll_battle(data, target[0], orders, {"affix": target[1]})
			if not failure.is_empty(): return
			view = Multi.view_for(state, state.activePlayerId, data)
			var next := _play_combat_cards(state, [kind], data)
			var bonus := 3 if i == 0 else 5
			var line := "%s锁定强敌，额外造成 %d 点伤害。" % [data.scrolls[kind].name, bonus]
			if view.viewerPlayableScrollIds.beforeAttackRoll != orders or next.phase.kind != "battle" or is_same(next, state):
				failure = kind + " was unavailable against " + str(target)
				return
			var attack: Dictionary = _scroll_events(next, "attackRolled")[0]
			var defense: Dictionary = _scroll_events(next, "defenseRolled")[0]
			if _scroll_events(next, "battleDamage")[0].amount != maxi(0, int(attack.total) - int(defense.total)) + bonus or not next.phase.battle.log.has(line):
				failure = kind + " damage or battle log differs against " + str(target)
				return


func _scroll_rolls(data: Dictionary) -> void:
	var cards := ["might", "precision", "breachDrum", "frenzy", "mithrilDieSeal", "loadedDicePool",
		"crackedDieFaceLock", "fateCrownDecree"]
	var state := _scroll_battle(data, "dragon", cards)
	if not failure.is_empty(): return
	var submitted := cards.duplicate()
	submitted.reverse()
	var cursor := {"rngSeed": state.rngSeed}
	var expected_dice := []
	for i in 4:
		var face := maxi(State.roll_die(cursor, 10), State.roll_die(cursor, 10))
		expected_dice.append(10 if i == 0 else (4 if i == 1 else maxi(4, face)))
	var defense_face := State.roll_die(cursor, 8)
	var next := _play_combat_cards(state, submitted, data)
	if next.phase.kind != "battle" or is_same(next, state):
		failure = "Combined combat scrolls did not settle"
		return
	var events: Array = next.lastEvents
	var consumed := events.slice(0, cards.size())
	if consumed.size() != cards.size() or consumed.any(func(e: Dictionary) -> bool: return e.type != "scrollConsumed" or e.playerId != state.activePlayerId):
		failure = "All submitted scrolls must be consumed before rolling"
		return
	failure = Diff.compare(submitted, consumed.map(func(e: Dictionary) -> String: return e.get("instanceId", "")), "Combat scroll submission order")
	if not failure.is_empty(): return
	var attack: Dictionary = events[cards.size()]
	var defense: Dictionary = events[cards.size() + 1]
	if attack.type != "attackRolled" or attack.sides != 10 or attack.flatBonus != 3 or attack.dice != expected_dice or defense.type != "defenseRolled" or defense.dice != [defense_face] or next.rngSeed != cursor.rngSeed:
		failure = "Combined dice, face overrides, rerolls or RNG cursor differ"
		return
	if next.phase.battle.scrollsUsedA != cards.size() or not next.players[state.activePlayerId].scrolls.is_empty():
		failure = "Combined scrolls did not update the counter and hand"
		return
	state = _scroll_battle(data, "ragingBear", ["dodge", "mithrilDieSeal"], {"attacker": "b"})
	if not failure.is_empty(): return
	next = _play_combat_cards(state, ["dodge", "mithrilDieSeal"], data)
	if is_same(next, state) or next.phase.kind != "battle" or next.phase.battle.scrollsUsedA != 2 or _scroll_events(next, "attackRolled")[0].flatBonus != 2 or not next.phase.battle.log.has("愤怒的熊被 2 张卷轴激怒，本次攻击 +2。"):
		failure = "Raging bear did not count both defense scrolls in the same round"


func _scroll_damage(data: Dictionary) -> void:
	for hp: int in [12, 3]:
		var state := _scroll_battle(data, "bioSlug", ["dragonStrike"], {"enemyHp": hp})
		if not failure.is_empty(): return
		var next := _play_combat_cards(state, ["dragonStrike"], data)
		var hits := _scroll_events(next, "battleDamage")
		if hits.is_empty() or hits[0].targetSide != "b" or hits[0].amount != 3 or hits[0].hpAfter != hp - 3:
			failure = "Dragon strike bypassed the bioSlug damage cap"
			return
		if hp == 3:
			if next.phase.kind != "pveReward" or not _scroll_events(next, "attackRolled").is_empty() or not _scroll_events(next, "defenseRolled").is_empty():
				failure = "Lethal dragon strike did not go directly to rewards"
				return
		elif next.phase.kind != "battle" or not next.phase.battle.log.has("生化蛞蝓的凝胶质吸收了冲击，本次伤害被压到 3 点。"):
			failure = "Nonlethal dragon strike lost the damage cap log"
			return
	for card: String in ["mutualDestruction", "recklessGamble"]:
		var state := _scroll_battle(data, "slime", [card], {"hp": 2, "enemyHp": 4})
		if not failure.is_empty(): return
		var next := _play_combat_cards(state, [card], data)
		var hits := _scroll_events(next, "battleDamage")
		var ended := _scroll_events(next, "battleEnded")
		if ended.size() != 1 or ended[0].winnerSide != "b" or not _scroll_events(next, "attackRolled").is_empty() or next.rngSeed != state.rngSeed:
			failure = card + " failed to end the battle for the enemy before rolling"
			return
		var targets := ["b", "a"] if card == "mutualDestruction" else ["a"]
		if hits.map(func(e: Dictionary) -> String: return e.targetSide) != targets or hits.any(func(e: Dictionary) -> bool: return e.hpAfter != 0):
			failure = card + " lethal HP changes differ"
			return
	var state := _scroll_battle(data, "golem", ["limitBreak"])
	if not failure.is_empty(): return
	var next := _play_combat_cards(state, ["limitBreak"], data)
	var events: Array = next.lastEvents
	var types := ["scrollConsumed", "attackRolled", "defenseRolled", "battleDamage", "battleDamage", "battleRoundAdvanced"]
	failure = Diff.compare(types, events.map(func(e: Dictionary) -> String: return e.type), "Limit break settlement order")
	if not failure.is_empty(): return
	if events[1].sides != 9 or events[4].targetSide != "a" or events[4].amount != 2 or next.phase.battle.hpA != state.phase.battle.hpA - 2:
		failure = "Limit break did not add three sides and charge two HP after the attack"


func _scroll_defense_and_recovery(data: Dictionary) -> void:
	var state := _scroll_battle(data, "thunderRoc", ["dodge", "lastBastion"], {"attacker": "b", "defense": 0})
	if not failure.is_empty(): return
	var baseline := _play_combat_cards(state, [], data)
	var dodged := _play_combat_cards(state, ["dodge"], data)
	var bastion := _play_combat_cards(state, ["lastBastion"], data)
	if baseline.phase.kind != "battle" or dodged.phase.kind != "battle" or bastion.phase.kind != "battle" or is_same(baseline, state) or is_same(dodged, state) or is_same(bastion, state):
		failure = "Defense scroll witness failed to advance the round"
		return
	var base: int = _scroll_events(baseline, "battleDamage")[0].amount
	if base <= 1 or _scroll_events(dodged, "battleDamage")[0].amount != maxi(0, base - 3):
		failure = "Dodge did not reduce the same attack by three"
		return
	var advance := _scroll_events(bastion, "battleRoundAdvanced")
	if _scroll_events(bastion, "battleDamage")[0].amount != 1 or advance.size() != 1 or advance[0].round != 3 or advance[0].attacker != "b" or bastion.phase.battle.has("skipNextAttackA"):
		failure = "Last bastion did not cap damage and consume the skipped player attack"
		return
	state = _scroll_battle(data, "golem", ["frostNail", "lureHornTaunt", "battlefieldMedicine"], {"hp": 8})
	if not failure.is_empty(): return
	var played := _play_combat_cards(state, ["frostNail", "lureHornTaunt", "battlefieldMedicine"], data)
	if played.phase.kind != "battle" or is_same(played, state):
		failure = "Penalty and medicine combination was rejected"
		return
	var battle: Dictionary = played.phase.battle
	var player: Dictionary = played.players[state.activePlayerId]
	var heals := _scroll_events(played, "battleHealed")
	if heals.size() != 1 or heals[0].hpBefore != 8 or heals[0].hpAfter != 13 or heals[0].amount != 5 or battle.hpA != 13 or player.hp != 13 or player.get("skipNextMovement") != {"reason": "战地药剂"}:
		failure = "Battlefield medicine did not heal and schedule skipped movement"
		return
	if battle.get("nextAttackDieSidesPenaltyB") != 2 or battle.get("nextAttackRollPenaltyB") != 2 or _scroll_events(played, "attackRolled")[0].flatBonus != 2:
		failure = "Frost nail or lure horn did not schedule the next enemy attack penalty"
		return
	var counter := _play_combat_cards(played, [], data)
	var attacks := _scroll_events(counter, "attackRolled")
	if counter.phase.kind != "battle" or attacks.size() != 1 or attacks[0].side != "b" or attacks[0].sides != 4 or attacks[0].flatBonus != -2 or counter.phase.battle.has("nextAttackDieSidesPenaltyB") or counter.phase.battle.has("nextAttackRollPenaltyB"):
		failure = "The next enemy roll did not apply and consume both penalties"


func _equipment_and_combat_blessings() -> void:
	var data := RulesData.load_rules().duplicate(true)
	data.pools.equipment = ["wornIronArmor"]
	data.enemies.slime.merge({"maxHp": 100, "attack": 10, "defense": 10, "effects": {}, "modifiers": []}, true)
	_equipment_rolls(data)
	if failure.is_empty(): _equipment_lifecycle(data)
	if failure.is_empty(): _equipment_damage(data)
	if failure.is_empty(): _combat_blessing_cases(data)


func _equipment_battle(data: Dictionary, gear: Array, blessings: Array = []) -> Dictionary:
	var state := State.create_initial_game(108, {}, ["player1", "player2"], data)
	var player: Dictionary = state.players[state.activePlayerId]
	player.equipment = gear.map(func(kind: String) -> Dictionary: return {"kind": kind, "instanceId": kind})
	player.blessings = blessings.map(func(kind: String) -> Dictionary: return {"kind": kind, "instanceId": kind})
	player.baseAttack = 7
	player.baseDefense = 3
	player.maxHp = 41
	player.hp = 41
	player.scrolls = [{"kind": "might", "instanceId": "might"}]
	if not Pve.start_battle(state, player, "pve", "slime", data):
		failure = "Equipment/blessing battle rejected: " + str(gear + blessings)
		return {}
	state.phase.battle.attacker = "a"
	return state


func _equipment_round(state: Dictionary, data: Dictionary, faces: Array) -> Array:
	state.lastEvents = []
	var combat := BattleRound.new(state, data)
	var overrides := []
	for face: int in faces:
		overrides.append({"fixedRollDice": 1, "fixedRollValue": face} if face > 0 else {})
	if not combat.resolve(overrides[0], overrides[1]):
		failure = "Equipment round rejected"
		return []
	var events: Array = state.lastEvents
	if events.size() < 3 or events[0].type != "attackRolled" or events[1].type != "defenseRolled" or events[2].type != "battleDamage":
		failure = "Equipment round missing rolls or damage"
		return []
	return events


func _equipment_rolls(data: Dictionary) -> void:
	var die: int = data.limits.baseDie
	for victories: int in [1, 2]:
		var state := _equipment_battle(data, ["oniBlade", "ultimateWall"])
		if not failure.is_empty(): return
		var player: Dictionary = state.players[state.activePlayerId]
		var progress: Dictionary = player.stageProgress.values()[0]
		progress.eliteVictories = victories
		var derived := Selectors.derived(player, data)
		var attack := _equipment_round(state, data, [1, 1])
		if not failure.is_empty(): return
		var defense := _equipment_round(state, data, [1, 1])
		if not failure.is_empty(): return
		if [derived.attack, derived.defense, attack[0].base, defense[1].base, attack[0].sides, attack[2].amount] != [
				3, 7, 3, 7, die + (3 if victories == 2 else 0), 3 if victories == 2 else 0]:
			failure = "Oni Blade unlock or Ultimate Wall stat transfer differs"
			return

	for seed: int in [12345, 13328]:
		var state := _equipment_battle(data, ["blackIronGreatsword"])
		if not failure.is_empty(): return
		state.rngSeed = seed
		var cursor := {"rngSeed": seed}
		var first := State.roll_die(cursor, die)
		var second := State.roll_die(cursor, die)
		State.roll_die(cursor, die)
		var events := _equipment_round(state, data, [0, 1])
		if not failure.is_empty(): return
		if events[0].dice != [mini(first, second)] or state.rngSeed != cursor.rngSeed or events[2].amount != maxi(0, int(events[0].total) - int(events[1].total)) + 3:
			failure = "Black Iron Greatsword lowest roll or follow-up damage differs"
			return

	for face: int in [1, 2, 3]:
		var state := _equipment_battle(data, ["shadowlessSword", "bloodthirstyBattleplate", "steadfastCloak"])
		if not failure.is_empty(): return
		var cursor := {"rngSeed": state.rngSeed}
		State.roll_die(cursor, die)
		State.roll_die(cursor, die)
		var bonus := 5 + floori(State.next_random(cursor) * 2) if face > 2 else 0
		var attack := _equipment_round(state, data, [face, 2])
		if not failure.is_empty(): return
		var attack_seed: int = state.rngSeed
		var defense := _equipment_round(state, data, [face, 2])
		if not failure.is_empty(): return
		if attack_seed != cursor.rngSeed or attack[2].amount != maxi(0, int(attack[0].total) - int(attack[1].total)) + bonus or defense[1].flatBonus != (2 if face > 2 else 0):
			failure = "Equipment opposed-roll bonuses differ at face %d against 2" % face
			return

	for seed: int in [12345, 100000]:
		var state := _equipment_battle(data, ["fateCoin"])
		if not failure.is_empty(): return
		state.rngSeed = seed
		var events := _equipment_round(state, data, [0, 1])
		if not failure.is_empty(): return
		if events[0].dice != [die if seed == 12345 else 1]:
			failure = "Fate Coin did not select the expected extreme face"
			return

	for kind: String in ["echoBlade", "momentumHammer"]:
		for face: int in [1, 2, 3]:
			var state := _equipment_battle(data, [kind])
			if not failure.is_empty(): return
			var item: Dictionary = state.players[state.activePlayerId].equipment[0]
			var echo := kind == "echoBlade"
			var memo := (face >> 1) if echo else int(face <= 2)
			var first := _equipment_round(state, data, [face, 1])
			if not failure.is_empty(): return
			var recorded: Variant = item.get("battleMemo")
			var second := _equipment_round(state, data, [1, 1])
			if not failure.is_empty(): return
			var retained := item.has("battleMemo")
			var third := _equipment_round(state, data, [4, 1])
			if not failure.is_empty(): return
			if first[0].flatBonus != 0 or recorded != (memo if memo > 0 else null) or retained != (not echo and memo > 0) or second[1].flatBonus != (memo if echo else 0) or third[0].flatBonus != (2 if not echo and memo > 0 else 0) or item.get("battleMemo") != (2 if echo else null):
				failure = "%s cross-round memo differs at face %d" % [kind, face]
				return


func _equipment_lifecycle(data: Dictionary) -> void:
	var grants_by_item := {"scavengersSatchel": "scavengersSatchelGuard", "lureHorn": "lureHornTaunt",
		"throneBreaker": "throneBreakerStrike", "crackedDieFace": "crackedDieFaceLock", "fateCrown": "fateCrownDecree"}
	for kind: String in grants_by_item:
		var state := _equipment_battle(data, [kind, "sunchaserBoots", "blankTalisman"])
		if not failure.is_empty(): return
		var player: Dictionary = state.players[state.activePlayerId]
		var temporary: Array = player.scrolls.filter(func(card: Dictionary) -> bool: return card.get("temporary", false))
		var granted := _scroll_events(state, "scrollGranted")
		if temporary.size() != 1 or temporary[0].kind != grants_by_item[kind] or granted.size() != 1 or granted[0].instanceId != temporary[0].instanceId or player.equipment[1].get("battleMemo", 0) not in [1, 2] or player.equipment[2].get("battleMemo", 0) not in [1, 2]:
			failure = kind + " battle-start scroll or equipment memo differs"
			return
		player.baseAttack = 100
		state.phase.battle.hpB = 1
		var next := _play_combat_cards(state, [], data)
		var after: Dictionary = next.players[state.activePlayerId]
		var permanent: Array = after.scrolls.filter(func(card: Dictionary) -> bool: return card.instanceId == "might")
		if next.phase.kind != "pveReward" or permanent.size() != 1 or after.scrolls.any(func(card: Dictionary) -> bool: return card.get("temporary", false)) or after.equipment.any(func(item: Dictionary) -> bool: return item.has("battleMemo")):
			failure = kind + " battle-end cleanup differs"
			return

	for kind: String in ["frayedBracers", "blackSunShard"]:
		for hp: int in [1, 2]:
			var state := _equipment_battle(data, [kind])
			if not failure.is_empty(): return
			state.phase.battle.hpA = hp
			state.players[state.activePlayerId].hp = hp
			var skipped := _play_combat_cards(state, [], data)
			var played := _play_combat_cards(state, ["might"], data)
			var hits := _scroll_events(played, "battleDamage")
			var attacks := _scroll_events(played, "attackRolled")
			var advanced := _scroll_events(played, "battleRoundAdvanced")
			if skipped.phase.kind != "battle" or skipped.phase.battle.hpA != hp or hits.is_empty() or hits[0].targetSide != "a" or hits[0].amount != 1 or hits[0].hpAfter != hp - 1 or _scroll_events(played, "scrollConsumed").size() != 1:
				failure = kind + " scroll use did not charge exactly one HP"
				return
			if hp == 1:
				var ended := _scroll_events(played, "battleEnded")
				if played.phase.kind != "turnComplete" or ended.size() != 1 or ended[0].winnerSide != "b" or not attacks.is_empty() or not advanced.is_empty():
					failure = kind + " lethal scroll cost did not stop the round"
					return
			elif played.phase.kind != "battle" or played.phase.battle.hpA != 1 or attacks.size() != 1 or advanced.size() != 1:
				failure = kind + " nonlethal scroll cost prevented the round"
				return


func _equipment_damage(data: Dictionary) -> void:
	# Armor, incoming damage, round, expected damage.
	for row: Array in [["wornIronArmor", 0, 1, 0], ["wornIronArmor", 2, 1, 1],
			["slimeSuit", 4, 1, 4], ["slimeSuit", 5, 1, 5], ["slimeSuit", 6, 1, 5],
			["duskBellPlate", 3, 3, 3], ["duskBellPlate", 3, 4, 1]]:
		var state := _equipment_battle(data, [row[0]])
		if not failure.is_empty(): return
		state.players[state.activePlayerId].baseDefense = 10 - int(row[1])
		state.phase.battle.round = row[2]
		state.phase.battle.attacker = "b"
		var events := _equipment_round(state, data, [1, 1])
		if not failure.is_empty(): return
		if events[2].amount != row[3] or (row[0] == "slimeSuit" and events[1].sides != 1):
			failure = "Armor damage boundary differs: " + str(row)
			return

	var state := _equipment_battle(data, ["undyingKingPlate"])
	if not failure.is_empty(): return
	var battle: Dictionary = state.phase.battle
	var player: Dictionary = state.players[state.activePlayerId]
	player.baseDefense = 2
	var item: Dictionary = player.equipment[0]
	for row: Array in [[8, 1, false], [7, 21, true], [7, 0, true]]:
		battle.attacker = "b"
		battle.hpA = row[0]
		player.hp = row[0]
		var events := _equipment_round(state, data, [1, 1])
		if not failure.is_empty(): return
		var advanced := _scroll_events(state, "battleRoundAdvanced").size()
		if battle.hpA != row[1] or player.hp != row[1] or item.has("battleMemo") != row[2] or advanced != int(row[1] > 0) or events[2].targetSide != "a":
			failure = "Undying King Plate lethal threshold or once-per-battle guard differs"
			return


func _combat_blessing_cases(data: Dictionary) -> void:
	var normal_scrolls := 0
	for blessed: bool in [false, true]:
		var state := _equipment_battle(data, [], ["favoredByFate"] if blessed else [])
		if not failure.is_empty(): return
		for face_case: Array in [[1, "a", 1], [1, "b", 1], [12345, "a", 5]]:
			state.rngSeed = face_case[0]
			state.phase.battle.attacker = face_case[1]
			var events := _equipment_round(state, data, [0, 0])
			if not failure.is_empty(): return
			var roll: Dictionary = events[0 if face_case[1] == "a" else 1]
			if roll.dice != [maxi(3 if blessed else 1, face_case[2])]:
				failure = "Favored by Fate combat floor differs"
				return

		state = _equipment_battle(data, [], ["warTycoon", "midasTouch"] if blessed else [])
		if not failure.is_empty(): return
		var player: Dictionary = state.players[state.activePlayerId]
		player.baseAttack = 100
		state.phase.battle.hpB = 1
		var next := _play_combat_cards(state, [], data)
		if next.phase.kind != "pveReward":
			failure = "Blessing reward witness did not win PvE"
			return
		var rewards: Array = next.phase.notice.rewards.filter(func(reward: Dictionary) -> bool: return reward.source == "blessing")
		var scrolls := _scroll_events(next, "scrollGranted").size()
		if not blessed: normal_scrolls = scrolls
		var gold := _scroll_events(next, "goldChanged")
		var expected_gold := floori(floori(data.economy.pveGold) * (1.2 if blessed else 1.0))
		if rewards.size() != int(blessed) or (blessed and rewards[0].resourceType != "scroll") or scrolls != normal_scrolls + int(blessed) or next.players[player.id].scrolls.size() != player.scrolls.size() + scrolls or gold.size() != 1 or gold[0].reason != "pveReward" or gold[0].from != player.gold or gold[0].to != player.gold + expected_gold or next.players[player.id].gold != gold[0].to:
			failure = "War Tycoon scroll or Midas Touch gold reward differs"
			return

		state = _equipment_battle(data, [], ["unyieldingWill"] if blessed else [])
		if not failure.is_empty(): return
		player = state.players[state.activePlayerId]
		var camp: int = BoardMap.region_for_position(state.map, player.position).entryIndex
		player.position = camp + 1
		player.hp = 1
		state.phase.battle.hpA = 1
		state.phase.battle.attacker = "b"
		next = _play_combat_cards(state, [], data)
		var after: Dictionary = next.players[player.id]
		var retreats := _scroll_events(next, "playerRetreated")
		var ended := _scroll_events(next, "battleEnded")
		if next.phase.kind != "turnComplete" or ended.size() != 1 or ended[0].winnerSide != "b" or after.hp != 21 or after.position != (camp + 1 if blessed else camp) or retreats.size() != int(not blessed) or (not blessed and (retreats[0].from != camp + 1 or retreats[0].to != camp)):
			failure = "Unyielding Will defeat recovery or retreat differs"
			return
