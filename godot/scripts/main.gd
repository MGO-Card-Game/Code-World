extends Control

## Renders the active seat's RoomView and sends GameActions to its host.

const THEME_FACTORY = preload("res://scripts/ui/ui_theme.gd")

const STATUS_LABELS := {
	"idle": "未连接",
	"connecting": "连接中…",
	"online": "服务器在线",
	"local": "本机对局",
	"offline": "连接已断开，正在等待重连",
}

const Board = preload("res://scripts/ui/mountain_board.gd")
const BoardControls = preload("res://scripts/ui/board_controls.gd")
const Roster = preload("res://scripts/ui/roster_panel.gd")
const Router = preload("res://scripts/ui/phase_overlay_router.gd")
const Playback = preload("res://scripts/anim/playback_controller.gd")
const EventAudio = preload("res://scripts/anim/event_audio.gd")
const LoopAudio = preload("res://scripts/anim/loop_audio.gd")
const BattleMusic = preload("res://scripts/anim/battle_music.gd")
const Battle = preload("res://scripts/ui/battle_panel.gd")
const Outcome = preload("res://scripts/ui/outcome_overlay.gd")
const Trade = preload("res://scripts/ui/trade_overlay.gd")
const Modal = preload("res://scripts/ui/phase_modal.gd")
const MapEvent = preload("res://scripts/ui/map_event_overlay.gd")
const Catalog = preload("res://scripts/data/content_catalog.gd")
const MapUse = preload("res://scripts/ui/map_scroll_use.gd")
const Inspect = preload("res://scripts/ui/inspect_overlay.gd")
const ShopCasino = preload("res://scripts/ui/shop_casino_overlay.gd")
const Scenery = preload("res://scripts/ui/lobby_scenery.gd")
const Lobby = preload("res://scripts/ui/lobby_screen.gd")
const WaitingRoom = preload("res://scripts/ui/waiting_room_panel.gd")
const LocalMenu = preload("res://scripts/ui/local_game_menu.gd")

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

var player_name: LineEdit
var room_code_input: LineEdit
var create_button: Button
var join_button: Button
var solo_debug_button: Button
var local_button: Button
var waiting_code: Label
var waiting_members: HBoxContainer
var start_button: Button

@onready var board_controls: BoardControls = $Game/Header
@onready var game_room_code: Label = $Game/Header/Status/RoomCode
@onready var game_connection: Label = $Game/Header/Status/Connection
@onready var game_menu: Button = $GameMenu
@onready var room_leave: Button = $RoomLeave
@onready var region_title: Button = $Game/Header/Region/Title
@onready var region_prev: Button = $Game/Header/Region/Previous
@onready var region_next: Button = $Game/Header/Region/Next
@onready var journal_toggle: Button = board_controls.journal
@onready var roster: Roster = $Game/Roster
@onready var board: Board = $Game/Board
@onready var router: Router = $Game/ActionDock
@onready var overlay_host: ColorRect = $OverlayHost
@onready var playback_speed: Button = $PlaybackSpeed
@onready var speed_badge := THEME_FACTORY.ButtonCaption.new(playback_speed, {
	&"font_color": THEME_FACTORY.TEXT, &"font_focus_color": THEME_FACTORY.GOLD_BRIGHT,
	&"font_hover_color": THEME_FACTORY.GOLD_BRIGHT, &"font_pressed_color": THEME_FACTORY.GOLD_BRIGHT,
	&"font_hover_pressed_color": THEME_FACTORY.GOLD_BRIGHT,
})
@onready var local_menu: LocalMenu = $LocalMenu
@onready var battle_panel: Battle = $OverlayHost/BattlePanel
@onready var outcome_overlay: Outcome = $OverlayHost/OutcomeOverlay
@onready var trade_overlay: Trade = $OverlayHost/TradeOverlay
@onready var shop_casino_overlay: ShopCasino = $OverlayHost/ShopCasinoOverlay
@onready var map_event_overlay: MapEvent = $OverlayHost/MapEventOverlay
@onready var inspect_overlay: Inspect = $OverlayHost/InspectOverlay
@onready var decision_modals: Array[Modal] = [outcome_overlay, trade_overlay, shop_casino_overlay, map_event_overlay]

