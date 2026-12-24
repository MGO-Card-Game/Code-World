extends Control

## Renders the active seat's RoomView and sends GameActions to its host.

signal presentation_rate_changed(rate: float)

const Overlays = preload("res://scripts/client/app/overlay_coordinator.gd")
const InputRouter = preload("res://scripts/client/app/input_router.gd")
const AudioDirector = preload("res://scripts/client/app/audio_director.gd")
const WindowFit = preload("res://scripts/client/app/window_fit.gd")
const THEME_FACTORY = preload("res://scripts/client/ui/art/ui_theme.gd")

const STATUS_LABELS := {
	"idle": "未连接",
	"connecting": "连接中…",
	"online": "服务器在线",
	"local": "本机对局",
	"offline": "连接已断开，正在等待重连",
}

const Board = preload("res://scripts/client/ui/board/mountain_board.gd")
const BoardControls = preload("res://scripts/client/ui/board/board_controls.gd")
const Roster = preload("res://scripts/client/ui/board/roster_panel.gd")
const Router = preload("res://scripts/client/ui/overlays/phase_overlay_router.gd")
const Playback = preload("res://scripts/client/playback/playback_controller.gd")
const Scenery = preload("res://scripts/client/ui/lobby/lobby_scenery.gd")
const Lobby = preload("res://scripts/client/ui/lobby/lobby_screen.gd")
const WaitingRoom = preload("res://scripts/client/ui/lobby/waiting_room_panel.gd")
const LocalMenu = preload("res://scripts/client/ui/lobby/local_game_menu.gd")
const SettingsPanel = preload("res://scripts/client/ui/lobby/settings_panel.gd")

@onready var lobby_scenery: Scenery = $LobbyScenery
@onready var top_glow: ColorRect = $TopGlow
@onready var status_row: HBoxContainer = $StatusRow
@onready var status_chip: PanelContainer = $StatusRow/StatusChip
@onready var status_dot: ColorRect = $StatusRow/StatusChip/Row/Dot
@onready var connection_status: Label = $StatusRow/StatusChip/Row/ConnectionStatus
@onready var notice_banner: PanelContainer = $NoticeBanner
@onready var notice: Label = $NoticeBanner/Notice
@onready var lobby_panel: Lobby = $Margin/Root/Screens/Lobby
@onready var room_panel: WaitingRoom = $Margin/Root/Screens/Room
@onready var game_panel: Control = $Game

@onready var board_controls: BoardControls = $Game/Header
@onready var game_room_code: Label = $Game/Header/Status/RoomCode
@onready var game_connection: Label = $Game/Header/Status/Connection
@onready var game_menu: Button = $GameMenu
@onready var room_actions: Control = $RoomActions
@onready var room_leave: Button = $RoomActions/RoomLeave
@onready var room_settings: Button = $RoomActions/Settings
@onready var lobby_settings: Button = $LobbySettings
@onready var settings: SettingsPanel = $SettingsPanel
@onready var roster: Roster = $Game/Roster
@onready var board: Board = $Game/Board
@onready var router: Router = $Game/ActionDock
@onready var overlay_host: Overlays = $OverlayHost
@onready var playback_speed: Button = $PlaybackSpeed
@onready var speed_badge := THEME_FACTORY.ButtonCaption.new(playback_speed, {
	&"font_color": THEME_FACTORY.TEXT, &"font_focus_color": THEME_FACTORY.GOLD_BRIGHT,
	&"font_hover_color": THEME_FACTORY.GOLD_BRIGHT, &"font_pressed_color": THEME_FACTORY.GOLD_BRIGHT,
	&"font_hover_pressed_color": THEME_FACTORY.GOLD_BRIGHT,
})
@onready var local_menu: LocalMenu = $LocalMenu
@onready var battle_panel := overlay_host.battle_panel
@onready var outcome_overlay := overlay_host.outcome_overlay
@onready var shop_casino_overlay := overlay_host.shop_casino_overlay
@onready var map_event_overlay := overlay_host.map_event_overlay
@onready var inspect_overlay := overlay_host.inspect_overlay
@onready var inputs := InputRouter.new()

