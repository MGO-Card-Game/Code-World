extends "res://tests/support/action_case.gd"

const Battle = preload("res://scripts/client/ui/battle/battle_panel.gd")
const ScrollCardNode = preload("res://scripts/client/ui/common/scroll_card.gd")
const Outcome = preload("res://scripts/client/ui/overlays/outcome_overlay.gd")
const A := "player1"
const B := "player2"
const C := "player3"

var panel: Battle
var outcome: Outcome
var room: Dictionary
var candidates := {
	A: {"beforeAttackRoll": ["scroll-1"], "beforeDefenseRoll": []},
	B: {"beforeAttackRoll": ["scroll-5"], "beforeDefenseRoll": ["scroll-3", "scroll-4"]},
}
var battle := {
	"kind": "pvp", "aPlayerId": A, "bPlayerId": B, "round": 1, "attacker": "a",
	"initiativeA": 5, "initiativeB": 2, "hpA": 16, "hpB": 15,
	"scrollsUsedA": 0, "scrollsUsedB": 0, "enemyAttacksPerformed": 0, "nextPlayerAttackPenalty": 0,
	"log": ["青岚取得先攻"], "choiceA": {"status": "pending"}, "choiceB": {"status": "pending"},
	"tileIndex": 1, "pvpResume": "turnComplete",
}


func _init(check_fn: Callable, scene: Node, fixture: Dictionary) -> void:
	super(check_fn, scene, fixture)
	panel = main.battle_panel
	outcome = main.outcome_overlay
	state.players[A].scrolls = [{"kind": "might", "instanceId": "scroll-1"}, {"kind": "plunder", "instanceId": "scroll-2"}]
	state.players[A].equipment = [{"kind": "sword", "instanceId": "equipment-1"}]
	state.playerDerived[A].attack = 5
	state.players[B].scrolls = [
		{"kind": "guard", "instanceId": "scroll-3"}, {"kind": "guard", "instanceId": "scroll-4"},
		{"kind": "heavyStrike", "instanceId": "scroll-5"},
	]
	state.players[C] = state.players[B].merged({"id": C, "name": "白云", "scrolls": [], "position": 0}, true)
	state.turnOrder.append(C)
	state.playerDerived[C] = state.playerDerived[B].duplicate()
	state.phase = {"kind": "battle", "battle": battle}
	state.erase("viewerPlayableScrollIds")
	var members := []
	for id: String in state.turnOrder:
		members.append({"seat": id, "name": state.players[id].name, "connected": true})
	room = {"code": "PVPTA", "status": "playing", "hostSeat": A, "capacity": 3, "members": members}


func _broadcast(viewer: String) -> void:
	# Supply a fresh wire view even when only the receiving seat changes.
	var view := _seat_view(viewer)
	if view.phase.kind == "battle":
		if viewer in candidates:
			view.viewerPlayableScrollIds = candidates[viewer]
		for side: String in ["a", "b"]:
			var choice := "choice" + side.to_upper()
			if viewer != battle[side + "PlayerId"] and battle[choice].status != "pending":
				view.phase.battle[choice] = {"status": "submitted"}
	room.seat = viewer
	room.state = view
	_send_room(room)