var _inspect_battle_instance := -1
var _space_fast := false
var _presentation_rate := 1.0
var _minimized_decision_key := ""
var _inspecting_shop: Array = []
var _current_room: Dictionary = {}
var _notice_timeout := -1.0
var playback := Playback.new()
var event_audio := EventAudio.new()
var battle_music := BattleMusic.new()
var map_music: Dictionary[String, LoopAudio] = {
	"foothill": LoopAudio.new(preload("res://assets/audio/foothill.ogg"), &"Music", 0.22),
	"mountainside": LoopAudio.new(preload("res://assets/audio/mountainside.ogg"), &"Music", 0.22),
	"summit": LoopAudio.new(preload("res://assets/audio/summit.tres"), &"Music", 0.22),
}
var lobby_music := LoopAudio.new(preload("res://assets/audio/lobby.ogg"), &"Music", 0.22, 0.85)
var campfire := LoopAudio.new(preload("res://assets/audio/campfire.ogg"), &"SFX", 0.16, 0.2)


const SMALL_WINDOW := Vector2i(960, 540)


## The canvas is drawn at low resolution and scaled by a whole number. Godot keeps the
## base size and letterboxes the remainder, so grow the canvas to cover the window.
func _fill_window() -> void:
	var window := get_window()
	var base := Vector2i(
		ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"),
	)
	var factor := maxi(1, mini(window.size.x / base.x, window.size.y / base.y))
	var canvas := (window.size / factor).max(base)
	if window.content_scale_size != canvas:
		window.content_scale_size = canvas


## The default window is 1920×1080 (2×); screens that cannot hold it start at 1×.
func _fit_window() -> void:
	var window := get_window()
	if DisplayServer.get_name() == "headless" or window.mode != Window.MODE_WINDOWED:
		return
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
	var title_bar := 48
	if window.size.x > usable.size.x or window.size.y + title_bar > usable.size.y:
		window.size = SMALL_WINDOW
		window.position = usable.position + (usable.size - SMALL_WINDOW) / 2


func _input(event: InputEvent) -> void:
	if board.movement_picker.visible and (event.is_action_pressed("ui_cancel") or (event is InputEventMouseButton \
			and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)):
		_cancel_movement_pick()
		get_viewport().set_input_as_handled()
		return
	if room_leave.visible:
		if event.is_action_pressed("ui_cancel"):
			room_leave.hide()
			game_menu.grab_focus()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.pressed and not room_leave.get_global_rect().has_point(event.position) \
				and not game_menu.get_global_rect().has_point(event.position):
			room_leave.hide()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F3 and GameClient.can_debug_local():
		if local_menu.visible and local_menu.debug_panel != null and local_menu.debug_panel.visible:
			_set_local_menu(false)
		else:
			_open_local_debug()
		get_viewport().set_input_as_handled()
		return
	if local_menu.visible:
		if event.is_action_pressed("ui_cancel"):
			if local_menu.debug_panel == null or not local_menu.debug_panel.cancel_picker():
				_set_local_menu(false)
			get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.keycode in [KEY_PAGEUP, KEY_PAGEDOWN]:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.keycode == KEY_SPACE:
		if not event.pressed and _space_fast:
			_space_fast = false
			get_viewport().set_input_as_handled()
			return
		if playback.is_playing() and is_instance_valid(battle_panel) and battle_panel.is_visible_in_tree() and not inspect_overlay.visible:
			_space_fast = event.pressed
			get_viewport().set_input_as_handled()


func _unhandled_key_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") and inspect_overlay.is_visible_in_tree():
		_close_inspect()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and battle_panel.is_visible_in_tree() and battle_panel.close_popups():
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and (shop_casino_overlay.scenery.playing() \
			or (playback.is_playing() and shop_casino_overlay.wheel.is_visible_in_tree()) \
			or (playback.is_playing() and outcome_overlay.can_finish_playback()) \
			or map_event_overlay.can_finish_playback(playback.is_playing())):
		_skip_playback()
		get_viewport().set_input_as_handled()
		return
	if event.is_action_pressed("ui_cancel") and game_panel.visible and not overlay_host.visible:
		if roster.info_card.visible or board_controls.view_tools.visible:
			board_controls.close_popups()
			roster.close_info()
			get_viewport().set_input_as_handled()
			return
		if playback.is_playing():
			_skip_playback()
			get_viewport().set_input_as_handled()
			return
		if journal_toggle.button_pressed or region_title.button_pressed:
			_close_map_tools()
			get_viewport().set_input_as_handled()
			return
		if board_controls.focus_toggle.button_pressed:
			board_controls.focus_toggle.button_pressed = false
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F11:
		var window := get_window()
		window.mode = Window.MODE_WINDOWED if window.mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
		get_viewport().set_input_as_handled()
	if event.is_action_pressed("ui_cancel") and game_panel.visible and GameClient.is_local_game():
		_set_local_menu(true)
		get_viewport().set_input_as_handled()