var _presentation_rate := 1.0
var _current_room: Dictionary = {}
var _notice_timeout := -1.0
var playback := Playback.new()
var audio := AudioDirector.new()
var _preferences := {}
var _save_delay := Timer.new()
var _settings_origin: Button


func _input(event: InputEvent) -> void:
	if not settings.visible and inputs.handle_input(event):
		get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if settings.visible and not (event is InputEventKey and event.keycode == KEY_F11):
		return
	if inputs.handle_unhandled_key(event):
		get_viewport().set_input_as_handled()


func _room_snapshot() -> Dictionary:
	return _current_room


func _refresh_game() -> void:
	_show_game(_current_room.state)


func _ready() -> void:
	_bind_presentation()
	WindowFit.fit(get_window())
	WindowFit.fill(get_window())
	theme = THEME_FACTORY.build()
	_apply_surface_styles()
	lobby_panel.set_player_name(GameClient.load_player_name())
	_setup_settings()
	lobby_scenery.traveler_count = lobby_panel.selected_capacity()
	_bind_lobby_and_menu()
	_bind_board_tools()
	_bind_room()
	_on_status_changed(GameClient.status)
	_show_lobby()


func _bind_presentation() -> void:
	if not router.dispatch_callable.is_valid():
		router.dispatch_callable = GameClient.dispatch
	if not roster.dispatch_callable.is_valid():
		roster.dispatch_callable = GameClient.dispatch
	audio.attach(self, playback, board, battle_panel, roster.deal)
	overlay_host.bind_game(playback, router, board, roster, game_panel, _room_snapshot)
	overlay_host.refresh_requested.connect(_refresh_game)
	overlay_host.presentation_changed.connect(_on_overlays_changed)
	inputs.bind_game(GameClient, _room_snapshot, playback, game_panel, board, roster, router, overlay_host)
	inputs.bind_tools(board_controls, game_menu, room_actions, local_menu)
	# 最后加入的子节点先看见输入，弹窗消费 Esc 前也能切回键盘提示。
	add_child(inputs)
	inputs.fullscreen_requested.connect(_toggle_fullscreen)
	inputs.menu_requested.connect(_set_local_menu)
	inputs.debug_requested.connect(_open_local_debug)
	inputs.skip_requested.connect(_skip_playback)
	inputs.selection_cleared.connect(_sync_map_center)
	playback.queue.restarted.connect(_clear_game_ui)
	presentation_rate_changed.connect(audio.set_presentation_rate)
	presentation_rate_changed.connect(func(rate: float) -> void: roster.presentation_rate = rate)
	presentation_rate_changed.connect(func(rate: float) -> void: battle_panel.presentation_rate = rate)
	presentation_rate_changed.connect(outcome_overlay.set_presentation_rate)
	presentation_rate_changed.connect(map_event_overlay.set_presentation_rate)
	presentation_rate_changed.connect(shop_casino_overlay.set_presentation_rate)


func _bind_lobby_and_menu() -> void:
	lobby_panel.create_requested.connect(_on_create_room)
	lobby_panel.player_name_saved.connect(GameClient.save_player_name)
	lobby_panel.join_requested.connect(_on_join_room)
	lobby_panel.local_requested.connect(GameClient.start_local_game)
	lobby_panel.capacity_changed.connect(_on_capacity_changed)
	lobby_panel.mute_toggled.connect(_on_mute_toggled)
	room_panel.start_requested.connect(GameClient.start_game)
	room_panel.leave_requested.connect(_on_leave_room)
	room_panel.copy_code_requested.connect(_on_copy_room_code)
	game_menu.pressed.connect(_on_game_menu)
	room_leave.pressed.connect(_on_leave_room)
	router.return_to_lobby_requested.connect(_on_leave_room)
	local_menu.resume.pressed.connect(_set_local_menu.bind(false))
	local_menu.restart.pressed.connect(_restart_local_game)
	local_menu.leave.pressed.connect(_on_leave_room)
	local_menu.debug_requested.connect(_open_local_debug)
	local_menu.debug_closed.connect(_set_local_menu.bind(false))