func run() -> void:
	main.router.dispatch_callable = _capture
	_test_oni_journal()
	_test_kings_ring_journal()
	_test_scroll_journal()
	_test_spear_journal()
	_test_choices()
	_test_handover()
	var before_last_hit := state.duplicate(true)
	_test_ending(false)
	# 同一帧跨过战斗尾声时，空格只加速战斗，剩余旁白按原来的 1× 推进。
	room.code = "PVPTC"
	state = before_last_hit.duplicate(true)
	_broadcast(A)
	_play_to_battle_end()
	var space := InputEventKey.new()
	space.keycode = KEY_SPACE
	space.pressed = true
	main.get_viewport().push_input(space, true)
	main._process(0.4)
	check.call(not panel.visible and outcome.visible and not main.playback_speed.button_pressed
		and is_equal_approx(main.playback.queue.remaining_ms(), 370.0), "长帧跨出战斗后旁白只前进剩余的 50 ms")
	space.pressed = false
	main.get_viewport().push_input(space, true)
	# Replay the final broadcast in a fresh room and skip battleEnded.
	room.code = "PVPTB"
	state = before_last_hit
	_broadcast(A)
	_test_ending(true)
	state.phase = {"kind": "turnComplete"}
	state.players[A].gold = 56
	state.players[B].gold = 64
	state.viewerPlayableScrollIds = {"map": ["scroll-2"]}
	state.erase("pvpPenaltyAmounts")
	state.lastEvents = []
	_broadcast(A)
	check.call(not main.overlay_host.visible and main.router.end_turn.is_visible_in_tree(), "penalty exit restores board")
	_test_public_casts()


func _test_spear_journal() -> void:
	for pair in [false, true]:
		var journal := Battle.Journal.new()
		var roll := {"id":1, "type":"attackRolled", "side":"a", "sides":4, "dice":[3,3] if pair else [1,4],
			"die":12 if pair else 4, "pairMultiplier":2, "base":5, "flatBonus":3, "total":20 if pair else 12}
		journal.sync(1, A, {"a":"甲","b":"乙"}, [roll], {}, [], [], 1.0, 1)
		var formula := "攻击总值 20 = 攻击 5 + 骰点总值 12 + 修正 3 · 2D4（对子 (3 + 3) × 2）" if pair else "攻击总值 12 = 攻击 5 + 骰点总值 4 + 修正 3 · 2D4（取高(1, 4)）"
		check.call(journal.full_text().contains(formula), "战报按幸运之枪规则解释两颗骰点")


func _test_oni_journal() -> void:
	var journal := Battle.Journal.new()
	var events := [
		{"id":1, "type":"attackRolled", "side":"a", "dice":[3], "base":8, "total":11},
		{"id":2, "type":"defenseRolled", "side":"b", "dice":[3], "base":5, "flatBonus":1, "total":9},
		{"id":3, "type":"battleDamage", "targetSide":"b", "amount":8, "effectiveDefense":3, "hpBefore":20, "hpAfter":12},
	]
	journal.sync(1, A, {"a":"甲","b":"乙"}, events, {}, [], [], 1.0, 1)
	check.call(journal.full_text().contains("防御总值 9 = 防御 5 + 骰点总值 3 + 修正 1")
		and journal.hit.detail == "里·鬼切 · 攻击总值 11 − 实际抵扣 3 = 8", "战报保留原防御骰明细，按实际抵扣解释里·鬼切伤害")


func _test_kings_ring_journal() -> void:
	for high in [true, false]:
		var journal := Battle.Journal.new()
		var note := "王者之戒全部高点，无视防御总值" if high else "王者之戒出现低点，本次攻击不造成伤害"
		var amount := 9 if high else 0
		var total := 9 if high else 8
		var hit := {"id":3,"type":"battleDamage","targetSide":"b","amount":amount,"hpBefore":20,
			"hpAfter":20 - amount,"attackNote":note}
		if high:
			hit.merge({"effectiveDefense":0,"ignoreDefensePercent":100})
		else:
			hit.preventAttackDamage = true
		var events := [
			{"id":1,"type":"attackRolled","side":"a","dice":[total - 5],"base":5,"total":total},
			{"id":2,"type":"defenseRolled","side":"b","dice":[6],"base":5,"total":11}, hit]
		var authority := [note + "。甲 攻击总值 %d 对 防御总值 11，乙受到 %d 点伤害。" % [total,amount]]
		journal.sync(1, A, {"a":"甲","b":"乙"}, events, events[0], [], authority, 0.0, 1)
		check.call("王者之戒" not in journal.full_text(), "未揭晓前不显示戒指判定")
		journal.sync(1, A, {"a":"甲","b":"乙"}, events, {}, [], authority, 1.0, 1)
		var report := journal.full_text()
		check.call(report.count(note) == 1 and "舍身斩" not in report and "里·鬼切" not in report
			and "补充记录" not in report and journal.hit.paired
			and ("实际抵扣 0" in report if high else journal.hit.kind == &"zero" and journal.hit.floating == "0"),
			"战报解释戒指来源，低点不显示格挡，高点仅忽略抵扣")


