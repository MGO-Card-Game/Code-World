extends RefCounted

const Queue = preload("res://scripts/client/playback/event_queue.gd")

var _check: Callable


func _init(check: Callable) -> void:
	_check = check


func _broadcast(client: Node, room: Dictionary) -> void:
	# WebSocket JSON decodes numbers as floats and creates a new object for every broadcast.
	client.room_changed.emit(JSON.parse_string(JSON.stringify(room)))


func test_scene(main: Node, state: Dictionary) -> void:
	var client := main.get_node("/root/GameClient")
	var room := {"code": "ANIM1", "seat": "player1", "hostSeat": "player1", "status": "playing", "state": state}
	_broadcast(client, room)
	var gate: Button = main.board.camera.get_child(0)
	var camp: Button = main.board.camera.get_child(1)
	var gate_id := gate.get_instance_id()
	var camp_id := camp.get_instance_id()
	var card = main.roster.players_list.get_child(0)
	var card_id: int = card.get_instance_id()
	var playable: Button = main.roster.hand_list.get_child(0)
	var die: Button = main.router.movement_die
	var speed: Button = main.playback_speed
	var hero: Dictionary = state.players.player1
	hero.position = 1
	hero.hp = 9
	hero.gold = 110
	hero.scrolls.append({"kind": "plunder", "instanceId": "reward"})
	state.viewerPlayableScrollIds.map.append("reward")
	state.phase = {"kind": "turnComplete"}
	state.message.text = "行动完成"
	var events := [
		{"id": 1, "type": "narration", "text": "旅者出发"},
		{"id": 2, "type": "movementRolled", "playerId": "player1", "value": 1},
		{"id": 3, "type": "playerMoved", "playerId": "player1", "from": 0, "to": 1},
		{"id": 4, "type": "playerHpChanged", "playerId": "player1", "from": 16, "to": 9},
		{"id": 5, "type": "goldChanged", "playerId": "player1", "from": 70, "to": 110},
		{"id": 6, "type": "scrollGranted", "playerId": "player1", "instanceId": "reward", "kind": "plunder"},
	]
	state.lastEvents = events
	_broadcast(client, room)
	_check.call(gate.has_node("player1") and gate.tooltip_text.contains("青岚") and not camp.has_node("player1"), "broadcast holds badge and tooltip before first frame")
	_check.call(card.hp_bar.value == 16 and card.tooltip_text.contains("金币 70"), "broadcast holds both stats before first frame")
	_check.call(main.roster.hand_list.get_child_count() == 2 and not playable.disabled and playable.accessibility_description.ends_with("等待演出结束"), "granted card absent and old hand inspectable during playback")
	_check.call(die.disabled and main.router.end_turn.disabled and speed.is_visible_in_tree() and not speed.disabled and speed.text == "1×", "speed remains available while primary actions are locked")
	_check.call(main.router.message.text == "旅者出发" and not main.router.presentation_ready(2), "first narration and phase gate sync immediately")
	main._process(0.100)
	_broadcast(client, room)
	_check.call(main.playback.queue.remaining_ms() == 320 and main.playback.queue.queue_length() == 6, "duplicate room broadcast preserves queue and elapsed time")
	state.lastEvents = []
	_broadcast(client, room)
	main._process(0.320)
	_check.call(main.playback.queue.current_event().type == "movementRolled" and gate.has_node("player1"), "rolling still holds starting tile")
	_check.call(not main.router.presentation_ready(2) and main.router.message.text == "旅者出发", "current boundary holds and caption persists")
	main._process(0.200)
	speed.button_pressed = true
	_check.call(main.playback.queue.remaining_ms() == 500 and main.playback.queue.watermark() == 6,
		"changing speed midway keeps the elapsed roll and event history")
	main._process(0.250)
	_check.call(gate.has_node("player1") and main.board.travel.visible, "move starts at source with a visible route")
	main._process(0.195)
	_check.call(not gate.has_node("player1") and not gate.tooltip_text.contains("青岚") and camp.has_node("player1") and camp.tooltip_text.contains("青岚"), "move releases badge and tooltip together")
	_check.call(main.router.presentation_ready(2) and card.hp_bar.value == 16, "later HP waits after movement gate opens")
	_check.call(main.playback.queue.remaining_ms() == 130, "walking shares the speed of the preceding die roll")
	speed.button_pressed = false
	main._process(0.130)
	_check.call(card.hp_bar.value == 9 and card.tooltip_text.contains("金币 70"), "HP releases before gold")
	main._skip_playback()
	_check.call(card.tooltip_text.contains("金币 110") and main.roster.hand_list.get_child_count() == 3, "skip releases remaining balance and grant")
	_check.call(main.router.message.text == "行动完成" and not main.router.end_turn.disabled and not die.visible and speed.is_visible_in_tree() and not playable.disabled, "skip restores final message and input synchronously")
	_check.call(not main.playback.is_playing() and main.playback.queue.watermark() == 6, "skip bypasses all remaining events")
	state.lastEvents = events
	_broadcast(client, room)
	_check.call(speed.is_visible_in_tree() and not main.playback.is_playing(), "repeated skipped broadcast stays idle")
	_check.call(main.board.camera.get_child(0).get_instance_id() == gate_id and main.board.camera.get_child(1).get_instance_id() == camp_id and main.board.camera.get_child_count() == 2, "only tiles survive entire playback")
	_check.call(main.roster.players_list.get_child(0).get_instance_id() == card_id and main.roster.hand_list.get_child(0) == playable and main.router.movement_die == die and main.playback_speed == speed, "roster, hand and dock controls stay mounted")

	state.phase = {"kind": "awaitingRoll"}
	hero.maxHp = 24
	hero.baseAttack = 7
	hero.baseDefense = 6
	state.playerDerived.player1.merge({"attack": 7, "defense": 6}, true)
	hero.position = 0
	hero.scrolls = [{"kind": "plunder", "instanceId": "transferred"}]
	state.viewerPlayableScrollIds.map = ["transferred"]
	state.lastEvents = [
		{"id": 7, "type": "movementRolled"}, {"id": 8, "type": "playerRetreated", "playerId": "player1", "from": 1},
		{"id": 9, "type": "maxHpChanged", "playerId": "player1", "from": 18},
		{"id": 10, "type": "baseStatChanged", "playerId": "player1", "stat": "attack", "from": 4},
		{"id": 11, "type": "baseStatChanged", "playerId": "player1", "stat": "defense", "from": 2},
		{"id": 12, "type": "scrollTransferred", "instanceId": "transferred"},
	]
	_broadcast(client, room)
	_check.call(die.disabled and camp.has_node("player1") and card.hp_bar.max_value == 18 and card.tooltip_text.contains("攻 4 · 防 2"), "roll action, retreat and permanent stats hold")
	_check.call(main.roster.hand_list.get_child(0) is Label, "only unrevealed transfer displays empty hand")
	main._process(2.460)
	_check.call(main.playback.queue.current_event().type == "scrollTransferred" and main.roster.hand_list.get_child(0) is Button and main.roster.hand_list.get_child(0).accessibility_description.ends_with("等待演出结束"), "card appears at transfer start for inspection only")
	main._process(0.620)
	_check.call(speed.is_visible_in_tree() and not die.disabled and die.visible and not main.roster.hand_list.get_child(0).disabled, "natural completion enables map actions")
	_check.call(gate.has_node("player1") and card.hp_bar.max_value == 24 and card.tooltip_text.contains("攻 7 · 防 6"), "retreat and permanent stats reach final values")

	var held_card: Button = main.roster.hand_list.get_child(0)
	hero.position = 1
	hero.hp = 5
	hero.gold = 10
	state.lastEvents = [
		{"id": 13, "type": "narration", "text": "再次出发"},
		{"id": 14, "type": "playerMoved", "playerId": "player1", "from": 0},
		{"id": 15, "type": "playerHpChanged", "playerId": "player1", "from": 9},
		{"id": 16, "type": "goldChanged", "playerId": "player1", "from": 110},
		{"id": 17, "type": "scrollTransferred", "instanceId": "transferred"},
	]
	_broadcast(client, room)
	_check.call(not held_card.is_visible_in_tree() and gate.has_node("player1") and card.hp_bar.value == 9 and card.tooltip_text.contains("金币 110"), "all visuals held before immediate skip")
	main._skip_playback()
	_check.call(held_card.is_visible_in_tree() and not held_card.disabled and camp.has_node("player1") and card.hp_bar.value == 5 and card.tooltip_text.contains("金币 10"), "one click releases every visual and reuses existing hand button")

	_broadcast(client, room)
	var roster_binding := func(link: Dictionary) -> bool: return link.callable.get_object() == main.roster
	_check.call(main.roster._buttons.transferred == held_card and held_card.pressed.get_connections().filter(roster_binding).size() == 1,
		"重复快照按实例 ID 复用手牌，出牌只绑定一次")
	_check.call(main.roster._cards.player1 == card and card.pressed.get_connections().filter(roster_binding).size() == 1,
		"重复快照复用头像，旅者信息只绑定一次")
	_test_choice_gates(main, client, room)
	_test_room_resets(main, client, room)


