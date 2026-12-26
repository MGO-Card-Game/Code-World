extends "res://tests/unit/run_unit_tests.gd"


const Client = preload("res://scripts/client/net/game_client.gd")
const AnimTests = preload("res://tests/ui/test_anim_playback.gd")
const BattlePresentation = preload("res://tests/ui/test_battle_presentation.gd")
const BattleHand = preload("res://tests/ui/test_battle_hand.gd")
const BattleTests = preload("res://tests/ui/test_battle_pve.gd")
const PveRewardTests = preload("res://tests/ui/test_pve_rewards.gd")
const PvpTests = preload("res://tests/ui/test_battle_pvp.gd")
const TradeTests = preload("res://tests/ui/test_trade_and_outcome_ui.gd")
const ShopRouterTests = preload("res://tests/ui/test_shop_and_router_ui.gd")
const EventChoices = preload("res://tests/ui/test_event_choices.gd")
const OverlayRestore = preload("res://tests/ui/test_overlay_restore.gd")
const MapInspectTests = preload("res://tests/ui/test_map_scroll_and_inspect_ui.gd")
const LobbyTests = preload("res://tests/ui/test_lobby.gd")
const MainScreenTests = preload("res://tests/ui/test_main_screen.gd")
const MapBoardTests = preload("res://tests/ui/test_map_board.gd")
const BoardControlsTests = preload("res://tests/ui/test_board_controls.gd")
const BattleControlsTests = preload("res://tests/ui/test_battle_controls.gd")
const GiantBattleTests = preload("res://tests/ui/test_giant_battles.gd")
const MapEventTests = preload("res://tests/ui/test_map_events.gd")
const ShopTests = preload("res://tests/ui/test_shop_ui.gd")
const HandTests = preload("res://tests/ui/test_hand_overlay.gd")
const ForgeTestsUI = preload("res://tests/ui/test_forge_ui.gd")
const JourneyTests = preload("res://tests/ui/test_journey_ui.gd")
const LocalGameTests = preload("res://tests/integration/test_local_game.gd")
const LocalDebugTests = preload("res://tests/ui/test_local_debug.gd")
const ScrollCastTests = preload("res://tests/ui/test_scroll_cast.gd")
const EventFeedback = preload("res://tests/ui/test_event_feedback.gd")
const Fixture = preload("res://tests/support/game_fixture.gd")
const RoomViews = preload("res://tests/ui/test_room_views.gd")
const CatalogTextTests = preload("res://tests/ui/test_catalog_text.gd")
const ArtTests = preload("res://tests/ui/test_art_integrity.gd")
const ProfileTests = preload("res://tests/integration/test_client_profile.gd")
const SceneWiring = preload("res://tests/ui/test_scene_wiring.gd")
const AudioTests = preload("res://tests/ui/test_audio.gd")
const SettingsTests = preload("res://tests/ui/test_settings.gd")
const UI_GROUPS := ["battle", "map", "shop", "session"]


func _run() -> void:
	var group := ""
	for arg in OS.get_cmdline_user_args():
		if arg == "--ui" or arg.begins_with("--ui="):
			if not group.is_empty() or arg.trim_prefix("--ui=") not in UI_GROUPS:
				printerr("请指定一个界面测试组 --ui=" + " / ".join(UI_GROUPS))
				quit(2)
				return
			group = arg.trim_prefix("--ui=")
	if group.is_empty():
		_run_units()
	if group in ["", "session"]:
		ArtTests.new(_check).run()
		CatalogTextTests.new(_check).run()
	var profiles := DirAccess.create_temp("dicebound_lobby_")
	if profiles == null:
		_check(false, "无法创建大厅测试档案")
		quit(1)
		return
	var client: Client = root.get_node("GameClient")
	client.identity_path = profiles.get_current_dir().path_join("lobby.cfg")
	if group in ["", "session"]:
		ProfileTests.new().run(_check, client)
	var initial_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	# 无窗口时 Godot 会在帧间休眠。缩短休眠，保留布局帧数、真实计时和有窗口时的行为。
	var sleep_usec := OS.low_processor_usage_mode_sleep_usec
	if DisplayServer.get_name() == "headless":
		OS.low_processor_usage_mode_sleep_usec = mini(sleep_usec, 1000)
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
		await _run_client_cases(main, client, group)
		await _run_view_cases(main, client, group)
		main.queue_free()
	OS.low_processor_usage_mode_sleep_usec = sleep_usec
	await process_frame
	# 无界面模式下两帧可能早于音频线程回收最后一批播放对象。
	await create_timer(0.2).timeout
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == initial_orphans, "scene cleanup leaves no orphan nodes")
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check(orphans == 0, "absolute orphan node count after cleanup")
	if profiles.file_exists("lobby.cfg"):
		_check(profiles.remove("lobby.cfg") == OK, "清理临时大厅档案")
	profiles = null
	_finish("Godot tests" if group.is_empty() else "UI tests (%s)" % group)