func _test_scroll_journal() -> void:
	var journal := Battle.Journal.new()
	var names := {"a":"甲","b":"乙"}
	var roll := {"id":1,"type":"attackRolled","side":"a","dice":[6,4],"sides":6,"base":5,"die":10,"total":15,
		"prophecy":{"attempts":[{"dice":[1,6],"sum":7},{"dice":[6,4],"sum":10}], "selected":1}}
	var events := [
		roll,
		{"id":2,"type":"defenseRolled","side":"b","dice":[5],"base":2,"total":3,"beforeSunder":7},
		{"id":3,"type":"battleDamage","targetSide":"b","effectiveDefense":0,"ignoreDefensePercent":100,"amount":15,"hpBefore":10,"hpAfter":0},
		{"id":4,"type":"battleDamage","targetSide":"a","sacrificialSlash":true,"opponentDefeated":true,"amount":3,"hpBefore":2,"hpAfter":0},
	]
	var notes := ["卸甲使防御总值从 7 降至 3。", "甲使用舍身斩，自己受到 3 点伤害。"]
	journal.sync(1, A, names, events, {}, [], notes, 1.0, 1)
	var report := journal.full_text()
	check.call("补充记录" not in report, "已解释的卸甲和舍身斩受击不再追加相同文字")
	check.call(report.contains("预言 [1, 6] 共 7 点 / [6, 4] 共 10 点，选第 2 组")
		and report.contains("卸甲前防御总值 7") and report.contains("减半后 3")
		and report.contains("舍身斩 · 攻击总值 15") and "里·鬼切" not in report
		and report.contains("双方同时倒下，出牌者落败") and not journal.hit.paired, "预言两组、卸甲、舍身斩的独立受击和双倒判负均可查")
	journal.reset()
	for i in 2:
		journal.sync(1, A, names, [], {}, [], [], 1.0, 2, [roll])
	check.call(journal.full_text().count("预言") == 1 and journal.hit.is_empty() and journal.attack.is_empty(),
		"回座只补录上一轮结果一次，不污染本轮攻防")


func _test_public_casts() -> void:
	for viewer: String in [A, B, C]:
		room.code = "CAST" + viewer
		state.phase = {"kind": "battle", "battle": battle}
		state.lastEvents = [
			{"id": 1, "type": "scrollConsumed", "playerId": A, "kind": "might"},
			{"id": 2, "type": "scrollConsumed", "playerId": B, "kind": "guard"},
			{"id": 3, "type": "battleEnded", "outcome": "pvpDecided", "winnerSide": "b"},
		]
		_broadcast(viewer)
		check.call(panel.side_a.cast_name.text == "力量卷轴" and panel.side_a.cast.visible and not panel.side_b.cast.visible, "A's first public cast is visible to " + viewer)
		if viewer == C:
			panel.minimize.pressed.emit()
			check.call(main.router.restore.has_focus() and not main.roster._cards[C].disabled and not main.roster.cast.visible,
				"收起观战期间，亮牌不遮盖棋盘或锁定旅者头像")
			main.router.restore.pressed.emit()
			check.call(panel.minimize.has_focus(), "观战恢复后聚焦收起入口，不聚焦战斗操作")
		main._process(main.playback.queue.remaining_ms() / 1000.0 / main._presentation_rate)
		check.call(panel.cast.badges.get(A, []) == ["might"] and panel.cast.cards[0].card_name == "护盾卷轴",
			"防守方亮牌时保留已公开的攻方卷轴 " + viewer)
		check.call(panel.side_b.cast_name.text == "护盾卷轴" and panel.side_b.cast.visible and not panel.side_a.cast.visible, "B's next public cast is visible to " + viewer)
		main._process(main.playback.queue.remaining_ms() / 1000.0 / main._presentation_rate)
		check.call(not panel.cast.visible and panel.cast.badges.is_empty(), "战斗结束清理出牌 " + viewer)
		if viewer == C:
			check.call(main.audio.event_audio.latest.event_id == 2, "spectator hears neither winner nor loser cue")
		else:
			var sound = main.audio.event_audio.VICTORY if viewer == B else main.audio.event_audio.DEFEAT
			check.call(main.audio.event_audio.latest.stream == sound, "PvP outcome matches the receiving seat")
	main._skip_playback()


