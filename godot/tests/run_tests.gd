extends SceneTree

const ArchitectureTests = preload("res://tests/test_architecture.gd")
const DataTests = preload("res://tests/test_data_integrity.gd")
const CoreTests = preload("res://tests/test_rules_core.gd")
const Catalog = preload("res://scripts/shared/data/content_catalog.gd")
const Client = preload("res://scripts/client/net/game_client.gd")
const Board = preload("res://scripts/client/ui/board/mountain_board.gd")
const Roster = preload("res://scripts/client/ui/board/roster_panel.gd")
const Router = preload("res://scripts/client/ui/overlays/phase_overlay_router.gd")
const AnimTests = preload("res://tests/test_anim_playback.gd")
const BattleTests = preload("res://tests/test_battle_pve.gd")
const PvpTests = preload("res://tests/test_battle_pvp.gd")
const M3aTests = preload("res://tests/test_m3a_phases.gd")
const M3bTests = preload("res://tests/test_m3b_phases.gd")
const M3cTests = preload("res://tests/test_m3c_phases.gd")
const EngineErrors = preload("res://tests/engine_errors.gd")
const MainScreenTests = preload("res://tests/test_main_screen.gd")
const MapBoardTests = preload("res://tests/test_map_board.gd")
const BoardControlsTests = preload("res://tests/test_board_controls.gd")
const BattleControlsTests = preload("res://tests/test_battle_controls.gd")
const GiantBattleTests = preload("res://tests/test_giant_battles.gd")
const MapEventTests = preload("res://tests/test_map_events.gd")
const ShopTests = preload("res://tests/test_shop_ui.gd")
const JourneyTests = preload("res://tests/test_journey_ui.gd")
const LocalGameTests = preload("res://tests/test_local_game.gd")
const LocalDebugTests = preload("res://tests/test_local_debug.gd")
const ScrollCastTests = preload("res://tests/test_scroll_cast.gd")
const RoomTests = preload("res://tests/test_room_host.gd")
const RegistryTests = preload("res://tests/test_room_registry.gd")
const Sprites = preload("res://scripts/client/ui/art/pixel_sprites.gd")
const ScrollCardNode = preload("res://scripts/client/ui/common/scroll_card.gd")

var _checks := 0
var _failures := 0
var _actions: Array[Dictionary] = []
var _errors := EngineErrors.new()


class PendingClient extends Client:
	# 由测试决定在握手阶段断开，或交付服务器的入队答复。
	func _connect_to_server() -> void:
		_socket = WebSocketPeer.new()
		_set_status("connecting")


func _initialize() -> void:
	OS.add_logger(_errors)
	_run.call_deferred()


func _run() -> void:
	ArchitectureTests.new(_check).run()
	DataTests.new(_check).run()
	CoreTests.new(_check).run()
	_test_catalog()
	_test_scroll_art()
	_test_config()
	RoomTests.new(_check).run()
	RegistryTests.new(_check).run()
	var profiles := DirAccess.create_temp("dicebound_lobby_")
	if profiles == null:
		_check(false, "无法创建大厅测试档案")
		quit(1)
		return
	var client: Client = root.get_node("GameClient")
	client.identity_path = profiles.get_current_dir().path_join("lobby.cfg")
	_test_first_join(client.identity_path)
	_check(not client.load_muted() and not client.load_music_muted(), "旧身份档案默认开启音乐和音效")
	var old_audio := ConfigFile.new()
	old_audio.load(client.identity_path)
	old_audio.set_value("audio", "muted", true)
	old_audio.save(client.identity_path)
	_check(client.load_music_muted(), "没有独立音乐偏好时继承原静音设置")
	_test_speed_preference(client)
	var initial_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var anim := AnimTests.new(_check)
	anim.test_queue()
	anim.test_visuals()
	anim.test_battle()
	anim.test_captions()
	var scene := load("res://scenes/main.tscn") as PackedScene
	_check(scene != null and scene.can_instantiate(), "main.tscn loads")
	if scene != null and scene.can_instantiate():
		var main := scene.instantiate()
		root.add_child(main)
		_test_window_fit(main)
		var shortcuts := main.find_children("*", "Button", true, false).filter(func(button: Button) -> bool:
			return button.text.contains("跳过演出") or button.name in ["Skip", "SkipPlayback"])
		_check(shortcuts.is_empty() and not main.router.has_signal("skip_requested") and not main.battle_panel.has_signal("skip_requested")
			and main.overlay_host.decision_modals.all(func(modal: Control) -> bool: return not modal.has_signal("skip_requested")),
			"棋盘、战斗和共用弹层无跳过按钮、隐形焦点或信号")
		_check(not main.playback_speed.visible and main.playback_speed.text == "1×", "大厅不显示对局内倍速")
		# 先走实际客户端，再让界面单测接管派发回调。
		await LocalGameTests.new(_check, main, client).run()
		await ScrollCastTests.new(_check, main, client).run()
		await BoardControlsTests.new(_check, main, client).run()
		await BattleControlsTests.new(_check, main, client).run()
		await GiantBattleTests.new(_check, main, client).run()
		await MapEventTests.new(_check, main, client).run()
		await ShopTests.new(_check, main, client).run()
		await JourneyTests.new(_check, main, client).run()
		await LocalDebugTests.new(_check, main, client).run()
		await RoomTests.new(_check).run_scene(main, client)
		_test_scene(main)
		anim.test_scene(main, _game_state())
		anim.test_travel(main, _game_state())
		await BattleTests.new(_check, main, _game_state()).run()
		PvpTests.new(_check, main, _game_state()).run()
		M3aTests.new(_check, main, _game_state()).run()
		M3bTests.new(_check, main, _game_state()).run()
		await M3cTests.new(_check, main, _game_state()).run()
		await MapBoardTests.new(_check, main, _game_state()).run()
		await MainScreenTests.new(_check, main, _game_state()).run()
		main.queue_free()
	await process_frame
	await process_frame
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == initial_orphans, "scene cleanup leaves no orphan nodes")
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check(orphans == 0, "absolute orphan node count after cleanup")
	if profiles.file_exists("lobby.cfg"):
		_check(profiles.remove("lobby.cfg") == OK, "清理临时大厅档案")
	profiles = null
	OS.remove_logger(_errors)
	print("Godot M3c: %d checks, %d failed, %d runtime errors during tests, %d orphan nodes" % [_checks, _failures, _errors.count, orphans])
	quit(0 if _failures == 0 and _errors.count == 0 else 1)