func _ready() -> void:
	add_child(event_audio)
	add_child(battle_music)
	for track: LoopAudio in map_music.values():
		add_child(track)
	add_child(lobby_music)
	add_child(campfire)
	overlay_host.add_child(shop_casino_overlay.scenery)
	overlay_host.move_child(shop_casino_overlay.scenery, 0)
	playback.queue.restarted.connect(_clear_game_ui)
	_fit_window()
	_fill_window()
	theme = THEME_FACTORY.build()
	_apply_surface_styles()

	player_name = lobby_panel.player_name
	room_code_input = lobby_panel.room_code_input
	create_button = lobby_panel.create_button
	join_button = lobby_panel.join_button
	solo_debug_button = lobby_panel.solo_debug_button
	local_button = lobby_panel.local_button
	waiting_code = room_panel.code_label
	waiting_members = room_panel.members_row
	start_button = room_panel.start_button

	lobby_panel.set_player_name(GameClient.load_player_name())
	_apply_mute(GameClient.load_muted(), GameClient.load_music_muted())
	lobby_scenery.traveler_count = lobby_panel.selected_capacity()

	lobby_panel.create_requested.connect(_on_create_room)
	lobby_panel.player_name_saved.connect(GameClient.save_player_name)
	lobby_panel.join_requested.connect(_on_join_room)
	lobby_panel.local_requested.connect(GameClient.start_local_game)
	lobby_panel.solo_debug_requested.connect(_on_solo_debug)
	lobby_panel.capacity_changed.connect(_on_capacity_changed)
	lobby_panel.mute_toggled.connect(_on_mute_toggled)
	room_panel.start_requested.connect(GameClient.start_game)
	room_panel.leave_requested.connect(_on_leave_room)
	room_panel.copy_code_requested.connect(_on_copy_room_code)
	game_menu.pressed.connect(_on_game_menu)
	room_leave.pressed.connect(_on_leave_room)
	GameClient.action_pending_changed.connect(battle_panel.set_request_pending)
	GameClient.action_pending_changed.connect(_on_decision_request_pending)
	local_menu.resume.pressed.connect(_set_local_menu.bind(false))
	local_menu.restart.pressed.connect(_restart_local_game)
	local_menu.leave.pressed.connect(_on_leave_room)
	local_menu.debug_requested.connect(_open_local_debug)
	local_menu.debug_closed.connect(_set_local_menu.bind(false))
	board.region_tabs = $Game/RegionTabs
	board.camera.movement_die = router.movement_die
	board.camera.tile_actions = router.tile_actions
	board.camera.side_actions = router.extras
	board_controls.bind(board)
	board_controls.focus_toggle.toggled.connect(func(focused: bool) -> void: roster.players_list.visible = not focused)
	board_controls.focus_toggle.toggled.connect(board.set_focused)
	board.region_changed.connect(func(region_name: String) -> void: region_title.text = region_name)
	board.region_chosen.connect(_close_map_tools)
	board.gui_input.connect(_on_ground_input)
	region_prev.pressed.connect(_cycle_region.bind(-1))
	region_next.pressed.connect(_cycle_region.bind(1))
	region_title.toggled.connect(_toggle_map_tool.bind(region_title))
	journal_toggle.toggled.connect(_toggle_map_tool.bind(journal_toggle))
	roster.card_peeked.connect(_show_card_detail)
	playback_speed.set_pressed_no_signal(GameClient.load_fast_playback())
	playback_speed.toggled.connect(GameClient.save_fast_playback)
	playback_speed.toggled.connect(_set_playback_speed)
	battle_panel.bind_tools(game_menu, playback_speed)
	_set_playback_speed(playback_speed.button_pressed)
	game_panel.visibility_changed.connect(_sync_game_tools)
	battle_panel.inspected.connect(_inspect_combatant)
	get_window().focus_exited.connect(func() -> void: _space_fast = false)
	battle_panel.action_requested.connect(router.dispatch_action)
	outcome_overlay.action_requested.connect(router.dispatch_action)
	trade_overlay.action_requested.connect(router.dispatch_action)
	shop_casino_overlay.action_requested.connect(router.dispatch_action)
	map_event_overlay.action_requested.connect(router.dispatch_action)
	inspect_overlay.action_requested.connect(router.dispatch_action)
	inspect_overlay.close_requested.connect(_close_inspect)
	inspect_overlay.restore_requested.connect(_restore_decision)
	router.restore_requested.connect(_restore_decision)
	for modal: Modal in decision_modals:
		modal.minimize_requested.connect(_minimize_decision.bind(modal))
	roster.player_inspected.connect(_open_resources)
	roster.scroll_configure_requested.connect(_configure_scroll)
	inspect_overlay.destination_requested.connect(_configure_scroll)
	board.movement_picker.cancelled.connect(_cancel_movement_pick)
	board.movement_picker.chosen.connect(_confirm_movement_pick)
	board.boss_inspected.connect(_open_boss)
	router.camp_shop_requested.connect(_set_camp_shop_open.bind(true))
	shop_casino_overlay.camp_exit_requested.connect(_set_camp_shop_open.bind(false))
	shop_casino_overlay.counter.bag.pressed.connect(_inspect_shop_inventory)

	GameClient.status_changed.connect(_on_status_changed)
	GameClient.local_debug_edited.connect(_on_debug_edited)
	GameClient.room_changed.connect(_on_room_changed)
	GameClient.error_received.connect(_show_notice)
	GameClient.room_closed.connect(_on_room_closed)
	_on_status_changed(GameClient.status)
	_show_lobby()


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
	room_leave.icon = BoardControls.Icons.get_icon("leave")
	room_leave.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	room_leave.add_theme_stylebox_override("normal", THEME_FACTORY.pixel_box(THEME_FACTORY.FIELD_BG, THEME_FACTORY.BORDER_WARM, 8))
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