func _check_private_text() -> void:
	var visible_text := PackedStringArray()
	for control in main.find_children("*", "Control", true, false):
		if control.is_visible_in_tree():
			visible_text.append(control.tooltip_text)
			visible_text.append(control.accessibility_name)
			visible_text.append(control.accessibility_description)
			if control is Label or control is Button:
				visible_text.append(control.text)
	var shown := "\n".join(visible_text)
	for secret: String in ["力量卷轴", "搜刮", "scroll-1", "scroll-2"]:
		check.call(not shown.contains(secret), "%s cannot see A's private card %s" % [room.seat, secret])


func _check_waiting_for(player_name: String) -> void:
	check.call(panel.beat_text.is_visible_in_tree() and panel.beat_text.text.ends_with("等待%s选牌" % player_name), "waiting for " + player_name)
	check.call(panel.hand.get_child_count() == 0 and not panel.confirm.is_visible_in_tree(), "waiting seat has no hand or submit")


func _test_choices() -> void:
	_broadcast(A)
	var clock = main.audio.event_audio.beats
	var cues := []
	var observe := func(id: int, key: StringName, index: int) -> void: cues.append([id, key, index])
	clock.reached.connect(observe)
	var snapshot: Dictionary = main._current_room.state
	var before := snapshot.duplicate(true)
	var active := Battle.BattleView.new(snapshot, A, main.playback, false)
	var observer := Battle.BattleView.new(snapshot, C, main.playback, false)
	check.call(active.mine and active.cards.keys() == ["scroll-1"] and not active.can_minimize
		and not observer.mine and observer.cards.is_empty() and observer.can_minimize
		and active.draft_key != observer.draft_key and snapshot == before, "参战者和旁观者派生独立待办，读取不改写快照")
	var tune: AudioStreamPlayback = main.audio.battle_music.get_stream_playback()
	check.call(tune != null and main.audio.battle_music.stream in main.audio.battle_music.TRACKS, "PvP 从共用战斗曲库选曲")
	var color := Color.from_string(state.players[B].color, Color.WHITE)
	var expected := Battle.Sprites.battle_traveler(color).get_image()
	expected.flip_x()
	check.call(not panel.side_b.portrait.flip_h and panel.side_b.portrait.texture.get_image().get_data() == expected.get_data(), "right PvP traveler faces left through exactly one pixel flip")
	check.call(panel.hand.get_child_count() == 1 and panel.hand.get_child(0).card_name == "力量卷轴", "A sees only attack candidate")
	for viewer: String in [B, C]:
		_broadcast(viewer)
		if viewer == B:
			check.call(not panel.minimize.visible, "相遇战的防守方等待时也不能隐藏战斗")
			check.call(main.audio.battle_music.get_stream_playback() == tune, "PvP 交接操作席不换战斗曲")
		else:
			main.audio.battle_music._process(0.5)
			check.call(main.audio.battle_music.stream_paused, "旁观者不播放参战者的音乐")
		check.call(panel.side_a.actor_name == "青岚" and panel.side_b.actor_name == "白石" and not panel.opening.visible, "PvP seats and spectators retain the same matchup without replaying names")
		_check_waiting_for("青岚")
		_check_private_text()
	check.call(panel.minimize.is_visible_in_tree(), "相遇战第三席可暂时隐藏")
	panel.minimize.pressed.emit()
	_broadcast(C)
	check.call(main.router.restore.is_visible_in_tree() and not panel.visible, "相遇战重复广播保留观战者选择")
	_broadcast(A)
	check.call(panel.is_visible_in_tree() and not panel.minimize.visible and not main.router.restore.visible, "切回进攻方恢复出牌")
	panel.hand.get_child(0).pressed.emit()
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "a", "instanceIds": ["scroll-1"]})
	panel.confirm.pressed.emit()
	check.call(panel.confirm.disabled and panel.hand.get_child(0).disabled and actions.size() == 1, "PvP 点击后立即锁定手牌和确认键，收到回包前不重复提交")
	battle.choiceA = {"status": "chosen", "instanceIds": ["scroll-1"]}
	_broadcast(A)
	_check_waiting_for("白石")
	_broadcast(C)
	_check_waiting_for("白石")
	_check_private_text()
	_broadcast(B)
	check.call(room.state.phase.battle.choiceA == {"status": "submitted"} and panel.journal_note.is_visible_in_tree() and panel.journal_note.text == "对方已提交", "B sees only A's submission status")
	check.call(panel.hand.get_child_count() == 2, "B sees only two defense candidates")
	for card: ScrollCardNode in panel.hand.get_children():
		check.call(card.card_name == "护盾卷轴", "defense choice belongs to B")
	_check_private_text()
	panel.hand.get_child(1).pressed.emit()
	panel.hand.get_child(0).pressed.emit()
	_broadcast(B)
	check.call(panel.count_badge.visible and panel.count_badge.text == "2" and panel.confirm.accessibility_name == "出牌并提交" and panel.hand.get_child(0).button_pressed and panel.hand.get_child(1).button_pressed, "B keeps multi-select draft on rebroadcast")
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "b", "instanceIds": ["scroll-4", "scroll-3"]})
	clock.reached.disconnect(observe)
	check.call(cues.is_empty() and not main.audio.event_audio.playing(), "攻防秘密提交、切席和重复状态均无类型或数量提示")