func _test_choice_gates(main: Node, client: Node, room: Dictionary) -> void:
	var phases := [
		{"kind": "scrollTargetChoice", "choice": {"playerId": "player1", "candidateIds": ["player2"]}},
		{"kind": "encounterChoice", "choice": {"challengerId": "player1", "opponentIds": ["player2"]}},
		{"kind": "encounterDecision", "encounter": {"aPlayerId": "player1", "bPlayerId": "player2", "choiceA": {"status": "pending"}}},
	]
	for phase: Dictionary in phases:
		room.state.phase = phase
		room.state.lastEvents = []
		_broadcast(client, room)
		var choices: HBoxContainer = main.router.choices
		var id := choices.get_child(0).get_instance_id()
		room.state.lastEvents = [{"id": main.playback.queue.watermark() + 1, "type": "narration", "text": "等待"}]
		_broadcast(client, room)
		_check.call(not choices.is_visible_in_tree() and not choices.get_child(0).is_visible_in_tree(), "hide pending choices for " + phase.kind)
		_broadcast(client, room)
		main._process(0.420)
		_check.call(choices.is_visible_in_tree() and choices.get_child(0).get_instance_id() == id, "reuse choices after gate opens for " + phase.kind)


func _test_room_resets(main: Node, client: Node, room: Dictionary) -> void:
	var state: Dictionary = room.state
	var battle := {"kind": "battle", "battle": {"round": 1, "attacker": "a", "hpA": 7, "hpB": 1}}
	state.phase = battle
	state.lastEvents = [{"id": 50, "type": "narration", "text": "旧房间"}]
	_broadcast(client, room)
	room.code = "ANIM2"
	state.phase = {"kind": "awaitingRoll"}
	state.lastEvents = [{"id": 1, "type": "battleEnded"}]
	_broadcast(client, room)
	_check.call(main.playback.queue.seen_events().size() == 1 and main.playback.queue.watermark() == 1 and main.playback.queue.current_event().id == 1, "room switch starts a clean timeline")
	_check.call(main.playback.lingering_battle.is_empty() and main.router.message.text == state.message.text, "room switch drops old battle and caption")
	for destination: String in ["waiting", "closed", "leave"]:
		state.phase = battle
		state.lastEvents = [{"id": 2, "type": "narration", "text": "战斗中"}]
		room.state = state
		_broadcast(client, room)
		_check.call(main.playback.is_playing() and not main.playback.lingering_battle.is_empty(), "live battle before " + destination)
		match destination:
			"waiting":
				room.state = null
				_broadcast(client, room)
			"closed":
				client.room_closed.emit("关闭")
			"leave":
				main.game_menu.pressed.emit()
				_check.call(main.game_panel.visible and main.room_leave.is_visible_in_tree()
					and not main.local_menu.visible, "联机战斗共用房间菜单，不直接离开房间")
				main.room_leave.pressed.emit()
		var q: Queue = main.playback.queue
		_check.call(not q.is_playing() and q.seen_events().is_empty() and q.watermark() == 0 and main.playback.lingering_battle.is_empty(), "reset queue, history and battle on " + destination)
		_check.call(not main.game_panel.visible, "game view hidden on " + destination)