func _cycle_region(step: int) -> void:
	board.cycle_region(step)
	_close_map_tools()


func _toggle_map_tool(open: bool, source: Button) -> void:
	if open:
		board_controls.close_popups()
		roster.close_info()
		var other := journal_toggle if source == region_title else region_title
		other.set_pressed_no_signal(false)
	_sync_map_center()


func _close_map_tools() -> void:
	board_controls.close_popups()
	roster.close_info()
	journal_toggle.set_pressed_no_signal(false)
	region_title.set_pressed_no_signal(false)
	_sync_map_center()


func _on_ground_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_close_map_tools()


func _show_card_detail(detail: String) -> void:
	router.show_card_detail(detail)
	_sync_map_center()


## 掷骰时只清空棋盘中央的其他内容，保留顶部信息、旅者头像和手牌。
func _sync_map_center() -> void:
	var playing := playback.is_playing()
	var modal_open := overlay_host.visible and not inspect_overlay.visible
	var receiving := outcome_overlay.showing_rewards() or map_event_overlay.showing_rewards() or shop_casino_overlay.showing_rewards()
	# 领奖卡面和操作按钮下方不再重复显示刚发放的手牌。收起结果即恢复原页。
	roster.hand_list.visible = not receiving
	var picking := board.movement_picker.visible
	var locked := playing or router.choices.visible or modal_open or picking
	for button: Button in [journal_toggle, region_title, region_prev, region_next]:
		button.disabled = locked
	if locked:
		journal_toggle.set_pressed_no_signal(false)
		region_title.set_pressed_no_signal(false)
	roster.journal.visible = journal_toggle.button_pressed
	board.region_tabs.visible = region_title.button_pressed
	var reading := roster.journal.visible or board.region_tabs.visible
	board_controls.set_locked(locked or reading or overlay_host.visible or local_menu.visible)
	router.extras.visible = not modal_open and not board.region_tabs.visible and not board.rolling_own_die()
	var roll_event: bool = playback.queue.current_event().get("type") == "movementRolled"
	# 领奖背景透明，收起下层重复的阶段标题、旁白和位置，最小化后恢复。
	var casting := roster.cast.visible
	router.sync_info(picking or modal_open or reading or board.travel.visible or roll_event or casting, board.is_preview())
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


func _on_solo_debug() -> void:
	_clear_notice()
	GameClient.create_room(player_name.text, 2, true)


func _on_capacity_changed(selected_capacity: int) -> void:
	lobby_scenery.traveler_count = selected_capacity


func _on_mute_toggled(muted: bool, music_muted: bool) -> void:
	GameClient.save_muted(muted, music_muted)
	_apply_mute(muted, music_muted)


func _apply_mute(muted: bool, music_muted: bool) -> void:
	lobby_panel.set_muted(muted, music_muted)
	for track: LoopAudio in map_music.values():
		track.muted = music_muted
	lobby_music.muted = music_muted
	battle_music.muted = music_muted
	campfire.muted = muted
	event_audio.volume_linear = 0.0 if muted else 1.0
	roster.deal.muted = muted


func _on_copy_room_code(code: String) -> void:
	if code.is_empty() or code == "-----":
		return
	DisplayServer.clipboard_set(code)
	_show_notice("已复制房间码 %s" % code, true, 2.4)


func _on_game_menu() -> void:
	if not game_menu.is_visible_in_tree():
		return
	_cancel_movement_pick()
	roster.close_info()
	if GameClient.is_local_game():
		_set_local_menu(true)
	else:
		board_controls.close_popups()
		battle_panel.close_popups()
		room_leave.visible = not room_leave.visible