func _bind_board_tools() -> void:
	board.region_tabs = $Game/RegionTabs
	board.camera.movement_die = router.movement_die
	board.camera.tile_actions = router.tile_actions
	board.camera.side_actions = router.extras
	board_controls.bind(board, roster)
	board_controls.center_changed.connect(_sync_map_center)
	roster.card_peeked.connect(_show_card_detail)
	playback_speed.toggled.connect(_on_playback_speed_toggled)
	GameClient.playback_speed_changed.connect(_set_playback_speed)
	battle_panel.bind_tools(game_menu, playback_speed)
	game_panel.visibility_changed.connect(_sync_game_tools)


func _bind_room() -> void:
	GameClient.action_pending_changed.connect(battle_panel.set_request_pending)
	GameClient.action_pending_changed.connect(_on_decision_request_pending)
	GameClient.status_changed.connect(_on_status_changed)
	GameClient.local_debug_edited.connect(_on_debug_edited)
	GameClient.room_changed.connect(_on_room_changed)
	GameClient.error_received.connect(_show_notice)
	GameClient.room_closed.connect(_on_room_closed)


func _apply_surface_styles() -> void:
	RenderingServer.set_default_clear_color(THEME_FACTORY.CLEAR_BACKGROUND)
	$Background.texture.gradient.colors = PackedColorArray(THEME_FACTORY.BACKGROUND_GRADIENT)
	top_glow.color = THEME_FACTORY.TOP_GLOW
	$OverlayHost.color = THEME_FACTORY.OVERLAY_DIM
	# 棋盘和战斗正文用平涂字色，带硬阴影的标题和卡名各自指定偏移。
	var plain_body := Theme.new()
	plain_body.set_color("font_shadow_color", &"Label", Color.TRANSPARENT)
	game_panel.theme = plain_body
	battle_panel.theme = plain_body
	board_controls.style_tool(battle_panel.log_button, "journal", "战斗记录", "查看完整战斗记录")
	board_controls.style_tool(game_menu, "menu", "菜单", "房间操作")
	for pair: Array in [[room_settings, room_leave], [room_leave, room_settings]]:
		var button: Button = pair[0]
		var other := button.get_path_to(pair[1])
		button.focus_previous = other
		button.focus_next = other
		button.focus_neighbor_top = other
		button.focus_neighbor_bottom = other
	room_leave.icon = BoardControls.Icons.get_icon("leave")
	room_leave.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	room_leave.add_theme_stylebox_override("normal", THEME_FACTORY.pixel_box(THEME_FACTORY.FIELD_BG, THEME_FACTORY.DANGER, 8))
	room_leave.add_theme_stylebox_override("hover", THEME_FACTORY.pixel_box(THEME_FACTORY.TOAST_ERR_BG, THEME_FACTORY.DANGER, 8))
	room_leave.add_theme_color_override("font_color", THEME_FACTORY.DANGER)
	playback_speed.icon = BoardControls.Icons.get_icon("speed")
	playback_speed.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	playback_speed.add_theme_constant_override("h_separation", 2)
	playback_speed.add_theme_stylebox_override("normal", THEME_FACTORY.pixel_box(THEME_FACTORY.LOBBY_GHOST_BG, THEME_FACTORY.BORDER, 4))
	playback_speed.add_theme_stylebox_override("hover", THEME_FACTORY.pixel_box(THEME_FACTORY.PANEL_RAISED, THEME_FACTORY.GOLD, 4))
	var fast := THEME_FACTORY.pixel_box(THEME_FACTORY.WOOD, THEME_FACTORY.GOLD_BRIGHT, 4)
	playback_speed.add_theme_stylebox_override("pressed", fast)
	playback_speed.add_theme_stylebox_override("hover_pressed", fast)
	speed_badge.corner_badge = true
	speed_badge.add_theme_stylebox_override("normal", THEME_FACTORY.pixel_box(THEME_FACTORY.WOOD_DARK, THEME_FACTORY.BORDER_WARM, 2))
	THEME_FACTORY.apply_text_outline(speed_badge, 1)
	playback_speed.add_child(speed_badge)
	for label: Label in [game_room_code, game_connection]:
		THEME_FACTORY.apply_text_shadow(label, 1)
	var chip_style := THEME_FACTORY.flat_box(THEME_FACTORY.LOBBY_CHIP_BG, THEME_FACTORY.LOBBY_CHIP_LINE, THEME_FACTORY.UNIT, 4)
	chip_style.content_margin_left = 8
	chip_style.content_margin_right = 8
	status_chip.add_theme_stylebox_override("panel", chip_style)
	notice_banner.add_theme_stylebox_override("panel", THEME_FACTORY.pixel_box(THEME_FACTORY.TOAST_ERR_BG, THEME_FACTORY.TOAST_ERR_LINE, 6))