func _test_handover() -> void:
	battle.merge({"round": 2, "attacker": "b", "hpB": 13, "choiceA": {"status": "pending"},
		"scrollsUsedA": 1, "scrollsUsedB": 2}, true)
	state.players[A].scrolls.pop_front()
	state.players[B].scrolls = [state.players[B].scrolls.back()]
	candidates[A].beforeAttackRoll = []
	candidates[B].beforeDefenseRoll = []
	state.lastEvents = [
		{"id": 1, "type": "attackRolled", "side": "a", "die": 4, "dice": [4], "sides": 6, "base": 4, "flatBonus": 3, "total": 11},
		{"id": 2, "type": "defenseRolled", "side": "b", "die": 1, "dice": [1], "sides": 6, "base": 2, "flatBonus": 6, "total": 9},
		{"id": 3, "type": "battleDamage", "targetSide": "b", "amount": 2, "hpBefore": 15, "hpAfter": 13, "hpMax": 18},
		{"id": 4, "type": "battleRoundAdvanced", "fromRound": 1, "fromAttacker": "a", "round": 2, "attacker": "b"},
	]
	_broadcast(B)
	for event: Dictionary in state.lastEvents:
		check.call(main.playback.queue.current_event().type == event.type, "playing " + event.type)
		var pending: Array = main.playback.queue.pending_events().duplicate(true)
		var frame := Battle.BattleView.new(main._current_room.state, B, main.playback, false)
		var handover: bool = event.type == "battleRoundAdvanced"
		check.call(frame.shown_round == (2 if handover else 1) and frame.attacker == ("b" if handover else "a")
			and frame.choosing_side.is_empty() and main.playback.queue.pending_events() == pending,
			"逐拍读取可见回合与攻方，未交接前不开放操作或推进队列 " + event.type)
		var attacker := panel.side_b if handover else panel.side_a
		var defender := panel.side_a if handover else panel.side_b
		var round_text := "第 2 轮" if handover else "第 1 轮"
		check.call(panel.log_text.text.get_slice("\n", 0) == round_text and attacker.is_attacking and not defender.is_attacking and not panel.confirm.visible,
			"攻守交接与回合号同步，动画结束前仍锁定操作 " + event.type)
		check.call(attacker.attack_ring_visible and not defender.attack_ring_visible and attacker.inspect_button.tooltip_text == attacker.actor_name + " · 攻击方" and defender.inspect_button.accessibility_description == defender.actor_name + " · 防守方", "PvP ring and accessible roles during " + event.type)
		main._process(main.playback.queue.remaining_ms() / 1000.0)
	check.call(panel.log_text.text.begins_with("第 2 轮\n第 1 轮\n") and panel.side_b.is_attacking and panel.side_b.inspect_button.accessibility_description == "白石 · 攻击方" and not panel.opening.visible, "round two begins with B attacking and the intro dismissed")
	_broadcast(B)
	check.call(not panel.opening.visible and not panel.initiative.visible and not panel.is_processing(), "a repeated round-two broadcast keeps both names dismissed")
	check.call(panel.hand.get_child_count() == 1 and panel.hand.get_child(0).card_name == "痛击" and panel.confirm.accessibility_name == "直接掷骰" and not panel.count_badge.visible, "B starts round two with clean attack draft")
	panel.hand.get_child(0).pressed.emit()
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "b", "instanceIds": ["scroll-5"]})
	battle.choiceB = {"status": "chosen", "instanceIds": ["scroll-5"]}
	state.lastEvents = []
	_broadcast(A)
	_press(panel.confirm, {"type": "submitScrollChoice", "side": "a", "instanceIds": []})