## 只改变本机演出的时间，保留事件顺序、当前进度和玩家输入。
func _set_playback_speed(fast: bool) -> void:
	playback_speed.text = "2×" if fast else "1×"
	speed_badge.text = playback_speed.text
	playback_speed.accessibility_name = "演出倍速 %s" % playback_speed.text
	playback_speed.accessibility_description = "切换至 %s，适用于发牌、掷骰、走格、战斗和领奖" % ("1×" if fast else "2×")
	playback_speed.tooltip_text = playback_speed.accessibility_name + " · " + playback_speed.accessibility_description
	_sync_presentation_rate()


func _sync_presentation_rate() -> void:
	_presentation_rate = 2.0 if playback_speed.button_pressed else 1.0
	if local_menu.visible:
		_presentation_rate = 0.0
	roster.presentation_rate = _presentation_rate
	battle_panel.presentation_rate = _presentation_rate
	for modal in [outcome_overlay, map_event_overlay, shop_casino_overlay]:
		modal.loot.presentation_rate = _presentation_rate
	map_event_overlay.set_presentation_rate(_presentation_rate)
	outcome_overlay.sync_growth_rate(_presentation_rate)
	shop_casino_overlay.counter.presentation_rate = _presentation_rate


func _sync_game_tools() -> void:
	# 菜单和倍速与弹层同级，换场景不再创建或移动按钮。
	var active := game_panel.visible and not local_menu.visible and not inspect_overlay.visible
	game_menu.visible = active
	playback_speed.visible = active
	if not active:
		room_leave.hide()


func _set_local_menu(open: bool) -> void:
	if open == local_menu.visible:
		return
	if open:
		_cancel_movement_pick()
	if open and GameClient.can_debug_local():
		local_menu.enable_debug()
	if not open:
		local_menu.hide_debug()
	local_menu.visible = open
	_space_fast = false
	_sync_game_tools()
	_sync_presentation_rate()
	_sync_map_center()
	game_panel.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if open or overlay_host.visible else Control.FOCUS_BEHAVIOR_INHERITED
	overlay_host.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if open else Control.FOCUS_BEHAVIOR_INHERITED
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
		_close_map_tools()


func _restart_local_game() -> void:
	if local_menu.visible and GameClient.is_local_game():
		_set_local_menu(false)
		GameClient.dispatch({"type":"restart"})


func _on_leave_room() -> void:
	GameClient.leave_room()
	_current_room = {}
	_show_lobby()


func _on_status_changed(next_status: String) -> void:
	if next_status not in ["local", "online"]:
		_cancel_movement_pick()
	game_menu.accessibility_description = "暂停、重新开局或返回大厅" if next_status == "local" else "房间操作"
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
	if next_room.get("seat") != _current_room.get("seat"):
		room_leave.hide()
		event_audio.reset()
		board_controls.focus_toggle.button_pressed = false
		_close_map_tools()
		inspect_overlay.dismiss()
		_minimized_decision_key = ""
		var incoming = next_room.get("state")
		playback.change_viewer(incoming.get("lastEvents", []) if incoming is Dictionary else [])
		if GameClient.is_local_game() or next_room.get("soloDebug", false):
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
	_current_room = next_room
	var state = next_room.get("state")
	if state is Dictionary:
		playback.sync_state(state)
		_show_game(state as Dictionary)
	else:
		_show_waiting_room()


func _on_room_closed(reason: String) -> void:
	_current_room = {}
	_show_lobby()
	_show_notice(reason)


func _show_lobby() -> void:
	_reset_presentation()
	_present_lobby_audio(true)
	lobby_scenery.visible = true
	lobby_scenery.show_camp = true
	top_glow.visible = false
	status_row.visible = true
	lobby_panel.visible = true
	room_panel.visible = false
	game_panel.visible = false


func _show_waiting_room() -> void:
	_reset_presentation()
	_present_lobby_audio(true)
	lobby_scenery.visible = true
	lobby_scenery.show_camp = false
	top_glow.visible = false
	status_row.visible = true
	lobby_panel.visible = false
	room_panel.visible = true
	game_panel.visible = false
	room_panel.sync_room(_current_room)


## 大厅和等候室共用两条音轨，建房、入座和重复广播不重新起播。
func _present_lobby_audio(active: bool) -> void:
	lobby_music.present(active)
	campfire.present(active)


func _present_game_music(local_duo: bool, state: Dictionary) -> void:
	var region := ""
	# 旁观别人的战斗时继续播放本席地图曲。
	var fighting := battle_panel.visible and not battle_panel.viewer_side.is_empty()
	battle_music.sync(playback, fighting, int(state.get("turn", 0)), _current_room.get("resumed", false))
	if not fighting and state.phase.kind != "gameOver":
		# 跨区移动落地前保留现状，首领战结束后不短暂恢复旧地区的曲子。
		if playback.waiting_for_landing():
			return
		region = board.music_region(local_duo)
	for id: String in map_music:
		map_music[id].present(id == region)


