extends RefCounted

const Queue = preload("res://scripts/client/playback/event_queue.gd")
const Visual = preload("res://scripts/client/playback/visual_state.gd")
const Result = preload("res://scripts/client/playback/battle_result.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")

var _check: Callable


func _init(check: Callable) -> void:
	_check = check


func test_queue() -> void:
	var q := Queue.new()
	_check.call(not q.is_playing() and q.current_event().is_empty() and q.queue_length() == 0, "idle queue")
	_check.call(q.remaining_ms() == null and q.progress() == 1.0, "idle timing")
	_check.call(not q.enqueue([]) and not q.advance(200) and not q.drain(), "idle operations are no-ops")
	var first := {"id": 1, "type": "narration"}
	var second := {"id": 2, "type": "playerMoved"}
	var third := {"id": 3, "type": "movementRolled"}
	_check.call(q.enqueue([first, second]) and q.current_event() == first and q.is_playing(), "synchronous promotion")
	_check.call(q.pending_events() == [second] and q.queue_length() == 2, "pending excludes current")
	_check.call(not q.enqueue([first, second]) and not q.enqueue([]), "duplicate and empty broadcasts are no-ops")
	_check.call(not q.advance(-100) and q.progress() == 0.0, "negative delta clamps to zero")
	q.advance(105.5)
	_check.call(q.remaining_ms() == 314.5 and is_equal_approx(q.progress(), 105.5 / 420), "partial fractional progress")
	_check.call(q.enqueue([second, third]) and q.pending_events() == [second, third], "watermark accepts only fresh IDs")
	_check.call(q.remaining_ms() == 314.5 and q.watermark() == 3, "append preserves in-flight countdown")
	q.advance(q.remaining_ms())
	_check.call(q.current_event() == second and q.remaining_ms() == 520, "exact remaining after a partial frame promotes")
	q.advance(520 + 700 + 5000)
	_check.call(not q.is_playing() and q.seen_events() == [first, second, third], "long frame completes queue and retains seen")

	q.enqueue([first, second])
	q.enqueue([third])
	q.advance(420 + 520 + 0.5)
	_check.call(q.current_event() == third and q.remaining_ms() == 699.5, "carry fractional time over two events")
	_check.call(q.drain() and not q.drain() and q.queue_length() == 0, "skip discards current and pending")
	_check.call(q.seen_events() == [first, second, third] and q.watermark() == 3, "skip keeps history and watermark")
	_check.call(not q.enqueue([first, second, third]) and not q.is_playing(), "skipped events cannot replay")

	var durations := {
		420: ["narration"], 900: ["gameStarted"], 320: ["turnStarted"],
		700: ["movementRolled", "springRolled", "coinRainRolled", "mapEventRolled", "battleStarted", "battleEnded", "initiativeGranted"], 520: ["playerMoved"],
		620: ["playerRetreated", "scrollTransferred", "equipmentGranted", "equipmentTransferred", "blessingGranted"],
		480: ["playerHpChanged"], 380: ["maxHpChanged", "baseStatChanged", "goldChanged"],
		560: ["scrollGranted", "battleDamage", "battleHealed"], 440: ["scrollConsumed"], 760: ["initiativeRolled"],
		1400: ["scrollTargeted"],
		640: ["attackRolled", "defenseRolled"], 300: ["battleRoundAdvanced"], 600: ["gameOver"],
	}
	_check.call(Queue.DEFAULT_DURATIONS.size() == 30, "all 30 default durations")
	for duration: int in durations:
		for type: String in durations[duration]:
			q.enqueue([{"id": q.watermark() + 1, "type": type}])
			_check.call(q.remaining_ms() == duration, "duration of " + type)
			q.advance(duration)
	q.reset()
	q.enqueue([second], 2.0)
	_check.call(q.remaining_ms() == 260, "double speed halves duration")
	q.enqueue([third], 3.0)
	q.advance(260)
	_check.call(q.remaining_ms() == 233, "each batch keeps its rounded duration")
	for speed: float in [0.0, -2.0]:
		q.reset()
		q.enqueue([first, second], speed)
		_check.call(q.remaining_ms() == 0 and q.progress() == 1.0, "instant event for speed %s" % speed)
		_check.call(q.advance(0.0) and not q.is_playing(), "zero delta consumes all instant events")
	q.enqueue([{"id": 3, "type": "futureEvent"}, {"id": 4, "type": "narration"}])
	q.advance(0.0)
	_check.call(q.current_event().id == 4 and q.remaining_ms() == 420, "unknown type consumes no time")

	var many: Array[Dictionary] = []
	for id in range(10, 270):
		many.append({"id": id, "type": "narration"})
	q.enqueue(many)
	_check.call(q.seen_events().size() == 200 and q.seen_events()[0].id == 70 and q.seen_events()[-1].id == 269, "seen rolls across batches")
	q.advance(17)
	q.enqueue(many.slice(0, 250))
	_check.call(q.queue_length() == 250 and q.current_event().id == 10 and q.remaining_ms() == 420, "restart replaces in-flight queue")
	_check.call(q.seen_events() == many.slice(50, 250) and q.watermark() == 259, "restart caps new history independently")
	q.enqueue([first, second])
	_check.call(q.seen_events() == [first, second] and q.watermark() == 2, "small restart drops previous history")
	q.reset()
	_check.call(not q.is_playing() and q.pending_events().is_empty() and q.seen_events().is_empty() and q.watermark() == 0, "reset clears all playback state")
	_check.call(q.enqueue([first]) and q.current_event() == first, "reset permits old IDs again")