func _show_card_detail(detail: String) -> void:
	router.show_card_detail(detail)
	_sync_map_center()


## 掷骰时只清空棋盘中央的其他内容，保留顶部信息、旅者头像和手牌。
func _sync_map_center() -> void:
	var playing := playback.is_playing() and not battle_panel.spectator_minimized
	var modal_open := overlay_host.visible and not inspect_overlay.visible
	var receiving := outcome_overlay.showing_rewards() or map_event_overlay.showing_rewards() or shop_casino_overlay.showing_rewards()
	# 领奖卡面和操作按钮下方不再重复显示刚发放的手牌。收起结果即恢复原页。
	roster.hand_list.visible = not receiving and not overlay_host.hand_overlay.visible
	roster.hand_count.visible = not overlay_host.visible and not receiving
	var picking := board.movement_picker.visible
	var locked := playing or router.choices.visible or modal_open or picking
	var reading := board_controls.sync_tools(locked, overlay_host.visible or local_menu.visible)
	router.extras.visible = not modal_open and not board.region_tabs.visible and not board.rolling_own_die()
	var roll_event := playback.rolling_map_die()
	# 领奖背景透明，收起下层重复的阶段标题、旁白和位置，最小化后恢复。
	var casting := roster.cast.visible or roster.target_cast.visible
	router.sync_info(picking or modal_open or reading or board.travel.visible or roll_event or casting, board.is_preview(), picking)
	board.set_center_occupied(picking or modal_open or reading or casting or roster.deal.visible or router.info.visible or router.movement_die.visible, router.info.visible or picking)


func _on_create_room(name_text: String, selected_capacity: int) -> void:
	_clear_notice()
	GameClient.create_room(name_text, selected_capacity)


func _on_join_room(raw_code: String, name_text: String) -> void:
	_clear_notice()
	var code := raw_code.strip_edges().to_upper()
	if code.length() != 5:
		_show_notice("请输入 5 位房间码")
		return
	GameClient.join_room(code, name_text)


func _on_capacity_changed(selected_capacity: int) -> void:
	lobby_scenery.traveler_count = selected_capacity


func _on_mute_toggled(muted: bool, music_muted: bool) -> void:
	_preferences.muted = muted
	_preferences.music_muted = music_muted
	_apply_settings()
	_save_settings()


func _setup_settings() -> void:
	_save_delay.one_shot = true
	_save_delay.wait_time = 0.25
	_save_delay.timeout.connect(_save_settings)
	add_child(_save_delay)
	for button: Button in [lobby_settings, room_settings, local_menu.settings]:
		button.icon = BoardControls.Icons.get_icon("settings")
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.add_theme_constant_override("h_separation", 8)
		button.pressed.connect(_open_settings.bind(button))
	settings.setting_changed.connect(_on_setting_changed)
	settings.defaults_requested.connect(_reset_settings)
	settings.close_requested.connect(_close_settings)
	settings.preview_requested.connect(audio.play_preview)
	_preferences = GameClient.load_settings()
	if _preferences.fullscreen:
		WindowFit.set_fullscreen(get_window(), true)
	_preferences.fullscreen = WindowFit.fullscreen(get_window())
	_apply_settings()


func _open_settings(origin: Button) -> void:
	if not origin.is_visible_in_tree() or settings.visible:
		return
	_settings_origin = game_menu if origin == room_settings else origin
	room_actions.hide()
	inputs.release_fast()
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	settings.show()
	settings.sliders.master.grab_focus()
	audio.confirm_local()


func _close_settings() -> void:
	if not settings.visible:
		return
	if not _save_delay.is_stopped():
		_save_settings()
	audio.preview.stop()
	settings.hide()
	focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED
	if is_instance_valid(_settings_origin) and _settings_origin.is_visible_in_tree():
		_settings_origin.grab_focus()
	_settings_origin = null