func _process(delta: float) -> void:
	# Polled because Window.size_changed stays silent when only the integer factor's
	# remainder changes, e.g. 960×540 to 1280×720.
	_fill_window()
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
			shop_casino_overlay.scenery.animate(progress)
			shop_casino_overlay.animate_spin(playback.queue.current_event(), progress)
			battle_panel.animate(playback.queue.current_event(), progress)
			_present_audio()


func _advance_playback(delta_ms: float) -> bool:
	if not _space_fast or _presentation_rate != 1.0:
		return playback.advance(delta_ms * _presentation_rate)
	var changed := false
	# 空格仍只临时加速战斗。长帧跨到地图时，剩余时间恢复为玩家选择的倍率。
	while delta_ms > 0 and playback.is_playing():
		var rate := 1.0 if playback.lingering_battle.is_empty() else 2.0
		var step := minf(delta_ms, float(playback.queue.remaining_ms()) / rate)
		changed = playback.advance(step * rate) or changed
		delta_ms -= step
	return changed


func _present_audio() -> void:
	event_audio.present(playback.queue.current_event(), playback.queue.progress(), battle_panel.viewer_side)


func _skip_playback() -> void:
	var events := playback.queue.pending_events()
	events.push_front(playback.queue.current_event())
	var destination := board.region_after_skip(events)
	if playback.drain():
		event_audio.reset()
		_show_game(_current_room.state, destination)
		roster.finish_handoff()
		for modal in [outcome_overlay, shop_casino_overlay]:
			modal.loot.finish_reveal()
	if map_event_overlay.visible:
		map_event_overlay.finish_reveal()


func _on_decision_request_pending(pending: bool) -> void:
	if _current_room.get("state") is not Dictionary:
		return
	if pending:
		_cancel_movement_pick()
	if not outcome_overlay.phase_key.is_empty() and outcome_overlay.phase_key[0] in ["scrollDiscardChoice", "pvpPenalty", "statGrowthChoice", "bossGateChoice", "equipmentChoice"]:
		_show_game(_current_room.state)
	elif not map_event_overlay.phase_key.is_empty():
		map_event_overlay.set_game_state(_current_room.state, _current_room.seat, playback, router, pending)
		_sync_overlay_visibility(_current_room.state, _current_room.seat)
	elif not shop_casino_overlay.phase_key.is_empty():
		shop_casino_overlay.set_game_state(_current_room.state, _current_room.seat, playback, pending)
		_sync_overlay_visibility(_current_room.state, _current_room.seat)


func _show_game(state: Dictionary, board_region := "") -> void:
	_present_lobby_audio(false)
	lobby_scenery.visible = false
	top_glow.visible = false
	status_row.visible = false
	lobby_panel.visible = false
	room_panel.visible = false
	game_panel.visible = true
	var viewer: String = _current_room.get("seat", "")
	var local := GameClient.is_local_game()
	var same_screen: bool = local or _current_room.get("soloDebug", false)
	game_room_code.visible = not same_screen
	game_room_code.text = "" if same_screen else "房间 %s" % str(_current_room.get("code", "-----"))
	var map_view := playback.map_view(state)
	if board.movement_picker.visible and not _movement_pick_valid():
		_cancel_movement_pick()
	roster.set_game_state(map_view, viewer, playback)
	# 背包直接用药时档案继续打开，亮牌从被用掉的物品位置飞出。
	if roster.cast.visible and inspect_overlay.visible and viewer == playback.queue.current_event().playerId:
		roster.cast.remember_origins(state, inspect_overlay.inventory, inspect_overlay.inventory.scroll_buttons)
		roster.cast.animate(playback.queue.progress())
	roster.journal.set_game_state(state, str(_current_room.get("code", "")), viewer, playback)
	board.set_game_state(map_view, board_region, playback, viewer)
	var had_choices := router.choices.visible
	# 等弹层、手记和地区预览状态都确定后再由 _sync_map_center 排版，避免重复广播时移走焦点。
	router.set_game_state(state, viewer, playback, true)
	if inspect_overlay.visible and router.choices.visible and not had_choices:
		inspect_overlay.dismiss()
	battle_panel.set_game_state(state, viewer, playback, same_screen, GameClient.has_pending_action())
	outcome_overlay.set_game_state(state, viewer, playback, router, same_screen or viewer == _current_room.get("hostSeat", ""),
		_current_room.get("enemyKills", {}), GameClient.has_pending_action())
	trade_overlay.set_game_state(state, viewer, playback)
	shop_casino_overlay.set_game_state(state, viewer, playback, GameClient.has_pending_action())
	if playback.queue.current_event().has("wheelPrize"):
		outcome_overlay.hide()
	map_event_overlay.set_game_state(state, viewer, playback, router, GameClient.has_pending_action())
	_sync_overlay_visibility(map_view, viewer)
	_sync_map_center()
	_present_game_music(local, state)
	_present_audio()