func test_travel(main: Node, state: Dictionary) -> void:
	var client := main.get_node("/root/GameClient")
	var room := {"code": "TRIPS", "seat": "player1", "hostSeat": "player1", "status": "playing", "state": state}
	var tiles: Array = state.map.tiles
	for id in range(2, 32):
		tiles.append({"id": id, "type": "event", "region": "foothill", "label": "山道"})
	tiles.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a.id < b.id)
	var hero: Dictionary = state.players.player1
	var moved := {"id": 2, "type": "playerMoved", "playerId": hero.id, "from": 31, "to": 1}
	var rolled := {"id": 1, "type": "movementRolled", "playerId": hero.id, "value": 2, "sides": 6, "dice": [2]}
	hero.position = 1
	state.lastEvents = [rolled, moved]
	state.phase = {"kind": "statGrowthChoice", "choice": {"playerId": hero.id, "stageId": "foothill"}}
	_broadcast(client, room)
	var audio = main.audio.event_audio
	_check.call(audio.latest.event_id == rolled.id and audio.latest.stream == audio.ROLL, "地图骰起滚时先响一次摇骰声")
	_check.call(not main.overlay_host.visible, "destination decision without reveal boundary waits for travel")
	var travel = main.board.travel
	_check.call(travel.dice.is_visible_in_tree() and not travel.lines.visible and not main.board.summary.visible
		and not main.router.info.visible and not main.router.extras.visible and not main.router.movement_die.visible,
		"only the animated dice occupy the center while the local seat rolls")
	_check.call(main.board_controls.is_visible_in_tree() and main.board_controls.region_title.is_visible_in_tree()
		and main.roster.players_list.get_child(0).is_visible_in_tree() and main.roster.hand_list.get_child(0).is_visible_in_tree(),
		"map tools, region, portraits and hand remain visible during the roll")
	var card: Button = main.roster.hand_list.get_child(0)
	card.mouse_entered.emit()
	_check.call(travel.dice.is_visible_in_tree() and main.roster.tooltip.source == null and not main.roster.tooltip.is_visible_in_tree(), "hovering a card cannot cover the dice")
	card.mouse_exited.emit()
	main.board._tile_buttons[0].pressed.emit()
	_check.call(not main.inspect_overlay.visible and main.board._tile_buttons[0].is_visible_in_tree(),
		"the gate stays visible without intel interrupting the roll")
	main._process(0.27)
	var sound: AudioStreamPlayback = audio.latest.get_stream_playback()
	_check.call(sound != null and audio.latest.stream == audio.LAND, "map die lands with one sound")
	_check.call(travel.dice.get_child(0)._face == 2 and not travel.lines.visible, "landed roll shows its face without a caption")
	_broadcast(client, room)
	_check.call(audio.latest.get_stream_playback() == sound, "repeat broadcast preserves the same playing sound")
	main._process(0.43)
	_check.call(not travel.dice.visible and travel.lines.is_visible_in_tree() and main.roster.visible
		and main.router.visible and main.board_controls.region_title.is_visible_in_tree() and not main.router.movement_die.visible,
		"walking replaces the dice with the route and keeps the surrounding HUD visible")
	main._process(0.31)
	_check.call(main.board._positions.player1 == 0, "forward path wraps from 31 through gate to camp")
	_check.call(audio.latest.event_id == moved.id and audio.latest.stream == audio.STEP and audio.latest.step == 1,
		"棋子实际走到门格时播放第一步")
	var footfall: AudioStreamPlayback = audio.latest.get_stream_playback()
	var gate_pawn = main.board._tile_buttons[0].get_node("player1")
	var mid: Vector2 = gate_pawn.position
	_broadcast(client, room)
	_check.call(footfall != null and audio.latest.get_stream_playback() == footfall, "重复广播不重播脚步")
	_check.call(main.board._positions.player1 == 0 and main.board._tile_buttons[0].get_node("player1").position == mid, "refresh restores current tile and in-flight offset")
	main._skip_playback()
	_check.call(main.board._positions.player1 == 1 and not main.board.travel.visible and not audio.playing(), "skip releases final pawn and stops cue")
	_check.call(main.outcome_overlay.visible, "skipping travel reveals the waiting decision immediately")

	state.phase = {"kind": "awaitingRoll"}
	hero.position = 31
	state.lastEvents = [moved.merged({"id": 3, "from": 1, "to": 31, "steps": -2}, true)]
	_broadcast(client, room)
	main._process(0.31)
	_check.call(main.board._positions.player1 == 0 and main.board.travel.title.text.contains("后退"), "backward scroll traverses the gate in reverse")
	main._skip_playback()
	hero.position = 32
	state.lastEvents = [moved.merged({"id": 4, "from": 31, "to": 32}, true)]
	_broadcast(client, room)
	main._process(0.12)
	_check.call(main.board._positions.player1 == 31 and main.board.travel.title.text.contains("传送"), "direct travel holds the departure without crossing intermediate tiles")
	main._process(0.30)
	_check.call(main.board._positions.player1 == 32 and main.board._region_id == "mountainside" and main.board.travel.route.text.contains("32 山腰关门"), "cross-stage arrival follows the destination region")
	main._skip_playback()
	hero.position = 1
	state.lastEvents = [moved.merged({"id": 5, "from": 32, "to": 1, "type": "playerRetreated"}, true)]
	_broadcast(client, room)
	_check.call(main.board.travel.title.text.contains("撤回"), "retreat has its own departure cue")
	main._skip_playback()
	_check.call(main.board._positions.player1 == 1 and main.board._region_id == "foothill", "skipping retreat shows the authoritative camp")

	state.lastEvents = [rolled.merged({"id": 6, "dice": [8, 3], "sides": 8, "value": 11}, true)]
	_broadcast(client, room)
	main._process(0.28)
	var shown: Array = travel.dice.get_children().filter(func(die): return die.is_visible_in_tree())
	_check.call(shown.map(func(die): return die._face) == [8, 3] and not travel.lines.visible
		and shown.all(func(die): return die.uses_d20), "两颗 D8 分别落在 8 和 3，使用相同的多面骰")
	room.seat = "player2"
	_broadcast(client, room)
	_check.call(not audio.playing() and not main.board.travel.visible and not main.playback.is_playing(), "seat change cancels the old cue and does not replay its broadcast")
	_check.call(main.router.visible and main.roster.visible and main.board_controls.region_title.is_visible_in_tree()
		and not main.router.movement_die.visible and main.board.summary.visible, "seat change restores the waiting view")
	state.lastEvents = [rolled.merged({"id": 7}, true)]
	_broadcast(client, room)
	main._process(0.28)
	_check.call(travel.dice.is_visible_in_tree() and travel.dice.get_child(0)._face == 2 and not travel.dice.get_child(1).visible
		and not main.router.movement_die.visible and not main.board.summary.visible and main.roster.visible and not main.router.info.visible,
		"其他席投掷时只展示本次骰面，不显示可操作的掷骰按钮或格名")
	state.lastEvents = [{"id": 8, "type": "gameStarted"}]
	_broadcast(client, room)
	_check.call(not audio.playing() and main.playback.queue.current_event().id == 8 and not main.board.travel.visible, "restart with increasing event IDs interrupts old movement")
	main._skip_playback()
	state.activePlayerId = room.seat
	state.players.player2.position = 32
	state.lastEvents = []
	_broadcast(client, room)
	_check.call(main.board._region_id == "mountainside" and main.router.movement_die.is_visible_in_tree(),
		"the next seat gets the die on their own ring after watching a different region")
	state.phase = {"kind": "turnComplete"}
	state.lastEvents = [rolled.merged({"id": 9, "playerId": room.seat}, true)]
	_broadcast(client, room)
	_check.call(travel.dice.get_child(0).visible and not travel.dice.get_child(1).visible, "single roll clears the second die")
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	main._unhandled_key_input(esc)
	_check.call(not main.playback.is_playing() and main.router.end_turn.is_visible_in_tree()
		and main.board_controls.region_title.is_visible_in_tree() and main.roster.visible and main.board._tile_buttons[0].visible,
		"skipping the roll keeps the HUD visible and restores the correct action")
	client.room_closed.emit("关闭")
