extends RefCounted

const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Beats = preload("res://scripts/client/playback/event_beats.gd")
const Route = preload("res://scripts/client/playback/movement_route.gd")

var _check: Callable
var _playback := Playback.new()
var _clock := Beats.new()
var _hits := []


func _init(check: Callable) -> void:
	_check = check
	_playback.queue.event_completed.connect(_clock.completed)
	_playback.queue.restarted.connect(_clock.reset)
	_clock.reached.connect(_beat)


func _beat(id: int, cue: StringName, step: int) -> void:
	_hits.append([id, cue, step])


func run() -> void:
	_dice_and_claw()
	_double_rolls()
	_movement()
	_receipts()
	_public_effects()
	_privacy()


func _begin(events: Array, phase := {}, viewer := "a", side := "") -> void:
	_playback.reset()
	_clock.reset()
	_hits.clear()
	var state := {"lastEvents":events, "phase":phase, "activePlayerId":"a"}
	var snapshot: Dictionary = state.duplicate(true)
	_playback.sync_state(state)
	_clock.present(_playback.queue, viewer, side)
	_playback.sync_state(state)
	_clock.present(_playback.queue, viewer, side)
	_check.call(state == snapshot, "节奏标记不回写快照 " + events.front().type)


func _tick(ms: float, viewer := "a", side := "") -> void:
	_playback.advance(ms)
	_clock.present(_playback.queue, viewer, side)
	_clock.present(_playback.queue, viewer, side)


func _dice_and_claw() -> void:
	for kind in ["attackRolled", "defenseRolled"]:
		_begin([{"type":kind, "id":1, "dice":[], "side":"b", "total":0}])
		_tick(1000)
		_check.call(_hits.is_empty(), "无骰回合不播放骰子落地音 " + kind)
	for rate in [1, 2]:
		_begin([{"type":"movementRolled","id":1}])
		_tick((224.0 / rate - 1) * rate)
		_check.call(_hits == [[1, &"roll", 0]], "移动骰起滚只响一次，落定前无第二拍")
		_tick(rate)
		_check.call(_hits == [[1, &"roll", 0], [1, &"land", 0]], "移动骰在 %d ms 落定" % (224 / rate))
		_tick(510)
		_check.call(_hits.size() == 2, "落定后跨帧不补旧拍")
		for amount in [8, 0]:
			_begin([{"type":"battleDamage","id":2,"targetSide":"a","abilitySource":"dragon","amount":amount}])
			_tick((140.0 / rate - 1) * rate)
			_check.call(_hits == [[2, &"claw", 0]], "未落爪不重击")
			_tick(rate)
			_check.call(_hits == [[2, &"claw", 0], [2, &"clawHit" if amount else &"zero", 0]],
				"龙爪在 %d ms 落地，零伤没有重击" % (140 / rate))
	_begin([{"type":"battleDamage","id":1,"targetSide":"a","amount":8}])
	_check.call(_hits == [[1, &"impact", 0]], "没有公开技能来源按普通命中处理")
	_begin([{"type":"attackRolled","id":1}, {"type":"defenseRolled","id":2}])
	_tick(670)
	_check.call(_hits == [[1, &"land", 0]], "长帧跨出当前骰，只补刚跨过的落定")
	_tick(180)
	_check.call(_hits == [[1, &"land", 0], [2, &"land", 0]], "下一骰正常揭晓")
	_begin([{"type":"attackRolled","id":1}, {"type":"defenseRolled","id":2}])
	_tick(3000)
	_check.call(_hits.is_empty(), "极长帧不连放历史音效")
	_begin([{"type":"movementRolled","id":1}])
	_playback.drain()
	_tick(1000)
	_check.call(_hits == [[1, &"roll", 0]], "跳过不补落定")


func _double_rolls() -> void:
	var pair := {"mode":"highest", "attempts":[[2],[4]], "selected":[1]}
	var group := {"dice":[4], "sum":4}
	for nested in [false, true]:
		if nested:
			group.perDie = pair
		var roll := {"type":"attackRolled","id":1,"prophecy":{"attempts":[group, group],"selected":0}}
		_begin([roll])
		var times := [150, 435, 1020, 1305] if nested else [200, 580]
		var elapsed := 0
		for i in times.size():
			_tick(times[i] - elapsed - 1)
			_check.call(_hits.size() == i, "落定前不响")
			_tick(1)
			elapsed = times[i]
			_check.call(_hits.size() == i + 1 and _hits.back() == [1, &"land", i+1], "每次真实落骰只响一次")
		_tick(_playback.queue.remaining_ms())
		_check.call(_hits.size() == times.size(), "整组比较和最终合计不再落骰")
	_begin([{"type":"defenseRolled","id":1,"perDie":pair}])
	_tick(600)
	_check.call(_hits == [[1, &"land", 2]], "长帧只报告最后一次落骰")
	_playback.drain()
	_tick(1000)
	_check.call(_hits.size() == 1, "跳过双掷不补播")