func test_visuals() -> void:
	var p := {"id": "p", "hp": 9, "maxHp": 22, "baseAttack": 5, "baseDefense": 4, "gold": 110, "position": 3}
	var hit := {"type": "playerHpChanged", "playerId": "p", "from": 18, "to": 13}
	var next_hit := hit.merged({"from": 13, "to": 9}, true)
	var other := hit.merged({"playerId": "q", "from": 99}, true)
	_check.call(Visual.visual_hp(p, [hit]) == 18 and Visual.visual_hp(p, [other]) == 9, "hold HP only for matching player")
	_check.call(Visual.visual_hp(p, [other, hit, next_hit]) == 18 and Visual.visual_hp(p, [next_hit]) == 13 and Visual.visual_hp(p, []) == 9, "chained hits release in order")
	_check.call(Visual.visual_max_hp(p, [{"type": "maxHpChanged", "playerId": "p", "from": 18}]) == 18 and Visual.visual_max_hp(p, []) == 22, "maximum HP")
	var attack := {"type": "baseStatChanged", "playerId": "p", "stat": "attack", "from": 4}
	var defense := attack.merged({"stat": "defense", "from": 2}, true)
	_check.call(Visual.visual_base_stat(p, "attack", [defense, attack]) == 4 and Visual.visual_base_stat(p, "defense", [attack, defense]) == 2, "attack and defense held separately")
	_check.call(Visual.visual_base_stat(p, "attack", [defense]) == 5 and Visual.visual_base_stat(p, "defense", [attack]) == 4, "independent stat release")
	_check.call(Visual.visual_gold(p, [{"type": "goldChanged", "playerId": "p", "from": 50}]) == 50 and Visual.visual_gold(p, []) == 110, "gold balance")
	var moved := {"type": "playerMoved", "playerId": "p", "from": 0, "to": 7}
	var retreat := {"type": "playerRetreated", "playerId": "p", "from": 7, "to": 3}
	_check.call(Visual.visual_position(p, [moved, retreat]) == 0 and Visual.visual_position(p, [retreat]) == 7 and Visual.visual_position(p, []) == 3, "advance then retreat")
	for type: String in ["scrollGranted", "equipmentGranted", "blessingGranted", "scrollTransferred", "equipmentTransferred"]:
		var grant := {"type": type, "instanceId": "new"}
		_check.call(not Visual.is_revealed("new", [grant]) and Visual.is_revealed("other", [grant]), "reveal by instance for " + type)
	_check.call(Visual.is_revealed("new", []) and Visual.is_revealed("new", [{"type": "scrollConsumed", "instanceId": "new"}]), "only gains and transfers hold cards")

	var battle := {"hpA": 8, "hpB": 3}
	var hit_b := {"type": "battleDamage", "targetSide": "b", "hpBefore": 3, "hpAfter": 0}
	var heal_a := {"type": "battleHealed", "targetSide": "a", "hpBefore": 8, "hpAfter": 12}
	var hit_a := {"type": "battleDamage", "targetSide": "a", "hpBefore": 12, "hpAfter": 11}
	var patched := Visual.battle_with_damage(battle, [heal_a, hit_b, hit_a])
	_check.call(patched == {"hpA": 11, "hpB": 0} and battle == {"hpA": 8, "hpB": 3}, "latest HP per side patches only the snapshot copy")
	_check.call(is_same(battle, Visual.battle_with_damage(battle, [moved])), "irrelevant events preserve snapshot identity")
	_check.call(Visual.visual_battle_hp(patched, "a", [hit_b, heal_a, hit_a]) == 8 and Visual.visual_battle_hp(patched, "a", [hit_a]) == 12, "hold side A healing and damage")
	_check.call(Visual.visual_battle_hp(patched, "b", [heal_a, hit_b]) == 3 and Visual.visual_battle_hp(patched, "b", []) == 0, "side B killing blow")
	_check.call(Visual.active_damage(hit_b) == hit_b and Visual.active_damage(heal_a).is_empty() and Visual.active_damage({}).is_empty(), "active damage")
	_check.call(Visual.active_healing(heal_a) == heal_a and Visual.active_healing(hit_b).is_empty() and Visual.active_healing({}).is_empty(), "active healing")
	_check.call(Visual.presentation_ready({"id": 3}, [{"id": 4}], null), "legacy phases reveal immediately")
	_check.call(not Visual.presentation_ready({}, [{"id": 4}], 4), "pending boundary blocks")
	_check.call(not Visual.presentation_ready({"id": 3}, [], 4) and not Visual.presentation_ready({"id": 4}, [], 4), "current at or below boundary blocks")
	_check.call(Visual.presentation_ready({"id": 5}, [{"id": 6}], 4) and Visual.presentation_ready({}, [], 4), "later events and idle queue allow presentation")