func _sync_overlay_visibility(state: Dictionary, viewer: String) -> void:
	# 背包在柜台之上。重复广播保留档案，换席或离开当前商店则清除。
	if not _inspecting_shop.is_empty():
		if inspect_overlay.visible and _inspecting_shop == shop_casino_overlay.phase_key:
			shop_casino_overlay.hide()
		else:
			_inspecting_shop = []
			inspect_overlay.dismiss()
	var pending_key := ""
	var restore_label := ""
	var decision_open := battle_panel.visible
	for modal: Modal in decision_modals:
		var label: String = "" if modal.phase_key.is_empty() else Router.RESTORE_LABELS.get(modal.phase_key[0], "")
		modal.set_minimizable(not label.is_empty())
		if not label.is_empty():
			pending_key = JSON.stringify(modal.phase_key)
			if pending_key == _minimized_decision_key:
				if modal.visible:
					restore_label = label
				modal.hide()
		decision_open = decision_open or modal.visible
	if pending_key != _minimized_decision_key:
		_minimized_decision_key = ""
	router.restore.text = restore_label
	router.restore.visible = not restore_label.is_empty()
	shop_casino_overlay.sync_scenery(state, viewer, playback, outcome_overlay.visible, not _inspecting_shop.is_empty())
	decision_open = decision_open or shop_casino_overlay.scenery.playing()
	var battle_detail := battle_panel.visible and _inspect_battle_instance == playback.battle_instance
	if inspect_overlay.visible and ((_inspect_battle_instance >= 0 and not battle_detail) or (decision_open and not battle_detail) or state.phase.kind == "scrollTargetChoice"):
		inspect_overlay.dismiss()
	if not inspect_overlay.visible:
		_inspect_battle_instance = -1
	if not battle_panel.visible:
		_space_fast = false
	inspect_overlay.sync(state, viewer, playback, router.restore.visible)
	_set_overlay_visible(decision_open or inspect_overlay.visible)


func _minimize_decision(modal: Modal) -> void:
	if modal.minimize.is_visible_in_tree():
		_minimized_decision_key = JSON.stringify(modal.phase_key)
		_show_game(_current_room.state)


func _restore_decision() -> void:
	if _minimized_decision_key.is_empty():
		return
	_minimized_decision_key = ""
	inspect_overlay.dismiss()
	_show_game(_current_room.state)


func _inspect_combatant(side: String) -> void:
	var battle := playback.lingering_battle
	if not battle_panel.is_visible_in_tree() or inspect_overlay.visible or battle.is_empty():
		return
	battle_panel.close_popups()
	var player_id: String = battle.get(side + "PlayerId", "")
	if not player_id.is_empty():
		inspect_overlay.open_resources(player_id)
	elif battle.kind == "boss":
		var region_id: String = battle.get("stageId", "")
		if region_id.is_empty():
			for region: Dictionary in _current_room.state.map.regions:
				if region.bossEnemyId == battle.enemyId:
					region_id = region.id
					break
		inspect_overlay.open_boss(region_id)
	else:
		inspect_overlay.open_enemy(Catalog.enemy_info(battle.enemyId), battle.enemyId)
	_inspect_battle_instance = playback.battle_instance
	_set_overlay_visible(true)
	inspect_overlay.close_button.grab_focus()


func _can_inspect() -> bool:
	return game_panel.visible and not overlay_host.visible and not board.movement_picker.visible and not board.rolling_own_die() \
		and _current_room.state.phase.kind != "scrollTargetChoice"


func _movement_card(id: String) -> Dictionary:
	if not game_panel.visible or local_menu.visible or GameClient.has_pending_action() or playback.is_playing() \
			or GameClient.status in ["offline", "connecting"] or _current_room.get("state") is not Dictionary:
		return {}
	var state: Dictionary = _current_room.state
	var viewer: String = _current_room.seat
	if state.phase.kind != "awaitingRoll" or state.activePlayerId != viewer:
		return {}
	for card: Dictionary in state.players[viewer].scrolls:
		if card.instanceId != id or not card.has("kind"):
			continue
		var info := Catalog.scroll_info(card.kind)
		if MapUse.new(id, info).mode == MapUse.Mode.PICK_TILE and MapUse.disabled_reason(state, viewer, id, info, false).is_empty():
			return card
	return {}