func _movement() -> void:
	var tiles := []
	for i in 10:
		tiles.append({"id":i, "type":"empty", "region":"foothill"})
	for rate in [1, 2]:
		var walk := {"type":"playerMoved","id":1,"from":4,"to":1,"steps":-3}
		var retiring := Route.new(tiles, walk, -3)
		_begin([walk])
		while _playback.is_playing():
			_playback.advance(16 * rate)
			retiring.sample(_playback.queue.progress())
			_clock.present(_playback.queue, "a", "", Vector2i(retiring.passed, absi(retiring.steps)))
		_check.call(_hits == [[1, &"step", 1], [1, &"step", 2], [1, &"step", 3]],
			"%d 倍速逐格后退只在实际跨格时报告，每格一次" % rate)
	for n in [0, 8]:
		var move := {"type":"playerMoved","id":1,"from":0,"to":4,"steps":n}
		var route := Route.new(tiles, move, n)
		_begin([move])
		for ms in [500, 80, 850, 80]:
			_playback.advance(ms)
			route.sample(_playback.queue.progress())
			var motion := Vector2i(route.passed, absi(route.steps))
			_clock.present(_playback.queue, "a", "", motion)
			_clock.present(_playback.queue, "a", "", motion)
		if n == 0:
			_check.call(_hits.is_empty(), "传送不补脚步")
		else:
			_check.call(route.steps == 4 and _hits == [[1, &"step", 1], [1, &"step", 4]],
				"过门实际走四格，跳帧时保留最新一步和终点")


func _receipts() -> void:
	var pay := {"type":"goldChanged", "playerId":"a", "id":1, "from":100, "to":40, "reason":"forge"}
	_begin([pay], {"kind":"forge","forge":{"playerId":"a","receipt":{"evolvedFrom":"oniBlade"}}})
	_tick(899)
	_check.call(_hits.is_empty(), "落锤前静默")
	_tick(1)
	_tick(600)
	_check.call(_hits == [[1, &"forge", 0], [1, &"awaken", 0]], "同一加工回执分别在落锤和揭晓时触发")
	_begin([pay.merged({"reason":"event"}, true)], {"kind":"casino","casino":{"playerId":"a","spins":1,"result":{"kind":"equipment"}}})
	_tick(1803)
	_check.call(_hits.is_empty(), "轮盘停针前没有结果音")
	_tick(1)
	_check.call(_hits == [[1, &"wheel", 0]], "停针点只触发一次")
	var give := {"id":2, "type":"scrollTransferred","reason":"trade"}
	var take := {"id":3, "type":"equipmentTransferred","reason":"trade"}
	for events: Array in [[pay.merged({"reason":"trade"}, true),give,take], [give,take]]:
		_begin(events)
		_tick(380)
		_check.call(_hits == [[events[0].id, &"trade", 0]], "多项成交含零时长转移也只确认一次")
	_begin([pay.merged({"reason":"shop"}, true), {"id":2,"type":"playerHpChanged","reason":"shop","from":1,"to":5}])
	_tick(380)
	_check.call(_hits == [[1, &"buy", 0]], "购买治疗只有一次成交提示")
	_begin([{"id":1,"type":"battleEnded","outcome":"playerLost"},
		{"id":2,"type":"playerHpChanged","reason":"defeatRecovery","from":0,"to":10}])
	_tick(700)
	_check.call(_hits == [[1, &"defeat", 0]], "败退或原地复活的生命恢复不追加治疗声")
	var gold := pay.merged({"reason":"pveReward","to":150}, true)
	_begin([gold, gold.merged({"id":2}, true)])
	_tick(380)
	_check.call(_hits == [[1, &"coin", 0]], "同一批金币合并")
	var blessing := {"id":2,"type":"blessingGranted","kind":"gift"}
	_begin([gold, blessing])
	_tick(380)
	_check.call(_hits == [[1, &"coin", 0]], "一批金币和赐福奖励不重复提示")
	_begin([blessing], {"kind":"treasureReward","notice":{}})
	_check.call(_hits == [[2, &"chest", 0]], "直接开箱没有前置事件也只揭晓一次")
	_begin([gold], {"kind":"treasureReward","notice":{"revealAfterEventId":0}})
	_check.call(_hits == [[1, &"chest", 0]], "宝箱首次揭晓合并金币")
	_begin([{"id":1,"type":"battleEnded","outcome":"playerWon"}, {"id":2,"type":"playerFinished"}, {"id":3,"type":"gameOver"}])
	_check.call(_hits.is_empty(), "最后一战等待全员登顶")
	_tick(700)
	_check.call(_hits == [[3, &"finale", 0]], "终局与普通胜利互斥")
	_begin([{"id":1,"type":"playerFinished"}])
	_check.call(_hits.is_empty(), "单席登顶没有终局声")