func _on_setting_changed(key: String, value: Variant) -> void:
	if key == "music" or key == "sfx":
		_preferences["music_muted" if key == "music" else "muted"] = value == 0
		if value > 0:
			_preferences[key] = value
	elif key == "fullscreen":
		WindowFit.set_fullscreen(get_window(), value)
		_preferences.fullscreen = WindowFit.fullscreen(get_window())
	else:
		_preferences[key] = value
	_apply_settings()
	if settings.sliders.has(key):
		_save_delay.start()
	else:
		_save_settings()


func _toggle_fullscreen() -> void:
	_on_setting_changed("fullscreen", not WindowFit.fullscreen(get_window()))


func _apply_settings() -> void:
	settings.sync(_preferences)
	lobby_panel.set_muted(_preferences.muted, _preferences.music_muted)
	audio.apply_settings(_preferences)


func _reset_settings() -> void:
	_preferences.merge({"master":100, "music":100, "sfx":100, "muted":false, "music_muted":false, "mute_unfocused":false}, true)
	_on_setting_changed("fullscreen", false)


func _save_settings() -> void:
	_save_delay.stop()
	if GameClient.save_settings(_preferences) != OK:
		_show_notice("无法保存游戏设置，本次调整仅在本次运行中有效。")


func _exit_tree() -> void:
	if not _save_delay.is_stopped():
		_save_settings()


func _on_copy_room_code(code: String) -> void:
	if code.is_empty() or code == "-----":
		return
	DisplayServer.clipboard_set(code)
	_show_notice("已复制房间码 %s" % code, true, 2.4)


func _on_game_menu() -> void:
	if not game_menu.is_visible_in_tree():
		return
	inputs.cancel_movement_pick()
	roster.close_info()
	if GameClient.is_local_game():
		_set_local_menu(true)
	else:
		board_controls.close_popups()
		battle_panel.close_popups()
		room_actions.visible = not room_actions.visible
		if room_actions.visible:
			room_settings.grab_focus()


func _on_playback_speed_toggled(fast: bool) -> void:
	if _current_room.has("fastPlayback"):
		# 房主也等房间服广播后再切速。
		playback_speed.set_pressed_no_signal(_current_room.fastPlayback)
		GameClient.request_playback_speed(fast)
		return
	var previous := _presentation_rate
	GameClient.save_fast_playback(fast)
	_set_playback_speed(fast)
	if _presentation_rate != previous:
		audio.confirm_local()


## 应用倍率不触发按钮回调，保留事件顺序、当前进度和玩家输入。
func _set_playback_speed(fast: bool) -> void:
	var shared := _current_room.has("fastPlayback")
	playback_speed.set_pressed_no_signal(fast)
	playback_speed.disabled = shared and not GameClient.can_change_room_speed()
	playback_speed.mouse_default_cursor_shape = Control.CURSOR_ARROW if playback_speed.disabled else Control.CURSOR_POINTING_HAND
	playback_speed.text = "2×" if fast else "1×"
	speed_badge.text = playback_speed.text
	playback_speed.accessibility_name = ("房间演出倍速 " if shared else "演出倍速 ") + playback_speed.text
	var target := "1×" if fast else "2×"
	if not shared:
		playback_speed.accessibility_description = "切换至 %s，适用于发牌、掷骰、走格、战斗和领奖" % target
	elif GameClient.status == "finished":
		playback_speed.accessibility_description = "本局已结束"
	elif GameClient.status != "online":
		playback_speed.accessibility_description = "等待重新连接"
	elif playback_speed.disabled:
		playback_speed.accessibility_description = "只有房主可以调整演出倍速"
	else:
		playback_speed.accessibility_description = "将全房演出切换至 %s" % target
	playback_speed.tooltip_text = playback_speed.accessibility_name + " · " + playback_speed.accessibility_description
	_sync_presentation_rate()


## 暂停时只保留按钮的选择，恢复时一次性通知各视图。
func _sync_presentation_rate() -> void:
	var rate := 2.0 if playback_speed.button_pressed else 1.0
	if local_menu.visible:
		rate = 0.0
	if rate != _presentation_rate:
		_presentation_rate = rate
		presentation_rate_changed.emit(rate)