func _play_to_battle_end(viewer := A) -> void:
	state.phase = {"kind": "pvpPenalty", "penalty": {"winnerId": B, "loserId": A, "tileIndex": 1, "retreatSteps": 5, "resume": "turnComplete"}}
	state.pvpPenaltyAmounts = {"gold": 14, "hp": 5, "scroll": 1}
	state.players[B].hp = state.players[B].maxHp - 5
	state.players[B].scrolls = []
	state.lastEvents = [
		{"id": 5, "type": "battleDamage", "targetSide": "a", "hpBefore": 16, "hpAfter": 0, "amount": 16, "hpMax": 18},
		{"id": 6, "type": "battleEnded", "battleKind": "pvp", "winnerSide": "b", "outcome": "pvpDecided"},
		{"id": 7, "type": "narration", "text": "白石选择战利品。"},
	]
	_broadcast(viewer)
	check.call(panel.is_visible_in_tree() and not outcome.visible, "killing blow holds battle over penalty")
	main._process(main.playback.queue.remaining_ms() / 1000.0)
	check.call(main.playback.queue.current_event().type == "battleEnded" and panel.visible and not outcome.visible, "battleEnded owns full slot")
	check.call(not panel.side_a.attack_ring_visible and not panel.side_b.attack_ring_visible and not panel.side_a.is_attacking and not panel.side_b.is_attacking, "battleEnded clears the attack stance for both PvP seats")
	var audio = main.audio.event_audio
	check.call(audio.latest.stream == (audio.DEFEAT if viewer == A else audio.VICTORY), "相遇战音效按胜负区分")