func _public_effects() -> void:
	for reason: String in ["scrollSale", "equipmentSale"]:
		_begin([{"id":1,"type":"goldChanged","reason":reason,"from":10,"to":12}])
		_check.call(_hits == [[1, &"sell", 0]], "回收或售牌优先于金币入袋 " + reason)
	for sample: Array in [
		[{"type":"battleHealed", "hpBefore":1, "hpAfter":5}, &"heal"],
		[{"type":"playerHpChanged", "from":10, "to":12}, &"heal"],
		[{"type":"battleEnded", "outcome":"playerRetreated"}, &"retreat"],
		[{"type":"blessingGranted", "kind":"gift"}, &"blessing"],
		[{"type":"battleEnded", "outcome":"playerWon"}, &"victory"],
		[{"type":"battleEnded", "outcome":"playerLost"}, &"defeat"],
	]:
		_begin([sample[0].merged({"id":1})])
		_check.call(_hits == [[1, sample[1], 0]], "公开结算拍点 " + str(sample[1]))
	for silent: Dictionary in [
		{"type":"playerRetreated"}, {"type":"battleHealed","hpBefore":10,"hpAfter":10},
		{"type":"playerHpChanged","from":10,"to":9}, {"type":"goldChanged","reason":"event","from":10,"to":9},
		{"type":"scrollConsumed","playerId":"a","hidden":true,"kind":"might"},
		{"type":"blessingGranted","kind":"gift","hidden":true}, {"type":"narration","text":"拒绝交易"}, {"type":"unknown"},
	]:
		_begin([silent.merged({"id":1})])
		_check.call(_hits.is_empty(), "不预告成交、满血治疗或隐藏牌，也不把战败位移当主动撤退 " + silent.type)
	_begin([{"id":1,"type":"narration","text":"公开报价"},
		{"id":2,"type":"scrollTransferred","reason":"trade"}, {"id":3,"type":"equipmentTransferred","reason":"trade"}])
	_tick(420)
	_check.call(_hits == [[2, &"trade", 0]], "零时长交易在自然越过时保留一次回执")
	_begin([{"id":1,"type":"trapPlaced","kind":"pitfallTrap"}])
	_clock.reset()
	_playback.resume_from_snapshot()
	_tick(500)
	_check.call(_hits == [[1, &"trapSet", 0]] and _playback.queue.watermark() == 1, "回座不清除队列水位或补播旧拍")


func _privacy() -> void:
	for viewer in ["a","b","c"]:
		_begin([{"id":1,"type":"gameStarted","starterId":"b"}], {}, viewer)
		_check.call(_hits.size() == (1 if viewer == "b" else 0), "先手提示只给对应席")
		_begin([{"id":1,"type":"turnStarted","playerId":"a"}], {}, viewer)
		_check.call(_hits.size() == (1 if viewer == "a" else 0), "交接只提醒新行动席")
		_begin([{"id":1,"type":"battleEnded","outcome":"pvpDecided","winnerSide":"b"}], {}, viewer, viewer if viewer != "c" else "")
		_check.call(_hits == ([] if viewer == "c" else [[1, &"victory" if viewer == "b" else &"defeat", 0]]),
			"旁观者无私人胜负音，参战者只听各自结果")
	_begin([{"id":1,"type":"scrollConsumed","playerId":"a"}, {"id":2,"type":"scrollConsumed","playerId":"b","kind":"might"}])
	_tick(440)
	_check.call(_hits.is_empty(), "暗牌及被消耗的非行动者手牌均不提示")
	_begin([{"id":1,"type":"scrollConsumed","playerId":"a","kind":"might"}, {"id":2,"type":"scrollConsumed","playerId":"a","kind":"might"}])
	_tick(100)
	_check.call(_hits == [[1, &"cast", 0]], "公开连打只展卷一次")
	_begin([{"id":1,"type":"trapPlaced","kind":"pitfallTrap"},{"id":2,"type":"trapTriggered","kind":"pitfallTrap"}])
	_tick(0)
	_check.call(_hits == [[1, &"trapSet", 0], [2, &"trapSnap", 0]], "布置和触发分开，触发不误播展卷")