func _sync_game_tools() -> void:
	# 菜单和倍速与弹层同级，换场景不再创建或移动按钮。
	var active := game_panel.visible and not local_menu.visible and not inspect_overlay.visible
	lobby_settings.visible = not game_panel.visible
	game_menu.visible = active
	playback_speed.visible = active
	if not active:
		room_actions.hide()


func _set_local_menu(open: bool) -> void:
	if open == local_menu.visible:
		return
	if open:
		inputs.cancel_movement_pick()
	if open and GameClient.can_debug_local():
		local_menu.enable_debug()
	if not open:
		local_menu.hide_debug()
	local_menu.visible = open
	inputs.release_fast()
	_sync_game_tools()
	_sync_presentation_rate()
	_sync_map_center()
	overlay_host.sync_focus($Margin, open)
	if open:
		battle_panel.close_popups()
		board_controls.close_popups()
		roster.close_info()
		local_menu.resume.grab_focus()
	elif game_menu.is_visible_in_tree():
		game_menu.grab_focus()


func _open_local_debug() -> void:
	if GameClient.can_debug_local() and game_panel.visible:
		_set_local_menu(true)
		local_menu.show_debug(_debug_draft_reason)


func _debug_draft_reason(seat: String, command: String) -> String:
	if seat == _current_room.seat and command in ["clear", "move"]:
		if command == "clear" and battle_panel.visible and battle_panel.has_selected_cards():
			return "请先取消已选的战斗卷轴"
		if inspect_overlay.visible and inspect_overlay.has_scroll_selection():
			return "请先关闭正在查看的卷轴"
	if command == "move" and shop_casino_overlay.camp_shop_open:
		return "请先离开营地商栈"
	return ""


func _on_debug_edited(seat: String, command: String) -> void:
	# 与手动跳过共用收尾逻辑。没有换席，已显示的金币收据仍需要本席事件记录。
	_skip_playback()
	if command == "move" and seat == _current_room.seat:
		board.reset_selection()
		board_controls.close_map_tools()


func _restart_local_game() -> void:
	if local_menu.visible and GameClient.is_local_game():
		_set_local_menu(false)
		GameClient.dispatch({"type":"restart"})


func _on_leave_room() -> void:
	GameClient.leave_room()
	_current_room = {}
	_show_lobby()


func _on_status_changed(next_status: String) -> void:
	if next_status == "idle":
		_set_playback_speed(GameClient.load_fast_playback())
	elif _current_room.has("fastPlayback"):
		_set_playback_speed(_current_room.fastPlayback)
	if next_status not in ["local", "online"]:
		inputs.cancel_movement_pick()
	game_menu.accessibility_description = "暂停、设置、重新开局或返回大厅" if next_status == "local" else "游戏设置或离开房间"
	game_menu.tooltip_text = "菜单 · " + game_menu.accessibility_description
	if next_status != "local" and local_menu.debug_button != null:
		_set_local_menu(false)
		local_menu.reset_debug()
	status_chip.visible = next_status != "idle"
	connection_status.text = str(STATUS_LABELS.get(next_status, next_status))
	status_dot.color = THEME_FACTORY.STATUS_DOTS.get(next_status, THEME_FACTORY.MUTED)
	connection_status.add_theme_color_override("font_color", THEME_FACTORY.STATUS_TEXTS.get(next_status, THEME_FACTORY.TEXT))
	game_connection.text = "已断线，等待重连" if next_status == "offline" else connection_status.text
	game_connection.tooltip_text = connection_status.text
	game_connection.visible = next_status in ["connecting", "offline"]
	lobby_panel.set_busy(next_status == "connecting")


func _on_room_changed(next_room: Dictionary) -> void:
	_clear_notice()
	_prepare_room_change(next_room)
	_current_room = next_room
	var state = next_room.get("state")
	if state is Dictionary:
		if next_room.has("fastPlayback"):
			_set_playback_speed(next_room.fastPlayback)
		playback.sync_state(state)
		_show_game(state as Dictionary)
	else:
		_show_waiting_room()


