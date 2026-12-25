extends RefCounted

const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Client = preload("res://scripts/client/net/game_client.gd")
const Board = preload("res://scripts/client/ui/board/mountain_board.gd")
const Roster = preload("res://scripts/client/ui/board/roster_panel.gd")
const Router = preload("res://scripts/client/ui/overlays/phase_overlay_router.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const Palette = preload("res://scripts/client/ui/art/ui_theme.gd")
const ScrollCardNode = preload("res://scripts/client/ui/common/scroll_card.gd")
const Fixture = preload("res://tests/support/game_fixture.gd")
var _actions: Array[Dictionary] = []
var check: Callable


func _init(check_fn: Callable) -> void:
	check = check_fn


func run(main: Node, client: Client) -> void:
	check.call(main.lobby_panel.is_visible_in_tree(), "lobby initially visible")
	check.call(not main.status_chip.visible, "空闲大厅隐藏连接状态")
	check.call(main.lobby_panel.mute_button.text == "关" and main.audio.event_audio.muted and not main.audio.event_audio.playing(), "启动时恢复静音并同步音量")
	check.call(not main.audio.lobby_music.playing and not main.audio.campfire.playing, "旧静音档案不提前播放大厅音乐和篝火")
	main.lobby_panel.mute_button.pressed.emit()
	check.call(main.lobby_panel.mute_button.text == "开" and not main.audio.event_audio.muted
		and not client.load_muted() and client.load_player_name() == "青岚", "开启音效后保存偏好并保留身份")
	check.call(main.lobby_panel.music_button.text == "关" and main.audio.map_music.values().all(func(track): return track.muted) and client.load_music_muted(),
		"只开启音效时，音乐保持静音")
	check.call(main.audio.campfire.playing and main.audio.campfire.bus == &"SFX" and main.audio.campfire.stream.loop
		and not main.audio.lobby_music.playing, "只开音效时循环播放篝火声")
	main.lobby_panel.music_button.pressed.emit()
	check.call(main.lobby_panel.music_button.text == "开" and not client.load_music_muted() and main.audio.map_music.values().all(func(track): return not track.playing)
		and main.audio.lobby_music.playing and main.audio.lobby_music.bus == &"Music" and main.audio.lobby_music.stream.loop,
		"单独开启音乐并保存，大厅不提前播山脚曲")
	var theme: AudioStreamPlayback = main.audio.lobby_music.get_stream_playback()
	var fire: AudioStreamPlayback = main.audio.campfire.get_stream_playback()
	main.lobby_panel.mute_button.pressed.emit()
	check.call(main.audio.campfire.stream_paused and not main.audio.lobby_music.stream_paused
		and main.audio.lobby_music.get_stream_playback() == theme, "关音效只暂停篝火，不打断大厅曲")
	main.lobby_panel.mute_button.pressed.emit()
	var room := {"code": "ABCDE", "status": "waiting", "seat": "player1", "hostSeat": "player1",
		"capacity": 2, "members": [{"seat": "player1", "name": "青岚", "connected": true},
		{"seat": "player2", "name": "白石", "connected": true}], "state": null}
	client.room_changed.emit(room)
	check.call(main.room_panel.visible and not main.game_panel.visible and not main.lobby_panel.visible, "waiting view")
	check.call(main.room_panel.code_label.text == "ABCDE" and main.room_panel.members_row.get_child_count() == 2, "waiting room members")
	check.call(main.room_panel.start_button.visible and not main.room_panel.start_button.disabled, "host can start")
	client.room_changed.emit(room.duplicate(true))
	check.call(main.audio.lobby_music.get_stream_playback() == theme and main.audio.campfire.get_stream_playback() == fire
		and not main.audio.campfire.stream_paused, "建房和等候室刷新沿用原来的大厅曲与篝火")
	room.status = "playing"
	room.state = Fixture.make_state()
	client.room_changed.emit(JSON.parse_string(JSON.stringify(room)))
	check.call(main.game_panel.visible and not main.room_panel.visible and not main.lobby_panel.visible, "game view")
	main.audio.lobby_music._process(1.0)
	main.audio.campfire._process(1.0)
	check.call(main.audio.lobby_music.stream_paused and main.audio.campfire.stream_paused, "开局后大厅两路声音都淡出暂停")
	_test_map_music(main, room)
	check.call(main.board_controls.region_title.is_visible_in_tree() and main.game_room_code.text == "房间 ABCDE"
		and main.router.message.text == "准备登山", "game header and message")
	_test_board(main.board, room.state.duplicate(true))
	_test_roster(main.roster, room.state.duplicate(true))
	_test_phases(main.router, room.state.duplicate(true))
	client.room_closed.emit("远征结束")
	check.call(main.audio.map_music.values().all(func(track): return not track.playing and not track.stream_paused), "离房清空地图音乐")
	check.call(main.audio.lobby_music.get_stream_playback() == theme and main.audio.campfire.get_stream_playback() == fire
		and not main.audio.lobby_music.stream_paused and not main.audio.campfire.stream_paused, "返回大厅时两路声音从原位继续")
	check.call(main.lobby_panel.visible and not main.game_panel.visible and main.notice.text == "远征结束", "return to lobby")


func _test_map_music(main: Node, room: Dictionary) -> void:
	for region: String in ["foothill", "mountainside", "summit"]:
		var playlist := main.audio.map_music[region].stream as AudioStreamPlaylist
		check.call(playlist != null and playlist.loop and not playlist.shuffle and playlist.stream_count == 2,
			"%s 两首曲子按顺序循环" % region)
		if playlist != null and playlist.stream_count == 2:
			var a := playlist.get_list_stream(0) as AudioStreamOggVorbis
			var b := playlist.get_list_stream(1) as AudioStreamOggVorbis
			check.call(a != null and b != null and not a.loop and not b.loop
				and a.resource_path.ends_with(region + "_a.ogg") and b.resource_path.ends_with(region + "_b.ogg"),
				"%s 从 A 开始，单曲不独立循环" % region)
	var player: AudioStreamPlayer = main.audio.map_music.foothill
	var mist: AudioStreamPlayer = main.audio.map_music.mountainside
	check.call(player.bus == &"Music" and main.audio.event_audio.voices.all(func(v): return v.bus == &"SFX") and player.playing
		and player.stream.loop and player.stream.get_length() > 90.0, "山脚曲循环播放且与事件音效分流")
	check.call(mist.bus == &"Music" and mist.stream.loop and mist.stream.get_length() > 90.0 and not mist.playing,
		"山腰曲独立循环，山脚开局时不提前响")
	var first := player.get_stream_playback()
	main.board.cycle_region(1)
	main._on_room_changed(room.duplicate(true))
	check.call(main.board.is_preview() and player.get_stream_playback() == first and not mist.playing, "预览和重复广播不切歌")
	var split := room.duplicate(true)
	split.state.players.player2.position = 32
	split.state.activePlayerId = "player2"
	main._on_room_changed(split)
	check.call(main.board.music_region(false) == "foothill" and player.get_stream_playback() == first and not mist.playing,
		"另一席在山腰行动，山脚旅者仍听山脚曲")
	check.call(main.board.music_region(true) == "mountainside", "本机双人按领先者选曲")
	split.seat = "player2"
	split.state.activePlayerId = "player1"
	main._on_room_changed(split)
	main.audio.map_music.foothill._process(1.0)
	main.audio.map_music.mountainside._process(1.0)
	check.call(main.board.music_region(false) == "mountainside" and player.stream_paused and is_zero_approx(player.volume_linear)
		and mist.playing and mist.volume_linear > 0, "另一席在山脚行动，山腰旅者仍听山腰曲")
	var echo := mist.get_stream_playback()
	main._on_room_changed(split.merged({"resumed": true}))
	check.call(mist.get_stream_playback() == echo and not mist.stream_paused, "山腰重连沿用原来的音乐")
	var summit := split.duplicate(true)
	summit.state.map.regions.append({"id":"summit", "name":"峰顶", "startIndex":64, "endIndex":95,
		"entryIndex":65, "gateIndex":64, "bossEnemyId":"dragon", "requirements":[]})
	summit.state.map.tiles.append({"id":64, "region":"summit", "type":"gate", "label":"峰顶关门"})
	summit.state.players.player2.position = 64
	main._on_room_changed(summit)
	main.audio.map_music.mountainside._process(1.0)
	var peak: AudioStreamPlayer = main.audio.map_music.summit
	main.audio.map_music.summit._process(1.0)
	check.call(mist.stream_paused and player.stream_paused and peak.playing and peak.volume_linear > 0,
		"到达峰顶后只播放峰顶曲目")
	var playing := peak.get_stream_playback()
	main.lobby_panel.mute_toggled.emit(false, true)
	check.call(peak.muted and main.audio.battle_music.muted and not main.audio.campfire.muted
		and not main.audio.event_audio.muted, "切换音乐静音独立于事件和篝火音效")
	main.lobby_panel.mute_toggled.emit(false, false)
	check.call(not peak.muted and peak.get_stream_playback() == playing, "恢复音乐不重启峰顶曲单")
	main._on_room_changed(summit.merged({"resumed": true}))
	check.call(peak.get_stream_playback() == playing, "重连不会重新开始峰顶播放列表")
	main._on_room_changed(split)
	main.audio.map_music.summit._process(1.0)
	check.call(peak.stream_paused and mist.get_stream_playback() == echo and not mist.stream_paused,
		"返回山腰时暂停峰顶列表，山腰从原处续播")
	main._on_room_changed(room.duplicate(true))
	main.audio.map_music.foothill._process(1.0)
	main.audio.map_music.mountainside._process(1.0)
	check.call(mist.stream_paused and not player.stream_paused and player.volume_linear > 0 and player.get_stream_playback() == first,
		"回到山脚恢复原曲，不从头播放")


func _child_ids(parent: Node) -> Array[int]:
	var ids: Array[int] = []
	for node in parent.get_children():
		ids.append(node.get_instance_id())
	return ids


func _test_board(board: Board, state: Dictionary) -> void:
	board.set_game_state(state, "foothill")
	var ids := _child_ids(board.camera)
	check.call(ids.size() == 2, "only the two tiles, no separate boss marker")
	var gate: Button = board.camera.get_child(0)
	var camp: Button = board.camera.get_child(1)
	var original_badge := camp.get_node("player2").get_instance_id()
	check.call(gate.has_node("player1") and gate.tooltip_text.contains("青岚"), "initial occupant")
	check.call(gate.focus_mode == Control.FOCUS_ALL and gate.tooltip_text.contains("查看首领情报")
		and board.summary.text == "关门", "gate is the keyboard and mouse target, center only shows the tile")
	state.players.player1.position = 1
	state.players.player1.stageProgress.foothill.bossDefeated = true
	state.playerDerived.player1.blessingCapacity = 2
	state.map.tiles[0].label = "空关门"
	state.map.tiles[0].type = "event"
	board.set_game_state(state.duplicate(true), "foothill")
	check.call(ids == _child_ids(board.camera), "all tile IDs survive broadcast")
	check.call(not gate.has_node("player1") and gate.tooltip_text.begins_with("0 · 空关门") and not gate.tooltip_text.contains("驻留"), "old tile loses badge and occupant tooltip")
	check.call(camp.has_node("player1") and camp.tooltip_text.contains("青岚、白石"), "new tile gains badge and tooltip")
	check.call(camp.get_node("player2").get_instance_id() == original_badge, "stationary badge reused")
	check.call(gate.text.is_empty() and gate.accessibility_name.contains("空关门") and gate.get_node("Art").texture == Sprites.scaled("quest", 24) and gate.get_theme_stylebox("normal").corner_radius_top_left == 21, "round tile updates its icon and accessible name")
	check.call(board.summary.text == "营地", "center updates without numbering, distance or progress")
	state.map.tiles.reverse()
	board.set_game_state(state, "foothill")
	var reordered := _child_ids(board.camera)
	check.call(reordered.size() == 2 and reordered.all(func(id): return not ids.has(id)), "changed tile ID sequence rebuilds")
	board.region_tabs.get_child(1).pressed.emit()
	var next := _child_ids(board.camera)
	check.call(next.size() == 1 and next.all(func(id): return not reordered.has(id)), "region tab rebuilds board")
	check.call(board.camera.get_child(0).tooltip_text.contains("查看首领情报"), "selected region has a gate")
	check.call(board.summary.text == "地区预览", "region preview omits cross-region distance")


func _capture(action: Dictionary) -> void:
	_actions.append(action)


func _press(button: Button, expected: Dictionary) -> void:
	check.call(button.is_visible_in_tree() and not button.disabled, "button enabled for %s" % expected)
	_actions.clear()
	button.pressed.emit()
	check.call(_actions == [expected], "exactly one dispatch %s, received %s" % [expected, _actions])


func _test_roster(roster: Roster, state: Dictionary) -> void:
	roster.dispatch_callable = _capture
	roster.set_game_state(state, "player1")
	var cards := _child_ids(roster.players_list)
	var hand := _child_ids(roster.hand_list)
	var card: Roster.PlayerCard = roster.players_list.get_child(0)
	var playable: ScrollCardNode = roster.hand_list.get_child(0)
	var movement: ScrollCardNode = roster.hand_list.get_child(1)
	check.call(card.hp_bar.value == 16 and card.hp_text.text == "16/18" and card.gold_value.text == "70" and card.tooltip_text.contains("金币 70"), "initial HP and gold")
	check.call(playable.card_name == Catalog.scroll_name("plunder") and movement.card_name == Catalog.scroll_name("remoteDice"), "catalog hand labels")
	check.call(not movement.disabled and movement.accessibility_description.ends_with("点击后在地图选择落点"), "movement card selects a tile")
	state.players.player1.hp = 7
	state.players.player1.gold = 31
	state.unavailablePlayerIds = ["player2"]
	roster.set_game_state(state.duplicate(true), "player1")
	check.call(cards == _child_ids(roster.players_list) and hand == _child_ids(roster.hand_list), "card and hand IDs survive broadcast")
	check.call(card.hp_bar.value == 7 and card.hp_text.text == "7/18" and card.gold_value.text == "31" and card.tooltip_text.contains("HP 7/18"), "HP and gold update")
	check.call(roster.players_list.get_child(1).accessibility_name.contains("掉线"), "offline badge updates")
	_press(playable, {"type": "useMapScroll", "instanceId": "s-1"})
	state.phase = {"kind": "turnComplete"}
	roster.set_game_state(state, "player1")
	_press(playable, {"type": "useMapScroll", "instanceId": "s-1"})
	check.call(not movement.disabled and movement.accessibility_description.ends_with("点击后在地图选择落点"), "掷骰后移动卷轴仍可用")
	state.activePlayerId = "player2"
	state.erase("viewerPlayableScrollIds")
	roster.set_game_state(state, "player1")
	check.call(not playable.disabled and playable.accessibility_description.ends_with("现在不是你的地图阶段") and not card.hp_bar.active and card.tooltip_text.contains("待机"), "inactive viewer may inspect")
	state.activePlayerId = "player1"
	state.phase = {"kind": "encounterChoice"}
	roster.set_game_state(state, "player1")
	check.call(not playable.disabled and playable.accessibility_description.ends_with("现在不是你的地图阶段"), "out-of-phase interference card is inspectable")
	movement.mouse_entered.emit()
	state.players.player1.scrolls = [{"instanceId": "s-2", "hidden": true}, {"instanceId": "s-3", "kind": "plunder"}]
	state.turnOrder.reverse()
	roster.set_game_state(state, "player1")
	check.call(_child_ids(roster.players_list) == [cards[1], cards[0]], "reordered players keep cards")
	var updated_hand := _child_ids(roster.hand_list)
	check.call(updated_hand[0] == hand[1] and not hand.has(updated_hand[1]), "only changed scroll replaced")
	check.call(movement.card_name == "未知卷轴" and movement.disabled and movement.back_mark.visible
		and movement.art.texture == null and movement.category_icon.texture == null
		and roster.tooltip.source != movement and movement.accessibility_name == "未知卷轴" and movement.accessibility_description.is_empty(), "reused hidden card clears art, icon and accessible details")


func _test_phases(router: Router, state: Dictionary) -> void:
	router.dispatch_callable = _capture
	router.set_game_state(state, "player1")
	_press(router.movement_die, {"type": "rollMovement"})
	_actions.clear()
	router.sync_info(true)
	router.movement_die.pressed.emit()
	check.call(not router.movement_die.visible and _actions.is_empty(), "covered die cannot submit a roll")
	router.set_game_state(state, "player2")
	router.movement_die.pressed.emit()
	check.call(not router.movement_die.visible and router.movement_die.disabled and _actions.is_empty(), "waiting seat has no roll action")
	state.phase = {"kind": "turnComplete"}
	router.set_game_state(state, "player1")
	check.call(not router.movement_die.visible and router.end_turn.icon == null, "end turn has no movement die")
	_press(router.end_turn, {"type": "endTurn"})
	router.set_game_state(state, "player2")
	check.call(router.end_turn.disabled, "only active seat can end turn")

	state.phase = {"kind": "encounterDecision", "encounter": {"aPlayerId": "player1", "bPlayerId": "player2",
		"tileIndex": 1, "choiceA": {"status": "pending"}, "choiceB": {"status": "pending"}}}
	router.set_game_state(state, "player1")
	var intents := _child_ids(router.choices)
	router.choices.get_child(0).grab_focus()
	state.phase.encounter.choiceB = {"status": "submitted"}
	router.set_game_state(state.duplicate(true), "player1")
	check.call(intents.size() == 2 and _child_ids(router.choices) == intents, "encounter decision IDs survive opponent submission")
	check.call(router.choices.get_child(0).has_focus(), "duplicate broadcast preserves choice focus")
	for index in 2:
		_press(router.choices.get_child(index), {"type": "chooseEncounterIntent", "side": "a", "intent": ["greet", "battle"][index]})
	state.phase.encounter.choiceA = {"status": "chosen", "intent": "greet"}
	router.set_game_state(state, "player1")
	check.call(router.choices.get_child_count() == 0 and not router.choices.visible, "submitted viewer waits")
	state.phase.encounter.choiceB = {"status": "pending"}
	router.set_game_state(state, "player2")
	for index in 2:
		_press(router.choices.get_child(index), {"type": "chooseEncounterIntent", "side": "b", "intent": ["greet", "battle"][index]})
	intents = _child_ids(router.choices)

	state.phase = {"kind": "scrollTargetChoice", "choice": {"playerId": "player1", "candidateIds": ["player2"],
		"scrollKind": "plunder", "effectIndex": 0, "resume": "awaitingRoll"}}
	router.set_game_state(state, "player1")
	var targets := _child_ids(router.choices)
	check.call(targets.size() == 1 and not intents.has(targets[0]), "target choice replaces encounter choices")
	var target: Palette.CenteredIconButton = router.choices.get_child(0)
	check.call(target.icon == Sprites.traveler(Color(state.players.player2.color), 16)
		and target.text == state.players.player2.name, "搜刮按钮在名字前显示目标的棋子")
	var long_name := "山".repeat(16)
	state.players.player2.name = long_name
	state.players.player2.color = "#3a90bb"
	router.set_game_state(state.duplicate(true), "player1")
	check.call(_child_ids(router.choices) == targets and target.text == long_name and target.tooltip_text.contains(long_name)
		and target.icon == Sprites.traveler(Color("#3a90bb"), 16), "复用目标按钮时同步名称和棋子颜色")
	target.size.x = 85 # 四个候选人并排时的按钮宽度
	var icon_x := target.centered_icon_position().x
	check.call(icon_x >= 0 and icon_x + target.icon.get_width() <= target.size.x, "长昵称截断时仍完整显示棋子")
	_press(router.choices.get_child(0), {"type": "chooseScrollTarget", "targetId": "player2"})
	state.phase.choice.scrollKind = "disarm"
	router.set_game_state(state, "player1")
	check.call(_child_ids(router.choices) != targets, "new scroll starts distinct target choice")
	router.set_game_state(state, "player2")
	check.call(not router.choices.visible, "other seat cannot pick target")

	state.phase = {"kind": "encounterChoice", "choice": {"challengerId": "player1", "opponentIds": ["player2"], "tileIndex": 1}}
	router.set_game_state(state, "player1")
	check.call(router.choices.get_child(0).icon == null, "离开卷轴选人阶段后不残留目标棋子")
	_press(router.choices.get_child(0), {"type": "chooseEncounterOpponent", "opponentId": "player2"})
	state.phase = {"kind": "battle"}
	router.set_game_state(state, "player1")
	check.call(router.guidance.text.contains("战斗") and not router.movement_die.visible and not router.end_turn.visible and not router.choices.visible, "unsupported phase guidance")