func _configure_scroll(id: String) -> void:
	var card := _movement_card(id)
	if card.is_empty():
		_open_resources(_current_room.seat, id)
		return
	if inspect_overlay.visible:
		_close_inspect()
	if not _can_inspect():
		return
	board.start_movement_pick(card, Catalog.scroll_info(card.kind))
	roster.set_movement_card(id)
	_close_map_tools()


func _movement_pick_valid() -> bool:
	var picker := board.movement_picker
	if _movement_card(picker.instance_id).get("kind") != picker.kind or picker.player_id != _current_room.seat:
		return false
	var state: Dictionary = _current_room.state
	return picker.turn == state.turn and picker.origin == state.players[picker.player_id].position


func _cancel_movement_pick() -> void:
	if board.movement_picker.visible:
		board.stop_movement_pick()
		roster.set_movement_card("")
		_sync_map_center()


func _confirm_movement_pick(tile_id: int) -> void:
	var picker := board.movement_picker
	if not picker.visible or not picker.targets.has(tile_id):
		return
	if not _movement_pick_valid():
		_cancel_movement_pick()
		return
	var action := {"type": "useMapScroll", "instanceId": picker.instance_id}.merged(picker.targets[tile_id].args)
	_cancel_movement_pick()
	router.dispatch_action(action)


func _open_resources(player_id: String, selected_id := "") -> void:
	if _can_inspect():
		inspect_overlay.open_resources(player_id, selected_id)
		_set_overlay_visible(true)


func _inspect_shop_inventory() -> void:
	var button := shop_casino_overlay.counter.bag
	if not button.is_visible_in_tree() or button.disabled:
		return
	_inspecting_shop = shop_casino_overlay.phase_key
	shop_casino_overlay.hide()
	inspect_overlay.open_resources(_current_room.seat)
	_set_overlay_visible(true)
	inspect_overlay.close_button.grab_focus()


func _open_boss(region_id: String) -> void:
	if _can_inspect():
		inspect_overlay.open_boss(region_id)
		_set_overlay_visible(true)


func _close_inspect() -> void:
	var return_to_shop := not _inspecting_shop.is_empty()
	_inspecting_shop = []
	inspect_overlay.dismiss()
	_show_game(_current_room.state)
	if return_to_shop and shop_casino_overlay.counter.bag.is_visible_in_tree():
		shop_casino_overlay.counter.bag.grab_focus()


func _set_camp_shop_open(open: bool) -> void:
	if open:
		shop_casino_overlay.open_camp_shop(_current_room.state)
	else:
		shop_casino_overlay.close_camp_shop()
	_show_game(_current_room.state)


func _set_overlay_visible(is_open: bool) -> void:
	if overlay_host.visible != is_open:
		room_leave.hide()
	overlay_host.visible = is_open
	_sync_game_tools()
	if is_open:
		roster.close_info()
		board_controls.close_popups()
		board_controls.set_locked(true)
	$OverlayHost/InspectShade.visible = inspect_overlay.visible and battle_panel.visible
	battle_panel.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED if inspect_overlay.visible else Control.MOUSE_BEHAVIOR_INHERITED
	battle_panel.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if inspect_overlay.visible else Control.FOCUS_BEHAVIOR_INHERITED
	$Margin.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if is_open else Control.FOCUS_BEHAVIOR_INHERITED
	game_panel.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED if is_open or local_menu.visible else Control.FOCUS_BEHAVIOR_INHERITED


func _reset_presentation() -> void:
	playback.reset()
	_clear_game_ui()


## 同房间、同先攻甚至同回合均可重开。事件队列识别新局时也清空上一局界面。
func _clear_game_ui(keep_board := false, keep_event := false) -> void:
	_cancel_movement_pick()
	room_leave.hide()
	_set_local_menu(false)
	local_menu.reset_debug()
	_space_fast = false
	_inspect_battle_instance = -1
	event_audio.reset()
	_minimized_decision_key = ""
	_inspecting_shop = []
	roster.journal.reset()
	if not keep_event:
		battle_music.reset()
	if not keep_board:
		for track: LoopAudio in map_music.values():
			track.reset()
		roster.reset_seating()
		board_controls.focus_toggle.button_pressed = false
		board.reset_selection()
	router.reset_phase()
	router.show_card_detail("")
	_close_map_tools()
	inspect_overlay.dismiss()
	router.restore.hide()
	if keep_event:
		# 回座快照不重发 lastEvents。同席同局沿用现有发放记录，新的阶段键仍会清空它。
		map_event_overlay.finish_reveal()
	else:
		map_event_overlay.set_game_state({}, "", playback, router)
	battle_panel.set_game_state({}, "", playback)
	outcome_overlay.set_game_state({}, "", playback, router)
	trade_overlay.set_game_state({}, "", playback)
	shop_casino_overlay.set_game_state({}, "", playback)
	_set_overlay_visible(false)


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