## 先按旧房间和旧视角清理，再允许新快照覆盖当前房间。
func _prepare_room_change(next_room: Dictionary) -> void:
	if next_room.get("seat") != _current_room.get("seat"):
		room_actions.hide()
		audio.reset_events()
		board_controls.focus_toggle.button_pressed = false
		board_controls.close_map_tools()
		overlay_host.change_viewer()
		var incoming = next_room.get("state")
		playback.change_viewer(incoming.get("lastEvents", []) if incoming is Dictionary else [])
		if GameClient.is_local_game():
			shop_casino_overlay.close_camp_shop()
	if next_room.get("code") != _current_room.get("code"):
		_reset_presentation()
	elif next_room.get("resumed", false):
		# The same phase may have a new pending choice. Keep the event
		# watermark and board viewpoint, but never keep an unsent draft.
		playback.resume_from_snapshot()
		var same_session: bool = next_room.get("seat") == _current_room.get("seat") \
			and next_room.get("gameId") == _current_room.get("gameId")
		_clear_game_ui(true, same_session)


func _on_room_closed(reason: String) -> void:
	_current_room = {}
	_show_lobby()
	_show_notice(reason)


func _show_lobby() -> void:
	_reset_presentation()
	audio.present_lobby(true)
	lobby_scenery.visible = true
	lobby_scenery.show_camp = true
	top_glow.visible = false
	status_row.visible = true
	lobby_panel.visible = true
	room_panel.visible = false
	game_panel.visible = false


func _show_waiting_room() -> void:
	_reset_presentation()
	audio.present_lobby(true)
	lobby_scenery.visible = true
	lobby_scenery.show_camp = false
	top_glow.visible = false
	status_row.visible = true
	lobby_panel.visible = false
	room_panel.visible = true
	game_panel.visible = false
	room_panel.sync_room(_current_room)


func _process(delta: float) -> void:
	# Polled because Window.size_changed stays silent when only the integer factor's
	# remainder changes, e.g. 960×540 to 1280×720.
	WindowFit.fill(get_window())
	if _notice_timeout > 0.0:
		_notice_timeout -= delta
		if _notice_timeout <= 0.0:
			_clear_notice()
	if playback.is_playing() and not local_menu.visible:
		if _advance_playback(delta * 1000.0):
			_show_game(_current_room.state)
		else:
			var progress := playback.queue.progress()
			board.animate(progress)
			roster.animate(progress)
			overlay_host.animate(playback.queue.current_event(), progress)
			audio.present_event(_current_room.get("seat", ""))


func _advance_playback(delta_ms: float) -> bool:
	if not inputs.space_fast or _presentation_rate != 1.0:
		return playback.advance(delta_ms * _presentation_rate)
	var changed := false
	# 空格仍只临时加速战斗。长帧跨到地图时，剩余时间恢复为玩家选择的倍率。
	while delta_ms > 0 and playback.is_playing():
		var rate := 1.0 if playback.lingering_battle.is_empty() else 2.0
		var step := minf(delta_ms, float(playback.queue.remaining_ms()) / rate)
		changed = playback.advance(step * rate) or changed
		delta_ms -= step
	return changed


func _skip_playback() -> void:
	var events := playback.queue.pending_events()
	events.push_front(playback.queue.current_event())
	var destination := board.region_after_skip(events)
	var drained := playback.drain()
	if drained:
		audio.reset_events()
		_show_game(_current_room.state, destination)
		roster.finish_handoff()
	overlay_host.finish_reveals(drained)


func _on_decision_request_pending(pending: bool) -> void:
	if _current_room.get("state") is not Dictionary:
		return
	if pending:
		inputs.cancel_movement_pick()
	overlay_host.set_request_pending(_current_room, pending)