func _test_ending(skip: bool) -> void:
	_broadcast(B)
	_play_to_battle_end(B)
	main.playback_speed.button_pressed = true
	if skip:
		main._skip_playback()
	else:
		# 350 ms ends the battle at 2×. The last 50 ms advances map narration by another 100 ms.
		main._process(0.4)
		check.call(is_equal_approx(main.playback.queue.remaining_ms(), 320.0), "a frame crossing out of combat keeps the selected speed")
	main.playback_speed.button_pressed = false
	check.call(not panel.visible and outcome.is_visible_in_tree(), "penalty revealed after battleEnded")
	check.call(outcome.kicker.text == "相遇战结算" and outcome.title.text == "白石选择战利品"
		and outcome.details.text == "青岚已后退 5 格。双方生命已回溯，消耗的卷轴不返还。"
		and outcome.art.player.id == B and outcome.art.opponent.id == A, "胜者面板展示败退格数和正确的双方立绘")
	if skip:
		check.call(not outcome.loss.gold.disabled, "跳过演出后可立即领取")
		outcome.loss.gold.pressed.emit()
		_press(outcome.loss.confirm, {"type": "choosePvpPenalty", "choice": "gold"})
		return
	actions.clear()
	for button: Button in [outcome.loss.confirm, outcome.loss.gold, outcome.loss.life, outcome.loss.scroll]:
		check.call(button.disabled, "旁白播放时不能领取")
		button.pressed.emit()
	check.call(actions.is_empty(), "锁定期间不提交战利品")
	main._process(main.playback.queue.remaining_ms() / 1000.0)
	_test_penalty_options()


func _test_penalty_options() -> void:
	var picker := outcome.loss
	var choices := ["gold", "scroll", "hp"]
	var buttons := [picker.gold, picker.scroll, picker.life]
	check.call(picker.gold.accessibility_name.contains("14 金币") and picker.life.accessibility_name.contains("5 点生命") and picker.confirm.disabled
		and picker.scroll.accessibility_name.contains("随机 1 张") and not picker.description.visible and not picker.list.visible and picker.scrolls._buttons.is_empty(),
		"仅展示三种战利品，没有装备或指定卷轴选项")
	for i in buttons.size():
		actions.clear()
		buttons[i].pressed.emit()
		_broadcast(B)
		check.call(actions.is_empty() and buttons[i].button_pressed and not picker.confirm.disabled, "重复广播保留选择，不提前领取")
		_press(picker.confirm, {"type":"choosePvpPenalty","choice":choices[i]})
	state.players[A].gold = 0
	state.players[A].scrolls = []
	state.pvpPenaltyAmounts = {"gold":0, "hp":3, "scroll":0}
	_broadcast(B)
	check.call(picker.gold.visible and picker.gold.disabled and picker.scroll.visible and picker.scroll.disabled
		and not picker.life.disabled and picker.life.gain == "3 点生命", "金额不足或无牌时禁用，汲取显示实际点数")
	state.players[A].gold = 70
	state.pvpPenaltyAmounts = {"gold":14, "hp":0, "scroll":0}
	state.players[B].hp = state.players[B].maxHp
	_broadcast(B)
	check.call(picker.life.visible and picker.life.disabled and picker.life.hint == "你已满血" and not picker.gold.disabled and picker.confirm.disabled,
		"满血禁用汲取生命，清除已失效的选择")
	for viewer: String in [A, C]:
		_broadcast(viewer)
		check.call(outcome.waiting.is_visible_in_tree() and outcome.waiting.text == "等待白石选择战利品……"
			and not outcome.loss.visible and outcome.loss.scrolls._buttons.is_empty(), "败方和旁观者只能等待")
	state.players[A].gold = 0
	state.phase.penalty.merge({"waived": true, "waiveReason": "noPayable"})
	state.erase("pvpPenaltyAmounts")
	_broadcast(B)
	check.call(not outcome.visible and outcome.options.get_child_count() == 0, "败方只有装备时跳过领奖")