func _test_battle_result() -> void:
	var attack := {"type":"attackRolled","id":1,"side":"a","total":5}
	var guard := {"type":"defenseRolled","id":2,"side":"b","total":5}
	var damage := {"type":"battleDamage","id":3,"targetSide":"b","amount":0,"hpBefore":2,"hpAfter":2}
	var rolls := [attack, guard]
	_check.call(Result.from_history(damage, rolls).kind == &"guard", "攻防相等属于格挡")
	guard.total = 6
	_check.call(Result.from_history(damage, rolls).kind == &"guard", "防御更高属于格挡")
	damage.effectiveDefense = 3
	var reduced := Result.from_history(damage, rolls)
	_check.call(reduced.kind == &"absorb" and reduced.defense == 3 and guard.total == 6,
		"实际抵扣低于攻击且结算为零属于抵消，保留原始骰值")
	var later := damage.merged({"id":6}, true)
	for boundary: String in ["battleDamage", "battleStarted", "battleEnded", "battleRoundAdvanced"]:
		_check.call(Result.from_history(later, rolls + [{"type":boundary,"id":4}]).kind == &"zero", "只配对本次交锋 " + boundary)
	for missing: Array in [[], [attack], [guard], [guard, attack], [attack, guard.merged({"side":"a"}, true)]]:
		_check.call(Result.from_history(damage, missing).kind == &"zero", "攻防不完整或方向不符时不给出格挡结论")
	var future := rolls + [damage, guard.merged({"id":4,"side":"a"}, true)]
	_check.call(Result.from_history(damage, future) == reduced, "待揭示的下一次防御不参与判定")
	var fatal := Result.from_history(damage.merged({"amount":8,"hpAfter":0}, true), rolls)
	_check.call(fatal.kind == &"impact" and fatal.amount == 8 and fatal.defeated, "溢出伤害与实际扣血分别处理")


