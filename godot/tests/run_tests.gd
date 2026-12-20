extends "res://tests/unit/run_unit_tests.gd"


const Client = preload("res://scripts/client/net/game_client.gd")
const AnimTests = preload("res://tests/ui/test_anim_playback.gd")
const BattlePresentation = preload("res://tests/ui/test_battle_presentation.gd")
const BattleHand = preload("res://tests/ui/test_battle_hand.gd")
const BattleTests = preload("res://tests/ui/test_battle_pve.gd")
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
const Fixture = preload("res://tests/support/game_fixture.gd")
const RoomViews = preload("res://tests/ui/test_room_views.gd")
const ArtTests = preload("res://tests/ui/test_art_integrity.gd")
const ProfileTests = preload("res://tests/integration/test_client_profile.gd")
const SceneWiring = preload("res://tests/ui/test_scene_wiring.gd")


func _run() -> void:
	_run_units()
	ArtTests.new(_check).run()
	var profiles := DirAccess.create_temp("dicebound_lobby_")
	if profiles == null:
		_check(false, "无法创建大厅测试档案")
		quit(1)
		return
	var client: Client = root.get_node("GameClient")
	client.identity_path = profiles.get_current_dir().path_join("lobby.cfg")
	ProfileTests.new().run(_check, client)
	var initial_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	var anim := AnimTests.new(_check)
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
		await HandTests.new(_check, main, client).run()
		await ForgeTestsUI.new(_check, main, client).run()
		await JourneyTests.new(_check, main, client).run()
		await LocalDebugTests.new(_check, main, client).run()
		await RoomViews.new(_check).run(main, client)
		SceneWiring.new(_check).run(main, client)
		anim.test_scene(main, Fixture.make_state())
		anim.test_travel(main, Fixture.make_state())
		var pve := BattleTests.make_room(Fixture.make_state())
		await BattlePresentation.new(_check, main, pve).run()
		await BattleTests.new(_check, main, pve).run()
		await BattleHand.new(_check, main, pve).run()
		PvpTests.new(_check, main, Fixture.make_state()).run()
		TradeTests.new(_check, main, Fixture.make_state()).run()
		ShopRouterTests.new(_check, main, Fixture.make_state()).run()
		var map_state := Fixture.make_state()
		await EventChoices.new(_check, main, map_state).run()
		await MapInspectTests.new(_check, main, map_state).run()
		await OverlayRestore.new(_check, main, map_state).run()
		await MapBoardTests.new(_check, main, Fixture.make_state()).run()
		await LobbyTests.new().run(_check, main)
		await MainScreenTests.new(_check, main, Fixture.make_state()).run()
		main.queue_free()
	await process_frame
	# 无界面模式下两帧可能早于音频线程回收最后一批播放对象。
	await create_timer(0.2).timeout
	_check(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT) == initial_orphans, "scene cleanup leaves no orphan nodes")
	var orphans := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	_check(orphans == 0, "absolute orphan node count after cleanup")
	if profiles.file_exists("lobby.cfg"):
		_check(profiles.remove("lobby.cfg") == OK, "清理临时大厅档案")
	profiles = null
	_finish("Godot tests")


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