func _test_window_fit(main: Node) -> void:
	var original := root.size
	for sample: Array in [
		[Vector2i(960, 540), Vector2i(960, 540)],
		[Vector2i(1280, 720), Vector2i(1280, 720)],
		[Vector2i(1920, 1080), Vector2i(960, 540)],
		[Vector2i(1936, 1092), Vector2i(968, 546)],
		[Vector2i(1938, 1094), Vector2i(969, 547)],
	]:
		root.size = sample[0]
		main._process(0.0)
		_check(root.content_scale_size == sample[1], "每帧按整数缩放更新画布 %s" % sample[0])
	root.size = original
	main._process(0.0)


func _check(ok: bool, description: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", description)


func _test_catalog() -> void:
	var data := Catalog.load_catalog(true)
	_check(data.get("schemaVersion") == 1, "catalog loads schema 1")
	var interference := 0
	for id in data.get("scrolls", {}):
		if Catalog.is_interference_scroll(id):
			interference += 1
	var bosses := 0
	for id in data.get("enemies", {}):
		if Catalog.enemy_info(id).get("tier") == "boss":
			bosses += 1
	_check(interference == 8 and bosses == 3, "8 interference scrolls and 3 bosses")
	_check(Catalog.keyword_info("ignoreDefense").get("label") == "无视防御", "public keyword")
	_check(Catalog.rule_term_info("maxHp").get("group") == "stat", "rule term")
	_check(Catalog.equipment_info("bloodthirstyBattleplate").get("category") == "armor", "equipment")
	_check(Catalog.blessing_info("giantStrength").get("enabled") == true, "blessing")
	_check(Catalog.map_event_info("hotSpring").get("category") == "recovery", "map event")
	_check(Catalog.affix_info("venomous").get("keywords") == ["ignoreDefense"], "elite affix")
	_check(Catalog.scroll_name("absent") == "absent" and Catalog.enemy_name("absent") == "absent", "unknown names")
	_check(Catalog.scroll_info("absent").is_empty() and not Catalog.is_interference_scroll("absent"), "unknown scroll")


func _test_scroll_art() -> void:
	var kinds := {}
	var pictures := {}
	var icons := {}
	var rarities := {}
	var card := ScrollCardNode.new()
	var reward := ScrollCardNode.new(2)
	card.toggle_mode = true
	for sheet: String in Sprites.SCROLL_SHEETS:
		for kind: String in Sprites.SCROLL_SHEETS[sheet]:
			var info := Catalog.scroll_info(kind)
			if info.is_empty() or kinds.has(kind):
				_check(false, "重复或未收录的卷轴 " + kind)
				continue
			kinds[kind] = true
			card.show_card(info, true, kind)
			var art := card.art.texture
			var image := art.get_image()
			var signature := hash(image.get_data())
			var icon := Sprites.scroll_icon(info)
			icons[icon] = true
			rarities[info.rarity] = true
			var clear := true
			# 角标距卡边 6px，卡图距卡边 4px，因此在卡图中的起点是 (2, 2)。
			for y in range(2, 14):
				for x in range(2, 14):
					clear = clear and image.get_pixel(x, y).get_luminance() < 0.5
			_check(art is AtlasTexture and art.get_size() == Vector2(64, 64) and not pictures.has(signature) and clear
				and card.category_icon.texture == Sprites.scaled(icon, 12) and card.card_name == info.name
				and card.face.get_theme_stylebox("panel").border_color == card.Palette.RARITY_LINE[info.rarity]
				and Sprites.scroll_thumbnail(kind).get_size() == Vector2(32, 32), "独立插图、角标留白和稀有度 " + kind)
			var small := card.category_icon.texture
			var doubled := small.get_image()
			doubled.resize(24, 24, Image.INTERPOLATE_NEAREST)
			card.mouse_entered.emit()
			var large := card.category_icon.texture
			_check(card.category_icon.get_rect() == Rect2(6, 6, 24, 24)
				and large.get_image().get_data() == doubled.get_data(), "悬停只放大原角标 " + kind)
			card.mouse_exited.emit()
			_check(card.category_icon.texture == small and card.category_icon.size == Vector2(12, 12), "移开后恢复角标 " + kind)
			reward.show_card(info, true, kind)
			_check(reward.art.texture == art and reward.category_icon.texture == Sprites.scroll_badge(info)
				and reward.category_icon.texture == large
				and reward.category_icon.texture.get_size() == Vector2(24, 24)
				and reward.art.get_rect() == Rect2(8, 8, 128, 128) and reward.category_icon.get_rect() == Rect2(12, 12, 24, 24)
				and reward.name_label.text == info.name and reward.face.get_theme_stylebox("panel").border_color == card.Palette.RARITY_LINE[info.rarity],
				"双倍领奖卡面复用手牌插图、稀有度和悬停角标 " + kind)
			pictures[signature] = true
	_check(kinds.size() == 52 and kinds.size() == Catalog.load_catalog().scrolls.size()
		and icons.size() == 5 and rarities.size() == 4, "卷轴图集覆盖完整内容目录、五种角标和四档稀有度")
	card.set_chosen(true)
	card.tooltip_text = card.card_name
	card.accessibility_description = card.card_name
	card.show_card({}, false)
	_check(card.back_mark.visible and not card.button_pressed and not card._selection_outline.visible
		and card.art.texture == null and card.category_icon.texture == null and card.tooltip_text.is_empty()
		and card.accessibility_name == "未知卷轴" and card.accessibility_description.is_empty(), "复用为暗牌时删除全部可识别信息")
	card.set_exposed_width(55)
	reward.show_card({}, true, "", "一张卷轴")
	_check(Sprites.SCROLL_BACK.get_size() == ScrollCardNode.CARD_SIZE and Sprites.SCROLL_BACK_SMALL.get_size() == Vector2(44, 56),
		"手牌与商栈使用各自原生尺寸的牌背")
	for back: ScrollCardNode in [card, reward]:
		_check(back.back_mark.visible and back.back_mark.texture == Sprites.SCROLL_BACK
			and back.back_mark.get_rect() == Rect2(Vector2.ZERO, back.size)
			and not back.name_label.visible and not back._plate.visible, "叠放手牌和双倍领奖卡只显示整张牌背")
	card.show_card(Catalog.scroll_info("might"), true, "might")
	_check(not card.back_mark.visible and card.name_label.visible and card._plate.visible
		and card.art.texture == Sprites.scroll_art("might", "attack") and card.name_label.text == "力量卷轴",
		"暗牌重新亮出时恢复插图和牌名")
	_check(Sprites.scroll_art("missing", "defense") == Sprites.scaled("scroll_frost", 64), "缺图时仍能显示山景")
	card.free()
	reward.free()
	var icons_seen := {}
	for id: String in Sprites.REWARD_GLYPHS:
		var glyph := Sprites.reward_icon(id)
		var signature := hash(glyph.get_image().get_data())
		_check(glyph is AtlasTexture and glyph.get_size() == Vector2(48, 48) and glyph == Sprites.reward_icon(id)
			and not icons_seen.has(signature), "独立领奖图标与贴图缓存 " + id)
		icons_seen[signature] = true
	_check(Catalog.load_catalog().blessings.keys().all(func(kind: String) -> bool: return kind in Sprites.REWARD_GLYPHS)
		and Catalog.load_catalog().equipment.values().all(func(info: Dictionary) -> bool: return info.category in Sprites.REWARD_GLYPHS),
		"全部赐福与所有装备类别均有领奖图标")


func _test_config() -> void:
	var base := "user://dicebound_identity"
	_check(Client.resolve_identity_path([], "") == base + ".cfg", "default identity")
	_check(Client.resolve_identity_path([], "local") == base + "_local.cfg", "environment profile")
	_check(Client.resolve_identity_path(["--profile=p2"], "p1") == base + "_p2.cfg", "CLI profile precedence")
	_check(Client.resolve_identity_path(["--profile=../p:2*?"], "") == base + "_p2.cfg", "clean profile")
	_check(Client.resolve_identity_path([], "远征.二队") == base + "_远征.二队.cfg", "valid profile characters preserved")
	_check(Client.resolve_identity_path(["--profile=/..:"], "") == base + ".cfg", "empty sanitized profile")
	_check(Client.resolve_server_url("ws://local", [], "") == "ws://local", "default server")
	_check(Client.resolve_server_url("ws://local", [], " ws://env ") == "ws://env", "environment server")
	_check(Client.resolve_server_url("ws://local", ["--server=wss://cli"], "ws://env") == "wss://cli", "CLI server precedence")


func _test_speed_preference(client: Client) -> void:
	_check(not client.load_fast_playback(), "未设置倍速时默认 1×")
	var old := ConfigFile.new()
	old.load(client.identity_path)
	old.set_value("presentation", "fast_battle", true)
	old.save(client.identity_path)
	_check(client.load_fast_playback(), "旧战斗倍速作为全局倍速初始值")
	client.save_fast_playback(false)
	_check(not client.load_fast_playback() and client.load_muted(), "新选择优先于旧战斗设置，保留原音效偏好")


func _test_first_join(path: String) -> void:
	var client := PendingClient.new()
	client.identity_path = path
	var errors: Array[String] = []
	client.error_received.connect(func(reason: String) -> void: errors.append(reason))
	client.join_room("ABCDE", "青岚")
	client._handle_socket_closed()
	client._process(Client.RECONNECT_DELAY_SECONDS + 1.0)
	_check(errors == ["无法连接房间服，请确认服务已启动后重试。"] and client.status == "idle"
		and client._socket == null and client._pending_message.is_empty(), "首次连接失败只报错一次并可手动重试")
	client.create_room("青岚", 2)
	client._pending_message.clear() # 建队请求已发送，还没有收到座位。
	client._handle_socket_closed()
	_check(errors.size() == 2 and client.status == "idle" and client._reconnect_remaining < 0.0, "建队等候入座时断线也会报错")
	client.join_room("ABCDE", "青岚")
	client._handle_message({"type": "error", "message": "房间不存在"})
	_check(errors.size() == 3 and errors.back() == "房间不存在" and client.status == "idle"
		and client._last_join.is_empty(), "房间服拒绝首次入队时保留原因并回到空闲")
	client.free()


func _game_state() -> Dictionary:
	var progress := {}
	for region: String in ["foothill", "mountainside", "summit"]:
		progress[region] = {"laps": 0, "eliteVictories": 0, "bossKeyPurchased": false,
			"openedTreasureTileIds": [], "bossDefeated": false}
	var hero_progress := progress.duplicate(true)
	hero_progress.foothill.laps = 1
	return {
		"players": {
			"player1": {"id": "player1", "name": "青岚", "hp": 16, "maxHp": 18, "gold": 70, "baseAttack": 4, "baseDefense": 2,
				"color": "#42cc88", "position": 0, "stageProgress": hero_progress, "statPurchases": 0,
				"equipment": [], "blessings": [],
				"scrolls": [{"instanceId": "s-1", "kind": "plunder"}, {"instanceId": "s-2", "kind": "remoteDice"}]},
			"player2": {"id": "player2", "name": "白石", "hp": 15, "maxHp": 18, "gold": 50, "baseAttack": 4, "baseDefense": 2,
				"color": "#cca144", "position": 1, "stageProgress": progress, "statPurchases": 0,
				"scrolls": [], "equipment": [], "blessings": []},
		},
		"activePlayerId": "player1", "turnOrder": ["player1", "player2"], "unavailablePlayerIds": [],
		"playerDerived": {
			"player1": {"attack": 4, "defense": 2, "blessingCapacity": 1, "movementSides": 6, "movementDiceCount": 1},
			"player2": {"attack": 4, "defense": 2, "blessingCapacity": 1, "movementSides": 6, "movementDiceCount": 1},
		},
		"turn": 3, "phase": {"kind": "awaitingRoll"}, "message": {"text": "准备登山"},
		"startingPlayerId": "player1", "rngSeed": 42, "nextInstanceId": 6, "nextEventId": 1, "history": [],
		"viewerPlayableScrollIds": {"map": ["s-1", "s-2"]}, "lastEvents": [],
		"map": {"seed": 42, "columns": 12, "regions": [
			{"id": "foothill", "name": "山脚", "startIndex": 0, "endIndex": 31, "entryIndex": 1, "gateIndex": 0,
				"bossEnemyId": "banditChief", "requirements": [{"type": "laps", "target": 2, "label": "山脚环数"}]},
			{"id": "mountainside", "name": "山腰", "startIndex": 32, "endIndex": 63, "entryIndex": 33, "gateIndex": 32,
				"bossEnemyId": "frostFang", "requirements": []},
		], "tiles": [
			{"id": 0, "region": "foothill", "type": "gate", "label": "关门"},
			{"id": 1, "region": "foothill", "type": "start", "label": "营地"},
			{"id": 32, "region": "mountainside", "type": "gate", "label": "山腰关门"},
		]},
	}


func _test_scene(main: Node) -> void:
	_check(main.lobby_panel.is_visible_in_tree(), "lobby initially visible")
	var client: Client = root.get_node("GameClient")
	_check(not main.status_chip.visible, "空闲大厅隐藏连接状态")
	_check(main.lobby_panel.mute_button.text == "关" and is_zero_approx(main.audio.event_audio.volume_linear), "启动时恢复静音并同步音量")
	_check(not main.audio.lobby_music.playing and not main.audio.campfire.playing, "旧静音档案不提前播放大厅音乐和篝火")
	main.lobby_panel.mute_button.pressed.emit()
	_check(main.lobby_panel.mute_button.text == "开" and is_equal_approx(main.audio.event_audio.volume_linear, 1.0)
		and not client.load_muted() and client.load_player_name() == "青岚", "开启音效后保存偏好并保留身份")
	_check(main.lobby_panel.music_button.text == "关" and main.audio.map_music.values().all(func(track): return track.muted) and client.load_music_muted(),
		"只开启音效时，音乐保持静音")
	_check(main.audio.campfire.playing and main.audio.campfire.bus == &"SFX" and main.audio.campfire.stream.loop
		and not main.audio.lobby_music.playing, "只开音效时循环播放篝火声")
	main.lobby_panel.music_button.pressed.emit()
	_check(main.lobby_panel.music_button.text == "开" and not client.load_music_muted() and main.audio.map_music.values().all(func(track): return not track.playing)
		and main.audio.lobby_music.playing and main.audio.lobby_music.bus == &"Music" and main.audio.lobby_music.stream.loop,
		"单独开启音乐并保存，大厅不提前播山脚曲")
	var theme: AudioStreamPlayback = main.audio.lobby_music.get_stream_playback()
	var fire: AudioStreamPlayback = main.audio.campfire.get_stream_playback()
	main.lobby_panel.mute_button.pressed.emit()
	_check(main.audio.campfire.stream_paused and not main.audio.lobby_music.stream_paused
		and main.audio.lobby_music.get_stream_playback() == theme, "关音效只暂停篝火，不打断大厅曲")
	main.lobby_panel.mute_button.pressed.emit()
	var room := {"code": "ABCDE", "status": "waiting", "seat": "player1", "hostSeat": "player1",
		"capacity": 2, "members": [{"seat": "player1", "name": "青岚", "connected": true},
		{"seat": "player2", "name": "白石", "connected": true}], "state": null}
	client.room_changed.emit(room)
	_check(main.room_panel.visible and not main.game_panel.visible and not main.lobby_panel.visible, "waiting view")
	_check(main.room_panel.code_label.text == "ABCDE" and main.room_panel.members_row.get_child_count() == 2, "waiting room members")
	_check(main.room_panel.start_button.visible and not main.room_panel.start_button.disabled, "host can start")
	client.room_changed.emit(room.duplicate(true))
	_check(main.audio.lobby_music.get_stream_playback() == theme and main.audio.campfire.get_stream_playback() == fire
		and not main.audio.campfire.stream_paused, "建房和等候室刷新沿用原来的大厅曲与篝火")
	room.status = "playing"
	room.state = _game_state()
	client.room_changed.emit(JSON.parse_string(JSON.stringify(room)))
	_check(main.game_panel.visible and not main.room_panel.visible and not main.lobby_panel.visible, "game view")
	main.audio.lobby_music._process(1.0)
	main.audio.campfire._process(1.0)
	_check(main.audio.lobby_music.stream_paused and main.audio.campfire.stream_paused, "开局后大厅两路声音都淡出暂停")
	_test_map_music(main, room)
	_check(main.board_controls.region_title.is_visible_in_tree() and main.game_room_code.text == "房间 ABCDE"
		and main.router.message.text == "准备登山", "game header and message")
	_test_board(main.board, room.state.duplicate(true))
	_test_roster(main.roster, room.state.duplicate(true))
	_test_phases(main.router, room.state.duplicate(true))
	client.room_closed.emit("远征结束")
	_check(main.audio.map_music.values().all(func(track): return not track.playing and not track.stream_paused), "离房清空地图音乐")
	_check(main.audio.lobby_music.get_stream_playback() == theme and main.audio.campfire.get_stream_playback() == fire
		and not main.audio.lobby_music.stream_paused and not main.audio.campfire.stream_paused, "返回大厅时两路声音从原位继续")
	_check(main.lobby_panel.visible and not main.game_panel.visible and main.notice.text == "远征结束", "return to lobby")


func _test_map_music(main: Node, room: Dictionary) -> void:
	var player: AudioStreamPlayer = main.audio.map_music.foothill
	var mist: AudioStreamPlayer = main.audio.map_music.mountainside
	_check(player.bus == &"Music" and main.audio.event_audio.bus == &"SFX" and player.playing
		and player.stream.loop and player.stream.get_length() > 90.0, "山脚曲循环播放且与事件音效分流")
	_check(mist.bus == &"Music" and mist.stream.loop and mist.stream.get_length() > 90.0 and not mist.playing,
		"山腰曲独立循环，山脚开局时不提前响")
	var first := player.get_stream_playback()
	main.board.cycle_region(1)
	main._on_room_changed(room.duplicate(true))
	_check(main.board.is_preview() and player.get_stream_playback() == first and not mist.playing, "预览和重复广播不切歌")
	var split := room.duplicate(true)
	split.state.players.player2.position = 32
	split.state.activePlayerId = "player2"
	main._on_room_changed(split)
	_check(main.board.music_region(false) == "foothill" and player.get_stream_playback() == first and not mist.playing,
		"另一席在山腰行动，山脚旅者仍听山脚曲")
	_check(main.board.music_region(true) == "mountainside", "本机双人按领先者选曲")
	split.seat = "player2"
	split.state.activePlayerId = "player1"
	main._on_room_changed(split)
	main.audio.map_music.foothill._process(1.0)
	main.audio.map_music.mountainside._process(1.0)
	_check(main.board.music_region(false) == "mountainside" and player.stream_paused and is_zero_approx(player.volume_linear)
		and mist.playing and mist.volume_linear > 0, "另一席在山脚行动，山腰旅者仍听山腰曲")
	var echo := mist.get_stream_playback()
	main._on_room_changed(split.merged({"resumed": true}))
	_check(mist.get_stream_playback() == echo and not mist.stream_paused, "山腰重连沿用原来的音乐")
	var summit := split.duplicate(true)
	summit.state.map.regions.append({"id":"summit", "name":"峰顶", "startIndex":64, "endIndex":95,
		"entryIndex":65, "gateIndex":64, "bossEnemyId":"dragon", "requirements":[]})
	summit.state.map.tiles.append({"id":64, "region":"summit", "type":"gate", "label":"峰顶关门"})
	summit.state.players.player2.position = 64
	main._on_room_changed(summit)
	main.audio.map_music.mountainside._process(1.0)
	var peak: AudioStreamPlayer = main.audio.map_music.summit
	main.audio.map_music.summit._process(1.0)
	_check(mist.stream_paused and player.stream_paused and peak.playing and peak.volume_linear > 0,
		"到达峰顶后只播放峰顶曲目")
	var playlist := peak.stream as AudioStreamPlaylist
	_check(playlist != null and playlist.loop and not playlist.shuffle and playlist.stream_count == 2,
		"峰顶两首曲子按顺序循环")
	if playlist != null and playlist.stream_count == 2:
		var a := playlist.get_list_stream(0) as AudioStreamOggVorbis
		var b := playlist.get_list_stream(1) as AudioStreamOggVorbis
		_check(a != null and b != null and not a.loop and not b.loop
			and a.resource_path.ends_with("summit_a.ogg") and b.resource_path.ends_with("summit_b.ogg"),
			"峰顶从 A 开始，单曲不独立循环")
	var playing := peak.get_stream_playback()
	main.lobby_panel.mute_toggled.emit(false, true)
	_check(peak.muted and main.audio.battle_music.muted and not main.audio.campfire.muted
		and is_equal_approx(main.audio.event_audio.volume_linear, 1.0), "切换音乐静音独立于事件和篝火音效")
	main.lobby_panel.mute_toggled.emit(false, false)
	_check(not peak.muted and peak.get_stream_playback() == playing, "恢复音乐不重启峰顶曲单")
	main._on_room_changed(summit.merged({"resumed": true}))
	_check(peak.get_stream_playback() == playing, "重连不会重新开始峰顶播放列表")
	main._on_room_changed(split)
	main.audio.map_music.summit._process(1.0)
	_check(peak.stream_paused and mist.get_stream_playback() == echo and not mist.stream_paused,
		"返回山腰时暂停峰顶列表，山腰从原处续播")
	main._on_room_changed(room.duplicate(true))
	main.audio.map_music.foothill._process(1.0)
	main.audio.map_music.mountainside._process(1.0)
	_check(mist.stream_paused and not player.stream_paused and player.volume_linear > 0 and player.get_stream_playback() == first,
		"回到山脚恢复原曲，不从头播放")


func _child_ids(parent: Node) -> Array[int]:
	var ids: Array[int] = []
	for node in parent.get_children():
		ids.append(node.get_instance_id())
	return ids


func _test_board(board: Board, state: Dictionary) -> void:
	board.set_game_state(state, "foothill")
	var ids := _child_ids(board.camera)
	_check(ids.size() == 2, "only the two tiles, no separate boss marker")
	var gate: Button = board.camera.get_child(0)
	var camp: Button = board.camera.get_child(1)
	var original_badge := camp.get_node("player2").get_instance_id()
	_check(gate.has_node("player1") and gate.tooltip_text.contains("青岚"), "initial occupant")
	_check(gate.focus_mode == Control.FOCUS_ALL and gate.tooltip_text.contains("查看首领情报")
		and board.summary.text == "关门", "gate is the keyboard and mouse target, center only shows the tile")
	state.players.player1.position = 1
	state.players.player1.stageProgress.foothill.bossDefeated = true
	state.playerDerived.player1.blessingCapacity = 2
	state.map.tiles[0].label = "空关门"
	state.map.tiles[0].type = "event"
	board.set_game_state(state.duplicate(true), "foothill")
	_check(ids == _child_ids(board.camera), "all tile IDs survive broadcast")
	_check(not gate.has_node("player1") and gate.tooltip_text.begins_with("0 · 空关门") and not gate.tooltip_text.contains("驻留"), "old tile loses badge and occupant tooltip")
	_check(camp.has_node("player1") and camp.tooltip_text.contains("青岚、白石"), "new tile gains badge and tooltip")
	_check(camp.get_node("player2").get_instance_id() == original_badge, "stationary badge reused")
	_check(gate.text.is_empty() and gate.accessibility_name.contains("空关门") and gate.get_node("Art").texture == Sprites.scaled("quest", 24) and gate.get_theme_stylebox("normal").corner_radius_top_left == 21, "round tile updates its icon and accessible name")
	_check(board.summary.text == "营地", "center updates without numbering, distance or progress")
	state.map.tiles.reverse()
	board.set_game_state(state, "foothill")
	var reordered := _child_ids(board.camera)
	_check(reordered.size() == 2 and reordered.all(func(id): return not ids.has(id)), "changed tile ID sequence rebuilds")
	board.region_tabs.get_child(1).pressed.emit()
	var next := _child_ids(board.camera)
	_check(next.size() == 1 and next.all(func(id): return not reordered.has(id)), "region tab rebuilds board")
	_check(board.camera.get_child(0).tooltip_text.contains("查看首领情报"), "selected region has a gate")
	_check(board.summary.text == "地区预览", "region preview omits cross-region distance")


func _capture(action: Dictionary) -> void:
	_actions.append(action)


func _press(button: Button, expected: Dictionary) -> void:
	_check(button.is_visible_in_tree() and not button.disabled, "button enabled for %s" % expected)
	_actions.clear()
	button.pressed.emit()
	_check(_actions == [expected], "exactly one dispatch %s, received %s" % [expected, _actions])


func _test_roster(roster: Roster, state: Dictionary) -> void:
	roster.dispatch_callable = _capture
	roster.set_game_state(state, "player1")
	var cards := _child_ids(roster.players_list)
	var hand := _child_ids(roster.hand_list)
	var card: Roster.PlayerCard = roster.players_list.get_child(0)
	var playable: ScrollCardNode = roster.hand_list.get_child(0)
	var movement: ScrollCardNode = roster.hand_list.get_child(1)
	_check(card.hp_bar.value == 16 and card.hp_text.text == "16/18" and card.gold_value.text == "70" and card.tooltip_text.contains("金币 70"), "initial HP and gold")
	_check(playable.card_name == Catalog.scroll_name("plunder") and movement.card_name == Catalog.scroll_name("remoteDice"), "catalog hand labels")
	_check(not movement.disabled and movement.tooltip_text == "点击后在地图选择落点", "movement card selects a tile")
	state.players.player1.hp = 7
	state.players.player1.gold = 31
	state.unavailablePlayerIds = ["player2"]
	roster.set_game_state(state.duplicate(true), "player1")
	_check(cards == _child_ids(roster.players_list) and hand == _child_ids(roster.hand_list), "card and hand IDs survive broadcast")
	_check(card.hp_bar.value == 7 and card.hp_text.text == "7/18" and card.gold_value.text == "31" and card.tooltip_text.contains("HP 7/18"), "HP and gold update")
	_check(roster.players_list.get_child(1).accessibility_name.contains("掉线"), "offline badge updates")
	_press(playable, {"type": "useMapScroll", "instanceId": "s-1"})
	state.phase = {"kind": "turnComplete"}
	roster.set_game_state(state, "player1")
	_press(playable, {"type": "useMapScroll", "instanceId": "s-1"})
	_check(not movement.disabled and movement.tooltip_text.contains("已经移动"), "spent movement card remains readable")
	state.activePlayerId = "player2"
	state.erase("viewerPlayableScrollIds")
	roster.set_game_state(state, "player1")
	_check(not playable.disabled and playable.tooltip_text == "现在不是你的地图阶段" and not card.hp_bar.active and card.tooltip_text.contains("待机"), "inactive viewer may inspect")
	state.activePlayerId = "player1"
	state.phase = {"kind": "encounterChoice"}
	roster.set_game_state(state, "player1")
	_check(not playable.disabled and playable.tooltip_text == "现在不是你的地图阶段", "out-of-phase interference card is inspectable")
	state.players.player1.scrolls = [{"instanceId": "s-2", "hidden": true}, {"instanceId": "s-3", "kind": "plunder"}]
	state.turnOrder.reverse()
	roster.set_game_state(state, "player1")
	_check(_child_ids(roster.players_list) == [cards[1], cards[0]], "reordered players keep cards")
	var updated_hand := _child_ids(roster.hand_list)
	_check(updated_hand[0] == hand[1] and not hand.has(updated_hand[1]), "only changed scroll replaced")
	_check(movement.card_name == "未知卷轴" and movement.disabled and movement.back_mark.visible
		and movement.art.texture == null and movement.category_icon.texture == null
		and movement.accessibility_name == "未知卷轴" and movement.accessibility_description.is_empty(), "reused hidden card clears art, icon and accessible details")


func _test_phases(router: Router, state: Dictionary) -> void:
	router.dispatch_callable = _capture
	router.set_game_state(state, "player1")
	_press(router.movement_die, {"type": "rollMovement"})
	_actions.clear()
	router.sync_info(true)
	router.movement_die.pressed.emit()
	_check(not router.movement_die.visible and _actions.is_empty(), "covered die cannot submit a roll")
	router.set_game_state(state, "player2")
	router.movement_die.pressed.emit()
	_check(not router.movement_die.visible and router.movement_die.disabled and _actions.is_empty(), "waiting seat has no roll action")
	state.phase = {"kind": "turnComplete"}
	router.set_game_state(state, "player1")
	_check(not router.movement_die.visible and router.end_turn.icon == null, "end turn has no movement die")
	_press(router.end_turn, {"type": "endTurn"})
	router.set_game_state(state, "player2")
	_check(router.end_turn.disabled, "only active seat can end turn")

	state.phase = {"kind": "encounterDecision", "encounter": {"aPlayerId": "player1", "bPlayerId": "player2",
		"tileIndex": 1, "choiceA": {"status": "pending"}, "choiceB": {"status": "pending"}}}
	router.set_game_state(state, "player1")
	var intents := _child_ids(router.choices)
	router.choices.get_child(0).grab_focus()
	state.phase.encounter.choiceB = {"status": "submitted"}
	router.set_game_state(state.duplicate(true), "player1")
	_check(intents.size() == 3 and _child_ids(router.choices) == intents, "encounter decision IDs survive opponent submission")
	_check(router.choices.get_child(0).has_focus(), "duplicate broadcast preserves choice focus")
	for index in 3:
		_press(router.choices.get_child(index), {"type": "chooseEncounterIntent", "side": "a", "intent": ["trade", "greet", "battle"][index]})
	state.phase.encounter.choiceA = {"status": "chosen", "intent": "greet"}
	router.set_game_state(state, "player1")
	_check(router.choices.get_child_count() == 0 and not router.choices.visible, "submitted viewer waits")
	state.phase.encounter.choiceB = {"status": "pending"}
	router.set_game_state(state, "player2")
	for index in 3:
		_press(router.choices.get_child(index), {"type": "chooseEncounterIntent", "side": "b", "intent": ["trade", "greet", "battle"][index]})
	intents = _child_ids(router.choices)

	state.phase = {"kind": "scrollTargetChoice", "choice": {"playerId": "player1", "candidateIds": ["player2"],
		"scrollKind": "plunder", "effectIndex": 0, "resume": "awaitingRoll"}}
	router.set_game_state(state, "player1")
	var targets := _child_ids(router.choices)
	_check(targets.size() == 1 and not intents.has(targets[0]), "target choice replaces encounter choices")
	state.players.player2.name = "新名字"
	router.set_game_state(state.duplicate(true), "player1")
	_check(_child_ids(router.choices) == targets and router.choices.get_child(0).text == "选择 新名字", "target IDs stable, label updated")
	_press(router.choices.get_child(0), {"type": "chooseScrollTarget", "targetId": "player2"})
	state.phase.choice.scrollKind = "disarm"
	router.set_game_state(state, "player1")
	_check(_child_ids(router.choices) != targets, "new scroll starts distinct target choice")
	router.set_game_state(state, "player2")
	_check(not router.choices.visible, "other seat cannot pick target")

	state.phase = {"kind": "encounterChoice", "choice": {"challengerId": "player1", "opponentIds": ["player2"], "tileIndex": 1}}
	router.set_game_state(state, "player1")
	_press(router.choices.get_child(0), {"type": "chooseEncounterOpponent", "opponentId": "player2"})
	state.phase = {"kind": "battle"}
	router.set_game_state(state, "player1")
	_check(router.guidance.text.contains("战斗") and not router.movement_die.visible and not router.end_turn.visible and not router.choices.visible, "unsupported phase guidance")