func _show_game(state: Dictionary, board_region := "") -> void:
	if not game_panel.visible:
		_close_settings()
	audio.present_lobby(false)
	lobby_scenery.visible = false
	top_glow.visible = false
	status_row.visible = false
	lobby_panel.visible = false
	room_panel.visible = false
	game_panel.visible = true
	var viewer: String = _current_room.get("seat", "")
	var local := GameClient.is_local_game()
	_update_summit_status(state, viewer, local)
	var map_view := playback.map_view(state)
	inputs.revalidate_movement_pick()
	roster.set_game_state(map_view, viewer, playback)
	# 背包直接用药时档案继续打开，亮牌从被用掉的物品位置飞出。
	if roster.cast.visible and inspect_overlay.visible and viewer == playback.queue.current_event().playerId:
		roster.cast.remember_origins(state, inspect_overlay.inventory, inspect_overlay.inventory.scroll_buttons)
		roster.cast.animate(playback.queue.progress())
	roster.journal.set_game_state(state, str(_current_room.get("code", "")), viewer, playback)
	board.set_game_state(map_view, board_region, playback, viewer)
	overlay_host.present(_current_room, map_view, local, GameClient.has_pending_action())
	_sync_map_center()
	audio.present_music(local, state, _current_room.get("resumed", false))
	audio.present_event(viewer)


func _update_summit_status(state: Dictionary, viewer: String, local: bool) -> void:
	var order: Array = state.get("finishOrder", [])
	var ended: bool = state.phase.kind == "gameOver"
	room_leave.text = "返回大厅" if ended else "离开房间"
	room_leave.tooltip_text = "本局已结束" if ended else "离开当前对局，其他旅者可继续游戏"
	room_leave.accessibility_description = room_leave.tooltip_text
	var label := "" if local else "房间 %s" % _current_room.get("code", "-----")
	if not order.is_empty():
		var progress := "已登顶 %d/%d" % [order.size(), state.players.size()]
		if viewer in order and not local:
			label = "冠军观战" if viewer == order[0] else "第 %d 名观战" % (order.find(viewer) + 1)
			if _current_room.get("hostSeat", "") == "":
				progress = "等待旅者回座"
		label = progress if label.is_empty() else label + "  ·  " + progress
	game_room_code.visible = not ended and not label.is_empty()
	game_room_code.text = label
	game_room_code.tooltip_text = "可从右上角菜单离开，登顶名次会保留。" if viewer in order else ""


func _on_overlays_changed(is_open: bool, changed: bool) -> void:
	if changed:
		room_actions.hide()
	_sync_game_tools()
	if is_open:
		roster.close_info()
		board_controls.close_popups()
		board_controls.set_locked(true)
	overlay_host.sync_focus($Margin, local_menu.visible)


func _reset_presentation() -> void:
	playback.reset()
	_clear_game_ui()


## 同房间、同先攻甚至同回合均可重开。事件队列识别新局时也清空上一局界面。
func _clear_game_ui(keep_board := false, keep_event := false) -> void:
	_close_settings()
	inputs.cancel_movement_pick()
	room_actions.hide()
	_set_local_menu(false)
	local_menu.reset_debug()
	inputs.release_fast()
	overlay_host.reset_inspection()
	audio.reset_events()
	overlay_host.reset_decisions()
	roster.journal.reset()
	audio.reset_music(keep_board, keep_event)
	if not keep_board:
		roster.reset_seating()
		board_controls.focus_toggle.button_pressed = false
		board.reset_selection()
	router.reset_phase()
	router.show_card_detail("")
	board_controls.close_map_tools()
	overlay_host.clear_panels(keep_event)


func _show_notice(message: String, info := false, auto_clear := -1.0) -> void:
	notice.text = message
	var has_message := not message.is_empty()
	notice.visible = has_message
	notice_banner.visible = has_message
	_notice_timeout = auto_clear if has_message else -1.0
	if has_message:
		var fill := THEME_FACTORY.TOAST_INFO_BG if info else THEME_FACTORY.TOAST_ERR_BG
		var line := THEME_FACTORY.TOAST_INFO_LINE if info else THEME_FACTORY.TOAST_ERR_LINE
		var style := THEME_FACTORY.pixel_box(fill, line, 6)
		style.content_margin_left = 12
		style.content_margin_right = 12
		notice_banner.add_theme_stylebox_override("panel", style)
		notice.add_theme_color_override("font_color", THEME_FACTORY.HEALING if info else THEME_FACTORY.DANGER)


func _clear_notice() -> void:
	_notice_timeout = -1.0
	notice_banner.visible = false
	notice.visible = false
	notice.text = ""