## 先走实际客户端，再让界面测试接管派发回调。
func _run_client_cases(main: Node, client: Client, group: String) -> void:
	var previous := client.load_settings()
	if group in ["", "session"]:
		_check(main.audio.event_audio.muted and not main.audio.event_audio.playing()
			and not main.audio.lobby_music.playing and not main.audio.campfire.playing, "旧静音档案加载时尚未播放任何声音")
		# 旧档初始静音。真正启用音效后核对实际声部，最后恢复设置页需要的旧偏好。
		main._on_mute_toggled(false, previous.music_muted)
		await LocalGameTests.new(_check, main, client).run()
	if group in ["", "battle"]:
		await ScrollCastTests.new(_check, main, client).run()
	if group in ["", "map"]:
		await BoardControlsTests.new(_check, main, client).run()
		await EventFeedback.new(_check, main, client).run()
	if group in ["", "battle"]:
		await BattleControlsTests.new(_check, main, client).run()
		await GiantBattleTests.new(_check, main, client).run()
		await PveRewardTests.new(_check, main, client).run()
	if group in ["", "map"]:
		await MapEventTests.new(_check, main, client).run()
	if group in ["", "shop"]:
		await ShopTests.new(_check, main, client).run()
		await HandTests.new(_check, main, client).run()
		await ForgeTestsUI.new(_check, main, client).run()
		await JourneyTests.new(_check, main, client).run()
	if group in ["", "session"]:
		await LocalDebugTests.new(_check, main, client).run()
		await RoomViews.new(_check).run(main, client)
		main._on_mute_toggled(previous.muted, previous.music_muted)
		await SettingsTests.new(_check, main, client).run()


func _run_view_cases(main: Node, client: Client, group: String) -> void:
	if group in ["", "session"]:
		SceneWiring.new(_check).run(main, client)
		AudioTests.new(_check).run(main)
	if group in ["", "map"]:
		var anim := AnimTests.new(_check)
		anim.test_scene(main, Fixture.make_state())
		anim.test_travel(main, Fixture.make_state())
	if group in ["", "battle"]:
		var pve := BattleTests.make_room(Fixture.make_state())
		await BattlePresentation.new(_check, main, pve).run()
		await BattleTests.new(_check, main, pve).run()
		await BattleHand.new(_check, main, pve).run()
		PvpTests.new(_check, main, Fixture.make_state()).run()
	if group in ["", "shop"]:
		TradeTests.new(_check, main, Fixture.make_state()).run()
		ShopRouterTests.new(_check, main, Fixture.make_state()).run()
	if group in ["", "map"]:
		var map_state := Fixture.make_state()
		await EventChoices.new(_check, main, map_state).run()
		await MapInspectTests.new(_check, main, map_state).run()
		await OverlayRestore.new(_check, main, map_state).run()
		await MapBoardTests.new(_check, main, Fixture.make_state()).run()
	if group in ["", "session"]:
		await LobbyTests.new().run(_check, main)
	if group in ["", "map"]:
		await MainScreenTests.new(_check, main, Fixture.make_state()).run()


func _test_window_fit(main: Node) -> void:
	var original := root.size
	for sample: Vector2i in [Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1919, 1079),
			Vector2i(1920, 1080), Vector2i(2560, 1348), Vector2i(3440, 1440), Vector2i(3840, 2160)]:
		root.size = sample
		main._process(0.0)
		_check(root.content_scale_size == Vector2i(960, 540) and main.size == Vector2(960, 540)
			and root.content_scale_aspect == Window.CONTENT_SCALE_ASPECT_KEEP, "固定构图 " + str(sample))
	root.size = original
	main._process(0.0)