func test_battle() -> void:
	_test_battle_result()
	var playback := Playback.new()
	var q := playback.queue
	var battle := {"round": 2, "attacker": "b", "hpA": 15, "hpB": 3}
	var start := {"id": 1, "type": "battleStarted"}
	var first := {"id": 2, "type": "attackRolled", "side": "a", "dice": [4], "total": 7}
	var second := first.merged({"id": 3, "dice": [6], "total": 9}, true)
	var defense := {"id": 4, "type": "defenseRolled", "side": "b", "dice": [1], "total": 3}
	var handover := {"id": 5, "type": "battleRoundAdvanced", "fromRound": 1, "fromAttacker": "a"}
	var state := {"phase": {"kind": "battle", "battle": battle}, "lastEvents": [start, first, second, defense, handover]}
	playback.sync_state(state)
	_check.call(playback.lingering_battle == battle, "live battle snapshot")
	var timeline := Visual.battle_timeline(q.seen_events())
	_check.call(Visual.visual_roll("attack", timeline, q.pending_events()).is_empty(), "both hits still pending")
	q.advance(q.remaining_ms())
	_check.call(Visual.visual_roll("attack", timeline, q.pending_events()) == first, "first hit shows during first roll")
	_check.call(Visual.visual_attacker(battle, q.pending_events()) == "a" and Visual.visual_battle_round(battle, q.pending_events()) == 1, "shown attacker and round hold during rolls")
	state.lastEvents = []
	playback.sync_state(state)
	_check.call(Visual.visual_roll("attack", Visual.battle_timeline(q.seen_events()), q.pending_events()) == first, "opponent's empty broadcast retains current roll")
	q.advance(q.remaining_ms())
	_check.call(Visual.visual_roll("attack", timeline, q.pending_events()) == second, "second hit replaces first")
	q.advance(q.remaining_ms())
	_check.call(Visual.visual_roll("defense", timeline, q.pending_events()) == defense, "defense displayed independently")
	q.advance(q.remaining_ms())
	_check.call(Visual.visual_attacker(battle, q.pending_events()) == "b" and Visual.visual_battle_round(battle, q.pending_events()) == 2, "handover releases both values as it starts")
	_check.call(Visual.visual_roll("attack", timeline, q.pending_events()).is_empty(), "played handover clears attack")
	playback.reset()
	state.lastEvents = [start, first, second, defense, handover]
	playback.sync_state(state)
	playback.drain()
	_check.call(Visual.visual_roll("attack", timeline, q.pending_events()).is_empty() and Visual.visual_roll("defense", timeline, q.pending_events()).is_empty(), "skipping a normal round clears both rolls")

	var final_roll := first.merged({"id": 6}, true)
	var final_defense := defense.merged({"id": 7}, true)
	var damage := {"id": 8, "type": "battleDamage", "targetSide": "b", "hpBefore": 3, "hpAfter": 0}
	var ended := {"id": 9, "type": "battleEnded"}
	var after := {"id": 10, "type": "scrollGranted"}
	state.phase = {"kind": "turnComplete"}
	state.lastEvents = [final_roll, final_defense, damage, ended, after]
	playback.sync_state(state)
	_check.call(Visual.is_battle_ending(q.current_event(), q.pending_events()) and playback.lingering_battle.hpB == 0, "pending ending retains patched battle")
	_check.call(Visual.visual_battle_hp(playback.lingering_battle, "b", q.pending_events()) == 3, "fatal damage held before playback")
	state.lastEvents = []
	playback.sync_state(state)
	q.advance(640 + 640)
	_check.call(Visual.visual_battle_hp(playback.lingering_battle, "b", q.pending_events()) == 0, "final HP survives empty broadcast")
	q.advance(q.remaining_ms())
	_check.call(q.current_event() == ended and Visual.is_battle_ending(ended, q.pending_events()) and not playback.lingering_battle.is_empty(), "battle lingers throughout battleEnded")
	q.advance(q.remaining_ms())
	_check.call(q.current_event() == after and not Visual.is_battle_ending(after, []) and playback.lingering_battle.is_empty(), "battle leaves before subsequent reward completes")

	playback.reset()
	q.enqueue([start, final_roll, final_defense, damage, ended])
	playback.drain()
	timeline = Visual.battle_timeline(q.seen_events())
	_check.call(Visual.visual_roll("attack", timeline, q.pending_events()) == final_roll and Visual.visual_roll("defense", timeline, q.pending_events()) == final_defense, "skipping a killing blow preserves both rolls")
	q.enqueue([{"id": 11, "type": "battleStarted"}])
	timeline = Visual.battle_timeline(q.seen_events())
	_check.call(timeline == [q.current_event()] and Visual.visual_roll("attack", timeline, []).is_empty(), "new battle cuts previous rolls from the timeline")
	_check.call(Visual.battle_timeline([final_roll, ended]) == [final_roll, ended], "retain entire window when start is outside seen")


func test_captions() -> void:
	var playback := Playback.new()
	var state := {"message": {"text": "final"}, "lastEvents": [
		{"id": 1, "type": "turnStarted"}, {"id": 2, "type": "narration", "text": "first"},
		{"id": 3, "type": "narration", "text": "second"}, {"id": 4, "type": "movementRolled"},
	]}
	playback.sync_state(state)
	_check.call(playback.dock_message(state) == "final", "message before first caption")
	_check.call(not playback.advance(20), "partial frame needs no render")
	_check.call(playback.advance(300) and playback.dock_message(state) == "first", "narration becomes caption at promotion")
	playback.advance(840)
	_check.call(playback.queue.current_event().id == 4 and playback.dock_message(state) == "second", "long frame retains last crossed narration")
	playback.advance(700)
	_check.call(not playback.is_playing() and playback.dock_message(state) == "final", "natural completion restores authoritative message")
	playback.reset()
	state.lastEvents = [{"id": 1, "type": "turnStarted"}]
	playback.sync_state(state)
	_check.call(playback.dock_message(state) == "final", "reset clears old caption")
